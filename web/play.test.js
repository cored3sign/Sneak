// The game page in a pretend browser: host, headset, start, papers, news and the end.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { JSDOM } from "jsdom";
import { Game } from "../server/game.js";

const read = (p) => fs.readFileSync(new URL(p, import.meta.url), "utf8");

test("a host lets the headset in, starts, and follows the game", async () => {
  const id = "A".repeat(22);
  const dom = new JSDOM(read("./play.html"), { url: `http://192.168.1.2:8797/g/${id}` });
  const { document, localStorage } = dom.window;
  localStorage.setItem("sneak-name", '"Robin"');
  localStorage.setItem("sneak-game", JSON.stringify({ id, hostKey: "k", code: "123456", qr: "<svg></svg>" }));
  const sent = [];
  let ws;
  class Socket extends dom.window.EventTarget {
    static OPEN = 1; static CLOSED = 3;
    readyState = 1;
    constructor(url) { super(); ws = this; this.url = url; }
    send(m) { sent.push(JSON.parse(m)); }
    close() {}
  }
  Object.assign(globalThis, { document, localStorage, location: dom.window.location, WebSocket: Socket, fetch: async () => ({ json: async () => JSON.parse(read("../quest/level.json")) }) });
  await import("./play.js");
  const $ = (x) => document.getElementById(x);
  const say = async (m) => { ws.onmessage({ data: JSON.stringify(m) }); await new Promise((ok) => setTimeout(ok, 5)); };

  assert.match(ws.url, /role=phone.*name=Robin/);
  ws.onopen();
  assert.deepEqual(sent.pop(), { t: "host", key: "k" });
  const game = new Game();
  await say({ t: "game", game: game.view(false) });
  await say({ t: "people", quest: false, phones: ["Robin"] });
  assert.ok(!$("lobby").hidden && $("start").disabled && $("code").textContent === "123 456");
  await say({ t: "knock", id: "x", number: 47 });
  assert.equal($("knock-number").textContent, "47");
  $("admit").click();
  assert.deepEqual(sent.pop(), { t: "admit", id: "x", ok: true });
  assert.ok($("knock").hidden);
  await say({ t: "people", quest: true, phones: ["Robin"] });
  $("start").click();
  assert.deepEqual(sent.pop(), { t: "start" });

  game.start();
  await say({ t: "game", game: game.view(false) });
  assert.ok($("lobby").hidden && !$("game").hidden && $("news").hidden);
  assert.equal(document.querySelectorAll("#panels .fuses").length, 3);
  assert.equal(document.querySelectorAll("#plan .guard").length, 3);
  document.querySelector("[data-sheet=symbols]").click();
  assert.ok(!$("symbols").hidden && $("building").hidden);

  game.news({ what: "power", run: 1 });
  await say({ t: "game", game: game.view(false) });
  assert.match($("news").textContent, /power/);
  assert.match($("goal").textContent, /code/);
  assert.ok(!$("symbols").hidden, "news doesn't close a paper");
  for (const what of ["shot", "shot", "shot"]) game.news({ what, run: 1 });
  await say({ t: "game", game: game.view(false) });
  assert.ok(!$("end").hidden && !$("again").hidden);
  assert.match($("end-text").textContent, /1 of 5/);
  $("again").click();
  game.start();
  await say({ t: "game", game: game.view(false) });
  assert.ok($("end").hidden && !$("building").hidden && $("chances").querySelectorAll(".gone").length === 0);
  setTimeout(() => process.exit(), 50); // the page's clock would go on for ever
});
