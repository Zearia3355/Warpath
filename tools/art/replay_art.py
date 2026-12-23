#!/usr/bin/env python3
"""The replay's effect art, drawn from scratch: no Blizzard art, MIT like the rest.

    python tools/art/replay_art.py            # writes Art/replay/*.tga
    python tools/art/replay_art.py --sheet    # and a contact sheet in tools/out/art/
    python tools/art/replay_art.py wings      # only the pieces named

White art is tinted in game (SetVertexColor); the coloured pieces aren't.
Everything is a power of two on each side, as the client wants.
"""

import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "Art/replay"
SS = 4


def clamp(v):
    return max(0.0, min(1.0, v))


def ease(v):
    v = clamp(v)
    return v * v * (3 - 2 * v)


def white(alpha):
    im = Image.new("RGBA", alpha.size, (255, 255, 255, 0))
    im.putalpha(alpha)
    return im


def field(w, h, f):
    """An alpha channel from f(x, y), both 0 to 1."""
    im = Image.new("L", (w, h))
    im.putdata([int(255 * clamp(f((x + 0.5) / w, (y + 0.5) / h)) + 0.5) for y in range(h) for x in range(w)])
    return im


def edge(v, near, far):
    return ease((v - near * 0.35) / (near * 0.65)) * ease((1 - v - far * 0.35) / (far * 0.65))


def drawn(w, h, paint):
    """paint(draw, s) on a canvas SS times as large, s = SS."""
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    paint(ImageDraw.Draw(im), SS)
    return im.resize((w, h), Image.LANCZOS)


def slash():
    """A blade's stroke along x: full in the middle, needle at both ends."""
    def f(x, y):
        half = 0.42 * math.sin(math.pi * x) ** 0.8
        return 0 if half < 0.004 else clamp(1.25 * (1 - (abs(y - 0.5) / half) ** 1.5))
    return white(field(512, 32, f))


def ring():
    def f(x, y):
        r = math.hypot(x - 0.5, y - 0.5) * 2
        return math.exp(-((r - 0.90) / 0.030) ** 2) + 0.28 * ease((r - 0.45) / 0.42) * (r < 0.90)
    return white(field(256, 256, f))


def spark():
    return white(field(64, 16, lambda x, y: ease(x * 1.15) * ease((1 - x) * 6) * math.exp(-((y - 0.5) / (0.06 + 0.16 * x)) ** 2)))


def vignette():
    def f(x, y):
        r = math.hypot((x - 0.5) * 1.18, y - 0.5) / 0.62
        return ease((r - 0.34) / 0.78)
    return white(field(256, 256, f))


def splat(seed):
    rng = random.Random(seed)

    def paint(d, s):
        c = 64 * s
        for i in range(34):
            core = i < 7
            a = rng.random() * math.tau
            far = rng.random() * (11 if core else 1) * s if core else (16 + rng.random() ** 1.6 * 40) * s
            r = (13 + rng.random() * 7) * s if core else (1.2 + rng.random() ** 2 * 6.5) * s
            x, y = c + math.cos(a) * far, c + math.sin(a) * far
            if core:
                d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, 255))
            else:                       # a drop thrown outwards, tail to the middle
                for k in range(9):
                    q = r * (1 - k / 11)
                    bx, by = x - math.cos(a) * k * r * 0.42, y - math.sin(a) * k * r * 0.42
                    d.ellipse((bx - q, by - q, bx + q, by + q), fill=(255, 255, 255, 255))
    return white(drawn(128, 128, paint).getchannel("A"))


def band():
    """A torn strip of cloth behind the big words."""
    rng = random.Random(11)
    top = [rng.random() for _ in range(40)]
    foot = [rng.random() for _ in range(40)]

    def at(v, x):
        i = min(38, int(x * 39))
        return v[i] + (v[i + 1] - v[i]) * ease(x * 39 - i)

    def f(x, y):
        a, b = 0.06 + 0.13 * at(top, x), 0.94 - 0.13 * at(foot, x)
        return clamp((y - a) * 40) * clamp((b - y) * 40) * ease(x / 0.05) * ease((1 - x) / 0.05)
    return white(field(512, 64, f))


