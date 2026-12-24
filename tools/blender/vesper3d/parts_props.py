"""Bat wings (membrane + ribs) and the clawed staff with orb + gem."""
from __future__ import annotations

import math

from mathutils import Vector

from config import *
from core import (C, W, acc, add_ellipsoid, add_grid_patch, add_loft, add_tube, catmull_rom, clamp01, lerp, mix, mul,
                  ramp, resample_scalar, smoothstep, wmix)

TWO_PI = 2.0 * math.pi

# ---------------------------------------------------------------------------
# Wings
# ---------------------------------------------------------------------------

WING_ROOT = Vector((0.26, -0.225, 1.58))
WING_WRIST = Vector((0.745, -0.33, 1.88))
WING_CLAW = Vector((0.865, -0.355, 2.04))
WING_FINGERS = [
    Vector((1.120, -0.39, 1.860)),
    Vector((1.110, -0.41, 1.520)),
    Vector((0.930, -0.40, 1.240)),
    Vector((0.640, -0.345, 1.100)),
]


def _mirror(p: Vector, s: int) -> Vector:
    return Vector((p.x * s, p.y, p.z))


def _wing_boundary(s: int):
    Wp = _mirror(WING_WRIST, s)
    tips = [_mirror(F, s) for F in WING_FINGERS] + [_mirror(WING_ROOT, s)]
    pts = []
    for i in range(len(tips) - 1):
        A, B = tips[i], tips[i + 1]
        mid = (A + B) * 0.5
        Cc = Wp + (mid - Wp) * 0.72
        for k in range(6):
            t = k / 6.0
            u = 1 - t
            pts.append(A * (u * u) + Cc * (2 * u * t) + B * (t * t))
    pts.append(tips[-1].copy())
    return pts  # 25 points


