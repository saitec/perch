![Perch](docs/pictures/name.png)

<img src="docs/pictures/icon.png" width="180" align="right" alt="The bird">

Hold **⌃⌥Space**, say it, let go. The notch glows, and your Mac finishes the job by itself.

> "Turn today's screenshots into one PDF."

![The notch, glowing](docs/pictures/island-glow.png)

Keep working. He works behind your windows, several jobs at once, and comes back with the result.

![A result](docs/pictures/island-answer.png)

Or say it from your iPhone.

| | | |
|---|---|---|
| ![Hello](docs/pictures/phone-hello.png) | ![A yes or a no](docs/pictures/phone-asking.png) | ![Controls](docs/pictures/phone-controls.png) |

## Get it

**Mac** (macOS 26)

1. Open `Perch.dmg` from [Releases](https://github.com/saitec/perch/releases/latest) and drag him home.
2. Blocked? System Settings, Privacy & Security, Open Anyway.
3. Press Allow three times in Perch's Settings.

![The installer](docs/pictures/installer.png)

**iPhone** (iOS 26)

1. Open `Phone/Perch.xcodeproj` in Xcode, pick your team, press Run. No Xcode? Sideload `Perch-iPhone.ipa` from Releases.
2. On the Mac: Settings, Phones, Add a phone. Scan the code.

Away from home, put [Tailscale](https://tailscale.com) on both.

## What he does

| | |
|---|---|
| **By himself, with your [Claude Code](https://claude.com/claude-code)** | Whole jobs: files, the web, any app. Results land in `~/Perch` |
| **Asks first** | Before he sends, buys or deletes, or leaves the sandbox |
| **Right away, no AI** | Apps, windows, volume, brightness, dark mode, music, timers, sums, lock, sleep, screenshots |
| **From your phone** | Ask, controls, trackpad, your Mac's screen, yes or no |

| | |
|---|---|
| ![Two jobs at once](docs/pictures/island-working.png) | ![Asking for a yes](docs/pictures/island-asking.png) |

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
