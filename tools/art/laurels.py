"""Laurel art (3.9.0): Art/book/medal.tga and Art/book/laurels.tga.

medal.tga, 512 x 128: the bare medallion per tier, 128 px cells: common | uncommon | rare | reach (not yet
  earned). The face's radius is 42 px in the cell (MED_FACE in ChronBattle.lua); the rare wreath reaches 60.
medal-arc.tga, 1024 x 512: progress arcs and the chosen ring (arcs() below).
laurels.tga, 1024 x 512: one emblem per laurel, white on alpha, 128 px cells (8 across), drawn over the
  medallion and tinted by tier in Lua. Each emblem keeps inside a 30 px radius of its cell's centre, and is
  built from bold shapes so it still reads on a 15 px medallion.
Run from the repo root: python tools/art/laurels.py"""
import math, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "art"))
import medal as MD
CELL, U = 128, 8
ORDER = ["banner", "raiser", "tireless", "unmoved", "sword", "handful", "runaway", "odds",
         "every", "nick", "raisers", "holder", "round", "AB", "*", "any",
         "unfallen", "blade", "mender", "hand", "ten", "dear", "feud", "bitter",
         "firstwin", "veteran", "unbroken"]

class Pen:
    """Draw in emblem units: (0, 0) the centre, +-14 the reach (x 2.1 px in the cell)."""
    def __init__(s):
        s.m = Image.new("L", (CELL * U, CELL * U), 0); s.d = ImageDraw.Draw(s.m); s.k = 2.1 * U
    def P(s, pts): c = CELL * U / 2; return [(c + x * s.k, c + y * s.k) for x, y in pts]
    def poly(s, pts, f=255): s.d.polygon(s.P(pts), fill=f)
    def line(s, pts, w, f=255): s.d.line(s.P(pts), fill=f, width=max(1, int(w * s.k)), joint="curve")
    def disc(s, x, y, r, f=255): (a, b), = s.P([(x, y)]); s.d.ellipse([a - r * s.k, b - r * s.k, a + r * s.k, b + r * s.k], fill=f)
    def ring(s, x, y, r, w, f=255): (a, b), = s.P([(x, y)]); s.d.ellipse([a - r * s.k, b - r * s.k, a + r * s.k, b + r * s.k], outline=f, width=max(1, int(w * s.k)))
    def rect(s, x0, y0, x1, y1, f=255): s.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], f)
    def done(s): return s.m.filter(ImageFilter.GaussianBlur(0.25 * U)).resize((CELL, CELL), Image.LANCZOS)

def rot(pts, a, ox=0, oy=0):
    c, s_ = math.cos(a), math.sin(a)
    return [(ox + x * c - y * s_, oy + x * s_ + y * c) for x, y in pts]
def flag(p, x, y, h=22, w=11, cut=True, wave=0.0):
    """A banner on a pole whose foot is (x, y): pole, finial, a swallow-tailed cloth to the right."""
    p.rect(x - 0.9, y - h, x + 0.9, y)
    p.poly([(x, y - h - 3.2), (x + 1.6, y - h - 0.4), (x - 1.6, y - h - 0.4)])
    t, b = y - h + 0.6, y - h + 0.6 + w * 1.25
    p.poly([(x + 0.9, t), (x + w, t + wave), (x + w, b + wave), (x + w * 0.55, b - w * 0.42 + wave * 0.5), (x + 0.9, b)])
    if cut: p.poly([(x + w * 0.45, t + w * 0.42), (x + w * 0.62, t + w * 0.62), (x + w * 0.45, t + w * 0.82), (x + w * 0.28, t + w * 0.62)], 0)
def sword(p, a=0.0, L=26, x=0, y=0, bw=1.7):
    y0 = -L / 2
    parts = [[(0, y0), (bw, y0 + 3.5), (bw * 0.85, y0 + L * 0.64), (-bw * 0.85, y0 + L * 0.64), (-bw, y0 + 3.5)],
             [(-5.2, y0 + L * 0.62), (5.2, y0 + L * 0.62), (4.4, y0 + L * 0.62 + 2.2), (-4.4, y0 + L * 0.62 + 2.2)],
             [(-1.3, y0 + L * 0.62 + 2.2), (1.3, y0 + L * 0.62 + 2.2), (1.3, y0 + L * 0.9), (-1.3, y0 + L * 0.9)]]
    for q in parts: p.poly(rot(q, a, x, y))
    (px, py), = rot([(0, y0 + L * 0.95)], a, x, y); p.disc(px, py, 2.0)
