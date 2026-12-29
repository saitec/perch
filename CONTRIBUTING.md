# Helping out

Make it smaller or clearer. If it adds a setting, it probably isn't ready.

## Only words?

Open the file on GitHub, press the pencil, change it, and propose the change. The checks run by themselves.

## The common jobs

| I want to | Go to | Then |
|---|---|---|
| Teach it a sentence | `Sources/PerchKit/Sentence.swift` | Add a line to `perch-check`, and to `docs/what-to-say.md` |
| Add an idea | `Sources/PerchKit/Ideas.swift`, and `Web/public/ideas.js` | Four words at most. `perch-check` tries each one, `Web/check.js` that both lists agree |
| Add something it can do | `Action.swift`, then `Hands.swift` | Can't be undone? Set `needsYes` |
| Change the notch | `Sources/PerchMac/Island.swift` | Look at `./build.sh pictures` |
| Change the web app | `Web/public` | `cd Web && npm install && npm run check` |
| Change how devices get in | `Sealed.swift` and `line.js`, together | Add an attack to `breakIn` and to `Web/check.js` |
| Change the public page | `Site` | `node Site/build.mjs && node Site/check.mjs` |
| Make the film again | `Site/film` | See the top of `shoot.mjs` |

## Before you send it

1. Run `./build.sh check`, and the web check if you touched `Web`.
2. Look at the pictures. Nothing cut off, never more than four words to read at a time.
3. Open a pull request with one change and, if it shows, one picture.

No Mac? GitHub's Macs build it for you on every pull request. The iPhone app is only ever proven there.

## Found something broken?

Say what you saw, what you expected, and your macOS version. If it's a way in, [tell us privately](SECURITY.md).

Be kind. Everybody here does this for fun. By contributing you agree that your work is under GPL-3.0-or-later.
