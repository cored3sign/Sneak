// The papers, as SVG text: the blueprint, the fuse diagrams, the symbol chart and the
// alarm manual. Pure functions, so they can be tested and rendered anywhere.
const f = (v) => +v.toFixed(3);
const pts = (list) => list.map(([x, y]) => `${f(x)},${f(y)}`).join(" ");

export const WIRES = { red: "#e5301f", yellow: "#ffd23b", blue: "#2f7bff", green: "#1fae5b", white: "#ffffff", black: "#0b0b0b" };

// Keycards, and the locks they open.
export const CARDS = { blue: "#4d92ff", green: "#35c26b", yellow: "#ffd23b", purple: "#b47cf0", exit: "#ff6a57" };

// ---------------------------------------------------------------- the blueprint
// `plan` is what planOf() in server/mission.js gives. Without `notes` it's just the building.
// `turned` lays it on its side, with north to the left, and keeps what's written upright.
export function blueprint(plan, notes = true, turned = false) {
  const [w, d] = plan.size, m = 1.2;
  const upright = (x, z, inside) => (turned ? `<g transform="rotate(90 ${f(x)} ${f(z)})">${inside}</g>` : inside);
  const rect = ([x0, z0, x1, z1], cls) => `<rect class="${cls}" x="${f(x0)}" y="${f(z0)}" width="${f(x1 - x0)}" height="${f(z1 - z0)}"/>`;
  const { up: from, down } = plan.stairs, deep = 5.3, tops = [from, down].filter(Boolean), room = (out) => (tops.some((s) => s.out === out) ? deep : 0);
  const north = m + room("n"), south = m + room("s");
  const grid = [];
  for (let x = 0; x <= w; x += 1) grid.push(`M${x} ${f(-north)}V${f(d + south)}`);
  for (let z = -Math.floor(room("n")); z <= d + room("s"); z += 1) grid.push(`M${-m} ${z}H${f(w + m)}`);
  const exit = plan.doors.find((q) => q.id === "exit"), up = exit.out === "n" ? -1 : 1;
  const out = [
    `<path class="grid" d="${grid.join("")}"/>`, ...plan.things.map((b) => rect(b, "thing")), ...plan.walls.map((b) => rect(b, "wall")),
    ...(from ? [stairwell(from, `From floor ${plan.number + 1}`, false, turned)] : []),
    down ? stairwell(down, `Down to floor ${plan.number - 1}`, true, turned) : `<path class="exit" d="M${f(exit.x)} ${f(exit.z - up * 0.7)}v${1.5 * up}m-.4 ${-0.45 * up}l.4 ${0.45 * up}l.4 ${-0.45 * up}"/>${turned
      ? upright(exit.x, exit.z, `<text class="mark" x="${f(exit.x + up * 0.5)}" y="${f(exit.z + 1.15)}">Exit</text>`)
      : `<text class="mark" x="${f(exit.x + 0.65)}" y="${f(exit.z + (up > 0 ? 0.85 : -0.45))}" style="text-anchor:start">Exit</text>`}`,
  ];
  if (notes) out.push(...plan.guards.map((g, i) => round(g, plan.guards.slice(0, i).filter((o) => Math.hypot(o.path[0][0] - g.path[0][0], o.path[0][1] - g.path[0][1]) < 1.1).length, upright)), ...plan.doors.filter((q) => q.id !== "exit").map(lock));
  // Names go where the fewest notes are.
  const busy = notes ? [...plan.gadgets.filter((g) => g.type !== "reader" && g.type !== "keypad" && g.type !== "lamp").map((g) => [g.x, g.z]), plan.start, ...plan.guards.map((g) => g.path[0]), ...(plan.phones ?? []).map((g) => [g.x, g.z])] : [];
  for (const { id, name, r: [x, z, rw, rd] } of plan.rooms) {
    let best = [x + rw / 2, z + rd / 2], most = -1;
    for (const a of [0.5, 0.35, 0.65]) for (const b of [0.5, 0.36, 0.66, 0.24, 0.78]) {
      const along = (long, part) => Math.min(Math.max(long * part, 1.9), long - 1.9); // a name is about 3.8 m wide
      const c = turned ? [x + rw * b, z + along(rd, a)] : [x + along(rw, a), z + rd * b];
      const room = Math.min(1.7, ...busy.map(([p, q]) => (turned ? Math.hypot(c[0] - p - 0.1, (q - c[1]) * 0.75) : Math.hypot((p - c[0]) * 0.75, q - c[1] - 0.1))));
      if (room > most + 0.05) [best, most] = [c, room];
    }
    out.push(`<g class="room">${upright(best[0], best[1], `<text class="number" x="${f(best[0])}" y="${f(best[1] + 0.1)}">${id}</text><text class="name" x="${f(best[0])}" y="${f(best[1] + 0.8)}">${name}</text>`)}</g>`);
  }
  if (notes) out.push(...plan.gadgets.map((g) => mark(g, turned)), ...(plan.phones ?? []).map((p) => mark({ ...p, type: "phone" }, turned)), `<g class="live"></g><g class="you"><circle cx="${f(plan.start[0])}" cy="${f(plan.start[1])}" r=".3"/>${upright(plan.start[0], plan.start[1], `<text class="mark" x="${f(plan.start[0])}" y="${f(plan.start[1] + 0.95)}">Start</text>`)}</g>`);
  const box = turned ? [-north, -w - m, d + north + south, w + 2 * m] : [-m, -north, w + 2 * m, d + north + south];
  return `<svg class="plan${turned ? " turned" : ""}" viewBox="${box.map(f).join(" ")}" role="img" aria-label="Blueprint of floor ${plan.number}">${turned ? `<g transform="rotate(-90)">${out.join("")}</g>` : out.join("")}</svg>`;
}

