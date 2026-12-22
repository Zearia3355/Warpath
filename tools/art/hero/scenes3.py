"""The raids' roundels (3.10.5), cut with the same burin as the dungeons'. Drawn by us, MIT."""
import math
import numpy as np
from engrave import Plate, vgrad, hgrad, glow, add, noisy
from kit import (sky, moon, sun, hills, ground, water, rock, cave, pyramid, palm, pine, deadtree, column, smoke)
from scenes import flames, arch_gate

W, H = 600, 420


def P(seed, k=3.0): return Plate(W, H, k, seed)


def foliage(p, cx, cy, rx, ry, seed=0, tone=(0.12, 0.6), wash="verdigris"):
    """A crown of leaves: lobed all round, darker away from the light."""
    r = np.random.default_rng(seed)
    pts, n = [], 15
    for i in range(n * 6):
        a = 2 * math.pi * i / (n * 6)
        b = 1 + 0.09 * abs(math.sin(a * n / 2)) + 0.03 * r.random()
        pts.append((cx + rx * b * math.cos(a), cy + ry * b * math.sin(a)))
    m = p.poly(pts)
    p.region(m, noisy(lambda q: np.clip(tone[0] + (tone[1] - tone[0]) * ((q.X - cx) / rx * 0.35 + (q.Y - cy) / ry * 0.45 + 0.5), 0, 1), 0.08),
             ang=lambda q: 25 + (q.X - cx) / rx * 30, sp=3.2, wav=0.8, cross=0)
    p.outline(m, 1.2)
    p.wash(m, wash, 0.5)
    return m


def hyjal(seed=41, k=3.0):            # the world tree over its lake, a crescent moon
    p = P(seed, k)
    sky(p, 0.42, 0.04, 300)
    moon(p, 446, 92, 22)
    hills(p, 286, 70, 0.3, seed=4)
    hills(p, 306, 34, 0.45, seed=9, ang=14)
    # the crown behind the trunk, then the trunk, then the near boughs
    foliage(p, 300, 128, 146, 72, 1)
    trunk = p.poly([(262, 330), (238, 338), (214, 340), (246, 318), (268, 280), (276, 220), (262, 180), (232, 150), (240, 144), (276, 164),
                    (290, 176), (288, 130), (300, 130), (304, 172), (326, 160), (356, 140), (364, 148), (336, 180), (326, 222), (334, 282), (356, 318), (388, 340), (360, 338), (336, 330)])
    p.region(trunk, noisy(hgrad(262, 0.12, 340, 0.78), 0.06), ang=lambda q: 90 + (q.X - 300) * 0.12, sp=3.0, wav=0.6)
    p.outline(trunk, 1.4)
    p.wash(trunk, "ochre", 0.3)
    foliage(p, 212, 148, 58, 34, 2)
    foliage(p, 390, 142, 58, 36, 3)
    foliage(p, 300, 84, 84, 40, 4, (0.06, 0.45))
    water(p, 336, 0.42)
    for x in (150, 176, 430, 458):
        pine(p, x, 338, 46)
    return p


