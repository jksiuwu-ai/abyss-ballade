#!/usr/bin/env python3
"""Build rough colour-block layout guides for monster candidate image generation.

The guides are NOT game art. They lock composition, footprint/slab aspect and key
props so the Qwen edit pass can focus on cel-shaded rendering and variations.
Outputs: docs/renders/monster_redesign/guides/guide_{id}.png
"""
from __future__ import annotations

import math
from pathlib import Path
from PIL import Image, ImageDraw

PROJECT = Path(__file__).resolve().parents[2]
OUT_DIR = PROJECT / "docs" / "renders" / "monster_redesign" / "guides"
SS = 2

OUTLINE = (43, 24, 54)
SLAB_DARK = (45, 48, 64)
SLAB_TOP = (74, 78, 98)
SLAB_EDGE = (24, 18, 36)
RIM_VIOLET = (155, 108, 255)
RIM_CYAN = (91, 231, 255)
RIM_ORANGE = (255, 154, 61)
RIM_RED = (255, 79, 106)


class Guide:
    def __init__(self, w: int, h: int):
        self.w = w
        self.h = h
        self.img = Image.new("RGB", (w * SS, h * SS), (255, 255, 255))
        self.d = ImageDraw.Draw(self.img)

    def rr(self, box, radius, fill=None, outline=None, width=0):
        b = [v * SS for v in box]
        r = max(0, min(radius * SS, (b[2] - b[0]) / 2 - 1, (b[3] - b[1]) / 2 - 1))
        self.d.rounded_rectangle(b, radius=r, fill=fill, outline=outline, width=width * SS)

    def el(self, box, fill=None, outline=None, width=0):
        self.d.ellipse([v * SS for v in box], fill=fill, outline=outline, width=width * SS)

    def poly(self, pts, fill=None, outline=None, width=0):
        p = [(x * SS, y * SS) for x, y in pts]
        self.d.polygon(p, fill=fill)
        if outline and width > 0:
            self.d.line(p + [p[0]], fill=outline, width=width * SS, joint="curve")

    def line(self, pts, fill, width, joint="curve"):
        p = [(x * SS, y * SS) for x, y in pts]
        self.d.line(p, fill=fill, width=width * SS, joint=joint)
        for x, y in (p[0], p[-1]):
            r = width * SS / 2
            self.d.ellipse((x - r, y - r, x + r, y + r), fill=fill)

    def arc(self, box, start, end, fill, width):
        self.d.arc([v * SS for v in box], start=start, end=end, fill=fill, width=width * SS)

    def save(self, path: Path):
        out = self.img.resize((self.w, self.h), Image.LANCZOS)
        path.parent.mkdir(parents=True, exist_ok=True)
        out.save(path)


def slab(g: Guide, footprint: tuple[int, int], rim: tuple[int, int, int]) -> float:
    """Draw the dark rounded stone base and return its top Y coordinate."""
    sw = int(g.w * 0.85)
    x0 = (g.w - sw) // 2
    x1 = x0 + sw
    margin = 30 if g.w >= 1024 else 26
    y1 = g.h - margin
    ratio_by_fp = {
        (1, 1): 0.215,
        (2, 1): 0.20,
        (3, 1): 0.19,
        (3, 2): 0.30,
        (4, 2): 0.285,
        (6, 3): 0.265,
    }
    ratio = ratio_by_fp.get(footprint, 0.22)
    sh = int(sw * ratio)
    y0 = y1 - sh
    rad = int(sh * 0.42)
    # glow rim band + dark slab + lighter top face
    g.rr((x0 - 9, y0 - 9, x1 + 9, y1 + 9), rad + 9, fill=rim)
    g.rr((x0, y0, x1, y1), rad, fill=SLAB_DARK, outline=SLAB_EDGE, width=8)
    inset = max(14, int(sh * 0.13))
    g.rr((x0 + inset, y0 + inset * 0.8, x1 - inset, y0 + sh * 0.56), max(10, rad - 12), fill=SLAB_TOP, outline=None)
    # a few chiselled crack hints
    cw = max(4, int(g.w / 300))
    g.line([(x0 + sw * 0.22, y0 + sh * 0.35), (x0 + sw * 0.28, y0 + sh * 0.72), (x0 + sw * 0.25, y1 - inset * 0.6)], SLAB_EDGE, cw)
    g.line([(x0 + sw * 0.70, y0 + sh * 0.28), (x0 + sw * 0.65, y0 + sh * 0.58)], SLAB_EDGE, cw)
    return float(y0)


def eye(g: Guide, cx: float, cy: float, rx: float, ry: float, glow, dark=OUTLINE, yaw=0.0, w=8):
    g.el((cx - rx - w, cy - ry - w, cx + rx + w, cy + ry + w), fill=dark)
    g.el((cx - rx, cy - ry, cx + rx, cy + ry), fill=glow)
    # bright inner pupil
    g.el((cx - rx * 0.42, cy - ry * 0.55, cx + rx * 0.42, cy + ry * 0.45), fill=(255, 250, 215))


