#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""All the pictures on one page: `python3 ESP32/check/sheet.py folder out.png`"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

folder, looks = Path(sys.argv[1]), ["new", "ready", "listening", "working", "asking", "holding", "toolong", "done"]
kinds = ["round466", "round240", "wide320", "tall135", "small128"]
page = Image.new("RGB", (len(looks) * 340 + 20, sum(Image.open(folder / f"{k}-new.ppm").height for k in kinds if k != "round466") + 330 + 20 * 6), "#faf9f6")
top = 20
for kind in kinds:
    tall = 0
    for at, look in enumerate(looks):
        one = Image.open(folder / f"{kind}-{look}.ppm")
        if one.width > 320: one = one.resize((320, 320), Image.LANCZOS)
        mask = Image.new("L", (one.width * 4, one.height * 4), 0)
        pen = ImageDraw.Draw(mask)
        (pen.ellipse if kind.startswith("round") else lambda box, fill: pen.rounded_rectangle(box, 40, fill))((0, 0, one.width * 4 - 1, one.height * 4 - 1), fill=255)
        page.paste(one, (20 + at * 340, top), mask.resize(one.size, Image.LANCZOS))
        tall = one.height
    top += tall + 20
page.save(sys.argv[2])
