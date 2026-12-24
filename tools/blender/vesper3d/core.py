"""Core mesh-building helpers for the VESPER 3D rebuild (Blender 5.x, pure Python).

Every part accumulates into a MeshAcc with:
  - per-vertex sRGB colour (converted to linear FLOAT_COLOR "Col" on build)
  - per-vertex bone weights (dict bone -> weight, max 4 influences, normalised)
  - per-face material name (indexes into MATERIAL_NAMES) + smooth flag
Geometry helpers keep right-handed outward winding; materials render double-sided
so open cloth patches are also safe.
"""
from __future__ import annotations

import math
import random
from typing import Callable, Iterable, Sequence

import bpy
import bmesh
from mathutils import Euler, Matrix, Quaternion, Vector

from config import MAT_BASE, MATERIAL_NAMES, PAL, clamp01, lerp, smoothstep

# ---------------------------------------------------------------------------
# Colour helpers (all colours are sRGB 4-tuples in Python; converted to linear on build)
# ---------------------------------------------------------------------------


def C(h: str, a: float = 1.0):
    h = h.lstrip("#")
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0, a)


def with_a(c, a: float):
    return (c[0], c[1], c[2], a)


def mix(c1, c2, t: float):
    t = clamp01(t)
    return (c1[0] + (c2[0] - c1[0]) * t, c1[1] + (c2[1] - c1[1]) * t,
            c1[2] + (c2[2] - c1[2]) * t, c1[3] + (c2[3] - c1[3]) * t)


def mul(c, f: float, a: float | None = None):
    return (clamp01(c[0] * f), clamp01(c[1] * f), clamp01(c[2] * f), c[3] if a is None else a)


def ramp(stops: Sequence[tuple[float, tuple]], t: float):
    """Piecewise-linear colour ramp. stops = [(pos, colour), ...] sorted by pos."""
    if t <= stops[0][0]:
        return stops[0][1]
    for k in range(len(stops) - 1):
        t0, c0 = stops[k]
        t1, c1 = stops[k + 1]
        if t <= t1:
            return mix(c0, c1, (t - t0) / max(1e-9, t1 - t0))
    return stops[-1][1]


def srgb_to_linear(v: float) -> float:
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def lin(c):
    return (srgb_to_linear(c[0]), srgb_to_linear(c[1]), srgb_to_linear(c[2]), c[3])


# ---------------------------------------------------------------------------
# Weight helpers
# ---------------------------------------------------------------------------


def W(bone: str, w: float = 1.0):
    return {bone: w}


def norm_w(w: dict) -> dict:
    if not w:
        return {}
    items = [(k, float(v)) for k, v in w.items() if v > 1e-5]
    if not items:
        return {}
    items.sort(key=lambda kv: -kv[1])
    items = items[:4]
    s = sum(v for _, v in items)
    return {k: v / s for k, v in items}


def wmix(a: dict, b: dict, t: float) -> dict:
    t = clamp01(t)
    out: dict = {}
    for k, v in a.items():
        out[k] = out.get(k, 0.0) + v * (1.0 - t)
    for k, v in b.items():
        out[k] = out.get(k, 0.0) + v * t
    return norm_w(out)


def wblend(stops: Sequence[tuple[float, dict]], t: float) -> dict:
    """Blend weights across a list of (position, weights) stops."""
    if t <= stops[0][0]:
        return norm_w(dict(stops[0][1]))
    for k in range(len(stops) - 1):
        t0, w0 = stops[k]
        t1, w1 = stops[k + 1]
        if t <= t1:
            return wmix(w0, w1, (t - t0) / max(1e-9, t1 - t0))
    return norm_w(dict(stops[-1][1]))


def _ev(fn, p: Vector, ctx: dict):
    if callable(fn):
        return fn(p, ctx)
    return fn


# ---------------------------------------------------------------------------
# MeshAcc
# ---------------------------------------------------------------------------


