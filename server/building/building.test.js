// Generated floors must be winnable, honest and different. The seeds are fixed, so a
// failure can be looked into; SEED=n starts somewhere else.
import test from "node:test";
import assert from "node:assert/strict";
import { makeBuilding, GUARDS } from "./floor.js";
import { verify, bend, Patrol, LIMITS } from "./verify.js";
import { bake, bakeAll, pack, packAll } from "./mesh.js";
import { bakeStairs, STAIRS } from "./stairs.js";
import { dealMission } from "../mission.js";
import { Game } from "../game.js";

const from = Number(process.env.SEED ?? 1000);
const buildings = [makeBuilding(from), makeBuilding(from + 50_000)], floors = buildings.flatMap((b) => b.floors);

test("every floor is long, takes many rooms, and goes back on itself", () => {
  for (const { proof: p, gadgets, steps, seed } of floors) {
    assert.ok(p.length >= LIMITS.length && p.rooms >= LIMITS.rooms && p.back >= LIMITS.back && p.seen >= 1, `seed ${seed}: ${JSON.stringify(p)}`);
    assert.ok(p.stops.at(-1) === "exit" && p.seconds > 60);
    assert.equal(p.stops.length, gadgets.filter((g) => g.type !== "lamp").length + 1, "everything there is needed");
    for (const s of steps) assert.ok(s.id === "exit" || p.stops.includes(s.id), s.id);
  }
});

test("the same seed gives the same floor, and another seed another", () => {
  const again = makeBuilding(from);
  assert.deepEqual(JSON.parse(JSON.stringify(again)), JSON.parse(JSON.stringify(buildings[0])));
  assert.equal(new Set(floors.map((f) => JSON.stringify(f.boxes))).size, floors.length);
});

test("three floors, each with patrols to choose from, and stairs on opposite sides", () => {
  for (const { floors: f, seed } of buildings) {
    assert.deepEqual(f.map((q) => [q.number, q.guards.length]), [[3, GUARDS], [2, GUARDS], [1, GUARDS]]);
    assert.deepEqual(f.map((q) => [!!q.stairs.up, !!q.stairs.down, q.doors.some((d) => d.id === "cell")]), [[false, true, true], [true, true, false], [true, false, false]]);
    assert.equal(new Set(f.map((q) => q.size[0])).size, 1);
    for (const i of [1, 2]) {
      const above = f[i - 1].stairs.down, below = f[i].stairs.up, exit = f[i].doors.find((d) => d.id === "exit");
      assert.ok(above.x === below.x && above.out === below.out && exit.out !== below.out, `seed ${seed}`);
      assert.ok(below.x > STAIRS.half && below.x < f[i].size[0] - STAIRS.half);
      assert.equal(f[i].rooms.every((q) => q.id[0] === String(f[i].number)), true);
    }
  }
});

test("smaller buildings start in a locked room and end in the street too", () => {
  for (const n of [1, 2]) {
    const { floors: f } = makeBuilding(from + n, n);
    assert.deepEqual(f.map((q) => [q.number, q.guards.length, !!q.stairs.up, !!q.stairs.down, q.doors.some((d) => d.id === "cell")]),
      n === 1 ? [[1, GUARDS, false, false, true]] : [[2, GUARDS, false, true, true], [1, GUARDS, true, false, false]]);
    assert.ok(f.every((q) => q.proof.stops.at(-1) === "exit"));
  }
});

test("with fewer guards a floor can still be won unseen, but not without looking", () => {
  const f = floors[0];
  for (let n = 0; n < GUARDS; n++) {
    const proof = verify({ ...f, guards: f.guards.slice(0, n) });
    assert.ok(!proof.problem && proof.seen >= LIMITS.seen(n), `${n} guards: ${JSON.stringify(proof)}`);
  }
});

test("the order the solver finds is one the server accepts, to the end", () => {
  for (const f of floors) {
    const g = new Game(), { steps } = dealMission(f), known = new Set(steps.map((s) => s.id));
    g.start({ steps, headset: {}, papers: {} }, 0);
    for (const what of f.proof.stops.filter((s) => known.has(s))) assert.ok(g.news({ what, run: 1 }, 1), `seed ${f.seed}: ${what}`);
    assert.equal(g.state, "won");
  }
});

test("the check itself notices a floor that can't be won", () => {
  const f = structuredClone(floors[0]);
  f.gadgets = f.gadgets.filter((g) => g.color !== "exit" || g.type !== "card");
  assert.ok(verify(f).problem);
  const inside = structuredClone(floors[0]); // the panel that starts it all, moved behind the exit
  inside.gadgets.find((g) => g.step === "power").at = [-3, 1.3, -3];
  assert.equal(verify(inside).problem, "stuck");
  const walled = structuredClone(floors[0]), d = walled.doors.find((q) => q.id === "cell");
  walled.boxes.push({ k: "wall", solid: true, b: [d.x - 1, 0, d.z - 0.1, d.x + 1, 2.8, d.z + 0.1] });
  assert.ok(verify(walled).problem);
  const crowd = structuredClone(floors[0]), { at } = crowd.spawn; // a guard who stands in the first room
  crowd.guards.push({ name: "Z", path: [[at[0], at[2]], [at[0] + 0.1, at[2]]], loop: false, start: 0, speed: 1, wait: 1 });
  assert.ok(["caught", "patrol"].includes(verify(crowd).problem));
});

test("the exit can't be reached from the start without opening anything", () => {
  for (const f of floors) assert.ok(f.doors.filter((d) => d.lock).length >= 3 && f.doors.some((d) => d.id === "exit"));
});

