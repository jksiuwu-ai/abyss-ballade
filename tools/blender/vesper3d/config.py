"""Shared palette, dimensions and quality settings for the VESPER 3D rebuild.

Coordinate system (Blender): Z up, character faces +Y, +X is the character's RIGHT
(so in a front view the staff appears on the viewer's left, matching the sheet).
All colours here are sRGB hex strings; core.py converts to linear when writing
vertex-colour attributes for Blender/glTF.
"""
from __future__ import annotations

import math

# ---------------------------------------------------------------------------
# Palette (sampled / tuned against REF-A + REF-B turnaround sheets)
# ---------------------------------------------------------------------------
PAL = {
    # hair
    "hair_base": "#1D1928", "hair_dark": "#0E0B15", "hair_mid": "#2B2538",
    "hair_hi": "#6E6884", "hair_hi_light": "#9C95B4",
    "hair_inner": "#4B2D6F", "hair_inner_hi": "#8B4C97", "hair_tip_pink": "#A85C9E",
    "hair_sheen": "#3B2C5C",
    # skin
    "skin": "#F9DECF", "skin_light": "#FCE9DE", "skin_shade": "#EDBFAD", "skin_deep": "#DBA596",
    "skin_warm": "#F5D2C0", "blush": "#EF93A8", "lip": "#9E3E57", "lip_hi": "#DD879B",
    "mouth_in": "#7E2F49",
    # horns
    "horn_base": "#391A7C", "horn_mid": "#5A28C9", "horn_tip": "#9E66FF", "horn_hi": "#D4B8FF",
    "horn_deep": "#26105A",
    # dress / sleeves / skirt
    "dress": "#4B4159", "dress_dark": "#2C2638", "dress_deep": "#1D1927",
    "dress_light": "#615470", "dress_hi": "#7D6E90", "dress_inner": "#35284E",
    "ruffle": "#564A65", "ruffle_hi": "#6C5D7D", "ruffle_dark": "#2A2436",
    # ribbons / waist band / straps / lacing
    "ribbon": "#1C1724", "ribbon_dark": "#0D0A13", "ribbon_hi": "#3E344C", "lace": "#8F7FA6",
    # stockings
    "stocking": "#342C36", "stocking_dark": "#1C1721", "stocking_hi": "#634F5C",
    "stocking_band": "#5C4B56", "stocking_top": "#42363F",
    # boots / leather
    "boot": "#17141C", "boot_dark": "#0A080E", "boot_hi": "#40384E", "sole": "#26212E",
    "metal": "#9E8FB4", "metal_hi": "#E6DAF6", "metal_dark": "#4C405B",
    # wings
    "wing_deep": "#261621", "wing_dark": "#3A2032", "wing": "#522D42", "wing_hi": "#6E3F55",
    "wing_edge": "#96576B", "wing_tip": "#B06C7C",
    "wing_bone": "#1A1220", "wing_bone_hi": "#5A4A66",
    # staff
    "staff": "#191521", "staff_hi": "#40364E", "staff_dark": "#0A080F",
    # orb / gem
    "orb": "#FF4FE6", "orb_mid": "#E63BDD", "orb_deep": "#A428C8", "orb_core": "#FFE2FF",
    "gem": "#FF4FB8", "gem_deep": "#B02680", "gem_hi": "#FFC4EA",
    # face
    "eye_white": "#FFF8F5", "eye_white_shade": "#E7D4EA",
    "eye_top": "#33176E", "eye_mid": "#7B46EA", "eye_low": "#C49CFF", "eye_bottom_glow": "#E9D2FF",
    "eye_pupil": "#190C37", "eye_ring": "#2A125C",
    "lash": "#1B1026", "brow": "#2B1D3A",
}

MATERIAL_NAMES = [
    "M_Skin", "M_Hair", "M_Horn", "M_Dress", "M_Ribbon", "M_Leather",
    "M_Metal", "M_Wing", "M_Eye", "M_Orb", "M_Gem",
]
MAT_BASE = {
    "M_Skin": "skin", "M_Hair": "hair_base", "M_Horn": "horn_mid", "M_Dress": "dress",
    "M_Ribbon": "ribbon", "M_Leather": "boot", "M_Metal": "metal", "M_Wing": "wing",
    "M_Eye": "eye_white", "M_Orb": "orb", "M_Gem": "gem",
}

QUALITY = {
    "hd": dict(key="hd", seg=1.0, detail=True, chain_links=7, hair_sides=12, pole_seg=1.0),
    "web": dict(key="web", seg=0.62, detail=False, chain_links=3, hair_sides=8, pole_seg=0.72),
}

# ---------------------------------------------------------------------------
# Key positions / dimensions (Blender units, feet on z=0)
# ---------------------------------------------------------------------------
HEAD_C = (0.0, 0.03, 2.56)
HEAD_R = (0.685, 0.63, 0.70)         # top 3.26, chin 1.86, face front y=0.66
HAIR_C = (0.0, -0.035, 2.60)
HAIR_R = (0.752, 0.695, 0.765)       # hair top 3.365

NECK_TOP, NECK_BOT = 1.98, 1.78
SHOULDER_Z = 1.68
WAIST_Z = 1.32
SKIRT_TOP_Z = 1.32
SKIRT_HEM_Z = 0.93
RUFFLE_HEM_Z = 0.80
DRAPE_Z = 0.58
LEG_X = 0.19
KNEE_Z = 0.70
STOCKING_TOP_Z = 0.825
BOOT_TOP_Z = 0.42

# staff line (bottom spear tip -> under orb head)
STAFF_BOTTOM = (0.47, 0.21, 0.015)
STAFF_TOP = (1.03, 0.15, 2.62)
ORB_CENTER = (1.085, 0.15, 2.70)
ORB_RADIUS = 0.205
STAFF_GRIP_Z = 1.285

# arm joints (character right = +X holds the staff)
SH_R = (0.37, 0.0, 1.67)
EL_R = (0.60, 0.05, 1.44)
WR_R = (0.735, 0.13, 1.285)
SH_L = (-0.37, 0.0, 1.67)
EL_L = (-0.585, 0.02, 1.42)
WR_L = (-0.70, 0.08, 1.12)
HAND_L = (-0.725, 0.10, 1.03)

# leg joints
HIP_R = (0.195, 0.0, 1.18)
KNEE_R = (0.195, 0.015, 0.70)
ANKLE_R = (0.195, 0.025, 0.26)
FOOT_TIP_Y = 0.30


def smoothstep(e0: float, e1: float, x: float) -> float:
    if e0 == e1:
        return 0.0 if x < e0 else 1.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def clamp01(x: float) -> float:
    return max(0.0, min(1.0, x))


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t
