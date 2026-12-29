# How a phone gets in, byte by byte

![How a phone gets in](diagrams/signin.svg)

The Mac's side is [`Sealed.swift`](../Sources/PerchKit/Sealed.swift) and [`Phones.swift`](../Sources/PerchMac/Phones.swift), the browser's is [`line.js`](../Web/public/line.js), the relay is [`relay.js`](../Web/relay.js). Apple's CryptoKit does the maths on one side, the browser's WebCrypto on the other. Nothing here is home-made except the order of the steps.

## 1. The code

The square on the Mac is a link:

```
https://perch.perch-link.workers.dev/#d=<device>&k=<key>&m=<name>&p=<port>&h=<addresses>&r=<room>
```

- `d` is a fresh random name for this phone, `k` a fresh random 256-bit key.
- Everything stands behind the `#`, which a browser never sends to the server.
- It works once, for ten minutes.

## 2. Hello

The phone makes a throwaway X25519 key pair and sends:

```
{ device, key, proof }
proof = HMAC-SHA256(k, "perch 2 phone" · device · key)
```

Each part has its length in front, so two different lists can't look the same. The Mac compares proofs in constant time. Wrong? It hangs up and says nothing.

The Mac answers with its own throwaway key and

```
proof = HMAC-SHA256(k, "perch 2 mac" · device · phone's key · mac's key)
```

so the phone knows it's your Mac, and that nobody swapped a key on the way.

## 3. Two keys

```
secret = X25519(mine, yours)
key    = HKDF-SHA256(secret, salt: k, info: side · phone's key · mac's key)
```

One key for each direction. The throwaway halves are thrown away, so a key stolen tomorrow opens nothing recorded today.

## 4. Sealed

Every message is AES-256-GCM. The nonce is a counter that only goes up and isn't sent, so a message that's changed, repeated, left out or out of order doesn't open. Then the line is closed.

## 5. A new key

The first sealed message to a new phone carries a new random key. From then on the one from the code is worth nothing, even to somebody who took a picture of it.

## Twelve signs

A Muse Charm can't scan, and has no keyboard. So it shows twelve signs out of sixteen, somebody types them on the Mac, and they become the key:

```
PBKDF2-SHA512(signs, salt: "perch charm " + room, 400,000 rounds) = k (32 bytes) · d (16 bytes)
```

From there it's the same as above, new key and all. The signs hold 48 bits. To use them, somebody in the middle would have to guess them within ten minutes, at 400,000 rounds a guess, before the Charm gets its new key. Later is too late: the throwaway keys are gone, so there's nothing left to open.

Glasses use the same signs. Their page comes from the meeting place itself, `/glasses/`, with the room in the address as `?r=`. The room opens nothing without the signs, and the relay sees it anyway.

The Charm's page lives at Meta, so to the relay it's a page from another site. The Mac tells the relay when such pages may knock: while it waits for the Charm whose signs were typed, and as long as a Charm is among its devices. Knocking is all they may do.

## An ESP32

It gets the same link over its cable, and from there it's the same as above. It speaks as an ordinary guest, without an `Origin`.

It says only five things: hello, that it kept the new key, `listen` (true when the button goes down, false when it comes up), `stop`, and `reply` with a yes or a no. The Mac hangs up on anything else from it. Nobody but an ESP32 may say `listen`.

What it gets is short: one turn, one question, and `hearing`, the words so far, only for the one being held. A question of more than 400 letters comes without its text, and the Mac ignores a yes to it.

## Where the keys live

| | |
|---|---|
| Mac | `~/Library/Application Support/Perch`, readable by you alone |
| iPhone | The keychain, never in a backup |
| Browser | That site's storage |
| Charm | The storage of a page at Meta. [What that means](muse-charm.md#who-can-see-what) |
| ESP32 | Its own memory, which a cable can read. [What that means](esp32.md#who-can-see-what) |

## The relay

A room's name is the SHA-256 of a secret that only the Mac has. The Mac shows the secret to take its chair. Guests need only the name, and get nothing for it but a chance to say hello.

- Eight guests at most, 300 KB at most for each message.
- A page from another site can't connect, unless the Mac has a Charm.
- It stores nothing, and sleeps while nobody talks.

Between the relay and the Mac, each message starts with who it's about (4 bytes) and what it is (1 byte): 0 came, 1 a message, 2 left, and from the Mac 3: whether pages from other sites may knock.

## What it doesn't do

- Hide that you're talking, when, or how much.
- Protect you from the one who runs the web app's address. They could change the page. Run your own.
- Stop somebody who learns your room's name from taking the eight guest places. They'd hear nothing, but your browser would wait outside. A new relay address, or removing `room` from Perch's folder on the Mac, gives you a new one.
- Stand on anybody's review but the author's.