def arrow():
    """You, pointing along +x."""
    pts = [(116, 64), (22, 106), (44, 64), (22, 22)]

    def paint(d, s):
        p = [(x * s, y * s) for x, y in pts]
        d.polygon(p, fill=(29, 18, 6, 255))
        d.line(p + p[:2], fill=(29, 18, 6, 255), width=12 * s, joint="curve")
        d.polygon([((x - 64) * 0.80 * s + 64 * s, (y - 64) * 0.80 * s + 64 * s) for x, y in pts], fill=(255, 209, 0, 255))
        d.polygon([(c[0] * s, c[1] * s) for c in ((101, 64), (30, 97), (48, 64))], fill=(222, 160, 0, 255))
    return drawn(128, 128, paint)


def wings():
    """In flight, pointing along +x. Blue like the flight trail, so it can't
    be taken for the replay's gold arrow (Joe, 2026-12-16)."""
    def paint(d, s):
        ink, gold, deep = (29, 18, 6, 255), (143, 180, 255, 255), (74, 120, 224, 255)

        def shape(grow, fill, m):
            pts = []
            for q, p0, p1, p2 in ((0, (82, 64), (92, 34), (42, 6)), (1, (42, 6), (58, 40), (46, 64))):
                for k in range(13):
                    t = k / 12
                    x = (1 - t) ** 2 * p0[0] + 2 * t * (1 - t) * p1[0] + t * t * p2[0]
                    y = (1 - t) ** 2 * p0[1] + 2 * t * (1 - t) * p1[1] + t * t * p2[1]
                    pts.append((x * s, (64 + m * (y - 64)) * s))
            d.polygon(pts, fill=fill)
            if grow:
                d.line(pts + pts[:2], fill=fill, width=grow * s, joint="curve")
        for m in (1, -1):
            shape(9, ink, m)
        for m in (1, -1):
            shape(0, gold if m == 1 else deep, m)
        d.ellipse((24 * s, 52 * s, 112 * s, 76 * s), fill=ink)
        d.ellipse((29 * s, 56 * s, 107 * s, 72 * s), fill=gold)
    return drawn(128, 128, paint)


INK, WOOD, RED, TRIM = (29, 18, 6, 255), (110, 72, 34, 255), (150, 44, 28, 255), (222, 170, 62, 255)


def zeppelin():
    """Nose to +x."""
    def paint(d, s):
        def poly(pts, fill):
            p = [(x * s, y * s) for x, y in pts]
            d.polygon(p, fill=fill)
            d.line(p + p[:2], fill=INK, width=3 * s, joint="curve")
        poly([(34, 46), (8, 26), (12, 70)], WOOD)
        poly([(44, 74), (49, 92), (81, 92), (84, 74)], (84, 54, 24, 255))
        d.ellipse((18 * s, 22 * s, 120 * s, 76 * s), fill=INK)
        d.ellipse((21 * s, 25 * s, 117 * s, 73 * s), fill=RED)
        d.ellipse((30 * s, 28 * s, 108 * s, 50 * s), fill=(176, 62, 40, 255))
        for x in (44, 68, 92):
            h = 24 * math.sqrt(1 - ((x - 69) / 48) ** 2)
            d.ellipse(((x - 5) * s, (49 - h) * s, (x + 5) * s, (49 + h) * s), outline=TRIM, width=3 * s)
        poly([(40, 90), (90, 90), (82, 106), (48, 106)], WOOD)
        d.rectangle((40 * s, 89 * s, 90 * s, 93 * s), fill=TRIM)
    return drawn(128, 128, paint)


def boat():
    """Bow to +x."""
    def paint(d, s):
        def poly(pts, fill):
            p = [(x * s, y * s) for x, y in pts]
            d.polygon(p, fill=fill)
            d.line(p + p[:2], fill=INK, width=3 * s, joint="curve")
        d.rectangle((58 * s, 14 * s, 63 * s, 84 * s), fill=INK)
        poly([(64, 18), (102, 46), (64, 70)], (236, 222, 188, 255))
        poly([(57, 24), (26, 50), (57, 70)], (214, 196, 156, 255))
        poly([(60, 14), (60, 5), (44, 9)], RED)
        poly([(12, 78), (118, 78), (98, 106), (28, 106)], WOOD)
        d.rectangle((16 * s, 77 * s, 114 * s, 82 * s), fill=TRIM)
    return drawn(128, 128, paint)


