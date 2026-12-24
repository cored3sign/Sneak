// Makes every sound in the game and writes them as WAV files.
//   node tools/make-sounds.mjs
import fs from "node:fs";

const RATE = 32000;
let seed = 11;
const noise = () => (seed = (seed * 16807) % 2147483647) / 1073741823.5 - 1;
const sin = (f, t) => Math.sin(2 * Math.PI * f * t);
const square = (f, t) => Math.tanh(4 * sin(f, t));
const hit = (t, rate, rise = 0.002) => (t < 0 ? 0 : Math.min(1, t / rise) * Math.exp(-t * rate));

// f(t, low) gives the sample at t. low(cutoff) is filtered noise.
function make(name, seconds, f, { fade = 0.02 } = {}) {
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

make("step", 0.16, (t, low) => 2.4 * low(700) * hit(t, 45) + 0.4 * thud(t, 90, 40));
make("boot", 0.3, (t, low) => 1.1 * thud(t, 72, 22) + 3 * low(1400) * hit(t, 60) + 1.6 * low(2200) * hit(t - 0.07, 55));
make("hover", 0.04, (t) => 0.4 * sin(1900, t) * hit(t, 90));
make("tap", 0.09, (t, low) => 0.6 * sin(1250, t) * hit(t, 55) + 1.4 * low(3000) * hit(t, 200));
make("switch", 0.14, (t, low) => 5 * low(3200) * hit(t, 130) + 0.8 * thud(t, 190, 50) + 3 * low(4000) * hit(t - 0.035, 180));
make("wrong", 0.42, (t) => 0.42 * square(t < 0.18 ? 165 : 124, t) * (t < 0.16 || t > 0.2 ? 1 : 0) * Math.exp(-t * 2));
make("power", 1.3, (t, low) => 3 * low(2500) * hit(t, 60) + thud(t, 80, 14) + 0.3 * Math.min(1, t * 3) * Math.exp(-t * 1.6) * (square(55 + 65 * Math.min(1, t * 1.6), t) * 0.5 + sin(240, t) * 0.5));
make("door", 1.0, (t, low) => 0.5 * sin(1400, t) * hit(t, 26) + 4 * low(1800) * hit(t - 0.14, 60) + 1.6 * low(420) * Math.min(1, Math.max(0, t - 0.2) * 9) * Math.exp(-Math.max(0, t - 0.2) * 3.4) * 1.6 + 1.1 * thud(t - 0.82, 66, 24));
make("card", 0.34, (t) => 0.42 * (sin(880, t) * hit(t, 18) + sin(1320, t) * hit(t - 0.09, 14)));
make("snip", 0.16, (t, low) => 6 * low(5200) * hit(t, 190) + 5 * low(5200) * hit(t - 0.05, 120) + 0.5 * sin(2600, t) * hit(t - 0.05, 60));
make("siren", 2.4, (t) => 0.5 * square(t % 0.5 < 0.25 ? 740 : 560, t % 0.25 + 1) * Math.min(1, (2.4 - t) * 3));
make("alert", 0.36, (t) => 0.5 * (sin(330, t) + 0.5 * sin(661, t)) * hit(t, 9) + 0.4 * sin(495, t) * hit(t - 0.1, 11));
make("spotted", 0.6, (t, low) => 0.55 * (square(466, t) + square(494, t)) * 0.6 * hit(t, 5) + 3 * low(3000) * hit(t, 80));
make("shot", 0.9, (t, low) => 7 * low(5000) * hit(t, 26, 0.0005) + 5 * low(700) * hit(t, 8, 0.0005) + 1.6 * thud(t, 58, 12));
make("shatter", 1.3, (t, low) => [0, 0.03, 0.07, 0.12, 0.2, 0.31, 0.45, 0.63].reduce((s, at, i) => s + 0.24 * hit(t - at, 16 + i * 3) * (sin(2100 + i * 613, t) + sin(3300 + i * 471, t) * 0.6), 0) + 3 * low(6000) * hit(t, 24));
make("heart", 0.36, (t) => 1.3 * thud(t, 52, 26) + 0.9 * thud(t - 0.15, 46, 26));
make("win", 1.7, (t) => [[392, 0], [494, 0.12], [587, 0.24], [784, 0.38]].reduce((s, [f, at]) => s + 0.3 * hit(t - at, 2.8) * (sin(f, t) + 0.3 * sin(f * 2, t)), 0));
make("lose", 1.5, (t) => [[294, 0], [233, 0.22], [147, 0.48]].reduce((s, [f, at]) => s + 0.34 * hit(t - at, 3) * (sin(f, t) + 0.35 * square(f / 2, t)), 0));
// Loops: every part fits a whole number of times in four seconds.
make("hum", 4, (t) => 0.3 * sin(60, t) + 0.16 * sin(120, t) + 0.07 * sin(180.25, t) + 0.05 * sin(240, t) * (1 + 0.5 * sin(0.5, t)), { fade: 0 });
