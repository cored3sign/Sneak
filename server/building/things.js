// What the furniture looks like. Each is drawn in its own space: x to the right, y up,
// and the front towards +z; `m` is the Mesher. Few, clean shapes, in real colors.

export const C = {
  oak: "#a9825a", walnut: "#6d4c36", white: "#d8d6cf", steel: "#8b9094", dark: "#2b2e33", black: "#17181b", rubber: "#222326",
  fabric: "#4d6173", fabric2: "#7a5548", seat: "#33383f", card: "#a67c52", card2: "#b98f63", tape: "#cdb58c", putty: "#b3aa98", green: "#5f7355",
  leaf: "#58713c", leaf2: "#7a7440", clay: "#a45f43", paper: "#dedbd0", red: "#a83226", blue: "#35567c", mustard: "#c09a3a", teal: "#3b6b6b",
  screen: "#0e1a22", glow: "#5fb4d8", chrome: "#aab0b4", glass: "#0b1a30", cork: "#a88556",
};
const BINDERS = ["#8a3b32", "#35567c", "#51705a", "#c0a35a", "#54565c", "#7c7f86"];
const SHIRTS = ["#a83226", "#35567c", "#c09a3a", "#d8d6cf"];

const legs = (m, w, d, h, s, color, dx = 0.05, dz = 0.05) => {
  for (const x of [-1, 1]) for (const z of [-1, 1]) m.box(x * (w / 2 - dx) - s, 0, z * (d / 2 - dz) - s, x * (w / 2 - dx) + s, h, z * (d / 2 - dz) + s, color);
};

function workplace(m, y, x, z, r) { // a computer and what's left around it
  const lit = r.chance(0.3), s = r.between(-0.2, 0.2);
  m.turned(x, z, s, () => {
    m.box(-0.11, y, -0.12, 0.11, y + 0.015, 0.06, C.dark);
    m.box(-0.025, y, -0.07, 0.025, y + 0.16, -0.045, C.dark);
    m.box(-0.29, y + 0.11, -0.05, 0.29, y + 0.45, -0.015, C.black);
    m.face([-0.275, y + 0.125, -0.013], [0.55, 0, 0], [0, 0.31, 0], [0, 0, 1], lit ? C.glow : C.screen, { glow: lit ? 0.55 : 0 });
    if (lit) for (let i = 0; i < 4; i++) m.face([-0.24, y + 0.38 - i * 0.055, -0.011], [r.between(0.12, 0.4), 0, 0], [0, 0.02, 0], [0, 0, 1], "#d9f2fb", { glow: 0.9 });
  });
  m.turned(x + r.between(-0.04, 0.04), z + 0.2, r.between(-0.12, 0.12), () => {
    m.box(-0.2, y, -0.06, 0.2, y + 0.018, 0.06, C.dark);
    m.face([-0.185, y + 0.0185, 0.048], [0.37, 0, 0], [0, 0, -0.096], [0, 1, 0], "#44484e");
  });
  m.box(x + 0.27, y, z + 0.17, x + 0.32, y + 0.022, z + 0.25, C.dark);
}
function litter(m, y, w, d, r, n) { // papers, a mug
  for (let i = 0; i < n; i++) m.turned(r.between(-w / 2 + 0.2, w / 2 - 0.2), r.between(-d / 2 + 0.2, d / 2 - 0.2), r.between(0, 3), () => m.face([-0.1, y + 0.002 + i * 0.001, 0.14], [0.2, 0, 0], [0, 0, -0.28], [0, 1, 0], C.paper));
  if (r.chance(0.6)) { const x = r.between(-w / 2 + 0.12, w / 2 - 0.12); m.prism(x, y, -d / 2 + 0.16, 0.036, 0.04, 0.095, 8, r.pick(SHIRTS)); }
}

