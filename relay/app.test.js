import { test } from "node:test";
import assert from "node:assert/strict";
import app, { addressOf, isFreeLimit } from "./src/app.js";

// Cloudflare, with a directory that fails.
const cloudflare = (message) => {
  const objects = { idFromName: () => "id", get: () => ({ create: async () => { throw new Error(message); } }) };
  return { DIRECTORY: objects, GAMES: objects, PORCHES: objects };
};
const create = (env) => app.fetch(new Request("https://x.example/api/games", { method: "POST" }), env);

test("once the free limit is used up, people are told until when", async () => {
  const res = await create(cloudflare("Exceeded allowed duration in Durable Objects free tier."));
  assert.equal(res.status, 503);
  assert.match((await res.json()).error, /midnight UTC/);
});

test("any other failure isn't blamed on the limit", async (t) => {
  t.mock.method(console, "error", () => {});
  const res = await create(cloudflare("Worker exceeded memory limit."));
  assert.equal(res.status, 500);
  assert.ok(isFreeLimit(new Error("Exceeded allowed rows written in Durable Objects free tier.")));
});

test("a phone and the headset on its hotspot count as one address", () => {
  const at = (ip) => addressOf(new Request("https://x.example", { headers: { "cf-connecting-ip": ip } }));
  assert.equal(at("2001:db8:1:2:aaaa::1"), at("2001:db8:1:2:bbbb:cccc:dddd:eeee"));
  assert.notEqual(at("2001:db8:1:2::1"), at("2001:db8:1:3::1"));
  assert.equal(at("203.0.113.7"), "203.0.113.7");
});
