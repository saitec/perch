# SPDX-License-Identifier: GPL-3.0-or-later
"""python icon.py <picture> [size] [samples] [feathers 0..1] [alone]   `alone` leaves the paper out."""
import math, sys, os
import bpy, numpy as np
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
out, size, samples, dense = (sys.argv[1:] + ["1024", "200", "1"][len(sys.argv) - 2:])[:4]; alone = "alone" in sys.argv
bpy.ops.wm.read_factory_settings(use_empty=True)
from bird import bird, hue, mesh, plain
S = bpy.context.scene

def light(at, aim, x, y, power, tint=(1, 1, 1), shine=True):
    d = bpy.data.lights.new("l", "AREA"); d.shape = "RECTANGLE"; d.size, d.size_y, d.energy, d.color = x, y, power, tint
    o = bpy.data.objects.new("l", d); S.collection.objects.link(o); o.location = at; o.visible_glossy = shine; o.rotation_euler = (Vector(aim) - Vector(at)).to_track_quat("-Z", "Y").to_euler()

def pill(at, wide, tall, deep, m):
    c = bpy.data.curves.new("pill", "CURVE"); c.dimensions = "2D"; c.fill_mode = "BOTH"; r = tall / 2; e = 0.035
    s = c.splines.new("POLY"); pts = [(sx * (wide / 2 - r) + (r - e) * math.cos(a), (r - e) * math.sin(a)) for sx, a0 in ((1, -90), (-1, 90)) for a in (math.radians(a0 + 180 * i / 64) for i in range(65))]
    s.points.add(len(pts) - 1); s.use_cyclic_u = True
    for p, q in zip(s.points, pts): p.co = (*q, 0, 1)
    c.extrude = deep / 2 - e; c.bevel_depth = e; c.bevel_resolution = 8; c.materials.append(m); o = bpy.data.objects.new("pill", c); S.collection.objects.link(o); o.location = at; o.rotation_euler = (math.pi / 2, 0, 0)

b = bird(float(dense)); b.rotation_euler = (0, 0, math.radians(-58)); b.location = (0.04, 0, 0)
pill((0, 0, -0.935), 2.3, 0.42, 0.62, plain("glass", (0.002, 0.002, 0.003), 0.14, 0.25))
# Seamless paper.
pts = [(-9, y, z) for y, z in [(-9, -2.6), (2.0, -2.6)] + [(2.0 + 2 * math.sin(a), -0.6 - 2 * math.cos(a)) for a in np.linspace(0, math.pi / 2, 24)] + [(4, 9)]]; n = len(pts)
paper = mesh("paper", pts + [(9, y, z) for _, y, z in pts], [(i, i + n, i + n + 1, i + 1) for i in range(n - 1)], plain("paper", hue("F7F6FB"), 0.85))
light((-3.2, -3.4, 4.2), (0, 0, 0.1), 2.4, 2.4, 330, (1, 0.96, 0.90)); light((3.6, 1.4, 2.6), (0, 0, 0.2), 0.9, 3.0, 230, (0.93, 0.96, 1)); light((2.6, -4.2, 0.4), (0, 0, 0), 2.6, 2.6, 60, shine=False); light((0, 1.0, 6), (0, 4, 0), 7, 2, 420)
w = bpy.data.worlds.new("w"); S.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.97, 0.97, 1, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.62
c = bpy.data.cameras.new("c"); c.lens = 85; o = bpy.data.objects.new("c", c); S.collection.objects.link(o); o.location = (0, -6.7, 0.5); o.rotation_euler = (Vector((0.02, 0, -0.02)) - o.location).to_track_quat("-Z", "Y").to_euler(); S.camera = o
c.dof.use_dof = True; c.dof.focus_distance = 6.15; c.dof.aperture_fstop = 2.0
S.objects["pill"].data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.18
if alone: paper.visible_camera = False; S.render.film_transparent = True
S.render.engine = "CYCLES"; S.cycles.samples = int(samples); S.cycles.use_denoising = True; S.cycles.adaptive_threshold = 0.02
S.cycles_curves.shape = "RIBBONS"
S.view_settings.view_transform = "AgX"; S.view_settings.exposure = 0.22; S.view_settings.look = "AgX - Medium High Contrast"
S.render.resolution_x = S.render.resolution_y = int(size); S.render.filepath = os.path.abspath(out); bpy.ops.render.render(write_still=True)
