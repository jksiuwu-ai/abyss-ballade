"""Dress: bodice, corset panels + lacing, waist band, bows, layered ruffled skirt,
asymmetric drape panels, bell sleeves and neck ribbons."""
from __future__ import annotations

import math

from mathutils import Euler, Vector

from config import *
from core import (C, W, acc, add_ellipsoid, add_grid_patch, add_loft, add_tube, catmull_rom, clamp01, lerp, mix, mul,
                  ramp, resample_scalar, smoothstep, wmix, _ev)

TWO_PI = 2.0 * math.pi


def _sstep(e0, e1, x):
    return smoothstep(e0, e1, x)


# ===========================================================================
# Bodice
# ===========================================================================

BODICE_PROFILE = [
    (1.300, 0.268, 0.198),
    (1.315, 0.272, 0.200),
    (1.360, 0.278, 0.206),
    (1.440, 0.292, 0.216),
    (1.520, 0.318, 0.232),
    (1.600, 0.342, 0.246),
    (1.660, 0.342, 0.242),
    (1.720, 0.318, 0.226),
]
BODICE_TOP = 1.715
BODICE_WAIST = 1.315
BODICE_CY = 0.02


def bodice_r(z: float):
    prof = BODICE_PROFILE
    if z <= prof[0][0]:
        return prof[0][1], prof[0][2]
    for k in range(len(prof) - 1):
        z0, x0, y0 = prof[k]
        z1, x1, y1 = prof[k + 1]
        if z <= z1:
            t = (z - z0) / max(1e-9, z1 - z0)
            t = t * t * (3 - 2 * t)
            return lerp(x0, x1, t), lerp(y0, y1, t)
    return prof[-1][1], prof[-1][2]


def _bust_bulge(theta: float, z: float) -> float:
    s = math.sin(theta)
    front = max(0.0, s)
    if front <= 0.0:
        return 0.0
    c = math.cos(theta)
    band = smoothstep(1.41, 1.55, z) * (1.0 - smoothstep(1.665, 1.715, z))
    lobe = math.exp(-((abs(c) - 0.42) / 0.24) ** 2)
    center = math.exp(-(c / 0.13) ** 2)
    return (0.042 * lobe - 0.014 * center) * band * front


def bodice_top_z(theta: float) -> float:
    s = math.sin(theta)
    f = max(0.0, s)
    b = max(0.0, -s)
    side = 1.0 - f - b
    c = math.cos(theta)
    z = 1.615 + 0.070 * (f ** 1.25) - 0.040 * (b ** 1.2) - 0.028 * side
    # sweetheart dip at the front centre
    z -= 0.030 * math.exp(-(c / 0.125) ** 2) * f
    # gentle peaks over each bust lobe
    z += 0.010 * math.exp(-((abs(c) - 0.40) / 0.18) ** 2) * f
    return z


def bodice_point(theta: float, t: float) -> Vector:
    z_top = bodice_top_z(theta)
    z = lerp(BODICE_WAIST, z_top, t)
    rx, ry = bodice_r(z)
    c, s = math.cos(theta), math.sin(theta)
    y = BODICE_CY + ry * s + _bust_bulge(theta, z)
    return Vector((rx * c, y, z))


def bodice_front_y(x: float, z: float, off: float = 0.0) -> float:
    rx, ry = bodice_r(z)
    c = max(-1.0, min(1.0, x / max(1e-6, rx)))
    theta = math.pi * 0.5 - math.asin(c)
    return BODICE_CY + ry * math.sin(theta) + _bust_bulge(theta, z) + off


def bodice_back_y(x: float, z: float, off: float = 0.0) -> float:
    rx, ry = bodice_r(z)
    c = max(-1.0, min(1.0, x / max(1e-6, rx)))
    theta = 1.5 * math.pi + math.asin(c)
    return BODICE_CY + ry * math.sin(theta) - off


def _torso_cloth_w(p: Vector, ctx: dict):
    z = p.z
    if z >= 1.58:
        return W("chest")
    if z >= 1.42:
        return wmix(W("spine"), W("chest"), smoothstep(1.42, 1.58, z))
    return wmix(W("hips"), W("spine"), smoothstep(1.28, 1.42, z))


def _bodice_col(p: Vector, ctx: dict):
    th = TWO_PI * ctx.get("v", 0.0)
    t = ctx.get("u", 0.0)
    s = math.sin(th)
    f = max(0.0, s)
    b = max(0.0, -s)
    side = 1.0 - f - b
    z = p.z
    # vertical gathering folds (stronger near the waist and sides)
    folds = math.sin(th * 26.0 + 1.3 * math.sin(th * 3.0 + 0.5)) * 0.5 + 0.5
    gather = (1.0 - smoothstep(0.15, 0.55, t)) * 0.7 + 0.3
    col = mix(C(PAL["dress_dark"]), C(PAL["dress"]), 0.30 + 0.50 * f + 0.20 * (1.0 - side))
    # shaded sides and back
    col = mix(col, C(PAL["dress_deep"]), 0.42 * side + 0.30 * b)
    # gathered pleats
    col = mix(col, C(PAL["dress_dark"]), 0.30 * (1.0 - folds) * gather)
    col = mix(col, C(PAL["dress_light"]), 0.28 * folds * gather * (0.4 + 0.6 * f))
    # bust highlight
    col = mix(col, C(PAL["dress_light"]), 0.42 * f * smoothstep(0.45, 0.95, t) * (0.5 + 0.5 * (1.0 - math.exp(-(math.cos(th) / 0.5) ** 2))))
    col = mix(col, C(PAL["dress_hi"]), 0.25 * f * math.exp(-((abs(math.cos(th)) - 0.42) / 0.20) ** 2) * smoothstep(0.55, 0.85, t))
    # under-bust shadow
    col = mix(col, C(PAL["dress_deep"]), 0.28 * math.exp(-((z - 1.445) / 0.022) ** 2) * f)
    # top edge piping highlight
    ztop = bodice_top_z(th)
    edge = 1.0 - smoothstep(0.0, 0.028, ztop - z)
    col = mix(col, C(PAL["dress_hi"]), 0.62 * edge * (0.5 + 0.5 * t))
    # waist seam shadow
    col = mix(col, C(PAL["dress_deep"]), 0.55 * (1.0 - smoothstep(0.0, 0.07, t)))
    return col


