// Builds public/ for Cloudflare: the pages from web/, and a stock of finished buildings.
// A building takes seconds to make and Cloudflare allows milliseconds, so they're made
// here. They're kept until the code that makes them changes.
//   STOCK=n makes another number of them, of each size
import crypto from "node:crypto";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { Worker } from "node:worker_threads";
import zlib from "node:zlib";
import { planOf, withGuards } from "../server/mission.js";

if (process.env.RELAY_BUILT) process.exit(0); // the tests build once, for several servers

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const out = path.join(root, "relay/public"), stock = path.join(out, "buildings");
const STOCK = Number(process.env.STOCK) || 30;

await fs.mkdir(stock, { recursive: true });
for (const name of await fs.readdir(out)) if (name !== "buildings") await fs.rm(path.join(out, name), { recursive: true });
await fs.cp(path.join(root, "web"), path.join(out, "static"), { recursive: true, filter: (src) => !/\.(html|test\.js)$/.test(src) });
await fs.copyFile(path.join(root, "web/home.html"), path.join(out, "index.html"));
await fs.copyFile(path.join(root, "web/play.html"), path.join(out, "play.html"));
const css = await fs.readFile(path.join(root, "web/style.css"), "utf8");
for (const [, font] of css.matchAll(/\/fonts\/([\w.-]+)/g)) {
  await fs.cp(path.join(root, "node_modules/@fontsource/barlow-semi-condensed/files", font), path.join(out, "fonts", font));
}
await fs.writeFile(path.join(out, "_headers"), `/*
  Content-Security-Policy: default-src 'self'; connect-src 'self' wss: ws:; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'
  X-Content-Type-Options: nosniff
  Referrer-Policy: no-referrer
`);

// ---------------------------------------------------------------- buildings
const code = path.join(root, "server/building");
const hash = crypto.createHash("sha256");
for (const name of (await fs.readdir(code)).sort()) if (!name.endsWith(".test.js")) hash.update(name).update(await fs.readFile(path.join(code, name)));
const made = hash.digest("hex"), stamp = path.join(stock, "made-by.txt");
if (await fs.readFile(stamp, "utf8").catch(() => "") !== made) {
  await fs.rm(stock, { recursive: true });
  await fs.mkdir(stock);
  await fs.writeFile(stamp, made);
}
const have = new Set(await fs.readdir(stock));
const seeds = [3, 2, 1].flatMap((floors) => Array.from({ length: STOCK }, (_, i) => `${floors}-${i + 1}`)); // the biggest first
const missing = seeds.filter((s) => !have.has(`${s}.json`));
if (missing.length) console.log(`Making ${missing.length} buildings. This takes a few minutes the first time.`);
const pack = promisify(zlib.gzip), unpack = promisify(zlib.gunzip);
const next = () => missing.shift();
await Promise.all(Array.from({ length: Math.min(missing.length, Math.max(1, os.availableParallelism() - 1)) }, async () => {
  const worker = new Worker(new URL("../server/building/worker.js", import.meta.url));
  for (let seed; (seed = next()) !== undefined;) {
    const { building, mesh } = await new Promise((ok, no) => {
      worker.removeAllListeners().once("message", ok).once("error", no);
      const [floors, number] = seed.split("-").map(Number);
      worker.postMessage({ seed: number, floors });
    });
    await fs.writeFile(path.join(stock, `${seed}.bin`), await pack(await unpack(mesh), { level: 9 }));
    await fs.writeFile(path.join(stock, `${seed}.json`), JSON.stringify(building)); // last: it says this one is finished
  }
  await worker.terminate();
}));
await fs.writeFile(path.join(stock, "list.json"), JSON.stringify(seeds));
const first = JSON.parse(await fs.readFile(path.join(stock, "3-1.json"), "utf8"));
await fs.writeFile(path.join(out, "sample.json"), JSON.stringify(planOf(withGuards(first.floors[0], 1)))); // for the picture on the first page
console.log(`Built relay/public with ${seeds.length} buildings`);