def tusk(g: Guide, x: float, y: float, w: float, h: float, up=True):
    if up:
        g.poly([(x - w / 2, y), (x, y - h), (x + w / 2, y)], fill=(244, 236, 210), outline=OUTLINE, width=5)
    else:
        g.poly([(x - w / 2, y), (x, y + h), (x + w / 2, y)], fill=(244, 236, 210), outline=OUTLINE, width=5)


# ---------------------------------------------------------------------------
# S / M (1024 x 1024)
# ---------------------------------------------------------------------------
def guide_mireling() -> Guide:
    g = Guide(1024, 1024)
    top = slab(g, (1, 1), RIM_VIOLET)  # ~814
    green = (102, 150, 108)
    green_d = (64, 116, 84)
    hood = (40, 90, 82)
    # legs + tunic
    g.rr((382, top - 140, 484, top + 22), 34, fill=green, outline=OUTLINE, width=12)
    g.rr((540, top - 140, 642, top + 22), 34, fill=green, outline=OUTLINE, width=12)
    g.poly([(352, 440), (672, 440), (724, top - 60), (300, top - 60)], fill=(38, 92, 84), outline=OUTLINE, width=14)
    # club on left
    g.line([(300, top - 95), (200, 270)], (118, 82, 48), 46)
    g.el((112, 72, 306, 286), fill=(136, 96, 58), outline=OUTLINE, width=12)
    g.line([(220, 340), (250, 352)], (82, 56, 36), 8)
    # arms
    g.line([(362, 520), (264, 500)], green, 72)
    g.el((192, 448, 320, 574), fill=green, outline=OUTLINE, width=12)
    g.line([(670, 520), (756, 620)], green, 72)
    g.el((704, 574, 824, 684), fill=green, outline=OUTLINE, width=12)
    # huge hood + frog head
    g.el((262, 96, 762, 476), fill=hood, outline=OUTLINE, width=16)
    g.el((330, 160, 694, 470), fill=green, outline=OUTLINE, width=12)
    # moss warts
    g.el((372, 108, 438, 168), fill=green_d)
    g.el((574, 104, 634, 158), fill=green_d)
    g.el((466, 128, 514, 174), fill=green_d)
    # eyes
    eye(g, 430, 310, 54, 46, (255, 194, 52))
    eye(g, 594, 310, 54, 46, (255, 194, 52))
    # wide frog mouth + tusks
    g.rr((414, 386, 610, 448), 28, fill=(36, 22, 28), outline=OUTLINE, width=10)
    tusk(g, 438, 440, 30, 38, up=True)
    tusk(g, 586, 440, 30, 38, up=True)
    g.line([(476, 410), (548, 410)], (226, 120, 128), 10)
    return g


def guide_skitter() -> Guide:
    g = Guide(1024, 1024)
    top = slab(g, (1, 1), RIM_VIOLET)  # ~814
    pink = (216, 62, 132)
    pink_hi = (248, 118, 172)
    plum = (92, 28, 78)
    yellow = (255, 228, 82)
    # wings
    g.poly([(350, 420), (164, 330), (220, 520), (160, 590), (360, 610)], fill=plum, outline=OUTLINE, width=12)
    g.poly([(674, 420), (860, 330), (804, 520), (864, 590), (664, 610)], fill=plum, outline=OUTLINE, width=12)
    # feet
    g.el((366, top - 100, 500, top + 12), fill=pink, outline=OUTLINE, width=12)
    g.el((524, top - 100, 658, top + 12), fill=pink, outline=OUTLINE, width=12)
    # droplet body
    g.poly([(512, 360), (700, 520), (704, top - 130), (320, top - 130), (324, 520)], fill=pink, outline=OUTLINE, width=14)
    g.el((340, 500, 684, top - 20), fill=pink, outline=OUTLINE, width=12)
    # big claws
    g.el((158, 430, 366, 638), fill=pink_hi, outline=OUTLINE, width=12)
    g.el((658, 430, 866, 638), fill=pink_hi, outline=OUTLINE, width=12)
    for i in range(3):
        bx = 178 + i * 58
        g.poly([(bx, 512), (bx + 16, 660), (bx + 40, 520)], fill=(244, 236, 210), outline=OUTLINE, width=6)
        g.poly([(846 - i * 58, 512), (836 - i * 58, 660), (806 - i * 58, 520)], fill=(244, 236, 210), outline=OUTLINE, width=6)
    # huge head
    g.el((272, 88, 752, 524), fill=pink_hi, outline=OUTLINE, width=16)
    # horns
    g.poly([(336, 170), (246, 54), (420, 122)], fill=plum, outline=OUTLINE, width=12)
    g.poly([(688, 170), (778, 54), (604, 122)], fill=plum, outline=OUTLINE, width=12)
    # slanted eyes
    g.poly([(346, 270), (486, 318), (462, 378), (340, 334)], fill=(38, 22, 44), outline=OUTLINE, width=8)
    g.poly([(678, 270), (538, 318), (562, 378), (684, 334)], fill=(38, 22, 44), outline=OUTLINE, width=8)
    g.poly([(366, 292), (462, 324), (450, 354), (360, 322)], fill=yellow)
    g.poly([(658, 292), (562, 324), (574, 354), (664, 322)], fill=yellow)
    # giant toothy grin
    g.poly([(378, 408), (646, 408), (604, 488), (512, 510), (420, 488)], fill=(40, 22, 44), outline=OUTLINE, width=10)
    for i in range(5):
        x = 416 + i * 46
        g.poly([(x, 412), (x + 22, 412), (x + 11, 452)], fill=(244, 236, 210))
        g.poly([(x + 12, 490 - abs(i - 2) * 6), (x + 34, 490 - abs(i - 2) * 6), (x + 23, 458)], fill=(244, 236, 210))
    return g


