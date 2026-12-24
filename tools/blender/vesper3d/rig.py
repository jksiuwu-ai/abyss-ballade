"""Armature, skin binding, animation actions, glTF export for VESPER 3D."""
from __future__ import annotations

import math
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

from config import *
from core import ACC

TWO_PI = 2.0 * math.pi


def _v(t):
    return Vector(t)


def _staff_at(z: float) -> Vector:
    bx, by, bz = STAFF_BOTTOM
    tx, ty, tz = STAFF_TOP
    t = (z - bz) / (tz - bz)
    return Vector((lerp(bx, tx, t), lerp(by, ty, t), z))


def bone_table():
    """(name, head, tail, parent, connect, deform)"""
    T = []
    T.append(("root", _v((0, 0, 0)), _v((0, 0, 0.22)), None, False, False))
    T.append(("hips", _v((0, 0.02, 1.18)), _v((0, 0.02, 1.36)), "root", False, True))
    T.append(("spine", _v((0, 0.02, 1.36)), _v((0, 0.02, 1.55)), "hips", True, True))
    T.append(("chest", _v((0, 0.02, 1.55)), _v((0, 0.02, 1.78)), "spine", True, True))
    T.append(("neck", _v((0, 0.03, 1.78)), _v((0, 0.03, 1.95)), "chest", True, True))
    T.append(("head", _v((0, 0.03, 1.95)), _v((0, 0.03, 2.78)), "neck", True, True))

    # arms (right = +X holds the staff)
    T.append(("upper_arm_R", _v(SH_R), _v(EL_R), "chest", False, True))
    T.append(("forearm_R", _v(EL_R), _v(WR_R), "upper_arm_R", True, True))
    T.append(("hand_R", _v(WR_R), _v((WR_R[0] + 0.035, WR_R[1] + 0.055, WR_R[2] - 0.045)), "forearm_R", True, True))
    T.append(("upper_arm_L", _v(SH_L), _v(EL_L), "chest", False, True))
    T.append(("forearm_L", _v(EL_L), _v(WR_L), "upper_arm_L", True, True))
    T.append(("hand_L", _v(WR_L), _v((HAND_L[0] - 0.008, HAND_L[1] + 0.01, HAND_L[2] - 0.09)), "forearm_L", True, True))

    # legs
    for s, sfx in ((1, "R"), (-1, "L")):
        x = s * LEG_X
        T.append(("thigh_" + sfx, _v((x, 0.012, 1.16)), _v((x, 0.018, 0.70)), "hips", False, True))
        T.append(("shin_" + sfx, _v((x, 0.018, 0.70)), _v((x, 0.022, 0.26)), "thigh_" + sfx, True, True))
        T.append(("foot_" + sfx, _v((x, 0.022, 0.26)), _v((x, 0.165, 0.085)), "shin_" + sfx, True, True))
        T.append(("toe_" + sfx, _v((x, 0.165, 0.085)), _v((x, 0.305, 0.075)), "foot_" + sfx, True, True))

    # hair secondary bones
    T.append(("hair_back_C", _v((0, -0.18, 3.12)), _v((0, -0.66, 1.46)), "head", False, True))
    T.append(("hair_back_R", _v((0.36, -0.14, 3.12)), _v((0.66, -0.52, 1.56)), "head", False, True))
    T.append(("hair_back_L", _v((-0.36, -0.14, 3.12)), _v((-0.66, -0.52, 1.56)), "head", False, True))
    T.append(("hair_side_R", _v((0.55, 0.21, 2.98)), _v((0.60, 0.33, 1.48)), "head", False, True))
    T.append(("hair_side_L", _v((-0.55, 0.21, 2.98)), _v((-0.60, 0.33, 1.48)), "head", False, True))
    T.append(("hair_bang_R", _v((0.28, 0.42, 3.16)), _v((0.55, 0.67, 2.86)), "head", False, True))
    T.append(("hair_bang_L", _v((-0.28, 0.42, 3.16)), _v((-0.55, 0.67, 2.86)), "head", False, True))

    # wings
    for s, sfx in ((1, "R"), (-1, "L")):
        w = Vector((0.745 * s, -0.33, 1.88))
        T.append(("wing_" + sfx, _v((0.26 * s, -0.225, 1.58)), w, "chest", False, True))
        T.append(("wing_" + sfx + "_tip", w, _v((1.12 * s, -0.39, 1.86)), "wing_" + sfx, True, True))

    # skirt sectors
    for name, deg in (("skirt_s_R", 0), ("skirt_f_R", 60), ("skirt_f_L", 120), ("skirt_s_L", 180),
                      ("skirt_b_L", 240), ("skirt_b_R", 300)):
        a = math.radians(deg)
        dx, dy = math.cos(a), math.sin(a) * 0.84
        T.append((name, _v((0.30 * dx, 0.02 + 0.30 * dy, 1.30)), _v((0.68 * dx, 0.02 + 0.68 * dy, 0.90)), "hips", False, True))
    # drape panels
    for name, deg in (("drape_R", 322), ("drape_L", 218)):
        a = math.radians(deg)
        dx, dy = math.cos(a), math.sin(a) * 0.90
        T.append((name, _v((0.34 * dx, 0.02 + 0.34 * dy, 1.18)), _v((0.78 * dx, 0.02 + 0.78 * dy, 0.63)), "hips", False, True))

    # ribbons
    T.append(("ribbon_front", _v((0, 0.235, 1.29)), _v((0, 0.36, 1.02)), "spine", False, True))
    T.append(("ribbon_back", _v((0, -0.232, 1.29)), _v((0, -0.42, 0.86)), "hips", False, True))

    # staff + orb (follow the right hand)
    g = _staff_at(STAFF_GRIP_Z)
    T.append(("staff", g, _staff_at(2.12), "hand_R", False, True))
    T.append(("orb", _v(ORB_CENTER), _v((ORB_CENTER[0], ORB_CENTER[1], ORB_CENTER[2] + 0.26)), "staff", False, True))
    return T


