# For agents

Perch controls a Mac from its notch and from an iPhone. SwiftUI only: no web views, no dependencies.

## Where things are

| Folder | What |
|---|---|
| `Sources/PerchKit` | Shared, no UI. `Action` (everything Perch can do), `Sentence` (words to actions, no AI), `Wire` (messages), `Sealed` (encryption) |
| `Sources/PerchUI` | The orb, ink, type, buttons, cards, the ear |
| `Sources/PerchMac` | The Mac app. `Brain` is the middle, `Hands` acts, `Eyes` looks, `Phones` lets phones in, `Island` draws |
| `Sources/PerchRemote` | The phone app's pages and connection. Also builds on the Mac, so the checks can run it |
| `Phone` | A thin Xcode project around PerchRemote, and the fonts both apps use |
| `Mac` | Info.plist, entitlements, icon, `installer.py` (the DMG window) |
| `Mac/art` | How the bird and the nest are drawn: `icon.py`, `window.py`, then `finish.py` |

## Rules

0. The point of Perch is the engine: say it once, and it gets done alone. `Brain.ask` starts a job, `Claude` is one worker, `Reach` works behind the windows, `Light` is the glow around the whole screen. Anything that stops a job to ask must earn it.
1. Everything that acts goes through `Brain`: `carryOut` for simple things, `use` for a job's tools. Never add a third way.
2. Anything that can't be undone sets `needsYes`.
3. A yes is asked in a few words, and the whole command unfolds, uncut, as the pointer reaches for the answer (on the phone: a tap).
4. A sentence is understood completely or not at all. Add a line to `perch-check` for each new one.
5. Changing `Wire.swift` changes both apps. Old phones must still decode it, or say so in the release.
6. Never touch `~/.claude/settings.json` outside `Hooks.update`, and only when the person flips the switch.
7. No secrets in logs. The phones' keys stay in `phones.json` (0600) and the phone's keychain.
8. Ink on paper, from `Ink`. The island is always black. Pacifico only for the name or one big word, `Caps` for labels, the system font for the rest. The bird brings the colour.
9. Never more than four words to read at a time (`Turn.headline`, `Card.headline`, `String.words`). The rest waits behind a tap. A symbol or a picture beats a word.
10. The island is for giving the Mac a task. No switches, no music, no sliders.

## Before you say it's done

```bash
./build.sh check
./build.sh pictures
```

Look at the pictures. The iPhone app only compiles with Xcode, so GitHub's `phone` job is the proof for it. The `together` job pairs it with the installed Mac app and checks what the Mac did (`Phone/together.sh`).

Good to know: with only the Command Line Tools, use the macOS 26 SDK (`build.sh` picks it), no `#Preview`, no `.metal` files.
