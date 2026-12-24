import test from "node:test";
import assert from "node:assert/strict";
import { dealMission, CARD_ROOMS } from "./mission.js";
import { Game } from "./game.js";

test("the papers always lead to the one right answer", () => {
  for (let i = 0; i < 2000; i++) {
    const { headset: h, papers: p } = dealMission();
    const panel = p.panels.filter((x) => x.tag === h.panel.tag);
    assert.equal(panel.length, 1);
    assert.deepEqual(panel[0].wiring.map((l) => l === 0), h.panel.want);
    assert.notDeepEqual(h.panel.start, h.panel.want);
    assert.equal(new Set(p.panels.map((x) => String(x.wiring.map((l) => l === 0)))).size, 3);
    assert.equal(h.signs.map((s) => p.chart.indexOf(s)).join(""), h.code);
    assert.equal(p.card, h.card);
    assert.ok(CARD_ROOMS.includes(h.card));
    const model = p.models.filter((m) => m.name === h.alarm.model);
    assert.equal(model.length, 1);
    assert.deepEqual(model[0].order, h.alarm.order);
    assert.ok(h.alarm.order.every((w) => h.alarm.wires.includes(w)));
  }
});

test("phones never get the headset's side, nor the other way round", () => {
  const g = new Game();
  g.start(0);
  const phone = g.view(false), quest = g.view(true);
  assert.ok(phone.papers && !phone.mission && quest.mission && !quest.papers);
  assert.ok(!JSON.stringify(phone).includes(`"${quest.mission.code}"`));
});

test("steps count only in a possible order, once, and for this run", () => {
  const g = new Game();
  assert.equal(g.news({ what: "power", run: 0 }), false);
  g.start(1000);
  const say = (what, run = 1) => g.news({ what, run }, 61_000);
  assert.equal(say("door"), false);
  assert.equal(say("power", 9), false);
  assert.equal(say("power"), true);
  assert.equal(say("power"), false);
  assert.ok(say("door") && !say("exit") && say("alarm") && say("card") && say("exit"));
  assert.equal(g.state, "won");
  assert.equal(g.view(false).seconds, 60);
  assert.equal(say("shot"), false);
});

test("the third shot loses, and starting again deals a new mission", () => {
  const g = new Game();
  g.start(0);
  assert.equal(g.start(0), false);
  for (let i = 0; i < 3; i++) { assert.equal(g.state, "playing"); g.news({ what: "shot", run: 1 }); }
  assert.equal(g.state, "lost");
  assert.ok(g.start(0));
  assert.deepEqual([g.state, g.run, g.shot, g.done], ["playing", 2, 0, []]);
});