def _die(edge=False):
    """A twenty-sided die, drawn once in greys and tinted in game to each
    roller's colour, its lines staying dark (ReplayDice.lua). edge: only its
    shape, in white, for the bright rim round yours."""
    turn = lambda r, a: (130 + r * math.sin(math.radians(a)), 130 - r * math.cos(math.radians(a)))
    P, T = [turn(100, 60 * i) for i in range(6)], [turn(62, 120 * i) for i in range(3)]

    def paint(d, s):
        k = 256 / 260 * s
        at = lambda pts: [(x * k, y * k) for x, y in pts]
        def line(a, b, w):
            d.line(at((a, b)), fill=(12, 12, 12, 255), width=round(w * k))
        def face(pts, v):
            d.polygon(at(pts), fill=(v, v, v, 255))
        d.line(at(P + P[:2]), fill=(255,) * 4 if edge else (12, 12, 12, 255), width=round(14 * k), joint="curve")
        face(P, 255 if edge else 215)
        if edge:
            return
        face([P[2], P[3], P[4], T[2], T[1]], 158)
        face([P[1], P[2], T[1]], 174)
        face(T, 255)
        for i in range(3):
            line(T[i], T[(i + 1) % 3], 8)
        for x, y in ((0, 0), (1, 0), (5, 0), (1, 1), (2, 1), (3, 1), (3, 2), (4, 2), (5, 2)):
            line(T[y], P[x], 5.5)
        d.line(at(P + P[:2]), fill=(12, 12, 12, 255), width=round(14 * k), joint="curve")
    return drawn(256, 256, paint)


