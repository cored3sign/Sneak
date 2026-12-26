// Runs play.gd against its own local server, with a host on a "phone". With RELAY=1 it
// uses the internet server instead, running on this computer.
import { spawn } from "node:child_process";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { createInterface } from "node:readline";
import { WebSocket } from "ws";

const PORT = Number(process.env.TEST_PORT ?? 18987), BASE = `http://127.0.0.1:${PORT}`; // never the usual port, where a real game may be on
if (await fetch(BASE).catch(() => null)) throw new Error(`Something is already using ${BASE}.`);
const relay = process.env.RELAY ? await (await import("../../relay/dev.mjs")).startRelay({ port: PORT, store: await fs.mkdtemp(path.join(os.tmpdir(), "sneak-play-")), vars: { SNEAK_SEED: process.env.SEED ?? "7" } }) : null;
const server = relay ? null : spawn(process.execPath, ["server/server.js"], { stdio: ["ignore", "ignore", "inherit"], env: { ...process.env, PORT, DISCOVERY_PORT: PORT + 1, SNEAK_SEED: process.env.SEED ?? "7" } });
let run;
process.on("exit", () => { server?.kill("SIGKILL"); run?.kill("SIGKILL"); });
for (const s of ["SIGTERM", "SIGINT"]) process.on(s, () => process.exit(1));
for (let i = 0; i < 100 && !(await fetch(BASE).catch(() => null)); i++) await new Promise((ok) => setTimeout(ok, 50));

const made = await (await fetch(`${BASE}/api/games`, { method: "POST" })).json();
const seen = [];
let asked = null, headset = false;
const phone = (name) => new WebSocket(`ws://127.0.0.1:${PORT}/ws?role=phone&name=${name}&game=${made.id}`);
const host = phone("Robin");
const tell = (m) => host.send(JSON.stringify(m));
host.on("open", () => tell({ t: "host", key: made.hostKey }));
host.on("message", (d) => {
  const m = JSON.parse(d);
  if (m.t === "knock") { asked = m.number; setTimeout(() => tell({ t: "admit", id: m.id, ok: true }), 200); }
  if (m.t === "people" && m.quest && !headset) { headset = true; setTimeout(() => tell({ t: "start" }), 400); }
  if (m.t === "game") seen.push(m.game);
});

// A plain pipe between the headset and the server, so that it can be cut.
import net from "node:net";
const pipes = new Set();
net.createServer((a) => {
  const b = net.connect(PORT, "127.0.0.1");
  pipes.add(a);
  a.pipe(b).pipe(a);
  for (const s of [a, b]) s.on("error", () => { a.destroy(); b.destroy(); }).on("close", () => { a.destroy(); b.destroy(); pipes.delete(a); });
}).listen(PORT + 2, "127.0.0.1");

run = spawn(process.argv[2], ["--headless", "--xr-mode", "off", "--fixed-fps", "72", "--path", "quest", "--script", "res://tests/play.gd"], { env: { ...process.env, [relay ? "SNEAK_RELAY" : "SNEAK_HOME"]: `ws://127.0.0.1:${PORT + 2}` } });
let ended = false, failed = 0;
const check = (ok, what) => { if (!ok) failed += 1; console.log(`${ok ? "ok  " : "FAIL"} ${what}`); };
const read = (line) => {
  if (line === "DO drop") for (const p of pipes) p.destroy();
  else if (line === "DO again") tell({ t: "start", options: { floors: 1, guards: [4], chances: 1, alert: "sharp", light: false } });
  else if (line === "DO time") tell({ t: "start", options: { floors: 1, guards: [0], limit: 10 } });
  else if (line.startsWith("END")) ended = true;
  else if (/^(ok|FAIL)|SCRIPT ERROR|Parse Error|at: .*res:\/\//.test(line.trim())) console.log(line);
  if (/^FAIL/.test(line)) failed += 1;
  if (/SCRIPT ERROR|Parse Error/.test(line)) { failed += 1; setTimeout(() => process.exit(1), 500); } // no use going on
};
for (const s of [run.stdout, run.stderr]) createInterface({ input: s }).on("line", read);
const timer = setTimeout(() => { console.log("FAIL took too long"); process.exit(1); }, 100_000);
run.on("close", () => {
  clearTimeout(timer);
  check(ended, "the headset's game ran to its end");
  check(asked >= 10 && asked <= 99, "the host saw a number");
  const won = seen.find((g) => g.state === "won");
  const all = seen.find((g) => g.papers)?.papers.floors.flatMap((f) => f.plan.steps.map((s) => `${f.plan.number}:${s}`)) ?? [];
  check(all.length > 20 && [...(won?.done ?? [])].sort().join() === [...all].sort().join(), `phones saw all ${all.length} steps, also the one done offline`);
  check(won?.hits === 1 && won.shot === 0, "and the shot");
  check(seen.some((g) => g.state === "lost" && g.run === 2 && g.shot === 1), "and the second game being lost");
  check(seen.at(-1)?.run === 3 && seen.at(-1).rules.limit === 10, "and the third one's time limit");
  check(seen.every((g) => !g.mission && !/"(code|want|boxes)":/.test(JSON.stringify(g))), "phones never got the headset's side");
  process.exit(failed ? 1 : 0);
});