def shield(p, x=0, y=0, s=1.0, cut=None):
    pts = [(x - 9 * s, y - 10 * s), (x + 9 * s, y - 10 * s), (x + 9 * s, y + 1 * s), (x + 5 * s, y + 8 * s), (x, y + 12 * s), (x - 5 * s, y + 8 * s), (x - 9 * s, y + 1 * s)]
    p.poly(pts)
    if cut: cut(p)

E = {}
def em(key):
    def reg(fn): E[key] = fn; return fn
    return reg

@em("banner")          # Banner raised: one banner planted on a mound
def _(p):
    p.poly([(-12, 13), (12, 13), (6, 9), (-6, 9)]); flag(p, -3, 10, h=21, w=12)
@em("raiser")          # Banner raiser: three banners
def _(p):
    p.rect(-13, 11, 13, 13.5)
    for x, h in ((-9, 17), (-1, 21), (7, 17)): flag(p, x, 11, h=h, w=6.6, cut=False)
@em("tireless")        # Tireless banner: five banners fanned from one foot
def _(p):
    p.disc(0, 12, 3)
    for a in (-44, -22, 0, 22, 44):
        r = math.radians(a)
        p.line([(0, 12), (24 * math.sin(r), 12 - 24 * math.cos(r))], 1.6)
        tx, ty = 24 * math.sin(r), 12 - 24 * math.cos(r)
        q = [(0, 0), (6.5, 1.5), (5.0, 4.0), (6.5, 6.5), (0, 6.5)]
        p.poly(rot(q, r, tx, ty))
@em("unmoved")         # Unmoved: a shield on a base mark (a ringed plinth)
def _(p):
    p.poly([(-13, 13.5), (13, 13.5), (10, 9.5), (-10, 9.5)])
    shield(p, 0, -2, 1.05, cut=lambda p: (p.rect(-1.2, -11, 1.2, 9, 0), p.rect(-9, -4.2, 9, -1.8, 0)))
@em("sword")           # Sword and shield: an upright sword, a round shield before it
def _(p):
    sword(p, math.radians(40), 35, 0, 0, 2.1)
    p.disc(-1, 2, 8.6, 0); p.disc(-1, 2, 7.4); p.ring(-1, 2, 4.6, 0.9, 0); p.disc(-1, 2, 1.6, 0)
@em("handful")         # By a handful: a balance, its two pans nearly level
def _(p):
    p.rect(-1.2, -12, 1.2, 11); p.poly([(-7, 13.5), (7, 13.5), (4, 10.5), (-4, 10.5)])
    p.line([(-13, -7.5), (13, -6.5)], 1.8); p.disc(0, -12.5, 2.0)
    for x, y in ((-11.5, -7.4), (11.5, -6.6)):
        p.line([(x, y), (x - 4, y + 9)], 0.7); p.line([(x, y), (x + 4, y + 9)], 0.7)
        p.poly([(x - 6, y + 9), (x + 6, y + 9), (x + 3.5, y + 12), (x - 3.5, y + 12)])
@em("runaway")         # Runaway: a horse's head at full stretch, mane flying (the Stables)
def _(p):
    p.poly([(-9, 13), (-4, 2), (-3, -5), (1, -11), (3, -14), (4.5, -10.5), (8, -9), (13, -3), (13.5, 0), (11, 1.5), (6, -1),
            (3, 2), (2, 8), (3, 13)])
    for i in range(4):
        y = -10 + i * 5.2
        p.poly([(-3 - i * 1.4, y), (-10 - i * 1.6, y + 1.8), (-4 - i * 1.4, y + 4)])
    p.disc(5.2, -6.5, 1.1, 0)
@em("odds")            # Against the odds: a score climbing from far behind, an arrow up past it
def _(p):
    p.rect(-14, 11.5, 14, 13.5)
    for x, h in ((-11, 4), (-4, 9), (3, 15)): p.rect(x, 11.5 - h, x + 5, 11.5)
    p.line([(-13, 0), (-4, -4), (2, -3), (9, -11)], 2.4)
    p.poly([(4.5, -13), (13, -15), (11, -6.5)])
