// Turns a floor into one mesh with its light baked in, so the headset draws the whole
// building at once and never has to work out a shadow.
import { randomFrom } from "./random.js";
import { drawThing, C } from "./things.js";
import { Light } from "./light.js";
import { HALF_WALL as T } from "./plan.js";

const linear = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
const cache = new Map();
const rgb = (hex) => { let c = cache.get(hex); if (!c) cache.set(hex, c = [1, 3, 5].map((i) => linear(parseInt(hex.slice(i, i + 2), 16) / 255))); return c; };

export class Mesher {
  constructor() { this.p = []; this.n = []; this.c = []; this.g = []; this.o = []; this.i = []; this.own = false; this.x = 0; this.y = 0; this.z = 0; this.cos = 1; this.sin = 0; }

  // Draws in a space of its own, moved and turned (radians) from the present one.
  at0(x, z, draw, turn = 0) {
    const { x: ox, z: oz, cos, sin } = this, c = Math.cos(turn), s = Math.sin(turn);
    this.x = ox + x * cos + z * sin; this.z = oz - x * sin + z * cos;
    this.cos = cos * c - sin * s; this.sin = sin * c + cos * s;
    draw();
    Object.assign(this, { x: ox, z: oz, cos, sin });
  }
  turned(x, z, turn, draw) { this.at0(x, z, draw, turn); }

  corner([x, y, z], [nx, ny, nz], color, glow) {
    this.p.push(this.x + x * this.cos + z * this.sin, this.y + y, this.z - x * this.sin + z * this.cos);
    this.n.push(nx * this.cos + nz * this.sin, ny, -nx * this.sin + nz * this.cos);
    this.c.push(...color);
    this.g.push(glow);
    this.o.push(this.own);
    return this.g.length - 1;
  }

  // A flat piece from p along u and v, cut into cells so that light can change across it.
  face(p, u, v, n, color, { size = 9, glow = 0, vary = 0, r } = {}) {
    const c = typeof color === "string" ? rgb(color) : color, nu = Math.max(1, Math.ceil(Math.hypot(...u) / size - 0.01)), nv = Math.max(1, Math.ceil(Math.hypot(...v) / size - 0.01));
    const cross = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    const flip = cross[0] * n[0] + cross[1] * n[1] + cross[2] * n[2] > 0; // Godot's front faces are clockwise
    const at = (i, j) => [0, 1, 2].map((k) => p[k] + (u[k] * i) / nu + (v[k] * j) / nv);
    const quad = (a, b, d, e) => this.i.push(...(flip ? [a, d, b, a, e, d] : [a, b, d, a, d, e]));
    if (vary) {
      for (let i = 0; i < nu; i++) for (let j = 0; j < nv; j++) { const k = 1 + r.between(-vary, vary), cc = c.map((q) => q * k); quad(...[[0, 0], [1, 0], [1, 1], [0, 1]].map(([a, b]) => this.corner(at(i + a, j + b), n, cc, glow))); }
    } else {
      const ids = [];
      for (let j = 0; j <= nv; j++) for (let i = 0; i <= nu; i++) ids.push(this.corner(at(i, j), n, c, glow));
      for (let j = 0; j < nv; j++) for (let i = 0; i < nu; i++) { const a = j * (nu + 1) + i; quad(ids[a], ids[a + 1], ids[a + nu + 2], ids[a + nu + 1]); }
    }
  }

  box(x0, y0, z0, x1, y1, z1, color, size) {
    const w = x1 - x0, h = y1 - y0, d = z1 - z0, o = { size };
    this.face([x0, y1, z0], [w, 0, 0], [0, 0, d], [0, 1, 0], color, o);
    if (y0 > 0.3) this.face([x0, y0, z0], [w, 0, 0], [0, 0, d], [0, -1, 0], color, o);
    this.face([x0, y0, z1], [w, 0, 0], [0, h, 0], [0, 0, 1], color, o);
    this.face([x0, y0, z0], [w, 0, 0], [0, h, 0], [0, 0, -1], color, o);
    this.face([x1, y0, z0], [0, 0, d], [0, h, 0], [1, 0, 0], color, o);
    this.face([x0, y0, z0], [0, 0, d], [0, h, 0], [-1, 0, 0], color, o);
  }

