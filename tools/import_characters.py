"""After dropping new sheets into assets/characters: import them without mipmaps, so they stay sharp.
Draw sheets at the size the character appears on screen (about 86 px tall for the hero at 1080p).

    python tools/import_characters.py
"""
import subprocess
from pathlib import Path

GODOT = r"C:\Godot\Godot_v4.3-stable_win64_console.exe"
ROOT = Path(__file__).resolve().parent.parent


def godot_import():
    subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--import"], capture_output=True)


godot_import()
changed = 0
for f in (ROOT / "assets" / "characters").rglob("*.png.import"):
    text = f.read_text()
    if "mipmaps/generate=true" in text:
        f.write_text(text.replace("mipmaps/generate=true", "mipmaps/generate=false"))
        changed += 1
if changed:
    godot_import()
print("character sheets set to no mipmaps:", changed)
