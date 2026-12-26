// Puts one floor together: plan, locks, patrols, furniture, and where everything is.
// makeFloor() gives a floor that verify.js has proved: it can be won, unseen.
//
// makeBuilding() stacks up to three. The player starts in a locked room on the top floor and
// leaves by a stairwell; it comes out on the same side of the floor below, whose own stairs
// down are on the opposite side; and floor 1 has the way out.
import { randomFrom } from "./random.js";
import { makeShell, makePlan, addDoors, HEIGHT, LINTEL, HALF_WALL as T } from "./plan.js";
import { makeLocks } from "./locks.js";
import { makePatrols, lanes } from "./guards.js";
import { Furnisher, boxesOf, onWall, phoneSpot, spotOf, TURNS } from "./furnish.js";
import { verify } from "./verify.js";

const r3 = (v) => Math.round(v * 1000) / 1000;
const ROOM_NAMES = ["Office", "Records", "Break room", "Office", "Meeting room", "Workshop", "Copy room", "Office", "Archive", "Office"];
const TOPS = new Set(["desk", "table", "bench", "counter"]);

// Patrols on every floor. A game uses only the first so many; whoever can pass them all
// unseen can pass fewer.
export const GUARDS = 4;
const STAIR_DOOR = 1.05;

export function makeBuilding(seed, count = 3) {
  for (let i = 0; i < 20; i++) {
    const from = (seed + i * 104729) >>> 0, shell = makeShell(randomFrom(from ^ 0x2545f491)), floors = [];
    try {
      for (let number = count; number > 0; number--) {
        const above = floors.at(-1)?.doors.find((d) => d.id === "exit");
        floors.push(makeFloor((from + number * 1009) >>> 0, { number, shell, arrive: above && { x: above.x, out: above.out } }));
      }
      return { seed, floors };
    } catch (err) { if (!(err instanceof NoFloor)) throw err; }
  }
  throw new NoFloor(seed); // never seen
}

export class NoFloor extends Error {}

export function makeFloor(seed, options) {
  for (let i = 0; i < 600; i++) {
    const floor = tryFloor((seed + i * 7919) >>> 0, options);
    if (floor.problem) continue;
    const proof = verify(floor);
    if (!proof.problem) return Object.assign(floor, { proof });
  }
  throw new NoFloor(seed);
}

