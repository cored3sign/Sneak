import test from "node:test";
import assert from "node:assert/strict";
import { dealMission, dealBuilding } from "./mission.js";
import { makeFloor, makeBuilding } from "./building/floor.js";
import { bakeAll } from "./building/mesh.js";
import { bakeStairs } from "./building/stairs.js";
import { Game } from "./game.js";
import { USUAL, CHOICES, cleanOptions } from "../web/options.js";

const floors = [3, 40_000, 90_000].map(makeFloor), dressed = makeBuilding(5);
bakeAll(dressed, bakeStairs());

test("the papers always lead to the one right answer", () => {
  for (let i = 0; i < 900; i++) {
    const { headset: h, papers: p } = dealMission(floors[i % floors.length]);
    const of = (type) => h.gadgets.filter((g) => g.type === type);
    for (const g of of("panel")) {
      const drawn = p.panels.filter((x) => x.tag === g.tag);
      assert.equal(drawn.length, 1);
      assert.deepEqual(drawn[0].wiring.map((l) => l === 0), g.want);
      assert.notDeepEqual(g.start, g.want);
    }
    assert.equal(new Set(p.panels.map((x) => String(x.wiring.map((l) => l === 0)))).size, p.panels.length);
    assert.ok(p.panels.length > of("panel").length, "there's always a wrong diagram");
    for (const k of of("keypad")) {
      const signs = of("sign").filter((s) => s.of === k.door).sort((a, b) => a.n - b.n);
      assert.deepEqual(signs.map((s) => s.n), k.code.split("").map((_, j) => j + 1));
      assert.equal(signs.map((s) => p.chart.indexOf(s.symbol)).join(""), k.code);
    }
    const [alarm] = of("alarm"), model = p.models.filter((m) => m.name === alarm.model);
    assert.equal(model.length, 1);
    assert.deepEqual(model[0].order, alarm.order);
    assert.ok(alarm.order.every((w) => alarm.wires.includes(w)));
  }
});

test("phones never get the headset's side, nor the other way round", () => {
  const g = new Game();
  g.start(dealMission(floors[0]), 0);
  const phone = g.view(false), quest = g.view(true), text = JSON.stringify(phone);
  assert.ok(phone.papers && !phone.mission && quest.mission && !quest.papers);
  for (const x of quest.mission.gadgets) {
    if (x.code) assert.ok(!text.includes(`"${x.code}"`));
    assert.ok(!text.includes('"want"') && !text.includes('"code":') && !text.includes('"symbol"') && !text.includes('"start":[true') && !text.includes('"start":[false'));
  }
  assert.ok(!g.view(false, false).papers && !g.view(true, false).mission, "the big part is only sent when asked for");
});

test("steps count only in a possible order, once, and for this run", () => {
  const g = new Game(), mission = dealMission(floors[1]);
  assert.equal(g.news({ what: "power", run: 0 }), false);
  g.start(mission, 1000);
  const say = (what, run = 1) => g.news({ what, run }, 61_000);
  assert.equal(say("door"), false);
  assert.equal(say("power", 9), false);
  assert.ok(say("power") && !say("power") && say("door") && !say("exit"));
  for (let i = 0; i < 20; i++) for (const s of mission.steps) say(s.id);
  assert.equal(g.state, "won");
  assert.equal(g.done.length, mission.steps.length);
  assert.equal(g.view(false).seconds, 60);
  assert.equal(say("shot"), false);
});

test("doors opened early, as with a guessed code, still lead to a win", () => {
  for (const f of floors) {
    const g = new Game(), mission = dealMission(f), first = ["power", "door"], rest = mission.steps.map((s) => s.id).filter((s) => !first.includes(s) && s !== "exit");
    g.start(mission, 0);
    const cards = rest.filter((s) => s.startsWith("card-")), others = rest.filter((s) => !cards.includes(s)).reverse();
    for (const what of [...first, ...cards.reverse(), ...others, "exit"]) assert.ok(g.news({ what, run: 1 }, 1), what);
    assert.equal(g.state, "won");
  }
});

test("three floors: each exit but the last leads down, and gives new chances", () => {
  const g = new Game(), m = dealBuilding(makeBuilding(5)), say = (what) => g.news({ what, run: 1 }, 1);
  assert.deepEqual(m.papers.floors.map((p) => p.plan.number), [3, 2, 1]);
  assert.equal(new Set(m.steps.map((s) => s.id)).size, m.steps.length);
  assert.equal(m.steps.at(-1).id, "1:exit");
  g.start(m, 0);
  assert.ok(say("shot") && say("shot") && !say("3:exit"));
  for (const s of m.steps) {
    assert.equal(g.state, "playing");
    assert.ok(say(s.id), s.id);
    if (s.id === "3:exit") assert.deepEqual([g.shot, g.hits], [0, 2]);
    if (s.id === "2:exit") say("shot");
  }
  assert.deepEqual([g.state, g.shot, g.hits], ["won", 1, 3]);
});

test("the third shot loses, and starting again deals a new mission", () => {
  const g = new Game();
  assert.ok(g.start(dealMission(floors[0]), 0));
  assert.equal(g.start(dealMission(floors[0]), 0), false);
  for (let i = 0; i < 3; i++) { assert.equal(g.state, "playing"); g.news({ what: "shot", run: 1 }); }
  assert.equal(g.state, "lost");
  assert.ok(g.start(dealMission(floors[0]), 0));
  assert.deepEqual([g.state, g.run, g.shot, g.done], ["playing", 2, 0, []]);
});

