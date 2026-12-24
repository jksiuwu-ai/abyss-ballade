"""Skin torso, neck, arms, hands, legs/stockings and chunky platform boots."""
from __future__ import annotations

import math

from mathutils import Euler, Vector

from config import *
from core import (C, W, acc, add_box, add_ellipsoid, add_loft, add_tube, catmull_rom, clamp01, lerp, mix, mul,
                  ramp, resample_scalar, smoothstep, wblend, wmix)

# ---------------------------------------------------------------------------
# Reusable helpers
# ---------------------------------------------------------------------------


def ellipse_ring(z: float, rx: float, ry: float, cx: float = 0.0, cy: float = 0.0, n: int = 32,
                 y_shift_fn=None):
    pts = []
    for j in range(n):
        a = 2 * math.pi * j / n
        p = Vector((cx + math.cos(a) * rx, cy + math.sin(a) * ry, z))
        if y_shift_fn is not None:
            p = y_shift_fn(p, a)
        pts.append(p)
    return pts


def arm_weight_fn(side: str, shoulder_blend: float = 0.45):
    """side: 'L' or 'R'. ctx['u'] along the arm path 0=shoulder .. 1=wrist."""
    ua, fa, hd = "upper_arm_" + side, "forearm_" + side, "hand_" + side

    def fn(p: Vector, ctx: dict):
        u = ctx.get("u", 0.0)
        if u < 0.10:
            return wmix(W("chest"), W(ua), shoulder_blend + (1 - shoulder_blend) * smoothstep(0.0, 0.10, u))
        if u < 0.38:
            return W(ua)
        if u < 0.52:
            return wmix(W(ua), W(fa), smoothstep(0.38, 0.52, u))
        if u < 0.92:
            return W(fa)
        return wmix(W(fa), W(hd), smoothstep(0.92, 1.0, u))

    return fn


def staff_point(z: float) -> Vector:
    bx, by, bz = STAFF_BOTTOM
    tx, ty, tz = STAFF_TOP
    t = (z - bz) / (tz - bz)
    return Vector((lerp(bx, tx, t), lerp(by, ty, t), z))


# ---------------------------------------------------------------------------
# Neck & torso (skin)
# ---------------------------------------------------------------------------


def _torso_weight(p: Vector, ctx: dict):
    z = p.z
    if z >= 1.80:
        return wmix(W("chest"), W("neck"), 0.45 * smoothstep(1.80, 1.92, z))
    if z >= 1.60:
        return W("chest")
    if z >= 1.42:
        return wmix(W("spine"), W("chest"), smoothstep(1.42, 1.60, z))
    return wmix(W("hips"), W("spine"), smoothstep(1.16, 1.42, z))


def _skin_col(shade_back: float = 0.55, z: float | None = None, x: float = 0.0):
    base = C(PAL["skin"])

    def fn(p: Vector, ctx: dict):
        front = smoothstep(-0.12, 0.2, p.y)
        col = mix(C(PAL["skin_warm"]), base, 0.35 + 0.65 * front)
        col = mix(col, C(PAL["skin_shade"]), shade_back * (1.0 - front))
        # soft occlusion toward the sides
        col = mix(col, C(PAL["skin_shade"]), 0.28 * smoothstep(0.22, 0.42, abs(p.x)))
        return col

    return fn


