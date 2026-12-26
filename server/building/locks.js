// What's locked, and where each key is.
//
// The rule that makes every game winnable: rooms are locked one after another, and the
// key to each is only ever put somewhere that can be reached by then. To make the way
// long, each key is behind the lock before it, or spread over rooms on the way.
//
// Kinds of lock: "card" (a colored keycard), "fuse" (a fuse panel in another room) and
// "code" (a keypad; the digits are on signs in several rooms).

export const CARDS = ["blue", "green", "yellow", "purple"];
const middle = (q) => [q.x + q.w / 2, q.z + q.d / 2];
const apart = (a, b) => { const [ax, az] = middle(a), [bx, bz] = middle(b); return Math.abs(ax - bx) + Math.abs(az - bz); };

// `arrive` is where the stairs from the floor above come in: { x, out }, or nothing on the
// top floor, where the player starts in a locked room.
export function makeLocks(r, plan, arrive) {
  const last = plan.zones + 1;
  const ends = (arrive ? arrive.out === "n" : r.chance(0.5)) ? [0, last] : [last, 0];
  const row = (n) => plan.rooms.filter((q) => q.row === n);
  // Start at one side of the building, and leave from the other.
  const start = arrive ? row(ends[0]).find((q) => arrive.x > q.x + 1 && arrive.x < q.x + q.w - 1) : r.pick(row(ends[0]).filter((q) => q.w * q.d < 34).sort((a, b) => Math.min(a.x, plan.W - a.x - a.w) - Math.min(b.x, plan.W - b.x - b.w)).slice(0, 2));
  if (!start) return null;
  const lobby = r.pick(row(ends[1]).filter((q) => q.w >= 5).sort((a, b) => apart(start, b) - apart(start, a)).slice(0, 2));
  if (!lobby) return null;

  const free = plan.rooms.filter((q) => q !== start && q !== lobby && !q.open);
  const count = Math.min(4, Math.max(3, Math.floor(free.length / 3)));
  // Of many random orders, take one in which each locked room is far from the last.
  let best = null, most = -1;
  for (let i = 0; i < 60; i++) {
    const gates = r.shuffle(free).slice(0, count);
    if (gates.some((a) => gates.some((b) => a !== b && a.row === b.row && apart(a, b) < 7))) continue;
    const route = [start, ...gates, lobby];
    const far = route.slice(1).reduce((sum, q, j) => sum + apart(route[j], q), 0) * r.between(0.8, 1);
    if (far > most) [best, most] = [gates, far];
  }
  if (!best) return null;
  const others = r.shuffle(free.filter((q) => !best.includes(q)));
  if (others.length < 4) return null;

  const colors = r.shuffle(CARDS);
  const kinds = r.shuffle(["card", "fuse", "code"]);
  if (count > 3) kinds.splice(1 + r.int(3), 0, "card");
  const things = []; // { type, room, for }
  const gates = best.map((room, i) => {
    const before = i === 0 ? others[0] : best[i - 1]; // where its key is, or part of it
    const gate = { room, kind: kinds[i], after: i };
    if (gate.kind === "card") {
      gate.color = colors.pop();
      things.push({ type: "card", color: gate.color, room: before, gate });
      gate.keys = [before];
    } else if (gate.kind === "fuse") {
      things.push({ type: "fuse", room: before, gate });
      gate.keys = [before];
    } else {
      // Three signs: one behind the last lock, two in open rooms, far from each other.
      const [a, b] = others.filter((q) => q !== before).sort((p, q) => apart(before, q) - apart(before, p));
      gate.keys = r.shuffle([before, a, b]);
      gate.keys.forEach((q, n) => things.push({ type: "sign", room: q, gate, n }));
    }
    return gate;
  });
  // The exit needs the exit card and the alarm off: one behind the last lock, one before it.
  const [deep, early] = [best.at(-1), best.at(-2)];
  const [alarmRoom, cardRoom] = r.chance(0.5) ? [deep, early] : [early, deep];
  things.push({ type: "alarm", room: alarmRoom }, { type: "card", color: "exit", room: cardRoom });
  return { start, lobby, gates, things, locked: new Set([start, ...best]) };
}
