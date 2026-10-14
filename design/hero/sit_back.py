"""Title key art: the hero seated on a cliff edge, seen from behind, looking up at the moon.

Built from the standing back view (out/back.png), all in source pixel units:
  * keyart cel treatment (dark clothing flattened into tones, skin kept smooth),
  * legs removed: they hang over the far edge of the rock, hidden by it; a seated hips mass
    (wider than the waist, flat where it presses on the rock) replaces them under the hem,
  * torso shortened a little (slouch), jacket hem flared and rippled where it rests,
  * left arm bent: elbow out, forearm resting forward on the knee (hidden by the body),
  * right arm swung out a little, hand planted on the rock beside the hip,
  * head pitched up and rolled slightly toward the moon (up-left on screen),
  * scabbard kept whole, its tip resting on the rock,
  * clean dark outline on every silhouette edge, soft contact shadow under hips, hand, tip.

Writes assets/characters/hero/portrait_back_sitting.png and prints where the seat line is.
Run: python design/hero/sit_back.py
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter, ImageDraw
from cel import EDGES, TONES

HERE = Path(__file__).parent
SRC = HERE / "out" / "back.png"
OUT = HERE.parent.parent / "assets" / "characters" / "hero" / "portrait_back_sitting.png"

SS = 2                    # output pixels per source pixel
CX = 140.0                # body centre line (source x)
COLLAR_Y = 130.0          # torso compression starts here
TORSO_K = 0.9             # seated slouch: torso height factor
HEM_SPREAD = 0.06         # jacket hem flares where it rests on the hips
HEM_Y = 364.0             # jacket hem in the source
SEAT_Y = 388.0            # bottom of the seated hips (source units, before the slouch)
HIP_HALF = 92.0           # half width of the seated hips / thighs mass
PANTS = np.array([0.07, 0.07, 0.09])
PANTS_LIT = np.array([0.24, 0.27, 0.36])

HEAD_PIVOT = (140.0, 126.0)
HEAD_ROLL_DEG = 6.0       # positive = top of the head leans left (toward the moon)
HEAD_DROP = 7.0           # head pitched back: the skull sinks onto the collar
HEAD_SQUASH = 0.93        # foreshortened when looking up

ARMPIT_Y = 232.0          # arms bend out from here
ELBOW_Y = 304.0           # left arm: sleeve ends in a rounded elbow here
ELBOW_SPLAY = 0.16        # left elbow pushed out
RIGHT_SPLAY = 0.12        # right arm swings out to the planted hand
FOREARM_TURN_DEG = -38.0  # left forearm swings in toward the knee
FOREARM_SQUASH = 0.7      # and is foreshortened (it points away from us)
HAND_TOP = 361.0
HAND_PIVOT = (238.0, 363.0)
HAND_ROT_DEG = -28.0      # planted hand turned outward (fingers toward the rock)
HAND_SQUASH = 0.72        # and foreshortened


def keyart(img):
    """Same treatment as keyart.py; returns premultiplied float RGBA."""
    smooth = np.array(img.convert("RGB").filter(ImageFilter.MedianFilter(3)), float)
    light = smooth @ np.array([0.299, 0.587, 0.114])
    flat = TONES[np.searchsorted(EDGES, light)]
    flat_rgb = smooth * (flat / np.maximum(light, 1))[..., None]
    skin = (smooth[..., 0] > smooth[..., 2] + 25) & (smooth[..., 0] > 110)
    k = np.clip((light - 70) / 60, 0, 1)[..., None]
    k[skin] = 1
    rgb = np.clip(flat_rgb * (1 - k) + smooth * k, 0, 255)
    a = np.array(img.getchannel("A"), float)[..., None] / 255.0
    return np.concatenate([rgb / 255.0 * a, a], axis=2)


def sample(img, sx, sy):
    """Bilinear sample of a premultiplied image at float source coords (transparent outside)."""
    h, w = img.shape[:2]
    pad = np.zeros((h + 2, w + 2, 4))
    pad[1:-1, 1:-1] = img
    x = np.clip(sx + 0.5, 0, w + 0.999)
    y = np.clip(sy + 0.5, 0, h + 0.999)
    x0 = np.floor(x).astype(int); y0 = np.floor(y).astype(int)
    x1 = np.minimum(x0 + 1, w + 1); y1 = np.minimum(y0 + 1, h + 1)
    fx = (x - x0)[..., None]; fy = (y - y0)[..., None]
    return (pad[y0, x0] * (1 - fx) * (1 - fy) + pad[y0, x1] * fx * (1 - fy)
            + pad[y1, x0] * (1 - fx) * fy + pad[y1, x1] * fx * fy)


def smooth01(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def over(top, bottom):
    return top + bottom * (1 - top[..., 3:4])


def masked(img, m):
    return np.where(m[..., None], img, 0)


def scab_left(y):
    return 62.0 - (y - 375.0) * 0.73


def scab_right(y):
    return 70.0 - (y - 405.0) * 0.73


def seam_left(y):   # inner contour of the left sleeve against the back
    return 80.0 - (y - 230.0) * 0.076


def seam_right(y):  # inner contour of the right sleeve
    return 204.0 + (y - 230.0) * 0.053


def main():
    src = Image.open(SRC).convert("RGBA")
    base = keyart(src)
    h, w = base.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(float)

    # --- source masks -------------------------------------------------------------------
    head = (yy < 129) & (xx < 228 - (yy - 55) * 0.6)
    scab = (xx > scab_left(yy) - 1.5) & (xx < scab_right(yy) + 1.5) & (yy > 362) & ((xx < 68) | (yy < 392))
    left_side = (yy > 176) & (xx < seam_left(yy))
    right_side = (yy > 176) & (xx > seam_right(yy))
    back = (~head) & (yy <= HEM_Y + 1) & (xx >= seam_left(yy)) & (xx <= seam_right(yy))
    back |= (~head) & (yy <= 176)
    # left upper arm, cut in a rounded elbow
    eu = np.clip((xx - 52.0) / 30.0, -1, 1)
    elbow = ELBOW_Y + 18.0 * np.sqrt(1 - eu ** 2) - 10.0 * (1 - np.sqrt(1 - eu ** 2))
    left_arm = left_side & (yy <= elbow)
    right_arm = right_side & (yy < HAND_TOP + 1)
    hand = (xx >= 216) & (yy >= HAND_TOP) & (yy < 426)

    # --- pre-space assembly ---------------------------------------------------------------
    def bend(layer, k):
        """Shear a sleeve outward below the armpit (k < 0 bends left)."""
        return sample(layer, xx - k * np.maximum(yy - ARMPIT_Y, 0), yy)

    la = bend(masked(base, left_arm), -ELBOW_SPLAY)
    # the bent elbow: the underside rolls into shadow
    la[..., :3] *= (1 - 0.45 * smooth01(ELBOW_Y - 24, ELBOW_Y + 10, yy))[..., None]

    px, py = HAND_PIVOT
    a = np.radians(HAND_ROT_DEG)
    dx = xx - px
    dy = (yy - py) / HAND_SQUASH
    hand_img = sample(masked(base, hand), px + dx * np.cos(a) - dy * np.sin(a), py + dx * np.sin(a) + dy * np.cos(a))
    ra = bend(over(masked(base, right_arm), hand_img), RIGHT_SPLAY)

    pre = over(masked(base, scab), over(la, over(ra, masked(base, back))))

    # left forearm: from the elbow it runs forward and in to rest on the knee, so it is
    # foreshortened and turned toward the body, in shadow, vanishing behind the hips
    fore_m = (xx < seam_left(yy)) & (yy > ELBOW_Y - 6) & (yy < HAND_TOP)
    p0 = np.array([46.0, ELBOW_Y - 2])
    d0 = np.array([p0[0] - ELBOW_SPLAY * (p0[1] - ARMPIT_Y) + 2, ELBOW_Y + 2])
    a = np.radians(FOREARM_TURN_DEG)
    qx, qy = xx - d0[0], yy - d0[1]
    vx = qx * np.cos(a) + qy * np.sin(a)
    vy = (-qx * np.sin(a) + qy * np.cos(a)) / FOREARM_SQUASH
    fore = sample(masked(base, fore_m), p0[0] + vx, p0[1] + vy)
    fore[..., :3] *= (0.62 - 0.2 * smooth01(0, 50, vy))[..., None]

    # --- output canvas --------------------------------------------------------------------
    ox0, oy0, ox1, oy1 = -40.0, -10.0, 320.0, 490.0
    OW, OH = int((ox1 - ox0) * SS), int((oy1 - oy0) * SS)
    oy, ox = np.mgrid[0:OH, 0:OW].astype(float)
    X = ox0 + (ox + 0.5) / SS
    Y = oy0 + (oy + 0.5) / SS

    def slouch(y):
        return np.where(y < COLLAR_Y, y, COLLAR_Y + (y - COLLAR_Y) * TORSO_K)

    def spread_at(y):
        return 1.0 + HEM_SPREAD * smooth01(300, HEM_Y, y) + 0.02 * smooth01(120, 300, y)

    def fwd(x, y):
        return CX + (x - CX) * spread_at(y), float(slouch(y))

    sy = np.where(Y < COLLAR_Y, Y, COLLAR_Y + (Y - COLLAR_Y) / TORSO_K)
    ripple = 1.6 * np.sin((X - CX) * 0.15 + 0.6) * smooth01(330, HEM_Y - 2, sy)  # hem bunching
    body = sample(pre, CX + (X - CX) / spread_at(sy), sy - ripple)

    # seated hips / thighs under the hem: a low dome, flat where it presses on the rock
    seat_o = float(slouch(SEAT_Y))
    hem_o = float(slouch(HEM_Y))
    ecy = seat_o - 12.0
    ery = seat_o - hem_o + 18.0
    e = ((X - CX) / HIP_HALF) ** 2 + ((Y - ecy) / ery) ** 2
    hips_m = (e <= 1.0) & (Y <= seat_o)
    shade = smooth01(hem_o - 2, seat_o + 2, Y)
    u = np.abs(X - CX) / HIP_HALF
    lit = smooth01(0.6, 0.98, np.sqrt(np.clip(e, 0, 1))) * (1 - smooth01(ecy - 4, seat_o, Y)) * 0.55
    hip_rgb = PANTS * (1 - 0.4 * shade[..., None]) + (PANTS_LIT - PANTS) * lit[..., None]
    for fold_x, fold_w in ((0.0, 1.3), (-38.0, 0.9), (40.0, 0.9)):  # seam and two folds
        f = np.exp(-((X - CX - fold_x - (Y - hem_o) * np.sign(fold_x) * 0.9) / fold_w) ** 2)
        hip_rgb = hip_rgb * (1 - 0.55 * (f * smooth01(hem_o, seat_o - 2, Y))[..., None])
    hips = np.dstack([hip_rgb, np.ones_like(X)]) * hips_m[..., None]
    fore_o = sample(fore, CX + (X - CX) / spread_at(sy), sy)
    fig = over(body, over(hips, fore_o))

    # head: pitched back and rolled toward the moon
    px, py = HEAD_PIVOT
    a = np.radians(HEAD_ROLL_DEG)
    dx = X - px
    dy = (Y - py - HEAD_DROP) / HEAD_SQUASH
    head_img = sample(masked(base, head), px + dx * np.cos(a) - dy * np.sin(a), py + dx * np.sin(a) + dy * np.cos(a))
    fig = over(head_img, fig)

    # --- clean silhouette: snapped alpha, every outer edge inked -------------------------
    alpha = fig[..., 3]
    rgb = np.where(alpha[..., None] > 1e-4, fig[..., :3] / np.maximum(alpha, 1e-4)[..., None], 0)
    alpha = smooth01(0.2, 0.7, alpha)
    # keep only the figure itself: drop slivers cut loose from the sleeve seams
    solid = Image.fromarray(((alpha > 0.5) * 255).astype(np.uint8)).copy()
    seed = (int((CX - ox0) * SS), int((200 - oy0) * SS))
    ImageDraw.floodfill(solid, seed, 128)
    main_part = (np.array(solid) == 128).astype(np.uint8) * 255
    main_part = np.array(Image.fromarray(main_part).filter(ImageFilter.MaxFilter(5))) > 0
    alpha = alpha * main_part
    # open (erode + dilate) the left elbow / forearm gap to clear thin seam leftovers
    ai = Image.fromarray((alpha * 255).astype(np.uint8))
    opened = np.array(ai.filter(ImageFilter.MinFilter(9)).filter(ImageFilter.MaxFilter(9)), float) / 255.0
    gap = (X > 30) & (X < 110) & (Y > 240) & (Y < 350)
    alpha = np.where(gap, np.minimum(alpha, opened), alpha)
    ai = Image.fromarray((alpha * 255).astype(np.uint8))
    closed = ai.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))  # no inner hairlines
    alpha = np.maximum(alpha, np.array(closed, float) / 255.0 * (alpha > 0.02))
    inner = np.array(Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3 if SS < 2 else 5)), float) / 255.0
    edge = np.clip(alpha - inner, 0, 1)[..., None]
    rgb = rgb * (1 - edge) + np.array([0.03, 0.03, 0.05]) * edge

    # --- contact shadow -----------------------------------------------------------------
    def to_out(x, y):
        return ((x - ox0) * SS, (y - oy0) * SS)

    hx, hy = fwd(238.0 + RIGHT_SPLAY * (395 - ARMPIT_Y) + 6, 395.0)
    tx, ty = fwd(12.0, 466.0)
    sh = Image.new("L", (OW, OH), 0)
    d = ImageDraw.Draw(sh)
    for (cx, cy, rx, ry, v) in (
        (CX, seat_o, HIP_HALF + 22, 9, 190),
        (CX, seat_o, HIP_HALF - 8, 4, 255),
        (hx, hy, 22, 5, 200),         # under the planted hand
        (tx, ty - 3, 16, 4, 170),     # scabbard tip
    ):
        x0, y0 = to_out(cx - rx, cy - ry)
        x1, y1 = to_out(cx + rx, cy + ry)
        d.ellipse([x0, y0, x1, y1], fill=v)
    sh = np.array(sh.filter(ImageFilter.GaussianBlur(4 * SS)), float) / 255.0 * 0.8

    out_a = alpha + sh * (1 - alpha)
    out_rgb = rgb * alpha[..., None] / np.maximum(out_a, 1e-4)[..., None]  # shadow is black
    img = np.dstack([np.clip(out_rgb, 0, 1) * 255, out_a * 255]).astype(np.uint8)
    im = Image.fromarray(img, "RGBA")
    bbox = im.getbbox()
    pad = 4 * SS
    crop = (max(bbox[0] - pad, 0), max(bbox[1] - pad, 0), min(bbox[2] + pad, OW), min(bbox[3] + pad, OH))
    im = im.crop(crop)
    im.save(OUT)
    seat_px = (seat_o - oy0) * SS - crop[1]
    cx_px = (CX - ox0) * SS - crop[0]
    print(f"wrote {OUT} {im.size}; seat line y={seat_px:.0f} ({seat_px / im.size[1]:.3f}), "
          f"body centre x={cx_px:.0f} ({cx_px / im.size[0]:.3f})")


if __name__ == "__main__":
    main()
