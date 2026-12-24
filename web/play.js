// A game on a phone: letting the headset in, starting, and the papers.
import { blueprint, fuseDiagram, symbolChart, alarmManual } from "./drawings.js";
import { makeZoomable } from "./zoom.js";
import { keepAlive, retryDelay } from "./alive.js";
import { savedName, saveName, savedGame, saveGame } from "./memory.js";

const $ = (id) => document.getElementById(id);
const id = location.pathname.split("/").pop();
const mine = savedGame()?.id === id ? savedGame() : null;
const host = mine?.hostKey ? mine : null; // this browser created the game
const levelReady = fetch("/level.json").then((r) => r.json());

// ---------------------------------------------------------------- network
let socket, retry, misses = 0;

function connect(name) {
  const ws = socket = new WebSocket(`${location.origin.replace("http", "ws")}/ws?role=phone&game=${id}&name=${encodeURIComponent(name)}`);
  ws.onopen = () => { misses = 0; clearKnocks(); if (host) tell({ t: "host", key: host.hostKey }); };
  ws.onmessage = (e) => handle(JSON.parse(e.data));
  const closed = (e) => {
    if (e?.code === 4000) return; // the server said why
    misses += 1;
    news("Connection lost. Reconnecting…", true, 60_000);
    retry = setTimeout(() => connect(name), retryDelay(misses));
  };
  ws.onclose = closed;
  keepAlive(ws, () => { ws.onclose = ws.onmessage = null; ws.close(); closed(); });
}
// A phone that was locked comes back at once, not after a wait.
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible" && socket?.readyState === WebSocket.CLOSED && $("ended").hidden && $("name-form").hidden) { clearTimeout(retry); connect(savedName()); }
});

const tell = (m) => { if (socket?.readyState === WebSocket.OPEN) socket.send(JSON.stringify(m)); };

function handle(m) {
  switch (m.t) {
    case "game": showGame(m.game); break;
    case "people": showPeople(m); break;
    case "knock": knocks.set(m.id, m.number); showKnock(); break;
    case "knock-over": knocks.delete(m.id); showKnock(); break;
    case "error": $("ended-text").textContent = m.msg; $("ended").hidden = false; break;
  }
}

// ---------------------------------------------------------------- before the game
let headset = false, game = null;

function showPeople({ quest, phones }) {
  const left = headset && !quest;
  headset = quest;
  $("lobby-title").textContent = quest ? "The headset is in" : "Waiting for the headset";
  $("lobby-text").textContent = !quest ? (host ? "Open Sneak on the headset and choose your game." : "The papers open when the game starts.")
    : host ? "Start when everyone is ready." : "The host starts the game.";
  $("start").disabled = $("again").disabled = !quest;
  $("people").textContent = `Here: ${phones.join(", ")}`;
  if (left && game?.state === "playing") news("The headset lost its connection. It keeps trying.", true, 6000);
}

if (host) {
  for (const x of ["host-keys", "code-line", "start", "again"]) $(x).hidden = false;
  $("end-wait").hidden = true;
  $("qr").innerHTML = host.qr; // made by our own server
  $("code").textContent = `${host.code.slice(0, 3)} ${host.code.slice(3)}`;
}
for (const b of ["start", "again"]) $(b).addEventListener("click", () => tell({ t: "start" }));

const knocks = new Map(); // id -> number
function clearKnocks() { knocks.clear(); showKnock(); }
function showKnock() {
  const [first] = knocks;
  $("knock").hidden = !first;
  if (first) $("knock-number").textContent = first[1];
}
for (const [button, ok] of [["admit", true], ["refuse", false]]) $(button).addEventListener("click", () => {
  const [first] = knocks.keys();
  tell({ t: "admit", id: first, ok });
  knocks.delete(first);
  showKnock();
});

// ---------------------------------------------------------------- the game
const STEPS = { power: "Power", door: "Door", card: "Keycard", alarm: "Alarm", exit: "Exit" };
const GOALS = { power: "Get power to the keypad", door: "Work out the door code", card: "Guide them to the keycard", alarm: "Turn off the exit alarm in 109", exit: "Get them to the exit in 107" };
const NEWS = {
  power: ["The keypad has power"], door: ["They’re out of the room. Quietly now!"], card: ["They have the keycard"], alarm: ["The exit alarm is off"],
  seen: ["A guard has seen them!", true], siren: ["Wrong wire! Every guard is on the way", true], shot: ["They were shot, and dragged back to 101", true],
};
let shownRun = 0, startedAt = 0;