def guide_sporeling() -> Guide:
    g = Guide(1024, 1024)
    top = slab(g, (1, 1), RIM_VIOLET)  # ~814
    cap = (242, 132, 78)
    cap_d = (190, 88, 52)
    stem = (248, 208, 166)
    spot = (255, 222, 80)
    # stub feet
    g.el((382, top - 96, 506, top + 12), fill=stem, outline=OUTLINE, width=12)
    g.el((520, top - 96, 646, top + 12), fill=stem, outline=OUTLINE, width=12)
    # round stem body
    g.el((356, 520, 668, top - 20), fill=stem, outline=OUTLINE, width=14)
    # stub arms
    g.el((244, 566, 388, 704), fill=cap_d, outline=OUTLINE, width=12)
    g.el((638, 566, 782, 704), fill=cap_d, outline=OUTLINE, width=12)
    # mushroom cap (big head)
    g.el((196, 130, 828, 590), fill=cap, outline=OUTLINE, width=18)
    g.el((178, 372, 846, 604), fill=cap_d, outline=OUTLINE, width=16)
    g.el((224, 170, 800, 498), fill=cap, outline=None)
    # glowing spots
    for cx, cy, r in [(316, 286, 62), (508, 226, 70), (700, 304, 56), (590, 394, 42), (406, 414, 38)]:
        g.el((cx - r, cy - r, cx + r, cy + r), fill=spot, outline=OUTLINE, width=8)
    # one huge eye under the cap
    g.el((368, 500, 548, 686), fill=(255, 247, 226), outline=OUTLINE, width=12)
    g.el((410, 536, 502, 646), fill=(255, 160, 52), outline=OUTLINE, width=8)
    g.el((444, 566, 474, 602), fill=(255, 250, 220))
    g.el((566, 590, 760, 668), fill=(40, 24, 40), outline=OUTLINE, width=10)
    tusk(g, 600, 598, 30, 42, up=False)
    tusk(g, 704, 598, 30, 42, up=False)
    # little gills at rear
    for sx, sy, dx in [(300, 610, -50), (720, 610, 50)]:
        g.poly([(sx, sy), (sx + dx, sy + 64), (sx + dx * 0.35, sy + 110)], fill=cap_d, outline=OUTLINE, width=8)
    return g


def guide_thorncast() -> Guide:
    g = Guide(1024, 1024)
    top = slab(g, (1, 1), RIM_CYAN)  # ~814
    olive = (116, 150, 72)
    olive_d = (72, 100, 56)
    hood = (80, 108, 58)
    amber = (255, 178, 66)
    bone = (240, 228, 200)
    # boots
    g.rr((398, top - 110, 494, top + 22), 30, fill=(50, 64, 40), outline=OUTLINE, width=10)
    g.rr((530, top - 110, 626, top + 22), 30, fill=(50, 64, 40), outline=OUTLINE, width=10)
    # narrow tunic + short cloak
    g.poly([(410, 470), (614, 470), (660, top - 70), (364, top - 70)], fill=olive_d, outline=OUTLINE, width=14)
    g.poly([(360, 470), (664, 470), (720, 690), (304, 690)], fill=olive, outline=OUTLINE, width=12)
    # quiver on back
    g.line([(640, 470), (742, 260)], (100, 74, 46), 52)
    for i in range(3):
        bx = 690 + i * 24
        g.poly([(bx, 280), (bx + 24, 180), (bx + 36, 290)], fill=amber if i != 1 else (215, 255, 110), outline=OUTLINE, width=6)
    # giant living-wood crossbow held at side
    g.line([(230, 470), (250, 720)], (132, 96, 54), 46)
    g.arc((112, 364, 508, 756), 118, 242, (116, 82, 48), 34)
    g.arc((138, 392, 482, 728), 118, 242, bone, 9)
    g.line([(196, 552), (360, 552)], (92, 66, 42), 24)
    g.poly([(348, 514), (430, 552), (348, 590)], fill=amber, outline=OUTLINE, width=8)
    # arms
    g.line([(404, 530), (268, 548)], olive, 66)
    g.el((190, 478, 304, 592), fill=olive, outline=OUTLINE, width=12)
    g.line([(626, 530), (700, 626)], olive, 66)
    g.el((666, 568, 776, 678), fill=olive, outline=OUTLINE, width=12)
    # huge pointed reed hood / head
    g.poly([(512, 42), (712, 316), (760, 486), (264, 486), (312, 316)], fill=hood, outline=OUTLINE, width=16)
    g.el((310, 216, 714, 512), fill=olive, outline=OUTLINE, width=12)
    # reed crest
    g.poly([(512, 20), (548, 120), (512, 180), (476, 120)], fill=amber, outline=OUTLINE, width=8)
    g.line([(512, 70), (512, 260)], olive_d, 12)
    # amber eyes under hood
    eye(g, 426, 342, 52, 36, amber)
    eye(g, 598, 342, 52, 36, amber)
    # small scarf + rune
    g.poly([(360, 470), (664, 470), (640, 530), (384, 530)], fill=(54, 84, 62), outline=OUTLINE, width=10)
    g.poly([(512, 552), (550, 590), (512, 628), (474, 590)], fill=(215, 255, 110), outline=OUTLINE, width=6)
    return g


