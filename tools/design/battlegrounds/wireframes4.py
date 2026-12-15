"""Round 4 of the Battlegrounds tab wireframes: art, laurels, Share.

Joe, 2026-11-29: "I don't think the prose fits in the battleground ledger.
I do like the laurels idea - let's expand it if we can. This should also
have a share button like the campaigns do, I think. The icons for recent
win/loss streak I don't think are needed - let's do something else with
that space. I like the rep bar chosen. I feel like there should be images
or art on these pages as well, they're just so plain. What can we do for
each battleground spread to make it feel unique to that battleground?"

Still grey-box wireframes (helpers from wireframes.py). Art is drawn as
labelled picture boxes: a sepia hatch with a rough hand-drawn silhouette, a
teal "ART" label, its size in design px, and where it would come from, every
source "to be confirmed" (the data note's section 9 is the inventory). No
Blizzard art is pasted in. Placements and silhouettes are rough.

    python tools/design/battlegrounds/wireframes4.py

Writes r4_*.png to tools/out/design/battlegrounds/ (git-ignored).
"""
import os
import random
from PIL import Image, ImageDraw, ImageFilter

from wireframes import (Canvas, F, FB, PI, OUT, W, H, CAP, INK, FADED, RUBRIC, BOXL, SHEET, PAPER, DIM,
                        GILT, GILT_D, BAND, GUILD, rep_bar, itabs, scrollbar, guild_rows, diamond)

ART = (28, 104, 120)          # annotation colour for art boxes (not page ink)
SEPIA = (204, 176, 130)
SEPIA_M = (176, 142, 96)
SEPIA_D = (118, 86, 50)
CHIP = (246, 240, 224)
NOTE4 = ('Teal "ART" boxes: where a picture goes and its size; every art source is to be confirmed in the client (data note, section 9). '
         'Small blue "?" = needs an in-game check. Positions on the maps are rough.')

# ---------------------------------------------------------------- data (placeholders)
BG = {
    "WSG": dict(name="Warsong Gulch", short="Warsong", m=41, w=24, l=15, left=2, kb="290", d="176",
                fac=("Silverwing Sentinels", "Warsong Outriders"), st="Honored", cur="4,200 / 12,000", fr=0.35,
                est="about 14 matches to Revered", sides=("Silverwing Hold", "Warsong Lumber Mill"),
                obj=[("Flags captured ?", "19"), ("Flags returned ?", "31")], col="FLAGS ?", paint="the gulch's trees and the two forts"),
    "AB": dict(name="Arathi Basin", short="Arathi", m=37, w=18, l=19, left=0, kb="260", d="190",
               fac=("League of Arathor", "The Defilers"), st="Friendly", cur="2,100 / 3,000", fr=0.70,
               est="about 6 matches to Honored", sides=("Trollbane Hall", "Defiler's Den"),
               obj=[("Bases assaulted ?", "41"), ("Bases defended ?", "27")], col="BASES ?", paint="the basin's farm, mill and smithy"),
    "AV": dict(name="Alterac Valley", short="Alterac", m=34, w=22, l=12, left=0, kb="253", d="141",
               fac=("Stormpike Guard", "Frostwolf Clan"), st="Revered", cur="4,300 / 21,000", fr=0.20,
               est="about 25 matches to Exalted", sides=("Dun Baldar", "Frostwolf Keep"),
               obj=[("Towers assaulted ?", "14"), ("Towers defended ?", "9"), ("Graveyards assaulted ?", "22"),
                    ("Graveyards defended ?", "11")], col="TOWERS ?", paint="snow peaks and Dun Baldar's walls"),
}
# Arathi's bases (x, y on a square map) and how often your side held each at the end (check 11, POIs)
AB_BASES = [("Stables", .30, .28, 21), ("Gold Mine", .72, .30, 9), ("Blacksmith", .50, .50, 14),
            ("Lumber Mill", .28, .64, 17), ("Farm", .70, .72, 8)]
# Alterac, north (Alliance) to south: name, kind, y, x, "fell" count for towers (POIs at the end, check 11)
AV_NODES = [('Dun Baldar', 'keep', 0.03, 0.5, None),
            ('Dun Baldar bunkers', 'tower', 0.09, 0.64, 2),
            ('Stormpike Aid Station', 'gy', 0.15, 0.34, None),
            ('Stormpike Graveyard', 'gy', 0.21, 0.58, None),
            ('Icewing Bunker', 'tower', 0.27, 0.4, 6),
            ('Stonehearth Graveyard', 'gy', 0.34, 0.62, None),
            ('Stonehearth Bunker', 'tower', 0.41, 0.4, 8),
            ('Snowfall Graveyard', 'gy', 0.48, 0.54, None),
            ('Iceblood Tower', 'tower', 0.55, 0.42, 19),
            ('Iceblood Graveyard', 'gy', 0.62, 0.62, None),
            ('Tower Point', 'tower', 0.69, 0.4, 17),
            ('Frostwolf Graveyard', 'gy', 0.76, 0.58, None),
            ('Frostwolf towers', 'tower', 0.83, 0.42, 11),
            ('Frostwolf Relief Hut', 'gy', 0.9, 0.64, None),
            ('Frostwolf Keep', 'keep', 0.97, 0.5, None)]

# laurels: name, tier, times earned, the rule (data note section 8; names Claude's)
LAURELS = {
    "WSG": [("Three standards", "rare", 1, "captured all three flags yourself"),
            ("Flag warden", "uncommon", 3, "returned three or more flags"),
            ("Standard taken", "common", 7, "captured a flag"),
            ("First victory", "common", 1, "your first win in the Gulch, Dec 3")],
    "AB": [("Unmoved", "uncommon", 4, "defended three or more bases"),
           ("Banner raiser", "uncommon", 2, "assaulted three or more bases"),
           ("Under one banner", "common", 9, "fought with a guildmate"),
           ("First victory", "common", 1, "your first win in the Basin, Dec 4")],
    "AV": [("Revered", "uncommon", 1, "with the Stormpike Guard, Dec 7"),
           ("Stormer", "uncommon", 5, "assaulted three or more towers or graveyards"),
           ("Unmoved", "uncommon", 2, "defended three or more towers"),
           ("First victory", "common", 1, "your first win in the Valley, Dec 3")],
}
REACH = {"WSG": [("Veteran of the Gulch", "uncommon", "41 of 50 matches", 41 / 50), ("Shut out", "rare", "win without the Horde scoring", None)],
         "AB": [("Veteran of the Basin", "uncommon", "37 of 50 matches", 37 / 50)],
         "AV": [("Exalted", "rare", "about 25 matches", 0.20), ("Veteran of the Valley", "uncommon", "34 of 50 matches", 34 / 50)]}

RES = {"W": "Won", "L": "Lost", "-": "Left"}
ROWS = [("Dec 9", "W", "14m", "9 / 3", "2 / 1", ("Standard taken", "common", 0)), ("Dec 9", "L", "22m", "4 / 7", "0 / 3", None),
        ("Dec 8", "W", "9m", "12 / 0", "3 / 0", ("Three standards", "rare", 0)), ("Dec 7", "W", "18m", "6 / 5", "1 / 2", None),
        ("Dec 7", "-", "6m", "1 / 2", "0 / 0", None), ("Dec 6", "W", "11m", "8 / 1", "2 / 1", ("Flag warden", "uncommon", 0)),
        ("Dec 5", "L", "20m", "5 / 6", "1 / 1", None), ("Dec 5", "W", "16m", "7 / 4", "0 / 4", ("Flag warden", "uncommon", 0)),
        ("Dec 4", "W", "13m", "10 / 2", "1 / 0", None), ("Dec 3", "L", "24m", "2 / 8", "0 / 1", None),
        ("Dec 3", "W", "12m", "6 / 3", "2 / 2", ("First victory", "common", 0)), ("Dec 2", "L", "19m", "4 / 5", "0 / 0", None),
        ("Dec 2", "W", "15m", "5 / 2", "1 / 1", None)]
