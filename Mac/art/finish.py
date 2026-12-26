# SPDX-License-Identifier: GPL-3.0-or-later
"""Turns the two renders into the icons and the installer's picture.
python finish.py <icon.png> <window.png> <repo>"""
import json, math, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

icon, window, repo = map(Path, sys.argv[1:4]); art = repo / "Mac/art"; art.mkdir(parents=True, exist_ok=True)
fonts = repo / "Sources/PerchUI/Fonts"; INK = "#0b0b0d"

# iPhone: the whole square, iOS rounds it.
flat = Image.open(icon).convert("RGB"); folder = repo / "Phone/App/Assets.xcassets/AppIcon.appiconset"; folder.mkdir(parents=True, exist_ok=True)
flat.save(folder / "icon.png"); info = {"info": {"author": "xcode", "version": 1}}
(folder.parent / "Contents.json").write_text(json.dumps(info, indent=2) + "\n")
(folder / "Contents.json").write_text(json.dumps({"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}], **info}, indent=2) + "\n")

# Mac: an 824 tile on 1024, with Apple's soft corners.
side, big, n = 824, 3296, 5; mask = Image.new("L", (big, big)); bend = lambda v: math.copysign(abs(v) ** (2 / n), v)
ImageDraw.Draw(mask).polygon([(big / 2 * (1 + bend(math.cos(t))), big / 2 * (1 + bend(math.sin(t)))) for t in (math.tau * i / 2000 for i in range(2000))], fill=255)
tile = Image.new("RGBA", (1024, 1024)); tile.paste(flat.resize((side, side), Image.LANCZOS), (100, 100), mask.resize((side, side), Image.LANCZOS))
tile.save(repo / "Mac/Perch.icns", sizes=[(s, s) for s in (16, 32, 64, 128, 256, 512, 1024)])
(repo / "docs/pictures").mkdir(parents=True, exist_ok=True); tile.resize((512, 512), Image.LANCZOS).save(repo / "docs/pictures/icon.png")

# The installer. Everything is drawn at twice its size.
lift = lambda v: min(255, round(v * 1.10)); p = Image.open(window).convert("RGB").point([lift(v) for v in range(256)] * 3); d = ImageDraw.Draw(p); face = lambda name, size: ImageFont.truetype(str(fonts / name), size * 2)
def caps(x, y, words, size, anchor="l", gap=0.18):
    f = face("SpaceGrotesk-Bold.ttf", size); step = [f.getlength(c) + size * 2 * gap for c in words]; x = x * 2 - {"l": 0, "m": (sum(step) - size * 2 * gap) / 2, "r": sum(step) - size * 2 * gap}[anchor]
    for c, s in zip(words, step): d.text((x, y * 2), c, font=f, fill=INK, anchor="ls"); x += s
caps(28, 27, "PERCH FOR MAC", 8); caps(692, 27, "DRAG TO INSTALL", 8, "r"); d.line((56, 74, 1384, 74), fill=INK, width=2)
d.text((54, 190), "Bring him home", font=face("Pacifico-Regular.ttf", 40), fill=INK, anchor="ls")
caps(28, 438, "BLOCKED?  PRIVACY & SECURITY, OPEN ANYWAY", 7)
p.save(art / "window@2x.png", optimize=True); p.resize((720, 456), Image.LANCZOS).save(art / "window.png", optimize=True)

# The name on its own, for the README.
name = Image.new("RGB", (1504, 640), "#efeef3"); d = ImageDraw.Draw(name)
d.text((752, 330), "Perch", font=face("Pacifico-Regular.ttf", 170), fill="black", anchor="mm"); d.line((48, 76, 1456, 76), fill=INK, width=2)
f = face("SpaceGrotesk-Bold.ttf", 8)
def tiny(x, words, right=False):
    step = [f.getlength(c) + 3 for c in words]; x -= sum(step) - 3 if right else 0
    for c, s in zip(words, step): d.text((x, 54), c, font=f, fill=INK, anchor="ls"); x += s
tiny(48, "YOUR MAC, FROM ITS NOTCH"); tiny(1456, "AND FROM YOUR PHONE", True); name.save(repo / "docs/pictures/name.png", optimize=True)
