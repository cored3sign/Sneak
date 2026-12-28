// Makes the sounds that aren't recordings (those come from cut-sounds.mjs) and writes them as WAV files.
//   node tools/make-sounds.mjs
import fs from "node:fs";

let seed = 11;
const noise = () => (seed = (seed * 16807) % 2147483647) / 1073741823.5 - 1;
// Where the noise starts for each sound, so that it stays the same when others come or go.
const STARTS = { tap: 994388654, switch: 1799788569, power: 856839985, snip: 716113231, shatter: 222168101, wad: 989235829, tick: 1165985892, thud: 1336270083, clatter: 32684838, clink: 1456075023, thanks: 1664672172, mumble: 2104155297, untie: 202536680, buzz: 1804353996, hum: 402632851 };
const start = (name) => (seed = STARTS[name] ?? seed);
const sin = (f, t) => Math.sin(2 * Math.PI * f * t);
const square = (f, t) => Math.tanh(4 * sin(f, t));
const hit = (t, rate, rise = 0.002) => (t < 0 ? 0 : Math.min(1, t / rise) * Math.exp(-t * rate));

// f(t, low) gives the sample at t. low(cutoff) is filtered noise.
// `rate` can be lower for long sounds that have nothing high in them.
function make(name, seconds, f, { fade = 0.02, rate: RATE = 32000 } = {}) {
  start(name);
  const n = Math.round(RATE * seconds), data = Buffer.alloc(44 + n * 2), state = {};
  data.write("RIFF", 0); data.writeUInt32LE(36 + n * 2, 4); data.write("WAVEfmt ", 8);
  data.writeUInt32LE(16, 16); data.writeUInt16LE(1, 20); data.writeUInt16LE(1, 22);
  data.writeUInt32LE(RATE, 24); data.writeUInt32LE(RATE * 2, 28); data.writeUInt16LE(2, 32); data.writeUInt16LE(16, 34);
  data.write("data", 36); data.writeUInt32LE(n * 2, 40);
  for (let i = 0; i < n; i++) {
    const low = (cut) => (state[cut] = (state[cut] ?? 0) + (1 - Math.exp(-2 * Math.PI * cut / RATE)) * (noise() - (state[cut] ?? 0)));
    const end = fade ? Math.min(1, (n - i) / (RATE * fade)) : 1;
    data.writeInt16LE(Math.round(Math.tanh(f(i / RATE, low)) * end * 31000), 44 + i * 2);
  }
  fs.writeFileSync(new URL(`../quest/sounds/${name}.wav`, import.meta.url), data);
}

fs.mkdirSync(new URL("../quest/sounds", import.meta.url), { recursive: true });
const thud = (t, f, rate) => hit(t, rate) * Math.sin(2 * Math.PI * f * (t + 0.02 * (1 - Math.exp(-t * 40))));

make("hover", 0.04, (t) => 0.4 * sin(1900, t) * hit(t, 90));
make("tap", 0.09, (t, low) => 0.6 * sin(1250, t) * hit(t, 55) + 1.4 * low(3000) * hit(t, 200));
make("switch", 0.14, (t, low) => 5 * low(3200) * hit(t, 130) + 0.8 * thud(t, 190, 50) + 3 * low(4000) * hit(t - 0.035, 180));
make("power", 1.3, (t, low) => 3 * low(2500) * hit(t, 60) + thud(t, 80, 14) + 0.3 * Math.min(1, t * 3) * Math.exp(-t * 1.6) * (square(55 + 65 * Math.min(1, t * 1.6), t) * 0.5 + sin(240, t) * 0.5));
make("snip", 0.16, (t, low) => 6 * low(5200) * hit(t, 190) + 5 * low(5200) * hit(t - 0.05, 120) + 0.5 * sin(2600, t) * hit(t - 0.05, 60));
make("shatter", 1.3, (t, low) => [0, 0.03, 0.07, 0.12, 0.2, 0.31, 0.45, 0.63].reduce((s, at, i) => s + 0.24 * hit(t - at, 16 + i * 3) * (sin(2100 + i * 613, t) + sin(3300 + i * 471, t) * 0.6), 0) + 3 * low(6000) * hit(t, 24));
make("win", 1.7, (t) => [[392, 0], [494, 0.12], [587, 0.24], [784, 0.38]].reduce((s, [f, at]) => s + 0.3 * hit(t - at, 2.8) * (sin(f, t) + 0.3 * sin(f * 2, t)), 0));
make("lose", 1.5, (t) => [[294, 0], [233, 0.22], [147, 0.48]].reduce((s, [f, at]) => s + 0.34 * hit(t - at, 3) * (sin(f, t) + 0.35 * square(f / 2, t)), 0));