class MeshAcc:
    def __init__(self, name: str):
        self.name = name
        self.verts: list[Vector] = []
        self.faces: list[tuple[int, ...]] = []
        self.face_mat: list[str] = []
        self.smooth: list[bool] = []
        self.cols: list[tuple] = []
        self.wts: list[dict] = []

    def add(self, verts: Sequence[Vector], faces: Sequence[Sequence[int]], mat: str,
            colors, weights, smooth: bool = True):
        base = len(self.verts)
        verts = [v if isinstance(v, Vector) else Vector(v) for v in verts]
        n = len(verts)
        if isinstance(colors, tuple):
            cols = [colors] * n
        else:
            cols = list(colors)
        if isinstance(weights, dict):
            ws = [weights] * n
        else:
            ws = list(weights)
        assert len(cols) == n and len(ws) == n, (self.name, mat, n, len(cols), len(ws))
        self.verts.extend(verts)
        self.cols.extend(cols)
        self.wts.extend(norm_w(w) if w else {} for w in ws)
        for f in faces:
            if len(f) < 3:
                continue
            self.faces.append(tuple(base + int(i) for i in f))
            self.face_mat.append(mat)
            self.smooth.append(smooth)
        return base

    def tri_count(self) -> int:
        return sum(len(f) - 2 for f in self.faces)


ACC: dict[str, MeshAcc] = {}


def acc(name: str) -> MeshAcc:
    if name not in ACC:
        ACC[name] = MeshAcc(name)
    return ACC[name]


def reset_accs():
    ACC.clear()


# ---------------------------------------------------------------------------
# Path helpers
# ---------------------------------------------------------------------------


def catmull_rom(ctrl: Sequence[Sequence[float]], samples: int = 14, closed: bool = False) -> list[Vector]:
    """Sample a Catmull-Rom spline through control points."""
    pts = [Vector(c) for c in ctrl]
    if len(pts) < 2:
        return pts
    if len(pts) == 2:
        return [pts[0].lerp(pts[1], i / max(1, samples - 1)) for i in range(samples)]
    out: list[Vector] = []
    n = len(pts)
    segs = n if closed else n - 1
    per = max(2, samples // segs + 1)
    for s in range(segs):
        p0 = pts[(s - 1) % n] if (closed or s > 0) else pts[0] + (pts[0] - pts[1])
        p1 = pts[s % n]
        p2 = pts[(s + 1) % n]
        p3 = pts[(s + 2) % n] if (closed or s + 2 < n) else pts[-1] + (pts[-1] - pts[-2])
        for k in range(per):
            t = k / per
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    if not closed:
        out.append(pts[-1].copy())
    return out


def resample_scalar(vals: Sequence[float], n: int) -> list[float]:
    if len(vals) == 1:
        return [vals[0]] * n
    out = []
    for i in range(n):
        x = i / (n - 1) * (len(vals) - 1)
        k = min(int(x), len(vals) - 2)
        out.append(lerp(vals[k], vals[k + 1], x - k))
    return out


def bezier(p0, p1, p2, p3, n: int) -> list[Vector]:
    p0, p1, p2, p3 = Vector(p0), Vector(p1), Vector(p2), Vector(p3)
    out = []
    for i in range(n):
        t = i / (n - 1)
        u = 1 - t
        out.append(p0 * (u ** 3) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t ** 3))
    return out


def loft_profile(ctrl: Sequence[Sequence[float]], samples: int = 16) -> list[tuple[float, float, float]]:
    """Sample (z, rx, ry) or (t, a, b) triples along a Catmull-Rom-ish profile (linear per channel)."""
    out = []
    m = len(ctrl)
    for i in range(samples):
        x = i / (samples - 1) * (m - 1)
        k = min(int(x), m - 2)
        t = x - k
        a, b = ctrl[k], ctrl[k + 1]
        # smoothstep between control rows keeps lofts soft without overshoot
        ts = t * t * (3 - 2 * t)
        out.append(tuple(a[c] + (b[c] - a[c]) * ts for c in range(len(a))))
    return out


# ---------------------------------------------------------------------------
# Geometry builders
# ---------------------------------------------------------------------------


