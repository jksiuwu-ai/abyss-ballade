#!/usr/bin/env python3
"""Phase C post-processing for selected demon-girl directions via ComfyUI.

Steps:
  upscale : RealESRGAN_x4plus_anime_6B 4x + Lanczos downsample -> 2x (2048x3072)
  matte   : BiRefNetRMBG (RGBA, refine_foreground) + scatter/halo cleanup -> transparent PNG

Selection comes from `selected` in tools/comfyui/workflows/demon_girl_directions.json.
"""
from __future__ import annotations

import argparse
import copy
import datetime as dt
import io
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

PROJECT = Path(__file__).resolve().parents[2]
DEFAULT_CFG = PROJECT / "tools" / "comfyui" / "workflows" / "demon_girl_directions.json"
DEFAULT_COMFY_INPUT = Path(r"D:\Comfy-Desktop\ComfyUI-Shared\input")
DIRS = PROJECT / "assets" / "characters" / "demon_girl" / "directions"
SLUG = {"aim_-65": "aim_m65", "aim_-35": "aim_m35", "aim_0": "aim_0", "aim_+35": "aim_p35", "aim_+65": "aim_p65", "front": "front"}
ORDER = ["aim_-65", "aim_-35", "aim_0", "aim_+35", "aim_+65", "front"]
CLIENT_ID = str(uuid.uuid4())


def http_json(url: str, data: dict | None = None, timeout: float = 60.0) -> dict:
    if data is not None:
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    else:
        req = urllib.request.Request(url)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def submit_and_wait(base: str, graph: dict, timeout: float, label: str) -> list[dict]:
    t0 = time.time()
    try:
        resp = http_json(f"{base}/prompt", {"prompt": graph, "client_id": CLIENT_ID})
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        raise RuntimeError(f"{label}: HTTP {e.code}: {body[:2000]}")
    if resp.get("node_errors"):
        raise RuntimeError(f"{label}: node_errors {json.dumps(resp['node_errors'], ensure_ascii=False)[:2000]}")
    pid = resp["prompt_id"]
    print(f"  queued {label} prompt_id={pid}", flush=True)
    last_note = -1
    while True:
        time.sleep(2.0)
        hist = http_json(f"{base}/history/{pid}", timeout=30)
        if pid in hist:
            entry = hist[pid]
            status = entry.get("status", {})
            if status.get("status_str") != "success":
                raise RuntimeError(f"{label}: status={status.get('status_str')} messages={json.dumps(status.get('messages', []), ensure_ascii=False)[:2500]}")
            images = []
            for node_out in entry.get("outputs", {}).values():
                images.extend(node_out.get("images", []))
            print(f"  done {label} in {time.time() - t0:.1f}s", flush=True)
            return images
        elapsed = time.time() - t0
        if int(elapsed) // 20 != last_note:
            last_note = int(elapsed) // 20
            print(f"    waiting {elapsed:.0f}s", flush=True)
        if elapsed > timeout:
            raise TimeoutError(f"{label}: exceeded {timeout}s")


def fetch_image(base: str, im: dict) -> bytes:
    qs = urllib.parse.urlencode({"filename": im["filename"], "subfolder": im.get("subfolder", ""), "type": im.get("type", "output")})
    return urllib.request.urlopen(f"{base}/view?{qs}", timeout=180).read()


def graph_upscale(input_name: str, prefix: str, model_name: str) -> dict:
    return {
        "1": {"class_type": "LoadImage", "inputs": {"image": input_name}},
        "2": {"class_type": "UpscaleModelLoader", "inputs": {"model_name": model_name}},
        "3": {"class_type": "ImageUpscaleWithModel", "inputs": {"upscale_model": ["2", 0], "image": ["1", 0]}},
        "4": {"class_type": "ImageScale", "inputs": {"image": ["3", 0], "upscale_method": "lanczos", "width": 2048, "height": 3072, "crop": "disabled"}},
        "5": {"class_type": "SaveImage", "inputs": {"images": ["4", 0], "filename_prefix": prefix}},
    }


