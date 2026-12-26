# Security

**Found a hole?** Report it privately from the repository's Security tab, not in an issue.

## How a phone gets in

- Straight over your network: the Mac listens only while a phone is added or a code is on screen (port 47872, or another if that's taken).
- Through the web: the Mac keeps one line open to the relay, also only while somebody is added or a code is on screen. Browsers always come this way, the iPhone app only when it can't reach the Mac directly.
- The relay passes sealed bytes along. It can see that a Mac and a guest are talking, when, how much, and from which addresses. It can't read, change or start anything. The Mac proves its room with a secret of its own.
- The code holds a random 256-bit key and works once, for ten minutes. After the first connection both sides switch to a new key that was never on screen.
- Each connection uses fresh X25519 keys, proven with the shared key. Every message is sealed with AES-256-GCM and numbered, so it can't be read, changed or replayed.
- Each phone has its own key. Removing it on the Mac ends it at once.
- The Mac keeps the keys in `~/Library/Application Support/Perch`, readable by you alone. The iPhone keeps its own in the keychain, never in a backup. A browser keeps its key in that site's storage, so anybody who can use that browser can use your Mac. Don't add a shared computer.
- Whoever runs the web app's site could change its page and take a browser's key. Use one you trust, or [your own](README.md#your-own-web-app).

## What a job may do

- Commands run in Claude Code's sandbox: they write only in `~/Perch`. Without a sandbox, no job starts. Anything outside it shows you the whole command first.
- Jobs read files on your Mac, but not keys, passwords or `.env` files. `sudo` and shutting down are off.
- A button that says send, buy, pay, delete or the like waits for your yes. So does Return in chat apps. This goes by the words on the button, so an unlabelled one can slip through.
- Tidying up closes only windows and tabs that appeared while the job was acting on that app. Files it made in `~/Perch` go to the Trash.
- Pages you named or a search found open freely. Any other address asks.

## What to keep in mind

- An added phone can do what you can do at the Mac: type, click, see the screen. Lock your phone.
- Programs running as you on this Mac can talk to Perch through its local socket.
- Requests that aren't simple go to Claude Code, and so to Anthropic, with a picture of the screen when it looks.
- Speech becomes text on the device. If the device can't do that, Perch says so.
- Nobody but the author has reviewed the protocol.
