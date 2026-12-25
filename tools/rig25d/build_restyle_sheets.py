#!/usr/bin/env python3
"""Collect Qwen restyle results into comparison sheets and archive them under docs/renders.

Usage:
  python tools/rig25d/build_restyle_sheets.py --restyle build/rig25d/restyle_v2 --layers build/rig25d/restyle_layers \
      --out docs/renders/demon_girl/rig25d/restyle
"""
from __future__ import annotations

import argparse
import shutil
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[2]
VIEWS = ["aim_m72", "aim_m48", "aim_m24", "aim_0", "aim_p24", "aim_p48", "aim_p72"]


def font(size: int):
    for fp in (r"C:\Windows\Fonts\consola.ttf", r"C:\Windows\Fonts\arial.ttf"):
        if Path(fp).exists():
            return ImageFont.truetype(fp, size)
    return ImageFont.load_default()


def grid(items, out_path: Path, cols: int, cell_w: int, pad: int = 24, bg=(236, 233, 244)):
    """items: list of (label, PIL.Image RGB or None)."""
    valid = [(l, im) for l, im in items if im is not None]
    if not valid:
        print("no items for", out_path)
        return
    ratio = valid[0][1].height / valid[0][1].width
    cell_h = int(round(cell_w * ratio))
    rows = (len(items) + cols - 1) // cols
    sh = Image.new("RGB", (cols * cell_w, rows * (cell_h + pad)), (22, 18, 32))
    dr = ImageDraw.Draw(sh)
    f = font(max(12, cell_w // 26))
    for i, (lb, im) in enumerate(items):
        x = (i % cols) * cell_w
        y = (i // cols) * (cell_h + pad)
        if im is not None:
            sh.paste(im.convert("RGB").resize((cell_w, cell_h), Image.LANCZOS), (x, y + pad))
        dr.text((x + 6, y + 3), lb, fill=(238, 228, 255), font=f)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sh.save(out_path)
    print("SHEET", out_path, sh.size)


def load_rgb(p: Path):
    if not p.exists():
        return None
    return Image.open(p).convert("RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--restyle", default=str(REPO / "build" / "rig25d" / "restyle_v2"))
    ap.add_argument("--templates", default=str(REPO / "build" / "rig25d" / "templates"))
    ap.add_argument("--layer-guides", default=str(REPO / "build" / "rig25d" / "layer_guides" / "aim_0"))
    ap.add_argument("--layers", default=str(REPO / "build" / "rig25d" / "restyle_layers"))
    ap.add_argument("--cells", default=str(REPO / "assets" / "characters" / "demon_girl" / "turnaround_3d_ref" / "cells"))
    ap.add_argument("--out", default=str(REPO / "docs" / "renders" / "demon_girl" / "rig25d" / "restyle"))
    ap.add_argument("--finals", default=str(REPO / "build" / "rig25d" / "restyle_final"))
    ap.add_argument("--seed", default="101")
    args = ap.parse_args()
    restyle = Path(args.restyle)
    tpl = Path(args.templates)
    lg = Path(args.layer_guides)
    ly = Path(args.layers)
    cells = Path(args.cells)
    finals = Path(args.finals)
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    seed = args.seed

    # 1) 7-direction results grid (use seed first, fallback to any available seed)
    res = {}
    for v in VIEWS:
        p = finals / f"{v}.png"
        if not p.exists():
            p = restyle / f"{v}_s{seed}.png"
            if not p.exists():
                cands = sorted(restyle.glob(f"{v}_s*.png"))
                p = cands[0] if cands else p
        res[v] = p
        if p.exists():
            shutil.copyfile(p, out / f"v2_{p.name}")
    grid([(f"{v}  ({res[v].stem})", load_rgb(res[v])) for v in VIEWS], out / "sheet_restyle_7dir_results.png", 4, 460)
    if all(res[v].exists() and res[v].parent == finals for v in VIEWS):
        grid([(f"{v}  FINAL", load_rgb(res[v])) for v in VIEWS], out / "sheet_restyle_7dir_final.png", 4, 460)

    # 2) guide vs restyle pairs (7 cols, two rows)
    items = []
    for v in VIEWS:
        items.append((f"guide {v}", load_rgb(tpl / v / "preview_flat_lineart.png")))
    for v in VIEWS:
        items.append((f"restyle {v}", load_rgb(res[v])))
    grid(items, out / "sheet_restyle_7dir_pairs.png", 7, 300)

    # 3) layer tests: guide | restyle | reference cell
    layer_names = [("layer_hair", "Hair"), ("layer_dress", "Dress"), ("layer_staff", "Staff")]
    items = []
    for lv, part in layer_names:
        items.append((f"guide {part}", load_rgb(lg / f"{part}_guide.png")))
    for lv, part in layer_names:
        p = ly / f"{lv}_s{seed}.png"
        if not p.exists():
            cands = sorted(ly.glob(f"{lv}_s*.png"))
            p = cands[0] if cands else p
        if p.exists():
            shutil.copyfile(p, out / f"{p.name}")
        items.append((f"restyle {part} ({p.stem})", load_rgb(p)))
    for lv, part in layer_names:
        items.append((f"reference cell aim_0", load_rgb(cells / "aim_0.png")))
    grid(items, out / "sheet_layer_restyles.png", 3, 520)


if __name__ == "__main__":
    main()