def build_armature():
    data = bpy.data.armatures.new("Vesper3DRig")
    obj = bpy.data.objects.new("Vesper3DRig", data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    table = bone_table()
    for name, head, tail, parent, connect, deform in table:
        eb = data.edit_bones.new(name)
        eb.head = head
        eb.tail = tail
        eb.use_deform = deform
        if parent:
            eb.parent = data.edit_bones[parent]
            eb.use_connect = bool(connect)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    return obj


def bind_meshes(arm_obj, objects):
    """Parent meshes to the armature with Armature modifier; validate vertex groups."""
    bone_names = {b.name for b in arm_obj.data.bones}
    problems = []
    for obj in objects:
        if obj is None:
            continue
        obj.parent = arm_obj
        obj.matrix_parent_inverse = Matrix.Identity(4)
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = arm_obj
        mod.use_vertex_groups = True
        for vg in obj.vertex_groups:
            if vg.name not in bone_names:
                problems.append((obj.name, vg.name))
    if problems:
        raise RuntimeError("Vertex groups without bones: %s" % sorted(set(problems))[:12])


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------


def _rest_q(arm_obj, name):
    return arm_obj.data.bones[name].matrix_local.to_quaternion()


def _pose_quat(rest_q: Quaternion, rot_deg):
    R = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ").to_quaternion()
    return rest_q.inverted() @ R @ rest_q


def make_action(arm_obj, name: str, keys, frame_end: int, loop: bool = False):
    """keys: list of (frame, pose_dict). pose_dict: bone -> {"rot": (x,y,z) deg, "loc": (x,y,z) world, "scale": s}."""
    arm_obj.animation_data_create()
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm_obj.animation_data.action = act
    # Blender 4.4+/5.x slotted actions: make sure a slot exists and is active
    try:
        if hasattr(arm_obj.animation_data, "action_slot"):
            if len(act.slots) == 0:
                slot = act.slots.new(id_type="OBJECT", name=arm_obj.name)
            else:
                slot = act.slots[0]
            arm_obj.animation_data.action_slot = slot
    except Exception as exc:  # pragma: no cover - older Blender
        print("slot setup note:", exc)

    bones = set()
    for _f, pose in keys:
        bones.update(pose.keys())
    for f, pose in keys:
        for bname in sorted(bones):
            pb = arm_obj.pose.bones.get(bname)
            if pb is None:
                raise RuntimeError("Pose references missing bone: " + bname)
            pb.rotation_mode = "QUATERNION"
            rest_q = _rest_q(arm_obj, bname)
            spec = pose.get(bname, {})
            rot = spec.get("rot", (0.0, 0.0, 0.0))
            pb.rotation_quaternion = _pose_quat(rest_q, rot)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if any("loc" in p.get(bname, {}) for _pf, p in keys):
                loc_w = Vector(spec.get("loc", (0.0, 0.0, 0.0)))
                pb.location = rest_q.inverted() @ loc_w
                pb.keyframe_insert("location", frame=f)
            if any("scale" in p.get(bname, {}) for _pf, p in keys):
                sc = spec.get("scale", 1.0)
                if isinstance(sc, (int, float)):
                    sc = (sc, sc, sc)
                pb.scale = sc
                pb.keyframe_insert("scale", frame=f)
    # clean frame range
    try:
        act.use_frame_range = True
        act.frame_start = 0
        act.frame_end = frame_end
        act.use_cyclic = loop
    except Exception:
        pass
    # smooth interpolation (Bezier auto-clamped) is default; ensure all keys auto
    try:
        for fc in act.fcurves:
            for kp in fc.keyframe_points:
                kp.interpolation = "BEZIER"
                kp.handle_left_type = "AUTO_CLAMPED"
                kp.handle_right_type = "AUTO_CLAMPED"
    except Exception:
        pass
    return act


def _reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion((1, 0, 0, 0))
        pb.location = Vector((0, 0, 0))
        pb.scale = Vector((1, 1, 1))


# ---- pose helper -----------------------------------------------------------------

def P(**kw):
    """Build a pose dict from keyword args: bone names use _ instead of . (none have dots here)."""
    out = {}
    for k, v in kw.items():
        if k.endswith("_rot"):
            out.setdefault(k[:-4], {})["rot"] = v
        elif k.endswith("_loc"):
            out.setdefault(k[:-4], {})["loc"] = v
        elif k.endswith("_scale"):
            out.setdefault(k[:-4], {})["scale"] = v
    return out


def _merge(*poses):
    out = {}
    for p in poses:
        for b, spec in p.items():
            out.setdefault(b, {}).update(spec)
    return out


def _idle_keys():
    def k(f, t):
        # t = phase 0..1 over the loop
        ph = TWO_PI * t
        breath = math.sin(ph)
        sway = math.sin(ph + 0.6)
        pose = {
            "hips": {"loc": (0.0, 0.0, -0.010 + 0.012 * breath), "rot": (0.6 * breath, 0.5 * math.sin(ph + 1.1), 0.0)},
            "spine": {"rot": (-1.2 * breath, 0.0, 0.7 * sway)},
            "chest": {"rot": (-1.4 * breath, 0.0, 0.9 * math.sin(ph + 0.3))},
            "neck": {"rot": (0.8 * breath, 0.0, -0.6 * sway)},
            "head": {"rot": (1.0 * math.sin(ph - 0.4), 1.2 * math.sin(ph + 1.4), -1.6 * sway)},
            "upper_arm_L": {"rot": (2.2 * math.sin(ph + 0.5), 0.0, -1.2 * sway)},
            "forearm_L": {"rot": (1.8 * math.sin(ph + 0.9), 0.0, 0.0)},
            "hand_L": {"rot": (2.5 * math.sin(ph + 1.3), 0.0, 0.0)},
            "upper_arm_R": {"rot": (1.0 * math.sin(ph + 0.2), 0.0, 0.6 * sway)},
            "forearm_R": {"rot": (0.8 * math.sin(ph + 0.6), 0.0, 0.0)},
            "staff": {"rot": (0.9 * math.sin(ph + 0.8), 0.0, 1.1 * sway)},
            # wings: slow breathe-flap with tip lag
            "wing_R": {"rot": (0.0, -(4.5 + 5.5 * math.sin(ph - 0.2)), -4.0 - 2.0 * math.sin(ph))},
            "wing_R_tip": {"rot": (0.0, -(5.0 * math.sin(ph - 0.75)), -2.0 * math.sin(ph - 0.7))},
            "wing_L": {"rot": (0.0, (4.5 + 5.5 * math.sin(ph - 0.2)), 4.0 + 2.0 * math.sin(ph))},
            "wing_L_tip": {"rot": (0.0, (5.0 * math.sin(ph - 0.75)), 2.0 * math.sin(ph - 0.7))},
            # hair sway
            "hair_back_C": {"rot": (1.8 * math.sin(ph - 0.7), 1.2 * math.sin(ph - 0.2), 0.0)},
            "hair_back_R": {"rot": (1.5 * math.sin(ph - 0.9), 0.0, 1.6 * math.sin(ph - 0.5))},
            "hair_back_L": {"rot": (1.5 * math.sin(ph - 0.5), 0.0, 1.6 * math.sin(ph - 0.1))},
            "hair_side_R": {"rot": (1.4 * math.sin(ph - 0.6), 0.0, 1.5 * math.sin(ph - 0.2))},
            "hair_side_L": {"rot": (1.4 * math.sin(ph - 0.2), 0.0, 1.5 * math.sin(ph + 0.2))},
            "hair_bang_R": {"rot": (1.0 * math.sin(ph - 0.5), 0.0, 0.8 * math.sin(ph - 0.1))},
            "hair_bang_L": {"rot": (1.0 * math.sin(ph - 0.1), 0.0, 0.8 * math.sin(ph + 0.3))},
            # skirt gentle bell sway
            "skirt_f_R": {"rot": (-1.6 * breath, 1.2 * math.sin(ph - 0.3), 0.0)},
            "skirt_f_L": {"rot": (-1.6 * breath, 1.2 * math.sin(ph - 0.3), 0.0)},
            "skirt_s_R": {"rot": (0.8 * sway, 2.0 * math.sin(ph - 0.4), 0.0)},
            "skirt_s_L": {"rot": (-0.8 * sway, 2.0 * math.sin(ph - 0.4), 0.0)},
            "skirt_b_L": {"rot": (2.0 * math.sin(ph - 0.6), 0.0, 0.0)},
            "skirt_b_R": {"rot": (2.0 * math.sin(ph - 0.6), 0.0, 0.0)},
            "drape_R": {"rot": (1.8 * math.sin(ph - 0.8), 2.0 * math.sin(ph - 0.5), 0.0)},
            "drape_L": {"rot": (1.8 * math.sin(ph - 0.8), 2.0 * math.sin(ph - 0.5), 0.0)},
            "ribbon_front": {"rot": (3.0 * math.sin(ph - 0.7), 0.0, 2.0 * math.sin(ph - 0.3))},
            "ribbon_back": {"rot": (3.2 * math.sin(ph - 0.9), 0.0, 2.2 * math.sin(ph - 0.4))},
            "orb": {"scale": 1.0 + 0.075 * (0.5 + 0.5 * math.sin(ph * 2.0 - 0.5))},
        }
        return pose

    frames = [0, 18, 36, 54, 72]
    return [(f, k(f, f / 72.0)) for f in frames], 72, True


def _run_keys():
    # 4-phase run cycle over 20 frames: f0 contact (L front), f5 pass/down, f10 contact (R front), f15 pass/down, f20 = f0
    def k(t, phase_flip=False):
        ph = TWO_PI * t
        s = math.sin(ph)
        c = math.cos(ph)
        # vertical bounce: low at f2.5/f12.5 (just after contact), high at f7.5/f17.5 (flight). With keys at 0,5,10,15,20 use cos(2ph)
        bounce = -math.cos(2.0 * ph)  # f0 -> -1 (low), f5 -> +1 (high), f10 -> -1 ...
        return {}
    # explicit key poses for clarity
    def leg(side, thigh, shin, foot, toe=0.0):
        f = "R" if side == "R" else "L"
        return {
            "thigh_" + f: {"rot": (thigh, 0.0, 0.0)},
            "shin_" + f: {"rot": (shin, 0.0, 0.0)},
            "foot_" + f: {"rot": (foot, 0.0, 0.0)},
            "toe_" + f: {"rot": (toe, 0.0, 0.0)},
        }

    def wing_flap(amp, sweep=10.0, lag=0.0, base=6.0):
        return {
            "wing_R": {"rot": (0.0, -(base + amp * 0.75), -sweep)},
            "wing_R_tip": {"rot": (0.0, -amp, -sweep * 0.4)},
            "wing_L": {"rot": (0.0, (base + amp * 0.75), sweep)},
            "wing_L_tip": {"rot": (0.0, amp, sweep * 0.4)},
        }

    # contact A: left leg forward, right leg trailing; torso leans forward, hips twist
    k0 = _merge(
        {"hips": {"loc": (0.0, 0.0, -0.020), "rot": (-7.0, 2.0, 7.0)},
         "spine": {"rot": (-6.0, 0.0, -6.0)}, "chest": {"rot": (-5.0, 0.0, -8.0)},
         "neck": {"rot": (5.0, 0.0, 4.0)}, "head": {"rot": (6.0, 0.0, 5.0)},
         "upper_arm_L": {"rot": (-24.0, 4.0, -3.0)}, "forearm_L": {"rot": (18.0, 0.0, 0.0)}, "hand_L": {"rot": (8.0, 0.0, 0.0)},
         "upper_arm_R": {"rot": (4.0, -2.0, 2.0)}, "forearm_R": {"rot": (3.0, 0.0, 0.0)},
         "staff": {"rot": (10.5, 0.0, -3.0)},
         "ribbon_front": {"rot": (-9.0, 0.0, 3.0)}, "ribbon_back": {"rot": (-11.0, 0.0, -3.0)},
         "hair_back_C": {"rot": (-9.0, 1.5, 0.0)}, "hair_back_R": {"rot": (-6.0, 0.0, -3.0)}, "hair_back_L": {"rot": (-6.0, 0.0, 3.0)},
         "hair_side_R": {"rot": (-5.0, 0.0, 2.0)}, "hair_side_L": {"rot": (-5.0, 0.0, -2.0)},
         "hair_bang_R": {"rot": (1.5, 0.0, 1.0)}, "hair_bang_L": {"rot": (1.5, 0.0, -1.0)},
         "drape_R": {"rot": (-8.0, 3.0, 0.0)}, "drape_L": {"rot": (-9.0, 3.0, 0.0)},
         "skirt_f_R": {"rot": (-5.0, 0.0, 2.0)}, "skirt_f_L": {"rot": (-7.0, 0.0, -2.0)},
         "skirt_s_R": {"rot": (-3.0, 0.0, 0.0)}, "skirt_s_L": {"rot": (-4.0, 0.0, 0.0)},
         "skirt_b_L": {"rot": (-10.0, 0.0, 0.0)}, "skirt_b_R": {"rot": (-10.0, 0.0, 0.0)},
         "orb": {"scale": 1.05}},
        leg("L", 34.0, -6.0, 6.0, 0.0), leg("R", -28.0, -32.0, -18.0, -12.0),
        {"wing_R": {"rot": (0.0, -7.0, -12.0)}, "wing_R_tip": {"rot": (0.0, -2.0, -5.0)},
         "wing_L": {"rot": (0.0, 7.0, 12.0)}, "wing_L_tip": {"rot": (0.0, 2.0, 5.0)}})

    # passing/down A (f5): left leg supports upright, right leg folds up behind; body highest
    k5 = _merge(
        {"hips": {"loc": (0.0, 0.0, 0.030), "rot": (-8.0, 0.0, 0.0)},
         "spine": {"rot": (-7.0, 0.0, 0.0)}, "chest": {"rot": (-5.0, 0.0, 0.0)},
         "neck": {"rot": (5.5, 0.0, 0.0)}, "head": {"rot": (6.5, 0.0, 0.0)},
         "upper_arm_L": {"rot": (-2.0, 2.0, 0.0)}, "forearm_L": {"rot": (24.0, 0.0, 0.0)}, "hand_L": {"rot": (4.0, 0.0, 0.0)},
         "upper_arm_R": {"rot": (2.0, 0.0, 0.0)}, "forearm_R": {"rot": (2.0, 0.0, 0.0)},
         "staff": {"rot": (10.0, 0.0, 0.0)},
         "ribbon_front": {"rot": (-11.0, 0.0, 0.0)}, "ribbon_back": {"rot": (-13.0, 0.0, 0.0)},
         "hair_back_C": {"rot": (-11.0, 0.0, 0.0)}, "hair_back_R": {"rot": (-8.0, 0.0, 0.0)}, "hair_back_L": {"rot": (-8.0, 0.0, 0.0)},
         "hair_side_R": {"rot": (-6.0, 0.0, 0.0)}, "hair_side_L": {"rot": (-6.0, 0.0, 0.0)},
         "drape_R": {"rot": (-10.0, 0.0, 0.0)}, "drape_L": {"rot": (-10.0, 0.0, 0.0)},
         "skirt_f_R": {"rot": (-8.0, 0.0, 0.0)}, "skirt_f_L": {"rot": (-8.0, 0.0, 0.0)},
         "skirt_s_R": {"rot": (-5.0, 0.0, 0.0)}, "skirt_s_L": {"rot": (-5.0, 0.0, 0.0)},
         "skirt_b_L": {"rot": (-12.0, 0.0, 0.0)}, "skirt_b_R": {"rot": (-12.0, 0.0, 0.0)},
         "orb": {"scale": 1.10}},
        leg("L", 12.0, -4.0, 0.0, 0.0), leg("R", -8.0, -62.0, -26.0, -8.0),
        {"wing_R": {"rot": (0.0, -13.0, -13.0)}, "wing_R_tip": {"rot": (0.0, -9.0, -5.0)},
         "wing_L": {"rot": (0.0, 13.0, 13.0)}, "wing_L_tip": {"rot": (0.0, 9.0, 5.0)}})

    # contact B (f10): mirror of k0
    k10 = _merge(
        {"hips": {"loc": (0.0, 0.0, -0.020), "rot": (-7.0, -2.0, -7.0)},
         "spine": {"rot": (-6.0, 0.0, 6.0)}, "chest": {"rot": (-5.0, 0.0, 8.0)},
         "neck": {"rot": (5.0, 0.0, -4.0)}, "head": {"rot": (6.0, 0.0, -5.0)},
         "upper_arm_L": {"rot": (26.0, 4.0, 3.0)}, "forearm_L": {"rot": (34.0, 0.0, 0.0)}, "hand_L": {"rot": (-4.0, 0.0, 0.0)},
         "upper_arm_R": {"rot": (1.0, -2.0, -2.0)}, "forearm_R": {"rot": (3.0, 0.0, 0.0)},
         "staff": {"rot": (10.5, 0.0, 3.0)},
         "ribbon_front": {"rot": (-9.0, 0.0, -3.0)}, "ribbon_back": {"rot": (-11.0, 0.0, 3.0)},
         "hair_back_C": {"rot": (-9.0, -1.5, 0.0)}, "hair_back_R": {"rot": (-6.0, 0.0, 3.0)}, "hair_back_L": {"rot": (-6.0, 0.0, -3.0)},
         "hair_side_R": {"rot": (-5.0, 0.0, -2.0)}, "hair_side_L": {"rot": (-5.0, 0.0, 2.0)},
         "hair_bang_R": {"rot": (1.5, 0.0, -1.0)}, "hair_bang_L": {"rot": (1.5, 0.0, 1.0)},
         "drape_R": {"rot": (-8.0, -3.0, 0.0)}, "drape_L": {"rot": (-9.0, -3.0, 0.0)},
         "skirt_f_R": {"rot": (-7.0, 0.0, 2.0)}, "skirt_f_L": {"rot": (-5.0, 0.0, -2.0)},
         "skirt_s_R": {"rot": (-4.0, 0.0, 0.0)}, "skirt_s_L": {"rot": (-3.0, 0.0, 0.0)},
         "skirt_b_L": {"rot": (-10.0, 0.0, 0.0)}, "skirt_b_R": {"rot": (-10.0, 0.0, 0.0)},
         "orb": {"scale": 1.05}},
        leg("R", 34.0, -6.0, 6.0, 0.0), leg("L", -28.0, -32.0, -18.0, -12.0),
        {"wing_R": {"rot": (0.0, -7.0, -12.0)}, "wing_R_tip": {"rot": (0.0, -2.0, -5.0)},
         "wing_L": {"rot": (0.0, 7.0, 12.0)}, "wing_L_tip": {"rot": (0.0, 2.0, 5.0)}})

    # passing/down B (f15): mirror of k5
    k15 = _merge(
        {"hips": {"loc": (0.0, 0.0, 0.030), "rot": (-8.0, 0.0, 0.0)},
         "spine": {"rot": (-7.0, 0.0, 0.0)}, "chest": {"rot": (-5.0, 0.0, 0.0)},
         "neck": {"rot": (5.5, 0.0, 0.0)}, "head": {"rot": (6.5, 0.0, 0.0)},
         "upper_arm_L": {"rot": (14.0, 2.0, 0.0)}, "forearm_L": {"rot": (30.0, 0.0, 0.0)}, "hand_L": {"rot": (0.0, 0.0, 0.0)},
         "upper_arm_R": {"rot": (2.0, 0.0, 0.0)}, "forearm_R": {"rot": (2.0, 0.0, 0.0)},
         "staff": {"rot": (10.0, 0.0, 0.0)},
         "ribbon_front": {"rot": (-11.0, 0.0, 0.0)}, "ribbon_back": {"rot": (-13.0, 0.0, 0.0)},
         "hair_back_C": {"rot": (-11.0, 0.0, 0.0)}, "hair_back_R": {"rot": (-8.0, 0.0, 0.0)}, "hair_back_L": {"rot": (-8.0, 0.0, 0.0)},
         "hair_side_R": {"rot": (-6.0, 0.0, 0.0)}, "hair_side_L": {"rot": (-6.0, 0.0, 0.0)},
         "drape_R": {"rot": (-10.0, 0.0, 0.0)}, "drape_L": {"rot": (-10.0, 0.0, 0.0)},
         "skirt_f_R": {"rot": (-8.0, 0.0, 0.0)}, "skirt_f_L": {"rot": (-8.0, 0.0, 0.0)},
         "skirt_s_R": {"rot": (-5.0, 0.0, 0.0)}, "skirt_s_L": {"rot": (-5.0, 0.0, 0.0)},
         "skirt_b_L": {"rot": (-12.0, 0.0, 0.0)}, "skirt_b_R": {"rot": (-12.0, 0.0, 0.0)},
         "orb": {"scale": 1.10}},
        leg("R", 12.0, -4.0, 0.0, 0.0), leg("L", -8.0, -62.0, -26.0, -8.0),
        {"wing_R": {"rot": (0.0, -13.0, -13.0)}, "wing_R_tip": {"rot": (0.0, -9.0, -5.0)},
         "wing_L": {"rot": (0.0, 13.0, 13.0)}, "wing_L_tip": {"rot": (0.0, 9.0, 5.0)}})

    return [(0, k0), (5, k5), (10, k10), (15, k15), (20, k0)], 20, True


def _neutral():
    return {
        "hips": {"loc": (0.0, 0.0, 0.0), "rot": (0.0, 0.0, 0.0)},
        "spine": {"rot": (0.0, 0.0, 0.0)}, "chest": {"rot": (0.0, 0.0, 0.0)},
        "neck": {"rot": (0.0, 0.0, 0.0)}, "head": {"rot": (0.0, 0.0, 0.0)},
        "upper_arm_L": {"rot": (0.0, 0.0, 0.0)}, "forearm_L": {"rot": (0.0, 0.0, 0.0)}, "hand_L": {"rot": (0.0, 0.0, 0.0)},
        "upper_arm_R": {"rot": (0.0, 0.0, 0.0)}, "forearm_R": {"rot": (0.0, 0.0, 0.0)}, "hand_R": {"rot": (0.0, 0.0, 0.0)},
        "staff": {"rot": (0.0, 0.0, 0.0)}, "orb": {"scale": 1.0},
        "thigh_L": {"rot": (0.0, 0.0, 0.0)}, "shin_L": {"rot": (0.0, 0.0, 0.0)}, "foot_L": {"rot": (0.0, 0.0, 0.0)}, "toe_L": {"rot": (0.0, 0.0, 0.0)},
        "thigh_R": {"rot": (0.0, 0.0, 0.0)}, "shin_R": {"rot": (0.0, 0.0, 0.0)}, "foot_R": {"rot": (0.0, 0.0, 0.0)}, "toe_R": {"rot": (0.0, 0.0, 0.0)},
        "wing_R": {"rot": (0.0, -3.0, -2.0)}, "wing_R_tip": {"rot": (0.0, -1.0, -1.0)},
        "wing_L": {"rot": (0.0, 3.0, 2.0)}, "wing_L_tip": {"rot": (0.0, 1.0, 1.0)},
        "hair_back_C": {"rot": (0.0, 0.0, 0.0)}, "hair_back_R": {"rot": (0.0, 0.0, 0.0)}, "hair_back_L": {"rot": (0.0, 0.0, 0.0)},
        "hair_side_R": {"rot": (0.0, 0.0, 0.0)}, "hair_side_L": {"rot": (0.0, 0.0, 0.0)},
        "hair_bang_R": {"rot": (0.0, 0.0, 0.0)}, "hair_bang_L": {"rot": (0.0, 0.0, 0.0)},
        "skirt_f_R": {"rot": (0.0, 0.0, 0.0)}, "skirt_f_L": {"rot": (0.0, 0.0, 0.0)},
        "skirt_s_R": {"rot": (0.0, 0.0, 0.0)}, "skirt_s_L": {"rot": (0.0, 0.0, 0.0)},
        "skirt_b_L": {"rot": (0.0, 0.0, 0.0)}, "skirt_b_R": {"rot": (0.0, 0.0, 0.0)},
        "drape_R": {"rot": (0.0, 0.0, 0.0)}, "drape_L": {"rot": (0.0, 0.0, 0.0)},
        "ribbon_front": {"rot": (0.0, 0.0, 0.0)}, "ribbon_back": {"rot": (0.0, 0.0, 0.0)},
    }


def _cast_keys():
    N = _neutral()

    def pose_at(amount, arm_x, fore_x, staff_x, spine_x, chest_x, head_x, wing_raise, back_flow, orb_s, z=0.0):
        p = _merge(N, {
            "hips": {"loc": (0.0, 0.0, z), "rot": (spine_x * 0.35, 0.0, -amount * 3.0)},
            "spine": {"rot": (spine_x, 0.0, amount * 4.0)},
            "chest": {"rot": (chest_x, 0.0, amount * 6.0)},
            "neck": {"rot": (-head_x * 0.4, 0.0, -amount * 2.0)},
            "head": {"rot": (head_x, 0.0, -amount * 3.0)},
            "upper_arm_R": {"rot": (arm_x, -amount * 8.0, amount * 4.0)},
            "forearm_R": {"rot": (fore_x, 0.0, 0.0)},
            "hand_R": {"rot": (-amount * 6.0, 0.0, 0.0)},
            "staff": {"rot": (staff_x, 0.0, amount * 5.0)},
            "upper_arm_L": {"rot": (-amount * 20.0, amount * 10.0, -amount * 8.0)},
            "forearm_L": {"rot": (amount * 22.0, 0.0, 0.0)},
            "hand_L": {"rot": (amount * 10.0, 0.0, 0.0)},
            "wing_R": {"rot": (0.0, -(3.0 + wing_raise), -(2.0 + amount * 6.0))},
            "wing_R_tip": {"rot": (0.0, -(1.0 + wing_raise * 0.8), -amount * 3.0)},
            "wing_L": {"rot": (0.0, (3.0 + wing_raise), (2.0 + amount * 6.0))},
            "wing_L_tip": {"rot": (0.0, (1.0 + wing_raise * 0.8), amount * 3.0)},
            "hair_back_C": {"rot": (-back_flow, 0.0, 0.0)},
            "hair_back_R": {"rot": (-back_flow * 0.8, 0.0, -back_flow * 0.25)},
            "hair_back_L": {"rot": (-back_flow * 0.8, 0.0, back_flow * 0.25)},
            "hair_side_R": {"rot": (-back_flow * 0.5, 0.0, -back_flow * 0.2)},
            "hair_side_L": {"rot": (-back_flow * 0.5, 0.0, back_flow * 0.2)},
            "skirt_f_R": {"rot": (-back_flow * 0.45, 0.0, 0.0)}, "skirt_f_L": {"rot": (-back_flow * 0.45, 0.0, 0.0)},
            "skirt_s_R": {"rot": (-back_flow * 0.25, 0.0, 0.0)}, "skirt_s_L": {"rot": (-back_flow * 0.25, 0.0, 0.0)},
            "skirt_b_L": {"rot": (-back_flow * 0.7, 0.0, 0.0)}, "skirt_b_R": {"rot": (-back_flow * 0.7, 0.0, 0.0)},
            "drape_R": {"rot": (-back_flow * 0.7, 0.0, 0.0)}, "drape_L": {"rot": (-back_flow * 0.7, 0.0, 0.0)},
            "ribbon_front": {"rot": (-back_flow * 0.7, 0.0, 0.0)}, "ribbon_back": {"rot": (-back_flow * 0.85, 0.0, 0.0)},
            "orb": {"scale": orb_s},
        })
        # subtle stance: left leg braces forward, right leg back
        if amount > 0.05:
            p = _merge(p, {
                "thigh_L": {"rot": (amount * 7.0, 0.0, 0.0)}, "shin_L": {"rot": (-amount * 9.0, 0.0, 0.0)},
                "thigh_R": {"rot": (-amount * 5.0, 0.0, 0.0)}, "shin_R": {"rot": (-amount * 4.0, 0.0, 0.0)},
                "foot_R": {"rot": (amount * 6.0, 0.0, 0.0)},
            })
        return p

    keys = [
        (0, pose_at(0.0, 0, 0, 0, 0, 0, 0, 0, 0, 1.00)),
        (4, pose_at(0.25, -8, 4, 6, 3.5, 3.0, 3.0, 2, -2, 1.08, 0.01)),      # anticipation: slight back lean
        (11, pose_at(1.0, 34, 16, -34, -5.0, -7.0, 9.0, 20, 10, 1.46, -0.025)),  # release: staff thrust, orb flare
        (17, pose_at(0.85, 30, 14, -30, -4.0, -6.0, 8.0, 15, 8, 1.32, -0.015)),
        (22, pose_at(0.40, 12, 6, -10, -1.5, -2.0, 3.0, 6, 3, 1.10, 0.0)),
        (27, pose_at(0.0, 0, 0, 0, 0, 0, 0, 0, 0, 1.00)),
    ]
    return keys, 27, False


def _hit_keys():
    N = _neutral()

    def p(amount, z, head_x, head_z, left_x, left_y, right_x, staff_x, wing_r, hair_f, orb_s, spine_x, chest_x, skirt_f):
        return _merge(N, {
            "hips": {"loc": (0.0, 0.0, z), "rot": (spine_x * 0.5, head_z * 0.2, head_z * 0.3)},
            "spine": {"rot": (spine_x, 0.0, head_z * 0.5)},
            "chest": {"rot": (chest_x, 0.0, head_z * 0.7)},
            "neck": {"rot": (head_x * 0.4, 0.0, -head_z * 0.3)},
            "head": {"rot": (head_x, head_z * 0.4, head_z)},
            "upper_arm_L": {"rot": (left_x, left_y, -amount * 10.0)},
            "forearm_L": {"rot": (amount * 22.0, 0.0, 0.0)},
            "hand_L": {"rot": (amount * 14.0, 0.0, 0.0)},
            "upper_arm_R": {"rot": (right_x, 0.0, amount * 5.0)},
            "forearm_R": {"rot": (amount * 6.0, 0.0, 0.0)},
            "staff": {"rot": (staff_x, 0.0, -amount * 6.0)},
            "wing_R": {"rot": (0.0, -(3.0 + wing_r), -2.0 - amount * 10.0)},
            "wing_R_tip": {"rot": (0.0, -(1.0 + wing_r * 0.85), -amount * 5.0)},
            "wing_L": {"rot": (0.0, (3.0 + wing_r), 2.0 + amount * 10.0)},
            "wing_L_tip": {"rot": (0.0, (1.0 + wing_r * 0.85), amount * 5.0)},
            "hair_back_C": {"rot": (hair_f, 0.0, amount * 2.0)},
            "hair_back_R": {"rot": (hair_f * 0.8, 0.0, amount * 5.0)},
            "hair_back_L": {"rot": (hair_f * 0.8, 0.0, -amount * 5.0)},
            "hair_side_R": {"rot": (hair_f * 0.6, 0.0, amount * 3.0)},
            "hair_side_L": {"rot": (hair_f * 0.6, 0.0, -amount * 3.0)},
            "skirt_f_R": {"rot": (skirt_f, 0.0, 0.0)}, "skirt_f_L": {"rot": (skirt_f, 0.0, 0.0)},
            "skirt_s_R": {"rot": (skirt_f * 0.6, 0.0, 0.0)}, "skirt_s_L": {"rot": (skirt_f * 0.6, 0.0, 0.0)},
            "skirt_b_L": {"rot": (skirt_f * 0.9, 0.0, 0.0)}, "skirt_b_R": {"rot": (skirt_f * 0.9, 0.0, 0.0)},
            "drape_R": {"rot": (skirt_f, 0.0, 0.0)}, "drape_L": {"rot": (skirt_f, 0.0, 0.0)},
            "ribbon_front": {"rot": (skirt_f * 1.2, 0.0, 0.0)}, "ribbon_back": {"rot": (skirt_f * 1.3, 0.0, 0.0)},
            "orb": {"scale": orb_s},
            "thigh_L": {"rot": (-amount * 4.0, 0.0, 0.0)}, "shin_L": {"rot": (-amount * 6.0, 0.0, 0.0)},
            "thigh_R": {"rot": (-amount * 3.0, 0.0, 0.0)}, "shin_R": {"rot": (-amount * 5.0, 0.0, 0.0)},
        })

    keys = [
        (0, p(0.0, 0.0, 0, 0, 0, 0, 0, 0, 0, 0, 1.0, 0, 0, 0)),
        (2, p(1.0, -0.035, 13.0, -9.0, -16.0, 14.0, -9.0, 9.0, 16.0, 9.0, 0.86, 8.0, 8.0, 6.0)),
        (5, p(0.75, -0.015, 2.0, 5.0, -6.0, 6.0, -3.0, 3.0, 9.0, -8.0, 0.90, 1.5, 1.0, -4.0)),
        (9, p(0.30, -0.004, -2.0, -2.0, 2.0, 2.0, 1.0, 0.0, 3.0, 3.0, 0.97, -1.0, -1.0, 1.5)),
        (15, p(0.0, 0.0, 0, 0, 0, 0, 0, 0, 0, 0, 1.0, 0, 0, 0)),
    ]
    return keys, 15, False


def build_actions(arm_obj):
    actions = {}
    idle_keys, f_end, loop = _idle_keys()
    actions["idle"] = make_action(arm_obj, "idle", idle_keys, f_end, loop)
    run_keys, f_end, loop = _run_keys()
    actions["run"] = make_action(arm_obj, "run", run_keys, f_end, loop)
    cast_keys, f_end, loop = _cast_keys()
    actions["cast"] = make_action(arm_obj, "cast", cast_keys, f_end, loop)
    hit_keys, f_end, loop = _hit_keys()
    actions["hit"] = make_action(arm_obj, "hit", hit_keys, f_end, loop)
    _reset_pose(arm_obj)
    arm_obj.animation_data.action = actions["idle"]
    try:
        if hasattr(arm_obj.animation_data, "action_slot") and len(actions["idle"].slots) > 0:
            arm_obj.animation_data.action_slot = actions["idle"].slots[0]
    except Exception:
        pass
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = 72
    bpy.context.scene.frame_set(0)
    return actions


def set_action_frame(arm_obj, action_name: str, frame: int):
    act = bpy.data.actions.get(action_name)
    if act is None:
        print("WARN missing action", action_name)
        return
    arm_obj.animation_data.action = act
    try:
        if hasattr(arm_obj.animation_data, "action_slot") and len(act.slots) > 0:
            arm_obj.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    bpy.context.scene.frame_set(frame)


# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------

def export_glb(arm_obj, mesh_objects, glb_path: Path):
    glb_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in mesh_objects:
        ob.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    kwargs = dict(
        filepath=str(glb_path),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=True,
        export_frame_range=False,
        export_nla_strips=False,
        export_skins=True,
        export_def_bones=False,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
        export_extras=True,
        export_normals=True,
        export_tangents=False,
        export_texcoords=True,
    )
    try:
        bpy.ops.export_scene.gltf(**kwargs)
    except TypeError as exc:
        print("gltf export fallback:", exc)
        for k in ("export_vertex_color", "export_all_vertex_colors", "export_tangents", "export_extras"):
            kwargs.pop(k, None)
        bpy.ops.export_scene.gltf(**kwargs)
    print("EXPORTED", glb_path, glb_path.stat().st_size)