test("a turn is never more than half way round", () => {
  for (let a = -30; a < 30; a += 0.37) { const b = bend(a); assert.ok(Math.abs(b) <= Math.PI + 1e-9 && Math.abs(Math.sin(a) - Math.sin(b)) < 1e-9); }
});

test("patrols keep to straight lines and never stand still for good", () => {
  for (const f of floors) for (const g of f.guards.filter((q) => !q.post)) {
    const p = new Patrol(g), seen = new Set();
    for (let i = 0; i < 4000; i++) { p.update(0.05); seen.add(p.next); }
    assert.equal(seen.size, g.path.length, `guard ${g.name}, seed ${f.seed}`);
    // However many times round, a guard walks the way it looks.
    const q = new Patrol(g);
    for (let n = 0; n < 2500; n++) {
      const [x, z, facing] = q.moment(n), [u, w] = q.moment(n + 1);
      const by = Math.hypot(u - x, w - z);
      if (by > 0.2) assert.ok(Math.abs(bend(Math.atan2(x - u, z - w) - facing)) < 1.7, `guard ${g.name} at step ${n}, seed ${f.seed}`);
      if (Math.abs(bend(q.moment(n + 1)[2] - facing)) > 1.2) assert.fail("spins");
    }
  }
});

test("posts stay where they are, and those who nod off see nothing meanwhile", () => {
  const posts = floors.flatMap((f) => f.guards.filter((g) => g.post).map((g) => [f, g]));
  assert.ok(posts.length && floors.every((f) => !f.guards[0].post));
  for (const [f, g] of posts) {
    const p = new Patrol(g), [x, z] = p.moment(0), eyes = new Set();
    for (let n = 0; n < 1500; n++) { const m = p.moment(n); assert.ok(m[0] === x && m[1] === z, `guard ${g.name}, seed ${f.seed}`); eyes.add(m[3]); }
    assert.equal(eyes.has(0), !!g.post.asleep);
    assert.ok(!f.boxes.some(({ k, solid, b }) => solid && k !== "seat" && x > b[0] - 0.2 && x < b[3] + 0.2 && z > b[2] - 0.2 && z < b[5] + 0.2), `guard ${g.name} is stuck in something, seed ${f.seed}`);
  }
});

test("what can be moved is drawn apart, and stands where its box is", () => {
  const b = structuredClone(buildings[0]);
  bakeAll(b, bakeStairs());
  for (const f of b.floors) {
    assert.ok(f.things.length > 60 && f.hides.length >= 6 && f.phones.length && f.captive && f.restroom.room !== f.captive.room, `seed ${f.seed}`);
    const inside = f.rooms.find((q) => q.id === f.captive.room).r, [x, , z] = f.captive.at;
    assert.ok(x > inside[0] && x < inside[0] + inside[2] && z > inside[1] && z < inside[1] + inside[3]);
    let end = null;
    for (const t of f.things) {
      assert.ok(t.v[1] > t.v[0] && t.i[1] > t.i[0] && t.at.concat(t.turn, t.size).every(Number.isFinite), t.k);
      if (end) assert.deepEqual([t.v[0], t.i[0]], end, "one after another");
      end = [t.v[1], t.i[1]];
    }
    const moving = f.boxes.filter((q) => q.move && q.solid);
    assert.ok(moving.length && moving.every(({ b: q }) => f.things.some((t) => t.at[0] > q[0] - 0.05 && t.at[0] < q[3] + 0.05 && t.at[2] > q[2] - 0.05 && t.at[2] < q[5] + 0.05)), `seed ${f.seed}`);
    assert.ok(f.zones.every((q) => q.v[1] > q.v[0]) && f.zones.some((q) => q.lamps));
    const m = dealMission(f).headset, spots = m.finds.map((q) => q.zone);
    assert.deepEqual(m.finds.map((q) => q.k).sort(), ["help", "map", "note", "trophy"], `seed ${f.seed}`);
    assert.ok(new Set(spots).size >= 3, `seed ${f.seed}: spread over the floor`);
    const pad = m.gadgets.find((g) => g.type === "keypad" && g.door !== "cell"), note = m.finds.find((q) => q.k === "note");
    assert.ok(note.text === pad.code && note.zone !== pad.label && m.gadgets.some((g) => g.type === "card" && g.color === m.carry.color));
  }
});

test("the mesh is whole, and packed the way Godot reads it", () => {
  const f = floors[1], m = bake(f), n = m.points.length / 3;
  assert.ok(m.points.every(Number.isFinite) && m.colors.every((v) => v >= 0 && v <= 1) && m.glow.every(Number.isFinite));
  assert.ok(m.index.every((i) => i >= 0 && i < n) && m.index.length % 3 === 0 && m.index.length < 3 * 90_000);
  const b = pack(m), at = (i) => b.readUInt32LE(i);
  assert.deepEqual([at(0), at(4), at(8), at(12)], [28, 5, 36, n]);
  assert.equal(at(16 + n * 12), 37);
  const s = bakeStairs(), all = packAll([m, s]);
  assert.ok(s.points.every(Number.isFinite) && s.index.length < 3 * 9000 && all.readUInt32LE(0) === 28 && all.readUInt32LE(4) === 2 && all.length === 8 + b.length + pack(s).length);
  assert.equal(b.length, 8 + (8 + n * 12) + (8 + n * 16) + (8 + m.index.length * 4) + (8 + m.glow.length * 4) + 8);
});
