// Deals a mission: the secrets of one game. Everything is random, so playing again is a
// new puzzle. The headset gets what's really in the building, and the phones get papers.
// Neither is enough alone. Pure logic, no networking.
import { secureInt } from "./keys.js";

export const WIRES = ["red", "yellow", "blue", "green", "white", "black"];
export const STEPS = ["power", "door", "card", "alarm", "exit"];
export const CARD_ROOMS = ["103", "105", "108"];
export const BREAKERS = 6;
const TAGS = ["K4", "M7", "R2", "T9", "H3", "V6"];
const LOADS = ["Keypad", "Lights", "Fan"];

const shuffle = (list, int) => {
  const a = [...list];
  for (let i = a.length - 1; i > 0; i--) { const j = int(i + 1); [a[i], a[j]] = [a[j], a[i]]; }
  return a;
};

// Which of the three loads each breaker feeds; every load has at least one.
const wiring = (int) => shuffle([0, 0, 1, 2, int(3), 1 + int(2)], int);
const feeds = (w) => w.map((load) => load === 0);

export function dealMission(int = secureInt) {
  // Three panels. The right diagrams differ, or the tag wouldn't matter.
  const panels = [];
  for (const tag of shuffle(TAGS, int).slice(0, 3)) {
    let w;
    do w = wiring(int); while (panels.some((p) => String(feeds(p.wiring)) === String(feeds(w))));
    panels.push({ tag, wiring: w });
  }
  const panel = panels[int(3)];
  const want = feeds(panel.wiring);
  let start;
  do start = want.map(() => int(2) === 1); while (String(start) === String(want));

  const chart = shuffle([0, 1, 2, 3, 4, 5, 6, 7, 8, 9], int); // chart[digit] = symbol
  const digits = shuffle([0, 1, 2, 3, 4, 5, 6, 7, 8, 9], int).slice(0, 4);

  const card = CARD_ROOMS[int(3)];

  // Three alarm models, each with its own order; all of them could apply to these wires.
  const wires = shuffle(WIRES, int).slice(0, 5);
  const orders = [];
  while (orders.length < 3) {
    const o = shuffle(wires, int).slice(0, 3);
    if (!orders.some((p) => String(p) === String(o))) orders.push(o);
  }
  const models = shuffle(["AX-10", "AX-17", "AX-70", "AX-71"], int).slice(0, 3).map((name, i) => ({ name, order: orders[i] }));
  const model = models[int(3)];

  return {
    headset: {
      panel: { tag: panel.tag, start, want },
      signs: digits.map((d) => chart[d]),
      code: digits.join(""),
      card,
      alarm: { model: model.name, wires, order: model.order },
    },
    papers: { panels: panels.sort((a, b) => a.tag.localeCompare(b.tag)), loads: LOADS, chart, card, models: models.sort((a, b) => a.name.localeCompare(b.name)) },
  };
}
