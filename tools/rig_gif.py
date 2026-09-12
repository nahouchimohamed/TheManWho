"""Turn capture_rig.gd frames into one GIF per clip plus a contact sheet."""
import sys, re
from pathlib import Path
from PIL import Image

src = Path(sys.argv[1])
clips = {}
for f in sorted(src.glob("*_[0-9][0-9][0-9].png")):
    m = re.match(r"(.+)_(\d{3})\.png", f.name)
    clips.setdefault(m.group(1), []).append(f)
sheet_rows = []
for name, files in clips.items():
    frames = [Image.open(f).convert("RGB").crop((20, 40, 660, 420)) for f in files]
    frames[0].save(src / f"{name}.gif", save_all=True, append_images=frames[1:], duration=33, loop=0)
    picks = [frames[int(i * (len(frames) - 1) / 5)] for i in range(6)]
    w, h = picks[0].size
    row = Image.new("RGB", (w * 6 // 2, h // 2))
    for i, im in enumerate(picks):
        row.paste(im.resize((w // 2, h // 2)), (i * w // 2, 0))
    sheet_rows.append((name, row))
W = sheet_rows[0][1].width
H = sum(r.height for _, r in sheet_rows)
sheet = Image.new("RGB", (W, H))
y = 0
for _, r in sheet_rows:
    sheet.paste(r, (0, y)); y += r.height
sheet.save(src / "contact_sheet.png")
print("gifs:", ", ".join(clips))
