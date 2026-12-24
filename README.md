# Sneak

One player in a Meta Quest is locked in an office full of armed guards. Everyone else in the room has the blueprints on their phones. Talk them out.

**Status:** prototype, one level. Built for Quest 2 and 3 on home Wi-Fi.

## Play

You need [Node](https://nodejs.org) 22.19 or later on a computer on the same Wi-Fi as the headset and the phones.

```sh
npm install --omit=dev
npm start        # prints the address, such as http://192.168.1.20:8797/
adb install -r build/Sneak.apk      # once, with the headset on USB
```

1. On a phone, open the address and choose **Create a game**. Friends scan the QR code.
2. In the headset, open Sneak from **Library → Unknown Sources** and choose the game. If both screens show the same number, tap **Let them in** on the phone.
3. On the phone, tap **Start the game**.

If the router keeps the headset from finding the computer, connect USB and run `adb reverse tcp:8797 tcp:8797`.

| Control | What it does |
|---|---|
| Left stick | Walk. Push gently to walk quietly |
| Right stick forward, then let go | Jump up to 4 metres, but not through walls |
| Right stick sideways | Turn |
| A or X | Crouch and stand up. Really crouching works too |
| Fingertip, or point and trigger | Use something |

Guards see what's on the red shape on the floor. Crouch behind the cubicle walls. Three shots and it's over. Every game has new codes, wires and keycard room.

## Work on it

```sh
npm test                                   # server, papers, phone page
GODOT=/path/to/godot tools/test-quest.sh   # the headset app, without a headset
npm run level                              # after changing tools/make-level.mjs
```

To build the app you need Godot 4.3 with its Android templates, JDK 17 and the Android SDK, as for WhiteSpace. Run `tools/fetch-openxr-vendors.sh`, install the Android build template from Godot's Project menu, then:

```sh
cd quest && godot --headless --xr-mode off --export-debug "Quest" ../build/Sneak.apk
```
