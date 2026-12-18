"""Battleground map frame (stylist, 3.10; Joe picked it 2026-12-17 07:20Z as concept T, built 2026-12-18).
The laurelled cartouche round a battleground's printed map on its Summary, cut with the burin (engrave.py) like
the dungeon laurel and the Grudges briar: a double rule with a hatched ochre band between, a rubric laurel
sprig along both edges out of each corner (each leaf washed, its far half hatched, a midrib) from an ochre boss,
a gilt arch bar along the top (hatched darker toward its foot) broken at the centre by a gilt lozenge with a
rubric heart, gilt finials at its ends, and a gilt rail along the foot (style guide 6e: muted washes, paper
shows through, no white highlights).

Writes Art/book/bg-frame.tga (256 x 256), cut so it fits any map's rect (WSG, AV and Forever's fields later):
  nine    0,0 (2 CUT + MID) square  the 9-slice: corners CUT x CUT, edges MID px (stretched along the edge),
          centre empty
  crest   CREST_AT, CREST_W x CUT   the arch's centre lozenge alone (rubric heart), laid over the top edge's middle
The map's window sits inside the frame by MARGIN (left, top, right, bottom). All 1:1 at game size. Drawn by us, MIT.
usage: gen_bg_frame.py TREE_ROOT [--sheet out.png]"""
import math, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from engrave import Plate

SS = 4
CUT, MID = 64, 16               # the 9-slice: corner size, edge strip
MARGIN = (12, 22, 12, 18)       # the map's window inside the frame: left, top, right, bottom
CREST_W, CREST_AT = 40, (160, 0)
FW, FH = 440, 260               # the reference frame the pieces are cut from


def crest_piece():
    """the arch's centre lozenge alone (laid over the top edge, which already carries the bar and the rules)."""
    p = Plate(CREST_W, CUT, k=SS, seed=18, spmul=1.0)
    cx, cy = CREST_W / 2, MARGIN[1] - 13
    for r, wash, tone in ((11, "gilt", 0.25), (4.4, "rubric", 0.45)):
        m = p.poly([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)])
        p.region(m, lambda q, r=r, tone=tone: np.clip(tone + 0.35 * (q.Y - cy) / r, 0, 1), ang=-45, sp=1.0, wav=0.1, cross=0)
        p.wash(m, wash, 1.0)
        p.outline(m, 0.9)
    return p.render(out=(CREST_W, CUT))


