"""3.10 illuminated initials: concept kit. Drawn by us (Pillow + numpy + scipy), MIT.

Every head is re-set at GAME proportions: Morpheus capitals stand 0.80 of px in game
(measured from Joe's shots, gilt-initial/README.md). The harness stand-in (palab.ttf,
width-matched) draws capitals at 0.69 of px, so glyph masks are stretched upright by
0.80 / 0.69 and keep their width. All geometry is in render px (1:1 with the book).
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

FD = "/mnt/project-files/baseline/current/fonts/Fonts/"
MORPH = FD + "palab.ttf"
CAP_GAME, CAP_STAND = 0.80, 0.69
SS = 4  # supersample

RUBRIC, SHADOW = (122, 31, 15), (70, 12, 6)
LEAF = dict(light=(240, 204, 112), face=(206, 156, 58), deep=(120, 76, 16), edge=(70, 40, 8))
GROUND = dict(house=(122, 31, 15), Alliance=(30, 52, 116), Horde=(128, 22, 14))
LIT = (222, 176, 80)
LEAF_RING = [(-1, -1, "light"), (0, -1, "light"), (1, -1, "face"), (-1, 0, "light"),
             (1, 0, "deep"), (-1, 1, "face"), (0, 1, "deep"), (1, 1, "deep")]
LEAF_KEY = [(2, 2), (2, 1), (1, 2)]


def glyphs(text, px, ratio=0.78, track=0.6, small_first=False):
    """Small caps line as a 1x L mask at game height. Returns (mask, baseline_row, width)."""
    big = ImageFont.truetype(MORPH, px * SS)
    sml = ImageFont.truetype(MORPH, int(px * ratio) * SS)
    runs, x = [], 0.0
    for i, ch in enumerate(text):
        small = ch.islower() or (i == 0 and small_first)
        f = sml if small and ch.isalpha() else big
        runs.append((x, ch.upper(), f))
        x += f.getlength(ch.upper()) + track * SS
    W = int(x) + 8 * SS
    H = int(px * 1.6 * SS)
    base = int(px * 1.25 * SS)
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    for gx, ch, f in runs:
        d.text((gx + 2 * SS, base), ch, font=f, fill=255, anchor="ls")
    # stretch upright about the baseline to the game's cap height
    k = CAP_GAME / CAP_STAND
    H2 = int(H * k)
    m2 = m.resize((W, H2), Image.LANCZOS)
    base2 = int(base * k)
    one = m2.resize((W // SS, H2 // SS), Image.LANCZOS)
    return one, base2 / SS, (x - track * SS) / SS + 0


def ink_rows(mask):
    M = np.asarray(mask)
    ys = np.nonzero(M.max(1) > 60)[0]
    xs = np.nonzero(M.max(0) > 60)[0]
    return ys[0], ys[-1] + 1, xs[0], xs[-1] + 1


def stamp(img, mask, xy, colour, alpha=1.0):
    """Composite colour through mask at integer xy (1x)."""
    lay = Image.new("RGBA", mask.size, colour + (0,))
    a = (np.asarray(mask).astype(np.float32) * alpha).clip(0, 255).astype(np.uint8)
    lay.putalpha(Image.fromarray(a))
    img.alpha_composite(lay, (int(xy[0]), int(xy[1])))


def title_rest(img, text, px, x, baseline, small_first=True):
    """The rubric title with its gilt-leaf edge, as GiltCaps draws it. Returns ink width."""
    m, b, w = glyphs(text, px, small_first=small_first)
    x0 = x - 2
    y0 = baseline - b
    for dx, dy in LEAF_KEY:
        stamp(img, m, (x0 + dx, y0 + dy), SHADOW)
    for dx, dy, c in LEAF_RING:
        stamp(img, m, (x0 + dx, y0 + dy), LEAF[c])
    stamp(img, m, (x0, y0), RUBRIC)
    return w


def letter_mask(letter, px):
    m, b, w = glyphs(letter, px, ratio=1.0, track=0)
    return m, b


def gilt_letter(img, letter, px, cx, baseline, rim=True):
    """The versal as the client draws it: dark edge (+1,+1), lit rim (-1,-1), the leaf."""
    m, b = letter_mask(letter, px)
    t, bt, l, r = ink_rows(m)
    x0 = cx - (l + r) / 2
    y0 = baseline - b
    x0, y0 = round(x0), round(y0)
    stamp(img, m, (x0 + 1, y0 + 1), LEAF["edge"])
    if rim:
        stamp(img, m, (x0 - 1, y0 - 1), LEAF["light"])
    stamp(img, m, (x0, y0), LEAF["face"])
    return (x0 + l, y0 + t, x0 + r, y0 + bt)


def letter_px_for_ink(letter, ink_h):
    """Largest px whose ink height (game proportions) fits ink_h."""
    for px in range(96, 6, -1):
        m, b = letter_mask(letter, px)
        t, bt, l, r = ink_rows(m)
        if bt - t <= ink_h:
            return px, (r - l)
    return 8, 8


def rect(img, box, colour, alpha=1.0):
    x0, y0, x1, y1 = [int(round(v)) for v in box]
    lay = Image.new("RGBA", (max(1, x1 - x0), max(1, y1 - y0)), colour + (int(255 * alpha),))
    img.alpha_composite(lay, (x0, y0))


def box_today(img, x0, y0, x1, y1, ground="house"):
    """3.9 box: 1 px dark die edge (0.85), red field, 1 px lit line top and left (0.85)."""
    rect(img, (x0, y0, x1, y1), LEAF["edge"], 0.85)
    rect(img, (x0 + 1, y0 + 1, x1 - 1, y1 - 1), GROUND[ground])
    rect(img, (x0 + 1, y0 + 1, x1 - 1, y0 + 2), LIT, 0.85)
    rect(img, (x0 + 1, y0 + 2, x0 + 2, y1 - 1), LIT, 0.85)


def shadow(img, box, off=(1, 2), blur=1.6, alpha=0.45):
    x0, y0, x1, y1 = [int(v) for v in box]
    pad = 6
    m = Image.new("L", (x1 - x0 + 2 * pad, y1 - y0 + 2 * pad), 0)
    ImageDraw.Draw(m).rectangle((pad, pad, pad + x1 - x0 - 1, pad + y1 - y0 - 1), fill=255)
    a = ndi.gaussian_filter(np.asarray(m).astype(np.float32), blur) * alpha
    stamp(img, Image.fromarray(a.clip(0, 255).astype(np.uint8)), (x0 - pad + off[0], y0 - pad + off[1]), (60, 30, 8))


def erase(img, box, keep=None):
    """Lift the printed head out of the paper: fill from the paper around it (inpaint by blur)."""
    a = np.asarray(img.convert("RGB")).astype(np.float32)
    x0, y0, x1, y1 = box
    pad = 14
    X0, Y0, X1, Y1 = x0 - pad, y0 - pad, x1 + pad, y1 + pad
    sub = a[Y0:Y1, X0:X1].copy()
    m = np.zeros(sub.shape[:2], bool)
    m[pad:pad + (y1 - y0), pad:pad + (x1 - x0)] = True
    w = (~m).astype(np.float32)
    fill = np.stack([ndi.gaussian_filter(sub[..., c] * w, 7) for c in range(3)], -1) / (ndi.gaussian_filter(w, 7)[..., None] + 1e-4)
    # add back paper grain from just above the box
    rng = np.random.default_rng(1)
    grain = ndi.gaussian_filter(rng.normal(0, 3.0, fill.shape[:2]), 0.8)[..., None]
    sub[m] = (fill + grain)[m]
    a[Y0:Y1, X0:X1] = sub
    out = Image.fromarray(a.clip(0, 255).astype(np.uint8)).convert("RGBA")
    return out


def patch(img, box, dx=0, dy=0, feather=6):
    """Cover box with clean paper copied from (box + dx, dy), feathered at its edges."""
    x0, y0, x1, y1 = box
    f = feather
    src = img.crop((x0 - f + dx, y0 - f + dy, x1 + f + dx, y1 + f + dy))
    m = Image.new("L", src.size, 0)
    ImageDraw.Draw(m).rectangle((f, f, src.size[0] - f - 1, src.size[1] - f - 1), fill=255)
    m = Image.fromarray(ndi.gaussian_filter(np.asarray(m).astype(np.float32), f / 2).clip(0, 255).astype(np.uint8))
    # keep the copied paper's tone level with the destination's surroundings
    src = src.convert("RGBA")
    src.putalpha(m)
    img.alpha_composite(src, (x0 - f, y0 - f))
    return img


def shift_down(img, y, dy, src, x0=150, x1=450):
    """Move everything below y down by dy (the head grew taller) and lay clean paper in the gap,
    tiled from src = (sx, sy, w) (a clean paper strip at least dy+6 tall)."""
    part = img.crop((0, y, img.width, img.height - dy))
    img.alpha_composite(part, (0, y + dy))
    sx, sy, w = src
    x = x0
    while x < x1:
        tw = min(w - 6, x1 - x)
        patch(img, (x, y, x + tw, y + dy), dx=sx - x, dy=sy - y, feather=3)
        if tw < w - 6:
            break
        x += tw - 4
    return img


def hairline(img, pts, colour, width=1.0, alpha=1.0):
    """Antialiased pen stroke through pts (1x coords), drawn at SS."""
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    x0, y0 = int(min(xs)) - 4, int(min(ys)) - 4
    x1, y1 = int(max(xs)) + 5, int(max(ys)) + 5
    m = Image.new("L", ((x1 - x0) * SS, (y1 - y0) * SS), 0)
    d = ImageDraw.Draw(m)
    P = [((x - x0) * SS, (y - y0) * SS) for x, y in pts]
    d.line(P, fill=255, width=max(1, int(width * SS)), joint="curve")
    small = m.resize((x1 - x0, y1 - y0), Image.LANCZOS)
    stamp(img, small, (x0, y0), colour, alpha)


def dot(img, cx, cy, r, colour, alpha=1.0):
    x0, y0 = int(cx - r - 2), int(cy - r - 2)
    n = int(2 * r + 5)
    m = Image.new("L", (n * SS, n * SS), 0)
    ImageDraw.Draw(m).ellipse(((cx - r - x0) * SS, (cy - r - y0) * SS, (cx + r - x0) * SS, (cy + r - y0) * SS), fill=255)
    stamp(img, m.resize((n, n), Image.LANCZOS), (x0, y0), colour, alpha)


def spiral(cx, cy, r0, turns=1.25, a0=0.0, sense=1, n=60, shrink=0.55):
    """Points of a tightening curl (a pen tendril's end)."""
    out = []
    for i in range(n + 1):
        t = i / n
        a = a0 + sense * t * turns * 2 * np.pi
        r = r0 * (1 - shrink * t)
        out.append((cx + r * np.cos(a), cy + r * np.sin(a)))
    return out


def bez(p0, p1, p2, p3, n=40):
    t = np.linspace(0, 1, n)[:, None]
    P = (1 - t) ** 3 * np.array(p0) + 3 * (1 - t) ** 2 * t * np.array(p1) + 3 * (1 - t) * t ** 2 * np.array(p2) + t ** 3 * np.array(p3)
    return [tuple(p) for p in P]
