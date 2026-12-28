// A game on a phone: letting the headset in, starting, and the papers.
import { blueprint, isTall, moveLive, lockList, locks, fuseDiagram, symbolChart, alarmManual } from "./drawings.js";
import { makeZoomable } from "./zoom.js";
import { keepAlive, retryDelay } from "./alive.js";
import { savedName, saveName, savedGame, saveGame, savedOptions, saveOptions, savedNotes, saveNotes } from "./memory.js";
import { makeSetup } from "./setup.js";
import { makeNotes } from "./notes.js";
import { keepLandscape } from "./turn.js";

const $ = (id) => document.getElementById(id);
const id = location.pathname.split("/").pop();
const mine = savedGame()?.id === id ? savedGame() : null;
const host = mine?.hostKey ? mine : null; // this browser created the game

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
    case "where": showWhere(m); break;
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
  if (quest) showButtons(); else setMaking(false);
  $("people").textContent = `Here: ${phones.join(", ")}`;
  if (left && game?.state === "playing") news("The headset lost its connection. It keeps trying.", true, 6000);
}

if (host) {
  for (const x of ["host-keys", "code-line", "start", "again", "options"]) $(x).hidden = false;
  $("end-wait").hidden = true;
  $("lobby").classList.add("hosting");
  $("qr").innerHTML = host.qr; // made by our own server
  $("code").textContent = `${host.code.slice(0, 3)} ${host.code.slice(3)}`;
}
const options = host ? makeSetup($("options"), savedOptions(), saveOptions) : null;
// The building is usually ready, but it may have to be made first.
const labels = { start: $("start").textContent, again: $("again").textContent };
let making = null;
function setMaking(on) {
  clearTimeout(making);
  making = on ? setTimeout(() => setMaking(false), 20_000) : null;
  showButtons();
}
function showButtons() {
  for (const b in labels) { $(b).disabled = !!making || !headset; $(b).textContent = making ? "Making the building…" : labels[b]; }
}
for (const b in labels) $(b).addEventListener("click", () => { tell({ t: "start", options: options() }); setMaking(true); });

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
const NEWS = {
  power: ["The keypad has power"], door: ["They’re out of the room. Quietly now!"], alarm: ["The exit alarm is off"],
  seen: ["A guard has seen them!", true], siren: ["Wrong wire! Every guard is on the way", true], time: ["Time is up", true], shot: ["They were shot, and dragged back to where this floor starts", true],
};
let all = null; // the papers of every floor, for this mission; they only come once
let papers = null; // of the floor they're on
const undo = (n) => (s) => (s.startsWith(`${n}:`) ? [s.slice(2)] : []); // "3:power" is "power" on floor 3
// They're on the first floor they haven't left yet.
const floorOf = (done) => all.floors.find((p) => !done.includes(`${p.plan.number}:exit`)) ?? all.floors.at(-1);
const leaving = () => (papers.plan.number > 1 ? "the stairs" : "the exit");

// What to work on. Which lock comes first is for the people to find out.
function goal(done) {
  const has = (s) => papers.plan.steps.includes(s);
  if (has("power") && !done.includes("power")) return "Get power to the keypad";
  if (has("door") && !done.includes("door")) return "Work out the door code";
  const shut = locks(papers.plan).filter((l) => l.id.startsWith("gate") && !done.includes(l.step)).length;
  if (done.includes("alarm") && done.includes("card-exit")) return `Get them to ${leaving()}`;
  if (shut) return `Open the locked rooms, ${shut} to go`;
  return done.includes("alarm") ? "Find the exit card" : "Turn off the exit alarm";
}
function newsOf(last) {
  const what = last.replace(/^\d:/, "");
  if (what === "exit") return [`They’re on floor ${papers.plan.number}. New floor, new papers!`];
  if (NEWS[what]) return NEWS[what];
  if (what === "captive") return ["The captive is free, and on the way out!"];
  if (/^(note|map|trophy|key|slippers)$/.test(what)) return ["They found something"];
  if (what.startsWith("hack:") || what.startsWith("fixed:")) {
    const it = hackable().find((h) => `${papers.plan.number}:${h.id}` === last.slice(last.indexOf(":") + 1));
    return [it ? `${it.title}: ${what.startsWith("hack:") ? it.now : "quiet again"}` : ""];
  }
  if (what.startsWith("card-")) return [`They have the ${what.slice(5)} card`];
  const d = papers.plan.doors.find((q) => q.id === what);
  return [d ? `Room ${d.room} is open` : ""];
}
let shownRun = 0, shownFloor = 0, startedAt = 0;