  // A box whose top edges are cut off, to catch the light as real ones do.
  bevel(x0, y0, z0, x1, y1, z1, color, b, size) {
    const w = x1 - x0, d = z1 - z0, h = y1 - y0 - b, o = { size }, s = Math.SQRT1_2, c = rgb(color), edge = c.map((v) => Math.min(1, v * 1.25 + 0.02));
    this.face([x0 + b, y1, z0 + b], [w - 2 * b, 0, 0], [0, 0, d - 2 * b], [0, 1, 0], c, o);
    if (y0 > 0.3) this.face([x0, y0, z0], [w, 0, 0], [0, 0, d], [0, -1, 0], c, o);
    this.face([x0, y0, z1], [w, 0, 0], [0, h, 0], [0, 0, 1], c, o);
    this.face([x0, y0, z0], [w, 0, 0], [0, h, 0], [0, 0, -1], c, o);
    this.face([x1, y0, z0], [0, 0, d], [0, h, 0], [1, 0, 0], c, o);
    this.face([x0, y0, z0], [0, 0, d], [0, h, 0], [-1, 0, 0], c, o);
    this.poly([[x0, y0 + h, z1], [x1, y0 + h, z1], [x1 - b, y1, z1 - b], [x0 + b, y1, z1 - b]], [0, s, s], edge);
    this.poly([[x0, y0 + h, z0], [x1, y0 + h, z0], [x1 - b, y1, z0 + b], [x0 + b, y1, z0 + b]], [0, s, -s], edge);
    this.poly([[x1, y0 + h, z0], [x1, y0 + h, z1], [x1 - b, y1, z1 - b], [x1 - b, y1, z0 + b]], [s, s, 0], edge);
    this.poly([[x0, y0 + h, z0], [x0, y0 + h, z1], [x0 + b, y1, z1 - b], [x0 + b, y1, z0 + b]], [-s, s, 0], edge);
  }

  // A flat shape of any number of corners. Without n, both sides are drawn.
  poly(points, n, color, glow = 0) {
    const c = typeof color === "string" ? rgb(color) : color, [a, b, d] = points;
    const u = b.map((v, k) => v - a[k]), v = d.map((w, k) => w - a[k]), cross = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    const l = Math.hypot(...cross) || 1, own = cross.map((q) => q / l);
    for (const m of n ? [n] : [own, own.map((q) => -q)]) {
      const ids = points.map((p) => this.corner(p, m, c, glow)), flip = own[0] * m[0] + own[1] * m[1] + own[2] * m[2] > 0;
      for (let i = 1; i < ids.length - 1; i++) this.i.push(ids[0], ...(flip ? [ids[i + 1], ids[i]] : [ids[i], ids[i + 1]]));
    }
  }
  leaf(a, side, tip, mid, color) { this.poly([a, side, tip, mid], null, color); }

  // A thick, tilted board: its front face and how thick it is behind.
  slab(a, b, c, d, t, color) {
    const u = b.map((v, k) => v - a[k]), v = d.map((w, k) => w - a[k]), n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]], l = Math.hypot(...n), m = n.map((q) => q / l);
    const back = [a, b, c, d].map((p) => p.map((q, k) => q - m[k] * t)), neg = (q) => q.map((w) => -w);
    this.poly([a, b, c, d], m, color); this.poly(back, neg(m), color);
    const up = v.map((q) => q / Math.hypot(...v)), right = u.map((q) => q / Math.hypot(...u));
    this.poly([d, c, back[2], back[3]], up, color); this.poly([a, b, back[1], back[0]], neg(up), color);
    this.poly([b, c, back[2], back[1]], right, color); this.poly([a, d, back[3], back[0]], neg(right), color);
  }

  prism(x, y, z, r0, r1, h, n, color) {
    const ring = (r, yy) => Array.from({ length: n }, (_, i) => [x + Math.cos((i / n) * Math.PI * 2) * r, yy, z + Math.sin((i / n) * Math.PI * 2) * r]);
    const a = ring(r0, y), b = ring(r1, y + h), slope = (r0 - r1) / (h || 1), l = Math.hypot(1, slope);
    if (h > 0.004) for (let i = 0; i < n; i++) { const j = (i + 1) % n, t = ((i + 0.5) / n) * Math.PI * 2; this.poly([a[i], a[j], b[j], b[i]], [Math.cos(t) / l, slope / l, Math.sin(t) / l], color); }
    this.poly(b, [0, 1, 0], color);
  }

  // Lights every corner. Gives plain arrays.
  finish(light) {
    const { p, n, c, g, o } = this, colors = new Float32Array(g.length * 4), known = new Map();
    for (let i = 0; i < g.length; i++) {
      const [x, y, z, a, b, d] = [p[i * 3], p[i * 3 + 1], p[i * 3 + 2], n[i * 3], n[i * 3 + 1], n[i * 3 + 2]];
      const key = `${Math.round(x * 100)},${Math.round(y * 100)},${Math.round(z * 100)},${Math.round(a * 4)},${Math.round(b * 4)},${Math.round(d * 4)},${o[i]}`;
      let l = known.get(key);
      if (!l) known.set(key, l = light.at(x + a * 0.025, y + b * 0.025, z + d * 0.025, [a, b, d], o[i]));
      for (let k = 0; k < 3; k++) colors[i * 4 + k] = encoded(tone(c[i * 3 + k] * (l[k] * (1 - g[i]) + g[i] * 1.1)));
      colors[i * 4 + 3] = 1;
    }
    return { points: Float32Array.from(p), colors, index: Int32Array.from(this.i) };
  }
}
const tone = (v) => 1 - Math.exp(-v * 0.72);
const encoded = (v) => (v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055); // as screens want it

