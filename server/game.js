// One game: its state, its mission, and how far the player has got. Pure logic.
import { USUAL } from "../web/options.js";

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
  news({ what, run } = {}, now = Date.now()) {
    if (this.state !== "playing" || run !== this.run) return false;
    const step = this.mission.steps.find((s) => s.id === what);
    if (step) {
      if (this.done.includes(what) || !step.needs.every((s) => this.done.includes(s))) return false;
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
    } else if (what !== "seen" && what !== "siren") return false;
    this.last = what;
    return true;
  }

  finish(state, now) {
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
    const { state, run, done, shot, hits, rules } = this;
    return {
      state, run, done, shot, hits, rules, last: this.last,
      seconds: this.startedAt ? Math.round(((this.endedAt || now) - this.startedAt) / 1000) : 0,
      ...(whole && this.mission && (forHeadset ? { mission: this.mission.headset } : { papers: this.mission.papers })),
    };
  }
}