function showGame(g) {
  const before = game;
  game = g;
  if (g.papers) all = g.papers;
  if (all) papers = floorOf(g.done);
  const done = papers ? g.done.flatMap(undo(papers.plan.number)) : [];
  const over = g.state === "won" || g.state === "lost";
  $("lobby").hidden = g.state !== "waiting";
  $("game").hidden = g.state === "waiting";
  $("end").hidden = !over;
  if (g.state !== "waiting") setMaking(false);
  // The options go where the next start button is.
  if (host) (over ? $("again") : $("start")).before($("options"));
  startedAt = g.state === "playing" ? performance.now() - g.seconds * 1000 : 0;
  showClock(g.seconds);
  if (over) {
    $("end-title").textContent = g.state === "won" ? "They’re out!" : "They got caught";
    $("end-text").textContent = g.state === "won"
      ? `It took ${time(g.seconds)}${g.hits ? ` and ${g.hits === 1 ? "one bullet" : `${g.hits} bullets`}` : ", without a single shot"}.`
      : `${g.last === "time" ? "Time ran out" : "They ran out of chances"}${papers ? ` on floor ${papers.plan.number}, with ${done.length} of its ${papers.plan.steps.length} steps done` : ""}.`;
  }
  if (over && g.score) $("score").innerHTML = `${g.score.lines.map(([what, n, points]) => `<tr><td>${what}</td><td>${n}</td><td>${points}</td></tr>`).join("")}<tr><td>${g.score.rank}</td><td></td><td>${g.score.total}</td></tr>`;
  hackAt = performance.now() + (g.hackIn ?? 0) * 1000;
  if (g.state === "waiting" || !papers) return;
  $("floor").textContent = `Floor ${papers.plan.number}`;
  $("goal").textContent = goal(done);
  $("steps").replaceChildren(...papers.plan.steps.map((s) => Object.assign(document.createElement("li"), { className: done.includes(s) ? "done" : "" })));
  $("steps").setAttribute("aria-label", `${done.length} of ${papers.plan.steps.length} steps done on this floor`);
  $("list").innerHTML = lockList(papers.plan, done);
  const { chances } = g.rules, left = chances - g.shot;
  $("chances").hidden = !chances;
  $("chances").replaceChildren(...Array.from({ length: chances }, (_, i) => Object.assign(document.createElement("i"), { className: i < left ? "" : "gone" })));
  $("chances").setAttribute("aria-label", `${left} ${left === 1 ? "chance" : "chances"} left`);
  const first = g.run !== shownRun;
  if (first || papers.plan.number !== shownFloor) {
    shownRun = g.run;
    shownFloor = papers.plan.number;
    layOut();
  }
  showHacks();
  if (first) { openNotes(savedNotes(building())); return; }
  if (before && g.last && g.state === "playing") {
    const [text, bad] = newsOf(g.last);
    if (text) news(text, bad);
    if (bad) navigator.vibrate?.(200);
  }
}

// ---------------------------------------------------------------- hacking
let hackAt = 0; // when the next hack can be done
const doneHere = () => game.done.flatMap(undo(papers.plan.number));
// Telephones, but not in rooms that are still locked, and doors with a lock.
function hackable() {
  const { phones = [], doors, rooms } = papers.plan, done = doneHere(), named = (id) => rooms.find((q) => q.id === id).name;
  const gates = doors.filter((d) => d.id.startsWith("gate"));
  return [
    ...phones.filter((p) => !gates.some((d) => d.room === p.room && !done.includes(d.id))).map((p) => ({ id: p.id, title: `Telephone in ${p.room}`, name: named(p.room), act: "Ring", now: "ringing" })),
    ...gates.map((d) => ({ id: d.id, title: `Door of ${d.room}`, name: named(d.room), act: "Set off", now: "alarm on" })),
  ].sort((a, b) => a.title.localeCompare(b.title));
}
function showHacks() {
  if (!papers || game?.state !== "playing") return;
  const wait = Math.ceil((hackAt - performance.now()) / 1000), on = (id) => game.hacks?.includes(`${papers.plan.number}:${id}`), list = hackable();
  const text = game.hacks ? (wait > 0 ? `The line is free again in ${wait} s` : "The line is free") : "The server is older than this page, and can’t do this.";
  if ($("hack-wait").textContent !== text) $("hack-wait").textContent = text;
  const key = JSON.stringify([game.run, list, wait > 0, game.hacks]);
  if ($("hacks").dataset.key !== key) {
    $("hacks").dataset.key = key;
    $("hacks").innerHTML = list.map((h) => `<li class="${on(h.id) ? "on" : ""}"><p>${h.title}<span>${h.name}</span></p><button type="button" data-hack="${h.id}"${on(h.id) || wait > 0 || !game.hacks ? " disabled" : ""}>${on(h.id) ? h.now[0].toUpperCase() + h.now.slice(1) : h.act}</button></li>`).join("");
    for (const el of $("plan").querySelectorAll("[data-id]")) el.classList.toggle("ringing", !!on(el.dataset.id));
  }
}
$("hacks").addEventListener("click", ({ target }) => { if (target.dataset.hack) tell({ t: "hack", what: `${papers.plan.number}:${target.dataset.hack}` }); });
setInterval(showHacks, 500);