def barrow(seed=42, k=3.0):           # a druid barrow in the snow: a lintel door under old roots
    p = P(seed, k)
    sky(p, 0.62, 0.2, 300)
    moon(p, 170, 96, 20)
    hills(p, 270, 60, 0.35, seed=3)
    mound = p.poly([(70, 350), (110, 292), (170, 232), (240, 192), (300, 180), (364, 192), (432, 234), (492, 294), (530, 350)])
    p.region(mound, noisy(lambda q: np.clip(0.12 + np.hypot((q.X - 220) / 420, (q.Y - 180) / 240) * 0.8, 0, 0.8), 0.06), ang=lambda q: (q.X - 300) * 0.16, sp=3.4, wav=0.5)
    p.outline(mound, 1.4)
    p.wash(mound, "verdigris", 0.22)
    # the tree on the mound and its roots about the door
    p.stroke([(300, 184), (298, 140), (292, 96)], 7)
    for a in ([(298, 142), (262, 112), (232, 108)], [(298, 132), (330, 100), (366, 92)], [(294, 108), (278, 82), (256, 70)], [(294, 104), (314, 78), (334, 66)]):
        p.stroke(a, 3)
        x, y = a[-1]
        p.stroke([(x, y), (x + (x - 298) * 0.2, y - 12)], 1.4)
    for s in (-1, 1):
        p.stroke([(300 + s * 4, 178), (300 + s * 40, 206), (300 + s * 74, 260), (300 + s * 84, 350)], 5)
        p.stroke([(300 + s * 30, 198), (300 + s * 78, 216), (300 + s * 124, 270)], 3)
    cave(p, 300, 352, 92, 108, 0.94, "slate")
    for x0, x1 in ((232, 256), (344, 368)):
        m = p.rect(x0, 250, x1, 352)
        p.region(m, hgrad(x0, 0.08, x1, 0.6), ang=88, sp=3, cross=0); p.outline(m, 1.3)
    lint = p.poly([(222, 250), (228, 226), (372, 226), (378, 250)])
    p.region(lint, 0.18, ang=2, sp=3, cross=0); p.outline(lint, 1.3)
    c = p.ellipse(291, 229, 309, 247); p.region(c, 0.0, cross=0); p.outline(c, 1.0); p.wash(c, "slate", 0.8)
    ground(p, 350, 0.18)
    pine(p, 134, 356, 88); pine(p, 470, 356, 96); pine(p, 440, 360, 60)
    return p


def dragon(p, ox, oy, s, d=1, tone=(0.2, 0.75), wash=None, eye="ember"):
    """A dragon's head and neck in profile, jaws open, looking toward d (1 = right)."""
    X = lambda x: ox + d * x * s
    Y = lambda y: oy + y * s
    T = lambda pts: [(X(x), Y(y)) for x, y in pts]
    for h in ([(-14, -30), (-46, -58), (-92, -70), (-60, -42), (-26, -14)], [(-24, -12), (-58, -26), (-96, -24), (-62, -8), (-30, 4)]):
        m = p.poly(T(h)); p.region(m, 0.12, ang=d * 25, sp=2.8, cross=0); p.outline(m, 1.4)
    neck = p.poly(T([(-20, -20), (-52, 4), (-78, 44), (-92, 96), (-96, 160), (-14, 160), (-12, 116), (-2, 78), (14, 44), (26, 24)]))
    p.region(neck, hgrad(min(X(-96), X(26)), tone[0], max(X(-96), X(26)), tone[1]), ang=d * 62, sp=3); p.outline(neck, 1.6)
    for i in range(9):                # the belly plates and the ridge of spines
        t = i / 8
        y = 40 + 112 * t
        x = 14 - 28 * min(1, t * 1.4)
        p.stroke(T([(x, y), (x - 24, y + 5)]), 1.0)
        rx = -52 - 44 * min(1, t * 1.25)
        r = p.poly(T([(rx, y - 32), (rx - 20, y - 34), (rx - 5, y - 14)])); p.region(r, 0.3, ang=0, sp=2.6, cross=0); p.outline(r, 1.1)
    jaw = p.poly(T([(8, 26), (34, 26), (66, 34), (92, 40), (84, 50), (52, 50), (20, 46)]))
    p.region(jaw, tone[1] * 0.8, ang=d * 12, sp=2.8, cross=0); p.outline(jaw, 1.4)
    head = p.poly(T([(-28, -14), (-12, -34), (14, -40), (34, -30), (62, -22), (92, -18), (108, -6), (108, 10), (96, 18), (62, 16), (34, 24), (6, 32), (-22, 18)]))
    p.region(head, lambda q: np.clip(tone[0] * 0.5 + (tone[1] - tone[0]) * np.clip((q.Y - Y(-34)) / (64 * s), 0, 1), 0, 1), ang=d * 14, sp=2.8, cross=0); p.outline(head, 1.8)
    for x, y0, y1 in ((98, 17, 27), (84, 17, 26), (70, 16, 25), (56, 18, 26)):
        p.region(p.poly(T([(x - 4, y0 - 1), (x + 4, y0 - 1), (x, y1)])), 0.0, cross=0); p.outline(p.poly(T([(x - 4, y0 - 1), (x + 4, y0 - 1), (x, y1)])), 0.9)
    e = p.poly(T([(10, -14), (24, -22), (34, -12), (22, -8)])); p.region(e, 0.0, cross=0); p.outline(e, 1.4); p.wash(e, eye, 1.0)
    p.stroke(T([(4, -22), (20, -30), (40, -18)]), 2.0)
    p.stroke(T([(94, -8), (100, -4), (98, 0)]), 1.8)
    p.stroke(T([(108, 10), (96, 18), (62, 16), (34, 24)]), 1.6)
    if wash: p.wash(neck, wash, 0.35); p.wash(head, wash, 0.35)


