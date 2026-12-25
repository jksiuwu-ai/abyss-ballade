#!/usr/bin/env python3
"""Restyle a 3D-guided template pass into a polished 2D anime cel illustration using the local
ComfyUI Qwen-Image-Edit-2511 model (no external APIs).

The 3D template (flat colour + lineart preview) locks pose / silhouette / angle / staff side /
layout; the optional reference cell carries the target illustration style & character design.

Usage:
  python tools/rig25d/restyle_with_qwen.py --view aim_0 --guide build/rig25d/templates/aim_0/preview_flat_lineart.png \
      --ref assets/characters/demon_girl/turnaround_3d_ref/cells/aim_0.png --seeds 101,202 --out build/rig25d/restyle
"""
from __future__ import annotations

import argparse
import json
import shutil
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[2]
COMFY = "http://127.0.0.1:8188"
COMFY_INPUT = Path(r"D:\Comfy-Desktop\ComfyUI-Shared\input")
CLIENT_ID = str(uuid.uuid4())

DEFAULT_PROMPT = (
    "Repaint this exact character as a polished commercial Japanese anime cel illustration — same pose, "
    "same silhouette, same camera angle, same layout, same costume design and same colours; do not move, "
    "resize or redesign anything. Keep the character on a pure white background with no cast shadow.\n"
    "Lineart: clean, crisp dark plum-black tapered ink lines with confident anime stroke weight, slightly "
    "thicker on outer silhouettes, fine lines for hair strands and fabric folds.\n"
    "Colouring: rich layered cel shading with soft gradients — long straight black hair with a broken "
    "grey-lavender highlight band across the crown, subtle violet sheen, purple-to-pink gradient tips and "
    "individually pointed layered hair strands with fine strand lines; curved violet horns with a glossy "
    "bright-violet highlight; large expressive violet eyes with layered gradient iris, dark pupil and crisp "
    "white highlights; soft cheek blush; off-shoulder dark grey-purple gothic dress with a detailed corset "
    "lacing panel on the back, black ribbon bow at the waist with long hanging tails, gathered bell sleeves "
    "with flared cuffs, two-tier ruffled skirt with crisp ruffle folds, long asymmetric side drape panels "
    "with small silver cross charms on chains; bat wings with dark plum membrane, visible ribs and lighter "
    "hue near the edges; thigh-high sheer dark stockings with subtle highlight; chunky black platform boots "
    "with straps, buckles and glossy leather highlights; black clawed staff held in her right hand on the "
    "viewer's right, with a glowing magenta orb (bright core, white specular highlight, soft rim glow) "
    "inside the crescent claw and a small pink gem below it.\n"
    "Match the drawing quality, line weight and colour richness of the attached reference illustration. "
    "No text, no watermark, no border, no extra props."
)


def http_json(url: str, data: dict | None = None, timeout: float = 60.0):
    if data is not None:
        body = json.dumps(data).encode("utf-8")
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    else:
        req = urllib.request.Request(url)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def build_graph(guide_name: str, ref_names: list[str], prompt: str, seed: int, size: int, steps: int, cfg: float,
                prefix: str, mask_name: str | None = None):
    graph = {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "qwen_image_edit_2511_fp8_e4m3fn.safetensors", "weight_dtype": "default"}},
        "3": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.1}},
        "4": {"class_type": "CFGNorm", "inputs": {"model": ["3", 0], "strength": 1.0}},
        "5": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_2.5_vl_7b_fp8_scaled.safetensors", "type": "qwen_image", "device": "default"}},
        "6": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_vae.safetensors"}},
        "7": {"class_type": "LoadImage", "inputs": {"image": guide_name}},
        "8": {"class_type": "ImageScale", "inputs": {"image": ["7", 0], "upscale_method": "lanczos", "width": size, "height": size, "crop": "disabled"}},
        "9": {"class_type": "TextEncodeQwenImageEditPlus", "inputs": {"clip": ["5", 0], "vae": ["6", 0], "image1": ["8", 0], "prompt": prompt}},
        "10": {"class_type": "TextEncodeQwenImageEditPlus", "inputs": {"clip": ["5", 0], "vae": ["6", 0], "image1": ["8", 0], "prompt": ""}},
        "11": {"class_type": "FluxKontextMultiReferenceLatentMethod", "inputs": {"conditioning": ["9", 0], "reference_latents_method": "index_timestep_zero"}},
        "12": {"class_type": "FluxKontextMultiReferenceLatentMethod", "inputs": {"conditioning": ["10", 0], "reference_latents_method": "index_timestep_zero"}},
        "13": {"class_type": "VAEEncode", "inputs": {"pixels": ["8", 0], "vae": ["6", 0]}},
        "14": {"class_type": "KSampler", "inputs": {"model": ["4", 0], "seed": seed, "steps": steps, "cfg": cfg, "sampler_name": "euler", "scheduler": "simple", "positive": ["11", 0], "negative": ["12", 0], "latent_image": ["13", 0], "denoise": 1.0}},
        "15": {"class_type": "VAEDecode", "inputs": {"samples": ["14", 0], "vae": ["6", 0]}},
        "16": {"class_type": "SaveImage", "inputs": {"images": ["15", 0], "filename_prefix": prefix}},
    }
    if mask_name:
        graph["17"] = {"class_type": "LoadImageMask", "inputs": {"image": mask_name, "channel": "red"}}
        graph["18"] = {"class_type": "SetLatentNoiseMask", "inputs": {"samples": ["13", 0], "mask": ["17", 0]}}
        graph["14"]["inputs"]["latent_image"] = ["18", 0]
    for i, ref_name in enumerate(ref_names[:2]):
        node = f"7{'bc'[i]}"
        key = f"image{i + 2}"
        graph[node] = {"class_type": "LoadImage", "inputs": {"image": ref_name}}
        graph["9"]["inputs"][key] = [node, 0]
        graph["10"]["inputs"][key] = [node, 0]
    return graph


