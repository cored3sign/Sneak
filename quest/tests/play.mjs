// Runs play.gd against its own local server, with a host and a guest on "phones".
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { WebSocket } from "ws";

const PORT = 18987, BASE = `http://127.0.0.1:${PORT}`; // never the usual port, where a real game may be on
if (await fetch(BASE).catch(() => null)) throw new Error(`Something is already using ${BASE}.`);
const server = spawn(process.execPath, ["server/server.js"], { stdio: ["ignore", "ignore", "inherit"], env: { ...process.env, PORT, DISCOVERY_PORT: PORT + 1 } });
let run;
process.on("exit", () => { server.kill("SIGKILL"); run?.kill("SIGKILL"); });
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

run = spawn(process.argv[2], ["--headless", "--xr-mode", "off", "--fixed-fps", "72", "--path", "quest", "--script", "res://tests/play.gd"], { env: { ...process.env, SNEAK_HOME: `ws://127.0.0.1:${PORT + 2}` } });
let ended = false, failed = 0;
const check = (ok, what) => { if (!ok) failed += 1; console.log(`${ok ? "ok  " : "FAIL"} ${what}`); };
const read = (line) => {
  if (line === "DO drop") for (const p of pipes) p.destroy();
  else if (line === "DO again") tell({ t: "start" });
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
  check(won?.done.join() === "power,door,card,alarm,exit", "phones saw every step, also the one done offline");
  check(won?.shot === 1, "and the shot");
  check(seen.at(-1)?.state === "lost" && seen.at(-1).run === 2, "and the second game being lost");
  check(seen.every((g) => !g.mission), "phones never got the headset's side");
  process.exit(failed ? 1 : 0);
});
