import test from "node:test";
import assert from "node:assert/strict";
import { JSDOM } from "jsdom";
import { keepLandscape } from "./turn.js";

const later = () => new Promise((ok) => setTimeout(ok, 5));
function phone({ can = true, fails = false } = {}) {
  const page = new JSDOM("<button id=a hidden></button><button id=b></button><p>text</p>").window.document, did = [];
  page.documentElement.requestFullscreen = async () => { did.push("full"); };
  const screen = { orientation: can ? { lock: async (to) => { if (fails) throw new Error("no"); did.push(to); } } : {} };
  return { page, did, screen, button: page.getElementById("a"), other: page.getElementById("b"), text: page.querySelector("p") };
}

test("a browser that can stay in landscape does, from the first button pressed", async () => {
  const p = phone();
  keepLandscape(p.button, { ...p, touch: true });
  assert.ok(!p.button.hidden);
  p.text.click();
  await later();
  assert.deepEqual(p.did, [], "a tap elsewhere does nothing");
  p.other.click();
  await later();
  assert.deepEqual(p.did, ["full", "landscape"]);
  p.other.click();
  await later();
  assert.equal(p.did.length, 2, "once is enough");
  p.button.click();
  await later();
  assert.equal(p.did.length, 4, "but it can be asked for again");
});

test("other browsers only show the message", async () => {
  for (const [options, touch] of [[{ can: false }, true], [{}, false]]) {
    const p = phone(options);
    keepLandscape(p.button, { ...p, touch });
    p.other.click();
    await later();
    assert.ok(p.button.hidden && p.did.length === 0);
  }
  const p = phone({ fails: true });
  keepLandscape(p.button, { ...p, touch: true });
  p.button.click();
  await later();
  assert.ok(p.button.hidden, "a promise that isn't kept takes the button away");
});
