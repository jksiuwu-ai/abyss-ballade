#!/usr/bin/env python3
"""Build the Godot 2.5D rig (VesperRig25D) asset folder from the normalized 5-direction frames.

Copies build/rig25d/frames5/<view>.png (2048x2048 RGBA) into
assets/characters/demon_girl/rig25d/frames/ and writes rig25d_manifest.json with per-view:
  - texture          : res:// path
  - key_angle_deg    : -72 / -48 / 0 / +48 / +72
  - orb_center_px    : canonical staff orb centre in 2048 frame coordinates
  - orb_radius_px    : canonical orb radius in 2048 frame coordinates
  - feet_center_x_px : boots-band centroid x in 2048 frame coordinates
  - sole_y_px        : boot sole baseline y (~1900)
  - content_top_y_px : topmost opaque pixel y
  - body_height_px   : sole_y - content_top_y
  - canvas_px        : 2048
  - bin boundaries / hysteresis constants at top level

Usage:
  python tools/rig25d/build_rig25d_assets.py
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
FRAMES_SRC = REPO / "build" / "rig25d" / "frames5"
OUT_DIR = REPO / "assets" / "characters" / "demon_girl" / "rig25d"
OUT_FRAMES = OUT_DIR / "frames"
LANDMARKS = REPO / "build" / "rig25d" / "canon" / "staff_landmarks.json"
MANIFEST_TPL = REPO / "build" / "rig25d" / "templates" / "manifest.json"
NORM = FRAMES_SRC / "normalization.json"
VIEWS = ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
KEY_ANGLES = {"aim_m72": -72.0, "aim_m48": -48.0, "aim_0": 0.0, "aim_p48": 48.0, "aim_p72": 72.0}
STAFF_TARGET_FACTOR = 0.80
CANON_ORB_R = 56.5
CANON_ORB = (557.9, 180.2)
CANON_TIP = (348.0, 995.0)


def main():
    lm = json.loads(LANDMARKS.read_text(encoding="utf-8"))
    mf = json.loads(MANIFEST_TPL.read_text(encoding="utf-8"))
    norm = json.loads(NORM.read_text(encoding="utf-8"))
    OUT_FRAMES.mkdir(parents=True, exist_ok=True)
    canon_len = float(np.hypot(CANON_TIP[0] - CANON_ORB[0], CANON_TIP[1] - CANON_ORB[1]))

    manifest = {
        "version": 1,
        "canvas_px": 2048,
        "view_order": VIEWS,
        "key_angles_deg": [KEY_ANGLES[v] for v in VIEWS],
        "bin_boundaries_deg": [-60.0, -24.0, 24.0, 60.0],
        "hysteresis_deg": 3.0,
        "lean_max_deg": 12.0,
        "anim_names": ["idle", "run", "cast", "hit"],
        "views": {},
    }
    for v in VIEWS:
        src = FRAMES_SRC / f"{v}.png"
        dst = OUT_FRAMES / f"{v}.png"
        shutil.copyfile(src, dst)
        n = norm[v]
        s, tx, ty = n["scale_rst_to_canvas_px"], n["tx"], n["ty"]
        # canonical staff orb placement (same formula as unify_props.staff-comp)
        d = lm[v]
        orb_old = np.array(d["orb"], float)
        tip_old = np.array(d["tip"], float)
        u = (tip_old - orb_old) / np.linalg.norm(tip_old - orb_old)
        pts = mf["views"][v]["anchors_px"]["points"]
        guide_len = float(np.linalg.norm(np.array(pts["staff_bottom"], float) - np.array(pts["staff_top"], float))) / s
        target_len = STAFF_TARGET_FACTOR * guide_len
        orb_1024 = tip_old - u * target_len
        orb_frame = (float(orb_1024[0] * s + tx), float(orb_1024[1] * s + ty))
        orb_r_frame = CANON_ORB_R * (target_len / canon_len) * s
        # frame alpha metrics
        im = Image.open(src).convert("RGBA")
        a = np.asarray(im.getchannel("A")) > 127
        ys, xs = np.nonzero(a)
        top_y = int(ys.min())
        # legs band = bottom 14% of content height
        h = int(ys.max() - ys.min() + 1)
        r0 = int(ys.max() - 0.14 * h)
        ys2, xs2 = np.nonzero(a[r0:, :])
        feet_cx = float(xs2.mean())
        # sole: lowest alpha pixel inside +-170 px around feet_cx
        band = a[:, int(max(0, feet_cx - 170)):int(min(2048, feet_cx + 170))]
        bys, _ = np.nonzero(band)
        sole_y = int(bys.max())
        manifest["views"][v] = {
            "view_id": v,
            "texture": f"res://assets/characters/demon_girl/rig25d/frames/{v}.png",
            "key_angle_deg": KEY_ANGLES[v],
            "orb_center_px": [round(orb_frame[0], 1), round(orb_frame[1], 1)],
            "orb_radius_px": round(orb_r_frame, 1),
            "feet_center_x_px": round(feet_cx, 1),
            "sole_y_px": sole_y,
            "content_top_y_px": top_y,
            "body_height_px": int(sole_y - top_y),
            "frame_bbox": [int(xs.min()), top_y, int(xs.max()), int(ys.max())],
            "staff_len_px": round(target_len * s, 1),
        }
        print(f"{v:8s} orb_frame=({orb_frame[0]:.0f},{orb_frame[1]:.0f}) r={orb_r_frame:.1f} feet_cx={feet_cx:.0f} "
              f"sole_y={sole_y} top_y={top_y} body_h={sole_y - top_y}")
    (OUT_DIR / "rig25d_manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print("WROTE", OUT_DIR / "rig25d_manifest.json")
    print("WROTE", OUT_FRAMES, "frames:", len(list(OUT_FRAMES.glob("*.png"))))


if __name__ == "__main__":
    main()