// ------------------------------------------------------------------ things that are moved, dropped and thrown

const ring = (t, parts, rate) => parts.reduce((s, [f, a, r = 1]) => s + a * Math.sin(2 * Math.PI * f * t) * hit(t, rate * r, 0.0006), 0);
make("wad", 0.12, (t, low) => 3 * low(1900) * hit(t, 60) + 0.2 * thud(t, 150, 50));
make("tick", 0.16, (t, low) => 0.35 * ring(t, [[2700, 1], [4100, 0.6], [1750, 0.5]], 70) + 2.5 * low(5000) * hit(t, 220) + 0.25 * ring(t - 0.055, [[2900, 1], [4300, 0.5]], 90) + 0.14 * ring(t - 0.09, [[3000, 1]], 110));
make("thud", 0.28, (t, low) => 1.1 * thud(t, 78, 22) + 3.4 * low(420) * hit(t, 34));
make("clatter", 0.5, (t, low) => [0, 0.09, 0.15, 0.21].reduce((s, at, i) => s + (1 - i * 0.22) * (0.26 * ring(t - at, [[640 + i * 40, 1], [1510, 0.7], [2630, 0.5], [3900, 0.3]], 38) + 3 * low(3500) * hit(t - at, 120)), 0));
make("clink", 0.5, (t, low) => [0, 0.12, 0.19].reduce((s, at, i) => s + (1 - i * 0.3) * (0.3 * ring(t - at, [[1890, 1], [3120, 0.7], [5240, 0.4]], 22) + 2 * low(4000) * hit(t - at, 160)), 0));

// ------------------------------------------------------------------ voices

