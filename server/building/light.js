// Light, worked out once for every corner of the mesh: ceiling lamps with soft shadows,
// moonlight at the windows, and the darkness that gathers in corners.
import { crosses } from "./verify.js";

const NEAR = 1.4; // how far things darken each other
const REACH = 7.5; // of a lamp
const AMBIENT = [0.125, 0.15, 0.2];

// Directions over half a ball, evenly.
const RAYS = Array.from({ length: 18 }, (_, i) => {
  const y = 1 - (i + 0.5) / 18, a = i * 2.39996, s = Math.sqrt(1 - y * y);
  return [Math.cos(a) * s, y, Math.sin(a) * s];
});

export class Light {
  // boxes: [x0,y0,z0,x1,y1,z1]; lamps: { at, u, v, n, color, power }
  // zoneAt(x, z) gives the number of the zone there; lamps have a `zone` too.
  constructor(boxes, lamps, [W, D], height, zoneAt = () => -1) {
    Object.assign(this, { W, D, height, zoneAt });
    this.nx = Math.ceil(W) + 2;
    this.nz = Math.ceil(D) + 2;
    this.near = Array.from({ length: this.nx * this.nz }, (_, i) => {
      const x = (i % this.nx) - 1, z = Math.floor(i / this.nx) - 1;
      return boxes.filter((b) => b[0] < x + 1 + NEAR && b[3] > x - NEAR && b[2] < z + 1 + NEAR && b[5] > z - NEAR);
    });
    this.lamps = lamps.map((l) => ({ ...l, boxes: boxes.filter((b) => {
      const dx = l.at[0] - Math.min(Math.max(l.at[0], b[0]), b[3]), dz = l.at[2] - Math.min(Math.max(l.at[2], b[2]), b[5]);
      return dx * dx + dz * dz < REACH * REACH;
    }) }));
    this.boxes = boxes;
    this.byCell = this.near.map((_, i) => {
      const x = (i % this.nx) - 0.5, z = Math.floor(i / this.nx) - 0.5;
      return this.lamps.filter((l) => Math.hypot(l.at[0] - x, l.at[2] - z) < REACH + 0.8);
    });
  }

