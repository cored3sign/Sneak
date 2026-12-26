// The first page: the building itself, and a way to create a game.
import { blueprint } from "./drawings.js";
import { savedName, saveName, savedGame, saveGame } from "./memory.js";

const $ = (id) => document.getElementById(id);
$("name").value = savedName();
if (savedGame()) {
  $("back").hidden = false;
  $("back").firstElementChild.href = `/g/${savedGame().id}`;
}
fetch("/sample.json").then((r) => r.json()).then((plan) => { $("plan").innerHTML = blueprint(plan, false); }).catch(() => {});

$("create").addEventListener("submit", async (e) => {
  e.preventDefault();
  const button = e.target.querySelector("button");
  button.disabled = true;
  $("error").hidden = true;
  try {
    const res = await fetch("/api/games", { method: "POST" });
    const made = await res.json().catch(() => ({ error: "The server is full for today. It opens again at midnight UTC." })); // Cloudflare answers in its place
    if (!res.ok) throw new Error(made.error);
    saveName($("name").value.trim());
    saveGame(made);
    location.href = `/g/${made.id}`;
  } catch (err) {
    $("error").textContent = err instanceof TypeError ? `Couldn’t reach the server. ${location.protocol === "https:" ? "Is this phone online?" : "Is this phone on the same Wi-Fi as the computer running it?"}` : `Couldn’t create a game. ${err.message}`;
    $("error").hidden = false;
    button.disabled = false;
  }
});