def _frames(pts: Sequence[Vector], hint: Vector):
    """Parallel-transport frames (u=width, v=thickness, t=tangent)."""
    n = len(pts)
    tangents = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 1e-9:
            t = Vector((0, 0, -1))
        tangents.append(t.normalized())
    u = None
    frames = []
    for i in range(n):
        t = tangents[i]
        if u is None or u.length < 1e-6:
            u = hint.cross(t)
            if u.length < 1e-5:
                u = Vector((1, 0, 0)).cross(t)
            if u.length < 1e-5:
                u = Vector((0, 1, 0))
        u = (u - t * u.dot(t))
        if u.length < 1e-5:
            u = hint.cross(t)
        u = u.normalized()
        v = t.cross(u).normalized()
        frames.append((u, v, t))
    return frames


def add_tube(a: MeshAcc, mat: str, pts: Sequence[Vector], radii, sides: int = 10,
             color_fn=None, weights_fn=None, wscale: float = 1.0, tscale: float = 1.0,
             cap_start: bool = True, cap_end: bool = True, tip_start: bool = False,
             tip_end: bool = False, hint: Vector = Vector((0, 1, 0)), smooth: bool = True,
             base_ctx: dict | None = None):
    """Loft an elliptical tube along a point path with taper.

    radii: scalar or per-point list. wscale/tscale scale width (hint-perp) / thickness.
    tip_* collapses the end into a single vertex at the path end point.
    """
    pts = [p if isinstance(p, Vector) else Vector(p) for p in pts]
    n = len(pts)
    if n < 2:
        return
    if not isinstance(radii, (list, tuple)):
        radii = [float(radii)] * n
    radii = list(radii)
    if len(radii) != n:
        radii = resample_scalar(radii, n)
    frames = _frames(pts, hint)
    verts: list[Vector] = []
    cols: list[tuple] = []
    wts: list[dict] = []
    ring_start = []

    def emit(p, ctx, r):
        verts.append(p)
        cols.append(_ev(color_fn, p, ctx))
        wts.append(_ev(weights_fn, p, ctx))

    for i in range(n):
        rs = radii[i]
        if (i == 0 and tip_start) or (i == n - 1 and tip_end):
            ring_start.append(len(verts))
            emit(pts[i].copy(), {"i": i, "j": 0, "u": i / max(1, n - 1), "v": 0.0, "ang": 0.0, "axis": "tip"}, 0.0)
            continue
        u, v, _t = frames[i]
        ring_start.append(len(verts))
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides
            pos = pts[i] + u * (math.cos(ang) * rs * wscale) + v * (math.sin(ang) * rs * tscale)
            emit(pos, {"i": i, "j": j, "u": i / max(1, n - 1), "v": j / sides, "ang": ang}, rs)

    faces: list[tuple[int, ...]] = []
    for i in range(n - 1):
        s0, s1 = ring_start[i], ring_start[i + 1]
        tip0 = (i == 0 and tip_start)
        tip1 = (i + 1 == n - 1 and tip_end)
        for j in range(sides):
            j2 = (j + 1) % sides
            if tip0 and tip1:
                continue
            if tip0:
                faces.append((s0, s1 + j2, s1 + j))
            elif tip1:
                faces.append((s0 + j, s0 + j2, s1))
            else:
                faces.append((s0 + j, s0 + j2, s1 + j2, s1 + j))
    # flat caps: add centre vertices
    if cap_start and not tip_start:
        c = len(verts)
        emit(pts[0] - frames[0][2] * (radii[0] * 0.12), {"i": 0, "j": -1, "u": 0.0, "v": 0.5, "axis": "cap"}, radii[0])
        s0 = ring_start[0]
        for j in range(sides):
            faces.append((c, s0 + (j + 1) % sides, s0 + j))
    if cap_end and not tip_end:
        c = len(verts)
        emit(pts[-1] + frames[-1][2] * (radii[-1] * 0.12), {"i": n - 1, "j": -1, "u": 1.0, "v": 0.5, "axis": "cap"}, radii[-1])
        s0 = ring_start[-1]
        for j in range(sides):
            faces.append((c, s0 + j, s0 + (j + 1) % sides))
    a.add(verts, faces, mat, cols, wts, smooth)


