#!/usr/bin/env python3
"""Build the original chibi demon girl from docs/reference/demon_girl_back.png.

Run with:
  blender --background --python tools/blender/build_demon_girl.py -- --phase A
  blender --background --python tools/blender/build_demon_girl.py -- --phase B
  blender --background --python tools/blender/build_demon_girl.py -- --phase C
  blender --background --python tools/blender/build_demon_girl.py -- --phase final

Outputs:
  assets/characters/demon_girl/demon_girl.blend
  assets/characters/demon_girl/demon_girl.glb
  docs/reference/demon_girl_back.png (reference, never modified by this script)
  docs/renders/demon_girl/phase_a|b|c/*.png
"""
import bpy
import bmesh
import math
import sys
import os
import argparse
import random
from pathlib import Path
from mathutils import Vector, Matrix, Euler, Quaternion
from mathutils.geometry import tessellate_polygon

REPO = Path(__file__).resolve().parents[2]
OUT_DIR = REPO / "assets" / "characters" / "demon_girl"
REND_DIR = REPO / "docs" / "renders" / "demon_girl"
TMP_DIR = REPO / "build" / "blender_demon_girl"


def parse_args():
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--phase", default="final", choices=["A", "B", "C", "final"])
    ap.add_argument("--no-render", action="store_true")
    return ap.parse_args(args)


