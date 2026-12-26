# Security

**Found a hole?** Report it privately from the repository's Security tab, not in an issue.

## How a phone gets in

- The Mac listens only while a phone is added or a code is on screen (port 47872, or another if that's taken).
- The code holds a random 256-bit key and works once, for ten minutes. After the first connection both sides switch to a new key that was never on screen.
- Each connection uses fresh X25519 keys, proven with the shared key. Every message is sealed with ChaChaPoly and numbered, so it can't be read, changed or replayed.
- Each phone has its own key. Removing it on the Mac ends it at once.
- The Mac keeps the keys in `~/Library/Application Support/Perch/phones.json`, readable by you alone. The iPhone keeps its own in the keychain, never in a backup.

## What to keep in mind

- An added phone can do what you can do at the Mac: type, click, see the screen. Lock your phone.
- Programs running as you on this Mac can talk to Perch through its local socket.
- Requests that aren't simple go to Claude Code, and so to Anthropic, with a picture of the screen when it looks.
- Speech becomes text on the device. If the device can't do that, Perch says so.
- Nobody but the author has reviewed the protocol.
