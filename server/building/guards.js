// Patrols. Each guard walks round a block of corridors, along one, or in and out of a
// room, in straight lines. Every patrol is a loop or goes back and forth.
import { HALL } from "./plan.js";

// `count` of them: first one round the corridors, then the one by the exit, then any other.
export function makePatrols(r, plan, { start, lobby }, count) {
  const c = HALL / 2, out = [];
  const zOf = (i) => plan.halls[i].z + c;
  for (let i = 0; i < plan.zones; i++) {
    const xs = plan.links.filter((l) => l.zone === i).map((l) => l.x + c);
    for (let j = 0; j + 1 < xs.length; j++) {
      const o = r.between(-0.25, 0.25);
      const loop = [[xs[j], zOf(i) + o], [xs[j + 1], zOf(i) + o], [xs[j + 1], zOf(i + 1) - o], [xs[j], zOf(i + 1) - o]];
      out.push({ path: r.chance(0.5) ? loop : loop.reverse(), loop: true, wait: r.between(1.2, 3) });
    }
  }
  const loops = out.length;
  // Up and down the corridor by the exit, with a look into the lobby.
  const south = lobby.row > 0, hall = south ? plan.halls.length - 1 : 0;
  const door = lobby.doors[0], into = lobby.z + lobby.d * 0.5, z = zOf(hall) + (south ? 0.4 : -0.4);
  const far = door.x > plan.W / 2 ? 1.2 : plan.W - 1.2;
  out.push({ path: [[door.x, into], [door.x, z], [far, z]], loop: false, wait: r.between(3, 5) });
  // And the corridor by the start.
  const hall2 = start.row > 0 ? plan.halls.length - 1 : 0, z2 = zOf(hall2) + (start.row > 0 ? 0.35 : -0.35);
  out.push({ path: [[1.2, z2], [plan.W - 1.2, z2]], loop: false, wait: r.between(2.5, 4.5) });
  // Around the open office, if there is one.
  const open = plan.rooms.find((q) => q.open);
  if (open) {
    const e = 0.75;
    out.push({ path: [[open.x + e, open.z + e], [open.x + open.w - e, open.z + e], [open.x + open.w - e, open.z + open.d - e], [open.x + e, open.z + open.d - e]], loop: true, wait: r.between(2, 3.5) });
  }
  // A small floor has too few rounds: from one corridor to the other, and back.
  if (out.length < count) {
    const x = r.pick(plan.links).x + c, last = plan.halls.length - 1;
    out.push({ path: [[1.2, zOf(0)], [x, zOf(0)], [x, zOf(last)], [plan.W - 1.2, zOf(last)]], loop: false, wait: r.between(2, 4) });
  }
  // One of them may not walk at all, but sit or stand at the end of a corridor and watch it. With two of
  // those hardly any floor can be won unseen.
  const posts = [];
  for (const { z: hz, d: hd } of plan.halls) for (const [x, look] of [[0.6, 1], [plan.W - 0.6, -1]]) for (const s of [-1, 1]) posts.push({ x, z: hz + hd / 2 + s * (hd / 2 - 0.55), look, hz });
  const main = r.int(loops), order = [main, loops, ...r.shuffle(out.map((_, i) => i).filter((i) => i !== main && i !== loops))].slice(0, count);
  // Nobody starts right outside the first door.
  const [sx, sz] = [start.x + start.w / 2, start.z + start.d / 2];
  // Never the first, who is always on a round, and not in sight of the first door.
  const places = r.shuffle(posts.filter((p) => Math.hypot(p.x - sx, p.z - sz) > 6)), still = r.chance(0.85) ? r.pick([1, 1, 2]) : -1;
  return order.map((n) => out[n]).map((g, i) => {
    const post = still === i && places.pop();
    if (post) {
      const sits = r.chance(0.8), at = [post.x, post.z].map((v) => Math.round(v * 100) / 100), naps = sits && r.chance(0.85);
      return {
        name: "ABCDEFG"[i], loop: false, start: 0, speed: 1.05, wait: 9, path: [at, [at[0] + post.look * 0.3, at[1]]],
        post: { turn: post.look > 0 ? -90 : 90, sits, sweep: sits ? 12 : 34, every: Math.round(r.between(9, 14)), ...(naps && { awake: Math.round(r.between(22, 38)), asleep: Math.round(r.between(16, 28)) }) },
      };
    }
    const far = g.path.map(([x, y], n) => [Math.hypot(x - sx, y - sz), n]).sort((a, b) => b[0] - a[0]);
    return {
      name: "ABCDEFG"[i], loop: g.loop, start: far[0][1], speed: Math.round(r.between(0.95, 1.2) * 100) / 100, wait: Math.round(g.wait * 10) / 10,
      path: g.path.map((p) => p.map((v) => Math.round(v * 100) / 100)),
    };
  });
}

// The strips of floor a patrol needs.
export const lanes = (guards) => guards.flatMap(({ path, loop }) => path.map((a, i) => [a, path[(i + 1) % path.length]]).slice(0, loop ? undefined : -1)
  .map(([a, b]) => [Math.min(a[0], b[0]) - 0.36, Math.min(a[1], b[1]) - 0.36, Math.max(a[0], b[0]) + 0.36, Math.max(a[1], b[1]) + 0.36]));