// One attempt. Gives { problem } if something didn't fit.
export function tryFloor(seed, { number = 3, shell, arrive } = {}) {
  const r = randomFrom(seed);
  const plan = makePlan(r, shell ?? makeShell(r), number);
  const locks = makeLocks(r, plan, arrive);
  if (!locks) return { problem: "locks" };
  const { start, lobby, gates, things } = locks;
  const restroom = nameRooms(r, plan, locks, arrive);
  const doors = addDoors(r, plan, locks);
  const guards = makePatrols(r, plan, locks, GUARDS);
  if (guards.length < GUARDS) return { problem: "guards" };
  const f = new Furnisher(r, plan, doors, lanes(guards));

  // The way out, in the lobby's outside wall.
  const out = lobby.row === 0 ? "n" : "s";
  const exit = { id: "exit", x: r3(lobby.x + (r.chance(0.5) ? 1.5 : lobby.w - 1.5)), z: r3(out === "n" ? lobby.z : lobby.z + lobby.d), w: number > 1 ? STAIR_DOOR : 1.5, axis: "x", rooms: [lobby.id], out };
  doors.push(exit);
  f.keep.push([exit.x - 0.9, exit.z - 1.4, exit.x + 0.9, exit.z + 1.4]);
  const stairs = {};
  if (number > 1) stairs.down = { x: exit.x, z: exit.z, out };
  // And the way in from the stairs above.
  if (arrive) {
    const entry = { id: "entry", x: arrive.x, z: r3(arrive.out === "n" ? start.z : start.z + start.d), w: STAIR_DOOR, axis: "x", rooms: [start.id], out: arrive.out };
    doors.push(entry);
    f.keep.push([entry.x - 0.9, entry.z - 1.4, entry.x + 0.9, entry.z + 1.4]);
    stairs.up = { x: entry.x, z: entry.z, out: entry.out };
  }

  const gadgets = [];
  let failed = false;
  const put = (type, q, width, y, more, where) => {
    const spot = f.gadget(q, width, where);
    if (!spot) { failed = true; return null; }
    const g = { type, room: q.id, at: [spot.x, y, spot.z].map(r3), turn: spot.turn, ...more };
    gadgets.push(g);
    return g;
  };
  // Beside a door, on the side one comes from.
  const beside = (type, door, from, y, more) => {
    const inside = from.z + (from.d ?? 0) / 2 > door.z ? "n" : "s"; // the wall it hangs on, seen from there
    const order = [1, -1].sort((a, b) => clear(b) - clear(a));
    function clear(s) { // metres to the next door or corner on that side
      const at = door.x + s * (door.w / 2 + 0.32);
      return Math.min(at - 0.2, plan.W - at - 0.2, ...doors.filter((d) => d !== door && d.axis === "x" && Math.abs(d.z - door.z) < 0.1).map((d) => Math.abs(d.x - at) - d.w / 2), ...(from.id ? [at - from.x, from.x + from.w - at] : []));
    }
    if (clear(order[0]) < 0.25) { failed = true; return; }
    const x = door.x + order[0] * (door.w / 2 + 0.32), z = door.z + (inside === "n" ? T : -T);
    f.keep.push([x - 0.35, Math.min(z, z + (inside === "n" ? 0.9 : -0.9)), x + 0.35, Math.max(z, z + (inside === "n" ? 0.9 : -0.9))]);
    f.wallTaken.push([x - 0.3, z - 0.1, x + 0.3, z + 0.1]);
    gadgets.push({ type, room: from.id ?? "", at: [x, y, z].map(r3), turn: TURNS[inside], ...more });
  };

  // The locked room: a fuse panel gives its keypad power, and four signs hide the code.
  if (!arrive) {
    const cell = start.doors[0];
    Object.assign(cell, { id: "cell", lock: "code" });
    beside("keypad", cell, start, 1.3, { door: "cell", step: "door", needs: ["power"], signs: 4 });
    put("panel", start, 0.7, 1.35, { step: "power" });
    for (let n = 1; n <= 4; n++) put("sign", start, 0.46, 1.62, { of: "cell", n });
  }

  // The other locks. What opens a gate is inside a room that can be reached by then.
  const steps = arrive ? [] : [{ id: "power", needs: [] }, { id: "door", needs: ["power"] }];
  gates.forEach((g, i) => {
    const door = g.room.doors[0], id = `gate${i + 1}`, hall = { z: door.z < g.room.z + 1 ? -1e3 : 1e3 };
    g.id = id;
    Object.assign(door, { id, lock: g.kind, ...(g.color && { color: g.color }) });
    if (g.kind === "code") beside("keypad", door, hall, 1.3, { door: id, step: id, needs: arrive ? [] : ["door"], signs: 3, label: g.room.id });
    if (g.kind === "card") beside("reader", door, hall, 1.2, { door: id, step: id, color: g.color, needs: [`card-${g.color}`], label: g.room.id });
    if (g.kind === "fuse") beside("lamp", door, hall, 1.5, { door: id, label: g.room.id });
  });
  const alarm = things.find((t) => t.type === "alarm");
  put("alarm", alarm.room, 0.7, 1.35, { step: "alarm" });
  for (const t of things) {
    if (t.type === "fuse") put("panel", t.room, 0.7, 1.35, { door: t.gate.id, step: t.gate.id, label: t.gate.room.id });
    if (t.type === "sign") put("sign", t.room, 0.46, 1.62, { of: t.gate.id, n: t.n + 1, label: t.gate.room.id });
  }
  // The exit's reader, beside the door on the inside.
  beside("reader", exit, lobby, 1.2, { door: "exit", step: "open", color: "exit", needs: ["card-exit", "alarm"], label: "Exit" });
  if (failed) return { problem: "gadgets" };

  // Someone else is held here, tied to a chair: behind a lock more often than not.
  const held = [...r.shuffle(gates.map((g) => g.room)), ...r.shuffle(plan.rooms.filter((q) => !locks.locked.has(q) && !q.open && q !== lobby && q !== start && q !== restroom))];
  if (r.chance(0.3)) held.reverse();
  let captive = null;
  for (const q of held) for (let i = 0; i < 12 && !captive; i++) {
    const turn = r.pick([0, 90, 180, -90]), it = f.inside("captive", r.between(q.x + 1, q.x + q.w - 1), r.between(q.z + 1, q.z + q.d - 1), 0.56, 0.56, turn, 0.5, { room: q.id }, 0.45);
    if (it) { captive = { room: q.id, at: [r3(it.x), 0, r3(it.z)], turn }; f.keep.push([it.x - 0.8, it.z - 0.8, it.x + 0.8, it.z + 0.8]); }
  }
  if (!captive) return { problem: "captive" };
  for (const g of guards) if (g.post?.sits) f.items.push({ k: "seat", x: g.path[0][0], z: g.path[0][1], w: 0.5, d: 0.5, turn: g.post.turn + 180, h: 0.5 });

  for (const q of r.shuffle(plan.rooms)) f.room(q);
  for (const h of plan.halls) f.hall(h.z, h.d, 0, plan.W);
  // Keycards lie on something, near its front edge.
  for (const t of things.filter((t) => t.type === "card")) {
    const top = r.shuffle(f.items.filter((i) => i.room === t.room.id && TOPS.has(i.k)))[0] ?? f.against("bench", t.room, 1.1, 0.55, 0.78);
    if (!top) return { problem: "card" };
    const a = (top.turn * Math.PI) / 180, side = r.between(-0.3, 0.3) * top.w, front = top.d / 2 - 0.13;
    top.card = true;
    gadgets.push({ type: "card", room: t.room.id, color: t.color, step: `card-${t.color}`, turn: top.turn, at: [top.x + side * Math.cos(a) + front * Math.sin(a), top.h + 0.004, top.z - side * Math.sin(a) + front * Math.cos(a)].map(r3) });
  }
  // On a lower floor one wakes up on the landing of the stairs; `begin` is just inside.
  const inward = arrive?.out === "n" ? 1 : -1;
  const spawn = arrive ? { at: [arrive.x, 0, r3(stairs.up.z - inward * 0.9)], turn: inward > 0 ? 180 : 0 } : spawnIn(f, start);
  if (!spawn) return { problem: "spawn" };
  const begin = arrive ? [arrive.x, 0, r3(stairs.up.z + inward * 0.9)] : spawn.at;

  // Only what can't be otherwise. Which doors come first is the building's business: a
  // guessed code opens a door early, and that must count too.
  for (const g of gates) {
    if (g.kind === "card") steps.push({ id: `card-${g.color}`, needs: [] });
    steps.push({ id: g.id, needs: g.kind === "card" ? [`card-${g.color}`] : [] });
  }
  steps.push({ id: "alarm", needs: [] }, { id: "card-exit", needs: [] });
  steps.push({ id: "exit", needs: ["card-exit", "alarm"] });

  // Telephones on some desks, and one computer that somebody forgot to lock away.
  const phones = [], computers = [];
  const desks = r.shuffle(f.items.filter((i) => i.k === "desk" && i.room !== start.id)), open = (i) => !plan.rooms.some((q) => q.id === i.room && locks.locked.has(q));
  const pc = desks.find((i) => open(i) && !i.card) ?? desks.find((i) => !i.card);
  if (pc) { pc.pc = true; computers.push({ id: "pc1", room: pc.room, at: [pc.x, pc.h, pc.z].map(r3), turn: pc.turn, w: pc.w, d: pc.d }); }
  for (const it of f.items) if ((it.k === "desk" || it.k === "cubicle") && it.room !== start.id && !phones.some((p) => p.room === it.room)) {
    it.phone = true;
    phones.push({ id: `phone${phones.length + 1}`, room: it.room, at: spotOf(it, phoneSpot(it)).map(r3), turn: it.turn });
  }
  const basin = f.items.find((i) => i.k === "sinks") ?? f.items.find((i) => i.k === "stalls");
  const wash = basin ? spotOf(basin, [0, 0, basin.d / 2 + 0.5]) : [restroom.x + restroom.w / 2, 0, restroom.z + restroom.d / 2];

  windows(r, plan, f);
  const items = f.items.map((i) => ({ ...i, x: r3(i.x), z: r3(i.z), w: r3(i.w), d: r3(i.d), turn: Math.round(i.turn) }));
  return {
    seed, number, stairs, begin, size: [plan.W, plan.D], height: HEIGHT, doorHeight: LINTEL, spawn,
    rooms: plan.rooms.map((q) => ({ id: q.id, name: q.name, r: [q.x, q.z, q.w, q.d].map(r3) })),
    halls: [...plan.halls.map((h) => [0, h.z, plan.W, h.d]), ...plan.links.map((l) => [l.x, l.z, l.w, l.d])].map((h) => h.map(r3)),
    captive, phones, computers, restroom: { room: restroom.id, at: [wash[0], 0, wash[2]].map(r3), turn: basin ? basin.turn : 0 },
    doors, guards, gadgets, steps, items, boxes: [...walls(plan, doors), ...boxesOf(items)],
  };
}

