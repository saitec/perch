# SPDX-License-Identifier: GPL-3.0-or-later
"""Perch himself: sculpted, then given a few hundred thousand feathers."""
import math
import bpy
import numpy as np
from mathutils import Matrix, Vector
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes


def hue(code):
    c = np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return np.where(c > 0.04, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)


BLUE, DEEP, FIRE, CREAM = hue("3F6FA8"), hue("22385E"), hue("E8702A"), hue("FBF1E1")


def egg(p, at, size, tip=0.0, yaw=0.0):
    """Distance to an ellipsoid, nose tipped up by `tip` degrees."""
    q = p - np.array(at); a, b = math.radians(tip), math.radians(yaw)
    x, y = q[..., 0] * math.cos(b) + q[..., 1] * math.sin(b), -q[..., 0] * math.sin(b) + q[..., 1] * math.cos(b)
    z = q[..., 2]; x, z = x * math.cos(a) + z * math.sin(a), -x * math.sin(a) + z * math.cos(a)
    q = np.stack([x, y, z], -1); s = np.array(size); k = np.linalg.norm(q / s, axis=-1); g = np.linalg.norm(q / s ** 2, axis=-1)
    return k * (k - 1) / np.maximum(g, 1e-6)


def join(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)


EYE = Vector((0.560, 0.250, 0.675))


def trunk(p):
    d = egg(p, (0.02, 0, 0.0), (0.66, 0.565, 0.56), 34)
    d = join(d, egg(p, (0.27, 0, 0.60), (0.41, 0.395, 0.375)), 0.26)
    return join(d, egg(p, (-0.52, 0, -0.27), (0.42, 0.24, 0.18), 32), 0.22)


def wing(p, side): return egg(p, (-0.24, side * 0.49, -0.02), (0.64, 0.105, 0.27), 33, side * 9)


def skin(field, low, high, step=0.018):
    axes = [np.arange(a, b, step) for a, b in zip(low, high)]
    v, f, _, _ = marching_cubes(field(np.stack(np.meshgrid(*axes, indexing="ij"), -1)), 0, spacing=(step,) * 3)
    v = v + np.array(low); mid = v[f].mean(1); n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-12
    return v, f if (field(mid + n * step) > field(mid - n * step)).mean() > 0.5 else f[:, ::-1]


def noise(seed, n=40, soft=2.2):
    g = gaussian_filter(np.random.default_rng(seed).normal(size=(n,) * 3), soft, mode="wrap"); g /= g.std()
    return lambda p, scale: g[tuple(np.moveaxis((p * scale).astype(int) % n, -1, 0))]


def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def coat(p, onwing):
    """What colour the feather rooted at p is."""
    w = noise(3)(p + 5, 14)[:, None] * 0.03
    breast = np.linalg.norm((p - np.array([0.62, 0, 0.30])) / np.array([0.60, 0.62, 0.62]), axis=-1)[:, None]
    c = BLUE * (1 - 0.35 * step(0.0, 0.7, -p[:, :1])) + 0
    belly = step(0.10, -0.14, p[:, 2:3] - 0.30 * p[:, :1] + w)
    c = c * (1 - belly) + CREAM * belly
    front = step(1.04, 0.90, breast + w * 1.2); c = c * (1 - front) + FIRE * front
    if onwing: c = BLUE * (1 - onwing[0]) + DEEP * onwing[0]
    return c


