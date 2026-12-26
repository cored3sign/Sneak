// The host's choices for the next game, as a form that folds up into one line.
import { CHOICES, USUAL, cleanOptions } from "./options.js";

const WORDS = ["no", "one", "two", "three", "four", "five"];
const count = (n, one, many = `${one}s`) => `${WORDS[n] ?? n} ${n === 1 ? one : many}`;
const list = (a) => (a.length < 2 ? a.join("") : `${a.slice(0, -1).join(", ")} and ${a.at(-1)}`);
const capital = (s) => s[0].toUpperCase() + s.slice(1);

// The choices in a sentence or two. What's usual isn't mentioned, except the main things.
export function describe({ floors, guards, chances, alert, limit, patrols, light, roam, live }) {
  const same = guards.every((g) => g === guards[0]);
  const about = guards.some(Boolean) ? (same ? `${count(guards[0], "guard")}${floors > 1 ? " on each" : ""}` : `${list(guards.map((g) => WORDS[g]))} guards`) : "no guards";
  return [
    `${count(floors, "floor")} with ${about}`,
    chances ? `${count(chances, "chance")}${floors > 1 ? " on each floor" : ""}` : "no limit to the chances",
    ...(alert !== USUAL.alert ? [`${alert} guards`] : []), ...(limit ? [`${limit} minutes`] : []),
    ...(roam ? ["guards wander about"] : patrols ? [] : ["rounds not on the blueprint"]), ...(light ? [] : ["no red light"]), ...(live ? ["phones see the guards"] : []),
  ].map((s) => `${capital(s)}.`).join(" ");
}

const LABELS = {
  chances: (n) => (n ? String(n) : "No limit"), limit: (n) => (n ? `${n} min` : "None"),
  alert: capital, patrols: (on) => (on ? "Shown" : "Hidden"), light: (on) => (on ? "On" : "Off"),
  roam: (on) => (on ? "Wander about" : "Keep to them"), live: (on) => (on ? "Yes" : "No"),
};

// Fills `root`, a <details>, and calls `changed` with the options after every choice.
export function makeSetup(root, from, changed) {
  let now = cleanOptions(from);
  const kept = [...now.guards, ...USUAL.guards.slice(now.guards.length)]; // also of floors that aren't chosen
  const row = (name, title, note = "", i) => `<fieldset data-row="${name}${i ?? ""}"><legend>${title}</legend><div class="choices">${CHOICES[name].map((v) => `<label><input type="radio" name="${name}${i ?? ""}" value="${v}"><span>${(LABELS[name] ?? String)(v)}</span></label>`).join("")}</div>${note && `<p class="soft">${note}</p>`}</fieldset>`;
  root.innerHTML = `<summary><b>Game options</b><span></span></summary><div class="setup">
${row("floors", "Floors")}
${USUAL.guards.map((_, i) => row("guards", "", "", i)).join("")}
${row("alert", "How quickly guards notice")}
${row("chances", "Chances on each floor", "Every shot costs one.")}
${row("limit", "Time limit")}
${row("live", "Phones see where guards are now", "Yes makes it easier.")}
${row("patrols", "Guards’ rounds on the blueprint", "Hidden is harder for the phones.")}
${row("roam", "Guards and their rounds", "Wandering guards are the hardest. There are no rounds to draw then.")}
${row("light", "Red light where guards look", "Off is harder for the headset.")}
<button type="button">Back to the usual game</button></div>`;
  const box = (name, v) => root.querySelector(`input[name="${name}"][value="${v}"]`);
  function show() {
    for (const name in CHOICES) if (name !== "guards") box(name, now[name]).checked = true;
    USUAL.guards.forEach((_, i) => {
      const line = root.querySelector(`[data-row="guards${i}"]`);
      line.hidden = i >= now.floors;
      line.querySelector("legend").textContent = now.floors === 1 ? "Guards" : `Guards on floor ${now.floors - i}${i ? "" : ", where they start"}`;
      box(`guards${i}`, kept[i]).checked = true;
    });
    root.querySelector("summary span").textContent = describe(now);
    root.querySelector("button").hidden = JSON.stringify(now) === JSON.stringify(USUAL);
  }
  root.addEventListener("change", ({ target }) => {
    const { name, value } = target, i = /^guards(\d)$/.exec(name)?.[1];
    if (i) kept[i] = Number(value); else now[name] = CHOICES[name].find((v) => String(v) === value);
    now = cleanOptions({ ...now, guards: kept });
    show();
    changed(now);
  });
  root.querySelector("button").addEventListener("click", () => {
    now = cleanOptions(USUAL);
    kept.splice(0, kept.length, ...USUAL.guards);
    show();
    changed(now);
    root.querySelector("summary").focus();
  });
  show();
  return () => now;
}
