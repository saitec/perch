# SPDX-License-Identifier: GPL-3.0-or-later
"""The bloom: four petals of glass around an arrow that points at the notch.
`python Mac/art/bloom.py` draws the icons, the installer and the banner. The apps
and the web draw the same shape live (Bloom.swift, bloom.js).
Needs numpy, scipy and pillow."""
import json, math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter as blur

REPO = Path(__file__).resolve().parents[2]
S = 2048
_y, _x = np.mgrid[0:S, 0:S].astype(np.float32) / S


# Shapes, as distances: below zero is inside

def petals(size=.418, count=4, sharp=12):
    """How far out the edge is, one way after another: four round petals, melted together."""
    dx, dy = _x - .5, _y - .5
    way = np.arctan2(dy, dx)
    edge = sum(np.maximum(np.cos(way - math.pi / 4 - math.tau * i / count), 0) ** sharp for i in range(count)) ** (1 / sharp) * size
    d = np.hypot(dx, dy) - edge
    gy, gx = np.gradient(d * S)
    return d / np.maximum(np.hypot(gx, gy), 1)
def arrow(size=.212, r=.036):
    points = [(.5 + a * size, .503 + b * size) for a, b in ((0, -.56), (.52, .46), (0, .20), (-.52, .46))]
    far, sign = np.full((S, S), 1e9, np.float32), np.ones((S, S), np.float32)
    for i, (ax, ay) in enumerate(points):
        bx, by = points[i - 1]
        ex, ey, wx, wy = bx - ax, by - ay, _x - ax, _y - ay
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1)
        far = np.minimum(far, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
        one, two, three = _y >= ay, _y < by, ex * wy > ey * wx
        sign = np.where((one & two & three) | (~one & ~two & ~three), -sign, sign)
    return sign * np.sqrt(far) - r


# Light

def ink(h): return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255
def mix(a, b, t): return a + (b - a) * np.asarray(t)[..., None]
def smooth(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def cover(d): return np.clip(.5 - d * S, 0, 1)
def inside(d): return np.where(d < 0, distance_transform_edt(d < 0) / S, 0).astype(np.float32)
def ramp(stops, t):
    at, inks = [k for k, _ in stops], np.stack([ink(c) for _, c in stops])
    return np.stack([np.interp(t, at, inks[:, i]) for i in range(3)], -1).astype(np.float32)
def normals(d, r, soft):
    q = np.clip(-d / r, 0, 1)
    gy, gx = np.gradient(blur(np.sqrt(np.clip(1 - (1 - q) ** 2, 0, 1)) * r, soft * S) * S)
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)
WHITE = np.ones(3, np.float32)

def bloom():
    """Its colours, its cover, and the blue light that falls through it."""
    body, glyph = petals(), arrow()
    a, deep = cover(body), inside(body)
    # Cyan where the light comes in, azure, then indigo low down.
    c = ramp([(.18, '#7deaff'), (.40, '#45d3fb'), (.56, '#2ea5f7'), (.70, '#3b7df2'), (.84, '#5b6ef5')], (_x - .5) * -.22 + _y)
    c = mix(c, ink('#4b57ee'), .65 * np.exp(-((_x - .54) ** 2 + (_y - .72) ** 2) / .012))
    c = mix(c, ink('#5fe6ff'), .60 * np.exp(-((_x - .62) ** 2 + (_y - .36) ** 2) / .020))
    # Soft white walls, and a fine blue line where they end.
    wall = blur(deep, .007 * S)
    c = mix(c, ink('#b9f5ff'), .80 * np.exp(-(wall / .090) ** 1.8))
    c = mix(c, WHITE, .96 * np.exp(-(wall / .049) ** 2.4))
    n = normals(body, .09, .004)
    c = mix(c, ink('#a9b9f0'), .50 * np.clip(n[..., 0] * .4 + n[..., 1] * .9, 0, 1) * np.exp(-deep / .022))
    c = mix(c, ink('#5f8be0'), .75 * np.exp(-((deep - .0015) / .0022) ** 2))
    m = cover(glyph)
    c = mix(c, ink('#0a55d8'), .40 * blur(np.roll(m, int(.012 * S), 0), .022 * S))
    c = mix(c, ramp([(0, '#0a5a78'), (.4, '#043a74'), (.75, '#030a62'), (1, '#02003c')], np.clip((_y - .37) / .27, 0, 1)), m)
    return c, a, blur(np.roll(a, int(.03 * S), 0), .03 * S) * .34, blur(np.roll(a, int(.01 * S), 0), .008 * S) * .25

def onto(back, mark):
    c, a, far, close = mark
    return mix(mix(mix(back, ink('#2f6fe0'), far), ink('#1b49b8'), close), c, a)
def pearl():
    t = (_x + _y) / 2
    back = ramp([(0, '#f3f6ff'), (.35, '#e9f5ff'), (.7, '#e3e9f8'), (1, '#dcd9f4')], t)
    return mix(back, ink('#dff8ff'), .8 * np.exp(-((_x - .85) ** 2 + (_y - .15) ** 2) / .12))
def picture(c, a=None):
    v = np.dstack([c, a]) if a is not None else c
    return Image.fromarray((np.clip(v, 0, 1) * 255 + .5).astype(np.uint8))

def sky(w, h):
    """Deep above, bright below, with a few soft clouds."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32); x, y, wide = x / w, y / h, w / h
    c = ramp([(0, '#2f80f0'), (.45, '#3fa9f8'), (.8, '#58d0ff'), (1, '#74ecff')], np.clip(y * .92 + (x - .5) * -.22 + .04, 0, 1))
    c = mix(c, ink('#6b78f6'), .55 * np.exp(-(((x - .98) * wide / .8) ** 2 + ((y - .05) / .6) ** 2)))
    for cx, cy, r, s in ((.02, 1.02, .34, .85), (.17, 1.10, .30, .85), (.88, 1.06, .36, .8), (1.02, .92, .26, .75), (.70, 1.16, .26, .7), (.40, 1.20, .28, .6)):
        far = np.hypot((x - cx) * wide, y - cy)
        c = mix(c, WHITE, s * smooth(r, r * .25, far))
    return c


# Pictures

def face(name, size): return ImageFont.truetype(str(REPO / f'Phone/App/Fonts/Figtree-{name}.ttf'), size)
def shelf(path, text): path.parent.mkdir(parents=True, exist_ok=True); path.write_text(text)

def main():
    mark = bloom()
    c, a, far, close = mark
    app, art, shots, web = REPO / 'Phone/App/Assets.xcassets', REPO / 'Mac/art', REPO / 'docs/pictures', REPO / 'Web/public'
    note = {'info': {'author': 'xcode', 'version': 1}}

    flat = picture(onto(pearl(), mark)).resize((1024, 1024), Image.LANCZOS)
    (app / 'AppIcon.appiconset').mkdir(parents=True, exist_ok=True); flat.save(app / 'AppIcon.appiconset/icon.png')
    shelf(app / 'AppIcon.appiconset/Contents.json', json.dumps({'images': [{'filename': 'icon.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}], **note}, indent=2) + '\n')
    for name, size in (('icon-512.png', 512), ('icon-180.png', 180)): flat.resize((size, size), Image.LANCZOS).save(web / name, optimize=True)

    # Mac: an 824 tile on 1024, with Apple's soft corners and a light edge.
    side, big = 824, 3296
    mask, bend = Image.new('L', (big, big)), lambda v: math.copysign(abs(v) ** .4, v)
    ImageDraw.Draw(mask).polygon([(big / 2 * (1 + bend(math.cos(t))), big / 2 * (1 + bend(math.sin(t)))) for t in (math.tau * i / 2000 for i in range(2000))], fill=255)
    mask = mask.resize((side, side), Image.LANCZOS)
    m = np.asarray(mask, np.float32) / 255
    rim = np.clip(m - blur(m, 7), 0, 1) * 1.6
    tile = np.asarray(flat.resize((side, side), Image.LANCZOS), np.float32) / 255
    tile = mix(tile, WHITE, np.clip(rim, 0, 1))
    full, lid = np.zeros((1024, 1024, 3), np.float32), np.zeros((1024, 1024), np.float32)
    full[100:924, 100:924], lid[100:924, 100:924] = tile, m
    fall = blur(np.roll(lid, 10, 0), 12) * .28
    alpha = lid + fall * (1 - lid)
    colour = mix(np.broadcast_to(ink('#1d3f86'), full.shape), full, np.where(alpha > 0, lid / np.maximum(alpha, 1e-6), 0))
    mac = picture(colour, alpha)
    mac.save(REPO / 'Mac/Perch.icns', sizes=[(s, s) for s in (16, 32, 64, 128, 256, 512, 1024)])
    mac.resize((512, 512), Image.LANCZOS).save(shots / 'icon.png', optimize=True)

    # On its own, with only its shadow.
    shade = 1 - (1 - far) * (1 - close); alone = a + shade * (1 - a)
    free = picture(mix(np.broadcast_to(ink('#2560cf'), c.shape), c, np.where(alone > 0, a / np.maximum(alone, 1e-6), 0)), alone)

    # The installer, at twice its size. A soft cloud waits under Applications.
    w, h = 1440, 912
    back = sky(w, h); y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    for dx, dy, r in ((0, 26, 128), (-104, 52, 92), (104, 48, 98), (-44, 92, 96), (54, 96, 92)):
        back = mix(back, WHITE, .80 * smooth(r * 1.12, r * .35, np.hypot(x - 1060 - dx, y - 504 - dy)))
    p = picture(back); d = ImageDraw.Draw(p, 'RGBA')
    d.text((w / 2, 128), 'Perch', font=face('SemiBold', 120), fill='white', anchor='mm')
    for i in range(6): r = 6 + i * 1.2; cx = 590 + i * 46; cy = 512 - math.sin(math.pi * (i + 1) / 7) * 46; d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 90 + i * 30))
    d.text((w / 2, 846), 'Blocked?  Privacy & Security, Open Anyway', font=face('Medium', 25), fill=(8, 42, 110, 215), anchor='mm')
    p.save(art / 'window@2x.png', optimize=True); p.resize((720, 456), Image.LANCZOS).save(art / 'window.png', optimize=True)

    for name, (w, h), size, word in (('name.png', (1600, 760), 620, 250), ('share.png', (1200, 630), 500, 190)):
        p = picture(sky(w, h)).convert('RGBA'); f = face('SemiBold', word)
        long = size * .78 + f.getlength('Perch') + 24; left = (w - long) / 2
        p.alpha_composite(free.resize((size, size), Image.LANCZOS), (int(left - size * .11), (h - size) // 2))
        ImageDraw.Draw(p).text((left + size * .78 + 24, h / 2 - 4), 'Perch', font=f, fill='white', anchor='lm')
        p.convert('RGB').save((shots if name == 'name.png' else web) / name, optimize=True)

if __name__ == '__main__': main()