def graph_matte(input_name: str, prefix: str, model_name: str) -> dict:
    return {
        "1": {"class_type": "LoadImage", "inputs": {"image": input_name}},
        "2": {
            "class_type": "BiRefNetRMBG",
            "inputs": {
                "image": ["1", 0], "model": model_name, "sensitivity": 1.0, "mask_blur": 0,
                "mask_offset": 0, "invert_output": False, "refine_foreground": True,
                "unload_model": False, "background": "Alpha",
            },
        },
        "3": {"class_type": "SaveImage", "inputs": {"images": ["2", 0], "filename_prefix": prefix + "_rgba"}},
        "4": {"class_type": "SaveImage", "inputs": {"images": ["2", 2], "filename_prefix": prefix + "_mask"}},
    }


def save_cfg(path: Path, cfg: dict) -> None:
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def run_upscale(directions: list[str], cfg: dict, cfg_path: Path, base: str, input_dir: Path, force: bool) -> None:
    selected = cfg.get("selected", {})
    model_name = cfg.get("post", {}).get("upscale_model", "RealESRGAN_x4plus_anime_6B.pth")
    for d in directions:
        sel = selected.get(d, {})
        raw_src = sel.get("raw_source")
        if not raw_src:
            print(f"SKIP upscale {d}: no selected.raw_source"); continue
        raw_path = DIRS / "raw" / f"{d}.png"
        raw2_path = DIRS / "raw_2x" / f"{d}.png"
        raw_path.parent.mkdir(parents=True, exist_ok=True)
        raw2_path.parent.mkdir(parents=True, exist_ok=True)
        if not raw_path.exists() or force:
            shutil.copyfile(PROJECT / raw_src, raw_path)
        if raw2_path.exists() and not force:
            with Image.open(raw2_path) as im:
                if im.size == (2048, 3072):
                    print(f"SKIP upscale {d}: {raw2_path.relative_to(PROJECT)} exists {im.size}")
                    continue
        slug = SLUG[d]
        in_name = f"dg_raw_{slug}.png"
        shutil.copyfile(raw_path, input_dir / in_name)
        print(f"UPSCALE {d} <- {raw_src}", flush=True)
        prefix = f"demon_girl/upscale/{slug}_2x"
        graph = graph_upscale(in_name, prefix, model_name)
        images = submit_and_wait(base, graph, 900, f"upscale:{d}")
        if not images:
            raise RuntimeError(f"no output for upscale {d}")
        data = fetch_image(base, images[0])
        raw2_path.write_bytes(data)
        with Image.open(raw2_path) as im:
            w, h = im.size
            mode = im.mode
        if (w, h) != (2048, 3072):
            raise RuntimeError(f"upscale {d}: unexpected size {w}x{h}")
        post = cfg.setdefault("post_runs", {}).setdefault("upscale", {})
        post[d] = {"model": model_name, "source": raw_src, "raw": str(raw_path.relative_to(PROJECT)).replace("\\", "/"),
                   "raw_2x": str(raw2_path.relative_to(PROJECT)).replace("\\", "/"), "width": w, "height": h, "mode": mode,
                   "completed_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")}
        save_cfg(cfg_path, cfg)
        print(f"  saved {raw2_path.relative_to(PROJECT)} {w}x{h} {len(data)} bytes", flush=True)


