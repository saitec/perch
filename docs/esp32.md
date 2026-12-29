# Your Mac on an ESP32

Hold it, say it, let go. Your Mac does it.

<img src="film/esp32.webp" width="360" alt="A round screen: hold to talk, your words appear, it works, it asks, gray fills the screen while you hold for a yes, and it's sent">

An ESP32 is a small computer with Wi-Fi for a few dollars. Round ones with a screen are becoming little desk companions. With Perch on it, the whole thing is one button for your Mac.

> **It hasn't run on a real board yet.** The firmware runs in Espressif's emulator, where a browser on the real setup page puts it on an empty chip, tells it the Wi-Fi and introduces it to a Mac. Real screens, touch and Wi-Fi can't be tried there. If you have a board, [tell us](https://github.com/saitec/perch/issues) what it does.

## One click

You need a cable that carries data, and Chrome or Edge on the Mac.

1. In Perch: Settings, Devices, **ESP32**. A page opens.
2. Plug the board in, press **Connect**, and pick it.
3. Pick your Wi-Fi and type its password. It has to be 2.4 GHz, which is all these chips can hear.

That's all. The page finds out which chip it is, puts Perch on it, and introduces it to your Mac. On a board with an S3 it may ask which one you have.

Later, to change the Wi-Fi's password or the Mac, do the same again. What's installed already isn't installed twice.

## Which ones

<img src="pictures/esp32-kinds.png" alt="The same firmware on a round, a wide, a tall and a small round screen">

| | Chip | Screen | Button |
|---|---|---|---|
| **Waveshare 1.75** and **1.75C** AMOLED | S3 | Round, 466 | The screen, or BOOT |
| **CrowPanel 1.28** by Elecrow | S3 | Round, 240 | The screen, or its own button |
| **M5Stack** (Core, CoreS3, Stick, Dial, Atom and more) | ESP32, S3, C3, C6 | Found by itself | The screen, or its big button |
| **Any plain board** | ESP32, S3, C3, C6 | None: its lamp | BOOT |

It needs 4 MB of memory for programs, which nearly all have. A board with a screen that isn't in the list works as a plain one. The ESP8266, S2, H2 and P4 don't work.

## What you do

| | |
|---|---|
| **Hold** | Talk. Your words appear as your Mac hears them. Let go, and it starts |
| **Hold, while it works** | Stops the job |
| **Hold, when it asks** | Yes. Gray spreads until the screen is full, so a bump can't |
| **Tap** | No, or put the result away |

<img src="pictures/esp32.png" alt="Six moments: hold to talk, your words, working, a question, gray spreading while you hold, done">

It says yes only to a question that fits on its screen, every word of it. A longer one says **Look at your Mac**, and only a no works from there. A board without a screen can never say yes.

## Who listens

**Your Mac does, with its own microphone.** The board only says when. So it's a button for the room your Mac is in: a desk, a bedside, a kitchen. You hear a small sound when it starts, and see it in the notch. After a minute it ends by itself, and if the line drops, what you said is thrown away. While your Mac is locked it doesn't listen at all.

Away from home, use your [phone, glasses or Charm](start.md#phone-glasses-charm-esp32).

## Who can see what

- What travels between the board and your Mac is sealed, and the meeting place can't read it. [How](protocol.md)
- The board gets very little: the last result, the question on its screen, and your words while you hold it. It can talk, stop, and say yes or no. It can't type, click, see your screen or ask anything in words of its own, not even with somebody else's firmware on it: [your Mac hangs up](../SECURITY.md#breaking-in).
- The setup page gets the Mac's invitation behind the `#`, which browsers never send anywhere, and takes it out of the address at once. Your Wi-Fi's password goes over the cable and nowhere else.
- **Whoever holds the board can read it.** These chips keep your Wi-Fi's password and the board's key where a cable can get at them. Lost it, or giving it away? Settings, Devices, the bin beside it. That ends it at once.

## Something's wrong

| | |
|---|---|
| Your board isn't in the list | Many cables only charge. Try another one |
| **Hold BOOT, try again** | Hold the BOOT button while you plug it in, then press Again |
| **Plug me in**, on the board | It's no longer among your Mac's devices, or has no Wi-Fi. Start again from Settings, Devices |
| The screen stays dark | Do it again and pick another board. **Another one** makes it a plain button |

## Build it yourself

```bash
pip install platformio
node ESP32/build.mjs                  # ESP32/out: every chip, and the list the page reads
(cd Web && npm install) && node Site/build.mjs
node ESP32/check.mjs                  # its parts, its pictures, its line to a pretend Mac
```

With [Espressif's emulator](https://github.com/espressif/qemu/releases):

```bash
node ESP32/build.mjs test pio emulator && node Site/build.mjs
node ESP32/emulate.mjs path/to/qemu-system-xtensa    # the firmware, a whole day
node ESP32/setup.mjs path/to/qemu-system-xtensa      # the one click, from an empty chip
```

A new board is a few lines in [`board.cpp`](../ESP32/src/board.cpp), and a name in [`setup.js`](../Site/esp32/setup.js).

## Where this comes from

[figOS](https://github.com/lcoutodemos/figOS), an open system for round ESP32-S3 screens, gave the idea and showed which pins those boards use. Perch is a firmware of its own: it replaces what's on the board. Screens and buttons are [M5Unified](https://github.com/m5stack/M5Unified)'s work, and the page writes with [esptool-js](https://github.com/espressif/esptool-js), Espressif's own.
