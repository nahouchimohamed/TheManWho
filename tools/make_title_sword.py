"""Paints the dark title picture (a katana stuck in the ground) to assets/title/dark_sword.png.
python tools/make_title_sword.py
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
W, H, K = 1920, 1080, 2
rng = np.random.default_rng(7)
SX, SY = 1330, 850                       # where the blade enters the ground
MOON = (1400, 360)


def noise(scale_x, scale_y):
    a = rng.random((H // scale_y + 2, W // scale_x + 2)) * 255
    return np.array(Image.fromarray(a.astype(np.uint8)).resize((W, H), Image.BICUBIC), float) / 255


def over(img, colour, alpha):
    a = np.clip(alpha, 0, 1)[..., None]
    return img * (1 - a) + np.array(colour, float) * a


yy, xx = np.mgrid[0:H, 0:W].astype(float)
# sky, moon and its glow
img = np.zeros((H, W, 3)) + np.array((5, 7, 14), float)
img = over(img, (24, 33, 56), np.clip(yy / 820, 0, 1) ** 1.6)
d = np.hypot(xx - MOON[0], yy - MOON[1])
img = over(img, (70, 92, 138), np.exp(-(d / 420) ** 2) * 0.75)
disc = np.clip(216 - d, 0, 1)
face = (196, 208, 228) - np.clip(noise(70, 70) * 0.6 + noise(24, 24) * 0.4 - 0.45, 0, 1)[..., None] * 150
img = img * (1 - disc[..., None]) + face * disc[..., None]
stars = (rng.random((H, W)) > 0.99965) * np.clip(1 - yy / 650, 0, 1) * (d > 240)
img = over(img, (200, 214, 240), np.array(Image.fromarray((stars * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7)), float) / 110)
img = over(img, (30, 40, 66), np.clip(noise(420, 70) * 0.7 + noise(120, 30) * 0.3 - 0.42, 0, 1) * 1.6 * np.clip(1 - yy / 800, 0, 1))

# far ridges with mist between them
for base, amp, colour, mist in [(700, 90, (20, 27, 46), 0.55), (780, 70, (13, 17, 31), 0.45), (850, 45, (8, 10, 19), 0.25)]:
    xs = np.arange(0, W + 1, 12)
    ys = base + np.interp(xs, np.arange(0, W + 241, 240), rng.uniform(-amp, amp, len(range(0, W + 241, 240)))) + rng.uniform(-6, 6, len(xs))
    m = Image.new("L", (W, H))
    ImageDraw.Draw(m).polygon([(0, H), *zip(xs.tolist(), ys.tolist()), (W, H)], fill=255)
    img = over(img, colour, np.array(m, float) / 255)
    img = over(img, (58, 72, 104), np.exp(-((yy - base - 55) / 55) ** 2) * noise(300, 40) * mist)

# foreground mound, lit from the moon behind it
xs = np.arange(0, W + 1, 10)
ys = 985 - 135 * np.exp(-((xs - SX) / 430.0) ** 2) + rng.uniform(-3, 3, len(xs))
ys[xs == SX] = SY
ground = Image.new("L", (W, H))
ImageDraw.Draw(ground).polygon([(0, H), *zip(xs.tolist(), ys.tolist()), (W, H)], fill=255)
g = np.array(ground, float) / 255
img = over(img, (4, 5, 9), g)
rim = np.array(ImageChops.subtract(ground, ImageChops.offset(ground, 0, 3)), float) / 255
img = over(img, (112, 136, 184), rim * np.exp(-((xx - SX) / 380) ** 2))
base_img = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).convert("RGBA")

# The hero's katana (proportions from design/hero/parts/hilt.png), drawn upright at double size,
# then tilted about the point where it enters the ground.
sw = Image.new("RGBA", (600 * K, 760 * K))
dr = ImageDraw.Draw(sw)
cx, gy = 300, 700                        # ground point inside this layer
INK = (8, 8, 14, 255)
BRASS, BRASS_LIT, BRASS_DARK = (150, 124, 82, 255), (222, 200, 150, 255), (86, 68, 44, 255)
BLUE, BLUE_LIT, BLUE_DARK = (36, 58, 122, 255), (66, 96, 170, 255), (20, 32, 72, 255)
CREAM = (206, 196, 168, 255)


def poly(pts, fill, ink=2.5):
    dr.polygon([(x * K, y * K) for x, y in pts], fill=fill)
    if ink:
        line(pts + pts[:1], INK, ink)


def line(pts, fill, width):
    dr.line([(x * K, y * K) for x, y in pts], fill=fill, width=int(width * K), joint="curve")


top = gy - 410                           # underside of the guard
ys_blade = np.linspace(top, gy + 34, 40)
bend = [22 * ((y - top) / (gy - top)) ** 2 for y in ys_blade]      # the curve of the blade
edge_at = lambda off: [(cx + b + off, y) for y, b in zip(ys_blade, bend)]
poly(edge_at(-19) + edge_at(19)[::-1], (58, 70, 98, 255))                      # dark spine
poly(edge_at(-2) + edge_at(19)[::-1], (150, 170, 206, 255), ink=0)             # ground bevel
line([(cx + b + 7 + 2.6 * np.sin(y * 0.11), y) for y, b in zip(ys_blade, bend)], (222, 232, 250, 255), 2.0)   # temper line
line(edge_at(17), (246, 250, 255, 255), 3.0)                                   # edge glint
line(edge_at(-9), (24, 30, 48, 255), 3.0)                                      # groove
# brass collar under the guard
poly([(cx - 22, top), (cx + 22, top), (cx + 21, top + 34), (cx - 19, top + 36)], BRASS)
line([(cx + 17, top + 4), (cx + 16, top + 31)], BRASS_LIT, 4)
line([(cx - 14, top + 26), (cx, top + 14), (cx + 12, top + 26)], BRASS_DARK, 3)
# guard: wide, flat, lifting at one end
poly([(cx - 58, top - 18), (cx - 46, top - 22), (cx + 44, top - 22), (cx + 68, top - 30), (cx + 64, top - 16),
      (cx + 46, top - 2), (cx - 48, top - 2), (cx - 60, top - 9)], BRASS)
line([(cx - 52, top - 17), (cx + 46, top - 17), (cx + 62, top - 25)], BRASS_LIT, 4)
line([(cx - 48, top - 7), (cx + 46, top - 7)], BRASS_DARK, 3)
poly([(cx - 27, top - 34), (cx + 27, top - 34), (cx + 25, top - 22), (cx - 25, top - 22)], BRASS)
# grip: blue wrap over cream diamonds
g1, g0 = top - 34, top - 240
poly([(cx - 23, g0), (cx + 23, g0), (cx + 24, g1), (cx - 24, g1)], BLUE)
poly([(cx + 9, g0), (cx + 23, g0), (cx + 24, g1), (cx + 10, g1)], BLUE_LIT, ink=0)
poly([(cx - 23, g0), (cx - 13, g0), (cx - 14, g1), (cx - 24, g1)], BLUE_DARK, ink=0)
step = (g1 - g0) / 8
for i in range(8):
    y = g0 + step * (i + 0.5)
    poly([(cx - 12, y), (cx, y - 7), (cx + 12, y), (cx, y + 7)], CREAM, ink=2.0)
    for s_ in (-1, 1):
        line([(cx + s_ * 23, y - step * 0.5), (cx, y - step * 0.5 + 6 * 1), (cx - s_ * 23, y - step * 0.5)], BLUE_DARK, 2.5)
line([(cx - 23, g0), (cx - 24, g1)], INK, 3)
line([(cx + 23, g0), (cx + 24, g1)], INK, 3)
# pommel cap
poly([(cx - 26, g0 + 2), (cx - 25, g0 - 24), (cx - 18, g0 - 30), (cx + 18, g0 - 30), (cx + 25, g0 - 24), (cx + 26, g0 + 2)], BRASS)
line([(cx + 19, g0 - 24), (cx + 20, g0 - 3)], BRASS_LIT, 4)
line([(cx - 16, g0 - 8), (cx - 5, g0 - 19), (cx + 6, g0 - 8), (cx + 14, g0 - 17)], BRASS_DARK, 3)
line([(cx - 25, g0 - 3), (cx + 25, g0 - 3)], BRASS_DARK, 2.5)
sw = sw.rotate(-7, resample=Image.BICUBIC, center=(cx * K, gy * K)).resize((600, 760), Image.LANCZOS)
layer = Image.new("RGBA", (W, H))
layer.paste(sw, (SX - cx, SY - gy))
layer.putalpha(ImageChops.subtract(layer.getchannel("A"), ground.filter(ImageFilter.GaussianBlur(0.8))))  # buried part
glow = Image.new("RGBA", (W, H), (110, 140, 200, 0))
glow.putalpha(layer.getchannel("A").filter(ImageFilter.GaussianBlur(14)).point(lambda a: a * 0.35))
base_img.alpha_composite(glow)
base_img.alpha_composite(layer)

# grass tufts and stones around the blade
front = Image.new("RGBA", (W * K, H * K))
dr = ImageDraw.Draw(front)
for _ in range(1100):
    x = float(rng.normal(SX, 90) if rng.random() < 0.25 else rng.uniform(0, W))
    y = float(np.interp(x, xs, ys)) + float(rng.uniform(2, 22))
    h = float(rng.uniform(8, 34))
    lean = float(rng.uniform(-16, 4))
    dr.polygon([((x - 2.4) * K, y * K), ((x + lean) * K, (y - h) * K), ((x + 2.4) * K, y * K)], fill=(5, 7, 12, 255))
for x, r in [(SX - 70, 17), (SX + 52, 24), (SX + 96, 11)]:
    y = float(np.interp(x, xs, ys)) + 5
    dr.polygon([((x - r) * K, (y + 6) * K), ((x - r * 0.5) * K, (y - r * 0.6) * K), ((x + r * 0.4) * K, (y - r * 0.7) * K), ((x + r) * K, (y + 6) * K)], fill=(9, 12, 21, 255))
    dr.line([((x - r * 0.5) * K, (y - r * 0.6) * K), ((x + r * 0.4) * K, (y - r * 0.7) * K)], fill=(92, 112, 156, 255), width=2 * K)
base_img.alpha_composite(front.resize((W, H), Image.LANCZOS))

# vignette, darker on the left where the menu text goes
out = np.array(base_img.convert("RGB"), float)
v = np.clip((np.hypot((xx - 1150) / 1400, (yy - 480) / 800) - 0.35) * 0.9, 0, 0.7)
out = out * (1 - v[..., None]) * (1 - 0.25 * np.clip(1 - xx / 800, 0, 1))[..., None]
out += rng.normal(0, 1.2, (H, W, 1))     # grain, stops colour banding
Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(ROOT / "assets" / "title" / "dark_sword.png")
