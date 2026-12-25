#!/usr/bin/env python3
"""Split one unified 1024x1024 VESPER final frame (staffed_final/<view>.png, white bg) into
Rigby2D semantic layers: wing_l, wing_r, leg_l, leg_r, body, hair, horns, staff.

Method: canonical staff RGBA (exact warp from unify_props), colour + connected-component
segmentation in HSV with view-adaptive anchors from the 2048 template manifest
(normalization.json maps template coords -> restyle 1024 coords).

Usage:
  python tools/rigby25d/split_layers.py --view aim_0
  python tools/rigby25d/split_layers.py --views all
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "tools" / "rig25d"))
import unify_props as up  # noqa: E402

VIEWS = ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
FINALS = REPO / "build" / "rig25d" / "unify" / "staffed_final"
OUT_ROOT = REPO / "build" / "rigby25d"
LANDMARKS = REPO / "build" / "rig25d" / "canon" / "staff_landmarks.json"
MANIFEST = REPO / "build" / "rig25d" / "templates" / "manifest.json"
NORM = REPO / "build" / "rig25d" / "frames5" / "normalization.json"

# per-view wing search boxes (canvas px, left box, right box) - guided by the visible wing art
WING_BOXES = {
    "aim_m72": [(130, 440, 420, 720), (430, 440, 640, 700)],
    "aim_m48": [(270, 430, 470, 690), (510, 430, 700, 690)],
    "aim_0": [(235, 425, 455, 695), (545, 425, 760, 695)],
    "aim_p48": [(175, 430, 400, 700), (570, 430, 770, 700)],
    "aim_p72": [(165, 425, 405, 700), (505, 425, 710, 700)],
}


def load_ctx(view: str):
    im = np.asarray(Image.open(FINALS / f"{view}.png").convert("RGB")).astype(np.float32)
    H, W, _ = im.shape
    lum = 0.299 * im[..., 0] + 0.587 * im[..., 1] + 0.114 * im[..., 2]
    hsv = cv2.cvtColor(im.astype(np.uint8), cv2.COLOR_RGB2HSV)
    Hh, S, V = hsv[..., 0].astype(int), hsv[..., 1].astype(int), hsv[..., 2].astype(int)
    fg = lum < 242
    lm = json.loads(LANDMARKS.read_text(encoding="utf-8"))
    mf = json.loads(MANIFEST.read_text(encoding="utf-8"))
    norm = json.loads(NORM.read_text(encoding="utf-8"))[view]
    return im, lum, Hh, S, V, fg, lm, mf, norm


def canonical_staff_mask(view: str, im: np.ndarray, lm: dict, mf: dict, norm: dict):
    """Return (staff_mask, orb_new(2,), u(2,), target_len, hand_mask)."""
    H, W, _ = im.shape
    s = norm["scale_rst_to_canvas_px"]
    d = lm[view]
    orb_old = np.array(d["orb"], float)
    old_tip = np.array(d["tip"], float)
    u = (old_tip - orb_old) / np.linalg.norm(old_tip - orb_old)
    pts = mf["views"][view]["anchors_px"]["points"]
    guide_len = float(np.linalg.norm(np.array(pts["staff_bottom"], float) - np.array(pts["staff_top"], float))) / s
    target_len = up.STAFF_TARGET_FACTOR * guide_len
    orb_new = old_tip - u * target_len
    canon = np.asarray(Image.open(up.CANON_STAFF_RGBA).convert("RGBA")).astype(np.float32)
    warped = up.warp_canon_staff(canon, lm["_canon_staff"]["orb"], lm["_canon_staff"]["tip"], orb_new, u * target_len)
    yy, xx = np.mgrid[0:H, 0:W]
    sk = up.skin_mask(im.astype(np.uint8))
    rel = (xx - orb_new[0]) * u[0] + (yy - orb_new[1]) * u[1]
    dist = np.abs(-(xx - orb_new[0]) * u[1] + (yy - orb_new[1]) * u[0])
    hand = sk & (rel > 0.25 * target_len) & (rel < 0.82 * target_len) & (dist < 60)
    staff_m = (warped[..., 3] / 255 > 0.35) & (~hand)
    return staff_m, orb_new, u, target_len, hand


def split_view(view: str):
    im, lum, Hh, S, V, fg, lm, mf, norm = load_ctx(view)
    H, W, _ = im.shape
    yy, xx = np.mgrid[0:H, 0:W]
    s, tx, ty = norm["scale_rst_to_canvas_px"], norm["tx"], norm["ty"]
    bones = mf["views"][view]["anchors_px"]["bones"]

    def to_r(p):
        return ((p[0] - tx) / s, (p[1] - ty) / s)

    fl, fr, hd = to_r(bones["foot_L"]["head"]), to_r(bones["foot_R"]["head"]), to_r(bones["head"]["head"])
    cx_feet = (fl[0] + fr[0]) / 2.0
    band_x0, band_x1 = int(hd[0] - 190), int(hd[0] + 190)
    top_y = int(np.nonzero(fg[:, max(0, band_x0):min(W, band_x1)])[0].min())
    fb0, fb1 = int(max(0, min(fl[0], fr[0]) - 30)), int(min(W, max(fl[0], fr[0]) + 30))
    sole_y = int(np.nonzero(fg[:, fb0:fb1])[0].max())
    body_h = sole_y - top_y

    # 1) staff (exact)
    staff_m, orb_new, u, target_len, hand = canonical_staff_mask(view, im, lm, mf, norm)

    # 2) horns: auto-detect purple seeds in the upper region
    purple = (Hh >= 116) & (Hh <= 179) & (S >= 55) & (V >= 75) & (yy < top_y + 0.36 * body_h) & fg & (~staff_m)
    n, lab, stats, cent = cv2.connectedComponentsWithStats(purple.astype(np.uint8), 8)
    horn_seed = np.zeros((H, W), bool)
    horn_h = 0.24 * body_h
    for i in range(1, n):
        area = stats[i, cv2.CC_STAT_AREA]
        ty0 = stats[i, cv2.CC_STAT_TOP]
        if area >= 120 and ty0 < top_y + horn_h:
            horn_seed |= (lab == i)
    horn_d = cv2.dilate(horn_seed.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
    # also include dark outline pixels right beside the seeds (within the dilated region)
    hormask = cv2.morphologyEx((horn_d & fg & (~staff_m)).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)) > 0
    hormask &= fg & (~staff_m)

    # 3) wings: wing membrane is magenta-plum (H ~158-175) vs dress (H ~135-148) -> hue>=157 seed
    wing_col = fg & (Hh >= 157) & (Hh <= 179) & (S >= 30) & (V >= 25) & (~staff_m) & (~hormask)
    wseed = np.zeros((H, W), bool)
    wbox = np.zeros((H, W), bool)
    for x0, y0, x1, y1 in WING_BOXES[view]:
        x0, y0, x1, y1 = max(0, x0), max(0, y0), min(W, x1), min(H, y1)
        wseed[y0:y1, x0:x1] = wing_col[y0:y1, x0:x1]
        wbox[y0:y1, x0:x1] = True
    wings_m = cv2.morphologyEx(wseed.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((13, 13), np.uint8))
    wings_m = cv2.dilate(wings_m, np.ones((3, 3), np.uint8)) > 0
    wings_m &= fg & wbox & (~staff_m) & (~hormask) & ((Hh >= 150) | (S < 35) & (V < 75))
    # drop tiny fragments
    n, lab, stats, _ = cv2.connectedComponentsWithStats(wings_m.astype(np.uint8), 8)
    wm = np.zeros((H, W), bool)
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_AREA] >= 300:
            wm |= (lab == i)
    wings_m = wm

    # 4) hair: neutral dark + crown highlights, connected to crown; plus side locks near silhouette sides
    hlav = (yy < top_y + 0.34 * body_h) & (S < 55) & (V >= 120)
    hair_cand = fg & (yy < top_y + 0.78 * body_h) & (~staff_m) & (~hormask) & (~wings_m) & (((S < 28) & (V < 180)) | hlav)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(hair_cand.astype(np.uint8), 8)
    hair_m = np.zeros((H, W), bool)
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_TOP] < top_y + 0.2 * body_h and stats[i, cv2.CC_STAT_AREA] > 1500:
            hair_m |= (lab == i)
    # side locks: low-sat dark pixels in outer side columns (around head/shoulder height), connected
    side = ((yy >= top_y + 0.25 * body_h) & (yy < top_y + 0.80 * body_h) & ((xx < hd[0] - 0.17 * body_h) | (xx > hd[0] + 0.17 * body_h))
            & fg & (S < 42) & (V < 160) & (~staff_m) & (~hormask) & (~wings_m))
    side = cv2.morphologyEx(side.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)) > 0
    n, lab, stats, _ = cv2.connectedComponentsWithStats(side.astype(np.uint8), 8)
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_AREA] > 1800 and stats[i, cv2.CC_STAT_TOP] < top_y + 0.55 * body_h:
            hair_m |= (lab == i)
    hair_m = cv2.morphologyEx(hair_m.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8)) > 0
    hair_m &= fg & (~hormask) & (~staff_m) & (~wings_m)

    # 5) legs: bottom band around foot anchors
    ly0, ly1 = int(top_y + 0.70 * body_h), int(min(H, sole_y + 12))
    lx0, lx1 = int(min(fl[0], fr[0]) - 52), int(max(fl[0], fr[0]) + 52)
    dress_col = (Hh >= 112) & (Hh <= 154) & (S >= 28) & (V >= 35)
    skin_col = (im[..., 0] > 150) & (im[..., 1] > 110) & (im[..., 0] - im[..., 1] > 20)
    leg_zone = fg & (yy >= ly0) & (yy <= ly1) & (xx >= lx0) & (xx <= lx1)
    leg_cand = leg_zone & (~dress_col) & (~skin_col) & (~hair_m) & (~staff_m) & (~wings_m)
    leg_cand = cv2.morphologyEx(leg_cand.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)) > 0
    n, lab, stats, _ = cv2.connectedComponentsWithStats(leg_cand.astype(np.uint8), 8)
    legs_m = np.zeros((H, W), bool)
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_AREA] > 400:
            legs_m |= (lab == i)
    legs_m &= leg_zone & (~staff_m) & (~hair_m) & (~wings_m)
    x_split = (fl[0] + fr[0]) / 2.0
    leg_l = legs_m & (xx < x_split)
    leg_r = legs_m & (xx >= x_split)
    # if split lost everything (e.g. legs crossed), fall back on image centre
    if leg_l.sum() < 300 or leg_r.sum() < 300:
        leg_l = legs_m & (xx < 512)
        leg_r = legs_m & (xx >= 512)

    # 6) body = everything else
    body = fg & (~(staff_m | hormask | hair_m | wings_m | legs_m))

    out_dir = OUT_ROOT / view / "layers"
    out_dir.mkdir(parents=True, exist_ok=True)
    layers = {
        "wing_l": wings_m & (xx < hd[0]),
        "wing_r": wings_m & (xx >= hd[0]),
        "leg_l": leg_l,
        "leg_r": leg_r,
        "body": body,
        "hair": hair_m,
        "horns": hormask,
        "staff": staff_m,
    }
    for nm, mk in layers.items():
        rgba = np.dstack([im.astype(np.uint8), np.where(mk, 255, 0).astype(np.uint8)])
        Image.fromarray(rgba, "RGBA").save(out_dir / f"{nm}.png")
        print(f"{view:8s} {nm:7s} px={int(mk.sum())}")

    # preview: overlay of layer colours + recomposite
    cols = {"wing_l": (255, 160, 40), "wing_r": (255, 200, 40), "leg_l": (60, 160, 255), "leg_r": (60, 220, 255),
            "body": (255, 90, 200), "hair": (60, 220, 90), "horns": (255, 60, 60), "staff": (180, 120, 255)}
    vis = im.copy()
    for nm in ["body", "hair", "wing_l", "wing_r", "horns", "staff", "leg_l", "leg_r"]:
        mk = layers[nm] & False
    # draw each layer colour at 45% blend on dimmed image
    vis = im * 0.35 + 255 * 0.65
    for nm, mk in layers.items():
        vis[mk] = vis[mk] * 0.45 + np.array(cols[nm]) * 0.55
    Image.fromarray(vis.astype(np.uint8)).save(OUT_ROOT / view / "_layers_overlay.png")
    return layers, (top_y, sole_y, cx_feet, fl, fr, hd, orb_new, u, target_len, hand)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--view", default="aim_0")
    ap.add_argument("--views", default="")
    args = ap.parse_args()
    views = VIEWS if args.views == "all" else ([v.strip() for v in args.views.split(",") if v.strip()] if args.views else [args.view])
    for v in views:
        split_view(v)


if __name__ == "__main__":
    main()
