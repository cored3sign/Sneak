// Draws a phone on its side with the game's page on it, as one SVG, for the project page.
// The sizes are the ones web/style.css gives on a screen of 740 by 360, and the words come
// from web/play.html, so run make-page.mjs again when those change.
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";
import { WIRES, blueprint, fuseDiagram } from "../web/drawings.js";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const html = fs.readFileSync(path.join(root, "web/play.html"), "utf8");

const W = 740, H = 360, LEFT = 116, SIDE = 185, RIGHT = W - SIDE; // the camera takes 32 from the tabs
const TEXT = LEFT + 18, WIDE = RIGHT - LEFT - 36; // what's written on a sheet
const f = (v) => +v.toFixed(2);

// ---------------------------------------------------------------- words
// How wide each letter is, from the font itself (WOFF 1, tables hmtx and cmap format 4).
function widths(weight) {
  const file = fs.readFileSync(path.join(root, `node_modules/@fontsource/barlow-semi-condensed/files/barlow-semi-condensed-latin-${weight}-normal.woff`)), tables = {};
  for (let i = 0, at = 44; i < file.readUInt16BE(12); i++, at += 20) {
    const from = file.readUInt32BE(at + 4), packed = file.readUInt32BE(at + 8), data = file.subarray(from, from + packed);
    tables[file.toString("latin1", at, at + 4)] = packed < file.readUInt32BE(at + 12) ? zlib.inflateSync(data) : data;
  }
  const { head, hhea, hmtx, cmap } = tables, u = (at) => cmap.readUInt16BE(at);
  const map = Array.from({ length: u(2) }, (_, i) => cmap.readUInt32BE(8 + i * 8)).find((at) => u(at) === 4), long = u(map + 6);
  const glyph = (code) => {
    let i = 0;
    while (u(map + 14 + i) < code) i += 2;
    const first = u(map + 16 + long + i), shift = u(map + 16 + long * 2 + i), place = map + 16 + long * 3 + i;
    if (first > code) return 0;
    return u(place) ? u(place + u(place) + (code - first) * 2) : (code + shift) & 65535;
  };
  const last = hhea.readUInt16BE(34) - 1, em = head.readUInt16BE(18);
  return (text) => [...text].reduce((sum, c) => sum + hmtx.readUInt16BE(Math.min(glyph(c.codePointAt(0)), last) * 4), 0) / em;
}
const medium = widths(500), heavy = widths(700);
const widthOf = (text, size, bold = false) => (bold ? heavy : medium)(text) * size;
function lines(text, size, wide, bold = false) {
  const out = [""];
  for (const word of text.split(" ")) {
    const longer = `${out.at(-1)} ${word}`.trim();
    if (out.at(-1) && widthOf(longer, size, bold) > wide) out.push(word); else out[out.length - 1] = longer;
  }
  return out;
}
// Text whose line box starts at `top`.
const write = (text, x, top, size, high, more = "") => `<text x="${f(x)}" y="${f(top + high / 2 + size * 0.35)}" font-size="${size}"${more}>${text}</text>`;
const BOLD = ' font-weight="700"', SOFT = ' class="faded"';

// ---------------------------------------------------------------- sheets
const inside = (svg, x, y, scale) => svg.replace(/^<svg class="([^"]+)"[^>]*>/, `<g class="$1" transform="translate(${f(x)} ${f(y)}) scale(${f(scale * 1000) / 1000})">`).replace(/<\/svg>$/, "</g>");

export function planSheet(plan, turned, id) {
  const svg = blueprint(plan, true, turned), [x, y, w, h] = svg.match(/viewBox="([^"]+)"/)[1].split(" ").map(Number);
  const scale = Math.min((RIGHT - LEFT) / w, H / h);
  return inside(svg, LEFT + (RIGHT - LEFT - w * scale) / 2 - x * scale, (H - h * scale) / 2 - y * scale, scale).replace("<g ", `<g id="${id}" `);
}

// The sheets below are longer than the screen, and scrolled to what the page is about.
export const fuseSheet = (panel, loads) => write(`Panel ${panel.tag}`, TEXT, 12, 24, 34, BOLD) + inside(fuseDiagram(panel, loads), TEXT, 52, WIDE / 300);

export function chartSheet(symbols, chart, digit) {
  const column = (WIDE - 28) / 2, first = digit < 6 ? 16 : H - 28 - 5 * 92 + 16; // the last rows need the sheet scrolled to its end
  return chart.map((s, n) => {
    const x = TEXT + (n % 2) * (column + 28), y = first + Math.floor(n / 2) * 92;
    if (y > H || y < -92) return "";
    return `<g class="symbol" transform="translate(${f(x + 30)} ${y + 30}) scale(28.571)">${symbols[s].map((p) => `<polygon points="${p.map(([a, b]) => `${f(a)},${f(b)}`).join(" ")}"/>`).join("")}</g>`
      + write(n, x + column, y, 46, 60, `${BOLD} text-anchor="end"`) + `<path class="rule" d="M${f(x)} ${y + 75}h${f(column)}"/>`;
  }).join("");
}