def build_bodice(q: dict):
    a = acc("Dress")
    n = max(28, int(round(52 * q["seg"])))
    rings_n = 14 if q["detail"] else 10
    rings = []
    for i in range(rings_n + 1):
        t = i / rings_n
        rings.append([bodice_point(TWO_PI * j / n, t) for j in range(n)])
    add_loft(a, "M_Dress", rings, color_fn=_bodice_col, weights_fn=_torso_cloth_w, close=True)

    # top rolled piping (follows the neckline, sweetheart dips included)
    edge_pts = [bodice_point(TWO_PI * j / n, 1.0) for j in range(n)]
    edge_pts.append(edge_pts[0].copy())
    add_tube(a, "M_Dress", edge_pts, 0.012, sides=8,
             color_fn=lambda p, ctx: mix(C(PAL["dress"]), C(PAL["dress_hi"]), 0.45 + 0.35 * clamp01(0.5 + 0.5 * math.sin(ctx.get("ang", 1.57)))),
             weights_fn=lambda p, ctx: _torso_cloth_w(p, {"u": 1.0}), cap_start=False, cap_end=False, hint=Vector((0, 0, 1)))

    # ---- chest corset panel + laces ----
    z0, z1 = 1.335, 1.640
    rows = 9 if q["detail"] else 5

    def panel_fn(u, v):
        z = lerp(z0, z1, u)
        hw = 0.080 + 0.024 * smoothstep(1.38, 1.62, z)
        x = lerp(-hw, hw, v)
        # follow the bodice front with a small offset
        return Vector((x, bodice_front_y(x, z, 0.009), z))

    def panel_col(p, ctx):
        u, v = ctx["u"], ctx["v"]
        c = mix(C(PAL["dress"]), C(PAL["dress_light"]), 0.40 + 0.25 * math.sin(math.pi * v))
        c = mix(c, C(PAL["dress_hi"]), 0.30 * (1.0 - smoothstep(0.0, 0.16, min(v, 1.0 - v))))
        c = mix(c, C(PAL["dress_deep"]), 0.30 * math.exp(-((u - 0.50) / 0.08) ** 2))
        return c

    add_grid_patch(a, "M_Dress", panel_fn, 10, 6, panel_col, lambda p, ctx: _torso_cloth_w(p, {}), flip=True)

    # vertical ribbon borders
    for sgn in (-1, 1):
        pts = []
        for i in range(11):
            z = lerp(z0, z1, i / 10)
            hw = (0.080 + 0.024 * smoothstep(1.38, 1.62, z)) * sgn
            pts.append(Vector((hw, bodice_front_y(hw, z, 0.014), z)))
        add_tube(a, "M_Ribbon", pts, 0.0125, sides=8,
                 color_fn=lambda p, ctx: mix(C(PAL["ribbon"]), C(PAL["ribbon_hi"]), 0.35 + 0.4 * clamp01(math.sin(ctx.get("ang", 1.57)))),
                 weights_fn=lambda p, ctx: _torso_cloth_w(p, {}), cap_start=True, cap_end=True, hint=Vector((0, 0, 1)))

    # criss-cross lacing
    lace_rows = 6 if q["detail"] else 4
    for i in range(lace_rows):
        z_a = lerp(1.365, 1.600, i / lace_rows)
        z_b = z_a + (z1 - z0) * 0.72 / lace_rows
        for direction in (-1, 1):
            pts = []
            for k in range(6):
                tt = k / 5
                z = lerp(z_a, z_b, tt)
                hw = 0.076 + 0.024 * smoothstep(1.38, 1.62, z)
                x = lerp(-hw, hw, tt) * direction
                bulge = 0.022 + 0.007 * math.sin(math.pi * tt)
                pts.append(Vector((x, bodice_front_y(x, z, bulge), z)))
            add_tube(a, "M_Ribbon", pts, 0.0082, sides=6,
                     color_fn=lambda p, ctx: mix(C(PAL["ribbon_dark"]), C(PAL["ribbon_hi"]), 0.30 + 0.55 * clamp01(0.5 + 0.5 * math.sin(ctx.get("ang", 1.57)))),
                     weights_fn=lambda p, ctx: _torso_cloth_w(p, {}), cap_start=True, cap_end=True, hint=Vector((0, 0, 1)))

    # ---- back corset panel + laces ----
    bz0, bz1 = 1.345, 1.598

    def back_fn(u, v):
        z = lerp(bz0, bz1, u)
        hw = 0.070 + 0.024 * smoothstep(1.38, 1.58, z)
        x = lerp(-hw, hw, v)
        return Vector((x, bodice_back_y(x, z, 0.009), z))

    def back_col(p, ctx):
        u, v = ctx["u"], ctx["v"]
        c = mix(C(PAL["dress_dark"]), C(PAL["dress"]), 0.45 + 0.25 * math.sin(math.pi * v))
        c = mix(c, C(PAL["dress_light"]), 0.30 * (1.0 - smoothstep(0.0, 0.16, min(v, 1.0 - v))))
        return c

    add_grid_patch(a, "M_Dress", back_fn, 10, 6, back_col, lambda p, ctx: _torso_cloth_w(p, {}))

    for sgn in (-1, 1):
        pts = []
        for i in range(11):
            z = lerp(bz0, bz1, i / 10)
            hw = (0.070 + 0.024 * smoothstep(1.38, 1.58, z)) * sgn
            pts.append(Vector((hw, bodice_back_y(hw, z, 0.014), z)))
        add_tube(a, "M_Ribbon", pts, 0.012, sides=8,
                 color_fn=lambda p, ctx: mix(C(PAL["ribbon"]), C(PAL["ribbon_hi"]), 0.25 + 0.35 * clamp01(0.5 + 0.5 * math.sin(ctx.get("ang", 1.57)))),
                 weights_fn=lambda p, ctx: _torso_cloth_w(p, {}), cap_start=True, cap_end=True, hint=Vector((0, 0, 1)))

    lace_rows_b = 5 if q["detail"] else 3
    for i in range(lace_rows_b):
        z_a = lerp(1.368, 1.575, i / lace_rows_b)
        z_b = z_a + (bz1 - bz0) * 0.72 / lace_rows_b
        for direction in (-1, 1):
            pts = []
            for k in range(6):
                tt = k / 5
                z = lerp(z_a, z_b, tt)
                hw = 0.066 + 0.024 * smoothstep(1.38, 1.58, z)
                x = lerp(-hw, hw, tt) * direction
                bulge = 0.022 + 0.007 * math.sin(math.pi * tt)
                pts.append(Vector((x, bodice_back_y(x, z, bulge), z)))
            add_tube(a, "M_Ribbon", pts, 0.0085, sides=6,
                     color_fn=lambda p, ctx: mix(C(PAL["lace"]), C("#C9BCDD"), clamp01(0.5 + 0.5 * math.sin(ctx.get("ang", 1.57)))),
                     weights_fn=lambda p, ctx: _torso_cloth_w(p, {}), cap_start=True, cap_end=True, hint=Vector((0, 0, 1)))

    # ---- waist band ----
    wn = max(28, int(round(48 * q["seg"])))
    wrings = []
    for z, dr in [(1.282, -0.004), (1.290, 0.006), (1.305, 0.012), (1.326, 0.012), (1.340, 0.006), (1.346, -0.004)]:
        rx, ry = bodice_r(max(1.30, z))
        wrings.append([Vector(((rx + dr) * math.cos(TWO_PI * j / wn), BODICE_CY + (ry + dr) * math.sin(TWO_PI * j / wn), z)) for j in range(wn)])

    def band_col(p, ctx):
        th = TWO_PI * ctx.get("v", 0.0)
        f = max(0.0, math.sin(th))
        c = mix(C(PAL["ribbon_dark"]), C(PAL["ribbon"]), 0.4 + 0.5 * f)
        ridge = math.exp(-((p.z - 1.312) / 0.010) ** 2)
        c = mix(c, C(PAL["ribbon_hi"]), 0.55 * ridge * (0.35 + 0.65 * f))
        # top/bottom edge dark
        c = mix(c, C(PAL["ribbon_dark"]), 0.5 * smoothstep(1.33, 1.346, p.z) + 0.35 * smoothstep(1.298, 1.282, p.z))
        return c

    add_loft(a, "M_Ribbon", wrings, color_fn=band_col,
             weights_fn=lambda p, ctx: wmix(W("hips"), W("spine"), 0.6), close=True, cap_start=False, cap_end=False)


