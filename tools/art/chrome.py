"""The chronicle's chrome as textures (3.8.5-test7): bookmark tabs, the cast close button, the page-turn
roundels, the checkbox, the character switch, the scroll bar and the top corner pieces as overlays.

Ported from the chrome session's scripts (review2/chrome: paint.py, cast.py, painted.py, r3.py; the scroll bar
from review2/pages/pbase.py). Drawn here, MIT, as the addon. Pieces are drawn at 4x (SS) and shrunk to the
design canvas (1.2 px a UI unit); each is drawn twice, over two flat greys, and unmatted to RGBA, so shadows
cast on whatever lies under the piece come out as alpha.
Labels are never in a texture: the kit draws them as font strings (MANIFEST.md gives their colours).
"""
import math, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops

import kit4 as KIT

SS = 4
U = SS

# ================================================================== painter's habits (chrome/paint.py)
GOLD = [(0, (54, 24, 4)), (60, (112, 62, 12)), (100, (164, 106, 30)), (128, (196, 138, 44)),
        (150, (222, 168, 60)), (168, (242, 196, 84)), (190, (255, 220, 112)), (255, (255, 238, 150))]
GOLD_DIM = [(0, (40, 18, 3)), (60, (88, 48, 10)), (110, (138, 88, 24)), (128, (164, 112, 34)),
            (160, (196, 146, 52)), (190, (228, 182, 80)), (255, (246, 212, 120))]
LEATHER = [(0, (26, 4, 2)), (70, (70, 12, 7)), (118, (112, 22, 13)), (128, (128, 26, 16)),
           (158, (156, 40, 24)), (190, (184, 62, 36)), (255, (214, 96, 56))]
LEATHER_DK = [(0, (18, 3, 1)), (80, (44, 8, 4)), (128, (72, 14, 8)), (170, (100, 24, 14)), (255, (150, 52, 30))]
WOOD_DK = [(0, (14, 6, 2)), (90, (34, 16, 6)), (128, (50, 26, 10)), (170, (76, 42, 16)), (255, (120, 72, 30))]
OUTLINE = (22, 8, 2)


def ramp(L, stops):
    lut = [[], [], []]
    for v in range(256):
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if a <= v <= b:
                t = (v - a) / max(1, b - a)
                for i in range(3):
                    lut[i].append(int(ca[i] + (cb[i] - ca[i]) * t))
                break
    return Image.merge("RGB", [L.point(l) for l in lut])


def shade(mask, depth, k=2.6, o=None, tilt=0.0, flat=0.0):
    """Lighting from the top left: the height field's slope toward the light. depth = bevel width (px);
    tilt adds a top-to-bottom fall-off (the top of an object catches more light)."""
    o = o or max(1, int(depth * 0.6))
    H = mask.filter(ImageFilter.GaussianBlur(depth))
    S = ImageChops.subtract(ImageChops.offset(H, -o, -o), ImageChops.offset(H, o, o), 1.0 / k, 128)
    if tilt:
        w, h = mask.size
        g = Image.new("L", (1, h))
        g.putdata([int(128 + tilt * (0.5 - y / h) * 80) for y in range(h)])
        S = ImageChops.add(S, g.resize((w, h)), 1.0, -128)
    if flat:
        S = Image.blend(S, Image.new("L", S.size, 128), flat)
    return S


def outline(mask, width):
    return mask.filter(ImageFilter.MaxFilter(width * 2 + 1)) if width > 0 else mask


def paint(mask, stops, depth, k=2.6, tilt=0.6, line=None, line_col=OUTLINE, grain=None, flat=0.0):
    """An object: shaded by the ramp inside mask, wrapped in a dark outline `line` px wide."""
    S = shade(mask, depth, k, tilt=tilt, flat=flat)
    if grain is not None:
        S = ImageChops.add(S, grain, 1.0, -128)
    body = ramp(S, stops)
    w, h = mask.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    if line:
        ol = outline(mask, line)
        out.paste(line_col + (255,), (0, 0), ol)
    out.paste(body, (0, 0), mask)
    return out