def wing(p, X, tone, wash=None):
    """A wing of three ribs; X maps the wing's own x (0 at the shoulder) to the scene."""
    pts = [(0, 214), (30, 140), (74, 84), (150, 70), (212, 96), (188, 132), (196, 178), (152, 172), (134, 214), (98, 200), (72, 244), (36, 250)]
    w = p.poly([(X(x), y) for x, y in pts])
    a, b = sorted((X(0), X(212)))
    p.region(w, hgrad(a, tone[0], b, tone[1]), ang=52 if X(1) > X(0) else -52, sp=3); p.outline(w, 1.8)
    for q in ([(74, 84), (140, 104), (188, 132)], [(74, 84), (124, 122), (152, 172)], [(74, 84), (96, 140), (98, 200)]):
        p.stroke([(X(x), y) for x, y in q], 1.8)
    if wash: p.wash(w, wash, 0.4)


def onyxia(seed=43, k=3.0):           # the broodmother's den: her head and one wing over a clutch of eggs
    p = P(seed, k)
    p.region(p.rect(0, 0, W, H), noisy(add(vgrad(0, 0.92, 420, 0.6), lambda q: -0.85 * np.clip(1 - np.hypot((q.X - 330) / 200, (q.Y - 170) / 160), 0, 1)), 0.05), ang=80, sp=3.4, wav=0.5)
    for x, h in ((150, 70), (196, 44), (420, 40), (462, 74)):
        m = p.poly([(x - 16, 0), (x + 16, 0), (x + 2, h)]); p.region(m, 0.8, ang=85, sp=3); p.outline(m, 1.0)
    wing(p, lambda x: 296 - x * 0.94, (0.5, 0.85), "slate")
    dragon(p, 334, 150, 1.14, 1, (0.35, 0.9), "slate")
    g = p.poly([(0, 420), (0, 326), (120, 314), (240, 322), (380, 312), (600, 326), (600, 420)])
    p.region(g, noisy(vgrad(312, 0.3, 420, 0.7), 0.06), ang=0, sp=3.4, wav=0.9); p.outline(g, 1.2)
    for x, y, r in ((196, 330, 20), (404, 326, 20), (170, 352, 22), (228, 350, 22), (376, 350, 21), (434, 350, 22), (304, 344, 20), (268, 366, 24), (338, 368, 24)):
        e = p.poly([(x + r * 0.78 * math.cos(a) * (1 - 0.18 * -math.sin(a)), y + r * 1.15 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 40)])
        p.region(e, hgrad(x - r, 0.0, x + r, 0.55), ang=60, sp=2.8, cross=0); p.outline(e, 1.6); p.wash(e, "ochre", 0.45)
        p.stroke([(x - r * 0.3, y - r * 0.5), (x - r * 0.1, y - r * 0.2), (x - r * 0.35, y + r * 0.1)], 0.9)
    return p


