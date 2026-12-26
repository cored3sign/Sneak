// Sneak's server, for playing on home Wi-Fi: the phones' pages, a WebSocket for everyone,
// and a UDP responder so the headset can find this computer.
//
//   HTTP + WebSocket : PORT (default 8797)
//   UDP discovery    : DISCOVERY_PORT (default 8798)
import http from "node:http";
import dgram from "node:dgram";
import os from "node:os";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { WebSocketServer } from "ws";
import QRCode from "qrcode";
import { Game } from "./game.js";
import { Floors } from "./floors.js";
import { dealBuilding, planOf, withGuards } from "./mission.js";
import { cleanOptions } from "../web/options.js";
import {
  LIMITS, PING, PONG, PROTOCOL, TOKEN_RE, CODE_GUESSES, makeCode, makeToken, secureInt, countEvent, isLocked, cleanName,
} from "./keys.js";

const PORT = Number(process.env.PORT) || 8797;
const DISCOVERY_PORT = Number(process.env.DISCOVERY_PORT) || 8798;
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const WEB = path.join(ROOT, "web");
const FONTS = path.join(ROOT, "node_modules/@fontsource/barlow-semi-condensed/files");

export function lanAddress() {
  for (const list of Object.values(os.networkInterfaces())) {
    for (const a of list ?? []) if (a.family === "IPv4" && !a.internal && !a.address.startsWith("169.254.")) return a.address;
  }
  return "127.0.0.1";
}

// ---------------------------------------------------------------- HTTP

const TYPES = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml", ".json": "application/json", ".woff2": "font/woff2", ".wav": "audio/wav",
};

function notFound(res) {
  res.writeHead(404, { "content-type": "text/plain" });
  res.end("Not found");
}

async function sendFile(res, base, rel) {
  const file = path.resolve(base, "." + path.posix.normalize("/" + rel));
  if (!file.startsWith(base + path.sep)) return notFound(res);
  try {
    const body = await fs.readFile(file);
    res.writeHead(200, { "content-type": TYPES[path.extname(file)] ?? "application/octet-stream", "cache-control": "no-cache" });
    res.end(body);
  } catch {
    notFound(res);
  }
}

function json(res, status, data) {
  res.writeHead(status, { "content-type": "application/json" });
  res.end(JSON.stringify(data));
}

const server = http.createServer(async (req, res) => {
  try {
    await answer(req, res);
  } catch (err) {
    console.error(err);
    if (res.headersSent) res.destroy(); else json(res, 500, { error: "server" });
  }
});

async function answer(req, res) {
  if (!URL.canParse(req.url, "http://x")) return json(res, 400, { error: "bad address" });
  const p = new URL(req.url, "http://x").pathname;
  if (req.method === "POST" && p === "/api/games") {
    if (!sameOrigin(req.headers.origin)) return json(res, 403, { error: "forbidden" });
    if (games.size >= LIMITS.maxGames) return json(res, 503, { error: "This server has too many open games. Try again later." });
    const entry = {
      code: makeCode((c) => games.has(c)), game: new Game(), quest: null, phones: new Set(), knocks: new Map(), touched: Date.now(),
      gameId: makeToken(), resumeKey: makeToken(), hostKey: makeToken(),
    };
    games.set(entry.code, entry);
    byId.set(entry.gameId, entry);
    const joinUrl = `http://${lanAddress()}:${PORT}/g/${entry.gameId}`;
    return json(res, 201, { id: entry.gameId, code: entry.code, hostKey: entry.hostKey, joinUrl, qr: await QRCode.toString(joinUrl, { type: "svg", margin: 1 }) });
  }
  if (req.method !== "GET") return notFound(res);
  if (p === "/api/hello") return json(res, 200, { app: "sneak", v: PROTOCOL });
  if (p === "/") return sendFile(res, WEB, "home.html");
  if (p.startsWith("/g/") && TOKEN_RE.test(p.slice(3))) return sendFile(res, WEB, "play.html");
  if (p === "/sample.json") return json(res, 200, planOf(withGuards(await floors.sample(), 1))); // for the picture on the first page
  if (p.startsWith("/building/")) {
    // The rooms themselves, for the headset only: its key is in a header.
    const entry = byId.get(p.slice("/building/".length));
    if (!entry?.mesh || req.headers["x-key"] !== entry.resumeKey) return notFound(res);
    res.writeHead(200, { "content-type": "application/octet-stream", "content-encoding": "gzip", "content-length": entry.mesh.length, "cache-control": "no-store" });
    return res.end(entry.mesh);
  }
  if (p.startsWith("/fonts/")) return sendFile(res, FONTS, p.slice("/fonts/".length));
  if (p.startsWith("/static/")) return sendFile(res, WEB, p.slice("/static/".length));
  notFound(res);
}

// Browsers send an Origin header; only our own pages may connect or create games. The
// headset app is a native client and sends none.
function sameOrigin(origin) {
  return !origin || [lanAddress(), "localhost", "127.0.0.1"].some((h) => origin === `http://${h}:${PORT}`);
}

