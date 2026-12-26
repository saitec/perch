![Perch](docs/pictures/name.png)

<img src="docs/pictures/icon.png" width="180" align="right" alt="The bird">

Hold **⌃⌥Space**, say it, let go.

> "Turn today's screenshots into one PDF."

Light runs out of the notch, around your whole screen.

![Light runs out of the notch](docs/pictures/mac-dispatch.png)

It glows while he works, behind your windows. Then the light flows back, with the result.

![The result](docs/pictures/mac-done.png)

Orange means he needs a yes.

![Asking for a yes](docs/pictures/mac-asking.png)

Or say it from your iPhone.

| | | |
|---|---|---|
| ![Hello](docs/pictures/phone-hello.png) | ![Working](docs/pictures/phone-ask.png) | ![A yes or a no](docs/pictures/phone-asking.png) |

## Get it

**Mac** (macOS 26)

1. Open `Perch.dmg` from [Releases](https://github.com/saitec/perch/releases/latest) and drag him home.
2. Blocked? System Settings, Privacy & Security, Open Anyway.
3. Tap the round buttons until each has a tick.

![The installer](docs/pictures/installer.png)

**iPhone** (iOS 26)

1. Open `Phone/Perch.xcodeproj` in Xcode, pick your team, press Run. No Xcode? Sideload `Perch-iPhone.ipa` from Releases.
2. On the Mac: the phone in the notch, then Add a phone. Scan the code.

Away from home, put [Tailscale](https://tailscale.com) on both.

## What he does

| | |
|---|---|
| **By himself, with your [Claude Code](https://claude.com/claude-code)** | Whole jobs: files, the web, any app. Results land in `~/Perch` |
| **Asks first** | Before he sends, buys or deletes, or leaves the sandbox |
| **Right away, no AI** | Apps, windows, volume, brightness, dark mode, music, timers, sums, lock, sleep, screenshots |
| **From your phone** | Ask, controls, trackpad, your Mac's screen, yes or no |

No account, no server, encrypted. An added phone is a key to your Mac, so keep it locked. [How it works](SECURITY.md)

## Change it

| | |
|---|---|
| Try it | `./build.sh open` |
| Check it | `./build.sh check` |
| Draw the pictures | `./build.sh pictures` |
| Ship it | Push to `main`. GitHub builds both apps and makes a release |

You need Apple's free Command Line Tools: `xcode-select --install`. macOS forgets the three permissions after each rebuild, unless `SIGN_AS` names your certificate.

People: [CONTRIBUTING.md](CONTRIBUTING.md). Agents: [AGENTS.md](AGENTS.md).

A small fork of [Openbar](https://github.com/wrr-studio/Openbar) that talks like [Atticus](https://github.com/saarthurr/atticus-mac). GPL-3.0-or-later, [credits](NOTICE).