OBJ_ROWS = {"WSG": None, "AB": ["3 / 1", "0 / 2", "4 / 0", "1 / 2", "0 / 0", "2 / 3", "1 / 1", "0 / 4", "2 / 0", "0 / 1", "2 / 2", "1 / 0", "1 / 1"],
            "AV": ["2 / 1", "0 / 1", "3 / 0", "1 / 2", "0 / 0", "2 / 1", "1 / 1", "0 / 3", "2 / 0", "0 / 1", "1 / 2", "1 / 0", "1 / 1"]}
ROW_LAUREL = {"AB": ["Unmoved", "Banner raiser", "Under one banner"], "AV": ["Stormer", "Unmoved", "Revered"]}


# ---------------------------------------------------------------- art boxes
def _jit(rnd, v, a):
    return v + rnd.uniform(-a, a)


def sil_map(d, w, h, kind, rnd):
    """A rough hand-drawn map silhouette, in the box's own coordinates."""
    if kind == "WSG":
        port = h >= w
        n = 14
        pts_l, pts_r = [], []
        for i in range(n + 1):
            t = i / n
            if port:
                cx = w * (0.5 + 0.12 * __import__("math").sin(t * 5.2))
                half = w * (0.20 + 0.06 * __import__("math").sin(t * 9))
                pts_l.append((cx - half, h * (0.06 + 0.88 * t)))
                pts_r.append((cx + half, h * (0.06 + 0.88 * t)))
            else:
                cy = h * (0.5 + 0.12 * __import__("math").sin(t * 5.2))
                half = h * (0.20 + 0.06 * __import__("math").sin(t * 9))
                pts_l.append((w * (0.06 + 0.88 * t), cy - half))
                pts_r.append((w * (0.06 + 0.88 * t), cy + half))
        d.polygon(pts_l + pts_r[::-1], fill=(214, 190, 146), outline=SEPIA_D)
        for _ in range(int(w * h / 900)):
            x, y = rnd.uniform(4, w - 4), rnd.uniform(4, h - 4)
            rr = rnd.uniform(2.5, 5)
            d.ellipse((x - rr, y - rr, x + rr, y + rr), outline=SEPIA_M)
        for (fx, fy) in ((0.5, 0.08), (0.5, 0.92)) if port else ((0.08, 0.5), (0.92, 0.5)):
            x, y = fx * w, fy * h
            d.rectangle((x - 12, y - 8, x + 12, y + 8), fill=SEPIA_M, outline=SEPIA_D)
    elif kind == "AB":
        pts = []
        import math
        for i in range(24):
            a = i / 24 * 2 * math.pi
            r = 0.44 + rnd.uniform(-0.04, 0.03)
            pts.append((w * (0.5 + r * math.cos(a)), h * (0.5 + r * math.sin(a))))
        d.polygon(pts, fill=(214, 190, 146), outline=SEPIA_D)
        d.line([(w * 0.05, h * 0.42), (w * 0.3, h * 0.46), (w * 0.55, h * 0.38), (w * 0.95, h * 0.44)], fill=SEPIA_M, width=3)
        for _, x, y, _n in AB_BASES:
            d.line((w * 0.5, h * 0.5, w * x, h * y), fill=SEPIA_M)
        for _ in range(int(w * h / 1400)):
            x, y = rnd.uniform(4, w - 4), rnd.uniform(4, h - 4)
            d.line((x - 4, y, x + 4, y), fill=SEPIA_M)
        for _, x, y, _n in AB_BASES:
            d.rectangle((w * x - 6, h * y - 5, w * x + 6, h * y + 5), fill=SEPIA_M, outline=SEPIA_D)
        for x, y in ((0.12, 0.12), (0.88, 0.88)):
            d.rectangle((w * x - 10, h * y - 7, w * x + 10, h * y + 7), fill=SEPIA_M, outline=SEPIA_D)
    elif kind == "AV":
        import math
        pts_l, pts_r = [], []
        for i in range(21):
            t = i / 20
            cx = w * (0.5 + 0.10 * math.sin(t * 6.1))
            half = w * (0.26 + 0.05 * math.sin(t * 11))
            pts_l.append((cx - half, h * (0.01 + 0.98 * t)))
            pts_r.append((cx + half, h * (0.01 + 0.98 * t)))
        d.polygon(pts_l + pts_r[::-1], fill=(222, 202, 164), outline=SEPIA_D)
        for side in (0, 1):
            for i in range(10):
                y = h * (0.04 + i * 0.1 + rnd.uniform(-0.02, 0.02))
                x = w * (0.08 if side == 0 else 0.92) + rnd.uniform(-4, 4)
                s = rnd.uniform(8, 13)
                d.polygon([(x - s, y + s), (x, y - s), (x + s, y + s)], outline=SEPIA_D, fill=SEPIA_M)
                d.line((x - s * 0.4, y - s * 0.2, x, y - s, x + s * 0.4, y - s * 0.2), fill=(236, 224, 200))
        for x, y in ((0.5, 0.03), (0.5, 0.97)):
            d.rectangle((w * x - 14, h * y - 6, w * x + 14, h * y + 6), fill=SEPIA_M, outline=SEPIA_D)


def sil_paint(d, w, h, kind, rnd):
    """A loading-screen painting, roughly: horizon, hills, one landmark."""
    for i in range(int(h * 0.55)):
        t = i / (h * 0.55)
        col = tuple(int(a + (b - a) * t) for a, b in zip((226, 206, 168), SEPIA))
        d.line((0, i, w, i), fill=col)
    pts = [(0, h)]
    for i in range(13):
        x = w * i / 12
        y = h * (0.52 + rnd.uniform(-0.10, 0.06) if kind != "AV" else 0.40 + rnd.uniform(-0.22, 0.08))
        pts.append((x, y))
    pts.append((w, h))
    d.polygon(pts, fill=SEPIA_M, outline=SEPIA_D)
    if kind == "AV":
        for p in pts[1:-1:2]:
            d.line((p[0] - 8, p[1] + 8, p[0], p[1], p[0] + 8, p[1] + 8), fill=(240, 230, 210), width=2)
        x = w * 0.62
        d.rectangle((x, h * 0.36, x + 26, h * 0.78), fill=SEPIA_D)
        for k in range(4):
            d.rectangle((x + k * 7, h * 0.32, x + k * 7 + 4, h * 0.36), fill=SEPIA_D)
    elif kind == "WSG":
        for _ in range(16):
            x, y = rnd.uniform(0, w), h * rnd.uniform(0.5, 0.9)
            s = rnd.uniform(10, 22)
            d.polygon([(x - s * 0.5, y), (x, y - s * 1.6), (x + s * 0.5, y)], fill=SEPIA_D)
        x = w * 0.30
        d.line((x, h * 0.2, x, h * 0.7), fill=INK, width=2)
        d.polygon([(x, h * 0.2), (x + 26, h * 0.28), (x, h * 0.36)], fill=SEPIA_D)
    else:
        x = w * 0.58
        d.polygon([(x, h * 0.72), (x, h * 0.48), (x + 22, h * 0.34), (x + 44, h * 0.48), (x + 44, h * 0.72)], fill=SEPIA_D)
        cx, cy = w * 0.28, h * 0.48
        for a in range(4):
            import math
            ang = a * math.pi / 2 + 0.4
            d.line((cx, cy, cx + 22 * math.cos(ang), cy + 22 * math.sin(ang)), fill=SEPIA_D, width=3)
        d.rectangle((cx - 4, cy, cx + 4, h * 0.72), fill=SEPIA_D)
        for i in range(6):
            y = h * (0.78 + i * 0.04)
            d.line((0, y, w, y + rnd.uniform(-3, 3)), fill=SEPIA_D)


def sil_crest(d, w, h, kind, rnd):
    d.polygon([(w * 0.12, h * 0.10), (w * 0.88, h * 0.10), (w * 0.88, h * 0.55), (w * 0.5, h * 0.94), (w * 0.12, h * 0.55)],
              fill=SEPIA_M, outline=SEPIA_D)
    d.line((w * 0.5, h * 0.18, w * 0.5, h * 0.80), fill=SEPIA_D, width=2)
    d.line((w * 0.24, h * 0.40, w * 0.76, h * 0.40), fill=SEPIA_D, width=2)