def add_ellipsoid(a: MeshAcc, mat: str, center, radii, seg: int = 32, rings: int = 20,
                  color_fn=None, weights_fn=None, rot: Euler | None = None,
                  skip_face_fn=None, smooth: bool = True, lat_range=(-90.0, 90.0),
                  lon_range=(0.0, 360.0)):
    center = Vector(center)
    rx, ry, rz = radii
    lat0, lat1 = math.radians(lat_range[0]), math.radians(lat_range[1])
    lon0, lon1 = math.radians(lon_range[0]), math.radians(lon_range[1])
    full_ring = abs((lon_range[1] - lon_range[0]) - 360.0) < 1e-6
    nlon = seg if full_ring else seg
    ncols = seg if full_ring else seg + 1

    def surf(lat, lon):
        p = Vector((rx * math.cos(lat) * math.cos(lon), ry * math.cos(lat) * math.sin(lon), rz * math.sin(lat)))
        if rot is not None:
            p = rot.to_matrix() @ p
        return center + p

    verts: list[Vector] = []
    cols: list[tuple] = []
    wts: list[dict] = []
    grid: list[list[int]] = []
    for i in range(rings + 1):
        lat = lerp(lat0, lat1, i / rings)
        pole = abs(abs(lat) - math.pi / 2) < 1e-6
        row = []
        for j in range(ncols):
            lon = lon0 + (lon1 - lon0) * (j / (ncols if full_ring else max(1, ncols - 1)))
            p = surf(lat, lon)
            row.append(len(verts))
            ctx = {"i": i, "j": j, "lat": lat, "lon": lon, "u": lon / (2 * math.pi) if full_ring else j / max(1, ncols - 1),
                   "v": i / rings}
            verts.append(p)
            cols.append(_ev(color_fn, p, ctx))
            wts.append(_ev(weights_fn, p, ctx))
        grid.append(row)
    # merge pole vertices (fan) to avoid degenerate quads: keep duplicates for simplicity but skip zero-area
    faces = []
    for i in range(rings):
        for j in range(ncols if full_ring else ncols - 1):
            j2 = (j + 1) % ncols
            i0, i1 = grid[i][j], grid[i + 1][j]
            i2, i3 = grid[i + 1][j2], grid[i][j2]
            if abs((i / rings) - 0.0) < 1e-9 and abs((i + 1) / rings - 0.0) < 1e-9:
                continue
            quad = (i0, i3, i2, i1)  # (lower,j) -> (lower,j2) -> (upper,j2) -> (upper,j)
            # skip degenerate pole edges
            fv = [verts[k] for k in quad]
            area = ((fv[1] - fv[0]).cross(fv[3] - fv[0])).length + ((fv[2] - fv[1]).cross(fv[3] - fv[1])).length
            if area < 1e-12:
                continue
            if skip_face_fn is not None:
                cen = (fv[0] + fv[1] + fv[2] + fv[3]) * 0.25
                if skip_face_fn(cen):
                    continue
            faces.append(quad)
    a.add(verts, faces, mat, cols, wts, smooth)


