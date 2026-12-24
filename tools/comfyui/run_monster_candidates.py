#!/usr/bin/env python3
"""Phase E candidate generator for MONSTER_REDESIGN (local ComfyUI, Qwen Image Edit 2511).

For each monster: 4 candidates (1024^2, 1536x1024 or 2048x1536 final), transparent PNG.
Pipeline: rough guide -> Qwen edit (12 steps) -> optional RealESRGAN anime 4x + Lanczos downscale
-> white-background flood/guide mask -> 85%-width / baseline-normalized RGBA PNG.

Usage:
  python tools/comfyui/run_monster_candidates.py --only brute --candidates 1 --steps 12
  python tools/comfyui/run_monster_candidates.py --candidates 4 --steps 12 --force
"""
from __future__ import annotations

import argparse
import copy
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

import cv2
import numpy as np
from PIL import Image

PROJECT = Path(__file__).resolve().parents[2]
GUIDE_DIR = PROJECT / "docs" / "renders" / "monster_redesign" / "guides"
RAW_DIR = PROJECT / "docs" / "renders" / "monster_redesign" / "raw"
CAND_DIR = PROJECT / "assets" / "monsters" / "candidates"
MANIFEST = PROJECT / "docs" / "renders" / "monster_redesign" / "candidates_manifest.json"
COMFY_INPUT = Path(r"D:\Comfy-Desktop\ComfyUI-Shared\input")
BASE = "http://127.0.0.1:8188"
CLIENT_ID = str(uuid.uuid4())

STYLE = (
    "Turn this simple rough colour layout guide into a polished original anime game monster sprite. "
    "Keep the guide's pose, silhouette, placement, footprint and base slab; do not copy the crude guide style. "
    "{desc} "
    "Front view facing the viewer, slightly high-angle top-down game view, oversized expressive head, short thick limbs, "
    "body filling its footprint. Japanese Korean anime cel shading, flat colour blocks with two-tone hard-edged shadows, "
    "clean thick dark purple-brown outline, cool cyan rim light along the right edge, glowing eyes and core, crisp readable silhouette. "
    "Single creature only, pure white background, no text, no extra characters."
)

NEG = (
    "pixel art, voxel, realistic, photorealistic, painterly, soft gradient shading, thin limbs, realistic proportions, "
    "side view, back view, multiple separate monsters, multiple views, extra character, tiny duplicate figure, character sheet, "
    "cropped body, cropped head, out of frame, background scenery, watermark, text, signature, extra limbs, bad anatomy, "
    "3d render, plastic, gradient background, cast shadow, drop shadow, soft floor shadow, grey fog, white fog, glow aura behind character, "
    "background glow, halo behind figure, flat geometric primitive look, crude drawing, icon, sticker"
)

