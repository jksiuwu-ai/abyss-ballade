"""Studio preview renderer for the VESPER 3D model (EEVEE, orthographic turnaround)."""
from __future__ import annotations

import math
from pathlib import Path

import bpy
from mathutils import Euler, Vector

STUDIO_CAM = None
STUDIO_GROUND = None
STUDIO_LIGHTS = []

DEFAULT_VIEWS = {
    "front": ((0.0, 9.0, 1.95), (0.0, 0.0, 1.95), 4.35, (900, 1100)),
    "back": ((0.0, -9.0, 1.95), (0.0, 0.0, 1.95), 4.35, (900, 1100)),
    "left": ((-9.0, 0.0, 1.95), (0.0, 0.0, 1.95), 4.35, (900, 1100)),
    "right": ((9.0, 0.0, 1.95), (0.0, 0.0, 1.95), 4.35, (900, 1100)),
    "three_quarter": ((-5.2, 7.4, 2.35), (0.0, 0.0, 1.95), 4.45, (900, 1100)),
    "three_quarter_staff": ((5.2, 7.4, 2.35), (0.0, 0.0, 1.95), 4.45, (900, 1100)),
    "back_three_quarter": ((5.2, -7.4, 2.45), (0.0, 0.0, 1.95), 4.45, (900, 1100)),
    "face": ((0.0, 9.0, 2.56), (0.0, 0.0, 2.56), 1.85, (900, 900)),
    "upper_back": ((0.0, -9.0, 2.45), (0.0, 0.0, 2.45), 2.2, (900, 900)),
    "lower_front": ((0.0, 9.0, 1.05), (0.0, 0.0, 1.05), 2.25, (900, 900)),
    "lower_back": ((0.0, -9.0, 1.05), (0.0, 0.0, 1.05), 2.25, (900, 900)),
    "staff_head": ((1.05, 9.0, 2.72), (1.05, 0.0, 2.72), 1.25, (900, 900)),
}


def look_at(obj, loc, target):
    obj.location = Vector(loc)
    d = Vector(target) - Vector(loc)
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def setup_studio(remove_after=False):
    global STUDIO_CAM, STUDIO_GROUND
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except Exception:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.resolution_x = 900
    sc.render.resolution_y = 1100
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.film_transparent = False
    sc.render.fps = 30
    try:
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.look = "None"
    except Exception:
        pass
    sc.view_settings.exposure = 0.0
    sc.view_settings.gamma = 1.0
    try:
        sc.eevee.taa_render_samples = 32
    except Exception:
        pass
    if sc.world is None:
        sc.world = bpy.data.worlds.new("VesperStudioWorld")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.74, 0.72, 0.86, 1.0)
    bg.inputs["Strength"].default_value = 0.70

    if STUDIO_GROUND is None or not STUDIO_GROUND.name in bpy.data.objects:
        bpy.ops.mesh.primitive_plane_add(size=24, location=(0, 0, -0.004))
        ground = bpy.context.object
        ground.name = "VesperStudioGround"
        gm = bpy.data.materials.new("VesperStudioGroundMat")
        gm.use_nodes = True
        gb = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        gb.inputs["Base Color"].default_value = (0.72, 0.70, 0.82, 1.0)
        gb.inputs["Roughness"].default_value = 1.0
        ground.data.materials.append(gm)
        STUDIO_GROUND = ground

    if STUDIO_CAM is None or not STUDIO_CAM.name in bpy.data.objects:
        cam_data = bpy.data.cameras.new("VesperStudioCam")
        cam_obj = bpy.data.objects.new("VesperStudioCam", cam_data)
        sc.collection.objects.link(cam_obj)
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = 4.35
        sc.camera = cam_obj
        STUDIO_CAM = cam_obj

    STUDIO_LIGHTS.clear()

    def add_sun(name, rot_deg, energy, color=(1, 1, 1), angle=12.0):
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = energy
        ld.color = color
        try:
            ld.angle = math.radians(angle)
        except Exception:
            pass
        ob = bpy.data.objects.new(name, ld)
        sc.collection.objects.link(ob)
        ob.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
        STUDIO_LIGHTS.append(ob)
        return ob

    add_sun("VesperKey", (50, 0, 28), 2.55, (1.0, 0.985, 0.97))
    add_sun("VesperFill", (62, 0, -120), 1.05, (0.90, 0.92, 1.0))
    add_sun("VesperBackRim", (115, 0, 172), 1.15, (1.0, 0.88, 1.0))
    add_sun("VesperFrontFill", (74, 0, 2), 0.75, (1.0, 0.97, 0.99))
    return STUDIO_CAM


def render_view(folder, name, loc, target, ortho=4.35, res=(900, 1100)):
    setup_studio()
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = res
    STUDIO_CAM.data.ortho_scale = ortho
    look_at(STUDIO_CAM, loc, target)
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{name}.png"
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)
    return path


def render_named_views(folder, names=None, views=None):
    table = dict(DEFAULT_VIEWS)
    if views:
        table.update(views)
    names = names or list(table.keys())
    out = []
    for n in names:
        loc, tgt, ortho, res = table[n]
        out.append(render_view(folder, n, loc, tgt, ortho, res))
    return out