def clean_component_alpha(alpha: np.ndarray) -> tuple[np.ndarray, dict]:
    """Keep the main connected subject plus detached pieces close to its bbox; drop stray icons."""
    h, w = alpha.shape
    mask = alpha > 0.08
    labels, n = ndimage.label(mask)
    if n <= 1:
        return alpha, {"components": int(n), "removed": 0}
    areas = ndimage.sum(np.ones_like(labels, dtype=np.float32), labels, index=np.arange(1, n + 1))
    largest_idx = int(np.argmax(areas)) + 1
    ys, xs = np.where(labels == largest_idx)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    margin_x, margin_y = int(w * 0.06), int(h * 0.05)
    keep = np.zeros(n + 1, dtype=bool)
    keep[largest_idx] = True
    removed = 0
    for idx in range(1, n + 1):
        if idx == largest_idx:
            continue
        cy, cx = ndimage.center_of_mass(labels == idx)
        if x0 - margin_x <= cx <= x1 + margin_x and y0 - margin_y <= cy <= y1 + margin_y and areas[idx - 1] >= 24:
            keep[idx] = True
        else:
            removed += 1
    keep_mask = keep[labels]
    # Keep soft edge pixels attached to kept components (dilate the kept binary region slightly).
    keep_soft = ndimage.binary_dilation(keep_mask, iterations=2)
    out = alpha.copy()
    out[~keep_soft] = 0.0
    out[out < 0.015] = 0.0
    return out, {"components": int(n), "removed": int(removed), "largest_area": int(areas[largest_idx - 1])}


def decontaminate_edges(rgb: np.ndarray, alpha: np.ndarray) -> tuple[np.ndarray, int]:
    """Replace bright semi-transparent fringe pixels with the nearest fully opaque interior colour."""
    opaque = alpha >= 0.985
    if opaque.sum() < 100:
        return rgb, 0
    edge = (alpha > 0.0) & (alpha < 0.985)
    if not edge.any():
        return rgb, 0
    dist, idx = ndimage.distance_transform_edt(~opaque, return_indices=True)
    near_rgb = rgb[idx[0], idx[1]]
    lum = rgb.mean(axis=2)
    near_lum = near_rgb.mean(axis=2)
    # Only touch edge pixels that are noticeably lighter than their opaque neighbour (white/grey halo).
    fix = edge & (dist <= 6.0) & (lum > near_lum + 8.0)
    out = rgb.copy()
    out[fix] = near_rgb[fix]
    return out, int(fix.sum())


def make_preview(final_rgba: Image.Image, out_path: Path) -> None:
    w, h = final_rgba.size
    scale = 512.0 / w
    sm = final_rgba.resize((512, int(round(h * scale))), Image.LANCZOS)
    preview = Image.new("RGB", (sm.width * 2 + 12, sm.height), (10, 8, 14))
    dark = Image.new("RGBA", sm.size, (24, 20, 34, 255)); dark.alpha_composite(sm)
    light = Image.new("RGBA", sm.size, (244, 241, 248, 255)); light.alpha_composite(sm)
    preview.paste(dark.convert("RGB"), (0, 0)); preview.paste(light.convert("RGB"), (sm.width + 12, 0))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    preview.save(out_path, "PNG")


