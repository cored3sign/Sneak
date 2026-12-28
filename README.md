# Sneak

[![A blueprint with the guards' rounds, next to what the headset sees there: a corridor with a guard](docs/img/social.png)](https://cored3sign.github.io/Sneak/)

**[Project page](https://cored3sign.github.io/Sneak/)** · **[Get started](https://cored3sign.github.io/Sneak/start.html)** · **[Download the headset app](https://github.com/cored3sign/Sneak/releases/latest/download/Sneak.apk)**

One player in a Meta Quest is locked in an office full of armed guards. Everyone else in the room has the blueprints on their phones. Talk them out.

**Status:** prototype, for Quest 2 and 3. Phones, tablets and computers all work for the blueprints; they only need a browser.

You run your own copy. There are three parts to set up, once:

1. [The headset app](#1-the-headset-app)
2. A server: [on the internet](#2a-a-server-on-the-internet), to play anywhere, or [on your computer](#2b-a-server-on-your-computer), to play at home. You can have both.
3. [A game](#3-play)

## 1. The headset app

Your Quest needs [developer mode](https://developers.meta.com/horizon/documentation/native/android/mobile-device-setup/), and your computer needs `adb`, which comes with the [Android platform tools](https://developer.android.com/tools/releases/platform-tools).

Download [Sneak.apk](https://github.com/cored3sign/Sneak/releases/latest/download/Sneak.apk), or [build it yourself](#build-the-headset-app). Connect the headset with USB, allow the connection in the headset, and install it:

```sh
adb install -r Sneak.apk
```

It appears in the headset under **Library → Unknown Sources**. Your own build and the download have different signatures, so going from one to the other takes `adb uninstall app.sneak.quest` first.

## 2a. A server on the internet

With this, nobody needs a computer or the same Wi-Fi while playing. A phone's hotspot is enough. It runs on your own [Cloudflare](https://dash.cloudflare.com/sign-up) account, and the free plan will do.

You need [Node](https://nodejs.org) 22.19 or later, and this code: clone the repository, or download **Source code (zip)** from the [latest release](https://github.com/cored3sign/Sneak/releases/latest) and unpack it. In its folder:

```sh
npm install
npx wrangler login       # opens a browser to sign in to Cloudflare
npm run deploy           # prints your server's address
```

The first deploy makes 90 buildings, which takes several minutes, and uploads about 330 MB. If it's your first Cloudflare project, it also asks you to choose a `workers.dev` name. That becomes part of your server's address, and everyone you play with sees it.

The address looks like `sneak.example.workers.dev`. Tell the headset once: open Sneak, choose **Set the server's address**, type it and choose **Save**.

Anyone who knows the address can create games on your server. The free plan has a daily allowance; if it runs out, games stop until midnight UTC, and nothing is charged.

To update the server, get the newest code and run `npm install` and `npm run deploy` again. The address stays the same. To remove it, run `npx wrangler delete`.

If you use Cloudflare for other projects too, a sign-in for this folder alone keeps them apart. Cloudflare still calls it experimental:

```sh
npx wrangler auth create sneak         # opens a browser to sign in
npx wrangler auth activate sneak .     # uses that sign-in in this folder only
```

## 2b. A server on your computer

The headset, the phones and the computer have to be on the same Wi-Fi. You need [Node](https://nodejs.org) 22.19 or later. In this folder:

```sh
npm install --omit=dev
npm start                # prints the address, such as http://192.168.1.20:8797/
```

The headset finds it by itself. If the router prevents that, connect USB and run `adb reverse tcp:8797 tcp:8797`.

## 3. Play

1. On a phone, tablet or computer, open the server's address and choose **Create a game**. Friends scan the QR code.
2. In the headset, open Sneak and choose the game. If both screens show the same number, tap **Let them in** on the phone.
3. On the phone, change the **Game options** if you like, and tap **Start the game**.

Hold phones sideways: upright, the page only asks you to turn it. Where the browser allows it, mostly on Android, the page then fills the screen and stays that way.

If the headset doesn't list the game, choose **Type a code instead**. That can happen on a hotspot, where a phone and the headset don't always share an internet address. On an iPhone, leave Wi-Fi on while you share the hotspot, because the headset connects over it. Starting a game downloads up to 5 MB to the headset.

### Game options

| Option | Choices |
|---|---|
| Floors | 1, 2 or **3** |
| Guards on each floor | 0 to 4. Usually **1**, **2** and **3**, from the top floor down |
| How quickly guards notice | Calm, **Normal** or Sharp |
| Chances on each floor | 1, **3**, 5 or no limit |
| Time limit | **None**, or 10, 20, 30 or 45 minutes |
| Guards' rounds on the blueprint | **Shown**, or hidden |
| Red light where guards look | **On** or off |
| Where guards are now | **Not shown**, or live on the phones (easier) |
| Guards wander about | **No**, or yes: no fixed rounds, so no rounds on the blueprint either (harder) |

The usual game is in bold. Your browser remembers what you chose, and you can change it before every game. For a first try, take one floor with one calm guard.

### The rules

You start locked in a room on the top floor. Every floor's exit leads to a stairwell down; the next one is on the opposite side, because the stairs are blocked further down. Leave floor 1 and you've won.

Guards see what's on the red shape on the floor, as long as your head shows. Hide behind doors, boxes and cubicle walls. Crouch a little, about 20 cm, and a cubicle wall hides you. Your own steps are silent, but guards hear doors, light switches, and what you drop or throw. Being shot takes you back to where that floor starts, and costs a chance. Each new floor gives new chances.

Guards have lives of their own:

- Some sit or stand watch at the end of a corridor, and some of those nod off. They wake with a start.
- They take breaks to smoke, to mumble with each other, or to go to the restroom. While you hear whistling in there, they're busy.
- One on each floor has a copy of a keycard on the back pocket, or on the lap when asleep. You can take it.
- They go and look when they hear something fall, when a light goes on or off, and when a box isn't where they left it.

Phones can **hack**: ring an office telephone or set off a door alarm, once every 25 seconds. A guard goes there and puts it right.

Somebody is tied up on every floor. Pull off both ropes and they find their own way out. That's extra points, and so are the things hidden under papers and cartons: a map, a door code, a collector's item, and something that helps, such as a master key that opens one lock without its puzzle.

At the end there's a score, on the phones and in the headset, for floors, time, captives and finds, less a bit for every time you were seen or shot.

The server makes up the rooms, doors, patrols and puzzles of every building, and checks that it can be won unseen before anyone plays it. On your computer every game gets a new building. The internet server picks one made beforehand, 30 of each size, and deals new codes, wires and breakers each time.

### Controls

| Control | What it does |
|---|---|
| Right stick forward, then let go | Jump up to 4 metres, but not through walls |
| Left stick | Walk, once you've turned **Comfort mode** off |
| Right stick sideways | Turn |
| Really crouch | Go down about 20 cm to be hidden behind cubicle walls and harder to notice. Walking is slower then |
| Take a door handle (grip) and pull or push | Open or shut a door. Slowly by hand it makes no sound |
| Lift your index finger off the trigger | Point: flip breakers and press keys with your fingertip |
| Trigger | Pinch with thumb and index finger: tear out wires, pick up keycards |
| Grip | Close the other three fingers: take hold of the main switch and pull it down |
| Point from up to 2 metres and pull the trigger | Use something without touching it, such as a light switch |
| Grip or trigger on a thing | Pick up small things and boxes, and let go to put them down or throw them. They fall, roll, stack and bump into things, and a quick empty hand sweeps them aside. Furniture stays where it is |
| Grip in empty air | Open your bag: point at what you want and pull the trigger. **Settings** has **Comfort mode**: while it's on, as it is at first, the left stick doesn't walk, because gliding makes many people queasy |
| Grip on a computer's mouse | Move the arrow. The trigger clicks, and a double click opens a file |

Unlocked doors stay shut until you open them, and you can shut them behind you. Guards open doors on their way and shut them again.

On the phones, **Notes** is a sheet to type or write on with your finger. It stays on your phone, and a new building starts with an empty one.

Keycards hang on your left sleeve. Hold one to a reader, or bring your sleeve to it. The controllers sense the thumb and the index finger one by one, but the other three only together.

## Build the headset app

You need [Godot 4.3](https://godotengine.org/download/archive/4.3-stable/) with its Android export templates, JDK 17 and the Android SDK, set up as in [Godot's guide](https://docs.godotengine.org/en/4.3/tutorials/export/exporting_for_android.html).

1. Run `tools/fetch-addons.sh`. It downloads the OpenXR plugin and the [Jolt](https://github.com/godot-jolt/godot-jolt) physics engine.
2. Open the `quest` folder in Godot, and choose **Project → Install Android Build Template**.
3. Build:

```sh
mkdir -p build
cd quest && godot --headless --xr-mode off --export-debug "Quest" ../build/Sneak.apk
```

To save people typing your server's address, put it in `quest/server.txt` before building. Git ignores that file, but the address can be read from the app, so leave it out of an app you publish, and build that one from a fresh copy of the repository.

## Work on it

```sh
npm install
npm test                                   # server, buildings, papers, phone pages
npm run test:relay                         # the internet server, on this computer; no account needed
GODOT=/path/to/godot tools/test-quest.sh   # the headset app, without a headset
node tools/make-sounds.mjs                 # makes the sounds that aren't recordings; make-textures.mjs makes the grain of the floors
node tools/cut-sounds.mjs <folder>         # cuts the recorded ones out of the originals; needs ffmpeg
SNEAK_SEED=7 npm start                     # the same building every time
```

## License

[MIT](LICENSE). The models of the hands, the guards and the captives are other people's work, under [their own licenses](quest/models/LICENSES.md). The recorded sounds are [CC0](quest/sounds/LICENSES.md).
