// The blueprint at the top: guards walk their rounds, and a spot shows what the headset sees there.
const plan = document.getElementById("floor3"), live = plan.querySelector(".live"), NS = "http://www.w3.org/2000/svg";
const add = (parent, name, attributes) => {
  const node = document.createElementNS(NS, name);
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
  return parent.appendChild(node);
};

// ---------------------------------------------------------------- spots
const buttons = [...document.querySelectorAll("#spots button")], view = document.getElementById("view"), caption = document.getElementById("caption");
const spots = buttons.map((button) => {
  const [x, z, turn] = button.dataset.at.split(" ");
  const spot = add(live.parentNode, "g", { class: "spot", transform: `translate(${x} ${z})` });
  add(spot, "path", { d: "M0 0L-1.3-2.4H1.3Z", transform: `rotate(${turn})` });
  add(spot, "circle", { r: 0.42 });
  add(spot, "circle", { r: 1.2, class: "hit" });
  spot.addEventListener("click", () => show(button));
  button.addEventListener("click", () => show(button));
  return spot;
});
function show(button) {
  const { img, alt, text } = button.dataset;
  buttons.forEach((b, i) => { b.setAttribute("aria-pressed", b === button); spots[i].classList.toggle("on", b === button); });
  view.src = `img/${img}.webp`;
  view.alt = alt;
  caption.textContent = text;
}
spots[0].classList.add("on");

// ---------------------------------------------------------------- guards
const SPEED = 1.1; // metres a second
const guards = JSON.parse(document.getElementById("routes").textContent).map(({ name, path, loop, post }) => {
  const legs = path.map((from, i) => [from, path[(i + 1) % path.length]]).slice(0, loop || post ? undefined : -1);
  if (!loop && !post) legs.push(...legs.map(([a, b]) => [b, a]).reverse());
  const node = add(live, "g", {});
  const cone = add(node, "path", { d: "M-.62-1.5L0-.3L.62-1.5Z" });
  add(node, "circle", { r: 0.46 });
  add(node, "text", { y: 0.27 }).textContent = name;
  return { legs, post, node, cone, long: legs.map(([a, b]) => Math.hypot(b[0] - a[0], b[1] - a[1])) };
});
function walk(seconds) {
  for (const { legs, long, post, node, cone } of guards) {
    let left = post ? 0 : (seconds * SPEED) % long.reduce((a, b) => a + b, 0), i = 0;
    while (left > long[i] && i < legs.length - 1) left -= long[i++];
    const [[x0, z0], [x1, z1]] = legs[i], part = left / (long[i] || 1);
    node.setAttribute("transform", `translate(${x0 + (x1 - x0) * part} ${z0 + (z1 - z0) * part})`);
    cone.setAttribute("transform", `rotate(${(Math.atan2(x1 - x0, z0 - z1) * 180) / Math.PI})`);
  }
}
let going = !matchMedia("(prefers-reduced-motion: reduce)").matches, time = 4, last = 0;
const halt = document.getElementById("halt");
function step(now) {
  if (!going) return;
  time += Math.min((now - last) / 1000, 0.1); // no jump after the page was hidden
  last = now;
  walk(time);
  requestAnimationFrame(step);
}
function start() {
  halt.textContent = going ? "Stop the guards" : "Let the guards walk";
  last = performance.now();
  if (going) requestAnimationFrame(step);
}
halt.hidden = false;
halt.addEventListener("click", () => { going = !going; start(); });
plan.classList.add("walking");
walk(time);
start();
