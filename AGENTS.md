# For agents

Perch controls a Mac from its notch, a browser, an iPhone, glasses, a Muse Charm or an ESP32. The apps are SwiftUI only: no web views, no dependencies. The web app is plain JavaScript: no framework, no build. The ESP32's firmware is C++.

## Where things are

| Folder | What |
|---|---|
| `Sources/PerchKit` | Shared, no UI. `Action` (everything Perch can do), `Sentence` (words to actions, no AI), `Ideas` (what you could ask), `Wire` (messages), `Sealed` (encryption) |
| `Sources/PerchUI` | The bloom, ink, type, buttons, cards, the ear, and the ideas as you see them (`Browsing`) |
| `Sources/PerchMac` | The Mac app. `Brain` is the middle, `Hands` acts, `Eyes` looks, `Traces` knows what a job left and tidies it, `Phones` lets phones, glasses, Charms and ESP32s in, `Relay` waits at the meeting place, `Island` draws |
| `Sources/PerchRemote` | The phone app's pages and connection. `Whisper` decides what glasses say and send, `Glasses` is their mouth and ear, `Call` gets them the microphone. Also builds on the Mac, so the checks can run it |
| `Web` | `public` is the web app, `public/glasses` the page on a lens, `relay.js` the meeting place (a Cloudflare Worker), `check.js` tries both in a real browser |
| `Charm` | Perch for a Muse Charm. `build.mjs` makes one file, `Perch.html`, of its own page and the web app's `line.js`, `bloom.js` and `sky.js`. Never edit `Perch.html` |
| `ESP32` | The firmware. `src/line` is the sealed line, `link` the talk with the Mac, `look` what it says and what a finger does, `draw` the pictures, `board` the hardware. The first four build anywhere. `check.mjs` tries them here, `emulate.mjs` and `setup.mjs` in Espressif's emulator, `build.mjs` builds for every chip, `check/media.py` makes the pictures in the guides |
| `Phone` | A thin Xcode project around PerchRemote, and the fonts both apps use |
| `Site` | The public page. `pretend.js` is a pretend Mac under the real web app, `film` makes the film, `esp32` is the page that puts Perch on an ESP32, `build.mjs` and `check.mjs` build and try it, `deploy.sh` puts it up |
| `docs` | Guides for people, diagrams (`.html` is the source, `.svg` is shown), pictures, the film |
| `Mac` | Info.plist, entitlements, icon, `installer.py` (the DMG window) |
| `Mac/art` | `bloom.py` draws the icons, the installer's window and the banner |

## Rules

0. The point of Perch is the engine: say it once, and it gets done alone. `Brain.ask` starts a job, `Claude` is one worker, `Reach` works behind the windows, `Light` is the glow around the whole screen. Anything that stops a job to ask must earn it.
1. Everything that acts goes through `Brain`: `carryOut` for simple things, `use` for a job's tools. Never add a third way.
2. Anything that can't be undone sets `needsYes`.
3. A yes is asked in a few words, and the whole command unfolds, uncut, as the pointer reaches for the answer (on the phone: a tap).
4. A sentence is understood completely or not at all. Add a line to `perch-check` for each new one.
5. Changing `Wire.swift` or `Sealed.swift` changes the iPhone app and `Web/public/line.js` too. Old ones must still understand it, or say so in the release.
6. Never touch `~/.claude/settings.json` outside `Hooks.update`, and only when the person flips the switch.
7. No secrets in logs. The keys stay in `phones.json` and `room` (0600), the phone's keychain and the browser's storage. The relay never sees one.
8. White on a sky (`Sky`), the island is always black, with the sky coming up from below while it works, asks or shows ideas (`Horizon`). Figtree for anything short, the system font for long reading. The bloom brings the colour, warm only when it asks. Its shape lives in `Bloom.swift`, `bloom.js` and `bloom.py`: change all three.
9. Never more than four words to read at a time (`Turn.headline`, `Card.headline`, `String.words`). The rest waits behind a tap. A symbol or a picture beats a word.
10. The island is for giving the Mac a task. No switches, no music, no sliders. It opens plain, ready to type. The ideas come only when somebody reaches for them, and every idea is a sentence you could have said.
11. Tidying touches only what the job itself opened or made. Files go to the Trash, never further. When in doubt, it isn't ours.
12. A way in needs an attack: anything that changes how phones get in adds one to `breakIn` and to `Web/check.js`.
13. An open island that nobody touches draws nothing. What moves, moves because of you or a job. `./build.sh speed` measures it.
14. `Site/pretend.js` has the same shape as `Web/public/line.js`. Change one, look at the other.
15. On the Charm, what you read or touch stays out of the corners and from under the camera, and a yes is held, never tapped. Never more than two words and two buttons, and nothing to type.
16. On a lens, black is clear: no sky, only a glow, and two thirds of it stays dark. Everything works with arrow keys and one press, and a press lands where it does the least harm. The yes appears at the end of the whole command, never under the finger.
17. Most glasses have no screen, so the ear comes first and the lens second. What you hear names your own frame's touch (`Frame`): Meta taps, Google swipes. If iOS refuses the microphone, `Call` gets it. In your ear a yes counts only after the whole question was said, and only as that one word. What a voice can't say clearly goes to the phone. Meta's kit stays out: it's closed, and it reports back.
18. Say "phone, glasses, Charm, ESP32" or "devices", not "phone", for what connects. `Kind` in `Phones.swift` is the list. An Apple Watch would start there.
19. An ESP32 is one button and may be in anybody's hands. It may talk, stop, and say yes or no, nothing else (`Phones.press`), and it hears only `Phones.brief`, which must stay under its 24 KB. A yes is held, and only for a question that fits on its screen whole. The Mac checks that again.
20. A new way for a job to act goes through `dare` or `mayI`, with its decision in a small function that `perch-check` can try to fool (`isDanger`, `covers`, `runs`, `starts`, `isOurs`).

## Before you say it's done

```bash
./build.sh check
./build.sh pictures
./build.sh speed
cd Web && npm run check
node Site/build.mjs && node Site/check.mjs
node Charm/build.mjs && node Charm/check.mjs
```

Look at the pictures. The iPhone app only compiles with Xcode, so GitHub's `phone` job is the proof for it. The `together` job lets it and a real browser run the installed Mac app, and checks what the Mac did (`Phone/together.sh`).

Good to know: with only the Command Line Tools, use the macOS 26 SDK (`build.sh` picks it), no `#Preview`, no `.metal` files.
