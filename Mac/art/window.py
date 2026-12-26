# SPDX-License-Identifier: GPL-3.0-or-later
"""The installer's window: a nest, seen from above. python window.py <picture> [width] [samples]"""
import math, os, sys
import bpy, numpy as np
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
out, wide, samples = (sys.argv[1:] + ["1440", "200"][len(sys.argv) - 2:])[:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
from bird import BLUE, CREAM, DEEP, hue, plain, plumage, quill
S = bpy.context.scene; R = np.random.default_rng(7); coat = plumage()
at = lambda x, y, z=0.0: np.array([(x - 360) / 100, (228 - y) / 100, z])


def hair(path, fat, colour, m):
    n, k = path.shape[:2]; h = bpy.data.hair_curves.new("hair"); h.add_curves([k] * n)
    h.attributes["position"].data.foreach_set("vector", path.astype(np.float32).ravel()); h.attributes.new("radius", "FLOAT", "POINT").data.foreach_set("value", fat.astype(np.float32).ravel())
    h.attributes.new("coat", "FLOAT_VECTOR", "CURVE").data.foreach_set("vector", np.clip(colour, 0, 1).astype(np.float32).ravel()); h.materials.append(m); S.collection.objects.link(bpy.data.objects.new("hair", h))


def light(at, size, power, tint=(1, 1, 1)):
    d = bpy.data.lights.new("l", "AREA"); d.size, d.energy, d.color = size, power, tint; o = bpy.data.objects.new("l", d); S.collection.objects.link(o); o.location = at; o.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler()


bpy.ops.mesh.primitive_plane_add(size=30); bpy.context.object.data.materials.append(plain("paper", hue("F7F6FB"), 0.9))

# The nest: thousands of twigs, each bent round the ring and laid over the last.
mid, ring = at(530, 268), 1.12
def twigs(n, fat, arc, spread, tall, browns, stray, k=14):
    a0 = R.uniform(0, math.tau, n); span = np.radians(R.uniform(*arc, n)) * R.choice([-1, 1], n); t = np.linspace(0, 1, k)
    a = a0[:, None] + span[:, None] * t; psi = R.uniform(0.05, 0.95, n) * math.pi; psi = psi[:, None] + R.normal(0, 0.55, n)[:, None] * (t - 0.5); depth = R.uniform(0.82, 1.0, n)[:, None]
    r = ring + spread * depth * np.cos(psi) + (R.normal(0, stray, n)[:, None] * (t - 0.5) ** 2 * 4) + np.cumsum(R.normal(0, 0.004, (n, k)), 1)
    z = 0.05 + tall * depth * np.clip(np.sin(psi), 0.02, 1) + np.cumsum(R.normal(0, 0.005, (n, k)), 1) + np.abs(R.normal(0, stray * 0.5, n))[:, None] * (t - 0.5) ** 2 * 4
    path = np.stack([mid[0] + r * np.cos(a), mid[1] + r * np.sin(a), np.maximum(z, 0.02)], -1)
    taper = R.uniform(*fat, n)[:, None] * (1 - 0.55 * np.abs(t - 0.4)); c = browns[R.integers(len(browns), size=n)] * R.uniform(0.7, 1.25, (n, 1)); hair(path, taper, c, coat)
B = lambda *c: np.array([hue(x) for x in c])
bpy.ops.mesh.primitive_torus_add(location=(*mid[:2], 0.12), major_radius=ring, minor_radius=0.17); bpy.context.object.data.materials.append(plain("dark", hue("2A1E16"), 1))
twigs(900, (0.012, 0.022), (30, 85), 0.27, 0.40, B("5B4030", "7A5A40", "46332A", "8C6B4C"), 0.05)
twigs(2600, (0.004, 0.009), (30, 110), 0.29, 0.44, B("A98A5E", "C6A877", "8C6E4A", "6B4F38", "D9C296"), 0.05)
twigs(130, (0.006, 0.013), (22, 50), 0.33, 0.46, B("6B4F38", "B0905F", "4B372B"), 0.17)
# Lined with down.
n = 60000; a, r = R.uniform(0, math.tau, n), 1.02 * np.sqrt(R.random(n)); root = np.stack([mid[0] + r * np.cos(a), mid[1] + r * np.sin(a), 0.03 + 0.16 * (r / 1.02) ** 4], -1)
swirl = a + math.pi / 2 + R.normal(0, 0.7, n) + 0.8 * np.sin(root[:, 0] * 5) * np.cos(root[:, 1] * 4); long = R.uniform(0.10, 0.24, n); t = np.linspace(0, 1, 6)
path = root[:, None] + np.stack([np.cos(swirl)[:, None] * t, np.sin(swirl)[:, None] * t, 0.32 * np.sin(t * 2.4)[None].repeat(n, 0)], -1) * long[:, None, None]
hair(path, np.tile(0.0038 * (1 - 0.6 * t), (n, 1)), CREAM * R.uniform(0.86, 1.05, (n, 1)), coat)


def feather(x, y, turn, long, wide, colour, tip):
    d = np.array([math.cos(math.radians(turn)), math.sin(math.radians(turn)), 0.0]); p = at(x, y, 0.07)
    for i in range(3): quill(p + d * 0.05 * i + [0, 0, 0.004 * i], d, np.array([0, 0, 1.0]), long, wide, colour, tip, coat, 60 + i, 0.28)
    hair(np.array([[p - d * 0.22, p - d * 0.1, p + d * long * 0.5, p + d * long * 0.96]]), np.array([[0.012, 0.012, 0.008, 0.002]]), CREAM[None], coat)
feather(62, 398, 32, 0.98, 0.16, DEEP, BLUE)

# One brush stroke, thick and thin, once around and home.
def smooth(p, steps=16):
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]; o = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for i in range(steps): t = i / steps; o.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return o + [p[-2]]
def stroke(points, fat, m):
    p = smooth([at(*q[:2], q[2]) for q in points]); c = bpy.data.curves.new("stroke", "CURVE"); c.dimensions = "3D"; c.bevel_depth = 1; c.bevel_resolution = 12; s = c.splines.new("POLY"); s.points.add(len(p) - 1)
    for i, (w, q) in enumerate(zip(s.points, p)):
        w.co = (*q, 1); d = p[min(i + 1, len(p) - 1)] - p[max(i - 1, 0)]; slant = abs(math.sin(math.atan2(d[1], d[0]) - math.radians(20))); w.radius = fat * (0.62 + 0.5 * slant)
        if i in (0, len(p) - 1): bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=w.radius, location=q); bpy.ops.object.shade_smooth(); bpy.context.object.data.materials.append(m)
    c.materials.append(m); S.collection.objects.link(bpy.data.objects.new("stroke", c))