def frame(crest=True):
    p = Plate(FW, FH, k=SS, seed=17, spmul=1.0)
    x0, y0, x1, y1 = MARGIN[0], MARGIN[1], FW - MARGIN[2], FH - MARGIN[3]

    def ring(a, b):
        return np.clip(p.rect(x0 - b, y0 - b, x1 + b, y1 + b) - p.rect(x0 - a, y0 - a, x1 + a, y1 + a), 0, 1)
    # the band between the rules: hatched along each edge (so the 9-slice can stretch it), an ochre wash; the rules over it
    band = ring(2, 5)
    sides = (p.rect(0, 0, x0 - 1, FH) + p.rect(x1 + 1, 0, FW, FH)) > 0.5
    p.region(band * ~sides, 0.32, ang=0, sp=1.3, wav=0, cross=0)
    p.region(band * sides, 0.32, ang=90, sp=1.3, wav=0, cross=0)
    p.wash(band, "ochre", 0.4)
    p.ld.rectangle(p.P([(x0 - 1, y0 - 1), (x1 + 1, y1 + 1)]), outline=255, width=int(2.0 * SS))
    p.ld.rectangle(p.P([(x0 - 5.5, y0 - 5.5), (x1 + 5.5, y1 + 5.5)]), outline=255, width=int(1.0 * SS))

    # bars: gilt, hatched along their length, darker toward the foot (light from above), outlined
    def bar(xa, xb, y, h):
        m = p.rect(xa, y - h / 2, xb, y + h / 2)
        p.region(m, lambda q: np.clip(0.12 + 0.5 * (q.Y - (y - h / 2)) / h, 0, 1), ang=0, sp=1.05, wav=0, cross=0)
        p.wash(m, "gilt", 0.85)
        p.outline(m, 0.9)

    def lozenge(cx, cy, r, wash="gilt", tone=0.25):
        m = p.poly([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)])
        p.region(m, lambda q: np.clip(tone + 0.35 * (q.Y - cy) / r, 0, 1), ang=-45, sp=1.0, wav=0.1, cross=0)
        p.wash(m, wash, 0.9)
        p.outline(m, 0.9)

    # the laurel: leaves along each edge out of every corner, the far half hatched along the leaf
    def leaf(x, y, ang, L, w):
        ca, sa = math.cos(ang), math.sin(ang)
        A, B = [], []
        for i in range(17):
            s = i / 16
            r = math.sin(math.pi * s) ** 0.75 * w / 2
            A.append((x + ca * L * s - sa * r, y + sa * L * s + ca * r))
            B.append((x + ca * L * s + sa * r, y + sa * L * s - ca * r))
        m = p.poly(A + B[::-1])
        half = p.poly([(x, y)] + A + [(x + ca * L, y + sa * L)])
        p.region(m, lambda q: np.where(half > 0.5, 0.42, 0.08), ang=math.degrees(ang) + 38, sp=1.1, wav=0.2, cross=0)
        p.wash(m, (168, 70, 52), 0.7)
        p.outline(m, 0.8)
        p.stroke([(x, y), (x + ca * L * 0.85, y + sa * L * 0.85)], 0.6)

    def sprig(cx, cy, ang, n):
        ca, sa = math.cos(ang), math.sin(ang)
        ex, ey = cx + ca * (n - 0.4) * 8, cy + sa * (n - 0.4) * 8
        p.stroke([(cx, cy), (ex, ey)], 1.1)
        for i in range(n):
            t = i / max(1, n - 1)
            px, py = cx + ca * (i * 8 + 3), cy + sa * (i * 8 + 3)
            for o in (-0.62, 0.62):
                leaf(px, py, ang + o, 13.5 * (1 - 0.32 * t), 6.6 * (1 - 0.28 * t))
        leaf(ex, ey, ang, 9, 4.8)          # the tip

    for cx, cy, a1, a2 in ((x0 - 5, y0 - 5, 0, math.pi / 2), (x1 + 5, y0 - 5, math.pi, math.pi / 2),
                           (x0 - 5, y1 + 5, 0, -math.pi / 2), (x1 + 5, y1 + 5, math.pi, -math.pi / 2)):
        sprig(cx, cy, a1, 5); sprig(cx, cy, a2, 4)
        m = p.ellipse(cx - 4.5, cy - 4.5, cx + 4.5, cy + 4.5)
        p.region(m, lambda q, cx=cx, cy=cy: np.clip(0.2 + 0.5 * ((q.X - cx) + (q.Y - cy)) / 9, 0, 1), ang=30, sp=1.0, wav=0.1, cross=1)
        p.wash(m, "ochre", 0.9)
        p.outline(m, 0.9)
    # the arch and the rail go over the laurel's ends
    ay = y0 - 13
    if crest:
        bar(x0 + 8, x1 - 8, ay, 7)
    else:
        bar(x0 + 8, FW / 2 - 14, ay, 7); bar(FW / 2 + 14, x1 - 8, ay, 7)
    for fx in (x0 + 8, x1 - 8):
        lozenge(fx, ay, 7.5)
    if crest:
        lozenge(FW / 2, ay, 11)
        lozenge(FW / 2, ay, 4.4, wash="rubric", tone=0.45)
    bar(x0 - 5, x1 + 5, y1 + 12, 6)

    return p.render(out=(FW, FH))


def atlas():
    """the 9-slice at 0,0 and the crest at CREST_AT, in 256 x 256."""
    f = frame(crest=False)
    a = np.asarray(f)[..., 3]
    ex, ey = FW // 2 - 60, FH // 2      # an edge strip's source (clear of the crest and the corners)
    for x in range(CUT, FW - CUT):      # the edges must be straight runs between the corners (no leaf past CUT)
        if abs(x - FW / 2) > CREST_W / 2:
            assert np.abs(a[:, x].astype(int) - a[:, ex]).max() <= 40, ("a leaf past the corner cut", x)
    for y in range(CUT, FH - CUT):
        assert np.abs(a[y, :].astype(int) - a[ey, :]).max() <= 40, ("a leaf past the corner cut", y)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    E = CUT + MID
    for box, at in (((0, 0, CUT, CUT), (0, 0)), ((FW - CUT, 0, FW, CUT), (E, 0)),
                    ((0, FH - CUT, CUT, FH), (0, E)), ((FW - CUT, FH - CUT, FW, FH), (E, E)),
                    ((ex, 0, ex + MID, CUT), (CUT, 0)), ((ex, FH - CUT, ex + MID, FH), (CUT, E)),
                    ((0, ey, CUT, ey + MID), (0, CUT)), ((FW - CUT, ey, FW, ey + MID), (E, CUT))):
        im.alpha_composite(f.crop(box), at)
    im.alpha_composite(crest_piece(), CREST_AT)
    return im


def main():
    root = sys.argv[1]
    im = atlas()
    im.save(os.path.join(root, "Art", "book", "bg-frame.tga"), compression="tga_rle")
    if "--sheet" in sys.argv:
        im.save(sys.argv[sys.argv.index("--sheet") + 1])


if __name__ == "__main__":
    main()
