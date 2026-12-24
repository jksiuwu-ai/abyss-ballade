"""Head, anime face decals, hair (cap + locks + bangs) and horns."""
from __future__ import annotations

import math

from mathutils import Vector

from config import *
from core import (C, W, acc, add_ellipsoid, add_tube, catmull_rom, clamp01, lerp, mix, mul, ramp,
                  smoothstep, wmix)

# ---------------------------------------------------------------------------
# Shared face/head math
# ---------------------------------------------------------------------------


def face_pt(x: float, z: float, off: float = 0.0) -> Vector:
    cx, cy, cz = HEAD_C
    rx, ry, rz = HEAD_R
    q = 1.0 - ((x - cx) / rx) ** 2 - ((z - cz) / rz) ** 2
    q = max(0.0, q)
    return Vector((x, cy + ry * math.sqrt(q) + off, z))


def face_normal_y(x: float, z: float) -> float:
    """Frontness factor 0 (edge of face) .. 1 (center)."""
    cx, cy, cz = HEAD_C
    rx, ry, rz = HEAD_R
    q = 1.0 - ((x - cx) / rx) ** 2 - ((z - cz) / rz) ** 2
    return math.sqrt(max(0.0, q))


def skin_base_at(x: float, z: float) -> tuple:
    """Matches the head ellipsoid vertex colour so blends on the face are seamless."""
    cx, cy, cz = HEAD_C
    rx, ry, rz = HEAD_R
    zt = (z - cz) / rz
    front = face_normal_y(x, z)
    low = smoothstep(0.1, -0.85, zt)
    col = mix(C(PAL["skin"]), C(PAL["skin_light"]), 0.18 * front * (1.0 - low))
    col = mix(col, C(PAL["skin_shade"]), 0.55 * low * (0.40 + 0.60 * front))
    col = mix(col, C(PAL["skin_deep"]), 0.30 * smoothstep(0.55, 0.95, abs(x - cx) / rx) * (0.5 + 0.5 * low))
    return col


def head_col(p: Vector, ctx: dict):
    cx, cy, cz = HEAD_C
    rx, ry, rz = HEAD_R
    zt = (p.z - cz) / rz
    frontness = smoothstep(-0.15, 0.55, p.y - cy)
    col = skin_base_at(p.x, p.z)
    # back of head / under-hair occlusion
    col = mix(col, C(PAL["skin_deep"]), 0.45 * (1.0 - frontness) * smoothstep(0.5, -0.5, zt))
    return col


def build_head():
    a = acc("Head")
    seg = max(24, int(44))
    add_ellipsoid(a, "M_Skin", HEAD_C, HEAD_R, seg=seg, rings=32, color_fn=head_col,
                  weights_fn=lambda p, ctx: W("head"))
    _build_face(a)


# ---------------------------------------------------------------------------
# Face decals
# ---------------------------------------------------------------------------


def _ellipse_pts(cx: float, cz: float, rx: float, rz: float, n: int = 28, a0: float = 0.0, a1: float = 2 * math.pi,
                 closed: bool = True, rot: float = 0.0):
    cr, sr = math.cos(rot), math.sin(rot)
    pts = []
    cnt = n if closed else n + 1
    for i in range(cnt):
        t = a0 + (a1 - a0) * (i / n)
        u, v = math.cos(t) * rx, math.sin(t) * rz
        pts.append((cx + u * cr - v * sr, cz + u * sr + v * cr))
    return pts


def add_disc2d(a, mat, cx, cz, rx, rz, color_fn, weights_fn, off, n=28, rot=0.0):
    """Filled ellipse on the face surface (fan). color_fn(lx, lz, r, theta) -> colour."""
    rim = _ellipse_pts(cx, cz, rx, rz, n=n, rot=rot)
    verts = [face_pt(cx, cz, off + 0.002)]
    cols = [color_fn(0.0, 0.0, 0.0, 0.0)]
    for i in range(n):
        x, z = rim[i]
        lx, lz = (x - cx) / rx, (z - cz) / rz
        verts.append(face_pt(x, z, off))
        cols.append(color_fn(lx, lz, 1.0, 2 * math.pi * i / n))
    faces = []
    for i in range(n):
        faces.append((0, 1 + i, 1 + (i + 1) % n))
    ws = W("head")
    a.add(verts, faces, mat, cols, ws)


def add_strip2d(a, mat, outer_pts, inner_pts, off_out, off_in, color_out, color_in, weights_fn=None,
                closed_ring=False):
    """Quad strip between two polylines in (x,z)."""
    n = len(outer_pts)
    assert len(inner_pts) == n
    verts, cols = [], []
    for i in range(n):
        x, z = outer_pts[i]
        verts.append(face_pt(x, z, off_out))
        cols.append(color_out[i] if isinstance(color_out, list) else color_out)
    for i in range(n):
        x, z = inner_pts[i]
        verts.append(face_pt(x, z, off_in))
        cols.append(color_in[i] if isinstance(color_in, list) else color_in)
    faces = []
    for i in range(n - 1):
        faces.append((i, i + 1, n + i + 1, n + i))
    a.add(verts, faces, mat, cols, weights_fn or W("head"))


