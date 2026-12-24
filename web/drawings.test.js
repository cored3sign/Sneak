import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { blueprint, fuseDiagram, alarmManual, symbolChart, WIRES } from "./drawings.js";
import { dealMission, WIRES as COLORS } from "../server/mission.js";

const level = JSON.parse(fs.readFileSync(new URL("../quest/level.json", import.meta.url)));

test("a wire can always be followed: none lies on top of another", () => {
  for (let i = 0; i < 300; i++) {
    const { papers } = dealMission();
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
  const { papers } = dealMission();
  const plan = blueprint(level, papers);
  for (const r of level.rooms) assert.ok(plan.includes(`>${r.id}<`));
  assert.ok(plan.includes("Keycard is here") && !blueprint(level).includes("Keycard"));
  assert.deepEqual(Object.keys(WIRES).sort(), [...COLORS].sort());
  assert.equal(symbolChart(level.symbols, papers.chart).match(/<li>/g).length, 10);
  for (const m of papers.models) assert.ok(alarmManual(papers.models).includes(m.name));
});
