"""Turns a clip into the looping menu video (assets/video/title.ogv, 1920x1080, silent).

    python tools/make_title_video.py <clip> [fade_seconds]

The last second is cross-faded into the first, so the loop has no visible jump.
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "video" / "title.ogv"

clip = sys.argv[1]
fade = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
length = float(subprocess.check_output(
    ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", clip], text=True))
if length <= fade * 2:
    sys.exit(f"clip is {length:.1f}s; it must be longer than {fade * 2:.1f}s")

graph = (
    "[0:v]scale=1920:1080:force_original_aspect_ratio=increase:flags=lanczos,crop=1920:1080,"
    "fps=30,format=yuv420p,split[a][b];"
    f"[a]trim=start={fade},setpts=PTS-STARTPTS[body];"
    f"[b]trim=end={fade},setpts=PTS-STARTPTS[head];"
    f"[body][head]xfade=transition=fade:duration={fade}:offset={length - fade * 2:.3f}[v]"
)
OUT.parent.mkdir(parents=True, exist_ok=True)
subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", clip, "-filter_complex", graph, "-map", "[v]",
                "-an", "-c:v", "libtheora", "-q:v", "8", str(OUT)], check=True)
print(f"wrote {OUT} ({length - fade:.1f}s loop, {OUT.stat().st_size / 1e6:.1f} MB)")