# ---------------------------------------------------------------------------
# L / XL (1152 x 768)
# ---------------------------------------------------------------------------
def guide_brute() -> Guide:
    g = Guide(1152, 768)
    top = slab(g, (2, 1), RIM_ORANGE)  # ~572
    stone = (108, 98, 182)
    stone_hi = (130, 120, 210)
    stone_d = (66, 58, 122)
    ember = (255, 158, 62)
    bone = (236, 224, 202)
    # legs
    g.rr((400, top - 100, 530, top + 16), 34, fill=stone_d, outline=OUTLINE, width=12)
    g.rr((622, top - 100, 752, top + 16), 34, fill=stone_d, outline=OUTLINE, width=12)
    # trapezoid body
    g.poly([(408, 290), (744, 290), (802, top - 36), (350, top - 36)], fill=stone, outline=OUTLINE, width=16)
    # chest plate + ember core
    g.rr((452, 336, 700, top - 92), 28, fill=stone_d, outline=OUTLINE, width=10)
    g.poly([(576, 388), (650, 462), (576, 536), (502, 462)], fill=(172, 92, 48), outline=OUTLINE, width=8)
    g.poly([(576, 416), (622, 462), (576, 508), (530, 462)], fill=ember, outline=OUTLINE, width=5)
    # square shoulder pauldrons
    g.rr((212, 250, 468, 486), 34, fill=stone_hi, outline=OUTLINE, width=16)
    g.rr((684, 250, 940, 486), 34, fill=stone_hi, outline=OUTLINE, width=16)
    for x in (252, 370, 724, 842):
        g.el((x, 282, x + 38, 320), fill=ember, outline=OUTLINE, width=5)
    # huge left-arm with stone slab shield
    g.line([(310, 470), (274, top - 90)], stone_d, 132)
    g.poly([(82, 414), (302, 398), (330, top - 44), (104, top - 28)], fill=(134, 134, 150), outline=OUTLINE, width=16)
    g.line([(142, 466), (196, top - 86)], (92, 92, 108), 12)
    g.line([(240, 444), (270, top - 70)], (92, 92, 108), 12)
    # right arm with huge stone mallet
    g.line([(844, 470), (902, 548)], stone_d, 126)
    g.el((838, 482, 1000, 646), fill=stone_hi, outline=OUTLINE, width=14)
    g.line([(948, 516), (1030, 166)], (126, 94, 64), 46)
    g.rr((846, 62, 1100, 282), 42, fill=(118, 118, 136), outline=OUTLINE, width=16)
    g.line([(916, 112), (938, 224)], (78, 78, 96), 12)
    # head tucked between shoulders (smaller, helmeted)
    g.el((508, 184, 644, 326), fill=stone_hi, outline=OUTLINE, width=14)
    g.rr((516, 278, 636, 346), 24, fill=stone_d, outline=OUTLINE, width=10)
    eye(g, 548, 258, 18, 15, ember)
    eye(g, 604, 258, 18, 15, ember)
    tusk(g, 548, 336, 22, 32, up=False)
    tusk(g, 604, 336, 22, 32, up=False)
    g.poly([(510, 194), (486, 112), (552, 170)], fill=stone_d, outline=OUTLINE, width=10)
    g.poly([(642, 194), (666, 112), (600, 170)], fill=stone_d, outline=OUTLINE, width=10)
    return g


def guide_thorncast_wide_unused() -> Guide:
    return guide_thorncast()


def guide_gloamjelly() -> Guide:
    g = Guide(1152, 768)
    top = slab(g, (2, 1), RIM_VIOLET)  # ~572
    teal = (66, 192, 214)
    teal_hi = (140, 236, 248)
    teal_d = (30, 110, 140)
    lime = (202, 255, 108)
    # two stubby pseudopods
    g.el((246, top - 138, 398, top + 6), fill=teal_d, outline=OUTLINE, width=12)
    g.el((752, top - 138, 904, top + 6), fill=teal_d, outline=OUTLINE, width=12)
    # wide pudding body
    g.poly([(212, 428), (288, 168), (864, 168), (940, 428), (884, top - 14), (266, top - 14)], fill=teal, outline=OUTLINE, width=16)
    g.el((212, 344, 940, top + 6), fill=teal, outline=OUTLINE, width=16)
    g.el((248, 178, 904, 570), fill=teal_hi, outline=None)
    g.el((212, 344, 940, top + 6), fill=teal, outline=OUTLINE, width=16)
    # top highlight cap
    g.el((292, 150, 628, 316), fill=teal_hi, outline=None)
    # glowing nucleus
    g.el((496, 316, 660, 480), fill=lime, outline=OUTLINE, width=12)
    g.el((544, 352, 608, 416), fill=(244, 255, 196))
    # jagged split crack running from top through core
    g.line([(608, 172), (572, 236), (646, 286), (590, 352), (668, 410), (612, 500), (668, 570), (640, top - 20)], OUTLINE, 22)
    g.line([(612, 180), (580, 238), (652, 288), (598, 350), (672, 410), (618, 500), (674, 568), (648, top - 28)], lime, 10)
    # sleepy eyes + tiny mouth
    eye(g, 428, 390, 66, 42, (244, 255, 132))
    eye(g, 724, 390, 66, 42, (244, 255, 132))
    g.line([(392, 380), (466, 398)], OUTLINE, 16)
    g.line([(760, 380), (686, 398)], OUTLINE, 16)
    g.rr((536, 486, 636, 532), 22, fill=(32, 54, 66), outline=OUTLINE, width=8)
    # bubbles
    for cx, cy, r in [(322, 246, 30), (846, 302, 36), (782, 210, 22), (386, 512, 24)]:
        g.el((cx - r, cy - r, cx + r, cy + r), fill=teal_hi, outline=OUTLINE, width=6)
    return g


