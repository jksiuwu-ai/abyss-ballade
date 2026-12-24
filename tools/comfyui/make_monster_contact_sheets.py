#!/usr/bin/env python3
"""Build per-monster 2x2 Phase E candidate contact sheets (transparent checker background)."""
from __future__ import annotations

import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

PROJECT = Path(__file__).resolve().parents[2]
CAND_DIR = PROJECT / "assets" / "monsters" / "candidates"
SHEET_DIR = PROJECT / "docs" / "renders" / "monster_redesign" / "candidates"
MANIFEST = PROJECT / "docs" / "renders" / "monster_redesign" / "candidates_manifest.json"

META = [
    ("mireling", "MIRELING", "M", "1x1", "1024x1024", (640, 640)),
    ("skitter", "SKITTER", "S", "1x1 (base 0.62)", "1024x1024", (640, 640)),
    ("sporeling", "SPORELING", "S", "1x1 (base 0.65)", "1024x1024", (640, 640)),
    ("brute", "STONEBRUTE", "L", "2x1", "1536x1024", (768, 512)),
    ("thorncast", "THORNCAST", "M", "1x1", "1024x1024", (640, 640)),
    ("gloamjelly", "GLOAMJELLY", "L", "2x1", "1536x1024", (768, 512)),
    ("motejelly", "MOTEJELLY", "S", "1x1 (base 0.58)", "1024x1024", (640, 640)),
    ("sporevent", "SPOREVENT", "XL", "3x1", "1536x1024", (768, 512)),
    ("bog_tyrant", "BOG TYRANT", "MINIBOSS", "3x2", "2048x1536", (720, 540)),
    ("thorn_oracle", "THORN ORACLE", "MINIBOSS", "4x2", "2048x1536", (720, 540)),
    ("gravemaw", "GRAVEMAW", "BOSS", "6x3", "2048x1536", (720, 540)),
]

BG = (10, 13, 32)
CHECK_A = (28, 34, 68)
CHECK_B = (38, 46, 88)
FRAME = (118, 104, 190)
TEXT = (238, 236, 248)
DIM = (150, 156, 190)
GOLD = (255, 209, 102)


def _font(size: int, bold: bool = False):
    for name in (("arialbd.ttf" if bold else "arial.ttf"), "segoeui.ttf", "msjh.ttc"):
        try:
            return ImageFont.truetype("C:/Windows/Fonts/" + name, size)
        except Exception:
            continue
    return ImageFont.load_default()


def checker(size: tuple[int, int], a=CHECK_A, b=CHECK_B, cell: int = 32) -> Image.Image:
    w, h = size
    im = Image.new("RGB", (w, h), a)
    d = ImageDraw.Draw(im)
    for y in range(0, h, cell):
        for x in range(0, w, cell):
            if ((x // cell) + (y // cell)) % 2 == 0:
                d.rectangle((x, y, min(w - 1, x + cell - 1), min(h - 1, y + cell - 1)), fill=b)
    return im


def main() -> None:
    SHEET_DIR.mkdir(parents=True, exist_ok=True)
    manifest = {}
    if MANIFEST.exists():
        try:
            manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
        except Exception:
            manifest = {}
    validation = {}
    for mid, display, cls, fp, res, cell in META:
        cw, ch = cell
        pad = 24
        top = 104
        label_h = 44
        sheet_w = pad + 2 * cw + pad + pad
        sheet_h = top + 2 * (ch + label_h + 14) + pad
        sheet = Image.new("RGB", (sheet_w, sheet_h), BG)
        d = ImageDraw.Draw(sheet)
        f_title = _font(38, True)
        f_sub = _font(20)
        f_lab = _font(24, True)
        f_small = _font(18)
        d.text((pad, 22), display, font=f_title, fill=TEXT)
        # right aligned meta
        meta_txt = f"{mid}   |   {cls}   |   footprint {fp}   |   {res}"
        tw = d.textlength(meta_txt, font=f_sub)
        d.text((sheet_w - pad - tw, 36), meta_txt, font=f_sub, fill=DIM)
        d.line((pad, 82, sheet_w - pad, 82), fill=FRAME, width=2)
        cands = []
        for n in range(1, 5):
            p = CAND_DIR / mid / f"monster_{mid}_{cls}_cand{n}.png"
            cands.append(p)
        for n, p in enumerate(cands):
            col = n % 2
            row = n // 2
            x0 = pad + col * (cw + pad)
            y0 = top + row * (ch + label_h + 14)
            # cell frame + checker
            d.rectangle((x0 - 2, y0 - 2, x0 + cw + 2, y0 + ch + 2), fill=(22, 26, 58), outline=FRAME)
            chk = checker(cell)
            ok = p.exists()
            if ok:
                im = Image.open(p).convert("RGBA")
                if im.size != (cw, ch):
                    im = im.resize((cw, ch), Image.LANCZOS)
                chk.paste(im, (0, 0), im)
            sheet.paste(chk, (x0, y0))
            # label
            cand_no = n + 1
            seed_txt = ""
            if ok:
                rec = next((c for c in manifest.get(mid, {}).get("candidates", []) if int(c.get("candidate", -1)) == cand_no), None)
                if rec:
                    seed_txt = f"  ·  seed {rec.get('seed', '')}"
                label = f"CAND {cand_no}{seed_txt}"
                d.text((x0 + 4, y0 + ch + 8), label, font=f_lab, fill=GOLD)
                d.text((x0 + cw - 4 - d.textlength("transparent PNG", font=f_small), y0 + ch + 13), "transparent PNG", font=f_small, fill=DIM)
            else:
                d.text((x0 + 4, y0 + ch + 8), f"CAND {cand_no}  ·  pending", font=f_lab, fill=DIM)
                d.text((x0 + cw // 2 - 44, y0 + ch // 2 - 12), "pending", font=f_sub, fill=DIM)
        out = SHEET_DIR / f"contact_{mid}.png"
        sheet.save(out)
        vals = []
        for n, p in enumerate(cands, 1):
            if not p.exists():
                vals.append({"candidate": n, "exists": False})
                continue
            im = Image.open(p)
            exp = tuple(int(v) for v in res.split("x"))
            rec = {"candidate": n, "exists": True, "mode": im.mode, "size": list(im.size), "size_ok": im.size == exp,
                   "alpha": im.mode == "RGBA", "bytes": p.stat().st_size}
            if im.mode == "RGBA":
                arr = np.array(im)
                op = arr[:, :, 3] > 128
                rgb = arr[:, :, :3].astype(np.int16)
                mn = rgb.min(axis=2); mx = rgb.max(axis=2)
                neutral = op & (mn >= 150) & ((mx - mn) <= 24)
                rec["opaque_pct"] = round(float(op.mean()) * 100.0, 2)
                rec["opaque_neutral_light_pct"] = round(float(neutral.sum()) / max(1, int(op.sum())) * 100.0, 2)
                rec["suspect_bg_remains"] = bool(rec["opaque_neutral_light_pct"] > 6.0)
            vals.append(rec)
        validation[mid] = vals
        print("SHEET", mid, out.relative_to(PROJECT), "have", sum(1 for v in vals if v["exists"]))
    (SHEET_DIR / "candidates_validation.json").write_text(json.dumps(validation, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
