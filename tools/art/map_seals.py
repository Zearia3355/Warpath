#!/usr/bin/env python3
"""The world map's seals (3.10, Joe's pick A2, 2026-12-18): drawn from scratch, MIT like the rest.

    python tools/art/map_seals.py            # writes Art/map/seals.tga
    python tools/art/map_seals.py --sheet    # and a contact sheet in tools/out/art/map-seals.png

Every point mark on the world map sits on a small dark seal. The seal's SHAPE says whose mark
it is: round = yours, square = a guildmate's, shield (straight sides, a V point) = an ally's.
The client glyph drawn over it (sword, skull, ankh) says what it is. The grudge gets a ticked ring.

One 256x256 sheet of 64 px cells, each seal in the middle 60 px (Map.lua Look.SEAL holds the coords):

    row 0: round fill, round rim, square fill, square rim
    row 1: shield fill, shield rim, grudge-ring fill, grudge-ring rim
    row 2: round solid, square solid, shield solid (row 3 empty)

A fill cell is the seal's body: a soft dark edge (its shadow on the map) and the dark inside.
A solid cell is the shape in white inside the same dark edge, for the small tab on a shared
sighting (a rim would vanish at 8 px): tinted, it reads as a blue square or a teal shield.
A rim cell is white, tinted in game (SetVertexColor): gold for your kills, rubric for where you
fell, ice for spirit healers, grey for mobs and falls, blue for a guildmate's, teal for an ally's.
The design is drawn at 18 px (tools gen.py, the A2 board); the cells are 64 px so the client's
mipmaps keep the rim crisp at any icon size.
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "Art/map"
CELL, SS = 64, 4
PAD = 2                          # empty px round each seal, so mipmaps never bleed one cell into the next
ART = CELL - 2 * PAD
DESIGN = 18                      # the A2 seal's size on the board, px
K = ART / DESIGN                # board px -> cell px
EDGE = 0.7 * K                   # the dark edge round the body (board: 0.7 px)
RIM = 1.4 * K                    # the rim's width (board: 1.4 px)
SHADOW = (0, 0, 0, 150)          # the edge, as on the board
INNER = (16, 10, 7, 235)         # the body


def shield(s, i):
    """Straight sides to 62%, then a clear V to the point (the A2 board's shield)."""
    return [(i, i), (s - 1 - i, i), (s - 1 - i, s * 0.62), (s / 2, s - 1 - i * 1.4), (i, s * 0.62)]


def cell(paint):
    s = ART * SS
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    paint(ImageDraw.Draw(im), s)
    out = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    out.alpha_composite(im.resize((ART, ART), Image.LANCZOS), (PAD, PAD))
    return out


def body(shape, rim_only, solid=False):
    """rim_only False: the edge and the dark inside; True: the white rim alone.
    solid: the edge with a white inside (the shared sighting's tab)."""
    inner = (255, 255, 255, 255) if solid else INNER

    def paint(d, s):
        m, w = EDGE * SS, max(1, round(RIM * SS))
        white = (255, 255, 255, 255)
        if shape == "round":
            if not rim_only:
                d.ellipse([0, 0, s - 1, s - 1], fill=SHADOW)
                d.ellipse([m, m, s - 1 - m, s - 1 - m], fill=inner)
            else:
                d.ellipse([m, m, s - 1 - m, s - 1 - m], outline=white, width=w)
        elif shape == "square":
            if not rim_only:
                d.rounded_rectangle([0, 0, s - 1, s - 1], radius=1 * K * SS, fill=SHADOW)
                d.rounded_rectangle([m, m, s - 1 - m, s - 1 - m], radius=0.6 * K * SS, fill=inner)
            else:
                d.rounded_rectangle([m, m, s - 1 - m, s - 1 - m], radius=0.6 * K * SS, outline=white, width=w)
        elif shape == "shield":
            if not rim_only:
                d.polygon(shield(s, 0), fill=SHADOW)
                d.polygon(shield(s, m), fill=inner)
            else:
                d.polygon(shield(s, m), outline=white, width=w)
        else:  # the grudge's ring: a dark disc, a ring set in, four ticks out to the edge
            c = s / 2
            r = s / 2 - 3.2 / 22 * s
            if not rim_only:
                d.ellipse([s / 22, s / 22, s - s / 22, s - s / 22], fill=(16, 10, 7, 210))
                d.ellipse([c - r, c - r, c + r, c + r], outline=(0, 0, 0, 230), width=round(3 / 22 * s))
                for a in (0, 90, 180, 270):
                    ux, uy = math.cos(math.radians(a)), math.sin(math.radians(a))
                    d.line([(c + ux * (r - 2 / 22 * s), c + uy * (r - 2 / 22 * s)),
                            (c + ux * (s / 2 - .3 / 22 * s), c + uy * (s / 2 - .3 / 22 * s))],
                           fill=(0, 0, 0, 230), width=round(2.6 / 22 * s))
            else:
                d.ellipse([c - r, c - r, c + r, c + r], outline=white, width=round(1.6 / 22 * s))
                for a in (0, 90, 180, 270):
                    ux, uy = math.cos(math.radians(a)), math.sin(math.radians(a))
                    d.line([(c + ux * (r - 1.6 / 22 * s), c + uy * (r - 1.6 / 22 * s)),
                            (c + ux * (s / 2 - .8 / 22 * s), c + uy * (s / 2 - .8 / 22 * s))],
                           fill=white, width=round(1.3 / 22 * s))
    return cell(paint)


ORDER = [("round", False), ("round", True), ("square", False), ("square", True),
         ("shield", False), ("shield", True), ("ring", False), ("ring", True),
         ("round", "solid"), ("square", "solid"), ("shield", "solid")]


def sheet():
    im = Image.new("RGBA", (CELL * 4, CELL * 4), (0, 0, 0, 0))
    for i, (shape, how) in enumerate(ORDER):
        cut = body(shape, False, True) if how == "solid" else body(shape, how)
        im.alpha_composite(cut, ((i % 4) * CELL, (i // 4) * CELL))
    return im


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    im = sheet()
    im.save(OUT / "seals.tga", compression="tga_rle")
    print("Art/map/seals.tga", im.size, (OUT / "seals.tga").stat().st_size, "bytes")
    if "--sheet" in sys.argv:
        out = ROOT / "tools/out/art"
        out.mkdir(parents=True, exist_ok=True)
        bg = Image.new("RGBA", im.size, (150, 110, 70, 255))
        bg.alpha_composite(im)
        bg.resize((im.width * 2, im.height * 2), Image.NEAREST).save(out / "map-seals.png")


if __name__ == "__main__":
    main()
