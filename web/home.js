// The first page: the building itself, and a way to create a game.
import { blueprint } from "./drawings.js";
import { savedName, saveName, savedGame, saveGame } from "./memory.js";

const $ = (id) => document.getElementById(id);
$("name").value = savedName();
if (savedGame()) {
  $("back").hidden = false;
  $("back").firstElementChild.href = `/g/${savedGame().id}`;
}
fetch("/level.json").then((r) => r.json()).then((level) => { $("plan").innerHTML = blueprint(level); }).catch(() => {});

$("create").addEventListener("submit", async (e) => {
  e.preventDefault();
  const button = e.target.querySelector("button");
  button.disabled = true;
  $("error").hidden = true;
  try {
    const res = await fetch("/api/games", { method: "POST" });
    const made = await res.json();
    if (!res.ok) throw new Error(made.error);
    saveName($("name").value.trim());
    saveGame(made);
    location.href = `/g/${made.id}`;
  } catch (err) {
    $("error").textContent = err instanceof TypeError ? "Couldn’t reach the computer running the game. Is this phone on the same Wi-Fi?" : `Couldn’t create a game. ${err.message}`;
    $("error").hidden = false;
    button.disabled = false;
  }
});
