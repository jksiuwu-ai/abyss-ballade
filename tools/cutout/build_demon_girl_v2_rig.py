#!/usr/bin/env python3
"""Build runtime rig assets (v2) from the six-panel turnaround sheet cells.

Input:
  assets/characters/demon_girl/turnaround_v2/cells_rgba/{aim_-72,aim_-40,aim_0,aim_+40,aim_+72,front}.png
Outputs under assets/characters/demon_girl/parts/views/:
  <view>/body_texture.png   full character with the two legs erased below the skirt hem
  <view>/leg_left_texture.png / leg_right_texture.png   rigid cutout legs (extended up under skirt)
  <view>/flash_texture.png  white full-silhouette hit flash (body + legs)
  manifest.json             key angles, pivots, orb centre, texture paths
Also produces normalized preview grids for inspection.
"""
from __future__ import annotations

import json
import math
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

PROJECT = Path(__file__).resolve().parents[2]
TURN = PROJECT / "assets" / "characters" / "demon_girl" / "turnaround_v2"
RGBA = TURN / "cells_rgba"
OUT = PROJECT / "assets" / "characters" / "demon_girl" / "parts" / "views"
NORM = TURN / "normalized"

VIEWS = [("aim_-72", -72.0), ("aim_-40", -40.0), ("aim_0", 0.0), ("aim_+40", 40.0), ("aim_+72", 72.0)]
ALL_NAMES = ["aim_-72", "aim_-40", "aim_0", "aim_+40", "aim_+72", "front"]
CANVAS = 512
TARGET_H = 448
FEET_X = 256.0
FEET_Y = 492.0

# Leg cutout parameters in normalized 512x512 view space (feet centre x=256, bottom y=492).
# Each leg keeps the real leg pixels between x0..split-1 (left) and split..x1 (right); hanging
# cross charms / skirt tails / staff lie outside these ranges and stay attached to the body.
LEG_PARAMS = {
    "aim_-72": {"x0": 222, "split": 259, "x1": 296},
    "aim_-40": {"x0": 222, "split": 259, "x1": 296},
    "aim_0":   {"x0": 212, "split": 251, "x1": 287},
    "aim_+40": {"x0": 212, "split": 249, "x1": 286},
    "aim_+72": {"x0": 212, "split": 249, "x1": 286},
}
LEG_TOP_INSET = {
    "aim_-72": {"l": 6, "r": 0}, "aim_-40": {"l": 6, "r": 0}, "aim_0": {"l": 0, "r": 0},
    "aim_+40": {"l": 0, "r": 6}, "aim_+72": {"l": 0, "r": 6},
}
LEG_BODY_ERASE_Y = 348      # body keeps skirt/thigh above; legs show below this line
LEG_MASK_TOP_Y = 338        # leg layers keep source pixels from here downward
LEG_EXT_TOP_Y = 304
LEG_PIVOT_Y = 335.0


def detect_orb(rgba: np.ndarray) -> tuple[float, float] | None:
    rgb = rgba.astype(np.float32)
    R, G, B, A = rgb[..., 0], rgb[..., 1], rgb[..., 2], rgb[..., 3]
    m = (A > 200) & (R > 180) & (B > 170) & (R - G > 35) & (B - G > 20)
    h, w = m.shape
    m[: int(0.08 * h), :] = False
    m[int(0.65 * h) :, :] = False
    lab, n = ndimage.label(m)
    if n == 0:
        return None
    areas = ndimage.sum(m, lab, index=np.arange(1, n + 1))
    idx = int(np.argmax(areas)) + 1
    oy, ox = np.where(lab == idx)
    return float(ox.mean()), float(oy.mean())


