// Deals the secrets of one game for a floor: codes, wires and breakers. The headset gets
// what's really in the building, and the phones get papers. Neither is enough alone.
// Pure logic, no networking.
import { secureInt } from "./keys.js";
import { SYMBOLS } from "./building/symbols.js";
import { USUAL } from "../web/options.js";

export const WIRES = ["red", "yellow", "blue", "green", "white", "black"];
export const BREAKERS = 6;
const TAGS = ["K4", "M7", "R2", "T9", "H3", "V6"];
const LOADS = ["Door", "Lights", "Fan"];
const DIGITS = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];

const shuffle = (list, int) => {
  const a = [...list];
  for (let i = a.length - 1; i > 0; i--) { const j = int(i + 1); [a[i], a[j]] = [a[j], a[i]]; }
  return a;
};

// Which of the three loads each breaker feeds; every load has at least one.
const wiring = (int) => shuffle([0, 0, 1, 2, int(3), 1 + int(2)], int);
const feeds = (w) => w.map((load) => load === 0);

// A floor has more patrols than most games use.
export const withGuards = (floor, n) => ({ ...floor, guards: floor.guards.slice(0, n) });

// All floors of a building, as the host wants them (see web/options.js). Steps get their
// floor's number in front, as in "3:power".
export function dealBuilding({ floors }, options = USUAL, int = secureInt) {
  const dealt = floors.map((f, i) => ({ number: f.number, ...dealMission(withGuards(f, options.guards[i]), int) }));
  if (!options.patrols) for (const { papers } of dealt) papers.plan.guards = [];
  return {
    steps: dealt.flatMap(({ number: n, steps }) => steps.map((s) => ({ id: `${n}:${s.id}`, needs: s.needs.map((x) => `${n}:${x}`) }))),
    headset: { floors: dealt.map((d) => d.headset) },
    papers: { floors: dealt.map((d) => d.papers) },
  };
}

export function dealMission(floor, int = secureInt) {
  // One diagram for each panel in the building and at least one more. The right answers
  // differ, or the tag wouldn't matter.
  const real = floor.gadgets.filter((g) => g.type === "panel");
  const panels = [];
  for (const tag of shuffle(TAGS, int).slice(0, real.length + 2)) {
    let w;
    do w = wiring(int); while (panels.some((p) => String(feeds(p.wiring)) === String(feeds(w))));
    panels.push({ tag, wiring: w });
  }
  const chart = shuffle(DIGITS, int); // chart[digit] = symbol
  const codes = {}; // door -> digits

  // Three alarm models, each with its own order; all of them could apply to these wires.
  const wires = shuffle(WIRES, int).slice(0, 5);
  const orders = [];
  while (orders.length < 3) {
    const o = shuffle(wires, int).slice(0, 3);
    if (!orders.some((p) => String(p) === String(o))) orders.push(o);
  }
  const models = shuffle(["AX-10", "AX-17", "AX-70", "AX-71"], int).slice(0, 3).map((name, i) => ({ name, order: orders[i] }));

  const gadgets = floor.gadgets.map((g) => {
    if (g.type === "panel") {
      const { tag, wiring: w } = panels[real.indexOf(g)], want = feeds(w);
      let start;
      do start = want.map(() => int(2) === 1); while (String(start) === String(want));
      return { ...g, tag, start, want };
    }
    if (g.type === "keypad") {
      codes[g.door] = shuffle(DIGITS, int).slice(0, g.signs);
      return { ...g, code: codes[g.door].join("") };
    }
    if (g.type === "alarm") return { ...g, model: models[0].name, wires, order: models[0].order };
    return { ...g };
  });
  for (const g of gadgets) if (g.type === "sign") g.symbol = chart[codes[g.of][g.n - 1]];

  const { number, stairs, rooms, size, height, doorHeight, spawn, doors, guards, boxes, steps } = floor;
  const byName = (key) => (a, b) => a[key].localeCompare(b[key]);
  return {
    steps,
    headset: { number, stairs, size, height, doorHeight, spawn, rooms, doors, guards, boxes, gadgets, symbols: SYMBOLS },
    papers: { plan: planOf(floor), panels: panels.sort(byName("tag")), loads: LOADS, chart, symbols: SYMBOLS, models: models.sort(byName("name")) },
  };
}

// What's on the blueprint. The secrets of the things in the building aren't.
export function planOf({ number, stairs, size, rooms, doors, guards, boxes, spawn, gadgets, steps }) {
  const flat = (b) => [b[0], b[2], b[3], b[5]];
  const thing = ({ type, room, at, color, door, of, n, label, step }) => ({ type, room, x: at[0], z: at[2], ...(color && { color }), ...(door && { door }), ...(of && { of, n }), ...(label && { label }), ...(step && { step }) });
  return {
    number, stairs, size, rooms, start: [spawn.at[0], spawn.at[2]],
    walls: boxes.filter((b) => b.k === "wall" || b.k === "partition").map((b) => flat(b.b)),
    things: boxes.filter((b) => b.solid && b.k !== "wall" && b.k !== "partition").map((b) => flat(b.b)),
    doors: doors.filter((d) => d.id && d.id !== "entry").map(({ id, x, z, w, lock, color, out, rooms: [room] }) => ({ id, x, z, w, room, ...(lock && { lock }), ...(color && { color }), ...(out && { out }) })),
    guards: guards.map(({ name, path, loop }) => ({ name, path, loop })),
    gadgets: gadgets.map(thing), steps: steps.map((s) => s.id),
  };
}