def sil_tabard(d, w, h, kind, rnd):
    d.polygon([(w * 0.2, h * 0.08), (w * 0.8, h * 0.08), (w * 0.9, h * 0.30), (w * 0.78, h * 0.34), (w * 0.78, h * 0.94),
               (w * 0.22, h * 0.94), (w * 0.22, h * 0.34), (w * 0.10, h * 0.30)], fill=SEPIA_M, outline=SEPIA_D)
    d.ellipse((w * 0.34, h * 0.36, w * 0.66, h * 0.62), outline=SEPIA_D, width=2)


def sil_emblem(d, w, h, kind, rnd):
    import math
    cx, cy, r = w / 2, h / 2, min(w, h) * 0.42
    d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=SEPIA_D, width=2)
    pts = [(cx + r * 0.7 * math.cos(a * math.pi / 5 - math.pi / 2) * (1 if a % 2 == 0 else 0.45),
            cy + r * 0.7 * math.sin(a * math.pi / 5 - math.pi / 2) * (1 if a % 2 == 0 else 0.45)) for a in range(10)]
    d.polygon(pts, fill=SEPIA_M, outline=SEPIA_D)


SIL = {"map": sil_map, "paint": sil_paint, "crest": sil_crest, "tabard": sil_tabard, "emblem": sil_emblem}


def chip(c, x, y, s, anchor="lt", f=None):
    f = f or F[11]
    w = c.d.textlength(s, font=f)
    x0 = x if anchor[0] == "l" else x - w
    c.d.rectangle((x0 - 3, y - 1, x0 + w + 3, y + 13), fill=CHIP, outline=ART)
    c.text(x0, y + 1, s, f, ART, "lt")


def artbox(c, r, what, kind, label, src, fade=1.0, soft=True, oval=False, seed=3, labels="tl", size=True, at=None):
    """A picture placeholder: sepia hatch + silhouette, soft edge, teal label."""
    x0, y0, x1, y1 = [int(v) for v in r]
    w, h = x1 - x0, y1 - y0
    layer = Image.new("RGB", (w, h), SEPIA)
    d = ImageDraw.Draw(layer)
    for k in range(-h, w, 10):
        d.line((k, 0, k + h, h), fill=(194, 164, 118))
    SIL[what](d, w, h, kind, random.Random(seed))
    mask = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(mask)
    ins = 8 if soft else 0
    if oval:
        md.ellipse((ins, ins, w - ins, h - ins), fill=int(255 * fade))
    else:
        md.rounded_rectangle((ins, ins, w - ins, h - ins), radius=12 if soft else 0, fill=int(255 * fade))
    if soft:
        mask = mask.filter(ImageFilter.GaussianBlur(7))
    c.im.paste(layer, (x0, y0), mask)
    if labels:
        tx = x0 + 6 if "l" in labels else x1 - 6
        an = "lt" if "l" in labels else "rt"
        ty = y0 + 6 if "t" in labels else y1 - 34
        if at:
            tx, ty, an = at
        chip(c, tx, ty, "ART  " + label, an)
        chip(c, tx, ty + 16, ("%d × %d · " % (w, h) if size else "") + src + " · tbc", an)


def crest(c, cx, cy, bgk, s=30, side=0, tag=True):
    artbox(c, (cx - s / 2, cy - s * 0.6, cx + s / 2, cy + s * 0.6), "crest", bgk, "", "", soft=False, labels="")
    if tag:
        c.text(cx, cy - s * 0.6 - 3, "crest", F[11], ART, "ms")


# ---------------------------------------------------------------- laurels
def glyph(c, cx, cy, s, bgk, col):
    d = c.d
    if bgk == "WSG":
        d.line((cx - s * 0.35, cy + s * 0.8, cx - s * 0.35, cy - s * 0.8), fill=col, width=2)
        d.polygon([(cx - s * 0.35, cy - s * 0.8), (cx + s * 0.6, cy - s * 0.45), (cx - s * 0.35, cy - s * 0.05)], fill=col)
    elif bgk == "AB":
        import math
        for i in range(5):
            a = i * 2 * math.pi / 5 - math.pi / 2
            x, y = cx + s * 0.62 * math.cos(a), cy + s * 0.62 * math.sin(a)
            d.rectangle((x - s * 0.16, y - s * 0.16, x + s * 0.16, y + s * 0.16), fill=col)
    elif bgk == "AV":
        d.rectangle((cx - s * 0.32, cy - s * 0.4, cx + s * 0.32, cy + s * 0.8), fill=col)
        for k in (-1, 0, 1):
            d.rectangle((cx + k * s * 0.24 - s * 0.08, cy - s * 0.65, cx + k * s * 0.24 + s * 0.08, cy - s * 0.4), fill=col)
    elif bgk == "GUILD":
        d.line((cx - s * 0.5, cy - s * 0.8, cx - s * 0.5, cy + s * 0.8), fill=col, width=2)
        d.rectangle((cx - s * 0.5, cy - s * 0.8, cx + s * 0.5, cy + s * 0.1), fill=col)
    else:   # all fields: crossed blades
        d.line((cx - s * 0.7, cy - s * 0.7, cx + s * 0.7, cy + s * 0.7), fill=col, width=2)
        d.line((cx + s * 0.7, cy - s * 0.7, cx - s * 0.7, cy + s * 0.7), fill=col, width=2)


TIER_R = {"rare": 19, "uncommon": 15, "common": 12}


def medallion(c, cx, cy, bgk, tier, earned=True, count=0, r=None, progress=None):
    """A laurel: a medallion carrying the battleground's emblem. Three tiers,
    told apart by size and material: common printed in ink (tone on tone),
    uncommon struck in rubric, rare in gilt inside a leaf wreath. Unearned:
    a faint dashed ring, the emblem faint, and a thin arc for progress."""
    d = c.d
    r = r or TIER_R[tier]
    import math
    if not earned:
        for k in range(24):
            if k % 2 == 0:
                a0, a1 = k * 15, k * 15 + 11
                d.arc((cx - r, cy - r, cx + r, cy + r), a0, a1, fill=DIM, width=1)
        if progress:
            d.arc((cx - r - 3, cy - r - 3, cx + r + 3, cy + r + 3), -90, -90 + 360 * progress, fill=FADED, width=2)
        glyph(c, cx, cy, r * 0.5, bgk, DIM)
        return
    if tier == "rare":
        for side in (-1, 1):
            for k in range(7):
                a = math.radians(110 + k * 22) if side < 0 else math.radians(70 - k * 22)
                x, y = cx + (r + 6) * math.cos(a), cy + (r + 6) * math.sin(a)
                d.ellipse((x - 4, y - 2.5, x + 4, y + 2.5), fill=GILT, outline=GILT_D)
        d.ellipse((cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2), fill=GILT_D)
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=GILT)
        d.ellipse((cx - r + 4, cy - r + 4, cx + r - 4, cy + r - 4), outline=(222, 182, 100))
        glyph(c, cx, cy, r * 0.5, bgk, GILT_D)
    elif tier == "uncommon":
        d.ellipse((cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1), fill=(70, 14, 6))
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=RUBRIC)
        d.ellipse((cx - r + 3, cy - r + 3, cx + r - 3, cy + r - 3), outline=(176, 80, 56))
        glyph(c, cx, cy, r * 0.5, bgk, (236, 210, 170))
    else:
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(222, 200, 158), outline=FADED, width=1)
        d.ellipse((cx - r + 3, cy - r + 3, cx + r - 3, cy + r - 3), outline=(196, 172, 128))
        glyph(c, cx, cy, r * 0.5, bgk, FADED)
    if count > 1:
        c.text(cx + r + 1, cy + r + 1, "×%d" % count, FB[12], RUBRIC, "ls")


