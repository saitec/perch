# Security

**Found a hole?** Report it privately from the repository's Security tab. No button there? Open an issue that says only that you found one, and we'll find a private way.

## How a phone, glasses, a Charm or an ESP32 get in

![How a phone gets in](docs/diagrams/signin.svg)

- Straight over your network: the Mac listens only while a device is added or a code is on screen (port 47872, or another if that's taken).
- Through the web: the Mac keeps one line open to the relay, also only while somebody is added or a code is on screen. Browsers always come this way, the iPhone app only when it can't reach the Mac directly.
- The relay passes sealed bytes along. It can see that a Mac and a guest are talking, when, how much, and from which addresses. It can't read, change or start anything. The Mac proves its room with a secret of its own.
- The code holds a random 256-bit key and works once, for ten minutes. After the first connection both sides switch to a new key that was never on screen.
- Each connection uses fresh X25519 keys, proven with the shared key. Every message is sealed with AES-256-GCM and numbered, so it can't be read, changed or replayed.
- Glasses and a Charm show twelve signs that you type on the Mac. The square your glasses look at holds an address, never a key. A yes on them is always two steps: on the lens the whole command and then a step across, in your ear the whole question and then one word.
- In your ear, the iPhone app may open a phone call while you talk, because iOS gives a call the microphone when the phone is locked. Nobody is called and no sound leaves the phone.
- Each device has its own key. Removing it on the Mac ends it at once. Your Mac says who came in, each time one is added.
- A Muse Charm shows twelve signs instead, and you type them on the Mac. They work once, change every ten minutes, and are slow to guess. What you say through Muse only becomes words on its screen, until a finger holds the button. Its page lives at Meta, so the relay lets pages from other sites knock, but only while your Mac has a Charm or is waiting for one. Whoever serves that page could change it. [What that means](docs/muse-charm.md#who-can-see-what)
- An ESP32 gets its invitation over the cable, from a page that got it behind the `#`. It can talk with the Mac's own microphone, stop a job, and say yes or no, and the Mac hangs up on anything else. It never sees more than the last result and one question, and the Mac takes its yes only for a question it was shown whole. Its key and your Wi-Fi's password lie in its memory, where anybody with a cable can read them. Lost it? Remove it on the Mac. [More](docs/esp32.md#who-can-see-what)
- The Mac keeps the keys in `~/Library/Application Support/Perch`, readable by you alone. The iPhone keeps its own in the keychain, never in a backup. A browser keeps its key in that site's storage, so anybody who can use that browser can use your Mac. Don't add a shared computer.
- Whoever runs the web app's site could change its page and take a browser's key. Perch comes with a shared one, run by its author. Use that, one you trust, or [your own](docs/web-app.md). Perch takes only an `https` address, and checks that a Perch answers there.

The steps, exactly: [the protocol](docs/protocol.md).

## Breaking in

These run on every change. The first group plays a stranger against the Mac's own code (`breakIn` in `Sources/perch-check`), the second against the relay and a real browser (`Web/check.js`).

| The Mac | The relay and the browser |
|---|---|
| One code, two phones: only the first gets in | The Mac's chair without the Mac's secret |
| A code older than ten minutes | Another website, or a page that hides where it's from |
| A recorded visit, played again | A room that doesn't exist, or has no proper name |
| Orders before proving who you are | Knowing the room, but no key |
| Junk, a message that says it's huge, and silence | Knowing the room and a real phone's name, but no key |
| A phone that was removed | Something huge, and a crowd |
| The Charm's door, before it's asked for and after it's gone | A used code in another browser |
| An ESP32 with somebody's own firmware that asks, types, clicks, watches, or says yes to more than it was shown | An ESP32 fed rubbish, a liar for a Mac, and a thief with an old key (`ESP32/check.mjs`) |
| | Another website, while the Mac has a Charm, and a guest who says it may open the door |

Each time, nothing was done, and the real phone never noticed.

## What a job may do

- Commands run in Claude Code's sandbox: they write only in `~/Perch`. Without a sandbox, no job starts. Anything outside it shows you the whole command first.
- Jobs read files on your Mac, but not keys, passwords or `.env` files. `sudo` and shutting down are off.
- A button that says send, buy, pay, delete or the like waits for your yes. So does Return in chat apps. This goes by the words on the button, in seven languages, so an unlabelled one can slip through.
- Words typed into a terminal are commands, and the sandbox doesn't reach there. So you see each one whole and say yes first, and so for Return and shortcuts like paste. This covers Terminal, iTerm, Warp, Ghostty, kitty, Alacritty, WezTerm, Hyper, Tabby and Script Editor. **A terminal inside a code editor isn't covered.**
- A job can't click in Perch's own windows, and can't type while you write to Perch. So it can't say yes to itself.
- Your yes to "Send it?" counts for the next button in that same window, for two minutes. It doesn't cover deleting. If the window changed while you thought about it, nothing is pressed.
- Tidying up closes only windows and tabs that appeared while the job was acting on that app. Files it made in `~/Perch` go to the Trash.
- Pages you named or a search found open freely. Any other address asks.

## What to keep in mind

- An added device can do what you can do at the Mac: type, click, see the screen. Lock your phone.
- Programs running as you on this Mac can talk to Perch through its local socket.
- Requests that aren't simple go to Claude Code, and so to Anthropic, with a picture of the screen when it looks.
- Speech becomes text on the device. If the device can't do that, Perch says so.
- Somebody who learns your room's name could take its eight guest places. They'd hear nothing, but your browser would wait outside.
- Anybody who knows a relay's address could use it for rooms of their own. One address gets in 120 times a minute, no more. The shared one can fill up: then the iPhone app still finds your Mac at home, and your own relay works anywhere.
- Nobody but the author has reviewed the protocol.