// ---------------------------------------------------------------- games

const floors = new Floors(process.env.SNEAK_SEED ? Number(process.env.SNEAK_SEED) : null);
const games = new Map(); // code -> entry
const byId = new Map(); // gameId -> entry
const failures = new Map(); // address -> wrong headset codes

const send = (ws, msg) => { if (ws?.readyState === 1) ws.send(JSON.stringify(msg)); };
const hostsOf = (entry) => [...entry.phones].filter((p) => p.host);

function tellPhones(entry, msg) { for (const p of entry.phones) send(p, msg); }

function shareGame(entry, whole = false) {
  send(entry.quest, { t: "game", game: entry.game.view(true, whole) });
  tellPhones(entry, { t: "game", game: entry.game.view(false, whole) });
}

async function startGame(entry, wanted) {
  if (!entry.quest || entry.starting || entry.game.state === "playing") return;
  entry.starting = true;
  const options = cleanOptions(wanted);
  const { building, mesh } = await floors.take(options.floors);
  entry.starting = false;
  if (!entry.quest || !entry.game.start(dealBuilding(building, options), Date.now(), options)) return;
  entry.mesh = mesh;
  shareGame(entry, true);
}

function sharePeople(entry) {
  const msg = { t: "people", quest: !!entry.quest, phones: [...entry.phones].map((p) => p.name) };
  send(entry.quest, msg);
  tellPhones(entry, msg);
}

setInterval(() => {
  const now = Date.now();
  for (const e of games.values()) {
    if (e.quest || e.phones.size || now - e.touched < LIMITS.idleMs) continue;
    games.delete(e.code);
    byId.delete(e.gameId);
  }
  for (const [k, until] of refusals) if (now > until) refusals.delete(k);
  for (const [ip, f] of failures) if (now > f.until && now - f.first > CODE_GUESSES.windowMs) failures.delete(ip);
}, 60_000).unref();

// ---------------------------------------------------------------- WebSocket

const wss = new WebSocketServer({ server, path: "/ws", maxPayload: LIMITS.maxFrameBytes, verifyClient: ({ origin }) => sameOrigin(origin) });

// One bad message mustn't end everyone's game.
function listen(ws, use) {
  ws.on("message", (data) => {
    if (String(data) === PING) return ws.send(PONG);
    try {
      for (const m of [JSON.parse(data)].flat().slice(0, 32)) if (m && typeof m === "object") use(m);
    } catch (err) {
      if (!(err instanceof SyntaxError)) console.error(err);
    }
  });
}

wss.on("connection", (ws, req) => {
  ws.on("error", (err) => console.warn(`WebSocket error: ${err.message}`));
  const q = new URL(req.url, "http://x").searchParams;
  const role = q.get("role"), key = q.get("game") ?? "", ip = req.socket.remoteAddress ?? "";
  const fail = (why, msg) => {
    send(ws, { t: "error", why, msg });
    ws.close(4000, `${why}: ${msg}`); // the headset can miss a message that comes with the close
  };

  if (role === "quest" || role === "nearby") {
    if (Number(q.get("v")) !== PROTOCOL) return fail("version", "The headset app and the server are different versions. Update both.");
    if (role === "nearby") return lookNearby(ws, ip);
    const resume = q.get("resume");
    if (TOKEN_RE.test(key)) {
      const entry = byId.get(key);
      if (!entry || resume !== entry.resumeKey) return fail("ended", "This game has ended.");
      entry.quest?.close(4001, "replaced");
      return seatHeadset(entry, ws);
    }
    if (isLocked(failures.get(ip))) return fail("locked", "Too many wrong codes. Wait five minutes and try again.");
    const entry = games.get(key);
    if (!entry) {
      failures.set(ip, countEvent(failures.get(ip), CODE_GUESSES));
      return fail("no-game", "There’s no game with that code.");
    }
    if (entry.quest) return fail("taken", "Another headset is already in this game.");
    return seatHeadset(entry, ws);
  }

  if (role === "phone") {
    const entry = byId.get(key);
    if (!entry) return fail("ended", "This game has ended. Ask for a new QR code.");
    if (entry.phones.size >= LIMITS.maxPhones) return fail("full", "This game is full.");
    ws.name = cleanName(q.get("name"));
    entry.phones.add(ws);
    send(ws, { t: "game", game: entry.game.view(false) });
    sharePeople(entry);
    listen(ws, (m) => fromPhone(entry, ws, m));
    ws.on("close", () => {
      entry.phones.delete(ws);
      entry.touched = Date.now();
      sharePeople(entry);
      if (!hostsOf(entry).length) for (const k of [...entry.knocks.values()]) endKnock(k, false, false); // nobody is left to answer
      listNearby();
    });
    return;
  }
  fail("other", "Unknown role.");
});

