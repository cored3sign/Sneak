// Fills the rooms. Everything is put against a wall or in the middle, never in a
// doorway, a guard's way, or in front of something the player must reach.
import { HALF_WALL } from "./plan.js";

const T = HALF_WALL;
const hits = (a, b) => a[0] < b[2] && a[2] > b[0] && a[1] < b[3] && a[3] > b[1];
export const TURNS = { n: 0, s: 180, w: 90, e: -90 }; // facing away from that wall

// A place on a wall, `at` metres along it from the west or north end.
export function onWall(q, side, at) {
  if (side === "n") return { x: q.x + at, z: q.z + T };
  if (side === "s") return { x: q.x + at, z: q.z + q.d - T };
  if (side === "w") return { x: q.x + T, z: q.z + at };
  return { x: q.x + q.w - T, z: q.z + at };
}
const lengthOf = (q, side) => (side === "n" || side === "s" ? q.w : q.d);
// The floor taken by something `len` long that stands `deep` out from a wall.
function footprint(q, side, at, len, deep) {
  const { x, z } = onWall(q, side, at), h = len / 2;
  return { n: [x - h, z, x + h, z + deep], s: [x - h, z - deep, x + h, z], w: [x, z - h, x + deep, z + h], e: [x - deep, z - h, x, z + h] }[side];
}

export class Furnisher {
  constructor(r, plan, doors, keep) {
    Object.assign(this, { r, plan, doors });
    this.keep = [...keep]; // rectangles to leave open
    this.taken = [];
    this.wallTaken = []; // on walls, also above furniture
    this.items = []; // { k, x, z, w, d, turn, h, ... } for the mesh, and solid boxes from them
    for (const d of doors) {
      const [a, b] = d.axis === "x" ? [d.w / 2 + 0.15, 0.95] : [0.95, d.w / 2 + 0.15];
      this.keep.push([d.x - a, d.z - b, d.x + a, d.z + b]);
    }
  }

  free(rect) { return !this.keep.some((k) => hits(rect, k)) && !this.taken.some((k) => hits(rect, k)); }

  // A spot on a wall for something to use, with room to stand in front of it.
  gadget(q, width, { sides, prefer } = {}) {
    for (let i = 0; i < 60; i++) {
      const side = i < 20 && prefer ? prefer : this.r.pick(sides ?? ["n", "s", "e", "w"]);
      const len = lengthOf(q, side);
      const at = this.r.between(width / 2 + 0.25, len - width / 2 - 0.25);
      const front = footprint(q, side, at, Math.max(width, 0.6), 0.95), plate = footprint(q, side, at, width + 0.16, 0.1);
      // It may share its standing room with something else, but not its piece of wall.
      if (this.doors.some((d) => hits(plate, [d.x - d.w / 2 - 0.2, d.z - 0.3, d.x + d.w / 2 + 0.2, d.z + 0.3])) && this.nearDoor(plate)) continue;
      if (this.wallTaken.some((k) => hits(plate, k)) || this.taken.some((k) => hits(front, k))) continue;
      this.keep.push(front);
      this.wallTaken.push(plate);
      return { ...onWall(q, side, at), side, turn: TURNS[side] };
    }
    return null;
  }

  nearDoor(rect) {
    return this.doors.some((d) => {
      const [a, b] = d.axis === "x" ? [d.w / 2 + 0.2, 0.3] : [0.3, d.w / 2 + 0.2];
      return hits(rect, [d.x - a, d.z - b, d.x + a, d.z + b]);
    });
  }

  put(k, q, side, at, len, deep, h, extra = {}) {
    const [x0, z0, x1, z1] = footprint(q, side, at, len, deep);
    if (x0 < q.x + T - 0.01 || z0 < q.z + T - 0.01 || x1 > q.x + q.w - T + 0.01 || z1 > q.z + q.d - T + 0.01) return null;
    if (!this.free([x0, z0, x1, z1]) || (h > 1 && this.wallTaken.some((p) => hits([x0, z0, x1, z1], p)))) return null;
    this.taken.push([x0, z0, x1, z1]);
    const item = { k, room: q.id, x: (x0 + x1) / 2, z: (z0 + z1) / 2, w: len, d: deep, turn: TURNS[side], h, ...extra };
    this.items.push(item);
    return item;
  }