MONSTERS = [
    {
        "id": "mireling", "class": "M", "footprint": [1, 1], "name": "MIRELING",
        "gen": [1024, 1024], "final": [1024, 1024],
        "desc": (
            "A chibi swamp bog imp with an oversized wide frog-like head and a big toothy grin with two small ivory tusks, "
            "moss warts on its head and hood, large glowing amber eyes, dark teal moss hood and short tunic, "
            "short thick arms holding a chunky bog-wood club diagonally on the left side, short thick legs. "
            "The dark rounded square stone slab base has a glowing violet rim."
        ),
    },
    {
        "id": "skitter", "class": "S", "footprint": [1, 1], "name": "SKITTER",
        "gen": [1024, 1024], "final": [1024, 1024],
        "desc": (
            "A tiny chibi magenta imp runner with an oversized gleeful horned head, two stubby dark plum horns, "
            "big slanted glowing yellow eyes, a wide sharp-toothed grin, a small droplet body, two oversized sharp white claws "
            "on short thick arms, two small bat wings behind its back, short stubby legs. "
            "The dark rounded square stone slab base has a glowing violet rim and sits directly on clean flat white with no floor shadow. "
            "Pristine pure white background, absolutely no cast shadow, no grey haze, no fog and no glow aura behind the body."
        ),
    },
    {
        "id": "sporeling", "class": "S", "footprint": [1, 1], "name": "SPORELING",
        "gen": [1024, 1024], "final": [1024, 1024],
        "desc": (
            "A tiny round chibi mushroom spore sprite: an oversized fat orange mushroom cap with glowing yellow spots as its head, "
            "one huge round amber eye and a small open mouth under the cap, pale peach stubby body and short root feet, "
            "tiny stub arms, glowing orange-yellow spore caps. "
            "The dark rounded square stone slab base has a glowing violet rim."
        ),
    },
    {
        "id": "brute", "class": "L", "footprint": [2, 1], "name": "STONEBRUTE",
        "gen": [1152, 768], "final": [1536, 1024],
        "desc": (
            "A wide chunky chibi stone-armored ogre brute: squat trapezoid body made of violet-blue stone plates, "
            "two massive square stone pauldrons with glowing orange rivets, a small helmeted head with glowing amber eyes "
            "and two little tusks tucked between the shoulders, a glowing orange ember core in the chest, "
            "one huge stone slab shield on its left arm and a giant chipped stone mallet on its right arm, short thick legs. "
            "The wide dark rectangular stone slab base has a glowing orange rim."
        ),
    },
    {
        "id": "thorncast", "class": "M", "footprint": [1, 1], "name": "THORNCAST",
        "gen": [1024, 1024], "final": [1024, 1024],
        "desc": (
            "A slender chibi reed-hooded bog archer: a big pointed rustic reed hood with a tall amber leaf crest, "
            "large glowing amber eyes under the hood, short olive-green cloak and tunic, short thick arms holding "
            "a large living-wood thorn crossbow with a glowing amber bolt at its left side, a quiver of arrows on its back, short boots. "
            "The bow frame is clean open line art; the open spaces between the bow, bowstring and body stay clean background, with no white ribbons or filled patches. "
            "The dark rounded square stone slab base has a glowing cyan rim and sits on pristine flat white with no cast shadow."
        ),
    },
    {
        "id": "gloamjelly", "class": "L", "footprint": [2, 1], "name": "GLOAMJELLY",
        "gen": [1152, 768], "final": [1536, 1024],
        "desc": (
            "A wide squishy chibi abyssal slime blob: a broad pudding-shaped cyan-teal jelly body with a lighter glossy top, "
            "two sleepy half-closed glowing yellow-green eyes and a tiny mouth, a bright lime-green glowing nucleus in the centre, "
            "a large jagged glowing crack splitting the jelly from the top through the core, several clear bubbles, tiny stubby pseudopod arms. "
            "The wide dark rectangular stone slab base has a glowing violet rim."
        ),
    },
    {
        "id": "motejelly", "class": "S", "footprint": [1, 1], "name": "MOTEJELLY",
        "gen": [1024, 1024], "final": [1024, 1024],
        "desc": (
            "A mini chibi cyan slime droplet, the small child form of a larger slime: one huge glowing lime-green eye, "
            "a tiny dark mouth, a small bright crack on top of its head leaking lime light, short stubby pseudopod nubs, "
            "a bright lime nucleus glow. The dark rounded square stone slab base has a glowing violet rim."
        ),
    },
    {
        "id": "sporevent", "class": "XL", "footprint": [3, 1], "name": "SPOREVENT",
        "gen": [1152, 768], "final": [1536, 1024],
        "desc": (
            "A chibi three-headed fungal totem colony sharing one wide rectangular base: a tall central mushroom-priest head "
            "with a big pointed violet cap and one huge glowing orange eye, a shorter left mushroom head with one sleepy orange eye, "
            "a shorter right mushroom head with a toothy grin and two small eyes, thick stubby fungal stalks, "
            "a dark purple root-armor mass at the bottom, glowing orange spore vents, pink spore sacs and pale bone ribs. "
            "The wide dark rectangular stone slab base has a glowing violet rim."
        ),
    },
    {
        "id": "bog_tyrant", "class": "MINIBOSS", "footprint": [3, 2], "name": "BOG TYRANT",
        "gen": [1152, 864], "final": [2048, 1536],
        "desc": (
            "A huge chibi toad-ogre swamp tyrant king mini-boss: massive wide frog-like head with two big glowing yellow-green eyes, "
            "gigantic open mouth full of ivory teeth and golden fangs, a long moss beard, a reed-and-stone crown, "
            "squat wide green body with a layered mossy mantle and square rock shoulder armor, a huge left arm gripping a giant "
            "waterlogged stone warhammer, a right arm holding a cracked round wooden shield, short thick legs. "
            "The wide dark 3x2 stone slab base has a glowing crimson-red rim and small mossy corner stone pillars."
        ),
    },
    {
        "id": "thorn_oracle", "class": "MINIBOSS", "footprint": [4, 2], "name": "THORN ORACLE",
        "gen": [1152, 864], "final": [2048, 1536],
        "desc": (
            "A chibi antlered reed oracle high priest mini-boss: tall hooded head with a huge symmetrical thorn-antler crown, "
            "three glowing cyan eyes under the hood, a long triangular layered teal robe spreading wide across the base, "
            "short thick sleeves and hands, one hand holding a huge crescent thorn bow with pink string and a glowing cyan arrow, "
            "the other hand holding a floating glowing cyan oracle orb inside a halo, cyan rune diamonds down the robe front, "
            "two small obelisk shrines at the slab corners. The wide dark 4x2 stone slab base has a glowing crimson-red rim."
        ),
    },
    {
        "id": "gravemaw", "class": "BOSS", "footprint": [6, 3], "name": "GRAVEMAW",
        "gen": [1152, 864], "final": [2048, 1536],
        "desc": (
            "A colossal chibi abyssal horned priest-king final boss: huge pale bone mask head with multiple glowing magenta eyes "
            "and a long fanged mouth, enormous crescent horns stretching wide, a crystal crown, massive dark violet armored shoulders, "
            "a cracked abyssal gate wheel with glowing magenta eyes behind its back, a blazing magenta core in its chest with a bright pink heart, "
            "six chunky skeletal clawed arms reaching outward, a wide tattered ceremonial robe, glowing pink rune cracks on the slab. "
            "The huge dark 6x3 rectangular stone slab base has a glowing crimson-red rim."
        ),
    },
]