ink = plain("ink", (0.002, 0.002, 0.003), 0.2, 0.25); ink.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.2
stroke([(252, 272, 0.10), (286, 264, 0.12), (318, 234, 0.16), (324, 200, 0.22), (304, 186, 0.27), (287, 204, 0.31), (300, 238, 0.33), (336, 260, 0.28), (374, 262, 0.20)], 0.066, ink)
stroke([(355, 243, 0.20), (367, 251, 0.20), (376, 262, 0.20), (366, 272, 0.20), (354, 280, 0.20)], 0.066, ink)

light((-6, 6.5, 6.5), 1.8, 900, (1, 0.97, 0.92)); light((7, -2, 6), 4, 160, (0.92, 0.95, 1))
w = bpy.data.worlds.new("w"); S.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.97, 0.97, 1, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.62
c = bpy.data.cameras.new("c"); c.type = "ORTHO"; c.ortho_scale = 7.2; o = bpy.data.objects.new("c", c); S.collection.objects.link(o); o.location = (0, 0, 20); S.camera = o
S.render.engine = "CYCLES"; S.cycles.samples = int(samples); S.cycles.use_denoising = True; S.cycles_curves.shape = "THICK"
S.view_settings.view_transform = "AgX"; S.view_settings.exposure = 0.42; S.view_settings.look = "AgX - Medium High Contrast"
S.render.resolution_x, S.render.resolution_y = int(wide), int(wide) * 912 // 1440; S.render.filepath = os.path.abspath(out); bpy.ops.render.render(write_still=True)
