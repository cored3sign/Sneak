import { DurableObject } from "cloudflare:workers";
import { CODE_GUESSES, CREATES, countEvent, isLocked, makeCode, makeToken } from "../../server/keys.js";

const DAY_MS = 24 * 60 * 60 * 1000;

// One per deployment. Maps headset codes to games, and counts wrong codes and new
// games per address. It's only used when creating or joining a game, never while playing.
export class Directory extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS codes (code TEXT PRIMARY KEY, game_id TEXT NOT NULL, at INTEGER NOT NULL)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS events (k TEXT PRIMARY KEY, count INTEGER NOT NULL, first INTEGER NOT NULL, until INTEGER NOT NULL)");
  }

  // The tests create many games from one address, and set a higher limit.
  get #creates() {
    return { ...CREATES, max: Number(this.env.CREATES_MAX) || CREATES.max };
  }

  #event(k) {
    return this.sql.exec("SELECT count, first, until FROM events WHERE k = ?", k).toArray()[0];
  }

  #count(k, rule) {
    const r = countEvent(this.#event(k), rule);
    this.sql.exec("INSERT OR REPLACE INTO events (k, count, first, until) VALUES (?, ?, ?, ?)", k, r.count, r.first, r.until);
  }

  #idOf(code) {
    return this.sql.exec("SELECT game_id FROM codes WHERE code = ?", code).toArray()[0]?.game_id;
  }

  async create(address) {
    const k = `create ${address}`;
    if (isLocked(this.#event(k))) return null;
    this.#count(k, this.#creates);
    const code = makeCode((c) => this.#idOf(c) !== undefined);
    const id = makeToken();
    this.sql.exec("INSERT INTO codes (code, game_id, at) VALUES (?, ?, ?)", code, id, Date.now());
    if ((await this.ctx.storage.getAlarm()) === null) await this.ctx.storage.setAlarm(Date.now() + DAY_MS / 2);
    return { code, id, resumeKey: makeToken(), hostKey: makeToken() };
  }

  find(address, code) {
    const k = `guess ${address}`;
    if (isLocked(this.#event(k))) return { why: "locked", msg: "Too many wrong codes. Wait five minutes and try again." };
    const id = this.#idOf(code);
    if (id) return { id };
    this.#count(k, CODE_GUESSES);
    return { why: "no-game", msg: "There’s no game with that code." };
  }

  release(code, id) {
    this.sql.exec("DELETE FROM codes WHERE code = ? AND game_id = ?", code, id);
  }

  // Twice a day, forget old addresses, and any codes whose game failed to release them.
  async alarm() {
    const now = Date.now();
    this.sql.exec("DELETE FROM events WHERE first < ? AND until < ?", now - CREATES.windowMs, now);
    this.sql.exec("DELETE FROM codes WHERE at < ?", now - 2 * DAY_MS);
    const left = this.sql.exec("SELECT (SELECT COUNT(*) FROM codes) + (SELECT COUNT(*) FROM events) AS n").one().n;
    if (left > 0) await this.ctx.storage.setAlarm(now + DAY_MS / 2);
  }
}
