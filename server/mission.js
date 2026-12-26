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
  // Guards who wander about have no rounds to draw.
  if (!options.patrols || options.roam) for (const { papers } of dealt) papers.plan.guards = [];
  // One thing on each floor helps. Every trophy is a different one.
  const cups = shuffle([0, 1, 2, 3], int), helps = shuffle(["key", "slippers"], int);
  dealt.forEach(({ headset }, i) => headset.finds?.forEach((f) => {
    if (f.k === "trophy") f.look = cups[i % cups.length];
    if (f.k === "help") f.id = f.k = floors.length === 1 ? "key" : helps[i % 2];
  }));
  return {
    extras: dealt.flatMap(({ number: n, headset }) => [...(headset.finds ?? []).flatMap((f) => [`${n}:${f.id}`, `${n}:${f.id}.used`]), `${n}:captive`]),
    hacks: dealt.flatMap(({ number: n, papers }) => [...papers.plan.phones, ...papers.plan.doors.filter((d) => d.id.startsWith("gate"))].map((x) => `${n}:${x.id}`)),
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
  const { halls, things, zones, screens, phones, captive, restroom } = floor;
  const finds = dealFinds(floor, gadgets, int), carry = dealCarry(floor, gadgets, int);
  const computers = floor.computers?.map((c) => ({ ...c, files: filesOf(floor, gadgets, carry, finds), cameras: camerasOf(floor) }));
  const byName = (key) => (a, b) => a[key].localeCompare(b[key]);
  return {
    steps,
    headset: { number, stairs, size, height, doorHeight, spawn, rooms, doors, guards, boxes, gadgets, symbols: SYMBOLS, halls, things, zones, screens, phones, captive, restroom, finds, carry, computers },
    papers: { plan: planOf(floor), panels: panels.sort(byName("tag")), loads: LOADS, chart, symbols: SYMBOLS, models: models.sort(byName("name")) },
  };
}

// ---------------------------------------------------------------- what's hidden
// Four things nobody has to find: a note with a code, a map to the others, a trophy, and
// something that helps (dealBuilding says what). Each lies in another room if it can.
function dealFinds({ hides }, gadgets, int) {
  if (!hides?.length) return [];
  const free = shuffle(hides, int), pad = codeGate(gadgets), used = new Set();
  const take = (test) => {
    const at = free.findIndex((h) => test(h) && !used.has(h.zone)), spot = at < 0 ? free.findIndex(test) : at;
    if (spot < 0) return null;
    used.add(free[spot].zone);
    return free.splice(spot, 1)[0];
  };
  const finds = [];
  const put = (k, test, more = {}) => { const h = take(test); if (h) finds.push({ id: k, k, zone: h.zone, at: h.at, turn: h.turn, under: h.flat ? "sheet" : "carton", ...more }); };
  put("trophy", (h) => !h.flat);
  if (!finds.some((f) => f.k === "trophy")) put("trophy", () => true);
  put("map", (h) => h.flat);
  put("note", (h) => h.zone !== pad.label, { title: `Room ${pad.label}`, text: pad.code });
  put("help", (h) => h.zone !== pad.label);
  const map = finds.find((f) => f.k === "map");
  if (map) map.marks = finds.filter((f) => f !== map).map((f) => f.zone);
  return finds;
}
const codeGate = (gadgets) => gadgets.find((g) => g.type === "keypad" && g.door !== "cell");

// One guard has a copy of a keycard, best of all one who nods off.
function dealCarry({ guards }, gadgets, int) {
  if (!guards.length) return null;
  const colors = gadgets.filter((g) => g.type === "card" && g.color !== "exit").map((g) => g.color), asleep = guards.findIndex((g) => g.post?.asleep);
  return { guard: asleep < 0 ? int(guards.length) : asleep, color: colors[int(colors.length)] };
}

// What's on the computer that somebody forgot.
function filesOf({ number, guards, captive }, gadgets, carry, finds) {
  const pad = codeGate(gadgets), help = finds.find((f) => f.k === "help");
  const does = (g) => (g.post ? `${g.post.sits ? "chair" : "stands"}, end of the corridor${g.post.asleep ? " (AWAKE please)" : ""}` : g.loop ? "round" : "back and forth");
  return [
    { name: "Door codes.txt", text: `Room ${pad.label}\nCode ${pad.code}\n\nDo NOT write these down anywhere!` },
    { name: "Shifts.txt", text: guards.length ? `Floor ${number}\n${guards.map((g, i) => `${g.name}: ${does(g)}${carry?.guard === i ? `\n   has the ${carry.color} keycard` : ""}`).join("\n")}` : `Floor ${number}\nNobody tonight. Budget.` },
    { name: "Re Re lost.txt", text: `Our guest is in ${captive?.room ?? "the cellar"}.${help ? `\n\nAnd who left things lying about in ${/^hall/.test(help.zone) ? "the corridor" : help.zone}?` : ""}\n\nRegards, management` },
  ];
}

// The security cameras: where the captive is, the corridors, and where people come by.
function camerasOf({ zones, captive, rooms }) {
  const halls = (zones ?? []).filter((q) => q.id.startsWith("hall")).map((q) => q.id), named = (name) => rooms.find((q) => q.name === name)?.id;
  return [...new Set([captive?.room, ...halls, named("Lobby"), named("Server room"), named("Restroom")])].filter(Boolean).slice(0, 6);
}

// What's on the blueprint. The secrets of the things in the building aren't.
export function planOf({ number, stairs, size, rooms, doors, guards, boxes, spawn, gadgets, steps, phones = [] }) {
  const flat = (b) => [b[0], b[2], b[3], b[5]];
  const thing = ({ type, room, at, color, door, of, n, label, step }) => ({ type, room, x: at[0], z: at[2], ...(color && { color }), ...(door && { door }), ...(of && { of, n }), ...(label && { label }), ...(step && { step }) });
  return {
    number, stairs, size, rooms, start: [spawn.at[0], spawn.at[2]],
    walls: boxes.filter((b) => b.k === "wall" || b.k === "partition").map((b) => flat(b.b)),
    things: boxes.filter((b) => b.solid && b.k !== "wall" && b.k !== "partition").map((b) => flat(b.b)),
    doors: doors.filter((d) => d.id && d.id !== "entry").map(({ id, x, z, w, lock, color, out, rooms: [room] }) => ({ id, x, z, w, room, ...(lock && { lock }), ...(color && { color }), ...(out && { out }) })),
    guards: guards.map(({ name, path, loop, post }) => ({ name, path, loop, ...(post && { post: true }) })),
    gadgets: gadgets.map(thing), phones: phones.map(({ id, room, at }) => ({ id, room, x: at[0], z: at[2] })), steps: steps.map((s) => s.id),
  };
}