def normalize_cell(name: str) -> tuple[Image.Image, dict]:
    im = Image.open(RGBA / f"{name}.png").convert("RGBA")
    arr = np.array(im)
    alpha = arr[..., 3]
    ys, xs = np.where(alpha > 24)
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
    w, h = x1 - x0 + 1, y1 - y0 + 1
    band_top = y1 - int(h * 0.05)
    bys, bxs = np.where(alpha[band_top : y1 + 1, :] > 64)
    feet_x = float(np.median(bxs))
    scale = TARGET_H / float(h)
    new_w = int(round(w * scale))
    crop = im.crop((x0, y0, x1 + 1, y1 + 1)).resize((new_w, TARGET_H), Image.LANCZOS)
    px = int(round(FEET_X - (feet_x - x0) * scale))
    py = int(round(FEET_Y - TARGET_H + 1))
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.alpha_composite(crop, (px, py))
    meta = {
        "source": f"assets/characters/demon_girl/turnaround_v2/cells_rgba/{name}.png",
        "source_bbox": [x0, y0, x1, y1],
        "source_feet_x": round(feet_x, 1),
        "scale": round(scale, 6),
        "paste_xy": [px, py],
        "content_box": [px, py, px + new_w - 1, py + TARGET_H - 1],
    }
    return canvas, meta


def build_legs_and_body(canvas: Image.Image, name: str) -> tuple[Image.Image, Image.Image, Image.Image, dict]:
    full = np.array(canvas)
    alpha = full[..., 3]
    p = LEG_PARAMS[name]
    x0, split_x, x1 = int(p["x0"]), int(p["split"]), int(p["x1"])
    yy, xx = np.mgrid[0:CANVAS, 0:CANVAS]

    # Leg layers: source pixels from LEG_MASK_TOP_Y down, split into left/right by split_x.
    def make_leg(is_left: bool) -> tuple[np.ndarray, tuple[float, float]]:
        ins = LEG_TOP_INSET[name]
        top_band = yy < 356
        if is_left:
            x_ok = (xx >= x0) & (xx < split_x)
            x_ok_top = (xx >= x0 + int(ins["l"])) & (xx < split_x)
        else:
            x_ok = (xx >= split_x) & (xx <= x1)
            x_ok_top = (xx >= split_x) & (xx <= x1 - int(ins["r"]))
        region = ((x_ok & ~top_band) | (x_ok_top & top_band)) & (yy >= LEG_MASK_TOP_Y)
        leg = np.zeros_like(full)
        leg[region] = full[region]
        # Find a clean source row with leg pixels (below hem) for the hidden extension.
        src_y = LEG_BODY_ERASE_Y + 4
        cols = np.where((alpha[src_y] > 40) & (region[src_y]))[0]
        if len(cols) < 3:
            for sy in range(LEG_BODY_ERASE_Y, LEG_BODY_ERASE_Y + 30):
                cols = np.where((alpha[sy] > 40) & (region[sy]))[0]
                if len(cols) >= 3:
                    src_y = sy
                    break
        # Extension upward under the skirt: repeat the clean row, slightly darker.
        if len(cols) >= 2:
            row_pixels = full[src_y, cols].astype(np.float32)
            for y in range(LEG_EXT_TOP_Y, LEG_MASK_TOP_Y):
                fade = 0.90 + 0.08 * ((y - LEG_EXT_TOP_Y) / max(1, LEG_MASK_TOP_Y - LEG_EXT_TOP_Y))
                leg[y, cols, 0:3] = np.clip(row_pixels[:, 0:3] * fade, 0, 255).astype(np.uint8)
                leg[y, cols, 3] = 255
        # Pivot x: median x of visible leg pixels in the upper stocking band.
        band = leg[LEG_BODY_ERASE_Y : LEG_BODY_ERASE_Y + 14, :, 3] > 40
        bys, bxs = np.where(band)
        px = float(np.median(bxs)) if len(bxs) else (x0 + split_x) / 2.0
        return leg, (round(px, 1), LEG_PIVOT_Y)

    leg_l, piv_l = make_leg(True)
    leg_r, piv_r = make_leg(False)

    # Body: original character minus the leg zone below the hem.
    body = full.copy()
    erase = (xx >= x0) & (xx <= x1) & (yy >= LEG_BODY_ERASE_Y)
    body[erase, 3] = 0

    # Flash silhouette = full character (body + legs).
    flash = np.zeros_like(full)
    flash[..., 0:3] = 255
    flash[..., 3] = np.clip(alpha.astype(np.float32) * 0.90, 0, 255).astype(np.uint8)
    info = {"leg_split_x": split_x, "leg_left_pivot": [piv_l[0], piv_l[1]], "leg_right_pivot": [piv_r[0], piv_r[1]],
            "leg_erase": {"x0": x0, "x1": x1, "body_y0": LEG_BODY_ERASE_Y, "mask_top_y": LEG_MASK_TOP_Y, "ext_top_y": LEG_EXT_TOP_Y}}
    return Image.fromarray(body, "RGBA"), Image.fromarray(leg_l, "RGBA"), Image.fromarray(leg_r, "RGBA"), flash_img(flash), info


