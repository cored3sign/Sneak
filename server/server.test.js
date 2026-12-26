// The whole path from creating a game to winning it, over real connections.
import test, { before, after } from "node:test";
import assert from "node:assert/strict";
import dgram from "node:dgram";
import { spawn } from "node:child_process";
import { WebSocket } from "ws";
import { PROTOCOL } from "./keys.js";

// With BASE set, the same tests run against the internet server; see relay/test.mjs.
const PORT = 18797, BASE = process.env.BASE ?? `http://127.0.0.1:${PORT}`;
let server;
before(async () => {
  if (process.env.BASE) return;
  server = spawn(process.execPath, ["server/server.js"], { stdio: ["ignore", "ignore", "inherit"], env: { ...process.env, PORT, DISCOVERY_PORT: PORT + 1 } });
  for (let i = 0; i < 100 && !(await fetch(BASE).catch(() => null)); i++) await new Promise((ok) => setTimeout(ok, 50));
});
after(() => server?.kill());

const create = async () => (await fetch(`${BASE}/api/games`, { method: "POST" })).json();
function join(query) {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/ws?${query}`);
  const got = [], waiting = [];
  ws.on("message", (d) => { got.push(JSON.parse(d)); for (const w of [...waiting]) w(); });
  ws.say = (m) => ws.send(JSON.stringify(m));
  ws.got = got;
  // Takes the first message that fits, and forgets those before it.
  ws.next = (t, fits = () => true) => new Promise((ok, no) => {
    const timer = setTimeout(() => no(new Error(`no "${t}"; got ${JSON.stringify(got).slice(0, 400)}`)), 45000);
    const look = () => {
      const i = got.findIndex((m) => m.t === t && fits(m));
      if (i < 0) return;
      clearTimeout(timer);
      waiting.splice(waiting.indexOf(look), 1);
      ok(got.splice(0, i + 1).at(-1));
    };
    waiting.push(look);
    look();
  });
  ws.closed = new Promise((ok) => ws.on("close", (code, why) => ok([code, String(why)])));
  ws.opened = new Promise((ok) => ws.on("open", ok));
  return ws;
}

test("a phone creates, a headset nearby is let in, the host starts, and they win", async () => {
  const made = await create();
  const host = join(`role=phone&name=Robin&game=${made.id}`);
  await host.opened;
  host.say({ t: "start" }); // too early, and not yet known as the host
  host.say({ t: "host", key: made.hostKey });
  await host.next("hosting");
  const guest = join(`role=phone&name=Maya&game=${made.id}`);
  await guest.next("people", (m) => m.phones.length === 2);

  const looking = join(`role=nearby&v=${PROTOCOL}`);
  const { games } = await looking.next("nearby", (m) => m.games.some((g) => g.name === "Robin"));
  assert.ok(!JSON.stringify(games).includes(made.code) && !JSON.stringify(games).includes(made.id));
  looking.say({ t: "knock", id: games[0].id });
  const { number } = await looking.next("knocking");
  const knock = await host.next("knock");
  assert.equal(knock.number, number);
  assert.ok(!guest.got.some((m) => m.t === "knock"));
  guest.say({ t: "admit", id: knock.id, ok: true }); // only the host can
  host.say({ t: "admit", id: knock.id, ok: true });
  const key = await looking.next("admitted");
  looking.close();

  let quest = join(`role=quest&v=${PROTOCOL}&game=${key.id}&resume=${key.resume}`);
  await quest.next("joined");
  assert.equal((await quest.next("game")).game.state, "waiting");
  await host.next("people", (m) => m.quest);
  guest.say({ t: "start" });
  host.say({ t: "start" });
  const { game } = await quest.next("game");
  assert.equal(game.run, 1);
  const code = (g) => g.mission.floors[0].gadgets.find((x) => x.type === "keypad").code;
  assert.match(code(game), /^\d{4}$/);
  // The rooms are for the headset alone.
  const rooms = (id, headers) => fetch(`${BASE}/building/${id}`, { headers });
  assert.equal((await rooms(key.id, {})).status, 404);
  assert.equal((await rooms(key.id, { "x-key": made.hostKey })).status, 404);
  const mesh = Buffer.from(await (await rooms(key.id, { "x-key": key.resume })).arrayBuffer());
  assert.equal(mesh.readUInt32LE(0), 28);
  assert.ok(mesh.length > 500_000);
  const seen = (await guest.next("game", (m) => m.game.state === "playing")).game;
  assert.ok(seen.papers && !seen.mission);

  const say = (what) => quest.say([{ t: "news", what, run: 1 }]);
  say("3:power"); say("3:door"); say("shot");
  const later = (await guest.next("game", (m) => m.game.shot === 1)).game;
  assert.deepEqual(later.done, ["3:power", "3:door"]);
  assert.ok(!later.papers, "the papers aren't sent again");

  // A dropped headset comes back to the same mission.
  quest.close();
  await host.next("people", (m) => !m.quest);
  quest = join(`role=quest&v=${PROTOCOL}&game=${key.id}&resume=${key.resume}`);
  const back = (await quest.next("game")).game;
  assert.deepEqual([back.done.length, back.shot, code(back)], [2, 1, code(game)]);
  for (const { plan } of seen.papers.floors) for (const s of plan.steps) say(`${plan.number}:${s}`);
  assert.equal((await guest.next("game", (m) => m.game.state !== "playing")).game.state, "won");
  for (const ws of [host, guest, quest]) ws.close();
});

test("a game that everyone leaves at once isn't listed any more", async () => {
  await Promise.all(Array.from({ length: 6 }, async (_, i) => {
    const made = await create(), host = join(`role=phone&name=Ghost${i}&game=${made.id}`), quest = join(`role=quest&v=${PROTOCOL}&game=${made.code}`);
    await Promise.all([host.opened, quest.next("joined")]);
    host.say({ t: "host", key: made.hostKey });
    await host.next("hosting");
    for (const ws of i % 2 ? [host, quest] : [quest, host]) ws.close();
    await Promise.all([host.closed, quest.closed]);
  }));
  await new Promise((ok) => setTimeout(ok, 1500));
  const looking = join(`role=nearby&v=${PROTOCOL}`), { games } = await looking.next("nearby");
  looking.close();
  assert.deepEqual(games.filter((g) => g.name.startsWith("Ghost")), []);
});

test("keys and versions are checked", async () => {
  const made = await create();
  for (const [query, why] of [
    [`role=quest&v=${PROTOCOL}&game=000000`, "no-game"], [`role=quest&v=${PROTOCOL}&game=${made.id}&resume=x`, "ended"],
    [`role=quest&v=0&game=${made.code}`, "version"], ["role=phone&game=nope", "ended"],
  ]) {
    const [code, text] = await join(query).closed;
    assert.equal(code, 4000);
    assert.ok(text.startsWith(`${why}: `), text);
  }
  const first = join(`role=quest&v=${PROTOCOL}&game=${made.code}`);
  await first.next("joined");
  assert.match((await join(`role=quest&v=${PROTOCOL}&game=${made.code}`).closed)[1], /^taken/);
  first.close();
  assert.equal((await fetch(`${BASE}/api/games`, { method: "POST", headers: { origin: "http://evil.example" } })).status, 403);
  const sample = await (await fetch(`${BASE}/sample.json`)).json();
  assert.ok(sample.rooms.length > 8);
  assert.ok([400, 404].includes((await fetch(`${BASE}/static/..%2f..%2fpackage.json`)).status)); // Cloudflare itself says 400
});

test("the host's options reach the headset and the phones", async () => {
  const made = await create();
  const host = join(`role=phone&name=Robin&game=${made.id}`), quest = join(`role=quest&v=${PROTOCOL}&game=${made.code}`);
  await Promise.all([host.opened, quest.next("joined")]);
  host.say({ t: "host", key: made.hostKey });
  await host.next("people", (m) => m.quest);
  host.say({ t: "start", options: { floors: 1, guards: [4], chances: 1, alert: "sharp", patrols: false, light: false, limit: 77, live: true } });
  const { game } = await quest.next("game", (m) => m.game.mission);
  assert.deepEqual(game.rules, { floors: 1, guards: [4], chances: 1, alert: "sharp", limit: 0, patrols: false, light: false, roam: false, live: true });
  assert.deepEqual(game.mission.floors.map((f) => [f.number, f.guards.length]), [[1, 4]]);
  const { papers, rules } = (await host.next("game", (m) => m.game.papers)).game;
  assert.deepEqual([rules, papers.floors.map((p) => p.plan.guards)], [game.rules, [[]]]);
  // A phone rings a telephone, the headset tells where the guards are, and one puts it right.
  const what = `1:${papers.floors[0].plan.phones[0].id}`;
  host.say({ t: "hack", what });
  assert.deepEqual((await quest.next("game", (m) => m.game.hacks.length)).game.hacks, [what]);
  quest.say({ t: "where", run: 1, floor: 1, at: [[1, 2, 0.5]] });
  assert.deepEqual(await host.next("where"), { t: "where", floor: 1, at: [[1, 2, 0.5]] });
  quest.say({ t: "news", what: `fixed:${what}`, run: 1 });
  await host.next("game", (m) => m.game.last === `fixed:${what}` && !m.game.hacks.length);
  quest.say({ t: "news", what: "shot", run: 1 });
  assert.ok((await host.next("game", (m) => m.game.state === "lost")).game.score.lines.length > 4);
  host.close();
  quest.close();
});

test("the headset can find the server by asking the network", { skip: !!process.env.BASE }, async () => {
  const udp = dgram.createSocket("udp4");
  const reply = new Promise((ok) => udp.on("message", (m) => ok(String(m))));
  udp.send("SNEAK_DISCOVER", PORT + 1, "127.0.0.1");
  assert.equal(await reply, `SNEAK_HERE ${PORT}`);
  udp.close();
});