def shelf(c, bgk, x0, x1, y, reach=False, head="Laurels"):
    """A battleground's laurels on its own spread: the set it has earned,
    biggest first, set by hand along a gently rising line (not a grid)."""
    c.sub(x0, x1, y, head + ("  ·  %d earned" % sum(n for _, _, n, _ in LAURELS[bgk])))
    items = [(n, t, k, True, None) for n, t, k, _ in LAURELS[bgk]]
    if reach:
        items = items[:3] + [(n, t, 0, False, (s, p)) for n, t, s, p in REACH[bgk][:1]]
    xs = [x0 + 30, x0 + 128, x0 + 222, x0 + 316]
    rnd = random.Random(len(bgk))
    for i, (n, t, k, e, pr) in enumerate(items[:4]):
        cx = xs[i] + rnd.uniform(-3, 3)
        cy = y + 38 + (2 if i % 2 else -1)
        medallion(c, cx, cy, bgk, t, e, k, progress=pr[1] if pr else None)
        c.text(cx, y + 76, n, F[11] if e else PI[12], INK if e else FADED, "ms")
        if pr:
            c.text(cx, y + 89, pr[0], F[11], FADED, "ms")
    return y + (96 if reach else 90)


# ---------------------------------------------------------------- page blocks
def heading(c, cx, y, name, bgk, kicker=None, crest_on=True):
    c.heading(cx, y, name)
    if kicker:
        c.text(cx, y - 32, kicker, F[11], FADED, "mm")
    if crest_on:
        tw = c.d.textlength(name, font=FB[22])
        x = cx - tw / 2 - 22
        crest(c, x, y - 7, bgk, 20, tag=False)
        c.text(x - 14, y - 3, "crest", F[11], ART, "rs")


def kicker(bg):
    s = "%d MATCHES · WON %d · LOST %d" % (bg["m"], bg["w"], bg["l"])
    return s + (" · LEFT %d" % bg["left"] if bg["left"] else "")


def figures(c, bg, y, x0=106, x1=486, step=23, obj=True, base=True):
    rows = []
    if base:
        rows += [("Won / lost ?", "%d / %d" % (bg["w"], bg["l"])), ("Killing blows ?", bg["kb"]), ("Deaths ?", bg["d"])]
    if obj:
        rows += bg["obj"]
    return c.rows(x0, x1, y, rows, step=step, f=F[14])


def r1(c, bgk, y, x0=106, x1=486, side=0, crest_on=True):
    bg = BG[bgk]
    fac = bg["fac"][side]
    c.sub(x0 + (26 if crest_on else 0), x1, y + 10, fac)
    if crest_on:
        crest(c, x0 + 9, y + 4, bgk, 18, tag=False)
    c.text(x0, y + 34, bg["st"], FB[14], RUBRIC)
    c.text(x1, y + 34, bg["cur"], F[13], FADED, "rs")
    rep_bar(c, x0, x1, y + 41, bg["fr"], 8)
    c.text(x0, y + 66, bg["est"], F[13], FADED)
    c.q(x0 + c.d.textlength(bg["est"], font=F[13]) + 2, y + 54)
    return y + 74


def share_btn(c, menu=None, x0=942, y0=99, x1=1019, y1=120):
    """The game's red push button, where Campaigns has it (chronicle-campaigns.md: x 942-1019, y 99-120)."""
    c.d.rounded_rectangle((x0, y0, x1, y1), radius=3, fill=(150, 26, 12), outline=(40, 8, 4))
    c.d.line((x0 + 3, y0 + 2, x1 - 3, y0 + 2), fill=(196, 70, 44))
    c.text((x0 + x1) / 2, (y0 + y1) / 2 + 1, "Share", FB[12], (255, 209, 0), "mm")
    if menu:
        title, items = menu
        mw, mh = 170, 24 + 19 * len(items)
        mx, my = x1 - mw, y1 + 4
        c.d.rectangle((mx, my, mx + mw, my + mh), fill=(16, 14, 20), outline=(150, 150, 160))
        c.text(mx + 10, my + 16, title, FB[12], (255, 209, 0))
        for i, s in enumerate(items):
            c.text(mx + 14, my + 36 + i * 19, s, F[12], (240, 240, 240))


def match_page(c, bgk, chosen=None, share=True, menu=None, rows=ROWS, r=(596, 156, 1006, 640)):
    bg = BG[bgk]
    c.heading(801, 126, "The Matches")
    x0, y0, x1, y1 = r
    c.d.rectangle(r, fill=SHEET, outline=BOXL)
    scrollbar(c, x1 - 10, y0 + 6, y1 - 6)
    for x, s in ((606, "DATE"), (652, "RESULT ?"), (708, "LENGTH"), (760, "KB / D ?"), (820, bg["col"])):
        c.text(x, y0 + 18, s.replace(" ?", ""), F[11], FADED)
        if s.endswith("?"):
            c.q(x + c.d.textlength(s[:-2], font=F[11]) + 1, y0 + 8)
    c.text(x1 - 18, y0 + 18, "LAUREL", F[11], FADED, "rs")
    y = y0 + 46
    objs = OBJ_ROWS[bgk]
    names = ROW_LAUREL.get(bgk)
    li = 0
    for i, m in enumerate(rows):
        if y > y1 - 12:
            break
        lt = m[5]
        if lt and names:
            tiers = {n: t for n, t, _, _ in LAURELS[bgk]}
            lt = (names[li % len(names)], tiers.get(names[li % len(names)], "common"), 0)
            li += 1
        if lt:
            c.d.rectangle((x0 + 2, y - 18, x1 - 14, y + 9), fill=BAND)
        if i == chosen:
            c.d.rectangle((x0 + 2, y - 18, x1 - 14, y + 9), fill=(226, 204, 160), outline=RUBRIC)
        c.text(606, y, m[0], F[13])
        c.text(652, y, RES[m[1]], FB[13] if m[1] == "W" else F[13], RUBRIC if m[1] == "W" else (INK if m[1] == "L" else FADED))
        c.text(708, y, m[2], F[13])
        c.text(760, y, m[3], F[13])
        c.text(820, y, objs[i] if objs else m[4], F[13])
        if lt:
            medallion(c, x1 - 30, y - 5, bgk, lt[1], r=7)
            c.text(x1 - 50, y, lt[0], F[11], RUBRIC if lt[1] != "common" else INK, "rs")
        c.d.line((x0 + 8, y + 9, x1 - 16, y + 9), fill=(225, 205, 168))
        y += 28
    if share:
        share_btn(c, menu)
    return y