@em("every")           # Every banner: five small banners in a ring
def _(p):
    p.ring(0, 0, 4, 1.4)
    for i in range(5):
        a = -math.pi / 2 + i * 2 * math.pi / 5
        x, y = 10.5 * math.cos(a), 10.5 * math.sin(a) + 4.2
        flag(p, x - 1.5, y, h=9, w=4.8, cut=False)
@em("nick")            # In the nick of time: an hourglass, the last grains falling
def _(p):
    p.rect(-10, -14, 10, -11.5); p.rect(-10, 11.5, 10, 14)
    p.line([(-8, -11.5), (-8, 11.5)], 1.0); p.line([(8, -11.5), (8, 11.5)], 1.0)
    p.poly([(-7, -11.5), (7, -11.5), (1.2, -1), (-1.2, -1)])
    p.poly([(-1.2, 1), (1.2, 1), (7, 11.5), (-7, 11.5)])
    p.poly([(-5.5, -11.5), (5.5, -11.5), (2.2, -6.5), (-2.2, -6.5)], 0)
    p.poly([(-1.6, 6), (1.6, 6), (6.5, 11.5), (-6.5, 11.5)], 0); p.poly([(-4.5, 11.5), (4.5, 11.5), (0, 8.3)])
    p.line([(0, -1), (0, 8)], 0.6)
@em("raisers")         # Raiser of banners: one tall pole carrying three stepped pennants
def _(p):
    p.rect(-6.9, -12, -5.1, 14); p.poly([(-6, -15.5), (-4.4, -12), (-7.6, -12)])
    for i, w in enumerate((18, 14, 10)):
        y = -11 + i * 7.6
        p.poly([(-5.1, y), (-5.1 + w, y + 1.8), (-5.1 + w - 2.6, y + 3.4), (-5.1 + w, y + 5.2), (-5.1, y + 5.6)])
@em("holder")          # Holder of the Basin: a keep
def _(p):
    p.rect(-9, -6, 9, 13)
    for x in (-9, -3.5, 2, 7.5 - 0.5): p.rect(x, -10, x + 3.5 if x < 7 else 9, -6)
    p.rect(-13, -1, -9, 13); p.rect(9, -1, 13, 13)
    for x in (-13, 9): p.rect(x, -4, x + 1.6, -1); p.rect(x + 2.4, -4, x + 4, -1)
    p.poly([(-3.2, 13), (-3.2, 5), (0, 2), (3.2, 5), (3.2, 13)], 0)
    p.rect(-1, -3, 1, 1, 0)
@em("round")           # Round of the Basin: the five bases' marks round a ring
def _(p):
    p.ring(0, 0, 5.2, 1.5)
    marks = [
        lambda x, y: (p.poly([(x - 4.2, y - 1.6), (x + 4.2, y - 1.6), (x + 2.6, y + 0.4), (x + 1.2, y + 0.4), (x + 2.4, y + 3), (x - 2.4, y + 3), (x - 1.2, y + 0.4), (x - 2.6, y + 0.4)])),   # anvil (smithy)
        lambda x, y: (p.poly([(x - 3.5, y + 3.5), (x - 1.5, y - 1), (x, y - 3.8), (x + 1, y - 2.2), (x + 3.8, y - 1), (x + 3.8, y + 0.5), (x + 1, y), (x + 0.5, y + 3.5)])),   # horse (stables)
        lambda x, y: (p.poly([(x - 3.8, y - 2.2), (x + 3.8, y - 2.2), (x + 3, y + 1.8), (x - 3, y + 1.8)]), p.disc(x - 1.8, y + 2.6, 1.1), p.disc(x + 1.8, y + 2.6, 1.1)),   # cart (gold mine)
        lambda x, y: (p.poly([(x - 0.8, y + 3.8), (x + 0.8, y + 3.8), (x + 3.2, y - 3.6), (x + 1.2, y - 4), (x, y - 1.5), (x - 1.2, y - 4), (x - 3.2, y - 3.6)]), p.rect(x - 2.8, y - 0.2, x + 2.8, y + 1)),   # sheaf (farm)
        lambda x, y: (p.poly([(x - 4.2, y - 1.6), (x + 3.4, y - 1.6), (x + 3.4, y + 1.6), (x - 4.2, y + 1.6)]), p.rect(x + 3.4, y - 2.6, x + 4.6, y + 2.6),
                      [p.poly([(x - 3.8 + i * 1.6, y + 1.6), (x - 3 + i * 1.6, y + 2.8), (x - 2.2 + i * 1.6, y + 1.6)]) for i in range(4)]),   # saw (lumber mill)
    ]
    for i, mk in enumerate(marks):
        a = -math.pi / 2 + i * 2 * math.pi / 5
        mk(11 * math.cos(a), 11 * math.sin(a))
