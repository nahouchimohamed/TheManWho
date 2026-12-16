"""Cuts the hero sprites out of testSprite/image_16add757.jpeg. Needs Pillow."""
from collections import deque
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).parent
SRC = HERE.parent.parent / "testSprite" / "image_16add757.jpeg"
BOXES = {"front": (170, 45, 450, 728), "side": (585, 45, 775, 728), "back": (885, 45, 1175, 728)}


def is_paper(p):
    """White background and the pale grey guide lines."""
    return min(p[:3]) > 165 and max(p[:3]) - min(p[:3]) < 14


# The reference draws a glove on both hands in two views; he wears one, on the left.
# Outlines of the glove that sits on the RIGHT hand, in sprite pixels.
BACK_RIGHT_GLOVE = [(231, 366), (252, 367), (255, 372), (259, 390), (258, 400), (251, 412), (240, 418), (233, 424),
    (229, 420), (228, 416), (237, 405), (235, 398), (232, 393), (229, 401), (224, 404), (221, 399), (223, 385), (226, 376)]
# The side view shows his left hand. Mirrored to face right it becomes his right hand.
SIDE_GLOVE = [(78, 365), (100, 368), (103, 372), (103, 388), (100, 400), (95, 409), (87, 413), (83, 417), (76, 419),
    (70, 416), (68, 405), (64, 400), (64, 390), (67, 378), (73, 372)]
SKIN = (240, 195, 168)


def bare_hand(sprite, outline_points):
    """Repaints a glove as skin, keeping its drawn lines and shading."""
    img = sprite.copy()
    mask = Image.new("L", img.size)
    ImageDraw.Draw(mask).polygon(outline_points, fill=255)
    px, m = img.load(), mask.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            light = (r + g + b) / 3
            if m[x, y] and a and light > 17 and b < r + 20:  # keep lines and the blue cuff
                k = min(1.08, 0.72 + (light - 17) / 80)
                px[x, y] = tuple(min(255, int(c * k)) for c in SKIN) + (a,)
    return img


def swap_back_hand(back, front):
    """Replaces the back view's right glove with the bare right hand drawn in the front view."""
    img = back.copy()
    mask = Image.new("L", img.size)
    ImageDraw.Draw(mask).polygon(BACK_RIGHT_GLOVE, fill=255)
    mask = mask.filter(ImageFilter.MaxFilter(5))
    mask.paste(0, (0, 0, img.width, 364))  # leave the cuff alone
    img.paste((0, 0, 0, 0), (0, 0), mask)
    hand = front.crop((2, 364, 42, 427)).transpose(Image.FLIP_LEFT_RIGHT)
    img.alpha_composite(hand, (221, 364))
    return img


def tidy(img):
    """Removes the pale fringe of the paper and stray bits of guide line."""
    px = img.load()
    w, h = img.size
    around = lambda x, y: [(i, j) for i, j in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)) if 0 <= i < w and 0 <= j < h]
    for _ in range(2):
        fringe = [(x, y) for y in range(h) for x in range(w)
                  if px[x, y][3] and sum(px[x, y][:3]) > 330 and any(not px[i, j][3] for i, j in around(x, y))]
        for p in fringe:
            px[p] = (255, 255, 255, 0)
    seen = set()
    for y in range(h):
        for x in range(w):
            if px[x, y][3] and (x, y) not in seen:
                part, todo = [(x, y)], [(x, y)]
                seen.add((x, y))
                while todo:
                    for n in around(*todo.pop()):
                        if px[n][3] and n not in seen:
                            seen.add(n)
                            part.append(n)
                            todo.append(n)
                if len(part) < 80:
                    for p in part:
                        px[p] = (255, 255, 255, 0)
    return img


def add_eyepatch(side, front):
    """His right eye is covered, so the right-facing view needs the patch from the front view."""
    img = side.copy()
    ImageDraw.Draw(img).line([(96, 68), (126, 89)], fill=(16, 12, 14, 255), width=4)
    patch = front.crop((85, 81, 118, 110)).resize((21, 27), Image.LANCZOS)
    mask = Image.new("L", (84, 108))
    ImageDraw.Draw(mask).ellipse((2, 2, 81, 105), fill=255)
    img.paste(patch, (115, 77), mask.resize((21, 27), Image.LANCZOS))
    return img


def cut(img):
    w, h = img.size
    px = img.load()
    seen = bytearray(w * h)
    for start in range(w * h):
        sx, sy = start % w, start // w
        if seen[start] or not is_paper(px[sx, sy]):
            continue
        seen[start] = 1
        region, queue, edge = [], deque([(sx, sy)]), False
        while queue:
            x, y = queue.popleft()
            region.append((x, y))
            edge = edge or x in (0, w - 1) or y in (0, h - 1)
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and is_paper(px[nx, ny]):
                    seen[ny * w + nx] = 1
                    queue.append((nx, ny))
        # Outer background, plus large enclosed gaps (between arm and body, between legs).
        if edge or len(region) > 120 or (len(region) > 6 and min(y for _, y in region) > h * 0.5):
            for x, y in region:
                px[x, y] = (255, 255, 255, 0)
    return img.crop(img.getbbox())


if __name__ == "__main__":
    source = Image.open(SRC).convert("RGBA")
    (HERE / "out").mkdir(exist_ok=True)
    views = {name: tidy(cut(source.crop(box))) for name, box in BOXES.items()}
    views["back"] = swap_back_hand(views["back"], views["front"])
    views["side_left"] = views.pop("side")
    views["side_right"] = bare_hand(views["side_left"], SIDE_GLOVE).transpose(Image.FLIP_LEFT_RIGHT)
    views["side_right"] = add_eyepatch(views["side_right"], views["front"])
    for name, sprite in views.items():
        sprite = sprite.crop(sprite.getbbox())
        sprite.save(HERE / "out" / f"{name}.png")
        # Game size: about as tall as the current hero on screen.
        sprite.resize((round(sprite.width * 140 / sprite.height), 140), Image.LANCZOS).save(HERE / "out" / f"{name}_game.png")
        print(name, sprite.size)