def objective(c, bgk, r, onmap=False, side=0, fs=1.0):
    """The battleground's objective as the page's centrepiece. On a print
    (onmap) the marks sit where the place is; as a diagram (ink, no art)
    the same marks stand on the bare page."""
    bg = BG[bgk]
    x0, y0, x1, y1 = r
    w, h = x1 - x0, y1 - y0
    d = c.d
    if bgk == "WSG":
        port = h >= w
        ends = [(0.5, 0.10), (0.5, 0.90)] if port else [(0.24, 0.5), (0.76, 0.5)]
        if side:
            ends = ends[::-1]
        (ax, ay), (bx, by) = [(x0 + w * fx, y0 + h * fy) for fx, fy in ends]
        if not onmap:
            for k in range(20):
                t0, t1 = k / 20, (k + 0.5) / 20
                d.line((ax + (bx - ax) * t0, ay + (by - ay) * t0, ax + (bx - ax) * t1, ay + (by - ay) * t1), fill=FADED, width=2)
        for (fx, fy), mine in (((ax, ay), True), ((bx, by), False)):
            d.line((fx - 8 * fs, fy + 16 * fs, fx - 8 * fs, fy - 22 * fs), fill=INK, width=2 if fs < 1.5 else 3)
            d.polygon([(fx - 8 * fs, fy - 22 * fs), (fx + 18 * fs, fy - 14 * fs), (fx - 8 * fs, fy - 5 * fs)], fill=RUBRIC if mine else FADED)
        own, other = bg["sides"][::-1] if side else bg["sides"]
        lab = [("your flag, at " + own, "taken back", "31"), ("their flag, at " + other, "brought home", "19")]
        for (fx, fy), (where, verb, n) in zip(((ax, ay), (bx, by)), lab):
            tx = x1 + 10
            ty = fy - 4 if port else fy + 22 + 22 * fs
            an = "ls"
            if not port:
                tx, an = fx, "ms"
            c.text(tx, ty, where, PI[13], INK, an)
            c.text(tx, ty + 24, n, FB[22], RUBRIC, an)
            nw = c.d.textlength(n, font=FB[22])
            c.text(tx + (nw + 6 if an == "ls" else 0), ty + 24 if an == "ls" else ty + 40, verb, F[13], FADED, an)
            c.q(tx + (nw + 8 + c.d.textlength(verb, font=F[13]) if an == "ls" else c.d.textlength(verb, font=F[13]) / 2 + 2),
                ty + 12 if an == "ls" else ty + 28)
    elif bgk == "AB":
        pts = {}
        for n, fx, fy, held in AB_BASES:
            pts[n] = (x0 + w * fx, y0 + h * fy)
        if not onmap:
            cx, cy = x0 + w / 2, y0 + h / 2
            for n in pts:
                d.line((cx, cy) + pts[n], fill=(200, 176, 136), width=1)
        for n, fx, fy, held in AB_BASES:
            x, y = pts[n]
            d.rectangle((x - 9, y - 9, x + 9, y + 9), fill=PAPER, outline=INK, width=2)
            d.rectangle((x - 5, y - 5, x + 5, y + 5), fill=RUBRIC)
            c.text(x, y - 15, n, PI[13], INK, "ms")
            c.text(x, y + 26, str(held), FB[16], RUBRIC, "ms")
            c.text(x + c.d.textlength(str(held), font=FB[16]) / 2 + 3, y + 26, "held", F[11], FADED, "ls")
        c.text(x0 + 8, y1 - 8, "held at the end, of 37 ?", F[11], FADED, "ls")
        c.text(x1 - 8, y1 - 8, "assaulted 41 · defended 27 ?", F[12], INK, "rs")
    elif bgk == "AV":
        xs = x0 + w * 0.5
        last = None
        nodes = AV_NODES if not side else AV_NODES
        for n, kind, fy, fx, fell in nodes:
            x, y = x0 + w * fx, y0 + h * fy
            if last and not onmap:
                d.line(last + (x, y), fill=(200, 176, 136), width=1)
            last = (x, y)
        for n, kind, fy, fx, fell in nodes:
            x, y = x0 + w * fx, y0 + h * fy
            if kind == "tower":
                d.rectangle((x - 5, y - 8, x + 5, y + 6), fill=INK)
                d.rectangle((x - 5, y - 11, x - 2, y - 8), fill=INK)
                d.rectangle((x + 2, y - 11, x + 5, y - 8), fill=INK)
            elif kind == "gy":
                d.line((x, y - 7, x, y + 7), fill=INK, width=2)
                d.line((x - 5, y - 2, x + 5, y - 2), fill=INK, width=2)
            else:
                d.rectangle((x - 9, y - 6, x + 9, y + 6), fill=RUBRIC if (fy < 0.5) != bool(side) else FADED, outline=INK)
    return r


def av_list(c, x0, x1, y0, y1, side=0):
    """Alterac's column read beside its map: each place at its own height."""
    for n, kind, fy, fx, fell in AV_NODES:
        y = y0 + (y1 - y0) * fy + 4
        f = FB[12] if kind == "keep" else F[12]
        c.text(x0, y, n, f, INK if kind != "gy" else FADED)
        if fell is not None:
            s = "fell %d" % fell
            c.text(x1, y, s, F[12], RUBRIC if fy > 0.5 else INK, "rs")
        c.d.line((x0 - 14, y - 4, x0 - 4, y - 4), fill=(200, 176, 136))
    c.text(x1, y0 - 6, "TOWERS, OF 34 ?", F[11], FADED, "rs")


# ---------------------------------------------------------------- the three directions
DIR = {"A": "a painted band", "B": "the objective drawn", "C": "the field under the page"}
CAP_DIR = {
    "A": ["A: the battleground's loading-screen painting printed in sepia as a band across the top of the left page (420 × 124), the heading under it with the crest beside it.",
          "Objective figures stay as rows. Laurels as a shelf of medallions carrying the field's emblem; R1 with the faction's crest. Right: matches, result as a word, laurel per row, Share."],
    "B": ["B: a small faded vignette of the painting behind the heading; the page's centrepiece is the objective drawn in the book's ink (no Blizzard art needed for it):",
          "{obj} Your figures stand on the drawing. Laurels and R1 below."],
    "C": ["C: the battleground's own map printed full-bleed and faint under the whole left page; the objective's marks sit where the places are on it. Text prints over",
          "the map, so the print must stay very light (here 30%): the trade-off is legibility. Laurels and R1 at the foot."],
}
OBJ_TEXT = {"WSG": "Warsong's two flags, yours and theirs, with flags taken back and brought home beside them.",
            "AB": "Arathi's five bases as a small diagram, each with how often your side held it at the end.",
            "AV": "Alterac as a column of towers and graveyards up the valley, the towers' 'fell' counts beside."}
NEEDS_DIR = {
    "A": "Needs: a loading-screen texture per battleground readable by addons (path to be confirmed).",
    "B": "Needs: only the book's own drawing for the diagram; the painting vignette as A (to be confirmed).",
    "C": "Needs: the battleground map's art tiles (C_Map.GetMapArtLayerTextures for its map ID, check 6), as My Lands uses for continents (to be confirmed).",
}
NEXT = {"WSG": ("Arathi Basin", "page 2 of 6"), "AB": ("Darkspear Islands", "page 3 of 6"), "AV": ("The Guild", "page 5 of 6")}
PREV = {"WSG": "The Laurels", "AB": "Warsong Gulch", "AV": "Darkspear Islands"}


def dir_page(direction, bgk):
    bg = BG[bgk]
    cap = [s.format(obj=OBJ_TEXT[bgk]) for s in CAP_DIR[direction]]
    cap.append(NEEDS_DIR[direction] + " " + NOTE4)
    c = Canvas("%s  %s: %s" % (direction, bg["name"], DIR[direction]), cap)
    if direction == "A":
        artbox(c, (82, 90, 502, 214), "paint", bgk, "loading-screen painting, sepia print", "LoadScreen texture", labels="tl")
        heading(c, 296, 258, bg["name"], bgk, kicker=kicker(bg))
        y = figures(c, bg, 294, step=22)
        y = shelf(c, bgk, 106, 486, y + 8)
        r1(c, bgk, y)
    elif direction == "B":
        artbox(c, (126, 88, 466, 156), "paint", bgk, "painting vignette, 35%", "LoadScreen texture", fade=0.35, oval=True, labels="")
        chip(c, 470, 92, "ART  vignette, 35%", "rt")
        heading(c, 296, 130, bg["name"], bgk)
        c.text(296, 166, "%s · %s killing blows · %s deaths ?" % (kicker(bg).lower(), bg["kb"], bg["d"]), F[12], FADED, "ms")
        if bgk == "AV":
            objective(c, bgk, (100, 196, 230, 470))
            av_list(c, 250, 486, 196, 470)
            y = 470
        elif bgk == "AB":
            objective(c, bgk, (110, 182, 482, 448))
            y = 452
        else:
            objective(c, bgk, (96, 196, 496, 330), fs=2.0)
            y = c.rows(106, 486, 404, [("Flags, your side ?", "72 to 51"), ("Matches won without conceding ?", "5")], step=22, f=F[14])
        y = shelf(c, bgk, 106, 486, y + 18)
        r1(c, bgk, y - 2)

    else:
        artbox(c, (74, 80, 543, 696), "map", bgk, "map, full-bleed, 30%", "map art tiles", fade=0.30,
               labels="bl", soft=True, at=(538, 80, "rt"))
        heading(c, 296, 124, bg["name"], bgk, kicker=kicker(bg))
        if bgk == "AV":
            objective(c, bgk, (110, 150, 290, 470), onmap=True)
            av_list(c, 300, 486, 150, 470)
            y = 476
        elif bgk == "AB":
            objective(c, bgk, (110, 156, 482, 420), onmap=True)
            y = c.rows(106, 486, 452, [("Won / lost ?", "%d / %d" % (bg["w"], bg["l"])), ("Killing blows · deaths ?", "%s · %s" % (bg["kb"], bg["d"]))], step=22, f=F[14])
        else:
            objective(c, bgk, (110, 150, 290, 430), onmap=True)
            c.rows(300, 486, 270, [("Won / lost ?", "%d / %d" % (bg["w"], bg["l"])), ("Killing blows ?", bg["kb"]), ("Deaths ?", bg["d"]),
                                   ("Flags, your side ?", "72 to 51")], step=22, f=F[13])
            y = 460
        y = shelf(c, bgk, 106, 486, y + 12)
        r1(c, bgk, y)
    match_page(c, bgk)
    c.footer(left=PREV[bgk], right=NEXT[bgk][0], page=NEXT[bgk][1])
    return c.save("r4_%s_%s" % (direction, bgk))


