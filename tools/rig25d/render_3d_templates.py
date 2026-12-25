"""3D-guided 2D template renderer for the VESPER 2.5D rig (Plan B, Phase 1).

Builds the existing original 3D VESPER rig (tools/blender/vesper3d) and renders, for each aim
direction, clean 2D guide passes at a fixed 2048x2048 canvas:

  color.png          flat authored vertex colours (unlit emission)  -> paint-over / restyle base
  normal.png         world-space normal encoded RGB (edge detection / ControlNet)
  depth.png          linear camera depth (edge detection / ControlNet)
  layers/<part>.png  solo RGBA passes (occluders hidden -> hidden areas are revealed for free)
  (lineart.png, preview_flat_lineart.png and manifest.json are produced by postprocess_templates.py)

Usage:
  blender --background --factory-startup --python tools/rig25d/render_3d_templates.py -- \
      --views all --size 2048 --out build/rig25d/templates

Angles: aim -72/-48/-24/0/+24/+48/+72 deg (7 rear directions) + optional front / front_3q.
Character is rotated by -aim about Z; camera stays fixed behind (Blender -Y looking +Y) so
the staff always stays on the viewer's right in rear views (matching the 2D reference sheets).
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
V3D_DIR = REPO / "tools" / "blender" / "vesper3d"
if str(V3D_DIR) not in sys.path:
    sys.path.insert(0, str(V3D_DIR))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
from bpy_extras.object_utils import world_to_camera_view  # noqa: E402

import build as v3d_build  # noqa: E402
from config import QUALITY, STAFF_BOTTOM, STAFF_TOP, ORB_CENTER  # noqa: E402

CANVAS_DEFAULT = 2048
CONTENT_H_PX = 1700.0      # character height in pixels (feet -> horn tip) on a 2048 canvas
BASELINE_Y_PX = 1900.0     # feet baseline (from top)
CENTER_X_PX = 1024.0       # character root / feet centre x

# name -> (aim_deg, camera_mode).  camera_mode "rear" = camera behind the character (gameplay view),
# "front" = camera in front (menu / select art).  For front views the character is NOT rotated.
VIEW_TABLE = [
    ("aim_m72", -72.0, "rear"),
    ("aim_m48", -48.0, "rear"),
    ("aim_m24", -24.0, "rear"),
    ("aim_0", 0.0, "rear"),
    ("aim_p24", 24.0, "rear"),
    ("aim_p48", 48.0, "rear"),
    ("aim_p72", 72.0, "rear"),
    ("front", 0.0, "front"),
    ("front_3q", 24.0, "front"),
]

PART_ORDER = ["Wings", "Hair", "Head", "Horns", "Body", "Dress", "Sleeves", "Legs", "Boots", "Staff"]
ANCHOR_BONES = [
    "root", "hips", "spine", "chest", "neck", "head",
    "upper_arm_L", "forearm_L", "hand_L", "upper_arm_R", "forearm_R", "hand_R", "staff", "orb",
    "thigh_L", "shin_L", "foot_L", "toe_L", "thigh_R", "shin_R", "foot_R", "toe_R",
    "hair_back_C", "hair_back_L", "hair_back_R", "hair_side_L", "hair_side_R",
    "hair_bang_L", "hair_bang_R", "wing_L", "wing_L_tip", "wing_R", "wing_R_tip",
    "skirt_f_L", "skirt_f_R", "skirt_s_L", "skirt_s_R", "skirt_b_L", "skirt_b_R",
    "drape_L", "drape_R", "ribbon_front", "ribbon_back",
]


def parse_args():
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--views", default="all", help="'all' (7 rear), 'all_with_front', 'aim_0' or comma list")
    ap.add_argument("--size", type=int, default=CANVAS_DEFAULT)
    ap.add_argument("--out", default=str(REPO / "build" / "rig25d" / "templates"))
    ap.add_argument("--no-layers", action="store_true")
    ap.add_argument("--samples", type=int, default=16)
    return ap.parse_args(args)


def select_views(spec: str):
    if spec == "all":
        return [v for v in VIEW_TABLE if v[2] == "rear"]
    if spec in ("all_with_front", "all9"):
        return list(VIEW_TABLE)
    names = [s.strip() for s in spec.split(",") if s.strip()]
    table = {v[0]: v for v in VIEW_TABLE}
    out = []
    for n in names:
        if n not in table:
            raise SystemExit("unknown view: " + n)
        out.append(table[n])
    return out


def look_at(obj, loc, target):
    obj.location = Vector(loc)
    d = Vector(target) - Vector(loc)
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


# ---------------------------------------------------------------------------
# Override materials
# ---------------------------------------------------------------------------

def _new_mat(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    return mat, nt


def make_flat_material():
    mat, nt = _new_mat("R25D_Flat")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    nt.links.new(attr.outputs["Color"], em.inputs["Color"])
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return mat


def make_normal_material():
    mat, nt = _new_mat("R25D_Normal")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "MULTIPLY"
    mul.inputs[1].default_value = (0.5, 0.5, 0.5)
    add = nt.nodes.new("ShaderNodeVectorMath")
    add.operation = "ADD"
    add.inputs[1].default_value = (0.5, 0.5, 0.5)
    nt.links.new(geo.outputs["Normal"], mul.inputs[0])
    nt.links.new(mul.outputs["Vector"], add.inputs[0])
    nt.links.new(add.outputs["Vector"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return mat


def make_depth_material(z_near: float, z_far: float):
    mat, nt = _new_mat("R25D_Depth")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    cam = nt.nodes.new("ShaderNodeCameraData")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.clamp = True
    mr.inputs["From Min"].default_value = z_near
    mr.inputs["From Max"].default_value = z_far
    mr.inputs["To Min"].default_value = 0.0
    mr.inputs["To Max"].default_value = 1.0
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(cam.outputs["View Z Depth"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], comb.inputs["X"])
    nt.links.new(mr.outputs["Result"], comb.inputs["Y"])
    nt.links.new(mr.outputs["Result"], comb.inputs["Z"])
    nt.links.new(comb.outputs["Vector"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return mat


def make_invisible_material():
    mat, nt = _new_mat("R25D_Invisible")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    nt.links.new(tr.outputs["BSDF"], out.inputs["Surface"])
    return mat


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    args = parse_args()
    out_root = Path(args.out).resolve()
    views = select_views(args.views)
    canvas = int(args.size)
    scale_px = canvas / 2048.0

    # ---- build the original 3D VESPER (HD) ----
    arm, objects, stats = v3d_build.build_model(QUALITY["hd"])
    meshes = [o for o in objects if o is not None and o.type == "MESH"]
    mesh_by_name = {o.name: o for o in meshes}

    # rest pose (no action)
    if arm.animation_data is not None:
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    arm.rotation_euler = (0.0, 0.0, 0.0)
    scene = bpy.context.scene
    scene.frame_set(0)
    bpy.context.view_layer.update()

    # world bounds at rest
    zs, xs = [], []
    for o in meshes:
        mw = o.matrix_world
        for v in o.data.vertices:
            w = mw @ v.co
            zs.append(w.z)
            xs.append(w.x)
    z_min, z_max = min(zs), max(zs)
    h_world = z_max - z_min
    px_per_world = (CONTENT_H_PX * scale_px) / h_world
    ortho_scale = canvas / px_per_world
    baseline_y_px = BASELINE_Y_PX * scale_px
    z_cam = z_min + (baseline_y_px - canvas * 0.5) / px_per_world
    print("R25D bounds z=[%.4f, %.4f] h=%.4f px/world=%.3f ortho=%.4f cam_z=%.4f" % (
        z_min, z_max, h_world, px_per_world, ortho_scale, z_cam))

    # ---- render settings ----
    try:
        scene.render.engine = "BLENDER_EEVEE"
    except Exception:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.film_transparent = True
    scene.render.resolution_x = canvas
    scene.render.resolution_y = canvas
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 20
    scene.view_settings.view_transform = "Standard"
    try:
        scene.view_settings.look = "None"
    except Exception:
        pass
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0
    try:
        scene.eevee.taa_render_samples = int(args.samples)
    except Exception:
        pass

    # camera
    cam_data = bpy.data.cameras.new("R25D_Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam_data.clip_start = 0.05
    cam_data.clip_end = 60.0
    cam = bpy.data.objects.new("R25D_Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    bpy.context.view_layer.update()
    # remove any other camera influence
    world = scene.world
    if world is None:
        world = bpy.data.worlds.new("R25DWorld")
        scene.world = world

    # override materials
    mat_flat = make_flat_material()
    mat_normal = make_normal_material()
    cam_dist_guess = 12.0
    mat_depth = make_depth_material(cam_dist_guess - 4.5, cam_dist_guess + 4.5)  # replaced per camera distance
    mat_invis = make_invisible_material()

    orig_mats = {o.name: [s.material for s in o.material_slots] for o in meshes}

    def set_override(kind: str, staff_split: str | None = None):
        for o in meshes:
            orig = orig_mats[o.name]
            if kind == "flat":
                for i in range(len(o.material_slots)):
                    o.material_slots[i].link = "OBJECT"
                    o.material_slots[i].material = mat_flat
            elif kind == "normal":
                for i in range(len(o.material_slots)):
                    o.material_slots[i].link = "OBJECT"
                    o.material_slots[i].material = mat_normal
            elif kind == "depth":
                for i in range(len(o.material_slots)):
                    o.material_slots[i].link = "OBJECT"
                    o.material_slots[i].material = mat_depth
            elif kind == "flat_staff":
                for i in range(len(o.material_slots)):
                    o.material_slots[i].link = "OBJECT"
                    if o.name == "Staff":
                        oname = orig[i].name if orig[i] is not None else ""
                        o.material_slots[i].material = mat_flat if oname == staff_split else mat_invis
                    else:
                        o.material_slots[i].material = mat_flat
            elif kind == "restore":
                for i in range(len(o.material_slots)):
                    o.material_slots[i].link = "DATA"
                    o.material_slots[i].material = orig[i]

    def show_only(names):
        for o in meshes:
            o.hide_render = o.name not in names

    def render_png(path: Path):
        path.parent.mkdir(parents=True, exist_ok=True)
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)

    def project(world_pt: Vector):
        co = world_to_camera_view(scene, cam, Vector(world_pt))
        return [round(co.x * canvas, 1), round((1.0 - co.y) * canvas, 1)]

    manifest = {
        "schema": "abyss_ballade.rig25d.templates.v1",
        "canvas": canvas,
        "content_height_px": CONTENT_H_PX,
        "baseline_y_px": BASELINE_Y_PX,
        "center_x_px": CENTER_X_PX,
        "px_per_world_unit": round(px_per_world, 4),
        "source_model": "tools/blender/vesper3d (original procedural HD rig, rest pose)",
        "views": {},
    }

    for view_name, aim_deg, cam_mode in views:
        vdir = out_root / view_name
        vdir.mkdir(parents=True, exist_ok=True)
        # character rotation: rear view -> rotate by -aim about Z; front views rotate a bit for 3/4
        if cam_mode == "rear":
            arm.rotation_euler = (0.0, 0.0, math.radians(-aim_deg))
        else:
            arm.rotation_euler = (0.0, 0.0, math.radians(-aim_deg))  # front_3q: turn 24 deg
        bpy.context.view_layer.update()

        cam_y = -12.0
        if cam_mode == "rear":
            cam_pos = (0.0, cam_y, z_cam)
        else:
            cam_pos = (0.0, -cam_y, z_cam)
        look_at(cam, cam_pos, (0.0, 0.0, z_cam))
        depth_center = abs(cam_y) + (0.35 if cam_mode == "rear" else -0.35)
        mat_depth.node_tree.nodes["Map Range"].inputs["From Min"].default_value = depth_center - 2.6
        mat_depth.node_tree.nodes["Map Range"].inputs["From Max"].default_value = depth_center + 2.6
        bpy.context.view_layer.update()

        # ---- full guides ----
        show_only(set(mesh_by_name.keys()))
        set_override("flat")
        render_png(vdir / "color.png")
        set_override("normal")
        render_png(vdir / "normal.png")
        set_override("depth")
        render_png(vdir / "depth.png")

        # ---- solo layer passes ----
        layers_meta = []
        if not args.no_layers:
            ldir = vdir / "layers"
            ldir.mkdir(parents=True, exist_ok=True)
            # mean world-y per part (camera behind at -Y: larger y = farther = drawn first)
            means = {}
            for o in meshes:
                mw = o.matrix_world
                s = 0.0
                for v in o.data.vertices:
                    s += (mw @ v.co).y
                means[o.name] = s / max(1, len(o.data.vertices))
            for o in meshes:
                nm = o.name
                show_only({nm})
                set_override("flat")
                render_png(ldir / f"{nm}.png")
            # staff sub-passes: body / orb / gem by source material
            show_only({"Staff"})
            for tag, src_mat in (("Staff_shaft", "M_Leather"), ("Staff_orb", "M_Orb"), ("Staff_gem", "M_Gem")):
                set_override("flat_staff", staff_split=src_mat)
                render_png(ldir / f"{tag}.png")
            # depth-order heuristic: parts sorted back-to-front for this camera side
            if cam_mode == "rear":
                order = sorted(mesh_by_name.keys(), key=lambda n: -means[n])   # camera at -Y: larger y = farther
            else:
                order = sorted(mesh_by_name.keys(), key=lambda n: means[n])    # camera at +Y: smaller y = farther
            for idx, nm in enumerate(order):
                layers_meta.append({"name": nm, "file": f"layers/{nm}.png", "draw_rank": idx, "mean_y": round(means[nm], 4)})
            for tag in ("Staff_shaft", "Staff_orb", "Staff_gem"):
                layers_meta.append({"name": tag, "file": f"layers/{tag}.png", "draw_rank": 0, "mean_y": None})
            set_override("restore")

        # ---- anchors (2D pixels) ----
        mw_arm = arm.matrix_world.copy()
        bones_px = {}
        for bn in ANCHOR_BONES:
            b = arm.data.bones.get(bn)
            if b is None:
                continue
            hw = mw_arm @ b.head_local
            tw = mw_arm @ b.tail_local
            bones_px[bn] = {"head": project(hw), "tail": project(tw)}
        def rot_pt(p):
            return mw_arm @ Vector(p)
        extras_px = {
            "orb_center": project(rot_pt(ORB_CENTER)),
            "staff_bottom": project(rot_pt(STAFF_BOTTOM)),
            "staff_top": project(rot_pt(STAFF_TOP)),
        }
        manifest["views"][view_name] = {
            "aim_deg": aim_deg,
            "camera_mode": cam_mode,
            "rotation_z_deg": round(math.degrees(arm.rotation_euler.z), 3),
            "pixels_per_world_unit": round(px_per_world, 4),
            "files": {"color": "color.png", "normal": "normal.png", "depth": "depth.png"},
            "layers": layers_meta,
            "anchors_px": {"bones": bones_px, "points": extras_px},
        }
        print("R25D_VIEW_DONE", view_name, "aim", aim_deg, cam_mode)

    (out_root / "manifest_render.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print("R25D_RENDER_DONE", out_root, "views", len(views))


if __name__ == "__main__":
    main()
