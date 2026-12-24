#!/usr/bin/env python3
"""Submit and collect Phase B direction candidates via the ComfyUI HTTP API.

Usage:
  python tools/comfyui/run_demon_girl_directions.py --list
  python tools/comfyui/run_demon_girl_directions.py --direction front --limit 1
  python tools/comfyui/run_demon_girl_directions.py --run-id aim_-65_c1_s510165 --force
  python tools/comfyui/run_demon_girl_directions.py            # all pending runs
"""
from __future__ import annotations

import argparse
import copy
import datetime as dt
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

from PIL import Image

PROJECT = Path(__file__).resolve().parents[2]
DEFAULT_CONFIG = PROJECT / "tools" / "comfyui" / "workflows" / "demon_girl_directions.json"
DEFAULT_COMFY_INPUT = Path(r"D:\Comfy-Desktop\ComfyUI-Shared\input")
CLIENT_ID = str(uuid.uuid4())


def http_json(url: str, data: dict | None = None, timeout: float = 60.0) -> dict:
    if data is not None:
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    else:
        req = urllib.request.Request(url)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def substitute(obj, mapping):
    if isinstance(obj, dict):
        return {k: substitute(v, mapping) for k, v in obj.items()}
    if isinstance(obj, list):
        return [substitute(v, mapping) for v in obj]
    if isinstance(obj, str) and obj in mapping:
        return mapping[obj]
    return obj


def save_config(path: Path, cfg: dict) -> None:
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def build_graph(cfg: dict, run: dict, prompt: str, image1: str, image2: str | None = None) -> dict:
    mapping = {
        "{prompt}": prompt,
        "{seed}": int(run["seed"]),
        "{filename_prefix}": run["filename_prefix"],
        "{image1}": image1,
    }
    graph = substitute(copy.deepcopy(cfg["api_workflow_template"]), mapping)
    if image2:
        graph["7b"] = {"class_type": "LoadImage", "inputs": {"image": image2}}
        graph["9"]["inputs"]["image2"] = ["7b", 0]
        graph["10"]["inputs"]["image2"] = ["7b", 0]
    return graph


def wait_for_job(base: str, prompt_id: str, timeout: float) -> dict:
    t0 = time.time()
    last_note = -1
    while True:
        time.sleep(2.0)
        try:
            hist = http_json(f"{base}/history/{prompt_id}", timeout=30)
        except Exception as e:  # transient connection error
            print(f"    history poll error: {e}", flush=True)
            continue
        if prompt_id in hist:
            return hist[prompt_id]
        elapsed = time.time() - t0
        if int(elapsed) // 20 != last_note:
            last_note = int(elapsed) // 20
            try:
                q = http_json(f"{base}/queue", timeout=20)
                running = len(q.get("queue_running", []))
                pending = len(q.get("queue_pending", []))
                print(f"    waiting {elapsed:.0f}s (running={running}, pending={pending})", flush=True)
            except Exception:
                print(f"    waiting {elapsed:.0f}s", flush=True)
        if elapsed > timeout:
            raise TimeoutError(f"job {prompt_id} exceeded {timeout}s")


