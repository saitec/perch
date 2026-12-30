<div align="center">

<a href="https://saitec.github.io/perch/"><img src="docs/film/perch.webp" width="100%" alt="A phone asks for a PDF. Light runs around the Mac's screen while it works, it asks before sending, and then it cleans up."></a>

# Perch

**Say it once, and your Mac does it.**

**Hosted version:** https://saitec.github.io/perch/

A task engine in the notch of your Mac, with an encrypted remote for your phone, your glasses, your Charm and any ESP32.

[Try it](https://saitec.github.io/perch/#try) · [Download](https://github.com/saitec/perch/releases/latest) · [Start](docs/start.md) · [What to say](docs/what-to-say.md) · [How it works](docs/how-it-works.md) · [Security](SECURITY.md) · [Pictures](docs/gallery.md)

[![Build](https://github.com/saitec/perch/actions/workflows/build.yml/badge.svg)](https://github.com/saitec/perch/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/saitec/perch?label=release&color=2370e8)](https://github.com/saitec/perch/releases/latest)
![macOS 26](https://img.shields.io/badge/macOS-26-2370e8)
![SwiftUI, no dependencies](https://img.shields.io/badge/SwiftUI-no%20dependencies-2370e8)
[![GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-2370e8)](LICENSE)

</div>

## What it is

Hold **⌃⌥Space**, say it, let go. Or from your phone, your glasses or your Charm, from anywhere. Or hold a small button on your desk.

> "Put today's screenshots in one PDF and send it to Ada."

Light runs out of the notch and around your whole screen. Your Mac finds the files, makes the PDF and checks it, behind your windows, while you go on with your day. The light turns warm when it needs a yes. Then it flows back into the notch, with the result, and one touch closes what it opened.

| It works | It asks | It cleans up |
|---|---|---|
| ![Blue light around the screen](docs/pictures/still-working.jpg) | ![Warm light and a question](docs/pictures/still-asking.jpg) | ![The result, with Close and Delete](docs/pictures/still-done.jpg) |
| Behind your windows | Before it sends, buys or deletes | And can take that back |

## Why it exists

- **Chat makes you wait.** You ask, you watch, you copy, you paste. Perch gets one sentence and hands back a finished thing.
- **Your phone can't reach your Mac.** The files, the apps and the logins are on the computer at home. Now a sentence from the bus is enough.
- **Agents leave a mess.** Windows, tabs, half-made files. Perch remembers what it opened and made, and tidies up in one touch.
- **Remote control usually means trusting a company.** Here the server is yours, and it can't read a word.

## Try it without a Mac

**[saitec.github.io/perch](https://saitec.github.io/perch/#try)** has the real web app, talking to a pretend Mac. Nothing to install, and nothing real happens.

## Get it

You need a Mac with macOS 26. Bigger jobs also need [Claude Code](https://claude.com/claude-code), signed in, on the plan you already have. Perch never sees a key.

**1. The Mac**

Open [`Perch.dmg`](https://github.com/saitec/perch/releases/latest/download/Perch.dmg) and drag it home. Blocked? Press Done, then System Settings, Privacy & Security, Open Anyway. ["Not responding"?](docs/troubleshooting.md) Then tap the round buttons until each has a tick.

![The installer](docs/pictures/installer.png)

**2. What you carry**

On the Mac: Settings, Devices. Pick one.

| | |
|---|---|
| **Phone**, or any laptop | Scan the code. Done |
| **Glasses** | Ray-Ban Meta, Oakley Meta, Google: press the glasses in the iPhone app. A screen in yours? Look at the code. [How](docs/glasses.md) |
| **Charm** | Give its page to your Muse, type what it shows. [How](docs/muse-charm.md) |
| **ESP32** | Plug it in, press Connect. Any of them, with a screen or without. [How](docs/esp32.md) |

<img src="docs/pictures/settings-phones.png" width="300" alt="Phone, glasses, Charm and ESP32, on the Mac">

Your Mac tells you who came in.

They meet at `perch.perch-link.workers.dev`, which Perch's author runs. It passes sealed messages it can't read. Rather trust nobody? [Run your own](docs/web-app.md), free, with one button.

<img src="docs/pictures/settings-code.png" width="300" alt="The code, on the Mac">

Prefer an iPhone app, with a trackpad and controls? Open `Phone/Perch.xcodeproj` in Xcode, pick your team, press Run. It scans the same code. Stuck? [Troubleshooting](docs/troubleshooting.md)

## What it does

| | |
|---|---|
| **Whole jobs** | Files, the web, any app. Many at once. Results land in `~/Perch` |
| **At once, without AI** | Apps, windows, sound, brightness, dark mode, music, timers, sums, lock, sleep, screenshots |
| **Asks first** | Before it sends, buys, posts, deletes or leaves the sandbox. The whole command unfolds as you reach for the answer |
| **Listens** | While it works. "Make it blue" reaches the job that's running |
| **Cleans up** | Close the windows, delete the files, or undo |
| **From any browser** | Ask, talk, say yes or no, see and click your Mac's screen |
| **From your glasses** | Say it, and keep walking. In your ear, or on the lens. [How to get it](docs/glasses.md) |
| **From a Muse Charm** | Say it, hold to go. [How to get it](docs/muse-charm.md) |
| **From an ESP32** | Hold it, say it, let go. One click puts Perch on it. [How to get it](docs/esp32.md) |
| **From the iPhone app** | All of that, plus controls, a trackpad and "Ask my Mac" for Siri |

### Some things to say

| Say | What happens |
|---|---|
| "Compare the three hotels in my email" | A job. You get a page with the three side by side |
| "Rename the photos on my desktop by date" | A job. Your desktop is outside its folder, so it shows you the command and waits for a yes |
| "Put Safari left and Notes right" | At once |
| "Mute, and turn on dark mode" | At once, both |
| "What's 20% of 50?" | At once: 10 |
| "Remind me in 20 minutes" | At once, a timer |

A sentence is understood completely or not at all. Half understood goes to Claude Code, never to a guess. [Every sentence it knows](docs/what-to-say.md)

## From your phone

| | | | |
|---|---|---|---|
| ![Ask](docs/pictures/phone-ask.png) | ![Working](docs/pictures/web-working.png) | ![A yes or a no](docs/pictures/web-asking.png) | ![Clean up](docs/pictures/web-done.png) |
| Tap and talk | Signs fill the sky | A yes or a no | Close, Delete, Undo |

## From your glasses

[![Perch on the lens of a pair of glasses](docs/pictures/glasses.png)](docs/glasses.md)

Most have no screen, so it talks: tap the frame twice, say it, and the answer is in your ear. On Google's, swipe forward. With a screen, it's light on the lens. [Try the lens](https://saitec.github.io/perch/try/glasses/) · [Put it on yours](docs/glasses.md)

## From a Muse Charm

[![Perch on a Muse Charm](docs/pictures/charm.png)](docs/muse-charm.md)

Say it, hold to go. A cross drops it. That's all there is. [Try it](https://saitec.github.io/perch/charm/) · [Put it on yours](docs/muse-charm.md)

## From an ESP32

<a href="docs/esp32.md"><img src="docs/film/esp32.webp" width="300" align="right" alt="A round screen on a desk: hold to talk, working, a question, a held yes, done"></a>

A little round screen, an M5Stack from a drawer, or a bare board with one button: each becomes a button for your Mac. Hold it and talk. Hold it for a yes, tap it for a no.

**One click sets it up.** In Perch: Settings, Devices, ESP32. Plug it in, press Connect, pick your Wi-Fi. The browser puts Perch on the chip and introduces it to your Mac.

Your Mac's own microphone listens, so it's for the room your Mac is in. It's tested in Espressif's emulator, not on a real board yet. [Which ones, and how](docs/esp32.md)

<br clear="right">

The web app works on a laptop, too.

![In a laptop's browser](docs/pictures/web-laptop.png)

## How it works

![The iPhone app reaches the Mac over the network, browsers, glasses, a Charm and an ESP32 go through a relay that sees only sealed bytes. Inside the Mac, one Brain hands work to Claude Code and to Hands.](docs/diagrams/parts.svg)

Everything goes through one place, the Brain. Simple sentences it does itself. For a whole job it starts your own Claude Code in a sandbox, and lends it a few careful tools: look at a window, click, type, arrange, ask you.

![A sentence is either done at once or becomes a job. The job asks before anything that can't be undone, checks its result, and can be tidied and undone.](docs/diagrams/job.svg)

[The long version](docs/how-it-works.md)

## Who gets in

![The phone scans a one-time code, both sides prove they know it, work out fresh keys, and switch to a key that was never on screen.](docs/diagrams/signin.svg)

There is no account and no password. The code on your Mac works once, for ten minutes. After that each device has a key of its own, and every connection makes new ones.

We tried to break in. These run on every change:

| Somebody… | What happens |
|---|---|
| photographs a used code | It opens nothing |
| waits ten minutes with a fresh one | It opens nothing |
| uses one code on two phones | Only the first gets in, and the Mac says who came |
| finds out your room's address | Turned away: that isn't a key |
| knows your phone's name, too | Turned away: no proof |
| plays back a recorded visit | Turned away: every visit has new keys |
| sends orders before saying who they are | Nothing is done |
| sits in your Mac's chair at the relay | Refused: only the Mac has the secret |
| opens the relay from another website | Refused |
| sends junk, something huge, or silence | Hung up on, and your phone never notices |
| still has a phone you removed | Out at once |

Nobody but the author has reviewed this, and there are limits you should know. [All of it, plainly](SECURITY.md) · [The protocol, byte by byte](docs/protocol.md)

## What a job may do

- It writes only in `~/Perch`. Anything outside shows you the whole command first.
- It can't read your keys, passwords or `.env` files. `sudo` is off.
- **Send**, **Buy**, **Pay** and **Delete** buttons wait for your yes. So does every command it types into Terminal, with the whole command to read.
- It can't press Perch's own **Yes**. A yes counts for that window, for two minutes, and never for deleting unless you were asked about deleting.
- Say **stop** and it stops.
- Tidying touches only what the job itself opened or made. Files go to the Trash, never further.

## What's in here

```
Sources/
  PerchKit/       shared, no UI: actions, sentences, messages, encryption
  PerchUI/        the petals, the ink, buttons, cards, the ear
  PerchMac/       the Mac app: Brain, Hands, Eyes, Phones, Relay, Island, Light
  PerchRemote/    the iPhone app's pages and its line to the Mac
  perch-check/    every check, in one program
  perch-pictures/ draws the pictures and the film's Mac
Web/              the web app, the relay, and a browser that tries both
Phone/            a thin Xcode project around PerchRemote
Site/             the public page, the pretend Mac, and the film
Mac/              Info.plist, icon, the installer's window
docs/             guides, diagrams, pictures
```

The apps are SwiftUI with no dependencies. The web app is plain JavaScript with no framework and no build. It loads less than 100 KB.

## Change it

| To | Run |
|---|---|
| Build and open the Mac app | `./build.sh open` |
| Check it | `./build.sh check` |
| Draw the pictures | `./build.sh pictures` |
| Run the web app here | `cd Web && npm install && npm start` |
| Check the web app in a real browser | `cd Web && npm run check` |
| Build the public page | `node Site/build.mjs` |

You need Apple's free Command Line Tools: `xcode-select --install`. macOS forgets the app's permissions after each rebuild, unless `SIGN_AS` names your certificate.

**Every push to `main` ships.** GitHub builds both apps on real Macs, tries to break in, pairs the iPhone app and a browser with the installed Mac app, and looks at what the Mac did. If all of that passes, there's a new release and a new public page.

- **People:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **Agents:** [AGENTS.md](AGENTS.md)
- **What changed:** [Releases](https://github.com/saitec/perch/releases)

## Questions

<details><summary>What does it cost?</summary><br>Nothing. Perch is free and open source. Whole jobs use the Claude plan you already have, and the web app is there for you. Your own fits in Cloudflare's free plan.</details>

<details><summary>Does it work without the web app?</summary><br>Yes. The iPhone app then works on your own network, and Perch calls nobody.</details>

<details><summary>Does it work without Claude Code?</summary><br>Everything it does at once, yes. Whole jobs need it.</details>

<details><summary>Does my Mac have to be awake?</summary><br>Yes. Say "keep my Mac awake" before you leave.</details>

<details><summary>What leaves my Mac?</summary><br>Whole jobs go to Claude Code, and so to Anthropic, with a picture of a window when it looks at one. What your phone and Mac say to each other passes your relay, sealed. Nothing else, and there are no statistics.</details>

<details><summary>My Mac has no notch.</summary><br>Perch draws a small one.</details>

<details><summary>Why isn't it in the App Store?</summary><br>A sandboxed app can't click in other apps. It also isn't notarized yet, which is why macOS asks you to open it anyway.</details>

<details><summary>Android? Windows?</summary><br>Any phone or computer with a new browser can give the orders. Only a Mac can take them.</details>

## Not perfect yet

- The iPhone app has to be built in Xcode. It isn't in the App Store.
- An unlabelled button that sends or buys can slip past the question, and so can one in a language it doesn't know. It knows these words in seven.
- Browsers can't get a notification when a job ends. Leave the page open.
- It speaks English only.

## Thanks

A small fork of [Openbar](https://github.com/wrr-studio/Openbar) that talks like [Atticus](https://github.com/saarthurr/atticus-mac), and reaches windows the way [Cua Driver](https://github.com/trycua/cua) does. The font is [Figtree](https://github.com/erikdkennedy/figtree). Reading [Fasty](https://github.com/PixelpathStudio/fasty) showed us where our questions had gaps. [Everyone's credits](NOTICE).

GPL-3.0-or-later. Use it, change it, share it, and keep it open.

**Guides:** [Whose work we use](THIRD-PARTY.md)
