// One game: its state, its mission, and how far the player has got. Pure logic.
import { dealMission, STEPS } from "./mission.js";

export const CHANCES = 3;
// What must be done before each step can count.
const NEEDS = { power: [], door: ["power"], card: ["door"], alarm: ["door"], exit: ["card", "alarm"] };

export class Game {
  constructor({ deal = dealMission } = {}) {
    this.deal = deal;
    this.state = "waiting"; // waiting | playing | won | lost
    this.run = 0; // counts missions, so late news from an earlier one is ignored
    this.mission = null;
    this.clear();
  }

  clear() {
    this.done = [];
    this.shot = 0;
    this.startedAt = 0;
    this.endedAt = 0;
    this.last = null; // the latest news, for the phones
  }

  start(now = Date.now()) {
    if (this.state === "playing") return false;
    this.clear();
    this.mission = this.deal();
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
    if (STEPS.includes(what)) {
      if (this.done.includes(what) || !NEEDS[what].every((s) => this.done.includes(s))) return false;
      this.done.push(what);
      if (what === "exit") this.finish("won", now);
    } else if (what === "shot") {
      this.shot += 1;
      if (this.shot >= CHANCES) this.finish("lost", now);
    } else if (what !== "seen" && what !== "siren") return false;
    this.last = what;
    return true;
  }

  finish(state, now) {
    this.state = state;
    this.endedAt = now;
  }

  // Phones get papers, the headset gets the building. Never the other way round.
  view(forHeadset, now = Date.now()) {
    const { state, run, done, shot } = this;
    return {
      state, run, done, shot, chances: CHANCES, last: this.last,
      seconds: this.startedAt ? Math.round(((this.endedAt || now) - this.startedAt) / 1000) : 0,
      ...(this.mission && (forHeadset ? { mission: this.mission.headset } : { papers: this.mission.papers })),
    };
  }
}
