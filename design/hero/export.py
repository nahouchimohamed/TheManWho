"""Builds game-ready character folders from the raw renders of render_anim.gd.

    python export.py hero|boss|shade|villager|hero_title

Writes assets/characters/<name>/:
  manifest.json                frame size, anchor, scale, animations, colour zones
  <side>/<clip>.png            frames in a grid (columns x rows)
  <side>/<clip>_zones.png      same grid; red channel = colour zone id * 40 (0 = none)

The game reads only these files (scripts/view/strip_view.gd), so a new artist's sheets
can replace them as long as they come with a manifest.json in the same format.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

from cel import cel

HERE = Path(__file__).parent
RAW = HERE / "out" / "raw"
ASSETS = HERE.parent.parent / "assets" / "characters"
# raw render -> sheet pixels. The game view is 1280x720 and a 1080p screen shows it 1.5x larger,
# so sheets are drawn at 1.5x the world height: on a 1080p screen every sheet pixel is one screen pixel.
SCREEN_ZOOM = 1.5
SCALE = 0.5
COLUMNS = 8
ZONES = ["jacket", "trim", "pants", "boots", "glove", "hair"]
ZONE_BITS = {"jacket": (1, 0, 0), "trim": (0, 1, 0), "pants": (0, 0, 1), "boots": (1, 1, 0), "glove": (0, 1, 1), "hair": (1, 0, 1)}
LUM = np.array([0.299, 0.587, 0.114])

# Per character: palette (zone -> colour), world height in game pixels, look tweaks.
PROFILES = {
    "hero": {"height": 92.0, "palette": {}},
    "boss": {"height": 104.0, "palette": {"jacket": (118, 116, 122), "trim": (150, 28, 26), "pants": (58, 57, 64),
                                          "boots": (40, 39, 44), "glove": (40, 39, 44), "hair": (232, 232, 236)}},
    "shade": {"height": 84.0, "palette": {}, "shade": True},
    "villager": {"height": 84.0, "palette": {"jacket": (128, 92, 60), "trim": (205, 184, 140), "pants": (164, 140, 104),
                                             "boots": (76, 58, 42), "glove": (236, 190, 160), "hair": (58, 40, 28)}},
    # Title key art (seated by the campfire): drawn much larger than the game sprites, and
    # with a clear margin around each frame so the title's light shader can sample edges.
    "hero_title": {"height": 496.0, "palette": {}, "pad": 14},
}
# Which game animation uses which drawn one, and moves that alternate on each play.
ALIASES = {"hero": {}, "boss": {}, "shade": {}, "villager": {}}
ALTERNATE = {}
FLASH = {"hurt": 2}
# Clips seen in close-up are exported with more pixels.
HIRES = {"hero": {"drain": 1.9, "transform": 1.9}}
# Sound effects on frames (names from scripts/sfx.gd).
# How a character is lit in game (see palette_zones.gdshader): his dark clothes would
# otherwise vanish into the night.
LIGHT = {"hero": {"rim": [0.62, 0.74, 1.0, 0.4], "rim_width": 2.5, "dir": [-0.55, -0.85], "lift": [0.02, 0.025, 0.05], "gain": 1.0}}

SOUNDS = {"hero": {"sp_run": [[0, "footstep"], [8, "footstep"]], "kd_run": [[0, "footstep"], [8, "footstep"]], "dg_run": [[0, "footstep"], [8, "footstep"]], "bw_run": [[0, "footstep"], [8, "footstep"]], "ch_run": [[0, "footstep"], [8, "footstep"]], "run": [[0, "footstep"], [8, "footstep"]], "walk": [[0, "footstep"], [12, "footstep"]], "dead": [[13, "land"]]},
          "boss": {"walk": [[0, "footstep"], [12, "footstep"]], "dead": [[13, "land"]]},
          "shade": {}, "villager": {"dead": [[13, "land"]]}}  # first frames drawn bright, as a hit flash


def raw_frames(path, cell, count):
    w, h = cell
    data = np.fromfile(path, np.uint8).reshape(h, w * count, 4)
    return [data[:, i * w:(i + 1) * w] for i in range(count)]


def rim_light(img, strength=0.5, colour=(150, 186, 238)):
    """Moonlight on the upper back edges, so a dark outfit still reads against a night scene."""
    px = np.array(img)
    solid = px[..., 3] > 140
    lit = np.zeros_like(solid)
    for dx, dy in ((-1, -1), (0, -2)):
        shifted = np.zeros_like(solid)
        shifted[max(0, dy * -1):, max(0, -dx):] = solid[:solid.shape[0] - max(0, -dy), :solid.shape[1] - max(0, -dx)] if dx <= 0 else 0
        lit |= solid & ~shifted
    rgb = px[..., :3].astype(float)
    rgb[lit] = rgb[lit] * (1 - strength) + np.array(colour) * strength
    px[..., :3] = rgb.astype(np.uint8)
    return Image.fromarray(px)


def finish(raw, raw_ids, size):
    """Cel-shades and outlines the body; effects (pixels the body-only render lacks) stay soft."""
    body_mask = Image.fromarray(((raw_ids[..., 3] > 0) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))
    body_raw = raw.copy()
    fx_raw = raw.copy()
    inside = np.array(body_mask) > 0
    body_raw[~inside] = 0
    fx_raw[inside] = 0
    shrink = lambda a: Image.frombytes("RGBa", a.shape[1::-1], a.tobytes()).resize(size, Image.LANCZOS).convert("RGBA")
    body, fx = shrink(body_raw), shrink(fx_raw)
    solid = body.getchannel("A").point(lambda a: 255 if a > 140 else 0)
    line = Image.new("RGBA", body.size, (9, 8, 12, 0))
    line.putalpha(solid.filter(ImageFilter.MaxFilter(3)))
    body = body.filter(ImageFilter.UnsharpMask(radius=1.2, percent=70, threshold=2))
    line.alpha_composite(rim_light(cel(body), strength=0.4))
    line.alpha_composite(fx)
    return np.array(line)


def zone_ids(raw, size):
    small = np.array(Image.fromarray(raw).resize(size, Image.NEAREST))
    ids = np.zeros(small.shape[:2], np.uint8)
    bits = small[..., :3] > 80
    for i, z in enumerate(ZONES):
        ids[(small[..., 3] > 0) & np.all(bits == np.array(ZONE_BITS[z], bool), axis=2)] = i + 1
    return ids


def main(name):
    global SCALE
    profile = PROFILES[name]
    meta = json.loads((RAW / f"{name}_meta.json").read_text())
    zoom = meta.get("zoom", 0.4)
    SCALE = profile["height"] * SCREEN_ZOOM / (667 * zoom)
    cell, foot = meta["cell"], meta["foot"]
    size = (round(cell[0] * SCALE), round(cell[1] * SCALE))
    frames, zones = {}, {}
    for side in meta["sides"]:
        for clip, spec in meta["clips"].items():
            raw_ids = raw_frames(RAW / f"id_{name}_{side}_{clip}.bin", cell, spec["frames"])
            big = HIRES.get(name, {}).get(clip, 1.0)
            csize = (round(size[0] * big), round(size[1] * big))
            pics = [finish(f, z, csize) for f, z in zip(raw_frames(RAW / f"{name}_{side}_{clip}.bin", cell, spec["frames"]), raw_ids)]
            ids = [zone_ids(f, csize) for f in raw_ids]
            for k in range(min(FLASH.get(clip, 0), len(pics))):
                pics[k][..., :3] = (pics[k][..., :3] * 0.35 + 255 * 0.65).astype(np.uint8)
            if side == "left":  # drawn facing right with the other side's details; mirror it
                pics = [p[:, ::-1].copy() for p in pics]
                ids = [z[:, ::-1].copy() for z in ids]
            frames[side, clip], zones[side, clip] = pics, ids

    # Reference colour of each zone, measured on the hero's idle, so palettes and recolours are relative to it.
    hero_ref = ASSETS / "hero" / "manifest.json"
    if name == "hero":
        pics, ids = frames["right", "idle"], zones["right", "idle"]
        allp, alli = np.concatenate(pics), np.concatenate(ids)
        ref = {}
        for i, z in enumerate(ZONES):
            m = (alli == i + 1) & (allp[..., 3] > 200) & ((allp[..., :3] @ LUM) > 12)
            col = np.median(allp[m][:, :3], axis=0) if m.any() else np.array([40, 40, 46])
            ref[z] = [int(c) for c in col]
    else:
        ref = {z: v["color"] for z, v in json.loads(hero_ref.read_text())["zones"].items()}

    for key in frames:
        for pic, ids in zip(frames[key], zones[key]):
            lum = pic[..., :3] @ LUM
            for i, z in enumerate(ZONES):
                target = profile["palette"].get(z)
                if target is None:
                    continue
                m = (ids == i + 1) & (pic[..., 3] > 0) & (lum > 14)
                k = lum[m] / max(float(np.dot(ref[z], LUM)), 1.0)
                pic[m, :3] = np.clip(np.outer(k, target), 0, 255).astype(np.uint8)
            if profile.get("shade"):
                a = pic[..., 3].astype(float) / 255
                edge = np.array(Image.fromarray(pic[..., 3]).filter(ImageFilter.MinFilter(5))) < 128
                body = np.array([22, 16, 40], float) + (lum[..., None] / 255) * np.array([30, 22, 60])
                body[edge & (a > 0)] = [118, 92, 196]
                pic[..., :3] = np.clip(body, 0, 255).astype(np.uint8)
                pic[..., 3] = (a * 225).astype(np.uint8)
                ids[:] = 0

    out = ASSETS / name
    out.mkdir(parents=True, exist_ok=True)
    manifest = {"format": 1, "facing": "right", "anims": {}, "aliases": ALIASES.get(name, {}), "alternate": ALTERNATE.get(name, {}),
                "sides": meta["sides"], "zones": {}, "sounds": SOUNDS.get(name, {})}
    base_scale = round(profile["height"] / (667 * zoom * SCALE), 4)
    pad = profile.get("pad", 2)
    for side in meta["sides"]:
        (out / side).mkdir(exist_ok=True)
        for clip, spec in meta["clips"].items():
            # Each clip is cropped to its own content, so long weapons cost nothing elsewhere.
            pics, ids = frames[side, clip], zones[side, clip]
            big = HIRES.get(name, {}).get(clip, 1.0)
            fh, fw = pics[0].shape[:2]
            box = None
            for p in pics:
                ys, xs = np.nonzero(p[..., 3] > 8)
                if len(xs):
                    b = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
                    box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
            x0, y0, x1, y1 = (max(0, box[0] - pad), max(0, box[1] - pad), min(fw, box[2] + pad), min(fh, box[3] + pad))
            ax = foot[0] * SCALE * big if side == "right" else fw - foot[0] * SCALE * big
            frame = [int(x1 - x0), int(y1 - y0)]
            anchor = [round(float(ax - x0), 1), round(float(foot[1] * SCALE * big - y0), 1)]
            n, cols = len(pics), min(COLUMNS, len(pics))
            rows = -(-n // cols)
            w, h = x1 - x0, y1 - y0
            sheet = np.zeros((rows * h, cols * w, 4), np.uint8)
            zsheet = np.zeros((rows * h, cols * w), np.uint8)
            for k, (p, z) in enumerate(zip(pics, ids)):
                r, c = divmod(k, cols)
                sheet[r * h:(r + 1) * h, c * w:(c + 1) * w] = p[y0:y1, x0:x1]
                zsheet[r * h:(r + 1) * h, c * w:(c + 1) * w] = z[y0:y1, x0:x1] * 40
            Image.fromarray(sheet).save(out / side / f"{clip}.png", optimize=True)
            Image.fromarray(zsheet).save(out / side / f"{clip}_zones.png", optimize=True)
            anim = manifest["anims"].setdefault(clip, {"frames": n, "columns": cols, "fps": spec["fps"], "loop": spec["loop"], "frame": {}, "anchor": {}})
            anim["frame"][side] = frame
            anim["anchor"][side] = anchor
            if big != 1.0:
                anim["scale"] = round(base_scale / big, 4)
        # The character-wide size is the idle one; clips override it.
        first = manifest["anims"].get("idle") or next(iter(manifest["anims"].values()))
        manifest.setdefault("frame", {})[side] = first["frame"][side]
        manifest.setdefault("anchor", {})[side] = first["anchor"][side]
    manifest["scale"] = round(profile["height"] / (667 * zoom * SCALE), 4)
    for i, z in enumerate(ZONES):
        col = profile["palette"].get(z, ref[z])
        manifest["zones"][z] = {"id": i + 1, "color": [int(c) for c in col], "ref": ref[z] if name == "hero" else [int(c) for c in col]}
    if name in LIGHT:
        manifest["light"] = LIGHT[name]
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1))
    # The preview page opens from disk, where browsers block reading JSON: give it a script copy.
    (out / "manifest.preview.js").write_text("MANIFESTS=window.MANIFESTS||{};MANIFESTS[%s]=%s;" % (json.dumps(name), json.dumps(manifest)))
    print("exported", name, manifest["frame"], manifest["anchor"])


if __name__ == "__main__":
    main(sys.argv[1])