@em("unfallen")        # Unfallen: a closed helm, whole
def _(p):
    p.poly([(-10, -4), (-8, -11), (-3, -14.5), (3, -14.5), (8, -11), (10, -4), (10, 9), (6, 13.5), (-6, 13.5), (-10, 9)])
    p.rect(-8, -3.2, -1.2, -0.8, 0); p.rect(1.2, -3.2, 8, -0.8, 0)          # eye slits
    p.rect(-0.8, -14.5, 0.8, 13.5, 0)                                       # the crest ridge
    for y in (4, 7.5): p.rect(-5, y, -2, y + 1.4, 0); p.rect(2, y, 5, y + 1.4, 0)   # breaths
@em("blade")           # Foremost blade: a sword point down, crowned above its hilt (first among your side)
def _(p):
    sword(p, math.pi, 25, 0, 4.5, 2.2)
    p.poly([(-7.5, -7.5), (7.5, -7.5), (8.5, -15), (4.2, -11.5), (0, -16), (-4.2, -11.5), (-8.5, -15)])
    for x, y in ((-8.5, -15), (0, -16), (8.5, -15)): p.disc(x, y, 1.5)
    p.rect(-7.5, -9.2, 7.5, -7.9, 0)
@em("mender")          # Chief mender: an open hand, light rising from the palm
def _(p):
    p.poly([(-7, 14), (7, 14), (8, 5), (10.5, -1), (8.5, -2), (5.5, 2.5), (5.5, -8), (3.6, -8.5), (2.6, -2), (2.2, -10.5), (0.2, -10.8), (-0.4, -2), (-1.6, -9.6),
            (-3.5, -9.4), (-3.4, -1.5), (-5.6, -7), (-7.4, -6.6), (-7, 4)])
    p.disc(0, 5.5, 2.4, 0)
    for a in (-60, -30, 0, 30, 60): r = math.radians(a); p.line([(13.5 * math.sin(r) * 0 + 0, 0)], 0.1)
@em("hand")            # Heaviest hand: a mace
def _(p):
    a = math.radians(30)
    p.poly(rot([(-1.3, -2), (1.3, -2), (1.3, 15), (-1.3, 15)], a))
    p.poly(rot([(-2.4, 13), (2.4, 13), (2.4, 16), (-2.4, 16)], a))
    (hx, hy), = rot([(0, -7)], a); p.disc(hx, hy, 6.2)
    for k in range(8):
        b = k * math.pi / 4
        p.poly(rot([(-1.6, -5.5), (1.6, -5.5), (0, -10.2)], b, hx, hy))
@em("ten")             # Ten blows (redrawn, beta b9: the tally of ten squashed to "AnHn" at row size, and crossed
def _(p):              # blades read as a close button): one sword driven up and right, a burst of strikes at its point
    sword(p, math.radians(40), 26, -3.0, 3.5, 2.4)
    cx, cy = 6.0, -6.4
    for i in range(7):
        a = math.radians(-105 + i * 30)
        r1 = 10.0 if i % 2 == 0 else 7.6
        p.line([(cx + 3.4 * math.cos(a), cy + 3.4 * math.sin(a)), (cx + r1 * math.cos(a), cy + r1 * math.sin(a))], 1.9)
@em("dear")            # Dearly bought: a sword laid across a broken shield
def _(p):
    shield(p, 0, 0.5, 1.15)
    p.poly([(1.5, -12), (-1.5, -4), (2.5, 1), (-1, 8), (0.5, 14.5), (3.2, 8), (0, 1), (4, -4), (2.5, -12)], 0)
    a = math.radians(-62)
    p.line(rot([(0, -18), (0, 18)], a, 0, 1), 6.4, 0)
    sword(p, a, 33, 0, 1, 2.1)
