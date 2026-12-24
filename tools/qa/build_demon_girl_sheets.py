#!/usr/bin/env python3
"""Build contact sheets for the demon-girl direction candidates and selected views."""
from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

PROJECT = Path(__file__).resolve().parents[2]
ROOT = PROJECT / "assets" / "characters" / "demon_girl"
CAND = ROOT / "directions" / "candidates"
DIRS = ROOT / "directions"
DIR_ORDER = ["aim_-65", "aim_-35", "aim_0", "aim_+35", "aim_+65", "front"]

BG = (18, 14, 26)
PANEL = (32, 26, 44)
TEXT = (238, 230, 250)
ACCENT = (196, 107, 255)
MUTED = (170, 160, 188)


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = [
        r"C:\Windows\Fonts\bahnschrift.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
    ]
    for c in candidates:
        if Path(c).exists():
            try:
                return ImageFont.truetype(c, size)
            except Exception:
                pass
    return ImageFont.load_default()


def fit_image(path: Path, w: int, h: int) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    im.thumbnail((w, h), Image.LANCZOS)
    canvas = Image.new("RGBA", (w, h), (245, 243, 239, 255))
    canvas.alpha_composite(im, ((w - im.width) // 2, (h - im.height) // 2))
    return canvas.convert("RGB")


def build_candidate_sheets() -> list[Path]:
    out_dir = CAND / "_sheets"
    out_dir.mkdir(parents=True, exist_ok=True)
    produced = []
    for d in ["front", "aim_-65", "aim_-35", "aim_+35", "aim_+65"]:
        files = sorted((CAND / d).glob("cand*_seed*.png"))
        if not files:
            continue
        cell_w, cell_h = 340, 510
        label_h = 42
        margin = 14
        cols = 3
        rows = (len(files) + cols - 1) // cols
        header = 62
        sheet_w = cols * cell_w + (cols + 1) * margin
        sheet_h = header + rows * (cell_h + label_h) + (rows + 1) * margin
        sheet = Image.new("RGB", (sheet_w, sheet_h), BG)
        draw = ImageDraw.Draw(sheet)
        draw.text((margin, 10), f"{d}  ·  candidates ({len(files)})", font=font(28, True), fill=TEXT)
        for i, f in enumerate(files):
            r, c = divmod(i, cols)
            x = margin + c * (cell_w + margin)
            y = header + margin // 2 + r * (cell_h + label_h + margin)
            draw.rectangle([x - 2, y - 2, x + cell_w + 2, y + label_h + cell_h + 2], fill=PANEL)
            img = fit_image(f, cell_w, cell_h)
            sheet.paste(img, (x, y + label_h))
            label = f.stem.replace("cand", "c").replace("_seed", " s")
            draw.text((x + 8, y + 8), label, font=font(19, True), fill=ACCENT)
            draw.text((x + cell_w - 58, y + 10), f"{i + 1}/{len(files)}", font=font(15), fill=MUTED)
        out = out_dir / f"{d}_candidates.png"
        sheet.save(out, "PNG")
        produced.append(out)
        print("wrote", out)
    return produced


def build_contact_sheet(selected_dir: Path, out_path: Path, cols: int = 6) -> Path | None:
    names = {"aim_-65": "aim_-65.png", "aim_-35": "aim_-35.png", "aim_0": "aim_0.png", "aim_+35": "aim_+35.png", "aim_+65": "aim_+65.png", "front": "front.png"}
    labels = {
        "aim_-65": "aim_-65  (upper-left / back + right side)",
        "aim_-35": "aim_-35  (upper-left-front)",
        "aim_0": "aim_0  (original reference / back)",
        "aim_+35": "aim_+35  (upper-right-front)",
        "aim_+65": "aim_+65  (upper-right / back + left side)",
        "front": "front  (face / outfit reference)",
    }
    files = []
    for d in DIR_ORDER:
        p = selected_dir / names[d]
        if not p.exists():
            print("missing for contact sheet:", p)
            return None
        files.append((d, p))
    cell_w, cell_h = 430, 645
    label_h = 62
    margin = 18
    header = 72
    grid_cols = cols if cols < 6 else 6
    rows = (len(files) + grid_cols - 1) // grid_cols
    sheet_w = grid_cols * cell_w + (grid_cols + 1) * margin
    sheet_h = header + rows * (cell_h + label_h) + (rows + 1) * margin + 18
    sheet = Image.new("RGB", (sheet_w, sheet_h), BG)
    draw = ImageDraw.Draw(sheet)
    draw.text((margin, 16), "VESPER · 2D cutout direction contact sheet", font=font(36, True), fill=TEXT)
    draw.text((sheet_w - 360, 24), "ABYSS BALLADE · Phase B", font=font(20), fill=MUTED)
    for i, (d, p) in enumerate(files):
        r, c = divmod(i, grid_cols)
        x = margin + c * (cell_w + margin)
        y = header + margin + r * (cell_h + label_h + margin)
        draw.rectangle([x - 2, y - 2, x + cell_w + 2, y + cell_h + label_h + 2], fill=PANEL)
        img = fit_image(p, cell_w, cell_h)
        sheet.paste(img, (x, y))
        short = labels[d].split("  (")[0]
        sub = labels[d].split("  (")[1].rstrip(")")
        draw.text((x + 12, y + cell_h + 7), short, font=font(26, True), fill=ACCENT)
        draw.text((x + 12, y + cell_h + 36), sub, font=font(18), fill=MUTED)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, "PNG")
    print("wrote", out_path)
    return out_path


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--candidates", action="store_true")
    ap.add_argument("--contact", action="store_true")
    ap.add_argument("--selected-dir", default=str(DIRS))
    ap.add_argument("--contact-out", default=str(DIRS / "contact_sheet.png"))
    args = ap.parse_args()
    if not (args.candidates or args.contact):
        args.candidates = True
        args.contact = True
    if args.candidates:
        build_candidate_sheets()
    if args.contact:
        build_contact_sheet(Path(args.selected_dir), Path(args.contact_out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