def guide_motejelly() -> Guide:
    g = Guide(1024, 1024)
    top = slab(g, (1, 1), RIM_VIOLET)  # ~814
    teal = (70, 196, 218)
    teal_hi = (156, 240, 250)
    teal_d = (32, 116, 146)
    lime = (206, 255, 110)
    # stub arms
    g.el((234, 574, 390, 716), fill=teal_d, outline=OUTLINE, width=12)
    g.el((634, 574, 790, 716), fill=teal_d, outline=OUTLINE, width=12)
    # droplet body
    g.poly([(512, 146), (694, 432), (764, 604), (690, top - 22), (334, top - 22), (260, 604), (330, 432)], fill=teal, outline=OUTLINE, width=16)
    g.el((272, 410, 752, top + 2), fill=teal, outline=OUTLINE, width=16)
    g.el((310, 206, 638, 424), fill=teal_hi, outline=None)
    g.el((272, 410, 752, top + 2), fill=teal, outline=OUTLINE, width=16)
    # top crack
    g.line([(540, 150), (512, 222), (566, 262), (530, 322)], OUTLINE, 18)
    g.line([(540, 166), (518, 224), (566, 262), (536, 314)], lime, 8)
    # one huge eye
    g.el((384, 416, 640, 672), fill=(250, 252, 224), outline=OUTLINE, width=14)
    g.el((458, 480, 566, 616), fill=lime, outline=OUTLINE, width=10)
    g.el((496, 514, 534, 558), fill=(255, 255, 226))
    # little mouth
    g.rr((488, 682, 580, 724), 20, fill=(32, 58, 70), outline=OUTLINE, width=8)
    # bubbles
    g.el((302, 488, 358, 544), fill=teal_hi, outline=OUTLINE, width=6)
    g.el((686, 326, 736, 376), fill=teal_hi, outline=OUTLINE, width=6)
    return g


def guide_sporevent() -> Guide:
    g = Guide(1152, 768)
    top = slab(g, (3, 1), RIM_VIOLET)  # ~572
    purple = (132, 74, 188)
    violet = (170, 108, 226)
    dark = (68, 44, 104)
    pink = (255, 112, 204)
    orange = (255, 174, 70)
    bone = (226, 208, 240)

    def stalk(cx, base_y, height, width, fill):
        g.poly([(cx - width * 0.42, base_y), (cx + width * 0.42, base_y), (cx + width * 0.3, base_y - height), (cx - width * 0.3, base_y - height)], fill=fill, outline=OUTLINE, width=14)

    # root mass shared by all three heads
    g.poly([(152, top - 8), (292, top - 150), (850, top - 150), (1000, top - 8)], fill=dark, outline=OUTLINE, width=16)
    for rx in (214, 940):
        g.line([(rx, top - 64), (rx - 78 if rx < 512 else rx + 78, top + 8)], dark, 44)
    # left smaller head
    stalk(292, top - 80, 190, 142, purple)
    g.el((154, 170, 434, 398), fill=violet, outline=OUTLINE, width=14)
    g.el((136, 300, 452, 446), fill=purple, outline=OUTLINE, width=14)
    eye(g, 286, 348, 58, 40, orange)
    g.line([(240, 320), (320, 330)], OUTLINE, 12)
    # right smaller head
    stalk(858, top - 80, 164, 146, purple)
    g.el((724, 194, 1000, 420), fill=violet, outline=OUTLINE, width=14)
    g.el((704, 322, 1018, 466), fill=purple, outline=OUTLINE, width=14)
    g.rr((792, 356, 946, 428), 28, fill=(40, 24, 48), outline=OUTLINE, width=10)
    for i, tx in enumerate((824, 868, 912)):
        tusk(g, tx, 422, 24, 34, up=False)
    eye(g, 824, 318, 30, 34, orange)
    eye(g, 920, 318, 30, 34, orange)
    # tall central head
    stalk(576, top - 100, 168, 186, purple)
    g.poly([(400, 278), (576, 34), (752, 278)], fill=violet, outline=OUTLINE, width=16)
    g.rr((386, 252, 766, 454), 70, fill=purple, outline=OUTLINE, width=16)
    # central single huge eye + vent mouth
    g.el((468, 286, 684, 456), fill=(255, 244, 218), outline=OUTLINE, width=12)
    g.el((528, 330, 624, 426), fill=orange, outline=OUTLINE, width=8)
    g.el((554, 352, 598, 398), fill=(255, 250, 224))
    g.rr((520, 454, 632, 522), 26, fill=(255, 140, 80), outline=OUTLINE, width=10)
    # bone ribs and glowing corner spore vents
    for x in (186, 966):
        g.line([(x, top - 112), (x + 6, top - 22)], bone, 20)
        g.el((x - 30, top - 128, x + 34, top - 74), fill=pink, outline=OUTLINE, width=6)
    for cx, cy, r in [(196, 546, 30), (370, 566, 26), (790, 566, 28), (956, 546, 30)]:
        g.el((cx - r, cy - r, cx + r, cy + r), fill=orange, outline=OUTLINE, width=7)
    # side root arms hugging a spore sac
    g.line([(402, 486), (260, 548)], purple, 64)
    g.el((182, 500, 334, 602), fill=pink, outline=OUTLINE, width=10)
    g.line([(754, 486), (894, 548)], purple, 64)
    g.el((830, 500, 982, 602), fill=pink, outline=OUTLINE, width=10)
    return g