  // Against some wall, wherever it fits.
  against(k, q, len, deep, h, extra = {}, sides = ["n", "s", "e", "w"]) {
    for (let i = 0; i < 30; i++) {
      const side = this.r.pick(sides), room = lengthOf(q, side) - len - 2 * T;
      if (room < 0) continue;
      // Corners look best.
      const at = T + len / 2 + (this.r.chance(0.5) ? this.r.pick([0.02, room - 0.02]) : this.r.between(0, room));
      const item = this.put(k, q, side, at, len, deep, h, extra);
      if (item) return item;
    }
    return null;
  }

  // Out in the room, with a way round it.
  inside(k, x, z, w, d, turn, h, extra = {}, space = 0) {
    const [a, b] = turn % 180 ? [d, w] : [w, d];
    if (!this.free([x - a / 2 - space, z - b / 2 - space, x + a / 2 + space, z + b / 2 + space])) return null;
    this.taken.push([x - a / 2, z - b / 2, x + a / 2, z + b / 2]);
    const item = { k, x, z, w, d, turn, h, ...extra };
    this.items.push(item);
    return item;
  }

  // A desk with its chair. The person at it looks towards the wall or into the room.
  desk(q) {
    for (let i = 0; i < 25; i++) {
      const out = q.w > 4.6 && q.d > 4.2 && this.r.chance(0.6); // stands free, facing the room
      if (out) {
        const turn = this.r.pick([0, 180]), x = this.r.between(q.x + 1.9, q.x + q.w - 1.9), z = this.r.between(q.z + 1.7, q.z + q.d - 1.7);
        const item = this.inside("desk", x, z, 1.6, 0.75, turn, 0.74, { room: q.id }, 0.55);
        if (item) return this.chair(item);
      } else {
        const item = this.against("desk", q, 1.5, 0.7, 0.74);
        if (item) return this.chair(item);
      }
    }
    return null;
  }

  chair(desk) {
    const a = (desk.turn * Math.PI) / 180;
    this.items.push({ k: "chair", room: desk.room, x: desk.x + Math.sin(a) * 0.72, z: desk.z + Math.cos(a) * 0.72, turn: desk.turn + 180 + this.r.between(-35, 35), w: 0.5, d: 0.5, h: 0, loose: true });
    return desk;
  }