# ===========================================================================
# Skirt + ruffles + drapes
# ===========================================================================

SKIRT_SECTORS = [
    ("skirt_s_R", 0.0), ("skirt_f_R", 60.0), ("skirt_f_L", 120.0),
    ("skirt_s_L", 180.0), ("skirt_b_L", 240.0), ("skirt_b_R", 300.0),
]


def skirt_weights(theta_deg: float, z: float, bottom_z: float = 0.90, top_z: float = 1.31):
    t = clamp01((top_z - z) / max(0.05, top_z - bottom_z))
    t = t ** 1.25 * 0.90
    # find the two closest sector bones
    dists = []
    for name, ang in SKIRT_SECTORS:
        d = abs(((theta_deg - ang + 180.0) % 360.0) - 180.0)
        dists.append((d, name))
    dists.sort()
    d0, n0 = dists[0]
    d1, n1 = dists[1]
    w0 = 1.0 / (d0 + 12.0)
    w1 = 1.0 / (d1 + 12.0)
    s = w0 + w1
    return {n0: t * w0 / s, n1: t * w1 / s, "hips": 1.0 - t}


def _skirt_col_factory(folds: float, phase: float, base_key: str, light_key: str, hi_key: str, dark_key: str,
                       deep_key: str, edge_key: str, front_boost: float = 0.22, edge_band: float = 0.08,
                       top_shadow: float = 0.35):
    c_base, c_light, c_hi = C(PAL[base_key]), C(PAL[light_key]), C(PAL[hi_key])
    c_dark, c_deep, c_edge = C(PAL[dark_key]), C(PAL[deep_key]), C(PAL[edge_key])

    def fn(p: Vector, ctx: dict):
        v = ctx.get("v", 0.0)
        u = ctx.get("u", 0.0)
        th = TWO_PI * v
        fold = math.sin(folds * th + phase + 0.32 * math.sin(3.0 * th + phase * 1.7))
        ridge = clamp01(0.5 + 0.5 * fold)
        front = clamp01(0.5 + 0.5 * math.sin(th))
        shake = 0.5 + 0.5 * math.sin(th * 9.0 + 0.7 + 1.5 * u)
        col = mix(c_dark, c_base, 0.30 + 0.70 * ridge)
        col = mix(col, c_light, 0.45 * smoothstep(0.55, 1.0, ridge) * (0.35 + 0.65 * u))
        col = mix(col, c_hi, 0.28 * clamp01(smoothstep(0.82, 1.0, ridge) * u) * (0.5 + 0.5 * front))
        col = mix(col, c_deep, 0.50 * (1.0 - ridge) ** 1.4 * smoothstep(0.25, 1.0, u))
        # gentle front light / back shade
        col = mix(col, c_hi, front_boost * front * u * 0.55)
        col = mix(col, c_deep, 0.20 * (1.0 - front) * smoothstep(0.3, 1.0, u))
        # under-waist occlusion
        col = mix(col, c_deep, top_shadow * (1.0 - smoothstep(0.0, 0.14, u)))
        # bright ruffled hem
        col = mix(col, c_edge, 0.62 * smoothstep(1.0 - edge_band, 0.985, u) * (0.65 + 0.35 * ridge))
        # subtle fabric grain
        col = mix(col, c_light, 0.05 * shake)
        return col

    return fn


def _add_skirt_layer(a, q, *, z0, r0, z1, r1, ry_ratio, folds, fold_amp, hem_wave, phase, color_fn,
                     n_rings=9, n=None, weight_bottom_z=0.90, t_pow=0.9, ring_mod=0.0, hem_roll: float = 0.012,
                     hem_color=None, y_center=0.02, cap_start=False, shift_z_mid=0.0):
    n = n or max(36, int(round(72 * q["seg"])))
    rings = []
    # radial profile with optional S-curve (ring_mod > 0 makes the lower part flare more like a ruffle)
    for i in range(n_rings + 1):
        u = i / n_rings
        ring = []
        for j in range(n):
            th = TWO_PI * j / n
            fold = math.sin(folds * th + phase + 0.32 * math.sin(3.0 * th + phase * 1.7 + 0.8))
            flare = u ** t_pow
            if ring_mod > 0.0:
                flare = lerp(flare, smoothstep(0.0, 1.0, u) ** 0.65, ring_mod)
            r = lerp(r0, r1, flare) * (1.0 + fold_amp * fold * (u ** 1.15))
            ry = r * ry_ratio
            z_w = lerp(z0, z1, u)
            z_w += hem_wave * (u ** 2.6) * (0.72 * math.sin(folds * th + phase + 1.15) + 0.28 * math.sin(2.0 * folds * th + phase * 0.6))
            z_w += shift_z_mid * math.sin(math.pi * u) * (0.5 + 0.5 * math.sin(th * 2 + 0.5))
            ring.append(Vector((r * math.cos(th), y_center + ry * math.sin(th), z_w)))
        rings.append(ring)

    def wfn(p: Vector, ctx: dict):
        th = math.degrees(math.atan2(p.y - y_center, p.x)) % 360.0
        return skirt_weights(th, p.z, bottom_z=weight_bottom_z)

    add_loft(a, "M_Dress", rings, color_fn=color_fn, weights_fn=wfn, close=True, cap_start=cap_start, cap_end=False)

    if hem_roll and hem_roll > 0.0:
        hp = rings[-1] + [rings[-1][0].copy()]
        hc = hem_color or C(PAL["ruffle_hi"])
        add_tube(a, "M_Dress", hp, hem_roll, sides=8,
                 color_fn=lambda p, ctx, _c=hc: mix(_c, C(PAL["dress_hi"]), 0.35 * clamp01(math.sin(ctx.get("ang", 1.57)))),
                 weights_fn=wfn, cap_start=False, cap_end=False, hint=Vector((0, 0, 1)))
    return rings


