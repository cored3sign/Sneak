// The notepad: typed text, and a sheet to write on with a finger or a pen. It stays on
// this phone. Strokes are lists of x, y in thousandths of the sheet's width.
const SVG = "http://www.w3.org/2000/svg";
const MOST = 60_000; // numbers, so that it always fits in the browser's storage

/** A smooth line through the points of a stroke. */
export function pathOf(p) {
  if (p.length < 4) return "";
  let d = `M${p[0]} ${p[1]}`;
  if (p.length === 4) return `${d}L${p[2]} ${p[3]}`;
  for (let i = 2; i < p.length - 2; i += 2) d += `Q${p[i]} ${p[i + 1]} ${(p[i] + p[i + 2]) / 2} ${(p[i + 1] + p[i + 3]) / 2}`;
  return `${d}L${p.at(-2)} ${p.at(-1)}`;
}

/** Whatever was saved, made safe to use. */
export function cleanNotes(saved) {
  const strokes = Array.isArray(saved?.strokes) ? saved.strokes.filter((s) => Array.isArray(s) && s.length >= 4 && s.length % 2 === 0 && s.every(Number.isFinite)) : [];
  return { text: typeof saved?.text === "string" ? saved.text : "", strokes };
}

/** Brings the notepad to life. `save` gets the notes after every change. Returns a
    function that opens other notes, or an empty sheet. */
export function makeNotes({ text, pad, undo, clear, hint }, save) {
  let notes = cleanNotes(null), steps = [], stroke = null, finger = null, line = null;

  const draw = (s) => {
    const path = document.createElementNS(SVG, "path");
    path.setAttribute("d", pathOf(s));
    pad.append(path);
    return path;
  };
  function show() {
    pad.replaceChildren();
    notes.strokes.forEach(draw);
    buttons();
  }
  function buttons() {
    undo.disabled = !steps.length;
    clear.disabled = !notes.strokes.length;
    hint.hidden = notes.strokes.length > 0 || !!stroke;
  }
  function change(strokes) {
    steps.push(notes.strokes);
    notes.strokes = strokes;
    save(notes);
  }

  const spot = (e) => {
    const b = pad.getBoundingClientRect(), k = 1000 / (b.width || 1000);
    return [Math.round((e.clientX - b.left) * k), Math.round((e.clientY - b.top) * k)];
  };
  pad.addEventListener("pointerdown", (e) => {
    if (finger !== null || e.button > 0) return; // one finger writes; a resting palm doesn't
    text.blur();
    finger = e.pointerId;
    pad.setPointerCapture?.(finger);
    const [x, y] = spot(e);
    stroke = [x, y, x + 1, y]; // a dot, until it moves
    line = draw(stroke);
    buttons();
  });
  pad.addEventListener("pointermove", (e) => {
    if (e.pointerId !== finger) return;
    for (const m of e.getCoalescedEvents?.() ?? [e]) {
      const [x, y] = spot(m);
      if (Math.hypot(x - stroke.at(-2), y - stroke.at(-1)) >= 4) stroke.push(x, y);
    }
    line.setAttribute("d", pathOf(stroke));
  });
  for (const t of ["pointerup", "pointercancel"]) pad.addEventListener(t, (e) => {
    if (e.pointerId !== finger) return;
    finger = null;
    const done = stroke;
    stroke = null;
    if (notes.strokes.reduce((n, s) => n + s.length, done.length) > MOST) line.remove(); // the sheet is full
    else change([...notes.strokes, done]);
    buttons();
  });
  undo.addEventListener("click", () => { notes.strokes = steps.pop() ?? notes.strokes; save(notes); show(); });
  clear.addEventListener("click", () => { change([]); show(); });
  text.addEventListener("input", () => { notes.text = text.value; save(notes); });

  return (saved) => {
    notes = cleanNotes(saved);
    steps = [];
    text.value = notes.text;
    show();
  };
}
