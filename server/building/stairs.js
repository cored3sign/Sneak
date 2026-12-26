// The stairwell between two floors: one storey of it, with both landings. It's the same
// everywhere, so the headset gets it once and draws it at the stairs in view. The way
// further down is blocked, which is why each floor has to be crossed to other stairs.
//
// It has its own space: u across (0 at the doors, which are above each other), v outwards
// from the middle of the wall the doors are in, and y 0 at the upper landing. Down the
// side where u < 0, round, and down the other side. quest/scripts/stairs.gd walks on it.
import { randomFrom } from "./random.js";
import { Mesher } from "./mesh.js";
import { Light } from "./light.js";
import { drawThing } from "./things.js";
import { LINTEL, HALF_WALL as T } from "./plan.js";

export const STAIRS = { rise: 3.3, land: 1.5, run: 2.45, mid: 1.25, half: 1.3, steps: 9, door: 1.05 };
const BASE = STAIRS.rise * 1.5, TOP = BASE + 2.8, X0 = 2.3; // where it's built, with nothing below 0

class StairLight extends Light {
  bounceAt() { return [0.32, 0.3, 0.26]; } // bare walls all round
}

export function bakeStairs() {
  const { rise, land, run, mid, half, steps, door } = STAIRS, r = randomFrom(77), m = new Mesher(undefined, true), boxes = [], lamps = [];
  const w0 = X0 - half, w1 = X0 + half, end = land + run + mid, wall = "#a3a297", concrete = "#85847d", edge = "#c9a53a";
  const solid = (x0, y0, z0, x1, y1, z1, color, size = 0.45) => { m.box(x0, y0, z0, x1, y1, z1, color, size); boxes.push([x0, y0, z0, x1, y1, z1]); };
  const side = (p, u, v, n, color = wall) => m.face(p, u, v, n, color, { size: 0.42 });
  const upper = BASE, lower = BASE - rise;

  // The walls, with a band as in the corridors, and the two doorways.
  const bands = [[0, TOP, wall], [lower, lower + 0.09, "#3d3c3a"], [upper, upper + 0.09, "#3d3c3a"]];
  for (const [y0, y1, color] of bands) {
    const out = color === wall ? 0 : 0.012, far = color === wall ? end : land; // skirting only along the landings
    side([w0 + out, y0, T], [0, 0, far - T], [0, y1 - y0, 0], [1, 0, 0], color);
    side([w1 - out, y0, T], [0, 0, far - T], [0, y1 - y0, 0], [-1, 0, 0], color);
  }
  side([w0, 0, end], [2 * half, 0, 0], [0, TOP, 0], [0, 0, -1]);
  const z = T + 0.006, d = door / 2;
  side([w0, 0, z], [half - d, 0, 0], [0, TOP, 0], [0, 0, 1]);
  side([X0 + d, 0, z], [half - d, 0, 0], [0, TOP, 0], [0, 0, 1]);
  for (const [y0, y1] of [[0, lower], [lower + LINTEL, upper], [upper + LINTEL, TOP]]) side([X0 - d, y0, z], [door, 0, 0], [0, y1 - y0, 0], [0, 0, 1]);
  m.face([w0, TOP, 0], [2 * half, 0, 0], [0, 0, end], [0, -1, 0], "#8f8e86", { size: 0.5 });
  m.face([w0, 0, 0], [2 * half, 0, 0], [0, 0, end], [0, 1, 0], concrete, { size: 0.5 });
  m.own = true;
  for (const y of [lower, upper]) {
    for (const s of [-1, 1]) m.box(X0 + (s > 0 ? d - 0.03 : -d - 0.06), y, z, X0 + (s > 0 ? d + 0.06 : -d + 0.03), y + LINTEL, T + 0.035, "#4a4743", 0.7);
    m.box(X0 - d - 0.06, y + LINTEL - 0.03, z, X0 + d + 0.06, y + LINTEL + 0.06, T + 0.035, "#4a4743");
  }

  // Landings and flights. `flight` starts at height y and goes away from the doors, or back.
  for (const y of [lower, upper]) {
    solid(w0, y - 0.16, 0, w1, y, land, concrete);
    m.box(w0, y - 0.002, land - 0.05, w1, y + 0.004, land + 0.006, edge);
    solid(w0, y - rise / 2 - 0.16, land + run, w1, y - rise / 2, end, concrete);
  }
  const up = rise / 2 / steps, deep = run / steps;
  const flight = (u0, u1, y, back) => {
    for (let k = 0; k < steps; k++) {
      const top = y - (k + 1) * up, a = back ? land + run - (k + 1) * deep : land + k * deep;
      solid(u0, Math.max(top - 0.24, 0), a, u1, top, a + deep, concrete, 0.6);
      const nose = back ? a : a + deep;
      if (k < steps - 1) m.box(u0, top - 0.002, nose - 0.025, u1, top + 0.004, nose + 0.004, edge);
    }
    // A handrail on the wall.
    const x = u0 < X0 - 0.5 ? u0 + 0.07 : u1 - 0.07, [za, zb] = back ? [land + run, land] : [land, land + run], h = 0.92;
    const p = [[x, y + h, za], [x, y + h - rise / 2, zb], [x, y + h + 0.05 - rise / 2, zb], [x, y + h + 0.05, za]];
    m.slab(...p, 0.035, "#2f3a44");
    m.slab(...[p[1], p[0], p[3], p[2]], 0.001, "#2f3a44");
  };
  flight(w0, X0 - 0.08, upper, false);
  flight(X0 + 0.08, w1, upper - rise / 2, true);
  flight(w0, X0 - 0.08, lower, false);
  solid(X0 - 0.08, 0, land, X0 + 0.08, TOP, land + run, "#97968c", 0.42);

  // Whatever they could find, thrown in the way down.
  const thing = (k, u, y, v, w, deepness, h, turn = 0) => { m.y = y; drawThing(m, { k, x: X0 + u, z: v, w, d: deepness, h, turn }, r); m.y = 0; };
  thing("crates", -0.95, lower - 0.55, 2.0, 0.66, 0.6, 0.95, 8);
  thing("crates", -0.42, lower - 0.75, 2.15, 0.6, 0.6, 0.95, -12);
  thing("files", -0.7, lower + 0.0, 1.72, 1.0, 0.42, 1.3, 180 - 5);
  thing("crates", -0.7, lower + 0.42, 2.2, 0.9, 0.5, 0.95, 4);
  thing("desk", -0.69, lower + 1.28, 1.95, 1.12, 0.62, 0.74, 176);
  for (const [a, b] of [[0.35, 1.0], [1.15, 0.6], [1.45, 1.75]]) {
    const v = land - 0.12;
    m.slab([w0 + 0.02, lower + a, v], [X0 - 0.02, lower + b, v], [X0 - 0.02, lower + b + 0.15, v], [w0 + 0.02, lower + a + 0.15, v], 0.03, "#8a6a42");
    m.slab([X0 - 0.02, lower + b, v - 0.03], [w0 + 0.02, lower + a, v - 0.03], [w0 + 0.02, lower + a + 0.15, v - 0.03], [X0 - 0.02, lower + b + 0.15, v - 0.03], 0.001, "#8a6a42");
  }
  boxes.push([w0, 0, land + 0.05, X0 - 0.08, lower + 1.9, land + 0.75]);

  // A lamp over each landing, and one at the turn.
  const lamp = (x, y, zz, color, power) => {
    m.box(x - 0.34, y, zz - 0.09, x + 0.34, y + 0.05, zz + 0.09, "#53534f");
    m.face([x - 0.3, y - 0.003, zz - 0.06], [0.6, 0, 0], [0, 0, 0.12], [0, -1, 0], "#fff3dc", { glow: 1 });
    lamps.push({ at: [x, y - 0.03, zz], u: [0.6, 0, 0], v: [0, 0, 0.3], n: [0, -1, 0], color, power });
  };
  lamp(X0, TOP - 0.05, 0.85, [1, 0.92, 0.78], 11);
  lamp(X0, upper - 0.21, 0.85, [1, 0.88, 0.7], 10);
  lamp(X0, upper - rise / 2 + 2.3, end - 0.12, [0.9, 1, 0.92], 9);
  const made = m.finish(new StairLight(boxes, lamps, [5, 6], TOP));
  for (let i = 0; i < made.points.length; i += 3) { made.points[i] -= X0; made.points[i + 1] -= BASE; }
  return { ...made, glow: new Float32Array(4), across: 1 };
}