# ---------------------------------------------------------------- recommended per battleground
REC_CAP = ["Recommended (Claude's call): the battleground's own map printed as a plate, soft-edged, as the Campaigns route map and My Lands print the world (C's art, contained),",
           "with the objective's marks and your figures on it (B's centrepiece). Crest on the heading and R1. The laurel shelf: earned, plus the next one in reach. Share as on Campaigns."]


def rec(bgk, side=0, name=None):
    bg = BG[bgk]
    hord = " (a Horde character)" if side else ""
    c = Canvas("Recommended  %s%s" % (bg["name"], hord),
               REC_CAP + ["Needs: the map's art tiles for its map ID (check 6), a crest texture per faction, the emblem for the medallions: all to be confirmed. " + NOTE4])
    heading(c, 296, 124, bg["name"], bgk, kicker=kicker(bg))
    if bgk == "AB":
        artbox(c, (92, 146, 500, 408), "map", bgk, "Arathi Basin's map, sepia print", "map art tiles", labels="tl")
        objective(c, bgk, (112, 160, 480, 404), onmap=True)
        y = c.rows(106, 486, 432, [("Won / lost ?", "%d / %d" % (bg["w"], bg["l"])), ("Killing blows · deaths ?", "%s · %s" % (bg["kb"], bg["d"]))],
                   step=22, f=F[14])
        y += 4
    elif bgk == "AV":
        artbox(c, (92, 142, 280, 482), "map", bgk, "the valley, sepia", "map art tiles", labels="bl")
        objective(c, bgk, (100, 150, 272, 474), onmap=True, side=side)
        av_list(c, 300, 486, 150, 474)
        y = 486
    else:
        artbox(c, (92, 142, 292, 456), "map", bgk, "the gulch, sepia", "map art tiles", labels="tl", at=(486, 238, "rt"))
        objective(c, bgk, (100, 150, 284, 450), onmap=True, side=side)
        c.rows(300, 486, 296, [("Won / lost ?", "%d / %d" % (bg["w"], bg["l"])), ("Killing blows ?", bg["kb"]), ("Deaths ?", bg["d"]),
                               ("Flags, your side ?", "72 to 51" if not side else "68 to 49")], step=22, f=F[13])
        y = 466
    y = shelf(c, bgk, 106, 486, y, reach=True)
    r1(c, bgk, y - 6, side=side)
    match_page(c, bgk)
    c.footer(left=PREV[bgk], right=NEXT[bgk][0], page=NEXT[bgk][1])
    return c.save(name or "r4_recommended_%s" % bgk)


# ---------------------------------------------------------------- first spread, guild spread
CARD_BGS = [("WSG", True, ("Three standards", "rare"), 12), ("AB", True, ("Unmoved", "uncommon"), 16), ("DI", False, None, 0),
            ("AV", True, ("Revered", "uncommon"), 9)]


def card4(c, y, ch, bgk, played, latest, count):
    if bgk == "DI":
        c.d.rectangle((606, y, 996, y + ch), outline=(196, 178, 140), fill=PAPER)
        artbox(c, (612, y + 6, 680, y + ch - 6), "map", "AB", "", "", fade=0.25, soft=False, labels="")
        c.text(692, y + 26, "Darkspear Islands", FB[16], DIM)
        c.q(692 + c.d.textlength("Darkspear Islands", font=FB[16]) + 3, y + 12)
        c.text(692, y + 50, "not yet fought", PI[14], DIM)
        c.text(692, y + ch - 10, "Theramore Expeditionary Force · not met", F[12], DIM)
        return
    bg = BG[bgk]
    c.box((606, y, 996, y + ch), "")
    artbox(c, (612, y + 6, 680, y + ch - 6), "map", bgk, "", "", soft=False, labels="")
    c.text(692, y + 26, bg["name"], FB[16])
    c.text(978, y + 26, "%d won · %d lost" % (bg["w"], bg["l"]), F[13], FADED, "rs")
    c.q(980, y + 12)
    medallion(c, 702, y + 46, bgk, latest[1], r=8)
    c.text(726, y + 51, latest[0], F[13], INK)
    c.text(726 + c.d.textlength(latest[0], font=F[13]) + 6, y + 51, "· latest", PI[12], FADED)
    c.text(978, y + 51, "%d laurels" % count, F[13], RUBRIC, "rs")
    c.text(692, y + ch - 10, bg["fac"][0] + " · " + bg["st"], F[12], FADED)
    rep_bar(c, 880, 978, y + ch - 17, bg["fr"], 5)
    c.text(990, y + ch / 2 + 6, ">", FB[16], RUBRIC, "rs")


def first_spread():
    c = Canvas("First spread with art: the Record | the Fields (1B)",
               ["Left: the Record, then old acquaintances and matches of note (kept), and the laurels' line to their own spread. Your side's emblem printed tone on tone, faint, under",
                "the page (as Campaigns' empty frame prints the horn). Cards: where the seals were, a thumbnail of the field's map, the latest laurel and the laurel count. Thin standing bar kept.",
                "Needs: the faction emblem texture, each battleground's map art (thumbnails), the medallion emblem: all to be confirmed. " + NOTE4])
    artbox(c, (176, 330, 416, 600), "emblem", "", "", "", fade=0.22, labels="")
    chip(c, 416, 584, "ART  your side's emblem, 22% · 240 × 270 · tbc", "rt")
    c.heading(296, 130, "The Record", "THE BATTLES OF LETHALITY · SINCE DEC 3")
    y = c.rows(106, 486, 170, [("Matches", "112"), ("Won / lost ?", "64 / 46"), ("Killing blows ?", "803"),
                               ("Deaths ?", "512"), ("Time in battlegrounds", "31 h")], step=22, f=F[14])
    c.sub(106, 486, y + 6, "Old acquaintances")
    y += 30
    for n, cl, s, g in [("Bluey", "rogue", "met in 14 · your side won 9", True), ("Thornak", "warrior", "met in 11 · won 4", False),
                        ("Seraphine", "priest", "met in 9 · won 7", False)]:
        c.text(110, y, n, FB[13], RUBRIC if g else INK)
        c.text(110 + c.d.textlength(n, font=FB[13]) + 6, y, cl + (" · grudge" if g else ""), PI[13], RUBRIC if g else FADED)
        c.text(486, y, s, F[13], INK, "rs")
        c.q(488, y - 12)
        y += 21
    c.sub(106, 486, y + 8, "Matches of note")
    y += 32
    for a, b in [("Longest", "Dec 3, Warsong: 24 minutes, lost"), ("Best day", "Dec 9: four won of five"),
                 ("Most blows ?", "Dec 8, Warsong: 12, none fell")]:
        unk = a.endswith("?")
        a = a.replace(" ?", "")
        c.text(110, y, a, FB[13])
        if unk:
            c.q(110 + c.d.textlength(a, font=FB[13]) + 2, y - 12)
        c.text(210, y, b, PI[13])
        y += 21
    c.sub(106, 486, y + 8, "Laurels")
    y += 34
    medallion(c, 124, y - 4, "WSG", "rare", r=12)
    c.text(146, y + 1, "37 earned · latest Three standards, Dec 8", F[13])
    c.text(486, y + 1, "The Laurels >", FB[13], RUBRIC, "rs")
    c.heading(801, 130, "The Fields")
    gap = 8
    n = 5
    ch = (636 - 158 - gap * (n - 1)) // n
    yy = 158
    for bgk, played, latest, count in CARD_BGS:
        card4(c, yy, ch, bgk, played, latest, count)
        yy += ch + gap
    c.box((606, yy, 996, yy + ch), "")
    artbox(c, (612, yy + 6, 680, yy + ch - 6), "tabard", "", "", "", soft=False, labels="")
    c.text(692, yy + 26, "The Guild", FB[16])
    c.text(692, yy + 51, "7 guildmates beside you · 26 won of 38", F[13])
    c.q(692 + c.d.textlength("7 guildmates beside you · 26 won of 38", font=F[13]) + 2, yy + 38)
    c.text(990, yy + ch / 2 + 6, ">", FB[16], RUBRIC, "rs")
    c.text(801, 652, "thumbnails: each field's map art, 68 × %d; the guild's: its tabard (tbc)" % (ch - 12), F[11], ART, "mm")
    share_btn(c)
    c.footer(right="The Laurels", page="page 1 of 6")
    return c.save("r4_first_spread")


