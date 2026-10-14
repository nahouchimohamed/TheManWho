"""Contact sheet of exported frames for review: python contact.py name side clip:frame,frame ... out.png"""
import json
import sys
from pathlib import Path
from PIL import Image

ASSETS = Path(__file__).parent.parent.parent / "assets" / "characters"
name, side, *specs, out = sys.argv[1:]
m = json.loads((ASSETS / name / "manifest.json").read_text())
w, h = 0, 0
tiles = []
for spec in specs:
    clip, frames = spec.split(":")
    a = m["anims"][clip]
    sheet = Image.open(ASSETS / name / side / f"{clip}.png").convert("RGBA")
    cw, ch = a.get("frame", m["frame"])[side]
    ax, ay = a.get("anchor", m["anchor"])[side]
    for f in (range(a["frames"]) if frames == "all" else map(int, frames.split(","))):
        r, c = divmod(f, a["columns"])
        tile = sheet.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
        k = a.get("scale", m["scale"]) / m["scale"]
        if k != 1:
            tile = tile.resize((round(cw * k), round(ch * k)))
        tiles.append((tile, round(ax * k), round(ay * k)))
left = max(t[1] for t in tiles)
up = max(t[2] for t in tiles)
w = left + max(t[0].width - t[1] for t in tiles)
h = up + max(t[0].height - t[2] for t in tiles)
placed = []
for tile, ax, ay in tiles:  # line the feet up
    cell = Image.new("RGBA", (w, h))
    cell.alpha_composite(tile, (left - ax, up - ay))
    placed.append(cell)
tiles = placed
cols = min(6, len(tiles))
rows = -(-len(tiles) // cols)
img = Image.new("RGBA", (cols * w, rows * h), (128, 146, 168, 255))
for i, t in enumerate(tiles):
    img.alpha_composite(t, ((i % cols) * w, (i // cols) * h))
img.save(out)
