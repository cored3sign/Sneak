# Sneak: Agent Instructions

## What it is
A co-op escape game for Meta Quest 2 and 3 and phones, all in one room. The headset player sneaks out of an office; the phones hold the blueprint and schematics. Stage: **prototype**, a new building every game. Design and open choices: `design/2026-12-24-design.md`.

## Stack
Godot 4.3 (Compatibility renderer, OpenXR + Vendors plugin 3.1.2), Node 22.19+ with `ws` and `qrcode`, plain JS pages. On the internet: a Cloudflare Worker with hibernating WebSockets, free plan, `wrangler.jsonc` at the root.

## Layout
- `makeBuilding(seed, count)` in `server/building/floor.js` stacks one to three floors. Every floor has four patrols (`GUARDS`), proven together; a game uses the first few, as the host chose, which can only be easier. Each is made and proven by itself; only the width and the place of the stairs carry over. `stairs.js` is one stairwell, used twice.
- The headset builds all floors while loading and shows one. `_go_down()` in `main.gd` swaps them on the stairs, behind a shut door. The floor in view is always at height 0; `stairs.gd` and `walker.gd` know the height on the stairs.
- `server/building/` makes a floor from a seed: `plan.js` (corridors, rooms), `locks.js` (which door needs what), `guards.js`, `furnish.js`, all put together by `floor.js`. `verify.js` then proves it without trusting any of them: solvable, long, with ways back, and passable unseen. About a third of the tries fail and are thrown away. `light.js`, `things.js` and `mesh.js` bake one lit mesh. `floors.js` keeps some of each size in stock, made in `worker.js`.
- `verify.js` copies the guards' walk and sight from `quest/scripts/guard.gd`, a bit sharper. Change both together; `unit.gd` replays the proven way past the real guards.
- `server/mission.js` deals the secrets of a floor, `game.js` keeps the score, `keys.js` has keys and limits, `server.js` connects everyone.
- `quest/scripts/`: `main.gd` (flow), `level.gd` (walls, sight, finding ways), `building.gd` (the mesh, light baked in), `guard.gd`, `puzzles.gd` (everything usable, and the doors), `grip.gd` (something to take hold of), `shapes.gd` (low-poly parts), `walker.gd` and `teleporter.gd` (movement), `veil.gd` (comfort and danger ring), `hand.gd` (25 joints, posed from the trigger, grip and touch sensors), `ray_button.gd`, `headset_lobby.gd`, `game_finder.gd`, `server_link.gd`, `sounds.gd`.
- `relay/`: the internet server. `src/app.js` (routes), `game-object.js` (one per game, saves everything because sleeping clears memory), `porch.js` (one per internet address, lists games to headsets there), `directory.js` (codes and limits). It shares `keys.js`, `game.js` and `mission.js` with the home server, and the same `server.test.js` runs against both.
- `relay/build.mjs` fills `relay/public/` with the pages and 30 finished buildings of each size, as `<floors>-<seed>`, because a building takes 8 seconds to make and Cloudflare allows 10 ms. They're remade only when `server/building/` changes. `/buildings/*` is never served; the headset gets one through `/building/<game>`.
- `game_finder.gd` looks on this Wi-Fi and on the internet at once. A typed code is tried at home first.
- `web/options.js` has the host's options, their usual values and `cleanOptions`; the page and both servers use it. `setup.js` is the form. They come with `start`, go to everyone as `rules` in `game`, and `main.gd` applies the ones about guards, chances and time.
- `servers.gd` keeps the internet server's address, typed in the headset (`user://server.cfg`) or built in (`quest/server.txt`).
- `web/`: `home`, `play`, `drawings.js` (papers as SVG, pure), `zoom.js`.
- `quest/tests/`: `unit.gd`; `play.gd` with `play.mjs` plays a whole game in any building (`SEED=n tools/test-quest.sh`); `shots.gd` takes pictures (opens a window). Never use headless Chrome.

## Rules of the game's design
- Phones get papers only. Never send them where the player or guards are, or the headset's side of the mission.
- Low-poly shapes, realistic light and colors; only the hands are smooth. Red is danger, blue is what you're pointing at.
- The headset decides what has been done. The server takes steps in any order that's physically possible, or a guessed code would leave a game that can't be won.
- Every solution must be findable from the papers plus what the headset sees. `mission.test.js` checks it.

## Protocol 4 (JSON over `/ws`)
- Headset: `?role=nearby&v=4` gets `nearby {games}`, sends `knock {id}`, gets `knocking {number}`, then `refused {why}` or `admitted {id, resume}`. Then `?role=quest&v=4&game=<id or code>&resume=<key>` gets `joined`, `game`, `people`. Sends `news {what, run}` (a step with its floor, as in `3:power`, or `shot seen siren time`) and `leave`.
- The headset fetches the mesh from `/building/<game>` with its resume key in `x-key`. It's in Godot's Variant binary format (`pack` in `mesh.js`).
- Phone: `?role=phone&game=<id>&name=`. The host sends `host {key}`, `admit {id, ok}`, `start {options}`.
- Close code 4000: refused, reason `why: text`, don't retry. 4001: replaced.
- After a dropped connection the headset resends steps the server missed (`_catch_up`).
- Discovery: UDP 8798, `SNEAK_DISCOVER` → `SNEAK_HERE <port>`. HTTP 8797.
- `PROTOCOL` is in `server/keys.js` and `server_link.gd`.

## Commands
See README. Signing: set `GODOT_ANDROID_KEYSTORE_DEBUG_PATH=~/.android/debug.keystore`, `..._USER=androiddebugkey`, `..._PASSWORD=android`, because Godot's own setting points at another project's key. A debug build reads `SNEAK_HOME` and `SNEAK_RELAY` for the servers' addresses, and then never looks for real ones. Deploy the internet server with `npm run deploy`; `quest/server.txt` may hold its address for your own builds and is ignored by git. This repository is for everyone: never put a real server address, account name or ID, email or local path in files, commit messages or logs. Use `sneak.example.workers.dev`.

## Performance
About 165 draw calls and 86,000 triangles in the worst view. Keep materials unshaded, no shadows, target 90 fps on Quest 2. Not yet measured on a headset.