test("extras: finds, the captive, and a door opened with the master key", () => {
  const g = new Game(), m = dealBuilding(dressed), say = (what, by) => g.news({ what, run: 1, by }, 60_000);
  assert.equal(new Set(m.extras).size, m.extras.length);
  assert.equal(new Set(m.headset.floors.map((f) => f.finds.find((q) => q.k === "trophy").look)).size, 3);
  g.start(m, 0);
  say("3:power"); say("3:door");
  const card = m.headset.floors[0].gadgets.find((x) => x.type === "reader" && x.door !== "exit").door, keyed = m.headset.floors.find((f) => f.finds.some((q) => q.id === "key")).number;
  assert.ok(!say(`3:${card}`) && !say(`3:${card}`, "key"), "there's no key yet");
  assert.ok(say(`${keyed}:key`) && !say(`${keyed}:key`) && !say("3:exit", "key") && !say("3:nothing"));
  assert.ok(say(`3:${card}`, "key") && g.extras.includes(`${keyed}:key.used`));
  assert.ok(!say(`2:${m.headset.floors[1].gadgets.find((x) => x.type === "reader" && x.door !== "exit").door}`, "key"), "it works once");
  assert.ok(say("3:captive") && say("seen") && say("seen") && !g.view(true).score);
  for (const s of m.steps) if (s.id !== m.steps.at(-1).id) say(s.id);
  assert.ok(say("1:exit"));
  const { total, rank, lines } = g.view(false).score, of = (what) => lines.find((l) => l[0] === what);
  assert.deepEqual([of("Captives freed")[2], of("Finds")[2], of("Times seen")[2], of("Floors left behind")[2]], [500, 150, -200, 3000]);
  assert.ok(total === lines.reduce((s, l) => s + l[2], 0) && rank);
  assert.equal(JSON.stringify(m.papers).includes('"finds"'), false);
});

test("hacks: one at a time, until a guard has put it right", () => {
  const g = new Game(), m = dealBuilding(dressed);
  assert.ok(!g.hack("3:phone1"));
  g.start(m, 0);
  assert.ok(g.hack("3:phone1", 1000) && !g.hack("3:phone1", 1000) && !g.hack("3:gate1", 20_000) && !g.hack("3:cell", 90_000) && !g.hack({}, 90_000));
  assert.ok(g.view(false, false, 11_000).hackIn === 15 && g.view(true, false).hacks[0] === "3:phone1");
  assert.ok(g.hack("3:gate1", 90_000) && g.news({ what: "fixed:3:phone1", run: 1 }) && !g.news({ what: "fixed:3:phone1", run: 1 }));
  assert.deepEqual(Game.load(g.save(), m).hacks, ["3:gate1"]);
  assert.equal(g.where({ run: 1, floor: 3, at: [[1, 2, 3]] }), null, "only if the host wants it");
  g.rules = { ...USUAL, live: true };
  assert.deepEqual(g.where({ run: 1, floor: 3, at: [[1, 2, 3], ["x", 2, 3], null] }), { t: "where", floor: 3, at: [[1, 2, 3]] });
});

test("options from a browser are checked, and what's missing is as usual", () => {
  for (const bad of [undefined, null, 7, "x", [], { floors: 9, guards: "12", chances: -1, alert: "constructor", limit: 1e9, patrols: 0, light: null }]) assert.deepEqual(cleanOptions(bad), USUAL);
  assert.deepEqual(cleanOptions({ floors: 2, guards: [0, 99, 4], extra: 1 }), { ...USUAL, floors: 2, guards: [0, 2] });
  assert.deepEqual(cleanOptions(USUAL), USUAL);
  for (const name in CHOICES) if (name !== "guards") for (const v of CHOICES[name]) assert.equal(cleanOptions({ [name]: v })[name], v);
});

test("the host's options change the mission: floors, guards, and what's on paper", () => {
  for (const floors of CHOICES.floors) {
    const building = makeBuilding(9, floors), o = cleanOptions({ floors, guards: [4, 0, 1], patrols: false }), m = dealBuilding(building, o);
    assert.deepEqual(m.headset.floors.map((f) => f.number), [3, 2, 1].slice(3 - floors));
    assert.deepEqual(m.headset.floors.map((f) => f.guards.length), [4, 0, 1].slice(0, floors));
    assert.ok(m.papers.floors.every((p) => p.plan.guards.length === 0) && !JSON.stringify(m.papers).includes('"path"'));
    assert.deepEqual(dealBuilding(building, { ...o, patrols: true }).papers.floors.map((p) => p.plan.guards.length), o.guards);
    assert.equal(m.steps[0].id, `${floors}:power`);
    const g = new Game();
    g.start(m, 0, o);
    for (const s of m.steps) assert.ok(g.news({ what: s.id, run: 1 }, 1), s.id);
    assert.equal(g.state, "won");
  }
});

test("chances and the time limit are as chosen", () => {
  const m = dealMission(floors[0]), shots = (chances) => {
    const g = new Game();
    g.start(m, 0, { ...USUAL, chances });
    let n = 0;
    while (g.state === "playing" && n < 50) { g.news({ what: "shot", run: 1 }); n += 1; }
    return n;
  };
  assert.deepEqual(CHOICES.chances.map(shots), [1, 3, 5, 50]);
  const g = new Game();
  g.start(m, 0);
  assert.ok(!g.news({ what: "time", run: 1 }, 1e9), "there's no limit unless it's chosen");
  const h = new Game();
  h.start(m, 0, { ...USUAL, limit: 10 });
  assert.ok(!h.news({ what: "time", run: 1 }, 9 * 60_000) && h.news({ what: "time", run: 1 }, 599_000));
  assert.deepEqual([h.state, h.last, Game.load(h.save()).rules.limit], ["lost", "time", 10]);
});