def _eye(a, side: int, cx: float, ez: float):
    """side=+1 character-right eye (+X, viewer-left in front view); -1 left eye."""
    s = side
    w_head = W("head")

    # ---- sclera (big rounded anime eye) ----
    e_rx, e_rz = 0.160, 0.178

    def sclera_col(lx, lz, r, th):
        base = C(PAL["eye_white"])
        shade = clamp01(0.24 + 0.42 * lz + 0.20 * abs(lx)) * (0.30 + 0.70 * r)
        return mix(base, C(PAL["eye_white_shade"]), clamp01(shade))

    add_disc2d(a, "M_Eye", cx, ez, e_rx, e_rz, sclera_col, w_head, off=0.0085, n=32)

    # ---- iris: fills almost the whole eye, tall oval, rich violet gradient ----
    ir_cx = cx - s * 0.002
    ir_ez = ez - 0.002
    ir_rx, ir_rz = 0.143, 0.173

    def iris_col(lx, lz, r, th):
        v = (1.0 - lz) * 0.5  # 0 top -> 1 bottom
        col = ramp([
            (0.00, C("#2A115E")),
            (0.22, C(PAL["eye_top"])),
            (0.42, C(PAL["eye_mid"])),
            (0.66, C(PAL["eye_low"])),
            (0.86, C(PAL["eye_bottom_glow"])),
            (1.00, C("#B98CFA")),
        ], v)
        # dark limbal ring at the rim
        if r > 0.84:
            col = mix(col, C(PAL["eye_ring"]), 0.72 * smoothstep(0.84, 0.97, r))
        if r > 0.955:
            col = mix(col, C("#10061F"), 0.65)
        # upper-lid shadow over the iris top
        col = mix(col, C("#1E0C46"), 0.55 * smoothstep(0.25, 0.92, lz) * (0.35 + 0.65 * r))
        # bright inner glow crescent in the lower-centre
        glow = clamp01(1.0 - abs(lx) / 0.62) * clamp01((lz + 0.12) / -0.62) * clamp01(1.15 - r * 0.75)
        col = mix(col, C("#F4E4FF"), 0.62 * glow)
        # side darker gradient near limbal ring for depth
        col = mix(col, C("#2A125C"), 0.30 * smoothstep(0.55, 0.95, abs(lx)) * (1.0 - smoothstep(0.0, -0.6, lz)))
        return col

    add_disc2d(a, "M_Eye", ir_cx, ir_ez, ir_rx, ir_rz, iris_col, w_head, off=0.0125, n=36)

    # ---- pupil ----
    def pupil_col(lx, lz, r, th):
        return mix(C(PAL["eye_pupil"]), C("#34156E"), 0.55 * r * r)

    add_disc2d(a, "M_Eye", ir_cx, ir_ez + 0.004, 0.047, 0.070, pupil_col, w_head, off=0.016, n=22)

    # ---- highlights (same screen side for both eyes: viewer-left = +X) ----
    add_disc2d(a, "M_Eye", ir_cx + 0.050, ir_ez + 0.078, 0.043, 0.055,
               lambda lx, lz, r, th: mix(C("#FFFFFF"), C("#FFF0FF"), 0.30 * r), w_head, off=0.021, n=20, rot=0.32)
    add_disc2d(a, "M_Eye", ir_cx - 0.074, ir_ez - 0.080, 0.018, 0.024,
               lambda lx, lz, r, th: C("#FFF6FF"), w_head, off=0.021, n=14)
    add_disc2d(a, "M_Eye", ir_cx + 0.012, ir_ez - 0.112, 0.032, 0.014,
               lambda lx, lz, r, th: mix(C("#F8ECFF"), C(PAL["eye_bottom_glow"]), r), w_head, off=0.0195, n=14)
    add_disc2d(a, "M_Eye", ir_cx - 0.078, ir_ez + 0.036, 0.011, 0.014,
               lambda lx, lz, r, th: C("#FFFFFF"), w_head, off=0.021, n=10)

    # ---- upper lash: thick dark crescent hugging the eye top, thickest at the outer top ----
    n = 30
    a0, a1 = math.radians(171.0), math.radians(4.0)
    outer_pts, inner_pts, oc, ic = [], [], [], []
    for i in range(n + 1):
        t = i / n
        ang = lerp(a0, a1, t)
        thick = 0.022 + 0.058 * math.sin(math.pi * min(1.0, t * 1.10)) ** 0.70 + 0.028 * smoothstep(0.70, 1.0, t)
        u_i = math.cos(ang) * (e_rx - 0.004)
        z_i = math.sin(ang) * (e_rz - 0.010)
        u_o = u_i + math.cos(ang) * (0.006 + 0.004 * smoothstep(0.6, 1.0, t))
        z_o = z_i + thick
        if z_o < z_i + 0.004:
            z_o = z_i + 0.004
        outer_pts.append((cx + s * u_o, ez + z_o + 0.006))
        inner_pts.append((cx + s * u_i, ez + z_i + 0.002))
        oc.append(C(PAL["lash"]))
        ic.append(mix(C(PAL["lash"]), C("#34204A"), 0.28 * (1.0 - t)))
    add_strip2d(a, "M_Eye", outer_pts, inner_pts, 0.030, 0.024, oc, ic, w_head)
    # outer wing flick (connected to the lash crescent)
    wing_o = [(cx + s * 0.150, ez + 0.080), (cx + s * 0.186, ez + 0.099), (cx + s * 0.226, ez + 0.094)]
    wing_i = [(cx + s * 0.150, ez + 0.066), (cx + s * 0.172, ez + 0.078), (cx + s * 0.186, ez + 0.084)]
    add_strip2d(a, "M_Eye", wing_o, wing_i, 0.031, 0.031, C(PAL["lash"]), mix(C(PAL["lash"]), C("#3A234E"), 0.25), w_head)
    # lower lash hint (outer 2/3)
    n2 = 12
    b0, b1 = math.radians(232.0), math.radians(338.0)
    lo, li, lc = [], [], []
    for i in range(n2 + 1):
        t = i / n2
        ang = lerp(b0, b1, t)
        w = 0.010 * math.sin(math.pi * t) ** 0.7 + 0.002
        lo.append((cx + s * math.cos(ang) * (e_rx + 0.003), ez + math.sin(ang) * (e_rz + 0.004) - 0.002))
        li.append((cx + s * math.cos(ang) * (e_rx - w), ez + math.sin(ang) * (e_rz - w)))
        lc.append(mix(C(PAL["lash"]), C(PAL["eye_mid"]), 0.28))
    add_strip2d(a, "M_Eye", lo, li, 0.028, 0.026, lc, lc, w_head)
    # ---- eyebrow: soft thin arch above the lash ----
    n3 = 12
    bo, bi = [], []
    for i in range(n3 + 1):
        t = i / n3
        u = lerp(-0.105, 0.150, t)
        z = 0.300 + 0.034 * math.sin(math.pi * (0.12 + 0.76 * t)) - 0.020 * t
        w = 0.016 * (0.55 + 0.45 * math.sin(math.pi * t)) + 0.003
        bo.append((cx + s * u, ez + z + w * 0.5))
        bi.append((cx + s * u, ez + z - w * 0.5))
    add_strip2d(a, "M_Eye", bo, bi, 0.022, 0.022, C(PAL["brow"]), C(PAL["brow"]), w_head)