# ---------------------------------------------------------------------------
# Colour helpers (all vertex colours stored linear; palette authored in sRGB hex)
# ---------------------------------------------------------------------------
def _hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def _s2l(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lin_rgb(rgb, a=1.0):
    return (_s2l(clamp01(rgb[0])), _s2l(clamp01(rgb[1])), _s2l(clamp01(rgb[2])), a)


def clamp01(x):
    return max(0.0, min(1.0, x))


def C(h, a=1.0):
    return lin_rgb(_hex_rgb(h), a)


def Cmix(h1, h2, t, a=1.0):
    a_rgb = _hex_rgb(h1)
    b_rgb = _hex_rgb(h2)
    t = clamp01(t)
    return lin_rgb(tuple(a_rgb[i] * (1.0 - t) + b_rgb[i] * t for i in range(3)), a)


def Cscale(h, f, a=1.0):
    rgb = _hex_rgb(h)
    return lin_rgb(tuple(clamp01(v * f) for v in rgb), a)


def Cmix_raw(c1, c2, t):
    """Mix two linear RGBA colours."""
    t = clamp01(t)
    return tuple(c1[i] * (1.0 - t) + c2[i] * t for i in range(4))


PAL = {
    "hair": "#17141C",
    "hair_soft": "#211C29",
    "hair_hi": "#6B6575",
    "hair_hi_light": "#8E8899",
    "hair_purple": "#3D2A55",
    "hair_purple_hi": "#5A3B84",
    "horn_base": "#4B1D8F",
    "horn_mid": "#6A2CD0",
    "horn_tip": "#8B3DFF",
    "skin": "#FFE3D6",
    "skin_shade": "#F3C4B2",
    "skin_deep": "#E7B2A3",
    "blush": "#F3A8B3",
    "dress": "#3A3342",
    "dress_light": "#50465D",
    "dress_hi": "#5D516D",
    "dress_dark": "#2A2432",
    "dress_deep": "#1E1925",
    "black": "#17131D",
    "black_soft": "#25202F",
    "black_hi": "#352E42",
    "stocking": "#2A2227",
    "stocking_hi": "#3A3037",
    "stocking_dark": "#17131A",
    "wing_bone": "#241A2E",
    "wing_mem": "#4A2B3D",
    "wing_mem_dark": "#33202B",
    "wing_mem_hi": "#6A3B52",
    "accent": "#7A5E8F",
    "accent_light": "#B58BD6",
    "lace": "#8C6BA6",
    "pink_gem": "#FF5FBF",
    "pink_hi": "#FF9EDB",
    "orb": "#FF4DFF",
    "orb_deep": "#B52CD6",
    "orb_hi": "#FFE0FF",
    "eye_purple": "#8B3DFF",
    "eye_deep": "#4B248F",
    "eye_hi": "#C8A2FF",
    "white": "#FFF8F2",
    "lash": "#160F20",
    "mouth": "#923B5B",
    "metal": "#6B5A7F",
}

MAT_NAMES = ["M_Hair", "M_Skin", "M_Horn", "M_Dress", "M_Black", "M_Wing", "M_Accent", "M_Orb"]
MAT_PALETTE = {
    "M_Hair": PAL["hair"],
    "M_Skin": PAL["skin"],
    "M_Horn": PAL["horn_mid"],
    "M_Dress": PAL["dress"],
    "M_Black": PAL["black"],
    "M_Wing": PAL["wing_mem"],
    "M_Accent": PAL["accent_light"],
    "M_Orb": PAL["orb"],
}
MATERIALS = {}
ACC = {}
MESH_OBJECTS = []


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    for m in list(MATERIALS.keys()):
        MATERIALS.pop(m)
    ACC.clear()
    MESH_OBJECTS.clear()


def ensure_materials():
    for name in MAT_NAMES:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        mat.use_backface_culling = False
        nt = mat.node_tree
        nodes = nt.nodes
        links = nt.links
        bsdf = nodes.get("Principled BSDF")
        vc = nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        vc.location = (-320, 120)
        links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.88
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.18
        elif "Specular" in bsdf.inputs:
            bsdf.inputs["Specular"].default_value = 0.18
        if name == "M_Orb":
            em = bsdf.inputs.get("Emission Color") or bsdf.inputs.get("Emission")
            if em is not None:
                em.default_value = (1.0, 0.15, 1.0, 1.0)
            es = bsdf.inputs.get("Emission Strength")
            if es is not None:
                es.default_value = 3.5
        mat.diffuse_color = (*_hex_rgb(MAT_PALETTE[name]), 1.0)
        MATERIALS[name] = mat


# ---------------------------------------------------------------------------
# Accumulator: collects meshes per logical object with vertex colours + weights
# ---------------------------------------------------------------------------
def norm_w(w):
    if not w:
        return {}
    s = sum(max(0.0, v) for v in w.values())
    if s <= 1e-8:
        return {}
    return {k: max(0.0, v) / s for k, v in w.items() if v > 1e-5}


def wmix(a, b, t):
    t = clamp01(t)
    out = {}
    for k, v in a.items():
        out[k] = out.get(k, 0.0) + v * (1.0 - t)
    for k, v in b.items():
        out[k] = out.get(k, 0.0) + v * t
    return norm_w(out)


def W(bone, w=1.0):
    return {bone: w}


class MeshAcc:
    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []
        self.face_mat = []
        self.smooth = []
        self.vcol = []
        self.weights = []

    def add(self, verts, faces, mat, color, weights, smooth=True):
        base = len(self.verts)
        verts = [Vector(v) for v in verts]
        if callable(color):
            cols = [color(v) for v in verts]
        elif isinstance(color, list):
            cols = list(color)
        else:
            cols = [color] * len(verts)
        if callable(weights):
            ws = [norm_w(weights(v)) for v in verts]
        elif isinstance(weights, list):
            ws = [norm_w(w) for w in weights]
        else:
            ws = [norm_w(weights)] * len(verts)
        assert len(cols) == len(verts) and len(ws) == len(verts)
        self.verts.extend(verts)
        self.vcol.extend(cols)
        self.weights.extend(ws)
        for f in faces:
            self.faces.append(tuple(base + int(i) for i in f))
            self.face_mat.append(mat)
            self.smooth.append(smooth)


def acc(name):
    if name not in ACC:
        ACC[name] = MeshAcc(name)
    return ACC[name]


def build_blender_object(a, arm_obj=None):
    if not a.verts:
        return None
    mesh = bpy.data.meshes.new(a.name)
    mesh.from_pydata([tuple(v) for v in a.verts], [], a.faces)
    mesh.update()
    mats = []
    for mn in a.face_mat:
        if mn not in mats:
            mats.append(mn)
    for mn in mats:
        mesh.materials.append(MATERIALS[mn])
    for p, mn, sm in zip(mesh.polygons, a.face_mat, a.smooth):
        p.material_index = mats.index(mn)
        p.use_smooth = sm
    # colour attribute
    attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(a.vcol):
        attr.data[i].color = c
    try:
        mesh.color_attributes.active_color = attr
    except Exception:
        pass
    try:
        mesh.color_attributes.render_color_index = 0
    except Exception:
        pass
    # ensure outward-facing normals on all closed solids
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj = bpy.data.objects.new(a.name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    # vertex groups
    groups = {}
    for vi, w in enumerate(a.weights):
        for bone, val in w.items():
            groups.setdefault(bone, []).append((vi, val))
    for bone, pairs in groups.items():
        vg = obj.vertex_groups.new(name=bone)
        for vi, val in pairs:
            vg.add([vi], val, "REPLACE")
    if arm_obj is not None:
        obj.parent = arm_obj
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = arm_obj
    MESH_OBJECTS.append(obj)
    return obj


# ---------------------------------------------------------------------------
# Geometry primitives
# ---------------------------------------------------------------------------
def sphere_geo(center, scale, seg=18, rings=12, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    bm.verts.ensure_lookup_table()
    if rot is None:
        R = Matrix.Identity(4)
    else:
        R = Euler(rot, "XYZ").to_matrix().to_4x4()
    M = Matrix.Translation(Vector(center)) @ R @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    bm.verts.index_update()
    verts = [v.co.copy() for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return verts, faces


def add_sphere(a, mat, center, scale, color, weights, seg=18, rings=12, rot=None, smooth=True):
    verts, faces = sphere_geo(center, scale, seg, rings, rot)
    a.add(verts, faces, mat, color, weights, smooth)


def add_loft(a, mat, rings, color, weights, cap_start=True, cap_end=True, smooth=True):
    """Loft a list of closed rings (each a list of Vector of equal length)."""
    n = len(rings[0])
    m = len(rings)
    verts = []
    for r in rings:
        verts.extend(r)

    def _col(ring_i, j, v):
        if callable(color):
            return color(v)
        if isinstance(color, list):
            return color[ring_i]
        return color

    def _w(ring_i, j, v):
        if callable(weights):
            return weights(v)
        if isinstance(weights, list):
            return weights[ring_i]
        return weights

    cols = []
    ws = []
    for i in range(m):
        for j in range(n):
            cols.append(_col(i, j, rings[i][j]))
            ws.append(_w(i, j, rings[i][j]))
    faces = []
    for i in range(m - 1):
        for j in range(n):
            j2 = (j + 1) % n
            faces.append((i * n + j, i * n + j2, (i + 1) * n + j2, (i + 1) * n + j))
    if cap_start:
        ci = len(verts)
        c = sum(rings[0], Vector()) / n
        verts.append(c)
        cols.append(_col(0, 0, c))
        ws.append(_w(0, 0, c))
        for j in range(n):
            faces.append((ci, (j + 1) % n, j))
    if cap_end:
        ci = len(verts)
        c = sum(rings[-1], Vector()) / n
        verts.append(c)
        cols.append(_col(m - 1, 0, c))
        ws.append(_w(m - 1, 0, c))
        base = (m - 1) * n
        for j in range(n):
            faces.append((ci, base + j, base + (j + 1) % n))
    a.add(verts, faces, mat, cols, ws, smooth)


def ellipse_ring(cx, cy, z, rx, ry, n=32, phase=0.0):
    ring = []
    for j in range(n):
        t = phase + 2.0 * math.pi * j / n
        ring.append(Vector((cx + rx * math.cos(t), cy + ry * math.sin(t), z)))
    return ring


def add_ellipse_loft(a, mat, levels, color, weights, n=32, cap_start=True, cap_end=True, smooth=True, phase=0.0):
    """levels: list of (z, rx, ry, cy) or (z, rx, ry, cy, cx)."""
    rings = []
    for lv in levels:
        z, rx, ry, cy = lv[0], lv[1], lv[2], lv[3]
        cx = lv[4] if len(lv) > 4 else 0.0
        rings.append(ellipse_ring(cx, cy, z, rx, ry, n, phase))
    add_loft(a, mat, rings, color, weights, cap_start, cap_end, smooth)


def loft_path(a, mat, pts, radii, color, weights, sides=10, x_hint=Vector((1, 0, 0)),
              cap_start=True, cap_end=True, smooth=True, twists=None):
    """Sweep an elliptical cross-section along a polyline.

    pts: list of Vector; radii: list of scalar or (rx, ry) per point; x_hint: sideways axis hint.
    """
    pts = [Vector(p) for p in pts]
    m = len(pts)
    rr = []
    for r in radii:
        if isinstance(r, (tuple, list)):
            rr.append((float(r[0]), float(r[1])))
        else:
            rr.append((float(r), float(r)))
    # tangents
    tang = []
    for i in range(m):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == m - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 1e-7:
            t = Vector((0, 0, 1))
        tang.append(t.normalized())
    rings = []
    for i in range(m):
        T = tang[i]
        X = Vector(x_hint) - T * T.dot(Vector(x_hint))
        if X.length < 1e-4:
            alt = Vector((0, 1, 0)) if abs(T.y) < 0.9 else Vector((0, 0, 1))
            X = alt - T * T.dot(alt)
        X.normalize()
        Y = T.cross(X).normalized()
        rx, ry = rr[i]
        rx = max(rx, 0.0015)
        ry = max(ry, 0.0015)
        tw = twists[i] if twists is not None else 0.0
        ring = []
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides + tw
            ring.append(pts[i] + X * (math.cos(ang) * rx) + Y * (math.sin(ang) * ry))
        rings.append(ring)
    add_loft(a, mat, rings, color, weights, cap_start, cap_end, smooth)


def rounded_box_geo(center, size, bevel=0.0, segments=2, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.verts.ensure_lookup_table()
    S = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.transform(bm, matrix=S, verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments, affect='EDGES', clamp_overlap=True)
    R = Euler(rot, "XYZ").to_matrix().to_4x4() if rot is not None else Matrix.Identity(4)
    M = Matrix.Translation(Vector(center)) @ R
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    bm.verts.index_update()
    verts = [v.co.copy() for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return verts, faces


def add_box(a, mat, center, size, color, weights, bevel=0.0, rot=None, smooth=False):
    verts, faces = rounded_box_geo(center, size, bevel, rot=rot)
    a.add(verts, faces, mat, color, weights, smooth)


def add_cone(a, mat, base, tip, r_base, r_tip, color, weights, sides=10, x_hint=Vector((1, 0, 0)), mid=None, smooth=True):
    pts = [Vector(base)]
    radii = [r_base]
    if mid:
        for p, r in mid:
            pts.append(Vector(p))
            radii.append(r)
    pts.append(Vector(tip))
    radii.append(max(r_tip, 0.0015))
    loft_path(a, mat, pts, radii, color, weights, sides=sides, x_hint=x_hint, smooth=smooth)


# ---------------------------------------------------------------------------
# Rig weights helpers
# ---------------------------------------------------------------------------
def w_back_hair(p):
    """Weights for back hair locks: head near crown -> hair_back_L/R lower down."""
    if p.z >= 2.42:
        return W("head")
    t = clamp01((2.42 - p.z) / 0.55)
    side = "hair_back_L" if p.x < 0.0 else "hair_back_R"
    w = W(side, t)
    if p.x > -0.12 and p.x < 0.12:
        # split centre curtain softly between both hair bones
        f = clamp01((p.x + 0.12) / 0.24)
        w = {"hair_back_L": t * (1.0 - f), "hair_back_R": t * f}
    return wmix(W("head"), w, clamp01(t * 1.15))


def w_side_hair(side, p):
    bone = "hair_side_L" if side < 0 else "hair_side_R"
    if p.z >= 2.48:
        return W("head")
    t = clamp01((2.48 - p.z) / 0.62)
    return wmix(W("head"), W(bone), clamp01(t * 1.1))


def w_back_hair_r(p):
    return w_back_hair(p)


def w_side_hair_l(p):
    return w_side_hair(-1, p)


# ---------------------------------------------------------------------------
# Build: body core
# ---------------------------------------------------------------------------
def build_body_core(phase):
    b = acc("Body")
    skin = C(PAL["skin"])
    # chibi head ellipsoid
    add_sphere(b, "M_Skin", (0, 0.035, 2.40), (0.335, 0.315, 0.355), skin, W("head"), seg=28, rings=18)
    # neck
    add_ellipse_loft(b, "M_Skin", [
        (2.02, 0.115, 0.105, 0.0),
        (2.10, 0.095, 0.088, 0.015),
        (2.20, 0.090, 0.085, 0.025),
    ], lambda p: C(PAL["skin_shade"]) if p.y < -0.02 else skin, lambda p: W("neck"), n=16)
    # torso skin (bare shoulders / upper back / chest)
    def torso_w(p):
        if p.z >= 1.99:
            return wmix(W("chest"), W("neck"), clamp01((p.z - 1.99) / 0.08))
        if p.z >= 1.82:
            return W("chest")
        if p.z >= 1.64:
            return wmix(W("spine"), W("chest"), clamp01((p.z - 1.64) / 0.18))
        return wmix(W("hips"), W("spine"), clamp01((p.z - 1.46) / 0.18))

    def torso_col(p):
        # soft shading under the hair/shoulder blades, pale skin elsewhere
        if p.z < 1.80:
            return Cmix(PAL["skin_shade"], PAL["skin"], 0.45)
        if p.y < -0.10 and abs(p.x) < 0.16 and p.z > 1.9:
            return Cmix(PAL["skin_shade"], PAL["skin"], 0.55)
        return skin

    add_ellipse_loft(b, "M_Skin", [
        (1.44, 0.185, 0.14, 0.0),
        (1.56, 0.205, 0.152, 0.0),
        (1.68, 0.222, 0.16, 0.005),
        (1.80, 0.255, 0.175, 0.008),
        (1.90, 0.305, 0.19, 0.012),
        (1.975, 0.345, 0.195, 0.008),
        (2.02, 0.315, 0.18, 0.012),
        (2.06, 0.21, 0.145, 0.02),
        (2.095, 0.105, 0.095, 0.025),
    ], torso_col, torso_w, n=28)
    # shoulders / upper arms skin
    for side in (-1, 1):
        sx = side * 0.355
        add_sphere(b, "M_Skin", (sx, 0.0, 1.975), (0.115, 0.12, 0.108), skin,
                   {"chest": 0.45, ("upper_arm_L" if side < 0 else "upper_arm_R"): 0.55}, seg=16, rings=10)
    # arms
    for side in (-1, 1):
        sfx = "L" if side < 0 else "R"
        if side < 0:
            pts = [Vector((-0.345, 0.0, 1.965)), Vector((-0.395, 0.025, 1.83)),
                   Vector((-0.438, 0.05, 1.70)), Vector((-0.478, 0.085, 1.56)),
                   Vector((-0.515, 0.12, 1.43)), Vector((-0.535, 0.145, 1.36))]
            radii = [0.078, 0.074, 0.068, 0.063, 0.056, 0.048]
            ws = [
                {"upper_arm_L": 0.62, "chest": 0.38},
                {"upper_arm_L": 1.0},
                {"upper_arm_L": 0.5, "forearm_L": 0.5},
                {"forearm_L": 1.0},
                {"forearm_L": 0.55, "hand_L": 0.45},
                {"hand_L": 1.0},
            ]
        else:
            pts = [Vector((0.345, 0.0, 1.965)), Vector((0.405, 0.028, 1.84)),
                   Vector((0.46, 0.055, 1.71)), Vector((0.515, 0.085, 1.59)),
                   Vector((0.575, 0.12, 1.49)), Vector((0.602, 0.135, 1.425))]
            radii = [0.078, 0.074, 0.068, 0.063, 0.056, 0.048]
            ws = [
                {"upper_arm_R": 0.62, "chest": 0.38},
                {"upper_arm_R": 1.0},
                {"upper_arm_R": 0.5, "forearm_R": 0.5},
                {"forearm_R": 1.0},
                {"forearm_R": 0.55, "hand_R": 0.45},
                {"hand_R": 1.0},
            ]
        loft_path(b, "M_Skin", pts, radii, skin, ws, sides=12)
        # elbow overlap
        add_sphere(b, "M_Skin", pts[2], (0.072, 0.072, 0.072), skin, {"upper_arm_" + sfx: 0.5, "forearm_" + sfx: 0.5}, seg=12, rings=8)
    # hands
    build_hands(phase, b)
    # thighs (skin band visible below skirt)
    for side in (-1, 1):
        sx = side * 0.165
        sfx = "L" if side < 0 else "R"
        add_ellipse_loft(b, "M_Skin", [
            (0.98, 0.105, 0.108, 0.01, sx),
            (1.08, 0.115, 0.118, 0.005, sx),
            (1.20, 0.125, 0.128, 0.0, sx),
            (1.36, 0.135, 0.14, 0.0, sx),
            (1.50, 0.13, 0.135, 0.0, sx),
        ], lambda p: Cmix(PAL["skin_shade"], PAL["skin"], 0.35 if p.y < 0 else 0.75),
           lambda p: W("thigh_" + sfx), n=18)


def build_hands(phase, b):
    skin = C(PAL["skin"])
    # left open hand hanging clearly below the bell cuff
    hc = Vector((-0.548, 0.160, 1.305))
    add_sphere(b, "M_Skin", hc, (0.058, 0.043, 0.082), skin, W("hand_L"), seg=14, rings=8, rot=(0, 0, math.radians(-12)))
    # thumb
    add_sphere(b, "M_Skin", (-0.492, 0.178, 1.315), (0.026, 0.03, 0.048), skin, W("hand_L"), seg=10, rings=6, rot=(math.radians(20), 0, math.radians(-35)))
    # four small fingers
    for i in range(4):
        fx = -0.580 + i * 0.019
        fz = 1.228 - 0.006 * abs(i - 1.5)
        add_cone(b, "M_Skin", (fx, 0.166 + i * 0.004, 1.272), (fx - 0.016 + i * 0.006, 0.180, fz), 0.016, 0.010, skin, W("hand_L"), sides=8)
    # right hand gripping the staff (palm around staff axis at approx grip (0.594, 0.035, 1.405))
    rc = Vector((0.600, 0.032, 1.400))
    add_sphere(b, "M_Skin", rc, (0.070, 0.058, 0.080), skin, W("hand_R"), seg=14, rings=8, rot=(0, math.radians(-8), math.radians(15)))
    # fingers wrapping around shaft
    for i in range(4):
        z = 1.365 + i * 0.028
        add_cone(b, "M_Skin", (0.572, 0.074, z), (0.640, 0.090, z + 0.008), 0.019, 0.014, skin, W("hand_R"), sides=8,
                 mid=[((0.608, 0.102, z + 0.006), 0.020)])
    # thumb over the top
    add_cone(b, "M_Skin", (0.565, 0.012, 1.446), (0.632, 0.060, 1.452), 0.022, 0.016, skin, W("hand_R"), sides=8,
             mid=[((0.602, 0.048, 1.463), 0.023)])


# ---------------------------------------------------------------------------
# Build: hair
# ---------------------------------------------------------------------------
def hair_lock(a, pts, widths, thicks, color_fn, weight_fn, sides=10):
    radii = [(w * 0.5, t * 0.5) for w, t in zip(widths, thicks)]
    loft_path(a, "M_Hair", pts, radii, color_fn, weight_fn, sides=sides, x_hint=Vector((1, 0, 0)))


def build_hair(phase):
    h = acc("Hair")
    detail = phase != "A"
    hair = C(PAL["hair"])
    # cap / crown
    add_sphere(h, "M_Hair", (0, -0.10, 2.49), (0.46, 0.385, 0.42), lambda p: Cmix(PAL["hair_soft"], PAL["hair"], clamp01((p.z - 2.2) / 0.6)),
               W("head"), seg=28, rings=18)
    # subtle swept crown ridges near the top back (keeps the crown rounded, not helmet-blocky)
    for ang in (-0.38, 0.38):
        ca = math.cos(ang)
        sa = math.sin(ang)
        pts = [Vector((0.015 * sa, -0.07, 2.902)),
               Vector((0.19 * sa, -0.20, 2.845)),
               Vector((0.36 * sa, -0.33, 2.70)),
               Vector((0.42 * sa, -0.385, 2.52))]
        hair_lock(h, pts, [0.17, 0.22, 0.20, 0.14], [0.055, 0.07, 0.065, 0.05],
                  lambda p: Cmix(PAL["hair"], PAL["hair_soft"], clamp01((2.88 - p.z) / 0.5)),
                  W("head"), sides=10)
    # core inner hair curtain behind torso (fills gaps between locks)
    add_ellipse_loft(h, "M_Hair", [
        (2.58, 0.34, 0.13, -0.26),
        (2.30, 0.37, 0.13, -0.31),
        (2.08, 0.34, 0.115, -0.335),
        (1.88, 0.31, 0.095, -0.335),
        (1.72, 0.25, 0.075, -0.33),
        (1.60, 0.16, 0.045, -0.32),
    ], lambda p: Cmix(PAL["hair_soft"], PAL["hair"], clamp01((p.z - 1.6) / 0.9)),
        lambda p: w_back_hair(p), n=24)
    # main back locks (5 panels, pointed uneven ends, layered)
    locks = [
        # x_top, x_bot, y_mid, z_tip, width_top, width_mid, thickness
        (-0.245, -0.275, -0.355, 1.70, 0.145, 0.175, 0.075),
        (0.245, 0.275, -0.355, 1.66, 0.145, 0.175, 0.075),
        (-0.125, -0.150, -0.395, 1.57, 0.165, 0.205, 0.085),
        (0.130, 0.155, -0.395, 1.60, 0.165, 0.205, 0.085),
        (0.000, 0.005, -0.425, 1.50, 0.160, 0.220, 0.090),
    ]
    for (xt, xb, ym, ztip, wt, wm, th) in locks:
        zs = [2.64, 2.42, 2.14, 1.86, ztip + 0.18, ztip]
        pts = [Vector((xt, -0.29 + (2.64 - z) * 0.02 - (0.035 if z < 2.0 else 0.0), z)) for z in zs[:2]]
        pts += [Vector((xt + (xb - xt) * clamp01((2.42 - z) / (2.42 - ztip)), ym, z)) for z in zs[2:]]
        widths = [wt, wt, wm, wm, wm * 0.78, 0.035]
        thicks = [th, th, th, th, th * 0.72, 0.03]
        hair_lock(h, pts, widths, thicks,
                  lambda p: Cmix(PAL["hair"], PAL["hair_soft"], clamp01((2.6 - p.z) / 1.2)),
                  w_back_hair, sides=10)
    # long side-back locks (longer than main hair, uneven pointed tips) - outer layer
    side_locks = [
        # side, x_top, x_mid, x_tip, y_mid, z_tip, width_top, width_mid, thickness
        (-1, 0.375, 0.465, 0.455, -0.25, 1.15, 0.10, 0.115, 0.065),
        (1, 0.375, 0.475, 0.48, -0.25, 1.08, 0.10, 0.115, 0.065),
        (-1, 0.415, 0.525, 0.56, -0.16, 1.34, 0.09, 0.105, 0.06),
        (1, 0.415, 0.52, 0.55, -0.16, 1.28, 0.09, 0.105, 0.06),
    ]
    for (side, xt, xm, xtip, ym, ztip, wt, wm, th) in side_locks:
        zs = [2.46, 2.18, 1.86, 1.50, ztip + 0.16, ztip]
        pts = []
        for z in zs:
            t = clamp01((2.46 - z) / (2.46 - ztip))
            # slight bezier-ish outward curve
            xx = xt + (xm - xt) * math.sin(min(1.0, t * 1.6) * math.pi * 0.5) if t < 0.6 else xm + (xtip - xm) * (t - 0.6) / 0.4
            yy = -0.20 * (1 - t) + ym * t
            pts.append(Vector((side * xx, yy, z)))
        widths = [wt, wt * 1.05, wm, wm, wm * 0.72, 0.03]
        thicks = [th, th, th, th * 0.8, th * 0.6, 0.025]
        hair_lock(h, pts, widths, thicks,
                  lambda p, sd=side: Cmix(PAL["hair"], PAL["hair_soft"], clamp01((2.4 - p.z) / 1.2)),
                  lambda p, sd=side: w_side_hair(sd, p), sides=10)
    # front side locks (hime cut, framing cheeks, hanging in front of shoulders)
    for side in (-1, 1):
        xt, xm, xtip = 0.345, 0.405, 0.41
        ztip = 1.55 if side < 0 else 1.46
        zs = [2.62, 2.40, 2.10, 1.82, ztip + 0.16, ztip]
        pts = []
        for z in zs:
            t = clamp01((2.62 - z) / (2.62 - ztip))
            xx = xt + (xm - xt) * math.sin(min(1.0, t * 1.7) * math.pi * 0.5) if t < 0.62 else xm + (xtip - xm) * (t - 0.62) / 0.38
            yy = 0.11 + 0.07 * math.sin(t * math.pi) - 0.04 * t
            pts.append(Vector((side * xx, yy, z)))
        hair_lock(h, pts, [0.10, 0.105, 0.10, 0.095, 0.075, 0.03], [0.075, 0.08, 0.075, 0.07, 0.055, 0.025],
                  lambda p: Cmix(PAL["hair"], PAL["hair_soft"], clamp01((2.6 - p.z) / 1.0)),
                  lambda p, sd=side: w_side_hair(sd, p), sides=10)
    # bangs / hime fringe (7 flat pointed/straight panels over forehead)
    bang_defs = [
        # x_top, x_tip, z_tip, width, thickness, y front
        (-0.30, -0.335, 2.50, 0.12, 0.055, 0.255),
        (-0.19, -0.205, 2.555, 0.125, 0.055, 0.305),
        (-0.075, -0.075, 2.575, 0.125, 0.055, 0.335),
        (0.05, 0.055, 2.57, 0.12, 0.055, 0.34),
        (0.17, 0.18, 2.55, 0.12, 0.055, 0.315),
        (0.29, 0.325, 2.49, 0.11, 0.055, 0.265),
    ]
    for (xt, xtip, ztip, w, th, yfront) in bang_defs:
        pts = [Vector((xt * 0.75, 0.03, 2.86)),
               Vector((xt, yfront - 0.06, 2.78)),
               Vector((xtip, yfront, 2.67)),
               Vector((xtip, yfront + 0.005, ztip + 0.05)),
               Vector((xtip, yfront + 0.01, ztip))]
        hair_lock(h, pts, [w * 0.75, w, w, w * 0.9, 0.035], [th, th, th, th * 0.85, 0.035],
                  lambda p: Cmix(PAL["hair"], PAL["hair_soft"], clamp01((2.85 - p.z) / 0.5)), W("head"), sides=10)
    # centre parting small lock / crown accent
    hair_lock(h, [Vector((0.0, 0.20, 2.89)), Vector((0.0, 0.30, 2.82)), Vector((0.0, 0.355, 2.70)), Vector((0.0, 0.36, 2.60))],
              [0.09, 0.13, 0.10, 0.035], [0.055, 0.055, 0.045, 0.03],
              lambda p: Cmix(PAL["hair"], PAL["hair_soft"], 0.5), W("head"), sides=10)
    if detail:
        build_hair_details(h)


def build_hair_details(h):
    """Phase B: highlight ring, purple reflections, extra wisps."""
    # 1) grey highlight ring segments across crown/back (positioned just outside cap surface)
    # cap centre (0,-0.10,2.49) radii (0.46,0.385,0.42)
    cc = Vector((0.0, -0.10, 2.49))
    cr = Vector((0.46, 0.385, 0.42))
    band_patches = []
    # arc angles around back of head (0 = straight back -Y, degrees)
    segs = [(-74, -55, 2.60), (-52, -30, 2.66), (-27, -5, 2.68), (-2, 20, 2.68), (23, 46, 2.65), (49, 72, 2.59)]
    for i, (a0, a1, zc) in enumerate(segs):
        pts = []
        widths = []
        n = 5
        for k in range(n + 1):
            t = k / n
            ang = math.radians(a0 + (a1 - a0) * t)
            # horizontal direction around head: x = sin(ang), back -Y = -cos(ang)
            dx = math.sin(ang)
            dy = -math.cos(ang)
            # find surface point on ellipsoid at height zc
            dz = (zc - cc.z) / cr.z
            rr = math.sqrt(max(0.0, 1.0 - dz * dz))
            p = Vector((cc.x + dx * rr * cr.x, cc.y + dy * rr * cr.y + 0.012, zc + 0.015 * math.sin(t * math.pi * 2.0 + i * 0.9)))
            pts.append(p)
            widths.append(0.075 * math.sin(t * math.pi) + 0.030)
        # normal direction approx radial outward/Y back for thickness
        rad = lambda p: Vector((p.x, p.y + 0.10, 0.0)).normalized() if Vector((p.x, p.y + 0.10, 0.0)).length > 1e-4 else Vector((0, -1, 0))
        # build flattened ribbon along the crown: thickness along radial, width along vertical-ish tangent
        rings = []
        for k, p in enumerate(pts):
            nrm = Vector((p.x / (cr.x * cr.x), (p.y + 0.10) / (cr.y * cr.y), (p.z - cc.z) / (cr.z * cr.z))).normalized()
            T = (pts[min(k + 1, n)] - pts[max(k - 1, 0)]).normalized() if 0 < k < n else (pts[min(k + 1, n)] - pts[max(k - 1, 0)]).normalized()
            # width direction = tangent perpendicular to normal, roughly vertical around crown
            Wd = T.cross(nrm).normalized()
            # we want ribbon long axis along T, height along Wd? make a small patch: half width along T embedded? easier: cross-section ellipse with rx along Wd (height), ry along nrm (thickness), swept along pts
            ring = []
            for j in range(8):
                a = 2 * math.pi * j / 8
                ring.append(p + Wd * (math.cos(a) * widths[k] * 0.55) + nrm * (0.018 + math.sin(a) * 0.016))
            rings.append(ring)
        add_loft(h, "M_Hair", rings, Cmix(PAL["hair_hi"], PAL["hair_purple"], 0.22 if i % 2 else 0.05), W("head"), True, True, True)
    # 2) purple reflection strands along hair back/side locks
    purple_defs = [
        # pts, widths, thickness
        ([Vector((-0.215, -0.405, 2.54)), Vector((-0.27, -0.44, 2.20)), Vector((-0.29, -0.45, 1.86)), Vector((-0.285, -0.44, 1.66))], 0.05, 0.02),
        ([Vector((0.235, -0.405, 2.52)), Vector((0.285, -0.44, 2.18)), Vector((0.30, -0.45, 1.82)), Vector((0.29, -0.44, 1.62))], 0.05, 0.02),
        ([Vector((-0.06, -0.435, 2.46)), Vector((-0.10, -0.475, 2.1)), Vector((-0.12, -0.48, 1.78)), Vector((-0.13, -0.47, 1.56))], 0.045, 0.02),
        ([Vector((0.42, -0.305, 2.28)), Vector((0.485, -0.29, 1.90)), Vector((0.505, -0.26, 1.52)), Vector((0.49, -0.24, 1.20))], 0.045, 0.022),
        ([Vector((-0.42, -0.305, 2.28)), Vector((-0.475, -0.29, 1.90)), Vector((-0.49, -0.26, 1.56)), Vector((-0.47, -0.24, 1.28))], 0.045, 0.022),
        ([Vector((0.405, 0.135, 2.42)), Vector((0.445, 0.16, 2.05)), Vector((0.445, 0.13, 1.68)), Vector((0.43, 0.08, 1.42))], 0.035, 0.02),
        ([Vector((-0.405, 0.135, 2.42)), Vector((-0.445, 0.16, 2.05)), Vector((-0.445, 0.13, 1.72)), Vector((-0.425, 0.08, 1.50))], 0.035, 0.02),
    ]
    for pts, w, t in purple_defs:
        m = len(pts)
        rad = [(w * 0.5 * math.sin(math.pi * (k + 0.6) / (m + 0.2)) + 0.008, t * 0.5) for k in range(m)]
        loft_path(h, "M_Hair", pts, rad, Cmix(PAL["hair_purple"], PAL["hair_purple_hi"], 0.35), w_back_hair if pts[0].y < 0 else (lambda p: w_side_hair(-1 if p.x < 0 else 1, p)), sides=8)
    # 3) short flyaway strands at tips / sides
    flyaways = [
        ([Vector((-0.46, -0.20, 2.30)), Vector((-0.53, -0.16, 2.02)), Vector((-0.57, -0.12, 1.76)), Vector((-0.585, -0.10, 1.60))], 0.07, 0.04),
        ([Vector((0.46, -0.20, 2.28)), Vector((0.54, -0.16, 2.00)), Vector((0.59, -0.12, 1.80)), Vector((0.61, -0.10, 1.66))], 0.07, 0.04),
        ([Vector((-0.40, 0.04, 1.74)), Vector((-0.43, 0.02, 1.48)), Vector((-0.44, 0.0, 1.28)), Vector((-0.425, -0.02, 1.12))], 0.06, 0.035),
        ([Vector((0.40, 0.04, 1.70)), Vector((0.43, 0.02, 1.42)), Vector((0.44, 0.0, 1.20)), Vector((0.425, -0.02, 1.02))], 0.06, 0.035),
    ]
    for pts, w, t in flyaways:
        m = len(pts)
        rad = [(w * 0.5 * (1 - 0.55 * k / (m - 1)), t * 0.5 * (1 - 0.5 * k / (m - 1))) for k in range(m)]
        rad[-1] = (0.012, 0.012)
        loft_path(h, "M_Hair", pts, rad, Cmix(PAL["hair"], PAL["hair_soft"], 0.35),
                  (lambda p: w_back_hair(p)) if pts[0].y < 0 else (lambda p: w_side_hair(-1 if p.x < 0 else 1, p)), sides=8)


# ---------------------------------------------------------------------------
# Build: horns
# ---------------------------------------------------------------------------
def build_horns(phase):
    a = acc("Horns")
    for side in (-1, 1):
        # curved tapered horn: base hidden in hair, sweeps out then curves up/inward to sharp tip
        ctrl = [
            (Vector((side * 0.205, -0.045, 2.705)), 0.115),
            (Vector((side * 0.275, -0.045, 2.765)), 0.102),
            (Vector((side * 0.325, -0.040, 2.840)), 0.083),
            (Vector((side * 0.342, -0.030, 2.920)), 0.060),
            (Vector((side * 0.330, -0.015, 2.995)), 0.034),
            (Vector((side * 0.305, 0.000, 3.055)), 0.004),
        ]
        pts = [c[0] for c in ctrl]
        radii = [c[1] for c in ctrl]

        def horn_col(p):
            t = clamp01((p.z - 2.70) / 0.36)
            if t < 0.55:
                return Cmix(PAL["horn_base"], PAL["horn_mid"], t / 0.55)
            return Cmix(PAL["horn_mid"], PAL["horn_tip"], (t - 0.55) / 0.45)

        loft_path(a, "M_Horn", pts, radii, horn_col, W("head"), sides=14)
        # base collar ridge
        add_ellipse_loft(a, "M_Horn", [
            (2.66, 0.125, 0.125, 0.0, side * 0.195),
            (2.72, 0.132, 0.132, 0.0, side * 0.212),
            (2.75, 0.110, 0.110, 0.0, side * 0.228),
        ], Cmix(PAL["horn_base"], PAL["hair_purple"], 0.35), W("head"), n=14)


# ---------------------------------------------------------------------------
# Build: bat wings
# ---------------------------------------------------------------------------
WING_POLY = [
    (0.00, 0.06), (0.14, 0.16), (0.36, 0.155), (0.74, -0.07), (0.56, -0.17),
    (0.54, -0.42), (0.38, -0.27), (0.28, -0.50), (0.17, -0.28), (0.04, -0.19),
]


def wing_world(side, u, v, y_extra=0.0):
    # root at shoulder blade, scale to character
    su, sv = 0.86, 0.82
    root = Vector((side * 0.185, -0.255, 1.985))
    x = root.x + side * u * su
    z = root.z + v * sv
    # sweep outer wing backward slightly; membrane bulges toward camera in the middle
    y = root.y - 0.085 * (u / 0.74) - 0.022 * math.sin(max(0.0, min(1.0, v * 1.5 + 0.3)) * math.pi) + y_extra
    return Vector((x, y, z))


def build_wings(phase):
    a = acc("Wings")
    for side in (-1, 1):
        bone = "wing_R" if side > 0 else "wing_L"
        w = W(bone)

        def wfn(p, b=bone):
            # near root blend a little with chest for softer shoulder attachment
            u = abs(p.x - side * 0.185) / 0.88
            if u < 0.10:
                return wmix(W("chest"), W(b), 0.65)
            return W(b)

        # membrane polygon triangulation (2D in u,v)
        poly2d = [Vector((u * side, v, 0.0)) for (u, v) in WING_POLY]
        # tessellate_polygon expects list of polylines; returns list of triangles as pairs? Use list of Vector triples
        tris = tessellate_polygon([poly2d])
        thick = 0.022
        front_v = []
        back_v = []
        for (u, v) in WING_POLY:
            front_v.append(wing_world(side, u, v, y_extra=-thick * 0.5))
            back_v.append(wing_world(side, u, v, y_extra=thick * 0.5))
        n = len(WING_POLY)
        verts = front_v + back_v

        def mem_col(p):
            u = abs(p.x - side * 0.185) / (0.86 * 0.74)
            v = (p.z - 1.985) / 0.82
            # lighter near arm/wrist upper area, darker toward lower outer tips
            t = clamp01(0.15 + 0.55 * clamp01(1.0 - u * 0.75) + 0.35 * clamp01((v + 0.25) / 0.5) - 0.45 * clamp01(-v))
            return Cmix(PAL["wing_mem_dark"], PAL["wing_mem"], t) if t < 0.65 else Cmix(PAL["wing_mem"], PAL["wing_mem_hi"], (t - 0.65) / 0.35 * 0.75)

        faces = []
        for tri in tris:
            i0, i1, i2 = tri
            faces.append((i0, i1, i2))                      # front layer (-Y side)
            faces.append((n + i0, n + i2, n + i1))          # back layer
        # rim quads
        for j in range(n):
            j2 = (j + 1) % n
            faces.append((j, n + j, n + j2, j2))
        a.add(verts, faces, "M_Wing", lambda p: mem_col(p), wfn, smooth=True)
        # rounded rim tube along outline (gives thickness / rounded edge)
        rim_pts = [wing_world(side, u, v, y_extra=-0.004) for (u, v) in WING_POLY]
        rim_pts.append(rim_pts[0])
        rim_radii = [(0.018, 0.020)] * len(rim_pts)
        loft_path(a, "M_Wing", rim_pts, rim_radii, Cmix(PAL["wing_mem_dark"], PAL["wing_mem"], 0.35), wfn, sides=8)
        # arm + finger bones (dark, slightly toward camera side -Y)
        arm_pts = [Vector((0.185 * side, -0.275, 1.985)),
                   Vector((0.185 * side + side * 0.14 * 0.86, -0.30, 1.985 + 0.16 * 0.82)),
                   Vector((0.185 * side + side * 0.36 * 0.86, -0.33, 1.985 + 0.155 * 0.82))]
        arm_sharp = Vector((0.185 * side + side * 0.47 * 0.86, -0.34, 1.985 + 0.125 * 0.82))
        arm_pts.append(arm_sharp)
        loft_path(a, "M_Black", arm_pts, [0.046, 0.042, 0.038, 0.024], C(PAL["wing_bone"]), wfn, sides=10)
        wrist = arm_pts[-1]
        # thumb claw pointing up from wrist
        claw_mid = wrist + Vector((-side * 0.015, -0.005, 0.085))
        claw_tip = wrist + Vector((-side * 0.045, -0.005, 0.175))
        loft_path(a, "M_Black", [wrist, claw_mid, claw_tip], [0.036, 0.026, 0.004], C(PAL["wing_bone"]), wfn, sides=8)
        # fingers from wrist to polygon tips and valleys
        finger_targets = [WING_POLY[3], WING_POLY[5], WING_POLY[7], WING_POLY[8]]
        for idx, (u, v) in enumerate(finger_targets):
            tip = wing_world(side, u, v, y_extra=-0.012)
            mid = wrist.lerp(tip, 0.5) + Vector((0.0, -0.022, 0.025 if idx == 0 else 0.012))
            r0 = 0.030 if idx == 0 else 0.025
            loft_path(a, "M_Black", [wrist, mid, tip], [r0, r0 * 0.72, 0.006], C(PAL["wing_bone"]), wfn, sides=8)
        # wrist joint
        add_sphere(a, "M_Black", wrist, (0.048, 0.046, 0.048), C(PAL["wing_bone"]), wfn, seg=12, rings=8)
        # tiny shoulder root knuckle
        add_sphere(a, "M_Black", arm_pts[0], (0.058, 0.058, 0.055), C(PAL["wing_bone"]), wfn, seg=12, rings=8)


# ---------------------------------------------------------------------------
# Build: dress bodice, skirt, ruffles, sleeves
# ---------------------------------------------------------------------------
def w_skirt_sector(x, y):
    """Sector weights for skirt sway bones (front/back/left/right)."""
    ang = math.atan2(y, x)  # x right, y front
    # 4 quadrant-ish bones using cosine blends
    wl = max(0.0, -math.cos(ang))  # left (-X)
    wr = max(0.0, math.cos(ang))   # right (+X)
    wb = max(0.0, -math.sin(ang))  # back (-Y)
    wf = max(0.0, math.sin(ang))   # front (+Y)
    s = wl + wr + wb + wf
    return {"skirt_L": wl / s, "skirt_R": wr / s, "skirt_B": wb / s, "skirt_F": wf / s}


def w_skirt(p):
    """Waist -> hips, lower -> skirt bones."""
    if p.z >= 1.56:
        return W("hips")
    t = clamp01((1.56 - p.z) / 0.42)
    sec = w_skirt_sector(p.x, p.y)
    w = {"hips": 1.0 - t * 0.72}
    for k, v in sec.items():
        if v > 0.001:
            w[k] = v * t * 0.72
    return norm_w(w)


def fold_color(base_hex, dark_hex, light_hex, fold, z):
    """Bake pleat/fold shading into vertex colour."""
    if fold >= 0.0:
        return Cmix(base_hex, light_hex, clamp01(fold) * 0.72)
    return Cmix(base_hex, dark_hex, clamp01(-fold) * 0.8)


def build_dress(phase):
    detail = phase != "A"
    d = acc("Dress")
    # ---- bodice (off-shoulder corset bodice with shell thickness) ----
    levels = [
        (1.60, 0.222, 0.168, 0.0),
        (1.66, 0.235, 0.174, 0.0),
        (1.74, 0.255, 0.186, 0.005),
        (1.84, 0.292, 0.205, 0.010),
        (1.93, 0.325, 0.212, 0.010),
        (1.995, 0.335, 0.205, 0.006),
    ]
    thick = 0.024
    n = 36
    rings = []
    for (z, rx, ry, cy) in levels:
        rings.append(ellipse_ring(0, cy, z, rx, ry, n))
    # inner shell descending
    for (z, rx, ry, cy) in reversed(levels):
        rings.append(ellipse_ring(0, cy, z, max(0.02, rx - thick), max(0.02, ry - thick), n))

    def bodice_col(p):
        # subtle vertical seam colour variation + darker under-bust
        if p.z > 1.96:
            return Cmix(PAL["dress"], PAL["dress_light"], 0.35)
        if p.y < -0.05 and abs(p.x) < 0.11 and 1.68 < p.z < 1.93:
            return C(PAL["dress_light"])  # back lacing panel
        fold = 0.35 * math.cos(p.x * 16.0) * clamp01((p.z - 1.62) / 0.3)
        return fold_color(PAL["dress"], PAL["dress_dark"], PAL["dress_light"], fold, p.z)

    def bodice_w(p):
        if p.z >= 1.9:
            return W("chest")
        if p.z >= 1.7:
            return wmix(W("spine"), W("chest"), clamp01((p.z - 1.7) / 0.2))
        return wmix(W("hips"), W("spine"), clamp01((p.z - 1.6) / 0.1))

    # rings path: outer top->bottom then inner bottom->top then close
    # build as separate loft: outer, top rim, inner, bottom cap handled
    outer_rings = []
    for (z, rx, ry, cy) in levels:
        outer_rings.append(ellipse_ring(0, cy, z, rx, ry, n))
    # add top rim & inner
    inner_rings = []
    for (z, rx, ry, cy) in reversed(levels):
        inner_rings.append(ellipse_ring(0, cy, z, rx - thick, ry - thick, n))
    all_rings = outer_rings + inner_rings
    add_loft(d, "M_Dress", all_rings, bodice_col, bodice_w, cap_start=False, cap_end=False, smooth=True)
    # close top rim & bottom rim with quads
    top_out = outer_rings[-1]
    top_in = inner_rings[0]
    bot_out = outer_rings[0]
    bot_in = inner_rings[-1]
    rim_verts = top_out + top_in + bot_out + bot_in
    rim_faces = []

    def idx(o, layer, i):
        return layer * n + i

    for i in range(n):
        j = (i + 1) % n
        # top rim (layer0 out, layer1 in)
        rim_faces.append((0 * n + i, 0 * n + j, 1 * n + j, 1 * n + i))
        # bottom rim
        rim_faces.append((2 * n + i, 2 * n + j, 3 * n + j, 3 * n + i))
    d.add(rim_verts, rim_faces, "M_Dress", Cmix(PAL["dress"], PAL["dress_dark"], 0.35), bodice_w, smooth=False)

    # ---- waist belt (black) ----
    belt_levels = [(1.605, 0.238, 0.178, 0.0), (1.625, 0.243, 0.181, 0.0), (1.67, 0.245, 0.182, 0.0), (1.692, 0.240, 0.178, 0.0)]
    add_ellipse_loft(d, "M_Black", belt_levels, lambda p: Cmix(PAL["black"], PAL["black_soft"], 0.45), W("spine"), n=36)
    # thin border piping on belt
    add_ellipse_loft(d, "M_Accent", [(1.684, 0.243, 0.181, 0.0), (1.693, 0.244, 0.182, 0.0)], C(PAL["lace"]), W("spine"), n=36, cap_start=False, cap_end=False)

    # ---- layered skirt ----
    build_skirt(d, detail)


def build_skirt(d, detail):
    # A) base skirt shell (pleated, wavy hem) closed with inner lining
    n = 64
    k_pleat = 10
    segs = [
        # z, r_base (x), y_scale, pleat_amp, wave_amp, w
        (1.60, 0.228, 0.80, 0.010, 0.0),
        (1.52, 0.295, 0.82, 0.014, 0.0),
        (1.40, 0.385, 0.84, 0.020, 0.008),
        (1.28, 0.470, 0.86, 0.028, 0.018),
        (1.175, 0.535, 0.88, 0.036, 0.030),
    ]
    outer_rings = []
    inner_rings = []
    for si, (z, r, ys, pamp, wamp) in enumerate(segs):
        ring = []
        for j in range(n):
            th = 2 * math.pi * j / n
            # folds: primary 10 pleats + soft secondary 3-wave asymmetry
            fold = math.cos(k_pleat * th + 0.35 * math.sin(3 * th))
            zz = z
            if si == len(segs) - 1:
                zz = z + wamp * math.sin(5 * th + 0.6) + 0.45 * wamp * math.sin(11 * th + 0.2)
            rad = r * (1.0 + pamp * fold)
            ring.append(Vector((rad * math.cos(th), rad * ys * math.sin(th), zz)))
        outer_rings.append(ring)

    def skirt_col_factory(rings_for_norm=None):
        pass

    def base_skirt_col(p):
        th = math.atan2(p.y / 0.86, p.x)
        fold = math.cos(k_pleat * th + 0.35 * math.sin(3 * th))
        deep = clamp01((1.60 - p.z) / 0.45)
        t = 0.45 + deep * 0.25
        col = fold_color(PAL["dress"], PAL["dress_dark"], PAL["dress_light"], fold * (0.45 + 0.35 * deep), p.z)
        # slightly darker toward waist
        return Cmix_raw(col, C(PAL["dress"]), clamp01((p.z - 1.45) / 0.2) * 0.25)

    # inner lining rings
    inner_rings = []
    for si in range(len(segs) - 1, -1, -1):
        z, r, ys, pamp, wamp = segs[si]
        ring = outer_rings[si]
        # offset inward by 0.018 along horizontal normal
        ir = []
        for p in ring:
            rad = math.hypot(p.x / max(1e-4, 1.0), p.y / ys)
            if rad > 1e-5:
                dx, dy = p.x / rad, p.y / ys / rad
            else:
                dx, dy = 0.0, 0.0
            ir.append(Vector((p.x - dx * 0.030, p.y - dy * ys * 0.030, p.z + (0.02 if si == len(segs) - 1 else 0.0))))
        inner_rings.append(ir)
    # rings must be ordered along a strip: outer top->hem then inner hem->top
    all_rings = outer_rings + inner_rings
    add_loft(d, "M_Dress", all_rings, base_skirt_col, w_skirt, cap_start=False, cap_end=False, smooth=True)
    # close top rim (waist) and bottom hem rim
    n64 = n
    top_out = outer_rings[0]
    top_in = inner_rings[-1]
    hem_out = outer_rings[-1]
    hem_in = inner_rings[0]

    def rim(ring_a, ring_b, col_a, col_b):
        verts = list(ring_a) + list(ring_b)
        faces = []
        for j in range(n64):
            j2 = (j + 1) % n64
            faces.append((j, j2, n64 + j2, n64 + j))
        cols = [col_a(p) for p in ring_a] + [col_b(p) for p in ring_b]
        d.add(verts, faces, "M_Dress", cols, lambda p: w_skirt(p), smooth=False)

    rim(top_out, top_in, base_skirt_col, lambda p: Cmix(PAL["dress_dark"], PAL["dress_deep"], 0.4))
    rim(hem_out, hem_in, base_skirt_col, lambda p: Cmix(PAL["dress_dark"], PAL["dress_deep"], 0.45))

    # B) ruffles: two layered wavy frill bands with their own thickness
    def add_ruffle(z_top, r_top, z_bot, r_bot, ys, k, amp, pamp, base_hex, dark_hex, light_hex, bone_w=w_skirt, phase_shift=0.0, thick=0.026, n=64):
        m = 5
        outer = []
        for i in range(m):
            t = i / (m - 1)
            z = z_top + (z_bot - z_top) * t
            r = r_top + (r_bot - r_top) * (t ** 0.85)
            ring = []
            for j in range(n):
                th = 2 * math.pi * j / n
                fold = math.cos(k * th + phase_shift + 0.4 * math.sin(4 * th))
                wav = amp * t * math.sin(5 * th + 0.7 + phase_shift) + 0.4 * amp * t * math.sin(9 * th)
                rad = r * (1.0 + pamp * (0.35 + 0.65 * t) * fold)
                # flare tips outward at the bottom
                ring.append(Vector((rad * math.cos(th), ys * rad * math.sin(th), z + wav)))
            outer.append(ring)
        inner = []
        for i in range(m - 1, -1, -1):
            t = i / (m - 1)
            ring = outer[i]
            ir = []
            for p in ring:
                rad = math.hypot(p.x, p.y / ys)
                ir.append(Vector((p.x * (1 - thick / max(rad, 0.04)), p.y * (1 - thick / max(rad, 0.04)), p.z + 0.012 * (1 - t))))
            inner.append(ir)

        def rcol(p):
            th = math.atan2(p.y / ys, p.x)
            fold = math.cos(k * th + phase_shift + 0.4 * math.sin(4 * th))
            return fold_color(base_hex, dark_hex, light_hex, fold, p.z)

        rings = outer + inner
        add_loft(d, "M_Dress", rings, rcol, bone_w, cap_start=False, cap_end=False, smooth=True)
        # rims
        for ring_a, ring_b, ca, cb in ((outer[0], inner[-1], rcol, lambda p: C(PAL["dress_dark"])), (outer[-1], inner[0], rcol, lambda p: C(PAL["dress_dark"]))):
            verts = list(ring_a) + list(ring_b)
            faces = []
            for j in range(n):
                j2 = (j + 1) % n
                faces.append((j, j2, n + j2, n + j))
            d.add(verts, faces, "M_Dress", [ca(p) for p in ring_a] + [cb(p) for p in ring_b], bone_w, smooth=False)

    # upper ruffle tier
    add_ruffle(1.395, 0.405, 1.205, 0.565, 0.87, 12, 0.034, 0.035, PAL["dress"], PAL["dress_dark"], PAL["dress_light"], w_skirt, 0.3)
    # bottom ruffle tier (larger flare, wavy hem)
    add_ruffle(1.275, 0.47, 1.075, 0.615, 0.88, 14, 0.038, 0.032, PAL["dress"], PAL["dress_dark"], PAL["dress_hi"], w_skirt, 0.9)

    # C) long asymmetric draped panels (left + right rear/sides, pointed wavy ends)
    def add_panel(side, theta_center_deg, len_bottom, width_deg=34.0, r_top=0.30, r_bot=0.57, bone="skirt_B", z_top=1.54, ys=0.84, phase_shift=0.0):
        ns = 11  # across width
        nt = 7   # down length
        lat_t = 2 * math.pi * 0  # placeholder
        theta_c = math.radians(theta_center_deg)
        half_w = math.radians(width_deg * 0.5)
        grid_o = []
        grid_i = []
        for it in range(nt):
            t = it / (nt - 1)
            z = z_top + (len_bottom - z_top) * t
            rr = r_top + (r_bot - r_top) * (t ** 1.25)
            row_o = []
            for iu in range(ns):
                u = iu / (ns - 1)
                # taper toward bottom (pointed/leaf-like end) with slightly uneven hem
                taper = 1.0 - 0.55 * (t ** 2.2)
                th = theta_c + (u - 0.5) * 2.0 * half_w * taper
                fold = math.cos(3.0 * math.pi * (u - 0.5) + phase_shift) * 0.018 * (0.4 + t)
                rad = rr + fold
                # lower edge pointed at center with wave
                zz = z + (math.sin(math.pi * u) - 0.4) * 0.06 * (t ** 3) * (-1.0)
                # slight asymmetry on hem
                x = rad * math.cos(th)
                y = rad * ys * math.sin(th)
                row_o.append(Vector((x, y, zz)))
            grid_o.append(row_o)
        # inner layer offset toward axis
        for it in range(nt - 1, -1, -1):
            row_i = []
            for p in grid_o[it]:
                rad = math.hypot(p.x, p.y / ys)
                k = max(0.0, (rad - 0.028) / max(rad, 1e-4))
                row_i.append(Vector((p.x * k, p.y * k, p.z + 0.01)))
            grid_i.append(row_i)

        def pcol(p):
            # folds across panel
            th = math.atan2(p.y / ys, p.x)
            u = (th - theta_c) / (2.0 * half_w) + 0.5
            fold = math.cos(3.0 * math.pi * (u - 0.5) + phase_shift)
            return fold_color(PAL["dress"], PAL["dress_dark"], PAL["dress_light"], fold * 0.65, p.z)

        def pw(p, b=bone):
            t = clamp01((z_top - p.z) / max(0.05, z_top - len_bottom))
            # upper edge hips, rest panel bone
            return wmix(W("hips"), W(b), clamp01(0.25 + t * 0.75))

        verts = []
        faces = []
        cols = []
        ws = []
        rows = grid_o + grid_i
        for row in rows:
            for p in row:
                verts.append(p)
                cols.append(pcol(p))
                ws.append(pw(p))
        for it in range(len(rows) - 1):
            for iu in range(ns - 1):
                a = it * ns + iu
                b = a + 1
                c = a + ns
                dd = c + 1
                faces.append((a, b, dd, c))
        d.add(verts, faces, "M_Dress", cols, ws, smooth=True)
        # rim edges: side & bottom edges
        edge_pairs = []
        for it in range(nt - 1):
            edge_pairs.append((it * ns + 0, it * ns + ns))
            edge_pairs.append((it * ns + ns - 1, it * ns + 2 * ns - 1))
        # bottom edge between outer bottom row and inner bottom row
        grid_all_len = nt
        for iu in range(ns - 1):
            edge_pairs.append(((nt - 1) * ns + iu, len(grid_o) * ns + iu))
        # top edge
        for iu in range(ns - 1):
            edge_pairs.append((iu, (len(grid_o) + (nt - 1)) * ns + iu))
        # Note inner rows are appended in reversed order: row index len(grid_o)+k corresponds to original it = nt-1-k
        ef = []
        for (a, b) in edge_pairs:
            ef.append((a, b))
        # add simple thick edge tubes along perimeter
        for iu in range(ns):
            # outer bottom row to inner bottom row (first row of grid_i)
            pa = rows[nt - 1][iu]
            pb = rows[len(grid_o)][iu]
            loft_path(d, "M_Dress", [pa, pb], [0.018, 0.018], C(PAL["dress_dark"]), pw, sides=6)
        for side_u in (0, ns - 1):
            line = [grid_o[it][side_u] for it in range(nt)] + [grid_i[0][side_u]]
            loft_path(d, "M_Dress", line, [(0.017, 0.02)] * len(line), Cmix(PAL["dress_dark"], PAL["dress"], 0.3), pw, sides=8)

    # left rear panel longer, right rear panel slightly shorter
    add_panel(-1, -118.0, 0.855, 35.0, 0.29, 0.585, "skirt_B", phase_shift=0.2)
    add_panel(1, -62.0, 0.915, 34.0, 0.29, 0.575, "skirt_B", phase_shift=1.4)
    # extra rear-centre short drape piece for layered silhouette
    add_panel(-1, -90.0, 1.005, 30.0, 0.30, 0.545, "skirt_B", z_top=1.52, phase_shift=2.4)


def build_sleeves(phase):
    s = acc("Sleeves")
    detail = phase != "A"
    for side in (-1, 1):
        sfx = "L" if side < 0 else "R"
        if side < 0:
            pts = [Vector((-0.345, 0.01, 1.955)), Vector((-0.378, 0.025, 1.86)), Vector((-0.43, 0.05, 1.71)),
                   Vector((-0.475, 0.085, 1.56)), Vector((-0.515, 0.12, 1.42)), Vector((-0.535, 0.14, 1.335))]
            rad = [(0.12, 0.115), (0.15, 0.145), (0.145, 0.14), (0.16, 0.155), (0.185, 0.18), (0.195, 0.185)]
            ws = [{"upper_arm_L": 0.55, "chest": 0.45}, {"upper_arm_L": 1.0}, {"upper_arm_L": 0.6, "forearm_L": 0.4},
                  {"forearm_L": 0.9, "upper_arm_L": 0.1}, {"forearm_L": 0.7, "hand_L": 0.3}, {"hand_L": 0.75, "forearm_L": 0.25}]
        else:
            pts = [Vector((0.345, 0.01, 1.955)), Vector((0.38, 0.03, 1.86)), Vector((0.438, 0.055, 1.72)),
                   Vector((0.485, 0.085, 1.60)), Vector((0.53, 0.115, 1.50)), Vector((0.556, 0.13, 1.43))]
            rad = [(0.12, 0.115), (0.15, 0.145), (0.145, 0.14), (0.16, 0.155), (0.18, 0.175), (0.19, 0.18)]
            ws = [{"upper_arm_R": 0.55, "chest": 0.45}, {"upper_arm_R": 1.0}, {"upper_arm_R": 0.6, "forearm_R": 0.4},
                  {"forearm_R": 0.9, "upper_arm_R": 0.1}, {"forearm_R": 0.7, "hand_R": 0.3}, {"hand_R": 0.75, "forearm_R": 0.25}]

        def scol(p):
            ang = math.atan2(p.y - 0.05, p.x - side * 0.43)
            fold = math.cos(ang * 5.0 + 0.5) * 0.5
            # lighter flare toward cuff, darker folds
            return fold_color(PAL["dress"], PAL["dress_dark"], PAL["dress_light"], fold * clamp01(abs(p.z - 1.55) * 3.0 + 0.2), p.z)

        # wave cuff radius by phases
        loft_path(s, "M_Dress", pts, rad, scol, ws, sides=20)
        # inner dark cuff opening ring near end
        cuff_c = pts[-1] - (pts[-1] - pts[-2]).normalized() * 0.03
        cuff_dir = (pts[-1] - pts[-2]).normalized()
        loft_path(s, "M_Dress", [cuff_c, cuff_c + cuff_dir * 0.015, cuff_c + cuff_dir * 0.03],
                  [rad[-1][0] * 0.97, rad[-1][0] * 0.90, rad[-1][0] * 0.83], C(PAL["dress_dark"]), W("hand_" + sfx), sides=20, cap_start=False, cap_end=False)
        # cuff trim line (darker band near sleeve mouth)
        loft_path(s, "M_Black", [pts[-1] - cuff_dir * 0.045, pts[-1] - cuff_dir * 0.012],
                  [(rad[-1][0] * 1.005, rad[-1][1] * 1.005), (rad[-1][0] * 1.005, rad[-1][1] * 1.005)],
                  Cmix(PAL["black"], PAL["dress_dark"], 0.4), W("hand_" + sfx), sides=20, cap_start=False, cap_end=False)


# ---------------------------------------------------------------------------
# Build: stockings & boots
# ---------------------------------------------------------------------------
def build_legwear(phase):
    detail = phase != "A"
    lg = acc("Legs")
    for side in (-1, 1):
        sx = side * 0.165
        sfx = "L" if side < 0 else "R"
        # stocking tube from boot top to upper thigh
        levels = [
            (0.46, 0.078, 0.082, 0.012, sx),
            (0.54, 0.083, 0.090, 0.015, sx),
            (0.66, 0.092, 0.100, 0.010, sx),
            (0.78, 0.100, 0.108, 0.005, sx),
            (0.90, 0.108, 0.114, 0.0, sx),
            (1.00, 0.117, 0.121, 0.0, sx),
            (1.085, 0.123, 0.126, 0.002, sx),
        ]

        def stock_col(p):
            # slightly sheer warm highlights along center/back, darker edges
            t = clamp01((p.z - 0.48) / 0.6)
            return Cmix(PAL["stocking_dark"], PAL["stocking"], 0.35 + 0.45 * t)

        def stock_w(p):
            if p.z > 0.87:
                return W("thigh_" + sfx)
            if p.z > 0.76:
                return wmix(W("shin_" + sfx), W("thigh_" + sfx), clamp01((p.z - 0.76) / 0.11))
            return W("shin_" + sfx)

        add_ellipse_loft(lg, "M_Black", levels, stock_col, stock_w, n=20)
        # stocking top band (darker lace edge)
        add_ellipse_loft(lg, "M_Black", [(1.060, 0.127, 0.130, 0.002, sx), (1.088, 0.128, 0.131, 0.002, sx), (1.10, 0.124, 0.127, 0.002, sx)],
                         lambda p: Cmix(PAL["stocking_dark"], PAL["black"], 0.45), W("thigh_" + sfx), n=20)
        if detail:
            # lace trim ring at stocking top
            for k in range(12):
                th = 2 * math.pi * k / 12
                cx = sx + 0.128 * math.cos(th)
                cy = 0.002 + 0.131 * math.sin(th)
                add_sphere(lg, "M_Black", (cx, cy, 1.092), (0.018, 0.022, 0.022), C(PAL["stocking_dark"]), W("thigh_" + sfx), seg=8, rings=5)
        # boots: build with foot/shin weights
        def boot_w(p, sfx=sfx):
            if p.z <= 0.20:
                return W("foot_" + sfx)
            if p.z <= 0.44:
                return wmix(W("foot_" + sfx), W("shin_" + sfx), clamp01((p.z - 0.20) / 0.24))
            return wmix(W("shin_" + sfx), W("foot_" + sfx), clamp01((0.58 - p.z) / 0.4) * 0.25)
        black = C(PAL["black"])
        soft = C(PAL["black_soft"])
        hi = C(PAL["black_hi"])
        # thick platform sole
        add_box(lg, "M_Black", (sx, 0.06, 0.055), (0.235, 0.37, 0.11), Cmix(PAL["black"], PAL["black_soft"], 0.25), boot_w, bevel=0.035, smooth=True)
        # welt strip
        add_box(lg, "M_Black", (sx, 0.06, 0.112), (0.245, 0.375, 0.04), soft, boot_w, bevel=0.015, smooth=True)
        # heel block visible from back
        add_box(lg, "M_Black", (sx, -0.075, 0.062), (0.22, 0.16, 0.125), Cmix(PAL["black"], PAL["black_soft"], 0.35), boot_w, bevel=0.022, smooth=True)
        # foot / toe upper
        add_sphere(lg, "M_Black", (sx, 0.10, 0.195), (0.118, 0.20, 0.115), lambda p: Cmix(PAL["black_soft"], PAL["black"], 0.4), boot_w, seg=20, rings=12)
        # toe cap ridge
        add_sphere(lg, "M_Black", (sx, 0.235, 0.175), (0.102, 0.10, 0.085), Cmix(PAL["black"], PAL["black_soft"], 0.45), boot_w, seg=16, rings=10)
        # ankle / shaft loft
        add_ellipse_loft(lg, "M_Black", [
            (0.15, 0.108, 0.135, 0.035, sx),
            (0.22, 0.104, 0.115, 0.015, sx),
            (0.32, 0.113, 0.120, 0.008, sx),
            (0.44, 0.125, 0.130, 0.002, sx),
            (0.515, 0.134, 0.136, 0.0, sx),
        ], lambda p: Cmix(PAL["black_soft"], PAL["black"], 0.35 + 0.25 * clamp01((p.z - 0.2) / 0.3)), boot_w, n=22)
        # slouchy cuff (wide folded top rim)
        add_ellipse_loft(lg, "M_Black", [
            (0.455, 0.128, 0.132, 0.0, sx),
            (0.48, 0.146, 0.146, 0.0, sx),
            (0.53, 0.151, 0.148, 0.0, sx),
            (0.565, 0.138, 0.137, 0.0, sx),
            (0.565, 0.112, 0.112, 0.0, sx),
        ], lambda p: Cmix(PAL["black"], PAL["black_soft"], 0.55), boot_w, n=22)
        if detail:
            # straps + buckles (thick chunky straps with metal-grey buckles)
            for (zz, rr, title) in ((0.27, 0.118, "strap_mid"), (0.37, 0.131, "strap_top")):
                add_ellipse_loft(lg, "M_Black", [(zz - 0.024, rr, rr * 1.02, 0.006, sx), (zz + 0.024, rr, rr * 1.02, 0.006, sx)],
                                 C(PAL["black_soft"]), boot_w, n=22, cap_start=False, cap_end=False)
                # buckle at outer/back side
                bx = sx + side * (rr + 0.010)
                add_box(lg, "M_Accent", (bx, 0.03, zz), (0.026, 0.065, 0.06), C(PAL["metal"]), boot_w, bevel=0.012)
                add_box(lg, "M_Black", (bx + side * 0.012, 0.03, zz), (0.014, 0.032, 0.03), C(PAL["black"]), boot_w, bevel=0.006)
            # front laces / eyelets & small bow at front of boot
            for k in range(3):
                zc = 0.23 + k * 0.058
                yc = 0.128 - k * 0.007
                for jj in range(2):
                    add_sphere(lg, "M_Accent", (sx + (jj * 2 - 1) * 0.052, yc + 0.034, zc), (0.014, 0.014, 0.014), C(PAL["metal"]), boot_w, seg=8, rings=5)
                loft_path(lg, "M_Black", [Vector((sx - 0.052, yc + 0.048, zc)), Vector((sx, yc + 0.062, zc + 0.012)), Vector((sx + 0.052, yc + 0.048, zc))],
                          [(0.011, 0.009)] * 3, C(PAL["stocking_dark"]), W("foot_" + sfx), sides=6)
                loft_path(lg, "M_Black", [Vector((sx - 0.052, yc + 0.048, zc + 0.05)), Vector((sx, yc + 0.060, zc + 0.038)), Vector((sx + 0.052, yc + 0.048, zc + 0.05))],
                          [(0.011, 0.009)] * 3, C(PAL["stocking_dark"]), W("foot_" + sfx), sides=6)
            # small boot bow at outer cuff
            add_bow_simple(lg, Vector((sx + side * 0.143, -0.015, 0.505)), side, 0.085, C(PAL["black"]), C(PAL["black_soft"]), "shin_" + sfx, back_facing=True)


def add_bow_simple(a, center, side, size, col_loop, col_knot, bone, back_facing=True, tails=0.0):
    """Small helper used for boot bows; main bows built in build_accessories."""
    w = W(bone)
    cx, cy, cz = center
    for s in (-1, 1):
        # loop: flattened teardrop
        pts = [Vector((cx, cy, cz)), Vector((cx + s * size * 0.55, cy - 0.005, cz + size * 0.32)),
               Vector((cx + s * size * 0.95, cy - 0.010, cz + size * 0.0)), Vector((cx + s * size * 0.5, cy - 0.012, cz - size * 0.30)),
               Vector((cx, cy, cz))]
        loft_path(a, "M_Black", pts, [(0.022, 0.032), (0.045, 0.036), (0.050, 0.032), (0.038, 0.028), (0.020, 0.024)], col_loop, w, sides=8, x_hint=Vector((0, 1, 0)))
    add_sphere(a, "M_Black", (cx, cy - 0.008, cz), (size * 0.16, 0.032, size * 0.19), col_knot, w, seg=10, rings=6)
    if tails > 0.0:
        for s in (-1, 1):
            pts = [Vector((cx + s * 0.015, cy - 0.006, cz - 0.01)), Vector((cx + s * 0.045, cy - 0.02, cz - tails * 0.45)), Vector((cx + s * 0.07, cy - 0.04, cz - tails))]
            loft_path(a, "M_Black", pts, [(0.024, 0.014), (0.028, 0.014), (0.02, 0.012)], col_loop, w, sides=8)


# ---------------------------------------------------------------------------
# Build: staff (independent Staff object, weighted 100% to 'staff' bone)
# ---------------------------------------------------------------------------
STAFF_BOTTOM = Vector((0.330, 0.035, 0.075))
STAFF_ORB = Vector((0.750, 0.035, 2.190))
STAFF_TOP = STAFF_BOTTOM + (STAFF_ORB - STAFF_BOTTOM) * ((2.52 - STAFF_BOTTOM.z) / (STAFF_ORB.z - STAFF_BOTTOM.z))
STAFF_GRIP = STAFF_BOTTOM + (STAFF_ORB - STAFF_BOTTOM) * ((1.405 - STAFF_BOTTOM.z) / (STAFF_ORB.z - STAFF_BOTTOM.z))


def staff_axis_pt(z, dx=0.0, dy=0.0):
    """Point on the staff axis at height z (tilted line bottom -> top)."""
    t = (z - STAFF_BOTTOM.z) / (STAFF_TOP.z - STAFF_BOTTOM.z)
    p = STAFF_BOTTOM.lerp(STAFF_TOP, t)
    return Vector((p.x + dx, p.y + dy, z))


def staff_side_dir():
    v = Vector((STAFF_TOP.x - STAFF_BOTTOM.x, 0.0, STAFF_TOP.z - STAFF_BOTTOM.z))
    v.normalize()
    # perpendicular in XZ plane pointing outward/right
    return Vector((v.z, 0.0, -v.x)).normalized()


def build_staff(phase):
    detail = phase != "A"
    st = acc("Staff")
    w = W("staff")
    sd = staff_side_dir()  # roughly (+X, 0, -Z) perpendicular; pointing outward-right
    # shaft (thin, tapered), from z=0.24 to z=2.0
    zs = [0.26, 0.55, 0.95, 1.4, 1.75, 2.00, 2.16]
    pts = [staff_axis_pt(z) for z in zs]
    radii = [0.036, 0.038, 0.035, 0.034, 0.036, 0.040, 0.052]
    loft_path(st, "M_Black", pts, radii, lambda p: Cmix(PAL["black_soft"], PAL["black"], clamp01((p.z - 0.3) / 1.8) * 0.5), w, sides=12)
    # bottom spike (elongated pointed finial)
    add_cone(st, "M_Black", staff_axis_pt(0.275), staff_axis_pt(0.075), 0.048, 0.004,
             lambda p: Cmix(PAL["black_soft"], PAL["black_hi"], clamp01((0.27 - p.z) / 0.2) * 0.6), w, sides=10,
             mid=[(staff_axis_pt(0.22), 0.062), (staff_axis_pt(0.15), 0.048)])
    # collar rings along shaft
    for zc, rr, mat, col in ((0.30, 0.048, "M_Accent", PAL["metal"]), (0.92, 0.043, "M_Black", PAL["black_soft"]),
                             (1.20, 0.041, "M_Black", PAL["black_soft"]), (1.86, 0.048, "M_Black", PAL["black_soft"]),
                             (2.04, 0.062, "M_Black", PAL["black_soft"])):
        add_ellipse_loft(st, mat, [(zc - 0.022, rr, rr, staff_axis_pt(zc).y, staff_axis_pt(zc).x),
                                   (zc + 0.022, rr, rr, staff_axis_pt(zc).y, staff_axis_pt(zc).x)],
                         C(col), w, n=14)
    # helical wrap bands on shaft (subtle) - 3 diagonal rings
    if detail:
        for zc in (0.55, 0.74, 1.10, 1.62):
            # small diagonal ribbon wrap
            p0 = staff_axis_pt(zc)
            ringpts = []
            for k in range(10):
                th = 2 * math.pi * k / 10
                ringpts.append(p0 + Vector((0.041 * math.cos(th), 0.041 * math.sin(th), 0.0)) + Vector((0, 0, 0.035 * math.sin(th + 0.8))))
            ringpts.append(ringpts[0])
            loft_path(st, "M_Black", ringpts, [(0.012, 0.012)] * len(ringpts), C(PAL["black_soft"]), w, sides=6)
    # orb sphere (emissive magenta) + subtle inner core
    add_sphere(st, "M_Orb", STAFF_ORB, (0.155, 0.155, 0.160), lambda p: Cmix_raw(C(PAL["orb"]), C(PAL["orb_deep"]), clamp01(0.5 - (p.z - STAFF_ORB.z) * 2.0) * 0.45), w, seg=28, rings=18)
    # orb bright highlight patch (non-emissive accent white-pink) on upper-left front (facing back camera at -Y)
    hl_c = STAFF_ORB + Vector((-0.045, -0.145, 0.05))
    add_sphere(st, "M_Accent", hl_c, (0.055, 0.018, 0.070), C(PAL["orb_hi"]), w, seg=14, rings=8, rot=(0, math.radians(-18), 0))
    add_sphere(st, "M_Accent", hl_c + Vector((0.060, -0.010, 0.055)), (0.018, 0.012, 0.020), C(PAL["white"]), w, seg=10, rings=6)
    # claw / bat-wing frame around orb
    # left (outward-left of orb, -sd side) big curved prong
    def P_orb(sx, y, sz):
        return Vector((STAFF_ORB.x + sx, STAFF_ORB.y + y, STAFF_ORB.z + sz))

    # cradle/cup under orb (curved arc across bottom)
    arc_pts = []
    for k in range(11):
        ang = math.radians(200 + 140 * k / 10)  # around bottom from left to right
        arc_pts.append(P_orb(0.19 * math.cos(ang), 0.0, 0.19 * math.sin(ang) * 0.86))
    loft_path(st, "M_Black", arc_pts, [(0.042, 0.048)] * len(arc_pts),
              lambda p: Cmix(PAL["black"], PAL["black_hi"], clamp01(abs(p.x - STAFF_ORB.x) / 0.2) * 0.5), w, sides=10)
    # left prong: outer-left, sweeping upward to a sharp tip above orb
    left_ctrl = [
        (P_orb(-0.085, 0.005, -0.125), 0.075),
        (P_orb(-0.235, 0.01, -0.075), 0.068),
        (P_orb(-0.305, 0.015, 0.060), 0.055),
        (P_orb(-0.295, 0.01, 0.185), 0.038),
        (P_orb(-0.205, 0.0, 0.320), 0.022),
        (P_orb(-0.115, -0.005, 0.405), 0.004),
    ]
    loft_path(st, "M_Black", [c[0] for c in left_ctrl], [c[1] for c in left_ctrl],
              lambda p: Cmix(PAL["black"], PAL["black_hi"], clamp01((p.z - STAFF_ORB.z + 0.1) / 0.45) * 0.65), w, sides=12)
    # right prong: out-right & up, slightly shorter, sharper
    right_ctrl = [
        (P_orb(0.085, 0.005, -0.125), 0.075),
        (P_orb(0.225, 0.01, -0.060), 0.065),
        (P_orb(0.305, 0.015, 0.085), 0.050),
        (P_orb(0.295, 0.01, 0.210), 0.034),
        (P_orb(0.225, 0.0, 0.335), 0.020),
        (P_orb(0.140, -0.005, 0.430), 0.004),
    ]
    loft_path(st, "M_Black", [c[0] for c in right_ctrl], [c[1] for c in right_ctrl],
              lambda p: Cmix(PAL["black"], PAL["black_hi"], clamp01((p.z - STAFF_ORB.z + 0.1) / 0.45) * 0.65), w, sides=12)
    # small inner spikes along left/right of orb (claws gripping)
    add_cone(st, "M_Black", P_orb(-0.13, 0.0, 0.10), P_orb(-0.115, 0.0, 0.185), 0.034, 0.004, C(PAL["black_soft"]), w, sides=8,
             mid=[(P_orb(-0.14, 0.0, 0.145), 0.026)])
    add_cone(st, "M_Black", P_orb(0.13, 0.0, 0.10), P_orb(0.112, 0.0, 0.19), 0.034, 0.004, C(PAL["black_soft"]), w, sides=8,
             mid=[(P_orb(0.14, 0.0, 0.15), 0.026)])
    if detail:
        # top inner spikes + little wing notches on the frame
        add_cone(st, "M_Black", P_orb(-0.09, 0.0, -0.16), P_orb(-0.17, 0.0, -0.23), 0.028, 0.004, C(PAL["black"]), w, sides=8)
        add_cone(st, "M_Black", P_orb(0.09, 0.0, -0.16), P_orb(0.17, 0.0, -0.23), 0.028, 0.004, C(PAL["black"]), w, sides=8)
        # crescent barbs on outer prongs
        add_cone(st, "M_Black", P_orb(-0.275, 0.01, 0.10), P_orb(-0.40, 0.0, 0.10), 0.030, 0.004, C(PAL["black_soft"]), w, sides=8,
                 mid=[(P_orb(-0.335, 0.005, 0.09), 0.024)])
        add_cone(st, "M_Black", P_orb(0.275, 0.01, 0.11), P_orb(0.39, 0.0, 0.13), 0.028, 0.004, C(PAL["black_soft"]), w, sides=8,
                 mid=[(P_orb(0.33, 0.005, 0.115), 0.022)])
    # head collar / crown base between orb and shaft
    add_ellipse_loft(st, "M_Black", [
        (1.985, 0.060, 0.060, staff_axis_pt(1.985).y, staff_axis_pt(1.985).x),
        (2.02, 0.085, 0.075, STAFF_ORB.y, STAFF_ORB.x - 0.015),
        (2.06, 0.075, 0.065, STAFF_ORB.y, STAFF_ORB.x - 0.008),
        (2.10, 0.045, 0.045, STAFF_ORB.y, STAFF_ORB.x - 0.004),
    ], Cmix(PAL["black"], PAL["black_hi"], 0.35), w, n=14)
    # little black spikes around orb base collar
    for dx in (-0.075, 0.0, 0.075):
        add_cone(st, "M_Black", Vector((STAFF_ORB.x + dx * 0.85, STAFF_ORB.y, STAFF_ORB.z - 0.17)), Vector((STAFF_ORB.x + dx * 1.55, STAFF_ORB.y, STAFF_ORB.z - 0.245)), 0.028, 0.003, C(PAL["black"]), w, sides=8)
    # pink heart/gem below orb set in black bezel
    gem_c = Vector((STAFF_ORB.x - 0.035, STAFF_ORB.y - 0.055, STAFF_ORB.z - 0.275))
    # bezel plate (black diamond) facing back camera (-Y)
    bez_c = gem_c + Vector((0.0, 0.018, 0.0))
    add_sphere(st, "M_Black", bez_c, (0.088, 0.036, 0.105), C(PAL["black"]), w, seg=12, rings=8, rot=(0, 0, math.radians(10)))
    # gem: faceted pink heart-ish gem (two lobes + point)
    add_sphere(st, "M_Accent", gem_c + Vector((-0.028, -0.010, 0.026)), (0.040, 0.034, 0.044), C(PAL["pink_gem"]), w, seg=12, rings=8)
    add_sphere(st, "M_Accent", gem_c + Vector((0.028, -0.010, 0.026)), (0.040, 0.034, 0.044), C(PAL["pink_gem"]), w, seg=12, rings=8)
    add_cone(st, "M_Accent", gem_c + Vector((0.0, -0.010, 0.025)), gem_c + Vector((0.0, -0.012, -0.085)), 0.068, 0.004, C(PAL["pink_gem"]), w, sides=10)
    add_sphere(st, "M_Accent", gem_c + Vector((0.015, -0.042, 0.035)), (0.022, 0.012, 0.028), C(PAL["pink_hi"]), w, seg=10, rings=6)
    # small black bat-wing finials beside gem/under orb collar
    for sgn in (-1, 1):
        add_cone(st, "M_Black", Vector((STAFF_ORB.x + sgn * 0.09, STAFF_ORB.y, STAFF_ORB.z - 0.215)),
                 Vector((STAFF_ORB.x + sgn * 0.19, STAFF_ORB.y, STAFF_ORB.z - 0.30)), 0.035, 0.004, C(PAL["black_soft"]), w, sides=8)


# ---------------------------------------------------------------------------
# Build: face (Phase B) and accessories (Phase B)
# ---------------------------------------------------------------------------
def face_surface_y(x, z):
    # approximate front surface of head ellipsoid center (0,0.035,2.40) radii (.335,.315,.355)
    nx = x / 0.335
    nz = (z - 2.40) / 0.355
    v = max(0.0, 1.0 - nx * nx - nz * nz)
    return 0.035 + 0.315 * math.sqrt(v)


def build_face_details():
    hd = acc("Head")
    for side in (-1, 1):
        ex = side * 0.135
        ez = 2.385
        ey = face_surface_y(ex, ez)
        # eye white
        add_sphere(hd, "M_Accent", (ex, ey + 0.004, ez), (0.079, 0.022, 0.092), C(PAL["white"]), W("head"), seg=16, rings=10, rot=(0, 0, math.radians(-side * 16)))
        # iris (purple gradient)
        add_sphere(hd, "M_Accent", (ex - side * 0.004, ey + 0.018, ez - 0.003), (0.062, 0.020, 0.079),
                   lambda p: Cmix(PAL["eye_deep"], PAL["eye_purple"], clamp01((p.z - 2.32) / 0.15)) if p.z < 2.42 else Cmix(PAL["eye_purple"], PAL["eye_hi"], 0.35),
                   W("head"), seg=16, rings=10, rot=(0, 0, math.radians(-side * 16)))
        # pupil
        add_sphere(hd, "M_Black", (ex - side * 0.004, ey + 0.031, ez - 0.004), (0.030, 0.016, 0.050), C(PAL["lash"]), W("head"), seg=14, rings=8, rot=(0, 0, math.radians(-side * 16)))
        # lower iris glow arc (purple-pink crescent)
        add_sphere(hd, "M_Accent", (ex - side * 0.004, ey + 0.036, ez - 0.050), (0.036, 0.010, 0.024), Cmix(PAL["eye_hi"], PAL["white"], 0.25), W("head"), seg=12, rings=6, rot=(0, 0, math.radians(-side * 16)))
        # highlights
        add_sphere(hd, "M_Accent", (ex - side * 0.026, ey + 0.043, ez + 0.035), (0.021, 0.012, 0.026), C(PAL["white"]), W("head"), seg=12, rings=6)
        add_sphere(hd, "M_Accent", (ex + side * 0.022, ey + 0.041, ez - 0.030), (0.011, 0.009, 0.013), C(PAL["white"]), W("head"), seg=10, rings=6)
        # upper eyelash line (thick, with outer flick)
        lash_pts = []
        for k in range(7):
            t = k / 6.0
            lx = ex + side * (-0.085 + 0.175 * t)
            lz = ez + 0.078 * math.sin(t * math.pi * 0.86 + 0.15) + 0.012 + (0.022 if t > 0.82 and side > 0 else 0.0) * (1 if side > 0 else 1)
            # outer corner flick
            if t == 1.0:
                lx = ex + side * 0.105
                lz = ez + 0.080
            lash_pts.append(Vector((lx, face_surface_y(lx, min(lz, 2.55)) + 0.042, lz)))
        lash_rad = [(0.018 if 0 < k < 6 else 0.010, 0.022 if 0 < k < 6 else 0.014) for k in range(7)]
        loft_path(hd, "M_Black", lash_pts, lash_rad, C(PAL["lash"]), W("head"), sides=8)
        # outer corner sharp lash flick
        add_cone(hd, "M_Black", lash_pts[-1], lash_pts[-1] + Vector((side * 0.060, 0.005, 0.032)), 0.018, 0.002, C(PAL["lash"]), W("head"), sides=8)
        # eyebrow (thin dark arc, mostly under bangs)
        brow_pts = []
        for k in range(5):
            t = k / 4.0
            bx = ex + side * (-0.07 + 0.14 * t)
            bz = ez + 0.155 + 0.018 * math.sin(t * math.pi)
            brow_pts.append(Vector((bx, face_surface_y(bx, bz) + 0.022, bz)))
        loft_path(hd, "M_Hair", brow_pts, [(0.012, 0.010)] * 5, C(PAL["hair"]), W("head"), sides=6)
        # blush patch (soft pink)
        bx = side * 0.212
        bz = 2.265
        add_sphere(hd, "M_Accent", (bx, face_surface_y(bx, bz) + 0.006, bz), (0.070, 0.012, 0.028),
                   Cmix(PAL["skin"], PAL["blush"], 0.55), W("head"), seg=14, rings=6, rot=(0, 0, math.radians(-side * 28)))
        # blush hatch lines (tiny darker pink strokes)
        for k in range(2):
            hx = bx + side * (-0.02 + 0.025 * k)
            add_cone(hd, "M_Accent", (hx, face_surface_y(hx, bz) + 0.020, bz - 0.014), (hx + side * 0.015, face_surface_y(hx, bz) + 0.020, bz + 0.018), 0.009, 0.006, Cmix(PAL["blush"], PAL["mouth"], 0.25), W("head"), sides=6)
    # mouth: small soft smile / tiny open mouth
    mz = 2.235
    my = face_surface_y(0, mz) + 0.006
    add_sphere(hd, "M_Accent", (0, my, mz), (0.042, 0.014, 0.022), C(PAL["mouth"]), W("head"), seg=14, rings=6)
    add_cone(hd, "M_Accent", (-0.045, my - 0.002, mz + 0.004), (0.0, my + 0.006, mz + 0.012), 0.009, 0.006, Cmix(PAL["mouth"], PAL["blush"], 0.3), W("head"), sides=6)
    add_cone(hd, "M_Accent", (0.045, my - 0.002, mz + 0.004), (0.0, my + 0.006, mz + 0.012), 0.009, 0.006, Cmix(PAL["mouth"], PAL["blush"], 0.3), W("head"), sides=6)
    # tiny nose hint
    add_sphere(hd, "M_Skin", (0, face_surface_y(0, 2.30) + 0.008, 2.30), (0.018, 0.018, 0.012), Cmix(PAL["skin"], PAL["skin_shade"], 0.6), W("head"), seg=8, rings=5)
    # choker band around neck (front and back)
    add_ellipse_loft(hd, "M_Black", [(2.115, 0.108, 0.100, 0.018, 0.0), (2.14, 0.112, 0.104, 0.018, 0.0), (2.165, 0.106, 0.098, 0.018, 0.0)],
                     C(PAL["black"]), W("neck"), n=20, cap_start=False, cap_end=False)
    # front choker small bow + tiny gem
    add_bow_simple(hd, Vector((0.0, 0.128, 2.132)), 0, 0.075, C(PAL["black"]), C(PAL["black_soft"]), "neck", tails=0.16)


def ribbon_loop(a, mat, center, side, scale, col_loop, col_hi, bone, normal_y=-1.0, z_off=0.0, angle_up=0.0):
    """One bow loop wing (teardrop ribbon loop) mirrored by side (+1/-1). center = knot pos."""
    w = W(bone)
    cx, cy, cz = center
    ny = normal_y
    # loop path starts at knot, arcs out/up, curls back to knot
    pts = []
    # teardrop shape in plane mostly XZ, slight bulge toward camera (ny)
    ctrl = [(0.0, 0.0, 0.02), (0.35, 0.22, 0.42), (0.95, 0.20, 0.15), (1.20, 0.10, -0.22), (0.90, 0.02, -0.42), (0.42, 0.0, -0.22), (0.04, 0.0, 0.0)]
    for k, (u, yb, v) in enumerate(ctrl):
        pts.append(Vector((cx + side * u * scale, cy + ny * (0.012 + yb * scale * 0.55), cz + (v + z_off) * scale)))
    # widths profile: thin near knot, fat in middle loop, thin at knot
    prof = [0.045, 0.095, 0.115, 0.095, 0.115, 0.095, 0.050]
    rad = [(p * scale * 0.62, p * scale * 0.24) for p in prof]
    loft_path(a, mat, pts, rad, lambda p: Cmix_raw(col_loop, col_hi, clamp01((abs(p.x - cx) / max(scale, 0.001)) * 0.18)), w, sides=10, x_hint=Vector((0, 0, 1)))
    # inner highlight ribbon (thin lighter loop inset)
    pts2 = [Vector((p.x, p.y + ny * 0.012, p.z)) for p in pts]
    rad2 = [(p * scale * 0.30, p * scale * 0.13) for p in prof]
    loft_path(a, mat, pts2, rad2, col_hi, w, sides=8, x_hint=Vector((0, 0, 1)))


def ribbon_tail(a, mat, start, side, length, width, col, col_edge, bone, normal_y=-1.0, away=0.06, layer=0.0, tip_style="swallow"):
    w = W(bone)
    sx, sy, sz = start
    pts = []
    n = 6
    for k in range(n + 1):
        t = k / n
        x = sx + side * (away * math.sin(t * math.pi * 0.85) + 0.025 * t)
        z = sz - length * t
        y = sy + normal_y * (0.02 + layer + 0.018 * math.sin(t * math.pi))
        pts.append(Vector((x, y, z)))
    widths = []
    for k in range(n + 1):
        t = k / n
        widths.append(width * (0.72 + 0.42 * math.sin(min(1.0, t * 1.35) * math.pi * 0.5)) * (1.0 - 0.20 * t))
    rad = [(wv * 0.5, 0.016) for wv in widths]

    def colfn(p):
        return Cmix_raw(col, col_edge, 0.35 * clamp01((sz - p.z) / max(length, 0.05)))

    loft_path(a, mat, pts, rad, colfn, w, sides=8, x_hint=Vector((1, 0, 0)))
    # notched tip (two small points) - overlay small angled cones at end
    if tip_style == "swallow":
        tip = pts[-1]
        d = (pts[-1] - pts[-2]).normalized()
        for s2 in (-1, 1):
            off = Vector((s2 * widths[-1] * 0.32, 0.0, 0.0))
            add_cone(a, mat, Vector((tip.x + off.x, tip.y, tip.z)), Vector((tip.x + off.x * 0.9, tip.y + normal_y * 0.005, tip.z - 0.055)), widths[-1] * 0.26, 0.004, colfn(tip), w, sides=6)


def build_accessories(phase):
    detail = phase != "A"
    if not detail:
        return
    ac = acc("Accessories")
    # ================= back corset lacing (crossed ribbons) =================
    # back surface: y = -ry at x near 0; bodice levels ry ~0.19..0.205; slightly proud
    for which in ("back", "front"):
        ny = -1.0 if which == "back" else 1.0
        z_top, z_bot = 1.915, 1.715
        width_top = 0.105
        width_bot = 0.080
        rows = 4
        for i in range(rows):
            z0 = z_top - (z_top - z_bot) * (i / rows)
            z1 = z_top - (z_top - z_bot) * ((i + 1) / rows)
            for diag in (-1, 1):
                x0 = -diag * width_top * (0.9 - 0.1 * i / rows)
                x1 = diag * width_bot * (0.85 + 0.15 * (i + 1) / rows)
                p0 = Vector((x0, 0.0, z0))
                p1 = Vector((x1, 0.0, z1))
                pm = (p0 + p1) * 0.5
                for pp in (p0, pm, p1):
                    # approximate bodice surface y at this height
                    depth = 0.200 if pp.z > 1.82 else (0.186 if pp.z > 1.7 else 0.174)
                    pp.y = ny * (depth + 0.018)
                loft_path(ac, "M_Accent", [p0, pm, p1], [(0.017, 0.012), (0.016, 0.012), (0.017, 0.012)],
                          lambda p: Cmix(PAL["lace"], PAL["accent_light"], 0.35), W("spine") if which == "back" else W("chest"), sides=8)
        # side vertical boning / trim lines
        for sgn in (-1, 1):
            pts = []
            for k in range(4):
                t = k / 3.0
                z = z_top + 0.02 - (z_top - z_bot + 0.04) * t
                depth = 0.205 if z > 1.84 else (0.19 if z > 1.72 else 0.176)
                pts.append(Vector((sgn * (width_top + 0.025 - 0.012 * t), ny * (depth + 0.012), z)))
            loft_path(ac, "M_Black", pts, [(0.020, 0.016)] * 4, C(PAL["black_soft"]), W("spine"), sides=8)
        # small top/bottom pinning loops
        for sgn in (-1, 1):
            pz = 1.828
            depth = 0.20
            add_sphere(ac, "M_Accent", (sgn * width_top * 0.98, ny * (depth + 0.02), pz), (0.022, 0.016, 0.022), C(PAL["metal"]), W("spine"), seg=8, rings=5)
    # bodice top trim piping around off-shoulder edge
    add_ellipse_loft(ac, "M_Black", [(1.986, 0.338, 0.208, 0.006), (1.998, 0.340, 0.210, 0.006), (2.008, 0.335, 0.205, 0.006)],
                     Cmix(PAL["black"], PAL["dress_dark"], 0.35), W("chest"), n=36, cap_start=False, cap_end=False)

    # ================= nape bow (back neck) =================
    nape = Vector((0.0, -0.175, 2.085))
    # dark ribbon band behind neck under bow
    for side in (-1, 1):
        ribbon_loop(ac, "M_Black", nape, side, 0.155, C(PAL["black"]), C(PAL["black_hi"]), "neck", normal_y=-1.0, z_off=0.02)
    add_sphere(ac, "M_Black", (nape.x, nape.y - 0.032, nape.z + 0.015), (0.058, 0.052, 0.060), C(PAL["black_soft"]), W("neck"), seg=14, rings=8)
    # tiny centre knot band
    add_box(ac, "M_Black", (nape.x, nape.y - 0.065, nape.z + 0.015), (0.052, 0.035, 0.075), C(PAL["black_soft"]), W("neck"), bevel=0.018, smooth=True)
    # two short ribbon tails (notched)
    ribbon_tail(ac, "M_Black", (nape.x - 0.02, nape.y - 0.03, nape.z - 0.02), -1, 0.215, 0.070, C(PAL["black"]), C(PAL["black_hi"]), "neck", normal_y=-1.0, away=0.045, layer=0.015)
    ribbon_tail(ac, "M_Black", (nape.x + 0.02, nape.y - 0.03, nape.z - 0.02), 1, 0.240, 0.070, C(PAL["black"]), C(PAL["black_hi"]), "neck", normal_y=-1.0, away=0.055, layer=0.010)

    # ================= big back waist bow =================
    waist_c = Vector((0.0, -0.205, 1.645))
    for side in (-1, 1):
        ribbon_loop(ac, "M_Black", waist_c, side, 0.235, C(PAL["black"]), C(PAL["black_hi"]), "spine", normal_y=-1.0, z_off=0.0)
        # inner highlight fold
    # central knot
    add_sphere(ac, "M_Black", (waist_c.x, waist_c.y - 0.040, waist_c.z), (0.085, 0.060, 0.085), C(PAL["black_soft"]), W("spine"), seg=14, rings=8)
    add_box(ac, "M_Black", (waist_c.x, waist_c.y - 0.085, waist_c.z), (0.055, 0.035, 0.092), C(PAL["black"]), W("spine"), bevel=0.018, smooth=True)
    # two long waist ribbon tails (to mid skirt; slightly different lengths)
    ribbon_tail(ac, "M_Black", (waist_c.x - 0.03, waist_c.y - 0.02, waist_c.z - 0.03), -1, 0.50, 0.095, C(PAL["black"]), C(PAL["black_hi"]), "skirt_B", normal_y=-1.0, away=0.065, layer=0.020)
    ribbon_tail(ac, "M_Black", (waist_c.x + 0.03, waist_c.y - 0.02, waist_c.z - 0.03), 1, 0.46, 0.095, C(PAL["black"]), C(PAL["black_hi"]), "skirt_B", normal_y=-1.0, away=0.060, layer=0.015)
    # upper small folded knot ribbons
    for side in (-1, 1):
        ribbon_tail(ac, "M_Black", (waist_c.x + side * 0.03, waist_c.y - 0.035, waist_c.z - 0.02), side, 0.17, 0.055, C(PAL["black_soft"]), C(PAL["black_hi"]), "spine", normal_y=-1.0, away=0.03, layer=0.025)

    # ================= hanging cross charms on both skirt sides =================
    for side in (-1, 1):
        # attach below side of skirt/panel near z=1.02, x≈±0.47
        top = Vector((side * 0.47, -0.10, 1.11))
        bone = "skirt_L" if side < 0 else "skirt_R"
        # chain links (small alternating rings) down to cross
        for k in range(4):
            zz = top.z - 0.03 * k
            p = Vector((top.x + side * 0.008 * k, top.y - 0.01 * k, zz - 0.02))
            # small torus-ish ring via loft circle path
            rp = []
            for a in range(9):
                th = 2 * math.pi * a / 8
                rp.append(p + Vector((0.016 * math.cos(th), 0.0, 0.022 * math.sin(th))))
            loft_path(ac, "M_Black", rp, [(0.008, 0.008)] * len(rp), C(PAL["black"]), W(bone), sides=6)
        cross_c = Vector((top.x + side * 0.035, top.y - 0.045, top.z - 0.225))
        # cross: vertical bar + horizontal bar + round finial tips
        add_box(ac, "M_Black", cross_c, (0.050, 0.040, 0.200), C(PAL["black"]), W(bone), bevel=0.016, smooth=True, rot=(0.0, math.radians(side * 8), math.radians(side * -4)))
        add_box(ac, "M_Black", cross_c + Vector((0.0, -0.004, 0.028)), (0.150, 0.040, 0.050), C(PAL["black"]), W(bone), bevel=0.016, smooth=True, rot=(0.0, math.radians(side * 8), math.radians(side * -4)))
        for (ox, oz) in ((0.0, 0.102), (0.0, -0.102), (-0.076, 0.028), (0.076, 0.028)):
            add_sphere(ac, "M_Black", cross_c + Vector((ox, -0.002, oz)), (0.032, 0.028, 0.032), C(PAL["black_soft"]), W(bone), seg=10, rings=6)
        # small ring link at top of cross
        add_sphere(ac, "M_Accent", cross_c + Vector((0.0, -0.01, 0.125)), (0.026, 0.026, 0.026), C(PAL["metal"]), W(bone), seg=10, rings=6)

    # ================= sleeve cuff ribbons / bell sleeve accents =================
    # small dangling ribbons at each cuff (front/back visible)
    for side in (-1, 1):
        sfx = "L" if side < 0 else "R"
        cx = side * (0.555 if side > 0 else -0.535)
        cy = 0.045
        cz = 1.40 if side > 0 else 1.355
        ribbon_tail(ac, "M_Black", (cx + side * 0.035, cy, cz - 0.01), side, 0.16, 0.050, C(PAL["black"]), C(PAL["black_hi"]), "hand_" + sfx, normal_y=-1.0, away=0.03, layer=0.0)
        add_bow_simple(ac, Vector((cx + side * 0.045, cy - 0.12, cz - 0.015)), side, 0.06, C(PAL["black"]), C(PAL["black_soft"]), "hand_" + sfx, tails=0.0)

    # ================= small waist side ribbons / skirt trims =================
    # thin dark trim lines along ruffle tiers (helps read layering)
    for zc, r, ys in ((1.398, 0.414, 0.87), (1.278, 0.478, 0.88)):
        ring = []
        for k in range(50):
            th = 2 * math.pi * k / 50
            fold = 1.0 + 0.03 * math.cos(12 * th)
            ring.append(Vector((r * fold * math.cos(th), ys * r * fold * math.sin(th), zc + 0.012 * math.sin(5 * th))))
        ring.append(ring[0])
        loft_path(ac, "M_Black", ring, [(0.018, 0.015)] * len(ring), Cmix(PAL["dress_dark"], PAL["black"], 0.4), w_skirt, sides=6)


def build_details(phase):
    if phase == "A":
        return
    build_face_details()
    build_accessories(phase)


# ---------------------------------------------------------------------------
# Build: armature + actions (Phase C / final)
# ---------------------------------------------------------------------------
def build_armature_and_actions(phase):
    # implemented below in Phase C
    return None


# ---------------------------------------------------------------------------
# Render helpers
# ---------------------------------------------------------------------------
STUDIO_CAM = None
STUDIO_LIGHTS = []


def setup_studio():
    global STUDIO_CAM
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = 720
    sc.render.resolution_y = 960
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    sc.render.film_transparent = False
    sc.view_settings.look = 'Medium High Contrast' if False else sc.view_settings.look
    world = bpy.data.worlds.new("DGStudioWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.88, 0.88, 0.92, 1.0)
    bg.inputs["Strength"].default_value = 0.85
    sc.world = world
    # ground plane
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -0.005))
    ground = bpy.context.object
    ground.name = "StudioGround"
    gm = bpy.data.materials.new("StudioGroundMat")
    gm.use_nodes = True
    gb = gm.node_tree.nodes.get("Principled BSDF")
    gb.inputs["Base Color"].default_value = (0.80, 0.80, 0.84, 1.0)
    gb.inputs["Roughness"].default_value = 1.0
    ground.data.materials.append(gm)
    # camera
    cam_data = bpy.data.cameras.new("DGStudioCam")
    cam_obj = bpy.data.objects.new("DGStudioCam", cam_data)
    sc.collection.objects.link(cam_obj)
    cam_data.type = 'ORTHO'
    cam_data.ortho_scale = 3.75
    sc.camera = cam_obj
    STUDIO_CAM = cam_obj
    # lights (soft key/fill/rim around model; three sun lamps)
    def add_sun(name, rot_deg, energy, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, 'SUN')
        ld.energy = energy
        ld.color = color
        ob = bpy.data.objects.new(name, ld)
        sc.collection.objects.link(ob)
        ob.rotation_euler = Euler([math.radians(a) for a in rot_deg], 'XYZ')
        STUDIO_LIGHTS.append(ob)
        return ob
    add_sun("KeyLight", (52, 0, 35), 2.6, (1.0, 0.97, 0.95))
    add_sun("FillLight", (60, 0, -125), 1.5, (0.85, 0.88, 1.0))
    add_sun("BackLight", (118, 0, 175), 1.2, (1.0, 0.92, 1.0))
    add_sun("FrontFill", (70, 0, 5), 1.2, (1.0, 0.95, 0.95))


def look_at(obj, loc, target):
    loc = Vector(loc)
    target = Vector(target)
    obj.location = loc
    d = target - loc
    obj.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def render_view(folder, name, loc, target, ortho=3.75, res=None):
    sc = bpy.context.scene
    if res:
        sc.render.resolution_x, sc.render.resolution_y = res[0], res[1]
    STUDIO_CAM.data.ortho_scale = ortho
    look_at(STUDIO_CAM, loc, target)
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{name}.png"
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)


TURNAROUND_VIEWS = [
    ("back", (0.0, -8.0, 1.56), (0.0, 0.0, 1.56), 3.75),
    ("front", (0.0, 8.0, 1.56), (0.0, 0.0, 1.56), 3.75),
    ("left", (-8.0, 0.0, 1.56), (0.0, 0.0, 1.56), 3.75),
    ("right", (8.0, 0.0, 1.56), (0.0, 0.0, 1.56), 3.75),
    ("three_quarter", (-4.8, -6.2, 2.15), (0.0, 0.0, 1.52), 3.9),
]


def render_phase(phase):
    if phase == "A":
        folder = REND_DIR / "phase_a"
        for name, loc, tgt, ortho in TURNAROUND_VIEWS:
            render_view(folder, name, loc, tgt, ortho)
    elif phase == "B":
        folder = REND_DIR / "phase_b"
        render_view(folder, "back_full", (0.0, -8.0, 1.56), (0.0, 0.0, 1.56), 3.75)
        render_view(folder, "back_closeup", (0.0, -8.0, 1.80), (0.0, 0.0, 1.80), 2.05)
        render_view(folder, "back_closeup_lower", (0.0, -8.0, 1.12), (0.0, 0.0, 1.12), 2.05)
        render_view(folder, "front_full", (0.0, 8.0, 1.56), (0.0, 0.0, 1.56), 3.75)
        render_view(folder, "front_closeup", (0.0, 8.0, 2.20), (0.0, 0.0, 2.20), 1.85)
        render_view(folder, "three_quarter", (-4.8, -6.2, 2.15), (0.0, 0.0, 1.52), 3.9)
    elif phase == "C":
        folder = REND_DIR / "phase_c"
        for action_name, frame in (("idle", 0), ("run", 6), ("cast", 12), ("hit", 5)):
            set_action_frame(action_name, frame)
            render_view(folder, f"{action_name}_f{frame:02d}", (-4.8, -6.2, 2.15), (0.0, 0.0, 1.52), 3.9)


def set_action_frame(action_name, frame):
    arm = bpy.data.objects.get("DemonGirlRig")
    if arm is None:
        return
    act = bpy.data.actions.get(action_name)
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    bpy.context.scene.frame_set(frame)


# ---------------------------------------------------------------------------
# Final export
# ---------------------------------------------------------------------------
def export_final():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    blend_path = OUT_DIR / "demon_girl.blend"
    glb_path = OUT_DIR / "demon_girl.glb"
    arm = bpy.data.objects.get("DemonGirlRig")
    # select only character meshes + rig for glb
    bpy.ops.object.select_all(action='DESELECT')
    for ob in MESH_OBJECTS:
        ob.select_set(True)
    if arm is not None:
        arm.select_set(True)
    bpy.context.view_layer.objects.active = arm if arm is not None else MESH_OBJECTS[0]
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format='GLB',
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_animations=True,
        export_animation_mode='ACTIONS',
        export_force_sampling=True,
        export_frame_range=False,
        export_nla_strips=False,
        export_skins=True,
        export_def_bones=False,
        export_vertex_color='MATERIAL',
        export_all_vertex_colors=True,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False,
        export_extras=True,
    )
    # save blend after render studio setup included
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    print("EXPORTED", glb_path, glb_path.stat().st_size, "BLEND", blend_path, blend_path.stat().st_size)


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main():
    args = parse_args()
    phase = args.phase
    reset_scene()
    ensure_materials()
    build_body_core(phase)
    build_hair(phase)
    build_horns(phase)
    build_wings(phase)
    build_dress(phase)
    build_sleeves(phase)
    build_legwear(phase)
    build_staff(phase)
    build_details(phase)
    arm_obj = None
    if phase in ("C", "final"):
        arm_obj = build_armature_and_actions(phase)
    for name in ("Hair", "Head", "Body", "Horns", "Wings", "Dress", "Sleeves", "Legs", "Accessories", "Staff"):
        if name in ACC:
            # ensure Staff stays a separate independent object
            build_blender_object(ACC[name], arm_obj)
    # stats
    total_tris = 0
    for ob in MESH_OBJECTS:
        me = ob.data
        me.calc_loop_triangles()
        total_tris += len(me.loop_triangles)
    print("DG_STATS phase=%s objects=%d verts=%d tris=%d materials=%d" % (
        phase, len(MESH_OBJECTS), sum(len(o.data.vertices) for o in MESH_OBJECTS), total_tris,
        len({m.name for o in MESH_OBJECTS for m in o.data.materials if m})))
    TMP_DIR.mkdir(parents=True, exist_ok=True)
    if phase == "final":
        setup_studio()
        if not args.no_render:
            render_phase("C")
        export_final()
    else:
        setup_studio()
        if not args.no_render:
            render_phase(phase)
        bpy.ops.wm.save_as_mainfile(filepath=str(TMP_DIR / f"phase_{phase}.blend"))
    print("DG_BUILD_DONE phase=%s" % phase)


if __name__ == "__main__":
    main()