@em("feud")            # Old feud: two axes crossed, their blades turned against each other
def _(p):
    for sgn in (-1, 1):
        a = sgn * math.radians(-36)
        p.poly(rot([(-1.0, -13), (1.0, -13), (1.0, 14), (-1.0, 14)], a))
        head = [(0, -13.5), (-sgn * 8.5, -16.5), (-sgn * 10.5, -10.5), (-sgn * 8.5, -4.5), (0, -7.5)]
        p.poly(rot(head, a))
        (ex, ey), = rot([(0, 14)], a); p.disc(ex, ey, 1.7)
@em("bitter")          # To the bitter end: a torn banner on a broken pole, still standing
def _(p):
    p.poly([(-10, 14), (10, 14), (6, 10.5), (-6, 10.5)])
    p.rect(-4.9, -6, -3.1, 11)
    p.poly([(-4.9, -6), (-3.1, -6), (-2.4, -8.5), (-3.6, -7.2), (-4.4, -9.4)])
    p.poly([(-3.1, -5), (9, -3.6), (6.5, -1.4), (10, 1.2), (6, 2.4), (8.4, 5.2), (-3.1, 4.4)])
    p.poly([(4, -2), (6, 0), (4.3, 1.6)], 0)
@em("firstwin")        # First victory: a laurel wreath, open at the top, tied at the foot
def _(p):
    R = 10.5
    for sgn in (-1, 1):
        pts = [(sgn * R * math.sin(math.radians(t)), R * math.cos(math.radians(t))) for t in range(10, 150, 5)]
        p.line(pts, 1.0)
        for i, t in enumerate(range(24, 150, 21)):
            r = math.radians(t)
            x, y = sgn * R * math.sin(r), R * math.cos(r)
            tang = math.atan2(-math.sin(r), sgn * math.cos(r))          # along the arc, toward the top
            for side in (-1, 1):
                ox, oy = 2.4 * math.cos(r) * sgn * side, -2.4 * math.sin(r) * side
                p.poly(rot([(0, -3.6), (1.5, 0), (0, 3.6), (-1.5, 0)], tang + math.pi / 2 + side * 0.5 * sgn, x + ox * 0.9, y + oy * 0.9))
    p.disc(0, R + 0.5, 2.0); p.poly([(-1, R), (-4.5, R + 4.5), (-2.4, R + 4.8)]); p.poly([(1, R), (4.5, R + 4.5), (2.4, R + 4.8)])
@em("veteran")         # Veteran: a round shield, notched and dented, many seasons old
def _(p):
    p.disc(0, 0, 13.5); p.ring(0, 0, 9.5, 1.2, 0); p.disc(0, 0, 3.2, 0); p.disc(0, 0, 1.6)
    p.poly([(9.5, -10.5), (14, -7), (8.5, -6.4)], 0); p.poly([(-12.6, 6), (-8.6, 8.6), (-13.6, 9.6)], 0)
    p.line([(-4, -11.5), (-1, -6.5), (-3, -4)], 0.8, 0)
    for k in range(6): b = k * math.pi / 3 + 0.3; p.disc(11.4 * math.cos(b), 11.4 * math.sin(b), 0.9, 0)
@em("unbroken")        # Unbroken: three links of chain, whole
def _(p):
    for i, (x, y) in enumerate(((-7.5, 7.5), (0, 0), (7.5, -7.5))):
        a = math.radians(-45)
        pts = [(math.cos(t) * 6.4, math.sin(t) * 3.8) for t in [k * math.pi / 18 for k in range(36)]]
        pts = rot(pts, a, x, y); p.poly(pts)
        inn = rot([(math.cos(t) * 3.8, math.sin(t) * 1.4) for t in [k * math.pi / 18 for k in range(36)]], a, x, y); p.poly(inn, 0)