// Whether the floors of a building fit a wide screen better on their side. They're all drawn the same way.
export const isTall = (floors) => floors.reduce((sum, { size: [w, d], stairs }) => sum + d - w + [stairs.up, stairs.down].filter(Boolean).length * 5, 0) > 0;

// A stairwell outside the wall: two flights, and an arrow on the one to take. The way
// further down from where they come in is crossed out.
function stairwell({ x, z, out }, text, down, turned) {
  const s = out === "n" ? -1 : 1, at = (u, v) => `${f(x + u * s)} ${f(z + v * s)}`; // as it's turned in the building
  const treads = Array.from({ length: 9 }, (_, i) => `M${at(-1.3, 1.5 + i * 0.306)}L${at(1.3, 1.5 + i * 0.306)}`).join("");
  const way = down ? `<path class="exit" d="M${at(0, 0.5)}L${at(-0.65, 1)}L${at(-0.65, 3.4)}M${at(-1, 3)}L${at(-0.65, 3.5)}L${at(-0.3, 3)}"/>`
    : `<path class="blocked" d="M${at(-1.2, 1.6)}L${at(-0.1, 2.7)}M${at(-0.1, 1.6)}L${at(-1.2, 2.7)}"/>`;
  return `<g class="stairs"><path class="tread" d="${treads}M${at(0, 1.5)}L${at(0, 3.95)}"/><path class="shaft" d="M${at(-1.3, 0)}L${at(-1.3, 5.2)}L${at(1.3, 5.2)}L${at(1.3, 0)}"/>${way}${turned
    ? `<text class="mark" transform="translate(${f(x + (x < 6 ? 1.8 : -1.8))} ${f(z + s * 2.6)}) rotate(90)" y=".2">${text}</text>`
    : `<text class="mark" x="${f(x + (x < 6 ? 1.8 : -1.8))}" y="${f(z + s * 2.6 + 0.2)}" style="text-anchor:${x < 6 ? "start" : "end"}">${text}</text>`}</g>`;
}

// A locked door: a bar across it, in the color of its card if it takes one.
const lock = ({ id, x, z, w, color }) => `<rect class="lock" data-id="${id}" x="${f(x - w / 2)}" y="${f(z - 0.17)}" width="${f(w)}" height=".34" style="fill:${color ? CARDS[color] : "#ff6a57"}"/>`;

// Where things are, in pencil: a card, a sign, a fuse panel (bolt), the alarm (bell), a
// telephone (handset).
function mark({ type, id, x, z, color, n }, turned) {
  const at = (inside) => `<g class="note ${type}"${id ? ` data-id="${id}"` : ""} transform="translate(${f(x)} ${f(z)})${turned ? " rotate(90)" : ""}">${inside}</g>`;
  if (type === "card") return at(`<rect x="-.45" y="-.3" width=".9" height=".6" style="fill:${CARDS[color]}"/><path d="M-.45 -.08H.45"/>`);
  if (type === "sign") return at(`<rect x="-.3" y="-.3" width=".6" height=".6"/><text y=".19">${n}</text>`);
  if (type === "panel") return at(`<circle r=".42"/><path d="M.1-.3L-.16.06H.02L-.08.3L.18-.06H0Z"/>`);
  if (type === "alarm") return at(`<circle r=".42"/><path d="M-.24.14H.24C.14.06.16-.02.16-.1A.16.16 0 0 0-.16-.1C-.16-.02-.14.06-.24.14ZM-.06.2H.06V.26H-.06Z"/>`);
  if (type === "phone") return at(`<circle r=".36"/><path d="M-.24.02C-.2-.22.2-.22.24.02L.2.12L.08.08L.06-.03C.03-.05-.03-.05-.06-.03L-.08.08L-.2.12Z"/>`);
  return "";
}

