#!/usr/bin/env python3
"""Unify props (staff) across the 5 direction frames using the canonical restyled staff.

Canonical asset: build/rig25d/canon/staff_ref.png  (canon_staff_s3030: white bg, single crescent-claw staff)
Landmarks:      build/rig25d/canon/staff_landmarks.json  (orb center/radius + shaft tip for each view & canon)

Subcommands:
  staff-prep   cut out canon staff RGBA, build per-view old-staff removal masks (white = erase)
  staff-comp   composite the canonical staff onto the staff-removed frames (with hand protection)

Usage:
  python tools/rig25d/unify_props.py staff-prep
  python tools/rig25d/unify_props.py staff-comp --removed build/rig25d/unify/removed --out build/rig25d/unify/staffed

Notes for staff-comp:
  --removed holds <view>.png RGB (1024x1024) images where the old staff has been erased/inpainted
  (either Qwen masked inpaint or cv2.inpaint fallback).  Output is 1024x1024 RGB with the canonical
  staff warped to each view's orb->tip axis, target length = STAFF_TARGET_FACTOR * 3D guide length.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[2]
sys_path_tools = REPO / "tools" / "rig25d"
import sys
if str(sys_path_tools) not in sys.path:
    sys.path.insert(0, str(sys_path_tools))
import normalize_finals as nf

VIEWS5 = ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
STAFF_TARGET_FACTOR = 0.80
CANON_STAFF = REPO / "build" / "rig25d" / "canon" / "staff_ref.png"
CANON_STAFF_RGBA = REPO / "build" / "rig25d" / "canon" / "staff_master_rgba.png"
LANDMARKS = REPO / "build" / "rig25d" / "canon" / "staff_landmarks.json"
FINALS = REPO / "build" / "rig25d" / "restyle_final"
TEMPLATES = REPO / "build" / "rig25d" / "templates"
FRAMES_META = REPO / "build" / "rig25d" / "frames5" / "normalization.json"
MASKS_DIR = REPO / "build" / "rig25d" / "unify" / "masks"
MANIFEST = TEMPLATES / "manifest.json"


def font(size: int):
    return ImageFont.truetype(r"C:\Windows\Fonts\consola.ttf", size) if Path(r"C:\Windows\Fonts\consola.ttf").exists() else ImageFont.load_default()


def load_rgb(p: Path) -> np.ndarray:
    return np.asarray(Image.open(p).convert("RGB"))


def skin_mask(im: np.ndarray) -> np.ndarray:
    r, g, b = im[..., 0].astype(int), im[..., 1].astype(int), im[..., 2].astype(int)
    return (r > 170) & (g > 110) & (r - g > 25) & (r - b > 30) & (g - b > 5)


def staff_remove_mask(im: np.ndarray, orb, orb_r, tip, head_ext: float = 2.3, head_width: float = 2.5):
    """Mask (uint8 0/255) covering the old staff (head + shaft) in the frame."""
    H, W, _ = im.shape
    lum = 0.299 * im[..., 0] + 0.587 * im[..., 1] + 0.114 * im[..., 2]
    hsv = cv2.cvtColor(im, cv2.COLOR_RGB2HSV)
    Hh, S, V = hsv[..., 0].astype(int), hsv[..., 1].astype(int), hsv[..., 2].astype(int)
    pink = (Hh >= 135) & (Hh <= 179) & (S >= 45) & (V >= 140)
    ox, oy = orb
    tx, ty = tip
    v = np.array([tx - ox, ty - oy], float)
    L = float(np.linalg.norm(v))
    u = v / L
    p0 = np.array([ox, oy]) - u * (orb_r * head_ext)
    p1 = np.array([tx, ty]) + u * 10
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    t = (xx - p0[0]) * u[0] + (yy - p0[1]) * u[1]
    Ltot = float(np.linalg.norm(p1 - p0))
    dist = np.abs(-(xx - p0[0]) * u[1] + (yy - p0[1]) * u[0])
    head_len = orb_r * head_ext + orb_r * 1.8
    hw = np.where(t < head_len, orb_r * head_width, np.maximum(14.0, orb_r * 0.55))
    corridor = (t >= 0) & (t <= Ltot) & (dist <= hw)
    circle = ((xx - ox) ** 2 + (yy - oy) ** 2) <= (orb_r * 1.35) ** 2
    cand = (corridor & ((lum < 135) | pink)) | (circle & corridor)
    m = (cand.astype(np.uint8)) * 255
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
    m = cv2.dilate(m, np.ones((9, 9), np.uint8))
    # never erase skin (hand grips in front of the shaft)
    m[skin_mask(im) & (~circle & (dist > orb_r * 1.2))] = 0
    return m


def cmd_staff_prep(args):
    lm = json.loads(LANDMARKS.read_text(encoding="utf-8"))
    MASKS_DIR.mkdir(parents=True, exist_ok=True)
    # 1) canonical staff RGBA cutout
    canon_rgb = Image.open(CANON_STAFF).convert("RGB")
    rgba = nf.white_to_rgba(canon_rgb, enclosed_min_area=400)
    rgba.save(CANON_STAFF_RGBA)
    a = np.asarray(rgba.getchannel("A")) > 127
    ys, xs = np.nonzero(a)
    bottom_y = int(ys.max())
    bottom_x = int(xs[ys >= bottom_y - 2].mean())
    lm["_canon_staff"]["tip"] = [bottom_x, bottom_y]
    LANDMARKS.write_text(json.dumps(lm, indent=2), encoding="utf-8")
    print("CANON", CANON_STAFF_RGBA, "bb", (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())),
          "orb", lm["_canon_staff"]["orb"], "r", lm["_canon_staff"]["orb_r"], "tip", lm["_canon_staff"]["tip"])
    # 2) per-view old staff removal masks
    for v in VIEWS5:
        im = load_rgb(FINALS / f"{v}.png")
        d = lm[v]
        ext = args.m48_head_ext if v == "aim_m48" else 2.3
        m = staff_remove_mask(im, d["orb"], d["orb_r"], d["tip"], head_ext=ext)
        Image.fromarray(m).save(MASKS_DIR / f"{v}_staff_remove.png")
        print("MASK", v, "px", int((m > 0).sum()))


def guide_staff_len_restyle(view: str, mf: dict, norm: dict) -> float:
    pts = mf["views"][view]["anchors_px"]["points"]
    top = np.array(pts["staff_top"], float)
    bot = np.array(pts["staff_bottom"], float)
    return float(np.linalg.norm(bot - top)) / norm[view]["scale_rst_to_canvas_px"]


def warp_canon_staff(canon_rgba: np.ndarray, canon_orb, canon_tip, target_orb, target_vec) -> np.ndarray:
    """Return RGBA float (0..255) 1024x1024 with canon staff mapped orb->orb, (tip-orb)->target_vec."""
    H, W = 1024, 1024
    vc = np.array(canon_tip, float) - np.array(canon_orb, float)
    vt = np.array(target_vec, float)
    s = np.linalg.norm(vt) / np.linalg.norm(vc)
    ang = np.arctan2(vt[1], vt[0]) - np.arctan2(vc[1], vc[0])
    ca, sa = np.cos(ang) * s, np.sin(ang) * s
    # p_t = orb_t + R*(p_c - orb_c)  ->  [x_t,y_t] = A*[x_c,y_c] + b
    A = np.array([[ca, -sa], [sa, ca]], float)
    b = np.array(target_orb, float) - A @ np.array(canon_orb, float)
    M = np.hstack([A, b[:, None]]).astype(np.float32)
    warped = cv2.warpAffine(canon_rgba, M, (W, H), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))
    return warped.astype(np.float32)


def cmd_staff_comp(args):
    lm = json.loads(LANDMARKS.read_text(encoding="utf-8"))
    mf = json.loads(MANIFEST.read_text(encoding="utf-8"))
    norm = json.loads(FRAMES_META.read_text(encoding="utf-8"))
    removed_dir = Path(args.removed)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    canon = np.asarray(Image.open(CANON_STAFF_RGBA).convert("RGBA")).astype(np.float32)
    c_orb = lm["_canon_staff"]["orb"]
    c_tip = lm["_canon_staff"]["tip"]
    tiles = []
    for v in VIEWS5:
        d = lm[v]
        orb_old = np.array(d["orb"], float)
        old_tip = np.array(d["tip"], float)
        u = (old_tip - orb_old) / np.linalg.norm(old_tip - orb_old)
        target_len = STAFF_TARGET_FACTOR * guide_staff_len_restyle(v, mf, norm)
        vt = u * target_len
        # anchor the canonical staff's tip at the old tip (grounded) and extend up along the old axis:
        # orb_new = tip - u*len  (keeps staff bottom at the same ground contact as the old staff)
        orb = old_tip - vt
        warped = warp_canon_staff(canon, c_orb, c_tip, orb, vt)
        wa = warped[..., 3:4] / 255.0
        w_rgb = warped[..., :3]
        base = load_rgb(removed_dir / f"{v}.png").astype(np.float32)
        comp = base * (1 - wa) + w_rgb * wa
        # hand protection: restore original skin pixels near the grip over the new staff
        orig = load_rgb(FINALS / f"{v}.png")
        sk = skin_mask(orig).astype(np.uint8)
        # hand zone near old shaft around the grip (upper-middle of the shaft where the hand is)
        yy, xx = np.mgrid[0:1024, 0:1024].astype(np.float32)
        rel = (xx - orb[0]) * u[0] + (yy - orb[1]) * u[1]
        dist = np.abs(-(xx - orb[0]) * u[1] + (yy - orb[1]) * u[0])
        zone = (rel > 0.25 * target_len) & (rel < 0.82 * target_len) & (dist < 60)
        hand = sk.astype(bool) & zone
        hand = cv2.dilate(hand.astype(np.uint8), np.ones((3, 3), np.uint8))
        ha = cv2.GaussianBlur(hand.astype(np.float32), (0, 0), 1.2)[..., None]
        comp = comp * (1 - ha) + orig.astype(np.float32) * ha
        out = np.clip(comp, 0, 255).astype(np.uint8)
        Image.fromarray(out).save(out_dir / f"{v}.png")
        tiles.append((v, out))
        print("COMP", v, "target_len", round(target_len, 1), "scale", round(target_len / np.linalg.norm(np.array(c_tip) - np.array(c_orb)), 3),
              "hand px", int(hand.sum()))
    # QA sheet: original | removed | staffed
    make_comp_sheet(tiles, removed_dir, Path(args.sheets))


def len_guess(a, b) -> float:
    return float(np.linalg.norm(np.array(b, float) - np.array(a, float)))


def make_comp_sheet(tiles, removed_dir: Path, out_dir: Path):
    out_dir.mkdir(parents=True, exist_ok=True)
    cell = 420
    pad = 22
    n = len(tiles)
    sh = Image.new("RGB", (n * cell, 3 * (cell + pad)), (30, 24, 44))
    dr = ImageDraw.Draw(sh)
    f = font(15)
    rows = [("original", lambda v: Image.open(FINALS / f"{v}.png").convert("RGB")),
            ("old staff removed", lambda v: Image.open(removed_dir / f"{v}.png").convert("RGB")),
            ("canonical staff composited", None)]
    for r, (lb, getter) in enumerate(rows):
        for i, (v, staffed) in enumerate(tiles):
            im = Image.fromarray(staffed) if getter is None else getter(v)
            x, y = i * cell, r * (cell + pad)
            sh.paste(im.resize((cell - 6, cell - 6), Image.LANCZOS), (x + 3, y + pad + 3))
            dr.text((x + 6, y + 3), f"{v} — {lb}", fill=(238, 228, 255), font=f)
    outp = out_dir / "sheet_staff_unify_compare.png"
    sh.save(outp)
    print("SHEET", outp)


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p1 = sub.add_parser("staff-prep")
    p1.add_argument("--m48_head_ext", type=float, default=3.6)
    p2 = sub.add_parser("staff-comp")
    p2.add_argument("--removed", default=str(REPO / "build" / "rig25d" / "unify" / "removed"))
    p2.add_argument("--out", default=str(REPO / "build" / "rig25d" / "unify" / "staffed"))
    p2.add_argument("--sheets", default=str(REPO / "docs" / "renders" / "demon_girl" / "rig25d" / "unify"))
    args = ap.parse_args()
    if args.cmd == "staff-prep":
        cmd_staff_prep(args)
    elif args.cmd == "staff-comp":
        cmd_staff_comp(args)


if __name__ == "__main__":
    main()
