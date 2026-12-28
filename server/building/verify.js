// Proves a floor, without knowing how it was made. Nothing here trusts locks.js:
//
//  1. Solve it: flood the walkable floor with the locked doors shut, use whatever can be
//     reached, open what that opens, and repeat, until the player is out.
//  2. Measure it: the way must be long, through many rooms, and partly back again.
//  3. Sneak it: play the patrols forward in time and search every place the player could
//     be at every moment. Each stop on the way must be reached without being seen, with
//     enough time to use what's there. Just walking the shortest way must get one caught.

const CELL = 0.35, SPEED = 1.25, DT = CELL / SPEED; // one step of the search
const BODY = 0.24, EYE = 1.62, SITS = 1.22, HEAD = 1.15, CHEST = 0.75;
const NARROW = (34 * Math.PI) / 180, WIDE = (70 * Math.PI) / 180, FAR = 10.2, CLOSE = 4.3; // a bit more than guard.gd sees
export const PARTS = 6; // of a step, for walking the patrols
const TURN = 3.4;
const SETTLED = 0.6; // seconds
export const bend = (a) => a - 2 * Math.PI * Math.round(a / (2 * Math.PI)); // any angle, to within half a turn
const USE = { panel: 14, keypad: 7, reader: 2, card: 2, sign: 4, alarm: 9 }; // seconds
export const LIMITS = { length: 75, rooms: 6, back: 0.15, seen: (guards) => Math.min(guards, 2), legSeconds: 150 };

// With `trace`, also gives the way it found: where to be at each step, and when doors open.
export function verify(floor, trace = false) {
  const world = new World(floor);
  const route = solve(floor, world);
  if (route.problem) return route;
  const length = route.legs.reduce((sum, l) => sum + l.path.length * CELL, 0);
  const rooms = new Set(route.legs.flatMap((l) => l.path.map((c) => world.roomAt(c)).filter(Boolean)));
  const been = new Set();
  let again = 0, total = 0;
  for (const l of route.legs) { for (const c of l.path) { total += 1; if (been.has(c)) again += 1; } for (const c of l.path) been.add(c); }
  const back = again / total;
  if (length < LIMITS.length) return { problem: "short" };
  if (rooms.size < LIMITS.rooms) return { problem: "few rooms" };
  if (back < LIMITS.back) return { problem: "no way back" };
  const patrols = floor.guards.map((g) => new Patrol(g));
  if (patrols.some((p) => p.legs().some(([a, b]) => !world.straight(a, b)))) return { problem: "patrol" };
  // A game may use only the first few patrols, and they must be in the way too.
  let seen = 0;
  for (let n = 1; n <= patrols.length; n++) if ((seen = stroll(world, patrols.slice(0, n), route.legs)) < LIMITS.seen(n)) return { problem: "easy" };
  const sneak = sneakThrough(world, patrols, route.legs, trace);
  if (sneak.problem) return sneak;
  return { length: Math.round(length), rooms: rooms.size, back: Math.round(back * 100) / 100, seen, seconds: Math.round(sneak.seconds), stops: route.legs.map((l) => l.name), ...(trace && { dt: DT, walk: sneak.walk, opens: sneak.opens }) };
}

const dist2 = (x, z, [x0, , z0, x1, , z1]) => (x - Math.min(Math.max(x, x0), x1)) ** 2 + (z - Math.min(Math.max(z, z0), z1)) ** 2;

// True if the line from a to b goes through the box.
export function crosses(b, ax, ay, az, bx, by, bz) {
  let t0 = 0, t1 = 1;
  for (let i = 0; i < 3; i++) {
    const o = i === 0 ? ax : i === 1 ? ay : az, d = (i === 0 ? bx : i === 1 ? by : bz) - o;
    if (Math.abs(d) < 1e-9) { if (o < b[i] || o > b[i + 3]) return false; continue; }
    let n = (b[i] - o) / d, f = (b[i + 3] - o) / d;
    if (n > f) [n, f] = [f, n];
    if (n > t0) t0 = n;
    if (f < t1) t1 = f;
    if (t0 > t1) return false;
  }
  return true;
}

