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
- `quest/scripts/`: `main.gd` (flow), `level.gd` (walls, sight, finding ways), `building.gd` (the mesh, light baked in), `guard.gd`, `arms.gd` (puts the gun in both hands, after the animation), `guns.gd`, `looks.gd` (who a guard is: build, clothes, gun), `hud.gd` (crouch sign and sound meter), `puzzles.gd` (everything usable, and the doors), `things.gd` and `thing.gd` (everything that can be moved, as one mesh), `lights.gd` (switches), `watch.gd` (which guard goes where, and their breaks), `sit.gd` (sitting and nodding off), `captive.gd`, `office.gd` (screens, muzak, the bad lamp, ringing), `computer.gd` with `desktop.gd` (what is on its screen), `pad.gd` (the bag and settings, opened with grip in the air), `models.gd` (small things), `settings.gd`, `grip.gd` (something to take hold of), `shapes.gd` (low-poly parts), `walker.gd` and `teleporter.gd` (movement), `veil.gd` (comfort and danger ring), `hand.gd` (25 joints, posed from the trigger, grip and touch sensors), `ray_button.gd`, `headset_lobby.gd`, `game_finder.gd`, `server_link.gd`, `sounds.gd`.
- Doors: `level.gd` knows how far each is open (`swing`, `is_open`, `is_locked`) and lets them hide what's behind; `puzzles.gd` shows and moves them. Doors without a lock get ids starting with `way` in the headset only. Doors in rooms' side walls and wide openings have no leaf. A moving door never pushes the player.
- Things that move: the server gives them at the end of the mesh, each around its own middle, with `v` (corners) and `i` (TRIANGLES) for their span. `level.gd` keeps them in the way of people and sight. Furniture the proven way depends on isn't movable.
- Zones are rooms and corridors with their own lamps. The alpha of a baked color is how much of it comes from the zone's lamps, so the shader can turn them off. `panes` are the lit panels that shine in hard floors.
- Guards with a `post` stand or sit still; `verify.js` and `guard.gd` share the times when they sleep. Errands (`guard.send`) come on top and aren't part of the proof.
- A guard sees only someone whose head is in view. Crouching is measured against the player's own height (`walker.gd`), there's no button for it.
- `quest/models/guard_thin.res` and `guard_heavy.res` come from `tools/make-guards.gd`; the usual build is `guard.glb` itself.
- `relay/`: the internet server. `src/app.js` (routes), `game-object.js` (one per game, saves everything because sleeping clears memory), `porch.js` (one per internet address, lists games to headsets there), `directory.js` (codes and limits). It shares `keys.js`, `game.js` and `mission.js` with the home server, and the same `server.test.js` runs against both.
- `relay/build.mjs` fills `relay/public/` with the pages and 30 finished buildings of each size, as `<floors>-<seed>`, because a building takes 8 seconds to make and Cloudflare allows 10 ms. They're remade only when `server/building/` changes. `/buildings/*` is never served; the headset gets one through `/building/<game>`.
- `game_finder.gd` looks on this Wi-Fi and on the internet at once. A typed code is tried at home first.
- `web/options.js` has the host's options, their usual values and `cleanOptions`; the page and both servers use it. `setup.js` is the form. They come with `start`, go to everyone as `rules` in `game`, and `main.gd` applies the ones about guards, chances and time. `score.js` counts the points, for both servers.
- `servers.gd` keeps the internet server's address, typed in the headset (`user://server.cfg`) or built in (`quest/server.txt`).
- `web/`: `home`, `play`, `drawings.js` (papers as SVG, pure), `zoom.js`, `notes.js` (the notepad, kept in the browser).
- `quest/tests/`: `unit.gd`; `play.gd` with `play.mjs` plays a whole game in any building (`SEED=n tools/test-quest.sh`); `more.gd` checks things, lights, breaks, captives and computers on one floor; `speed.gd` times the parts of a frame; `shots.gd` and `shots_more.gd` take pictures and `calls.gd` counts draw calls (they open a window). Tests without a window don't draw, so look at pictures after changing anything that shows. Never use headless Chrome.

## Rules of the game's design
- Phones get papers only. Never send them where the player is, or the headset's side of the mission. Where the guards are now is only for games with the `live` option.
- Low-poly shapes, realistic light and colors; only the hands are smooth. Red is danger, blue is what you're pointing at.
- The headset decides what has been done. The server takes steps in any order that's physically possible, or a guessed code would leave a game that can't be won.
- Every solution must be findable from the papers plus what the headset sees. `mission.test.js` checks it.

## Protocol 4 (JSON over `/ws`)
- Headset: `?role=nearby&v=4` gets `nearby {games}`, sends `knock {id}`, gets `knocking {number}`, then `refused {why}` or `admitted {id, resume}`. Then `?role=quest&v=4&game=<id or code>&resume=<key>` gets `joined`, `game`, `people`. Sends `news {what, run}` (a step with its floor, as in `3:power`; a find or captive, as in `3:note`; `fixed:3:phone2`; or `shot seen siren time`), `where {run, floor, at}` if the host chose live guards, and `leave`.
- The headset fetches the mesh from `/building/<game>` with its resume key in `x-key`. It's in Godot's Variant binary format (`pack` in `mesh.js`).
- Phone: `?role=phone&game=<id>&name=`. The host sends `host {key}`, `admit {id, ok}`, `start {options}`. Anyone sends `hack {what}`, as in `3:phone2` or `3:gate1`.
- Close code 4000: refused, reason `why: text`, don't retry. 4001: replaced.
- After a dropped connection the headset resends steps the server missed (`_catch_up`).
- Discovery: UDP 8798, `SNEAK_DISCOVER` → `SNEAK_HERE <port>`. HTTP 8797.
- `PROTOCOL` is in `server/keys.js` and `server_link.gd`.

## Commands
See README. Signing: set `GODOT_ANDROID_KEYSTORE_DEBUG_PATH=~/.android/debug.keystore`, `..._USER=androiddebugkey`, `..._PASSWORD=android`, because Godot's own setting points at another project's key. A debug build reads `SNEAK_HOME` and `SNEAK_RELAY` for the servers' addresses, and then never looks for real ones. Deploy the internet server with `npm run deploy`; `quest/server.txt` may hold its address for your own builds and is ignored by git. This repository is for everyone: never put a real server address, account name or ID, email or local path in files, commit messages or logs. Use `sneak.example.workers.dev`.

## Performance
About 200 draw calls and 95,000 triangles in the worst view (`calls.gd`; more for a moment while EyeSpy takes a picture). This renderer ignores `transparency` on a mesh: use `RayButton.unseen()` or alpha in the material. Keep materials unshaded, no shadows, target 90 fps on Quest 2. Not yet measured on a headset.