def add_loft(a: MeshAcc, mat: str, rings_pts: Sequence[Sequence[Vector]], color_fn=None,
             weights_fn=None, close: bool = True, cap_start: bool = False, cap_end: bool = False,
             smooth: bool = True, skip_face_fn=None):
    """Loft a sequence of rings (each ring same vertex count)."""
    n = len(rings_pts)
    m = len(rings_pts[0])
    verts: list[Vector] = []
    cols: list[tuple] = []
    wts: list[dict] = []
    grid: list[list[int]] = []
    for i, ring in enumerate(rings_pts):
        row = []
        for j, p in enumerate(ring):
            p = p if isinstance(p, Vector) else Vector(p)
            row.append(len(verts))
            ctx = {"i": i, "j": j, "u": i / max(1, n - 1), "v": j / max(1, m - (0 if close else 1))}
            verts.append(p)
            cols.append(_ev(color_fn, p, ctx))
            wts.append(_ev(weights_fn, p, ctx))
        grid.append(row)
    faces = []
    for i in range(n - 1):
        jmax = m if close else m - 1
        for j in range(jmax):
            j2 = (j + 1) % m
            quad = (grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j])
            if skip_face_fn is not None:
                cen = (verts[quad[0]] + verts[quad[1]] + verts[quad[2]] + verts[quad[3]]) * 0.25
                if skip_face_fn(cen):
                    continue
            faces.append(quad)
    if cap_start:
        c = len(verts)
        p0 = sum(rings_pts[0], Vector()) / m
        verts.append(p0)
        cols.append(_ev(color_fn, p0, {"i": 0, "j": -1, "u": 0.0, "v": 0.5}))
        wts.append(_ev(weights_fn, p0, {"i": 0, "j": -1, "u": 0.0, "v": 0.5, "cap": True}))
        for j in range(m):
            faces.append((c, grid[0][(j + 1) % m], grid[0][j]))
    if cap_end:
        c = len(verts)
        p0 = sum(rings_pts[-1], Vector()) / m
        verts.append(p0)
        cols.append(_ev(color_fn, p0, {"i": n - 1, "j": -1, "u": 1.0, "v": 0.5}))
        wts.append(_ev(weights_fn, p0, {"i": n - 1, "j": -1, "u": 1.0, "v": 0.5, "cap": True}))
        for j in range(m):
            faces.append((c, grid[-1][j], grid[-1][(j + 1) % m]))
    a.add(verts, faces, mat, cols, wts, smooth)


