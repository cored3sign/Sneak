// The game page in a pretend browser: host, headset, start, papers, news and the end.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { JSDOM } from "jsdom";
import { Game } from "../server/game.js";
import { dealBuilding } from "../server/mission.js";
import { USUAL } from "./options.js";
import { makeBuilding } from "../server/building/floor.js";

const { setInterval: every } = globalThis;
globalThis.setInterval = (...a) => every(...a).unref(); // the page's clock would keep a failed test going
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
  Object.assign(globalThis, { document, localStorage, location: dom.window.location, WebSocket: Socket });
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
  // The host's choices are kept, and sent along.
  const choose = (name, v) => document.querySelector(`#options input[name="${name}"][value="${v}"]`).click();
  const options = () => JSON.parse(localStorage.getItem("sneak-options"));
  assert.match($("options").textContent, /Three floors with one, two and three guards\. Three chances on each floor\./);
  assert.ok($("options").querySelector("button").hidden);
  choose("floors", 1); choose("guards0", 4); choose("limit", 20); choose("patrols", false);
  assert.deepEqual(options(), { floors: 1, guards: [4], chances: 3, alert: "normal", limit: 20, patrols: false, light: true });
  assert.match($("options").querySelector("summary").textContent, /One floor with four guards\. Three chances\. 20 minutes\./);
  assert.equal(document.querySelectorAll("#options fieldset:not([hidden])").length, 7);
  choose("floors", 3);
  assert.deepEqual(options().guards, [4, 2, 3], "guards on the other floors are remembered");
  $("options").querySelector("button").click();
  assert.deepEqual(options(), USUAL);
  $("start").click();
  assert.deepEqual(sent.pop(), { t: "start", options: USUAL });
  assert.ok($("start").disabled);

  const building = makeBuilding(5), [floor] = building.floors;
  game.start(dealBuilding(building));
  await say({ t: "game", game: game.view(false) });
  assert.ok($("lobby").hidden && !$("game").hidden && $("news").hidden);
  assert.equal(document.querySelectorAll("#panels .fuses").length, floor.gadgets.filter((g) => g.type === "panel").length + 2);
  assert.equal(document.querySelectorAll("#plan .guard").length, 1);
  assert.equal($("alarm-room").textContent, floor.gadgets.find((g) => g.type === "alarm").room);
  assert.equal(document.querySelectorAll("#list li").length, floor.doors.filter((d) => d.id).length);
  document.querySelector("[data-sheet=symbols]").click();
  assert.ok(!$("symbols").hidden && $("building").hidden);

  game.news({ what: "3:power", run: 1 });
  await say({ t: "game", game: game.view(false, false) });
  assert.match($("news").textContent, /power/);
  assert.match($("goal").textContent, /code/);
  assert.ok(!$("symbols").hidden, "news doesn't close a paper");
  // Every step has news and a goal, and every floor its own papers.
  for (const f of building.floors) {
    const n = f.number, below = building.floors.find((q) => q.number === n - 1);
    assert.equal($("floor").textContent, `Floor ${n}`);
    assert.equal(document.querySelectorAll("#plan .guard").length, 4 - n);
    for (const { id } of f.steps) if (id !== "exit" && game.news({ what: `${n}:${id}`, run: 1 })) {
      await say({ t: "game", game: game.view(false, false) });
      assert.ok($("news").textContent && $("goal").textContent && !/undefined|exit exit/.test($("news").textContent + $("goal").textContent), id);
    }
    assert.match($("goal").textContent, n > 1 ? /to the stairs/ : /to the exit/);
    assert.equal(document.querySelectorAll("#steps .done").length, f.steps.length - 1);
    assert.equal(document.querySelectorAll("#list li:not(.done)").length, 1);
    if (!below) continue;
    game.news({ what: "shot", run: 1 });
    game.news({ what: `${n}:exit`, run: 1 });
    await say({ t: "game", game: game.view(false, false) });
    assert.match($("news").textContent, new RegExp(`floor ${n - 1}`));
    assert.ok(!$("news").hidden && !$("building").hidden && $("alarm-room").textContent === below.gadgets.find((g) => g.type === "alarm").room);
    assert.equal($("chances").querySelectorAll(".gone").length, 0);
  }
  for (const what of ["shot", "shot", "shot"]) game.news({ what, run: 1 });
  await say({ t: "game", game: game.view(false) });
  assert.ok(!$("end").hidden && !$("again").hidden);
  assert.match($("end-text").textContent, /on floor 1, with \d+ of its \d+ steps/);
  assert.equal($("again").previousElementSibling, $("options"), "the next game can be another kind");
  $("again").click();
  const rules = { ...USUAL, chances: 1, limit: 10, patrols: false };
  game.start(dealBuilding(building, rules), Date.now() - 9.5 * 60_000, rules);
  await say({ t: "game", game: game.view(false) });
  assert.ok($("end").hidden && !$("building").hidden && $("chances").querySelectorAll(".gone").length === 0);
  assert.ok($("chances").children.length === 1 && document.querySelectorAll("#plan .guard").length === 0 && /aren’t on this plan/.test($("rounds").textContent));
  assert.ok($("clock").textContent === "0:30" && $("clock").classList.contains("late"));
  assert.ok(!game.news({ what: "time", run: 2 }) && game.news({ what: "time", run: 2 }, Date.now() + 30_000));
  await say({ t: "game", game: game.view(false) });
  assert.match($("end-text").textContent, /^Time ran out on floor 3, with 0 of its/);
});
