#!/usr/bin/env python3
"""Pack the baked Rigby2D frame PNGs (512x512 RGBA, 5 views x 4 clips) into 256px-tile
atlas sheets for the Web flipbook player, and write web_frames.json + web25d_manifest.json.

Usage:
  python tools/rigby25d/pack_web_frames.py
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[2]
BAKE = REPO / "build" / "rigby25d" / "bake_frames"
OUT = REPO / "assets" / "characters" / "demon_girl" / "rigby25d" / "web"
RIGBY_MANIFEST = REPO / "assets" / "characters" / "demon_girl" / "rigby25d" / "rigby25d_manifest.json"
VIEWS = ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
CLIPS = [["idle", 10, True, 2.0], ["run", 10, True, 0.6], ["cast", 10, False, 0.6], ["hit", 6, False, 0.35]]
TILE = 256
GRID = 8  # 8x8 tiles per 2048x2048 sheet


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rm = json.loads(RIGBY_MANIFEST.read_text(encoding="utf-8"))
    tiles = []  # (view, clip, frame_idx, PIL image 256)
    for v in VIEWS:
        for clip, count, loop, dur in CLIPS:
            for i in range(count):
                src = BAKE / v / f"{clip}_{i:02d}.png"
                im = Image.open(src).convert("RGBA").resize((TILE, TILE), Image.LANCZOS)
                tiles.append((v, clip, i, im))
    sheets = []
    frames_meta = {v: {"clips": {}} for v in VIEWS}
    per_sheet = GRID * GRID
    n_sheets = (len(tiles) + per_sheet - 1) // per_sheet
    idx = 0
    for s in range(n_sheets):
        sheet = Image.new("RGBA", (TILE * GRID, TILE * GRID), (0, 0, 0, 0))
        for k in range(per_sheet):
            if idx >= len(tiles):
                break
            v, clip, i, im = tiles[idx]
            gx, gy = k % GRID, k // GRID
            sheet.paste(im, (gx * TILE, gy * TILE))
            frames_meta[v]["clips"].setdefault(clip, []).append([s, gx * TILE, gy * TILE])
            idx += 1
        name = f"sheet_{s}.png"
        sheet.save(OUT / name, optimize=True)
        sheets.append(name)
        print("SHEET", name, sheet.size, round((OUT / name).stat().st_size / 1e6, 2), "MB")
    web = {
        "tile_px": TILE,
        "sheet_px": TILE * GRID,
        "sheets": [f"res://assets/characters/demon_girl/rigby25d/web/{n}" for n in sheets],
        "clips": {c[0]: {"loop": c[2], "fps": round(c[1] / c[3], 4), "count": c[1]} for c in CLIPS},
        "views": frames_meta,
    }
    (OUT / "web_frames.json").write_text(json.dumps(web, indent=1), encoding="utf-8")
    # compact web manifest (subset of rigby25d_manifest needed by the web player)
    wm = {
        "view_order": VIEWS,
        "key_angles_deg": rm["key_angles_deg"],
        "bin_boundaries_deg": rm["bin_boundaries_deg"],
        "hysteresis_deg": rm["hysteresis_deg"],
        "lean_max_deg": rm["lean_max_deg"],
        "views": {},
    }
    for v in VIEWS:
        m = rm["views"][v]
        wm["views"][v] = {k: m[k] for k in ["view_id", "key_angle_deg", "feet_center_x_px", "sole_y_px", "body_height_px", "orb_center_px", "orb_radius_px"]}
    (OUT / "web25d_manifest.json").write_text(json.dumps(wm, indent=1), encoding="utf-8")
    total_kb = sum((OUT / n).stat().st_size for n in sheets) / 1024.0
    print(f"WROTE web_frames.json frames={len(tiles)} sheets={n_sheets} total_sheet_kb={total_kb:.0f}")


if __name__ == "__main__":
    main()
