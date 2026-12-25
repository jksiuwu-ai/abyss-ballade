# Art / VFX / Texture Asset Policy (CC0-first)

Status: active from 2026-12-26. Applies to every future art, VFX and texture task in this repo.

## Rule
1. **Always search for real CC0 assets first** before generating anything procedurally or drawing by hand.
   - Preferred sources (all CC0-1.0):
     - ambientCG — https://ambientcg.com (PBR materials: albedo / normal / roughness / AO / metalness)
     - Poly Haven — https://polyhaven.com (textures, HDRIs, models)
     - Kenney — https://kenney.nl (sprites, particle packs, UI; mirror on OpenGameArt)
     - Quaternius — https://quaternius.com (CC0 3D models)
     - OpenGameArt CC0-filtered — https://opengameart.org (verify the page says CC0)
   - Check the asset page says **CC0** at download time. Never add CC-BY / CC-BY-SA / NC / unknown-license files without asking the user first.
2. **Record every external asset** in `tools/cc0/manifest.json`, download with `python tools/cc0/fetch_assets.py`, and keep the generated `assets/cc0/credits.json` (source URL, author, license, sha256) in sync. All external files go under `assets/cc0/`.
3. **Style**: stylise CC0 PBR maps to the game's palette (theme tint, vertex colour, lighting) so the environment stays cohesive, but keep real PBR detail (albedo + normal + roughness + AO).
4. **Fallback**: only when no suitable CC0 asset exists, use procedural generation (keep it deterministic, no external download) and note the reason in the task report.
5. **Readability**: gameplay markers (aim preview dashed lines, attack telegraphs, enemy base polygon, hit shapes) stay crisp procedural/code-drawn; VFX particles/flames/glows use CC0 textures.
6. **Tests**: `tools/test_cc0_credits.gd` must pass — it verifies every file under `assets/cc0/` is covered by `tools/cc0/manifest.json` + `assets/cc0/credits.json` with CC0-1.0 and a source page.

## Current CC0 set (2026-12-26)
- 18 ambientCG 1K PBR texture sets (see `tools/cc0/manifest.json`): paving stones (7 themes), runner slabs, stone blocks, 4 rock sets, wood, brass, iron, fabric, ice.
- Kenney Particle Pack (CC0, via OpenGameArt mirror) — flames, lights, sparks, stars, magic, smoke, traces, slashes.
- Fetcher: `tools/cc0/fetch_assets.py` (`--force` re-downloads, `--only id1,id2` filters). Cache in `tools/cc0/_cache/` (git-ignored).
