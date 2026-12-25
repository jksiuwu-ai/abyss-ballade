#!/usr/bin/env python3
"""Prepare isolated layer guide images (cropped square, white background, 1024px) for per-layer
Qwen restyle tests / production.  Reads build/rig25d/templates/<view>/layers/<part>.png and writes
build/rig25d/layer_guides/<view>/<part>.png plus crop metadata (crop.json) so the redrawn layer can be
mapped back to the 2048 template canvas.

Usage:
  python tools/rig25d/prepare_layer_guides.py --view aim_0 --parts Hair,Dress,Staff,Wings,Sleeves,Body,Legs,Boots,Head,Horns --size 1024
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[2]


def crop_square_white(im: Image.Image, size: int, margin_frac: float = 0.10):
    """Crop RGBA image to content bbox + margin, composite on white, resize to size x size square."""
    alpha = im.getchannel("A")
    bbox = alpha.point(lambda v: 255 if v > 8 else 0).getbbox()
    if bbox is None:
        return None, None
    x0, y0, x1, y1 = bbox
    w, h = x1 - x0, y1 - y0
    side = int(round(max(w, h) * (1.0 + 2.0 * margin_frac)))
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    canvas = Image.new("RGBA", (side, side), (255, 255, 255, 0))
    # white background in the crop region
    bg = Image.new("RGBA", (side, side), (255, 255, 255, 255))
    ox = int(round(side / 2.0 - cx))
    oy = int(round(side / 2.0 - cy))
    bg.alpha_composite(im, (ox, oy))
    out = bg.convert("RGB").resize((size, size), Image.LANCZOS)
    meta = {
        "source_bbox_px": [int(x0), int(y0), int(x1), int(y1)],
        "square_side_src_px": int(side),
        "origin_in_template_px": [int(cx - side / 2.0), int(cy - side / 2.0)],
        "guide_size": size,
        "scale_src_per_guide_px": side / float(size),
    }
    return out, meta


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--view", default="aim_0")
    ap.add_argument("--parts", default="Hair,Dress,Staff,Wings,Sleeves,Body,Legs,Boots,Head,Horns,Staff_shaft,Staff_orb,Staff_gem")
    ap.add_argument("--size", type=int, default=1024)
    ap.add_argument("--templates", default=str(REPO / "build" / "rig25d" / "templates"))
    ap.add_argument("--out", default=str(REPO / "build" / "rig25d" / "layer_guides"))
    args = ap.parse_args()
    src_dir = Path(args.templates) / args.view / "layers"
    out_dir = Path(args.out) / args.view
    out_dir.mkdir(parents=True, exist_ok=True)
    meta_all = {}
    for part in [p.strip() for p in args.parts.split(",") if p.strip()]:
        sp = src_dir / f"{part}.png"
        if not sp.exists():
            print("MISSING", sp)
            continue
        im = Image.open(sp).convert("RGBA")
        out, meta = crop_square_white(im, args.size)
        if out is None:
            print("EMPTY", sp)
            continue
        out.save(out_dir / f"{part}_guide.png")
        meta_all[part] = meta
        print("GUIDE", args.view, part, meta["source_bbox_px"], "side", meta["square_side_src_px"])
    (out_dir / "crop.json").write_text(json.dumps(meta_all, indent=2), encoding="utf-8")
    print("WROTE", out_dir / "crop.json")


if __name__ == "__main__":
    main()
