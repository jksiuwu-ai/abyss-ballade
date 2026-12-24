#!/usr/bin/env python3
"""Phase D: manual polygon-mask cutout parts for the demon-girl front reference view.

Source: assets/characters/demon_girl/directions/front.png (2048x3072 transparent).
Masks are hand-authored polygons in normalized 1024x1536 coordinates (Phase D fallback
because GroundingDINO is not installed for SAM2Segment). Each part keeps a meaningful
pivot, is cropped tightly and stored with a manifest. Parts overlap slightly (mask dilation)
so adjacent layers do not crack; orb_glow is separate and the staff has the orb cut out.
"""
from __future__ import annotations

import json
import math
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

PROJECT = Path(__file__).resolve().parents[2]
DIRS = PROJECT / "assets" / "characters" / "demon_girl" / "directions"
PARTS = PROJECT / "assets" / "characters" / "demon_girl" / "parts"
SRC = DIRS / "front.png"
W, H = 1024, 1536  # mask space
S = 2  # source is 2x mask space (2048x3072)


def P(*pts):
    return [(int(round(x * W)), int(round(y * H))) for x, y in pts]


# (name, polygons, circles_to_subtract, pivot_norm, description)
PARTS_DEF = [
    ("hair_back", [P((0.375, 0.31), (0.385, 0.20), (0.42, 0.135), (0.49, 0.108), (0.565, 0.105), (0.635, 0.13), (0.68, 0.195), (0.695, 0.33), (0.69, 0.46), (0.675, 0.56), (0.635, 0.58), (0.625, 0.50), (0.648, 0.40), (0.64, 0.29), (0.605, 0.215), (0.55, 0.19), (0.49, 0.20), (0.445, 0.235), (0.42, 0.33), (0.42, 0.46), (0.385, 0.53), (0.36, 0.45), (0.365, 0.36))], [], (0.53, 0.20), "top hair cap + outer long hair silhouette (U-shape around face)"),
    ("hair_left", [P((0.36, 0.34), (0.43, 0.33), (0.445, 0.42), (0.43, 0.50), (0.40, 0.56), (0.375, 0.54), (0.355, 0.45))], [], (0.43, 0.34), "screen-left long side lock"),
    ("hair_right", [P((0.61, 0.32), (0.69, 0.33), (0.70, 0.45), (0.685, 0.55), (0.645, 0.58), (0.62, 0.55), (0.635, 0.44))], [], (0.63, 0.33), "screen-right long side lock"),
    ("horn_left", [P((0.383, 0.158), (0.383, 0.105), (0.405, 0.082), (0.428, 0.10), (0.432, 0.14), (0.42, 0.175), (0.40, 0.17))], [], (0.41, 0.16), "screen-left purple curved horn"),
    ("horn_right", [P((0.60, 0.165), (0.615, 0.11), (0.655, 0.083), (0.682, 0.095), (0.682, 0.13), (0.667, 0.17), (0.63, 0.188), (0.61, 0.175))], [], (0.64, 0.17), "screen-right purple curved horn"),
    ("head_face", [P((0.415, 0.235), (0.45, 0.205), (0.53, 0.19), (0.60, 0.20), (0.635, 0.24), (0.635, 0.305), (0.59, 0.34), (0.54, 0.362), (0.49, 0.34), (0.44, 0.31))], [], (0.53, 0.335), "face with bangs, eyes, mouth and upper neck"),
    ("torso_dress", [P((0.415, 0.35), (0.635, 0.35), (0.66, 0.45), (0.70, 0.56), (0.72, 0.63), (0.64, 0.665), (0.58, 0.64), (0.52, 0.655), (0.45, 0.635), (0.36, 0.65), (0.34, 0.58), (0.37, 0.50), (0.405, 0.43))], [], (0.53, 0.43), "bodice + main skirt + waist ribbons (overlapped with sleeves/skirt shells)"),
    ("sleeve_left", [P((0.37, 0.355), (0.43, 0.375), (0.43, 0.43), (0.385, 0.50), (0.30, 0.545), (0.26, 0.495), (0.285, 0.42))], [], (0.40, 0.37), "screen-left wide bell sleeve"),
    ("arm_left", [P((0.245, 0.495), (0.29, 0.495), (0.30, 0.525), (0.28, 0.555), (0.24, 0.54), (0.235, 0.515))], [], (0.29, 0.505), "screen-left hand gripping the staff"),
    ("sleeve_right", [P((0.63, 0.35), (0.70, 0.38), (0.74, 0.46), (0.79, 0.53), (0.75, 0.58), (0.68, 0.59), (0.66, 0.52), (0.62, 0.42))], [], (0.64, 0.37), "screen-right wide bell sleeve with ruffle cuff"),
    ("arm_right", [P((0.715, 0.55), (0.765, 0.55), (0.80, 0.58), (0.79, 0.60), (0.75, 0.605), (0.72, 0.58))], [], (0.735, 0.565), "screen-right open hand"),
    ("wing_left", [P((0.36, 0.34), (0.405, 0.35), (0.37, 0.42), (0.30, 0.45), (0.23, 0.44), (0.26, 0.38), (0.31, 0.34))], [], (0.38, 0.355), "screen-left bat wing"),
    ("wing_right", [P((0.68, 0.34), (0.76, 0.37), (0.82, 0.45), (0.83, 0.52), (0.78, 0.48), (0.73, 0.44), (0.68, 0.46), (0.66, 0.40))], [], (0.68, 0.355), "screen-right bat wing"),
    ("skirt_back", [P((0.34, 0.54), (0.70, 0.54), (0.72, 0.635), (0.66, 0.665), (0.60, 0.635), (0.55, 0.65), (0.50, 0.635), (0.46, 0.65), (0.41, 0.64), (0.35, 0.66))], [], (0.53, 0.47), "inner/back skirt layer and lower hem"),
    ("skirt_front", [P((0.40, 0.53), (0.67, 0.53), (0.70, 0.60), (0.66, 0.64), (0.60, 0.62), (0.55, 0.64), (0.50, 0.625), (0.45, 0.64), (0.40, 0.62), (0.36, 0.60))], [], (0.53, 0.525), "central ruffled front skirt"),
    ("skirt_side_left", [P((0.33, 0.54), (0.42, 0.56), (0.415, 0.64), (0.39, 0.69), (0.34, 0.675), (0.305, 0.60))], [], (0.375, 0.555), "screen-left asymmetric long skirt tail"),
    ("skirt_side_right", [P((0.645, 0.56), (0.72, 0.54), (0.74, 0.62), (0.72, 0.685), (0.66, 0.675), (0.63, 0.62))], [], (0.675, 0.555), "screen-right asymmetric long skirt tail"),
    ("leg_left", [P((0.425, 0.62), (0.515, 0.62), (0.51, 0.71), (0.50, 0.78), (0.44, 0.78), (0.435, 0.71))], [], (0.47, 0.625), "screen-left thigh + black thigh-high stocking"),
    ("leg_right", [P((0.515, 0.62), (0.62, 0.62), (0.61, 0.72), (0.60, 0.79), (0.53, 0.79), (0.52, 0.71))], [], (0.565, 0.625), "screen-right thigh + black thigh-high stocking"),
    ("boot_left", [P((0.435, 0.77), (0.515, 0.775), (0.52, 0.83), (0.505, 0.885), (0.44, 0.88), (0.425, 0.825))], [], (0.478, 0.785), "screen-left strap boot"),
    ("boot_right", [P((0.52, 0.78), (0.595, 0.78), (0.62, 0.83), (0.605, 0.89), (0.53, 0.892), (0.51, 0.83))], [], (0.568, 0.795), "screen-right strap boot"),
    ("bow_nape", [P((0.495, 0.322), (0.565, 0.32), (0.575, 0.35), (0.555, 0.37), (0.50, 0.36), (0.488, 0.34))], [], (0.53, 0.34), "front substitute for nape bow: neck ribbon/choker"),
    ("bow_waist", [P((0.465, 0.43), (0.575, 0.43), (0.605, 0.468), (0.585, 0.50), (0.555, 0.535), (0.518, 0.52), (0.482, 0.535), (0.45, 0.49), (0.462, 0.455))], [], (0.515, 0.445), "black waist bow with ribbon tails"),
    ("cross_left", [P((0.352, 0.63), (0.397, 0.63), (0.402, 0.70), (0.35, 0.70))], [], (0.378, 0.642), "screen-left hanging cross charm"),
    ("cross_right", [P((0.632, 0.65), (0.685, 0.65), (0.69, 0.725), (0.63, 0.725))], [], (0.655, 0.665), "screen-right hanging cross charm"),
    ("staff", [P((0.07, 0.17), (0.32, 0.165), (0.33, 0.36), (0.30, 0.44), (0.34, 0.55), (0.43, 0.82), (0.43, 0.90), (0.375, 0.897), (0.365, 0.83), (0.28, 0.64), (0.23, 0.54), (0.25, 0.46), (0.21, 0.37), (0.08, 0.35))], [(176, 424, 56, 70)], (0.285, 0.505), "black staff shaft + claw head + pink gem; orb ellipse cut out so orb_glow is independent"),
]