def http_json(url: str, data: dict | None = None, timeout: float = 60.0) -> dict:
    if data is not None:
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    else:
        req = urllib.request.Request(url)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def build_workflow(guide_comfy_name: str, prompt: str, negative: str, seed: int, gen: tuple[int, int],
                   final: tuple[int, int], steps: int, prefix: str) -> dict:
    gw, gh = gen
    fw, fh = final
    wf = {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "qwen_image_edit_2511_fp8_e4m3fn.safetensors", "weight_dtype": "default"}},
        "2": {"class_type": "LoraLoaderModelOnly", "inputs": {"model": ["1", 0], "lora_name": "qwen-image-edit-2511-multiple-angles-lora.safetensors", "strength_model": 0.85}},
        "3": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["2", 0], "shift": 3.1}},
        "4": {"class_type": "CFGNorm", "inputs": {"model": ["3", 0], "strength": 1.0}},
        "5": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_2.5_vl_7b_fp8_scaled.safetensors", "type": "qwen_image", "device": "default"}},
        "6": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_vae.safetensors"}},
        "7": {"class_type": "LoadImage", "inputs": {"image": guide_comfy_name}},
        "8": {"class_type": "ImageScale", "inputs": {"image": ["7", 0], "upscale_method": "lanczos", "width": gw, "height": gh, "crop": "disabled"}},
        "9": {"class_type": "TextEncodeQwenImageEditPlus", "inputs": {"clip": ["5", 0], "vae": ["6", 0], "image1": ["8", 0], "prompt": prompt}},
        "10": {"class_type": "TextEncodeQwenImageEditPlus", "inputs": {"clip": ["5", 0], "vae": ["6", 0], "image1": ["8", 0], "prompt": negative}},
        "11": {"class_type": "FluxKontextMultiReferenceLatentMethod", "inputs": {"conditioning": ["9", 0], "reference_latents_method": "index_timestep_zero"}},
        "12": {"class_type": "FluxKontextMultiReferenceLatentMethod", "inputs": {"conditioning": ["10", 0], "reference_latents_method": "index_timestep_zero"}},
        "13": {"class_type": "VAEEncode", "inputs": {"pixels": ["8", 0], "vae": ["6", 0]}},
        "14": {"class_type": "KSampler", "inputs": {"model": ["4", 0], "seed": seed, "steps": steps, "cfg": 4.0, "sampler_name": "euler", "scheduler": "simple", "positive": ["11", 0], "negative": ["12", 0], "latent_image": ["13", 0], "denoise": 1.0}},
        "15": {"class_type": "VAEDecode", "inputs": {"samples": ["14", 0], "vae": ["6", 0]}},
    }
    if (gw, gh) != (fw, fh):
        wf["17"] = {"class_type": "UpscaleModelLoader", "inputs": {"model_name": "RealESRGAN_x4plus_anime_6B.pth"}}
        wf["18"] = {"class_type": "ImageUpscaleWithModel", "inputs": {"upscale_model": ["17", 0], "image": ["15", 0]}}
        wf["19"] = {"class_type": "ImageScale", "inputs": {"image": ["18", 0], "upscale_method": "lanczos", "width": fw, "height": fh, "crop": "disabled"}}
        wf["16"] = {"class_type": "SaveImage", "inputs": {"images": ["19", 0], "filename_prefix": prefix}}
    else:
        wf["16"] = {"class_type": "SaveImage", "inputs": {"images": ["15", 0], "filename_prefix": prefix}}
    return wf