def strands(name, root, normal, colour, long, lift, comb, material, thick=0.0042, seed=1, clump=0.5):
    """Feathers as fine hair, combed back and drawn into little tufts."""
    r = np.random.default_rng(seed); n, k = len(root), 7
    side = comb - (comb * normal).sum(-1, keepdims=True) * normal; side /= np.linalg.norm(side, axis=-1, keepdims=True) + 1e-9
    side = side + r.normal(size=(n, 3)) * 0.16; t = np.linspace(0, 1, k)[None, :, None]
    long = long[:, None, None] * r.uniform(0.75, 1.15, (n, 1, 1))
    body = root[:, None] + long * (side[:, None] * t + normal[:, None] * lift * (t - 0.62 * t ** 2.2))
    heads = r.choice(n, max(n // 34, 1), replace=False); _, near = cKDTree(root[heads]).query(root); lead = heads[near]
    body = body + (body[lead] - body) * (clump * t ** 1.6)
    h = bpy.data.hair_curves.new(name); h.add_curves([k] * n)
    h.attributes["position"].data.foreach_set("vector", body.astype(np.float32).ravel())
    fat = np.tile(thick * (1 - 0.82 * np.linspace(0, 1, k) ** 1.5), n)
    h.attributes.new("radius", "FLOAT", "POINT").data.foreach_set("value", fat.astype(np.float32))
    shade = colour * r.uniform(0.80, 1.16, (n, 1)) * r.uniform(0.88, 1.1, (len(heads), 1))[near]
    h.attributes.new("coat", "FLOAT_VECTOR", "CURVE").data.foreach_set("vector", np.clip(shade, 0, 1).astype(np.float32).ravel())
    h.materials.append(material); o = bpy.data.objects.new(name, h); bpy.context.scene.collection.objects.link(o); return o


def plumage():
    m = bpy.data.materials.new("plumage"); m.use_nodes = True; n, l = m.node_tree.nodes, m.node_tree.links; b = n["Principled BSDF"]
    a = n.new("ShaderNodeAttribute"); a.attribute_name = "coat"; l.new(a.outputs["Vector"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.62; b.inputs["Specular IOR Level"].default_value = 0.22; b.inputs["Sheen Weight"].default_value = 0.25
    return m


def plain(name, colour, rough, coatv=0.0, sub=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1); b.inputs["Roughness"].default_value = rough; b.inputs["Coat Weight"].default_value = coatv; b.inputs["Coat Roughness"].default_value = 0.03
    if sub: b.inputs["Subsurface Weight"].default_value = sub; b.inputs["Subsurface Radius"].default_value = (0.05, 0.02, 0.01)
    return m


def mesh(name, v, f, m, smooth=True):
    d = bpy.data.meshes.new(name); d.from_pydata([tuple(map(float, q)) for q in v], [], [tuple(map(int, q)) for q in f]); d.materials.append(m)
    d.polygons.foreach_set("use_smooth", [smooth] * len(d.polygons)); o = bpy.data.objects.new(name, d); bpy.context.scene.collection.objects.link(o); return o


def scatter(v, f, n, seed):
    r = np.random.default_rng(seed); tri = v[f]; c = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); area = np.linalg.norm(c, axis=-1)
    i = r.choice(len(f), n, p=area / area.sum()); u, w = r.random((2, n)); s = u + w > 1; u[s], w[s] = 1 - u[s], 1 - w[s]
    p = tri[i, 0] + u[:, None] * (tri[i, 1] - tri[i, 0]) + w[:, None] * (tri[i, 2] - tri[i, 0]); return p, c[i] / area[i, None]


def quill(base, along, up, long, wide, colour, edge, m, seed, full=0.72):
    """One long flight feather: a shaft with barbs either side."""
    r = np.random.default_rng(seed); along, up = along / np.linalg.norm(along), up / np.linalg.norm(up); out = np.cross(along, up); n = int(5200 * long)
    s = r.random(n); sgn = np.where(r.random(n) < 0.5, 1, -1)
    girth = wide * np.minimum(1, (s * 7) ** 0.6) * np.sqrt(np.clip(1 - (np.clip(s - full, 0, 1) / (1.01 - full)) ** 2, 0, 1)); girth = np.where(sgn > 0, girth, girth * 0.72)
    k = 6; t = np.linspace(0, 1, k)[None, :, None]; root = base + along * (s * long)[:, None]
    body = root[:, None] + out * ((sgn * girth)[:, None, None] * t) + along * ((girth * 0.9)[:, None, None] * t ** 1.3) - up * ((girth * 0.22)[:, None, None] * t ** 2) + up * r.normal(0, 0.002, (n, 1, 1))
    h = bpy.data.hair_curves.new("quill"); h.add_curves([k] * n); h.attributes["position"].data.foreach_set("vector", body.astype(np.float32).ravel())
    h.attributes.new("radius", "FLOAT", "POINT").data.foreach_set("value", np.tile(0.0040 * (1 - 0.5 * np.linspace(0, 1, k)), n).astype(np.float32))
    c = np.where((sgn > 0)[:, None], edge, colour) * r.uniform(0.85, 1.15, (n, 1)); h.attributes.new("coat", "FLOAT_VECTOR", "CURVE").data.foreach_set("vector", np.clip(c, 0, 1).astype(np.float32).ravel())
    h.materials.append(m); o = bpy.data.objects.new("quill", h); bpy.context.scene.collection.objects.link(o)
    return o


def tube(points, radii, m):
    c = bpy.data.curves.new("tube", "CURVE"); c.dimensions = "3D"; c.bevel_depth = 1; c.bevel_resolution = 8; c.use_fill_caps = True
    s = c.splines.new("NURBS"); s.points.add(len(points) - 1); s.use_endpoint_u = True; s.order_u = 3; s.resolution_u = 12
    for p, q, r in zip(s.points, points, radii): p.co = (*q, 1); p.radius = r
    c.materials.append(m); o = bpy.data.objects.new("tube", c); bpy.context.scene.collection.objects.link(o); return o


def bird(dense=1.0, head=0):
    """He looks along +x and stands with his feet at about z = -0.73."""
    parts, down = [], plumage(); bill, horn, glass, lid = plain("bill", hue("2B2A2E"), 0.32, 0.3), plain("leg", hue("5A4038"), 0.45, 0.1), plain("eye", (0.004, 0.003, 0.003), 0.04, 1.0), plain("lid", hue("20222B"), 0.6)
    v, f = skin(trunk, (-1.1, -0.7, -0.75), (0.85, 0.7, 1.1)); under = plain("under", hue("8A7B70"), 0.9)
    parts.append(mesh("trunk", v + 0, f, under))
    p, n = scatter(v, f, int(330000 * dense), 1)
    eyes = [np.array([EYE.x, s * EYE.y, EYE.z]) for s in (1, -1)]; beak = np.array([0.67, 0, 0.60])
    far = np.minimum(*[np.linalg.norm(p - e, axis=-1) for e in eyes]); near = np.linalg.norm(p - beak, axis=-1)
    keep = (far > 0.077) & (near > 0.052); p, n, far, near = p[keep], n[keep], far[keep], near[keep]
    ahead = np.array([0.72, 0, 0.62]); comb = p - ahead; comb /= np.linalg.norm(comb, axis=-1, keepdims=True); comb = comb + np.array([-0.35, 0, -0.45]) * step(0.5, 0.1, p[:, 2:3])
    long = 0.045 + 0.085 * step(0.15, 0.75, near) + 0.05 * step(-0.05, -0.4, p[:, 2]); long *= 0.45 + 0.55 * step(0.08, 0.20, far)
    parts.append(strands("down", p, n, coat(p, None), long, 0.62, comb, down))
    for side in (1, -1):
        # The folded wing: soft shoulder, two rows of coverts, then the long feathers.
        v, f = skin(lambda q: wing(q, side), (-1.0, -0.8, -0.6), (0.5, 0.8, 0.6), 0.016); parts.append(mesh("wing", v, f, under))
        p, n = scatter(v, f, int(90000 * dense), 5 + side); back = np.array([-0.80, 0.0, -0.58]); c = np.repeat(back[None], len(p), 0)
        dark = step(0.1, -0.7, p[:, :1]); parts.append(strands("wing", p, n, BLUE * (1.05 - 0.55 * dark), np.full(len(p), 0.10), 0.35, c, down, seed=9 + side))
        for row, (count, long, wide, start, colour) in enumerate(((7, 0.80, 0.060, (-0.28, -0.24), DEEP * 0.62), (6, 0.46, 0.066, (-0.10, -0.20), DEEP), (6, 0.27, 0.066, (0.08, -0.11), BLUE * 0.75))):
            for i in range(count):
                t = i / (count - 1); a = math.radians(33 - 9 * (t - 0.5)); along = np.array([-math.cos(a), -side * 0.10, -math.sin(a)])
                base = np.array([start[0] - 0.10 * t, side * (0.600 + 0.012 * row - 0.02 * abs(t - 0.4)), start[1] + 0.34 * t + 0.0]); base[1] -= side * 0.05 * (base[0] < -0.2)
                parts.append(quill(base, along, np.array([0.05, side, 0.12 + 0.1 * t]), long * (0.80 + 0.2 * (1 - abs(t - 0.3))), wide, colour, colour * 0.5 + BLUE * 0.75, down, 40 + i + row * 10))
    for i in range(7):
        t = i / 6 - 0.5; parts.append(quill(np.array([-0.62, t * 0.12, -0.34 + 0.012 * (3 - abs(i - 3))]), np.array([-0.80, t * 0.30, -0.56]), np.array([-0.56, t * 0.5, 0.80]), 0.80, 0.062, DEEP * 0.7, DEEP, down, 90 + i))
    for s, e in zip((1, -1), eyes):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=0.085, location=e - np.array([0.022, s * 0.016, 0.0])); o = bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(glass); parts.append(o)
        out = Vector((0.66, s * 0.72, 0.12)).normalized(); bpy.ops.mesh.primitive_torus_add(location=Vector(e) - out * 0.006, rotation=out.to_track_quat("Z", "Y").to_euler(), major_radius=0.080, minor_radius=0.011, major_segments=64, minor_segments=16)
        o = bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(lid); parts.append(o)
    # Bill: two halves that meet in a line.
    for up in (1, -1):
        rings, vs, fs = 26, [], []
        for i in range(rings):
            t = i / (rings - 1); x = 0.60 + (0.275 if up > 0 else 0.25) * t; w = 0.075 * (1 - t) ** 0.72 + 0.002; h = (0.072 if up > 0 else 0.046) * (1 - t) ** 0.66 + 0.002; mid = 0.598 - 0.035 * t ** 2
            for j in range(25): a = math.pi * j / 24; vs.append((x, w * math.cos(a), mid + up * (h * math.sin(a) ** 0.85 + 0.0015)))
        for i in range(rings - 1):
            for j in range(24): q = i * 25 + j; fs.append((q, q + 1, q + 26, q + 25))
            fs.append((i * 25, i * 25 + 25, i * 25 + 49, i * 25 + 24))
        parts.append(mesh("bill", vs, fs, bill))
    for s in (1, -1):
        y = s * 0.17; parts.append(tube([(0.0, y, -0.42), (0.0, y, -0.60), (0.03, y, -0.70)], (0.050, 0.028, 0.028), horn))
        for a, long in ((-20, 0.24), (2, 0.28), (24, 0.24)):
            dx, dy = math.cos(math.radians(a)), math.sin(math.radians(a)); at = lambda k, z: (0.03 + dx * k, y + dy * k, z)
            parts.append(tube([at(0, -0.70), at(long * 0.45, -0.675), at(long * 0.85, -0.70), at(long, -0.77)], (0.027, 0.029, 0.026, 0.020), horn)); parts.append(tube([at(long, -0.765), at(long * 1.08, -0.80), at(long * 1.05, -0.85)], (0.018, 0.011, 0.003), bill))
        parts.append(tube([(0.03, y, -0.70), (-0.10, y, -0.685), (-0.17, y, -0.75)], (0.026, 0.026, 0.018), horn))
    root = bpy.data.objects.new("Perch", None); bpy.context.scene.collection.objects.link(root)
    for o in parts: o.parent = root
    return root
