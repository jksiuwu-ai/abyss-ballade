#!/usr/bin/env python3
"""Build a Rigby2D skeleton (skeleton JSON + packed atlas) for one direction view from the
semantic layer PNGs (1024x1024 canvas, transparent bg), with auto-derived bone pivots.

Pipeline (per view):
  1. derive bone pivots from the layer masks + template manifest anchors
     (waist/neck/crown/hip joints, wing roots nearest the shoulder line, staff grip)
  2. crop each layer PNG to its alpha bbox
  3. shelf-pack cropped layers into one atlas PNG + write TextPack .atlas
  4. write Rigby skeleton JSON 4.3 (bones = pivots, slots back->front, default skin regions)
  5. call the Rigby2D CLI to convert JSON+atlas -> .rigby work file

Bone world coordinates use Rigby editor space: Y-up, origin = canvas bottom-center
(world x = canvas_x - 512, world y = 1024 - canvas_y).  All bones have setup rotation 0
so child/attachment transforms are pure translations.

Usage:
  python tools/rigby25d/build_rigby_rig.py --views all
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "tools" / "rigby25d"))
import split_layers as sl  # noqa: E402

CANVAS = 1024
RIGBY_SRC = Path(r"C:\Users\user\AppData\Local\Temp\opencode\rigby2d\src")
VIEWS = sl.VIEWS

# layer draw order (back -> front) with bone assignment
LAYER_ORDER = [
    ("wing_l", "wing_l"),
    ("wing_r", "wing_r"),
    ("leg_l", "leg_l"),
    ("leg_r", "leg_r"),
    ("body", "torso"),
    ("hair", "hair"),
    ("horns", "head"),
    ("staff", "staff"),
]
BONE_PARENTS = {
    "torso": "root", "head": "torso", "hair": "head",
    "wing_l": "torso", "wing_r": "torso",
    "leg_l": "root", "leg_r": "root", "staff": "torso",
}


def canvas_to_world(cx: float, cy: float) -> tuple[float, float]:
    return (cx - CANVAS / 2.0, CANVAS - cy)


def compute_pivots(view: str, layers_dir: Path) -> tuple[dict, float]:
    """Return {bone: (canvas_x, canvas_y)} + body height in canvas px."""
    im = np.asarray(Image.open(sl.FINALS / f"{view}.png").convert("RGB")).astype(np.float32)
    H, W, _ = im.shape
    fg = (0.299 * im[..., 0] + 0.587 * im[..., 1] + 0.114 * im[..., 2]) < 242
    mf = json.loads(sl.MANIFEST.read_text(encoding="utf-8"))
    norm = json.loads(sl.NORM.read_text(encoding="utf-8"))[view]
    lm = json.loads(sl.LANDMARKS.read_text(encoding="utf-8"))
    s, tx, ty = norm["scale_rst_to_canvas_px"], norm["tx"], norm["ty"]
    bones = mf["views"][view]["anchors_px"]["bones"]

    def to_r(p):
        return ((p[0] - tx) / s, (p[1] - ty) / s)

    fl, fr, hd = to_r(bones["foot_L"]["head"]), to_r(bones["foot_R"]["head"]), to_r(bones["head"]["head"])
    cx = (fl[0] + fr[0]) / 2.0
    band = fg[:, int(max(0, hd[0] - 190)):int(min(W, hd[0] + 190))]
    top_y = float(np.nonzero(band)[0].min())
    fb0, fb1 = int(max(0, min(fl[0], fr[0]) - 30)), int(min(W, max(fl[0], fr[0]) + 30))
    sole_y = float(np.nonzero(fg[:, fb0:fb1])[0].max())
    Hh = sole_y - top_y

    piv = {
        "torso": (cx, top_y + 0.63 * Hh),
        "head": (cx, top_y + 0.43 * Hh),
        "hair": (cx, top_y + 0.09 * Hh),
        "leg_l": (fl[0], top_y + 0.72 * Hh),
        "leg_r": (fr[0], top_y + 0.72 * Hh),
    }
    # wing roots: inner side of each wing layer (rightmost 12% of wing_l, leftmost 12% of wing_r)
    for wn in ("wing_l", "wing_r"):
        a = np.asarray(Image.open(layers_dir / f"{wn}.png").convert("RGBA").getchannel("A"))
        ys, xs = np.nonzero(a > 64)
        if len(xs) > 50:
            x_min, x_max = float(xs.min()), float(xs.max())
            if wn == "wing_l":
                sel = xs >= x_max - 0.12 * (x_max - x_min)
            else:
                sel = xs <= x_min + 0.12 * (x_max - x_min)
            piv[wn] = (float(xs[sel].mean()), float(ys[sel].mean()))
        else:
            piv[wn] = (cx + (-0.22 if wn == "wing_l" else 0.22) * Hh, top_y + 0.45 * Hh)
    # staff grip: centroid of hand skin over the staff axis, projected onto the axis
    staff_m, orb_new, u, target_len, hand = sl.canonical_staff_mask(view, im, lm, mf, norm)
    ys, xs = np.nonzero(hand)
    if len(xs) > 30:
        piv["staff"] = (float(xs.mean()), float(ys.mean()))
    else:
        p = orb_new + u * (0.45 * target_len)
        piv["staff"] = (float(p[0]), float(p[1]))
    return piv, float(Hh)


def pack_shelf(images, atlas_w=2048, pad=2):
    x = pad
    y = pad
    shelf_h = 0
    place = {}
    for name, im in images:
        w, h = im.size
        if x + w + pad > atlas_w:
            x = pad
            y += shelf_h + pad
            shelf_h = 0
        place[name] = (x, y)
        x += w + pad
        shelf_h = max(shelf_h, h)
    atlas_h = y + shelf_h + pad
    pow2 = 1
    while pow2 < atlas_h:
        pow2 *= 2
    return place, atlas_w, pow2


def build_view(view: str):
    raw_dir = sl.OUT_ROOT / view / "layers"
    refined_dir = sl.OUT_ROOT / view / "layers_refined"
    layers_dir = refined_dir if refined_dir.exists() else raw_dir
    out_dir = sl.OUT_ROOT / view / "skeleton"
    out_dir.mkdir(parents=True, exist_ok=True)
    name = view
    # pivots are derived from the raw visible masks (keeps joint anchors stable regardless of underlap)
    piv, Hh = compute_pivots(view, raw_dir)
    world = {"root": (0.0, 0.0)}
    for b, (cx, cy) in piv.items():
        world[b] = canvas_to_world(cx, cy)
    lens = {"torso": 0.12 * Hh, "head": 0.07 * Hh, "hair": 0.33 * Hh, "wing_l": 0.22 * Hh,
            "wing_r": 0.22 * Hh, "leg_l": 0.30 * Hh, "leg_r": 0.30 * Hh, "staff": 0.26 * Hh}
    bones = [{"name": "root"}]
    for b in ["torso", "head", "hair", "wing_l", "wing_r", "leg_l", "leg_r", "staff"]:
        parent = BONE_PARENTS[b]
        wb, wp = world[b], world[parent]
        bones.append({"name": b, "parent": parent, "x": round(wb[0] - wp[0], 3), "y": round(wb[1] - wp[1], 3),
                      "rotation": 0, "length": round(lens[b], 1)})

    cropped = []
    for nm, _bone in LAYER_ORDER:
        im = Image.open(layers_dir / f"{nm}.png").convert("RGBA")
        a = np.asarray(im.getchannel("A"))
        ys, xs = np.nonzero(a > 8)
        if len(xs) == 0:
            raise SystemExit(f"{view}: empty layer {nm}")
        x0, x1 = max(0, int(xs.min())), min(CANVAS, int(xs.max()) + 1)
        y0, y1 = max(0, int(ys.min())), min(CANVAS, int(ys.max()) + 1)
        crop = im.crop((x0, y0, x1, y1))
        cc = ((x0 + x1) / 2.0, (y0 + y1) / 2.0)
        cropped.append((nm, crop, canvas_to_world(*cc)))

    place, aw, ah = pack_shelf([(nm, im) for nm, im, _ in cropped], atlas_w=2048)
    atlas_img = Image.new("RGBA", (aw, ah), (0, 0, 0, 0))
    atlas_lines = [f"{name}.png", f"size: {aw}, {ah}", "filter: Linear, Linear"]
    for nm, im, _wc in cropped:
        px, py = place[nm]
        atlas_img.paste(im, (px, py))
        atlas_lines.append(nm)
        atlas_lines.append(f"bounds: {px}, {py}, {im.size[0]}, {im.size[1]}")
    atlas_img.save(out_dir / f"{name}.png")
    (out_dir / f"{name}.atlas").write_text("\n".join(atlas_lines) + "\n", encoding="utf-8")

    slots, attach = [], {}
    for nm, bone in LAYER_ORDER:
        slots.append({"name": nm, "bone": bone, "attachment": nm})
        im = next(im for (n2, im, _) in cropped if n2 == nm)
        wc = next(w for (n2, _i, w) in cropped if n2 == nm)
        wb = world[bone]
        attach[nm] = {nm: {"x": round(wc[0] - wb[0], 3), "y": round(wc[1] - wb[1], 3), "rotation": 0,
                            "width": im.size[0], "height": im.size[1]}}
    skel = {
        "skeleton": {"spine": "4.3.0", "x": -CANVAS // 2, "y": 0, "width": CANVAS, "height": CANVAS},
        "bones": bones, "slots": slots,
        "skins": [{"name": "default", "attachments": attach}],
        "animations": {},
    }
    (out_dir / f"{name}.json").write_text(json.dumps(skel, indent=1), encoding="utf-8")
    rigby_js = RIGBY_SRC / "bin" / "rigby.js"
    out_rigby = out_dir / f"{name}.rigby"
    if out_rigby.exists():
        out_rigby.unlink()
    r = subprocess.run(["node", str(rigby_js), "convert", str(out_dir / f"{name}.json"), str(out_rigby)],
                       cwd=str(RIGBY_SRC), capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout[-500:], r.stderr[-1500:])
        raise SystemExit(f"rigby convert failed for {view}")
    print(f"BUILT {view} pivots={ {k: (round(v[0]), round(v[1])) for k, v in piv.items()} } body_h={Hh:.0f} atlas={atlas_img.size}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--view", default="aim_0")
    ap.add_argument("--views", default="")
    args = ap.parse_args()
    views = VIEWS if args.views == "all" else ([v.strip() for v in args.views.split(",") if v.strip()] if args.views else [args.view])
    for v in views:
        build_view(v)


if __name__ == "__main__":
    main()
