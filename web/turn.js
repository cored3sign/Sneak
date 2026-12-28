// The papers need a wide screen. style.css hides the page on a phone that's held upright, and
// shows how to turn it. Some browsers, mostly on Android, can also be told to stay wide, but
// only while the page fills the screen, and that takes a tap.
export function keepLandscape(button, { page = document, screen = globalThis.screen, touch = globalThis.matchMedia?.("(pointer: coarse)").matches } = {}) {
  const whole = page.documentElement;
  if (!touch || !screen?.orientation?.lock || !whole.requestFullscreen) return; // an iPhone
  const turn = async () => {
    try {
      if (!page.fullscreenElement) await whole.requestFullscreen({ navigationUI: "hide" });
      await screen.orientation.lock("landscape");
    } catch { button.hidden = true; } // it said it could; then it's up to the person
  };
  button.hidden = false;
  button.addEventListener("click", turn);
  // The first button they press does it too. Whoever leaves the full screen after that wants to.
  const first = ({ target }) => {
    if (!target.closest("button")) return;
    page.removeEventListener("click", first);
    if (target !== button) turn();
  };
  page.addEventListener("click", first);
}
