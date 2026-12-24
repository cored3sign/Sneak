// Builds quest/level.json: the one description of the building. The headset makes the
// 3D rooms from it, and the phones draw the blueprint from it, so they always agree.
//   npm run level
// Metres. x runs east, z runs south, y is up. North is -z, the top of the blueprint.
import fs from "node:fs";

const H = 2.8, DOOR = 2.15, T = 0.08; // ceiling, top of a doorway, half a wall
const boxes = [], prisms = [], doors = [];
const r2 = (v) => Math.round(v * 1000) / 1000;
// k: what it is. c: "w" white, "g" grey, "k" black. solid ones block walking.
const box = (k, x0, y0, z0, x1, y1, z1, c = "w", solid = true) =>
  boxes.push({ k, b: [Math.min(x0, x1), y0, Math.min(z0, z1), Math.max(x0, x1), y1, Math.max(z0, z1)].map(r2), c, ...(solid && { solid: true }) });
const prism = (x, y, z, r0, r1, h, n, c = "w", turn = 0) => prisms.push({ at: [x, y, z].map(r2), r0, r1, h, n, c, turn });

// A straight wall with doorways: gaps are [middle, width].
function wall(axis, at, from, to, gaps = []) {
  const put = (a, b, y0, y1, k) => axis === "x"
    ? box(k, a, y0, at - T, b, y1, at + T, "w", k === "wall") : box(k, at - T, y0, a, at + T, y1, b, "w", k === "wall");
  let a = from - T;
  for (const [mid, width] of [...gaps].sort((p, q) => p[0] - q[0])) {
    put(a, mid - width / 2, 0, H, "wall");
    put(mid - width / 2, mid + width / 2, DOOR, H, "lintel");
    doors.push(axis === "x" ? { x: mid, z: at, w: width, axis } : { x: at, z: mid, w: width, axis });
    a = mid + width / 2;
  }
  put(a, to + T, 0, H, "wall");
}

const W = 28, D = 21, door = 1.1;
const rooms = [
  { id: "101", name: "Storage", r: [0, 0, 5, 5] }, { id: "102", name: "Records", r: [5, 0, 6, 5] },
  { id: "103", name: "Office", r: [11, 0, 6, 5] }, { id: "104", name: "Break room", r: [17, 0, 6, 5] },
  { id: "105", name: "Office", r: [23, 0, 5, 5] }, { id: "106", name: "Meeting room", r: [0, 16, 7, 5] },
  { id: "107", name: "Lobby", r: [7, 16, 8, 5] }, { id: "108", name: "Office", r: [15, 16, 6, 5] },
  { id: "109", name: "Server room", r: [21, 16, 7, 5] }, { id: "110", name: "Open office", r: [2.4, 7.4, 23.2, 6.2] },
];

wall("x", 0, 0, W); wall("x", D, 0, W, [[11, 1.5]]);
wall("z", 0, 0, D); wall("z", W, 0, D);
wall("x", 5, 0, W, [[2.5, door], [8, door], [14, door], [20, door], [25.5, door]]);
wall("z", 5, 0, 5); wall("z", 11, 0, 5, [[2, door]]); wall("z", 17, 0, 5); wall("z", 23, 0, 5, [[2.5, door]]);
wall("x", 7.4, 2.4, 25.6, [[6, 1.6], [21, 1.6]]); wall("x", 13.6, 2.4, 25.6, [[11, 1.6], [22, 1.6]]);
wall("z", 2.4, 7.4, 13.6, [[10.5, 1.4]]); wall("z", 25.6, 7.4, 13.6, [[10.5, 1.4]]);
wall("x", 16, 0, W, [[3.5, door], [11, 3], [18, door], [24.5, door]]);
wall("z", 7, 16, D, [[19, door]]); wall("z", 15, 16, D); wall("z", 21, 16, D);