  // What the floor throws back up: lit by lamps alone, and spread out.
  // The last of the four numbers is how bright the part is that comes from the zone's own lamps.
  bounceAt(x, z) {
    if (!this.bounce) {
      const { nx, nz } = this, raw = [];
      for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) raw.push(this.lampsAt(i - 0.5, 0.9, j - 0.5, [0, 1, 0], false, this.zoneAt(i - 0.5, j - 0.5)));
      this.bounce = raw.map((_, k) => {
        const i = k % nx, j = Math.floor(k / nx), sum = [0, 0, 0, 0];
        let all = 0;
        for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) {
          if (i + a < 0 || i + a >= nx || j + b < 0 || j + b >= nz) continue;
          if (this.boxes.some((q) => q[4] > 2.5 && crosses(q, i - 0.5, 1.5, j - 0.5, i + a - 0.5, 1.5, j + b - 0.5))) continue; // not through walls
          const w = a || b ? 0.6 : 1, l = raw[(j + b) * nx + i + a];
          all += w;
          for (let c = 0; c < 4; c++) sum[c] += l[c] * w;
        }
        return sum.map((v) => (all ? v / all : 0));
      });
    }
    return this.bounce[this.cell(x, z)];
  }

  cell(x, z) { return Math.min(Math.max(Math.floor(z) + 1, 0), this.nz - 1) * this.nx + Math.min(Math.max(Math.floor(x) + 1, 0), this.nx - 1); }

  // How open a point is, 0 to 1.
  open(x, y, z, n, own) {
    const boxes = this.near[this.cell(x, z)].filter((b) => !own || !holds(b, x, y, z));
    let sum = 0, all = 0;
    for (const [rx, ry, rz] of RAYS) {
      // Turn the half ball towards n.
      let d;
      if (Math.abs(n[1]) > 0.7) d = [rx, ry * Math.sign(n[1]), rz];
      else {
        const l = Math.hypot(n[0], n[2]) || 1, nx = n[0] / l, nz = n[2] / l;
        d = [nx * ry - nz * rx, rz, nz * ry + nx * rx];
      }
      const w = ry + 0.15;
      all += w;
      let t = NEAR;
      if (d[1] < 0) t = Math.min(t, -y / d[1]);
      if (d[1] > 0 && y < this.height) t = Math.min(t, (this.height - y) / d[1] + 0.5); // a ceiling is bright, not a hole
      for (const b of boxes) t = hit(b, x, y, z, d, t);
      sum += w * Math.min(1, 0.3 + (0.7 * t) / NEAR);
    }
    return sum / all;
  }

  // Light arriving at a point facing n (null: from anywhere), in linear RGB, and the share
  // of it, 0 to 1, that comes from the lamps of `zone`. Furniture
  // is `own`: it stands inside its own box, which mustn't shade it.
  at(x, y, z, n, own = false, zone = -1) {
    const ao = n ? this.open(x, y, z, n, own) : 0.85, up = n ? 0.5 - 0.5 * n[1] : 0.5, back = this.bounceAt(x, z), direct = this.lampsAt(x, y, z, n, own, zone);
    const k = ao * (0.1 + 0.3 * up), all = [0, 1, 2].map((c) => direct[c] + AMBIENT[c] * ao * (n ? 0.85 + 0.15 * n[1] : 1) + back[c] * k);
    return [...all, zone < 0 ? 0 : Math.min((direct[3] + back[3] * k) / bright(all), 1)];
  }

  lampsAt(x, y, z, n, own, zone) {
    const out = [0, 0, 0, 0];
    for (const l of this.byCell[this.cell(x, z)]) {
      let got = 0;
      const boxes = own ? l.boxes.filter((b) => !holds(b, x, y, z)) : l.boxes;
      for (let i = 0; i < 4; i++) {
        const a = i & 1 ? 0.35 : -0.35, b = i & 2 ? 0.35 : -0.35;
        const lx = l.at[0] + l.u[0] * a + l.v[0] * b, ly = l.at[1] + l.u[1] * a + l.v[1] * b, lz = l.at[2] + l.u[2] * a + l.v[2] * b;
        const dx = lx - x, dy = ly - y, dz = lz - z, d2 = dx * dx + dy * dy + dz * dz, d = Math.sqrt(d2);
        if (d > REACH || d < 0.001) continue;
        const from = -(dx * l.n[0] + dy * l.n[1] + dz * l.n[2]) / d, on = n ? (dx * n[0] + dy * n[1] + dz * n[2]) / d : 0.6;
        if (from <= 0 || on <= -0.25) continue;
        // A little light wraps round, as it does when walls throw it back.
        const w = (Math.max(on, 0) * 0.85 + (on + 0.25) * 0.12) * (from * 0.85 + 0.15) * (1 - (d / REACH) ** 2) ** 2 / (1.1 + d2);
        if (!boxes.some((b) => crosses(b, x, y, z, lx, ly, lz))) got += w;
      }
      for (let c = 0; c < 3; c++) out[c] += (got / 4) * l.power * l.color[c];
      if (l.zone === zone) out[3] += (got / 4) * l.power * bright(l.color);
    }
    return out;
  }
}

const bright = ([r, g, b]) => 0.3 * r + 0.59 * g + 0.11 * b;
const holds = (b, x, y, z) => x > b[0] - 0.045 && x < b[3] + 0.045 && y > b[1] - 0.045 && y < b[4] + 0.045 && z > b[2] - 0.045 && z < b[5] + 0.045;

function hit(b, x, y, z, d, most) {
  let t0 = 0.0001, t1 = most;
  for (let i = 0; i < 3; i++) {
    const o = i === 0 ? x : i === 1 ? y : z, v = d[i];
    if (Math.abs(v) < 1e-9) { if (o < b[i] || o > b[i + 3]) return most; continue; }
    let n = (b[i] - o) / v, f = (b[i + 3] - o) / v;
    if (n > f) [n, f] = [f, n];
    if (n > t0) t0 = n;
    if (f < t1) t1 = f;
    if (t0 > t1) return most;
  }
  return t0;
}