def _build_face(a):
    w_head = W("head")
    ex, ez = 0.252, 2.515
    _eye(a, +1, ex, ez)
    _eye(a, -1, -ex, ez)

    # ---- blush (soft airbrushed ellipses blending into skin) ----
    for s in (-1, 1):
        bx, bz = s * 0.455, 2.345
        base = skin_base_at(bx, bz)

        def blush_col(lx, lz, r, th, _base=base):
            k = clamp01(1.0 - r) ** 1.15 * 0.85
            return mix(_base, C(PAL["blush"]), k)

        add_disc2d(a, "M_Skin", bx, bz, 0.115, 0.052, blush_col, w_head, off=0.0045, n=24, rot=s * -0.12)
        # three tiny blush hatching strokes
        for k in range(3):
            ox = bx - 0.034 + k * 0.034
            p0 = face_pt(ox - 0.008, bz - 0.018, 0.0075)
            p1 = face_pt(ox + 0.010, bz + 0.020, 0.0075)
            add_tube(a, "M_Skin", [p0, p1], [0.0038, 0.0022], sides=5,
                     color_fn=lambda p, ctx: mix(C(PAL["blush"]), C("#E9809A"), 0.5),
                     weights_fn=lambda p, ctx: w_head, hint=Vector((0, 1, 0)), tip_end=True)

    # ---- nose (tiny shadow dot) ----
    def nose_col(lx, lz, r, th):
        return mix(skin_base_at(0.0, 2.40), C(PAL["skin_deep"]), 0.75 * clamp01(1.0 - r))

    add_disc2d(a, "M_Skin", 0.0, 2.405, 0.011, 0.008, nose_col, w_head, off=0.008, n=10)

    # ---- mouth: gentle smile line + lower lip highlight ----
    n = 14
    outer, inner = [], []
    for i in range(n + 1):
        t = i / n
        x = lerp(-0.068, 0.068, t)
        k = 1.0 - (2 * t - 1) ** 2
        z = 2.302 + 0.024 * (2 * t - 1) ** 2
        th = 0.0035 + 0.0085 * k
        outer.append((x, z + th))
        inner.append((x, z - th))
    add_strip2d(a, "M_Skin", outer, inner, 0.011, 0.010, C(PAL["lip"]), C(PAL["lip"]), w_head)

    def lip_col(lx, lz, r, th):
        return mix(C(PAL["lip_hi"]), skin_base_at(0.0, 2.285), 0.35 * r)

    add_disc2d(a, "M_Skin", 0.0, 2.286, 0.030, 0.010, lip_col, w_head, off=0.009, n=14)

    # tiny chin shadow hint
    def chin_col(lx, lz, r, th):
        return mix(skin_base_at(0.0, 2.21), C(PAL["skin_shade"]), 0.45 * clamp01(1.0 - r))

    add_disc2d(a, "M_Skin", 0.0, 2.20, 0.055, 0.022, chin_col, w_head, off=0.004, n=16)


# ---------------------------------------------------------------------------
# Hair
# ---------------------------------------------------------------------------


def _hair_band(z: float, amp: float = 1.0) -> float:
    return math.exp(-((z - 3.085) / 0.058) ** 2) * amp


def hair_cap_col(p: Vector, ctx: dict):
    cx, cy, cz = HAIR_C
    ang = math.atan2(p.x, -(p.y - cy))  # 0 back, +-pi front
    strand = 0.5 + 0.5 * math.sin(ang * 21.0 + 1.4 * math.sin(ang * 5.0 + 0.4) + 0.8)
    fine = 0.5 + 0.5 * math.sin(ang * 47.0 + 0.6 * math.sin(ang * 11.0 + 1.2) + 0.3)
    col = mix(C(PAL["hair_dark"]), C(PAL["hair_base"]), 0.42 + 0.46 * strand + 0.12 * fine)
    col = mix(col, C(PAL["hair_dark"]), 0.26 * (1.0 - fine) * (1.0 - strand))
    # top volume tint
    col = mix(col, C(PAL["hair_mid"]), 0.50 * smoothstep(2.95, 3.30, p.z) * (0.6 + 0.4 * strand))
    # crown sheen: irregular highlight blobs (matching the sheet's broken halo)
    band = _hair_band(p.z)
    centers = [(-2.35, 0.18), (-1.72, 0.20), (-0.98, 0.20), (-0.42, 0.17), (0.10, 0.15), (0.58, 0.18), (1.08, 0.17), (1.7, 0.20), (2.3, 0.18)]
    blob = 0.0
    for c, w in centers:
        blob = max(blob, math.exp(-((ang - c) / w) ** 2))
    hi = clamp01(band * (0.16 + 0.95 * blob))
    col = mix(col, C(PAL["hair_hi"]), 0.90 * hi)
    hot = clamp01(band * band * blob ** 2 * 1.8)
    col = mix(col, C(PAL["hair_hi_light"]), 0.80 * hot)
    # subtle purple rim toward the lower edge of the cap
    col = mix(col, C(PAL["hair_sheen"]), 0.35 * smoothstep(2.6, 2.1, p.z) * smoothstep(0.8, 1.0, abs(math.sin(ang))))
    return col


def hair_window(p: Vector) -> bool:
    """True inside the face opening that the cap must skip."""
    if p.y <= 0.06:
        return False
    if p.z >= 2.99:
        return False
    half = 0.505 - 0.130 * smoothstep(2.72, 2.99, p.z)
    return abs(p.x) < half


HAIR_BAND_X = (-0.56, -0.30, 0.02, 0.30, 0.56)


