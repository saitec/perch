![Perch](docs/pictures/name.png)

<img src="docs/pictures/icon.png" width="180" align="right" alt="Four glass petals around an arrow">

Hold **⌃⌥Space**, say it, let go.

> "Turn today's screenshots into one PDF."

Light runs out of the notch, around your whole screen.

![Light runs out of the notch](docs/pictures/mac-dispatch.png)

It glows while the work happens, behind your windows. Then the light flows back, with the result.

![The result](docs/pictures/mac-done.png)

One touch closes what it opened, or deletes what it made. Changed your mind? Undo.

Warm light means it needs a yes.

![Asking for a yes](docs/pictures/mac-asking.png)

Or say it from any browser. Tap the petals and talk. While your Mac works, the sky fills with signs.

![In a browser](docs/pictures/web-laptop.png)

| | | |
|---|---|---|
| ![Working](docs/pictures/web-working.png) | ![Clean up](docs/pictures/web-done.png) | ![A yes or a no](docs/pictures/web-asking.png) |

## Get it

**Mac** (macOS 26)

1. Open `Perch.dmg` from [Releases](https://github.com/saitec/perch/releases/latest) and drag it home.
2. Blocked? System Settings, Privacy & Security, Open Anyway.
3. Tap the round buttons until each has a tick.

![The installer](docs/pictures/installer.png)

**Phone or laptop**

1. Put up [your own web app](#your-own-web-app), once. It's free.
2. On the Mac: the phone in the notch, then Add a phone.
3. Scan the code, or copy the link.

**iPhone app** (iOS 26, if you want a trackpad and controls too)

Open `Phone/Perch.xcodeproj` in Xcode, pick your team, press Run. No Xcode? Sideload `Perch-iPhone.ipa` from Releases. It scans the same code.

## What it does

| | |
|---|---|
| **By itself, with your [Claude Code](https://claude.com/claude-code)** | Whole jobs: files, the web, any app. Results land in `~/Perch` |
| **Asks first** | Before it sends, buys or deletes, or leaves the sandbox |
| **Right away, no AI** | Apps, windows, volume, brightness, dark mode, music, timers, sums, lock, sleep, screenshots |
| **After each job** | Close, Delete, Undo |
| **From a browser** | Ask, talk, yes or no, see and click your Mac's screen |
| **From the iPhone app** | All of that, controls and a trackpad |

No account. The web app's server passes sealed bytes along and can't open them. An added phone is a key to your Mac, so keep it locked. [How it works](SECURITY.md)

## Change it

| | |
|---|---|
| Try it | `./build.sh open` |
| Check it | `./build.sh check` |
| Draw the pictures | `./build.sh pictures` |
| The web app | `cd Web && npm install && npm start`, check with `npm run check` |
| Ship it | Push to `main`. GitHub builds both apps, makes a release and puts the web app live |

You need Apple's free Command Line Tools: `xcode-select --install`. macOS forgets the three permissions after each rebuild, unless `SIGN_AS` names your certificate.

## Your own web app

1. `cd Web && npx wrangler deploy` puts it on your free Cloudflare account.
2. Tell the Mac: `defaults write studio.perch.mac web https://perch.you.workers.dev`
3. For a fork: put the address in `Mac/Info.plist` and a `CLOUDFLARE_API_TOKEN` in the repository's secrets. Every push to `main` then updates it.

Without an address, Perch works on your own network with the iPhone app, and calls nobody.

People: [CONTRIBUTING.md](CONTRIBUTING.md). Agents: [AGENTS.md](AGENTS.md).

A small fork of [Openbar](https://github.com/wrr-studio/Openbar) that talks like [Atticus](https://github.com/saarthurr/atticus-mac). GPL-3.0-or-later, [credits](NOTICE).