def core(seed=44, k=3.0):             # the heart of fire: the fire lord's hammer standing in his lake
    p = P(seed, k)
    p.region(p.rect(0, 0, W, H), noisy(add(vgrad(0, 0.95, 420, 0.6), lambda q: -0.95 * np.clip(1 - np.hypot((q.X - 300) / 190, (q.Y - 180) / 190), 0, 1)), 0.04), ang=90, sp=3.4, wav=0.4)
    for x, h, w in ((128, 120, 22), (166, 66, 16), (208, 34, 12), (392, 38, 12), (436, 74, 16), (474, 130, 22)):
        m = p.poly([(x - w, 0), (x + w, 0), (x + 3, h), (x - 2, h)]); p.region(m, 0.85, ang=85, sp=3); p.outline(m, 1.2)
    lake = p.rect(0, 306, W, H); p.region(lake, noisy(0.16, 0.1), ang=0, sp=3.8, wav=1.6, cross=0); p.stroke([(0, 306), (600, 306)], 1.2); p.wash(lake, "ember", 0.8)
    # flames behind, the hammer, flames before
    def tongue(cx, base, h, w, tone, lean=0):
        f = p.poly([(cx - w / 2, base), (cx - w * 0.62, base - h * 0.3), (cx - w * 0.3, base - h * 0.55), (cx - w * 0.26 + lean, base - h * 0.78), (cx + lean, base - h),
                    (cx + w * 0.12 + lean, base - h * 0.7), (cx + w * 0.42, base - h * 0.46), (cx + w * 0.56, base - h * 0.2), (cx + w / 2, base)])
        p.region(f, tone, ang=84, sp=3, wav=0.8, cross=0); p.outline(f, 1.4); p.wash(f, "ember", 0.85)
    for cx, h, w, l in ((204, 118, 52, -8), (246, 160, 56, 6), (354, 164, 56, -6), (398, 112, 52, 8)):
        tongue(cx, 322, h, w, 0.1, l)
    haft = p.rect(291, 150, 309, 330); p.region(haft, hgrad(291, 0.3, 309, 0.95), ang=0, sp=3, cross=0); p.outline(haft, 1.6)
    for y in range(176, 320, 18):
        p.stroke([(291, y + 6), (309, y)], 1.3)
    head = p.poly([(214, 84), (232, 70), (264, 78), (336, 78), (368, 70), (386, 84), (386, 140), (368, 154), (336, 146), (264, 146), (232, 154), (214, 140)])
    p.region(head, lambda q: 0.12 + 0.75 * np.clip((q.Y - 74) / 84, 0, 1), ang=0, sp=3, cross=0); p.outline(head, 2.0); p.wash(head, "ochre", 0.45)
    for x in (264, 336):
        p.stroke([(x, 78), (x, 146)], 1.6)
    for x in (222, 378):
        p.stroke([(x, 82), (x, 142)], 1.2)
    for a, b, c in (((284, 78), (300, 44), (316, 78)), ((214, 100), (190, 112), (214, 124)), ((386, 100), (410, 112), (386, 124))):
        t = p.poly([a, b, c]); p.region(t, 0.25, ang=60, sp=2.6, cross=0); p.outline(t, 1.5); p.wash(t, "ochre", 0.45)
    g = p.poly([(300, 90), (320, 112), (300, 134), (280, 112)]); p.region(g, 0.0, cross=0); p.outline(g, 1.6); p.wash(g, "ember", 1.0)
    for cx, h, w, l in ((276, 74, 38, -4), (326, 82, 40, 5), (166, 66, 36, 4), (440, 62, 36, -4)):
        tongue(cx, 332, h, w, 0.04, l)
    for pts in ([(60, 420), (74, 300), (108, 268), (136, 300), (150, 352), (184, 420)], [(416, 420), (450, 350), (466, 296), (494, 264), (528, 300), (540, 420)]):
        rock(p, pts, (0.55, 0.95))
    return p


