"""Draws the tutorial creatures (crawler, flyer) as frame sheets for StripView.

    python design/creatures/make_creatures.py [--contact <folder>]

Writes assets/characters/<name>/manifest.json, manifest.preview.js and right/<anim>.png
(see scripts/view/strip_view.gd for the format), then run: python tools/import_characters.py
--contact also saves zoomed contact sheets of every animation for review.

Everything is drawn procedurally at 4x with PIL, lit by the moon from the upper left
(violet rim on up-left edges), outlined 1 px in ink, then downscaled with LANCZOS on
premultiplied alpha. Sheet pixels = 1.5 x world pixels; manifest scale 0.6667.
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "characters"
SS = 4  # supersampling
SCALE = 0.6667
BODY_ALPHA = 0.93  # ink bodies are a touch translucent, like the shades

INK = np.array([11, 8, 22], np.float32) / 255
STYLES = {
    "far": dict(base=(26, 20, 50), low=(14, 11, 30), rim=(110, 88, 186), rim2=(58, 46, 112)),
    "body": dict(base=(42, 32, 80), low=(20, 16, 44), rim=(176, 146, 250), rim2=(90, 72, 166)),
    "wing": dict(base=(46, 35, 90), low=(24, 18, 52), rim=(182, 154, 255), rim2=(96, 78, 176)),
    "bone": dict(base=(226, 221, 236), low=(140, 134, 172), rim=(255, 255, 255), rim2=(244, 242, 252)),
    "hole": dict(base=(8, 6, 16), low=(8, 6, 16), rim=None),
    "eye": dict(base=(236, 252, 255), low=(170, 236, 255), rim=None),
}
for _s in STYLES.values():
    for _k in ("base", "low", "rim", "rim2"):
        if _s.get(_k) is not None:
            _s[_k] = np.array(_s[_k], np.float32) / 255
EYE_GLOW = (150, 230, 255)


# ---------------------------------------------------------------- math helpers
def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def smooth(x):
    x = clamp(x)
    return x * x * (3 - 2 * x)


def ease_out(x):
    x = clamp(x)
    return 1 - (1 - x) ** 3


def ease_in(x):
    x = clamp(x)
    return x * x * x


def lerp(a, b, t):
    return a + (b - a) * t


def keys(t, ks):
    """Smoothstep interpolation through [(time, value), ...]."""
    if t <= ks[0][0]:
        return ks[0][1]
    for (t0, v0), (t1, v1) in zip(ks, ks[1:]):
        if t <= t1:
            return lerp(v0, v1, smooth((t - t0) / max(1e-6, t1 - t0)))
    return ks[-1][1]


def pulse(t, tau):
    """Impulse response: 0 at t=0, peaks at 1 when t=tau, decays."""
    if t <= 0:
        return 0.0
    return (t / tau) * math.exp(1 - t / tau)


def rot_pts(pts, deg, pivot=(0.0, 0.0)):
    """Rotate counter-clockwise on screen (y down) by deg."""
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    px, py = pivot
    return [(px + (x - px) * c + (y - py) * s, py - (x - px) * s + (y - py) * c) for x, y in pts]


def ellipse(cx, cy, rx, ry, rot=0.0, n=40, a0=0.0, a1=2 * math.pi):
    pts = [(cx + rx * math.cos(a0 + (a1 - a0) * k / n), cy + ry * math.sin(a0 + (a1 - a0) * k / n))
           for k in range(n + (0 if a1 - a0 >= 2 * math.pi - 1e-6 else 1))]
    return rot_pts(pts, rot, (cx, cy)) if rot else pts


def catmull(pts, n=6, closed=True):
    m = len(pts)
    out = []
    for i in range(m if closed else m - 1):
        p0 = pts[(i - 1) % m] if closed else pts[max(i - 1, 0)]
        p1 = pts[i]
        p2 = pts[(i + 1) % m]
        p3 = pts[(i + 2) % m] if closed else pts[min(i + 2, m - 1)]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in (0, 1)))
    if not closed:
        out.append(pts[-1])
    return out


def bez(p0, p1, p2, p3, n=12):
    out = []
    for k in range(n + 1):
        t = k / n
        u = 1 - t
        out.append(tuple(u ** 3 * p0[j] + 3 * u * u * t * p1[j] + 3 * u * t * t * p2[j] + t ** 3 * p3[j] for j in (0, 1)))
    return out


def tapered(path, w0, w1, prof=None):
    """Closed polygon for a stroke along path whose width goes w0 -> w1 (round caps)."""
    p = np.array(path, np.float64)
    if len(p) < 2:
        return []
    seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
    s = np.concatenate([[0], np.cumsum(seg)])
    s = s / max(s[-1], 1e-6)
    tan = np.gradient(p, axis=0)
    tan /= np.maximum(np.linalg.norm(tan, axis=1, keepdims=True), 1e-6)
    nrm = np.stack([-tan[:, 1], tan[:, 0]], 1)
    w = w0 + (w1 - w0) * s
    if prof is not None:
        w = w * np.array([prof(x) for x in s])
    left = p + nrm * (w[:, None] / 2)
    right = p - nrm * (w[:, None] / 2)

    def cap(c, n_, r, start):
        th = math.atan2(n_[1], n_[0])
        out = []
        for k in range(1, 6):
            f = k / 6
            a = th - math.pi * f if not start else th - math.pi - math.pi * f
            out.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
        return out

    poly = [tuple(q) for q in left]
    poly += cap(p[-1], nrm[-1], w[-1] / 2, False)
    poly += [tuple(q) for q in right[::-1]]
    poly += cap(p[0], nrm[0], w[0] / 2, True)
    return poly


def ik(h, f, l1, l2, sign):
    dx, dy = f[0] - h[0], f[1] - h[1]
    d = clamp(math.hypot(dx, dy), 1e-3, l1 + l2 - 1e-3)
    base = math.atan2(dy, dx)
    a = math.acos(clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1))
    k = (h[0] + l1 * math.cos(base + sign * a), h[1] + l1 * math.sin(base + sign * a))
    foot = (h[0] + d * math.cos(base), h[1] + d * math.sin(base))
    return k, foot


# ---------------------------------------------------------------- raster helpers
def shift(m, dx, dy):
    """out[y, x] = m[y - dy, x - dx]; False outside."""
    out = np.zeros_like(m)
    h, w = m.shape
    ys, yd = (slice(0, h - dy), slice(dy, h)) if dy >= 0 else (slice(-dy, h), slice(0, h + dy))
    xs, xd = (slice(0, w - dx), slice(dx, w)) if dx >= 0 else (slice(-dx, w), slice(0, w + dx))
    out[yd, xd] = m[ys, xs]
    return out


def dilate(m, r):
    out = m.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if (dx or dy) and dx * dx + dy * dy <= r * r + r:
                out |= shift(m, dx, dy)
    return out


_NOISE = {}


def noise(h, w, seed):
    key = (h, w, seed)
    if key not in _NOISE:
        rng = np.random.default_rng(seed)
        acc = np.zeros((h, w), np.float32)
        for cell, amp in ((40, 0.6), (16, 0.3), (7, 0.1)):
            g = rng.random((h // cell + 3, w // cell + 3)).astype(np.float32)
            im = Image.fromarray(g, "F").resize(((w // cell + 3) * cell, (h // cell + 3) * cell), Image.BICUBIC)
            acc += amp * np.asarray(im)[cell:cell + h, cell:cell + w]
        acc = (acc - acc.min()) / max(1e-6, acc.max() - acc.min())
        _NOISE[key] = acc
    return _NOISE[key]


class Frame:
    def __init__(self, w, h, ax, ay):
        self.w, self.h, self.ax, self.ay = w, h, ax, ay
        self.W, self.H = w * SS, h * SS
        self.c = np.zeros((self.H, self.W, 4), np.float32)  # premultiplied
        self.fx = np.zeros((self.H, self.W, 4), np.float32)
        self.solid = np.zeros((self.H, self.W), bool)
        self.opaque = np.zeros((self.H, self.W), bool)

    def _px(self, pts):
        return [((self.ax + x) * SS, (self.ay + y) * SS) for x, y in pts]

    def _rast(self, pts, pad=3):
        P = self._px(pts)
        xs = [p[0] for p in P]
        ys = [p[1] for p in P]
        x0, x1 = max(0, int(min(xs)) - pad), min(self.W, int(max(xs)) + pad + 1)
        y0, y1 = max(0, int(min(ys)) - pad), min(self.H, int(max(ys)) + pad + 1)
        if x1 <= x0 or y1 <= y0:
            return None
        im = Image.new("L", (x1 - x0, y1 - y0), 0)
        ImageDraw.Draw(im).polygon([(x - x0, y - y0) for x, y in P], fill=255)
        return np.asarray(im) > 127, (y0, y1, x0, x1), (min(ys), max(ys))

    def part(self, pts, style, rim=1.0, inner=True, alpha=1.0):
        if len(pts) < 3:
            return
        r = self._rast(pts, pad=4)
        if r is None:
            return
        m, (y0, y1, x0, x1), (ymin, ymax) = r
        if not m.any():
            return
        st = STYLES[style]
        g = np.clip((np.arange(y0, y1, dtype=np.float32) - ymin) / max(1.0, ymax - ymin), 0, 1)
        g = (g ** 1.3 * 0.85)[:, None, None]
        col = st["base"] * (1 - g) + st["low"] * g
        col = np.broadcast_to(col, (y1 - y0, x1 - x0, 3)).copy()
        if st["rim"] is not None and rim > 0:
            r1 = m & ~shift(m, 3, 3)
            r2 = m & ~shift(m, 8, 8) & ~r1
            col[r2] = col[r2] * (1 - 0.55 * rim) + st["rim2"] * 0.55 * rim
            col[r1] = col[r1] * (1 - 0.92 * rim) + st["rim"] * 0.92 * rim
        if inner:
            prev = self.solid[y0:y1, x0:x1]
            edge = m & dilate(~m, 2)
            line = edge & prev
            col[line] = INK
        a = m.astype(np.float32)[..., None] * alpha
        sub = self.c[y0:y1, x0:x1]
        sub[..., :3] = col * a + sub[..., :3] * (1 - a)
        sub[..., 3:] = a + sub[..., 3:] * (1 - a)
        self.solid[y0:y1, x0:x1] |= m
        op = self.opaque[y0:y1, x0:x1]
        if style in ("bone", "eye", "hole"):
            op |= m
        else:
            op &= ~m

    def fx_poly(self, pts, color, alpha=1.0, blur=0.0):
        r = self._rast(pts, pad=int(blur * SS * 3) + 3)
        if r is None:
            return
        m, (y0, y1, x0, x1), _ = r
        a = m.astype(np.float32)
        if blur > 0:
            a = np.asarray(Image.fromarray(a * 255).convert("L").filter(ImageFilter.GaussianBlur(blur * SS)),
                           np.float32) / 255
        self._fx_add(a * alpha, color, (y0, y1, x0, x1))

    def _fx_add(self, a, color, box):
        y0, y1, x0, x1 = box
        a = np.clip(a, 0, 1)[..., None]
        col = np.array(color, np.float32) / 255
        sub = self.fx[y0:y1, x0:x1]
        sub[..., :3] = col * a + sub[..., :3] * (1 - a)
        sub[..., 3:] = a + sub[..., 3:] * (1 - a)

    def glow(self, cx, cy, r, color=EYE_GLOW, strength=1.0):
        if strength <= 0.01:
            return
        R = r * 3.2
        x0, x1 = max(0, int((self.ax + cx - R) * SS)), min(self.W, int((self.ax + cx + R) * SS) + 1)
        y0, y1 = max(0, int((self.ay + cy - R) * SS)), min(self.H, int((self.ay + cy + R) * SS) + 1)
        if x1 <= x0 or y1 <= y0:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
        d2 = ((xx / SS - self.ax - cx) ** 2 + (yy / SS - self.ay - cy) ** 2) / (r * r)
        a = np.exp(-d2 * 1.4) * 0.85 * strength
        self._fx_add(a, color, (y0, y1, x0, x1))

    def sparkle(self, cx, cy, R, alpha=1.0, ang=0.0, color=(236, 250, 255)):
        if R < 0.3 or alpha <= 0.01:
            return
        pts = []
        for k in range(8):
            rr = R if k % 2 == 0 else R * 0.16
            a = math.radians(ang + 45 * k)
            pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
        self.glow(cx, cy, R * 0.45, color, 0.8 * alpha)
        self.fx_poly(pts, color, alpha)

    def finish(self, flash=0.0, dissolve=None, seed=1, fade=1.0, fx_fade=1.0):
        out = self.c
        a_scale = np.where(self.opaque, 1.0, BODY_ALPHA).astype(np.float32)
        out = out * a_scale[..., None]
        ring = dilate(self.solid, SS) & ~self.solid
        out[ring] = np.concatenate([INK * 0.97, [0.97]])
        if flash > 0:
            out[..., :3] = out[..., :3] + (out[..., 3:] - out[..., :3]) * flash
        if dissolve is not None and dissolve > 0:
            n = noise(self.H, self.W, seed)
            rows = np.nonzero(self.solid.any(1))[0]
            y0, y1 = (rows[0], rows[-1]) if len(rows) else (0, self.H)
            vert = np.clip((np.arange(self.H, dtype=np.float32) - y0) / max(1, y1 - y0), 0, 1)[:, None]
            eff = n * 0.68 + vert * 0.32
            thr = dissolve * 1.1 - 0.08
            mult = np.clip((eff - thr) / 0.05, 0, 1)
            edge = np.clip(1 - np.abs(eff - thr) / 0.035, 0, 1) * (mult > 0)
            out = out * mult[..., None]
            ec = np.array([150, 112, 240], np.float32) / 255
            out[..., :3] += ec * (edge * out[..., 3] * 0.8)[..., None]
        out = out * fade
        fx = self.fx * fx_fade
        out = fx + out * (1 - fx[..., 3:])
        return downscale(out, self.w, self.h)


def downscale(prem, w, h):
    ch = [np.asarray(Image.fromarray(np.ascontiguousarray(prem[..., i], dtype=np.float32), "F").resize((w, h), Image.LANCZOS))
          for i in range(4)]
    p = np.clip(np.stack(ch, -1), 0, 1)
    a = p[..., 3:]
    rgb = np.where(a > 1e-4, p[..., :3] / np.maximum(a, 1e-4), 0)
    out = np.concatenate([np.clip(rgb, 0, 1), a], -1)
    out[a[..., 0] < 1.5 / 255] = 0
    return (out * 255 + 0.5).astype(np.uint8)


# ---------------------------------------------------------------- crawler
CR_FRAME = (136, 96)
CR_ANCHOR = (68, 88)
CR_HIPS = [(-24, -10), (-7, -10), (10, -10)]
CR_FEET = [-36, 1, 21]
CR_L1, CR_L2 = 9.0, 13.0
CR_SIGN = [1, -1, -1]  # knee bend direction per leg (rear leg bends back)


def crawler_pose(**kw):
    P = dict(x=0.0, y=0.0, rot=0.0, pivot=(0.0, -14.0), sx=1.0, sy=1.0, flip=False, breath=[0.0] * 5,
             feet=None, feet_local=None, ant=[(50, -34), (62, -40)], tail=0.0, tail_ph=0.0, eye=1.0,
             spikes=True, flash=0.0, dissolve=None, wisps=None, stars=None, fx_fade=1.0)
    P.update(kw)
    if P["feet"] is None and P["feet_local"] is None:
        P["feet"] = [(CR_FEET[i] + (4 if s else 0), 0.0) for s in (0, 1) for i in range(3)]
    return P


def draw_crawler(F, P):
    def X(pts):
        out = []
        for x, y in pts:
            x, y = x * P["sx"], y * P["sy"]
            if P["flip"]:
                y = -y - 33
            out.append((x, y))
        out = rot_pts(out, P["rot"], P["pivot"]) if P["rot"] else out
        return [(x + P["x"], y + P["y"]) for x, y in out]

    def Xinv(pt):
        x, y = pt[0] - P["x"], pt[1] - P["y"]
        if P["rot"]:
            (x, y), = rot_pts([(x, y)], -P["rot"], P["pivot"])
        if P["flip"]:
            y = -y - 33
        return (x / P["sx"], y / P["sy"])

    def legs(far):
        for i in range(3):
            hx, hy = CR_HIPS[i]
            if far:
                hx, hy = hx + 4, hy - 1
            k = i + (3 if far else 0)
            foot = P["feet_local"][k] if P["feet_local"] is not None else Xinv(P["feet"][k])
            knee, foot = ik((hx, hy), foot, CR_L1, CR_L2, CR_SIGN[i])
            st = "far" if far else "body"
            F.part(X(tapered([(hx, hy), knee], 3.6, 2.8)), st, rim=0.8)
            F.part(X(tapered([knee, ((knee[0] + foot[0]) / 2 + 0.6, (knee[1] + foot[1]) / 2), foot], 2.8, 0.9)), st,
                   rim=0.8)

    def antenna(base, ang, curl, st, length=17.0):
        pts = [base]
        n = 8
        x, y = base
        for k in range(1, n + 1):
            th = math.radians(ang + curl * (k / n) ** 1.6)
            x += length / n * math.cos(th)
            y -= length / n * math.sin(th)
            pts.append((x, y))
        F.part(X(tapered(pts, 1.9, 0.8)), st, rim=0.7)
        return X([pts[-1]])[0]

    # far side
    tip_far = antenna((34.5, -24.5), P["ant"][1][0], P["ant"][1][1], "far", 15.0)
    legs(True)
    # tail wisps
    for j, (base_a, ln) in enumerate(((28, 16), (6, 13))):
        pts = []
        x, y = -40.0, -13.0 + j * 2
        for k in range(9):
            f = k / 8
            th = math.radians(base_a + 22 * P["tail"] * f * math.sin(P["tail_ph"] - f * 2.2 + j))
            pts.append((x, y))
            x -= ln / 8 * math.cos(th)
            y -= ln / 8 * math.sin(th)
        F.part(X(tapered(pts, 3.4, 0.3)), "body" if j == 0 else "far", rim=0.8)
    # belly
    F.part(X(ellipse(-4, -11, 42, 4.8)), "far", rim=0.4)
    # plates, tail -> head
    cxs = [-34, -21, -7, 7, 19]
    rxs = [10.5, 12.5, 13.5, 13.0, 11.5]
    rys = [11.0, 17.0, 21.0, 20.0, 15.0]
    tilts = [20, 10, 1, -7, -14]
    for i in range(5):
        cx, rx = cxs[i], rxs[i]
        ry = rys[i] * (1 + 0.045 * P["breath"][i])
        if P["spikes"] and i in (1, 2, 3):
            top = rot_pts([(cx, -11 - ry)], tilts[i], (cx, -11))[0]
            sp = [(top[0] + 2, top[1] + 2.5), (top[0] - 1.5, top[1] - 2.5), (top[0] - 5.5, top[1] - 4.5)]
            F.part(X(tapered(sp, 3.8, 0.3)), "body", rim=0.9)
        dome = ellipse(cx, -11, rx, ry, a0=math.pi, a1=2 * math.pi, n=24)
        dome += [(cx + rx * 0.92, -8.5), (cx - rx * 0.92, -8.5)]
        F.part(X(rot_pts(dome, tilts[i], (cx, -11))), "body")
    # head
    F.part(X(ellipse(29, -15, 9, 8.5)), "body")
    tip_near = antenna((36.5, -23.5), P["ant"][0][0], P["ant"][0][1], "body")
    # mask
    if not P["flip"]:
        F.part(X(tapered(bez((31, -22.5), (28, -27.5), (24, -30), (18.5, -31.5), 8), 3.6, 0.6)), "bone")  # horn
    F.part(X(catmull([(27, -24), (35, -25.5), (41.5, -20.5), (45.5, -12.5), (44, -7.5), (38, -8.5), (32, -9.5),
                      (27, -15)], 6)), "bone")
    F.part(X(tapered([(33.5, -25.2), (34.4, -22.5), (33.6, -20.3)], 1.0, 0.5)), "hole", inner=False)
    F.part(X(ellipse(39, -17, 3.7, 2.3, rot=-18)), "hole", inner=False)
    F.part(X(ellipse(39.6, -17.3, 2.0, 1.25, rot=-18)), "eye", inner=False)
    ex, ey = X([(39.6, -17.3)])[0]
    F.glow(ex, ey, 3.2, strength=P["eye"])
    if P["eye"] > 0.3:
        for (tx, ty), s in ((tip_near, 1.0), (tip_far, 0.6)):
            F.glow(tx, ty, 1.4, (190, 170, 255), 0.6 * s * min(1.0, P["eye"]))
    legs(False)
    if P["stars"] is not None:
        draw_stars(F, P["stars"], (P["x"] + 6, P["y"] - 50), 16, 4.5)
    if P["wisps"]:
        for w in P["wisps"]:
            draw_wisp(F, *w)


def draw_stars(F, t, c, rx, ry, n=3):
    for k in range(n):
        a = 2 * math.pi * (t + k / n)
        depth = (math.sin(a) + 1) / 2  # 1 = front
        x = c[0] + rx * math.cos(a)
        y = c[1] + ry * math.sin(a)
        F.sparkle(x, y, 3.0 + 2.2 * depth, 0.45 + 0.55 * depth, ang=math.degrees(a) * 0.5)


def draw_wisp(F, x, y, age, life, seed, scale=1.0):
    """A curl of ink smoke rising from (x, y); age/life in 0..1."""
    if age < 0 or age > life:
        return
    f = age / life
    rng = np.random.default_rng(seed)
    ph = rng.random() * 6.28
    h = (8 + 22 * ease_out(f)) * scale
    pts = []
    for k in range(10):
        s = k / 9
        pts.append((x + 3.5 * scale * math.sin(ph + s * 3.0 + f * 4) * s, y - h * s))
    w = (6.0 * (1 - f) + 2.5) * scale
    alpha = (1 - f) ** 1.2 * min(1.0, f * 8)
    F.fx_poly(tapered(pts, w, w * 0.35), (40, 30, 80), 0.85 * alpha, blur=0.8)
    F.fx_poly(tapered(pts, w * 0.4, 0.3), (150, 122, 240), 0.6 * alpha, blur=0.35)


def crawler_anims():
    A = {}

    # idle: breathing, antennae sway with a twitch, tail wisps sway
    n = 24
    fr = []
    for i in range(n):
        t = i / n
        tw = math.exp(-((t - 0.62) / 0.05) ** 2)
        fr.append(crawler_pose(
            y=0.7 * math.sin(2 * math.pi * t),
            breath=[math.sin(2 * math.pi * t - k * 0.55) for k in range(5)],
            ant=[(50 + 5 * math.sin(4 * math.pi * t) + 10 * tw, -34 + 9 * math.sin(4 * math.pi * t - 0.9) - 10 * tw),
                 (62 + 4 * math.sin(4 * math.pi * t + 0.7), -40 + 8 * math.sin(4 * math.pi * t - 0.2))],
            tail=1.0, tail_ph=2 * math.pi * t, eye=0.85 + 0.15 * math.sin(2 * math.pi * t)))
    A["idle"] = (fr, 24, True)

    # walk: tripod gait, feet planted while the body glides forward
    n = 12
    fr = []
    stride = 6.0
    for i in range(n):
        t = i / n
        feet = []
        for far in (0, 1):
            for k in range(3):
                group = (k + far) % 2
                p = (t + 0.5 * group) % 1.0
                base = CR_FEET[k] + (4 if far else 0)
                if p < 0.5:
                    fx_, fy = base + stride * (1 - 4 * p), 0.0
                else:
                    u = (p - 0.5) / 0.5
                    fx_ = base + stride * (-1 + 2 * smooth(u))
                    fy = -5.5 * math.sin(math.pi * u)
                feet.append((fx_, fy))
        fr.append(crawler_pose(
            y=-0.5 + 0.8 * math.cos(4 * math.pi * t), rot=1.0 * math.sin(4 * math.pi * t - 0.6), feet=feet,
            breath=[0.4 * math.sin(4 * math.pi * t - k * 0.8) for k in range(5)],
            ant=[(44 + 6 * math.sin(4 * math.pi * t - 1.2), -30 + 9 * math.sin(4 * math.pi * t - 2.2)),
                 (56 + 5 * math.sin(4 * math.pi * t - 0.6), -36 + 8 * math.sin(4 * math.pi * t - 1.6))],
            tail=1.3, tail_ph=4 * math.pi * t + 1.0, eye=1.0))
    A["walk"] = (fr, 30, True)

    # hurt: recoil back, nose up, white flash
    n = 6
    fr = []
    for i in range(n):
        tt = i / 30
        f = pulse(tt, 0.045)
        fr.append(crawler_pose(
            x=-6 * f, rot=9 * f, sy=1 - 0.1 * f, sx=1 + 0.05 * f,
            ant=[(50 + 30 * f, -34 + 30 * f), (62 + 26 * f, -40 + 28 * f)],
            breath=[0.6 * f] * 5, tail=1.5, tail_ph=1.5 + 10 * tt, eye=1 + 0.6 * f,
            flash=[0.9, 0.55, 0.15, 0, 0, 0][i]))
    A["hurt"] = (fr, 30, False)

    # broken: flipped on its back, rocking, legs wiggling, stars
    n = 20
    fr = []
    for i in range(n):
        t = i / n
        feet = []
        for far in (0, 1):
            for k in range(3):
                hx = CR_HIPS[k][0] + (4 if far else 0)
                ph = k * 1.3 + far * 2.1
                feet.append((hx + [-6, 1, 7][k] + 3.5 * math.sin(2 * math.pi * 3 * t + ph),
                             6.0 - 4 * math.sin(2 * math.pi * 2 * t + ph * 0.7)))
        fr.append(crawler_pose(
            flip=True, spikes=False, pivot=(0.0, 0.0), rot=7 * math.sin(2 * math.pi * t), x=-1.5 * math.sin(2 * math.pi * t),
            feet_local=feet, eye=0.55 + 0.25 * math.sin(2 * math.pi * 4 * t) ** 2,
            ant=[(-10 + 14 * math.sin(2 * math.pi * 2 * t), 30), (-2 + 12 * math.sin(2 * math.pi * 2 * t + 1), 25)],
            tail=0.8, tail_ph=2 * math.pi * t, stars=t))
    A["broken"] = (fr, 24, True)

    # dead: collapse, then dissolve into rising ink smoke
    n = 18
    fr = []
    rng = np.random.default_rng(7)
    wisps = [(rng.uniform(-38, 34), rng.uniform(-24, -10), rng.uniform(0.12, 0.55), rng.uniform(0.35, 0.5), int(rng.integers(1e6)),
              rng.uniform(0.8, 1.25)) for _ in range(9)]
    for i in range(n):
        t = i / (n - 1)
        c = ease_out(t / 0.32)
        feet = [((CR_FEET[k] + (4 if far else 0)) * (1 + 0.32 * c) + (k - 1) * 3 * c, 0.0) for far in (0, 1) for k in range(3)]
        wl = [(x, y + 6 * c, t - t0, life, s, sc) for x, y, t0, life, s, sc in wisps]
        fr.append(crawler_pose(
            y=6.5 * c, sy=1 - 0.12 * c, sx=1 + 0.05 * c, feet=feet,
            ant=[(50 - 62 * c, -34 + 44 * c), (62 - 60 * c, -40 + 40 * c)],
            breath=[-c] * 5, tail=1 - c, tail_ph=0.5, eye=max(0.0, (1.6 if t < 0.08 else 1.0) * (1 - t / 0.38)),
            flash=0.6 if i == 0 else (0.25 if i == 1 else 0), dissolve=clamp((t - 0.18) / 0.82), wisps=wl,
            fx_fade=1.0 if t < 0.85 else (1 - t) / 0.15))
    A["dead"] = (fr, 30, False)
    return A


# ---------------------------------------------------------------- flyer
FL_FRAME = (184, 176)
FL_ANCHOR = (92, 84)
FL_L = 58.0
FL_CHORD = 24.0


def flyer_pose(**kw):
    P = dict(x=0.0, y=0.0, rot=0.0, sx=1.0, sy=1.0, e_near=30.0, e_far=30.0, curl_near=0.0, curl_far=0.0,
             chord=1.0, swept=False, tail_ph=0.0, tail_amp=1.0, tail_dir=0.0, leg=0.0, eye=1.0, flare=0.0,
             streak=None, stars=None, flash=0.0, dissolve=None, feathers=None, wisps=None, tatter=0.0, fx_fade=1.0,
             wing_alpha=1.0)
    P.update(kw)
    return P


_RNG_W = np.random.default_rng(11)
TATTER = [(_RNG_W.uniform(0.85, 1.25), _RNG_W.uniform(-1.5, 1.5)) for _ in range(9)]


def wing_local(L, chord, curl, tatter=0.0):
    """Wing polygon in its own frame: u along the wing from the shoulder, v up (leading edge)."""
    pts = []
    for k in range(12):
        u = L * k / 11
        s = u / L
        pts.append((u, 3.5 * (1 - s * s) + 3.2 * math.sin(math.pi * s)))
    pts.append((L + 3.0, -0.5))

    def prof(s):
        return (0.5 + 0.5 * math.sin(math.pi * s)) * (1 - s ** 3) + 0.08

    N = 8
    for k in range(N):
        s = 1 - (k + 0.5) / N
        ln, jit = TATTER[k]
        if tatter > 0 and k % 3 == 1:
            ln *= 1 - 0.6 * tatter
        pts.append((L * s - 2.5 + jit, -chord * prof(s) * ln))
        s2 = 1 - (k + 1) / N
        pts.append((L * s2 + 1.0, -chord * prof(s2) * 0.62))
    pts.append((0, -chord * 0.42))
    out = []
    for u, v in pts:
        a = curl * (u / L) ** 2
        out.append((u * math.cos(a) - v * math.sin(a), u * math.sin(a) + v * math.cos(a)))
    return out


def wing_to_screen(pts, shoulder, D, scale=1.0):
    """D: screen angle the wing points to (0 right, 90 up, 180 left). Leading edge stays on top."""
    mirror = math.cos(math.radians(D)) < 0
    A = math.radians(180 - D if mirror else D)
    c, s = math.cos(A), math.sin(A)
    out = []
    for u, v in pts:
        u, v = u * scale, v * scale
        x = u * c - v * s
        y = -(u * s + v * c)
        out.append((shoulder[0] + (-x if mirror else x), shoulder[1] + y))
    return out


def draw_flyer(F, P):
    def X(pts):
        out = [(x * P["sx"], y * P["sy"]) for x, y in pts]
        out = rot_pts(out, P["rot"]) if P["rot"] else out
        return [(x + P["x"], y + P["y"]) for x, y in out]

    def wing(shoulder_local, D, curl, scale, style):
        sh = X([shoulder_local])[0]
        loc = wing_local(FL_L, FL_CHORD * P["chord"], curl, P["tatter"])
        F.part(wing_to_screen(loc, sh, D, scale), style, alpha=P["wing_alpha"])
        arm = [(u, 2.6 - 0.8 * u / FL_L) for u in np.linspace(0, FL_L * 0.62, 6)]
        a = [(u * math.cos(curl * (u / FL_L) ** 2) - v * math.sin(curl * (u / FL_L) ** 2),
              u * math.sin(curl * (u / FL_L) ** 2) + v * math.cos(curl * (u / FL_L) ** 2)) for u, v in arm]
        F.part(tapered(wing_to_screen(a, sh, D, scale), 5.0 * scale, 2.0 * scale), style, rim=0.9,
               alpha=P["wing_alpha"])

    def dirs():
        if P["swept"]:
            return 180 - P["e_near"] + P["rot"], 180 - P["e_far"] + P["rot"]
        return 180 - P["e_near"] + P["rot"], P["e_far"] + P["rot"]

    d_near, d_far = dirs()
    # far wing and far leg
    wing((1.5, -9.5), d_far, P["curl_far"], 0.84, "far")
    leg_x = [5.5, 0.5]
    for j, lx in enumerate(leg_x):
        if j == 0:
            sw = P["leg"]
            pts = [(lx, 7.5), (lx - 1 + sw * 0.6, 12.5), (lx - 2.5 + sw * 1.4, 16.5)]
            F.part(X(tapered(pts, 2.4, 0.7)), "far", rim=0.6)
    # tail streamers
    for j, (a, ln) in enumerate(((8, 24), (24, 20), (40, 15))):
        pts = []
        x, y = -18.0, 2.0 + j * 1.5
        for k in range(10):
            f = k / 9
            th = math.radians(a + P["tail_dir"] + 20 * P["tail_amp"] * f * math.sin(P["tail_ph"] - f * 2.6 + j * 0.8))
            pts.append((x, y))
            x -= ln / 9 * math.cos(th)
            y += ln / 9 * math.sin(th)
        F.part(X(tapered(pts, 4.2, 0.3)), "far" if j == 1 else "body", rim=0.8)
    # body
    F.part(X(catmull([(16, -9), (6, -12.5), (-6, -10.5), (-16, -5), (-23, 2), (-14, 7.5), (-2, 10.5), (9, 9.5), (16, 4)], 6)),
           "body")
    # collar ruff
    ruff = []
    for k in range(13):
        a = math.radians(-115 + 230 * k / 12)
        r = 12.5 if k % 2 == 0 else 8.0
        sk = 4.0 if k % 2 == 0 else 0.0
        ruff.append((11 - r * math.cos(a) * 0.9 - sk, -3 + r * math.sin(a) * 0.95 - sk * 0.3 * math.sin(a)))
    F.part(X(ruff), "body")
    # mask
    F.part(X(catmull([(10, -12.5), (18, -13.5), (25, -8.5), (32.5, -1.0), (25, 1.2), (18, 4.2), (11, 2.5), (8, -5)], 6)), "bone")
    F.part(X(tapered([(15.2, -12.8), (16.2, -9.5), (15.2, -7.2)], 1.0, 0.5)), "hole", inner=False)
    F.part(X(ellipse(19.2, -5.2, 3.8, 2.5, rot=-14)), "hole", inner=False)
    F.part(X(ellipse(19.8, -5.4, 2.1, 1.35, rot=-14)), "eye", inner=False)
    ex, ey = X([(19.8, -5.4)])[0]
    F.glow(ex, ey, 3.4 + 1.2 * P["flare"], strength=P["eye"] + 0.3 * P["flare"])
    if P["flare"] > 0:
        F.sparkle(ex + 0.5, ey - 0.5, 4 + 10 * P["flare"], min(1.0, P["flare"] * 1.4), ang=8 * P["flare"])
    # near leg
    sw = P["leg"]
    lx = 0.5
    F.part(X(tapered([(lx, 8), (lx - 1 + sw * 0.6, 13.5), (lx - 2.5 + sw * 1.5, 17.5)], 2.6, 0.8)), "body", rim=0.7)
    # near wing on top
    wing((-3.0, -8.0), d_near, P["curl_near"], 1.0, "wing")

    if P["streak"] is not None:
        draw_streaks(F, P)
    if P["stars"] is not None:
        hx, hy = X([(14, -16)])[0]
        draw_stars(F, P["stars"], (hx, hy - 8), 13, 4)
    if P["feathers"]:
        for f in P["feathers"]:
            draw_feather(F, *f)
    if P["wisps"]:
        for w in P["wisps"]:
            draw_wisp(F, *w)


def draw_streaks(F, P):
    t = P["streak"]
    a = math.radians(P["rot"])
    d = (math.cos(a), -math.sin(a))  # nose direction
    pp = (-d[1], d[0])
    ex, ey = rot_pts([(19.8, -5.4)], P["rot"])[0]
    ex, ey = ex + P["x"], ey + P["y"]
    for k, (off, ln) in enumerate(((-16, 26), (-5, 34), (6, 22), (16, 30), (25, 18), (-24, 16))):
        f = (t + k * 0.37) % 1.0
        dist = 14 + 52 * f
        cx = P["x"] - d[0] * dist + pp[0] * off
        cy = P["y"] - d[1] * dist + pp[1] * off
        p0 = (cx + d[0] * ln * 0.5, cy + d[1] * ln * 0.5)
        p1 = (cx - d[0] * ln * 0.5, cy - d[1] * ln * 0.5)
        al = math.sin(math.pi * f) * 0.6
        F.fx_poly(tapered([p0, p1], 1.6, 0.2), (196, 178, 255), al)
    # eye trail
    F.fx_poly(tapered([(ex, ey), (ex - d[0] * 30, ey - d[1] * 30)], 2.4, 0.2), (170, 236, 255), 0.55, blur=0.3)


def draw_feather(F, x, y, ang, ln, alpha):
    if alpha <= 0.02:
        return
    a = math.radians(ang)
    d = (math.cos(a), -math.sin(a))
    pts = [(x - d[0] * ln / 2, y - d[1] * ln / 2), (x, y), (x + d[0] * ln / 2, y + d[1] * ln / 2)]
    F.part(tapered(pts, 3.4, 0.3, prof=lambda s: 0.4 + 0.6 * math.sin(math.pi * min(1, s * 1.15))), "wing", rim=0.9,
           alpha=alpha)


def flap(e_mid, amp, w):
    return e_mid + amp * math.cos(2 * math.pi * w)


def curl_from(e_fn, t, dt=1 / 60, k=0.55, speed=1.0):
    de = (e_fn(t) - e_fn(t - dt)) / dt * speed
    return -k * math.tanh(de / 420)


def flyer_anims():
    A = {}

    # idle: one flap per 12 frames (0.45 s); fast down-stroke; body bobs against the wings
    n, fps = 12, 26.6667
    T = n / fps

    def wp(t):  # warped phase
        return t + 0.09 * (1 - math.cos(2 * math.pi * t))  # fast down-stroke

    def e_idle(ts):
        return flap(34, 40, wp(ts / T))

    fr = []
    for i in range(n):
        ts = i / fps
        t = i / n
        w = wp(t)
        fr.append(flyer_pose(
            y=2.8 * math.cos(2 * math.pi * (w - 0.1)), rot=3 * math.sin(2 * math.pi * w - 0.5),
            e_near=e_idle(ts), e_far=e_idle(ts - 0.012), curl_near=curl_from(e_idle, ts - 0.02),
            curl_far=curl_from(e_idle, ts - 0.03),
            chord=0.86 + 0.14 * math.sin(2 * math.pi * w),
            tail_ph=2 * math.pi * t, leg=1.5 * math.sin(2 * math.pi * w - 1.8),
            eye=0.9 + 0.1 * math.sin(2 * math.pi * t)))
    A["idle"] = (fr, fps, True)

    # telegraph: rears back, wings high, eye flares
    n, fps = 14, 30

    def e_tel(ts):
        return keys(ts / ((n - 1) / fps), [(0, 40), (0.2, 12), (0.62, 84), (1.0, 79)])

    fr = []
    for i in range(n):
        t = i / (n - 1)
        ts = i / fps
        a = smooth(t / 0.7)
        fl = smooth((t - 0.3) / 0.4)
        fr.append(flyer_pose(
            x=-8 * a + 1.5 * math.exp(-((t - 0.1) / 0.08) ** 2), y=-6 * a, rot=24 * a - 4 * math.exp(-((t - 0.12) / 0.1) ** 2),
            sy=1 + 0.05 * a, sx=1 - 0.03 * a,
            e_near=e_tel(ts), e_far=e_tel(ts - 0.015), curl_near=curl_from(e_tel, ts - 0.02, k=0.6),
            curl_far=curl_from(e_tel, ts - 0.03, k=0.6),
            tail_ph=3 + 9 * t, tail_amp=1.2, tail_dir=-14 * a, leg=-3 * a,
            eye=1.0 + 0.4 * fl, flare=fl * (0.9 + 0.1 * math.sin(30 * t))))
    A["telegraph"] = (fr, fps, False)

    # strike: tucked dive, wings swept back, speed streaks
    n, fps = 6, 30
    fr = []
    for i in range(n):
        t = i / n
        fr.append(flyer_pose(
            rot=-28, y=0.6 * math.sin(2 * math.pi * t), swept=True, chord=0.62,
            e_near=14 + 3 * math.sin(2 * math.pi * t), e_far=26 + 3 * math.sin(2 * math.pi * t + 0.8),
            curl_near=0.12 * math.sin(2 * math.pi * t + 1), curl_far=0.12 * math.sin(2 * math.pi * t + 1.8),
            tail_ph=2 * math.pi * 2 * t, tail_amp=0.5, tail_dir=-10, leg=-4, eye=1.25, streak=t))
    A["strike"] = (fr, fps, True)

    # broken: drooped wings, wobble, stars, a weak flutter
    n, fps = 24, 24
    fr = []
    for i in range(n):
        t = i / n
        tw = math.exp(-((t - 0.5) / 0.05) ** 2)
        e1 = -42 + 4 * math.sin(4 * math.pi * t) + 26 * tw
        fr.append(flyer_pose(
            rot=12 * math.sin(2 * math.pi * t), x=3 * math.sin(2 * math.pi * t + 0.6), y=5 + 2 * math.sin(4 * math.pi * t),
            e_near=e1, e_far=e1 - 6, curl_near=0.35 - 0.5 * tw, curl_far=0.3 - 0.4 * tw, chord=0.95,
            tail_ph=2 * math.pi * t, tail_amp=0.7, tail_dir=18, leg=2.5 * math.sin(2 * math.pi * t - 1.2),
            eye=0.45 + 0.2 * math.sin(2 * math.pi * 3 * t) ** 2, stars=t))
    A["broken"] = (fr, fps, True)

    # hurt: recoil, wings flung up, white flash
    n, fps = 6, 30
    fr = []
    for i in range(n):
        tt = i / fps
        f = pulse(tt, 0.045)
        e = 30 + 38 * f
        fr.append(flyer_pose(
            x=-7 * f, y=-3 * f, rot=16 * f, e_near=e, e_far=e - 4, curl_near=-0.5 * f, curl_far=-0.4 * f,
            tail_ph=1 + 12 * tt, tail_amp=1.4, leg=-3 * f, eye=1 + 0.5 * f, flash=[0.9, 0.55, 0.15, 0, 0, 0][i]))
    A["hurt"] = (fr, fps, False)

    # dead: jerk, wings break into feathers, body falls and dissolves
    n, fps = 18, 30
    fr = []
    rng = np.random.default_rng(23)
    feathers = []
    for k in range(13):
        side = 1 if k % 2 else -1
        r = rng.uniform(16, 56)
        ang = math.radians(rng.uniform(20, 70))
        feathers.append(dict(p=(side * r * math.cos(ang) * (0.85 if side > 0 else 1) + (-3 if side < 0 else 1),
                                -8 - r * math.sin(ang)),
                             v=(side * rng.uniform(25, 80), rng.uniform(-70, -5)), rot=rng.uniform(0, 360),
                             spin=rng.uniform(-500, 500), ln=rng.uniform(7, 11), t0=rng.uniform(0.0, 0.12),
                             ph=rng.uniform(0, 6.28)))
    wisps = [(rng.uniform(-14, 18), rng.uniform(-6, 8), rng.uniform(0.25, 0.5), rng.uniform(0.3, 0.45), int(rng.integers(1e6)),
              rng.uniform(0.7, 1.0)) for _ in range(6)]
    for i in range(n):
        t = i / (n - 1)
        ts = t * (n - 1) / fps
        c1 = ease_out(t / 0.2)
        fall = ease_in(clamp((t - 0.12) / 0.88)) ** 0.8
        fy = 46 * fall
        fs = []
        for f in feathers:
            dt = ts - f["t0"]
            if dt < 0:
                continue
            x = f["p"][0] + f["v"][0] * dt + 4 * math.sin(f["ph"] + dt * 14)
            y = f["p"][1] + f["v"][1] * dt + 0.5 * 320 * dt * dt
            fs.append((x, y, f["rot"] + f["spin"] * dt, f["ln"], 1.0))
        wl = [(x, y + fy, t - t0, life, s, sc) for x, y, t0, life, s, sc in wisps]
        e = lerp(48, -70, smooth(t / 0.6))
        fr.append(flyer_pose(
            x=-6 * c1, y=-4 * c1 + fy, rot=26 * c1 - 95 * fall, e_near=e, e_far=e - 10, curl_near=0.4 * c1,
            curl_far=0.3 * c1, chord=1 - 0.45 * smooth(t / 0.5), tatter=smooth(t / 0.3),
            tail_ph=2 + 10 * t, tail_amp=1.2 * (1 - t), leg=-3 * c1, eye=max(0.0, 1.6 * (1 - t / 0.35)),
            flash=0.6 if i == 0 else (0.25 if i == 1 else 0), dissolve=clamp((t - 0.15) / 0.85), feathers=fs,
            wisps=wl, wing_alpha=1 - smooth((t - 0.05) / 0.35) * 0.0, fx_fade=1.0 if t < 0.85 else (1 - t) / 0.15))
    A["dead"] = (fr, fps, False)
    return A


# ---------------------------------------------------------------- output
def render(name, anims, draw, frame, anchor, contact=None):
    fw, fh = frame
    d = OUT / name / "right"
    d.mkdir(parents=True, exist_ok=True)
    man_anims = {}
    for ai, (anim, (poses, fps, loop)) in enumerate(anims.items()):
        imgs = []
        for i, P in enumerate(poses):
            F = Frame(fw, fh, anchor[0], anchor[1])
            draw(F, P)
            img = F.finish(flash=P["flash"], dissolve=P["dissolve"], seed=3 + 17 * ai + (0 if name == "crawler" else 500),
                           fx_fade=P.get("fx_fade", 1.0))
            if not loop and anim == "dead" and i == len(poses) - 1:
                img[:] = 0
            imgs.append(img)
        cols = min(8, len(imgs))
        rows = math.ceil(len(imgs) / cols)
        sheet = np.zeros((rows * fh, cols * fw, 4), np.uint8)
        for i, img in enumerate(imgs):
            r, c = divmod(i, cols)
            sheet[r * fh:(r + 1) * fh, c * fw:(c + 1) * fw] = img
        Image.fromarray(sheet, "RGBA").save(d / f"{anim}.png", optimize=True)
        man_anims[anim] = {"frames": len(imgs), "columns": cols, "fps": round(fps, 4), "loop": loop}
        print(f"  {name}/{anim}: {len(imgs)} frames @ {fps:.2f} fps")
        if contact:
            contact_sheet(imgs, Path(contact) / f"{name}_{anim}.png", anchor)
    m = {"format": 1, "facing": "right", "anims": man_anims, "aliases": {}, "alternate": {}, "sides": ["right"],
         "zones": {}, "sounds": {}, "frame": {"right": [fw, fh]}, "anchor": {"right": list(anchor)}, "scale": SCALE}
    (OUT / name / "manifest.json").write_text(json.dumps(m, indent=1))
    (OUT / name / "manifest.preview.js").write_text(
        f'MANIFESTS=window.MANIFESTS||{{}};MANIFESTS["{name}"]={json.dumps(m)};')


def contact_sheet(imgs, path, anchor, zoom=3):
    path.parent.mkdir(parents=True, exist_ok=True)
    fh, fw = imgs[0].shape[:2]
    cols = min(6, len(imgs))
    rows = math.ceil(len(imgs) / cols)
    bg = Image.new("RGBA", (cols * fw, rows * fh), (40, 50, 72, 255))
    dr = ImageDraw.Draw(bg)
    for i, img in enumerate(imgs):
        r, c = divmod(i, cols)
        x0, y0 = c * fw, r * fh
        dr.rectangle([x0, y0 + anchor[1], x0 + fw - 1, y0 + fh - 1], fill=(26, 30, 44, 255))
        dr.rectangle([x0, y0, x0 + fw - 1, y0 + fh - 1], outline=(70, 80, 100, 255))
        bg.alpha_composite(Image.fromarray(img, "RGBA"), (x0, y0))
        dr.text((x0 + 3, y0 + 2), str(i), fill=(200, 200, 200, 255))
    bg.resize((bg.width * zoom, bg.height * zoom), Image.NEAREST).save(path)


def main():
    contact = None
    if "--contact" in sys.argv:
        contact = sys.argv[sys.argv.index("--contact") + 1]
    only = [a for a in sys.argv[1:] if a in ("crawler", "flyer")]
    if not only or "crawler" in only:
        render("crawler", crawler_anims(), draw_crawler, CR_FRAME, CR_ANCHOR, contact)
    if not only or "flyer" in only:
        render("flyer", flyer_anims(), draw_flyer, FL_FRAME, FL_ANCHOR, contact)


if __name__ == "__main__":
    main()
