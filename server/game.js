// One game: its state, its mission, and how far the player has got. Pure logic.
import { USUAL } from "../web/options.js";
import { score } from "../web/score.js";

const HACK_WAIT = 25_000; // between one hack and the next, for all phones together

export class Game {
  constructor() {
    this.state = "waiting"; // waiting | playing | won | lost
    this.run = 0; // counts missions, so late news from an earlier one is ignored
    this.mission = null;
    this.rules = USUAL; // what the host chose for this mission
    this.clear();
  }

  clear() {
    this.done = [];
    this.shot = 0; // on this floor; each floor gives new chances
    this.hits = 0; // in the whole game
    this.seen = 0; // times a guard was sure of it
    this.extras = []; // finds and freed people, as "3:note", and finds used up, as "3:key.used"
    this.hacks = []; // what rings now: "3:phone2", or "3:gate1" for the alarm of a door
    this.hackedAt = -Infinity;
    this.startedAt = 0;
    this.endedAt = 0;
    this.last = null; // the latest news, for the phones
  }

  start(mission, now = Date.now(), rules = USUAL) {
    if (this.state === "playing") return false;
    this.clear();
    this.mission = mission;
    this.rules = rules;
    this.state = "playing";
    this.run += 1;
    this.startedAt = now;
    return true;
  }

  // Back to the waiting page, when the player leaves.
  stop() {
    if (this.state === "waiting") return false;
    this.clear();
    this.mission = null;
    this.state = "waiting";
    return true;
  }

  // News from the headset. Returns true if everyone should hear it.
  news({ what, run, by } = {}, now = Date.now()) {
    if (this.state !== "playing" || run !== this.run) return false;
    const step = this.mission.steps.find((s) => s.id === what);
    if (step) {
      if (this.done.includes(what) || !(step.needs.every((s) => this.done.includes(s)) || this.#skeleton(step, by))) return false;
      this.done.push(what);
      if (what === this.mission.steps.at(-1).id) this.finish("won", now);
      else if (what.endsWith(":exit")) this.shot = 0;
    } else if (what === "shot") {
      this.shot += 1;
      this.hits += 1;
      if (this.rules.chances && this.shot >= this.rules.chances) this.finish("lost", now);
    } else if (what === "time") { // the headset's clock may be a moment ahead of this one
      if (!this.rules.limit || now - this.startedAt < this.rules.limit * 60_000 - 1500) return false;
      this.finish("lost", now);
    } else if (this.mission.extras?.includes(what)) {
      if (this.extras.includes(what)) return false;
      this.extras.push(what);
    } else if (typeof what === "string" && what.startsWith("fixed:")) { // a guard put it right, or it stopped by itself
      if (!this.hacks.includes(what.slice(6))) return false;
      this.hacks = this.hacks.filter((h) => h !== what.slice(6));
    } else if (what === "seen") this.seen += 1;
    else if (what !== "siren") return false;
    this.last = what;
    return true;
  }

  // The master key opens one door without its card or code.
  #skeleton(step, by) {
    if (by !== "key" || !step.id.includes(":gate")) return false;
    const used = `${step.id.split(":")[0]}:key.used`, mine = this.mission.extras?.filter((x) => x.endsWith(":key") && this.extras.includes(x) && !this.extras.includes(`${x}.used`)) ?? [];
    const key = mine.find((x) => `${x}.used` === used) ?? mine[0];
    if (!key) return false;
    this.extras.push(`${key}.used`);
    return true;
  }

  // A phone rings a telephone or sets off the alarm of a door. Returns true if it may.
  hack(what, now = Date.now()) {
    if (this.state !== "playing" || !this.mission.hacks?.includes(what) || this.hacks.includes(what) || now - this.hackedAt < HACK_WAIT) return false;
    this.hacks.push(what);
    this.hackedAt = now;
    this.last = `hack:${what}`;
    return true;
  }

  // Where the guards are now, for the phones, if the host wants that. Not kept.
  where({ run, floor, at } = {}) {
    if (this.state !== "playing" || run !== this.run || !this.rules.live || !Array.isArray(at)) return null;
    const list = at.slice(0, 8).filter((g) => Array.isArray(g) && g.length === 3 && g.every(Number.isFinite));
    return { t: "where", floor: Number(floor), at: list };
  }

  // The points, at the end.
  get score() {
    if (this.state !== "won" && this.state !== "lost") return null;
    const floors = this.rules.floors, left = this.done.filter((s) => /^\d:exit$/.test(s)).length, count = (test) => this.extras.filter(test).length;
    return score({
      won: this.state === "won", floors, left, seconds: Math.round((this.endedAt - this.startedAt) / 1000), seen: this.seen, hits: this.hits,
      captives: count((x) => x.endsWith(":captive")), finds: count((x) => !x.endsWith(":captive") && !x.endsWith(".used")),
    });
  }

  finish(state, now) {
    this.hacks = [];
    this.state = state;
    this.endedAt = now;
  }

  // Everything but the mission, which is big and is kept apart.
  save() {
    const { mission, ...rest } = this;
    return rest;
  }

  static load(saved, mission = null) {
    return Object.assign(new Game(), saved, { mission });
  }

  // Phones get papers, the headset gets the building. Never the other way round. The
  // mission is big and doesn't change, so it's only sent when `whole` is true.
  view(forHeadset, whole = true, now = Date.now()) {
    const { state, run, done, shot, hits, seen, extras, hacks, rules, score: points } = this;
    return {
      state, run, done, shot, hits, seen, extras, hacks, rules, last: this.last,
      hackIn: Math.ceil(Math.max(0, HACK_WAIT - (now - this.hackedAt)) / 1000), // seconds until the next hack
      ...(points && { score: points }),
      seconds: this.startedAt ? Math.round(((this.endedAt || now) - this.startedAt) / 1000) : 0,
      ...(whole && this.mission && (forHeadset ? { mission: this.mission.headset } : { papers: this.mission.papers })),
    };
  }
}