function seatHeadset(entry, ws) {
  entry.quest = ws;
  send(ws, { t: "joined", v: PROTOCOL, resume: entry.resumeKey, id: entry.gameId });
  send(ws, { t: "game", game: entry.game.view(true) });
  sharePeople(entry);
  for (const k of [...entry.knocks.values()]) endKnock(k, false, false);
  listNearby();
  listen(ws, (m) => {
    if (entry.quest !== ws) return;
    entry.touched = Date.now();
    if (m.t === "news" && entry.game.news(m)) shareGame(entry);
    if (m.t === "leave" && entry.game.stop()) shareGame(entry);
    if (m.t === "where") { const where = entry.game.where(m); if (where) tellPhones(entry, where); }
  });
  ws.on("close", () => {
    if (entry.quest !== ws) return;
    entry.quest = null;
    sharePeople(entry);
    listNearby();
  });
}

function fromPhone(entry, ws, m) {
  if (m.t === "host" && m.key === entry.hostKey && !ws.host) {
    ws.host = true;
    send(ws, { t: "hosting" });
    for (const { id, number } of entry.knocks.values()) send(ws, { t: "knock", id, number });
    listNearby();
  } else if (m.t === "hack") {
    if (entry.quest && entry.game.hack(m.what)) shareGame(entry);
  } else if (!ws.host) {
    return;
  } else if (m.t === "admit") {
    const knock = entry.knocks.get(m.id);
    if (knock) endKnock(knock, m.ok === true);
  } else if (m.t === "start") {
    startGame(entry, m.options).catch(console.error);
  }
}

// ---------------------------------------------------------------- letting a headset in
// A headset sees the games on this network and asks to join one. The host checks that the
// number on both screens matches, then lets it in. Lists hold throwaway ids, never keys.

const nearby = new Set();
const refusals = new Map(); // "address code" -> when it may ask again

function listNearby() {
  for (const ws of nearby) {
    const list = [];
    for (const entry of games.values()) {
      const host = hostsOf(entry)[0];
      if (!host || entry.quest || list.length === 20) continue;
      let id = [...ws.ids].find(([, e]) => e === entry)?.[0];
      if (!id) ws.ids.set(id = makeToken(), entry);
      list.push({ id, name: host.name });
    }
    const text = JSON.stringify({ t: "nearby", v: PROTOCOL, games: list });
    if (text !== ws.listed && ws.readyState === 1) ws.send(ws.listed = text);
  }
}

function lookNearby(ws, ip) {
  ws.ids = new Map();
  nearby.add(ws);
  listNearby();
  listen(ws, (m) => {
    const entry = m.t === "knock" && ws.ids.get(m.id);
    if (!entry) return;
    if (ws.knock) endKnock(ws.knock, null);
    const hosts = hostsOf(entry);
    if (Date.now() < (refusals.get(`${ip} ${entry.code}`) ?? 0)) return send(ws, { t: "refused", why: "no" });
    if (!hosts.length || entry.quest || entry.knocks.size >= LIMITS.maxKnocks) return send(ws, { t: "refused", why: "gone" });
    let number;
    do number = 10 + secureInt(90); while ([...entry.knocks.values()].some((k) => k.number === number));
    const knock = ws.knock = { id: makeToken(), number, ws, ip, entry };
    entry.knocks.set(knock.id, knock);
    send(ws, { t: "knocking", number });
    for (const h of hosts) send(h, { t: "knock", id: knock.id, number });
  });
  ws.on("close", () => {
    nearby.delete(ws);
    if (ws.knock) endKnock(ws.knock, null);
  });
}

// ok: true lets it in, false refuses it, null means it went away.
function endKnock({ id, ws, ip, entry }, ok, wait = true) {
  if (!entry.knocks.delete(id)) return;
  ws.knock = null;
  for (const h of hostsOf(entry)) send(h, { t: "knock-over", id });
  if (ok && !entry.quest) {
    send(ws, { t: "admitted", id: entry.gameId, resume: entry.resumeKey });
    for (const other of [...entry.knocks.values()]) endKnock(other, false, false);
  } else if (ok !== null) {
    const no = wait && !entry.quest;
    if (no) refusals.set(`${ip} ${entry.code}`, Date.now() + LIMITS.refusedMs);
    send(ws, { t: "refused", why: no ? "no" : "gone" });
  }
}

// ---------------------------------------------------------------- UDP discovery

const udp = dgram.createSocket({ type: "udp4", reuseAddr: true });
udp.on("message", (msg, from) => {
  if (String(msg).trim() === "SNEAK_DISCOVER") udp.send(`SNEAK_HERE ${PORT}`, from.port, from.address);
});
udp.on("error", (err) => console.warn(`Discovery disabled: ${err.message}`));

server.listen(PORT, "0.0.0.0", () => {
  udp.bind(DISCOVERY_PORT, "0.0.0.0");
  console.log(`Sneak: open http://${lanAddress()}:${PORT}/ on a phone`);
});
