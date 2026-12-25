#!/usr/bin/env python3
"""Refine the raw semantic layers from split_layers.py:
  1. hair cleanup: move enclosed hole pixels / adjacent hair-coloured stray strands from `body` to `hair`
  2. underlap: grow each layer's alpha a few px into the region of layers drawn in front of it
     (so hair sway / staff cast / leg swing never reveal holes) and fill the underlap pixels by
     OpenCV inpainting from the layer's own visible colours.  In the rest pose the front layers
     still cover these pixels, so the assembled image is unchanged.
Outputs `<view>/layers_refined/<part>.png` + previews.

Usage: python tools/rigby25d/refine_layers.py --views all
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_layers as sl  # noqa: E402

ORDER = ["wing_l", "wing_r", "leg_l", "leg_r", "body", "hair", "horns", "staff"]
UNDERLAP = {"wing_l": 18, "wing_r": 18, "leg_l": 46, "leg_r": 46, "body": 26, "hair": 14}


def refine_view(view: str):
    vdir = sl.OUT_ROOT / view
    ldir = vdir / "layers"
    outdir = vdir / "layers_refined"
    outdir.mkdir(parents=True, exist_ok=True)
    im = np.asarray(Image.open(sl.FINALS / f"{view}.png").convert("RGB")).astype(np.uint8)
    H, W, _ = im.shape
    masks, rgb = {}, {}
    for nm in ORDER:
        a = np.asarray(Image.open(ldir / f"{nm}.png").convert("RGBA").getchannel("A"))
        masks[nm] = a > 127
        rgb[nm] = im.copy()
    fg = np.zeros((H, W), bool)
    for nm in ORDER:
        fg |= masks[nm]
    hsv = cv2.cvtColor(im, cv2.COLOR_RGB2HSV)
    Hh, S, V = hsv[..., 0].astype(int), hsv[..., 1].astype(int), hsv[..., 2].astype(int)
    yy, xx = np.mgrid[0:H, 0:W]
    mf = json.loads(sl.MANIFEST.read_text(encoding="utf-8"))
    norm = json.loads(sl.NORM.read_text(encoding="utf-8"))[view]
    s, tx, ty = norm["scale_rst_to_canvas_px"], norm["tx"], norm["ty"]
    hd = ((mf["views"][view]["anchors_px"]["bones"]["head"]["head"][0] - tx) / s,
          (mf["views"][view]["anchors_px"]["bones"]["head"]["head"][1] - ty) / s)
    band = fg[:, int(max(0, hd[0] - 190)):int(min(W, hd[0] + 190))]
    top_y = int(np.nonzero(band)[0].min())
    sole_y = int(np.nonzero(fg)[0].max())
    body_h = sole_y - top_y

    # 1) hair cleanup: holes enclosed by hair + adjacent hair-coloured stray strands stolen from body
    hair = masks["hair"]
    filled = ndi.binary_fill_holes(hair)
    hole = filled & ~hair & masks["body"]
    haircol = (S < 24) & (V < 175) & (yy < top_y + 0.78 * body_h)
    cur = hair.copy()
    steal = np.zeros((H, W), bool)
    for _ in range(4):
        grow = cv2.dilate(cur.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        add = grow & masks["body"] & haircol & ~cur
        if not add.any():
            break
        cur |= add
        steal |= add
    move = hole | steal
    masks["hair"] |= move
    masks["body"] &= ~move
    n_hole, n_steal = int(hole.sum()), int(steal.sum())

    # 2) underlap: grow each layer into the masks of layers drawn in front, fill with inpainting
    under_info = {}
    for i, nm in enumerate(ORDER):
        band_px = UNDERLAP.get(nm, 0)
        if band_px <= 0:
            continue
        hidden = np.zeros((H, W), bool)
        for j in range(i + 1, len(ORDER)):
            hidden |= masks[ORDER[j]]
        if not hidden.any():
            continue
        cur = masks[nm].copy()
        kernel = np.ones((3, 3), np.uint8)
        out_rgb = np.zeros_like(im)
        out_rgb[masks[nm]] = im[masks[nm]]
        valid_f = masks[nm].astype(np.float32)
        for _ in range(band_px):
            grown = (cv2.dilate(cur.astype(np.uint8), kernel) > 0) & hidden & ~cur
            if not grown.any():
                break
            # colour continuation: average of known neighbours (cur) via 3x3 filter
            wsum = cv2.filter2D(valid_f, -1, np.ones((3, 3), np.float32), borderType=cv2.BORDER_CONSTANT)
            avg = np.stack([
                cv2.filter2D(np.where(cur, im[..., c], 0).astype(np.float32), -1, np.ones((3, 3), np.float32), borderType=cv2.BORDER_CONSTANT)
                for c in range(3)
            ], axis=-1) / np.maximum(wsum[..., None], 1.0)
            out_rgb[grown] = np.clip(avg[grown], 0, 255).astype(np.uint8)
            cur |= grown
            valid_f = cur.astype(np.float32)
        under = cur & ~masks[nm]
        rgb[nm] = out_rgb
        masks[nm] = cur
        under_info[nm] = int(under.sum())

    # save
    for nm in ORDER:
        rgba = np.dstack([rgb[nm], np.where(masks[nm], 255, 0).astype(np.uint8)])
        Image.fromarray(rgba, "RGBA").save(outdir / f"{nm}.png")

    # stats: rest-pose composite must equal the original frame over the foreground
    comp = np.zeros((H, W, 3), np.uint8)
    alpha = np.zeros((H, W), bool)
    for nm in ORDER:
        m = masks[nm]
        comp[m] = rgb[nm][m]
        alpha |= m
    diff = np.abs(comp.astype(int) - im.astype(int)).mean(axis=2)
    changed = float((diff[alpha] > 2).mean() * 100.0)
    # preview: underlap-only pixels coloured
    vis = np.full((H, W, 3), 245, np.uint8)
    palette = {"wing_l": (255, 150, 30), "wing_r": (255, 200, 60), "leg_l": (40, 140, 255), "leg_r": (60, 200, 255),
               "body": (230, 80, 180), "hair": (40, 190, 90), "horns": (230, 50, 50), "staff": (150, 100, 230)}
    for nm in ORDER:
        m = masks[nm]
        vis[m] = (vis[m].astype(float) * 0.25 + np.array(palette[nm]) * 0.75).astype(np.uint8)
    # mark underlap (grown) pixels with a white cross hatch
    grown_only = np.zeros((H, W), bool)
    for nm in UNDERLAP:
        a_old = np.asarray(Image.open(ldir / f"{nm}.png").convert("RGBA").getchannel("A")) > 127
        grown_only |= masks[nm] & ~a_old
    vis[grown_only] = (255, 255, 255)
    Image.fromarray(vis).save(vdir / "_layers_refined_overlay.png")
    print(f"{view:8s} hair_hole_px={n_hole} hair_steal_px={n_steal} underlap={under_info} rest_composite_changed={changed:.2f}%")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--views", default="all")
    args = ap.parse_args()
    views = sl.VIEWS if args.views == "all" else [v.strip() for v in args.views.split(",") if v.strip()]
    for v in views:
        refine_view(v)


if __name__ == "__main__":
    main()