// ---------------------------------------------------------------- furniture
// A desk seen from its chair: `side` is where the chair is, n or s.
function desk(x, z, side = "s", w = 1.6) {
  const s = side === "s" ? 1 : -1, d = 0.7;
  box("desk", x - w / 2, 0.7, z - d / 2, x + w / 2, 0.75, z + d / 2);
  box("panel", x - w / 2, 0, z - s * d / 2, x + w / 2, 0.7, z - s * (d / 2 - 0.05), "w", false);
  box("panel", x - w / 2, 0, z - d / 2, x - w / 2 + 0.05, 0.7, z + d / 2, "w", false);
  box("panel", x + w / 2 - 0.4, 0, z - d / 2, x + w / 2, 0.7, z + d / 2, "g", false);
  box("screen", x - 0.28, 0.86, z - s * 0.14, x + 0.28, 1.2, z - s * 0.18, "g", false);
  box("screen", x - 0.05, 0.75, z - s * 0.13, x + 0.05, 0.9, z - s * 0.19, "g", false);
  box("screen", x - 0.2, 0.75, z + s * 0.1, x + 0.2, 0.77, z + s * 0.23, "g", false);
  chair(x + 0.1, z + s * 0.75, -s);
}
function chair(x, z, s) { // s: which way it faces along z
  prism(x, 0, z, 0.26, 0.05, 0.12, 5, "g");
  prism(x, 0.1, z, 0.03, 0.03, 0.34, 4, "g");
  box("chair", x - 0.22, 0.44, z - 0.22, x + 0.22, 0.5, z + 0.22, "w", false);
  box("chair", x - 0.2, 0.55, z - s * 0.2, x + 0.2, 0.98, z - s * 0.25, "w", false);
}
const cabinet = (x0, z0, x1, z1, h = 1.9, k = "cabinet") => box(k, x0, 0, z0, x1, h, z1);
function plant(x, z) {
  prism(x, 0, z, 0.15, 0.22, 0.4, 6);
  for (let i = 0; i < 5; i++) prism(x + Math.cos(i * 1.26) * 0.12, 0.38, z + Math.sin(i * 1.26) * 0.12, 0.13, 0, 0.55 + (i % 3) * 0.2, 4, "g", i);
}
function shelf(x0, z0, x1, z1) { // open shelves with boxes on them; it still hides a person
  box("shelf", x0, 0, z0, x1, 2, z1);
}

// 101 Storage: shelves, crates, and the way out
shelf(4.45, 2.9, 4.92, 4.6);
box("crate", 0.2, 0, 0.2, 0.95, 0.7, 0.9); box("crate", 0.3, 0.7, 0.3, 0.85, 1.15, 0.8); box("crate", 1.05, 0, 0.2, 1.65, 0.5, 0.75);
box("crate", 3.2, 0, 0.2, 3.9, 0.6, 0.8);
prism(0.4, 0, 4.5, 0.2, 0.26, 0.6, 7, "g");
// 102 Records: rows of shelves
for (const x of [6, 9.4]) shelf(x, 0.9, x + 0.5, 3.4);
shelf(7.7, 0.4, 8.2, 2.7);
box("crate", 10.1, 0, 4.2, 10.7, 0.5, 4.8);
// 103, 105, 108 Offices: the keycard is on one of these desks
desk(14, 1.6, "n", 1.8); cabinet(15.9, 0.15, 16.85, 0.65); plant(11.5, 4.5); cabinet(16.4, 2.6, 16.9, 4.4, 1.2);
desk(25.5, 1.6, "n", 1.8); cabinet(23.15, 0.15, 24.1, 0.65); plant(27.5, 0.6); cabinet(27.4, 2.6, 27.9, 4.4, 1.2);
desk(18, 19.2, "s", 1.8); cabinet(15.15, 20.35, 16.3, 20.85); plant(20.5, 16.6); cabinet(15.1, 16.9, 15.6, 18.4, 1.2);
// 104 Break room
cabinet(17.15, 0.1, 21, 0.7, 0.92, "counter"); cabinet(21.1, 0.1, 21.9, 0.8, 1.95);
box("table", 19.2, 0.7, 2.4, 20.8, 0.75, 3.3); prism(20, 0, 2.85, 0.3, 0.08, 0.7, 6, "g");
chair(19.5, 2.1, 1); chair(20.5, 3.6, -1);
// 106 Meeting room
box("table", 1.8, 0.7, 18, 5, 0.75, 19.4); prism(2.6, 0, 18.7, 0.35, 0.1, 0.7, 6, "g"); prism(4.2, 0, 18.7, 0.35, 0.1, 0.7, 6, "g");
for (const x of [2.3, 3.4, 4.5]) { chair(x, 17.65, 1); chair(x, 19.75, -1); }
plant(0.5, 20.5); cabinet(0.1, 16.8, 0.55, 18, 0.9);
// 107 Lobby: a reception desk to hide behind, and seats
box("reception", 12.6, 0, 17.8, 14.3, 1.15, 18.3); box("reception", 12.6, 0, 18.3, 13.05, 1.15, 19.5);
box("sofa", 7.4, 0, 20, 9.4, 0.42, 20.8); box("sofa", 7.4, 0.42, 20.6, 9.4, 0.85, 20.8, "w", false);
plant(14.5, 20.5); plant(7.5, 16.5);
// 109 Server room: rows of racks
for (const x of [22.2, 23.4, 26.4]) cabinet(x, 17.6, x + 0.6, 19.6, 2.1, "rack");
// 110 Open office: two rows of cubicles, with aisles on every side
for (const x of [5, 9, 13.8, 18.2, 22.6]) {
  for (const [z, side] of [[9.35, "n"], [11.65, "s"]]) {
    const back = side === "n" ? z + 0.42 : z - 0.42;
    desk(x, z, side);
    box("partition", x - 1.05, 0, back - 0.03, x + 1.05, 1.35, back + 0.03);
    box("partition", x - 1.05, 0, z - 0.45, x - 0.99, 1.35, z + 0.45);
  }
}
box("pillar", 11.2, 0, 10.2, 11.7, H, 10.7); box("pillar", 16, 0, 10.2, 16.5, H, 10.7);
// Corridors
cabinet(16, 5.12, 17, 5.55, 1.3); plant(0.5, 5.5); plant(27.5, 15.5);
cabinet(6.2, 13.72, 7.2, 14.1, 1.3); prism(0.45, 0, 15.5, 0.17, 0.2, 0.75, 6, "g");