# ---------------------------------------------------------------------------
# MINIBOSS / BOSS (1152 x 864 generation -> 2048 x 1536 final)
# ---------------------------------------------------------------------------
def guide_bog_tyrant() -> Guide:
    g = Guide(1152, 864)
    top = slab(g, (3, 2), RIM_RED)  # ~568
    green = (86, 176, 122)
    green_d = (44, 108, 82)
    stone = (114, 114, 136)
    stone_d = (70, 72, 92)
    gold = (244, 198, 88)
    glow = (255, 214, 80)
    # legs
    g.rr((340, top - 120, 500, top + 22), 42, fill=green_d, outline=OUTLINE, width=14)
    g.rr((652, top - 120, 812, top + 22), 42, fill=green_d, outline=OUTLINE, width=14)
    # squat body + layered mantle
    g.poly([(316, 368), (836, 368), (934, top - 40), (218, top - 40)], fill=green, outline=OUTLINE, width=16)
    g.poly([(292, 448), (860, 448), (924, 600), (228, 600)], fill=green_d, outline=OUTLINE, width=14)
    for i in range(3):
        yy = 486 + i * 42
        g.line([(300 - i * 20, yy), (852 + i * 20, yy)], (228, 190, 92), 12)
    # big shoulder stone pauldrons
    g.rr((162, 356, 438, 594), 48, fill=stone, outline=OUTLINE, width=16)
    g.rr((714, 356, 990, 594), 48, fill=stone, outline=OUTLINE, width=16)
    for x in (210, 690):
        g.el((x, 392, x + 62, 454), fill=green_d, outline=OUTLINE, width=8)
    # left arm + giant hammer
    g.line([(278, 574), (212, 602)], green_d, 104)
    g.el((126, 544, 278, 690), fill=green, outline=OUTLINE, width=14)
    g.line([(186, 612), (128, 380)], (116, 86, 56), 42)
    g.rr((58, 208, 258, 434), 38, fill=stone, outline=OUTLINE, width=16)
    for yy in (264, 326, 388):
        g.line([(80, yy), (236, yy)], stone_d, 12)
    # right arm + cracked round shield
    g.line([(874, 574), (938, 612)], green_d, 104)
    g.el((870, 540, 1022, 690), fill=green, outline=OUTLINE, width=14)
    g.el((864, 336, 1100, 614), fill=green_d, outline=OUTLINE, width=16)
    g.el((910, 382, 1054, 566), fill=stone_d, outline=OUTLINE, width=10)
    g.line([(980, 378), (944, 456), (1004, 502), (964, 580)], (226, 190, 92), 10)
    # gigantic toad head
    g.el((272, 102, 880, 468), fill=green, outline=OUTLINE, width=18)
    g.el((318, 240, 834, 486), fill=(116, 190, 124), outline=OUTLINE, width=12)
    # eye bumps on top
    g.el((334, 66, 526, 218), fill=green, outline=OUTLINE, width=14)
    g.el((626, 66, 818, 218), fill=green, outline=OUTLINE, width=14)
    eye(g, 430, 142, 58, 48, glow)
    eye(g, 722, 142, 58, 48, glow)
    # huge toad mouth
    g.poly([(334, 288), (512, 320), (704, 314), (816, 286), (736, 448), (512, 484), (356, 436)], fill=(36, 22, 34), outline=OUTLINE, width=14)
    g.el((430, 396, 628, 454), fill=(206, 86, 100))
    # teeth + gold fangs
    for i in range(6):
        tx = 380 + i * 70
        tusk(g, tx, 306 + abs(i - 2.5) * 8, 34, 54)
        tusk(g, tx + 14, 454 - abs(i - 2.5) * 10, 30, 46, up=False)
    # moss beard
    for bx, bw, bh in [(360, 84, 130), (448, 100, 178), (568, 104, 190), (690, 92, 150), (772, 80, 110)]:
        g.poly([(bx - bw / 2, 460), (bx + bw / 2, 460), (bx, 460 + bh)], fill=green_d if bx < 512 else (58, 134, 94), outline=OUTLINE, width=8)
    # reed-stone crown
    g.poly([(352, 116), (388, 16), (454, 84), (512, -2), (570, 84), (636, 16), (672, 116)], fill=gold, outline=OUTLINE, width=12)
    for cx, h in [(402, 108), (512, 146), (622, 108)]:
        g.poly([(cx - 22, 98), (cx, 98 - h), (cx + 22, 98)], fill=stone, outline=OUTLINE, width=8)
    return g


