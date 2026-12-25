#!/usr/bin/env python3
"""Normalize Qwen-restyled direction finals onto the 2048x2048 3D template frame.

Each restyle result (1024x1024 RGB on white) is:
  1. cut out from the white background (flood-fill + 1px edge feather) -> RGBA,
  2. registered to its 3D template silhouette (alpha area + centroid -> scale/translate,
     then a small IoU refinement around that estimate),
  3. placed on the 2048x2048 template canvas so it shares the manifest bone anchors
     (content height 1700px / baseline y=1900 / centre x=1024).

Outputs:
  build/rig25d/frames/<view>.png           2048 RGBA frame
  build/rig25d/frames/normalization.json   per-view transform + fit metrics
  docs/renders/demon_girl/rig25d/frames/   QA sheets (7-dir frames, overlay vs guide)

Usage:
  python tools/rig25d/normalize_finals.py --finals build/rig25d/restyle_final
"""
from __future__ import annotations

import argparse
import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[2]
VIEWS = ["aim_m72", "aim_m48", "aim_m24", "aim_0", "aim_p24", "aim_p48", "aim_p72"]
# Production 5-direction set (2026-12-25): the restyled +-24 views collapsed to the same apparent
# angle as +-48, so only -72 / -48 / 0 / +48 / +72 are kept; +-24 stay archived in restyle_final.
VIEWS5 = ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]


def font(size: int):
    for fp in (r"C:\Windows\Fonts\consola.ttf", r"C:\Windows\Fonts\arial.ttf"):
        if Path(fp).exists():
            return ImageFont.truetype(fp, size)
    return ImageFont.load_default()