def build_skirt(q: dict):
    a = acc("Dress")

    # Layer 1: main outer skirt, waist -> upper hem (ends around mid-thigh)
    _add_skirt_layer(
        a, q, z0=1.300, r0=0.270, z1=1.058, r1=0.548, ry_ratio=0.84, folds=10, fold_amp=0.050, hem_wave=0.012,
        phase=0.35, n_rings=9, weight_bottom_z=1.02, t_pow=0.92,
        color_fn=_skirt_col_factory(10, 0.35, "dress", "dress_light", "dress_hi", "dress_dark", "dress_deep",
                                    "ruffle", front_boost=0.24, edge_band=0.045, top_shadow=0.35),
        hem_roll=0.012, hem_color=C(PAL["ruffle_hi"]))

    # Ruffle 1: bright gathered frill overlapping the upper hem
    _add_skirt_layer(
        a, q, z0=1.140, r0=0.452, z1=1.018, r1=0.652, ry_ratio=0.84, folds=15, fold_amp=0.080, hem_wave=0.028,
        phase=1.25, n_rings=8, weight_bottom_z=1.02, t_pow=0.72, ring_mod=0.55,
        color_fn=_skirt_col_factory(15, 1.25, "ruffle", "dress_light", "dress_hi", "dress", "dress_deep",
                                    "ruffle_hi", front_boost=0.20, edge_band=0.12, top_shadow=0.32),
        hem_roll=0.013, hem_color=C(PAL["ruffle_hi"]))

    # Layer 2: lower under-skirt (slightly darker, peeks below ruffle 1)
    _add_skirt_layer(
        a, q, z0=1.085, r0=0.448, z1=0.940, r1=0.712, ry_ratio=0.84, folds=13, fold_amp=0.048, hem_wave=0.014,
        phase=2.30, n_rings=8, weight_bottom_z=0.92, t_pow=0.90,
        color_fn=_skirt_col_factory(13, 2.30, "dress", "dress_light", "dress_hi", "dress_dark", "dress_deep",
                                    "ruffle", front_boost=0.18, top_shadow=0.40, edge_band=0.06),
        hem_roll=0.012, hem_color=C(PAL["dress_hi"]))

    # Ruffle 2: bottom frill
    _add_skirt_layer(
        a, q, z0=0.998, r0=0.615, z1=0.904, r1=0.800, ry_ratio=0.84, folds=19, fold_amp=0.075, hem_wave=0.030,
        phase=0.10, n_rings=8, weight_bottom_z=0.92, t_pow=0.70, ring_mod=0.55,
        color_fn=_skirt_col_factory(19, 0.10, "ruffle", "dress_light", "dress_hi", "dress", "dress_deep",
                                    "ruffle_hi", front_boost=0.16, edge_band=0.12, top_shadow=0.35),
        hem_roll=0.013, hem_color=C(PAL["ruffle_hi"]))

    _build_drapes(a, q)
    _build_cross_charms(a, q)


def _build_drapes(a, q: dict):
    nu = 12 if q["detail"] else 8
    nv = 10 if q["detail"] else 7
    for s, center_deg, bone in ((1, 322.0, "drape_R"), (-1, 218.0, "drape_L")):
        half_deg = 25.0
        phase = 0.6 if s > 0 else 1.9
        center = math.radians(center_deg)

        def d_fn(u, v, _s=s, _center=center, _phase=phase):
            vv = v * 2.0 - 1.0
            th = _center + math.radians(half_deg) * vv
            r = 0.47 + 0.36 * (u ** 0.82)
            fold = math.sin(vv * 5.6 + _phase + u * 1.2)
            r *= 1.0 + 0.038 * fold * (0.3 + 0.7 * u)
            z_bot = 0.615 + 0.105 * (vv * vv) + 0.016 * math.sin(vv * 7.0 + _phase)
            z = lerp(1.16, z_bot, u ** 1.06)
            return Vector((r * math.cos(th), 0.02 + r * math.sin(th) * 0.93, z))

        def d_col(p, ctx, _seed=phase):
            u, v = ctx["u"], ctx["v"]
            vv = v * 2.0 - 1.0
            fold = math.sin(vv * 5.6 + _seed + u * 1.2)
            ridge = clamp01(0.5 + 0.5 * fold)
            col = mix(C(PAL["dress_dark"]), C(PAL["dress"]), 0.35 + 0.65 * ridge)
            col = mix(col, C(PAL["dress_light"]), 0.45 * ridge * u)
            col = mix(col, C(PAL["dress_deep"]), 0.45 * (1.0 - ridge) * u)
            # border trim
            border = max(smoothstep(0.86, 0.97, u), smoothstep(0.80, 0.96, abs(vv)))
            col = mix(col, C(PAL["ruffle_hi"]), 0.55 * border)
            col = mix(col, C(PAL["dress_deep"]), 0.35 * (1.0 - smoothstep(0.0, 0.2, u)))
            return col

        def d_w(p, ctx, _bone=bone):
            u = ctx.get("u", 0.0)
            t = smoothstep(0.05, 0.45, u) * 0.92
            return wmix(W("hips"), W(_bone), t)

        add_grid_patch(a, "M_Dress", d_fn, nu, nv, d_col, d_w, flip=(s < 0))

        # hem piping along the bottom edge
        hem_pts = [d_fn(1.0, j / nv) for j in range(nv + 1)]
        add_tube(a, "M_Dress", hem_pts, 0.013, sides=8,
                 color_fn=lambda p, ctx: mix(C(PAL["dress_light"]), C(PAL["ruffle_hi"]), 0.5 + 0.4 * clamp01(math.sin(ctx.get("ang", 1.57)))),
                 weights_fn=lambda p, ctx, _b=bone: W(_b), cap_start=True, cap_end=True, hint=Vector((0, 0, 1)))


