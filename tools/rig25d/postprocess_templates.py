"""Post-process the 3D-guided template passes:
  - generate lineart.png (depth + normal + silhouette edge detection) and preview composites
  - merge render anchors/layer order into manifest.json
  - build contact sheets (7-view turnaround + layer sheets)

Usage (system python, needs numpy + Pillow):
  python tools/rig25d/postprocess_templates.py --dir build/rig25d/templates --sheets docs/renders/demon_girl/rig25d/templates
"""
from __future__ import annotations

import argparse
import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

LINE_RGB = np.array([0.085, 0.052, 0.130], dtype=np.float32)   # dark plum line art colour
WHITE = np.array([1.0, 1.0, 1.0], dtype=np.float32)


def load_rgba(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGBA"), dtype=np.float32) / 255.0


def save_rgba(path: Path, arr: np.ndarray):
    a = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(a, "RGBA").save(path)


def save_rgb(path: Path, arr: np.ndarray):
    a = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(a, "RGB").save(path)


def shift(arr, dy, dx):
    return np.roll(np.roll(arr, -dy, axis=0), -dx, axis=1)


def erode(mask: np.ndarray, k: int = 1) -> np.ndarray:
    out = mask.copy()
    for _ in range(k):
        out = out & shift(out, 1, 0) & shift(out, -1, 0) & shift(out, 0, 1) & shift(out, 0, -1)
    return out


def dilate(mask: np.ndarray, k: int = 1) -> np.ndarray:
    out = mask.copy()
    for _ in range(k):
        out = out | shift(out, 1, 0) | shift(out, -1, 0) | shift(out, 0, 1) | shift(out, 0, -1)
    return out


def box3(a: np.ndarray) -> np.ndarray:
    return (a + shift(a, 1, 0) + shift(a, -1, 0) + shift(a, 0, 1) + shift(a, 0, -1)
            + shift(shift(a, 1, 0), 0, 1) + shift(shift(a, 1, 0), 0, -1)
            + shift(shift(a, -1, 0), 0, 1) + shift(shift(a, -1, 0), 0, -1)) / 9.0


def make_lineart(col: np.ndarray, nrm: np.ndarray, dep: np.ndarray, scale: float):
    """Return (lineart RGBA, preview flat+lines RGB, flat on white RGB)."""
    h, w = col.shape[:2]
    col_prem = np.clip(col[..., :3], 0.0, 1.0)
    alpha = np.clip(col[..., 3], 0.0, 1.0)
    solid = alpha > 0.5

    d = dep[..., 0]
    n = nrm[..., :3] * 2.0 - 1.0
    n = n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-5)

    depth_thr = 0.014
    normal_dot_thr = 0.70
    d_edge = np.zeros_like(solid)
    n_edge = np.zeros_like(solid)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        nsm = shift(solid, dy, dx)
        valid = solid & nsm
        dnb = shift(d, dy, dx)
        nnb = shift(n, dy, dx)
        d_edge |= valid & (np.abs(d - dnb) > depth_thr)
        dot = (n * nnb).sum(axis=2)
        n_edge |= valid & (dot < normal_dot_thr)

    sil_thick = 2 if scale >= 0.75 else 1
    silhouette = solid & ~erode(solid, sil_thick)
    line_bin = silhouette | dilate(d_edge, 1 if scale >= 0.75 else 0) | n_edge
    # keep a tiny bit outside for smooth AA, then soften
    line_f = line_bin.astype(np.float32)
    line_f = np.clip(box3(line_f) * 2.35, 0.0, 1.0) * 0.92

    # line art RGBA
    line_rgba = np.zeros((h, w, 4), dtype=np.float32)
    line_rgba[..., :3] = LINE_RGB
    line_rgba[..., 3] = line_f

    # flat colour composited on white
    flat_white = col_prem * alpha[..., None] + WHITE * (1.0 - alpha[..., None])
    # preview: lines over flat-on-white
    preview = flat_white * (1.0 - line_f[..., None]) + LINE_RGB * line_f[..., None]
    return line_rgba, preview, flat_white