def wait_for_job(prompt_id: str, timeout: float = 600.0) -> dict:
    t0 = time.time()
    while True:
        time.sleep(1.5)
        try:
            hist = http_json(f"{BASE}/history/{prompt_id}", timeout=30)
        except Exception as e:
            print("    history poll error:", e, flush=True)
            continue
        if prompt_id in hist:
            return hist[prompt_id]
        if time.time() - t0 > timeout:
            raise TimeoutError(f"job {prompt_id} exceeded {timeout}s")


def matte_and_normalize(raw_path: Path, guide_path: Path, final_size: tuple[int, int], out_path: Path) -> dict:
    gen = Image.open(raw_path).convert("RGB")
    if gen.size != tuple(final_size):
        gen = gen.resize(tuple(final_size), Image.LANCZOS)
    g_arr = np.array(gen)
    g_w, g_h = gen.size
    guide = Image.open(guide_path).convert("RGB").resize((g_w, g_h), Image.LANCZOS)
    gu_arr = np.array(guide)

    # Near-white low-saturation pixels in generated image.
    mn = g_arr.min(axis=2)
    mx = g_arr.max(axis=2)
    near_white = ((mn >= 226) & ((mx - mn) <= 26)).astype(np.uint8)
    # Soft neutral cast shadows / white fog that Qwen occasionally draws on the white backdrop.
    light_neutral = ((mn >= 138) & ((mx - mn) <= 20)).astype(np.uint8)
    bg_candidate = ((near_white > 0) | (light_neutral > 0)).astype(np.uint8)
    # Connected-to-border background.
    n, labels, stats, _ = cv2.connectedComponentsWithStats(bg_candidate, connectivity=4)
    border_labels = set(labels[0, :].tolist()) | set(labels[-1, :].tolist()) | set(labels[:, 0].tolist()) | set(labels[:, -1].tolist())
    border_labels.discard(0)
    bg_conn = np.isin(labels, list(border_labels)) if border_labels else np.zeros_like(near_white, dtype=bool)
    # Guide background mask (includes enclosed white gaps between limbs). Dilate slightly for alignment drift.
    gu_min = gu_arr.min(axis=2)
    gu_max = gu_arr.max(axis=2)
    guide_bg = ((gu_min >= 246) & ((gu_max - gu_min) <= 8)).astype(np.uint8)
    guide_bg = cv2.dilate(guide_bg, np.ones((7, 7), np.uint8), iterations=1).astype(bool)
    bg = bg_conn | (near_white.astype(bool) & guide_bg)
    # Wider guide halo: removes faint cast-shadow/fog pixels and shifted background gaps near
    # the original guide backdrop, without touching saturated/dark character colours.
    guide_bg_wide = cv2.dilate(guide_bg.astype(np.uint8), np.ones((25, 25), np.uint8), iterations=1).astype(bool)
    bg |= guide_bg_wide & (mn >= 145) & ((mx - mn) <= 26)
    # Qwen sometimes opens new enclosed background gaps (e.g. between club and body) that the
    # guide mask cannot know about. Pure neutral-white enclosed regions are background; keep
    # off-white/cream eyes, teeth, claws and bone untouched.
    hole_white = ((mn >= 242) & ((mx - mn) <= 14)).astype(np.uint8)
    nh, lab_h, stats_h, _ = cv2.connectedComponentsWithStats(hole_white, connectivity=4)
    border_h = set(lab_h[0, :].tolist()) | set(lab_h[-1, :].tolist()) | set(lab_h[:, 0].tolist()) | set(lab_h[:, -1].tolist())
    for i in range(1, nh):
        if i in border_h:
            continue
        x, y, ww, hh, area = stats_h[i]
        if area >= 120:
            region = lab_h == i
            # Only drop components that are truly neutral white in the generated image.
            mean_rgb = g_arr[region].mean(axis=0)
            if float(mean_rgb.max() - mean_rgb.min()) <= 5.0 and float(mean_rgb.min()) >= 246.0:
                bg |= region
    # Enclosed neutral-gray cast shadows / fog (e.g. under wings) that are fenced in by a glow rim.
    shadow_neutral = ((mn >= 118) & ((mx - mn) <= 18)).astype(np.uint8)
    ns, lab_s, stats_s, _ = cv2.connectedComponentsWithStats(shadow_neutral, connectivity=4)
    border_s = set(lab_s[0, :].tolist()) | set(lab_s[-1, :].tolist()) | set(lab_s[:, 0].tolist()) | set(lab_s[:, -1].tolist())
    for i in range(1, ns):
        if i in border_s:
            continue
        x, y, ww, hh, area = stats_s[i]
        if area >= 320:
            region = lab_s == i
            mean_rgb = g_arr[region].mean(axis=0)
            if float(mean_rgb.max() - mean_rgb.min()) <= 12.0 and float(mean_rgb.min()) >= 145.0:
                bg |= region
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    # Remove tiny isolated alpha specks (< 60 px).
    n2, labels2, stats2, _ = cv2.connectedComponentsWithStats((alpha > 0).astype(np.uint8), connectivity=8)
    for i in range(1, n2):
        if stats2[i, cv2.CC_STAT_AREA] < 60:
            alpha[labels2 == i] = 0
    rgba = np.dstack([g_arr, alpha]).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    bbox = im.getbbox()
    if bbox is None:
        raise RuntimeError("empty alpha after matte")
    crop = im.crop(bbox)
    W, H = final_size
    max_w = int(round(W * 0.85))
    max_h = int(round(H * 0.92))
    scale = min(max_w / crop.width, max_h / crop.height)
    nw, nh = max(1, int(round(crop.width * scale))), max(1, int(round(crop.height * scale)))
    crop = crop.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    margin = int(round(H * 0.028))
    x0 = (W - nw) // 2
    y0 = H - margin - nh
    canvas.alpha_composite(crop, (x0, max(0, y0)))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, optimize=False)
    return {"bbox": list(bbox), "placed": [x0, max(0, y0), nw, nh], "size": [W, H]}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", action="append", default=[])
    ap.add_argument("--candidates", type=int, default=4)
    ap.add_argument("--steps", type=int, default=12)
    ap.add_argument("--seed-base", type=int, default=512000)
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--no-generate", action="store_true", help="only rematte existing raw PNGs")
    args = ap.parse_args()

    selected = [m for m in MONSTERS if not args.only or m["id"] in args.only]
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    manifest = {}
    if MANIFEST.exists():
        try:
            manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
        except Exception:
            manifest = {}
    COMFY_INPUT.mkdir(parents=True, exist_ok=True)

    for mi, mon in enumerate(MONSTERS):
        mid = mon["id"]
        if mon not in selected:
            continue
        cls = mon["class"]
        gen = tuple(mon["gen"])
        final = tuple(mon["final"])
        guide_path = GUIDE_DIR / f"guide_{mid}.png"
        if not guide_path.exists():
            print("MISSING guide", guide_path, flush=True)
            continue
        comfy_guide = f"abyss_monster_guide_{mid}.png"
        shutil.copyfile(guide_path, COMFY_INPUT / comfy_guide)
        prompt = STYLE.format(desc=mon["desc"])
        for ci in range(args.candidates):
            seed = args.seed_base + mi * 100 + ci + 1
            raw_path = RAW_DIR / mid / f"monster_{mid}_{cls}_cand{ci + 1}_raw.png"
            out_path = CAND_DIR / mid / f"monster_{mid}_{cls}_cand{ci + 1}.png"
            raw_path.parent.mkdir(parents=True, exist_ok=True)
            out_path.parent.mkdir(parents=True, exist_ok=True)
            if args.force or not out_path.exists():
                if not args.no_generate:
                    if raw_path.exists() and not args.force:
                        print(f"REUSE RAW {mid} cand{ci + 1}", flush=True)
                    else:
                        prefix = f"abyss_monsters/{mid}/cand{ci + 1}_s{seed}"
                        wf = build_workflow(comfy_guide, prompt, NEG, seed, gen, final, args.steps, prefix)
                        t0 = time.time()
                        try:
                            resp = http_json(f"{BASE}/prompt", {"prompt": wf, "client_id": CLIENT_ID})
                        except urllib.error.HTTPError as e:
                            print("HTTP ERROR", e.code, e.read().decode("utf-8", "replace")[:1500], flush=True)
                            continue
                        if resp.get("node_errors"):
                            print("NODE ERRORS", json.dumps(resp["node_errors"], ensure_ascii=False)[:1500], flush=True)
                            continue
                        pid = resp["prompt_id"]
                        print(f"SUBMIT {mid} cand{ci + 1} seed={seed} pid={pid}", flush=True)
                        entry = wait_for_job(pid, timeout=900)
                        st = entry.get("status", {})
                        if st.get("status_str") != "success":
                            print("FAILED", st.get("status_str"), json.dumps(st.get("messages", []), ensure_ascii=False)[:1200], flush=True)
                            continue
                        images = []
                        for node_out in entry.get("outputs", {}).values():
                            images.extend(node_out.get("images", []))
                        if not images:
                            print("FAILED no images", flush=True)
                            continue
                        im = images[0]
                        qs = urllib.parse.urlencode({"filename": im["filename"], "subfolder": im.get("subfolder", ""), "type": im.get("type", "output")})
                        data = urllib.request.urlopen(f"{BASE}/view?" + qs, timeout=180).read()
                        tmp = raw_path.with_suffix(".tmp")
                        tmp.write_bytes(data)
                        os.replace(tmp, raw_path)
                        print(f"  RAW {mid} cand{ci + 1} saved {raw_path.stat().st_size} bytes in {round(time.time() - t0, 1)}s", flush=True)
                if raw_path.exists():
                    try:
                        placement = matte_and_normalize(raw_path, guide_path, final, out_path)
                    except Exception as e:
                        print("  MATTE FAILED", mid, ci + 1, e, flush=True)
                        continue
                    print(f"  OUT {out_path.relative_to(PROJECT)} {placement['placed']} bbox={placement['bbox']}", flush=True)
            entry_m = manifest.setdefault(mid, {"id": mid, "name": mon["name"], "class": cls, "footprint": mon["footprint"], "final_size": list(final), "seed_base": args.seed_base, "steps": args.steps, "candidates": []})
            entry_m["steps"] = args.steps
            entry_m["seed_base"] = args.seed_base
            # record/refresh this candidate
            rec = {
                "candidate": ci + 1, "seed": seed,
                "raw": str(raw_path.relative_to(PROJECT)).replace("\\", "/") if raw_path.exists() else "",
                "final": str(out_path.relative_to(PROJECT)).replace("\\", "/") if out_path.exists() else "",
                "prompt": prompt,
            }
            existing = [c for c in entry_m["candidates"] if int(c.get("candidate", -1)) != ci + 1]
            existing.append(rec)
            existing.sort(key=lambda c: int(c.get("candidate", 0)))
            entry_m["candidates"] = existing
            MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print("DONE", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
