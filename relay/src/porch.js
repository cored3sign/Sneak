import { DurableObject } from "cloudflare:workers";
import { LIMITS, PING, PONG, PROTOCOL, makeToken } from "../../server/keys.js";
import { refuse } from "./refuse.js";

const DAY_MS = 24 * 60 * 60 * 1000;
const MOST_GAMES = 20;
const MOST_HEADSETS = 20;

// One per internet address: the headsets there that are looking for a game, and the
// games they may ask to join, which are those whose creator is at the same address.
// Headsets are shown throwaway ids, never a game's real keys.
export class Porch extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair(PING, PONG));
    this.sql.exec("CREATE TABLE IF NOT EXISTS games (game_id TEXT PRIMARY KEY, id TEXT NOT NULL, name TEXT NOT NULL, at INTEGER NOT NULL)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS refused (game_id TEXT PRIMARY KEY, until INTEGER NOT NULL)");
  }

  #list() {
    const games = this.sql.exec("SELECT id, name FROM games ORDER BY at LIMIT ?", MOST_GAMES).toArray();
    return JSON.stringify({ t: "nearby", v: PROTOCOL, games });
  }

  #tellAll() {
    const list = this.#list();
    for (const ws of this.ctx.getWebSockets()) trySend(ws, list);
  }

  // ---- from games

  async open(gameId, name) {
    this.sql.exec("INSERT INTO games (game_id, id, name, at) VALUES (?, ?, ?, ?) ON CONFLICT (game_id) DO UPDATE SET name = excluded.name, at = excluded.at", gameId, makeToken(), name, Date.now());
    if ((await this.ctx.storage.getAlarm()) === null) await this.ctx.storage.setAlarm(Date.now() + DAY_MS);
    this.#tellAll();
  }

  close(gameId) {
    this.sql.exec("DELETE FROM games WHERE game_id = ?", gameId);
    this.#tellAll();
  }

  // The answer to a headset's knock. `pass` is the game's keys, or null for no. After a
  // real no, this address must wait before it asks that game again.
  answer(knockId, gameId, pass, wait) {
    const ws = this.ctx.getWebSockets().find((s) => s.deserializeAttachment()?.id === knockId);
    ws?.serializeAttachment(null);
    if (!pass && wait) this.sql.exec("INSERT OR REPLACE INTO refused (game_id, until) VALUES (?, ?)", gameId, Date.now() + LIMITS.refusedMs);
    if (ws) trySend(ws, JSON.stringify(pass ? { t: "admitted", ...pass } : { t: "refused", why: wait ? "no" : "gone" }));
  }

  // ---- from headsets

  async fetch() {
    if (this.ctx.getWebSockets().length >= MOST_HEADSETS) return refuse("other", "Too many headsets are looking for a game here.");
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server);
    server.send(this.#list());
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, data) {
    if (typeof data !== "string" || data.length > 2000) return;
    let list;
    try { list = [JSON.parse(data)].flat(); } catch { return; }
    const m = list.slice(0, 8).find((x) => x?.t === "knock" && typeof x.id === "string");
    const gameId = m && this.sql.exec("SELECT game_id FROM games WHERE id = ?", m.id).toArray()[0]?.game_id;
    if (!gameId) return;
    await this.#giveUp(ws);
    const until = this.sql.exec("SELECT until FROM refused WHERE game_id = ?", gameId).toArray()[0]?.until ?? 0;
    const id = makeToken();
    ws.serializeAttachment({ id, gameId });
    const wait = Date.now() < until;
    const number = wait ? null : await this.#game(gameId).knock(id, this.ctx.id.toString());
    if (!number) ws.serializeAttachment(null);
    trySend(ws, JSON.stringify(!number ? { t: "refused", why: wait ? "no" : "gone" } : { t: "knocking", number }));
    if (number === false) this.close(gameId);
  }

  async webSocketClose(ws, code) {
    try { ws.close(code === 1005 || code === 1006 ? 1000 : code); } catch { /* already closed */ }
    await this.#giveUp(ws);
  }

  webSocketError(ws) {
    return this.webSocketClose(ws, 1011);
  }

  #game(gameId) {
    return this.env.GAMES.get(this.env.GAMES.idFromName(gameId));
  }

  // The headset asked someone else, or went away.
  async #giveUp(ws) {
    const knock = ws.deserializeAttachment();
    if (!knock) return;
    ws.serializeAttachment(null);
    await this.#game(knock.gameId).knockGone(knock.id);
  }

  // Once a day, forgets games that failed to say they had closed.
  async alarm() {
    const now = Date.now();
    this.sql.exec("DELETE FROM games WHERE at < ?", now - DAY_MS);
    this.sql.exec("DELETE FROM refused WHERE until < ?", now);
    if (this.sql.exec("SELECT COUNT(*) AS n FROM games").one().n > 0) await this.ctx.storage.setAlarm(now + DAY_MS);
  }
}

function trySend(ws, data) {
  try { ws.send(data); } catch { /* it's closing; webSocketClose follows */ }
}