class World {
  constructor(floor) {
    this.floor = floor;
    const [W, D] = floor.size;
    this.nx = Math.ceil(W / CELL) + 1;
    this.oz = -4 * CELL; // a bit of the street, on both sides
    this.nz = Math.ceil(D / CELL) + 9;
    this.solid = floor.boxes.filter((b) => b.solid && b.b[1] < 1.5).map((b) => b.b);
    this.opaque = floor.boxes.filter((b) => b.solid || b.k === "lintel" || b.k === "panel").map((b) => b.b);
    this.base = new Uint8Array(this.nx * this.nz); // 1 where a person fits
    for (let c = 0; c < this.base.length; c++) {
      const [x, z] = this.at(c);
      const street = z < 0 || z > D, out = floor.doors.find((d) => d.id === "exit");
      if (street && (Math.abs(x - out.x) > 1.2 || (out.out === "n") !== (z < 0))) continue;
      this.base[c] = this.solid.every((b) => dist2(x, z, b) >= BODY * BODY) ? 1 : 0;
    }
    this.shut = new Map(); // door id -> its box
    for (const d of floor.doors) if (d.id) this.shut.set(d.id, [d.x - d.w / 2, 0, d.z - 0.06, d.x + d.w / 2, floor.doorHeight, d.z + 0.06]);
  }

  at(c) { return [(c % this.nx) * CELL, this.oz + Math.floor(c / this.nx) * CELL]; }
  cell(x, z) { return Math.round((z - this.oz) / CELL) * this.nx + Math.round(x / CELL); }

  roomAt(c) {
    const [x, z] = this.at(c);
    return this.floor.rooms.find(({ r }) => x > r[0] && x < r[0] + r[2] && z > r[1] && z < r[1] + r[3])?.id;
  }

  // The floor as it is with some doors shut.
  open(shut) {
    const free = this.base.slice();
    for (const b of shut) for (let c = 0; c < free.length; c++) if (free[c]) { const [x, z] = this.at(c); if (dist2(x, z, b) < BODY * BODY) free[c] = 0; }
    return free;
  }

  neighbours(c) {
    const x = c % this.nx, out = [];
    if (x > 0) out.push(c - 1);
    if (x < this.nx - 1) out.push(c + 1);
    if (c >= this.nx) out.push(c - this.nx);
    if (c < this.base.length - this.nx) out.push(c + this.nx);
    return out;
  }

  // Steps to every reachable cell.
  flood(free, from) {
    const steps = new Int32Array(free.length).fill(-1), todo = [from];
    steps[from] = 0;
    for (let i = 0; i < todo.length; i++) for (const n of this.neighbours(todo[i])) if (free[n] && steps[n] < 0) { steps[n] = steps[todo[i]] + 1; todo.push(n); }
    return steps;
  }

  path(steps, to) {
    const out = [to];
    while (steps[out[0]] > 0) out.unshift(this.neighbours(out[0]).find((n) => steps[n] === steps[out[0]] - 1));
    return out;
  }

  sees(ax, ay, az, bx, by, bz, shut) {
    for (const b of this.opaque) if (crosses(b, ax, ay, az, bx, by, bz)) return false;
    for (const b of shut) if (crosses(b, ax, ay, az, bx, by, bz)) return false;
    return true;
  }

  straight([ax, az], [bx, bz]) {
    const n = Math.ceil(Math.hypot(bx - ax, bz - az) / 0.05);
    for (let i = 0; i <= n; i++) { const x = ax + ((bx - ax) * i) / n, z = az + ((bz - az) * i) / n; if (this.solid.some((b) => dist2(x, z, b) < 0.31 ** 2)) return false; }
    return true;
  }
}

