# Whose work we use

[NOTICE](NOTICE) is the full, legal version. **It must travel with every copy of Perch.** This page is the short one.

| What | Whose | Terms |
|---|---|---|
| The starting point. `Sources/PerchMac/Door.swift` and `Sessions.swift` still come from it | [Openbar](https://github.com/wrr-studio/Openbar) | GPL-3.0-or-later |
| How you talk to it, and most of `Sources/PerchMac/Reach.swift` | [Atticus](https://github.com/saarthurr/atticus-mac) by SaarthurR | MIT |
| How clicks reach a window that isn't in front, by way of Atticus | [Cua Driver](https://github.com/trycua/cua) | MIT |
| The font | [Figtree](https://github.com/erikdkennedy/figtree) | SIL Open Font License 1.1, text in `Phone/App/Fonts` |
| The screens, touch and buttons of an ESP32 | [M5Unified](https://github.com/m5stack/M5Unified) and [M5GFX](https://github.com/m5stack/M5GFX) by M5Stack | MIT |
| Reading and writing messages on an ESP32 | [ArduinoJson](https://github.com/bblanchon/ArduinoJson) by Benoit Blanchon | MIT |
| What the ESP32's firmware stands on | [Arduino core](https://github.com/espressif/arduino-esp32) and ESP-IDF by Espressif | LGPL-2.1-or-later, Apache-2.0 |
| Writing to an ESP32 from the browser | [esptool-js](https://github.com/espressif/esptool-js) by Espressif | Apache-2.0, text beside it on the site |
| Which pins the round ESP32 boards use | [figOS](https://github.com/lcoutodemos/figOS) | Apache-2.0 |

Perch itself is GPL-3.0-or-later because Openbar is. That can't be changed to something more closed.

None of these projects endorse Perch. The bloom and the sky are drawn by code here, inspired by the glass icon of OpenAI's Skydive, and hold nothing of it.

One comparison with [Fasty](https://github.com/PixelpathStudio/fasty) (Apache 2.0) showed us what to ask about in terminals, that a yes should fit what it was given for, and that "stop" needs no model. We wrote those parts ourselves. No code of theirs is in here.

**Adding something?** Check that its licence can live inside the GPL, then add it to NOTICE and to this table in the same pull request.