// ---------------------------------------------------------------- the building

const FLOORS = { hall: "#6b6a63", Storage: "#77736a", Lobby: "#8b8478", "Stair hall": "#8b8478", "Break room": "#8f8a7a", "Server room": "#66696d", Workshop: "#77736a" };
const CARPETS = ["#4d5a66", "#5b5a52", "#5f5048", "#48584f"];
const WALLS = ["#b9b5a6", "#a9b0ab", "#b7a994", "#a5adb5"];

export function bake(floor) {
  const r = randomFrom(floor.seed ^ 0x5bd1e995), m = new Mesher(), { height: H, size: [W, D] } = floor, lamps = [];
  const spaces = [...floor.rooms.map((q) => ({ ...q, box: q.r })), ...floor.halls.map((h) => ({ hall: true, box: h }))];
  const paint = { hall: r.pick(["#b4b1a4", "#aab0aa"]), band: r.pick(["#5b7a74", "#7b5a4c", "#4f6680"]) };
  for (const s of spaces) { s.wall = s.hall ? paint.hall : r.pick(WALLS); s.floor = FLOORS[s.hall ? "hall" : s.name] ?? r.pick(CARPETS); }
  for (const s of spaces) {
    const [x, z, w, d] = s.box, hard = s.hall || FLOORS[s.name];
    m.face([x, 0, z], [w, 0, 0], [0, 0, d], [0, 1, 0], s.floor, { size: 0.45, vary: hard ? 0.05 : 0.09, r });
    lights(m, s, H, lamps, r);
    if (!s.hall) scraps(m, s.box, r);
  }
  for (const b of floor.boxes) if (b.k === "wall" || b.k === "lintel") wall(m, b, spaces, paint, floor.boxes);
  m.own = true;
  for (const d of floor.doors) frame(m, d, floor.doorHeight);
  for (const it of floor.items) {
    drawThing(m, it, r);
    if (it.k !== "window") continue;
    const a = (it.turn * Math.PI) / 180, n = [Math.sin(a), 0, Math.cos(a)];
    lamps.push({ at: [it.x + n[0] * 0.1, 1.6, it.z + n[2] * 0.1], u: [n[2] * 1.3, 0, -n[0] * 1.3], v: [0, 0.9, 0], n: [n[0] * 0.8, -0.6, n[2] * 0.8], color: [0.42, 0.62, 1], power: 4 });
  }
  m.own = false;
  if (!floor.stairs.down) street(m, floor, lamps);
  const light = new Light(floor.boxes.filter((b) => b.solid || b.k === "lintel" || b.k === "panel").map((b) => b.b), lamps, floor.size, H);
  // How bright it is where people stand, for the guards and hands: a coarse grid.
  const nx = Math.ceil(W / 0.5) + 1, nz = Math.ceil(D / 0.5) + 1, glow = new Float32Array(nx * nz * 4);
  for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) glow.set([...light.at(i * 0.5, 1.25, j * 0.5, null).map((v) => Math.min(v, 2)), 1], (j * nx + i) * 4);
  return { ...m.finish(light), glow, across: nx };
}

