// The floor plan: corridors, rooms and doorways.
//
// Two or three long corridors run east-west, joined by short ones, so there's always a
// way round for the guards and for the player. The blocks in between are cut into rooms.
// Metres; x runs east, z south, y up. A room is { id, x, z, w, d, row, ... }.

export const HEIGHT = 2.8, LINTEL = 2.1, HALF_WALL = 0.08, DOOR = 1.05, HALL = 2.4;

const round = (v) => Math.round(v * 20) / 20; // 5 cm steps

// Cuts a length into pieces between lo and hi.
function cut(r, from, to, lo, hi) {
  const total = to - from;
  const least = Math.ceil(total / hi - 1e-6), most = Math.max(least, Math.floor(total / lo + 1e-6));
  const n = least + r.int(most - least + 1);
  const shares = Array.from({ length: n }, () => r.between(1, 1.35)), sum = shares.reduce((a, b) => a + b);
  let at = from;
  return shares.map((s, i) => { const x = at; at = i === n - 1 ? to : round(at + (total * s) / sum); return [x, at - x]; });
}

// What the floors of a building have in common.
export function makeShell(r) {
  const zones = r.chance(0.35) ? 2 : 1; // blocks of rooms between corridors
  return { zones, W: round(zones === 2 ? r.between(20, 23) : r.between(25, 30)) };
}

export function makePlan(r, { zones, W }, number) {
  const halls = [], rooms = [], links = [];
  const top = round(r.between(4.3, 5.2));
  let z = top;
  halls.push({ z, d: HALL });
  z += HALL;
  const mids = [];
  for (let i = 0; i < zones; i++) {
    const d = round(r.between(5.4, zones === 2 ? 6 : 7.2));
    mids.push({ z, d });
    z += d;
    halls.push({ z, d: HALL });
    z += HALL;
  }
  const bottom = round(r.between(4.6, 5.4)), D = round(z + bottom);

  const add = (row, x, rz, w, d) => rooms.push({ x: round(x), z: round(rz), w: round(w), d: round(d), row, doors: [] });
  for (const [x, w] of cut(r, 0, W, 4.2, 6.6)) add(0, x, 0, w, top);
  mids.forEach((m, i) => {
    // The short corridors: one near each end, or right at it, and perhaps one between.
    const left = r.chance(0.5) ? 0 : round(r.between(4.4, 5.8));
    const right = r.chance(0.5) ? W - HALL : round(W - HALL - r.between(4.4, 5.8));
    const xs = [left, right];
    if (right - left > 15 || (right - left > 12.5 && r.chance(0.5))) xs.splice(1, 0, round((left + right) / 2 + r.between(-1, 1)));
    for (const x of xs) links.push({ x, z: m.z, d: m.d, w: HALL, zone: i });
    let from = 0;
    for (const x of [...xs, W]) {
      const w = x - from;
      if (w > 1) {
        const one = w > 9 && r.chance(0.6) && !rooms.some((q) => q.open);
        if (one) { add(i + 1, from, m.z, w, m.d); rooms.at(-1).open = true; } else for (const [rx, rw] of cut(r, from, x, 4.2, 6.8)) add(i + 1, rx, m.z, rw, m.d);
      }
      from = x + HALL;
    }
  });
  for (const [x, w] of cut(r, 0, W, 4.6, 7.4)) add(zones + 1, x, D - bottom, w, bottom);
  rooms.forEach((q, i) => { q.id = String(number * 100 + 1 + i); });
  return { W, D, halls, links, rooms, zones };
}

// The corridors a room touches: { side: "n" | "s", hall }.
export const sidesOf = (plan, q) => [
  ...(q.row > 0 ? [{ side: "n", z: q.z, hall: plan.halls[q.row - 1] }] : []),
  ...(q.row <= plan.zones ? [{ side: "s", z: q.z + q.d, hall: plan.halls[q.row] }] : []),
];

// A doorway, in a wall that runs along x (axis "x") or z.
export function addDoors(r, plan, { locked, start, lobby }) {
  const doors = [];
  const door = (a, b, axis, x, z, w = DOOR) => {
    const d = { x: round(x), z: round(z), w, axis, rooms: [a.id, ...(b ? [b.id] : [])] };
    doors.push(d);
    a.doors.push(d);
    b?.doors.push(d);
    return d;
  };
  for (const q of plan.rooms) {
    const sides = r.shuffle(sidesOf(plan, q));
    if (q.open) {
      for (const s of sides) for (const t of [0.22, 0.78]) if (doors.filter((d) => d.rooms[0] === q.id).length < 3) door(q, null, "x", q.x + q.w * (t + r.between(-0.08, 0.08)), s.z, 1.5);
    } else {
      // The door is near a corner more often than not, which leaves walls to use.
      const at = r.chance(0.7) ? r.pick([1.15, q.w - 1.15]) : r.between(1.2, q.w - 1.2);
      door(q, null, "x", q.x + at, sides[0].z, q === lobby ? 1.8 : DOOR);
      if (sides.length > 1 && !locked.has(q) && r.chance(0.35)) door(q, null, "x", q.x + r.between(1.2, q.w - 1.2), sides[1].z);
    }
  }
  // Some rooms also lead into the next one: a way round for someone who's careful.
  for (const a of plan.rooms) {
    const b = plan.rooms.find((q) => q.row === a.row && Math.abs(q.x - a.x - a.w) < 0.01);
    if (!b || [a, b].some((q) => locked.has(q) || q === start) || !r.chance(0.45)) continue;
    door(a, b, "z", b.x, a.z + r.between(1.2, a.d - 1.2));
  }
  return doors;
}