def _blade_color_fn(tip_pink: float = 0.40, inner_tint: float = 1.0, band_amp: float = 0.80, sheen_amp: float = 0.34,
                    high_z: float = 3.02, band_sigma: float = 0.085, tip_z: float = 1.10, grooves: int = 2,
                    groove_ink: float = 0.55, seed: float = 0.0, base_lift: float = 0.0, purple_bias: float = 0.0):
    """Colour function for blade-style hair locks.

    ctx: u (0 root .. 1 tip), s (-1..1 across the blade), face (1 outer visible surface / 0 inner),
         ridge (0 groove valley .. 1 crest).
    """
    def fn(p: Vector, ctx: dict):
        u = ctx.get("u", 0.5)
        s = ctx.get("s", 0.0)
        face = ctx.get("face", 1.0)
        ridge = ctx.get("ridge", 1.0)
        outer = clamp01(face)
        tipw = clamp01((p.z - tip_z) / 0.20)        # 0 at tip .. 1 above the painted tip zone
        col = mix(C(PAL["hair_dark"]), C(PAL["hair_base"]), 0.24 + 0.76 * outer)
        if base_lift > 0.0:
            col = mix(col, C(PAL["hair_mid"]), base_lift * (0.45 + 0.55 * ridge) * (0.45 + 0.55 * outer))
        # strand grooves across the blade + darker blade edges
        gv = 0.5 - 0.5 * math.cos(s * math.pi * grooves + seed * 0.35)   # 0 crest .. 1 valley
        if face > 0.5:
            col = mix(col, C(PAL["hair_mid"]), 0.30 * ridge * outer)
            col = mix(col, C(PAL["hair_dark"]), groove_ink * (0.32 * gv + 0.34 * (1.0 - ridge)))
            fine = 0.5 + 0.5 * math.sin(s * 19.0 + seed * 2.3 + u * 4.0)
            col = mix(col, C(PAL["hair_base"]), 0.20 * fine)
        col = mix(col, C(PAL["hair_dark"]), groove_ink * 0.75 * (abs(s) ** 2.2) * (0.5 + 0.5 * outer))
        # mid-length sheen streak riding the ridge crests
        sheen = math.exp(-((u - 0.36) / 0.15) ** 2) * (0.25 + 0.75 * outer) * (0.45 + 0.55 * ridge)
        col = mix(col, C(PAL["hair_sheen"]), sheen_amp * 1.25 * sheen)
        # crown highlight band: broken blobs across x, strongest on ridge crests
        band = math.exp(-((p.z - high_z) / band_sigma) ** 2) * band_amp
        blob = max(math.exp(-((p.x - bx) / 0.105) ** 2) for bx in HAIR_BAND_X)
        blob = max(blob, 0.35 * math.exp(-((p.x - 0.16) / 0.07) ** 2))
        crest = (0.30 + 0.90 * ridge) if face > 0.5 else 0.25
        hi = clamp01(band * (0.14 + 0.88 * blob) * crest * (0.45 + 0.70 * outer))
        col = mix(col, C(PAL["hair_hi"]), 0.90 * hi)
        col = mix(col, C(PAL["hair_hi_light"]), 0.68 * clamp01(hi * hi * 1.55) * smoothstep(0.5, 0.95, ridge) * outer)
        # subtle lower sheen band (second, softer highlight)
        band2 = math.exp(-((p.z - (high_z - 0.46)) / 0.12) ** 2) * band_amp * 0.30
        col = mix(col, C(PAL["hair_sheen"]), sheen_amp * 1.5 * band2 * blob * (0.35 + 0.65 * ridge) * outer)
        # purple inner gradient in the lower part (inner face and valleys pick up more purple)
        low = smoothstep(0.64, 0.12, tipw)
        col = mix(col, C(PAL["hair_inner"]), 0.58 * low * inner_tint * (0.22 + 0.78 * (1.0 - 0.55 * outer)) * (0.75 + 0.25 * (1.0 - ridge)))
        if purple_bias > 0.0:
            col = mix(col, C(PAL["hair_inner"]), purple_bias * (0.55 + 0.45 * low))
        # pinkish tips, stronger on the inner face
        tip = smoothstep(0.26, 0.015, tipw)
        col = mix(col, C(PAL["hair_tip_pink"]), tip_pink * tip * (0.28 + 0.72 * (1.0 - 0.45 * outer)))
        if purple_bias > 0.0:
            col = mix(col, C(PAL["hair_tip_pink"]), 0.45 * tip * purple_bias)
        return col

    return fn


def _resample_at(vals, t: float) -> float:
    if len(vals) == 1:
        return float(vals[0])
    x = clamp01(t) * (len(vals) - 1)
    k = min(int(x), len(vals) - 2)
    return float(vals[k]) + (float(vals[k + 1]) - float(vals[k])) * (x - k)


def add_hair_blade(a, ctrl, widths, thicks, color_fn, weights_fn, outer: float = 1.0, hint: Vector = Vector((0, 1, 0)),
                   samples: int = 14, cross: int = 9, grooves: int = 2, twist_deg=(0.0, 0.0), tip_ext: float = 0.012,
                   root_cap: bool = True, width_scale: float = 1.0, thick_scale: float = 1.0,
                   core_pow: float = 1.35, inner_depth: float = 0.22, groove_depth: float = 0.34):
    """Lens-section hair *blade* (sheet) lock.

    Cross-section: outer curved face with (grooves+1) fine ridges separated by shallow valleys,
    thin sharp edges, and a slightly concave inner face.  Flat, tapered and creased rather than a
    round tube, so each lock reads as a separate sheet of hair with strand lines.
    `outer` (+1/-1) selects which side of the frame (v axis) the visible crest faces.
    """
    pts = catmull_rom(ctrl, samples=samples)
    n = len(pts)
    if tip_ext:
        d = pts[-1] - pts[-2]
        if d.length > 1e-6:
            pts[-1] = pts[-1] + d.normalized() * tip_ext
    ws = [w * width_scale for w in resample(widths, n)]
    ts = [t * thick_scale for t in resample(thicks, n)]
    frames = _lock_frames(pts, hint)
    m = 2 * cross - 2
    s_vals = [-1.0 + 2.0 * k / (cross - 1) for k in range(cross)]
    core_tab = [max(0.0, 1.0 - abs(s) ** core_pow) for s in s_vals]
    groove_tab = [1.0 - groove_depth * (0.5 - 0.5 * math.cos(s * math.pi * grooves)) for s in s_vals]

    verts: list[Vector] = []
    cols: list[tuple] = []
    wts: list[dict] = []
    rings: list = []
    tip_idx = -1
    for i in range(n):
        t = i / max(1, n - 1)
        w = ws[i]
        th = ts[i]
        u_dir, v_dir, _tan = frames[i]
        v_out = v_dir * outer
        ang = math.radians(lerp(twist_deg[0], twist_deg[1], t))
        ca, sa = math.cos(ang), math.sin(ang)
        u_t = u_dir * ca + v_out * sa
        v_t = v_out * ca - u_dir * sa
        P = pts[i]
        if i == n - 1:
            rings.append(None)
            tip_idx = len(verts)
            ctx = {"i": i, "j": 0, "u": 1.0, "s": 0.0, "face": 1.0, "ridge": 1.0, "axis": "tip"}
            verts.append(P.copy())
            cols.append(color_fn(P, ctx))
            wts.append(weights_fn(P, ctx))
            continue
        rings.append(len(verts))
        # outer face: s from +1 down to -1 (CCW around +tangent when combined with inner face)
        for k in range(cross - 1, -1, -1):
            s = s_vals[k]
            g = groove_tab[k]
            core = core_tab[k]
            pos = P + u_t * (s * w) + v_t * (th * core * g)
            ctx = {"i": i, "j": k, "u": t, "s": s, "face": 1.0, "ridge": clamp01(core * g)}
            verts.append(pos)
            cols.append(color_fn(pos, ctx))
            wts.append(weights_fn(pos, ctx))
        # inner face: s ascending from -1+... to +1-... (concave)
        for k in range(1, cross - 1):
            s = s_vals[k]
            pos = P + u_t * (s * w) + v_t * (-th * inner_depth * (1.0 - s * s))
            ctx = {"i": i, "j": -k, "u": t, "s": s, "face": 0.0, "ridge": 0.4}
            verts.append(pos)
            cols.append(color_fn(pos, ctx))
            wts.append(weights_fn(pos, ctx))

    faces: list[tuple[int, ...]] = []
    n_rings = n - 1
    for i in range(n_rings - 1):
        s0, s1 = rings[i], rings[i + 1]
        for j in range(m):
            j2 = (j + 1) % m
            faces.append((s0 + j, s0 + j2, s1 + j2, s1 + j))
    # pointed tip fan
    s0 = rings[n_rings - 1]
    for j in range(m):
        j2 = (j + 1) % m
        faces.append((s0 + j, s0 + j2, tip_idx))
    if root_cap:
        c = len(verts)
        P0 = pts[0]
        ctx = {"i": 0, "j": -1, "u": 0.0, "s": 0.0, "face": 0.5, "ridge": 0.3, "axis": "cap"}
        verts.append(P0)
        cols.append(color_fn(P0, ctx))
        wts.append(weights_fn(P0, ctx))
        r0 = rings[0]
        for j in range(m):
            faces.append((c, r0 + (j + 1) % m, r0 + j))
    a.add(verts, faces, "M_Hair", cols, wts, True)