def wait_for_job(pid: str, timeout: float):
    t0 = time.time()
    while True:
        time.sleep(2.0)
        try:
            hist = http_json(f"{COMFY}/history/{pid}", timeout=30)
        except Exception as e:
            print("  history poll error:", e, flush=True)
            continue
        if pid in hist:
            return hist[pid]
        if time.time() - t0 > timeout:
            raise TimeoutError(f"job {pid} exceeded {timeout}s")
        if int(time.time() - t0) % 20 < 2:
            print("  waiting %.0fs" % (time.time() - t0), flush=True)


def restyle_one(guide: Path, refs: list[Path], out_path: Path, view: str, seed: int, size: int, steps: int,
                cfg: float, prompt: str, timeout: float, force: bool, mask: Path | None = None):
    if out_path.exists() and not force:
        print("SKIP existing", out_path)
        return True
    tag = f"r25d_{view}_s{seed}"
    COMFY_INPUT.mkdir(parents=True, exist_ok=True)
    guide_name = f"{tag}_guide.png"
    shutil.copyfile(guide, COMFY_INPUT / guide_name)
    mask_name = None
    if mask is not None and mask.exists():
        mask_name = f"{tag}_mask.png"
        shutil.copyfile(mask, COMFY_INPUT / mask_name)
    ref_names = []
    for k, ref in enumerate(refs[:2]):
        if ref is not None and ref.exists():
            rn = f"{tag}_ref{k + 1}{ref.suffix.lower()}"
            shutil.copyfile(ref, COMFY_INPUT / rn)
            ref_names.append(rn)
    graph = build_graph(guide_name, ref_names, prompt, seed, size, steps, cfg, f"r25d/restyle/{tag}", mask_name)
    print("SUBMIT", view, "seed", seed, "size", size, "steps", steps, "cfg", cfg, "refs", ref_names,
          "mask", mask_name, flush=True)
    t0 = time.time()
    try:
        resp = http_json(f"{COMFY}/prompt", {"prompt": graph, "client_id": CLIENT_ID}, timeout=60)
    except urllib.error.HTTPError as e:
        print("HTTP ERROR", e.code, e.read().decode("utf-8", "replace")[:1500], flush=True)
        return False
    if resp.get("node_errors"):
        print("NODE ERRORS", json.dumps(resp["node_errors"])[:1500], flush=True)
    pid = resp["prompt_id"]
    entry = wait_for_job(pid, timeout)
    status = entry.get("status", {})
    if status.get("status_str") != "success":
        print("FAILED", status.get("status_str"), json.dumps(status.get("messages", []))[:1200], flush=True)
        return False
    images = []
    for node_out in entry.get("outputs", {}).values():
        images.extend(node_out.get("images", []))
    if not images:
        print("FAILED no images", flush=True)
        return False
    im = images[0]
    qs = urllib.parse.urlencode({"filename": im["filename"], "subfolder": im.get("subfolder", ""), "type": im.get("type", "output")})
    data = urllib.request.urlopen(f"{COMFY}/view?{qs}", timeout=120).read()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(data)
    elapsed = round(time.time() - t0, 1)
    print("SAVED", out_path, len(data), "bytes in", elapsed, "s", flush=True)
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--view", default="aim_0")
    ap.add_argument("--guide", default="")
    ap.add_argument("--ref", default="")
    ap.add_argument("--refs", default="", help="extra comma-separated reference images (image2, image3)")
    ap.add_argument("--seeds", default="101")
    ap.add_argument("--size", type=int, default=1024)
    ap.add_argument("--steps", type=int, default=28)
    ap.add_argument("--cfg", type=float, default=4.0)
    ap.add_argument("--prompt", default=DEFAULT_PROMPT)
    ap.add_argument("--prompt-file", default="")
    ap.add_argument("--mask", default="", help="optional inpaint mask PNG (white = regenerate region)")
    ap.add_argument("--out", default=str(REPO / "build" / "rig25d" / "restyle"))
    ap.add_argument("--timeout", type=float, default=1200.0)
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    guide = Path(args.guide) if args.guide else REPO / "build" / "rig25d" / "templates" / args.view / "preview_flat_lineart.png"
    refs = [Path(p) for p in ([args.ref] + args.refs.split(",")) if p.strip()]
    mask = Path(args.mask) if args.mask else None
    prompt = Path(args.prompt_file).read_text(encoding="utf-8") if args.prompt_file else args.prompt
    out_dir = Path(args.out)
    seeds = [int(s) for s in args.seeds.split(",") if s.strip()]
    ok = 0
    for sd in seeds:
        out_path = out_dir / f"{args.view}_s{sd}.png"
        if restyle_one(guide, refs, out_path, args.view, sd, args.size, args.steps, args.cfg, prompt, args.timeout, args.force, mask):
            ok += 1
    print("RESTYLE_DONE ok=%d/%d" % (ok, len(seeds)))


if __name__ == "__main__":
    main()