// Someone's throat and mouth: a buzz through three resonances that glide from one vowel
// to the next. `parts` are [seconds, pitch, vowel, loudness, breath]; "" is a pause.
const VOWELS = { a: [700, 1150, 2500], e: [520, 1750, 2500], i: [300, 2150, 2900], o: [470, 850, 2400], u: [320, 780, 2300], m: [260, 950, 2150], ae: [680, 1700, 2450], ng: [280, 1900, 2500], y: [270, 2250, 3000] };
function voice(name, parts, { dull = 5000, rate = 16000, gain = 1 } = {}) {
  start(name);
  const total = parts.reduce((s, p) => s + p[0], 0);
  const pole = () => ({ a: 0, b: 0 }), res = [pole(), pole(), pole()], out = pole();
  let phase = 0, f = [...VOWELS.m], pitch = parts[0][1], loud = 0, breath = 0, before = 0;
  const near = (from, to, ms) => from + (to - from) * (1 - Math.exp(-1000 / (ms * rate)));
  const say = (t) => {
    let at = 0, p = parts.at(-1), over = true;
    for (const q of parts) { if (t < at + q[0]) { p = q; over = false; break; } at += q[0]; }
    const [, hz, vowel, level = 1, air = 0.04] = p;
    f = f.map((x, i) => near(x, (VOWELS[vowel] ?? f)[i], 28));
    pitch = near(pitch, hz, 60);
    loud = near(loud, over || !vowel ? 0 : level, 22);
    breath = near(breath, air, 25);
    phase = (phase + pitch * (1 + 0.012 * sin(5.1, t)) / rate) % 1;
    const throat = phase < 0.6 ? 0.5 - 0.5 * Math.cos((Math.PI * phase) / 0.4) : 0; // opens slowly, shuts fast
    const x = (throat - 0.93 * before) * 4 * (1 - breath) + noise() * breath * 0.7; // brighter, as lips make it
    before = throat;
    let y = 0;
    f.forEach((hz3, i) => {
      const r = Math.exp((-Math.PI * [70, 110, 170][i]) / rate), z = res[i];
      const v = (1 - r) * x * [5, 3.4, 1.8][i] + 2 * r * Math.cos((2 * Math.PI * hz3) / rate) * z.a - r * r * z.b;
      z.b = z.a; z.a = v; y += v;
    });
    out.a += (1 - Math.exp((-2 * Math.PI * dull) / rate)) * (y - out.a);
    return out.a * loud;
  };
  // Without the slow push of the throat itself, and as loud as wanted.
  const all = [];
  let slow = 0;
  for (let i = 0; i < (total + 0.05) * rate; i++) { const x = say(i / rate); slow += 0.02 * (x - slow); all.push(x - slow); }
  const most = all.reduce((m, x) => Math.max(m, Math.abs(x)), 0);
  make(name, total + 0.05, (t) => (0.62 * gain * all[Math.min(all.length - 1, Math.round(t * rate))]) / most, { rate, fade: 0.04 });
}
voice("thanks", [[0.09, 190, "ae", 0.3, 0.9], [0.17, 215, "ae", 1.1], [0.1, 205, "ng", 0.8], [0.05, 200, "", 0], [0.06, 210, "y", 0.6, 0.6], [0.07, 225, "y", 1], [0.2, 200, "u", 1], [0.12, 170, "u", 0.6]], {});
// Talk through a wall of tiredness: the tune of speech, without the words.
const VOWEL = ["a", "o", "e", "u", "m", "o", "a", "m"];
start("mumble");
for (const [i, base] of [[1, 104], [2, 92], [3, 118]]) {
  const parts = [];
  let left = 2.5;
  while (left > 0) {
    const long = 0.08 + Math.abs(noise()) * 0.13, done = 1 - left / 2.5;
    parts.push([long, base * (1.12 - 0.2 * done + 0.1 * noise()), VOWEL[Math.floor(Math.abs(noise()) * 7.99)], 0.7 + 0.4 * Math.abs(noise())], [0.025 + Math.abs(noise()) * 0.03, base, Math.abs(noise()) < 0.7 ? "m" : "", 0.35]);
    left -= long + 0.05;
  }
  voice(`mumble${i}`, parts, { dull: 620, gain: 0.8 });
}

// ------------------------------------------------------------------ the office

make("ring", 3, (t) => (t < 1.1 ? 0.34 * Math.min(1, t * 200, (1.1 - t) * 60) * (sin(t % 0.08 < 0.04 ? 1130 : 1420, t) + 0.3 * sin(2550, t)) : 0));
make("boot-up", 1.4, (t) => [[523, 0], [659, 0.1], [988, 0.22]].reduce((s, [f, at]) => s + 0.22 * hit(t - at, 3.2, 0.01) * (sin(f, t) + 0.4 * sin(f * 2.01, t)), 0));
make("untie", 0.5, (t, low) => [0, 0.09, 0.2, 0.3].reduce((s, at, i) => s + 2.8 * low(1400 + i * 350) * hit(t - at, 26, 0.02), 0));
make("buzz", 1, (t, low) => 0.35 * square(120, t) * (0.5 + 0.5 * sin(3, t) * sin(7, t)) + 0.9 * low(4000) * (sin(11, t) > 0.86 ? 1 : 0.06), { fade: 0 });
// Loops: every tone fits a whole number of times in eight seconds, and the air that the
// vents blow is faded into its own beginning.
{
  const rate = 16000, n = 8 * rate, over = rate, air = new Float32Array(n + over);
  start("hum");
  let a = 0, b = 0;
  for (let i = 0; i < n + over; i++) { const x = noise(); a += 0.11 * (x - a); b += 0.03 * (a - b); air[i] = a * 0.55 + b * 2.2; }
  for (let i = 0; i < over; i++) { const k = i / over; air[i] = air[i] * Math.sqrt(k) + air[n + i] * Math.sqrt(1 - k); }
  make("hum", 8, (t) => 0.2 * sin(60, t) + 0.13 * sin(120, t) + 0.06 * sin(180.25, t) + 0.035 * sin(240, t) * (1 + 0.5 * sin(0.5, t)) + 0.55 * air[Math.min(n - 1, Math.round(t * rate))] * (1 + 0.15 * sin(0.25, t)), { fade: 0, rate });
}