function carton(m, x, y, z, w, h, d, r) {
  m.turned(x, z, r.between(-0.1, 0.1), () => {
    const c = r.pick([C.card, C.card2, C.card]);
    m.bevel(-w / 2, y, -d / 2, w / 2, y + h, d / 2, c, 0.006);
    m.face([-0.03, y + h + 0.001, d / 2], [0.06, 0, 0], [0, 0, -d], [0, 1, 0], C.tape);
    m.face([-0.03, y + h * 0.72, d / 2 + 0.001], [0.06, 0, 0], [0, h * 0.28, 0], [0, 0, 1], C.tape);
    if (r.chance(0.6)) m.face([w * 0.1, y + h * 0.18, d / 2 + 0.001], [w * 0.28, 0, 0], [0, h * 0.25, 0], [0, 0, 1], C.paper);
  });
}

function handle(m, x, y, z, w = 0.12) { m.box(x - w / 2, y, z, x + w / 2, y + 0.018, z + 0.022, C.chrome); }

const DRAW = {
  desk(m, { w, d, h, card }, r) {
    const top = r.pick([C.oak, C.oak, C.walnut, C.white]);
    m.bevel(-w / 2, h - 0.035, -d / 2, w / 2, h, d / 2, top, 0.006, 0.4);
    m.box(-w / 2 + 0.02, 0, -d / 2 + 0.03, -w / 2 + 0.05, h - 0.035, d / 2 - 0.04, C.dark);
    m.box(-w / 2 + 0.05, 0.25, -d / 2 + 0.03, w / 2 - 0.05, h - 0.035, -d / 2 + 0.05, top);
    const s = w / 2 - 0.43;
    m.box(s, 0.02, -d / 2 + 0.05, w / 2 - 0.02, h - 0.035, d / 2 - 0.06, C.putty);
    for (let i = 0; i < 3; i++) { m.box(s + 0.01, 0.05 + i * 0.215, d / 2 - 0.06, w / 2 - 0.03, 0.05 + i * 0.215 + 0.2, d / 2 - 0.045, "#c0b8a7"); handle(m, s + 0.2, 0.16 + i * 0.215, d / 2 - 0.045); }
    if (r.chance(0.85)) workplace(m, h, r.between(-0.12, 0.02), -d / 2 + 0.24, r);
    if (!card) litter(m, h, w, d, r, r.int(4));
    if (r.chance(0.3)) { m.box(-w / 2 + 0.08, h, -d / 2 + 0.08, -w / 2 + 0.3, h + 0.05, -d / 2 + 0.38, C.black); m.box(-w / 2 + 0.09, h + 0.05, -d / 2 + 0.1, -w / 2 + 0.29, h + 0.085, -d / 2 + 0.15, C.black); }
  },
  chair(m, _, r) {
    const c = r.pick([C.seat, C.seat, C.fabric, C.fabric2]);
    for (let i = 0; i < 5; i++) m.turned(0, 0, i * 1.2566, () => { m.box(-0.018, 0.055, 0, 0.018, 0.085, 0.27, C.dark); m.box(-0.025, 0, 0.235, 0.025, 0.055, 0.29, C.rubber); });
    m.prism(0, 0.07, 0, 0.028, 0.022, 0.35, 6, C.chrome);
    m.bevel(-0.235, 0.42, -0.23, 0.235, 0.5, 0.23, c, 0.025);
    m.box(-0.03, 0.44, -0.29, 0.03, 0.72, -0.265, C.dark);
    m.slab([-0.21, 0.58, -0.235], [0.21, 0.58, -0.235], [0.18, 1.02, -0.31], [-0.18, 1.02, -0.31], 0.05, c);
    for (const s of [-1, 1]) { m.box(s * 0.26 - 0.015, 0.45, -0.06, s * 0.26 + 0.015, 0.66, -0.03, C.dark); m.box(s * 0.26 - 0.025, 0.66, -0.15, s * 0.26 + 0.025, 0.685, 0.12, C.dark); }
  },
  table(m, { w, d, h, card }, r) {
    m.bevel(-w / 2, h - 0.035, -d / 2, w / 2, h, d / 2, r.pick([C.oak, C.white, C.walnut]), 0.008, 0.4);
    legs(m, w, d, h - 0.035, 0.022, C.dark, 0.07, 0.07);
    if (!card) litter(m, h, w, d, r, r.int(5));
    m.prism(w * 0.2, h, -d * 0.18, 0.036, 0.04, 0.095, 8, r.pick(SHIRTS));
  },
  bench(m, { w, d, h }, r) {
    m.bevel(-w / 2, h - 0.05, -d / 2, w / 2, h, d / 2, "#8d7351", 0.006, 0.4);
    legs(m, w, d, h - 0.05, 0.025, C.steel);
    m.box(-w / 2 + 0.05, 0.2, -d / 2 + 0.05, w / 2 - 0.05, 0.225, d / 2 - 0.05, C.steel);
    carton(m, -w * 0.22, 0.225, 0, 0.36, 0.24, 0.34, r);
    m.bevel(w * 0.5 - 0.42, h, -d / 2 + 0.05, w * 0.5 - 0.08, h + 0.16, -d / 2 + 0.24, C.red, 0.01);
    m.box(w * 0.5 - 0.32, h + 0.16, -d / 2 + 0.13, w * 0.5 - 0.18, h + 0.19, -d / 2 + 0.155, C.dark);
  },
  shelf(m, { w, d, h }, r) {
    for (const x of [-1, 1]) m.box(x * (w / 2 - 0.0125) - 0.0125, 0, -d / 2, x * (w / 2 - 0.0125) + 0.0125, h, d / 2, C.steel);
    m.box(-w / 2, 0.05, -d / 2, w / 2, h, -d / 2 + 0.015, "#6f7478");
    const wood = r.chance(0.5);
    for (let i = 0; i < 5; i++) {
      const y = 0.08 + i * ((h - 0.1) / 4);
      m.box(-w / 2 + 0.025, y - 0.02, -d / 2, w / 2 - 0.025, y, d / 2, wood ? C.oak : C.steel);
      if (i === 4) continue;
      for (let x = -w / 2 + 0.06; x < w / 2 - 0.12;) {
        if (r.chance(0.18)) { x += r.between(0.1, 0.3); continue; }
        if (i % 2 === 0 && r.chance(0.45) && x < w / 2 - 0.44) { carton(m, x + 0.18, y, 0, 0.34, r.between(0.2, 0.34), Math.min(d - 0.08, 0.34), r); x += 0.4; continue; }
        const t = r.between(0.045, 0.075), tall = r.between(0.26, 0.32), c = r.pick(BINDERS);
        m.box(x, y, -d / 2 + 0.06, x + t, y + tall, -d / 2 + 0.34, c);
        m.face([x + 0.01, y + tall * 0.55, -d / 2 + 0.341], [t - 0.02, 0, 0], [0, 0.07, 0], [0, 0, 1], C.paper);
        x += t + 0.004;
      }
    }
  },
  files(m, { w, d, h }, r) {
    const n = Math.max(1, Math.round(w / 0.48)), c = r.pick([C.putty, C.steel, C.green]), rows = 4;
    for (let i = 0; i < n; i++) {
      const x0 = -w / 2 + (i * w) / n, x1 = x0 + w / n;
      m.bevel(x0 + 0.003, 0, -d / 2, x1 - 0.003, h, d / 2 - 0.02, c, 0.006);
      for (let j = 0; j < rows; j++) {
        const y0 = 0.05 + (j * (h - 0.07)) / rows, y1 = y0 + (h - 0.07) / rows - 0.012, out = r.chance(0.08) ? 0.12 : 0;
        m.box(x0 + 0.02, y0, d / 2 - 0.02, x1 - 0.02, y1, d / 2 + out, c);
        handle(m, (x0 + x1) / 2, y1 - 0.08, d / 2 + out, 0.14);
        m.face([(x0 + x1) / 2 - 0.045, y1 - 0.05, d / 2 + out + 0.001], [0.09, 0, 0], [0, 0.032, 0], [0, 0, 1], C.paper);
      }
    }
    if (r.chance(0.6)) carton(m, r.between(-w / 2 + 0.2, w / 2 - 0.2), h, -0.02, 0.32, 0.22, 0.32, r);
  },
  cabinet(m, { w, d, h }, r) {
    const c = r.pick([C.oak, C.walnut, C.white]);
    m.bevel(-w / 2, 0.06, -d / 2, w / 2, h, d / 2 - 0.02, c, 0.008, 0.5);
    m.box(-w / 2 + 0.03, 0, -d / 2 + 0.03, w / 2 - 0.03, 0.06, d / 2 - 0.06, C.dark);
    for (const s of [-1, 1]) { m.box(s < 0 ? -w / 2 + 0.01 : 0.004, 0.08, d / 2 - 0.02, s < 0 ? -0.004 : w / 2 - 0.01, h - 0.02, d / 2, c); m.box(s * 0.035 - 0.007, h * 0.55, d / 2, s * 0.035 + 0.007, h * 0.55 + 0.14, d / 2 + 0.022, C.chrome); }
    m.prism(-w * 0.3, h, 0, 0.07, 0.1, 0.16, 7, C.clay); leaves(m, -w * 0.3, h + 0.13, 0, 0.3, 6, r);
    if (r.chance(0.7)) for (let i = 0, x = 0; i < 5; i++) { const t = r.between(0.03, 0.06); m.box(x, h, -0.1, x + t, h + r.between(0.2, 0.29), 0.08, r.pick(BINDERS)); x += t + 0.003; }
  },
  counter(m, { w, d, h }, r) {
    m.box(-w / 2, 0.08, -d / 2, w / 2, h - 0.04, d / 2 - 0.05, C.white, 0.5);
    m.box(-w / 2, 0, -d / 2, w / 2, 0.08, d / 2 - 0.1, C.dark);
    m.bevel(-w / 2, h - 0.04, -d / 2, w / 2, h, d / 2, "#54585c", 0.006, 0.4);
    const n = Math.round(w / 0.55);
    for (let i = 0; i < n; i++) { const x0 = -w / 2 + (i * w) / n; m.box(x0 + 0.008, 0.1, d / 2 - 0.05, x0 + w / n - 0.008, h - 0.06, d / 2 - 0.032, C.white); handle(m, x0 + w / n / 2, h - 0.12, d / 2 - 0.032, 0.14); }
    if (h > 0.85) {
      m.box(w * 0.15, h - 0.001, -0.14, w * 0.15 + 0.42, h + 0.004, 0.16, C.chrome);
      m.face([w * 0.15 + 0.02, h + 0.005, 0.14], [0.38, 0, 0], [0, 0, -0.26], [0, 1, 0], "#3c4043");
      m.box(w * 0.15 + 0.2, h, -0.2, w * 0.15 + 0.225, h + 0.24, -0.175, C.chrome); m.box(w * 0.15 + 0.2, h + 0.215, -0.2, w * 0.15 + 0.225, h + 0.24, -0.03, C.chrome);
      m.bevel(-w / 2 + 0.15, h, -d / 2 + 0.08, -w / 2 + 0.4, h + 0.36, -d / 2 + 0.36, C.black, 0.012);
      m.prism(-w / 2 + 0.275, h + 0.03, -d / 2 + 0.42, 0.055, 0.06, 0.13, 8, "#4a3a30");
      m.bevel(-w / 2 + 0.55, h, -d / 2 + 0.06, -w / 2 + 1.02, h + 0.27, -d / 2 + 0.4, C.chrome, 0.01); // a microwave
      m.face([-w / 2 + 0.57, h + 0.03, -d / 2 + 0.401], [0.31, 0, 0], [0, 0.21, 0], [0, 0, 1], C.black);
    }
  },
  fridge(m, { w, d, h }) {
    m.bevel(-w / 2, 0.03, -d / 2, w / 2, h, d / 2 - 0.05, C.white, 0.012, 0.5);
    m.bevel(-w / 2, 0.05, d / 2 - 0.045, w / 2, h * 0.66, d / 2, C.white, 0.012);
    m.bevel(-w / 2, h * 0.67, d / 2 - 0.045, w / 2, h, d / 2, C.white, 0.012);
    m.box(-w / 2 + 0.05, h * 0.4, d / 2, -w / 2 + 0.075, h * 0.64, d / 2 + 0.035, C.chrome); m.box(-w / 2 + 0.05, h * 0.7, d / 2, -w / 2 + 0.075, h * 0.84, d / 2 + 0.035, C.chrome);
    m.face([0.08, h * 0.5, d / 2 + 0.001], [0.13, 0.01, 0], [-0.01, 0.17, 0], [0, 0, 1], C.mustard);
  },
  vending(m, { w, d, h }, r) {
    m.bevel(-w / 2, 0.04, -d / 2, w / 2, h, d / 2 - 0.02, C.red, 0.015, 0.5);
    const x0 = -w / 2 + 0.06, x1 = w / 2 - 0.27;
    m.face([x0, 0.5, d / 2 - 0.019], [x1 - x0, 0, 0], [0, h - 0.62, 0], [0, 0, 1], "#c8dbe0", { glow: 0.5 });
    for (let i = 0; i < 5; i++) for (let j = 0; j < 5; j++) if (r.chance(0.6)) { const x = x0 + 0.03 + j * 0.115, y = 0.53 + i * 0.235; m.box(x, y, d / 2 - 0.018, x + 0.085, y + 0.16, d / 2 - 0.002, r.pick([C.mustard, C.blue, C.teal, C.red, "#c96f2e"])); }
    m.box(w / 2 - 0.21, 0.95, d / 2 - 0.02, w / 2 - 0.06, 1.35, d / 2, C.dark); m.box(x0, 0.22, d / 2 - 0.02, x1, 0.4, d / 2 - 0.005, C.black);
  },
  rack(m, { w, d, h }, r) {
    m.bevel(-w / 2, 0, -d / 2, w / 2, h, d / 2 - 0.03, C.black, 0.01, 0.6);
    for (let y = 0.1; y < h - 0.12;) {
      const t = r.pick([0.045, 0.045, 0.09, 0.13]);
      m.box(-w / 2 + 0.05, y, d / 2 - 0.03, w / 2 - 0.05, y + t - 0.006, d / 2 - 0.008, r.pick(["#2f3338", "#3a3f45", "#24272b"]));
      const n = r.int(5);
      for (let i = 0; i < n; i++) m.face([-w / 2 + 0.08 + i * 0.022, y + t * 0.35, d / 2 - 0.007], [0.009, 0, 0], [0, 0.009, 0], [0, 0, 1], r.chance(0.8) ? "#4be08a" : "#ffb02e", { glow: 1 });
      y += t + (r.chance(0.12) ? 0.09 : 0);
    }
  },
  sofa(m, { w, d }, r) {
    const c = r.pick([C.fabric, C.fabric2, C.teal]);
    m.bevel(-w / 2, 0.1, -d / 2, w / 2, 0.3, d / 2, c, 0.02);
    m.bevel(-w / 2 + 0.15, 0.3, -d / 2 + 0.18, -0.005, 0.44, d / 2 + 0.01, c, 0.03); m.bevel(0.005, 0.3, -d / 2 + 0.18, w / 2 - 0.15, 0.44, d / 2 + 0.01, c, 0.03);
    m.bevel(-w / 2, 0.3, -d / 2, w / 2, 0.8, -d / 2 + 0.2, c, 0.03);
    for (const s of [-1, 1]) m.bevel(s < 0 ? -w / 2 : w / 2 - 0.15, 0.3, -d / 2 + 0.2, s < 0 ? -w / 2 + 0.15 : w / 2, 0.58, d / 2, c, 0.025);
    legs(m, w, d, 0.1, 0.02, C.dark, 0.08, 0.08);
  },
  reception(m, { w, d, h }, r) {
    m.box(-w / 2, 0, -d / 2 + 0.03, w / 2, h - 0.05, d / 2 - 0.03, C.walnut, 0.4);
    for (let x = -w / 2; x < w / 2 - 0.05; x += 0.1) m.box(x + 0.012, 0.08, d / 2 - 0.03, x + 0.088, h - 0.07, d / 2 - 0.012, C.oak);
    m.bevel(-w / 2 - 0.03, h - 0.05, -d / 2, w / 2 + 0.03, h, d / 2 + 0.02, C.white, 0.01, 0.4);
    m.prism(w * 0.32, h, 0, 0.03, 0.045, 0.035, 8, C.mustard);
    m.turned(-w * 0.2, 0, 0.2, () => m.box(-0.11, h, -0.15, 0.11, h + 0.02, 0.15, C.paper));
  },
  cubicle(m, { w, d, card }, r) {
    // The desk is 0.7 deep, with a low wall behind it and one at its side.
    const x0 = -w / 2, z0 = -d / 2, c = r.pick([C.fabric, C.fabric, "#66716a"]);
    for (const [a, b, e, f] of [[x0, z0, w / 2, z0 + 0.06], [x0, z0 + 0.06, x0 + 0.06, d / 2]]) { m.box(a, 0.06, b, e, 1.31, f, c, 0.45); m.box(a, 1.31, b, e, 1.35, f, C.chrome); m.box(a, 0, b, e, 0.06, f, C.dark); }
    m.bevel(x0 + 0.06, 0.7, z0 + 0.06, w / 2 - 0.3, 0.74, z0 + 0.76, C.white, 0.006, 0.4);
    m.box(w / 2 - 0.72, 0.02, z0 + 0.1, w / 2 - 0.32, 0.7, z0 + 0.7, C.putty);
    for (let i = 0; i < 3; i++) handle(m, w / 2 - 0.52, 0.16 + i * 0.215, z0 + 0.7);
    m.box(x0 + 0.08, 0, z0 + 0.1, x0 + 0.11, 0.7, z0 + 0.7, C.dark);
    if (r.chance(0.8)) workplace(m, 0.74, -0.15, z0 + 0.32, r);
    for (let i = 0; i < 4; i++) if (r.chance(0.7)) { const x = r.between(x0 + 0.2, w / 2 - 0.5), y = r.between(0.98, 1.15); m.face([x, y, z0 + 0.062 + i * 0.001], [0.12, r.between(-0.01, 0.01), 0], [0, 0.13, 0], [0, 0, 1], r.pick([C.paper, C.mustard, C.paper, "#a9c4a0"])); }
    if (!card) m.at0(0, z0 + 0.41, () => litter(m, 0.74, w * 0.7, 0.6, r, r.int(3)));
  },
  plant(m, _, r) {
    m.prism(0, 0, 0, 0.15, 0.2, 0.36, 9, r.pick([C.clay, C.white, C.dark]));
    m.prism(0, 0.33, 0, 0.17, 0.17, 0.005, 9, "#3a2c22");
    m.prism(0, 0.33, 0, 0.02, 0.012, 0.5, 5, C.walnut);
    leaves(m, 0, 0.45, 0, 0.62, 15, r);
  },
  bin(m, { h }, r) { m.prism(0, 0, 0, 0.11, 0.15, h, 10, r.pick([C.dark, C.steel])); m.prism(0, h, 0, 0.125, 0.125, 0.002, 10, C.black); for (let i = 0; i < 3; i++) m.prism(r.between(-0.07, 0.07), h - 0.03, r.between(-0.07, 0.07), 0.05, 0.02, 0.06, 5, C.paper); },
  cooler(m, { w, d, h }) {
    m.bevel(-w / 2, 0, -d / 2, w / 2, h * 0.75, d / 2, C.white, 0.015);
    m.box(-0.09, h * 0.5, d / 2, 0.09, h * 0.66, d / 2 + 0.004, C.dark); m.box(-0.05, h * 0.58, d / 2, -0.02, h * 0.62, d / 2 + 0.03, C.blue); m.box(0.02, h * 0.58, d / 2, 0.05, h * 0.62, d / 2 + 0.03, C.red);
    m.prism(0, h * 0.75, 0, 0.06, 0.13, 0.07, 10, "#6e9cb5"); m.prism(0, h * 0.75 + 0.07, 0, 0.13, 0.13, 0.27, 10, "#7fadc4");
  },
  crates(m, { w, d, h }, r) {
    const n = Math.max(1, Math.round(w / 0.48)), dw = w / n;
    for (let i = 0; i < n; i++) for (let j = 0, y = 0; j < 3 && y < h - 0.12; j++) {
      const t = j === 2 ? h - y : Math.min(h - y, r.between(0.3, 0.42));
      if (j === 2 && i > 0 && r.chance(0.4)) break;
      carton(m, -w / 2 + dw * (i + 0.5), y, 0, dw - 0.05, t, d - 0.08, r);
      y += t;
    }
  },
  whiteboard(m, { w }, r) {
    m.box(-w / 2, 1.0, 0, w / 2, 1.95, 0.025, C.chrome); m.face([-w / 2 + 0.025, 1.025, 0.026], [w - 0.05, 0, 0], [0, 0.9, 0], [0, 0, 1], "#e6e8e6", { size: 0.4 });
    m.box(-w / 2 + 0.2, 0.985, 0.025, w / 2 - 0.2, 1.0, 0.08, C.chrome);
    for (let i = 0; i < 9; i++) { const x = r.between(-w / 2 + 0.1, w / 2 - 0.55), y = r.between(1.15, 1.8); m.face([x, y, 0.027], [r.between(0.12, 0.42), r.between(-0.015, 0.02), 0], [0, 0.011, 0], [0, 0, 1], r.pick([C.blue, C.red, C.black])); }
  },
  window(m, { w }, r) {
    const y0 = 0.95, y1 = 2.15, x = w / 2;
    m.face([-x + 0.04, y0 + 0.04, 0.004], [w - 0.08, 0, 0], [0, y1 - y0 - 0.08, 0], [0, 0, 1], "#16294a", { glow: 0.8 });
    // Faraway lit windows, and the edge of the next building
    m.face([-x + 0.04, y0 + 0.04, 0.005], [w - 0.08, 0, 0], [0, r.between(0.2, 0.45), 0], [0, 0, 1], "#0a1322", { glow: 0.8 });
    for (let i = 0; i < 5; i++) if (r.chance(0.6)) m.face([r.between(-x + 0.08, x - 0.12), y0 + r.between(0.06, 0.3), 0.006], [0.028, 0, 0], [0, 0.036, 0], [0, 0, 1], "#e8b864", { glow: 0.7 });
    for (const [a, b, c, d] of [[-x, y0, x, y0 + 0.045], [-x, y1 - 0.045, x, y1], [-x, y0, -x + 0.045, y1], [x - 0.045, y0, x, y1], [-0.02, y0, 0.02, y1]]) m.box(a, b, 0, c, d, 0.035, C.white);
    m.bevel(-x - 0.04, y0 - 0.035, 0, x + 0.04, y0, 0.1, C.white, 0.006);
    const blind = r.between(0.1, 0.55);
    for (let y = y1 - 0.05; y > y1 - blind; y -= 0.045) m.slab([-x + 0.05, y - 0.02, 0.06], [x - 0.05, y - 0.02, 0.06], [x - 0.05, y, 0.03], [-x + 0.05, y, 0.03], 0.003, "#b9b4a6");
  },
};

function leaves(m, x, y, z, size, n, r) {
  for (let i = 0; i < n; i++) {
    const a = i * 2.4 + r.between(-0.3, 0.3), up = r.between(0.15, 1.05), l = size * r.between(0.55, 1), ca = Math.cos(a), sa = Math.sin(a), b = y + (i / n) * size * 0.45, wide = l * 0.2;
    const mid = [x + ca * l * 0.5, b + l * 0.5 * up, z + sa * l * 0.5], tip = [x + ca * l, b + l * up * 0.62, z + sa * l], c = r.pick([C.leaf, C.leaf, "#48612f", C.leaf2]);
    const s = [-sa * wide, 0.02, ca * wide];
    for (const k of [-1, 1]) m.leaf([x, b, z], [mid[0] + s[0] * k, mid[1] - 0.02, mid[2] + s[2] * k], tip, mid, c);
  }
}

export function drawThing(m, item, r) {
  m.at0(item.x, item.z, () => DRAW[item.k]?.(m, item, r), (item.turn * Math.PI) / 180);
}