def blackwing(seed=45, k=3.0):        # the black dragon's hall: a winged throne, pillars, red banners
    p = P(seed, k)
    p.region(p.rect(0, 0, W, H), noisy(add(vgrad(0, 0.9, 330, 0.5), lambda q: -0.6 * np.clip(1 - np.hypot((q.X - 300) / 150, (q.Y - 190) / 150), 0, 1)), 0.04), ang=90, sp=3.6, wav=0.2)
    fl = p.poly([(0, 420), (190, 300), (410, 300), (600, 420)]); p.region(fl, vgrad(300, 0.18, 420, 0.5), ang=0, sp=3.4, wav=0.3, cross=0); p.outline(fl, 1.0)
    for i in range(-4, 5):
        p.stroke([(300 + i * 26, 300), (300 + i * 82, 420)], 0.7)
    for d in (-1, 1):                 # the wings carved behind the throne
        w = p.poly([(300 + d * x, y) for x, y in ((20, 262), (26, 170), (44, 118), (78, 84), (112, 92), (100, 122), (108, 158), (86, 164), (82, 202), (62, 204), (54, 246))])
        p.region(w, hgrad(190, 0.35, 410, 0.9), ang=d * 55, sp=2.8); p.outline(w, 1.8)
        for q in (((44, 118), (100, 122)), ((44, 118), (86, 164)), ((44, 118), (62, 204))):
            p.stroke([(300 + d * x, y) for x, y in q], 1.4)
    rug = p.poly([(276, 300), (324, 300), (366, 420), (234, 420)]); p.region(rug, 0.2, ang=0, sp=2.8, cross=0); p.outline(rug, 1.0); p.wash(rug, "rubric", 0.7)
    for w, y in ((196, 292), (160, 280), (124, 268)):
        s = p.rect(300 - w / 2, y, 300 + w / 2, y + 12); p.region(s, hgrad(300 - w / 2, 0.1, 300 + w / 2, 0.6), ang=0, sp=2.8, cross=0); p.outline(s, 1.0)
    th = p.poly([(260, 268), (260, 176), (270, 132), (284, 148), (300, 104), (316, 148), (330, 132), (340, 176), (340, 268)]); p.region(th, hgrad(260, 0.35, 340, 0.9), ang=88, sp=2.8); p.outline(th, 1.8)
    bk = p.poly([(274, 232), (274, 182), (300, 160), (326, 182), (326, 232)]); p.region(bk, 0.25, ang=0, sp=2.8, cross=0); p.outline(bk, 1.3); p.wash(bk, "rubric", 0.75)
    st = p.poly([(254, 250), (254, 232), (346, 232), (346, 250)]); p.region(st, 0.12, ang=0, sp=2.6, cross=0); p.outline(st, 1.4)
    g = p.poly([(300, 126), (308, 138), (300, 150), (292, 138)]); p.region(g, 0.0, cross=0); p.outline(g, 1.2); p.wash(g, "ember", 1.0)
    for x, w, top, base in ((112, 44, 20, 372), (178, 28, 50, 326), (422, 28, 50, 326), (488, 44, 20, 372)):
        c = p.rect(x - w / 2, top, x + w / 2, base); p.region(c, hgrad(x - w / 2, 0.15, x + w / 2, 0.85), ang=90, sp=3); p.outline(c, 1.4)
        for y in (top, base - 14):
            q = p.rect(x - w / 2 - 7, y, x + w / 2 + 7, y + 14); p.region(q, 0.4, ang=0, sp=2.8); p.outline(q, 1.2)
        b = p.poly([(x - w * 0.34, top + 44), (x + w * 0.34, top + 44), (x + w * 0.34, top + 150), (x, top + 132), (x - w * 0.34, top + 150)])
        p.region(b, 0.12, ang=90, sp=2.8, cross=0); p.outline(b, 1.0); p.wash(b, "rubric", 0.75)
    for x in (226, 374):
        p.stroke([(x, 322), (x, 284)], 2.6)
        bowl = p.poly([(x - 12, 276), (x + 12, 276), (x + 6, 286), (x - 6, 286)]); p.region(bowl, 0.8, sp=2.4); p.outline(bowl, 1.2)
        f = p.poly([(x - 8, 276), (x - 9, 266), (x - 2, 258), (x, 246), (x + 6, 258), (x + 9, 268), (x + 8, 276)]); p.region(f, 0.0, cross=0); p.outline(f, 1.2); p.wash(f, "ember", 0.9)
    return p