// Returns the restroom, which is never locked: guards need it too.
function nameRooms(r, plan, { start, lobby, things, locked }, arrive) {
  const names = r.shuffle(ROOM_NAMES), alarm = things.find((t) => t.type === "alarm").room;
  const free = r.shuffle(plan.rooms.filter((q) => !locked.has(q) && q !== lobby && q !== alarm && !q.open)), used = new Set(things.map((t) => t.room));
  const restroom = free.find((q) => !used.has(q)) ?? free.find((q) => !things.some((t) => t.type === "card" && t.room === q)) ?? free[0];
  for (const q of plan.rooms) q.name = q === restroom ? "Restroom" : q === start ? (arrive ? "Stair hall" : "Storage") : q === lobby ? "Lobby" : q.open ? "Open office" : q === alarm ? "Server room" : names.pop() ?? "Office";
  return restroom;
}

// Every wall once, although two rooms share it, with the doorways cut out.
function walls(plan, doors) {
  const lines = new Map();
  const line = (axis, at, from, to) => {
    const key = `${axis}${Math.round(at * 100)}`;
    if (!lines.has(key)) lines.set(key, { axis, at, parts: [] });
    lines.get(key).parts.push([from, to]);
  };
  for (const { x, z, w, d } of [...plan.rooms, { x: 0, z: 0, w: plan.W, d: plan.D }]) {
    line("x", z, x, x + w); line("x", z + d, x, x + w); line("z", x, z, z + d); line("z", x + w, z, z + d);
  }
  const out = [];
  for (const { axis, at, parts } of lines.values()) {
    parts.sort((a, b) => a[0] - b[0]);
    const whole = [];
    for (const [a, b] of parts) if (whole.length && a <= whole.at(-1)[1] + 0.06) whole.at(-1)[1] = Math.max(whole.at(-1)[1], b); else whole.push([a, b]);
    const put = (k, a, b, y0, y1) => out.push({ k, b: (axis === "x" ? [a, y0, at - T, b, y1, at + T] : [at - T, y0, a, at + T, y1, b]).map(r3), ...(k === "wall" && { solid: true }) });
    for (const [a, b] of whole) {
      let from = a - T;
      const gaps = doors.filter((d) => d.axis === axis && Math.abs((axis === "x" ? d.z : d.x) - at) < 0.05).map((d) => [axis === "x" ? d.x : d.z, d.w]).filter(([m]) => m > a && m < b).sort((p, q) => p[0] - q[0]);
      for (const [mid, w] of gaps) {
        put("wall", from, mid - w / 2, 0, HEIGHT);
        put("lintel", mid - w / 2, mid + w / 2, LINTEL, HEIGHT);
        from = mid + w / 2;
      }
      put("wall", from, b + T, 0, HEIGHT);
    }
  }
  return out;
}

