"""Splits the cut-out views into animation layers. Coordinates are sprite pixels."""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).parent
OUT, PARTS = HERE / "out", HERE / "parts"

# Outline of the hand (the glove outline traced in cut_sprites.py, mirrored).
HAND = [(95, 364), (73, 368), (70, 372), (70, 388), (73, 400), (78, 409), (86, 413), (90, 417), (97, 419),
        (103, 416), (105, 405), (109, 400), (109, 390), (106, 378), (100, 372)]
HEAD = [(32, 76), (38, 40), (62, 20), (74, 0), (140, 0), (174, 72), (174, 84), (158, 92), (162, 112), (150, 118),
        (148, 140), (136, 153), (120, 155), (108, 158), (96, 156), (84, 140), (82, 126), (70, 112), (44, 98), (30, 84)]
ARM = [(60, 196), (72, 180), (90, 182), (104, 196), (114, 224), (112, 258), (104, 286), (107, 320), (114, 354),
       (115, 378), (125, 392), (124, 426), (113, 437), (97, 431), (85, 414), (82, 383), (72, 381), (68, 356),
       (58, 312), (52, 286), (53, 236)]
TORSO = [(70, 144), (84, 136), (100, 150), (126, 150), (154, 172), (146, 192), (160, 240), (170, 300), (176, 372),
         (146, 372), (128, 370), (90, 370), (57, 368), (53, 300), (55, 210), (60, 172)]
# One leg only: the side view also shows the other leg behind, which is cut away
# (keeping it gave the character four legs once two legs were drawn).
LEG = [(70, 362), (150, 362), (142, 385), (126, 450), (117, 500), (108, 520), (106, 545), (99, 560), (95, 600), (93, 620),
       (101, 630), (113, 640), (134, 652), (141, 668), (64, 668), (62, 640), (72, 612), (68, 558), (60, 536), (68, 500), (72, 450), (68, 396)]


def masked(img, polygon):
    mask = Image.new("L", img.size)
    ImageDraw.Draw(mask).polygon(polygon, fill=255)
    out = Image.new("RGBA", img.size)
    out.paste(img, (0, 0), mask)
    return out


def jacket(img):
    """The torso with the arm taken off and the jacket behind it filled in."""
    body = masked(img, TORSO)
    hole = Image.new("L", img.size)
    ImageDraw.Draw(hole).polygon(ARM, fill=255)
    hole = hole.filter(ImageFilter.MaxFilter(5))
    cloth = img.getpixel((76, 240))[:3] + (255,)
    fill = Image.new("RGBA", img.size)
    draw = ImageDraw.Draw(fill)
    draw.polygon([(60, 176), (82, 152), (120, 180), (128, 372), (60, 368), (55, 280)], fill=cloth)
    draw.line([(61, 360), (128, 366)], fill=(8, 8, 10, 255), width=3)
    body.paste(fill, (0, 0), Image.composite(fill.getchannel("A"), Image.new("L", img.size), hole))
    # Keep the leather strap running across the shoulder.
    draw = ImageDraw.Draw(body)
    draw.line([(100, 170), (138, 205), (158, 243)], fill=(14, 10, 10, 255), width=9)
    draw.line([(100, 170), (138, 205), (158, 243)], fill=(52, 36, 30, 255), width=5)
    return body


def arm(img):
    """Sleeve plus hand, without the trousers that sit behind the hand."""
    sleeve = Image.new("L", img.size)
    ImageDraw.Draw(sleeve).polygon(ARM, fill=255)
    sleeve.paste(0, (0, 370, img.width, img.height))
    hand = Image.new("L", img.size)
    ImageDraw.Draw(hand).polygon(HAND, fill=255)
    mask = Image.composite(Image.new("L", img.size, 255), sleeve, hand.filter(ImageFilter.MaxFilter(3)))
    out = Image.new("RGBA", img.size)
    out.paste(img, (0, 0), mask)
    return out


def leg(img):
    """One leg, with trousers painted where the hand used to cover it."""
    out = masked(img, LEG)
    hole = Image.new("L", img.size)
    ImageDraw.Draw(hole).polygon(HAND, fill=255)
    hole = hole.filter(ImageFilter.MaxFilter(7))
    cloth = Image.new("RGBA", img.size, img.getpixel((88, 450))[:3] + (255,))
    out.paste(cloth, (0, 0), Image.composite(out.getchannel("A"), Image.new("L", img.size), hole))
    return out


