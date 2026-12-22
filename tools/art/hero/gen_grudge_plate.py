"""Grudge plate, 'Scales of blood' round 6 (stylist, 2026-12-17, 3.10 concept B6; Joe approved 2026-12-18, built for 3.10).
Writes Art/book/grudge-plate.tga (512 x 512):
  frame   0,0 160x160    the r2 briar wreath (engraved at build, like the dungeon laurel) round a gilt ring that holds the grudge mark;
                         the post runs from the beam's boss (cell row 17) down to the ring
  bare    160,120 160x160  the same without the post, for your own side's page (no beam; build 2026-12-18)
  ribbon  160,40 210x34  the score ribbon (rubric): a band (cell x 26..184) with folded, swallow-tailed ends behind
                         it. r6 fix: laid as a 3-slice (ends 34 px: tail, fold and 8 px of band), the band sized to the
                         text with 10 px clear inside each end
  ribsil  160,80 210x34  r6 fix: the ribbon's silhouette in white, for the banner edge's contact shadow (style guide 6a)
  caps    336,0 / 352,0 / 368,0 / 384,0  14x14  the beam-end knobs: Horde, Alliance, house rubric, house ink
  rule    336,16 64x8    the device's rule: a fine line each side of the mark, ending in a gilt lozenge
  grudge  0,288 64x64    the grudge mark (skull over crossed blades), the centre for every foe
  marks   64,288 / 86,288  22x22  a raised sword (your kills) and a skull (your deaths), over the numerals
  mugs    0,384 64x64    two mugs raised together: the emblem on an ally's page and for everyone together (3.10.6)
  mug     64,384 22x22   one mug, for a line in the log
  Both are added to the sheet by --mugs, which leaves the rest of it as it is.
Art/book/grudge-banners.tga (512 x 512): a side's banner, 106x152 at 106*i,0 (Horde, Alliance, house rubric,
  house ink). A gilt slat hung by cords from (48, 2); a head panel (rows 16..76) in the side's colour, painted
  on the cloth, left plain for the name's patch (r5: no crest; the colour carries the side). Below it the body,
  a light wash of the side's colour (r6: back to r4's) with gilt stitching down its sides and round the tails, holds the device
  (mark over a big numeral, laid on at run time) with clear cloth down to the swallowtail notch (apex row 139).
Art/book/grudge-beam.tga (512 x 512): the beam pre-drawn at 0, 5, 10 and 12 degrees, right end down,
  each 300x128 at 0,128*i, the pivot at the cell's centre (150, 64); the left-down tilt is the same cell mirrored.
  Name patches (r6, Joe: the banner's own colour, a separate sewn-on layer): cloth a shade deeper than the panel
  with a fine weave, a gilt running stitch round its edge and a soft shadow under it, appliqued on the head panel
  at run time; the name goes on it in the game's bright class colour. Patch 78
  wide (AD: 8 px of colour each side); one line 30 high, two lines 44; each cell is the patch + 4 px (patch at
  1,1; shadow down-right), at (84*i, 160) one line and (84*i, 200) two lines, i in the banners' order.
  hole    0,256 146x200  r6 fix: a mask, opaque but for the right-hand banner's cloth (box at cell x 40..146, rows
                         0..152; mirrored for the left one), so a ribbon tail tucked behind a banner is hidden under
                         its half-transparent body
Engraved with engrave.py; washes rubric/ochre/slate (+ gilt) and the two side colours (style guide 6j).
All 1:1 at game size. Drawn by us, MIT.
usage: gen_grudge_plate.py OUT_DIR [--sheet out.png] [--mugs]   (OUT_DIR: the tree's Art/book)"""
import math, sys, os
import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from engrave import Plate, WASH, INK, vgrad, glow

SS = 8
INKA = INK + (255,)
FR = 160                              # frame cell
RING_IN, RING_OUT = 28.5, 34.0        # the icon ring's band (icon is 58 px, masked round, under it)
STEM_R, STEM_A, TWIST = 50.0, 3.0, 5  # the briar's mean radius, swell and swells per turn
POST0 = 17                            # the post's top in the frame cell: under the beam's boss (pivot = row 10)
ARM, BEAM_W, BEAM_H = 138, 300, 128   # hang points at +-ARM from the pivot; beam cells, pivot at the centre
ANGLES = (0, 5, 10, 12)               # degrees, right end down: a lead of 0, 1, 2, 3+ (Joe, r3: less tilt)
BAN_W, BAN_H = 106, 152               # AD r5: 10 px wider, so the name's patch keeps 8 px of colour each side
# the sides' colours (style guide 6j: Horde red, Alliance blue a little dark; house rubric / ink when both
# are one side): chief wash, cords, trim, beam-end knob
SIDES = {"horde": (138, 24, 16), "alliance": (36, 60, 128), "rubric": WASH["rubric"], "ink": (78, 58, 40)}
SIDE_ORDER = ("horde", "alliance", "rubric", "ink")
GILT = WASH["gilt"] + (255,)
ROSE_OUT, ROSE_IN, ROSE_CORE = (176, 78, 60, 255), (146, 44, 32, 255), (100, 26, 18, 255)
LEAF = (104, 140, 116, 255)
ROSES = (-148, -32, 28, 90, 152)      # degrees, 0 = right, y down