def build_wings(q: dict):
    a = acc("Wings")
    nu = 9 if q["detail"] else 6
    for s, suffix in ((1, "R"), (-1, "L")):
        Wp = _mirror(WING_WRIST, s)
        Rp = _mirror(WING_ROOT, s)
        Cp = _mirror(WING_CLAW, s)
        tips = [_mirror(F, s) for F in WING_FINGERS]
        bpts = _wing_boundary(s)
        nb = len(bpts) - 1

        def b_at(v):
            x = v * nb
            i = min(int(x), nb - 1)
            return bpts[i].lerp(bpts[i + 1], x - i)

        def mem_fn(u, v):
            r = 0.06 + 0.94 * u
            B = b_at(v)
            p = Wp.lerp(B, r)
            # billow + slight downward sag of the membrane mid-span
            billow = 0.050 * math.sin(math.pi * clamp01((r - 0.06) / 0.94)) * (0.55 + 0.45 * math.sin(math.pi * v))
            sag = -0.018 * math.sin(math.pi * v) * (r ** 1.2)
            p.y -= billow
            p.z += sag
            return p

        def mem_col(p, ctx):
            r = 0.06 + 0.94 * ctx["u"]
            v = ctx["v"]
            col = mix(C(PAL["wing_deep"]), C(PAL["wing_dark"]), smoothstep(0.06, 0.44, r))
            col = mix(col, C(PAL["wing"]), smoothstep(0.30, 0.84, r) * (0.68 + 0.32 * math.sin(math.pi * v)))
            # warm translucent glow in the mid-membrane window between fingers
            glow = math.exp(-((r - 0.62) / 0.20) ** 2) * (0.30 + 0.70 * math.sin(math.pi * v) ** 1.2)
            col = mix(col, C(PAL["wing_hi"]), 0.44 * glow)
            col = mix(col, C("#9A5A6E"), 0.16 * glow * smoothstep(0.3, 0.9, math.sin(math.pi * v * 4.0) ** 2))
            # darker just inside the outer rim, then a thin bright edge trim
            col = mix(col, C(PAL["wing_dark"]), 0.42 * smoothstep(0.80, 0.935, r) * (1.0 - smoothstep(0.95, 0.992, r)))
            col = mix(col, C(PAL["wing_edge"]), 0.78 * smoothstep(0.935, 0.992, r))
            col = mix(col, C(PAL["wing_tip"]), 0.36 * smoothstep(0.975, 1.0, r))
            # radial rib shadows at finger lines (v near 1/4, 2/4, 3/4)
            for fv in (0.25, 0.5, 0.75):
                d = abs(v - fv)
                col = mix(col, C(PAL["wing_deep"]), 0.34 * math.exp(-(d / 0.020) ** 2) * r)
            return col

        def mem_w(p, ctx):
            r = 0.06 + 0.94 * ctx["u"]
            t = smoothstep(0.10, 0.72, r)
            base = wmix(W("wing_" + suffix), W("wing_" + suffix + "_tip"), t)
            root = clamp01(1.0 - (p - Rp).length / 0.42) * 0.55
            return wmix(base, W("chest"), root)

        add_grid_patch(a, "M_Wing", mem_fn, nu, nb, mem_col, mem_w, flip=(s < 0))

        # ---- bones ----
        def rib_col(p, ctx):
            ang = ctx.get("ang", 1.57)
            up = clamp01(0.5 + 0.5 * math.sin(ang))
            c = mix(C(PAL["wing_bone"]), C("#2E2238"), 0.35 + 0.4 * up)
            return mix(c, C(PAL["wing_bone_hi"]), 0.55 * up ** 2)

        # arm root -> wrist
        arm_pts = catmull_rom([Rp, Rp.lerp(Wp, 0.45) + Vector((0, 0.0, 0.075)), Wp], samples=12)
        arm_r = resample_scalar([0.044, 0.040, 0.035, 0.030, 0.026, 0.022], len(arm_pts))
        add_tube(a, "M_Wing", arm_pts, arm_r, sides=10, color_fn=rib_col,
                 weights_fn=lambda p, ctx, _s=suffix: wmix(W("chest"), W("wing_" + _s), smoothstep(0.0, 0.22, ctx["u"])),
                 cap_start=True, cap_end=True, hint=Vector((0, 1, 0)))
        # knuckle / wrist joint
        add_ellipsoid(a, "M_Wing", Wp, (0.048, 0.044, 0.048), seg=12, rings=8, color_fn=rib_col,
                      weights_fn=lambda p, ctx, _s=suffix: W("wing_" + _s))
        # thumb claw pointing up from the wrist
        claw_pts = catmull_rom([Wp, Wp.lerp(Cp, 0.5) + Vector((s * 0.035, 0, 0.012)), Cp], samples=9)
        add_tube(a, "M_Wing", claw_pts, resample_scalar([0.036, 0.030, 0.022, 0.014, 0.0], len(claw_pts)), sides=9,
                 color_fn=rib_col, weights_fn=lambda p, ctx, _s=suffix: W("wing_" + _s), cap_start=True, tip_end=True,
                 hint=Vector((0, 1, 0)))
        # fingers
        for k, F in enumerate(tips):
            midp = Wp.lerp(F, 0.5) + Vector((0, 0, 0.025 - 0.01 * k)) - Vector((0, 0.012, 0))
            fpts = catmull_rom([Wp, midp, F], samples=11)
            fr = resample_scalar([0.032, 0.026, 0.010, 0.0], len(fpts))
            add_tube(a, "M_Wing", fpts, fr, sides=8, color_fn=rib_col,
                     weights_fn=lambda p, ctx, _s=suffix: wmix(W("wing_" + _s), W("wing_" + _s + "_tip"), 0.85),
                     cap_start=True, tip_end=True, hint=Vector((0, 1, 0)))
            # tiny claw tip
            add_ellipsoid(a, "M_Wing", F, (0.012, 0.012, 0.012), seg=8, rings=6, color_fn=rib_col,
                          weights_fn=lambda p, ctx, _s=suffix: W("wing_" + _s + "_tip"))


# ---------------------------------------------------------------------------
# Staff
# ---------------------------------------------------------------------------


def _staff_at(z: float) -> Vector:
    bx, by, bz = STAFF_BOTTOM
    tx, ty, tz = STAFF_TOP
    t = (z - bz) / (tz - bz)
    return Vector((lerp(bx, tx, t), lerp(by, ty, t), z))


def _staff_col(p: Vector, ctx: dict, hi_boost: float = 0.55):
    ang = ctx.get("ang", 1.57)
    up = clamp01(0.5 + 0.5 * math.sin(ang))
    col = mix(C(PAL["staff_dark"]), C(PAL["staff"]), 0.35 + 0.55 * up)
    # sharp glossy highlight line on the front/upper side
    hl = math.exp(-((ang - 1.15) / 0.42) ** 2)
    col = mix(col, C(PAL["staff_hi"]), hi_boost * hl)
    return col


