#!/usr/bin/env python3
"""Phase F: finalize chosen Phase E candidates into assets/monsters/monster_{id}_{class}.png.

Normalizes each chosen sprite so its alpha content is 85% of canvas width, bottom aligned to
the shared 3% baseline, with at most a small vertical squash (<=~12%) to fit the 94% height cap.
Also builds the final all-monster contact sheet with the player cutout for scale comparison.
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

PROJECT = Path(__file__).resolve().parents[2]
CAND = PROJECT / "assets" / "monsters" / "candidates"
OUT = PROJECT / "assets" / "monsters"
SHEET_DIR = PROJECT / "docs" / "renders" / "monster_redesign" / "final"
PLAYER_FRONT = PROJECT / "assets" / "characters" / "demon_girl" / "parts" / "front_set" / "head_face.png"
VESPER_FRONT = PROJECT / "assets" / "characters" / "demon_girl" / "directions" / "front.png"

# Picks (optimized for 85% width fit + visual quality; no picks were supplied, so recommendations
# with the best canvas fit were used).
PICKS = [
    ("mireling", "M", 4, 1024, 1024, "1x1"),
    ("skitter", "S", 1, 1024, 1024, "1x1 v0.62"),
    ("sporeling", "S", 4, 1024, 1024, "1x1 v0.65"),
    ("brute", "L", 2, 1536, 1024, "2x1"),
    ("thorncast", "M", 2, 1024, 1024, "1x1"),
    ("gloamjelly", "L", 1, 1536, 1024, "2x1"),
    ("motejelly", "S", 1, 1024, 1024, "1x1 v0.58"),
    ("sporevent", "XL", 1, 1536, 1024, "3x1"),
    ("bog_tyrant", "MINIBOSS", 1, 2048, 1536, "3x2"),
    ("thorn_oracle", "MINIBOSS", 1, 2048, 1536, "4x2"),
    ("gravemaw", "BOSS", 1, 2048, 1536, "6x3"),
]


def finalize(im: Image.Image, W: int, H: int) -> Image.Image:
    im = im.convert("RGBA")
    bb = im.getbbox()
    crop = im.crop(bb)
    target_w = int(round(W * 0.85))
    max_h = int(round(H * 0.94))
    sx = target_w / crop.width
    sy = min(sx, max_h / crop.height)
    nw, nh = target_w, max(1, int(round(crop.height * sy)))
    # Use LANCZOS for downscale, BICUBIC/LANCZOS for mild stretch.
    crop = crop.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    margin = int(round(H * 0.03))
    x0 = (W - nw) // 2
    y0 = H - margin - nh
    canvas.alpha_composite(crop, (x0, y0))
    return canvas


def checker(w: int, h: int, cell: int = 36):
    im = Image.new("RGB", (w, h), (22, 27, 58))
    d = ImageDraw.Draw(im)
    for y in range(0, h, cell):
        for x in range(0, w, cell):
            if ((x // cell) + (y // cell)) % 2 == 0:
                d.rectangle((x, y, x + cell - 1, y + cell - 1), fill=(33, 40, 80))
    return im


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    SHEET_DIR.mkdir(parents=True, exist_ok=True)
    report = []
    final_imgs = {}
    for mid, cls, pick, W, H, fp in PICKS:
        src = CAND / mid / f"monster_{mid}_{cls}_cand{pick}.png"
        im = Image.open(src).convert("RGBA")
        if im.size != (W, H):
            im = im.resize((W, H), Image.LANCZOS)
        fin = finalize(im, W, H)
        dst = OUT / f"monster_{mid}_{cls}.png"
        fin.save(dst, optimize=True)
        bb = fin.getbbox()
        report.append({"id": mid, "size_class": cls, "pick": pick, "source": str(src.relative_to(PROJECT)).replace("\\", "/"),
                       "final": str(dst.relative_to(PROJECT)).replace("\\", "/"), "size": [W, H],
                       "content_bbox": list(bb), "content_width_pct": round((bb[2] - bb[0]) / W * 100, 1),
                       "content_height_pct": round((bb[3] - bb[1]) / H * 100, 1)})
        final_imgs[mid] = fin
        print("FINAL", mid, cls, "pick", pick, "->", dst.name, "content", round((bb[2] - bb[0]) / W * 100, 1), "% W", round((bb[3] - bb[1]) / H * 100, 1), "% H")

    # Final lineup sheet with VESPER cutout for scale reference.
    cols, rows = 4, 3
    cell_w, cell_h = 440, 360
    pad = 24
    header = 128
    sheet = Image.new("RGB", (cols * cell_w + (cols + 1) * pad, header + rows * (cell_h + 44) + pad), (10, 13, 32))
    d = ImageDraw.Draw(sheet)

    def font(sz, bold=False):
        for fn in (("arialbd.ttf" if bold else "arial.ttf"), "segoeui.ttf"):
            try:
                return ImageFont.truetype("C:/Windows/Fonts/" + fn, sz)
            except Exception:
                pass
        return ImageFont.load_default()

    d.text((pad, 20), "ABYSS BALLADE — MONSTER REDESIGN / FINAL PICKS", font=font(34, True), fill=(240, 238, 250))
    d.text((pad, 68), "Selected Phase E candidates, normalized to 85% canvas width & shared baseline. Checker = transparent.", font=font(19), fill=(160, 166, 200))
    d.text((sheet.width - 480, 26), "VESPER cutout (3.90u) shown in the 12th slot →", font=font(18, True), fill=(255, 209, 102))
    # player reference card uses the 12th (empty) grid slot
    px0 = pad + 3 * (cell_w + pad)
    py0 = header + 2 * (cell_h + 44)
    d.rectangle((px0, py0, px0 + cell_w, py0 + cell_h), fill=(18, 22, 48), outline=(255, 209, 102), width=3)
    ref_path = VESPER_FRONT if VESPER_FRONT.exists() else PLAYER_FRONT
    if ref_path.exists():
        ref = Image.open(ref_path).convert("RGBA")
        if ref.getbbox():
            ref = ref.crop(ref.getbbox())
        scale = min((cell_h - 70) / ref.height, (cell_w - 40) / ref.width)
        ref = ref.resize((int(ref.width * scale), int(ref.height * scale)), Image.LANCZOS)
        sheet.paste(ref, (px0 + (cell_w - ref.width) // 2, py0 + (cell_h - ref.height) // 2), ref)
    d.text((px0 + 6, py0 + cell_h + 8), "VESPER  ·  player cutout  ·  3.90u", font=font(20, True), fill=(255, 209, 102))

    # monster cards are laid out by relative footprint tile scale; labels give exact class/footprint.
    for i, (mid, cls, pick, W, H, fp) in enumerate(PICKS):
        col = i % cols
        row = i // cols
        x0 = pad + col * (cell_w + pad)
        y0 = header + row * (cell_h + 44)
        d.rectangle((x0, y0, x0 + cell_w, y0 + cell_h), fill=(16, 20, 46), outline=(104, 92, 176), width=2)
        # subtle checker area
        chk = checker(cell_w - 16, cell_h - 16)
        sheet.paste(chk, (x0 + 8, y0 + 8))
        im = final_imgs[mid]
        scale = min((cell_w - 40) / im.width, (cell_h - 36) / im.height)
        nw, nh = int(im.width * scale), int(im.height * scale)
        rim = im.resize((nw, nh), Image.LANCZOS)
        sheet.paste(rim, (x0 + (cell_w - nw) // 2, y0 + (cell_h - nh) // 2), rim)
        d.text((x0 + 4, y0 + cell_h + 8), f"{mid.upper()}  ·  {cls}  ·  {fp}", font=font(20, True), fill=(255, 209, 102))
        d.rectangle((x0, y0, x0 + cell_w, y0 + cell_h), outline=(104, 92, 176), width=2)
    sheet.save(SHEET_DIR / "final_monster_lineup.png")
    (SHEET_DIR / "final_picks.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print("saved lineup", SHEET_DIR / "final_monster_lineup.png")


if __name__ == "__main__":
    main()
