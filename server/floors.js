// Keeps finished buildings of every size in stock, so that a game usually starts at once.
import { Worker } from "node:worker_threads";
import { secureInt } from "./keys.js";

const STOCK = { 3: 2, 1: 1, 2: 1 }; // floors -> how many buildings
const SIZES = [3, 1, 2]; // the usual one first

export class Floors {
  constructor(seed = null) {
    this.seed = seed; // set to get the same building every time, for tests
    this.ready = { 1: [], 2: [], 3: [] };
    this.waiting = { 1: [], 2: [], 3: [] };
    this.making = 0; // the size being made
    this.hire();
    this.next();
  }

  hire() {
    this.worker = new Worker(new URL("./building/worker.js", import.meta.url));
    this.worker.unref();
    this.worker.on("message", (made) => {
      const size = this.making, first = this.waiting[size].shift();
      this.making = 0;
      if (first) first(made); else this.ready[size].push(made);
      this.next();
    });
    this.worker.on("error", (err) => { // one bad building mustn't end the server
      console.error(err);
      this.making = 0;
      this.hire();
      this.next();
    });
  }

  // One at a time, and what someone is waiting for goes first.
  next() {
    if (this.making) return;
    const size = SIZES.find((n) => this.waiting[n].length) ?? SIZES.find((n) => this.ready[n].length < STOCK[n]);
    if (!size) return;
    this.making = size;
    this.worker.postMessage({ seed: this.seed ?? secureInt(2 ** 32), floors: size });
  }

  // The next { building, mesh } with this many floors.
  take(size = 3) {
    const made = this.ready[size].shift(), promise = made ? Promise.resolve(made) : new Promise((ok) => this.waiting[size].push(ok));
    this.next();
    return promise;
  }

  // The top floor of some building, to look at.
  async sample() { return this.shown ??= (await this.take()).building.floors[0]; }
}