  room(q) {
    const { r } = this, n = q.name;
    const some = (p, f) => { if (r.chance(p)) f(); };
    const plant = () => this.against("plant", q, 0.45, 0.45, 0.4);
    const bin = () => this.against("bin", q, 0.32, 0.32, 0.4);
    if (n === "Restroom") {
      const size = [3, 2].find((k) => q.w > k * 0.95 + 1.6 || q.d > k * 0.95 + 1.6) ?? 1;
      this.against("stalls", q, size * 0.95 + 0.04, 1.35, 2) ?? this.against("stalls", q, 0.99, 1.35, 2);
      this.against("sinks", q, 1.6, 0.5, 0.85) ?? this.against("sinks", q, 0.9, 0.5, 0.85);
      bin();
    } else if (n === "Storage") {
      this.against("shelf", q, 1.6, 0.45, 2);
      this.against("crates", q, 1.3, 0.7, 0.95);
      this.against("crates", q, 0.9, 0.65, 0.95);
      this.against("bench", q, 1.3, 0.6, 0.78);
    } else if (n === "Stair hall") {
      this.against("sofa", q, 1.3, 0.8, 0.42);
      this.against("crates", q, 0.9, 0.65, 0.95);
      this.against("files", q, 1, 0.42, 1.3);
      plant(); bin();
    } else if (n === "Records") {
      for (let i = 0; i < 4; i++) this.against("files", q, 1.5, 0.5, 1.4);
      this.desk(q);
      this.against("shelf", q, 1.6, 0.4, 2);
    } else if (n === "Break room") {
      this.against("counter", q, 2.3, 0.6, 0.92);
      this.against("fridge", q, 0.7, 0.68, 1.85);
      this.table(q, 1.3, 0.8, 4);
      this.against("vending", q, 0.95, 0.75, 1.85);
      some(0.7, bin);
    } else if (n === "Meeting room") {
      this.table(q, Math.min(3, q.w - 2.4), 1.1, 6) ?? this.table(q, 1.6, 0.9, 4);
      this.against("counter", q, 1.4, 0.45, 0.8);
      this.against("whiteboard", q, 1.6, 0.08, 0);
      plant();
    } else if (n === "Server room") {
      for (let i = 0; i < 5; i++) this.against("rack", q, 0.65, 0.9, 2.05);
      this.against("bench", q, 1.3, 0.6, 0.78);
    } else if (n === "Lobby") {
      this.against("sofa", q, 1.9, 0.8, 0.42);
      this.reception(q);
      this.against("sofa", q, 1.3, 0.8, 0.42);
      plant(); plant();
    } else if (n === "Open office") {
      this.cubicles(q);
    } else { // Office, Copy room, Workshop
      this.desk(q);
      if (q.w > 5.4) this.desk(q);
      this.against(r.chance(0.5) ? "files" : "shelf", q, 1.5, 0.45, r.pick([1.4, 2]));
      some(0.6, () => this.against("cabinet", q, 1.2, 0.45, 1.1));
      some(0.7, plant);
      some(0.7, bin);
      some(0.4, () => this.against("whiteboard", q, 1.5, 0.08, 0));
    }
  }

  table(q, w, d, seats) {
    const item = this.inside("table", q.x + q.w / 2 + this.r.between(-0.2, 0.2), q.z + q.d / 2 + this.r.between(-0.2, 0.2), w, d, 0, 0.74, { room: q.id }, 0.45);
    if (!item) return null;
    for (let i = 0; i < seats; i++) {
      const s = i % 2 ? 1 : -1, per = Math.ceil(seats / 2), x = item.x - w / 2 + ((Math.floor(i / 2) + 0.5) * w) / per;
      this.items.push({ k: "chair", room: q.id, x, z: item.z + s * (d / 2 + 0.22), w: 0.5, d: 0.5, turn: (s > 0 ? 180 : 0) + this.r.between(-15, 15), h: 0, loose: true });
    }
    return item;
  }

  reception(q) {
    for (let i = 0; i < 20; i++) {
      const item = this.inside("reception", this.r.between(q.x + 1.6, q.x + q.w - 1.6), this.r.between(q.z + 1.3, q.z + q.d - 1.3), 2, 0.65, this.r.pick([0, 180]), 1.12, { room: q.id }, 0.4);
      if (item) return item;
    }
    return null;
  }

  // Rows of cubicles back to back, with aisles between.
  cubicles(q) {
    const across = Math.max(1, Math.floor((q.w - 1.6) / 2.9)), gap = (q.w - 1.2) / across;
    for (let i = 0; i < across; i++) for (const s of [-1, 1]) {
      const x = q.x + 0.6 + gap * (i + 0.5), z = q.z + q.d / 2 + s * Math.max(0.62, q.d / 2 - 1.95);
      const turn = s < 0 ? 180 : 0;
      const item = this.inside("cubicle", x, z, 2, 1, turn, 1.35, { room: q.id }, 0.25);
      if (item) this.chair({ ...item, z: item.z });
    }
  }