def zulgurub(seed=46, k=3.0):         # the blood god's city: a temple in the jungle, a serpent's head at each side
    p = P(seed, k)
    sky(p, 0.4, 0.06, 290)
    m = p.ellipse(372, 44, 444, 116); p.region(m, 0.0, cross=0); p.outline(m, 1.2); p.wash(m, "rubric", 0.6)
    hills(p, 266, 50, 0.42, seed=6)
    _, top = pyramid(p, 300, 334, 330, steps=6, top_w=112)
    sh = p.rect(262, top - 40, 338, top); p.region(sh, hgrad(262, 0.15, 338, 0.65), ang=90, sp=3); p.outline(sh, 1.2)
    door = p.rect(286, top - 28, 314, top); p.region(door, 0.95, sp=2.6); p.outline(door, 1.0); p.wash(door, "ember", 0.7)
    roof = p.poly([(250, top - 40), (264, top - 62), (336, top - 62), (350, top - 40)]); p.region(roof, 0.4, ang=60, sp=2.8); p.outline(roof, 1.2)
    for i in range(5):
        p.stroke([(270 + i * 15, top - 62), (264 + i * 18, top - 82)], 2.0)
    for d in (-1, 1):
        X = lambda v: 300 + d * v
        s = p.poly([(X(58), 344), (X(56), 306), (X(74), 280), (X(66), 262), (X(40), 268), (X(28), 258), (X(46), 240), (X(78), 238), (X(98), 262), (X(92), 300), (X(98), 344)])
        p.region(s, hgrad(200, 0.12, 400, 0.7), ang=d * 30, sp=2.8, cross=0); p.outline(s, 1.4); p.wash(s, "verdigris", 0.55)
        e = p.ellipse(X(70) - 4, 248, X(70) + 4, 256); p.region(e, 1.0, sp=1.8)
        p.stroke([(X(30), 260), (X(16), 268), (X(10), 264)], 1.2)
    ground(p, 340, 0.45, wash="verdigris")
    palm(p, 134, 360, 150, 0.1); palm(p, 470, 360, 134, -0.12)
    return p


