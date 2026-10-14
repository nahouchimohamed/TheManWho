"""Key-art portraits for menus: dark clothing flattened like the sprites, skin and face kept smooth."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
from cel import EDGES, TONES

HERE = Path(__file__).parent
OUT = HERE.parent.parent / "assets" / "characters" / "hero"
for src, dst in (("front", "portrait_front"), ("side_right", "portrait_side")):
    img = Image.open(HERE / "out" / f"{src}.png").convert("RGBA")
    smooth = np.array(img.convert("RGB").filter(ImageFilter.MedianFilter(3)), float)
    light = smooth @ np.array([0.299, 0.587, 0.114])
    flat = TONES[np.searchsorted(EDGES, light)]
    flat_rgb = smooth * (flat / np.maximum(light, 1))[..., None]
    skin = (smooth[..., 0] > smooth[..., 2] + 25) & (smooth[..., 0] > 110)
    k = np.clip((light - 70) / 60, 0, 1)[..., None]  # bright areas keep their smooth shading
    k[skin] = 1
    rgb = np.clip(flat_rgb * (1 - k) + smooth * k, 0, 255).astype(np.uint8)
    out = Image.fromarray(rgb).convert("RGBA")
    out.putalpha(img.getchannel("A"))
    out.save(OUT / f"{dst}.png")
print("key art written")
