import { DurableObject } from "cloudflare:workers";
import { LIMITS, PING, PONG, PROTOCOL, secureInt } from "../../server/keys.js";
import { Game } from "../../server/game.js";
import { dealBuilding } from "../../server/mission.js";
import { cleanOptions } from "../../web/options.js";
import { refuse } from "./refuse.js";

const MAX_AGE_MS = 24 * 60 * 60 * 1000;
const MAX_MESSAGES_PER_SECOND = 60; // from one connection; a headset that was away catches up at once
const ENDED = "This game has ended. Ask for a new QR code.";

// One per game. It uses hibernating WebSockets, so a quiet game costs nothing while its
// phones stay connected. Hibernating clears memory, so everything that matters is saved.
export class GameObject extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair(PING, PONG)); // answered without waking the game
    this.counts = new WeakMap(); // socket -> messages in this second
    this.starting = false;
    this.telling = Promise.resolve(); // see #listOnPorches
    ctx.blockConcurrencyWhile(async () => {
      const saved = await ctx.storage.get(["meta", "game", "mission", "seeds", "knocks", "listed"]);
      this.meta = saved.get("meta") ?? null; // { code, id, resumeKey, hostKey, at, idleAt }; null if the game doesn't exist
      this.game = Game.load(saved.get("game"), saved.get("mission"));
      this.seeds = saved.get("seeds") ?? []; // buildings used in this game, as "3-17", the present one last
      this.knocks = saved.get("knocks") ?? {}; // id -> { number, porch }
      this.listed = saved.get("listed") ?? {}; // porch -> the name shown there
    });
  }

  async init({ code, id, resumeKey, hostKey }) {
    const now = Date.now();
    this.meta = { code, id, resumeKey, hostKey, at: now, idleAt: now + LIMITS.idleMs };
    this.ctx.storage.put("meta", this.meta);
    await this.ctx.storage.setAlarm(this.meta.idleAt);
  }

  // Which building the headset may fetch.
  buildingFor(key) {
    return this.meta && key === this.meta.resumeKey ? this.seeds.at(-1) ?? null : null;
  }

  // ---------------------------------------------------------------- telling people

  #sockets(role, except) {
    return this.ctx.getWebSockets(role).filter((ws) => ws !== except && ws.readyState === WebSocket.OPEN);
  }

  #hosts(except) {
    return this.#sockets("phone", except).filter((ws) => ws.deserializeAttachment().host);
  }

  #send(sockets, msg) {
    const data = JSON.stringify(msg);
    for (const ws of sockets) {
      try { ws.send(data); } catch { /* it's closing; webSocketClose follows */ }
    }
  }

  #sharePeople(except) {
    this.#send(this.#sockets(undefined, except), {
      t: "people", quest: this.#sockets("quest", except).length > 0,
      phones: this.#sockets("phone", except).map((ws) => ws.deserializeAttachment().name),
    });
  }

  #shareGame(whole = false) {
    this.ctx.storage.put("game", this.game.save());
    this.#send(this.#sockets("quest"), { t: "game", game: this.game.view(true, whole) });
    this.#send(this.#sockets("phone"), { t: "game", game: this.game.view(false, whole) });
  }

  // ---------------------------------------------------------------- coming in

  async fetch(request) {
    const role = request.headers.get("x-role");
    if (!this.meta) return refuse("ended", ENDED);
    if (role === "phone" && this.#sockets("phone").length >= LIMITS.maxPhones) return refuse("full", "This game is full.");
    if (role === "quest") {
      const current = this.#sockets("quest");
      const known = request.headers.get("x-resume") === this.meta.resumeKey;
      if (request.headers.get("x-let-in") && !known) return refuse("ended", "This game has ended.");
      // Only the headset that already has the place may replace its own dropped connection.
      if (current.length && !known) return refuse("taken", "Another headset is already in this game.");
      for (const ws of current) ws.close(4001, "replaced");
    }

    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, [role]);
    server.serializeAttachment(role === "quest" ? {} : { name: decodeURIComponent(request.headers.get("x-name") ?? ""), porch: request.headers.get("x-porch") });
    if (role === "quest") this.#send([server], { t: "joined", v: PROTOCOL, resume: this.meta.resumeKey, id: this.meta.id });
    this.#send([server], { t: "game", game: this.game.view(role === "quest") });
    this.#sharePeople();
    if (role === "quest") {
      for (const id of Object.keys(this.knocks)) await this.#endKnock(id, false, false);
      await this.#listOnPorches();
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, data) {
    if (!this.meta || ws.readyState !== WebSocket.OPEN) return;
    if (typeof data !== "string" || data.length > LIMITS.maxFrameBytes || this.#tooMany(ws)) return;
    let list;
    try { list = [JSON.parse(data)].flat().slice(0, 32); } catch { return; }
    const isQuest = this.ctx.getTags(ws).includes("quest");
    for (const m of list) {
      if (!m || typeof m !== "object") continue;
      if (!isQuest) await this.#fromPhone(ws, m);
      else if (m.t === "news" && this.game.news(m)) this.#shareGame();
      else if (m.t === "leave" && this.game.stop()) this.#shareGame();
      else if (m.t === "where") { const where = this.game.where(m); if (where) this.#send(this.#sockets("phone"), where); }
    }
  }

  #tooMany(ws) {
    const second = Math.floor(Date.now() / 1000), c = this.counts.get(ws);
    const n = c?.second === second ? c.n + 1 : 1;
    this.counts.set(ws, { second, n });
    return n > MAX_MESSAGES_PER_SECOND;
  }

  async #fromPhone(ws, m) {
    const me = ws.deserializeAttachment();
    if (m.t === "host" && m.key === this.meta.hostKey && !me.host) {
      ws.serializeAttachment({ ...me, host: true });
      this.#send([ws], { t: "hosting" });
      for (const [id, { number }] of Object.entries(this.knocks)) this.#send([ws], { t: "knock", id, number });
      await this.#listOnPorches();
    } else if (m.t === "hack") {
      if (this.#sockets("quest").length && this.game.hack(m.what)) this.#shareGame();
    } else if (!me.host) {
      return;
    } else if (m.t === "admit" && typeof m.id === "string") {
      await this.#endKnock(m.id, m.ok === true, true);
    } else if (m.t === "start") {
      await this.#start(cleanOptions(m.options));
    }
  }

  async webSocketClose(ws, code) {
    try { ws.close(code === 1005 || code === 1006 ? 1000 : code); } catch { /* already closed */ }
    if (!this.meta) return;
    this.#sharePeople(ws);
    if (!this.#hosts(ws).length) for (const id of Object.keys(this.knocks)) await this.#endKnock(id, false, false); // nobody is left to answer
    await this.#listOnPorches(ws);
    if (!this.#sockets(undefined, ws).length) await this.#stayUntil(Date.now() + LIMITS.idleMs);
  }

  webSocketError(ws) {
    return this.webSocketClose(ws, 1011);
  }

  // ---------------------------------------------------------------- a new game
  // Making a building takes seconds of computing, so they're made beforehand (build.mjs)
  // and picked here. The secrets are dealt anew each time.

  async #start(options) {
    if (this.starting || this.game.state === "playing" || !this.#sockets("quest").length) return;
    this.starting = true;
    try {
      const file = async (name) => (await this.env.ASSETS.fetch(`https://assets/buildings/${name}.json`)).json();
      const all = (await file("list")).filter((s) => s.startsWith(`${options.floors}-`));
      const fresh = all.filter((s) => !this.seeds.includes(s));
      const from = fresh.length ? fresh : all.filter((s) => s !== this.seeds.at(-1));
      const wanted = Number(this.env.SNEAK_SEED); // set only by the tests
      const seed = wanted ? `${options.floors}-${wanted}` : from[secureInt(from.length)];
      const mission = dealBuilding(await file(seed), options);
      if (!this.meta || !this.#sockets("quest").length || !this.game.start(mission, Date.now(), options)) return;
      this.seeds = [...(fresh.length ? this.seeds : this.seeds.filter((s) => !all.includes(s))), seed];
      this.ctx.storage.put({ mission, seeds: this.seeds });
      this.#shareGame(true);
    } finally {
      this.starting = false;
    }
  }

  // ---------------------------------------------------------------- letting a headset in
  // A headset without a code waits on the porch of its internet address (porch.js). The
  // host checks the number on both screens, then lets it in.

  // Lists this game where its host is, while it has no headset.
  async #listOnPorches(except) {
    const want = {};
    if (this.meta && !this.#sockets("quest", except).length) {
      for (const ws of this.#hosts(except)) {
        const { porch, name } = ws.deserializeAttachment();
        want[porch] ??= name;
      }
    }
    const before = this.listed;
    this.listed = want;
    this.ctx.storage.put("listed", want);
    const id = this.meta?.id ?? this.endedId;
    // One after another: when everyone leaves at once, "open" and "close" follow each other
    // closely, and could arrive the wrong way round.
    const tell = async () => {
      for (const porch in want) if (before[porch] !== want[porch]) await this.#porch(porch).open(id, want[porch]);
      for (const porch in before) if (!(porch in want)) await this.#porch(porch).close(id);
    };
    await (this.telling = this.telling.then(tell, tell));
  }

  #porch(id) {
    return this.env.PORCHES.get(this.env.PORCHES.idFromString(id));
  }

  // Returns the number to show on both screens, null for no, or false if this game
  // shouldn't be on the porch at all.
  knock(id, porch) {
    const hosts = this.#hosts();
    const taken = Object.values(this.knocks).map((k) => k.number);
    if (!this.meta || !hosts.length || this.#sockets("quest").length) return false;
    if (taken.length >= LIMITS.maxKnocks) return null;
    let number;
    do number = 10 + secureInt(90); while (taken.includes(number));
    this.knocks[id] = { number, porch };
    this.ctx.storage.put("knocks", this.knocks);
    this.#send(hosts, { t: "knock", id, number });
    return number;
  }

  knockGone(id) {
    if (!Object.hasOwn(this.knocks, id)) return;
    delete this.knocks[id];
    this.ctx.storage.put("knocks", this.knocks);
    this.#send(this.#hosts(), { t: "knock-over", id });
  }

  async #endKnock(id, ok, wait) {
    if (!Object.hasOwn(this.knocks, id)) return;
    const { porch } = this.knocks[id];
    this.knockGone(id);
    const free = !this.#sockets("quest").length;
    const pass = ok && free ? { id: this.meta.id, resume: this.meta.resumeKey } : null;
    await this.#porch(porch).answer(id, this.meta.id, pass, wait && free);
    if (pass) for (const other of Object.keys(this.knocks)) await this.#endKnock(other, false, false); // there's a place for one
  }

  // ---------------------------------------------------------------- time

  async #stayUntil(idleAt) {
    this.meta.idleAt = idleAt;
    this.ctx.storage.put("meta", this.meta);
    await this.ctx.storage.setAlarm(idleAt);
  }

  // Everyone has been gone for a while, or it has been a day.
  async alarm() {
    if (!this.meta) return;
    const now = Date.now();
    if (now < this.meta.idleAt) return this.ctx.storage.setAlarm(this.meta.idleAt);
    if (this.#sockets().length && now - this.meta.at < MAX_AGE_MS) return this.#stayUntil(now + LIMITS.idleMs);
    const { code, id } = this.meta;
    for (const k of Object.keys(this.knocks)) await this.#endKnock(k, false, false);
    await this.env.DIRECTORY.get(this.env.DIRECTORY.idFromName("directory")).release(code, id);
    this.endedId = id;
    this.meta = null;
    await this.#listOnPorches();
    for (const ws of this.#sockets()) {
      this.#send([ws], { t: "error", why: "ended", msg: ENDED });
      ws.close(4000, `ended: ${ENDED}`);
    }
    await this.ctx.storage.deleteAll();
    this.game = new Game();
    this.seeds = [];
  }
}