// Uses the nearest useful thing again and again, until it can walk out.
function solve(floor, world) {
  const shut = new Map(world.shut), have = new Set(), read = new Set(), legs = [];
  let here = world.cell(floor.begin[0], floor.begin[2]);
  if (!world.base[here]) here = [...world.neighbours(here)].find((c) => world.base[c]);
  if (here === undefined) return { problem: "spawn" };
  const left = new Set(floor.gadgets.filter((g) => g.type !== "lamp"));
  const street = floor.doors.find((d) => d.id === "exit");
  const goal = world.cell(street.x, street.z + (street.out === "n" ? -1 : 1) * 0.9);
  for (;;) {
    const boxes = [...shut.values()], steps = world.flood(world.open(boxes), here);
    if (steps[goal] >= 0) {
      if (!have.has("card-exit") || !have.has("alarm")) return { problem: "a way round" };
      legs.push({ name: "exit", path: world.path(steps, goal), shut: boxes, use: 0 });
      return { legs };
    }
    let best = null;
    for (const g of left) {
      if (g.type === "keypad" && [...left].some((s) => s.type === "sign" && s.of === g.door)) continue;
      if (!(g.needs ?? []).every((n) => have.has(n))) continue;
      const c = standBy(world, steps, g, boxes);
      if (c >= 0 && (!best || steps[c] < steps[best.c])) best = { g, c };
    }
    if (!best) return { problem: "stuck", left: [...left].map((g) => `${g.type} ${g.room} ${g.step ?? g.of ?? ""}`), at: legs.length };
    const { g, c } = best;
    left.delete(g);
    legs.push({ name: g.step ?? `sign ${g.label ?? ""}`.trim(), opens: g.type === "sign" ? undefined : g.door, path: world.path(steps, c), shut: boxes, use: USE[g.type] });
    here = c;
    if (g.step) have.add(g.step);
    if (g.door && g.type !== "sign") shut.delete(g.door);
  }
}

// The nearest place to use a thing from: an arm's length off, in sight of it.
function standBy(world, steps, g, shut) {
  const [x, y, z] = g.at, a = (g.turn * Math.PI) / 180, nx = Math.sin(a), nz = Math.cos(a);
  let best = -1;
  for (let i = -3; i <= 3; i++) for (let j = -3; j <= 3; j++) {
    const c = world.cell(x + nx * 0.5 + i * CELL * 0.99, z + nz * 0.5 + j * CELL * 0.99);
    if (!(steps[c] >= 0) || (best >= 0 && steps[c] >= steps[best])) continue;
    const [px, pz] = world.at(c), front = (px - x) * nx + (pz - z) * nz;
    if (Math.hypot(px - x, pz - z) > 0.85 || (g.type !== "card" && front < 0.2)) continue;
    if (world.sees(px, 1.4, pz, x + nx * 0.06, y + 0.06, z + nz * 0.06, shut)) best = c;
  }
  return best;
}

// Walks as quest/scripts/guard.gd does: along the path, waiting at every corner.
export class Patrol {
  constructor(g) { Object.assign(this, { g }); this.moments = []; this.reset(); }

  reset() {
    const { path, start } = this.g;
    [this.x, this.z] = path[start];
    this.next = (start + 1) % path.length;
    this.step = 1;
    if (!this.g.loop && start === path.length - 1) { this.next = start - 1; this.step = -1; }
    this.left = 0;
    this.time = 0;
    this.facing = this.g.post ? this.watch() : this.toward();
  }

  legs() { if (this.g.post) return []; const { path, loop } = this.g; return path.map((a, i) => [a, path[(i + 1) % path.length]]).slice(0, loop ? undefined : -1); }
  toward() { const [x, z] = this.g.path[this.next]; return Math.atan2(-(x - this.x), -(z - this.z)); }

  turn(want, by) {
    let d = bend(want - this.facing);
    if (d < 0.05 - Math.PI) d += 2 * Math.PI; // about-turns always go the same way
    this.facing += Math.sign(d) * Math.min(Math.abs(d), by);
    return Math.abs(d) - by;
  }

  // Someone at a post looks from side to side, and may nod off now and then.
  watch() { const { turn, sweep, every } = this.g.post; return ((turn + sweep * Math.sin((this.time / every) * 2 * Math.PI)) * Math.PI) / 180; }
  // Only a sleep that has begun a moment ago and doesn't end right now: the player moves during
  // a step of the search, and nobody can time it to the instant.
  asleep() { const { awake, asleep } = this.g.post ?? {}, t = this.time % (awake + asleep); return !!asleep && t > awake + SETTLED && t < awake + asleep - SETTLED; }

