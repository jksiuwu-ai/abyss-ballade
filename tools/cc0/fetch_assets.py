#!/usr/bin/env python3
"""Download + process the CC0-1.0 asset set listed in tools/cc0/manifest.json.

Usage:  python tools/cc0/fetch_assets.py [--force] [--only id1,id2]

- ambientCG materials: downloads the 1K-JPG zip, extracts Color -> albedo.jpg,
  NormalGL -> normal.jpg, Roughness -> roughness.jpg, AmbientOcclusion -> ao.jpg,
  Metalness -> metalness.jpg (if present), all resized to 1024 max and saved to
  assets/cc0/textures/<id>/.
- Kenney particle pack (OpenGameArt CC0): extracts the whitelisted sprites into
  assets/cc0/vfx/kenney/ plus its License.txt.
- Writes assets/cc0/credits.json with source URLs, authors, CC0-1.0 license and
  sha256 hashes of every saved file.
"""
import argparse
import hashlib
import io
import json
import sys
import urllib.request
import zipfile
from datetime import date
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "tools" / "cc0" / "manifest.json"
CC0_DIR = ROOT / "assets" / "cc0"
TEX_DIR = CC0_DIR / "textures"
CACHE_DIR = ROOT / "tools" / "cc0" / "_cache"
CREDITS = CC0_DIR / "credits.json"

UA = {"User-Agent": "Mozilla/5.0 (ABYSS-BALLADE CC0 fetcher)"}


def http_get(url: str, timeout: int = 120) -> bytes:
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def save_jpg(img: Image.Image, dest: Path, max_size: int = 1024, quality: int = 88) -> None:
    img = img.convert("RGB")
    if max(img.size) > max_size:
        img.thumbnail((max_size, max_size), Image.LANCZOS)
    dest.parent.mkdir(parents=True, exist_ok=True)
    img.save(dest, "JPEG", quality=quality, optimize=True)


def fetch_ambientcg(entry: dict, force: bool) -> list:
    aid = entry["id"]
    asset = entry["asset"]
    out_dir = TEX_DIR / aid
    marker = out_dir / ".done"
    if marker.exists() and not force:
        return []
    zip_name = f"{asset}_1K-JPG.zip"
    url = f"https://ambientcg.com/get?file={zip_name}"
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    cache_zip = CACHE_DIR / zip_name
    if not cache_zip.exists() or cache_zip.stat().st_size < 10000:
        print(f"[download] {zip_name}")
        cache_zip.write_bytes(http_get(url))
    z = zipfile.ZipFile(cache_zip)
    names = z.namelist()
    out_dir.mkdir(parents=True, exist_ok=True)
    wanted = {
        "Color": ("albedo.jpg", 1024, 88),
        "NormalGL": ("normal.jpg", 1024, 92),
        "Roughness": ("roughness.jpg", 1024, 85),
        "AmbientOcclusion": ("ao.jpg", 1024, 85),
        "Metalness": ("metalness.jpg", 1024, 85),
    }
    saved = []
    for n in names:
        low = n.lower()
        if not low.endswith((".jpg", ".jpeg", ".png")):
            continue
        for token, (fname, size, q) in wanted.items():
            if f"_{token.lower()}." in low:
                img = Image.open(io.BytesIO(z.read(n)))
                dest = out_dir / fname
                save_jpg(img, dest, size, q)
                saved.append(dest)
    marker.write_text("ok")
    print(f"[ok] {aid}: {[p.name for p in saved]}")
    return saved


def fetch_sprite_pack(pack: dict, force: bool) -> list:
    dest_dir = ROOT / pack["dest"]
    marker = dest_dir / ".done"
    if marker.exists() and not force:
        return []
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    cache_name = Path(pack["url"]).name
    cache_zip = CACHE_DIR / cache_name
    if not cache_zip.exists() or cache_zip.stat().st_size < 10000:
        print(f"[download] {cache_name}")
        cache_zip.write_bytes(http_get(pack["url"], timeout=180))
    z = zipfile.ZipFile(cache_zip)
    dest_dir.mkdir(parents=True, exist_ok=True)
    saved = []
    prefix = pack.get("prefix", "")
    for fname in pack["files"]:
        src = prefix + fname
        if src not in z.namelist():
            print(f"[warn] missing {src}")
            continue
        dest = dest_dir / fname
        dest.write_bytes(z.read(src))
        saved.append(dest)
    for lic in ("License.txt",):
        if lic in z.namelist():
            p = dest_dir / "LICENSE.txt"
            p.write_bytes(z.read(lic))
            saved.append(p)
    marker.write_text("ok")
    print(f"[ok] {pack['id']}: {len(saved)} files")
    return saved


def write_credits(manifest: dict, result: dict) -> None:
    CC0_DIR.mkdir(parents=True, exist_ok=True)
    credits = {
        "generated": date.today().isoformat(),
        "policy": "All external assets under assets/cc0/ are CC0-1.0 (public domain). See docs/reference/art_asset_policy.md.",
        "textures": [],
        "sprite_packs": [],
    }
    for entry in manifest["textures"]:
        aid = entry["id"]
        d = TEX_DIR / aid
        files = {}
        for f in sorted(d.glob("*.jpg")):
            files[f.name] = {"sha256": sha256_file(f), "bytes": f.stat().st_size}
        credits["textures"].append({
            "id": aid,
            "asset": entry["asset"],
            "source": entry["source"],
            "page": entry["page"],
            "license": entry["license"],
            "author": entry["author"],
            "note": entry.get("note", ""),
            "files": files,
        })
    for pack in manifest.get("sprite_packs", []):
        d = ROOT / pack["dest"]
        files = {}
        for f in sorted(d.glob("*")):
            if f.is_file() and not f.name.startswith("."):
                files[f.name] = {"sha256": sha256_file(f), "bytes": f.stat().st_size}
        credits["sprite_packs"].append({
            "id": pack["id"],
            "source": pack["source"],
            "page": pack["page"],
            "url": pack["url"],
            "license": pack["license"],
            "author": pack["author"],
            "dest": pack["dest"],
            "files": files,
        })
    CREDITS.write_text(json.dumps(credits, indent=2, ensure_ascii=False))
    print(f"[credits] {CREDITS.relative_to(ROOT)}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    only = set(x.strip() for x in args.only.split(",") if x.strip())
    for entry in manifest["textures"]:
        if only and entry["id"] not in only and entry["asset"] not in only:
            continue
        try:
            fetch_ambientcg(entry, args.force)
        except Exception as e:  # noqa: BLE001
            print(f"[error] {entry['id']}: {e}", file=sys.stderr)
            return 1
    for pack in manifest.get("sprite_packs", []):
        if only and pack["id"] not in only:
            continue
        fetch_sprite_pack(pack, args.force)
    write_credits(manifest, {})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