def make_sheet(paths, labels, cols: int, cell_w: int, out_path: Path, bg=(236, 233, 244)):
    font = None
    for fp in (r"C:\Windows\Fonts\consola.ttf", r"C:\Windows\Fonts\arial.ttf"):
        if Path(fp).exists():
            font = ImageFont.truetype(fp, max(12, cell_w // 26))
            break
    if not paths:
        return
    first = Image.open(paths[0]).convert("RGB")
    ratio = first.height / first.width
    cell_h = int(round(cell_w * ratio))
    rows = (len(paths) + cols - 1) // cols
    pad_top = 22
    sheet = Image.new("RGB", (cols * cell_w, rows * (cell_h + pad_top)), (22, 18, 32))
    dr = ImageDraw.Draw(sheet)
    for i, (p, lb) in enumerate(zip(paths, labels)):
        if not Path(p).exists():
            continue
        im = Image.open(p).convert("RGB")
        im = im.resize((cell_w, cell_h), Image.LANCZOS)
        x = (i % cols) * cell_w
        y = (i // cols) * (cell_h + pad_top)
        sheet.paste(im, (x, y + pad_top))
        dr.text((x + 6, y + 3), lb, fill=(238, 228, 255), font=font)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path)
    print("SHEET", out_path, sheet.size)


def process_view(view_dir: Path, canvas: int) -> dict:
    scale = canvas / 2048.0
    col = load_rgba(view_dir / "color.png")
    nrm = load_rgba(view_dir / "normal.png")
    dep = load_rgba(view_dir / "depth.png")
    line_rgba, preview, flat_white = make_lineart(col, nrm, dep, scale)
    save_rgba(view_dir / "lineart.png", line_rgba)
    save_rgb(view_dir / "preview_flat_lineart.png", preview)
    save_rgb(view_dir / "color_on_white.png", flat_white)
    out = {
        "files": {
            "color": "color.png", "normal": "normal.png", "depth": "depth.png",
            "lineart": "lineart.png", "preview": "preview_flat_lineart.png",
            "color_on_white": "color_on_white.png",
        }
    }
    # layer files on disk
    ldir = view_dir / "layers"
    if ldir.exists():
        out["layer_files"] = sorted(p.name for p in ldir.glob("*.png"))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default="build/rig25d/templates")
    ap.add_argument("--sheets", default="docs/renders/demon_girl/rig25d/templates")
    ap.add_argument("--views", default="")
    args = ap.parse_args()
    root = Path(args.dir).resolve()
    sheets = Path(args.sheets).resolve()
    render_manifest_p = root / "manifest_render.json"
    render_manifest = json.loads(render_manifest_p.read_text(encoding="utf-8")) if render_manifest_p.exists() else {"views": {}}
    canvas = int(render_manifest.get("canvas", 2048))

    view_names = [n for n in render_manifest.get("views", {}).keys() if (root / n / "color.png").exists()]
    if args.views:
        wanted = [v.strip() for v in args.views.split(",") if v.strip()]
        view_names = [n for n in view_names if n in wanted]
    manifest = dict(render_manifest)
    manifest["views"] = {}
    for name in view_names:
        vdir = root / name
        info = dict(render_manifest["views"].get(name, {}))
        info.update(process_view(vdir, canvas))
        manifest["views"][name] = info
        print("POST", name)
    (root / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print("WROTE", root / "manifest.json")

    # ---- contact sheets ----
    order7 = [n for n in ("aim_m72", "aim_m48", "aim_m24", "aim_0", "aim_p24", "aim_p48", "aim_p72") if (root / n / "preview_flat_lineart.png").exists()]
    if order7:
        # 7-view turnaround: flat+line preview (row1) and flat colour only (row2)
        make_sheet([root / n / "preview_flat_lineart.png" for n in order7], [n + " (flat+lines)" for n in order7], 4, 460, sheets / "sheet_7dir_flat_lineart.png")
        make_sheet([root / n / "color_on_white.png" for n in order7], [n + " (flat colour)" for n in order7], 4, 460, sheets / "sheet_7dir_flat_colour.png")
        make_sheet([root / n / "lineart.png" for n in order7], [n + " (lineart RGBA)" for n in order7], 4, 460, sheets / "sheet_7dir_lineart.png")
    # layer sheets for aim_0 (and any view with layers)
    for name in view_names:
        ldir = root / name / "layers"
        if not ldir.exists():
            continue
        info = manifest["views"].get(name, {})
        layers = info.get("layers", [])
        ordered = [Path(l["file"]).stem for l in sorted(layers, key=lambda d: d.get("draw_rank", 99))] if layers else []
        extra = [n for n in ("Staff_shaft", "Staff_orb", "Staff_gem") if (ldir / f"{n}.png").exists()]
        names = (ordered or sorted(p.stem for p in ldir.glob("*.png"))) + [e for e in extra if e not in ordered]
        paths = [ldir / f"{n}.png" for n in names]
        # composite each layer on light bg for visibility
        tmp = []
        for i, p in enumerate(paths):
            if not p.exists():
                continue
            im = Image.open(p).convert("RGBA")
            bg = Image.new("RGBA", im.size, (255, 255, 255, 255))
            bg.alpha_composite(im)
            cp = root / name / f"_layer_preview_{i:02d}.png"
            bg.convert("RGB").save(cp)
            tmp.append(cp)
        make_sheet(tmp, names, 4, 420, sheets / f"sheet_layers_{name}.png")
        for cp in tmp:
            cp.unlink()


if __name__ == "__main__":
    main()