def ruins(seed=47, k=3.0):            # the fallen kingdom: obelisks and a scarab gate half under sand
    p = P(seed, k)
    sky(p, 0.22, 0.02, 300)
    sun(p, 176, 98, 20)
    hills(p, 280, 40, 0.2, seed=8)
    wl = p.poly([(150, 330), (150, 214), (176, 206), (196, 220), (222, 196), (252, 200), (252, 150), (270, 132), (330, 132), (348, 150), (348, 196), (384, 204), (398, 226), (430, 212), (450, 230), (450, 330)])
    p.region(wl, noisy(hgrad(150, 0.12, 450, 0.62), 0.05), ang=90, sp=3.2, wav=0.2); p.outline(wl, 1.4); p.wash(wl, "ochre", 0.4)
    for y in (238, 262, 288):
        p.stroke([(152, y), (248, y)], 0.6); p.stroke([(352, y), (448, y)], 0.6)
    gate = p.poly([(268, 330), (272, 214), (284, 198), (316, 198), (328, 214), (332, 330)]); p.region(gate, 0.95, ang=90, sp=2.8); p.outline(gate, 1.4)
    # the scarab over the gate
    sb = p.ellipse(284, 146, 316, 184); p.region(sb, hgrad(284, 0.05, 316, 0.6), ang=60, sp=2.6, cross=0); p.outline(sb, 1.2); p.wash(sb, "gilt", 0.8)
    p.stroke([(300, 152), (300, 184)], 1.0)
    for d in (-1, 1):
        for a in ([(14, 152), (32, 142), (38, 148)], [(16, 164), (36, 162), (40, 168)], [(14, 176), (32, 182), (34, 190)]):
            p.stroke([(300 + d * x, y) for x, y in a], 1.3)
    for x, w, t, broken in ((116, 30, 150, False), (208, 24, 236, True), (398, 24, 176, False), (486, 32, 208, True)):
        o = p.poly([(x - w / 2, 350), (x - w * 0.36, t)] + ([(x - 2, t + 14), (x + w * 0.3, t - 6)] if broken else [(x, t - 22), (x + w * 0.36, t)]) + [(x + w / 2, 350)])
        p.region(o, hgrad(x - w / 2, 0.04, x + w / 2, 0.75), ang=88, sp=2.8, cross=0); p.outline(o, 1.3)
        for y in range(int(t) + 26, 330, 22):
            p.stroke([(x - 5, y), (x + 5, y), (x, y + 8), (x - 5, y)], 0.8)
    for y, amp, tone in ((326, 16, 0.12), (356, 20, 0.24)):
        d = p.poly([(0, 420)] + [(x, y + amp * math.sin(x / 74 + y)) for x in range(0, 601, 12)] + [(600, 420)])
        p.region(d, tone, ang=6, sp=3.6, wav=0.7, cross=0); p.outline(d, 1.0); p.wash(d, "ochre", 0.3)
    return p


def temple(seed=48, k=3.0):           # the old god's prison: the great eye in the dark, its tentacles about it
    p = P(seed, k)
    p.region(p.rect(0, 0, W, H), noisy(add(vgrad(0, 0.92, 420, 0.8), lambda q: -0.6 * np.clip(1 - np.hypot((q.X - 300) / 200, (q.Y - 190) / 170), 0, 1)), 0.05), ang=88, sp=3.4, wav=0.4)
    ground(p, 340, 0.8)
    for x, h, s, w in ((132, 210, 1, 20), (186, 120, -1, 14), (424, 140, 1, 14), (474, 226, -1, 20)):
        L, R = [], []
        for i in range(17):
            t = i / 16
            cx = x + s * 34 * math.sin(t * 4.2) * (0.35 + t)
            y = 352 - h * t
            q = w * (1 - t) ** 0.75 / 1.6 + 1
            L.append((cx - q, y)); R.append((cx + q, y))
        m = p.poly(L + R[::-1]); p.region(m, hgrad(x - 40, 0.15, x + 40, 0.8), ang=12, sp=2.8, cross=0); p.outline(m, 1.3); p.wash(m, "verdigris", 0.45)
    lid = p.poly([(172, 200), (206, 150), (252, 120), (300, 110), (348, 120), (394, 150), (428, 200), (396, 256), (350, 288), (300, 298), (250, 288), (204, 256)])
    p.region(lid, noisy(lambda q: np.clip(0.2 + np.hypot((q.X - 280) / 150, (q.Y - 170) / 120) * 0.45, 0, 0.9), 0.06), ang=8, sp=3.2, wav=0.8); p.outline(lid, 1.8); p.wash(lid, "ochre", 0.4)
    eye = p.ellipse(226, 132, 374, 272); p.region(eye, lambda q: 0.5 * np.clip((np.hypot(q.X - 288, q.Y - 192) - 30) / 60, 0, 1), ang=70, sp=3, cross=0); p.outline(eye, 1.8)
    for i in range(18):               # veins
        a = 2 * math.pi * i / 18 + 0.1
        p.stroke([(300 + 72 * math.cos(a), 202 + 68 * math.sin(a)), (300 + 62 * math.cos(a + 0.09), 202 + 60 * math.sin(a + 0.09)), (300 + (50 + i % 3 * 3) * math.cos(a), 202 + (50 + i % 3 * 3) * math.sin(a))], 0.9)
    iris = p.ellipse(258, 160, 342, 244); p.region(iris, 0.0, cross=0); p.outline(iris, 1.8); p.wash(iris, "ember", 0.95)
    for i in range(40):
        a = 2 * math.pi * i / 40
        p.stroke([(300 + (24 + i % 2 * 5) * math.cos(a), 202 + (28 + i % 2 * 4) * math.sin(a)), (300 + 41 * math.cos(a), 202 + 41 * math.sin(a))], 1.1)
    pup = p.ellipse(287, 170, 313, 234); p.region(pup, 1.0, sp=2); p.outline(pup, 1.0)
    gl = p.ellipse(276, 176, 288, 190); p.region(gl, 0.0, cross=0)
    for i in range(14):
        a = 2 * math.pi * i / 14 + 0.2
        p.stroke([(300 + 122 * math.cos(a), 202 + 88 * math.sin(a)), (300 + 142 * math.cos(a + 0.05), 202 + 104 * math.sin(a + 0.05))], 2.0)
    return p


