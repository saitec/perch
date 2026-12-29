#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Packs Figtree and the bloom into src/art.bin, the only pictures the firmware
has. Letters are four bits deep, so they stay smooth on a small screen.
`python3 ESP32/art.py bloom.png` with a 176 x 176 picture of Web/public/bloom.js."""
import struct, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

here = Path(__file__).parent
face = here.parent / "Phone/App/Fonts/Figtree-SemiBold.ttf"
latin = [*range(0x20, 0x7F), *range(0xA1, 0x180), *map(ord, "–—‘’“”„•…€™←↑→↓−×")]
short = [c for c in latin if c < 0x100 or c > 0x17F]


def pack(size, letters):
    font = ImageFont.truetype(str(face), size)
    rise, fall = font.getmetrics()
    nothing = font.getmask("\uffff").getbbox(), bytes(font.getmask("\uffff"))
    table, dots = b"", b""
    for code in sorted(set(letters)):
        mask = font.getmask(chr(code))
        # A letter the font doesn't have stays out, so nobody reads a box as a word.
        if code != 0x20 and (mask.getbbox(), bytes(mask)) == nothing: continue
        box = font.getbbox(chr(code)) if code != 0x20 else (0, 0, 0, 0)
        left, top, right, bottom = box
        wide, tall = right - left, bottom - top
        picture = Image.new("L", (max(wide, 1), max(tall, 1)))
        if wide and tall: ImageDraw.Draw(picture).text((-left, -top), chr(code), 255, font)
        values = [min(15, (v + 8) // 17) for v in picture.getdata()] if wide and tall else []
        if len(values) % 2: values.append(0)
        table += struct.pack("<IIbbBBBx", code, len(dots), left, top, wide, tall, round(font.getlength(chr(code))))[:16].ljust(16, b"\0")
        dots += bytes(a << 4 | b for a, b in zip(values[::2], values[1::2]))
    return struct.pack("<HHHH", size, rise + fall, len(table) // 16, rise) + struct.pack("<I", len(dots)) + table + dots.ljust((len(dots) + 3) // 4 * 4, b"\0")


fonts = [pack(14, latin), pack(18, latin), pack(24, latin), pack(34, short), pack(52, short)]
bloom = Image.open(sys.argv[1]).convert("RGBA").resize((160, 160), Image.LANCZOS)
out = b"PRCH" + struct.pack("<HH", len(fonts), bloom.width) + b"".join(fonts) + bloom.tobytes()
(here / "src/art.bin").write_bytes(out)
print(f"src/art.bin, {len(out) // 1024} KB")