def grain(size, seed, scale, amount):
    """Low, calm variation (big soft areas), centred on 128."""
    r = random.Random(seed)
    w, h = size
    n = Image.new("L", (max(1, w // scale), max(1, h // scale)))
    n.putdata([128 + int(r.uniform(-amount, amount)) for _ in range(n.width * n.height)])
    return n.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(scale / 3))


def wear(img, mask, seed, n=3, unit=4):
    """A few scuffs where hands touch: short lighter scratches on the top edge and a dent or two in shadow.
    Deliberate and few, placed from the seed so they never move."""
    r = random.Random(seed)
    d = ImageDraw.Draw(img, "RGBA")
    w, h = img.size
    bb = mask.getbbox()
    if not bb:
        return img
    x0, y0, x1, y1 = bb
    for _ in range(n):
        x = r.uniform(x0 + (x1 - x0) * 0.1, x1 - (x1 - x0) * 0.1)
        y = r.uniform(y0, y0 + (y1 - y0) * 0.35)
        if mask.getpixel((int(x), int(y))) < 200:
            continue
        L = r.uniform(2, 5) * unit
        a = r.uniform(-0.4, 0.4)
        d.line((x, y, x + L, y + L * a), fill=(255, 236, 170, 90), width=max(1, unit // 2))
    for _ in range(max(1, n // 2)):
        x = r.uniform(x0 + (x1 - x0) * 0.15, x1 - (x1 - x0) * 0.15)
        y = r.uniform(y0 + (y1 - y0) * 0.5, y1 - 2 * unit)
        if mask.getpixel((int(x), int(y))) < 200:
            continue
        rr = r.uniform(0.8, 1.6) * unit
        d.ellipse((x - rr, y - rr * 0.6, x + rr, y + rr * 0.6), fill=(40, 16, 2, 70))
    return img


def ring(outer, inset):
    """A rim: the outer shape minus the same shape shrunk by `inset` px."""
    w, h = outer.size
    pad = Image.new("L", (w + 2 * inset + 2, h + 2 * inset + 2), 0)
    pad.paste(outer, (inset + 1, inset + 1))
    inner = pad.filter(ImageFilter.MinFilter(inset * 2 + 1)).crop((inset + 1, inset + 1, inset + 1 + w, inset + 1 + h))
    return ImageChops.subtract(outer, inner), inner


def inner_shadow(img, mask, depth, strength=170, col=(10, 3, 1)):
    """A recess: shadow thrown by the top and left lips onto the floor of `mask`."""
    sh = ImageChops.offset(ImageChops.invert(mask), depth // 2, depth // 2).filter(ImageFilter.GaussianBlur(depth / 2))
    sh = ImageChops.multiply(sh, mask).point(lambda v: min(255, int(v * strength / 255)))
    img.paste(col + (255,) if img.mode == "RGBA" else col, (0, 0), sh)
    return img


# ================================================================== cast gold (chrome/cast.py)
OUTLINE_CAST = (22, 8, 0)


def metal(body, h=None, bevel=4.5, scale=0.55, sunk=None, domes=(), line=1.5, profile=0.55):
    """body: L mask of the object (at 4x). sunk: L mask of a recessed field. domes: [(cx, cy, r)] in 4x px.
    Returns RGBA with a dark outline `line` (1x px) around the body."""
    if h is None:
        h = KIT.bevel_height(body, bevel * U, profile).point(lambda v: int(v * scale))
    if sunk is not None:
        sh = KIT.bevel_height(sunk, 1.5 * U, 0.7)
        h = ImageChops.subtract(h, sh.point(lambda v: int(v * 0.5)))
    sz = body.size
    for cx, cy, r in domes:
        dm = KIT.dome(sz, cx, cy, r)
        ring_ = KIT.dome(sz, cx, cy, r + 1.4 * U).point(lambda v: 255 if v else 0)
        h = ImageChops.subtract(h, ImageChops.subtract(ring_, dm.point(lambda v: 255 if v else 0)).filter(
            ImageFilter.GaussianBlur(0.5 * U)).point(lambda v: int(v * 0.3)))
        h = ImageChops.lighter(h, dm.point(lambda v: int(70 + v * 0.72) if v else 0))
    rgba = KIT.shade_corner(body, h, Image.new("L", sz, 0), "gold", "cast")
    out = Image.new("RGBA", sz, (0, 0, 0, 0))
    if line:
        k = int(line * U)
        pad = Image.new("L", (sz[0] + 2 * k, sz[1] + 2 * k), 0)
        pad.paste(body, (k, k))
        ol = pad.filter(ImageFilter.MaxFilter(2 * k + 1)).crop((k, k, k + sz[0], k + sz[1]))
        out.paste(OUTLINE_CAST + (255,), (0, 0), ol)
    out.alpha_composite(rgba)
    return out


# ================================================================== helpers (chrome/cbase.py, painted.py)
def down(im):
    return im.resize((im.width // SS, im.height // SS), Image.LANCZOS)


def put(bk, piece, x, y, mask=None):
    p = down(piece)
    if mask is None and p.mode == "RGBA":
        mask = p
    bk.paste(p.convert("RGB"), (int(x), int(y)), mask)


def shadow_under(bk, box, r=4, a=150, off=(1, 2)):
    sh = Image.new("L", bk.size, 0)
    x0, y0, x1, y1 = box
    ImageDraw.Draw(sh).rounded_rectangle((x0 + off[0], y0 + off[1], x1 + off[0], y1 + off[1]), r, fill=a)
    bk.paste(Image.new("RGB", bk.size, (14, 4, 2)), (0, 0), sh.filter(ImageFilter.GaussianBlur(2.5)))


def _mask_tab(w, h, r, extend=0, m=2 * SS):
    """A tab's outline, inset m px from the canvas so the rim and the outline have room."""
    k = Image.new("L", (w, h), 0)
    ImageDraw.Draw(k).rounded_rectangle((m, m, w - 1 - m, h - 1 + extend), r, fill=255)
    return k


def tab_parts(W, H, r, rim):
    """A tab open at the foot: shape, rim (no bottom rim) and the field inside it."""
    big = _mask_tab(W, H + rim * 3, r, extend=0)
    big = big.crop((0, 0, W, H + rim * 3))
    ImageDraw.Draw(big).rectangle((2 * SS, H, W - 1 - 2 * SS, H + rim * 3), fill=255)
    rm, inner = ring(big, rim)
    return big.crop((0, 0, W, H)), rm.crop((0, 0, W, H)), inner.crop((0, 0, W, H))


def _vgrad(w, h, stops):
    """Vertical colour gradient through stops [(t, rgb)]."""
    g = Image.new("RGB", (1, h))
    px = []
    for y in range(h):
        t = y / max(1, h - 1)
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if a <= t <= b:
                u = (t - a) / max(1e-6, b - a)
                px.append(tuple(int(ca[i] + (cb[i] - ca[i]) * u) for i in range(3)))
                break
    g.putdata(px)
    return g.resize((w, h))


INKD = (40, 22, 8)


# ================================================================== rendering a piece to RGBA
def render(draw, size):
    """draw(bk) onto an RGB canvas of `size`, twice (over two greys), unmatted to RGBA."""
    lo, hi = 64, 192
    ims = []
    for g in (lo, hi):
        bk = Image.new("RGB", size, (g, g, g))
        draw(bk)
        ims.append(bk)
    return KIT.unmatte(ims[0], ims[1], lo, hi)


def trim(rgba, origin=(0, 0)):
    """Crop to what shows; returns (sprite, (dx, dy)): the sprite's top-left relative to origin."""
    bb = rgba.getchannel("A").point(lambda v: 255 if v > 1 else 0).getbbox()
    return rgba.crop(bb), (bb[0] - origin[0], bb[1] - origin[1])


# ================================================================== bookmark tabs (r3.tab_bookmark3)
TAB_W = 111                        # 65..175 inclusive: 92 UI units
BAND_TOP = 45                      # the cover's top edge (book v4): unchosen tabs tuck behind it
TAB_M = 10                         # canvas margin round a tab


def tab(state, tone=None):
    """state: on | off | hover. tone: the paper's colour under the chosen tab (on only). Returns (sprite,
    offset): the sprite's top-left relative to the tab's left edge x0 and the canvas top (y 0)."""
    on, hv = state == "on", state == "hover"
    top = 6 if on else (14 if hv else 18)
    bot = 78 if on else 52
    x0, x1 = TAB_M, TAB_M + TAB_W - 1

    def draw(bk):
        W, H = (x1 - x0 + 1) * U, (bot - top) * U
        rim = 6 * U
        shape, rimmask, inner = tab_parts(W, H, 9 * U, rim)
        out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        if on:
            pt = tone
            lift = tuple(min(255, int(c * 1.05)) for c in pt)
            field = _vgrad(W, H, [(0, lift), (0.5, pt), (1, pt)])
        elif hv:
            field = _vgrad(W, H, [(0, (176, 84, 30)), (0.45, (118, 44, 16)), (1, (52, 16, 6))])
        else:
            field = _vgrad(W, H, [(0, (64, 20, 10)), (1, (22, 7, 3))])
        out.paste(field.convert("RGBA"), (0, 0), inner)
        inner_shadow(out, inner, 5 * U, 120 if on else 190, (30, 10, 2) if on else (6, 2, 0))
        met = metal(rimmask, bevel=3.0, scale=0.75, line=2.0)
        if not (on or hv):          # unchosen: the same metal, a step dimmer (in shadow under the cover's lip)
            a = met.split()
            rgb = Image.merge("RGB", a[:3]).point(lambda v: int(v * 0.84))
            met = Image.merge("RGBA", rgb.split() + (a[3],))
        out.alpha_composite(met)
        if on:
            # the foot fades into the page: transparent there, so the book's own pixels show through (the mock
            # pasted the page under the tab back over it, which is the same)
            fade = Image.new("L", (1, H))
            fade.putdata([max(0, min(255, int(255 * (y - (H - 10 * U)) / (8 * U)))) for y in range(H)])
            keep = ImageChops.invert(ImageChops.multiply(fade.resize((W, H)), inner))
            out.putalpha(ImageChops.multiply(out.getchannel("A"), keep))
        shadow_under(bk, (x0, top, x1, min(bot, 60)), 7, 190 if on else 140, (2, 3))
        put(bk, out, x0, top)
    rgba = render(draw, (TAB_W + 2 * TAB_M, 96))
    if not on:
        rgba = rgba.crop((0, 0, rgba.width, BAND_TOP))
    return trim(rgba, (TAB_M, 0))


# ================================================================== the cast close (r3.close)
CLOSE = (1046, 37, 1080, 69)       # its box on the canvas (cbase.CLOSE, a px more above and below)


def close(state):
    """state: normal | pushed | highlight. pushed: the field a step darker and the X 1 px down-right (Claude's
    call: the mock shows only the normal state). highlight: a warm glow round the X, for an ADD highlight.
    Offset relative to the close box's top-left."""
    x0, y0, x1, y1 = 4, 4, 4 + CLOSE[2] - CLOSE[0], 4 + CLOSE[3] - CLOSE[1]
    W, H = (x1 - x0) * U, (y1 - y0) * U
    m = 10 * U
    xm = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(xm)
    k = U if state == "pushed" else 0
    d.line((m + k, m + k, W - m + k, H - m + k), fill=255, width=5 * U)
    d.line((W - m + k, m + k, m + k, H - m + k), fill=255, width=5 * U)
    if state == "highlight":
        glow = xm.filter(ImageFilter.MaxFilter(2 * U + 1)).filter(ImageFilter.GaussianBlur(2.5 * U))
        g = down(glow).point(lambda v: int(v * 0.55))
        out = Image.new("RGBA", g.size, (255, 176, 60, 0))
        out.putalpha(g)
        im = Image.new("RGBA", (x1 - x0 + 8, y1 - y0 + 8), (0, 0, 0, 0))
        im.paste(out, (4, 4))
        return trim(im, (4, 4))

    def draw(bk):
        body = Image.new("L", (W, H), 0)
        ImageDraw.Draw(body).rounded_rectangle((2 * U, 2 * U, W - 2 * U, H - 2 * U), 4 * U, fill=255)
        field = Image.new("L", (W, H), 0)
        ImageDraw.Draw(field).rounded_rectangle((6 * U, 6 * U, W - 6 * U, H - 6 * U), 2 * U, fill=255)
        met = metal(body, sunk=field, bevel=3.5, line=2.0)
        stops = [(0, (40, 8, 5)), (0.4, (90, 18, 10)), (1, (40, 7, 4))]
        if state == "pushed":
            stops = [(0, (24, 4, 3)), (0.4, (60, 12, 7)), (1, (28, 5, 3))]
        met.paste(_vgrad(W, H, stops).convert("RGBA"), (0, 0), field)
        inner_shadow(met, field, 4 * U, 240 if state == "pushed" else 220, (6, 1, 0))
        met.alpha_composite(metal(xm, bevel=2.0, scale=0.9, line=1.3))
        shadow_under(bk, (x0 + 2, y0 + 2, x1 - 2, y1 - 2), 3, 200, (2, 3))
        put(bk, met, x0, y0)
    return trim(render(draw, (x1 - x0 + 12, y1 - y0 + 12)), (4, 4))


# ================================================================== page-turn roundels (painted.roundel)
ROUNDEL_R = 11


def roundel(right, state):
    """state: normal | hover | disabled. Offset relative to the roundel's centre."""
    r = ROUNDEL_R
    hover, disabled = state == "hover", state == "disabled"
    cx = cy = r + 8

    def draw(bk):
        W = (2 * r + 4) * SS
        m = Image.new("L", (W, W), 0)
        ImageDraw.Draw(m).ellipse((2 * SS, 2 * SS, W - 2 * SS, W - 2 * SS), fill=255)
        rim, inner = ring(m, 3 * SS)
        out = Image.new("RGBA", (W, W), (0, 0, 0, 0))
        out.paste(_vgrad(W, W, [(0, (96, 20, 12)), (1, (34, 6, 3))]).convert("RGBA"), (0, 0), inner)
        inner_shadow(out, inner, 4 * SS, 190)
        out.alpha_composite(paint(rim, GOLD if hover else GOLD_DIM, 1.5 * SS, k=3.4, tilt=0.6, line=int(1.4 * SS)))
        ch = Image.new("L", (W, W), 0)
        c = W / 2
        pts = [(c - 3 * SS, c - 6 * SS), (c + 5 * SS, c), (c - 3 * SS, c + 6 * SS)]
        if not right:
            pts = [(W - px, py) for px, py in pts]
        ImageDraw.Draw(ch).polygon(pts, fill=255)
        out.alpha_composite(paint(ch, GOLD, 1.0 * SS, k=3.0, tilt=0.4, line=SS))
        if disabled:
            out.putalpha(out.split()[3].point(lambda v: int(v * 0.45)))
        shadow_under(bk, (cx - r, cy - r, cx + r, cy + r), r, 0 if disabled else 150, (1, 2))
        put(bk, out, cx - r - 2, cy - r - 2)
    return trim(render(draw, (2 * r + 18, 2 * r + 18)), (cx, cy))


# ================================================================== checkbox (painted.gold_checkbox)
def checkbox(state):
    """state: normal | hover | tick (the tick alone, drawn over either box). Offset relative to the 16 px box's
    top-left."""
    s = 16
    W = (s + 6) * SS
    ox = oy = 6

    def draw(bk):
        out = Image.new("RGBA", (W, W), (0, 0, 0, 0))
        if state == "tick":
            ck = Image.new("L", (W, W), 0)
            ImageDraw.Draw(ck).line(((6 * SS, 11 * SS), (10 * SS, 16 * SS), (19 * SS, 3 * SS)), fill=255, width=3 * SS,
                                    joint="curve")
            out.alpha_composite(paint(ck, GOLD, 0.8 * SS, k=3.0, tilt=0.4, line=SS))
        else:
            m = Image.new("L", (W, W), 0)
            ImageDraw.Draw(m).rounded_rectangle((3 * SS, 3 * SS, W - 3 * SS, W - 3 * SS), 2 * SS, fill=255)
            rim, inner = ring(m, int(2.2 * SS))
            out.paste((20, 8, 4, 255), (0, 0), inner)
            inner_shadow(out, inner, 3 * SS, 200)
            out.alpha_composite(paint(rim, GOLD if state == "hover" else GOLD_DIM, 1.2 * SS, k=3.2, tilt=0.6,
                                      line=int(1.2 * SS)))
        put(bk, out, ox - 3, oy - 3)
    return trim(render(draw, (s + 12, s + 12)), (ox, oy))


# ================================================================== the character switch (r3.switch)
BAR_H = 24
SW_PAD = 3
SW_W = 160                         # well and pillow drawn this wide: crop the middle to fit, stretch past it


def switch_frame():
    """The gold bezel and its dark bed, 64 x 30, for a 9-slice cut at 8."""
    tw, th = 64, BAR_H + 2 * SW_PAD

    def draw(bk):
        W, H = tw * U, th * U
        outer = Image.new("L", (W, H), 0)
        ImageDraw.Draw(outer).rounded_rectangle((0, 0, W - 1, H - 1), 4 * U, fill=255)
        rim, bed = ring(outer, SW_PAD * U - U)
        fr = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        fr.paste((14, 4, 2, 255), (0, 0), bed)
        fr.alpha_composite(paint(rim, GOLD_DIM, 1.2 * U, k=3.2, tilt=0.6, line=int(1.5 * U)))
        put(bk, fr, 4, 4)
    rgba = render(draw, (tw + 8, th + 8))
    return rgba.crop((4, 4, 4 + tw, 4 + th)), (0, 0)


def switch_well():
    """The chosen half, pressed deep: SW_W x 24."""
    def draw(bk):
        W, H = SW_W * U, BAR_H * U
        out = _vgrad(W, H, [(0, (4, 1, 0)), (0.5, (16, 4, 2)), (1, (26, 7, 4))]).convert("RGBA")
        inner_shadow(out, Image.new("L", (W, H), 255), 9 * U, 250, (0, 0, 0))
        d = ImageDraw.Draw(out, "RGBA")
        d.line((0, H - U, W, H - U), fill=(255, 196, 110, 110), width=U)
        d.line((W - U, 0, W - U, H), fill=(255, 196, 110, 60), width=U)
        put(bk, out, 0, 0, Image.new("L", (SW_W, BAR_H), 255))
    return render(draw, (SW_W, BAR_H)), (0, 0)


def switch_pillow(hover=False):
    """The other half, a calm raised leather pillow: SW_W x 24."""
    def draw(bk):
        W, H = SW_W * U, BAR_H * U
        m = Image.new("L", (W, H), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, W - 1, H - 1), 2 * U, fill=255)
        stops = [(0, (30, 9, 4)), (90, (70, 24, 12)), (128, (96, 36, 18) if hover else (84, 30, 15)),
                 (170, (124, 52, 26) if hover else (110, 44, 22)), (255, (176, 92, 48))]
        body = paint(m, stops, 3 * U, k=1.8, tilt=1.6, grain=grain((W, H), 9, 3 * U, 10))
        d = ImageDraw.Draw(body, "RGBA")
        d.line((U, U, W - U, U), fill=(214, 150, 90, 110), width=U)
        d.line((U, H - U, W - U, H - U), fill=(10, 2, 0, 200), width=U)
        put(bk, body, 0, 0)
    return render(draw, (SW_W, BAR_H)), (0, 0)


# ================================================================== the scroll bar (pages/pbase.scrollbar)
UMBER = (70, 40, 12)


def _gem(d, x, y, r=2):
    d.polygon([(x, y - r - 1.5), (x + r + 1.5, y), (x, y + r + 1.5), (x - r - 1.5, y)], fill=UMBER)
    d.polygon([(x, y - r), (x + r, y), (x, y + r), (x - r, y)], fill=(204, 150, 58))


def _blend_col(bk, box, col, a):
    reg = bk.crop(box)
    bk.paste(Image.blend(reg, Image.new("RGB", reg.size, col), a), box[:2])


def scroll_groove(length=64):
    """The groove pressed into the paper between two gilt finials: drawn for a bar from top = 0 to
    bot = length (the finials' outer tips). 3-slice vertically: caps 10 px, the middle stretches."""
    x = 6

    def draw(bk):
        top, bot = 4, 4 + length
        g0, g1 = top + 7, bot - 7
        _blend_col(bk, (x - 2, g0, x + 3, g1), (96, 58, 24), 0.30)
        _blend_col(bk, (x - 3, g0, x - 2, g1), (60, 34, 12), 0.45)
        _blend_col(bk, (x + 3, g0, x + 4, g1), (252, 228, 180), 0.45)
        d = ImageDraw.Draw(bk)
        _gem(d, x, top + 3)
        _gem(d, x, bot - 3)
    return trim(render(draw, (13, length + 8)), (x, 4))


def scroll_thumb(th=40):
    """The thumb, a leather tab: oxblood, edged dark, a gilt hairline inside, three grip notches, its shadow.
    Drawn th tall; it ships as caps and a stretchable middle, with the grip as its own piece."""
    x, ty = 7, 3

    def draw(bk):
        sh = Image.new("L", bk.size, 0)
        ImageDraw.Draw(sh).rounded_rectangle((x - 4, ty + 2, x + 6, ty + th + 2), 3, fill=120)
        bk.paste(Image.new("RGB", bk.size, (50, 24, 6)), (0, 0), sh.filter(ImageFilter.GaussianBlur(1.5)))
        d = ImageDraw.Draw(bk)
        d.rounded_rectangle((x - 5, ty, x + 5, ty + th), 3, fill=(46, 6, 4))
        d.rounded_rectangle((x - 4, ty + 1, x + 4, ty + th - 1), 2, fill=(128, 22, 12))
        d.rounded_rectangle((x - 3, ty + 2, x + 3, ty + th - 2), 2, outline=(196, 146, 66))
        d.line((x - 2, ty + 4, x - 2, ty + th - 5), fill=(176, 58, 38))
        cy = ty + th // 2
        for k in (-3, 0, 3):
            d.line((x - 2, cy + k, x + 2, cy + k), fill=(52, 8, 4))
            d.line((x - 2, cy + k + 1, x + 2, cy + k + 1), fill=(170, 64, 40))
    return trim(render(draw, (17, th + 10)), (x, ty))


# ================================================================== the top corner pieces as overlays
def corners_overlay():
    """The two top corner pieces alone (outline, cast shadow, metal, lit as the book is), for drawing over a
    chosen tab (the mock's corners_on_top). Returns {name: (sprite, (x, y) on the canvas)}."""
    S = KIT.S
    KIT.CORNER_SCALE = KIT.V4["cscale"]
    lo, hi = 64, 192
    ims = []
    for g in (lo, hi):
        big = Image.new("RGB", (KIT.W * S, KIT.H * S), (g, g, g))
        for cn in ("tl", "tr"):
            KIT.corner_paste(big, "cast", cn)
        ims.append(big)
    rgba = KIT.unmatte(ims[0], ims[1], lo, hi)
    g = KIT.Geo(KIT.V4["margin"])
    lit = KIT.relight(rgba.convert("RGB"), KIT.V4["light"], g)
    lit.putalpha(rgba.getchannel("A"))
    small = lit.convert("RGBa").resize((KIT.W, KIT.H), Image.LANCZOS).convert("RGBA")
    out = {}
    for name, box in (("corner-tl", (0, 0, KIT.W // 2, 200)), ("corner-tr", (KIT.W // 2, 0, KIT.W, 200))):
        spr, (dx, dy) = trim(small.crop(box))
        out[name] = (spr, (box[0] + dx, box[1] + dy))
    return out
