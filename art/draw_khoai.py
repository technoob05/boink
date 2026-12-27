import io
import shutil
import sys
from pathlib import Path
from PIL import Image
from playwright.sync_api import sync_playwright

here = Path(__file__).parent
pictures = Path(sys.argv[1]).resolve()
out = here.parent / "clips" / "khoai"
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    pg = b.new_page(viewport={"width": 640, "height": 640})
    pg.goto(f"file://{here.resolve()}/khoai.html?img=file://{pictures}")
    strip = []
    for name, n in pg.evaluate("N").items():
        shutil.rmtree(out / name, ignore_errors=True)
        (out / name).mkdir(parents=True)
        for i in range(n):
            pg.evaluate("a=>show(...a)", [name, i])
            im = Image.open(io.BytesIO(pg.screenshot(type="png", omit_background=True)))
            im.save(out / name / f"{i:03d}.webp", quality=84)
            if i in (4, n // 2, n - 6):
                strip.append(im)
    b.close()
sheet = Image.new("RGB", (300 * 6, 600), "#d9e6ee")
for i, im in enumerate(strip):
    im = im.resize((300, 300))
    sheet.paste(im, (i % 6 * 300, i // 6 * 300), im)
sheet.save(here / "sheet-khoai.png")