def build_body(q: dict):
    a = acc("Body")
    n = max(16, int(round(32 * q["seg"])))

    # ---- neck ----
    add_loft(a, "M_Skin", [
        ellipse_ring(1.74, 0.145, 0.125, 0.0, 0.02, n),
        ellipse_ring(1.82, 0.122, 0.112, 0.0, 0.025, n),
        ellipse_ring(1.92, 0.112, 0.105, 0.0, 0.03, n),
        ellipse_ring(2.02, 0.118, 0.110, 0.0, 0.03, n),
    ], color_fn=lambda p, ctx: mix(C(PAL["skin_shade"]), C(PAL["skin"]), 0.25 + 0.5 * smoothstep(-0.1, 0.15, p.y)),
        weights_fn=lambda p, ctx: wmix(W("chest"), W("neck"), smoothstep(1.76, 1.86, p.z)), close=True)

    # ---- torso (skin under the dress; bare shoulders / upper chest / upper back) ----
    levels = [
        (1.14, 0.275, 0.20, 0.02),
        (1.22, 0.268, 0.195, 0.02),
        (1.30, 0.255, 0.185, 0.02),
        (1.40, 0.272, 0.192, 0.02),
        (1.52, 0.305, 0.210, 0.022),
        (1.63, 0.335, 0.212, 0.025),
        (1.72, 0.342, 0.198, 0.025),
        (1.80, 0.292, 0.172, 0.025),
        (1.86, 0.185, 0.135, 0.025),
        (1.895, 0.125, 0.112, 0.028),
    ]
    rings = [ellipse_ring(z, rx, ry, 0.0, cy, n) for z, rx, ry, cy in levels]

    def torso_col(p, ctx):
        base = C(PAL["skin"])
        front = smoothstep(-0.05, 0.18, p.y)
        col = mix(C(PAL["skin_warm"]), base, 0.35 + 0.65 * front)
        col = mix(col, C(PAL["skin_shade"]), 0.50 * (1.0 - front) + 0.22 * smoothstep(0.24, 0.36, abs(p.x)))
        # subtle collarbone / cleavage hints
        if p.y > 0.08 and 1.60 < p.z < 1.80:
            col = mix(col, C(PAL["skin_light"]), 0.22)
        return col

    add_loft(a, "M_Skin", rings, color_fn=torso_col, weights_fn=_torso_weight, close=True)

    # ---- shoulder caps (skin) ----
    for s in (-1, 1):
        sfx = "R" if s > 0 else "L"
        add_ellipsoid(a, "M_Skin", (s * 0.352, 0.0, 1.715), (0.112, 0.112, 0.102), seg=max(14, n // 2), rings=12,
                      color_fn=lambda p, ctx: mix(C(PAL["skin"]), C(PAL["skin_shade"]), 0.30 + 0.25 * smoothstep(0.0, -0.12, p.y) + 0.15 * smoothstep(1.76, 1.62, p.z)),
                      weights_fn=lambda p, ctx, _sfx=sfx: wmix(W("chest"), W("upper_arm_" + _sfx), 0.45))

    _build_arms(a, q, n)
    _build_hands(a, q)


# ---------------------------------------------------------------------------
# Arms
# ---------------------------------------------------------------------------


def _arm_ctrl(side: str):
    if side == "R":
        return [SH_R, (0.47, 0.02, 1.60), EL_R, (0.665, 0.10, 1.37), WR_R]
    return [SH_L, (-0.475, 0.02, 1.59), EL_L, (-0.652, 0.075, 1.275), WR_L]


def _build_arms(a, q: dict, ring_n: int):
    sides = 14 if q["detail"] else 10
    for side in ("R", "L"):
        pts = catmull_rom(_arm_ctrl(side), samples=18)
        radii = resample_scalar([0.086, 0.082, 0.073, 0.064, 0.058], len(pts))
        wfn = arm_weight_fn(side)

        def col(p, ctx):
            # underside / inner arm slightly shaded
            base = C(PAL["skin"])
            up = math.sin(ctx.get("ang", math.pi * 0.5))  # +1 toward +Y (front), -1 toward -Y (back)
            front = clamp01(0.5 + 0.5 * up)
            c = mix(C(PAL["skin_warm"]), base, 0.30 + 0.70 * front)
            c = mix(c, C(PAL["skin_shade"]), 0.42 * (1.0 - front))
            # elbow crease tint
            c = mix(c, C(PAL["skin_shade"]), 0.20 * math.exp(-((ctx.get("u", 0.0) - 0.5) / 0.07) ** 2))
            return c

        add_tube(a, "M_Skin", pts, radii, sides=sides, color_fn=col, weights_fn=wfn,
                 cap_start=True, cap_end=True, hint=Vector((0, 1, 0)))
        # elbow joint blob to hide bends
        e = pts[len(pts) // 2]
        add_ellipsoid(a, "M_Skin", e, (0.074, 0.072, 0.074), seg=12, rings=8,
                      color_fn=lambda p, ctx: mix(C(PAL["skin"]), C(PAL["skin_shade"]), 0.25),
                      weights_fn=lambda p, ctx, _s=side: wmix(W("upper_arm_" + _s), W("forearm_" + _s), 0.5))


# ---------------------------------------------------------------------------
# Hands
# ---------------------------------------------------------------------------


def _finger(a, side: str, pts, radii, color_fn, sides=7):
    add_tube(a, "M_Skin", pts, radii, sides=sides, color_fn=color_fn,
             weights_fn=lambda p, ctx, _h="hand_" + side: W(_h), cap_start=True, tip_end=True,
             hint=Vector((0, 1, 0)))


def _build_hands(a, q: dict):
    skin = C(PAL["skin"])

    def hcol(p, ctx):
        fr = smoothstep(-0.02, 0.03, (p.y - 0.10))
        c = mix(C(PAL["skin_warm"]), skin, 0.4 + 0.6 * fr)
        return mix(c, C(PAL["skin_shade"]), 0.30 * smoothstep(0.02, -0.03, p.y - 0.10))

    # ---- left hand: relaxed open hand at the end of the left arm ----
    palm_c = Vector((HAND_L[0] - 0.004, HAND_L[1] + 0.005, HAND_L[2] + 0.012))
    add_ellipsoid(a, "M_Skin", palm_c, (0.052, 0.036, 0.072), seg=14, rings=10, color_fn=hcol,
                  weights_fn=lambda p, ctx: W("hand_L"), rot=Euler((math.radians(8), math.radians(-10), math.radians(-8)), "XYZ"))
    base_z = palm_c.z - 0.055
    for i in range(4):
        x = palm_c.x - 0.034 + i * 0.0225
        ln = [0.072, 0.082, 0.078, 0.064][i]
        p0 = Vector((x, palm_c.y + 0.004, base_z))
        p1 = Vector((x + (i - 1.5) * -0.004, palm_c.y + 0.012, base_z - ln * 0.55))
        p2 = Vector((x + (i - 1.5) * -0.007, palm_c.y + 0.022, base_z - ln))
        _finger(a, "L", catmull_rom([p0, p1, p2], samples=6), resample_scalar([0.016, 0.0145, 0.0105], 6), hcol)
    # thumb (toward the body)
    t0 = Vector((palm_c.x + 0.040, palm_c.y + 0.012, palm_c.z + 0.012))
    t1 = Vector((palm_c.x + 0.062, palm_c.y + 0.030, palm_c.z - 0.026))
    t2 = Vector((palm_c.x + 0.060, palm_c.y + 0.040, palm_c.z - 0.058))
    _finger(a, "L", catmull_rom([t0, t1, t2], samples=6), resample_scalar([0.020, 0.017, 0.012], 6), hcol)

    # ---- right hand: fist gripping the staff at z = STAFF_GRIP_Z ----
    g = staff_point(STAFF_GRIP_Z)
    palm_c = g + Vector((0.012, -0.012, 0.004))
    add_ellipsoid(a, "M_Skin", palm_c, (0.064, 0.062, 0.076), seg=14, rings=10, color_fn=hcol,
                  weights_fn=lambda p, ctx: W("hand_R"), rot=Euler((0, 0, math.radians(10)), "XYZ"))
    # fingers wrapping around the front (+Y) of the shaft
    for i in range(4):
        z = g.z - 0.046 + i * 0.029
        x0 = g.x - 0.052
        pts = catmull_rom([
            (x0, g.y - 0.012, z + 0.004),
            (g.x - 0.010, g.y + 0.046, z),
            (g.x + 0.045, g.y + 0.040, z - 0.004),
            (g.x + 0.060, g.y + 0.004, z - 0.008),
        ], samples=8)
        _finger(a, "R", pts, resample_scalar([0.019, 0.021, 0.019, 0.015], 8), hcol)
    # thumb wrapping the back/inner side
    tb = catmull_rom([
        (g.x - 0.050, g.y - 0.026, g.z + 0.042),
        (g.x - 0.020, g.y + 0.022, g.z + 0.058),
        (g.x + 0.034, g.y + 0.042, g.z + 0.050),
    ], samples=7)
    _finger(a, "R", tb, resample_scalar([0.022, 0.020, 0.015], 7), hcol)


# ---------------------------------------------------------------------------
# Legs + thigh-high stockings
# ---------------------------------------------------------------------------


def _leg_col(p: Vector, ctx: dict):
    z = p.z
    skin = mix(C(PAL["skin"]), C(PAL["skin_shade"]), 0.35 * smoothstep(0.15, -0.10, p.y) + 0.12)
    if z > STOCKING_TOP_Z + 0.020:
        # absolute-territory skin band
        return mix(skin, C(PAL["skin_warm"]), 0.35 * smoothstep(0.0, 0.12, p.y))
    if z > STOCKING_TOP_Z - 0.022:
        # stocking welt: slightly lighter, semi-sheer band with a crisp top edge
        edge = smoothstep(STOCKING_TOP_Z + 0.020, STOCKING_TOP_Z + 0.002, z)
        band = smoothstep(STOCKING_TOP_Z - 0.022, STOCKING_TOP_Z - 0.004, z)
        col = mix(C(PAL["stocking"]), C(PAL["stocking_band"]), 0.7 * band)
        return mix(mix(C(PAL["stocking_hi"]), C(PAL["stocking_band"]), 0.45), col, edge)
    # stocking body: dark sheer gradient, lighter toward front centre, darker at edges/back
    ang = ctx.get("ang", ctx.get("v", 0.25) * 2.0 * math.pi)
    front = clamp01(0.5 + 0.5 * math.sin(ang))
    col = mix(C(PAL["stocking_dark"]), C(PAL["stocking"]), 0.32 + 0.68 * front)
    # diaphanous highlight down the shin centre
    hl = math.exp(-((ang - math.pi * 0.5) / 0.55) ** 2) * smoothstep(0.84, 0.56, z) * smoothstep(0.36, 0.46, z)
    col = mix(col, C(PAL["stocking_hi"]), 0.62 * hl)
    # top band just below the welt slightly lighter (sheer effect)
    top = smoothstep(STOCKING_TOP_Z - 0.11, STOCKING_TOP_Z - 0.02, z)
    col = mix(col, C(PAL["stocking_top"]), 0.62 * top)
    # side highlight streak (sheer stocking catches rim light)
    side_hl = math.exp(-((ang - 0.55) / 0.30) ** 2) + math.exp(-((ang - 2.59) / 0.30) ** 2)
    col = mix(col, C(PAL["stocking_hi"]), 0.22 * clamp01(side_hl) * smoothstep(0.80, 0.50, z))
    # darker toward the boot
    col = mix(col, C(PAL["stocking_dark"]), 0.35 * smoothstep(0.56, 0.40, z))
    return col


def _leg_weight(side: str):
    th, sh, ft = "thigh_" + side, "shin_" + side, "foot_" + side

    def fn(p: Vector, ctx: dict):
        z = p.z
        if z > 0.80:
            return W(th)
        if z > 0.60:
            return wmix(W(th), W(sh), smoothstep(0.80, 0.60, z))
        if z > 0.34:
            return W(sh)
        return wmix(W(sh), W(ft), smoothstep(0.34, 0.20, z))

    return fn


def build_legs(q: dict):
    a = acc("Legs")
    n = max(14, int(round(22 * q["seg"])))
    levels = [
        # (z, rx, ry, y_off)
        (1.24, 0.138, 0.148, 0.000),
        (1.14, 0.136, 0.146, 0.002),
        (1.04, 0.133, 0.142, 0.006),
        (0.96, 0.128, 0.135, 0.010),
        (0.90, 0.124, 0.129, 0.012),
        (STOCKING_TOP_Z + 0.020, 0.123, 0.127, 0.014),
        (STOCKING_TOP_Z, 0.121, 0.125, 0.014),
        (STOCKING_TOP_Z - 0.030, 0.118, 0.122, 0.014),
        (0.76, 0.110, 0.116, 0.016),
        (0.70, 0.104, 0.112, 0.018),
        (0.62, 0.104, 0.114, 0.012),
        (0.54, 0.094, 0.102, 0.010),
        (0.46, 0.083, 0.090, 0.012),
        (0.40, 0.079, 0.085, 0.012),
        (0.30, 0.074, 0.080, 0.010),
    ]
    for s in (-1, 1):
        side = "R" if s > 0 else "L"
        rings = [ellipse_ring(z, rx * 0.95, ry * 0.95, s * LEG_X, y_off, n) for z, rx, ry, y_off in levels]
        add_loft(a, "M_Skin", rings, color_fn=_leg_col, weights_fn=_leg_weight(side), close=True,
                 cap_start=True, cap_end=True)
        # soft welt roll at the stocking top
        for zc, rr, colr in [(STOCKING_TOP_Z + 0.004, 0.0095, C(PAL["stocking_band"])),
                             (STOCKING_TOP_Z + 0.018, 0.0055, C(PAL["stocking_hi"]))]:
            ring_pts = ellipse_ring(zc, 0.121 + 0.004, 0.125 + 0.004, s * LEG_X, 0.014, n)
            ring_pts.append(ring_pts[0].copy())
            add_tube(a, "M_Skin", ring_pts, rr, sides=7, color_fn=lambda p, ctx, _c=colr: _c,
                     weights_fn=lambda p, ctx, _s=side: W("thigh_" + _s), cap_start=False, cap_end=False,
                     hint=Vector((0, 0, 1)))
        # knee cap soft volume so bends keep a cute silhouette
        add_ellipsoid(a, "M_Skin", (s * LEG_X, 0.024, 0.705), (0.094, 0.092, 0.085), seg=14, rings=10,
                      color_fn=lambda p, ctx: mix(C(PAL["stocking"]), C(PAL["stocking_hi"]), 0.35 * smoothstep(0.0, 0.09, p.y) + 0.10),
                      weights_fn=lambda p, ctx, _s=side: wmix(W("thigh_" + _s), W("shin_" + _s), 0.5))


# ---------------------------------------------------------------------------
# Boots
# ---------------------------------------------------------------------------


def _boot_col(p: Vector, ctx: dict):
    base = C(PAL["boot"])
    ang = ctx.get("ang", 0.0)
    up = 0.5 + 0.5 * math.sin(ang)  # for vertical shaft tubes: +Y front
    c = mix(C(PAL["boot_dark"]), base, 0.35 + 0.65 * up)
    hl = math.exp(-((ang - math.pi * 0.5) / 0.5) ** 2)
    c = mix(c, C(PAL["boot_hi"]), 0.55 * hl)
    return c


def _boot_weight(p: Vector, ctx: dict, side: str):
    sh, ft, toe = "shin_" + side, "foot_" + side, "toe_" + side
    z = p.z
    if z > 0.25:
        return W(sh)
    if z > 0.15:
        return wmix(W(sh), W(ft), smoothstep(0.25, 0.15, z))
    # toe roll only for the front part of the shoe
    if p.y > 0.12 and z < 0.14:
        return wmix(W(ft), W(toe), smoothstep(0.12, 0.22, p.y))
    return W(ft)


def build_boots(q: dict):
    a = acc("Boots")
    n = max(16, int(round(28 * q["seg"])))
    for s in (-1, 1):
        side = "R" if s > 0 else "L"
        x = s * LEG_X
        wfn = lambda p, ctx, _s=side: _boot_weight(p, ctx, _s)

        def bcol(p, ctx, _s=side):
            c = _boot_col(p, ctx)
            # light from the outside & front
            c = mix(c, C(PAL["boot_hi"]), 0.25 * smoothstep(0.15, 0.26, p.y))
            return c

        # ---- slouchy shaft ----
        shaft_levels = [
            (0.085, 0.108, 0.126, 0.012),
            (0.14, 0.116, 0.132, 0.012),
            (0.175, 0.110, 0.124, 0.010),   # slouch groove
            (0.215, 0.118, 0.130, 0.008),   # slouch bulge
            (0.255, 0.111, 0.123, 0.006),
            (0.300, 0.119, 0.130, 0.006),
            (0.345, 0.113, 0.124, 0.006),
            (0.385, 0.122, 0.134, 0.006),   # cuff top rise
            (0.430, 0.126, 0.138, 0.008),   # rolled cuff outer
            (0.462, 0.118, 0.130, 0.008),
            (0.472, 0.104, 0.116, 0.008),
        ]
        rings = [ellipse_ring(z, rx, ry, x, cy, n) for z, rx, ry, cy in shaft_levels]

        def shaft_col(p, ctx, _s=side, _x=x):
            ang = 2 * math.pi * ctx.get("j", 0) / max(1, n)
            c = _boot_col(p, {"ang": ang})
            # cuff & slouch folds highlight
            fold = math.exp(-((p.z - 0.22) / 0.03) ** 2) + math.exp(-((p.z - 0.305) / 0.025) ** 2)
            c = mix(c, C(PAL["boot_hi"]), 0.30 * fold * clamp01(0.4 + 0.6 * math.sin(ang)))
            # rolled cuff top lighter rim
            cuff = smoothstep(0.40, 0.455, p.z)
            c = mix(c, C(PAL["boot_hi"]), 0.40 * cuff * clamp01(0.3 + 0.7 * math.sin(ang)))
            return c

        add_loft(a, "M_Leather", rings, color_fn=shaft_col, weights_fn=wfn, close=True, cap_start=False, cap_end=True)

        # ---- rolled cuff torus ----
        cuff_pts = ellipse_ring(0.438, 0.132, 0.144, x, 0.007, n)
        cuff_pts.append(cuff_pts[0].copy())
        add_tube(a, "M_Leather", cuff_pts, 0.027, sides=10, color_fn=lambda p, ctx: mix(C(PAL["boot"]), C(PAL["boot_hi"]), 0.35 + 0.45 * clamp01(0.5 + 0.5 * math.sin(ctx.get("ang", 1.57)))),
                 weights_fn=wfn, cap_start=False, cap_end=False, hint=Vector((0, 0, 1)))

        # ---- foot (loft along +Y) ----
        foot_pts = catmull_rom([
            (x, -0.115, 0.110),
            (x, -0.03, 0.108),
            (x, 0.075, 0.100),
            (x, 0.175, 0.094),
            (x, 0.255, 0.090),
            (x, 0.300, 0.086),
        ], samples=14)
        foot_r = resample_scalar([0.094, 0.110, 0.116, 0.120, 0.118, 0.102], len(foot_pts))

        def foot_col(p, ctx, _x=x):
            # ctx ang: 90deg = +Z top; 270deg = -Z bottom
            up = math.sin(ctx.get("ang", 1.57))
            c = mix(C(PAL["boot_dark"]), C(PAL["boot"]), 0.35 + 0.65 * clamp01(0.5 + 0.5 * up))
            # toe-cap seam highlight
            seam = math.exp(-((p.y - 0.205) / 0.012) ** 2)
            c = mix(c, C(PAL["boot_hi"]), 0.35 * seam)
            # shiny toe highlight on top
            c = mix(c, C(PAL["boot_hi"]), 0.45 * clamp01(up) ** 2 * smoothstep(0.12, 0.24, p.y))
            c = mix(c, C(PAL["sole"]), 0.6 * smoothstep(-0.15, -0.75, up))
            return c

        add_tube(a, "M_Leather", foot_pts, foot_r, sides=max(12, n // 2), color_fn=foot_col,
                 weights_fn=wfn, wscale=1.0, tscale=0.72, cap_start=True, cap_end=True,
                 hint=Vector((0, 0, 1)))
        # toe cap overlay (slightly larger short loft at the front)
        toe_pts = catmull_rom([(x, 0.185, 0.093), (x, 0.255, 0.090), (x, 0.305, 0.086)], samples=7)
        toe_r = resample_scalar([0.122, 0.121, 0.106], len(toe_pts))
        add_tube(a, "M_Leather", toe_pts, toe_r, sides=max(12, n // 2), color_fn=foot_col,
                 weights_fn=wfn, wscale=1.005, tscale=0.728, cap_start=False, cap_end=True,
                 hint=Vector((0, 0, 1)))

        # ---- chunky platform sole ----
        sole_pts = catmull_rom([
            (x, -0.155, 0.042),
            (x, -0.06, 0.042),
            (x, 0.06, 0.040),
            (x, 0.17, 0.038),
            (x, 0.27, 0.036),
            (x, 0.325, 0.036),
        ], samples=14)
        sole_r = resample_scalar([0.118, 0.132, 0.138, 0.142, 0.140, 0.120], len(sole_pts))

        def sole_col(p, ctx):
            v = math.sin(ctx.get("ang", 1.57))
            c = mix(C(PAL["boot_dark"]), C(PAL["sole"]), 0.30 + 0.70 * clamp01(0.5 + 0.5 * v))
            # welt line near the top of the sole
            c = mix(c, C(PAL["boot_hi"]), 0.35 * math.exp(-((p.z - 0.070) / 0.009) ** 2))
            # tread grooves (bottom)
            if p.z < 0.020:
                c = mix(c, C("#050408"), 0.6)
            return c

        add_tube(a, "M_Leather", sole_pts, sole_r, sides=max(12, n // 2), color_fn=sole_col,
                 weights_fn=wfn, wscale=1.0, tscale=0.305, cap_start=True, cap_end=True,
                 hint=Vector((0, 0, 1)))
        # heel block
        add_ellipsoid(a, "M_Leather", (x, -0.075, 0.035), (0.108, 0.085, 0.036), seg=14, rings=8,
                      color_fn=lambda p, ctx: mix(C(PAL["sole"]), C(PAL["boot_dark"]), 0.4),
                      weights_fn=wfn)

        # ---- ankle straps + metal buckles ----
        for k, (z_s, w_ring) in enumerate([(0.155, 0.0135), (0.245, 0.0135)]):
            rr_x, rr_y = (0.124, 0.138) if k == 0 else (0.128, 0.140)
            sp = ellipse_ring(z_s, rr_x, rr_y, x, 0.008, n)
            sp.append(sp[0].copy())

            def strap_col(p, ctx, _k=k):
                v = clamp01(0.5 + 0.5 * math.sin(ctx.get("ang", 1.57)))
                return mix(C(PAL["ribbon_dark"]), C(PAL["boot_hi"]), 0.25 + 0.55 * v)

            add_tube(a, "M_Leather", sp, w_ring, sides=8, color_fn=strap_col, weights_fn=wfn,
                     cap_start=False, cap_end=False, hint=Vector((0, 0, 1)))
            # buckle on the outer side
            bx = x + s * (rr_x + 0.012)
            add_box(a, "M_Metal", (bx, 0.02, z_s), (0.030, 0.052, 0.048), C(PAL["metal"]), wfn,
                    rot=Euler((0, 0, 0), "XYZ"))
            add_box(a, "M_Leather", (bx + s * 0.011, 0.02, z_s), (0.014, 0.030, 0.028), C(PAL["boot_dark"]), wfn)
        # cuff buckle (outer side)
        bx = x + s * (0.126 + 0.014)
        add_box(a, "M_Metal", (bx, -0.005, 0.425), (0.028, 0.050, 0.050), C(PAL["metal"]), wfn)
        add_box(a, "M_Leather", (bx + s * 0.010, -0.005, 0.425), (0.014, 0.028, 0.028), C(PAL["boot_dark"]), wfn)
        # instep strap across the top of the foot
        ip = catmull_rom([(x - 0.118, 0.085, 0.085), (x - 0.06, 0.085, 0.168), (x, 0.085, 0.180),
                          (x + 0.06, 0.085, 0.168), (x + 0.118, 0.085, 0.085)], samples=12)
        add_tube(a, "M_Leather", ip, 0.016, sides=8,
                 color_fn=lambda p, ctx: mix(C(PAL["ribbon_dark"]), C(PAL["boot_hi"]), 0.20 + 0.5 * clamp01(0.5 + 0.5 * math.sin(ctx.get("ang", 1.57)))),
                 weights_fn=wfn, cap_start=True, cap_end=True, hint=Vector((0, 1, 0)))
        add_box(a, "M_Metal", (x + s * 0.072, 0.085, 0.176), (0.036, 0.044, 0.026), C(PAL["metal"]), wfn)