// Ceiling tiles, and lamps in some of them. Not every lamp still works.
function lights(m, s, H, lamps, r) {
  const [x, z, w, d] = s.box, nx = Math.max(1, Math.round(w / 0.6)), nz = Math.max(1, Math.round(d / 0.6)), tx = w / nx, tz = d / nz;
  const every = s.hall ? [w > d ? 7 : 99, w > d ? 99 : 7] : [5, 5], along = s.hall ? w > d : w >= d;
  const at = new Map(), row = (n, step) => { const c = Math.max(1, Math.round(n / step)); return Array.from({ length: c }, (_, i) => Math.min(n - 1, Math.floor(((i + 0.5) * n) / c))); };
  const spots = row(nx, every[0]).flatMap((i) => row(nz, every[1]).map((j) => [i, j]));
  const works = spots.map(() => r.chance(s.hall ? 0.68 : 0.62));
  if (!works.includes(true) && r.chance(0.75)) works[r.int(works.length)] = true;
  spots.forEach(([i, j], n) => { at.set(`${i},${j}`, works[n]); at.set(along ? `${Math.min(i + 1, nx - 1)},${j}` : `${i},${Math.min(j + 1, nz - 1)}`, works[n]); });
  for (let i = 0; i < nx; i++) for (let j = 0; j < nz; j++) {
    const on = at.get(`${i},${j}`), p = [x + i * tx, H, z + j * tz], e = 0.012;
    if (on === undefined && r.chance(0.015)) { m.face(p, [tx, 0, 0], [0, 0, tz], [0, -1, 0], "#0c0d0f", { glow: 0.3 }); continue; } // one has fallen down
    m.face([p[0] + e, H, p[2] + e], [tx - 2 * e, 0, 0], [0, 0, tz - 2 * e], [0, -1, 0], on ? "#fff3dc" : on === false ? "#8d8f8c" : r.chance(0.04) ? "#8f8468" : "#b0aea6", on ? { glow: 1 } : {});
  }
  m.face([x, H + 0.004, z], [w, 0, 0], [0, 0, d], [0, -1, 0], "#6d6c67", { size: 1.2 }); // the rails between
  for (const [n, [i, j]] of spots.entries()) if (works[n]) {
    const lx = x + (i + (along ? 1 : 0.5)) * tx, lz = z + (j + (along ? 0.5 : 1)) * tz;
    lamps.push({ at: [Math.min(lx, x + w - 0.3), H - 0.03, Math.min(lz, z + d - 0.3)], u: [along ? 1.2 : 0.5, 0, 0], v: [0, 0, along ? 0.5 : 1.2], n: [0, -1, 0], color: r.pick([[1, 0.9, 0.72], [1, 0.92, 0.78], [0.9, 1, 0.92]]), power: r.between(9, 12.5) });
  }
}

function scraps(m, [x, z, w, d], r) {
  for (let i = r.int(5); i > 0; i--) m.turned(r.between(x + 0.4, x + w - 0.4), r.between(z + 0.4, z + d - 0.4), r.between(0, 6), () => m.face([-0.105, 0.004 + i * 0.001, 0.148], [0.21, 0, 0], [0, 0, -0.297], [0, 1, 0], C.paper));
}