def _add_cross(a, top: Vector, scale: float, bone: str, q: dict):
    """Cross charm hanging from `top` (world)."""
    k = scale / 0.14
    n_links = int(q["chain_links"])

    def mcol(hi: float = 0.75):
        def fn(p: Vector, ctx: dict):
            ang = ctx.get("ang", 1.57)
            up = clamp01(0.5 + 0.5 * math.sin(ang))
            return mix(mix(C(PAL["metal_dark"]), C(PAL["metal"]), 0.60), C(PAL["metal_hi"]), hi * up * up)
        return fn

    wfn = lambda p, ctx, _b=bone: W(_b)
    link_h = 0.032 * k
    rx, rz = 0.014 * k, 0.021 * k
    z = top.z
    for i in range(n_links):
        cz = z - (i + 0.5) * link_h
        pts = []
        for kk in range(13):
            ang = TWO_PI * kk / 12.0
            if i % 2 == 0:
                pts.append(Vector((top.x + math.cos(ang) * rx, top.y, cz + math.sin(ang) * rz)))
            else:
                pts.append(Vector((top.x, top.y + math.cos(ang) * rx, cz + math.sin(ang) * rz)))
        add_tube(a, "M_Metal", pts, 0.0046 * k, sides=6, color_fn=mcol(0.7), weights_fn=wfn,
                 cap_start=False, cap_end=False, hint=Vector((0, 1, 0)) if i % 2 == 0 else Vector((1, 0, 0)))
    z -= n_links * link_h
    rc = Vector((top.x, top.y, z - 0.014 * k))
    pts = [Vector((rc.x + math.cos(TWO_PI * kk / 12) * 0.016 * k, rc.y, rc.z + math.sin(TWO_PI * kk / 12) * 0.016 * k)) for kk in range(13)]
    add_tube(a, "M_Metal", pts, 0.005 * k, sides=6, color_fn=mcol(), weights_fn=wfn, cap_start=False, cap_end=False,
             hint=Vector((0, 1, 0)))
    c_top = rc.z - 0.013 * k
    bar_r = 0.0125 * k
    half_v = 0.068 * k
    add_tube(a, "M_Metal", [Vector((top.x, top.y, c_top)), Vector((top.x, top.y, c_top - half_v)),
                            Vector((top.x, top.y, c_top - 2 * half_v))],
             [bar_r * 0.85, bar_r, bar_r * 0.85], sides=8, color_fn=mcol(0.8), weights_fn=wfn,
             cap_start=True, cap_end=True, hint=Vector((1, 0, 0)))
    hz = c_top - 0.072 * k
    add_tube(a, "M_Metal", [Vector((top.x - 0.042 * k, top.y, hz)), Vector((top.x, top.y, hz)),
                            Vector((top.x + 0.042 * k, top.y, hz))],
             [bar_r * 0.85, bar_r, bar_r * 0.85], sides=8, color_fn=mcol(0.8), weights_fn=wfn,
             cap_start=True, cap_end=True, hint=Vector((0, 0, 1)))
    for pos in [(top.x, top.y, c_top), (top.x - 0.042 * k, top.y, hz), (top.x + 0.042 * k, top.y, hz),
                (top.x, top.y, c_top - 2 * half_v)]:
        add_ellipsoid(a, "M_Metal", pos, (bar_r * 1.25, bar_r * 1.25, bar_r * 1.25), seg=8, rings=6,
                      color_fn=mcol(0.9), weights_fn=wfn)


def _build_cross_charms(a, q: dict):
    for s, center_deg, bone in ((1, 322.0, "drape_R"), (-1, 218.0, "drape_L")):
        th = math.radians(center_deg + (5.0 if s > 0 else -5.0) * 0.2)
        # anchor on the lower drape, offset slightly outward
        r = 0.47 + 0.36 * (0.72 ** 0.82)
        top = Vector((r * math.cos(th) * 1.04, 0.02 + r * math.sin(th) * 0.96, 0.80))
        _add_cross(a, top, 0.14, bone, q)


# ===========================================================================
# Ribbons and bows
# ===========================================================================


def _ribbon_col_factory(base_key="ribbon", hi_key="ribbon_hi", dark_key="ribbon_dark", hi_boost=0.55,
                        edge_dark=0.35):
    c_base, c_hi, c_dark = C(PAL[base_key]), C(PAL[hi_key]), C(PAL[base_key]) if dark_key is None else C(PAL[dark_key])

    def fn(p: Vector, ctx: dict):
        ang = ctx.get("ang", 1.57)
        out = clamp01(0.5 + 0.5 * math.sin(ang))
        v = ctx.get("v", 0.5)
        edge = clamp01(abs(v - 0.5) * 2.0) if "v" in ctx else 0.0
        col = mix(c_dark, c_base, 0.35 + 0.55 * out)
        col = mix(col, c_hi, hi_boost * (out ** 2.2))
        col = mix(col, c_dark, edge_dark * edge)
        return col

    return fn


def _ribbon_loop(a, knot: Vector, side: float, width: float, height: float, out: float, bone: str, thick: float = 0.028,
                 droop: float = 0.10, lift: float = 0.04, y_bulge: float = 0.035, colfn=None, mat="M_Ribbon",
                 samples: int = 22):
    """Closed satin loop across X (side=+-1) from the knot point. out = +1 front / -1 back."""
    colfn = colfn or _ribbon_col_factory()
    ctrl = []
    for i in range(samples):
        t = i / (samples - 1) * TWO_PI
        # pinched teardrop: cos -> sideways, sin -> up/down; pinch near the knot (cos ~ 1)
        ux = math.cos(t)
        # loop shape: x from knot to outer and back; outer end rounder
        frac = clamp01(0.5 * (1.0 - math.cos(t)))
        px = side * width * frac
        pinch = 1.0 - 0.55 * math.exp(-((px) / (0.28 * width)) ** 2)
        pz = height * 0.5 * math.sin(t) * pinch + lift * frac - droop * frac * frac
        py = out * (0.018 + y_bulge * max(0.0, math.sin(math.pi * frac)) ** 1.2) + out * 0.012 * math.sin(t)
        ctrl.append(knot + Vector((px, py, pz)))
    # close the loop smoothly (last point == first); build as open tube with pinched ends joining at knot
    ctrl[0] = knot + Vector((side * 0.010, out * 0.008, 0.0))
    ctrl[-1] = ctrl[0].copy()
    radii = []
    n = len(ctrl)
    for i in range(n):
        t = i / (n - 1)
        pinch = max(0.0, math.sin(math.pi * t)) ** 0.35
        radii.append(0.85 * (0.35 + 0.65 * pinch))
    hint = Vector((0, 1, 0))
    add_tube(a, mat, ctrl, [(r * width * 0.30) for r in radii], sides=10, color_fn=colfn,
             weights_fn=lambda p, ctx, _b=bone: W(_b), wscale=1.0, tscale=thick,
             cap_start=True, cap_end=True, hint=hint, smooth=True)


