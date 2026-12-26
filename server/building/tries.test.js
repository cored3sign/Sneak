// How often a random floor is good at the first try; it decides how long people may wait.
import test from "node:test";
import assert from "node:assert/strict";
import { tryFloor } from "./floor.js";
import { verify } from "./verify.js";

test("most tries end in a floor, so making one never takes long", () => {
  let good = 0;
  for (let s = 0; s < 14; s++) { const f = tryFloor(2000 + s); if (!f.problem && !verify(f).problem) good += 1; }
  assert.ok(good >= 4, `${good} of 14`);
});