def guide_thorn_oracle() -> Guide:
    g = Guide(1152, 864)
    top = slab(g, (4, 2), RIM_RED)  # ~568
    robe = (58, 156, 148)
    robe_d = (30, 96, 102)
    robe_hi = (96, 198, 184)
    hood = (88, 122, 94)
    bone = (232, 216, 180)
    cyan = (98, 236, 255)
    # wide triangular robe
    g.poly([(520, 224), (640, 224), (884, top + 10), (274, top + 10)], fill=robe, outline=OUTLINE, width=16)
    g.poly([(470, 296), (690, 296), (940, top + 8), (224, top + 8)], fill=robe_d, outline=OUTLINE, width=16)
    g.poly([(506, 262), (658, 262), (786, top - 34), (370, top - 34)], fill=robe_hi, outline=None)
    # robe centre panel + runes
    g.poly([(540, 320), (622, 320), (664, top + 4), (496, top + 4)], fill=robe, outline=OUTLINE, width=10)
    for yy in (420, 486, 550):
        g.poly([(582, yy), (616, yy + 32), (582, yy + 64), (548, yy + 32)], fill=cyan, outline=OUTLINE, width=5)
    # short wide sleeves / arms
    g.poly([(408, 330), (520, 356), (450, 530), (292, 494)], fill=robe_d, outline=OUTLINE, width=14)
    g.poly([(752, 330), (640, 356), (710, 530), (868, 494)], fill=robe_d, outline=OUTLINE, width=14)
    # huge crescent thorn bow on left
    g.arc((74, 118, 442, 690), 102, 250, bone, 46)
    g.arc((112, 152, 406, 654), 102, 250, (255, 150, 214), 14)
    g.line([(166, 168), (128, 640)], (244, 236, 220), 7)
    g.line([(130, 380), (374, 402)], (255, 150, 214), 18)
    g.el((306, 384, 386, 464), fill=cyan, outline=OUTLINE, width=8)
    # left hand gripping bow
    g.el((284, 378, 402, 494), fill=robe_d, outline=OUTLINE, width=12)
    # right hand holding floating oracle orb
    g.el((804, 382, 922, 500), fill=robe_d, outline=OUTLINE, width=12)
    g.el((886, 236, 1060, 410), fill=(120, 244, 255), outline=OUTLINE, width=14)
    g.el((926, 276, 1020, 370), fill=(220, 252, 255))
    g.el((822, 86, 1122, 386), outline=(156, 232, 255), width=8)
    g.line([(956, 222), (956, 186)], cyan, 10)
    g.line([(990, 238), (1018, 212)], cyan, 10)
    # tall hood + face
    g.el((448, 96, 708, 372), fill=hood, outline=OUTLINE, width=16)
    g.el((500, 172, 656, 356), fill=(34, 60, 64), outline=OUTLINE, width=10)
    eye(g, 548, 266, 28, 36, cyan)
    eye(g, 610, 266, 28, 36, cyan)
    # third eye
    g.poly([(578, 190), (606, 224), (578, 258), (550, 224)], fill=cyan, outline=OUTLINE, width=5)
    # oversized thorn-antler crown
    g.poly([(512, 118), (430, 22), (386, 120), (336, 48), (372, 164), (452, 168)], fill=bone, outline=OUTLINE, width=12)
    g.poly([(644, 118), (726, 22), (770, 120), (820, 48), (784, 164), (704, 168)], fill=bone, outline=OUTLINE, width=12)
    g.poly([(578, 102), (606, 8), (636, 102)], fill=(255, 150, 214), outline=OUTLINE, width=10)
    # small obelisks at slab corners
    for bx in (254, 898):
        g.poly([(bx - 34, top + 6), (bx, top - 110), (bx + 34, top + 6)], fill=robe_d, outline=OUTLINE, width=10)
        g.el((bx - 12, top - 72, bx + 12, top - 48), fill=cyan, outline=OUTLINE, width=4)
    return g


