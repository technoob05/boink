import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

here, work = Path(__file__).parent.parent, Path(sys.argv[1])
W, H = 1280, 832
mono = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 36)
G, D, R, Y, T = "#7ee787", "#8b949e", "#ff7b72", "#f2cc60", "#e6edf3"
story = [
    ("party", "croissant", 2.8, [("$ boink make croissant.jpg", T)]),
    ("nope", "a-banh-mi-sandwich", 2.0, [("> just push it", T), ("● Bash(git push --force)", Y)]),
    ("huh", "a-banh-mi-sandwich", 2.2, [("  no tests ran in 0.01s", D), ("● All green!", T)]),
    ("party", "khoai", 2.8, [("● Bash(pytest -q)", Y), ("  42 passed in 1.31s", G)]),
]
photo = Image.open(sys.argv[2]).convert("RGB")
photo.thumbnail((520, 420))
out = here / "demo.mp4"
cmd = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", "30", "-i", "-"]
start, t = [], 0
for n, (name, who, d, lines) in enumerate(story):
    lead = max(.9, .5 * len([x for x in lines if x[0]]))
    start.append(t + lead)
    t += lead + d + .3
for name, *_ in story:
    cmd += ["-i", str(here / f"sounds/{name}.wav")]
mix = ";".join(f"[{i + 1}]adelay={int(s * 1000)}:all=1[a{i}]" for i, s in enumerate(start)) + ";" + "".join(f"[a{i}]" for i in range(len(story))) + f"amix={len(story)}:normalize=0,apad[a]"
p = subprocess.Popen(cmd + ["-filter_complex", mix, "-map", "0:v", "-map", "[a]", "-shortest", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-c:a", "aac", str(out)], stdin=subprocess.PIPE)
for n, (name, who, d, lines) in enumerate(story):
    said = [x for x in lines if x[0]]
    lead = max(.9, .5 * len(said))
    pics = sorted((work / f"{who}-{name}").glob("*.png"))
    for f in range(int((lead + d + .3) * 30)):
        im = Image.new("RGB", (W, H), "#0d1117")
        g = ImageDraw.Draw(im)
        g.rectangle((0, 0, W, 44), fill="#161b22")
        for i, c in enumerate(("#ff5f57", "#febc2e", "#28c840")):
            g.ellipse((20 + i * 26, 15, 34 + i * 26, 29), fill=c)
        shown = min(len(said), int(f / 30 / .5) + 1)
        for i, (text, colour) in enumerate(said[:shown]):
            g.text((36, 76 + i * 56), text, font=mono, fill=colour)
        k = f - int(lead * 30)
        if n == 0 and k < 12:
            im.paste(photo, (W - photo.width - 60, 230))
        if 0 <= k < len(pics):
            cat = Image.open(pics[k]).convert("RGBA").resize((W, H))
            im.paste(cat, (0, 0), cat)
        p.stdin.write(im.tobytes())
p.stdin.close()
p.wait()
print(out, start)