def P(pts): return [(x * SS, y * SS) for x, y in pts]

def ell(d, cx, cy, r, **kw):
    d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS], **kw)

def lozenge(d, cx, cy, r, fill=INKA):
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=fill)

def leaf(d, x, y, ang, L=14.0, w=7.0):
    ca, sa = math.cos(ang), math.sin(ang)
    A, B = [], []
    for i in range(17):
        s = i / 16
        r = math.sin(math.pi * s) ** 0.75 * w / 2
        A.append((x + ca * L * s - sa * r, y + sa * L * s + ca * r))
        B.append((x + ca * L * s + sa * r, y + sa * L * s - ca * r))
    pts = A + B[::-1]
    d.polygon(P(pts), fill=LEAF, outline=INKA, width=int(0.8 * SS))
    d.line(P([(x, y), (x + ca * L * 0.85, y + sa * L * 0.85)]), fill=INKA, width=int(0.6 * SS))

def rose(d, cx, cy, r, rot):
    """An open rose seen from above: five broad outer petals, five inner, a dark cupped heart."""
    for i in range(5):
        a = rot + i * 2 * math.pi / 5
        ell(d, cx + math.cos(a) * r * 0.48, cy + math.sin(a) * r * 0.48, r * 0.56, fill=ROSE_OUT, outline=INKA, width=int(0.8 * SS))
    ell(d, cx, cy, r * 0.62, fill=ROSE_OUT)
    for i in range(5):
        a = rot + math.pi / 5 + i * 2 * math.pi / 5
        ell(d, cx + math.cos(a) * r * 0.26, cy + math.sin(a) * r * 0.26, r * 0.38, fill=ROSE_IN, outline=INKA, width=int(0.7 * SS))
    ell(d, cx, cy, r * 0.30, fill=ROSE_CORE, outline=INKA, width=int(0.7 * SS))
    pts = [(cx + math.cos(rot + t) * r * 0.05 * (1 + t), cy + math.sin(rot + t) * r * 0.05 * (1 + t)) for t in np.linspace(0, 4.2, 20)]
    d.line(P(pts), fill=(236, 200, 160, 255), width=int(0.6 * SS))