def flash_img(arr: np.ndarray) -> Image.Image:
    return Image.fromarray(arr, "RGBA")


def build_preview(views_data: dict) -> None:
    """Diagnostic sheet: columns=views, rows=body / leg_left / leg_right / rest composite."""
    W, H = 256, 256
    sh = Image.new("RGB", (W * 5, (H + 20) * 4), (22, 18, 34))
    dr = ImageDraw.Draw(sh)
    f = ImageFont.truetype(r"C:\Windows\Fonts\consola.ttf", 14)
    rows = ["body", "leg_left", "leg_right", "rebuilt"]
    for c, (name, _) in enumerate(VIEWS):
        d = views_data[name]
        body = d["body"]; ll = d["leg_left"]; rr = d["leg_right"]
        rebuilt = Image.new("RGBA", (512, 512), (0, 0, 0, 0)); rebuilt.alpha_composite(rr); rebuilt.alpha_composite(ll); rebuilt.alpha_composite(body)
        for r, im in enumerate([body, ll, rr, rebuilt]):
            bg = Image.new("RGBA", (512, 512), (72, 62, 98, 255)); bg.alpha_composite(im)
            thumb = bg.convert("RGB").resize((W, H), Image.LANCZOS)
            x = c * W; y = r * (H + 20); sh.paste(thumb, (x, y + 20))
            if c == 0:
                dr.text((4, y + 3), rows[r], fill=(235, 220, 255), font=f)
            if r == 0:
                dr.text((x + 6, y + 3), name, fill=(255, 210, 255), font=f)
    out = NORM / "_v2_parts_preview.png"
    sh.save(out)
    print("preview", out)


def main() -> int:
    NORM.mkdir(parents=True, exist_ok=True)
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    manifest = {"schema": "abyss_ballade.cutout_views.v2", "canvas": [CANVAS, CANVAS], "target_height": TARGET_H,
                "feet_anchor": [FEET_X, FEET_Y], "bin_keys_deg": [-72.0, -40.0, 0.0, 40.0, 72.0], "views": {},
                "front_reference": "assets/characters/demon_girl/turnaround_v2/normalized/front.png"}
    previews = {}
    for name in ALL_NAMES:
        canvas, meta = normalize_cell(name)
        canvas.save(NORM / f"{name}.png")
        if name == "front":
            print("normalized front reference")
            continue
        body, leg_l, leg_r, flash, info = build_legs_and_body(canvas, name)
        orb = detect_orb(np.array(canvas))
        vdir = OUT / name
        vdir.mkdir(parents=True, exist_ok=True)
        rel = lambda p: str(p.relative_to(PROJECT)).replace("\\", "/")
        body.save(vdir / "body_texture.png")
        leg_l.save(vdir / "leg_left_texture.png")
        leg_r.save(vdir / "leg_right_texture.png")
        flash.save(vdir / "flash_texture.png")
        key = dict(VIEWS)[name]
        manifest["views"][name] = {
            "dir": name, "key_angle_deg": key, **meta, **info,
            "orb_center": [round(orb[0], 1), round(orb[1], 1)] if orb else [384.0, 210.0],
            "body_texture": rel(vdir / "body_texture.png"),
            "leg_left_texture": rel(vdir / "leg_left_texture.png"),
            "leg_right_texture": rel(vdir / "leg_right_texture.png"),
            "flash_texture": rel(vdir / "flash_texture.png"),
        }
        previews[name] = {"body": body, "leg_left": leg_l, "leg_right": leg_r}
        print(name, "orb", manifest["views"][name]["orb_center"], "pivots", info["leg_left_pivot"], info["leg_right_pivot"], "split", info["leg_split_x"])
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    build_preview(previews)
    print("wrote", OUT / "manifest.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
