import test from "node:test";
import assert from "node:assert/strict";
import { blueprint, isTall, locks, lockList, CARDS, fuseDiagram, alarmManual, symbolChart, WIRES } from "./drawings.js";
import { dealMission, WIRES as COLORS } from "../server/mission.js";
import { makeFloor, makeBuilding } from "../server/building/floor.js";

const floors = [makeFloor(11), ...makeBuilding(70_000).floors];

test("a wire can always be followed: none lies on top of another", () => {
  for (let i = 0; i < 300; i++) {
    const { papers } = dealMission(floors[i % 4]);
    for (const p of papers.panels) {
      const wires = [...fuseDiagram(p, papers.loads).matchAll(/class="wire" d="M([\d.]+) ([\d.]+)V([\d.]+)H([\d.]+)V/g)].map((m) => m.slice(1).map(Number));
      assert.equal(wires.length, 6);
      assert.equal(new Set(wires.map((w) => w[2])).size, 6, "own height");
      wires.forEach((a, m) => wires.forEach((b, n) => {
        if (m === n) return;
        assert.notEqual(a[3], b[3]);
        // a goes down from its breaker to a[2]; b comes up from its load to b[2]
        if (Math.abs(a[0] - b[3]) < 5) assert.ok(a[2] < b[2], `wires ${m + 1} and ${n + 1} run together on ${p.tag} ${p.wiring}`);
      }));
    }
  }
});

test("every paper is drawn from the mission", () => {
  for (const floor of floors) {
    const { papers: p } = dealMission(floor), { plan } = p, drawn = blueprint(plan), bare = blueprint(plan, false);
    for (const r of plan.rooms) assert.ok(drawn.includes(`>${r.id}<`) && bare.includes(`>${r.id}<`));
    const count = (text, cls) => text.split(`class="${cls}"`).length - 1;
    assert.equal(count(drawn, "lock"), plan.doors.length - 1);
    assert.equal(count(drawn, "note card"), plan.gadgets.filter((g) => g.type === "card").length);
    assert.equal(count(drawn, "guard") + count(drawn, "guard post"), plan.guards.length);
    assert.equal(count(drawn, "note phone"), plan.phones.length);
    assert.equal(count(drawn, "stairs"), plan.number === 2 ? 2 : 1);
    assert.equal(count(bare, "guard") + count(bare, "lock"), 0);
    assert.ok(!drawn.includes("NaN") && !drawn.includes("undefined"));
    assert.equal(symbolChart(p.symbols, p.chart).match(/<li>/g).length, 10);
    for (const m of p.models) assert.ok(alarmManual(p.models).includes(m.name));
    for (const g of plan.gadgets) if (g.color) assert.ok(CARDS[g.color]);
  }
  assert.deepEqual(Object.keys(WIRES).sort(), [...COLORS].sort());
});

test("on its side, a plan has the same on it, and fits a wide screen better", () => {
  const plans = floors.slice(1).map((x) => dealMission(x).papers.plan), box = (s) => s.match(/viewBox="([^"]*)"/)[1].split(" ").map(Number);
  let wider = 0;
  for (const plan of plans) {
    const up = blueprint(plan), side = blueprint(plan, true, true), [, , w, h] = box(up), [x, y, w2, h2] = box(side);
    assert.deepEqual([w2, h2], [h, w]);
    wider += w2 - h2;
    const words = (s) => [...s.matchAll(/<text[^>]*>([^<]*)</g)].map((m) => m[1]);
    assert.deepEqual(words(side), words(up));
    assert.ok(!side.includes("NaN") && !side.includes("undefined"));
    // Every name is inside its room, and what's drawn is in the picture.
    for (const [, cx, cz, id] of side.matchAll(/class="room"><g transform="rotate\(90 ([-\d.]+) ([-\d.]+)\)"><text class="number"[^>]*>(\d+)</g)) {
      const [rx, rz, rw, rd] = plan.rooms.find((r) => String(r.id) === id).r;
      assert.ok(+cx > rx && +cx < rx + rw && +cz > rz && +cz < rz + rd, id);
      assert.ok(+cz > x && +cz < x + w2 && -cx > y && -cx < y + h2, id);
    }
  }
  assert.equal(isTall(plans), wider > 0);
});

test("the list of locks names the right rooms, and ticks off open ones", () => {
  for (const floor of floors) {
    const { plan } = dealMission(floor).papers, all = locks(plan);
    assert.equal(all.length, plan.doors.length);
    assert.deepEqual([all[0].id === "cell", all.at(-1).id], [plan.number === 3, "exit"]);
    assert.match(all.at(-1).title, plan.number > 1 ? /stairs down/ : /exit/);
    for (const l of all) {
      assert.ok(plan.steps.includes(l.step));
      for (const g of plan.gadgets) {
        const opens = g.type === "sign" ? g.of === l.id : g.type === "panel" ? g.door === l.id : g.type === "card" && l.id !== "cell" && g.color === (l.id === "exit" ? "exit" : plan.doors.find((d) => d.id === l.id).color);
        if (opens && l.id !== "cell") assert.ok(l.how.includes(`${g.room} (`), `${l.how} should name ${g.room}`);
      }
    }
    assert.equal(lockList(plan, ["power", "door"]).split('class="done"').length, plan.number === 3 ? 2 : 1);
  }
});