// ---------------------------------------------------------------- things to use
// `turn` is degrees around y; a thing faces south (+z) at 0, east at 90.
const spots = {
  spawn: { at: [2.4, 0, 2.6], turn: 180 }, // turn: the way the player looks, 0 is north
  panel: { at: [0.09, 1.35, 2.6], turn: 90 },
  keypad: { at: [3.55, 1.3, 4.91], turn: 180 },
  cellDoor: { at: [2.5, 0, 5], w: door },
  signs: [
    { at: [2.45, 1.75, 0.09], turn: 0 }, { at: [4.91, 1.55, 1.7], turn: -90 },
    { at: [0.09, 1.75, 4], turn: 90 }, { at: [1.2, 1.7, 4.91], turn: 180 },
  ],
  cards: { 103: [14.45, 0.76, 1.6], 105: [25.95, 0.76, 1.6], 108: [18.45, 0.76, 19.2] },
  alarm: { at: [25, 1.35, 20.91], turn: 180 },
  reader: { at: [12.1, 1.2, 20.91], turn: 180 },
  exitDoor: { at: [11, 0, 21], w: 1.5 },
};

const guards = [
  { name: "A", path: [[1.2, 6.2], [26.8, 6.2], [26.8, 14.5], [1.2, 14.5]], loop: true, start: 1, speed: 1.15, wait: 1.5 },
  { name: "B", path: [[3.3, 12.8], [24.6, 12.8], [24.6, 8.1], [3.3, 8.1]], loop: true, start: 1, speed: 1.0, wait: 2.5 },
  { name: "C", path: [[11, 19.2], [11, 15.3], [24.5, 15.3], [24.5, 17]], loop: false, start: 0, speed: 1.0, wait: 4 },
];

// Ten symbols, each a few polygons in a square from -1 to 1 (y down). Some look alike on purpose.
const regular = (n, r, turn = -90) => Array.from({ length: n }, (_, i) => {
  const a = ((turn + (i * 360) / n) * Math.PI) / 180;
  return [r2(Math.cos(a) * r), r2(Math.sin(a) * r)];
});
const symbols = [
  [[[0, -0.9], [0.9, 0.75], [-0.9, 0.75]]],
  [[[0, -0.9], [0.9, 0.75], [0.1, 0.75]], [[0, -0.9], [-0.1, 0.75], [-0.9, 0.75]]],
  [[[0, -0.95], [0.7, 0], [0, 0.95], [-0.7, 0]]],
  [[[0, -0.95], [0.7, -0.1], [-0.7, -0.1]], [[0.7, 0.1], [0, 0.95], [-0.7, 0.1]]],
  [regular(6, 0.95, 0)],
  [[[-0.8, -0.9], [0.8, -0.9], [0, 0]], [[0, 0], [0.8, 0.9], [-0.8, 0.9]]],
  [[[0.25, -0.95], [-0.7, 0.15], [-0.05, 0.15], [-0.25, 0.95], [0.7, -0.15], [0.05, -0.15]]],
  [[[-0.8, -0.8], [0.65, -0.8], [-0.8, 0.65]], [[0.8, 0.8], [0.8, -0.65], [-0.65, 0.8]]],
  [[[0, -0.95], [0.85, -0.05], [0.35, -0.05], [0.35, 0.9], [-0.35, 0.9], [-0.35, -0.05], [-0.85, -0.05]]],
  [[[-0.9, -0.55], [0, 0.2], [0.9, -0.55], [0.9, 0.05], [0, 0.8], [-0.9, 0.05]]],
];

const level = { name: "Floor 1", size: [W, D], height: H, doorHeight: DOOR, rooms, doors, spots, guards, symbols, boxes, prisms };
fs.writeFileSync(new URL("../quest/level.json", import.meta.url), JSON.stringify(level).replace(/\},\{/g, "},\n{") + "\n");
console.log(`${boxes.length} boxes, ${prisms.length} prisms`);
