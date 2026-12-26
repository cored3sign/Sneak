// Writes one building to a folder, for the headset's tests and pictures:
//   node tools/sample-floor.mjs <folder> [seed] [floors]
// mission.json is what the server sends the headset, building.bin its meshes, and
// routes.json the ways past the guards that verify.js found, one for each floor.
import fs from "node:fs";
import path from "node:path";
import { USUAL } from "../web/options.js";
import { makeBuilding, GUARDS } from "../server/building/floor.js";
import { verify, PARTS } from "../server/building/verify.js";
import { bake, packAll } from "../server/building/mesh.js";
import { bakeStairs } from "../server/building/stairs.js";
import { dealBuilding } from "../server/mission.js";

const [folder, seed = "7", floors = "3"] = process.argv.slice(2);
if (!folder) { console.error("Which folder?"); process.exit(1); }
const building = makeBuilding(Number(seed), Number(floors)), write = (name, data) => fs.writeFileSync(path.join(folder, name), data);
fs.mkdirSync(folder, { recursive: true });
write("building.bin", packAll([...building.floors.map(bake), bakeStairs()]));
write("mission.json", JSON.stringify(dealBuilding(building, { ...USUAL, guards: [GUARDS, GUARDS, GUARDS] }).headset));
write("routes.json", JSON.stringify(building.floors.map((f) => { const { dt, walk, opens } = verify(f, true); return { dt, parts: PARTS, walk, opens }; })));
for (const f of building.floors) console.log(`Floor ${f.number}: ${f.proof.stops.length} stops, ${f.proof.length} m, ${f.guards.length} guards`);