def run_matte(directions: list[str], cfg: dict, cfg_path: Path, base: str, input_dir: Path, force: bool, model_name: str) -> None:
    for d in directions:
        raw2_path = DIRS / "raw_2x" / f"{d}.png"
        if not raw2_path.exists():
            print(f"SKIP matte {d}: missing {raw2_path}"); continue
        final_path = DIRS / f"{d}.png"
        raw_matte = DIRS / "raw_matte"
        raw_matte.mkdir(parents=True, exist_ok=True)
        preview_path = DIRS / "matte_previews" / f"{d}.png"
        if final_path.exists() and not force and cfg.get("post_runs", {}).get("matte", {}).get(d, {}).get("status") == "done":
            print(f"SKIP matte {d}: already done")
            continue
        slug = SLUG[d]
        in_name = f"dg_2x_{slug}.png"
        shutil.copyfile(raw2_path, input_dir / in_name)
        print(f"MATTE {d} model={model_name}", flush=True)
        prefix = f"demon_girl/matte/{slug}"
        graph = graph_matte(in_name, prefix, model_name)
        images = submit_and_wait(base, graph, 1800, f"matte:{d}")
        rgba_img = None
        mask_img = None
        for im in images:
            fn = im.get("filename", "")
            data = fetch_image(base, im)
            if fn.startswith(f"{slug}_mask") or "_mask" in fn:
                mask_img = Image.open(io.BytesIO(data))
                mask_img.save(raw_matte / f"{slug}_mask.png")
            else:
                rgba_img = Image.open(io.BytesIO(data))
                rgba_img.save(raw_matte / f"{slug}_fg.png")
        if rgba_img is None:
            raise RuntimeError(f"matte {d}: no foreground image returned ({images})")
        rgba_img.load()
        if rgba_img.mode == "RGBA":
            rgb = np.array(rgba_img.convert("RGB"), dtype=np.float32)
            alpha = np.array(rgba_img.getchannel("A"), dtype=np.float32) / 255.0
            alpha_source = "BiRefNetRMBG RGBA output"
        elif mask_img is not None:
            rgb = np.array(rgba_img.convert("RGB"), dtype=np.float32)
            a_im = mask_img.convert("L").resize(rgba_img.size, Image.LANCZOS)
            alpha = np.array(a_im, dtype=np.float32) / 255.0
            if (alpha > 0.5).mean() > 0.9:
                alpha = 1.0 - alpha
            alpha_source = "BiRefNetRMBG mask fallback"
        else:
            raise RuntimeError(f"matte {d}: non-RGBA foreground and no mask")
        alpha, comp_info = clean_component_alpha(alpha)
        rgb, decon_count = decontaminate_edges(rgb, alpha)
        arr = np.dstack([np.clip(rgb, 0, 255).astype(np.uint8), np.clip(alpha * 255.0 + 0.5, 0, 255).astype(np.uint8)])
        final_img = Image.fromarray(arr, mode="RGBA")
        final_img.save(final_path, "PNG")
        make_preview(final_img, preview_path)
        post = cfg.setdefault("post_runs", {}).setdefault("matte", {})
        post[d] = {
            "model": model_name, "alpha_source": alpha_source, "status": "done",
            "final": str(final_path.relative_to(PROJECT)).replace("\\", "/"),
            "preview": str(preview_path.relative_to(PROJECT)).replace("\\", "/"),
            "width": final_img.width, "height": final_img.height,
            "alpha_coverage": round(float((alpha > 0.5).mean()), 4),
            "alpha_components": comp_info, "edge_decontaminated_pixels": decon_count,
            "completed_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        }
        save_cfg(cfg_path, cfg)
        print(f"  saved {final_path.relative_to(PROJECT)} alpha_cov={post[d]['alpha_coverage']} components={comp_info} decon={decon_count}", flush=True)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default=str(DEFAULT_CFG))
    ap.add_argument("--step", choices=["upscale", "matte", "all"], default="all")
    ap.add_argument("--only", action="append", default=[])
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--model", default="", help="BiRefNet model name (default from config or BiRefNet-general)")
    ap.add_argument("--comfy-input-dir", default=str(DEFAULT_COMFY_INPUT))
    args = ap.parse_args()
    cfg_path = Path(args.config).resolve()
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    base = cfg["meta"]["comfyui_api"].rstrip("/")
    directions = [d for d in ORDER if d in cfg.get("selected", {})]
    if args.only:
        directions = [d for d in directions if d in args.only]
    if not directions:
        print("No selected directions found in config['selected']."); return 2
    stats = http_json(f"{base}/system_stats", timeout=10)
    print("COMFY", stats.get("system", {}).get("comfyui_version"), flush=True)
    input_dir = Path(args.comfy_input_dir)
    if args.step in ("upscale", "all"):
        run_upscale(directions, cfg, cfg_path, base, input_dir, args.force)
    if args.step in ("matte", "all"):
        model_name = args.model or cfg.get("post", {}).get("matte_model", "BiRefNet-general")
        run_matte(directions, cfg, cfg_path, base, input_dir, args.force, model_name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