def white_to_rgba(rgb: Image.Image, bg_thresh: int = 236, chroma_thresh: int = 14,
                  enclosed_min_area: int = 1200) -> Image.Image:
    """Flood-fill the connected near-white background from the borders; drop large enclosed white
    pockets (gaps between limbs/staff that are enclosed by the figure and are clearly background),
    keep small white highlights; feather 1px edges."""
    arr = np.asarray(rgb.convert("RGB")).astype(np.float32)
    h, w, _ = arr.shape
    mn = arr.min(axis=2)
    mx = arr.max(axis=2)
    bg = (mn >= bg_thresh) & ((mx - mn) <= chroma_thresh)
    seen = np.zeros((h, w), dtype=bool)
    dq: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, h - 1):
            if bg[y, x] and not seen[y, x]:
                seen[y, x] = True
                dq.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if bg[y, x] and not seen[y, x]:
                seen[y, x] = True
                dq.append((y, x))
    while dq:
        y, x = dq.popleft()
        if y > 0 and bg[y - 1, x] and not seen[y - 1, x]:
            seen[y - 1, x] = True
            dq.append((y - 1, x))
        if y + 1 < h and bg[y + 1, x] and not seen[y + 1, x]:
            seen[y + 1, x] = True
            dq.append((y + 1, x))
        if x > 0 and bg[y, x - 1] and not seen[y, x - 1]:
            seen[y, x - 1] = True
            dq.append((y, x - 1))
        if x + 1 < w and bg[y, x + 1] and not seen[y, x + 1]:
            seen[y, x + 1] = True
            dq.append((y, x + 1))
    # enclosed white pockets (background holes between limbs/staff): drop if larger than threshold
    if enclosed_min_area > 0:
        pocket = bg & ~seen
        py, px = np.nonzero(pocket)
        comp_seen = np.zeros((h, w), dtype=bool)
        for sy, sx in zip(py.tolist(), px.tolist()):
            if comp_seen[sy, sx] or seen[sy, sx] or not bg[sy, sx]:
                continue
            comp = []
            dq.append((sy, sx))
            comp_seen[sy, sx] = True
            while dq:
                yy, xx = dq.popleft()
                comp.append((yy, xx))
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = yy + dy, xx + dx
                    if 0 <= ny < h and 0 <= nx < w and not comp_seen[ny, nx] and not seen[ny, nx] and bg[ny, nx]:
                        comp_seen[ny, nx] = True
                        dq.append((ny, nx))
            if len(comp) >= enclosed_min_area:
                for yy, xx in comp:
                    seen[yy, xx] = True
    alpha = np.where(seen, 0.0, 255.0).astype(np.float32)
    # 1px feather on the outer foreground border (un-blend white)
    fg = ~seen
    nb_bg = np.zeros_like(fg)
    nb_bg[1:, :] |= seen[:-1, :]
    nb_bg[:-1, :] |= seen[1:, :]
    nb_bg[:, 1:] |= seen[:, :-1]
    nb_bg[:, :-1] |= seen[:, 1:]
    edge = fg & nb_bg & (mn > 200)
    if edge.any():
        a = np.clip((255.0 - mn) / 55.0, 0.0, 1.0)
        alpha[edge] = a[edge] * 255.0
        aa = np.clip(a[edge], 1e-3, 1.0)[:, None]
        arr[edge] = np.clip((arr[edge] - 255.0 * (1.0 - aa)) / aa, 0.0, 255.0)
    out = np.dstack([arr, alpha]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def fg_mask(rgba: Image.Image) -> np.ndarray:
    return np.asarray(rgba.getchannel("A")) > 127


def reduce_mask(mask: np.ndarray, size: int) -> np.ndarray:
    im = Image.fromarray((mask.astype(np.uint8)) * 255, "L")
    im = im.resize((size, size), Image.Resampling.BOX)
    return np.asarray(im).astype(np.float32) / 255.0


def warp_restyle_mask(mask_small: np.ndarray, s: float, tx: float, ty: float, out_size: int) -> np.ndarray:
    """Sample the small restyle mask on the template grid.
    Template canvas is out_size grid; restyle mask is 256 grid over 1024px.
    Canvas px (2048) = s * restyle px(1024) + t  ->  in 256 grid: gx = (s*(8*rx) + tx)/8
    Inverse: rx = (gx*8 - tx)/s -> in restyle-256 grid: ux = rx/4 = (gx*8 - tx)/(4*s)
    """
    k = (out_size * 8.0) / (out_size * 4.0 * s)  # d(ux)/d(gx)
    c = -tx / (4.0 * s)
    f = -ty / (4.0 * s)
    im = Image.fromarray((np.clip(mask_small, 0, 1) * 255).astype(np.uint8), "L")
    warped = im.transform((out_size, out_size), Image.Transform.AFFINE, (k, 0, c, 0, k, f),
                          resample=Image.Resampling.BILINEAR)
    return np.asarray(warped).astype(np.float32) / 255.0


def landmark_metrics(mask: np.ndarray, legs_frac: float = 0.14, legs_band: float = 0.22):
    """Content bbox, head-band centroid x and boots-band centroid x (staff excluded via column band)."""
    ys, xs = np.nonzero(mask)
    y0, y1 = int(ys.min()), int(ys.max())
    h = y1 - y0 + 1
    band = mask[y0:y0 + max(1, int(round(0.22 * h))), :]
    by, bx = np.nonzero(band)
    head_cx = float(bx.mean()) if len(bx) else float(xs.mean())
    r0 = y1 - int(round(legs_frac * h))
    ly, lx = np.nonzero(mask[r0:y1 + 1, :])
    keep = (lx > head_cx - legs_band * h) & (lx < head_cx + legs_band * h)
    legs_cx = float(lx[keep].mean()) if keep.any() else head_cx
    return {"y0": y0, "y1": y1, "h": h, "x0": int(xs.min()), "x1": int(xs.max()),
            "head_cx": head_cx, "legs_cx": legs_cx, "cx": float(xs.mean()), "cy": float(ys.mean())}


def register(rgba: Image.Image, tpl_mask: np.ndarray, work: int = 256, refine: bool = True):
    """Landmark alignment: map restyle content height (horn top -> lowest sole/staff tip) to the
    template content height, align top edge y, and align the head/horns-band centroid x to the
    template's.  Optional small bounded IoU refinement afterwards."""
    m = fg_mask(rgba)
    lm_r = landmark_metrics(m)
    lm_t = landmark_metrics(tpl_mask)
    s0 = lm_t["h"] / float(lm_r["h"])
    tx0 = lm_t["legs_cx"] - s0 * lm_r["legs_cx"]
    ty0 = lm_t["y0"] - s0 * lm_r["y0"]
    m_small = reduce_mask(m, work)
    tpl_small = reduce_mask(tpl_mask, work)
    tpl_bin = tpl_small > 0.5

    def iou(s, tx, ty):
        w = warp_restyle_mask(m_small, s, tx, ty, work)
        wb = w > 0.5
        inter = float((wb & tpl_bin).sum())
        union = float((wb | tpl_bin).sum())
        return inter / max(union, 1.0)

    if not refine:
        return (iou(s0, tx0, ty0), s0, tx0, ty0), (s0, tx0, ty0), (lm_r, lm_t)
    best = (iou(s0, tx0, ty0), s0, tx0, ty0)
    # bounded refinement: keep scale within +-3% of landmark fit and shift within +-24 canvas px
    for ds, dt in ((0.01, 8.0), (0.004, 4.0)):
        improved = True
        while improved:
            improved = False
            _, cs, cx, cy = best
            for ms in (cs * (1 - ds), cs, cs * (1 + ds)):
                if abs(ms / s0 - 1.0) > 0.035:
                    continue
                for mx in (-dt, 0.0, dt):
                    for my in (-dt, 0.0, dt):
                        if ms == cs and mx == 0.0 and my == 0.0:
                            continue
                        nx, ny = cx + mx, cy + my
                        if abs(nx - tx0) > 28.0 or abs(ny - ty0) > 28.0:
                            continue
                        v = iou(ms, nx, ny)
                        if v > best[0] + 1e-6:
                            best = (v, ms, nx, ny)
                            improved = True
    return best, (s0, tx0, ty0), (lm_r, lm_t)


def compose(cutout: Image.Image, s: float, tx: float, ty: float, canvas: int = 2048) -> Image.Image:
    w = max(1, int(round(cutout.width * s)))
    h = max(1, int(round(cutout.height * s)))
    big = cutout.resize((w, h), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    x = int(round(tx))
    y = int(round(ty))
    sx0 = max(0, -x)
    sy0 = max(0, -y)
    dx0 = max(0, x)
    dy0 = max(0, y)
    w_crop = min(w - sx0, canvas - dx0)
    h_crop = min(h - sy0, canvas - dy0)
    if w_crop > 0 and h_crop > 0:
        out.alpha_composite(big.crop((sx0, sy0, sx0 + w_crop, sy0 + h_crop)), (dx0, dy0))
    return out


def label_strip(sh: Image.Image, items: list[str], cell_w: int, y0: int):
    dr = ImageDraw.Draw(sh)
    f = font(max(12, cell_w // 26))
    for i, lb in enumerate(items):
        dr.text((i * cell_w + 6, y0 + 3), lb, fill=(238, 228, 255), font=f)


def body_landmarks(mask: np.ndarray, s: float, tx: float, ty: float, manifest_view: dict) -> dict:
    """Detect character-body landmarks on a restyle-space fg mask (any resolution) using manifest
    head/foot bone anchors mapped back to restyle coordinates.  Used for size balancing."""
    bones = manifest_view["anchors_px"]["bones"]

    def to_r(p):
        return ((p[0] - tx) / s, (p[1] - ty) / s)

    fl = to_r(bones["foot_L"]["head"])
    fr = to_r(bones["foot_R"]["head"])
    hd = to_r(bones["head"]["head"])
    H, W = mask.shape
    x0, x1 = int(max(0, hd[0] - 190)), int(min(W, hd[0] + 190))
    ys, _ = np.nonzero(mask[:, x0:x1])
    horn_top = int(ys.min())
    bx0, bx1 = int(max(0, min(fl[0], fr[0]) - 30)), int(min(W, max(fl[0], fr[0]) + 30))
    ys2, _ = np.nonzero(mask[600:, bx0:bx1])
    sole = int(ys2.max() + 600)
    body = sole - horn_top
    yy = int(horn_top + 0.28 * body)
    row = np.nonzero(mask[yy])[0]
    runs, st, pr = [], row[0], row[0]
    for k in row[1:]:
        if k <= pr + 4:
            pr = k
        else:
            runs.append((st, pr))
            st = k
            pr = k
    runs.append((st, pr))
    run = min(runs, key=lambda r: abs((r[0] + r[1]) / 2 - hd[0]))
    head_w = int(run[1] - run[0] + 1)
    return {"horn_top": horn_top, "sole": sole, "body_h": body, "head_w": head_w,
            "cx_feet": float((fl[0] + fr[0]) / 2.0)}


def mask_iou(rgba: Image.Image, tpl_mask: np.ndarray, s: float, tx: float, ty: float, work: int = 256) -> float:
    m_small = reduce_mask(fg_mask(rgba), work)
    tpl_bin = reduce_mask(tpl_mask, work) > 0.5
    w = warp_restyle_mask(m_small, s, tx, ty, work) > 0.5
    inter = float((w & tpl_bin).sum())
    union = float((w | tpl_bin).sum())
    return inter / max(union, 1.0)


def make_sheets(frames: dict[str, Image.Image], tpl_masks: dict[str, np.ndarray], out_dir: Path):
    views = list(frames.keys())
    tag = f"{len(views)}dir"
    cell = 460 if len(views) > 5 else 520
    pad = 24
    cols = 5 if len(views) <= 5 else 4
    rows = (len(views) + cols - 1) // cols
    # 1) frames on mid-dark backdrop
    sh = Image.new("RGB", (cols * cell, rows * (cell + pad)), (30, 24, 44))
    dr = ImageDraw.Draw(sh)
    f = font(max(12, cell // 26))
    for i, v in enumerate(views):
        bg = Image.new("RGBA", (cell, cell), (46, 38, 66, 255))
        fg = frames[v].resize((cell, cell), Image.Resampling.LANCZOS)
        comp = Image.alpha_composite(bg, fg).convert("RGB")
        x = (i % cols) * cell
        y = (i // cols) * (cell + pad)
        sh.paste(comp, (x, y + pad))
        dr.text((x + 6, y + 3), f"{v} (registered)", fill=(238, 228, 255), font=f)
    out1 = out_dir / f"sheet_frames_{tag}.png"
    sh.save(out1)
    print("SHEET", out1)

    # 2) overlay: guide silhouette (red) vs frame (green) on the 2048 canvas
    sh = Image.new("RGB", (cols * cell, rows * (cell + pad)), (18, 16, 26))
    dr = ImageDraw.Draw(sh)
    for i, v in enumerate(views):
        fg = np.asarray(frames[v].getchannel("A").resize((cell, cell), Image.Resampling.BOX)).astype(np.float32) / 255.0
        tg = np.asarray(Image.fromarray((tpl_masks[v].astype(np.uint8)) * 255, "L").resize((cell, cell), Image.Resampling.BOX)).astype(np.float32) / 255.0
        rgb = np.zeros((cell, cell, 3), dtype=np.float32)
        rgb[..., 0] = tg * 200 + 15            # guide in red
        rgb[..., 1] = fg * 220 + 15            # frame in green
        rgb[..., 2] = fg * 220 + tg * 60 + 15  # overlap -> cyan/white-ish
        x = (i % cols) * cell
        y = (i // cols) * (cell + pad)
        sh.paste(Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB"), (x, y + pad))
        dr.text((x + 6, y + 3), f"{v} overlay (red=guide, green=frame)", fill=(238, 228, 255), font=f)
    out2 = out_dir / f"sheet_frames_overlay_guide_{tag}.png"
    sh.save(out2)
    print("SHEET", out2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--finals", default=str(REPO / "build" / "rig25d" / "restyle_final"))
    ap.add_argument("--templates", default=str(REPO / "build" / "rig25d" / "templates"))
    ap.add_argument("--views", default=",".join(VIEWS5),
                    help="comma separated view ids, or 'all' for the original 7-direction set")
    ap.add_argument("--out", default=str(REPO / "build" / "rig25d" / "frames5"))
    ap.add_argument("--sheets", default=str(REPO / "docs" / "renders" / "demon_girl" / "rig25d" / "frames5"))
    ap.add_argument("--picks", default="", help="optional per-view file overrides, e.g. aim_0=path/aim_0.png,aim_p48=...")
    ap.add_argument("--refine", action="store_true", help="optional bounded IoU refinement after the landmark fit")
    ap.add_argument("--no-size-balance", action="store_true",
                    help="disable the +-3%% size-balance correction (head-width vs body-height mixed metric)")
    ap.add_argument("--manifest", default=str(REPO / "build" / "rig25d" / "templates" / "manifest.json"))
    args = ap.parse_args()
    finals = Path(args.finals)
    tpl_dir = Path(args.templates)
    out_dir = Path(args.out)
    sheets_dir = Path(args.sheets)
    views = VIEWS if args.views.strip() == "all" else [v.strip() for v in args.views.split(",") if v.strip()]
    out_dir.mkdir(parents=True, exist_ok=True)
    sheets_dir.mkdir(parents=True, exist_ok=True)
    picks: dict[str, Path] = {}
    for part in args.picks.split(","):
        if "=" in part:
            k, v = part.split("=", 1)
            picks[k.strip()] = Path(v.strip())

    manifest = json.loads(Path(args.manifest).read_text(encoding="utf-8"))
    size_balance = (not args.no_size_balance) and len(views) >= 3

    # pass 1: initial landmark registration + body landmark detection (for size balancing)
    pre = {}
    for v in views:
        src = picks.get(v, finals / f"{v}.png")
        rgb = Image.open(src).convert("RGB")
        tpl_rgba = Image.open(tpl_dir / v / "color.png").convert("RGBA")
        tpl_mask = np.asarray(tpl_rgba.getchannel("A")) > 8
        cutout = white_to_rgba(rgb)
        (iou0, s0, tx0, ty0), init, (lm_r, lm_t) = register(cutout, tpl_mask, refine=False)
        bl = body_landmarks(fg_mask(cutout), s0, tx0, ty0, manifest["views"][v])
        pre[v] = {"src": src, "rgb": rgb, "tpl_mask": tpl_mask, "cutout": cutout, "init": init,
                  "lm_r": lm_r, "lm_t": lm_t, "bl": bl}
    rel_ws = {v: pre[v]["bl"]["head_w"] / float(pre[v]["bl"]["body_h"]) for v in views}
    mean_rel = float(np.mean(list(rel_ws.values())))
    # weight 0.5 on relative head width (geometric mix), capped to +-3% so body height stays close
    ks = {v: float(np.clip(np.sqrt(mean_rel / rel_ws[v]), 0.97, 1.03)) if size_balance else 1.0 for v in views}

    norm_meta = {}
    frames: dict[str, Image.Image] = {}
    tpl_masks: dict[str, np.ndarray] = {}
    rows = []
    for v in views:
        p = pre[v]
        tpl_mask, cutout, lm_t, bl = p["tpl_mask"], p["cutout"], p["lm_t"], p["bl"]
        k = ks[v]
        s = lm_t["h"] * k / float(bl["body_h"])
        tx = lm_t["legs_cx"] - s * p["lm_r"]["legs_cx"]
        ty = lm_t["y1"] - s * float(bl["sole"])
        iou = mask_iou(cutout, tpl_mask, s, tx, ty)
        frame = compose(cutout, s, tx, ty, 2048)
        frames[v] = frame
        tpl_masks[v] = tpl_mask
        frame.save(out_dir / f"{v}.png")
        fm = fg_mask(frame)
        ys, xs = np.nonzero(fm)
        tpb = np.nonzero(tpl_mask)
        row = {
            "source": str(p["src"]),
            "scale_rst_to_canvas_px": round(s, 4),
            "tx": round(tx, 2), "ty": round(ty, 2),
            "size_balance_k": round(k, 4),
            "rel_head_width": round(float(rel_ws[v]), 4),
            "body_height_px_out": round(float(s * bl["body_h"]), 1),
            "head_width_px_out": round(float(s * bl["head_w"]), 1),
            "sole_y_out": round(float(s * bl["sole"] + ty), 1),
            "iou_vs_guide": round(iou, 4),
            "init_scale": round(p["init"][0], 4), "init_tx": round(p["init"][1], 2), "init_ty": round(p["init"][2], 2),
            "frame_bbox": [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())],
            "guide_bbox": [int(tpb[1].min()), int(tpb[0].min()), int(tpb[1].max()), int(tpb[0].max())],
            "frame_height_px": int(ys.max() - ys.min() + 1),
            "frame_center_x": round((float(xs.min()) + float(xs.max())) / 2.0, 1),
            "bottom_margin_px": int(2047 - ys.max()),
            "top_margin_px": int(ys.min()),
            "left_margin_px": int(xs.min()),
            "right_margin_px": int(2047 - xs.max()),
        }
        norm_meta[v] = row
        rows.append((v, row))
        print(f"{v:8s} IoU={iou:.3f} scale={s:.4f} k={k:.3f} body_h={row['body_height_px_out']:.0f} "
              f"head_w={row['head_width_px_out']:.0f} sole_y={row['sole_y_out']:.0f} "
              f"bbox={row['frame_bbox']}", flush=True)

    (out_dir / "normalization.json").write_text(json.dumps(norm_meta, indent=2), encoding="utf-8")
    make_sheets(frames, tpl_masks, sheets_dir)
    # table for the report
    lines = ["| view | k (size balance) | body height px | head width px | sole y | IoU vs guide | top/bottom margin | left/right margin | frame bbox (2048) |",
             "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"]
    for v, r in rows:
        lines.append(f"| {v} | {r['size_balance_k']:.3f} | {r['body_height_px_out']:.0f} | {r['head_width_px_out']:.0f} | {r['sole_y_out']:.0f} | "
                     f"{r['iou_vs_guide']:.3f} | {r['top_margin_px']}/{r['bottom_margin_px']} | {r['left_margin_px']}/{r['right_margin_px']} | {r['frame_bbox']} |")
    (sheets_dir / "normalization_table.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("WROTE", out_dir / "normalization.json")


if __name__ == "__main__":
    main()