def _add_split_tip(a, ctrl, widths, thicks, color_fn, weights_fn, frac: float, side: float, divert: Vector,
                   **blade_kw):
    """Secondary strand forking off a lock near `frac` (0..1) of its length for split-tip detail."""
    dense = catmull_rom(ctrl, samples=33)
    x = frac * (len(dense) - 1)
    i = min(int(x), len(dense) - 2)
    start = dense[i].lerp(dense[i + 1], x - i)
    mid = dense[min(len(dense) - 1, i + 3)]
    end = dense[-1]
    c2 = [start, start.lerp(mid, 0.5) + divert * 0.30 + Vector((0.0, -0.010, 0.0)),
          start.lerp(end, 0.62) + divert * 0.72, end + divert]
    w0 = _resample_at(widths, frac) * 0.62
    w1 = _resample_at(widths, min(1.0, frac + 0.2)) * 0.55
    t0 = _resample_at(thicks, frac) * 0.70
    add_hair_blade(a, c2, [w0, w0 * 1.04, w1, 0.0], [t0, t0, t0 * 0.85, 0.0], color_fn, weights_fn, **blade_kw)


def add_hair_lock(a, ctrl, widths, thicks, color_fn, weights_fn, sides: int = 12, samples: int = 16,
                  tip_end: bool = True, root_cap: bool = True, hint: Vector = Vector((0, 1, 0)),
                  wscale: float = 1.0, tscale: float = 1.0):
    """Flattened ellipse lock along a Catmull-Rom path through ctrl."""
    pts = catmull_rom(ctrl, samples=samples)
    ws = [w * wscale for w in resample(widths, len(pts))]
    ts = [t * tscale for t in resample(thicks, len(pts))]
    frames = _lock_frames(pts, hint)
    n = len(pts)
    verts, cols, wts = [], [], []
    start = []
    for i in range(n):
        if i == n - 1 and tip_end:
            start.append(len(verts))
            ctx = {"i": i, "j": 0, "u": 1.0, "v": 0.5, "ang": math.pi * 1.5, "axis": "tip"}
            verts.append(pts[i].copy())
            cols.append(color_fn(pts[i], ctx)); wts.append(weights_fn(pts[i], ctx))
            continue
        start.append(len(verts))
        u, v, _ = frames[i]
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides
            pos = pts[i] + u * (math.cos(ang) * ws[i]) + v * (math.sin(ang) * ts[i])
            ctx = {"i": i, "j": j, "u": i / (n - 1), "v": j / sides, "ang": ang}
            verts.append(pos)
            cols.append(color_fn(pos, ctx)); wts.append(weights_fn(pos, ctx))
    faces = []
    for i in range(n - 1):
        s0, s1 = start[i], start[i + 1]
        tip1 = (i + 1 == n - 1 and tip_end)
        for j in range(sides):
            j2 = (j + 1) % sides
            if tip1:
                faces.append((s0 + j, s0 + j2, s1))
            else:
                faces.append((s0 + j, s0 + j2, s1 + j2, s1 + j))
    if root_cap:
        c = len(verts)
        ctx = {"i": 0, "j": -1, "u": 0.0, "v": 0.5, "ang": 0.0, "axis": "cap"}
        verts.append(pts[0].copy()); cols.append(color_fn(pts[0], ctx)); wts.append(weights_fn(pts[0], ctx))
        for j in range(sides):
            faces.append((c, start[0] + (j + 1) % sides, start[0] + j))
    a.add(verts, faces, "M_Hair", cols, wts, True)


def _lock_frames(pts, hint):
    n = len(pts)
    tans = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        tans.append(t.normalized() if t.length > 1e-9 else Vector((0, 0, -1)))
    u = None
    frames = []
    for t in tans:
        if u is None or u.length < 1e-6:
            u = hint.cross(t)
            if u.length < 1e-5:
                u = Vector((1, 0, 0)).cross(t)
        u = u - t * u.dot(t)
        if u.length < 1e-6:
            u = hint.cross(t)
        u = u.normalized()
        v = t.cross(u).normalized()
        frames.append((u, v, t))
    return frames


def resample(vals, n):
    if len(vals) == 1:
        return [vals[0]] * n
    out = []
    for i in range(n):
        x = i / (n - 1) * (len(vals) - 1)
        k = min(int(x), len(vals) - 2)
        t = x - k
        out.append(vals[k] + (vals[k + 1] - vals[k]) * t)
    return out


