#!/usr/bin/env python3
"""Write assets/characters/demon_girl/rigby25d/rigby25d_manifest.json for the Rigby2D-based
2.5D rig (5 direction views).  Rig space = 1024 canvas px, root origin at canvas bottom-centre
(x right, y down in Godot after the Rigby runtime's Y-up conversion).

Usage:
  python tools/rigby25d/build_rigby25d_assets.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "tools" / "rigby25d"))
import split_layers as sl  # noqa: E402

OUT = REPO / "assets" / "characters" / "demon_girl" / "rigby25d"
KEY_ANGLES = {"aim_m72": -72.0, "aim_m48": -48.0, "aim_0": 0.0, "aim_p48": 48.0, "aim_p72": 72.0}
CANON_ORB_R = 56.5
CANON_LEN = float(np.hypot(348.0 - 557.9, 995.0 - 180.2))


def main():
    mf = json.loads(sl.MANIFEST.read_text(encoding="utf-8"))
    lm = json.loads(sl.LANDMARKS.read_text(encoding="utf-8"))
    norm = json.loads(sl.NORM.read_text(encoding="utf-8"))
    manifest = {
        "version": 1,
        "rig_space_px": 1024,
        "view_order": sl.VIEWS,
        "key_angles_deg": [KEY_ANGLES[v] for v in sl.VIEWS],
        "bin_boundaries_deg": [-60.0, -24.0, 24.0, 60.0],
        "hysteresis_deg": 3.0,
        "lean_max_deg": 12.0,
        "anim_names": ["idle", "run", "cast", "hit"],
        "views": {},
    }
    for v in sl.VIEWS:
        im = np.asarray(Image.open(sl.FINALS / f"{v}.png").convert("RGB")).astype(np.float32)
        H, W, _ = im.shape
        fg = (0.299 * im[..., 0] + 0.587 * im[..., 1] + 0.114 * im[..., 2]) < 242
        n = norm[v]
        s, tx, ty = n["scale_rst_to_canvas_px"], n["tx"], n["ty"]
        bones = mf["views"][v]["anchors_px"]["bones"]

        def to_r(p):
            return ((p[0] - tx) / s, (p[1] - ty) / s)

        fl, fr, hd = to_r(bones["foot_L"]["head"]), to_r(bones["foot_R"]["head"]), to_r(bones["head"]["head"])
        cx = (fl[0] + fr[0]) / 2.0
        band = fg[:, int(max(0, hd[0] - 190)):int(min(W, hd[0] + 190))]
        top_y = float(np.nonzero(band)[0].min())
        fb0, fb1 = int(max(0, min(fl[0], fr[0]) - 30)), int(min(W, max(fl[0], fr[0]) + 30))
        sole_y = float(np.nonzero(fg[:, fb0:fb1])[0].max())
        body_h = sole_y - top_y
        staff_m, orb_new, u, target_len, hand = sl.canonical_staff_mask(v, im, lm, mf, n)
        orb_r = CANON_ORB_R * (target_len / CANON_LEN)
        # staff bone pivot (grip) = centroid of hand skin over the staff axis
        ys, xs = np.nonzero(hand)
        grip = (float(xs.mean()), float(ys.mean())) if len(xs) > 30 else (float((orb_new + u * 0.45 * target_len)[0]), float((orb_new + u * 0.45 * target_len)[1]))
        manifest["views"][v] = {
            "view_id": v,
            "key_angle_deg": KEY_ANGLES[v],
            "skeleton_file": f"res://assets/characters/demon_girl/rigby25d/{v}/{v}.skel",
            "atlas_file": f"res://assets/characters/demon_girl/rigby25d/{v}/{v}.atlas",
            "feet_center_x_px": round(cx, 1),
            "sole_y_px": round(sole_y, 1),
            "top_y_px": round(top_y, 1),
            "body_height_px": round(body_h, 1),
            "orb_center_px": [round(float(orb_new[0]), 1), round(float(orb_new[1]), 1)],
            "orb_radius_px": round(orb_r, 1),
            "staff_grip_px": [round(grip[0], 1), round(grip[1], 1)],
            "staff_len_px": round(target_len, 1),
        }
        print(f"{v:8s} feet_cx={cx:.1f} sole_y={sole_y:.0f} body_h={body_h:.0f} orb=({orb_new[0]:.0f},{orb_new[1]:.0f}) r={orb_r:.1f} grip=({grip[0]:.0f},{grip[1]:.0f})")
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "rigby25d_manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print("WROTE", OUT / "rigby25d_manifest.json")


if __name__ == "__main__":
    main()
