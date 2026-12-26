// Makes the grain of carpet, vinyl and plaster, and writes it as one picture that repeats.
//   node tools/make-textures.mjs
// Red is carpet, green is vinyl, blue is plaster and everything else; 0.5 changes nothing.
import fs from "node:fs";
import zlib from "node:zlib";

const N = 256;
let seed = 7;
const noise = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const at = (g, x, y) => g[((y + N) % N) * N + ((x + N) % N)];
const field = () => Float32Array.from({ length: N * N }, noise);

// Softens by rx and ry pixels, across the edges too, so that it repeats without a seam.
function soften(g, rx, ry = rx) {
  for (const [r, dx, dy] of [[rx, 1, 0], [ry, 0, 1]]) for (let pass = 0; pass < 2; pass++) {
    if (!r) continue;
    const out = new Float32Array(N * N);
    for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) { let s = 0; for (let k = -r; k <= r; k++) s += at(g, x + dx * k, y + dy * k); out[y * N + x] = s / (2 * r + 1); }
    g = out;
  }
  return g;
}
// Gives it an average of 0 and a spread of 1.
function level(g) {
  const mean = g.reduce((a, b) => a + b) / g.length, spread = Math.sqrt(g.reduce((a, b) => a + (b - mean) ** 2, 0) / g.length);
  return g.map((v) => (v - mean) / spread);
}
const mix = (...parts) => level(Float32Array.from({ length: N * N }, (_, i) => parts.reduce((s, [g, k]) => s + g[i] * k, 0)));

const pile = mix([level(soften(field(), 1)), 1], [level(soften(field(), 0, 3)), 0.6], [level(soften(field(), 12)), 0.45]); // tufts, rows, and wear
const specks = level(soften(field(), 1)).map((v) => (v > 1.7 ? 2.2 : v < -1.8 ? -2.6 : 0));
const vinyl = mix([specks, 1], [level(soften(field(), 9, 2)), 0.5], [level(soften(field(), 22)), 0.5]);
const plaster = mix([level(soften(field(), 2)), 1], [level(soften(field(), 7)), 0.6]);

const raw = Buffer.alloc(N * (N * 3 + 1));
for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) [pile, vinyl, plaster].forEach((g, k) => { raw[y * (N * 3 + 1) + 1 + x * 3 + k] = Math.max(0, Math.min(255, Math.round(127.5 + g[y * N + x] * 38))); });
const crc = (b) => { let c = ~0; for (const v of b) { c ^= v; for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (c & 1 ? 0xedb88320 : 0); } return ~c >>> 0; };
const chunk = (name, data) => { const b = Buffer.concat([Buffer.from(name), data]), out = Buffer.alloc(b.length + 8); out.writeUInt32BE(data.length, 0); b.copy(out, 4); out.writeUInt32BE(crc(b), b.length + 4); return out; };
const head = Buffer.alloc(13); head.writeUInt32BE(N, 0); head.writeUInt32BE(N, 4); head.set([8, 2, 0, 0, 0], 8);
fs.mkdirSync(new URL("../quest/textures", import.meta.url), { recursive: true });
fs.writeFileSync(new URL("../quest/textures/grain.png", import.meta.url), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", zlib.deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]));
