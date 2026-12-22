"""A tooltip from draw.py on the real page it belongs to: python context.py out_dir"""
import sys
import inventory as I
from PIL import Image
B, out = I.B, sys.argv[1]
wow, typ = I.boot("Lethality-Starunner")


def shot(run, card, x, y, crop, name):
    """x, y: the tooltip's bottom left corner, in the 1092 px picture."""
    wow.run(run)
    p = B.Painter(B.Tree(wow, wow.lua.globals()["WarpathChronicle"], typ), B.ORIGINS["shot"], 2)
    p.paint()
    im = p.im.copy()
    t = Image.open(f"{out}/{card}.png")                  # 2 px a UI unit
    k = B.SCALE * 2 / 2
    t = t.resize((int(t.width * k), int(t.height * k)), Image.LANCZOS)
    im.alpha_composite(t, (x * 2, y * 2 - t.height))
    im.crop(tuple(v * 2 for v in crop)).convert("RGB").save(f"{out}/{name}.jpg", quality=88)


shot("ns.Chron.Go('dungeons')", "place-2", 500, 296, (20, 0, 1072, 760), "ctx-place")
shot("ns.Chron.Go('dungeons')", "person-2", 258, 537, (80, 400, 560, 660), "ctx-mate")
