// A sleeping game forgets everything it hasn't saved. Restarting the server in the middle
// of a mission is the harshest version of that.
import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { WebSocket } from "ws";
import { PROTOCOL } from "../server/keys.js";
import { startRelay } from "./dev.mjs";

test("a mission survives a restart, and its rooms stay the headset's alone", async () => {
  const store = await fs.mkdtemp(path.join(os.tmpdir(), "sneak-restart-"));
  let relay = await startRelay({ port: 18813, store });
  const open = (params) => {
    const ws = new WebSocket(`${relay.base.replace("http", "ws")}/ws?${new URLSearchParams(params)}`), got = [];
    ws.on("message", (d) => got.push(JSON.parse(d)));
    ws.on("error", () => {});
    return {
      ws, got, say: (m) => ws.send(JSON.stringify(m)),
      until: async (fits) => {
        for (const end = Date.now() + 10_000; Date.now() < end; await new Promise((ok) => setTimeout(ok, 20))) { const m = got.find(fits); if (m) return m; }
        throw new Error(`timed out; got ${JSON.stringify(got).slice(0, 400)}`);
      },
    };
  };
  const playing = (m) => m.t === "game" && m.game.state === "playing";
  try {
    const made = await (await fetch(`${relay.base}/api/games`, { method: "POST" })).json();
    const host = open({ role: "phone", game: made.id, name: "Robin" });
    const quest = open({ role: "quest", v: PROTOCOL, game: made.code });
    const { resume } = await quest.until((m) => m.t === "joined");
    await host.until((m) => m.t === "people" && m.quest);
    host.say({ t: "host", key: made.hostKey });
    host.say({ t: "start" });
    const { mission } = (await quest.until(playing)).game;
    quest.say([{ t: "news", what: "3:power", run: 1 }, { t: "news", what: "shot", run: 1 }]);
    await host.until((m) => m.game?.shot === 1);
    const rooms = async (id = made.id, key = resume) => fetch(`${relay.base}/building/${id}`, { headers: { "x-key": key } });
    const before = Buffer.from(await (await rooms()).arrayBuffer());
    await relay.stop();
    relay = await startRelay({ port: 18813, store });

    const back = (await open({ role: "quest", v: PROTOCOL, game: made.id, resume }).until(playing)).game;
    assert.deepEqual([back.done, back.shot, back.run, back.mission], [["3:power"], 1, 1, mission]);
    const phone = (await open({ role: "phone", game: made.id, name: "Maya" }).until(playing)).game;
    assert.ok(phone.papers && !phone.mission);
    assert.ok(before.equals(Buffer.from(await (await rooms()).arrayBuffer())), "the same rooms");
    assert.equal((await rooms(made.id, made.hostKey)).status, 404);
    for (const p of ["/buildings/3-1.json", "/buildings/3-1.bin", "/buildings/list.json", "/building/1"]) assert.equal((await fetch(relay.base + p)).status, 404, p);
    for (const p of ["/", `/g/${made.id}`, "/static/play.js", "/static/style.css", "/fonts/barlow-semi-condensed-latin-500-normal.woff2"]) assert.equal((await fetch(relay.base + p)).status, 200, p);
  } finally {
    await relay.stop();
    await fs.rm(store, { recursive: true, force: true });
  }
});