@em("AB")              # fallback: Arathi's five keeps
def _(p):
    for i in range(5):
        a = -math.pi / 2 + i * 2 * math.pi / 5; x, y = 9.5 * math.cos(a), 9.5 * math.sin(a); h = 3.4
        p.poly([(x - h, y - h + 1.2), (x - h, y + h), (x + h, y + h), (x + h, y - h + 1.2), (x + h * 0.35, y - h + 1.2), (x + h * 0.35, y - h), (x - h * 0.35, y - h), (x - h * 0.35, y - h + 1.2)])
    p.ring(0, 0, 3.0, 1.2)
@em("*")               # fallback: the war banner
def _(p): flag(p, -5, 13, h=24, w=14)
@em("any")             # fallback: a sword
def _(p): sword(p, 0, 31, 0, 0.5, 2.1)

def build():
    disc = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
    MD.OUT, MD.U = 128, 16
    blank = lambda d, kind, cx, cy, s=1.0, f=255: None
    real = MD.emblem; MD.emblem = blank
    for col, fn in enumerate((MD.common, MD.uncommon, MD.rare, MD.reach)):
        disc.alpha_composite(fn(0), (col * 128, 0))
    MD.emblem = real
    em_ = Image.new("RGBA", (1024, 512), (255, 255, 255, 0))
    for i, key in enumerate(ORDER):
        if key not in E: continue
        p = Pen(); E[key](p); a = p.done()
        cell = Image.new("RGBA", (CELL, CELL), (255, 255, 255, 0)); cell.putalpha(a)
        em_.alpha_composite(cell, ((i % 8) * CELL, (i // 8) * CELL))
    return disc, em_

def scale_up(fn):
    """medal.py draws on a 64-unit grid; run it with every size doubled."""
    return fn(0)

ARC_STEPS = 16     # medal-arc.tga: progress in sixteenths, cells 1..15; cell 0 the chosen laurel's ring

def arcs():
    """Art/book/medal-arc.tga, 1024 x 512, 128 px cells, white on alpha (tinted in Lua), drawn in the same box
    as a medal.tga cell (face radius 42): rows 0-1 for row-size medals, rows 2-3 thinner for the big one.
    Cell k (1..15) is k/16 of the face's own ring, from the top, clockwise, round-ended, so a laurel's progress
    fills its faint ring in place: centred by construction, and no wider than the medal (beta b9, B9).
    Cell 0 is the chosen laurel's ring (a full circle 4 px out at r 15: radius 42 * 19 / 15)."""
    sheet = Image.new("RGBA", (1024, 512), (255, 255, 255, 0))
    S = 8; c = CELL * S / 2
    for set_, w in ((0, 5.6), (1, 5.4)):          # stroke in cell px: ~2 book px at r 15; ~5.7 at r 44
        for k in range(ARC_STEPS):
            m = Image.new("L", (CELL * S, CELL * S), 0); d = ImageDraw.Draw(m)
            if k == 0:
                R = 42 * 19 / 15 if set_ == 0 else 42 + 6
                ww = (2.2 / 15 * 42) if set_ == 0 else w
                d.ellipse([c - R * S, c - R * S, c + R * S, c + R * S], outline=255, width=int(ww * S))
            else:
                R = 42.0; t1 = k / ARC_STEPS * 360
                pts = [(c + R * S * math.sin(math.radians(t)), c - R * S * math.cos(math.radians(t)))
                       for t in [i * t1 / 90 for i in range(91)]]
                d.line(pts, fill=255, width=int(w * S), joint="curve")
                for x, y in (pts[0], pts[-1]):       # round ends
                    d.ellipse([x - w * S / 2, y - w * S / 2, x + w * S / 2, y + w * S / 2], fill=255)
            a = m.filter(ImageFilter.GaussianBlur(0.3 * S)).resize((CELL, CELL), Image.LANCZOS)
            cell = Image.new("RGBA", (CELL, CELL), (255, 255, 255, 0)); cell.putalpha(a)
            i = set_ * ARC_STEPS + k
            sheet.alpha_composite(cell, ((i % 8) * CELL, (i // 8) * CELL))
    return sheet

if __name__ == "__main__":
    disc, em_ = build()
    disc.save(ROOT / "Art" / "book" / "medal.tga", compression="tga_rle")
    em_.save(ROOT / "Art" / "book" / "laurels.tga", compression="tga_rle")
    arcs().save(ROOT / "Art" / "book" / "medal-arc.tga", compression="tga_rle"); print("wrote medal.tga, laurels.tga, medal-arc.tga")
