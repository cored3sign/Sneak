// The papers, as SVG text: the blueprint, the fuse diagrams, the symbol chart and the
// alarm manual. Pure functions, so they can be tested and rendered anywhere.
const f = (v) => +v.toFixed(3);
const pts = (list) => list.map(([x, y]) => `${f(x)},${f(y)}`).join(" ");

export const WIRES = { red: "#e5301f", yellow: "#ffd23b", blue: "#2f7bff", green: "#1fae5b", white: "#ffffff", black: "#0b0b0b" };

// ---------------------------------------------------------------- the blueprint
const FURNITURE = new Set(["desk", "partition", "cabinet", "shelf", "counter", "table", "reception", "sofa", "rack", "crate"]);

// papers may be missing, for the picture on the home page.
export function blueprint(level, papers) {
  const [w, d] = level.size, m = 1.2;
  const rect = ([x0, , z0, x1, , z1], cls) => `<rect class="${cls}" x="${f(x0)}" y="${f(z0)}" width="${f(x1 - x0)}" height="${f(z1 - z0)}"/>`;
  const grid = [];
  for (let x = 0; x <= w; x += 1) grid.push(`M${x} ${-m}V${d + m}`);
  for (let z = 0; z <= d; z += 1) grid.push(`M${-m} ${z}H${w + m}`);
  const things = level.boxes.filter((b) => b.solid && FURNITURE.has(b.k)).map((b) => rect(b.b, b.k === "partition" ? "wall" : "thing"));
  const walls = level.boxes.filter((b) => b.k === "wall" || b.k === "pillar").map((b) => rect(b.b, "wall"));
  const names = level.rooms.map(({ id, name, r: [x, z, rw, rd] }) => {
    // Two rooms have something in the middle: desks, and a guard's round.
    const [cx, cz] = { 110: [13.85, 10.36], 107: [8.8, 18.2] }[id] ?? [x + rw / 2, z + rd / 2];
    return `<g class="room"><text class="number" x="${f(cx)}" y="${f(cz)}">${id}</text><text class="name" x="${f(cx)}" y="${f(cz + 0.74)}">${name}</text></g>`;
  });
  const { spots } = level;
  const [ex, , ez] = spots.exitDoor.at;
  const out = [
    `<path class="grid" d="${grid.join("")}"/>`, ...things, ...walls, ...names,
    `<path class="exit" d="M${ex} ${ez - 0.9}v1.5m-.4-.45l.4.45l.4-.45"/><text class="mark" x="${ex + 0.65}" y="${ez + 0.75}" style="text-anchor:start">Exit</text>`,
  ];
  if (papers) {
    out.push(...level.guards.map((g) => round(g)));
    const start = spots.spawn.at, alarm = spots.alarm.at, card = level.rooms.find((r) => r.id === papers.card).r;
    out.push(
      `<text class="mark" x="${start[0]}" y="${start[2] - 1.4}">Start</text>`,
      `<text class="mark" x="${alarm[0] - 0.4}" y="${alarm[2] - 0.35}">Exit alarm</text>`,
      `<ellipse class="pencil" cx="${card[0] + card[2] / 2}" cy="${card[1] + card[3] / 2 + 0.1}" rx="${f(card[2] / 2 - 0.35)}" ry="1.5" transform="rotate(-4 ${card[0] + card[2] / 2} ${card[1] + card[3] / 2})"/>`,
      `<text class="note" x="${card[0] + card[2] / 2}" y="${card[1] + card[3] / 2 - 1.55}">Keycard is here</text>`,
    );
  }
  return `<svg class="plan" viewBox="${-m} ${-m} ${w + 2 * m} ${d + 2 * m}" role="img" aria-label="Blueprint of ${level.name}">${out.join("")}</svg>`;
}

// One guard's walk, in red pencil, with arrows the way they go.
function round({ name, path, loop }) {
  const legs = path.map((p, i) => [p, path[(i + 1) % path.length]]).slice(0, loop ? undefined : -1);
  const arrows = legs.flatMap(([[x0, z0], [x1, z1]]) => {
    const long = Math.hypot(x1 - x0, z1 - z0), turn = (Math.atan2(z1 - z0, x1 - x0) * 180) / Math.PI;
    const at = long > 9 ? [0.25, 0.75] : [0.5];
    return at.map((t) => `<path class="arrow" transform="translate(${f(x0 + (x1 - x0) * t)} ${f(z0 + (z1 - z0) * t)}) rotate(${f(turn)})" d="${loop ? "M-.25-.28L.25 0L-.25.28" : "M.1-.28L.6 0L.1.28M-.1-.28L-.6 0L-.1.28"}"/>`);
  });
  const [x, z] = path[0];
  return `<g class="guard"><path class="walk" d="M${pts(path).replaceAll(" ", "L")}${loop ? "Z" : ""}"/>${arrows.join("")}<circle cx="${x}" cy="${z}" r=".52"/><text x="${x}" y="${z + 0.28}">${name}</text></g>`;
}

// ---------------------------------------------------------------- the fuse panels
// Six breakers on top, wires that cross, and what they feed at the bottom.
export function fuseDiagram({ tag, wiring }, loads) {
  const top = 34, bottom = 176, x = (i) => 30 + i * 48;
  const slots = loads.map((_, l) => wiring.flatMap((to, i) => (to === l ? [i] : [])));
  const end = (i) => {
    const mates = slots[wiring[i]], middle = 50 + wiring[i] * 100;
    return middle + (mates.indexOf(i) - (mates.length - 1) / 2) * 14;
  };
  // Each wire has its own height to run along, so no two lie on top of each other.
  const lane = (i) => 62 + ((i * 5 + tag.charCodeAt(0)) % 6) * 17;
  const wires = wiring.map((_, i) => `M${x(i)} ${top + 14}V${lane(i)}H${end(i)}V${bottom}`);
  return `<svg class="fuses" viewBox="0 0 300 214" role="img" aria-label="Wiring of panel ${tag}">
${wires.map((d) => `<path class="gap" d="${d}"/><path class="wire" d="${d}"/>`).join("")}
${wiring.map((_, i) => `<rect class="breaker" x="${x(i) - 14}" y="${top - 18}" width="28" height="32"/><text x="${x(i)}" y="${top + 5}">${i + 1}</text>`).join("")}
${loads.map((name, l) => `<rect class="load" x="${6 + l * 100}" y="${bottom}" width="88" height="30"/><text x="${50 + l * 100}" y="${bottom + 21}">${name}</text>`).join("")}
</svg>`;
}

// ---------------------------------------------------------------- the symbols
export const symbol = (polygons) => `<svg class="symbol" viewBox="-1.05 -1.05 2.1 2.1" aria-hidden="true">${polygons.map((p) => `<polygon points="${pts(p)}"/>`).join("")}</svg>`;

export const symbolChart = (symbols, chart) => `<ol class="chart">${chart.map((s, digit) => `<li>${symbol(symbols[s])}<b>${digit}</b></li>`).join("")}</ol>`;

// ---------------------------------------------------------------- the exit alarm
export const alarmManual = (models) => `<dl class="manual">${models.map(({ name, order }) => `<dt>${name}</dt><dd>${order.map((w) => `<span><i style="background:${WIRES[w]}"></i>${w[0].toUpperCase()}${w.slice(1)}</span>`).join("<em>then</em>")}</dd>`).join("")}</dl>`;
