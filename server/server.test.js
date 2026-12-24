// The whole path from creating a game to winning it, over real connections.
import test, { before, after } from "node:test";
import assert from "node:assert/strict";
import dgram from "node:dgram";
import { spawn } from "node:child_process";
import { WebSocket } from "ws";

const PORT = 18797, BASE = `http://127.0.0.1:${PORT}`;
let server;
before(async () => {
  server = spawn(process.execPath, ["server/server.js"], { stdio: ["ignore", "ignore", "inherit"], env: { ...process.env, PORT, DISCOVERY_PORT: PORT + 1 } });
  for (let i = 0; i < 100 && !(await fetch(BASE).catch(() => null)); i++) await new Promise((ok) => setTimeout(ok, 50));
});
after(() => server.kill());

const create = async () => (await fetch(`${BASE}/api/games`, { method: "POST" })).json();
function join(query) {
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws?${query}`);
  const got = [], waiting = [];
  ws.on("message", (d) => { got.push(JSON.parse(d)); for (const w of [...waiting]) w(); });
  ws.say = (m) => ws.send(JSON.stringify(m));
  ws.got = got;
  // Takes the first message that fits, and forgets those before it.
  ws.next = (t, fits = () => true) => new Promise((ok, no) => {
    const timer = setTimeout(() => no(new Error(`no "${t}"; got ${JSON.stringify(got).slice(0, 400)}`)), 3000);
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

  const looking = join("role=nearby&v=1");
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

  let quest = join(`role=quest&v=1&game=${key.id}&resume=${key.resume}`);
  await quest.next("joined");
  assert.equal((await quest.next("game")).game.state, "waiting");
  await host.next("people", (m) => m.quest);
  guest.say({ t: "start" });
  host.say({ t: "start" });
  const { game } = await quest.next("game");
  assert.equal(game.run, 1);
  assert.match(game.mission.code, /^\d{4}$/);
  const seen = (await guest.next("game", (m) => m.game.state === "playing")).game;
  assert.ok(seen.papers && !seen.mission);

  const say = (what) => quest.say([{ t: "news", what, run: 1 }]);
  say("power"); say("door"); say("shot"); say("card");
  assert.deepEqual((await guest.next("game", (m) => m.game.done.includes("card"))).game.done, ["power", "door", "card"]);

  // A dropped headset comes back to the same mission.
  quest.close();
  await host.next("people", (m) => !m.quest);
  quest = join(`role=quest&v=1&game=${key.id}&resume=${key.resume}`);
  const back = (await quest.next("game")).game;
  assert.deepEqual([back.done.length, back.shot, back.mission.code], [3, 1, game.mission.code]);
  say("alarm"); say("exit");
  assert.equal((await guest.next("game", (m) => m.game.state !== "playing")).game.state, "won");
  for (const ws of [host, guest, quest]) ws.close();
});

test("keys and versions are checked", async () => {
  const made = await create();
  for (const [query, why] of [
    ["role=quest&v=1&game=000000", "no-game"], [`role=quest&v=1&game=${made.id}&resume=x`, "ended"],
    [`role=quest&v=0&game=${made.code}`, "version"], ["role=phone&game=nope", "ended"],
  ]) {
    const [code, text] = await join(query).closed;
    assert.equal(code, 4000);
    assert.ok(text.startsWith(`${why}: `), text);
  }
  const first = join(`role=quest&v=1&game=${made.code}`);
  await first.next("joined");
  assert.match((await join(`role=quest&v=1&game=${made.code}`).closed)[1], /^taken/);
  first.close();
  assert.equal((await fetch(`${BASE}/api/games`, { method: "POST", headers: { origin: "http://evil.example" } })).status, 403);
  assert.equal((await fetch(`${BASE}/static/..%2f..%2fpackage.json`)).status, 404);
});

test("the headset can find the server by asking the network", async () => {
  const udp = dgram.createSocket("udp4");
  const reply = new Promise((ok) => udp.on("message", (m) => ok(String(m))));
  udp.send("SNEAK_DISCOVER", PORT + 1, "127.0.0.1");
  assert.equal(await reply, `SNEAK_HERE ${PORT}`);
  udp.close();
});