def _ribbon_tail(a, knot: Vector, sgn: float, out: float, length: float, w_top: float, w_bot: float, spread_x: float,
                 y_slope: float, bone: str, root_bone: str, notch: float = 0.05, phase: float = 0.0,
                 colfn=None, mat="M_Ribbon", nu: int = 12, nv: int = 4, curve_wave: float = 0.018):
    colfn = colfn or _ribbon_col_factory()
    # ribbon strip in local coordinates; u=0 at knot -> 1 tip
    def fn(u, v):
        vv = v * 2.0 - 1.0  # -1..1 across
        w = lerp(w_top, w_bot, u ** 0.8)
        cx = knot.x + sgn * (0.012 + spread_x * (u ** 1.15)) + sgn * curve_wave * math.sin(u * 4.2 + phase) * u
        x = cx + vv * w * 0.5
        z = knot.z - length * u + notch * (u ** 2) * (abs(vv) + 0.15 * vv * sgn)
        y = knot.y + out * (0.020 + y_slope * (u ** 0.62) + 0.020 * (1.0 - vv * vv) * math.sin(math.pi * u) * 0.7
                            + 0.012 * math.sin(u * 5.0 + phase + vv * 0.8) * u)
        return Vector((x, y, z))

    def cfn(p, ctx):
        u, v = ctx["u"], ctx["v"]
        vv = v * 2.0 - 1.0
        c = colfn(p, {"ang": 1.2 + 0.5 * vv, "v": v, "u": u})
        # longitudinal sheen line + edge darkening
        c = mix(c, colfn(p, {"ang": 1.57}), 0.35 * (1.0 - abs(vv)))
        c = mix(c, C(PAL["ribbon_dark"]), 0.42 * smoothstep(0.62, 1.0, abs(vv)))
        # tip shading / V-notch bright edge
        c = mix(c, C(PAL["ribbon_dark"]), 0.25 * smoothstep(0.86, 1.0, u))
        return c

    def wfn(p, ctx):
        u = ctx.get("u", 0.0)
        return wmix(W(root_bone), W(bone), smoothstep(0.04, 0.38, u))

    add_grid_patch(a, mat, fn, nu, nv, cfn, wfn, flip=(out > 0))


def _bow(a, knot: Vector, width: float, height: float, out: float, bone: str, root_bone: str,
         tails: bool = True, tail_len: float = 0.26, tail_spread: float = 0.05, tail_w_top: float = 0.036,
         tail_w_bot: float = 0.058, y_slope: float = 0.14, notch: float = 0.05, loop_thick: float = 0.028,
         droop: float = 0.08, lift: float = 0.03, y_bulge: float = 0.035, knot_size: float = 0.040,
         colfn=None, tail_phase: float = 0.0, mat: str = "M_Ribbon"):
    colfn = colfn or _ribbon_col_factory()
    # two loops
    for s in (-1, 1):
        _ribbon_loop(a, knot, s, width * 0.5, height, out, bone, thick=loop_thick, droop=droop, lift=lift, y_bulge=y_bulge,
                     colfn=colfn, mat=mat)
    # knot
    add_ellipsoid(a, mat, knot + Vector((0, out * 0.028, 0)), (knot_size * 1.05, knot_size * 0.72, knot_size * 1.08),
                  seg=14, rings=10, color_fn=lambda p, ctx: colfn(p, {"ang": 1.45, "v": 0.5}),
                  weights_fn=lambda p, ctx, _b=bone: W(_b))
    # tails
    if tails:
        for s in (-1, 1):
            _ribbon_tail(a, knot + Vector((0, out * 0.012, -knot_size * 0.55)), s, out, tail_len, tail_w_top, tail_w_bot,
                         tail_spread, y_slope, bone, root_bone, notch=notch, phase=tail_phase + (0.0 if s > 0 else 1.4),
                         colfn=colfn, mat=mat)