ORB = {"name": "orb_glow", "center_1024": (176, 424), "rx": 52, "ry": 66, "desc": "glowing magenta staff orb + soft additive glow, separated from staff"}


def mask_for(polys, circles=None, dilate=2):
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    for poly in polys:
        d.polygon(poly, fill=255)
    if circles:
        for cx, cy, rx, ry in circles:
            d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=0)
    if dilate:
        m = m.filter(ImageFilter.MaxFilter(2 * dilate + 1))
    return m


def main() -> int:
    PARTS.mkdir(parents=True, exist_ok=True)
    out_dir = PARTS / "front_set"
    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True)
    base = Image.open(SRC).convert("RGBA")
    if base.size != (W * S, H * S):
        base = base.resize((W * S, H * S), Image.LANCZOS)
    base_a_small = base.getchannel("A").resize((W, H), Image.LANCZOS)
    manifest = {
        "method": "manual polygon masks (SAM2Segment text segmentation unavailable: GroundingDINO dependency not installed)",
        "source": "assets/characters/demon_girl/directions/front.png (2048x3072)",
        "mask_space": [W, H], "scale": S,
        "side_naming": "left/right are screen-left/screen-right in this front view",
        "parts": {},
    }
    previews = []
    for name, polys, circles, pivot_norm, desc in PARTS_DEF:
        m_small = mask_for(polys, circles, dilate=2)
        part_a_small = ImageChops.multiply(m_small, base_a_small)
        part_a = part_a_small.resize((W * S, H * S), Image.BILINEAR)
        rgba = base.copy()
        rgba.putalpha(part_a)
        bbox = part_a.getbbox()
        if bbox is None:
            raise RuntimeError(f"empty part {name}")
        crop = rgba.crop(bbox)
        fn = f"{name}.png"
        crop.save(out_dir / fn)
        pivot_full = (pivot_norm[0] * W * S, pivot_norm[1] * H * S)
        pivot_local = (round(pivot_full[0] - bbox[0], 1), round(pivot_full[1] - bbox[1], 1))
        manifest["parts"][name] = {
            "file": f"assets/characters/demon_girl/parts/front_set/{fn}",
            "description": desc,
            "size": [crop.width, crop.height],
            "bbox_2048": list(bbox),
            "pivot_norm": list(pivot_norm),
            "pivot_2048": [round(pivot_full[0], 1), round(pivot_full[1], 1)],
            "pivot_local": list(pivot_local),
            "has_alpha": True,
        }
        previews.append((name, crop))
        print(f"{name:18s} {crop.width}x{crop.height} bbox={bbox} pivot_local={pivot_local}")
    # orb_glow: source orb pixels inside ellipse + procedural soft magenta glow behind
    cx, cy = ORB["center_1024"]
    rx, ry = ORB["rx"], ORB["ry"]
    yy, xx = np.mgrid[0:H, 0:W]
    r = np.sqrt(((xx - cx) / (rx * 1.9)) ** 2 + ((yy - cy) / (ry * 1.9)) ** 2)
    glow_a = np.clip(1.0 - r, 0, 1) ** 2.2 * 0.62
    glow = np.zeros((H, W, 4), dtype=np.float32)
    glow[..., 0], glow[..., 1], glow[..., 2] = 255, 77, 255
    glow[..., 3] = glow_a * 255
    glow_img = Image.fromarray(glow.astype(np.uint8), "RGBA").resize((W * S, H * S), Image.BILINEAR)
    ellipse = Image.new("L", (W, H), 0)
    ImageDraw.Draw(ellipse).ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=255)
    orb_core = base.copy()
    orb_core.putalpha(ImageChops.multiply(ellipse, base_a_small).resize((W * S, H * S), Image.BILINEAR))
    full = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    full.alpha_composite(glow_img)
    full.alpha_composite(orb_core)
    bbox = full.getchannel("A").getbbox()
    crop = full.crop(bbox)
    crop.save(out_dir / "orb_glow.png")
    pivot_full = (cx * S, cy * S)
    manifest["parts"]["orb_glow"] = {
        "file": "assets/characters/demon_girl/parts/front_set/orb_glow.png",
        "description": ORB["desc"], "size": [crop.width, crop.height],
        "bbox_2048": list(bbox), "pivot_norm": [round(cx / W, 4), round(cy / H, 4)],
        "pivot_2048": [pivot_full[0], pivot_full[1]],
        "pivot_local": [round(pivot_full[0] - bbox[0], 1), round(pivot_full[1] - bbox[1], 1)],
        "has_alpha": True, "additive_glow": True,
    }
    previews.append(("orb_glow", crop))
    (PARTS / "parts_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    # contact sheet of parts
    cols = 6
    cell = 230
    rows = math.ceil(len(previews) / cols)
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 26)), (20, 16, 28))
    d = ImageDraw.Draw(sheet)
    try:
        from PIL import ImageFont
        f = ImageFont.truetype(r"C:\Windows\Fonts\consola.ttf", 15)
    except Exception:
        f = None
    for i, (name, im) in enumerate(previews):
        r, c = divmod(i, cols)
        x0, y0 = c * cell, r * (cell + 26)
        thumb = im.copy()
        thumb.thumbnail((cell - 16, cell - 16), Image.LANCZOS)
        bg = Image.new("RGBA", (cell, cell), (36, 30, 48, 255))
        bg.alpha_composite(thumb, ((cell - thumb.width) // 2, (cell - thumb.height) // 2))
        sheet.paste(bg.convert("RGB"), (x0, y0 + 26))
        d.text((x0 + 8, y0 + 4), name, fill=(224, 200, 255), font=f)
    sheet.save(PARTS / "parts_contact_sheet.png")
    print("parts", len(manifest["parts"]), "manifest", PARTS / "parts_manifest.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
