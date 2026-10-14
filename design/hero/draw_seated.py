"""Draws the hero sitting against the tree (menu art) as ONE figure: two legs, two boots,
toes of the stretched leg pointing up. The head is the user's own artwork; the rest is drawn here.
Writes assets/characters/hero_seated/ (sheet + manifest).   python design/hero/draw_seated.py
"""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "assets" / "characters" / "hero_seated"
W, H, K = 600, 600, 4            # frame size, supersampling
ANCHOR = (360, 560)              # ground under his hips
FRAMES, COLS, FPS = 48, 8, 12

INK = (12, 10, 16)
JACKET, JACKET_LIT, JACKET_DARK = (36, 36, 47), (54, 57, 78), (23, 23, 32)
NAVY, NAVY_LIT = (38, 57, 108), (70, 98, 160)
PANTS, PANTS_LIT, PANTS_DARK = (44, 43, 53), (61, 60, 74), (27, 26, 34)
BOOT, BOOT_LIT = (32, 29, 36), (74, 66, 76)
LEATHER, LEATHER_LIT, BRASS = (86, 58, 42), (140, 100, 70), (196, 160, 90)
SKIN = (232, 190, 160)
SUN = (255, 214, 160)            # rim light from the sunrise, on his front (left) edges


def smooth(pts, steps=10):
    """Closed Catmull-Rom curve. A point repeated twice makes a sharp corner."""
    out, n = [], len(pts)
    for i in range(n):
        p0, p1, p2, p3 = (np.array(pts[(i + j - 1) % n], float) for j in range(4))
        for s in range(steps):
            t = s / steps
            q = 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3)
            out.append((q[0] * K, q[1] * K))
    return out


class Canvas:
    def __init__(self):
        self.img = Image.new("RGBA", (W * K, H * K))

    def shape(self, pts, fill, lit=None, dark=None, shade=(), rim=True, ink=3.0, round_=True):
        """Cel shape: flat fill, optional shadow and light patches clipped to it, rim light, outline."""
        poly = smooth(pts) if round_ else [(x * K, y * K) for x, y in pts]
        mask = Image.new("L", self.img.size)
        ImageDraw.Draw(mask).polygon(poly, fill=255)
        layer = Image.new("RGBA", self.img.size, fill + (255,))
        d = ImageDraw.Draw(layer)
        for tone, patch in shade:
            d.polygon(smooth(patch), fill=(lit if tone == "lit" else dark) + (255,))
        if rim:
            moved = ImageChops.offset(mask, 3 * K, 2 * K)
            edge = ImageChops.subtract(mask, moved)
            layer.paste(Image.new("RGBA", self.img.size, SUN + (255,)), (0, 0), edge.point(lambda a: a * 0.45))
        layer.putalpha(mask)
        self.img.alpha_composite(layer)
        if ink:
            ImageDraw.Draw(self.img).line(poly + poly[:2], fill=INK + (255,), width=int(ink * K), joint="curve")

    def line(self, pts, colour=INK, width=2.0):
        ImageDraw.Draw(self.img).line([(x * K, y * K) for x, y in pts], fill=colour + (255,), width=int(width * K), joint="curve")

    def done(self):
        return self.img.resize((W, H), Image.LANCZOS)


def katana(c):
    """Leaning against the trunk behind him: tip on the ground, hilt up."""
    a, b = np.array((546.0, 556.0)), np.array((470.0, 168.0))
    d = (b - a) / np.linalg.norm(b - a)
    n = np.array((-d[1], d[0]))

    def bar(s0, s1, half, fill, **kw):
        L = np.linalg.norm(b - a)
        p, q = a + d * L * s0, a + d * L * s1
        c.shape([tuple(p + n * half), tuple(q + n * half), tuple(q - n * half), tuple(p - n * half)], fill, round_=False, **kw)

    bar(0.0, 0.70, 9, (26, 25, 34))
    bar(0.0, 0.035, 10, BRASS)
    bar(0.60, 0.66, 10.5, NAVY)
    bar(0.70, 0.725, 17, BRASS)
    bar(0.725, 1.0, 8.5, NAVY)
    bar(0.985, 1.015, 10, BRASS)
    L = np.linalg.norm(b - a)
    for i in range(7):  # hilt wrap
        m = a + d * L * (0.75 + i * 0.033)
        c.shape([tuple(m + d * 6), tuple(m + n * 5), tuple(m - d * 6), tuple(m - n * 5)], (196, 182, 150), round_=False, ink=0, rim=False)


def boot_flat(c):
    """Near boot, sole on the ground, toe to the front."""
    c.shape([(194, 498), (231, 503), (233, 524), (245, 540), (246, 556), (240, 561), (164, 561), (146, 558), (141, 549), (150, 540),
             (172, 533), (189, 522)], BOOT, lit=BOOT_LIT, shade=[("lit", [(160, 540), (180, 532), (194, 522), (200, 528), (182, 540), (162, 545)])])
    c.line([(144, 552), (182, 553), (245, 551)], INK, 3.0)
    c.line([(214, 552), (213, 561)], INK, 2.5)
    strap(c, [(188, 525), (236, 530)])