def guild_spread():
    c = Canvas("The guild spread with art (G1, Together)",
               ["The guild's own tabard printed tone on tone behind the left sheet's head (each guild's spread looks like its guild), and guild laurels in the group records",
                "(Under one banner, War band: the data note's two guild honours). Right unchanged from round 3's G1. No prose. Needs: the guild emblem (GetGuildTabardFiles or the",
                "tabard textures, to be confirmed). " + NOTE4])
    c.heading(296, 116, "The Guild's Battles", "AS IT REACHED LETHALITY")
    c.d.rectangle((96, 172, 500, 640), fill=SHEET, outline=BOXL)
    itabs(c, 100, 172, ["Together", "Members", "Matches"], "Together")
    artbox(c, (318, 182, 492, 366), "tabard", "", "your guild's tabard, 25%", "guild tabard", fade=0.25, labels="")
    chip(c, 490, 612, "ART  the guild's tabard (behind the rows above), 25% · 174 × 184 · tbc", "rt")
    y = c.rows(112, 484, 210, [("Matches with a guildmate ?", "38"), ("Won together ?", "26  (68%)"),
                               ("Won without them ?", "38 of 72  (53%)")], step=24, f=F[14])
    c.sub(112, 484, y + 6, "Group records")
    y = c.rows(112, 484, y + 32, [("Most guildmates in a match ?", "5 · Dec 9"), ("Fastest guild win ?", "8m · WSG"),
                                  ("Longest run together ?", "6 won")], step=24, f=F[14])
    c.sub(112, 484, y + 6, "The band's laurels")
    for i, (n, t, k) in enumerate([("War band", "uncommon", 2), ("Under one banner", "common", 31)]):
        cx = 150 + i * 150
        medallion(c, cx, y + 46, "GUILD", t, count=k)
        c.text(cx, y + 82, n, F[11], INK, "ms")
    c.heading(801, 116, "Fought Beside You")
    c.d.rectangle((598, 172, 1004, 640), fill=SHEET, outline=BOXL)
    itabs(c, 604, 172, ["All", "Warsong", "Arathi", "Darkspear", "Alterac"], "All", off=("Darkspear",))
    for x, s in ((870, "TOGETHER"), (930, "WON"), (990, "LAST")):
        c.text(x, 196, s, F[11], FADED, "rs")
    guild_rows(c, 598, 1004, 224, [(g[0], g[5], g[5] * 2 // 3, "Dec %d" % (9 - i % 7)) for i, g in enumerate(GUILD[1:])],
               [(870, "rs"), (930, "rs"), (990, "rs")], step=34, you=False, ymax=600)
    scrollbar(c, 992, 180, 632)
    c.footer(left="Alterac Valley", page="page 6 of 6", toggle=False)
    return c.save("r4_guild_spread")


# ---------------------------------------------------------------- laurels expanded
ALL = [("rare", [("Three standards", "WSG", 1, "Dec 8"), ("Unbroken, ten", "ALL", 1, "Dec 6")]),
       ("uncommon", [("Flag warden", "WSG", 3, "Dec 6"), ("Unmoved", "AB", 4, "Dec 9"), ("Stormer", "AV", 5, "Dec 7"),
                     ("Revered", "AV", 1, "Dec 7"), ("Every field", "ALL", 1, "Dec 5"), ("Banner raiser", "AB", 2, "Dec 4")]),
       ("common", [("Standard taken", "WSG", 7, "Dec 9"), ("Under one banner", "AB", 9, "Dec 9"), ("To the bitter end", "ALL", 4, "Dec 9"),
                   ("First victory", "WSG", 1, "Dec 3"), ("First victory", "AB", 1, "Dec 4"), ("First victory", "AV", 1, "Dec 3")])]
REACH_ALL = [("Exalted", "AV", "rare", "about 25 matches to go", 0.20), ("Veteran of the Gulch", "WSG", "uncommon", "41 of 50 matches", 0.82),
             ("A hundred blows", "ALL", "uncommon", "803 of 1,000", 0.80), ("Unbroken, five", "ALL", "common", "3 running now", 0.6)]
TIER_NAME = {"rare": "Rare", "uncommon": "Uncommon", "common": "Common"}
WHERE = {"WSG": "Warsong", "AB": "Arathi", "AV": "Alterac", "ALL": "every field"}


def roll_left(c, reach):
    c.heading(296, 116, "The Laurels", "37 EARNED · 11 OF 48 KINDS")
    y = 156
    if reach:
        c.sub(106, 486, y, "In reach")
        y += 26
        for n, bgk, t, s, p in REACH_ALL[:3]:
            medallion(c, 122, y - 4, bgk, t, earned=False, r=10, progress=p)
            c.text(152, y + 1, n, PI[14], INK)
            c.text(486, y + 1, s, F[12], FADED, "rs")
            y += 26
        y += 4
    for tier, items in ALL:
        c.sub(106, 486, y, TIER_NAME[tier])
        y += 26 if tier != "rare" else 34
        show = items if not reach else items[:4]
        for n, bgk, k, date in show:
            r = {"rare": 13, "uncommon": 10, "common": 8}[tier]
            medallion(c, 122, y - 4, bgk, tier, r=r)
            c.text(152, y + 1, n, FB[13] if tier == "rare" else F[13], INK)
            c.text(152 + c.d.textlength(n, font=FB[13] if tier == "rare" else F[13]) + 6, y + 1, WHERE[bgk], PI[12], FADED)
            c.text(440, y + 1, "×%d" % k if k > 1 else "", FB[13], RUBRIC, "rs")
            c.text(486, y + 1, date, F[12], FADED, "rs")
            y += 30 if tier == "rare" else 23
        if reach and len(items) > 4:
            c.text(146, y, "and %d more" % (len(items) - 4), PI[12], FADED)
            y += 18
        y += 6
    return y


def roll_right(c, reach):
    c.heading(801, 116, "Three standards")
    c.d.rectangle((598, 150, 1004, 640), fill=SHEET, outline=BOXL)
    medallion(c, 801, 210, "WSG", "rare", r=34)
    c.text(801, 278, "Rare · Warsong Gulch", F[13], FADED, "ms")
    c.text(801, 302, "Capture all three flags yourself in one match.", PI[15], INK, "ms")
    c.text(801, 326, "Earned once, on Dec 8 ?", F[14], INK, "ms")
    c.d.line((640, 344, 962, 344), fill=BOXL)
    c.text(620, 370, "THE MATCH", F[11], FADED)
    c.rows(620, 980, 396, [("Won in", "9 minutes"), ("Flags", "3 captured, 0 returned"), ("Killing blows · deaths ?", "12 · 0"),
                           ("Other laurels that match", "Unbroken")], step=24, f=F[13])
    c.text(620, 512, "Choosing the match opens it on Warsong Gulch's spread.", PI[13], FADED)
    c.d.line((640, 530, 962, 530), fill=BOXL)
    c.text(620, 556, "IN THE GULCH'S SET", F[11], FADED)
    xs = [640, 706, 776, 846, 920]
    for i, (n, t, k, _) in enumerate(LAURELS["WSG"]):
        medallion(c, xs[i] + (i % 2) * 3, 592 + (i % 2), "WSG", t, count=k, r={"rare": 14, "uncommon": 11, "common": 9}[t])
    if reach:
        medallion(c, xs[4], 594, "WSG", "uncommon", earned=False, r=11, progress=0.82)
    c.text(801, 632, "4 of 9 kinds earned, 12 times" if not reach else "4 of 9 kinds earned; the faint one is in reach", F[11], FADED, "ms")
    share_btn(c, ("Share this laurel", ["Guild", "Party / raid", "Say"]) if reach else None)


def roll(reach):
    tag = "with what's in reach" if reach else "earned only"
    c = Canvas("L2  The Laurels: a spread of their own after the Record, %s" % tag,
               ["Every laurel on one spread, by tier (three tiers, apart in size and material): medallion, name, where, times, last date.",
                ("'In reach' heads it: standing laurels' progress as a faint ring with a thin arc. " if reach else
                 "Earned only: nothing faint; one match shows the one or two earned. ") +
                "Right: the chosen laurel, its match, its field's set; Share. Repeats carry a count (×7), not a row each.",
                NOTE4])
    roll_left(c, reach)
    roll_right(c, reach)
    c.footer(left="The Record", right="Warsong Gulch", page="page 2 of 6")
    return c.save("r4_L2_laurels_spread_%s" % ("reach" if reach else "earned"))


def shelf_view(reach):
    tag = "with the next in reach" if reach else "earned only"
    c = Canvas("L1  A shelf per battleground, its own set (Warsong), %s" % tag,
               ["Each battleground's spread carries its own set on a shelf, the medallions struck with that field's emblem; biggest (rarest) first, set by hand along the line,",
                ("never an even grid. With 'in reach': the next standing laurel sits faint at the end with its progress ('41 of 50'). " if reach else
                 "Earned only: the shelf holds what you have; with none yet it reads 'earned in battle' and takes 30 px. ") +
                "Hovering one names its rule and when; choosing opens it on The Laurels.",
                "Laurels earned in a match also mark its row on the right (the medallion and name, the row's gilt band). " + NOTE4])
    bg = BG["WSG"]
    heading(c, 296, 124, bg["name"], "WSG", kicker=kicker(bg))
    y = figures(c, bg, 170, step=22)
    y = shelf(c, "WSG", 106, 486, y + 14, reach=reach)
    r1(c, "WSG", y + 4)
    match_page(c, "WSG")
    c.footer(left="The Laurels", right="Arathi Basin", page="page 3 of 6")
    return c.save("r4_L1_shelf_%s" % ("reach" if reach else "earned"))


# ---------------------------------------------------------------- Share
SHARE_LINES = [
    ("A match (a row chosen)", "[Warpath] Warsong Gulch, Dec 9: won 3 to 1 in 14 min. 9 killing blows, 3 deaths, 2 flags captured. Laurel: Standard taken."),
    ("A battleground (no row chosen)", "[Warpath] Warsong Gulch: 41 matches, won 24, lost 15. 19 flags captured, 31 returned. Silverwing Sentinels: Honored. 12 laurels."),
    ("A laurel (on The Laurels)", "[Warpath] Laurel: Three standards (rare), Warsong Gulch, Dec 8: captured all three flags in one match."),
]


def share_view():
    c = Canvas("Share  one button, where Campaigns has it; it shares what's chosen",
               ["The game's red push button at the top of the right page, beside the heading (Campaigns' place, x 942-1019, y 99-120): never pressed-in, so it can't read as a toggle, and away from",
                "the page arrows, so it can't read as navigation. No row chosen: the battleground's record. A row chosen: that match. On The Laurels: the chosen laurel. The menu's title says which.",
                "Guild by default, as Campaigns: Guild, Party / raid, Say, Whisper <target>. Plain chat lines, under 255 characters, no automatic posts. Placeholder figures. " + NOTE4])
    bg = BG["WSG"]
    heading(c, 296, 124, bg["name"], "WSG", kicker=kicker(bg))
    y = 156
    c.text(106, y + 14, "WHAT IT POSTS (example chat lines)", F[11], FADED)
    y += 40
    for what, line in SHARE_LINES:
        c.text(106, y, what, FB[13], RUBRIC)
        y += 8
        c.d.rectangle((100, y, 494, y + 66), fill=(26, 22, 18), outline=(80, 70, 60))
        from wireframes import wrap
        for j, ln in enumerate(wrap(c, line, F[12], 380)):
            c.text(108, y + 18 + j * 16, ln, F[12], (64, 255, 64))
        y += 92
    c.text(106, y + 4, "guild-chat green; 'Warpath' in brackets as Campaigns' lines", PI[12], FADED)
    match_page(c, "WSG", chosen=0, menu=("Share this match", ["Guild", "Party / raid", "Say", "Whisper Dabonk"]))
    c.footer(left="The Laurels", right="Arathi Basin", page="page 3 of 6")
    return c.save("r4_share")


# ---------------------------------------------------------------- contact sheet
def contact4(groups, per=4):
    tw = 300
    th = round(tw * (H + CAP) / W)
    lab = 26
    sheet = Image.new("RGB", (per * (tw + 10) + 10, len(groups) * (th + lab + 12) + 50), (28, 28, 30))
    d = ImageDraw.Draw(sheet)
    d.text((10, 10), "PLACEHOLDER  ·  Battlegrounds tab, round 4 (art per battleground, laurels expanded, Share; no prose, no seals)",
           font=FB[16], fill=(240, 200, 90))
    y = 44
    for name, paths in groups:
        d.text((10, y), name, font=FB[14], fill=(230, 230, 230))
        for i, p in enumerate(paths):
            im = Image.open(p)
            im.thumbnail((tw, th))
            sheet.paste(im, (10 + i * (tw + 10), y + lab - 6))
        y += th + lab + 12
    p = os.path.join(OUT, "r4_contact_sheet.png")
    sheet.save(p)
    return p


def main():
    recs = [rec("WSG"), rec("AB"), rec("AV")]
    horde = rec("WSG", side=1, name="r4_recommended_WSG_horde")
    dirs = {k: [dir_page(k, b) for b in ("WSG", "AB", "AV")] for k in "ABC"}
    fs, gs = first_spread(), guild_spread()
    lau = [shelf_view(False), shelf_view(True), roll(False), roll(True)]
    sh = share_view()
    cs = contact4([("Recommended, one per battleground (Claude's call), and Warsong for a Horde character", recs + [horde]),
                   ("A  a painted band: Warsong, Arathi, Alterac  ·  the first spread with art", dirs["A"] + [fs]),
                   ("B  the objective drawn: Warsong, Arathi, Alterac  ·  the guild spread with art", dirs["B"] + [gs]),
                   ("C  the field under the page: Warsong, Arathi, Alterac  ·  Share", dirs["C"] + [sh]),
                   ("Laurels: L1 a shelf per field (earned; in reach)  ·  L2 The Laurels spread (earned; in reach)", lau)])
    for p in recs + [horde] + dirs["A"] + dirs["B"] + dirs["C"] + [fs, gs] + lau + [sh, cs]:
        print(p)


if __name__ == "__main__":
    main()