// Each side of a wall has the color of the room it faces, a band in corridors, and a skirting board.
function wall(m, { b: [x0, y0, z0, x1, y1, z1], k }, spaces, paint, boxes) {
  const along = x1 - x0 > z1 - z0 || (k === "wall" && x1 - x0 > 0.17) ? "x" : "z";
  const side = (p, u, n, inside) => {
    const l = Math.hypot(...u);
    if (l < 0.02) return;
    // A long wall passes several rooms: one piece for each.
    const cuts = [0, l];
    for (const s of spaces) for (const e of n[0] ? [s.box[1], s.box[1] + s.box[3]] : [s.box[0], s.box[0] + s.box[2]]) { const t = e - (n[0] ? p[2] : p[0]); if (t > 0.02 && t < l - 0.02) cuts.push(t); }
    cuts.sort((a, c) => a - c);
    for (let i = 0; i + 1 < cuts.length; i++) {
      const [a, c] = [cuts[i], cuts[i + 1]];
      if (c - a < 0.005) continue;
      const mid = (a + c) / 2, q = [p[0] + (u[0] / l) * mid + n[0] * 0.12, p[2] + (u[2] / l) * mid + n[2] * 0.12];
      const s = spaces.find(({ box }) => q[0] > box[0] && q[0] < box[0] + box[2] && q[1] > box[1] && q[1] < box[1] + box[3]);
      const from = (y) => [p[0] + (u[0] / l) * a, y, p[2] + (u[2] / l) * a], run = [(u[0] / l) * (c - a), 0, (u[2] / l) * (c - a)];
      const piece = (ya, yb, color) => { if (yb > ya + 0.001) m.face(from(ya), run, [0, yb - ya, 0], n, color, { size: 0.42 }); };
      if (!s) { piece(y0, y1, "#5f5a55"); continue; } // the outside
      if (s.hall && y0 < 1) { piece(y0, 1.02, paint.band); piece(1.02, 1.06, "#d6d3c8"); piece(1.06, y1, s.wall); } else piece(y0, y1, s.wall);
      if (y0 < 0.05) { const f = from(0).map((v, j) => v + n[j] * 0.012); m.face(f, run, [0, 0.09, 0], n, "#3d3c3a", { size: 0.8 }); m.face([f[0] - n[0] * 0.012, 0.09, f[2] - n[2] * 0.012], run, n.map((v) => v * 0.012), [0, 1, 0], "#55534f"); }
    }
  };
  if (along === "x") { side([x0, 0, z1], [x1 - x0, 0, 0], [0, 0, 1]); side([x0, 0, z0], [x1 - x0, 0, 0], [0, 0, -1]); }
  else { side([x1, 0, z0], [0, 0, z1 - z0], [1, 0, 0]); side([x0, 0, z0], [0, 0, z1 - z0], [-1, 0, 0]); }
  // An end that's inside the wall it meets would flicker against it.
  const buried = (x, z) => boxes.some(({ k: kk, b }) => kk === "wall" && !(b[0] === x0 && b[2] === z0) && x > b[0] - 0.001 && x < b[3] + 0.001 && z > b[2] - 0.001 && z < b[5] + 0.001);
  const w = x1 - x0, d = z1 - z0;
  if (k === "lintel") m.face([x0, y0, z0], [w, 0, 0], [0, 0, d], [0, -1, 0], "#8f8b80");
  else if (along === "x") for (const [x, n] of [[x0, -1], [x1, 1]]) buried(x - n * 0.02, (z0 + z1) / 2) || m.face([x, 0, z0], [0, 0, d], [0, y1, 0], [n, 0, 0], "#8f8b80", { size: 0.9 });
  else for (const [z, n] of [[z0, -1], [z1, 1]]) buried((x0 + x1) / 2, z - n * 0.02) || m.face([x0, 0, z], [w, 0, 0], [0, y1, 0], [0, 0, n], "#8f8b80", { size: 0.9 });
}

function frame(m, d, h) {
  m.at0(d.x, d.z, () => {
    const w = d.w / 2, t = T + 0.018, c = "#4a4743";
    for (const s of [-1, 1]) m.box(s > 0 ? w - 0.03 : -w - 0.055, 0, -t, s > 0 ? w + 0.055 : -w + 0.03, h, t, c, 0.7);
    m.box(-w - 0.055, h - 0.03, -t, w + 0.055, h + 0.055, t, c);
    m.box(-w, 0, -t, w, 0.008, t, C.steel);
  }, d.axis === "x" ? 0 : Math.PI / 2);
}

// A few metres of wet street beyond the exit, under a lamp.
function street(m, floor, lamps) {
  const e = floor.doors.find((d) => d.id === "exit"), s = e.out === "n" ? -1 : 1;
  m.face([e.x - 6, 0, s > 0 ? e.z : e.z - 9], [12, 0, 0], [0, 0, 9], [0, 1, 0], "#34383f", { size: 0.7, vary: 0.12, r: randomFrom(3) });
  m.box(e.x - 6, 0, e.z + s * 8.9 - 0.1, e.x + 6, 4, e.z + s * 8.9 + 0.1, "#5a4a44", 0.8);
  lamps.push({ at: [e.x + 1.5, 4.2, e.z + s * 3], u: [0.4, 0, 0], v: [0, 0, 0.4], n: [0, -1, 0], color: [1, 0.72, 0.38], power: 40 });
}

// ---------------------------------------------------------------- for Godot
// The bytes that Godot's bytes_to_var() reads: an Array with one of these for each mesh:
// [points, colors, index, glow, across].
export const packAll = (meshes) => Buffer.concat([Buffer.from(Uint32Array.of(28, meshes.length).buffer), ...meshes.map(pack)]);
export function pack({ points, colors, index, glow, across }) {
  const parts = [], u32 = (...v) => parts.push(Buffer.from(Uint32Array.from(v).buffer));
  const list = (type, count, data) => { u32(type, count); parts.push(Buffer.from(data.buffer, data.byteOffset, data.byteLength)); };
  u32(28, 5); // an Array of 5
  list(36, points.length / 3, points); // PackedVector3Array
  list(37, colors.length / 4, colors); // PackedColorArray
  list(30, index.length, index); // PackedInt32Array
  list(37, glow.length / 4, glow);
  u32(2, across);
  return Buffer.concat(parts);
}
