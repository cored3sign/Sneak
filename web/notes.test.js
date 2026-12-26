// The notepad, in a pretend browser.
import test from "node:test";
import assert from "node:assert/strict";
import { JSDOM } from "jsdom";
import { cleanNotes, makeNotes, pathOf } from "./notes.js";

test("a stroke becomes a smooth line from its first to its last point", () => {
  assert.equal(pathOf([1, 2]), "");
  assert.equal(pathOf([1, 2, 3, 4]), "M1 2L3 4");
  assert.equal(pathOf([0, 0, 10, 0, 20, 10]), "M0 0Q10 0 15 5L20 10");
});

test("broken notes are dropped, good ones kept", () => {
  assert.deepEqual(cleanNotes(null), { text: "", strokes: [] });
  assert.deepEqual(cleanNotes({ text: 4, strokes: [[1, 2, 3, 4], [1, 2, 3], ["<b>", 1, 2, 3], 7] }), { text: "", strokes: [[1, 2, 3, 4]] });
});

test("writing, undoing, clearing and typing are saved", () => {
  const { window } = new JSDOM("<textarea id=text></textarea><svg id=pad></svg><button id=undo></button><button id=clear></button><p id=hint></p>");
  globalThis.document = window.document;
  const at = Object.fromEntries(["text", "pad", "undo", "clear", "hint"].map((x) => [x, window.document.getElementById(x)]));
  at.pad.getBoundingClientRect = () => ({ left: 10, top: 20, width: 500 });
  let saved;
  const open = makeNotes(at, (n) => { saved = structuredClone(n); });
  open(null);
  const point = (type, id, x, y) => at.pad.dispatchEvent(Object.assign(new window.Event(type), { pointerId: id, clientX: x, clientY: y, button: 0 }));
  assert.ok(at.undo.disabled && at.clear.disabled && !at.hint.hidden);
  point("pointerdown", 1, 10, 20);
  point("pointerdown", 2, 300, 300); // a palm
  point("pointermove", 1, 60, 70);
  point("pointermove", 2, 310, 300);
  point("pointerup", 2, 310, 300);
  point("pointerup", 1, 60, 70);
  assert.deepEqual(saved.strokes, [[0, 0, 1, 0, 100, 100]], "one finger writes, whatever the phone's size");
  assert.ok(at.hint.hidden && !at.undo.disabled);
  point("pointerdown", 1, 110, 120);
  point("pointerup", 1, 110, 120);
  assert.equal(at.pad.children.length, 2, "a tap makes a dot");
  at.clear.click();
  assert.ok(saved.strokes.length === 0 && at.pad.children.length === 0 && at.clear.disabled);
  at.undo.click();
  at.undo.click();
  assert.ok(saved.strokes.length === 1 && at.pad.children.length === 1, "clearing can be undone too");
  at.text.value = "3 is 7";
  at.text.dispatchEvent(new window.Event("input"));
  assert.equal(saved.text, "3 is 7");
  open(saved);
  assert.ok(at.text.value === "3 is 7" && at.pad.children.length === 1 && at.undo.disabled);
  open(null);
  assert.ok(at.text.value === "" && at.pad.children.length === 0);
});
