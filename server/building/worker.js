// Makes buildings away from the server's own thread, since each takes a few seconds.
import { parentPort } from "node:worker_threads";
import { gzipSync } from "node:zlib";
import { makeBuilding } from "./floor.js";
import { bake, packAll } from "./mesh.js";
import { bakeStairs } from "./stairs.js";

let stairs;
parentPort.on("message", ({ seed, floors }) => {
  const building = makeBuilding(seed, floors), mesh = gzipSync(packAll([...building.floors.map(bake), stairs ??= bakeStairs()]), { level: 4 });
  parentPort.postMessage({ building, mesh });
});