def build_hair(q: dict):
    a = acc("Hair")
    add_ellipsoid(a, "M_Hair", HAIR_C, HAIR_R, seg=40, rings=30, color_fn=hair_cap_col,
                  weights_fn=lambda p, ctx: W("head"), skip_face_fn=hair_window)

    cx, cy, cz = HAIR_C

    def w_head_to(bone, z_root, z_tip, strength=0.92):
        def fn(p: Vector, ctx: dict):
            t = clamp01((z_root - p.z) / max(0.2, z_root - z_tip))
            t = t * t * (3 - 2 * t)
            return wmix(W("head"), W(bone), strength * t)
        return fn

    # =====================================================================
    # 1) back under-curtain: 13 broad blades emerging from the crown
    # =====================================================================
    n_base = 13
    for k in range(n_base):
        f = (k / (n_base - 1)) * 2.0 - 1.0
        deg = f * 86.0
        ar = math.radians(deg)
        sx, cs = math.sin(ar), math.cos(ar)
        var = 0.55 * math.sin(k * 2.3 + 0.7) + 0.45 * math.sin(k * 1.1 + 0.3)
        tipz = 1.42 + 0.155 * abs(f) ** 1.8 + 0.030 * var
        flare = 0.085 * abs(f) ** 2.0
        layer = 0.018 if (k % 2 == 1) else -0.004
        wob = 0.012 * math.sin(k * 1.3 + 1.0)
        ctrl = [
            (0.30 * sx, cy - 0.30 * cs, 3.25),
            (0.58 * math.sin(ar * 0.95), cy - 0.58 * math.cos(ar * 0.92), 2.97),
            (0.735 * math.sin(ar * 0.95), cy - 0.675 * math.cos(ar * 0.92) + layer, 2.58),
            (0.775 * math.sin(ar * 0.96), -0.065 - 0.69 * math.cos(ar * 0.86) + layer, 2.14),
            (0.695 * math.sin(ar * 0.97) + 0.20 * flare + 0.008 * math.sin(k * 1.9), -0.09 - 0.66 * math.cos(ar * 0.76) + layer, 1.80),
            (0.622 * math.sin(ar * 0.98) + 0.56 * flare + wob, -0.115 - 0.61 * math.cos(ar * 0.68) + layer, 1.56),
            (0.575 * math.sin(ar * 0.99) + flare + 0.006 * math.sin(k * 2.1), -0.135 - 0.565 * math.cos(ar * 0.64) + layer * 0.6, tipz),
        ]
        widths = [0.050, 0.094, 0.124, 0.144, 0.158, 0.132, 0.0]
        thicks = [0.010, 0.026, 0.040, 0.054, 0.058, 0.044, 0.0]
        bone = "hair_back_C" if abs(f) < 0.28 else ("hair_back_L" if f < 0 else "hair_back_R")
        wfn = w_head_to(bone, 2.92, tipz, 0.92)
        tw = (0.0, 5.0 * (1.0 if f >= 0 else -1.0) * (0.4 + 0.6 * abs(f)))
        cfn = _blade_color_fn(tip_pink=0.58, inner_tint=1.0, band_amp=0.90, high_z=3.02, band_sigma=0.088,
                              tip_z=tipz, seed=k * 1.3, groove_ink=0.72)
        add_hair_blade(a, ctrl, widths, thicks, cfn, wfn, outer=-1.0, hint=Vector((0, 1, 0)),
                       samples=13, cross=9, grooves=2, twist_deg=tw, tip_ext=0.014)
        if k % 3 == 1:
            sd = 1.0 if (k % 2 == 0) else -1.0
            _add_split_tip(a, ctrl, widths, thicks, cfn, wfn, frac=0.72, side=sd,
                           divert=Vector((sd * 0.050 * (0.55 + 0.45 * abs(f)), -0.014, -0.050)),
                           outer=-1.0, hint=Vector((0, 1, 0)), samples=7, cross=5, grooves=1, twist_deg=tw,
                           tip_ext=0.010)

    # =====================================================================
    # 2) inner purple / pink tufts peeking out below the outer layer
    # =====================================================================
    for k, (deg, tipz) in enumerate([(-74, 1.33), (-50, 1.29), (-24, 1.31), (2, 1.28), (28, 1.30), (54, 1.29), (76, 1.34)]):
        ar = math.radians(deg)
        sx, cs = math.sin(ar), math.cos(ar)
        ctrl = [
            (0.32 * sx, cy - 0.28 * cs, 2.62),
            (0.52 * sx, -0.07 - 0.50 * cs, 2.08),
            (0.555 * sx, -0.10 - 0.53 * cs, 1.74),
            (0.525 * sx, -0.12 - 0.505 * cs, 1.50),
            (0.47 * sx, -0.145 - 0.47 * cs, tipz),
        ]
        widths = [0.028, 0.070, 0.080, 0.070, 0.0]
        thicks = [0.008, 0.026, 0.030, 0.025, 0.0]
        cfn = _blade_color_fn(tip_pink=0.62, inner_tint=1.0, band_amp=0.0, sheen_amp=0.10, tip_z=tipz,
                              seed=4.0 + k, purple_bias=0.50, grooves=1, groove_ink=0.35)
        add_hair_blade(a, ctrl, widths, thicks, cfn, w_head_to("hair_back_C", 2.62, tipz, 0.90), outer=-1.0,
                       hint=Vector((0, 1, 0)), samples=10, cross=7, grooves=1, tip_ext=0.012)

    # =====================================================================
    # 3) back top overlay blades: 10 shorter, lighter accent locks layered on top
    # =====================================================================
    n_over = 10
    for k in range(n_over):
        f = (k / (n_over - 1)) * 2.0 - 1.0
        deg = f * 78.0
        ar = math.radians(deg)
        sx, cs = math.sin(ar), math.cos(ar)
        var = math.sin(k * 1.7 + 0.4)
        tipz = 1.66 + 0.16 * abs(f) ** 1.5 + 0.05 * var
        flare = 0.06 * abs(f) ** 2
        ctrl = [
            (0.20 * sx, cy - 0.20 * cs - 0.008, 3.285),
            (0.52 * math.sin(ar * 0.95), cy - 0.55 * math.cos(ar * 0.93) - 0.028, 3.02),
            (0.70 * math.sin(ar * 0.94), cy - 0.665 * math.cos(ar * 0.90) - 0.032, 2.60),
            (0.785 * math.sin(ar * 0.96), -0.065 - 0.705 * math.cos(ar * 0.86) - 0.034, 2.16),
            (0.715 * math.sin(ar * 0.96) + 0.01 * var, -0.095 - 0.675 * math.cos(ar * 0.80) - 0.032, 1.84),
            (0.640 * math.sin(ar * 0.97) + flare + 0.012 * var, -0.12 - 0.615 * math.cos(ar * 0.78) - 0.030, tipz),
        ]
        widths = [0.038, 0.072, 0.092, 0.100, 0.082, 0.0]
        thicks = [0.008, 0.018, 0.026, 0.034, 0.028, 0.0]
        bone = "hair_back_C" if abs(f) < 0.3 else ("hair_back_L" if f < 0 else "hair_back_R")
        wfn = w_head_to(bone, 2.9, tipz, 0.86)
        cfn = _blade_color_fn(tip_pink=0.44, inner_tint=0.75, band_amp=0.95, sheen_amp=0.36, high_z=3.04,
                              band_sigma=0.092, tip_z=tipz, seed=10.0 + k * 1.7, base_lift=0.18, groove_ink=0.55)
        tw = (0.0, 4.0 * (1.0 if f >= 0 else -1.0))
        add_hair_blade(a, ctrl, widths, thicks, cfn, wfn, outer=-1.0, hint=Vector((0, 1, 0)),
                       samples=11, cross=9, grooves=2, twist_deg=tw, tip_ext=0.014)
        if k % 2 == 0:
            sd = 1.0 if k % 4 == 0 else -1.0
            _add_split_tip(a, ctrl, widths, thicks, cfn, wfn, frac=0.70, side=sd,
                           divert=Vector((sd * 0.036, -0.010, -0.058)), outer=-1.0, hint=Vector((0, 1, 0)),
                           samples=7, cross=5, grooves=1, twist_deg=tw, tip_ext=0.010)

    # =====================================================================
    # 4) side locks (per side): wrap blade, front blade, cheek blade, side flick, flyaways
    # =====================================================================
    for s in (-1, 1):
        bone = "hair_side_L" if s < 0 else "hair_side_R"
        h_out = Vector((s * 0.52, 0.85, 0.0)).normalized()
        wfn_side = w_head_to(bone, 2.86, 1.42, 0.90)
        # 4a main broad wrap blade
        ctrl = [
            (s * 0.40, 0.02, 3.20),
            (s * 0.585, 0.21, 2.98),
            (s * 0.635, 0.35, 2.70),
            (s * 0.660, 0.392, 2.30),
            (s * 0.645, 0.365, 1.88),
            (s * 0.600, 0.315, 1.42),
        ]
        widths = [0.028, 0.090, 0.125, 0.150, 0.138, 0.0]
        thicks = [0.006, 0.028, 0.044, 0.050, 0.044, 0.0]
        cfn = _blade_color_fn(tip_pink=0.44, inner_tint=0.95, band_amp=0.78, sheen_amp=0.34, high_z=3.0,
                              band_sigma=0.08, tip_z=1.42, seed=20.0 + s, groove_ink=0.62)
        add_hair_blade(a, ctrl, widths, thicks, cfn, wfn_side, outer=1.0, hint=h_out, samples=15, cross=9,
                       grooves=2, twist_deg=(0.0, s * 9.0), tip_ext=0.018)
        _add_split_tip(a, ctrl, widths, thicks, cfn, wfn_side, frac=0.68, side=-s,
                       divert=Vector((s * 0.032, -0.038, -0.078)), outer=1.0, hint=h_out, samples=7, cross=5,
                       grooves=1, twist_deg=(0.0, s * 9.0), tip_ext=0.012)
        # 4b outer front thin blade
        ctrl = [
            (s * 0.48, 0.12, 3.08),
            (s * 0.635, 0.36, 2.74),
            (s * 0.675, 0.425, 2.32),
            (s * 0.665, 0.41, 1.86),
            (s * 0.615, 0.365, 1.52),
        ]
        add_hair_blade(a, ctrl, [0.018, 0.055, 0.068, 0.058, 0.0], [0.004, 0.022, 0.030, 0.026, 0.0],
                       _blade_color_fn(tip_pink=0.46, inner_tint=0.8, band_amp=0.86, sheen_amp=0.36, high_z=3.0,
                                       band_sigma=0.08, tip_z=1.52, seed=26.0 + s, base_lift=0.12, groove_ink=0.5),
                       w_head_to(bone, 2.84, 1.52, 0.86), outer=1.0,
                       hint=Vector((s * 0.32, 0.95, 0.0)).normalized(), samples=13, cross=7, grooves=1,
                       twist_deg=(0.0, s * 6.0), tip_ext=0.016)
        # 4c inner cheek blade
        ctrl = [
            (s * 0.42, 0.38, 2.99),
            (s * 0.512, 0.535, 2.68),
            (s * 0.536, 0.548, 2.36),
            (s * 0.508, 0.505, 2.06),
        ]
        add_hair_blade(a, ctrl, [0.030, 0.078, 0.098, 0.090, 0.0], [0.008, 0.030, 0.036, 0.034, 0.0],
                       _blade_color_fn(tip_pink=0.32, inner_tint=0.7, band_amp=0.62, sheen_amp=0.28, high_z=2.96,
                                       band_sigma=0.075, tip_z=2.08, seed=30.0 + s, groove_ink=0.5),
                       w_head_to(bone, 2.86, 2.08, 0.72), outer=1.0,
                       hint=Vector((s * 0.22, 0.97, 0.0)).normalized(), samples=12, cross=9, grooves=2,
                       twist_deg=(0.0, s * 4.0), tip_ext=0.016)
        # 4d back-side flick wisp (thin blade covering the side/back silhouette)
        ctrl = [
            (s * 0.56, 0.08, 2.90),
            (s * 0.70, 0.12, 2.42),
            (s * 0.73, 0.085, 1.98),
            (s * 0.725, 0.05, 1.70),
        ]
        add_hair_blade(a, ctrl, [0.020, 0.058, 0.050, 0.0], [0.008, 0.028, 0.024, 0.0],
                       _blade_color_fn(tip_pink=0.48, inner_tint=0.9, band_amp=0.55, sheen_amp=0.30, high_z=2.92,
                                       band_sigma=0.075, tip_z=1.72, seed=36.0 + s, base_lift=0.05, groove_ink=0.55),
                       w_head_to(bone, 2.86, 1.72, 0.84), outer=1.0,
                       hint=Vector((s * 0.95, 0.30, 0.0)).normalized(), samples=12, cross=7, grooves=1,
                       twist_deg=(0.0, s * -6.0), tip_ext=0.030)
        # 4e fine outer flyaway strand (temple to cheek, poking past the side hair)
        ctrl = [
            (s * 0.56, 0.24, 2.92),
            (s * 0.66, 0.32, 2.66),
            (s * 0.735, 0.32, 2.30),
            (s * 0.785, 0.29, 1.98),
        ]
        add_hair_blade(a, ctrl, [0.012, 0.028, 0.024, 0.0], [0.004, 0.012, 0.011, 0.0],
                       _blade_color_fn(tip_pink=0.35, inner_tint=0.5, band_amp=0.50, sheen_amp=0.30, high_z=2.95,
                                       band_sigma=0.07, tip_z=1.98, seed=40.0 + s, base_lift=0.08, groove_ink=0.4),
                       w_head_to(bone, 2.8, 1.98, 0.8), outer=1.0,
                       hint=Vector((s * 0.80, 0.60, 0.0)).normalized(), samples=10, cross=5, grooves=1,
                       tip_ext=0.028)
        # 4f two fine back flyaways escaping the curtain edge
        back_bone = "hair_back_L" if s < 0 else "hair_back_R"
        for hk, (p0, p1, p2) in enumerate([
            ((s * 0.65, -0.27, 2.15), (s * 0.75, -0.33, 1.88), (s * 0.83, -0.31, 1.60)),
            ((s * 0.60, -0.38, 1.86), (s * 0.70, -0.45, 1.60), (s * 0.755, -0.43, 1.34)),
        ]):
            add_hair_blade(a, [p0, p1, p2], [0.014, 0.024, 0.0], [0.006, 0.012, 0.0],
                           _blade_color_fn(tip_pink=0.55, inner_tint=0.9, band_amp=0.0, sheen_amp=0.25, tip_z=p2[2],
                                           seed=60.0 + s + hk, grooves=1, groove_ink=0.35),
                           w_head_to(back_bone, 2.8, p2[2], 0.88), outer=-1.0, hint=Vector((0, 1, 0)),
                           samples=8, cross=5, grooves=1, tip_ext=0.030)

    # =====================================================================
    # 5) bangs: 13 finer fringe blades emerging from the crown + 5 micro overlay strands
    # =====================================================================
    for k in range(13):
        f = (k - 6) / 6.0
        sgn = 1.0 if f >= 0 else -1.0
        tipz = 2.838 + 0.040 * abs(f) ** 1.8 + 0.008 * math.sin(k * 1.9 + 0.4)
        edge_k = 1.0 - 0.16 * abs(f) ** 2
        ctrl = [
            (0.20 * f, 0.10, 3.30),
            (0.40 * f, 0.408, 3.195),
            (0.482 * f, 0.512, 3.09),
            (0.532 * f + 0.004 * sgn, 0.576, 2.995),
            (0.558 * f + 0.008 * sgn, 0.600, 2.915),
            (0.580 * f + 0.011 * sgn, 0.624, tipz),
        ]
        widths = [w * edge_k for w in [0.030, 0.060, 0.100, 0.134, 0.140, 0.118, 0.0]]
        thicks = [0.004, 0.007, 0.014, 0.019, 0.018, 0.016, 0.0]
        bone = "hair_bang_L" if f < 0 else "hair_bang_R"

        def wbang(p, ctx, _b=bone, _f=abs(f)):
            t = clamp01((2.96 - p.z) / 0.14)
            return wmix(W("head"), W(_b), 0.55 * t * smoothstep(0.25, 0.75, _f))

        cfn = _blade_color_fn(tip_pink=0.12, inner_tint=0.25, band_amp=0.98, sheen_amp=0.26, high_z=3.06,
                              band_sigma=0.10, tip_z=tipz, seed=50.0 + k * 1.9, groove_ink=0.50)
        add_hair_blade(a, ctrl, widths, thicks, cfn, wbang, outer=1.0, hint=Vector((0, 1, 0)), samples=13, cross=9,
                       grooves=2, twist_deg=(0.0, sgn * 3.0), tip_ext=0.012)
        if k in (1, 5, 8, 11):
            sd = 1.0 if k in (1, 11) else -1.0
            _add_split_tip(a, ctrl, widths, thicks, cfn, wbang, frac=0.78, side=sd,
                           divert=Vector((sd * 0.013, 0.010, -0.040)), outer=1.0, hint=Vector((0, 1, 0)),
                           samples=6, cross=5, grooves=1, twist_deg=(0.0, sgn * 3.0), tip_ext=0.006)
    # micro fringe strands overlaying the main bangs for fine strand detail
    for k, (fx, fz, tilt) in enumerate([(-0.47, 2.905, -0.018), (-0.24, 2.895, 0.004), (0.02, 2.900, 0.0), (0.23, 2.902, -0.004), (0.46, 2.898, 0.018)]):
        ctrl = [
            (fx * 0.45, 0.08, 3.30),
            (fx * 0.95, 0.410, 3.20),
            (fx * 1.02, 0.545, 3.075),
            (fx + tilt * 0.5 + fx * 0.06, 0.628, 2.965),
            (fx + tilt, 0.660, fz),
        ]
        add_hair_blade(a, ctrl, [0.014, 0.032, 0.046, 0.040, 0.0], [0.003, 0.008, 0.011, 0.010, 0.0],
                       _blade_color_fn(tip_pink=0.14, inner_tint=0.25, band_amp=0.92, sheen_amp=0.40, high_z=3.05,
                                       band_sigma=0.10, tip_z=fz, seed=70.0 + k, base_lift=0.22, groove_ink=0.38),
                       lambda p, ctx: W("head"), outer=1.0, hint=Vector((0, 1, 0)), samples=11, cross=7, grooves=1,
                       tip_ext=0.010)