def naxxramas(seed=49, k=3.0):        # the floating necropolis over the plague fields
    p = P(seed, k)
    sky(p, 0.5, 0.08, 330)
    hills(p, 332, 26, 0.35, seed=5)
    smoke(p, 96, 282, 5, 26, -7, 13, 0.2)
    # the hull: a ziggurat above, the same upside down and shorter below
    for i, (w, y0, y1) in enumerate(((300, 182, 204), (244, 160, 182), (184, 138, 160), (122, 114, 138))):
        m = p.poly([(300 - w / 2, y1), (300 - w / 2 + 10, y0), (300 + w / 2 - 10, y0), (300 + w / 2, y1)])
        p.region(m, hgrad(300 - w / 2, 0.25, 300 + w / 2, 0.9), ang=88, sp=3); p.outline(m, 1.4)
        for x in np.linspace(300 - w / 2 + 24, 300 + w / 2 - 24, 7 - i):
            g = arch_gate(p, x, 7, y0 + 6, y1 - 3); p.region(g, 0.0, cross=0); p.outline(g, 0.8); p.wash(g, "verdigris", 0.95)
    for x in (156, 198, 240, 360, 402, 444):
        y = 204 - (0 if x in (156, 444) else 22 if x in (198, 402) else 44)
        sp = p.poly([(x - 7, y), (x, y - 44), (x + 7, y)]); p.region(sp, 0.6, ang=80, sp=2.6); p.outline(sp, 1.1)
    peak = p.poly([(272, 114), (286, 78), (300, 44), (314, 78), (328, 114)]); p.region(peak, hgrad(272, 0.35, 328, 0.95), ang=84, sp=2.8); p.outline(peak, 1.4)
    for w, y0, y1 in ((276, 204, 224), (204, 224, 244), (132, 244, 264)):
        m = p.poly([(300 - w / 2, y0), (300 + w / 2, y0), (300 + w / 2 - 18, y1), (300 - w / 2 + 18, y1)])
        p.region(m, hgrad(300 - w / 2, 0.5, 300 + w / 2, 0.98), ang=0, sp=2.8); p.outline(m, 1.3)
    tip = p.poly([(252, 264), (348, 264), (300, 306)]); p.region(tip, 0.9, ang=60, sp=2.8); p.outline(tip, 1.3)
    beam = p.poly([(292, 300), (308, 300), (330, 350), (270, 350)]); p.region(beam, 0.0, cross=0); p.wash(beam, "verdigris", 0.8)
    ground(p, 344, 0.5, wash="verdigris")
    deadtree(p, 150, 356, 74); deadtree(p, 452, 358, 80, -1); deadtree(p, 402, 352, 40)
    return p


RAIDS = {f.__name__: f for f in (hyjal, barrow, onyxia, core, blackwing, zulgurub, ruins, temple, naxxramas)}