def build_bows(q: dict):
    a = acc("Dress")
    rcol = _ribbon_col_factory("ribbon", "ribbon_hi", "ribbon_dark", hi_boost=0.62)

    # ---- front waist bow (large, tails over the skirt front) ----
    knot_f = Vector((0.0, 0.248, 1.308))
    _bow(a, knot_f, width=0.415, height=0.185, out=+1.0, bone="ribbon_front", root_bone="spine",
         tails=True, tail_len=0.285, tail_spread=0.055, tail_w_top=0.050, tail_w_bot=0.088,
         y_slope=0.320, notch=0.058, droop=0.100, lift=0.040, y_bulge=0.050, knot_size=0.050, colfn=rcol,
         tail_phase=0.2, loop_thick=0.032)

    # ---- back waist bow (large, tails down the back skirt) ----
    knot_b = Vector((0.0, -0.234, 1.305))
    _bow(a, knot_b, width=0.455, height=0.200, out=-1.0, bone="ribbon_back", root_bone="hips",
         tails=True, tail_len=0.400, tail_spread=0.070, tail_w_top=0.055, tail_w_bot=0.092,
         y_slope=0.420, notch=0.062, droop=0.105, lift=0.042, y_bulge=0.050, knot_size=0.054, colfn=rcol,
         tail_phase=0.9, loop_thick=0.032)

    # ---- neck bow (front) ----
    knot_n = Vector((0.0, 0.202, 1.756))
    _bow(a, knot_n, width=0.285, height=0.135, out=+1.0, bone="ribbon_front", root_bone="chest",
         tails=True, tail_len=0.190, tail_spread=0.034, tail_w_top=0.030, tail_w_bot=0.050,
         y_slope=0.115, notch=0.040, droop=0.078, lift=0.030, y_bulge=0.036, knot_size=0.036, colfn=rcol,
         tail_phase=0.4, loop_thick=0.036, mat="M_Ribbon")

    # ---- neck bow (back, sits over the bare back) ----
    knot_nb = Vector((0.0, -0.152, 1.748))
    _bow(a, knot_nb, width=0.320, height=0.142, out=-1.0, bone="ribbon_front", root_bone="chest",
         tails=True, tail_len=0.205, tail_spread=0.034, tail_w_top=0.030, tail_w_bot=0.052,
         y_slope=0.100, notch=0.040, droop=0.080, lift=0.030, y_bulge=0.036, knot_size=0.038, colfn=rcol,
         tail_phase=1.3, loop_thick=0.036, mat="M_Ribbon")

    # ---- choker / neck ribbon band ----
    n = max(22, int(round(36 * q["seg"])))
    neck_rings = []
    for z, rr, dr in [(1.975, 0.118, 0.006), (1.955, 0.121, 0.011), (1.930, 0.122, 0.011), (1.915, 0.123, 0.005)]:
        neck_rings.append([Vector(((0.112 + dr) * math.cos(TWO_PI * j / n), 0.028 + (0.106 + dr) * math.sin(TWO_PI * j / n), 1.945 + (z - 1.945) * 0.9)) for j in range(n)])
    add_loft(a, "M_Ribbon", neck_rings, color_fn=lambda p, ctx: mix(C(PAL["ribbon_dark"]), C(PAL["ribbon_hi"]), 0.35 * clamp01(0.5 + 0.5 * math.sin(TWO_PI * ctx.get("v", 0.0)) + 0.3)),
             weights_fn=lambda p, ctx: W("neck"), close=True)
    # tiny gem charm on the choker front
    add_ellipsoid(a, "M_Gem", (0.0, 0.152, 1.932), (0.018, 0.012, 0.026), seg=10, rings=8,
                  color_fn=lambda p, ctx: mix(C(PAL["gem"]), C(PAL["gem_hi"]), 0.5 * smoothstep(1.95, 1.94, p.z)),
                  weights_fn=lambda p, ctx: W("neck"))


# ===========================================================================
# Sleeves (off-shoulder puff + bell sleeves)
# ===========================================================================


def _arm_path(side: str, n: int = 24):
    from parts_body import _arm_ctrl
    return catmull_rom(_arm_ctrl(side), samples=n)


def _sleeve_weight(side: str):
    ua, fa = "upper_arm_" + side, "forearm_" + side

    def fn(p: Vector, ctx: dict):
        u = ctx.get("arm_u", 0.0)
        if u < 0.10:
            return wmix(W("chest"), W(ua), 0.35 + 0.65 * smoothstep(0.0, 0.10, u))
        if u < 0.38:
            return W(ua)
        if u < 0.54:
            return wmix(W(ua), W(fa), smoothstep(0.38, 0.54, u))
        return W(fa)

    return fn


def _frames_along(pts):
    frames = []
    n = len(pts)
    prev_u = None
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        t = t.normalized()
        if prev_u is None:
            prev_u = Vector((0, 1, 0)).cross(t)
            if prev_u.length < 1e-5:
                prev_u = Vector((1, 0, 0)).cross(t)
        u = prev_u - t * prev_u.dot(t)
        if u.length < 1e-5:
            u = Vector((0, 1, 0)).cross(t)
        u.normalize()
        v = t.cross(u).normalized()
        frames.append((u, v, t))
        prev_u = u
    return frames


