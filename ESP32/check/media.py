#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The pictures of an ESP32 in the guides and on the site, from the firmware's own drawing.
`node ESP32/check.mjs` first, then `python3 ESP32/check/media.py`. Needs Pillow."""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

root = Path(__file__).resolve().parents[2]
shots, docs = root / "build/esp32/pictures", root / "docs"

def smooth(size, draw):
    big = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    draw(ImageDraw.Draw(big), 4)
    return big.resize(size, Image.LANCZOS)

def body(size, corner, screen, rim):
    """A screen in a black body, on nothing."""
    whole = Image.new("RGBA", size, (0, 0, 0, 0))
    shape = smooth(size, lambda pen, k: pen.rounded_rectangle((0, 0, size[0] * k - 1, size[1] * k - 1), corner * k, fill=255))
    shade = Image.linear_gradient("L").resize(size)
    whole.paste(Image.composite(Image.new("RGB", size, "#101116"), Image.new("RGB", size, "#3a3d47"), shade), (0, 0), shape)
    inner = (size[0] - rim * 2, size[1] - rim * 2)
    face = screen.convert("RGB").resize(inner, Image.LANCZOS)
    whole.paste(face, (rim, rim), smooth(inner, lambda pen, k: pen.rounded_rectangle((0, 0, inner[0] * k - 1, inner[1] * k - 1), max(corner - rim, 10) * k, fill=255)))
    return whole

def put(page, thing, x, y):
    shadow = Image.new("RGBA", page.size, (0, 0, 0, 0))
    shadow.paste((4, 16, 79, 60), (x, y + 18), thing.getchannel("A"))
    page.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(22)))
    page.alpha_composite(thing, (x, y))

# Six moments on a round one.
page = Image.new("RGBA", (1600, 1080), "#faf9f6")
for at, look in enumerate(["ready", "listening", "working", "asking", "holding", "done"]):
    put(page, body((430, 430), 215, Image.open(shots / f"round466-{look}.ppm"), 18), 95 + at % 3 * 490, 75 + at // 3 * 490)
page.convert("RGB").save(docs / "pictures/esp32.png", optimize=True)

# The same firmware on whatever is lying around.
page = Image.new("RGBA", (1600, 560), "#faf9f6")
x = 90
for kind, look, size, corner in [("round466", "working", (430, 430), 215), ("wide320", "asking", (456, 348), 26), ("tall135", "done", (206, 356), 24), ("round240", "ready", (214, 214), 107)]:
    put(page, body(size, corner, Image.open(shots / f"{kind}-{look}.ppm"), 14), x, (540 - size[1]) // 2)
    x += size[0] + 38
page.convert("RGB").save(docs / "pictures/esp32-kinds.png", optimize=True)

# A whole job.
raw = subprocess.run([root / "build/esp32/pictures.run", root / "ESP32/src/art.bin", "film"], stdout=subprocess.PIPE, check=True).stdout
one = 466 * 466 * 3
frames = [body((420, 420), 210, Image.frombytes("RGB", (466, 466), raw[at:at + one]), 17) for at in range(0, len(raw), one)]
frames[0].save(docs / "film/esp32.webp", save_all=True, append_images=frames[1:], duration=50, loop=0, quality=72, method=4)
print(len(frames), "pictures")
