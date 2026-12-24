// The building must be possible to walk through, and the blueprint must be honest.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { CARD_ROOMS } from "./mission.js";

const level = JSON.parse(fs.readFileSync(new URL("../quest/level.json", import.meta.url)));
const solids = level.boxes.filter((b) => b.solid && b.b[1] < 1.5).map((b) => b.b);
const free = (x, z, r) => !solids.some(([x0, , z0, x1, , z1]) => Math.hypot(x - Math.min(Math.max(x, x0), x1), z - Math.min(Math.max(z, z0), z1)) < r);

test("patrols walk in straight lines without touching anything", () => {
  for (const g of level.guards) {
    const legs = g.path.map((p, i) => [p, g.path[(i + 1) % g.path.length]]).slice(0, g.loop ? undefined : -1);
    for (const [a, b] of legs) for (let t = 0; t <= 1; t += 0.005) {
      const x = a[0] + (b[0] - a[0]) * t, z = a[1] + (b[1] - a[1]) * t;
      assert.ok(free(x, z, 0.3), `guard ${g.name} is stuck at ${x.toFixed(1)}, ${z.toFixed(1)}`);
    }
  }
});

test("everything needed can be reached from the storage room", () => {
  const step = 0.1, seen = new Set(), todo = [[24, 26]];
  while (todo.length) {
    const [i, j] = todo.pop(), key = `${i},${j}`;
    if (seen.has(key) || i < 0 || j < 0 || i > 280 || j > 215 || !free(i * step, j * step, 0.24)) continue;
    seen.add(key);
    todo.push([i + 1, j], [i - 1, j], [i, j + 1], [i, j - 1]);
  }
  const near = ([x, , z], reach) => [...seen].some((k) => { const [i, j] = k.split(","); return Math.hypot(i * step - x, j * step - z) < reach; });
  const { spots } = level;
  for (const s of [spots.panel, spots.keypad, ...spots.signs, spots.alarm, spots.reader]) assert.ok(near(s.at, 0.6), JSON.stringify(s));
  for (const c of Object.values(spots.cards)) assert.ok(near(c, 0.9), String(c));
  assert.ok(near(spots.exitDoor.at, 0.1), "the exit");
  for (const r of level.rooms) assert.ok(near([r.r[0] + r.r[2] / 2, 0, r.r[1] + r.r[3] / 2], 1.6), r.name);
  assert.deepEqual(Object.keys(spots.cards), CARD_ROOMS);
});