  hall(z, d, from, to) {
    for (let x = from + 1; x < to - 1; x += this.r.between(3.5, 7)) {
      const side = this.r.pick(["n", "s"]), q = { id: "", x: 0, z, w: this.plan.W, d };
      const [k, len, deep, h] = this.r.pick([["files", 1, 0.42, 1.3], ["plant", 0.42, 0.42, 0.4], ["bin", 0.32, 0.32, 0.6], ["cooler", 0.34, 0.34, 1.15], ["crates", 0.8, 0.42, 0.95], ["files", 1.4, 0.42, 1.3]]);
      this.put(k, q, side, x, len, deep, h);
    }
  }
}

// What blocks walking or sight, from the furniture. [kind, from the floor, to, sees through?]
const TABLETOP = new Set(["desk", "table", "bench"]);
// What the player can move. The headset puts things of its own in place of these boxes.
export const MOVES = new Set(["chair", "files", "cabinet", "crates", "bin", "plant", "cooler"]);

// Where the telephone stands on a desk, in the desk's own space.
export const phoneSpot = (it) => (it.k === "cubicle" ? [-0.78, 0.74, -0.2] : [-it.w / 2 + 0.19, it.h, -it.d / 2 + 0.23]);
// A spot in the space of an item, in that of the floor.
export function spotOf(it, [x, y, z]) {
  const a = (it.turn * Math.PI) / 180, c = Math.cos(a), s = Math.sin(a);
  return [it.x + x * c + z * s, y, it.z - x * s + z * c];
}
export function boxesOf(items) {
  const out = [];
  const box = (k, it, x0, z0, x1, z1, y0, y1, more) => {
    // Turns are by quarters for everything solid.
    const a = Math.round((((it.turn % 360) + 360) % 360) / 90), t = (x, z) => [[x, z], [z, -x], [-x, -z], [-z, x]][a];
    const [ax, az] = t(x0, z0), [bx, bz] = t(x1, z1), f = (v) => Math.round(v * 1000) / 1000;
    out.push({ k, b: [f(it.x + Math.min(ax, bx)), y0, f(it.z + Math.min(az, bz)), f(it.x + Math.max(ax, bx)), y1, f(it.z + Math.max(az, bz))], ...more });
  };
  for (const it of items) {
    const w = it.w / 2, d = it.d / 2;
    if (it.loose || it.k === "whiteboard") continue;
    if (it.k === "stalls") {
      const n = Math.round(it.w / 0.95);
      for (let i = 0; i <= n; i++) box("partition", it, -w + i * 0.95, -d, -w + i * 0.95 + 0.04, d, 0.12, 2, { solid: true });
      for (let i = 0; i < n; i++) {
        box("partition", it, -w + i * 0.95 + 0.04, d - 0.04, -w + i * 0.95 + 0.3, d, 0.12, 2, { solid: true });
        box("toilet", it, -w + i * 0.95 + 0.3, -d, -w + i * 0.95 + 0.7, -d + 0.62, 0, 0.42, { solid: true });
      }
      continue;
    }
    if (it.k === "cubicle") {
      // `d` is 1: a desk 0.7 deep, a wall behind it and one at its side.
      box("desk", it, -w + 0.05, -d + 0.06, w - 0.35, -d + 0.76, 0.68, 0.74, { solid: true });
      box("partition", it, -w, -d, w, -d + 0.06, 0, 1.35, { solid: true });
      box("partition", it, -w, -d, -w + 0.06, d, 0, 1.35, { solid: true });
    } else if (TABLETOP.has(it.k)) {
      box(it.k, it, -w, -d, w, d, it.h - 0.06, it.h, { solid: true });
      if (it.k === "desk") box("panel", it, -w, -d, w, -d + 0.04, 0.1, it.h - 0.06, {});
    } else {
      box(it.k, it, -w, -d, w, d, 0, it.k === "sofa" ? 0.8 : it.h, { solid: true, ...(MOVES.has(it.k) && { move: true }) });
    }
  }
  return out;
}