// Where the guards are at this moment, with the way they look. `at` is [x, z, turn] for
// each; the drawing is moved, not made anew, so that it glides.
export function moveLive(group, at) {
  if (group.childElementCount !== at.length) group.innerHTML = at.map((_, i) => `<g><path d="M-.62-1.5L0-.3L.62-1.5Z"/><circle r=".46"/><text y=".27">${"ABCDEFGH"[i]}</text></g>`).join("");
  at.forEach(([x, z, turn], i) => {
    const g = group.children[i], before = Number(g.dataset.turn ?? 0), to = before + ((((-turn * 180) / Math.PI - before) % 360) + 540) % 360 - 180; // the short way round
    g.dataset.turn = to;
    g.style.transform = `translate(${f(x)}px, ${f(z)}px)`;
    g.firstElementChild.style.transform = `rotate(${f(to)}deg)`;
  });
}

// ---------------------------------------------------------------- what opens what
const list = (a) => (a.length < 2 ? a.join("") : `${a.slice(0, -1).join(", ")} and ${a.at(-1)}`);
// { id, step, title, how } for each locked door, in the order of the room numbers, exit last.
export function locks({ number, rooms, doors, gadgets }) {
  const named = (id) => { const r = rooms.find((q) => q.id === id); return `${id} (${r.name.toLowerCase()})`; };
  const first = (type, more) => gadgets.find((g) => g.type === type && Object.entries(more).every(([k, v]) => g[k] === v));
  return doors.map((d) => {
    const { name } = rooms.find((q) => q.id === d.room);
    if (d.id === "cell") return { id: d.id, step: "door", rank: 0, title: `${d.room} ${name}, where they start`, how: "A code of four digits, from the signs on its walls. The keypad needs power first, from the fuse panel in the room." };
    if (d.id === "exit") return { id: d.id, step: "exit", rank: 2, title: number > 1 ? `The stairs down to floor ${number - 1}, in the lobby` : "The exit, in the lobby", how: `The exit card, in ${named(first("card", { color: "exit" }).room)}, and the exit alarm turned off, in ${named(first("alarm", {}).room)}.`, color: "exit" };
    const how = d.lock === "card" ? `The ${d.color} keycard, in ${named(first("card", { color: d.color }).room)}.`
      : d.lock === "fuse" ? `Power, from the fuse panel in ${named(first("panel", { door: d.id }).room)}.`
        : `A code of three digits, from the signs in ${list(gadgets.filter((g) => g.type === "sign" && g.of === d.id).sort((a, b) => a.n - b.n).map((g) => named(g.room)))}.`;
    return { id: d.id, step: d.id, rank: 1, title: `${d.room} ${name}`, how, color: d.color };
  }).sort((a, b) => a.rank - b.rank || a.title.localeCompare(b.title));
}
export const lockList = (plan, done) => `<ol class="locks">${locks(plan).map((l) => `<li class="${done.includes(l.step) ? "done" : ""}"><i style="background:${CARDS[l.color] ?? "#a9c4e6"}"></i><div><b>${l.title}</b><p>${done.includes(l.step) ? "Open" : l.how}</p></div></li>`).join("")}</ol>`;

// One guard's walk, in red pencil, with arrows the way they go.
function round({ name, path, loop, post }, crowd, upright) {
  const legs = path.map((p, i) => [p, path[(i + 1) % path.length]]).slice(0, loop ? undefined : -1);
  const arrows = legs.flatMap(([[x0, z0], [x1, z1]]) => {
    const long = Math.hypot(x1 - x0, z1 - z0), turn = (Math.atan2(z1 - z0, x1 - x0) * 180) / Math.PI;
    const at = long > 9 ? [0.25, 0.75] : [0.5];
    return at.map((t) => `<path class="arrow" transform="translate(${f(x0 + (x1 - x0) * t)} ${f(z0 + (z1 - z0) * t)}) rotate(${f(turn)})" d="${loop ? "M-.25-.28L.25 0L-.25.28" : "M.1-.28L.6 0L.1.28M-.1-.28L-.6 0L-.1.28"}"/>`);
  });
  // Its letter, a little further on if another stands there already.
  const [a, b] = path, long = Math.hypot(b[0] - a[0], b[1] - a[1]), x = f(a[0] + ((b[0] - a[0]) / long) * crowd * 1.2), z = f(a[1] + ((b[1] - a[1]) / long) * crowd * 1.2);
  if (post) return `<g class="guard post"><path class="arrow" d="M${pts([[a[0] + (b[0] > a[0] ? 0.8 : -0.8), a[1] - 0.4], [a[0] + (b[0] > a[0] ? 1.5 : -1.5), a[1]], [a[0] + (b[0] > a[0] ? 0.8 : -0.8), a[1] + 0.4]]).replaceAll(" ", "L")}"/><circle cx="${f(a[0])}" cy="${f(a[1])}" r=".52"/>${upright(a[0], a[1], `<text x="${f(a[0])}" y="${f(a[1] + 0.28)}">${name}</text>`)}</g>`;
  return `<g class="guard"><path class="walk" d="M${pts(path).replaceAll(" ", "L")}${loop ? "Z" : ""}"/>${arrows.join("")}<circle cx="${x}" cy="${z}" r=".52"/>${upright(x, z, `<text x="${x}" y="${f(z + 0.28)}">${name}</text>`)}</g>`;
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
