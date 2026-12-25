# ABYSS BALLADE — project agent instructions

Godot 4.8 (GL Compatibility) 2.5D pinball-defense roguelite. Godot console exe:
`D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe`.
Headless gates: `& $godot --headless --path . --script res://tools/test_*.gd`.
Windowed QA: `& $godot --path . --resolution 1280x720 --script res://tools/qa_*.gd -- <out_dir>`.

## Standing art / VFX / texture rule (CC0-first)
- For **any** art, VFX, texture, material or model task: **automatically search for and use real CC0 assets first** (ambientCG, Poly Haven, Kenney, Quaternius, OpenGameArt CC0). Do not default to procedural pixel/procedural art when a CC0 asset fits.
- Every external asset must be listed in `tools/cc0/manifest.json`, fetched with `python tools/cc0/fetch_assets.py`, stored under `assets/cc0/`, and covered by `assets/cc0/credits.json` (source URL + author + CC0-1.0 + sha256). `tools/test_cc0_credits.gd` enforces this.
- Read `docs/reference/art_asset_policy.md` before adding art. Only fall back to procedural if no suitable CC0 asset exists; record the reason in the report.

## Environment direction (2026-12-26)
- Realistic PBR environment: CC0 albedo/normal/roughness/AO everywhere on scene surfaces (floor, cliffs, ruins, props, wood, metal, banners, crystals); 7 theme palettes + Dawn→Abyss lighting (`RunAtmosphere` / `ArenaBuilder.set_time_of_day`) must be preserved.
- Do not re-introduce long straight trim/ornament linework on the floor (lane trim bars, border ticks, slab cracks, seam lines) — the user asked for these to be removed.
- VFX particles/flames/glows use CC0 sprites (Kenney Particle Pack); gameplay readability markers (aim preview, attack telegraphs, enemy base polygon) stay crisp code-drawn.

## Enemies
- Every enemy identity (11: mireling, skitter, brute, thorncast, gloamjelly, motejelly, sporevent, sporeling, gravemaw, bog_tyrant, thorn_oracle) has its own 2D-layered Polygon2D rig (SubViewport 512 / boss 768 → billboard Sprite3D) with its own skeleton.
- The convex polygon base (collision + bounce + aim preview) is owned by the enemy rig (`EnemyRig25D`): the rig computes `base_polygon_local` and draws the 3D `BasePolygon` layers; `enemy.gd` reads the polygon from the rig. Never duplicate polygon definitions outside the rig.

## Token / screenshot efficiency (standing rule)
- **Screenshots are the exception, not the default.** Verify with headless gates, numeric assertions (positions/nodes/sizes) and filtered logs first. Only take a render when a visual check is genuinely needed, at the lowest useful resolution (e.g. 640x360), cropped to the area of interest, and batch multiple views into **one** contact sheet instead of many separate images. Re-screenshot a changed scene at most once per milestone, not per iteration.
- Read files in slices (`grep` / `Select-Object -Skip/-First` / offset reads), never whole large files or raw binaries. Filter command output (`FAIL`, `_RESULT`, `ERROR`, `--stat`) instead of dumping full logs/diffs.
- Test in stages: run only the affected gates while iterating; run the full `tools/test_*.gd` suite once at the end (see Invariants).
- Keep progress messages and final reports short: hash, pass counts, file paths only — no pasted logs.

## Invariants / gates
- Gameplay logic, collision, footprints, lane width, pivots, tile pool, camera framing and UI layout must not change unless explicitly requested.
- Polygon budgets: fixed arena ≥ 6,504 × 1.5 tris; scroll visible ≥ 87,142 × 1.5 tris; gate ≥ 1,540 × 1.5 tris (`tools/test_scale_and_boss_line.gd`).
- Run the affected gates while iterating, then the full `tools/test_*.gd` suite once before finishing; keep QA renders under `docs/renders/` and update reports under `docs/reference/`.
- Do not commit unless the user asks.
