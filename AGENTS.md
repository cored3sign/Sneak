# Sneak: Agent Instructions

## What it is
A co-op escape game for Meta Quest 2 and 3 and phones, all in one room. The headset player sneaks out of an office; the phones hold the blueprint and schematics. Stage: **prototype**, one level. Design and open choices: `design/2026-12-24-design.md`. Modelled on WhiteSpace (`../WhiteSpace`): same stack, joining flow and test approach.

## Stack
Godot 4.3 (Compatibility renderer, OpenXR + Vendors plugin 3.1.2), Node 22.19+ with `ws` and `qrcode`, plain JS pages, no build step. No internet relay yet.

## Layout
- `tools/make-level.mjs` writes `quest/level.json`, the only description of the building. The headset (`level.gd`, `building.gd`) and the phones (`web/drawings.js`) both read it. Never edit the JSON by hand.
- `server/mission.js` deals the secrets, `game.js` keeps the score, `keys.js` has keys and limits, `server.js` connects everyone.
- `quest/scripts/`: `main.gd` (flow), `level.gd` (walls, sight, finding ways), `building.gd` (the mesh, light baked in), `guard.gd`, `puzzles.gd` (everything usable, and the doors), `walker.gd` and `teleporter.gd` (movement), `veil.gd` (comfort and danger ring), `hand.gd`, `ray_button.gd`, `headset_lobby.gd`, `game_finder.gd`, `server_link.gd`, `sounds.gd`.
- `web/`: `home`, `play`, `drawings.js` (papers as SVG, pure), `zoom.js`.
- `quest/tests/`: `unit.gd`; `play.gd` with `play.mjs` plays a whole game; `shots.gd` takes pictures (opens a window). Never use headless Chrome.

## Rules of the game's design
- Phones get papers only. Never send them where the player or guards are, or the headset's side of the mission.
- White is the building, black is usable, red is danger, blue is what you're touching.
- Every solution must be findable from the papers plus what the headset sees. `mission.test.js` checks it.

## Protocol 1 (JSON over `/ws`)
- Headset: `?role=nearby&v=1` gets `nearby {games}`, sends `knock {id}`, gets `knocking {number}`, then `refused {why}` or `admitted {id, resume}`. Then `?role=quest&v=1&game=<id or code>&resume=<key>` gets `joined`, `game`, `people`. Sends `news {what, run}` (`power door card alarm exit shot seen siren`) and `leave`.
- Phone: `?role=phone&game=<id>&name=`. The host sends `host {key}`, `admit {id, ok}`, `start`.
- Close code 4000: refused, reason `why: text`, don't retry. 4001: replaced.
- After a dropped connection the headset resends steps the server missed (`_catch_up`).
- Discovery: UDP 8798, `SNEAK_DISCOVER` → `SNEAK_HERE <port>`. HTTP 8797.
- `PROTOCOL` is in `server/keys.js` and `server_link.gd`.

## Commands
See README. Signing: set `GODOT_ANDROID_KEYSTORE_DEBUG_PATH=~/.android/debug.keystore`, `..._USER=androiddebugkey`, `..._PASSWORD=android`, because Godot's own setting points at another project's key. A debug build reads `SNEAK_HOME` for the server's address.

## Performance
About 40 draw calls in view. Keep materials unshaded, no shadows, target 90 fps on Quest 2. Not yet measured on a headset.
