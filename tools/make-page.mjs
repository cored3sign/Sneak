// Draws the blueprints on the project page, and deals the building its pictures are taken in.
//   node tools/make-page.mjs <folder>     writes the building there, and the drawings into docs/index.html
//   OUT=<folder> FLOOR=<folder> godot --xr-mode off --path quest --resolution 1200x900 --script res://tests/shots_page.gd
//   node tools/make-page.mjs <folder> pictures     then turns the pictures into docs/img
// The page shows one building, dealt the same way every time, so that the papers on it
// belong to what's in the pictures.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { USUAL } from "../web/options.js";
import { blueprint, fuseDiagram, alarmManual, symbol } from "../web/drawings.js";
import { makeBuilding } from "../server/building/floor.js";
import { bakeAll } from "../server/building/mesh.js";
import { bakeStairs } from "../server/building/stairs.js";
import { dealBuilding } from "../server/mission.js";

const [folder, what] = process.argv.slice(2);
if (!folder) { console.error("Which folder?"); process.exit(1); }
const docs = path.join(path.dirname(fileURLToPath(import.meta.url)), "../docs");

if (what === "pictures") {
  const { default: sharp } = await import("sharp"); // comes with wrangler
  for (const name of fs.readdirSync(folder).filter((n) => n.endsWith(".png"))) {
    await sharp(path.join(folder, name)).resize(1200, null, { withoutEnlargement: true }).webp({ quality: 80 }).toFile(path.join(docs, "img", name.replace(".png", ".webp")));
  }
  process.exit(0);
}

let state = 20261228;
const int = (n) => { state = (Math.imul(state, 1103515245) + 12345) >>> 0; return (state >>> 8) % n; };
const building = makeBuilding(7, 3), mesh = bakeAll(building, bakeStairs()); // the mesh first: it marks where each thing is in it
const { headset, papers } = dealBuilding(building, { ...USUAL, guards: [3, 3, 3] }, int);
fs.mkdirSync(folder, { recursive: true });
fs.writeFileSync(path.join(folder, "building.bin"), mesh);
fs.writeFileSync(path.join(folder, "mission.json"), JSON.stringify(headset));

const [top] = papers.floors, [real] = headset.floors;
const panel = real.gadgets.find((g) => g.type === "panel" && g.step === "power"), alarm = real.gadgets.find((g) => g.type === "alarm"), sign = real.gadgets.find((g) => g.type === "sign" && g.of === "gate2" && g.n === 2);
const parts = {
  plan: blueprint(top.plan).replace('role="img"', 'id="floor3" role="img"'),
  routes: `<script type="application/json" id="routes">${JSON.stringify(top.plan.guards)}</script>`,
  fuses: fuseDiagram(top.panels.find((p) => p.tag === panel.tag), top.loads),
  alarm: alarmManual([top.models.find((m) => m.name === alarm.model)]),
  symbols: `<ol class="chart">${top.chart.map((s, digit) => [s, digit]).filter(([s, digit]) => s === sign.symbol || digit % 4 === 1).slice(0, 4).map(([s, digit]) => `<li>${symbol(top.symbols[s])}<b>${digit}</b></li>`).join("")}</ol>`,
  floors: papers.floors.map(({ plan }) => `<li>${blueprint(plan).replace(/<text.*?<\/text>/g, "")}<p>Floor ${plan.number}</p></li>`).join("\n"),
};
let page = fs.readFileSync(path.join(docs, "index.html"), "utf8");
for (const [name, svg] of Object.entries(parts)) page = page.replace(new RegExp(`(<!-- ${name} -->)[^]*?(<!-- /${name} -->)`), (_, a, b) => `${a}${svg}${b}`);
fs.writeFileSync(path.join(docs, "index.html"), page);
console.log(JSON.stringify({ panel, alarm, sign, digit: top.chart.indexOf(sign.symbol), post: real.guards[1].post, captive: real.captive, box: parts.plan.match(/viewBox="([^"]+)"/)[1] }, null, 1));