def piece(back, start, stop, width, extra=None):
    """A straight piece of the katana from the back view, turned to point down from `start`."""
    angle = math.degrees(math.atan2(start[0] - stop[0], stop[1] - start[1]))
    mask = Image.new("L", back.size)
    draw = ImageDraw.Draw(mask)
    draw.line([start, stop], fill=255, width=width)
    if extra:
        draw.polygon(extra, fill=255)
    cut = Image.new("RGBA", back.size)
    cut.paste(back, (0, 0), mask)
    turned = cut.rotate(angle, resample=Image.BICUBIC, center=start)
    length = math.dist(start, stop)
    return turned.crop((int(start[0]) - 24, int(start[1]) - 6, int(start[0]) + 24, int(start[1] + length) + 6))


right = Image.open(OUT / "side_right.png").convert("RGBA")
# Same pose without the eyepatch and with the glove: his left side, turned to face right.
left = Image.open(OUT / "side_left.png").convert("RGBA").transpose(Image.FLIP_LEFT_RIGHT)

PARTS.mkdir(exist_ok=True)
masked(right, HEAD).save(PARTS / "head_patch.png")
masked(left, HEAD).save(PARTS / "head_plain.png")
jacket(right).save(PARTS / "torso.png")
arm(right).save(PARTS / "arm_bare.png")
arm(left).save(PARTS / "arm_glove.png")
leg(right).save(PARTS / "leg.png")
sleeve = arm(right)
sleeve.paste((0, 0, 0, 0), (0, 377, sleeve.width, sleeve.height))
sleeve.save(PARTS / "sleeve.png")
back = Image.open(OUT / "back.png").convert("RGBA")
guard = [(180, 137), (188, 134), (221, 153), (217, 160)]
# The hilt runs from the guard up to the pommel; turn it so it also starts at the guard.
piece(back, (200, 148), (239, 59), 19, guard).save(PARTS / "hilt.png")
piece(back, (199, 150), (9, 466), 21).save(PARTS / "sheath.png")


# Colour-zone maps: which pixels of each part belong to which recolourable garment.
ZONES = {"rest": (0, 0, 0), "jacket": (255, 0, 0), "trim": (0, 255, 0), "pants": (0, 0, 255),
         "boots": (255, 255, 0), "glove": (0, 255, 255), "hair": (255, 0, 255)}


def zone(part, x, y, r, g, b):
    if max(r, g, b) < 14:
        return "rest"  # ink lines keep their colour
    if part.startswith(("hilt", "sheath")):
        return "rest"
    skin = r > 90 and r > b + 25 and g > 60
    blue = b > r + 18
    if skin:
        return "rest"  # skin and leather
    if blue:
        return "trim"
    if r > b + 8:
        return "rest"  # leather and brass
    if part == "leg":
        return "boots" if y > 540 else "pants"
    if part == "arm_glove" and y > 372:
        return "glove"
    if part == "arm_bare" and y > 380:
        return "rest"
    if part.startswith("head"):
        patch = 112 < x < 148 and 76 < y < 114
        return "jacket" if y > 140 else ("hair" if not patch and max(r, g, b) < 150 else "rest")
    return "jacket"


for path in sorted(PARTS.glob("*.png")):
    if path.stem.endswith("_id"):
        continue
    img = Image.open(path).convert("RGBA")
    ids = Image.new("RGBA", img.size)
    src, dst = img.load(), ids.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = src[x, y]
            if a:
                dst[x, y] = ZONES[zone(path.stem, x, y, r, g, b)] + (a,)
    ids.save(PARTS / f"{path.stem}_id.png")

# Title art draws this head in a mirrored sheet, so only the emblem is pre-mirrored.
from PIL import ImageOps
flip = Image.open(PARTS / "head_patch.png").convert("RGBA")
box = (115, 77, 136, 104)
mask = Image.new("L", (21, 27))
ImageDraw.Draw(mask).ellipse((1, 1, 20, 26), fill=255)
flip.paste(ImageOps.mirror(flip.crop(box)), box[:2], mask)
flip.save(PARTS / "head_patch_flip.png")
Image.open(PARTS / "head_patch_id.png").save(PARTS / "head_patch_flip_id.png")