  update(dt) {
    if (this.g.post) { this.time += dt; this.facing = this.watch(); return; }
    const { path, loop, speed, wait } = this.g;
    if (this.left > 0) { this.left -= dt; this.turn(this.toward(), TURN * dt * 0.7); return; }
    const [x, z] = path[this.next], off = Math.hypot(x - this.x, z - this.z);
    if (off < 0.06) {
      this.left = wait;
      if (loop) this.next = (this.next + 1) % path.length;
      else { if (this.next + this.step < 0 || this.next + this.step >= path.length) this.step = -this.step; this.next += this.step; }
      return;
    }
    if (this.turn(this.toward(), TURN * dt) < 0.6) { const by = Math.min(speed * dt, off); this.x += ((x - this.x) / off) * by; this.z += ((z - this.z) / off) * by; }
  }

  // Where it is and looks after n steps of the search, and how high its eyes are; 0 is asleep.
  moment(n) {
    while (this.moments.length <= n) {
      this.moments.push([this.x, this.z, this.facing, this.asleep() ? 0 : this.g.post?.sits ? SITS : EYE]);
      for (let i = 0; i < PARTS; i++) this.update(DT / PARTS);
    }
    return this.moments[n];
  }
}

// How dangerous a cell is: 1 if a guard at that moment sees someone crouching there.
function seenFrom(world, [gx, gz, facing, eye], c, shut) {
  if (!eye) return false;
  const [x, z] = world.at(c), dx = x - gx, dz = z - gz, d = Math.hypot(dx, dz);
  if (d > FAR) return false;
  if (d < 1.1) return true;
  const a = Math.abs(bend(Math.atan2(-dx, -dz) - facing));
  if (a > (d < CLOSE ? WIDE : NARROW)) return false;
  return world.sees(gx, eye, gz, x, HEAD, z, shut) || world.sees(gx, eye, gz, x, CHEST, z, shut);
}

// Walks the whole route without looking, and counts how often someone notices.
function stroll(world, patrols, legs) {
  let n = 0, times = 0, was = false;
  for (const l of legs) {
    for (const c of l.path) {
      const now = patrols.some((p) => seenFrom(world, p.moment(n), c, l.shut));
      if (now && !was) times += 1;
      was = now;
      n += 1;
    }
    n += Math.round(l.use / DT);
  }
  return times;
}

// Every place the player can be at each moment without having been seen.
function sneakThrough(world, patrols, legs, trace) {
  const walk = [], opens = [];
  let n = 0;
  for (const l of legs) {
    const free = world.open(l.shut), last = l.path.at(-1), most = n + Math.round(LIMITS.legSeconds / DT), use = Math.round(l.use / DT);
    const known = new Map();
    const danger = (step, c) => {
      const key = step * free.length + c;
      let v = known.get(key);
      if (v === undefined) known.set(key, v = patrols.some((p) => seenFrom(world, p.moment(step), c, l.shut)));
      return v;
    };
    let now = [l.path[0]], safe = -1, done = false;
    const came = []; // for each step, where each cell was come to from
    for (; n < most && now.length; n++) {
      const there = now.includes(last);
      if (there) { if (safe < 0) safe = n; if (n - safe >= use) { done = true; break; } } else safe = -1;
      const next = new Set(now), from = trace ? new Int32Array(free.length).fill(-1) : null;
      if (from) for (const c of now) from[c] = c;
      for (const c of now) for (const m of world.neighbours(c)) if (free[m]) { next.add(m); if (from?.[m] === -1) from[m] = c; }
      if (from) came.push(from);
      now = [...next].filter((c) => !danger(n + 1, c));
    }
    if (!done) return { problem: "caught", at: l.name };
    if (trace) {
      const way = [last];
      for (let i = came.length - 1; i >= 0; i--) way.unshift(came[i][way[0]]);
      walk.push(...way.slice(walk.length ? 1 : 0).map((c) => world.at(c)));
      if (l.opens) opens.push([walk.length - 1, l.opens]);
    }
  }
  return { seconds: n * DT, walk, opens };
}