def frame(post=True):
    N = FR
    c = Image.new("RGBA", (N * SS, N * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
    cx = cy = N / 2
    # the post the beam stands on, up through the wreath's gap (none on your own side's page: no beam)
    if post: d.rectangle([(cx - 2.6) * SS, POST0 * SS, (cx + 2.6) * SS, (cy - RING_OUT + 1) * SS], fill=INKA)
    if post: d.rectangle([(cx - 1.4) * SS, POST0 * SS, (cx + 1.4) * SS, (cy - RING_OUT + 1) * SS], fill=GILT)
    # the ring: a gilt band, knurled, ink at both edges; a hairline outside
    ell(d, cx, cy, RING_OUT, fill=GILT)
    ell(d, cx, cy, RING_IN, fill=(0, 0, 0, 0))
    for i in range(48):
        a = i * 2 * math.pi / 48
        d.line(P([(cx + math.cos(a) * (RING_IN + 1.2), cy + math.sin(a) * (RING_IN + 1.2)),
                  (cx + math.cos(a) * (RING_OUT - 1.2), cy + math.sin(a) * (RING_OUT - 1.2))]), fill=(120, 80, 30, 255), width=int(0.5 * SS))
    for rr, wd in ((RING_IN, 1.4), (RING_OUT, 1.4), (RING_OUT + 3.0, 0.7)):
        ell(d, cx, cy, rr, outline=INKA, width=int(wd * SS))
    c = c.resize((N, N), Image.LANCZOS)
    c.alpha_composite(wreath())
    return c


def wreath():
    """The briar, engraved like the dungeon plates' laurel (build, 2026-12-18; Joe approved the r2 briar's
    shapes): the same stems, thorns, leaves and roses, now cut with the burin (engrave.py) instead of flat
    fills. Printed line in dark sepia; the wood hatched across its grain; leaves a verdigris wash with one
    half hatched; roses a rubric wash, each petal shaded into its cup and the heart cross-hatched (style
    guide 6e: 2 to 3 muted washes, no saturated fills, no white highlights; the paper shows through)."""
    N = FR
    p = Plate(N, N, k=SS, seed=21, spmul=1.0)
    cx = cy = N / 2
    gap = math.radians(13)
    def stem(ph, th):
        return STEM_R + STEM_A * math.sin(th * TWIST + ph)
    def path(ph):
        pts = []
        for i in range(400):
            th = -math.pi / 2 + gap + i / 399 * (2 * math.pi - 2 * gap)
            r = stem(ph, th)
            pts.append((cx + r * math.cos(th), cy + r * math.sin(th)))
        return pts
    radial = lambda q: np.degrees(np.arctan2(q.Y - cy, q.X - cx))          # burin across a ring's stem
    # the thin stem wound round the thick one: a plain printed line
    p.stroke(path(math.pi), 1.8)
    # the thick stem: round wood, hatched across its grain, darker on the side away from the light (top left)
    thick = p.mask(lambda d, k: d.line(p.P(path(0.0)), fill=255, width=int(3.6 * k), joint="curve"))
    lit = lambda q: 0.62 + 0.26 * np.clip(((q.X - cx) + (q.Y - cy)) / (2 * STEM_R), -1, 1)
    p.region(thick, lit, ang=radial, sp=1.1, wav=0.3, cross=0)
    p.wash(thick, "ochre", 0.45)
    p.outline(thick, 0.8)
    # hooked thorns on the thick stem, alternately out and in, none under a rose: solid ink
    rose_th = [math.radians(a) for a in ROSES]
    n = 34
    for i in range(n):
        th = -math.pi / 2 + gap + 0.08 + i / (n - 1) * (2 * math.pi - 2 * gap - 0.16)
        if min(abs((th - t + math.pi) % (2 * math.pi) - math.pi) for t in rose_th) < 0.24:
            continue
        r = stem(0.0, th)
        x, y = cx + r * math.cos(th), cy + r * math.sin(th)
        out = 1 if i % 2 == 0 else -1
        nx, ny = math.cos(th) * out, math.sin(th) * out
        tx, ty = -math.sin(th), math.cos(th)
        L, b = (8.0 if out > 0 else 6.0), 2.6
        tip = (x + nx * L + tx * 3.4, y + ny * L + ty * 3.4)
        mid = (x + nx * L * 0.55 - tx * 0.2, y + ny * L * 0.55 - ty * 0.2)
        p.ld.polygon(p.P([(x - tx * b, y - ty * b), mid, tip, (x + nx * L * 0.35 + tx * b * 0.9, y + ny * L * 0.35 + ty * b * 0.9),
                          (x + tx * b, y + ty * b)]), fill=255)
    # leaves: a verdigris wash, the half away from the light hatched along the leaf, a midrib
    def leaf(x, y, ang, L=14.0, w=7.0):
        ca, sa = math.cos(ang), math.sin(ang)
        A, B = [], []
        for i in range(17):
            s = i / 16
            r = math.sin(math.pi * s) ** 0.75 * w / 2
            A.append((x + ca * L * s - sa * r, y + sa * L * s + ca * r))
            B.append((x + ca * L * s + sa * r, y + sa * L * s - ca * r))
        m = p.poly(A + B[::-1])
        half = p.poly([(x, y)] + A + [(x + ca * L, y + sa * L)])
        side = lambda q: np.where(half > 0.5, 0.3, 0.0)
        p.region(m, side, ang=math.degrees(ang) + 38, sp=1.15, wav=0.2, cross=0)
        p.wash(m, "verdigris", 0.62)
        p.outline(m, 0.8)
        p.stroke([(x, y), (x + ca * L * 0.85, y + sa * L * 0.85)], 0.6)
    for a in ROSES:
        th = math.radians(a)
        for sg in (-1, 1):
            t2 = th + sg * 0.2
            r2 = stem(0.0, t2)
            leaf(cx + r2 * math.cos(t2), cy + r2 * math.sin(t2), th + sg * (math.pi / 2 - 0.75))
    # roses: open, seen from above; five outer petals and five inner, each shaded into the cup, in a rubric
    # wash; the heart cross-hatched; a fine printed curl at its centre (ink, not a highlight)
    def rose(rx, ry, r, rot):
        def petal(px, py, pr, t_in, t_out, wash):
            m = p.ellipse(px - pr, py - pr, px + pr, py + pr)
            cup = lambda q: t_out + (t_in - t_out) * np.clip(1 - np.hypot(q.X - rx, q.Y - ry) / (r * 1.05), 0, 1) ** 1.2
            p.region(m, cup, ang=lambda q: np.degrees(np.arctan2(q.Y - ry, q.X - rx)) + 90, sp=1.05, wav=0.25, cross=0)
            p.wash(m, "rubric", wash)
            p.outline(m, 0.75)
        for i in range(5):
            a = rot + i * 2 * math.pi / 5
            petal(rx + math.cos(a) * r * 0.48, ry + math.sin(a) * r * 0.48, r * 0.56, 0.3, 0.0, 0.8)
        for i in range(5):
            a = rot + math.pi / 5 + i * 2 * math.pi / 5
            petal(rx + math.cos(a) * r * 0.26, ry + math.sin(a) * r * 0.26, r * 0.38, 0.4, 0.08, 0.9)
        core = p.ellipse(rx - r * 0.3, ry - r * 0.3, rx + r * 0.3, ry + r * 0.3)
        p.region(core, 0.7, ang=math.degrees(rot), sp=1.0, wav=0.2, cross=1)
        p.wash(core, "rubric", 0.85)
        p.outline(core, 0.75)
    for k, a in enumerate(ROSES):
        th = math.radians(a)
        r = stem(0.0, th) + 1.0
        rose(cx + r * math.cos(th), cy + r * math.sin(th), 11.0 if a == 90 else 10.0, th + k)
    return p.render(out=(N, N))

def beam(deg):
    """The gilt beam on its boss, a tongue standing up from the pivot (it leans with the beam), tipped right-down
    by deg; drawn in place at that angle so it stays crisp (no rotation at run time)."""
    W, H = BEAM_W, BEAM_H
    c = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
    cx, cy = W / 2, H / 2
    a = math.radians(deg); ca, sa = math.cos(a), math.sin(a)
    def at(s, o=0.0): return (cx + ca * s - sa * o, cy + sa * s + ca * o)
    L = ARM + 4
    # the tongue: a slim spear-head standing up from the pivot, square to the beam
    d.polygon(P([at(-2.6, -4), at(2.6, -4), at(0, -19)]), fill=INKA)
    d.polygon(P([at(-1.2, -5), at(1.2, -5), at(0, -16.5)]), fill=GILT)
    for wd, col in ((6.4, INKA), (3.8, GILT)):
        d.line(P([at(-L), at(L)]), fill=col, width=int(wd * SS))
    d.line(P([at(-L + 2, -1.2), at(L - 2, -1.2)]), fill=(236, 206, 140, 180), width=int(0.7 * SS))
    for s in (-1, 1):   # rounded ends; a collar each side of the boss
        x, y = at(s * L); ell(d, x, y, 3.2, fill=INKA); ell(d, x, y, 1.9, fill=GILT)
        x, y = at(s * 14); d.line(P([at(s * 14, -3.6), at(s * 14, 3.6)]), fill=INKA, width=int(1.2 * SS))
    ell(d, cx, cy, 7, fill=GILT, outline=INKA, width=int(1.3 * SS))
    ell(d, cx, cy, 2.6, fill=WASH["rubric"] + (255,), outline=INKA, width=int(0.5 * SS))
    return c.resize((W, H), Image.LANCZOS)

def cap(col):
    """The knob at a beam end, in its side's colour: the banner's cords meet here."""
    N = 14
    c = Image.new("RGBA", (N * SS, N * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
    m = N / 2
    lozenge(d, m * SS, m * SS, 6.6 * SS); lozenge(d, m * SS, m * SS, 5.0 * SS, fill=col + (255,))
    lozenge(d, (m - 1.0) * SS, (m - 1.4) * SS, 1.6 * SS, fill=(255, 230, 200, 120))
    return c.resize((N, N), Image.LANCZOS)

RIB_W, RIB_H = 210, 34                # the score ribbon (r6: wider): band 26..184 x 1..25, ends behind it to the cell's edges

def ribbon():
    """The score ribbon, 210 x 34: a rubric band (rows 1..25) in front; behind it at each end a lower piece
    with a deep swallowtail cut, joined to the band by a dark fold."""
    W, H = RIB_W, RIB_H
    p = Plate(W, H, k=6.0, seed=11, spmul=1.0)
    bx0, bx1, by0, by1 = 26, W - 26, 1, 25
    for s in (-1, 1):   # the ends, behind and lower, swallow-tailed
        xo = 0.5 if s < 0 else W - 0.5
        xi = bx0 + 8 if s < 0 else bx1 - 8
        e = p.poly([(xi, 8), (xo, 8), (xo - s * 11, 20.5), (xo, 33), (xi, 33)])
        p.region(e, lambda q, s=s: 0.30 + 0.25 * np.clip(np.abs(q.X - W / 2) / (W / 2), 0, 1), ang=90, sp=2.0, cross=0)
        p.wash(e, "rubric", 0.85); p.outline(e, 0.9)
        p.stroke([(xi, 11.2), (xo - s * 2.5, 11.2)], 0.3); p.stroke([(xi, 29.8), (xo - s * 2.5, 29.8)], 0.3)
    band = p.rect(bx0, by0, bx1, by1)
    p.region(band, vgrad(by0, 0.05, by1, 0.22), ang=0, sp=2.4, cross=0)
    p.wash(band, "rubric", 0.95); p.outline(band, 1.0)
    for s in (-1, 1):   # the folds: the band turns under into the ends
        x = bx0 if s < 0 else bx1
        f = p.poly([(x, by1), (x - s * 8, 33), (x - s * 8, by1)])
        p.region(f, 0.9, ang=45, sp=1.4, cross=1); p.outline(f, 0.7)
    p.stroke([(bx0 + 3, by0 + 2.6), (bx1 - 3, by0 + 2.6)], 0.35); p.stroke([(bx0 + 3, by1 - 2.6), (bx1 - 3, by1 - 2.6)], 0.35)
    return p.render(out=(W, H))

HOLE_W, HOLE_H, HOLE_IN = 146, 200, 40   # r6 fix: the tuck mask's cell; the banner's box starts HOLE_IN px in

def hole(ban):
    """r6 fix: a mask that is opaque everywhere but under the banner's cloth (the slat and cords too), so a
    ribbon tail laid under the banner doesn't show through its light wash."""
    a = np.asarray(ban.getchannel("A"), np.float32)
    m = np.full((HOLE_H, HOLE_W), 255.0, np.float32)
    m[:BAN_H, HOLE_IN:HOLE_IN + BAN_W] = np.clip(255 - a * 4, 0, 255)
    out = Image.new("RGBA", (HOLE_W, HOLE_H), (255, 255, 255, 0))
    out.putalpha(Image.fromarray(m.astype(np.uint8)))
    return out

def device_rule():
    """64 x 8: a fine ink line each side of the mark (a 30 px gap), ending in a small gilt lozenge."""
    W, H = 64, 8
    c = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
    for s in (-1, 1):
        a, b = W / 2 + s * 15, W / 2 + s * 26
        d.line(P([(a, 4), (b, 4)]), fill=INKA, width=int(0.9 * SS))
        lozenge(d, (W / 2 + s * 29) * SS, 4 * SS, 3.4 * SS); lozenge(d, (W / 2 + s * 29) * SS, 4 * SS, 2.0 * SS, fill=GILT)
    return c.resize((W, H), Image.LANCZOS)

# a banner's cell geometry (Lua's G.plate mirrors these)
CL_X0, CL_X1, CL_TOP, CL_BOT, NOTCH = 4, BAN_W - 4, 12, 150, 11     # the cloth; the notch's apex at CL_BOT - NOTCH = 139
PANEL0, PANEL1 = 16, 76                                     # the head panel, in the side's colour
PATCH_W, PATCH_H = 78, (30, 44)                             # the name's patch (r6: the banner's colour): one line, two lines;
PATCH_STEP = 84                                             # AD: 78 wide in the 97 px panel, 9.5 px of colour each side
BODY_WASH = 0.52                                            # the body's light wash of the side's colour (r6: r4's, AD): a light,
BODY_TINT = {"horde": (214, 92, 92), "alliance": (96, 136, 216)}  # clean tint (red/blue over warm paper go brown/grey)
PATCH_SHADE = 0.80                                          # r6: the patch, a touch deeper than its panel (same colour)

def stitch(d, y, x0, x1, col=GILT, dash=2.2, gap=1.6, w=0.8):
    x = x0
    while x < x1:
        d.line(P([(x, y), (min(x + dash, x1), y)]), fill=col, width=int(w * SS))
        x += dash + gap

def banner(side, seed=9):
    """A vellum banner on a gilt slat, swallow-tailed, 96 x 152. Its head panel (the side's colour, hatched
    like the rest, so it reads as painted cloth) holds the crest's roundel and the name between two gilt
    stitched lines; the trim and cords are in the side's colour. The cords meet at (48, 2), the beam end."""
    col = SIDES[side]
    p = Plate(BAN_W, BAN_H, k=4.0, seed=seed, spmul=1.0)
    x0, x1, top, bot, notch = CL_X0, CL_X1, CL_TOP, CL_BOT, NOTCH
    pts = [(x0, top)]
    n = 24
    for i in range(n + 1):
        pts.append((x1 + 0.9 * math.sin(i * 0.6), top + (bot - top) * i / n))
    pts += [((x0 + x1) / 2, bot - notch)]
    for i in range(n, -1, -1):
        pts.append((x0 + 0.9 * math.sin(i * 0.6 + 1), top + (bot - top) * i / n))
    m = p.poly(pts)
    edge = lambda q: np.clip(1 - np.minimum(q.X - x0, x1 - q.X) / 7, 0, 1)
    tail = lambda q: np.clip((q.Y - (bot - notch - 2)) / 10, 0, 1)
    fold = lambda q: 0.26 * np.maximum(edge(q), tail(q) * 0.6)
    p.region(m, fold, ang=90, sp=2.6, wav=0.4, cross=0)
    p.outline(m, 1.0)
    hb = p.rect(x0 + 0.5, PANEL0, x1 - 0.5, PANEL1)
    p.region(hb, lambda q: 0.10 + 0.10 * edge(q), ang=0, sp=2.4, wav=0.3, cross=0)
    p.wash(hb, col, 0.97)
    # the body below the panel: a light wash of the side's colour, so the device sits on the cloth, not the page
    body = m * p.rect(x0, PANEL1, x1 + 2, bot + 1)
    p.wash(body, BODY_TINT.get(side, tuple(int(c + (255 - c) * 0.5) for c in col)), BODY_WASH)
    p.stroke([(x0 + 1, PANEL1), (x1 - 1, PANEL1)], 0.9)
    sl = p.rect(x0 - 1, 7, x1 + 1, 16)
    p.region(sl, vgrad(7, 0.15, 16, 0.55), ang=0, sp=2.4, cross=0)
    p.outline(sl, 1.0)
    p.wash(sl, "gilt", 0.6)
    im = p.render(out=(BAN_W * SS, BAN_H * SS))
    d = ImageDraw.Draw(im)
    C = col + (255,)
    cxm = BAN_W / 2
    # the trim: a band of the side's colour inside the cloth's edges, down the sides and round the tails
    tr = [(x0 + 3.2, PANEL1 + 1.5), (x0 + 3.2, bot - 3.4), (cxm, bot - notch - 3.4), (x1 - 3.2, bot - 3.4), (x1 - 3.2, PANEL1 + 1.5)]
    d.line(P(tr), fill=C, width=int(1.6 * SS), joint="curve")
    # the body's gilt stitching, as the panel's: down the sides inside the trim and round the tails
    si = 6.2
    st = [(x0 + si, PANEL1 + 3), (x0 + si, bot - 7.6), (cxm, bot - notch - 7.0), (x1 - si, bot - 7.6), (x1 - si, PANEL1 + 3)]
    for (ax, ay), (bx, by) in zip(st, st[1:]):
        L = math.hypot(bx - ax, by - ay); t = 0.0
        while t < L:
            u0, u1 = t / L, min(t + 2.2, L) / L
            d.line(P([(ax + (bx - ax) * u0, ay + (by - ay) * u0), (ax + (bx - ax) * u1, ay + (by - ay) * u1)]), fill=GILT, width=int(0.9 * SS))
            t += 3.8
    # the cords, in the side's colour with an ink edge, from the slat's ends to the beam end
    for xe in (x0 + 4, x1 - 4):
        d.line(P([(xe, 7.5), (cxm, 2)]), fill=INKA, width=int(1.9 * SS))
        d.line(P([(xe, 7.5), (cxm, 2)]), fill=C, width=int(1.0 * SS))
    return im.resize((BAN_W, BAN_H), Image.LANCZOS)

def patch(side, h, seed=0):
    """The name's patch (r6): cloth of the banner's own colour, a touch deeper than the panel, with a fine plain
    weave (warp and weft threads a shade apart, slubs here and there), a soft fold of shade at its edge, a gilt
    running stitch 2.6 px in, and a shadow under
    it down-right so it sits on the cloth. Cell = patch + 4 px, patch at (1, 1)."""
    W, H = PATCH_W, h
    CW, CH = W + 4, H + 4
    rng = np.random.default_rng(seed)
    # the shadow: the patch's shape offset (1, 1.5), blurred a little
    sh = Image.new("L", (CW * SS, CH * SS), 0)
    ImageDraw.Draw(sh).rounded_rectangle([2.0 * SS, 2.5 * SS, (W + 2.0) * SS, (H + 2.5) * SS], radius=int(1.2 * SS), fill=255)
    from PIL import ImageFilter
    sh = np.asarray(sh.filter(ImageFilter.GaussianBlur(1.2 * SS)).resize((CW, CH), Image.LANCZOS), np.float32) / 255
    # the linen at 1:1: base colour, threads every px (warp columns, weft rows), each with its own tone
    col = np.array([c * PATCH_SHADE for c in SIDES[side]], np.float32)
    warp = rng.normal(0, 1, W); weft = rng.normal(0, 1, H)
    yy, xx = np.mgrid[0:H, 0:W]
    over = ((xx + yy) % 2 == 0)                        # plain weave: warp over on one diagonal, weft on the other
    t = np.where(over, warp[xx], weft[yy]) * 5.0 - np.where(over, 2.0, -2.0)
    t += rng.normal(0, 1.6, (H, W))                    # fibre noise
    slub = np.zeros((H, W)); 
    for _ in range(6):                                  # a few slubs: short thick bits of weft
        r0, c0 = rng.integers(2, H - 2), rng.integers(4, W - 14); slub[r0, c0:c0 + rng.integers(5, 12)] = -6
    t += slub
    ed = np.minimum(np.minimum(xx + 0.5, W - 0.5 - xx), np.minimum(yy + 0.5, H - 0.5 - yy))
    t -= np.clip(1 - ed / 2.5, 0, 1) * 16                  # the turned-under edge, a shade darker
    lin = np.clip(col[None, None, :] * (1 + t[..., None] * 0.014), 0, 255)   # the weave as shade of the cloth's own colour
    out = np.zeros((CH, CW, 4), np.float32)
    out[..., :3] = (20, 10, 4); out[..., 3] = sh * 170
    m = Image.new("L", (W * SS, H * SS), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, W * SS - 1, H * SS - 1], radius=int(1.2 * SS), fill=255)
    m = np.asarray(m.resize((W, H), Image.LANCZOS), np.float32) / 255
    sub = out[1:1 + H, 1:1 + W]
    a0 = sub[..., 3:4] / 255
    sub[..., :3] = lin * m[..., None] + sub[..., :3] * (1 - m[..., None])
    sub[..., 3] = 255 * (m + a0[..., 0] * (1 - m))
    im = Image.fromarray(out.clip(0, 255).astype(np.uint8))
    # the running stitch, at SS: gilt thread dashes, ink-edged so it reads as thread
    st = Image.new("RGBA", (CW * SS, CH * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(st)
    sc = GILT
    inset = 2.6
    x0, y0, x1, y1 = 1 + inset, 1 + inset, 1 + W - inset, 1 + H - inset
    path = [(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)]
    for (ax, ay), (bx, by) in zip(path, path[1:]):
        L = math.hypot(bx - ax, by - ay); n = max(1, round(L / 4.0)); stp = L / n
        for i in range(n):
            u0, u1 = (i * stp + 0.6) / L, (i * stp + 0.6 + 2.4) / L
            pa = (ax + (bx - ax) * u0, ay + (by - ay) * u0); pb = (ax + (bx - ax) * u1, ay + (by - ay) * u1)
            d.line(P([pa, pb]), fill=(60, 34, 14, 110), width=int(1.6 * SS))
            d.line(P([pa, pb]), fill=sc, width=int(1.0 * SS))
    im.alpha_composite(st.resize((CW, CH), Image.LANCZOS))
    return im

# ---------------------------------------------------------------- marks (Plate units = 1 px of the cell)
def sword(p, x0, y0, x1, y1, w=6, wash="slate", guard=1.9):
    a = math.atan2(y1 - y0, x1 - x0); ca, sa = math.cos(a), math.sin(a)
    L = math.hypot(x1 - x0, y1 - y0)
    def pt(s, o): return (x0 + ca * s - sa * o, y0 + sa * s + ca * o)
    blade = p.poly([pt(L * 0.3, -w / 2), pt(L * 0.88, -w / 2), pt(L, 0), pt(L * 0.88, w / 2), pt(L * 0.3, w / 2)])
    p.region(blade, 0.2, ang=math.degrees(a) + 90, sp=2.2, cross=0); p.wash(blade, wash, 0.45); p.outline(blade, 1.0)
    p.stroke([pt(L * 0.32, 0), pt(L * 0.86, 0)], 0.5)
    g = p.poly([pt(L * 0.25, -w * guard), pt(L * 0.31, -w * guard), pt(L * 0.31, w * guard), pt(L * 0.25, w * guard)])
    p.region(g, 0.5, ang=math.degrees(a), sp=2.0); p.wash(g, "ochre", 0.7); p.outline(g, 1.0)
    grip = p.poly([pt(L * 0.08, -w * 0.38), pt(L * 0.25, -w * 0.38), pt(L * 0.25, w * 0.38), pt(L * 0.08, w * 0.38)])
    p.region(grip, 0.75, ang=math.degrees(a) + 60, sp=1.8); p.outline(grip, 0.9)
    cx, cy = pt(L * 0.04, 0)
    pm = p.ellipse(cx - w * 0.55, cy - w * 0.55, cx + w * 0.55, cy + w * 0.55)
    p.region(pm, 0.4, ang=45, sp=2.0); p.wash(pm, "ochre", 0.7); p.outline(pm, 0.9)

def skull(p, cx, cy, s):
    """A bone-pale skull, s = its width; cranium, jaw with teeth, dark sockets and nose."""
    cr = p.ellipse(cx - s / 2, cy - s * 0.55, cx + s / 2, cy + s * 0.35)
    jaw = p.poly([(cx - s * 0.3, cy + s * 0.12), (cx + s * 0.3, cy + s * 0.12), (cx + s * 0.26, cy + s * 0.52), (cx - s * 0.26, cy + s * 0.52)])
    m = np.maximum(cr, jaw)
    p.region(m, glow(cx - s * 0.15, cy - s * 0.25, s * 0.8, 0.0, 0.14), ang=100, sp=2.0, cross=0)
    p.wash(m, (238, 222, 190), 0.95)
    p.outline(m, max(0.9, s / 26))
    for sx in (-1, 1):
        e = p.ellipse(cx + sx * s * 0.2 - s * 0.14, cy - s * 0.12, cx + sx * s * 0.2 + s * 0.14, cy + s * 0.14)
        p.region(e, 0.95, ang=45, sp=1.4, cross=1)
    nose = p.poly([(cx, cy + s * 0.12), (cx - s * 0.07, cy + s * 0.27), (cx + s * 0.07, cy + s * 0.27)])
    p.region(nose, 0.95, ang=0, sp=1.4, cross=1)
    for k in range(-2, 3):
        x = cx + k * s * 0.1
        p.stroke([(x, cy + s * 0.34), (x, cy + s * 0.5)], max(0.5, s / 50))
    p.stroke([(cx - s * 0.26, cy + s * 0.34), (cx + s * 0.26, cy + s * 0.34)], max(0.5, s / 50))

def grudge_mark():
    """The grudge mark for a foe of unknown class: a skull over two crossed blades, on a hatched field."""
    N = 64
    p = Plate(N, N, k=6.0, seed=5, spmul=1.0)
    fld = p.ellipse(0, 0, N, N)
    p.region(fld, lambda q: 0.04 + 0.12 * np.clip(np.hypot(q.X - 32, q.Y - 32) / 32, 0, 1) ** 2, ang=0, sp=2.6, wav=0.5, cross=0)
    sword(p, 9, 56, 55, 8, 4.6, guard=1.7)
    sword(p, 55, 56, 9, 8, 4.6, guard=1.7)
    skull(p, 32, 33, 26)
    im = p.render(out=(N, N))
    mk = Image.new("L", (N * SS, N * SS), 0)
    ImageDraw.Draw(mk).ellipse([0, 0, N * SS - 1, N * SS - 1], fill=255)
    mk = np.asarray(mk.resize((N, N), Image.LANCZOS), np.float32) / 255
    a = np.asarray(im).copy()
    a[..., 3] = (a[..., 3].astype(np.float32) * mk).astype(np.uint8)
    return Image.fromarray(a)

def win_mark():
    p = Plate(22, 22, k=8.0, seed=6, spmul=0.8)
    sword(p, 11, 21.5, 11, 0.5, 4.6, guard=1.7)
    return p.render(out=(22, 22))

def loss_mark():
    p = Plate(22, 22, k=8.0, seed=7, spmul=0.8)
    skull(p, 11, 11.5, 17)
    return p.render(out=(22, 22))

def mug(p, cx, cy, s, tilt, flip=1):
    """A foaming tankard, s = the height of its body, tilted by tilt degrees; flip -1: the handle on the left."""
    a = math.radians(tilt); ca, sa = math.cos(a), math.sin(a)
    def pt(x, y): x *= flip * s; y *= s; return (cx + ca * x - sa * y, cy + sa * x + ca * y)
    def arc(r0, r1): return [pt(0.36 + r0 * math.sin(math.pi * k / 12), 0.04 - r1 * math.cos(math.pi * k / 12)) for k in range(13)]
    ring = p.poly(arc(0.32, 0.31) + arc(0.17, 0.17)[::-1])
    p.region(ring, 0.35, ang=45, sp=2.0, cross=0); p.wash(ring, "ochre", 0.75); p.outline(ring, 1.0)
    body = p.poly([pt(-0.38, -0.42), pt(0.38, -0.42), pt(0.42, 0.5), pt(-0.42, 0.5)])
    p.region(body, 0.16, ang=tilt + 90, sp=2.4, cross=0); p.wash(body, "gilt", 0.8); p.outline(body, 1.1)
    for x in (-0.14, 0.14): p.stroke([pt(x, -0.3), pt(x * 1.1, 0.4)], 0.7)
    for y in (0.36, 0.44): p.stroke([pt(-0.4, y), pt(0.4, y)], 0.6)
    foam = None
    for x, y, r in ((-0.36, -0.46, 0.17), (-0.12, -0.55, 0.21), (0.15, -0.54, 0.2), (0.37, -0.45, 0.16), (0.0, -0.42, 0.2)):
        q = pt(x, y); e = p.ellipse(q[0] - r * s, q[1] - r * s, q[0] + r * s, q[1] + r * s)
        foam = e if foam is None else np.maximum(foam, e)
    p.region(foam, 0.03, ang=100, sp=2.4, cross=0); p.wash(foam, (248, 238, 214), 1.0); p.outline(foam, 1.0)

def mugs_mark():
    """Two mugs meeting, on the grudge mark's hatched field."""
    N = 64
    p = Plate(N, N, k=6.0, seed=11, spmul=1.0)
    fld = p.ellipse(0, 0, N, N)
    p.region(fld, lambda q: 0.04 + 0.12 * np.clip(np.hypot(q.X - 32, q.Y - 32) / 32, 0, 1) ** 2, ang=0, sp=2.6, wav=0.5, cross=0)
    mug(p, 21.5, 35, 23, 12, -1)
    mug(p, 42.5, 35, 23, -12, 1)
    im = p.render(out=(N, N))
    mk = Image.new("L", (N * SS, N * SS), 0)
    ImageDraw.Draw(mk).ellipse([0, 0, N * SS - 1, N * SS - 1], fill=255)
    a = np.asarray(im).copy()
    a[..., 3] = (a[..., 3].astype(np.float32) * np.asarray(mk.resize((N, N), Image.LANCZOS), np.float32) / 255).astype(np.uint8)
    return Image.fromarray(a)

def log_mug():
    p = Plate(22, 22, k=8.0, seed=12, spmul=0.8)
    mug(p, 9.5, 13, 14, 0, 1)
    return p.render(out=(22, 22))

def main():
    out = sys.argv[1]
    if "--mugs" in sys.argv:
        f = os.path.join(out, "grudge-plate.tga")
        sh = Image.open(f).convert("RGBA")
        sh.paste(mugs_mark(), (0, 384)); sh.paste(log_mug(), (64, 384))
        sh.save(f, compression="tga_rle")
        return
    sh = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    sh.alpha_composite(frame(), (0, 0))
    sh.alpha_composite(frame(post=False), (160, 120))
    rb = ribbon()
    sh.alpha_composite(rb, (160, 40))
    sil = Image.new("RGBA", rb.size, (255, 255, 255, 0)); sil.putalpha(rb.getchannel("A"))
    sh.alpha_composite(sil, (160, 80))
    sh.alpha_composite(device_rule(), (336, 16))
    bn = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    for i, k in enumerate(SIDE_ORDER):
        sh.alpha_composite(cap(SIDES[k]), (336 + 16 * i, 0))
        bn.alpha_composite(banner(k, seed=9 + i), (BAN_W * i, 0))
        bn.alpha_composite(patch(k, PATCH_H[0], seed=30 + i), (PATCH_STEP * i, 160))
        bn.alpha_composite(patch(k, PATCH_H[1], seed=40 + i), (PATCH_STEP * i, 200))
    bn.alpha_composite(hole(bn.crop((0, 0, BAN_W, BAN_H))), (0, 256))
    sh.alpha_composite(grudge_mark(), (0, 288))
    sh.alpha_composite(win_mark(), (64, 288)); sh.alpha_composite(loss_mark(), (86, 288))
    sh.alpha_composite(mugs_mark(), (0, 384)); sh.alpha_composite(log_mug(), (64, 384))
    sh.save(os.path.join(out, "grudge-plate.tga"), compression="tga_rle")
    bn.save(os.path.join(out, "grudge-banners.tga"), compression="tga_rle")
    bm = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    for i, a in enumerate(ANGLES):
        bm.alpha_composite(beam(a), (0, 128 * i))
    bm.save(os.path.join(out, "grudge-beam.tga"), compression="tga_rle")
    if "--sheet" in sys.argv:
        from engrave import paper
        bg = paper(1536 * 2, 512 * 2).convert("RGBA")
        three = Image.new("RGBA", (1536, 512), (0, 0, 0, 0))
        for i, im in enumerate((sh, bn, bm)):
            three.alpha_composite(im, (512 * i, 0))
        bg.alpha_composite(three.resize((1536 * 2, 1024), Image.NEAREST))
        bg.save(sys.argv[sys.argv.index("--sheet") + 1])

if __name__ == "__main__":
    main()