def run_one(cfg: dict, cfg_path: Path, run: dict, base: str, input_dir: Path, force: bool, timeout: float) -> bool:
    rid = run["run_id"]
    direction = run["direction"]
    dcfg = cfg["directions"][direction]
    out_path = PROJECT / run["output"]
    if out_path.exists() and out_path.stat().st_size > 0 and not force:
        print(f"SKIP {rid} (already exists: {run['output']})", flush=True)
        run["status"] = "done"
        run.setdefault("output_bytes", out_path.stat().st_size)
        run.setdefault("note", "existing file kept")
        save_config(cfg_path, cfg)
        return True

    prompt = dcfg["prompt"]
    image1 = cfg["input_images"]["reference_back"]["comfy_input_name"]
    image2 = None
    if cfg["settings"].get("double_reference_for_side_views") and direction in ("aim_-65", "aim_-35", "aim_+35", "aim_+65"):
        front_info = cfg["input_images"]["reference_front_optional"]
        if (PROJECT / front_info["project_selected_path"]).exists():
            image2 = front_info["comfy_input_name"]

    graph = build_graph(cfg, run, prompt, image1, image2)
    print(f"SUBMIT {rid} ({direction}) seed={run['seed']} image2={image2}", flush=True)
    t0 = time.time()
    try:
        resp = http_json(f"{base}/prompt", {"prompt": graph, "client_id": CLIENT_ID})
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        print(f"  HTTP ERROR {e.code}: {body[:2000]}", flush=True)
        run["status"] = "failed"
        run["error"] = f"HTTP {e.code}: {body[:500]}"
        save_config(cfg_path, cfg)
        return False
    if resp.get("node_errors"):
        print(f"  NODE ERRORS: {json.dumps(resp['node_errors'], ensure_ascii=False)[:2000]}", flush=True)
        run["status"] = "failed"
        run["error"] = "node_errors"
        save_config(cfg_path, cfg)
        return False
    pid = resp["prompt_id"]
    run["prompt_id"] = pid
    run["status"] = "running"
    run["submitted_at"] = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    save_config(cfg_path, cfg)
    print(f"  queued prompt_id={pid}", flush=True)
    try:
        entry = wait_for_job(base, pid, timeout)
    except Exception as e:
        print(f"  FAILED waiting: {e}", flush=True)
        run["status"] = "failed"
        run["error"] = str(e)
        save_config(cfg_path, cfg)
        return False

    status = entry.get("status", {})
    if status.get("status_str") != "success":
        msgs = status.get("messages", [])
        print(f"  FAILED status={status.get('status_str')} messages={json.dumps(msgs, ensure_ascii=False)[:2000]}", flush=True)
        run["status"] = "failed"
        run["error"] = f"status={status.get('status_str')}"
        save_config(cfg_path, cfg)
        return False

    images = []
    for node_out in entry.get("outputs", {}).values():
        images.extend(node_out.get("images", []))
    if not images:
        print("  FAILED: no output images in history", flush=True)
        run["status"] = "failed"
        run["error"] = "no output images"
        save_config(cfg_path, cfg)
        return False
    im = images[0]
    qs = urllib.parse.urlencode(
        {"filename": im["filename"], "subfolder": im.get("subfolder", ""), "type": im.get("type", "output")}
    )
    data = urllib.request.urlopen(f"{base}/view?{qs}", timeout=120).read()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = out_path.with_suffix(out_path.suffix + ".tmp")
    tmp_path.write_bytes(data)
    with Image.open(tmp_path) as pil:
        w, h = pil.size
        mode = pil.mode
        pil.verify()
    if (w, h) != tuple(cfg["settings"]["resolution"]):
        tmp_path.unlink(missing_ok=True)
        msg = f"unexpected size {w}x{h}, expected {cfg['settings']['resolution']}"
        print(f"  FAILED {msg}", flush=True)
        run["status"] = "failed"
        run["error"] = msg
        save_config(cfg_path, cfg)
        return False
    os.replace(tmp_path, out_path)
    elapsed = round(time.time() - t0, 1)
    run.update(
        {
            "status": "done",
            "elapsed_s": elapsed,
            "completed_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
            "width": w,
            "height": h,
            "mode": mode,
            "output_bytes": len(data),
            "comfy_output": im,
            "double_reference": bool(image2),
        }
    )
    run.pop("error", None)
    save_config(cfg_path, cfg)
    print(f"  SAVED {run['output']} {w}x{h} {len(data)} bytes in {elapsed}s", flush=True)
    return True


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default=str(DEFAULT_CONFIG))
    ap.add_argument("--direction", action="append", default=[])
    ap.add_argument("--run-id", action="append", default=[])
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--timeout", type=float, default=900.0)
    ap.add_argument("--comfy-input-dir", default=str(DEFAULT_COMFY_INPUT))
    args = ap.parse_args()

    cfg_path = Path(args.config).resolve()
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    base = cfg["meta"]["comfyui_api"].rstrip("/")

    runs = cfg["runs"]
    if args.direction:
        runs = [r for r in runs if r["direction"] in args.direction]
    if args.run_id:
        runs = [r for r in runs if r["run_id"] in args.run_id]
    if not args.force and not args.run_id:
        pass  # existing files are skipped inside run_one and marked done
    if args.list:
        for r in runs:
            path = PROJECT / r["output"]
            state = r.get("status", "pending")
            if path.exists():
                state += "/file"
            print(f"{r['run_id']:<26} {r['direction']:<8} seed={r['seed']:<7} {state:<16} {r['output']}")
        return 0
    if args.dry_run:
        for r in runs:
            print(f"WOULD RUN {r['run_id']} dir={r['direction']} seed={r['seed']} -> {r['output']}")
        return 0

    # Copy the primary reference into ComfyUI's input directory.
    ref = cfg["input_images"]["reference_back"]
    src = PROJECT / ref["project_path"]
    dst = Path(args.comfy_input_dir) / ref["comfy_input_name"]
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dst)
    print(f"REFERENCE {src} -> {dst}", flush=True)
    front_info = cfg["input_images"].get("reference_front_optional")
    if cfg["settings"].get("double_reference_for_side_views") and front_info:
        fsrc = PROJECT / front_info["project_selected_path"]
        if fsrc.exists():
            fdst = Path(args.comfy_input_dir) / front_info["comfy_input_name"]
            shutil.copyfile(fsrc, fdst)
            print(f"FRONT REFERENCE {fsrc} -> {fdst}", flush=True)

    try:
        stats = http_json(f"{base}/system_stats", timeout=10)
        print(f"COMFY READY version={stats.get('system', {}).get('comfyui_version')}", flush=True)
    except Exception as e:
        print(f"ERROR: ComfyUI API not reachable at {base}: {e}", flush=True)
        return 2

    if args.limit > 0:
        runs = runs[: args.limit]
    ok = failed = 0
    for run in runs:
        try:
            if run_one(cfg, cfg_path, run, base, Path(args.comfy_input_dir), args.force, args.timeout):
                ok += 1
            else:
                failed += 1
        except Exception as e:
            failed += 1
            run["status"] = "failed"
            run["error"] = f"{type(e).__name__}: {e}"
            save_config(cfg_path, cfg)
            print(f"  EXCEPTION {run['run_id']}: {type(e).__name__}: {e}", flush=True)
    print(f"SUMMARY ok={ok} failed={failed} total={len(runs)}", flush=True)
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
