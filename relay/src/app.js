// The same pages, API and protocol as server/server.js, on Cloudflare.
//
//   POST /api/games      creates a game
//   GET  /api/hello      says what this server is
//   GET  /ws             WebSocket for headsets and phones
//   GET  /g/<id>         the phones' page
//   GET  /building/<id>  the rooms, for the headset with its key
//   everything else      static files from public/ (see build.mjs)
import QRCode from "qrcode/lib/core/qrcode.js";
import SvgRenderer from "qrcode/lib/renderer/svg-tag.js";
import { CODE_RE, PROTOCOL, TOKEN_RE, cleanName } from "../../server/keys.js";
import { refuse } from "./refuse.js";

const FULL = "The free server is full for today. It opens again at midnight UTC. Playing on home Wi-Fi still works.";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      return await answer(request, env, url);
    } catch (err) {
      const full = isFreeLimit(err);
      if (!full) console.error(err);
      if (full && url.pathname === "/ws") return refuse("full-today", FULL);
      return full ? Response.json({ error: FULL, why: "full-today" }, { status: 503 })
        : Response.json({ error: "Something went wrong. Try again in a moment." }, { status: 500 });
    }
  },
};

// Cloudflare's errors name the free tier when the day's allowance has run out.
export const isFreeLimit = (err) => /free (tier|plan)/i.test(err?.message ?? "");

const notFound = () => new Response("Not found", { status: 404 });

async function answer(request, env, url) {
  const p = url.pathname;
  if (p === "/api/games" && request.method === "POST") return createGame(request, env, url);
  if (request.method !== "GET") return notFound();
  if (p === "/ws") return connect(request, env, url);
  if (p === "/api/hello") return Response.json({ app: "sneak", v: PROTOCOL });
  if (p.startsWith("/g/") && TOKEN_RE.test(p.slice(3))) return env.ASSETS.fetch(new URL("/play", url));
  if (p.startsWith("/building/")) return rooms(request, env, url, p.slice("/building/".length));
  return notFound();
}

// Browsers send an Origin header; only our own pages may connect or create games. The
// headset app is a native client and sends none.
function sameOrigin(request, url) {
  const origin = request.headers.get("origin");
  return !origin || origin === url.origin;
}

// One home or phone usually gets a whole IPv6 /64, so count that as one address.
export function addressOf(request) {
  const ip = request.headers.get("cf-connecting-ip") ?? "local";
  if (!ip.includes(":")) return ip;
  const [head, tail] = ip.split("::");
  const left = head.split(":").filter(Boolean);
  const right = tail === undefined ? [] : tail.split(":").filter(Boolean);
  const zeros = tail === undefined ? 0 : 8 - left.length - right.length;
  return [...left, ...Array(Math.max(zeros, 0)).fill("0"), ...right].slice(0, 4).map((h) => parseInt(h, 16).toString(16)).join(":");
}

const directory = (env) => env.DIRECTORY.get(env.DIRECTORY.idFromName("directory"));
const gameFor = (env, id) => env.GAMES.get(env.GAMES.idFromName(id));

async function createGame(request, env, url) {
  if (!sameOrigin(request, url)) return Response.json({ error: "forbidden" }, { status: 403 });
  const made = await directory(env).create(addressOf(request));
  if (!made) return Response.json({ error: "Too many new games. Wait a few minutes and try again." }, { status: 429 });
  await gameFor(env, made.id).init(made);
  const joinUrl = `${url.origin}/g/${made.id}`;
  const qr = SvgRenderer.render(QRCode.create(joinUrl, {}), { margin: 1 });
  return Response.json({ id: made.id, code: made.code, hostKey: made.hostKey, joinUrl, qr }, { status: 201 });
}

// The rooms themselves, for the headset only: its key is in a header.
async function rooms(request, env, url, id) {
  const key = request.headers.get("x-key") ?? "";
  const seed = TOKEN_RE.test(id) && TOKEN_RE.test(key) ? await gameFor(env, id).buildingFor(key) : null;
  if (seed === null) return notFound();
  const file = await env.ASSETS.fetch(new URL(`/buildings/${seed}.bin`, url));
  if (!file.ok) return notFound();
  return new Response(file.body, { // it's packed already
    encodeBody: "manual", headers: { "content-type": "application/octet-stream", "content-encoding": "gzip", "cache-control": "no-store, no-transform" },
  });
}

async function connect(request, env, url) {
  if (request.headers.get("upgrade")?.toLowerCase() !== "websocket") return new Response("expected a websocket", { status: 426 });
  if (!sameOrigin(request, url)) return new Response("forbidden", { status: 403 });
  const q = url.searchParams, role = q.get("role"), key = q.get("game") ?? "";
  const porch = env.PORCHES.idFromName(addressOf(request));
  // Objects are given only what they need, from values checked here.
  const pass = (stub, headers) => stub.fetch(new Request("https://game/", { headers: { upgrade: "websocket", ...headers } }));

  if (role === "quest" || role === "nearby") {
    if (Number(q.get("v")) !== PROTOCOL) return refuse("version", "The headset app and the server are different versions. Update both.");
    if (role === "nearby") return pass(env.PORCHES.get(porch), {});
    const resume = q.get("resume") ?? "";
    const headers = { "x-role": role, "x-resume": TOKEN_RE.test(resume) ? resume : "" };
    if (TOKEN_RE.test(key)) return pass(gameFor(env, key), { ...headers, "x-let-in": "1" });
    if (!CODE_RE.test(key)) return refuse("no-game", "There’s no game with that code.");
    const found = await directory(env).find(addressOf(request), key);
    return found.id ? pass(gameFor(env, found.id), headers) : refuse(found.why, found.msg);
  }
  if (role !== "phone") return refuse("other", "Unknown role.");
  if (!TOKEN_RE.test(key)) return refuse("ended", "This game has ended. Ask for a new QR code.");
  return pass(gameFor(env, key), { "x-role": role, "x-name": encodeURIComponent(cleanName(q.get("name"))), "x-porch": porch.toString() });
}
