"""Feat marks for the Dungeons page's feat wells (stylist, 2026-12-17). 64 px cells,
drawn for ~32 px: row 0 earned (sepia line + one 6e wash), row 1 unearned
(faint outline). Kinds: slay, crown, set, clock, wings, sweep, shield, story. MIT."""
import math, sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops
S = 512                     # draw box per cell
INK = (58, 32, 10)
W = {"rubric": (150, 40, 28), "verdigris": (92, 133, 112), "ochre": (184, 140, 64), "slate": (92, 102, 122), "ember": (199, 102, 46)}

def L(): m = Image.new("L", (S, S), 0); return m, ImageDraw.Draw(m)
def rot(pts, a, ox, oy):
    c, s = math.cos(a), math.sin(a)
    return [(ox + x * c - y * s, oy + x * s + y * c) for x, y in pts]

def k_slay(d, ln):          # crossed swords, points up, hilts low
    for a in (-0.52, 0.52):
        blade = [(-17, -140), (0, -200), (17, -140), (17, 110), (-17, 110)]       # point at -200 (up)
        guard = [(-62, 110), (62, 110), (62, 134), (-62, 134)]
        grip = [(-12, 134), (12, 134), (12, 190), (-12, 190)]
        pom = [(-22, 190), (22, 190), (22, 214), (-22, 214)]
        sh = lambda pts: [(x, y + 40) for x, y in pts]
        for part in (blade, guard, grip, pom):
            d.polygon(rot(sh(part), a, 256, 240), fill=255)
        ln.line(rot(sh([(0, -150), (0, 100)]), a, 256, 240), fill=255, width=8)
    return "slate"
def k_crown(d, ln):
    d.polygon([(110, 360), (402, 360), (430, 170), (340, 260), (256, 130), (172, 260), (82, 170)], fill=255)
    d.rectangle([110, 360, 402, 410], fill=255)
    for x, y in ((82, 160), (256, 118), (430, 160)): d.ellipse([x - 24, y - 24, x + 24, y + 24], fill=255)
    ln.ellipse([230, 360, 282, 406], fill=255)
    return "ochre"
def k_set(d, ln):           # three links of a chain: a set in one run
    for i, x in enumerate((130, 256, 382)):
        y = 256
        if i == 1:
            d.rounded_rectangle([x - 80, y - 60, x + 80, y + 60], 60, fill=255); ln.rounded_rectangle([x - 44, y - 22, x + 44, y + 22], 22, fill=255)
        else:
            d.rounded_rectangle([x - 70, y - 120, x + 70, y + 120], 70, fill=255); ln.rounded_rectangle([x - 30, y - 80, x + 30, y + 80], 30, fill=255)
    return "rubric"
def k_clock(d, ln):         # hourglass
    d.polygon([(130, 90), (382, 90), (282, 256), (382, 422), (130, 422), (230, 256)], fill=255)
    d.rectangle([110, 70, 402, 104], fill=255); d.rectangle([110, 408, 402, 442], fill=255)
    ln.polygon([(200, 400), (312, 400), (256, 330)], fill=255)
    return "ochre"
def k_wings(d, ln):         # an open book
    d.polygon([(60, 150), (250, 180), (250, 420), (60, 390)], fill=255)
    d.polygon([(262, 180), (452, 150), (452, 390), (262, 420)], fill=255)
    for y in (220, 270, 320): ln.line([(100, y), (220, y + 20)], fill=255, width=14); ln.line([(292, y + 20), (412, y)], fill=255, width=14)
    return "verdigris"
def k_sweep(d, ln):         # a laurel circlet
    for side in (-1, 1):
        for i in range(7):
            th = math.pi / 2 + side * (0.5 + i * 0.36)
            cx, cy = 256 + 150 * math.cos(th), 256 + 150 * math.sin(th)
            a = th + side * math.pi / 2 - side * 0.5
            leaf = [(0, 0), (40, -34), (110, 0), (40, 34)]
            d.polygon(rot(leaf, a, cx, cy), fill=255)
    return "verdigris"
def k_shield(d, ln):
    pts = [(110, 90), (402, 90), (402, 250)]
    for i in range(21):
        t = i / 20
        pts.append((402 - 146 * t, 250 + 180 * math.sin(t * math.pi / 2)))
    for i in range(21):
        t = i / 20
        pts.append((256 - 146 * t, 430 - 180 * (1 - math.cos(t * math.pi / 2))))
    pts.append((110, 250))
    d.polygon(pts, fill=255)
    ln.line([(256, 100), (256, 420)], fill=255, width=16); ln.line([(120, 220), (392, 220)], fill=255, width=16)
    return "slate"
def k_story(d, ln):         # a sealed scroll
    d.rectangle([110, 130, 402, 380], fill=255)
    d.ellipse([70, 120, 150, 390], fill=255); d.ellipse([362, 120, 442, 390], fill=255)
    for y in (190, 240, 290): ln.line([(170, y), (360, y)], fill=255, width=12)
    ln.ellipse([300, 300, 380, 380], fill=255)
    return "ochre"
KINDS = [k_slay, k_crown, k_set, k_clock, k_wings, k_sweep, k_shield, k_story]

def outline(m, w):
    return ImageChops.subtract(m, m.filter(ImageFilter.MinFilter(w)))

def cell(fn, earned):
    sil, d = L(); ln, dl = L()
    col = fn(d, dl)
    sil = sil.filter(ImageFilter.MaxFilter(5))
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    if earned:
        wl = Image.new("RGBA", (S, S), W[col] + (0,)); wl.putalpha(sil.point(lambda v: int(v * 0.78)))
        img.alpha_composite(wl)
        ink = ImageChops.lighter(outline(sil, 29), ImageChops.multiply(ln, sil))
        il = Image.new("RGBA", (S, S), INK + (0,)); il.putalpha(ink); img.alpha_composite(il)
    else:
        ink = ImageChops.lighter(outline(sil, 21), ImageChops.multiply(ln, sil).point(lambda v: v // 2))
        il = Image.new("RGBA", (S, S), INK + (0,)); il.putalpha(ink.point(lambda v: int(v * 0.42))); img.alpha_composite(il)
    return img.resize((64, 64), Image.LANCZOS)

if __name__ == "__main__":
    out = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
    for i, fn in enumerate(KINDS):
        out.alpha_composite(cell(fn, True), (i * 64, 0)); out.alpha_composite(cell(fn, False), (i * 64, 64))
    out.save(os.path.join(sys.argv[1], "Art", "book", "feat-marks.tga"), compression="tga_rle")
    if len(sys.argv) > 2:
        bg = Image.new("RGBA", (1024, 256), (226, 196, 142, 255)); bg.alpha_composite(out.resize((1024, 256), Image.LANCZOS)); bg.save(sys.argv[2])