def boot_toe_up(c):
    """Far boot, resting on its heel: sole faces forward, toes pointing up."""
    c.shape([(152, 519), (122, 519), (108, 511), (100, 494), (93, 480), (82, 475), (74, 481), (74, 500), (80, 528), (86, 550),
             (96, 561), (114, 561), (126, 556), (152, 554)], (27, 25, 33), lit=BOOT_LIT, rim=False)
    c.line([(84, 478), (88, 506), (97, 540), (106, 559)], INK, 3.0)          # sole seam
    c.line([(91, 540), (101, 537)], INK, 2.5)                               # heel block
    strap(c, [(122, 521), (112, 557)])


def strap(c, ends):
    c.line(ends, INK, 9.0)
    c.line(ends, LEATHER, 5.5)
    (x0, y0), (x1, y1) = ends
    x, y = x0 + (x1 - x0) * 0.3, y0 + (y1 - y0) * 0.3
    c.shape([(x - 4.5, y - 4.5), (x + 4.5, y - 4.5), (x + 4.5, y + 4.5), (x - 4.5, y + 4.5)], BRASS, round_=False, ink=1.5, rim=False)


def frame(i):
    u = i * math.tau / FRAMES
    breath = math.sin(u)
    lift = -3.0 * max(-0.4, breath)          # chest, shoulders and head rise
    flutter = math.sin(u * 2 + 0.7) * 2.5    # hem in the breeze
    c = Canvas()
    katana(c)

    # --- far (right) leg: stretched out, heel on the grass, TOES UP
    c.shape([(392, 500), (330, 505), (250, 510), (170, 516), (118, 521), (116, 552), (170, 556), (250, 558), (330, 560), (398, 556)],
            PANTS_DARK, lit=PANTS, shade=[("lit", [(380, 508), (260, 516), (130, 524), (132, 532), (262, 527), (378, 522)])], rim=False)
    boot_toe_up(c)

    # --- torso
    c.shape([(408, 298 + lift), (445, 312 + lift), (463, 362 + lift), (456, 440), (444, 505), (438, 548), (400, 556), (352, 550),
             (344, 500), (350, 440), (356, 378 + lift), (376, 318 + lift)],
            JACKET, lit=JACKET_LIT, dark=JACKET_DARK,
            shade=[("dark", [(462, 350), (440, 420), (428, 500), (430, 560), (470, 560), (470, 350)]),
                   ("lit", [(378, 326 + lift), (362, 380 + lift), (356, 440), (352, 505), (362, 505), (368, 436), (376, 380 + lift), (394, 326 + lift)])])
    # black shirt and navy lining showing in the open front
    c.shape([(380, 312 + lift), (396, 318 + lift), (382, 390 + lift), (370, 470), (358, 512), (352, 470), (358, 390 + lift), (368, 330 + lift)],
            (30, 30, 36), rim=False, ink=2.0)
    c.line([(397, 320 + lift), (383, 392 + lift), (371, 470), (360, 512)], NAVY_LIT, 5.0)
    c.line([(400, 320 + lift), (386, 392 + lift), (374, 470), (363, 512)], INK, 2.0)
    # chest strap and buckle
    c.line([(444, 318 + lift), (408, 372 + lift), (380, 440), (366, 474)], INK, 14.0)
    c.line([(444, 318 + lift), (408, 372 + lift), (380, 440), (366, 474)], LEATHER, 9.0)
    c.line([(440, 318 + lift), (404, 372 + lift), (377, 438)], LEATHER_LIT, 2.0)
    c.shape([(402, 366 + lift), (420, 372 + lift), (412, 392 + lift), (394, 386 + lift)], BRASS, round_=False, ink=2.0, rim=False)
    # belt, pocket, hem
    c.shape([(346, 500), (440, 505), (437, 522), (345, 517)], NAVY, round_=False, ink=2.5, rim=False)
    c.line([(398, 448), (428, 456)], INK, 2.5)
    c.line([(346, 494 + flutter * 0.4), (392, 500), (447, 496 - flutter * 0.3)], INK, 3.0)

    # --- near (left) leg: knee up, boot flat on the ground
    c.shape([(392, 500), (336, 452), (288, 396), (262, 372), (240, 380), (236, 408), (268, 448), (306, 508), (340, 548), (392, 552), (408, 526)],
            PANTS, lit=PANTS_LIT, dark=PANTS_DARK,
            shade=[("lit", [(268, 382), (244, 396), (282, 448), (330, 518), (338, 512), (292, 442), (256, 400), (284, 394)]),
                   ("dark", [(300, 470), (340, 500), (400, 512), (404, 556), (330, 556)])])
    c.shape([(240, 382), (264, 378), (270, 404), (250, 450), (232, 500), (228, 524), (194, 520), (198, 488), (214, 440), (224, 402)],
            PANTS, lit=PANTS_LIT, dark=PANTS_DARK,
            shade=[("lit", [(232, 396), (216, 450), (202, 505), (210, 506), (226, 450), (242, 398)]),
                   ("dark", [(268, 390), (246, 460), (230, 525), (250, 525), (276, 420)])])
    c.line([(270, 406), (292, 424), (318, 428)], INK, 2.0)
    for y in (452, 466):  # wrapped band on the shin
        c.line([(207, y), (246, y + 12)], INK, 7.0)
        c.line([(208, y), (245, y + 11)], (74, 68, 74), 4.0)
    boot_flat(c)

    # --- near (left) arm: forearm resting on the raised knee, gloved hand
    c.shape([(412, 318 + lift), (444, 336 + lift), (438, 392 + lift), (408, 448), (384, 466), (360, 452), (368, 420), (388, 376 + lift), (394, 336 + lift)],
            JACKET, lit=JACKET_LIT, dark=JACKET_DARK,
            shade=[("lit", [(402, 330 + lift), (394, 372 + lift), (370, 424), (366, 446), (376, 440), (384, 416), (406, 372 + lift), (416, 328 + lift)]),
                   ("dark", [(442, 350), (420, 420), (384, 468), (430, 470), (454, 360)])])
    c.shape([(362, 424), (386, 462), (368, 470), (320, 434), (280, 396), (296, 366), (316, 378)],
            JACKET, lit=JACKET_LIT, dark=JACKET_DARK,
            shade=[("lit", [(358, 426), (318, 388), (298, 372), (292, 384), (320, 406), (350, 436)])])
    c.line([(372, 430), (388, 418)], INK, 2.0)
    c.shape([(298, 362), (318, 380), (300, 402), (278, 386)], NAVY, round_=False, ink=2.5)           # cuff
    c.shape([(294, 366), (282, 388), (262, 394), (244, 412), (232, 418), (228, 408), (238, 394), (228, 398), (222, 388), (238, 376), (258, 362), (280, 360)],
            (30, 29, 36), lit=(70, 68, 82), shade=[("lit", [(280, 362), (256, 366), (232, 384), (240, 386), (262, 372), (284, 368)])])
    c.line([(238, 394), (260, 378)], INK, 2.0)
    c.line([(232, 406), (252, 390)], INK, 1.6)

    # --- neck and collar
    c.shape([(384, 270 + lift), (416, 262 + lift), (422, 312 + lift), (388, 316 + lift)], SKIN, rim=False, ink=2.5)
    c.shape([(372, 306 + lift), (392, 300 + lift), (406, 328 + lift), (382, 336 + lift)], NAVY, round_=False, ink=2.5)
    c.shape([(424, 286 + lift), (446, 314 + lift), (410, 332 + lift), (408, 306 + lift)], NAVY, round_=False, ink=2.5)

    img = c.done()

    # --- head: the user's artwork, facing left, hair tips stirring
    head = Image.open(ROOT / "design" / "hero" / "parts" / "head_patch_flip.png").convert("RGBA").crop((0, 0, 174, 140))
    head = ImageOps.mirror(head)
    head = head.resize((int(174 * 1.3), int(140 * 1.3)), Image.LANCZOS)
    px = np.array(head)
    moved = px.copy()
    for y in range(int(px.shape[0] * 0.45)):
        k = 1.0 - y / (px.shape[0] * 0.45)
        moved[y] = np.roll(px[y], int(round(math.sin(u * 2 + y * 0.05) * 2.6 * k)), axis=0)
    img.alpha_composite(Image.fromarray(moved), (286, int(round(136 + lift))))
    return img


def main():
    (OUT / "left").mkdir(parents=True, exist_ok=True)
    rows = math.ceil(FRAMES / COLS)
    sheet = Image.new("RGBA", (W * COLS, H * rows))
    for i in range(FRAMES):
        sheet.paste(frame(i), ((i % COLS) * W, (i // COLS) * H))
    sheet.save(OUT / "left" / "sit_tree.png")
    manifest = {"format": 1, "facing": "right", "sides": ["left"], "frame": {"left": [W, H]}, "anchor": {"left": list(ANCHOR)},
                "scale": 0.75, "aliases": {}, "alternate": {}, "zones": {}, "sounds": {},
                "anims": {"sit_tree": {"frames": FRAMES, "columns": COLS, "fps": FPS, "loop": True}}}
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=1))
    preview = Image.new("RGBA", (W, H), (150, 182, 218, 255))
    preview.alpha_composite(sheet.crop((0, 0, W, H)))
    preview.save(ROOT / "design" / "title_video" / "seated_preview.png")
    print("written", OUT)


if __name__ == "__main__":
    main()