def add_grid_patch(a: MeshAcc, mat: str, fn: Callable[[float, float], Sequence[float]], nu: int, nv: int,
                   color_fn=None, weights_fn=None, smooth: bool = True, flip: bool = False):
    """Parametric surface patch: fn(u, v) -> point, u/v in [0,1]."""
    grid = []
    verts: list[Vector] = []
    cols: list[tuple] = []
    wts: list[dict] = []
    for i in range(nu + 1):
        u = i / nu
        row = []
        for j in range(nv + 1):
            v = j / nv
            p = Vector(fn(u, v))
            row.append(len(verts))
            ctx = {"i": i, "j": j, "u": u, "v": v}
            verts.append(p)
            cols.append(_ev(color_fn, p, ctx))
            wts.append(_ev(weights_fn, p, ctx))
        grid.append(row)
    faces = []
    for i in range(nu):
        for j in range(nv):
            q = (grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
            if flip:
                q = (q[0], q[3], q[2], q[1])
            faces.append(q)
    a.add(verts, faces, mat, cols, wts, smooth)


def add_box(a: MeshAcc, mat: str, center, size, color, weights_fn, rot: Euler | None = None,
            smooth: bool = False):
    cx, cy, cz = center
    sx, sy, sz = (size[0] * 0.5, size[1] * 0.5, size[2] * 0.5)
    loc = [Vector((x, y, z)) for x in (-sx, sx) for y in (-sy, sy) for z in (-sz, sz)]
    if rot is not None:
        m = rot.to_matrix()
        loc = [m @ v for v in loc]
    verts = [Vector((cx, cy, cz)) + v for v in loc]
    # index = 4*(x?) ... build cubes by coordinate flags: index = (ix<<2)|(iy<<1)|iz
    faces = [
        (0, 1, 3, 2), (4, 6, 7, 5),  # -x, +x
        (0, 4, 5, 1), (2, 3, 7, 6),  # -y, +y
        (0, 2, 6, 4), (1, 5, 7, 3),  # -z, +z
    ]
    if isinstance(color, list):
        cols = color
    else:
        cols = [color] * 8
    if isinstance(weights_fn, list):
        ws = weights_fn
    else:
        ws = [_ev(weights_fn, v, {"i": 0}) if callable(weights_fn) else weights_fn for v in verts]
    a.add(verts, faces, mat, cols, ws, smooth)


def add_rounded_strip(a: MeshAcc, mat: str, centers: Sequence[Vector], widths, thicks,
                      side_dir: Vector, up_dir: Vector, color_fn, weights_fn,
                      profile: str = "ellipse", sides: int = 8, smooth: bool = True,
                      cap_start: bool = True, cap_end: bool = True, tip_start: bool = False,
                      tip_end: bool = False):
    """Ribbon-like strip along centers with explicit width axis (side_dir) and thickness axis (up_dir)."""
    pts = [p if isinstance(p, Vector) else Vector(p) for p in centers]
    n = len(pts)
    widths = list(widths) if isinstance(widths, (list, tuple)) else [widths] * n
    thicks = list(thicks) if isinstance(thicks, (list, tuple)) else [thicks] * n
    if len(widths) != n:
        widths = resample_scalar(widths, n)
    if len(thicks) != n:
        thicks = resample_scalar(thicks, n)
    sd = Vector(side_dir).normalized()
    ud = Vector(up_dir).normalized()
    verts: list[Vector] = []
    cols: list[tuple] = []
    wts: list[dict] = []
    start_idx = []
    for i in range(n):
        if (i == 0 and tip_start) or (i == n - 1 and tip_end):
            start_idx.append(len(verts))
            ctx = {"i": i, "u": i / max(1, n - 1), "v": 0.5, "ang": 0.0, "axis": "tip"}
            verts.append(pts[i].copy())
            cols.append(_ev(color_fn, pts[i], ctx))
            wts.append(_ev(weights_fn, pts[i], ctx))
            continue
        start_idx.append(len(verts))
        w, t = widths[i], thicks[i]
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides
            p = pts[i] + sd * (math.cos(ang) * w) + ud * (math.sin(ang) * t)
            ctx = {"i": i, "j": j, "u": i / max(1, n - 1), "v": j / sides, "ang": ang}
            verts.append(p)
            cols.append(_ev(color_fn, p, ctx))
            wts.append(_ev(weights_fn, p, ctx))
    faces = []
    for i in range(n - 1):
        s0, s1 = start_idx[i], start_idx[i + 1]
        t0 = (i == 0 and tip_start)
        t1 = (i + 1 == n - 1 and tip_end)
        for j in range(sides):
            j2 = (j + 1) % sides
            if t0:
                faces.append((s0, s1 + j2, s1 + j))
            elif t1:
                faces.append((s0 + j, s0 + j2, s1))
            else:
                faces.append((s0 + j, s0 + j2, s1 + j2, s1 + j))
    if cap_start and not tip_start:
        c = len(verts)
        verts.append(pts[0].copy())
        ctx = {"i": 0, "u": 0.0, "v": 0.5, "ang": 0.0, "axis": "cap"}
        cols.append(_ev(color_fn, pts[0], ctx)); wts.append(_ev(weights_fn, pts[0], ctx))
        for j in range(sides):
            faces.append((c, start_idx[0] + (j + 1) % sides, start_idx[0] + j))
    if cap_end and not tip_end:
        c = len(verts)
        verts.append(pts[-1].copy())
        ctx = {"i": n - 1, "u": 1.0, "v": 0.5, "ang": 0.0, "axis": "cap"}
        cols.append(_ev(color_fn, pts[-1], ctx)); wts.append(_ev(weights_fn, pts[-1], ctx))
        for j in range(sides):
            faces.append((c, start_idx[-1] + j, start_idx[-1] + (j + 1) % sides))
    a.add(verts, faces, mat, cols, wts, smooth)


def add_cone_tip(a: MeshAcc, mat: str, base: Vector, tip: Vector, r_base: float, color_fn, weights_fn,
                 sides: int = 8, bulge: float = 0.0, hint: Vector = Vector((0, 1, 0))):
    mid = base.lerp(tip, 0.5) + hint * bulge
    pts = [base, mid, tip] if abs(bulge) > 1e-6 else [base, tip]
    radii = [r_base, r_base * 0.62, 0.0] if len(pts) == 3 else [r_base, 0.0]
    add_tube(a, mat, pts, radii, sides=sides, color_fn=color_fn, weights_fn=weights_fn,
             cap_start=True, cap_end=False, tip_end=True, hint=hint)


# ---------------------------------------------------------------------------
# Blender materials / scene / object build
# ---------------------------------------------------------------------------

MATERIALS: dict[str, bpy.types.Material] = {}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.unit_settings.system = "METRIC"
    MATERIALS.clear()
    reset_accs()


def ensure_materials():
    for name in MATERIAL_NAMES:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        mat.use_backface_culling = False
        nt = mat.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        vc.location = (-320, 120)
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.86
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.16
        if name in ("M_Orb", "M_Gem", "M_Eye", "M_Metal", "M_Leather"):
            em_key = "Emission Color" if "Emission Color" in bsdf.inputs else "Emission"
            es = bsdf.inputs.get("Emission Strength")
            if name == "M_Orb":
                nt.links.new(vc.outputs["Color"], bsdf.inputs[em_key])
                if es is not None:
                    es.default_value = 1.15
                bsdf.inputs["Roughness"].default_value = 0.25
            elif name == "M_Gem":
                nt.links.new(vc.outputs["Color"], bsdf.inputs[em_key])
                if es is not None:
                    es.default_value = 0.9
                bsdf.inputs["Roughness"].default_value = 0.2
            elif name == "M_Eye":
                if es is not None:
                    es.default_value = 0.0
                bsdf.inputs["Roughness"].default_value = 0.92
                if "Specular IOR Level" in bsdf.inputs:
                    bsdf.inputs["Specular IOR Level"].default_value = 0.02
            elif name == "M_Skin":
                bsdf.inputs["Roughness"].default_value = 0.94
                if "Specular IOR Level" in bsdf.inputs:
                    bsdf.inputs["Specular IOR Level"].default_value = 0.08
            elif name == "M_Eye":
                pass
            elif name == "M_Metal":
                bsdf.inputs["Metallic"].default_value = 0.55
                bsdf.inputs["Roughness"].default_value = 0.34
            elif name == "M_Leather":
                bsdf.inputs["Roughness"].default_value = 0.52
                if "Specular IOR Level" in bsdf.inputs:
                    bsdf.inputs["Specular IOR Level"].default_value = 0.35
        mat.diffuse_color = C(PAL[MAT_BASE[name]])
        MATERIALS[name] = mat


def build_object(a: MeshAcc, collection=None):
    if not a.verts:
        return None
    mesh = bpy.data.meshes.new(a.name)
    mesh.from_pydata([tuple(v) for v in a.verts], [], [tuple(f) for f in a.faces])
    mesh.update(calc_edges=True)
    mats: list[str] = []
    for mn in a.face_mat:
        if mn not in mats:
            mats.append(mn)
    for mn in mats:
        mesh.materials.append(MATERIALS[mn])
    for poly, mn, sm in zip(mesh.polygons, a.face_mat, a.smooth):
        poly.material_index = mats.index(mn)
        poly.use_smooth = sm
    attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(a.cols):
        lc = lin(c)
        attr.data[i].color = lc
    try:
        mesh.color_attributes.active_color = attr
        mesh.color_attributes.render_color_index = 0
    except Exception:
        pass
    obj = bpy.data.objects.new(a.name, mesh)
    (collection or bpy.context.scene.collection).objects.link(obj)
    groups: dict[str, list[tuple[int, float]]] = {}
    for vi, w in enumerate(a.wts):
        for bone, val in w.items():
            groups.setdefault(bone, []).append((vi, val))
    for bone, pairs in groups.items():
        vg = obj.vertex_groups.new(name=bone)
        for vi, val in pairs:
            vg.add([vi], val, "REPLACE")
    return obj


def add_uv_sphere_simple(a: MeshAcc, mat: str, center, radius: float, color_fn, weights_fn, seg=20, rings=14):
    add_ellipsoid(a, mat, center, (radius, radius, radius), seg=seg, rings=rings, color_fn=color_fn, weights_fn=weights_fn)
