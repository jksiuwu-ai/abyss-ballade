#!/usr/bin/env python3
"""Build normalized 512x512 rig textures for the five in-combat aim views.

For each selected transparent direction image:
  - crop to the opaque bounding box
  - scale uniformly so every view has the same 448 px content height
  - align feet centre to x=256 and bottom of feet to y=492 on a 512x512 canvas
  - write rig_texture.png + white flash silhouette + view metadata (incl. orb centre)
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

PROJECT = Path(__file__).resolve().parents[2]
DIRS = PROJECT / "assets" / "characters" / "demon_girl" / "directions"
OUT = PROJECT / "assets" / "characters" / "demon_girl" / "parts" / "views"
VIEWS = [("aim_-65", -65), ("aim_-35", -35), ("aim_0", 0), ("aim_+35", 35), ("aim_+65", 65)]
CANVAS = 512
TARGET_H = 448
FEET_X = 256
FEET_Y = 492


def detect_orb(rgba: np.ndarray) -> tuple[float, float] | None:
    rgb = rgba.astype(np.float32)
    R, G, B, A = rgb[..., 0], rgb[..., 1], rgb[..., 2], rgb[..., 3]
    m = (A > 200) & (R > 190) & (B > 180) & (G < 180) & (R - G > 40) & (B - G > 25)
    h, w = m.shape
    m[: int(0.10 * h), :] = False
    m[int(0.72 * h) :, :] = False
    lab, n = ndimage.label(m)
    if n == 0:
        return None
    areas = ndimage.sum(m, lab, index=np.arange(1, n + 1))
    idx = int(np.argmax(areas)) + 1
    oy, ox = np.where(lab == idx)
    return float(ox.mean()), float(oy.mean())


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    manifest = {"canvas": [CANVAS, CANVAS], "target_height": TARGET_H, "feet_anchor": [FEET_X, FEET_Y],
                "views": {}}
    for view, key_deg in VIEWS:
        src = DIRS / f"{view}.png"
        im = Image.open(src).convert("RGBA")
        rgba = np.array(im)
        alpha = rgba[..., 3]
        ys, xs = np.where(alpha > 24)
        x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
        w, h = x1 - x0 + 1, y1 - y0 + 1
        band_top = y1 - int(h * 0.05)
        bys, bxs = np.where(alpha[band_top : y1 + 1, :] > 64)
        feet_x = float(np.median(bxs))
        scale = TARGET_H / float(h)
        new_w = int(round(w * scale))
        new_h = TARGET_H
        crop = im.crop((x0, y0, x1 + 1, y1 + 1)).resize((new_w, new_h), Image.LANCZOS)
        paste_x = int(round(FEET_X - (feet_x - x0) * scale))
        paste_y = FEET_Y - new_h + 1
        canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
        canvas.alpha_composite(crop, (paste_x, paste_y))
        # keep only pixels inside canvas
        vdir = OUT / view
        vdir.mkdir(parents=True, exist_ok=True)
        canvas.save(vdir / "rig_texture.png")
        carr = np.array(canvas)
        flash = np.zeros_like(carr)
        flash[..., 0:3] = 255
        flash[..., 3] = np.clip(carr[..., 3].astype(np.float32) * 0.90, 0, 255).astype(np.uint8)
        Image.fromarray(flash, "RGBA").save(vdir / "flash_texture.png")
        orb = detect_orb(rgba)
        orb_new = None
        if orb is not None:
            orb_new = [round(orb[0] * scale - x0 * scale + paste_x, 1), round(orb[1] * scale - y0 * scale + paste_y, 1)]
        manifest["views"][view] = {
            "dir": view,
            "key_angle_deg": key_deg,
            "source": str(src.relative_to(PROJECT)).replace("\\", "/"),
            "source_bbox": [x0, y0, x1, y1],
            "source_feet_x": round(feet_x, 1),
            "scale": round(scale, 6),
            "paste_xy": [paste_x, paste_y],
            "rig_texture": str((vdir / "rig_texture.png").relative_to(PROJECT)).replace("\\", "/"),
            "flash_texture": str((vdir / "flash_texture.png").relative_to(PROJECT)).replace("\\", "/"),
            "orb_center": orb_new,
            "content_box": [paste_x, paste_y, paste_x + new_w - 1, paste_y + new_h - 1],
        }
        print(view, "bbox", (x0, y0, x1, y1), "paste", (paste_x, paste_y), "size", (new_w, new_h), "orb", orb_new)
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("wrote", OUT / "manifest.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