export function alarmSheet(models) {
  let out = "", y = 14;
  for (const { name, order } of models) {
    out += write(name, TEXT, y, 28, 39, BOLD);
    let x = TEXT;
    for (const [i, wire] of order.entries()) {
      const word = wire[0].toUpperCase() + wire.slice(1);
      if (i) { out += write("then", x, y + 47, 17, 32, SOFT); x += widthOf("then", 17) + 12; }
      out += `<rect class="wire" x="${f(x)}" y="${y + 47}" width="14" height="32" style="fill:${WIRES[wire]}"/>` + write(word, x + 22, y + 47, 20, 32);
      x += 22 + widthOf(word, 20) + 12;
    }
    out += `<path class="rule" d="M${TEXT} ${y + 100}h${WIDE}"/>`;
    y += 125;
  }
  return out;
}

// ---------------------------------------------------------------- the phone
// `done` of `steps` are drawn as done, and `rounds` is what the plan's key starts with.
export function phone({ name, label, tab, sheet, floor, goal, clock, chances, steps, done, rounds }) {
  const tabs = [...html.matchAll(/role="tab" data-sheet="(\w+)"[^>]*>([^<]+)</g)], each = H / tabs.length, x = RIGHT + 14, goals = lines(goal, 19, SIDE - 28, true);
  const under = 10 + 23.8 + 4 + goals.length * 21.85 + 8, step = (SIDE - 28 + 3) / steps;
  const key = rounds ? lines(`${rounds} ${html.match(/<span id="rounds"><\/span>\s*([^<]+)</)[1].trim()}`, 15, SIDE - 28) : [];
  const screen = [
    `<rect class="sheet" width="${W}" height="${H}"/><g>${sheet}</g>`,
    `<rect class="edge" width="${LEFT}" height="${H}"/><rect class="edge" x="${RIGHT}" width="${SIDE}" height="${H}"/>`,
    ...tabs.map(([, id, word], i) => (id === tab
      ? `<rect class="sheet" x="32" y="${f(i * each)}" width="84" height="${f(each)}"/><rect class="lit" x="32" y="${f(i * each)}" width="4" height="${f(each)}"/>${write(word, 48, i * each, 17, each, BOLD)}`
      : write(word, 48, i * each, 17, each, SOFT))),
    write(`Floor ${floor}`, x, 10, 17, 23.8, BOLD), write(clock, x + widthOf(`Floor ${floor}`, 17, true) + 12, 10, 17, 23.8),
    ...Array.from({ length: chances }, (_, i) => `<rect class="chance" x="${W - 14 - 11 - i * 16}" y="12" width="11" height="20"/>`),
    ...goals.map((line, i) => write(line, x, 37.8 + i * 21.85, 19, 21.85, BOLD)),
    ...Array.from({ length: steps }, (_, i) => `<rect class="${i < done ? "lit" : "todo"}" x="${f(x + i * step)}" y="${f(under)}" width="${f(step - 3)}" height="5"/>`),
    ...key.map((line, i) => [line, under + 17 + i * 19.5]).filter(([, y]) => y < H).map(([line, y]) => write(line, x, y, 15, 19.5, SOFT)),
  ];
  return `<svg class="device" viewBox="-17 -20 774 397" role="img" aria-label="${label}">
<defs><clipPath id="${name}-screen"><rect width="${W}" height="${H}" rx="31"/></clipPath><linearGradient id="${name}-metal" x2="0" y2="1"><stop stop-color="#c9ced6"/><stop offset=".04" stop-color="#7d848f"/><stop offset=".5" stop-color="#4c525c"/><stop offset=".96" stop-color="#6c737e"/><stop offset="1" stop-color="#2a2e35"/></linearGradient><linearGradient id="${name}-glass" x2="1" y2="1"><stop stop-color="#fff" stop-opacity=".1"/><stop offset="1" stop-color="#fff" stop-opacity=".02"/></linearGradient></defs>
<path d="M150-18h54a2 2 0 0 1 2 2v4h-58v-4a2 2 0 0 1 2-2ZM228-18h34a2 2 0 0 1 2 2v4h-38v-4a2 2 0 0 1 2-2Z" fill="#8b929d"/>
<rect x="-15" y="-15" width="770" height="390" rx="46" fill="url(#${name}-metal)"/><rect x="-11.5" y="-11.5" width="763" height="383" rx="42.5" fill="#050608"/>
<g clip-path="url(#${name}-screen)">${screen.join("")}<path d="M0 0H330L210 360H0Z" fill="url(#${name}-glass)" pointer-events="none"/></g>
<circle cx="17" cy="180" r="7.5" fill="#050608"/><circle cx="17" cy="180" r="3" fill="#1b2740"/>
</svg>`;
}