def build_sleeves(q: dict):
    a = acc("Sleeves")
    n_around = max(18, int(round(32 * q["seg"])))
    for side, sgn in (("R", 1), ("L", -1)):
        arm = _arm_path(side, 26)
        fr = _frames_along(arm)
        wfn = _sleeve_weight(side)

        # ---------- puff (upper arm, off-shoulder) ----------
        m_puff = 9
        puff_centers, puff_rad = [], []
        puff_idx = [1, 2, 3, 4, 5, 6, 7, 8, 8]
        for i in range(m_puff):
            t = i / (m_puff - 1)
            idx = puff_idx[i]
            p = arm[idx]
            r = resample_scalar([0.082, 0.125, 0.146, 0.146, 0.128, 0.090], m_puff)[i]
            puff_centers.append(p + Vector((0, 0, -0.010 * math.sin(math.pi * t))))
            puff_rad.append(r)
        verts, cols, wts = [], [], []
        for i in range(m_puff):
            c = puff_centers[i]
            idx = puff_idx[i]
            u_dir, v_dir, _t = fr[idx]
            t = i / (m_puff - 1)
            arm_u = lerp(0.05, 0.33, t)
            for j in range(n_around):
                ang = TWO_PI * j / n_around
                gather = 1.0 + 0.055 * math.sin(9.0 * ang + 0.9 + sgn) * (0.35 + 0.65 * (1.0 - abs(t - 0.45) * 1.6))
                r = puff_rad[i] * gather
                pos = c + u_dir * (math.cos(ang) * r) + v_dir * (math.sin(ang) * r * 0.96)
                ctx = {"i": i, "j": j, "u": t, "v": j / n_around, "ang": ang, "arm_u": arm_u}
                verts.append(pos)
                cols.append(_puff_col(pos, ctx, sgn))
                wts.append(wfn(pos, ctx))
        faces = []
        for i in range(m_puff - 1):
            for j in range(n_around):
                j2 = (j + 1) % n_around
                faces.append((i * n_around + j, i * n_around + j2, (i + 1) * n_around + j2, (i + 1) * n_around + j))
        for top in (True, False):
            base_i = 0 if top else (m_puff - 1) * n_around
            cidx = len(verts)
            cen = puff_centers[0] if top else puff_centers[-1]
            verts.append(cen)
            cols.append(mix(C(PAL["dress_dark"]), C(PAL["dress"]), 0.4))
            wts.append(wfn(cen, {"arm_u": 0.05 if top else 0.33}))
            for j in range(n_around):
                j2 = (j + 1) % n_around
                faces.append((cidx, base_i + j2, base_i + j) if top else (cidx, base_i + j, base_i + j2))
        a.add(verts, faces, "M_Dress", cols, wts, True)

        # ---------- bell sleeve ----------
        # right (staff) arm: shorter bell so the gripping hand + forearm stay visible;
        # left arm: bell reaches the wrist and the hand emerges from the opening.
        if side == "L":
            i0, i1, rmax, extn = 8, 25, 0.218, 0
        else:
            i0, i1, rmax, extn = 8, 18, 0.196, 1
        path = list(arm[i0:i1 + 1])
        u_list = [i / 25.0 for i in range(i0, i1 + 1)]
        if extn:
            d = (arm[i1] - arm[i1 - 2]).normalized()
            path.append(arm[i1] + d * 0.035)
            u_list.append(min(1.0, i1 / 25.0 + 0.03))
        fr2 = _frames_along(path)
        nu = len(path)
        radii_b = resample_scalar([0.094, 0.122, 0.150, 0.174, rmax], nu)
        WAVE_AMP = 0.026
        WAVE_N = 7.0

        def cuff_offset(s, ang):
            return WAVE_AMP * math.sin(WAVE_N * ang + 0.4 + sgn) * (s ** 3.0)

        def ring_radius(i, ang, s, extra=1.0, fold_amp=0.055):
            fold = math.sin(8.0 * ang + 0.7 + sgn * 0.6 + 0.8 * s)
            return radii_b[i] * (1.0 + fold_amp * fold * smoothstep(0.15, 0.95, s)) * extra

        verts, cols, wts = [], [], []
        for i in range(nu):
            s = i / (nu - 1)
            c = path[i]
            u_dir, v_dir, t_dir = fr2[i]
            arm_u = min(1.0, u_list[i])
            for j in range(n_around):
                ang = TWO_PI * j / n_around
                r = ring_radius(i, ang, s)
                pos = c + t_dir * cuff_offset(s, ang) + u_dir * (math.cos(ang) * r) + v_dir * (math.sin(ang) * r * 0.95)
                ctx = {"i": i, "j": j, "u": s, "v": j / n_around, "ang": ang, "arm_u": arm_u}
                verts.append(pos)
                cols.append(_bell_col(pos, ctx, sgn))
                wts.append(wfn(pos, ctx))
        faces = []
        for i in range(nu - 1):
            for j in range(n_around):
                j2 = (j + 1) % n_around
                faces.append((i * n_around + j, i * n_around + j2, (i + 1) * n_around + j2, (i + 1) * n_around + j))
        cidx = len(verts)
        verts.append(path[0])
        cols.append(C(PAL["dress_deep"]))
        wts.append(wfn(path[0], {"arm_u": u_list[0]}))
        for j in range(n_around):
            faces.append((cidx, (j + 1) % n_around, j))
        a.add(verts, faces, "M_Dress", cols, wts, True)

        # inner lining shell (visible inside the bell opening, rich purple)
        inner_start = int(round((nu - 1) * 0.56))
        rows = nu - inner_start
        v2, c2, w2 = [], [], []
        for i in range(inner_start, nu):
            s = i / (nu - 1)
            c = path[i]
            u_dir, v_dir, t_dir = fr2[i]
            for j in range(n_around):
                ang = TWO_PI * j / n_around
                r = ring_radius(i, ang, s, extra=0.90 + 0.04 * (1.0 - (i - inner_start) / max(1, rows - 1)))
                pos = c + t_dir * cuff_offset(s, ang) + u_dir * (math.cos(ang) * r) + v_dir * (math.sin(ang) * r * 0.95)
                v2.append(pos)
                c2.append(mix(C(PAL["dress_inner"]), C(PAL["dress_deep"]), 0.25 + 0.55 * s))
                w2.append(wfn(pos, {"arm_u": min(1.0, u_list[i])}))
        f2 = []
        for i in range(rows - 1):
            for j in range(n_around):
                j2 = (j + 1) % n_around
                f2.append((i * n_around + j, i * n_around + j2, (i + 1) * n_around + j2, (i + 1) * n_around + j))
        a.add(v2, f2, "M_Dress", c2, w2, True)

        # rolled cuff rim
        rim = []
        i = nu - 1
        c = path[i]
        u_dir, v_dir, t_dir = fr2[i]
        for j in range(n_around + 1):
            ang = TWO_PI * j / n_around
            r = ring_radius(i, ang, 1.0, extra=0.985)
            rim.append(c + t_dir * cuff_offset(1.0, ang) + u_dir * (math.cos(ang) * r) + v_dir * (math.sin(ang) * r * 0.95))
        add_tube(a, "M_Dress", rim, 0.012, sides=8,
                 color_fn=lambda p, ctx: mix(C(PAL["dress"]), C(PAL["dress_hi"]), 0.45 + 0.35 * clamp01(math.sin(ctx.get("ang", 1.57)))),
                 weights_fn=lambda p, ctx, _w=wfn, _u=min(1.0, u_list[-1]): _w(p, {"arm_u": _u}),
                 cap_start=False, cap_end=False, hint=Vector((0, 0, 1)))


def _puff_col(p: Vector, ctx: dict, sgn: int):
    ang = ctx.get("ang", 0.0)
    t = ctx.get("u", 0.5)
    gather = math.sin(9.0 * ang + 0.9 + sgn)
    ridge = clamp01(0.5 + 0.5 * gather)
    front = clamp01(0.5 + 0.5 * math.sin(ang))
    col = mix(C(PAL["dress_dark"]), C(PAL["dress"]), 0.35 + 0.55 * ridge)
    col = mix(col, C(PAL["dress_light"]), 0.42 * ridge * (0.4 + 0.6 * front))
    col = mix(col, C(PAL["dress_deep"]), 0.42 * (1.0 - ridge) + 0.25 * (1.0 - front))
    # top opening highlight
    col = mix(col, C(PAL["dress_hi"]), 0.40 * (1.0 - smoothstep(0.0, 0.16, t)))
    return col


def _bell_col(p: Vector, ctx: dict, sgn: int):
    ang = ctx.get("ang", 0.0)
    s = ctx.get("u", 0.5)
    fold = math.sin(8.0 * ang + 0.7 + sgn * 0.6 + 0.8 * s)
    ridge = clamp01(0.5 + 0.5 * fold)
    front = clamp01(0.5 + 0.5 * math.sin(ang))
    col = mix(C(PAL["dress_dark"]), C(PAL["dress"]), 0.32 + 0.55 * ridge)
    col = mix(col, C(PAL["dress_light"]), 0.50 * smoothstep(0.5, 1.0, ridge) * (0.35 + 0.65 * s))
    col = mix(col, C(PAL["dress_hi"]), 0.25 * smoothstep(0.82, 1.0, ridge) * s * (0.5 + 0.5 * front))
    col = mix(col, C(PAL["dress_deep"]), 0.48 * (1.0 - ridge) ** 1.3 + 0.20 * (1.0 - front))
    col = mix(col, C(PAL["dress_deep"]), 0.45 * (1.0 - smoothstep(0.0, 0.22, s)))
    return col