def build_staff(q: dict):
    a = acc("Staff")
    O = Vector(ORB_CENTER)
    detail = q["detail"]
    sides = 10 if detail else 8

    def pt(z):
        return _staff_at(z)

    # ---- shaft ----
    z0, z1 = 0.075, 2.47
    n = 26 if detail else 16
    pts = [pt(lerp(z0, z1, i / (n - 1))) for i in range(n)]
    radii = resample_scalar([0.033, 0.030, 0.029, 0.027, 0.026, 0.026, 0.030], n)
    add_tube(a, "M_Leather", pts, radii, sides=sides, color_fn=_staff_col,
             weights_fn=lambda p, ctx: W("staff"), cap_start=True, cap_end=True, hint=Vector((0, 1, 0)))

    # ---- spear tip at the bottom ----
    tip_pts = [pt(0.004), pt(0.036), pt(0.098), pt(0.168), pt(0.235)]
    tip_r = [0.0, 0.026, 0.060, 0.052, 0.036]
    add_tube(a, "M_Leather", tip_pts, tip_r, sides=sides, color_fn=lambda p, ctx: _staff_col(p, ctx, 0.75),
             weights_fn=lambda p, ctx: W("staff"), tip_start=True, cap_end=False, hint=Vector((0, 1, 0)))

    # ---- ring bumps / bamboo-like nodes ----
    for zc, rmax in [(0.90, 0.040), (0.965, 0.040), (1.46, 0.042), (1.525, 0.042), (2.225, 0.045), (2.275, 0.045)]:
        add_tube(a, "M_Leather", [pt(zc - 0.034), pt(zc - 0.016), pt(zc), pt(zc + 0.016), pt(zc + 0.034)],
                 [0.027, 0.036, rmax, 0.036, 0.027], sides=sides,
                 color_fn=lambda p, ctx: _staff_col(p, ctx, 0.75), weights_fn=lambda p, ctx: W("staff"),
                 cap_start=False, cap_end=False, hint=Vector((0, 1, 0)))

    # ---- head base / socket ----
    add_tube(a, "M_Leather", [pt(2.40), pt(2.45), pt(2.50), pt(2.54), pt(2.58)],
             [0.028, 0.040, 0.052, 0.043, 0.060], sides=sides,
             color_fn=lambda p, ctx: _staff_col(p, ctx, 0.65), weights_fn=lambda p, ctx: W("staff"),
             cap_start=True, cap_end=True, hint=Vector((0, 1, 0)))

    # ---- claws (in the XZ plane at the orb's Y, thickness in Y) ----
    def claw_col(p: Vector, ctx: dict):
        ang = ctx.get("ang", 1.57)
        front = clamp01(0.5 + 0.5 * math.sin(ang))      # +Y front
        u = ctx.get("u", 0.5)
        ridge = clamp01(0.5 + 0.5 * math.sin(ang - 0.6))
        col = mix(C(PAL["staff_dark"]), C(PAL["staff"]), 0.30 + 0.55 * front)
        col = mix(col, C(PAL["staff_hi"]), 0.70 * front ** 2 * (0.3 + 0.7 * math.exp(-((ang - 1.15) / 0.5) ** 2)))
        # subtle purple bounce from the orb near the inner face (back side toward the orb? outside)
        col = mix(col, C("#2A1A3E"), 0.35 * smoothstep(0.15, 0.85, u) * (1.0 - front))
        return col

    def rel(x, z):
        return Vector((O.x + x, O.y, O.z + z))

    # big outer crescent (wraps the +X side and top)
    big = [(-0.035, -0.300), (0.095, -0.280), (0.225, -0.185), (0.300, -0.020),
           (0.292, 0.130), (0.205, 0.262), (0.085, 0.330), (-0.020, 0.355)]
    big_pts = catmull_rom([rel(x, z) for x, z in big], samples=30)
    big_r = resample_scalar([0.050, 0.058, 0.060, 0.056, 0.050, 0.042, 0.030, 0.0], len(big_pts))
    add_tube(a, "M_Leather", big_pts, big_r, sides=sides + 2, color_fn=claw_col,
             weights_fn=lambda p, ctx: W("staff"), cap_start=True, tip_end=True, hint=Vector((0, 1, 0)))
    # outer secondary barb
    barb = [(0.135, -0.205), (0.245, -0.165), (0.318, -0.085), (0.350, -0.015)]
    barb_pts = catmull_rom([rel(x, z) for x, z in barb], samples=14)
    add_tube(a, "M_Leather", barb_pts, resample_scalar([0.044, 0.038, 0.026, 0.0], len(barb_pts)),
             sides=sides, color_fn=claw_col, weights_fn=lambda p, ctx: W("staff"), cap_start=True, tip_end=True,
             hint=Vector((0, 1, 0)))
    # inner smaller claw
    inner = [(-0.030, -0.300), (-0.140, -0.245), (-0.215, -0.120), (-0.228, 0.030),
             (-0.172, 0.160), (-0.092, 0.258)]
    inner_pts = catmull_rom([rel(x, z) for x, z in inner], samples=24)
    inner_r = resample_scalar([0.048, 0.046, 0.040, 0.032, 0.022, 0.0], len(inner_pts))
    add_tube(a, "M_Leather", inner_pts, inner_r, sides=sides, color_fn=claw_col,
             weights_fn=lambda p, ctx: W("staff"), cap_start=True, tip_end=True, hint=Vector((0, 1, 0)))
    # small cradle prongs under the orb (front and back)
    for sy in (-1, 1):
        for sx in (-1, 1):
            b0 = Vector((O.x + sx * 0.055, O.y + sy * 0.070, O.z - 0.265))
            b1 = Vector((O.x + sx * 0.120, O.y + sy * 0.105, O.z - 0.205))
            b2 = Vector((O.x + sx * 0.150, O.y + sy * 0.070, O.z - 0.125))
            cpts = catmull_rom([b0, b1, b2], samples=8)
            add_tube(a, "M_Leather", cpts, resample_scalar([0.030, 0.026, 0.018, 0.0], len(cpts)),
                     sides=8, color_fn=claw_col, weights_fn=lambda p, ctx: W("staff"), cap_start=True, tip_end=True,
                     hint=Vector((0, 1, 0)))

    # ---- orb ----
    orb_dir = Vector((0.28, 0.62, 0.58)).normalized()

    def orb_col(p: Vector, ctx: dict):
        loc = (p - O) / ORB_RADIUS
        nloc = loc.normalized() if loc.length > 1e-6 else Vector((0, 0, 1))
        top = clamp01(0.5 + 0.5 * nloc.z)
        # radial: rim deep, centre brighter
        col = ramp([
            (0.00, C(PAL["orb_deep"])),
            (0.40, C(PAL["orb_mid"])),
            (0.74, C(PAL["orb"])),
            (1.00, C("#FF9EF2")),
        ], 0.25 + 0.75 * top)
        # darker rim all around for a glassy sphere
        col = mix(col, C(PAL["orb_deep"]), 0.38 * smoothstep(0.55, 0.0, nloc.z))
        col = mix(col, C("#7E1CA8"), 0.22 * smoothstep(0.2, -0.8, nloc.z))
        # main specular blob (upper-left-front, matching the sheet's highlight)
        hl = nloc.dot(orb_dir)
        col = mix(col, C("#FF9EF2"), 0.55 * smoothstep(0.18, 0.72, hl))
        col = mix(col, C("#FFE2FF"), 0.62 * smoothstep(0.62, 0.95, hl))
        col = mix(col, C("#FFFFFF"), 0.55 * smoothstep(0.88, 0.992, hl))
        # secondary small highlight lower right
        hl2 = nloc.dot(Vector((-0.45, 0.55, -0.45)).normalized())
        col = mix(col, C("#FFD0FA"), 0.40 * smoothstep(0.90, 0.99, hl2))
        # magenta inner glow ring
        col = mix(col, C("#FF7BEF"), 0.30 * math.exp(-((nloc.z + 0.25) / 0.32) ** 2) * (1.0 - smoothstep(0.7, 1.0, abs(nloc.x))))
        return col

    add_ellipsoid(a, "M_Orb", O, (ORB_RADIUS, ORB_RADIUS, ORB_RADIUS), seg=36 if detail else 24,
                  rings=24 if detail else 16, color_fn=orb_col, weights_fn=lambda p, ctx: W("orb"))

    # ---- pink gem under the orb ----
    gC = Vector((O.x - 0.004, O.y, O.z - 0.292))

    def gem_col(p: Vector, ctx: dict):
        nz = clamp01((p.z - (gC.z - 0.088)) / 0.176)     # 0 bottom .. 1 top
        col = ramp([(0.0, C(PAL["gem_deep"])), (0.45, C(PAL["gem"])), (0.85, C("#FF7FCC")), (1.0, C(PAL["gem_hi"]))], nz)
        front = clamp01(0.5 + 0.5 * smoothstep(-0.02, 0.03, p.y - gC.y))
        col = mix(col, C("#FFD9F2"), 0.45 * front * smoothstep(0.55, 0.95, nz))
        # faceted-like shading by angle
        ang = math.atan2(p.x - gC.x, p.y - gC.y)
        col = mix(col, C(PAL["gem_deep"]), 0.25 * (0.5 + 0.5 * math.cos(ang * 2.0)))
        return col

    add_ellipsoid(a, "M_Gem", gC, (0.060, 0.046, 0.088), seg=20, rings=14, color_fn=gem_col,
                  weights_fn=lambda p, ctx: W("staff"))
    # gem setting prongs
    for sx in (-1, 1):
        gp = catmull_rom([Vector((gC.x + sx * 0.052, gC.y, gC.z - 0.070)),
                          Vector((gC.x + sx * 0.070, gC.y + 0.012, gC.z - 0.015)),
                          Vector((gC.x + sx * 0.050, gC.y + 0.018, gC.z + 0.050))], samples=8)
        add_tube(a, "M_Leather", gp, resample_scalar([0.020, 0.017, 0.010, 0.0], len(gp)), sides=7,
                 color_fn=claw_col, weights_fn=lambda p, ctx: W("staff"), cap_start=True, tip_end=True,
                 hint=Vector((0, 1, 0)))
