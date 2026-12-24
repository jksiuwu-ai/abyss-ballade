"""VESPER 3D (demon girl) original procedural build pipeline.

Usage (from repo root):
  blender --background --factory-startup --python tools/blender/vesper3d/build.py -- --quality both --export --render

Outputs:
  assets/characters/demon_girl/vesper3d/vesper3d_hd.glb     (Desktop HD)
  assets/characters/demon_girl/vesper3d/vesper3d_web.glb    (Web LOD)
  assets/characters/demon_girl/vesper3d/build_stats.json
  build/blender_vesper3d/vesper3d_<quality>.blend
  docs/renders/demon_girl/phase_3d/<quality>/*.png
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import bpy  # noqa: E402

import parts_body  # noqa: E402
import parts_dress  # noqa: E402
import parts_head  # noqa: E402
import parts_props  # noqa: E402
import preview  # noqa: E402
import rig  # noqa: E402
from config import QUALITY  # noqa: E402
from core import ACC, build_object, ensure_materials, reset_scene  # noqa: E402

OUT_DIR = REPO / "assets" / "characters" / "demon_girl" / "vesper3d"
BLEND_DIR = REPO / "build" / "blender_vesper3d"
REND_DIR = REPO / "docs" / "renders" / "demon_girl" / "phase_3d"
STATS_PATH = OUT_DIR / "build_stats.json"

OBJECT_ORDER = ["Head", "Hair", "Horns", "Body", "Dress", "Sleeves", "Legs", "Boots", "Wings", "Staff"]

TURNAROUND = ["front", "back", "left", "right", "three_quarter", "three_quarter_staff", "back_three_quarter"]
CLOSEUPS = ["face", "upper_back", "lower_front", "lower_back", "staff_head"]


def parse_args():
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--quality", default="hd", choices=["hd", "web", "both"])
    ap.add_argument("--export", action="store_true")
    ap.add_argument("--render", action="store_true")
    ap.add_argument("--only", default="", help="comma separated view names to render (turnaround/closeups)")
    ap.add_argument("--anim", action="store_true", help="also render animation sample frames")
    ap.add_argument("--no-blend", action="store_true")
    ap.add_argument("--out", default="")
    return ap.parse_args(args)


def build_model(q: dict):
    reset_scene()
    ensure_materials()
    parts_body.build_body(q)
    parts_body.build_legs(q)
    parts_body.build_boots(q)
    parts_head.build_head()
    parts_head.build_hair(q)
    parts_head.build_horns(q)
    parts_dress.build_bodice(q)
    parts_dress.build_skirt(q)
    parts_dress.build_sleeves(q)
    parts_dress.build_bows(q)
    parts_props.build_wings(q)
    parts_props.build_staff(q)

    objects = []
    stats = {"objects": {}, "verts": 0, "tris": 0}
    for name in OBJECT_ORDER:
        if name not in ACC:
            continue
        a = ACC[name]
        obj = build_object(a)
        objects.append(obj)
        stats["objects"][name] = {"verts": len(a.verts), "tris": a.tri_count(), "materials": sorted(set(a.face_mat))}
        stats["verts"] += len(a.verts)
        stats["tris"] += a.tri_count()

    # Web / LOD1: collapse-decimate dense parts (keeps vertex colours + bone weights, same skeleton/animations)
    if not q["detail"]:
        ratios = {"Head": 0.78, "Hair": 0.27, "Horns": 0.50, "Body": 0.50, "Dress": 0.31,
                  "Sleeves": 0.36, "Legs": 0.55, "Boots": 0.36, "Wings": 0.50, "Staff": 0.38}
        for obj in objects:
            mod = obj.modifiers.new("LODDecimate", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = ratios.get(obj.name, 0.4)
            mod.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.object.modifier_apply(modifier=mod.name)
            obj.select_set(False)
        stats["verts"] = 0
        stats["tris"] = 0
        for obj in objects:
            me = obj.data
            me.calc_loop_triangles()
            tri = len(me.loop_triangles)
            st = stats["objects"].get(obj.name)
            if st is not None:
                st["verts"] = len(me.vertices)
                st["tris"] = tri
            stats["verts"] += len(me.vertices)
            stats["tris"] += tri
        stats["decimated"] = True

    arm = rig.build_armature()
    rig.bind_meshes(arm, objects)
    actions = rig.build_actions(arm)
    stats["bones"] = len(arm.data.bones)
    stats["bone_names"] = [b.name for b in arm.data.bones]
    stats["animations"] = {k: int(round(v.frame_range[1])) for k, v in actions.items()}
    stats["materials"] = sorted({m.name for o in objects for m in o.data.materials if m})
    return arm, objects, stats


def render_turnaround(out_dir: Path, quality_key: str, args):
    folder = out_dir / quality_key
    names = [n.strip() for n in args.only.split(",") if n.strip()] if args.only else (TURNAROUND + CLOSEUPS)
    preview.setup_studio()
    for n in names:
        if n in preview.DEFAULT_VIEWS:
            loc, tgt, ortho, res = preview.DEFAULT_VIEWS[n]
            preview.render_view(folder, n, loc, tgt, ortho, res)
    if args.anim and not args.only:
        af = folder / "anim"
        preview.setup_studio()
        arm = bpy.data.objects.get("Vesper3DRig")
        shots = [
            ("idle", 18, "three_quarter"), ("idle", 54, "three_quarter"),
            ("run", 0, "left"), ("run", 5, "left"), ("run", 10, "left"), ("run", 15, "left"),
            ("run", 0, "three_quarter"), ("run", 5, "three_quarter"), ("run", 10, "three_quarter"), ("run", 15, "three_quarter"),
            ("cast", 4, "three_quarter"), ("cast", 11, "three_quarter"), ("cast", 17, "three_quarter"),
            ("hit", 2, "three_quarter"), ("hit", 5, "three_quarter"),
            ("run", 5, "front"), ("run", 15, "front"),
        ]
        for action_name, frame, view in shots:
            rig.set_action_frame(arm, action_name, frame)
            bpy.context.view_layer.update()
            loc, tgt, ortho, res = preview.DEFAULT_VIEWS[view]
            preview.render_view(af, f"{action_name}_f{frame:02d}_{view}", loc, tgt, ortho, (720, 880))
        rig.set_action_frame(arm, "idle", 0)


def process_quality(quality_key: str, args, stats_all: dict):
    q = QUALITY[quality_key]
    t0 = time.time()
    arm, objects, stats = build_model(q)
    stats["quality"] = quality_key
    stats["quality_settings"] = {k: v for k, v in q.items() if k != "key"}
    stats["seconds_build"] = round(time.time() - t0, 2)
    print("VESPER3D_STATS quality=%s objects=%d verts=%d tris=%d bones=%d" % (
        quality_key, len(objects), stats["verts"], stats["tris"], stats["bones"]))
    for name, os_ in stats["objects"].items():
        print("   %-8s verts=%-6d tris=%-6d" % (name, os_["verts"], os_["tris"]))

    out_dir = Path(args.out) if args.out else REND_DIR
    if args.render and quality_key == "hd":
        render_turnaround(out_dir, quality_key, args)
    elif args.render and quality_key == "web" and args.only:
        render_turnaround(out_dir, quality_key, args)

    if args.export:
        glb = OUT_DIR / f"vesper3d_{quality_key}.glb"
        rig.set_action_frame(arm, "idle", 0)
        rig.export_glb(arm, objects, glb)
        stats["glb"] = str(glb.relative_to(REPO)).replace("\\", "/")
        stats["glb_bytes"] = glb.stat().st_size
        if not args.no_blend:
            BLEND_DIR.mkdir(parents=True, exist_ok=True)
            blend = BLEND_DIR / f"vesper3d_{quality_key}.blend"
            bpy.ops.wm.save_as_mainfile(filepath=str(blend))
            stats["blend"] = str(blend.relative_to(REPO)).replace("\\", "/")

    stats_all[quality_key] = stats
    print("VESPER3D_DONE quality=%s tris=%d seconds=%.1f" % (quality_key, stats["tris"], time.time() - t0))


def main():
    args = parse_args()
    stats_all = {}
    if STATS_PATH.exists():
        try:
            stats_all = json.loads(STATS_PATH.read_text(encoding="utf-8"))
        except Exception:
            stats_all = {}
    quality_keys = ["hd", "web"] if args.quality == "both" else [args.quality]
    for qk in quality_keys:
        process_quality(qk, args, stats_all)
    if args.export:
        stats_all["schema"] = "abyss_ballade.vesper3d.build_stats.v1"
        stats_all["generator"] = "tools/blender/vesper3d/build.py"
        OUT_DIR.mkdir(parents=True, exist_ok=True)
        STATS_PATH.write_text(json.dumps(stats_all, indent=2), encoding="utf-8")
        print("WROTE", STATS_PATH)


if __name__ == "__main__":
    main()
