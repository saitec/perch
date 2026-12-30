# Start

About five minutes, once.

## The Mac

1. Open [`Perch.dmg`](https://github.com/saitec/perch/releases/latest/download/Perch.dmg) and drag Perch to Applications.
2. Open it. Blocked? Press Done first, then System Settings, Privacy & Security, scroll down, Open Anyway. Perch isn't notarized yet. If it now says ["not responding"](troubleshooting.md), restart the Mac and open it again.
3. Tap each round button until it has a tick.

| It asks for | So that it can |
|---|---|
| Accessibility | Click, type and move windows |
| Screen Recording | Look at a window, and show it to your phone |
| Microphone and speech | Hear you. The words are made on your Mac |

4. Hold **⌃⌥Space** and say "What time is it?"

For whole jobs, install [Claude Code](https://claude.com/claude-code) and sign in once. Perch finds it by itself.

## Phone, glasses, Charm, ESP32

In Perch: Settings, Devices. It lists what you can connect.

- **Phone**, or any laptop: below.
- **Glasses**: [in your ear, or on the lens](glasses.md). Ray-Ban Meta, Oakley Meta, Google.
- **Charm**: [your Mac on a Muse Charm](muse-charm.md).
- **ESP32**: [one click](esp32.md), with a screen or without.

## Any phone or laptop

1. In Perch: Settings, Devices.
2. **Phone**, and scan the code with the camera. For a laptop, copy the link and open it there.
3. Add the page to your Home Screen. It opens like an app.

It goes through a shared address that can't read a word. You can also [run your own](web-app.md).

Your Mac shows who came in. Not you? Remove it there. That ends it at once.

## The iPhone app

It adds a trackpad, controls, and "Ask my Mac" for Siri. It also works on your own network with no web app at all.

1. Open `Phone/Perch.xcodeproj` in Xcode 26, pick your team, press Run.
2. Scan the same code.

`Perch-iPhone.ipa` in the [releases](https://github.com/saitec/perch/releases/latest) is the same app, unsigned, for people who sideload.

Next: [what to say](what-to-say.md).
