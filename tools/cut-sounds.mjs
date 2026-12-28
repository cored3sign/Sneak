// Cuts the recorded sounds out of the originals and writes them as WAV files. Needs ffmpeg.
//   node tools/cut-sounds.mjs <folder with the originals>
// quest/sounds/LICENSES.md says where the originals come from.
import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";

// [part of the file's name, from, to, how loud, options]. Loud is the loudest tenth of a
// second in dB, about as people hear it. `out` is the fade at the end, in seconds.
const CUTS = {
  "boot": ["ID 0165", 4.82, 5.06, -15],
  "shot": ["ID 0438", 0, 1.6, -5, { out: 0.6 }],
  "whistle": ["ID 1162", 0.05, 29.5, -8.5, { rate: 22050 }],
  "door-open": ["ID 0224", 0.07, 0.75, -19, { out: 0.2 }],
  "door": ["ID 0224", 5.79, 6.6, -12, { out: 0.2 }],
  "wrong": ["ID 1585", 0.09, 0.47, -10.5],
  "siren": ["ID 0269", 0.02, 0.02 + 0.5554, -7.5, { times: 5, out: 0.35 }],
  "beeper": ["ID 0800", 0.15, 4.22, -9],
  "paper": ["ID 0164", 0.1, 0.5, -17, { out: 0.08 }],
  "crumple": ["ID 1220", 0.22, 1.3, -13, { out: 0.2 }],
  "heart": ["ID 0218", 2.69, 3.08, -12, { rate: 16000 }],
  "spotted": ["801224__", 0, 0.78, -9],
  "alert": ["554023__", 0, 0.208, -12.5],
  "hmm": ["818158__", 0.07, 0.42, -11],
  "snore": ["767487__", 60.4, 63.5, -9, { rate: 22050, out: 0.2 }],
  "snort": ["847843__", 0.12, 1.6, -13, { out: 0.2 }],
  "latch": ["364683__", 1.195, 1.45, -15, { out: 0.08 }],
  "rattle": ["829092__", 1.76, 2.23, -12],
  "card": ["875180__", 0, 0.1, -15],
  "muzak": ["883494__", 0, 64, -12, { rate: 22050, out: 0 }],  // loops as it is
  "gasp": ["536757__", 0.08, 0.25, -16],
};
const MOST = 0.97, SEAM = 0.025;

function read(file, rate, filter = "anull") {
  const r = spawnSync("ffmpeg", ["-v", "error", "-i", file, "-af", filter, "-ac", "1", "-ar", `${rate}`, "-f", "f32le", "-"], { maxBuffer: 1 << 30 });
  if (r.status !== 0) throw new Error(`ffmpeg: ${r.stderr}`);
  return new Float32Array(r.stdout.buffer.slice(r.stdout.byteOffset, r.stdout.byteOffset + r.stdout.length));
}

function write(file, x, rate) {
  const data = Buffer.alloc(44 + x.length * 2);
  data.write("RIFF", 0); data.writeUInt32LE(36 + x.length * 2, 4); data.write("WAVEfmt ", 8);
  data.writeUInt32LE(16, 16); data.writeUInt16LE(1, 20); data.writeUInt16LE(1, 22);
  data.writeUInt32LE(rate, 24); data.writeUInt32LE(rate * 2, 28); data.writeUInt16LE(2, 32); data.writeUInt16LE(16, 34);
  data.write("data", 36); data.writeUInt32LE(x.length * 2, 40);
  x.forEach((v, i) => data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), 44 + i * 2));
  fs.writeFileSync(file, data);
}

// Ears hardly notice the lowest tones, and notice high ones more.
export function loudness(file) {
  const rate = 16000, x = read(file, rate, "highpass=f=80,treble=g=4:f=1700"), long = rate / 10;
  let most = 1e-9;
  for (let from = 0; from === 0 || from + long <= x.length; from += long / 10) {
    let sum = 0;
    for (let i = from; i < Math.min(from + long, x.length); i++) sum += x[i] * x[i];
    most = Math.max(most, sum / long);
  }
  return 10 * Math.log10(most);
}

// Turns it up, and rounds off the few peaks that would go over.
const louder = (x, by) => x.map((v) => {
  const y = Math.abs(v * by), knee = 0.6;
  return Math.sign(v) * (y < knee ? y : knee + (MOST - knee) * Math.tanh((y - knee) / (MOST - knee)));
});

function cut(name, folder, to) {
  const [which, from, till, loud, { rate = 32000, out = 0.03, times = 1 } = {}] = CUTS[name];
  const found = fs.readdirSync(folder).filter((f) => f.includes(which));
  if (found.length !== 1) throw new Error(`${name}: ${found.length} files with "${which}" in ${folder}`);
  const all = read(path.join(folder, found[0]), rate), at = Math.round(from * rate), n = Math.round((till - from) * rate);
  let x = new Float32Array(Math.min(n * times, times > 1 ? Infinity : all.length - at));
  if (times === 1) x.set(all.subarray(at, at + x.length));
  else {  // the end of each turn goes over into the start of the next
    const seam = Math.round(SEAM * rate);
    for (let i = 0; i < x.length; i++) {
      const k = i % n;
      x[i] = i >= n && k < seam ? all[at + k] * Math.sqrt(k / seam) + (all[at + n + k] ?? 0) * Math.sqrt(1 - k / seam) : all[at + k];
    }
  }
  const last = Math.round(out * rate), first = out ? Math.round(0.002 * rate) : 0;
  x = x.map((v, i) => v * Math.min(1, first ? i / first : 1, last ? (x.length - 1 - i) / last : 1));
  const file = path.join(to, `${name}.wav`);
  write(file, x, rate);
  const by = 10 ** ((loud - loudness(file)) / 20), over = 20 * Math.log10(x.reduce((m, v) => Math.max(m, Math.abs(v)), 0) * by / MOST);
  write(file, louder(x, by), rate);
  console.log(`${name.padEnd(10)} ${(x.length / rate).toFixed(2).padStart(6)} s  ${loudness(file).toFixed(1).padStart(6)} dB${over > 0 ? `  peaks rounded off by ${over.toFixed(1)} dB` : ""}`);
}

if (process.argv[1] === import.meta.filename) {
  if (!process.argv[2]) throw new Error("Say which folder has the originals.");
  const to = path.join(import.meta.dirname, "../quest/sounds");
  for (const name of Object.keys(CUTS)) cut(name, process.argv[2], to);
}