function showGame(g) {
  const before = game;
  game = g;
  const over = g.state === "won" || g.state === "lost";
  $("lobby").hidden = g.state !== "waiting";
  $("game").hidden = g.state === "waiting";
  $("end").hidden = !over;
  startedAt = g.state === "playing" ? performance.now() - g.seconds * 1000 : 0;
  $("clock").textContent = time(g.seconds);
  if (over) {
    $("end-title").textContent = g.state === "won" ? "They’re out!" : "They got caught";
    $("end-text").textContent = g.state === "won"
      ? `It took ${time(g.seconds)}${g.shot ? ` and ${g.shot === 1 ? "one bullet" : "two bullets"}` : ", without a single shot"}.`
      : `Shot three times, with ${g.done.length} of 5 steps done.`;
  }
  if (g.state === "waiting") return;
  $("goal").textContent = GOALS[Object.keys(STEPS).find((s) => !g.done.includes(s))] ?? "";
  $("steps").replaceChildren(...Object.entries(STEPS).map(([s, name]) => Object.assign(document.createElement("li"), { textContent: name, className: g.done.includes(s) ? "done" : "" })));
  const left = g.chances - g.shot;
  $("chances").replaceChildren(...Array.from({ length: g.chances }, (_, i) => Object.assign(document.createElement("i"), { className: i < left ? "" : "gone" })));
  $("chances").setAttribute("aria-label", `${left} chances left`);
  if (g.run !== shownRun) {
    shownRun = g.run;
    layOut(g.papers);
  } else if (before && g.last && g.state === "playing") {
    news(...NEWS[g.last]);
    if (NEWS[g.last][1]) navigator.vibrate?.(200);
  }
}

const time = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s) % 60).padStart(2, "0")}`;
setInterval(() => { if (startedAt) $("clock").textContent = time((performance.now() - startedAt) / 1000); }, 500);

let newsTimer;
function news(text, bad = false, ms = 3500) {
  clearTimeout(newsTimer);
  $("news").textContent = text;
  $("news").classList.toggle("bad", bad);
  $("news").hidden = false;
  newsTimer = setTimeout(() => { $("news").hidden = true; }, ms);
}

async function layOut(papers) {
  $("news").hidden = true;
  $("panels").innerHTML = papers.panels.map((p) => `<div><h3>Panel ${p.tag}</h3>${fuseDiagram(p, papers.loads)}</div>`).join("");
  $("manual").innerHTML = alarmManual(papers.models);
  open("building");
  const level = await levelReady;
  $("chart").innerHTML = symbolChart(level.symbols, papers.chart);
  $("plan").innerHTML = blueprint(level, papers);
  reset = makeZoomable($("plan"), $("plan").firstElementChild, (closer) => { $("whole").hidden = !closer; });
  $("whole").hidden = true;
}
let reset = () => {};
$("whole").addEventListener("click", () => reset());

const tabs = [...document.querySelectorAll("[role=tab]")];
function open(sheet) {
  for (const t of tabs) {
    const on = t.dataset.sheet === sheet;
    t.setAttribute("aria-selected", String(on));
    t.tabIndex = on ? 0 : -1;
    $(t.dataset.sheet).hidden = !on;
  }
}
tabs.forEach((t, i) => {
  t.addEventListener("click", () => open(t.dataset.sheet));
  t.addEventListener("keydown", (e) => {
    const by = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
    if (by) { const next = tabs[(i + by + tabs.length) % tabs.length]; open(next.dataset.sheet); next.focus(); }
  });
});

// ---------------------------------------------------------------- coming in
function enter(name) {
  saveName(name);
  if (!mine) saveGame({ id });
  $("name-form").hidden = true;
  $("lobby").hidden = false;
  connect(name);
}
$("name").value = savedName();
$("name-form").addEventListener("submit", (e) => { e.preventDefault(); $("name").blur(); enter($("name").value.trim() || "Guest"); });
if (mine && savedName()) enter(savedName()); else $("name-form").hidden = false;
