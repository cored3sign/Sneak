// Drag, pinch and scroll to move around a drawing, by changing its viewBox.
export function makeZoomable(area, svg, onChange = () => {}) {
  const [x0, y0, w0, h0] = svg.getAttribute("viewBox").split(" ").map(Number);
  let view = { x: x0, y: y0, k: 1 };
  const fingers = new Map();

  function show() {
    view.k = Math.min(6, Math.max(1, view.k));
    const w = w0 / view.k, h = h0 / view.k;
    // The page may be taller than the drawing; half a view of slack lets edges reach the middle.
    const slack = view.k > 1 ? 0.3 : 0;
    view.x = Math.min(x0 + w0 - w + w * slack, Math.max(x0 - w * slack, view.x));
    view.y = Math.min(y0 + h0 - h + h * slack, Math.max(y0 - h * slack, view.y));
    svg.setAttribute("viewBox", `${view.x} ${view.y} ${w} ${h}`);
    onChange(view.k > 1.01);
  }
  // Metres for each pixel, and the spot under a pixel. The drawing is centred in the area.
  const scale = () => { const b = area.getBoundingClientRect(); return Math.max(w0 / view.k / b.width, h0 / view.k / b.height); };
  function spot(px, py) {
    const b = area.getBoundingClientRect(), s = scale();
    return [view.x + w0 / view.k / 2 + (px - b.left - b.width / 2) * s, view.y + h0 / view.k / 2 + (py - b.top - b.height / 2) * s];
  }
  function zoomAt(px, py, by) {
    const [sx, sy] = spot(px, py);
    view.k = Math.min(6, Math.max(1, view.k * by));
    const [nx, ny] = spot(px, py);
    view.x += sx - nx;
    view.y += sy - ny;
  }

  area.addEventListener("pointerdown", (e) => {
    if (e.target.closest("button")) return;
    fingers.set(e.pointerId, [e.clientX, e.clientY]);
    area.setPointerCapture?.(e.pointerId);
  });
  area.addEventListener("pointermove", (e) => {
    const was = fingers.get(e.pointerId);
    if (!was) return;
    const now = [e.clientX, e.clientY], s = scale();
    const other = [...fingers].find(([id]) => id !== e.pointerId)?.[1];
    if (other) {
      const far = (p) => Math.hypot(p[0] - other[0], p[1] - other[1]) || 1;
      zoomAt((now[0] + other[0]) / 2, (now[1] + other[1]) / 2, far(now) / far(was));
    }
    const share = other ? 0.5 : 1;
    view.x -= (now[0] - was[0]) * s * share;
    view.y -= (now[1] - was[1]) * s * share;
    fingers.set(e.pointerId, now);
    show();
  });
  for (const t of ["pointerup", "pointercancel"]) area.addEventListener(t, (e) => fingers.delete(e.pointerId));
  area.addEventListener("wheel", (e) => { e.preventDefault(); zoomAt(e.clientX, e.clientY, Math.exp(-e.deltaY * 0.002)); show(); }, { passive: false });
  area.addEventListener("dblclick", (e) => { zoomAt(e.clientX, e.clientY, 2.2); show(); });
  return () => { view = { x: x0, y: y0, k: 1 }; show(); };
}
