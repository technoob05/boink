import io, json, shutil
from pathlib import Path
from PIL import Image
from playwright.sync_api import sync_playwright

here = Path(__file__).parent
out = here.parent / "clips" / "cat"
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    pg = b.new_page(viewport={"width": 640, "height": 640})
    pg.goto(f"file://{here}/cat.html")
    names = pg.evaluate("N")
    strip = []
    for name, n in names.items():
        shutil.rmtree(out / name, ignore_errors=True)
        (out / name).mkdir(parents=True)
        for i in range(n):
            pg.evaluate("a=>show(...a)", [name, i])
            im = Image.open(io.BytesIO(pg.screenshot(type="png", omit_background=True)))
            im.save(out / name / f"{i:03d}.webp", quality=88)
            if i in (3, n // 2, n - 6):
                strip.append(im)
    b.close()
sheet = Image.new("RGB", (240 * 6, 240 * 2), "#d9e6ee")
for i, im in enumerate(strip):
    im = im.resize((240, 240))
    sheet.paste(im, (i % 6 * 240, i // 6 * 240), im)
sheet.save(here / "sheet.png")
print(names)
