"""The raids' emblems (3.10.5), in the dungeon emblems' own manner: flat washes, one ink line, hatching on the right.

Appends nine cells to dungeon-cards.tga (128 px), dungeon-tiles.tga (64 px, run and unrun) and dungeons.tga (32 px, run and
unrun), after the 22 already there. The cells before them are copied as they are. ChronDungeons.lua's PACK lists the same
order: never reorder. Drawn by us, MIT.
usage: raid_emblems.py [--sheet out.png]"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

BOOK = Path(__file__).resolve().parents[2] / "Art" / "book"
FIRST = 22                       # cells already in the sheets
S = 8                            # supersampling over the 128 px cell
INK = (58, 30, 14, 255)
GOLD, TAUPE, GREEN, FIRE, RED, SLATE, PALE = (196, 152, 74, 255), (172, 134, 88, 255), (138, 152, 112, 255), (212, 126, 66, 255), (168, 78, 44, 255), (120, 120, 118, 255), (226, 190, 122, 255)
LW = 1.7


class Em:
    def __init__(self):
        self.im = Image.new("RGBA", (128 * S, 128 * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def _p(self, pts): return [(x * S, y * S) for x, y in pts]

    def mask(self, pts):
        m = Image.new("L", self.im.size, 0)
        ImageDraw.Draw(m).polygon(self._p(pts), fill=255)
        return m

    def line(self, pts, w=LW, col=INK):
        q = self._p(pts)
        self.d.line(q, fill=col, width=int(w * S), joint="curve")
        r = w * S / 2
        for x, y in q:
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=col)

    def shape(self, pts, fill, w=LW, hatch=None, gap=4.6, full=False):
        """A filled outline; hatch = the x from which slanting lines shade it."""
        self.d.polygon(self._p(pts), fill=fill)
        if hatch is not None:
            layer = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
            ld = ImageDraw.Draw(layer)
            k = -128.0
            while k < 256:
                ld.line(self._p([(k, 0), (k + 128, 128)] if not full else [(k, 128), (k + 128, 90)]), fill=INK, width=int(0.75 * S))
                k += gap
            m = self.mask(pts)
            ImageDraw.Draw(m).rectangle([0, 0, hatch * S, 128 * S], fill=0)
            layer.putalpha(ImageChops.multiply(layer.split()[3], m))
            self.im.alpha_composite(layer)
            self.d = ImageDraw.Draw(self.im)
        if w: self.line(list(pts) + [pts[0]], w)

    def ell(self, cx, cy, rx, ry, fill, w=LW, hatch=None):
        self.shape([(cx + rx * math.cos(a * math.pi / 36), cy + ry * math.sin(a * math.pi / 36)) for a in range(72)], fill, w, hatch)


def hyjal(e):                     # the world tree
    e.shape([(46, 116), (56, 106), (59, 84), (57, 66), (71, 66), (69, 84), (72, 106), (82, 116)], TAUPE, hatch=65)
    e.line([(59, 78), (46, 66)]); e.line([(69, 78), (82, 66)])
    def crown(cx, cy, rx, ry, n, h):
        e.shape([(cx + rx * (1 + 0.1 * abs(math.sin(a * n / 2))) * math.cos(a), cy + ry * (1 + 0.1 * abs(math.sin(a * n / 2))) * math.sin(a)) for a in [2 * math.pi * i / 90 for i in range(90)]], GREEN, hatch=h)
    crown(35, 56, 23, 15, 9, 200); crown(93, 56, 23, 15, 9, 88); crown(64, 36, 34, 23, 13, 72)
    for x, y in ((46, 34), (58, 26), (54, 44), (70, 34), (28, 54), (40, 58)):
        e.line([(x - 4, y), (x, y + 3), (x + 4, y)], 1.0)
    e.line([(12, 118), (116, 118)])


def barrow(e):                    # a barrow door under a bare tree
    e.line([(64, 52), (63, 30), (60, 14)], 3.4)
    for a in ([(63, 38), (50, 26), (40, 26)], [(63, 34), (76, 22), (88, 20)], [(61, 20), (54, 10)], [(61, 20), (70, 9)]):
        e.line(a, 1.7)
    e.shape([(6, 118), (18, 88), (36, 66), (64, 52), (92, 66), (110, 88), (122, 118)], GREEN, hatch=82)
    e.shape([(38, 118), (38, 82), (48, 82), (48, 118)], GOLD); e.shape([(80, 118), (80, 82), (90, 82), (90, 118)], GOLD, hatch=80)
    e.shape([(48, 118), (48, 84), (80, 84), (80, 118)], INK)
    e.shape([(32, 82), (35, 70), (93, 70), (96, 82)], GOLD, hatch=76)
    e.ell(64, 76, 4, 4, SLATE, 1.2)
    e.ell(58, 102, 2, 2.4, FIRE, 0); e.ell(70, 102, 2, 2.4, FIRE, 0)
    e.line([(4, 118), (124, 118)])


def onyxia(e):                    # the broodmother's head
    e.shape([(47, 40), (31, 20), (10, 10), (24, 32), (39, 52)], GOLD); e.shape([(42, 50), (22, 42), (4, 42), (20, 54), (39, 60)], GOLD)
    e.shape([(47, 44), (31, 62), (22, 88), (20, 118), (72, 118), (72, 96), (78, 80), (88, 70)], TAUPE, hatch=50)
    for i in range(5):
        x, y = (32, 60) if i == 0 else (32 - 3.2 * i, 60 + 13 * i)
        e.shape([(x + 1, y), (x - 10, y - 2), (x - 3, y + 9)], GOLD, 1.3)
    e.shape([(74, 66), (90, 66), (112, 72), (108, 79), (86, 79), (72, 75)], TAUPE, hatch=88)
    e.shape([(42, 46), (51, 34), (67, 31), (84, 40), (108, 46), (120, 54), (119, 64), (94, 64), (76, 68), (60, 74), (44, 64)], TAUPE, hatch=84)
    for x in (96, 105, 114):
        e.shape([(x - 3, 64), (x + 3, 64), (x, 71)], PALE, 1.0)
    e.shape([(66, 50), (76, 45), (82, 52), (74, 55)], FIRE, 1.3)
    e.line([(62, 45), (74, 39), (86, 47)], 2.0); e.line([(110, 53), (114, 56)], 1.8)
    e.line([(8, 118), (118, 118)])


def core(e):                      # the fire lord's hammer
    def tongue(cx, h, w, lean=0):
        b = 118
        e.shape([(cx - w / 2, b), (cx - w * 0.6, b - h * 0.3), (cx - w * 0.28, b - h * 0.55), (cx + lean, b - h), (cx + w * 0.2 + lean, b - h * 0.6), (cx + w * 0.58, b - h * 0.28), (cx + w / 2, b)], FIRE)
    tongue(26, 40, 22, -3); tongue(42, 58, 24, 2); tongue(86, 60, 24, -2); tongue(102, 38, 22, 3)
    e.shape([(59, 118), (59, 46), (69, 46), (69, 118)], TAUPE, hatch=63)
    for y in range(62, 114, 10):
        e.line([(59, y + 4), (69, y)], 1.2)
    e.shape([(64, 4), (57, 20), (71, 20)], GOLD); e.shape([(14, 35), (26, 28), (26, 42)], GOLD); e.shape([(114, 35), (102, 28), (102, 42)], GOLD)
    e.shape([(24, 20), (32, 14), (46, 18), (82, 18), (96, 14), (104, 20), (104, 50), (96, 56), (82, 52), (46, 52), (32, 56), (24, 50)], GOLD, hatch=74)
    e.line([(46, 18), (46, 52)], 1.3); e.line([(82, 18), (82, 52)], 1.3)
    e.shape([(64, 24), (74, 35), (64, 46), (54, 35)], FIRE)
    tongue(56, 26, 16, -2); tongue(74, 30, 16, 2)
    e.line([(10, 118), (118, 118)])


def blackwing(e):                 # the winged throne
    for d in (-1, 1):
        e.shape([(64 + d * x, y) for x, y in ((14, 92), (18, 50), (28, 26), (44, 10), (58, 14), (52, 30), (56, 48), (45, 51), (43, 70), (33, 71), (28, 92))], TAUPE, hatch=0 if d > 0 else None)
        for q in (((28, 26), (52, 30)), ((28, 26), (45, 51)), ((28, 26), (33, 71))):
            e.line([(64 + d * x, y) for x, y in q], 1.3)
    e.shape([(44, 104), (44, 52), (50, 34), (56, 42), (64, 20), (72, 42), (78, 34), (84, 52), (84, 104)], GOLD, hatch=74)
    e.shape([(52, 86), (52, 60), (64, 49), (76, 60), (76, 86)], RED)
    e.shape([(64, 32), (68, 38), (64, 44), (60, 38)], FIRE, 1.2)
    e.shape([(40, 96), (40, 86), (88, 86), (88, 96)], GOLD, hatch=74)
    for w, y in ((60, 104), (80, 111)):
        e.shape([(64 - w / 2, y), (64 + w / 2, y), (64 + w / 2, y + 7), (64 - w / 2, y + 7)], GOLD, hatch=78)
    e.line([(14, 118), (114, 118)])


def zulgurub(e):                  # the serpent god of the trolls
    e.shape([(24, 118), (24, 104), (104, 104), (104, 118)], GOLD, hatch=80)
    e.shape([(34, 104), (34, 92), (94, 92), (94, 104)], GOLD, hatch=78)
    e.line([(64, 104), (64, 118)], 1.2); e.line([(44, 104), (44, 118)], 1.2); e.line([(84, 104), (84, 118)], 1.2)
    e.shape([(42, 92), (44, 74), (58, 60), (56, 48), (40, 46), (26, 50), (18, 44), (30, 32), (46, 22), (66, 22), (80, 32), (86, 48), (82, 66), (76, 76), (80, 92)], GREEN, hatch=68)
    for x, y, a in ((54, 21, -2.0), (66, 20, -1.6), (78, 27, -1.1), (86, 39, -0.6), (89, 53, -0.15)):    # the feather crest
        c, s = math.cos(a), math.sin(a)
        e.shape([(x - 4 * s, y + 4 * c), (x + 20 * c, y + 20 * s), (x + 4 * s, y - 4 * c)], FIRE, 1.4)
    e.ell(50, 34, 4.4, 4.4, PALE, 1.4); e.ell(50, 34, 1.6, 2.6, INK, 0)
    e.line([(18, 44), (34, 42), (52, 44)], 1.4); e.shape([(26, 46), (32, 46), (29, 55)], PALE, 1.0)
    e.line([(22, 48), (10, 54), (4, 50)], 1.4, RED); e.line([(10, 54), (6, 60)], 1.4, RED)
    for y in (70, 80):
        e.line([(50, y), (60, y + 3), (70, y)], 1.0)
    e.line([(8, 118), (120, 118)])


def ruins(e):                     # a scarab gate and a broken obelisk
    e.ell(102, 20, 9, 9, FIRE)
    for i in range(8):
        a = i * math.pi / 4
        e.line([(102 + 12.5 * math.cos(a), 20 + 12.5 * math.sin(a)), (102 + 16.5 * math.cos(a), 20 + 16.5 * math.sin(a))], 1.2)
    e.shape([(10, 118), (14, 48), (20, 34), (26, 48), (30, 118)], GOLD, hatch=20)
    for y in (60, 76, 92):
        e.line([(17, y), (23, y), (20, y + 6), (17, y)], 1.0)
    e.shape([(38, 118), (42, 50), (50, 38), (78, 38), (86, 50), (90, 118)], GOLD, hatch=78)
    e.shape([(52, 118), (54, 80), (64, 70), (74, 80), (76, 118)], INK)
    e.ell(64, 55, 7.5, 9.5, SLATE); e.line([(64, 47), (64, 64)], 1.1); e.line([(57, 51), (71, 51)], 1.1)
    for d in (-1, 1):
        for y0, y1 in ((52, 46), (56, 57), (61, 66)):
            e.line([(64 + d * 7, y0), (64 + d * 13, y1)], 1.3)
    e.shape([(98, 118), (100, 72), (106, 80), (112, 66), (116, 118)], GOLD, hatch=106)
    e.line([(4, 118), (124, 118)])


def temple(e):                    # the old god's eye
    for d in (-1, 1):
        for x0, h, b in ((50, 64, 10), (34, 34, 7)):
            L, R = [], []
            for i in range(13):
                t = i / 12
                cx = 64 + d * (x0 + 9 * math.sin(t * 4.0) * (0.3 + t)); y = 118 - h * t; q = b * (1 - t) ** 0.8 / 2 + 0.6
                L.append((cx - q, y)); R.append((cx + q, y))
            e.shape(L + R[::-1], GREEN, hatch=0 if d > 0 else None)
    for i in range(12):
        a = 2 * math.pi * i / 12 + 0.26
        e.line([(64 + 42 * math.cos(a), 54 + 28 * math.sin(a)), (64 + 52 * math.cos(a), 54 + 38 * math.sin(a))], 2.0)
    lid = [(14, 54), (30, 34), (48, 24), (64, 21), (80, 24), (98, 34), (114, 54), (98, 74), (80, 84), (64, 87), (48, 84), (30, 74)]
    e.shape(lid, TAUPE, hatch=84)
    e.ell(64, 54, 26, 26, PALE); e.ell(64, 54, 16, 16, FIRE); e.ell(64, 54, 5, 13, INK, 0); e.ell(57, 47, 2.6, 3.2, PALE, 0)
    e.line([(8, 118), (120, 118)])


def naxxramas(e):                 # the floating necropolis
    e.shape([(58, 106), (70, 106), (84, 118), (44, 118)], GREEN, 0)
    e.shape([(64, 4), (74, 26), (54, 26)], TAUPE, hatch=64)
    for x, y in ((22, 58), (38, 47), (90, 47), (106, 58)):
        e.shape([(x - 4, y), (x, y - 20), (x + 4, y)], TAUPE, 1.4)
    for w, y0, y1, n in ((40, 26, 37, 3), (68, 37, 48, 5), (100, 48, 62, 7)):
        e.shape([(64 - w / 2, y1), (64 - w / 2 + 5, y0), (64 + w / 2 - 5, y0), (64 + w / 2, y1)], TAUPE, hatch=70)
        for i in range(n):
            x = 64 + (i - (n - 1) / 2) * 12.5
            e.shape([(x - 2, y1 - 2), (x - 2, y0 + 5), (x, y0 + 3), (x + 2, y0 + 5), (x + 2, y1 - 2)], GREEN, 0.9)
    for w, y0, y1 in ((96, 62, 73), (68, 73, 84)):
        e.shape([(64 - w / 2, y0), (64 + w / 2, y0), (64 + w / 2 - 9, y1), (64 - w / 2 + 9, y1)], TAUPE, hatch=52)
    e.shape([(46, 84), (82, 84), (64, 108)], TAUPE, hatch=62)
    e.line([(18, 118), (110, 118)])


ORDER = [hyjal, barrow, onyxia, core, blackwing, zulgurub, ruins, temple, naxxramas]


def draw(fn):
    e = Em(); fn(e)
    e.im.putalpha(e.im.split()[3].point(lambda v: int(v * 0.9)))
    return e.im


def faint(im):
    """The unrun cell: the same drawing, washed out and pale, as the dungeons' are."""
    r, g, b, a = im.split()
    rgb = Image.merge("RGB", (r, g, b))
    rgb = Image.blend(rgb, rgb.convert("L").convert("RGB"), 0.6)
    lum = rgb.convert("L").point(lambda v: 96 if v < 70 else 62)
    return Image.merge("RGBA", [*rgb.split(), ImageChops.multiply(a, lum)])