function showWhere({ floor, at }) {
  const live = $("plan").querySelector(".live");
  if (live && papers?.plan.number === floor && game.state === "playing") moveLive(live, at);
}

const time = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s) % 60).padStart(2, "0")}`;
setInterval(() => { if (startedAt) showClock((performance.now() - startedAt) / 1000); }, 500);
// Counts up, or down to nothing if there's a time limit.
function showClock(seconds) {
  const limit = (game?.rules.limit ?? 0) * 60, left = Math.max(limit - seconds, 0);
  $("clock").textContent = time(limit ? Math.ceil(left) : seconds);
  $("clock").classList.toggle("late", limit > 0 && left <= 60);
}

let newsTimer;
function news(text, bad = false, ms = 3500) {
  clearTimeout(newsTimer);
  $("news").textContent = text;
  $("news").classList.toggle("bad", bad);
  $("news").hidden = false;
  newsTimer = setTimeout(() => { $("news").hidden = true; }, ms);
}

function layOut() {
  $("news").hidden = true;
  $("panels").innerHTML = papers.panels.map((p) => `<div><h3>Panel ${p.tag}</h3>${fuseDiagram(p, papers.loads)}</div>`).join("");
  $("manual").innerHTML = alarmManual(papers.models);
  open("building");
  delete $("hacks").dataset.key;
  $("rounds").textContent = game.rules.roam ? "These guards wander about, so there are no rounds to show." : !game.rules.patrols ? "The guards’ rounds aren’t on this plan, so ask what they see."
    : papers.plan.guards.length ? game.rules.live ? "Red dashes are the guards’ rounds, and white letters show where they are now." : "Red dashes are the guards’ rounds, and a letter without dashes stays there. It isn’t where they are now, so ask." : "Nobody is on patrol on this floor.";
  $("alarm-room").textContent = papers.plan.gadgets.find((g) => g.type === "alarm").room;
  $("chart").innerHTML = symbolChart(papers.symbols, papers.chart);
  $("plan").innerHTML = blueprint(papers.plan, true, isTall(all.floors.map((p) => p.plan)));
  reset = makeZoomable($("plan"), $("plan").firstElementChild, (closer) => { $("whole").hidden = !closer; });
  $("whole").hidden = true;
}
let reset = () => {};
$("whole").addEventListener("click", () => reset());

const building = () => `${id}:${shownRun}`;
const openNotes = makeNotes({ text: $("note-text"), pad: $("pad"), undo: $("note-undo"), clear: $("note-clear"), hint: $("pad-hint") }, (notes) => saveNotes(building(), notes));

const tabs = [...document.querySelectorAll("[role=tab]")];
function open(sheet) {
  for (const t of tabs) {
    const on = t.dataset.sheet === sheet;
    t.setAttribute("aria-selected", String(on));
    t.tabIndex = on ? 0 : -1;
    $(t.dataset.sheet).hidden = !on;
  }
  $("key").hidden = sheet !== "building";
}
tabs.forEach((t, i) => {
  t.addEventListener("click", () => open(t.dataset.sheet));
  t.addEventListener("keydown", (e) => {
    const by = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key];
    if (by) { e.preventDefault(); const next = tabs[(i + by + tabs.length) % tabs.length]; open(next.dataset.sheet); next.focus(); }
  });
});

// ---------------------------------------------------------------- coming in
keepLandscape($("turn-it"));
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