# ---------------------------------------------------------------------------
# Horns
# ---------------------------------------------------------------------------


def build_horns(q: dict):
    a = acc("Horns")
    sides = int(max(10, round(14 * max(0.7, q["seg"]))))
    for s in (-1, 1):
        ctrl = [
            (s * 0.245, 0.085, 3.15),
            (s * 0.325, 0.075, 3.30),
            (s * 0.398, 0.052, 3.45),
            (s * 0.452, 0.025, 3.60),
            (s * 0.474, -0.005, 3.74),
            (s * 0.452, -0.035, 3.87),
        ]
        pts = catmull_rom(ctrl, samples=22)
        radii = resample([0.142, 0.134, 0.112, 0.084, 0.052, 0.0], len(pts))

        def cfn(p, ctx, _s=s):
            u = ctx.get("u", 0.5)
            ang = ctx.get("ang", 0.0)
            col = ramp([
                (0.00, C(PAL["horn_deep"])),
                (0.22, C(PAL["horn_base"])),
                (0.55, C(PAL["horn_mid"])),
                (0.82, C(PAL["horn_tip"])),
                (1.00, C("#C7A0FF")),
            ], u)
            # front-outer highlight streak (v axis = +Y front for upward horns)
            hl = math.exp(-((ang - 1.15) / 0.42) ** 2) * (0.35 + 0.65 * u)
            col = mix(col, C("#EFE2FF"), 0.80 * clamp01(hl))
            # dark inner/back edge gives volume
            dark = math.exp(-((ang + 1.35) / 0.60) ** 2) * (1.0 - 0.45 * u)
            col = mix(col, C(PAL["horn_deep"]), 0.50 * clamp01(dark))
            # subtle tip darkening right at the very point for definition
            return col

        add_tube(a, "M_Horn", pts, radii, sides=sides, color_fn=cfn, weights_fn=lambda p, ctx: W("head"),
                 cap_start=True, cap_end=False, tip_end=True, hint=Vector((0, 1, 0)))
        # collar ring at the base (reads as the horn emerging from the hair)
        add_tube(a, "M_Horn", [Vector((s * 0.232, 0.095, 3.10)), Vector((s * 0.252, 0.088, 3.152))],
                 [0.162, 0.148], sides=sides, color_fn=lambda p, ctx: C(PAL["horn_deep"]),
                 weights_fn=lambda p, ctx: W("head"), cap_start=True, cap_end=True, hint=Vector((0, 1, 0)))