def healer():
    """The Spirit Healer as a cartoon, like the boats: the second of three Joe
    looked at (2026-12-22). spirit-healer.svg is the drawing, the picture
    beside it the same thing large; here she is at the size the replay wants."""
    im = Image.open(Path(__file__).resolve().parent / "spirit-healer.png").convert("RGBa")
    k = min(256 / im.width, 128 / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    out.paste(im, ((256 - im.width) // 2, (128 - im.height) // 2))
    return out


def play():
    """A play mark for the map button."""
    def paint(d, s):
        p = [(20 * s, 12 * s), (20 * s, 52 * s), (54 * s, 32 * s)]
        d.polygon(p, fill=INK)
        d.line(p + p[:2], fill=INK, width=7 * s, joint="curve")
        d.polygon([(22 * s, 16 * s), (22 * s, 48 * s), (50 * s, 32 * s)], fill=(255, 209, 0, 255))
    return drawn(64, 64, paint)


# The great war banner of a battleground's replay (BattleFilm.lua), 560 x 900:
# a swallow tail, tinted in game to its side's colour. The cloth and its gilt
# hem are two pieces, so the hem keeps its gold.
BANNER_W, BANNER_H, TAIL = 560, 900, 150


def banner_shape(m):
    w, h = BANNER_W, BANNER_H
    return [(m, 0), (w - m, 0), (w - m, h - m * 1.6), (w / 2, h - TAIL - m * 0.4), (m, h - m * 1.6)]


def banner_cloth():
    """Uneven folds, a little weave, darker at the head and the foot."""
    w, h, rng = 256, 512, random.Random(5)
    folds = [(.07, .05, -1), (.17, .07, 1), (.31, .06, -1), (.42, .10, 1), (.58, .05, -1), (.70, .08, 1), (.84, .06, -1), (.94, .05, 1)]
    weave = [[0.0] * w for _ in range(h)]
    for _ in range(3400):
        x, y, n, d = rng.randrange(w), rng.randrange(h), rng.randrange(3, 14), rng.choice((0.02, -0.045))
        for i in range(x, min(w, x + n)):
            weave[y][i] += d
    shape = Image.new("L", (w * SS, h * SS), 0)
    ImageDraw.Draw(shape).polygon([(x / BANNER_W * w * SS, y / BANNER_H * h * SS) for x, y in banner_shape(3)], fill=255)
    shape = shape.resize((w, h), Image.LANCZOS)
    px = []
    for j in range(h):
        y = (j + 0.5) / h
        for i in range(w):
            x, v = (i + 0.5) / w, 0.80
            for at, r, k in folds:
                q = 1 - abs(x - at - (at - 0.5) * 0.05 * y * BANNER_H / BANNER_W) / r
                if q > 0:
                    v = v + (1.15 - v) * 0.36 * q if k > 0 else v * (1 - 0.34 * q)
            v *= 1 - 0.45 * clamp(1 - y / 0.09)
            v *= 1 - 0.45 * clamp((y - 0.5) / 0.5)
            px.append(int(255 * clamp(v + weave[j][i]) + 0.5))
    g = Image.new("L", (w, h))
    g.putdata(px)
    return Image.merge("RGBA", (g, g, g, shape))


def banner_hem():
    """Its gold edge: dark, gold, a bright line, and a thin one inside."""
    w, h, s = 512, 1024, 2
    im = Image.new("RGBA", (BANNER_W * s, BANNER_H * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for m, wide, col in ((9, 15, (58, 36, 12)), (9, 10, (185, 138, 58)), (7, 3, (232, 199, 122)), (25, 2.5, (141, 102, 40))):
        p = [(x * s, y * s) for x, y in banner_shape(m)]
        d.line(p + p[:2], fill=col + (255,), width=round(wide * s), joint="curve")
    return im.resize((w, h), Image.LANCZOS)


ART = {
    # soft edges for the maps: a zone; Kalimdor (its east melts into the sea); the Eastern Kingdoms (its west)
    "soft": lambda: white(field(128, 128, lambda x, y: edge(x, 0.085, 0.085) * edge(y, 0.085, 0.085))),
    "soft-west": lambda: white(field(128, 128, lambda x, y: edge(x, 0.06, 0.30) * edge(y, 0.06, 0.06))),
    "soft-east": lambda: white(field(128, 128, lambda x, y: edge(x, 0.30, 0.06) * edge(y, 0.06, 0.06))),
    "slash": slash, "ring": ring, "spark": spark, "vignette": vignette, "band": band,
    "splat1": lambda: splat(3), "splat2": lambda: splat(8), "splat3": lambda: splat(21),
    "arrow": arrow, "wings": wings, "zeppelin": zeppelin, "boat": boat, "play": play,
    "die": _die, "die-edge": lambda: _die(True), "healer": healer,
    # the circle colour comes back in, its edge soft (ReplayDraw.lua, Bloom)
    "bloom": lambda: white(field(256, 256, lambda x, y: ease((0.485 - math.hypot(x - 0.5, y - 0.5)) / 0.07))),
    "medal": lambda: medal(),
    "banner-cloth": banner_cloth, "banner-hem": banner_hem,
}


def medal():
    """A boss's medallion in two halves: the dark disc behind the portrait,
    and the gold rim over it (ReplayInside.lua)."""
    def disc(x, y):
        return clamp((0.425 - math.hypot(x - 0.5, y - 0.5)) * 128)
    n = 128
    back = Image.new("RGBA", (n, n))
    hi, lo = (107, 86, 54), (29, 20, 11)
    back.putdata([tuple(int(a + (b - a) * clamp(math.hypot(x - 63.5, y - 48) / 58)) for a, b in zip(hi, lo))
                  + (int(255 * disc((x + 0.5) / n, (y + 0.5) / n)),) for y in range(n) for x in range(n)])

    def paint(d, s):
        u = 0.8 * s                                   # drawn on a square of 160
        def arc(r, w, col, a=0, b=360):
            q = r + w / 2
            d.arc([(80 - q) * u, (80 - q) * u, (80 + q) * u, (80 + q) * u], a, b, fill=col, width=max(1, round(w * u)))
        arc(71, 11, (26, 15, 6, 255))
        arc(71, 6, (200, 154, 60, 255))
        arc(73, 1.6, (255, 227, 154, 255), 162, 331)
    im = Image.new("RGBA", (2 * n, n))
    im.paste(back, (0, 0))
    im.paste(drawn(n, n, paint), (n, 0))
    return im


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    made = {}
    only = [a for a in sys.argv[1:] if not a.startswith("--")]   # e.g. "wings": just those
    for name, make in ART.items():
        if only and name not in only:
            continue
        made[name] = make()
        made[name].save(OUT / f"{name}.tga", compression="tga_rle")
    total = sum(p.stat().st_size for p in OUT.glob("*.tga"))
    print(len(made), "files,", total // 1024, "KB")
    if "--sheet" in sys.argv:
        sheet = Image.new("RGB", (4 * 270, 6 * 150), (126, 104, 62))
        for i, (name, im) in enumerate(made.items()):
            t = im.copy()
            t.thumbnail((258, 128))
            at = (i % 4 * 270 + 6, i // 4 * 150 + 6)
            sheet.paste(t, at, t)
            ImageDraw.Draw(sheet).text((at[0], at[1] + 130), name, fill="white")
        out = ROOT / "tools/out/art"
        out.mkdir(parents=True, exist_ok=True)
        sheet.save(out / "replay-sheet.png")


if __name__ == "__main__":
    main()
