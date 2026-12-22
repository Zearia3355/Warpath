"""The floors of Forever's own dungeons, for the replay (ReplayPlaces.lua, `own`).

The client has no floor maps for these, but it has their top-down minimap
pictures, which the replay draws by file ID, toned to the parchment. This makes
what goes with them: Art/replay/floor-<name>.tga, the shape of the place (it
masks the pictures), floor-<name>-wall.tga, its soft dark rim, and
floor-page.tga, the inside of the parchment.

    set WOW_DIR=A:/Games/World of Warcraft
    python tools/design/replay/floors.py
"""

import io
import sys
from pathlib import Path

import lupa
from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from casc import Casc  # noqa: E402

ROOT = Path(__file__).resolve().parents[3]
W, H = 1002, 668

# outlines traced by hand, on the 1002 x 668 floor
OUTLINE = {
    "lordaeron": [(251, 68), (286, 68), (315, 64), (387, 51), (478, 44), (511, 44), (582, 57), (630, 66), (671, 68), (732, 75), (736, 96),
                  (732, 160), (733, 242), (721, 312), (724, 370), (709, 417), (698, 458), (677, 501), (642, 545), (582, 580), (541, 594),
                  (469, 599), (433, 586), (345, 547), (298, 498), (272, 445), (265, 393), (260, 317), (251, 242), (253, 165), (248, 95)],
    "excavation": [(62, 292), (92, 236), (160, 172), (246, 140), (332, 146), (434, 160), (536, 168), (622, 146), (706, 140), (778, 164),
                   (856, 190), (886, 240), (850, 306), (816, 372), (764, 410), (694, 396), (626, 380), (556, 394), (504, 420), (452, 478),
                   (386, 514), (300, 508), (212, 482), (142, 450), (92, 396), (66, 344)],
}


def save(im, name, size):
    rgba = Image.new("RGBA", size, (255, 255, 255, 0))
    rgba.putalpha(im.resize(size, Image.LANCZOS))
    out = ROOT / f"Art/replay/floor-{name}.tga"
    rgba.save(out, compression="tga_rle")
    print(out.name, size, out.stat().st_size)


def built(own, casc):
    """The shape of a place that is all building: whatever isn't the empty grey round it."""
    sheet = Image.new("L", (W, H))
    s = round(own.size)
    t = list(own.tiles.values())
    for file, x, y in zip(t[0::3], t[1::3], t[2::3]):
        im = Image.open(io.BytesIO(casc.get(file))).convert("RGB")
        d = ImageChops.difference(im, Image.new("RGB", im.size, (109, 112, 109))).convert("L").point(lambda v: 255 if v > 10 else 0)
        d = d.filter(ImageFilter.MedianFilter(5)).resize((s, s), Image.LANCZOS)
        sheet.paste(d, (round(x), round(y)))
    # the pale crystals are nearly that grey: close the holes in the cavern, not the gaps between the halls
    closed = sheet.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.MinFilter(13))
    band = Image.new("L", (W, H))
    ImageDraw.Draw(band).polygon([(285, 290), (400, 330), (440, 322), (440, 352), (506, 352), (506, 322), (560, 280), (660, 262), (668, 380),
                                  (560, 415), (440, 415), (330, 400)], fill=255)
    return ImageChops.lighter(sheet, ImageChops.multiply(closed, band))


def main():
    lua = lupa.LuaRuntime()
    ns = lua.table()
    lua.eval("function(src, ns) return assert((loadstring or load)(src, '@ReplayPlaces.lua'))('Warpath', ns) end")(
        (ROOT / "ReplayPlaces.lua").read_text(encoding="utf-8"), ns)
    casc = Casc()
    page = Image.new("L", (W, H))
    ImageDraw.Draw(page).rounded_rectangle((52, 40, W - 52, H - 44), 30, fill=255)
    save(page.filter(ImageFilter.GaussianBlur(11)), "page", (256, 256))
    for place in ns.ReplayPlaces.BY.values():
        if not place.own:
            continue
        name = place.own.art
        if name in OUTLINE:
            shape = Image.new("L", (W, H))
            ImageDraw.Draw(shape).polygon(OUTLINE[name], fill=255)
            if name == "excavation":  # a valley, not a wall: a softer, rounder edge
                shape = shape.filter(ImageFilter.GaussianBlur(14)).point(lambda v: max(0, min(255, (v - 96) * 4)))
        else:
            shape = built(place.own, casc)
        save(shape.filter(ImageFilter.GaussianBlur(0.8)), name, (1024, 1024) if name not in OUTLINE else (512, 512))
        save(shape.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.GaussianBlur(2.5)), name + "-wall", (512, 512))


if __name__ == "__main__":
    main()
