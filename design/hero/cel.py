"""Flat cel shading: removes the soft airbrushed gradients of the source art."""
import numpy as np
from PIL import Image, ImageFilter

EDGES = [13, 27, 45, 70, 110, 160, 215]  # brightness bands
TONES = np.array([8, 21, 34, 55, 88, 134, 188, 236], float)


def cel(img):
    rgb = np.array(img.convert("RGB"), float)
    light = rgb @ np.array([0.299, 0.587, 0.114])
    tone = TONES[np.searchsorted(EDGES, light)]
    flat = rgb * (tone / np.maximum(light, 1))[..., None]
    # Skin keeps its smooth shading: banding it makes faces blotchy.
    skin = (rgb[..., 0] > rgb[..., 2] + 25) & (rgb[..., 0] > 110)
    flat[skin] = rgb[skin]
    flat = np.clip(flat, 0, 255).astype(np.uint8)
    out = Image.fromarray(flat).convert("RGBA")
    out.putalpha(img.getchannel("A"))
    return out