def main():
    big = [draw(f) for f in ORDER]
    for name, size, pair in (("dungeon-cards", 128, False), ("dungeon-tiles", 64, True), ("dungeons", 32, True)):
        path = BOOK / f"{name}.tga"
        sheet = Image.open(path).convert("RGBA")
        for i, im in enumerate(big):
            for j, src in enumerate((im, faint(im)) if pair else (im,)):
                c = (FIRST + i) * (2 if pair else 1) + j
                sheet.paste(src.resize((size, size), Image.LANCZOS), ((c % 8) * size, (c // 8) * size))
        sheet.save(path, compression="tga_rle")
    if "--sheet" in sys.argv:
        out = Image.new("RGBA", (9 * 140, 280), (236, 184, 108, 255))
        for i, im in enumerate(big):
            out.alpha_composite(im.resize((128, 128), Image.LANCZOS), (i * 140 + 6, 6))
            out.alpha_composite(im.resize((64, 64), Image.LANCZOS), (i * 140 + 6, 144)); out.alpha_composite(faint(im).resize((64, 64), Image.LANCZOS), (i * 140 + 72, 144))
            out.alpha_composite(im.resize((32, 32), Image.LANCZOS), (i * 140 + 6, 220))
        out.convert("RGB").save(sys.argv[sys.argv.index("--sheet") + 1])


if __name__ == "__main__":
    main()