function windows(r, plan, f) {
  for (const q of plan.rooms) {
    const sides = [q.z === 0 && "n", Math.abs(q.z + q.d - plan.D) < 0.01 && "s", q.x === 0 && "w", Math.abs(q.x + q.w - plan.W) < 0.01 && "e"].filter(Boolean);
    for (const side of sides) for (let i = 0, n = 0; i < 12 && n < 2; i++) {
      const len = side === "n" || side === "s" ? q.w : q.d, at = r.between(1, len - 1), p = onWall(q, side, at), x = side === "n" || side === "s";
      const rect = x ? [p.x - 0.75, p.z - 0.6, p.x + 0.75, p.z + 0.6] : [p.x - 0.6, p.z - 0.75, p.x + 0.6, p.z + 0.75];
      const high = f.items.some((it) => it.h > 0.95 && Math.abs(it.x - p.x) < it.w / 2 + 0.8 && Math.abs(it.z - p.z) < it.w / 2 + 0.8);
      const hit = (k) => rect[0] < k[2] && rect[2] > k[0] && rect[1] < k[3] && rect[3] > k[1];
      if (high || f.wallTaken.some(hit) || f.nearDoor(rect)) continue;
      f.wallTaken.push(rect);
      f.items.push({ k: "window", room: q.id, x: p.x, z: p.z, w: 1.5, d: 0.02, turn: TURNS[side], h: 0, loose: true });
      n++;
    }
  }
}

// Where the player wakes up: the emptiest spot, looking at the door.
function spawnIn(f, q) {
  let best = null, most = 0.35;
  for (let x = q.x + 0.7; x < q.x + q.w - 0.6; x += 0.2) for (let z = q.z + 0.7; z < q.z + q.d - 0.6; z += 0.2) {
    const room = Math.min(x - q.x, q.x + q.w - x, z - q.z, q.z + q.d - z, ...f.taken.map(([a, b, c, d]) => Math.hypot(x - Math.min(Math.max(x, a), c), z - Math.min(Math.max(z, b), d))));
    if (room > most) [best, most] = [[x, z], room];
  }
  if (!best) return null;
  const d = q.doors[0], turn = (Math.atan2(-(d.x - best[0]), -(d.z - best[1])) * 180) / Math.PI;
  return { at: [r3(best[0]), 0, r3(best[1])], turn: Math.round(turn) };
}