def guide_gravemaw() -> Guide:
    g = Guide(1152, 864)
    top = slab(g, (6, 3), RIM_RED)  # ~585
    armor = (62, 48, 122)
    armor_hi = (104, 86, 190)
    deep = (30, 22, 62)
    bone = (228, 214, 246)
    bone_hi = (246, 238, 255)
    magenta = (255, 80, 216)
    pink_hi = (255, 172, 242)
    # giant abyss gate frame behind shoulders
    g.el((154, 186, 998, top + 40), outline=armor_hi, width=44)
    g.arc((190, 206, 962, top + 30), 210, 330, bone, 18)
    for i in range(5):
        ang = math.radians(214 + i * 28)
        gx = 576 + math.cos(ang) * 422
        gy = 430 + math.sin(ang) * 288
        g.el((gx - 20, gy - 20, gx + 20, gy + 20), fill=magenta, outline=OUTLINE, width=6)
    # robe body spreading across 6x3 slab
    g.poly([(386, 270), (766, 270), (882, top - 6), (270, top - 6)], fill=deep, outline=OUTLINE, width=18)
    g.poly([(334, 384), (818, 384), (1002, top + 4), (150, top + 4)], fill=armor, outline=OUTLINE, width=18)
    g.poly([(430, 286), (722, 286), (760, top - 66), (392, top - 66)], fill=armor_hi, outline=OUTLINE, width=12)
    # tattered robe strips
    for sx in (210, 314, 838, 942):
        g.poly([(sx - 36, top - 160), (sx + 42, top - 160), (sx + 16, top + 12)], fill=deep, outline=OUTLINE, width=10)
    # chest core
    g.poly([(576, 336), (706, 448), (576, 580), (446, 448)], fill=deep, outline=OUTLINE, width=14)
    g.poly([(576, 376), (662, 448), (576, 532), (490, 448)], fill=magenta, outline=OUTLINE, width=8)
    g.poly([(576, 408), (626, 448), (576, 492), (526, 448)], fill=pink_hi, outline=None)
    # huge shoulders
    g.el((250, 296, 520, 560), fill=armor_hi, outline=OUTLINE, width=16)
    g.el((632, 296, 902, 560), fill=armor_hi, outline=OUTLINE, width=16)
    # crescent horns (huge, near slab edges)
    g.poly([(424, 168), (262, 84), (180, 164), (330, 206), (352, 306), (458, 268)], fill=bone, outline=OUTLINE, width=14)
    g.poly([(728, 168), (890, 84), (972, 164), (822, 206), (800, 306), (694, 268)], fill=bone, outline=OUTLINE, width=14)
    # six chunky skeletal claws (3 per side)
    for side in (-1, 1):
        for i in range(3):
            bx = 576 + side * (326 + i * 56)
            by = 480 + i * 56
            g.line([(bx - side * 40, by - 28), (bx + side * 44, by + 24)], deep, 62)
            g.el((bx + side * 24 - 52, by + 8 - 44, bx + side * 24 + 52, by + 8 + 44), fill=bone, outline=OUTLINE, width=12)
            for f in (-1, 0, 1):
                g.poly([(bx + side * 24 + f * 24, by + (side + 1) * 10 + 28), (bx + side * 56 + f * 26, by + 92), (bx + side * 24 + f * 24 + 16, by + 12)], fill=bone_hi, outline=OUTLINE, width=6)
    # giant bone mask head
    g.el((438, 112, 714, 372), fill=deep, outline=OUTLINE, width=16)
    g.poly([(452, 198), (700, 198), (676, 350), (576, 396), (476, 350)], fill=bone, outline=OUTLINE, width=14)
    g.poly([(500, 198), (652, 198), (624, 260), (576, 236), (528, 260)], fill=bone_hi, outline=None)
    # multiple glowing eyes
    for ex, ey, erx, ery in [(520, 270, 30, 22), (632, 270, 30, 22), (576, 226, 20, 26), (486, 312, 20, 16), (666, 312, 20, 16)]:
        g.el((ex - erx - 6, ey - ery - 6, ex + erx + 6, ey + ery + 6), fill=deep)
        g.el((ex - erx, ey - ery, ex + erx, ey + ery), fill=magenta)
        g.el((ex - erx * 0.35, ey - ery * 0.45, ex + erx * 0.35, ey + ery * 0.35), fill=pink_hi)
    # fanged cut-outs
    for fx in (532, 576, 620):
        g.poly([(fx - 14, 332), (fx + 14, 332), (fx, 382)], fill=deep, outline=OUTLINE, width=5)
    # crystal crown
    for cx, ch, cmat in [(512, 112, magenta), (576, 154, pink_hi), (640, 112, magenta)]:
        g.poly([(cx - 26, 150), (cx, 150 - ch), (cx + 26, 150)], fill=cmat, outline=OUTLINE, width=8)
    # glow cracks on slab
    g.line([(300, top + 70), (386, top + 122), (350, top + 182)], (255, 150, 224), 10)
    g.line([(820, top + 64), (752, top + 120), (794, top + 196)], (255, 150, 224), 10)
    return g


BUILDERS = {
    "mireling": guide_mireling,
    "skitter": guide_skitter,
    "sporeling": guide_sporeling,
    "brute": guide_brute,
    "thorncast": guide_thorncast,
    "gloamjelly": guide_gloamjelly,
    "motejelly": guide_motejelly,
    "sporevent": guide_sporevent,
    "bog_tyrant": guide_bog_tyrant,
    "thorn_oracle": guide_thorn_oracle,
    "gravemaw": guide_gravemaw,
}


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for mid, fn in BUILDERS.items():
        g = fn()
        path = OUT_DIR / f"guide_{mid}.png"
        g.save(path)
        print(mid, path.name, g.w, g.h)


if __name__ == "__main__":
    main()
