"""Round 5 of the Battlegrounds tab wireframes: the map plate as the place
the interesting stats live.

Joe, 2026-11-29: "That's much better. Maps are cool. Can we take a pass at
making some stats that might be more interesting too? Like in arathi, how
many times have I capped each base, for example."

Round 4's recommended spread stays (map plate with the objective's marks,
crest, laurel shelf, R1, matches, Share). This round puts per-place figures
on the plate (bases taken and saved, where you fall, time there), a small
"lens" to choose which the plate shows, "how it goes for you" lines under
it, and cross-battleground figures on the first spread. Grey-box only; every
per-place figure waits on an in-game check (the small blue "?").

    python tools/design/battlegrounds/wireframes5.py

Writes r5_*.png to tools/out/design/battlegrounds/ (git-ignored).
"""
import math
import os
import random
from PIL import Image, ImageDraw

from wireframes import (Canvas, F, FB, PI, OUT, W, H, CAP, INK, FADED, RUBRIC, BOXL, BOXF, SHEET, PAPER, DIM, WELL,
                        rep_bar, scrollbar)
from wireframes4 import (ART, BG, chip, artbox, crest, medallion, shelf, heading, r1, share_btn, match_page,
                         card4, CARD_BGS, NEXT, PREV, NOTE4)

NOTE5 = ('Blue "?" = needs an in-game check (per-place figures need a source beyond the scoreboard). Teal = annotation. '
         'Map positions rough; figures placeholders.')
SAFE_BOT = 654

# ---------------------------------------------------------------- data (placeholders, consistent with round 4's totals)
# Arathi: taken 41 (2 unplaced), saved 27, deaths 190, 37 matches (round 4's totals; words from the data note, section 11)
AB = [  # name, fx, fy, taken, saved, fell, time %, takes that held, (unused), first move
    ("Stables", .30, .28, 10, 9, 38, 25, 8, 15, 24),
    ("Gold Mine", .72, .30, 6, 2, 29, 15, 9, 7, 2),
    ("Blacksmith", .50, .52, 14, 5, 64, 30, 9, 10, 9),
    ("Lumber Mill", .28, .66, 5, 8, 35, 20, 17, 11, 2),
    ("Farm", .70, .74, 4, 3, 24, 10, 1, 3, 0),
]
# Warsong: captures 19, returns 31, deaths 176 (round 4). Places: your base, the middle, their base.
WSG = [  # name, fx, flags lines, fell, time %
    ("Silverwing Hold", .19, [("19", "brought home"), ("12", "returned")], 41, 35),
    ("the middle", .50, [("15", "returned"), ("6", "dropped")], 88, 40),
    ("Warsong Lumber Mill", .81, [("27", "picked up")], 47, 25),
]
# Alterac, north to south. kind, fy, fx, taken, saved, fell (Alliance view; mines never credited to you)
AV = [("Dun Baldar", "keep", .03, .50, None, None, 4),
      ("Dun Baldar bunkers", "tower", .09, .64, None, 3, 2),
      ("Irondeep Mine", "mine", .13, .86, None, None, 1),
      ("Stormpike Aid Station", "gy", .17, .32, None, 1, 3),
      ("Stormpike Graveyard", "gy", .22, .58, None, 2, 5),
      ("Icewing Bunker", "tower", .28, .40, None, 3, 6),
      ("Stonehearth Graveyard", "gy", .34, .62, 1, 4, 11),
      ("Stonehearth Bunker", "tower", .41, .40, None, 3, 9),
      ("Snowfall Graveyard", "gy", .48, .54, 6, 2, 17),
      ("Iceblood Tower", "tower", .55, .42, 5, None, 22),
      ("Iceblood Graveyard", "gy", .61, .62, 5, 1, 19),
      ("Tower Point", "tower", .68, .40, 4, None, 14),
      ("Frostwolf Graveyard", "gy", .75, .58, 4, 1, 12),
      ("Coldtooth Mine", "mine", .80, .18, None, None, 3),
      ("Frostwolf towers", "tower", .85, .42, 5, None, 8),
      ("Frostwolf Relief Hut", "gy", .91, .64, 1, None, 4),
      ("Frostwolf Keep", "keep", .97, .50, None, None, 1)]

HOW = {
    "AB": ["Your takes held best at the **Stables**: **8 of 10**",
           "Saved the **Blacksmith** with **4 seconds** to spare, Dec 6",
           "With a guildmate beside you, you won **13 of 20**"],
    "WSG": ["Their flag in your hands **27** times; **19** came home",
            "Fastest capture: **41 seconds**, Dec 8",
            "Best lost run: **four fifths** of the way home"],
    "AV": ["Furthest up the valley you have pushed: **Frostwolf's gate**",
           "Your first tower falls about **six minutes** in",
           "Your killing blows: **1 in 12** of your side's"],
}
LENS = {"AB": ["Taken", "Saved", "Deaths", "Time there"],
        "WSG": ["Flags", "Deaths", "Time there"],
        "AV": ["Taken", "Saved", "Deaths", "Time there"]}
KICK5 = {"WSG": "41 MATCHES · WON 24 · LOST 15 · 290 KILLING BLOWS · 176 DEATHS",
         "AB": "37 MATCHES · WON 18 · LOST 19 · 260 KILLING BLOWS · 190 DEATHS",
         "AV": "34 MATCHES · WON 22 · LOST 12 · 253 KILLING BLOWS · 141 DEATHS"}


# ---------------------------------------------------------------- small pieces
def rich(c, x, y, s, size=13, fill=INK, anchor="ls", q=True):
    """One line with **bold** figures; returns its width."""
    parts = s.split("**")
    w = sum(c.d.textlength(p, font=FB[size] if i % 2 else F[size]) for i, p in enumerate(parts))
    if anchor == "ms":
        x -= w / 2
    elif anchor == "rs":
        x -= w
    for i, p in enumerate(parts):
        f = FB[size] if i % 2 else F[size]
        c.text(x, y, p, f, RUBRIC if i % 2 else fill)
        x += c.d.textlength(p, font=f)
    if q:
        c.q(x + 2, y - 11)
    return w


def grave(c, x, y, col=FADED, s=1.0):
    """A small grave cross: where you fall (a quiet mark, not a pin)."""
    c.d.line((x, y - 6 * s, x, y + 5 * s), fill=col, width=2)
    c.d.line((x - 4 * s, y - 2.5 * s, x + 4 * s, y - 2.5 * s), fill=col, width=2)


def base_mark(c, x, y, rnd, known=True, r=9):
    """Arathi's base mark, set by hand: each a little turned and shifted."""
    a = rnd.uniform(-0.12, 0.12)
    def sq(h):
        return [(x + h * math.cos(a + k * math.pi / 2 + math.pi / 4) * 1.414 + rnd.uniform(-.4, .4),
                 y + h * math.sin(a + k * math.pi / 2 + math.pi / 4) * 1.414 + rnd.uniform(-.4, .4)) for k in range(4)]
    c.d.polygon(sq(r), fill=PAPER, outline=INK if known else DIM)
    if known:
        c.d.polygon(sq(r - 4), fill=RUBRIC)
    c.d.polygon(sq(r), outline=INK if known else DIM)


def plaques(c, x, y, labels, chosen, h=20, hover=None, head="Show"):
    """Settings' choice row (chronicle-settings.md): plaques a shade darker than
    the page with an ink edge, corners left open; the chosen one pressed in
    (deeper well, shadow top-left, lit lip bottom-right, rubric label nudged
    1 px). Hover only darkens an unchosen plaque a little."""
    d = c.d
    if head:
        c.text(x, y + h - 6, head, PI[13], FADED)
        x += d.textlength(head, font=PI[13]) + 8
    for s in labels:
        w = max(38, d.textlength(s, font=F[12]) + 14)
        on = s == chosen
        fill = WELL if on else ((206, 184, 140) if s == hover else BOXF)
        d.rectangle((x, y, x + w, y + h), fill=fill)
        e = (70, 50, 26)
        for seg in ((x + 2, y, x + w - 2, y), (x + 2, y + h, x + w - 2, y + h), (x, y + 2, x, y + h - 2), (x + w, y + 2, x + w, y + h - 2)):
            d.line(seg, fill=e)
        if on:
            d.line((x + 1, y + 1, x + w - 1, y + 1), fill=(132, 104, 66), width=2)
            d.line((x + 1, y + 1, x + 1, y + h - 1), fill=(132, 104, 66), width=2)
            d.line((x + 2, y + h - 1, x + w - 1, y + h - 1), fill=(244, 232, 204))
            d.line((x + w - 1, y + 2, x + w - 1, y + h - 1), fill=(244, 232, 204))
            c.text(x + w / 2 + 1, y + h / 2 + 2, s, FB[12], RUBRIC, "mm")
        else:
            c.text(x + w / 2, y + h / 2 + 1, s, F[12], INK, "mm")
        x += w + 4
    return x


def segmented(c, x, y, labels, chosen, h=22, hover=None):
    """The 3.8.5 segmented control (T1): halves of the game's red button in one
    dark edge; the chosen half a pressed-in well, the others raised."""
    d = c.d
    x0 = x
    for s in labels:
        w = d.textlength(s, font=F[12]) + 18
        on = s == chosen
        if on:
            d.rectangle((x, y, x + w, y + h), fill=(104, 30, 20))
            d.line((x + 1, y + 1, x + w - 1, y + 1), fill=(60, 14, 8), width=2)
            d.line((x + 1, y + 1, x + 1, y + h - 1), fill=(60, 14, 8), width=2)
            c.text(x + w / 2 + 1, y + h / 2 + 2, s, F[12], (255, 209, 0), "mm")
        else:
            d.rectangle((x, y, x + w, y + h), fill=(186, 70, 46) if s == hover else (170, 60, 40))
            d.line((x + 2, y + 2, x + w - 2, y + 2), fill=(206, 96, 66))
            c.text(x + w / 2, y + h / 2 + 1, s, F[12], (240, 226, 200), "mm")
        d.line((x + w, y, x + w, y + h), fill=(30, 8, 4))
        x += w
    d.rectangle((x0, y, x, y + h), outline=(30, 8, 4))
    return x


def tooltip(c, x, y, title, lines, w=232):
    """The game's tooltip: dark, a thin light edge, gold title."""
    h = 26 + 17 * len(lines)
    c.d.rectangle((x, y, x + w, y + h), fill=(16, 14, 20), outline=(150, 150, 160))
    c.text(x + 9, y + 18, title, FB[13], (255, 209, 0))
    for i, s in enumerate(lines):
        c.text(x + 9, y + 36 + i * 17, s, F[12], (240, 240, 240))
    return y + h


def how_lines(c, bgk, y, x0=106, x1=486, lines=None, head=True):
    if head:
        c.text(x0, y, "HOW IT GOES FOR YOU", F[11], FADED)
        y += 19
    for s in (lines or HOW[bgk]):
        rich(c, x0, y, s, 13)
        y += 19
    return y


def r1c(c, bgk, y, x0=106, x1=486, side=0):
    """R1 kept whole: faction with crest, standing, bar, estimator."""
    return r1(c, bgk, y, x0, x1, side)


def fit_band(c, y0, y1, label, x=86):
    c.d.line((x, y0 + 1, x, y1 - 1), fill=ART, width=2)
    c.d.line((x - 3, y0 + 1, x + 3, y0 + 1), fill=ART)
    c.d.line((x - 3, y1 - 1, x + 3, y1 - 1), fill=ART)
    c.text(x - 6, (y0 + y1) / 2 + 4, label, F[11], ART, "rs")


# ---------------------------------------------------------------- the plates
def ab_plate(c, r, lens="Taken", mode="lens", n_matches=37, tip=None, seed=5, dx=0):
    """Arathi Basin's map plate. mode: 'lens' (one figure per base, chosen by
    the lens), 'two' (taken and saved at once, deaths quiet under),
    'notes' (taken and saved small, plus hand-set notes on three places),
    'empty' (names only), 'one' (after one match)."""
    x0, y0, x1, y1 = r
    w, h = x1 - x0, y1 - y0
    artbox(c, r, "map", "AB", "Arathi Basin's map, sepia print", "map art tiles", labels="tl" if mode not in ("empty", "one") else "",
           seed=3)
    rnd = random.Random(seed)
    for (n, fx, fy, a, dfd, fell, tm, held, wonh, first) in AB:
        x, y = x0 + w * fx + rnd.uniform(-3, 3), y0 + h * fy + rnd.uniform(-2, 2)
        known = mode != "empty" and not (mode == "one" and n not in ("Stables", "Blacksmith"))
        base_mark(c, x, y, rnd, known=known)
        c.text(x, y - 15, n, PI[13], INK if known or mode == "empty" else FADED, "ms")
        if mode == "empty":
            continue
        if mode == "one":
            one = {"Stables": ("1", "taken"), "Blacksmith": ("1", "saved")}.get(n)
            if one:
                c.text(x, y + 27, one[0], FB[16], RUBRIC, "ms")
                c.text(x + c.d.textlength(one[0], font=FB[16]) / 2 + 3, y + 27, one[1], F[11], FADED, "ls")
            else:
                c.text(x, y + 29, "–", FB[16], FADED, "ms")
            continue
        if mode == "lens":
            if lens == "Deaths":
                c.text(x + 4, y + 28, str(fell), FB[16], INK, "ms")
                grave(c, x - c.d.textlength(str(fell), font=FB[16]) / 2 - 6, y + 22)
            else:
                v, word = {"Taken": (a, "taken"), "Saved": (dfd, "saved"), "Time there": ("%d%%" % tm, "of your time")}[lens]
                c.text(x, y + 28, str(v), FB[16], RUBRIC, "ms")
                c.text(x + c.d.textlength(str(v), font=FB[16]) / 2 + 3, y + 28, word, F[11], FADED, "ls")
        elif mode in ("two", "notes"):
            s = "%d · %d" % (a, dfd)
            c.text(x, y + 27, s, FB[16] if mode == "two" else FB[14], RUBRIC, "ms")
            if mode == "two":
                grave(c, x - 10, y + 40, s=0.8)
                c.text(x - 3, y + 45, "fell %d" % fell, F[11], FADED, "ls")
    if mode == "two":
        c.text(x0 + 10, y1 - 9, "taken · saved  41 · 27  (2 unplaced)", F[12], INK, "ls")
        c.q(x0 + 12 + c.d.textlength("taken · saved  41 · 27  (2 unplaced)", font=F[12]), y1 - 20)
    elif mode == "notes":
        c.text(x0 + 10, y1 - 9, "taken · saved  41 · 27  (2 unplaced)", F[12], INK, "ls")
        c.q(x0 + 12 + c.d.textlength("taken · saved  41 · 27  (2 unplaced)", font=F[12]), y1 - 20)
    elif mode == "lens":
        sa, sd, sf = (sum(p[i] for p in AB) for i in (3, 4, 5))
        tot = {"Taken": "%d taken, all matches (2 unplaced)" % (sa + 2), "Saved": "%d saved, all matches" % sd,
               "Deaths": "%d deaths, at the nearest base" % sf, "Time there": "time inside each base's reach"}[lens]
        c.text(x1 - 10, y1 - 9, tot, F[12], INK, "rs")
        c.q(x1 - 8, y1 - 20)
    elif mode == "one":
        c.text(x1 - 10, y1 - 9, "1 match: 1 taken, 1 saved", F[12], INK, "rs")
    else:
        c.text(x1 - 10, y1 - 9, "your figures are written in after your first match", PI[12], FADED, "rs")


def ab_notes(c, r):
    """Hand-set notes on the plate: the 'how it goes' figure sits by its place
    (positions chosen per place, not computed: at most three)."""
    x0, y0 = r[0], r[1]
    for lines, (x, y), an in [(["first move,", "24 of 37"], (x0 + 102, y0 + 58), "rs"),
                              (["saved with 4 s", "to spare, Dec 6"], (x0 + 196, y0 + 150), "ms"),
                              (["you fall here most", "for the time spent"], (x0 + 346, y0 + 108), "ms")]:
        for i, s in enumerate(lines):
            c.text(x, y + i * 14, s, PI[12], INK, an)
        w = c.d.textlength(lines[0], font=PI[12])
        c.q(x + (2 if an == "rs" else w / 2 + 2), y - 11)


def wsg_plate(c, r, lens="Flags", mode="lens", side=0):
    x0, y0, x1, y1 = r
    w, h = x1 - x0, y1 - y0
    artbox(c, r, "map", "WSG", "the gulch, sepia print", "map art tiles", labels="tl", seed=3)
    rnd = random.Random(11)
    places = WSG if not side else [("Warsong Lumber Mill", .19, WSG[0][2], 39, 33), ("the middle", .5, WSG[1][2], 84, 41),
                                   ("Silverwing Hold", .81, WSG[2][2], 49, 26)]
    for i, (n, fx, flags, fell, tm) in enumerate(places):
        x, y = x0 + w * fx + rnd.uniform(-3, 3), y0 + h * 0.46 + rnd.uniform(-4, 4)
        if i != 1:
            mine = i == 0
            c.d.line((x - 7, y + 14, x - 7, y - 20), fill=INK, width=2)
            c.d.polygon([(x - 7, y - 20), (x + 15, y - 13 + rnd.uniform(-1, 1)), (x - 7, y - 5)], fill=RUBRIC if mine else FADED)
        else:
            c.d.ellipse((x - 5, y - 5, x + 5, y + 5), outline=INK, width=2)
        c.text(x, y - 28, n, PI[13], INK, "ms")
        if i != 1:
            c.text(x, y - 44, "yours" if i == 0 else "theirs", F[11], FADED, "ms")
        yy = y + 34
        if mode == "lens" and lens == "Flags" or mode == "two":
            for v, word in flags:
                c.text(x - 4, yy, v, FB[16] if mode == "lens" else FB[14], RUBRIC, "rs")
                c.text(x, yy, word, F[11], FADED, "ls")
                yy += 18 if mode == "lens" else 16
            if mode == "two":
                grave(c, x - 9, yy - 2, s=0.8)
                c.text(x, yy + 3, "fell %d" % fell, F[11], FADED, "ls")
        elif lens == "Deaths":
            grave(c, x - 16, yy - 6)
            c.text(x + 4, yy, str(fell), FB[16], INK, "ms")
        else:
            c.text(x, yy, "%d%%" % tm, FB[16], RUBRIC, "rs")
            c.text(x + 4, yy, "of your time", F[11], FADED, "ls")
    if mode == "lens":
        fl = {w: sum(int(v) for p in places for v, ww in p[2] if ww == w) for w in ("picked up", "brought home", "returned")}
        tot = {"Flags": "picked up %(picked up)d · brought home %(brought home)d · returned %(returned)d" % fl,
               "Deaths": "%d deaths, at the nearest place" % sum(p[3] for p in places),
               "Time there": "where you spent your time"}[lens]
        c.text(x1 - 10, y1 - 9, tot, F[12], INK, "rs")
        c.q(x1 - 8, y1 - 20)
    else:
        c.text(x1 - 10, y1 - 9, "fell: where you died, nearest place", F[11], FADED, "rs")
        c.q(x1 - 8, y1 - 20)


def av_plate(c, r, lens="Taken", mode="lens", list_x=(270, 486)):
    """Alterac's tall plate: the places' icons on the print, their names and
    figures in a column beside it at their own heights."""
    x0, y0, x1, y1 = r
    w, h = x1 - x0, y1 - y0
    artbox(c, r, "map", "AV", "", "", labels="", seed=3)
    chip(c, x0 + 4, y0 + 4, "ART  the valley")
    chip(c, x0 + 4, y0 + 20, "%d × %d · tbc" % (w, h))
    d = c.d
    rnd = random.Random(7)
    pts = []
    for n, kind, fy, fx, a, dfd, fell in AV:
        x, y = x0 + w * fx + rnd.uniform(-2, 2), y0 + h * fy
        pts.append((x, y))
        if kind == "tower":
            d.rectangle((x - 5, y - 7, x + 5, y + 6), fill=INK)
            d.rectangle((x - 5, y - 10, x - 2, y - 7), fill=INK)
            d.rectangle((x + 2, y - 10, x + 5, y - 7), fill=INK)
        elif kind == "gy":
            d.line((x, y - 6, x, y + 6), fill=INK, width=2)
            d.line((x - 4, y - 2, x + 4, y - 2), fill=INK, width=2)
        elif kind == "mine":
            d.polygon([(x - 7, y + 5), (x, y - 6), (x + 7, y + 5)], outline=INK, fill=(214, 190, 146))
        else:
            d.rectangle((x - 9, y - 5, x + 9, y + 5), fill=RUBRIC if fy < .5 else FADED, outline=INK)
    lx0, lx1 = list_x
    head = {"lens": {"Taken": "TAKEN", "Saved": "SAVED", "Deaths": "FELL HERE", "Time there": "TIME THERE"}[lens],
            "two": "TAKEN · SAVED"}[mode]
    c.text(lx1, y1 + 12, head, F[11], FADED, "rs")
    c.q(lx1 + 2, y1 + 1)
    for i, ((n, kind, fy, fx, a, dfd, fell), (px, py)) in enumerate(zip(AV, pts)):
        y = y0 + h * (i + 0.5) / len(AV) + 5
        f = FB[12] if kind == "keep" else F[12]
        c.text(lx0, y, n, f, FADED if kind == "gy" else INK)
        d.line((lx0 - 12, y - 4, lx0 - 4, y - 4), fill=(200, 176, 136))
        if mode == "two":
            s = "%s · %s" % ("–" if a is None else a, "–" if dfd is None else dfd)
            c.text(lx1, y, s, FB[12], RUBRIC if (a or dfd) else DIM, "rs")
        else:
            v = {"Taken": a, "Saved": dfd, "Deaths": fell, "Time there": None}[lens]
            if lens == "Time there":
                v = {"Snowfall Graveyard": "15%", "Iceblood Tower": "14%", "Iceblood Graveyard": "12%", "Stonehearth Graveyard": "9%"}.get(n)
            c.text(lx1, y, "–" if v is None else str(v), FB[12] if v is not None else F[12],
                   (INK if lens == "Deaths" else RUBRIC) if v is not None else DIM, "rs")


# ---------------------------------------------------------------- spreads
def page_head(c, bgk, side=0):
    heading(c, 296, 124, BG[bgk]["name"], bgk, kicker=KICK5[bgk])


VAR_CAP = {
    ("AB", "lens"): ["Arathi, the lens (recommended): one figure per base, chosen by a small row of plaques under the plate (Settings' choice row: the chosen one pressed in). Taken by default;",
                     "Saved, Deaths (at the nearest base) and Time there. The plate's foot says what it shows. Hovering a base gives all its figures in the game's tooltip (here the Blacksmith)."],
    ("AB", "two"): ["Arathi, two figures at once, no control: each base carries taken · saved, and where you fell as a quiet grave mark and figure under it ('fell': deaths nearest that base).",
                    "Nothing to press, but the plate is busier, and time there has no room: it goes to the tooltip."],
    ("AB", "notes"): ["Arathi, notes on the plate: taken · saved small at each base, and the 'how it goes' figures written by the place they're about, by hand, at most three.",
                      "The lines left under the plate are the ones that belong to no place. The plate tells a story, but which three notes show has to be chosen (strongest first)."],
    ("WSG", "lens"): ["Warsong, the lens (recommended): Flags by default, where it happens: their flag picked up at their base, brought home at yours, returned and dropped in the middle.",
                      "Deaths and Time there put one figure at each of the three places. The plate's foot gives the totals."],
    ("WSG", "two"): ["Warsong, two figures at once, no control: the flag figures at each place, and fell N quiet under them. Three places leave room for both.",
                     "Time there goes to the tooltip."],
    ("AV", "lens"): ["Alterac, the lens (recommended): the valley's places in a column at their own heights beside the tall plate, one figure each, chosen by the plaques.",
                     "Towers, graveyards and mines take the same lens Mines show only a dash: a mine turns when its leader dies, which can't be credited to you (data note 11)."],
    ("AV", "two"): ["Alterac, two figures at once: taken · saved for every place in the column; deaths only in the tooltip (17 places leave no room for a third figure).",
                    "No control."],
}
NEEDS = {"AB": "Needs: a take = your own capture cast where you stand, confirmed by the base's landmark turning (data note 11; checks 6, 11), or a message naming you (28). Unplaced = column total less placed.",
         "WSG": "Needs: pickups from a message naming you (28) or the flag's buff on you (34); drops and best run from your position (6); fastest capture from the clock; totals: columns (10).",
         "AV": "Needs: takes as Arathi's (your cast plus the landmark turning, 6 and 11); furthest pushed from your position, named by the nearest landmark; mines can't be credited to you."}


def bg_spread(bgk, mode="lens", lens=None, name=None, tip=False, fit=False, side=0, title=None, cap=None):
    lens = lens or LENS[bgk][0]
    cap = cap or (VAR_CAP[(bgk, mode)] + [NEEDS[bgk] + " " + NOTE5])
    c = Canvas(title or "%s  %s" % (BG[bgk]["name"], {"lens": "the lens", "two": "two figures at once", "notes": "notes on the plate"}[mode]), cap)
    page_head(c, bgk)
    if bgk == "AB":
        pr = (92, 142, 500, 360)
        ab_plate(c, pr, lens=lens, mode=mode)
        if mode == "notes":
            ab_notes(c, pr)
        y = 368
        if mode == "lens":
            plaques(c, 128, y, LENS["AB"], lens)
            y += 22
        ly = y + 20
        y = how_lines(c, "AB", ly, lines=HOW["AB"][2:] + ["Your killing blows: **1 in 9** of your side's"] if mode == "notes" else None)
        if tip:
            bx, by = 92 + 408 * .5 + 6, 142 + 218 * .52 + 4
            c.d.polygon([(bx, by), (bx, by + 15), (bx + 4, by + 11), (bx + 8, by + 17), (bx + 10, by + 16), (bx + 7, by + 10), (bx + 12, by + 10)],
                        fill=(250, 250, 250), outline=(0, 0, 0))
            tooltip(c, bx + 18, by + 14, "Blacksmith", ["Taken 14; 9 of those held", "Saved 5; closest, 4 s to spare", "Fell here 64 times",
                                                "About 30% of your time there", "Your first move 9 times"])
    elif bgk == "WSG":
        pr = (92, 142, 500, 352)
        wsg_plate(c, pr, lens=lens, mode=mode, side=side)
        y = 360
        if mode == "lens":
            plaques(c, 160, y, LENS["WSG"], lens)
            y += 24
        ly = y + 20
        y = how_lines(c, "WSG", ly)
    else:
        pr = (96, 142, 252, 394)
        av_plate(c, pr, lens=lens, mode=mode)
        y = 404
        if mode == "lens":
            plaques(c, 128, y, LENS["AV"], lens)
            y += 22
        ly = y + 18
        y = how_lines(c, "AV", ly, lines=HOW["AV"][:2])
    ys = y + 2
    y = shelf(c, bgk, 106, 486, ys, reach=False)
    yr = y - 6
    y = r1c(c, bgk, yr, side=side)
    if fit:
        fit_band(c, 82, 138, "head")
        fit_band(c, 142, pr[3], "plate")
        fit_band(c, pr[3] + 4, ly - 14, "lens")
        fit_band(c, ly - 12, ys - 4, "lines")
        fit_band(c, ys - 2, yr + 2, "shelf")
        fit_band(c, yr + 4, y - 8, "R1")
        c.d.line((96, SAFE_BOT, 500, SAFE_BOT), fill=ART)
        c.text(500, SAFE_BOT - 3, "safe area ends, y 654", F[11], ART, "rs")
    if y - 8 > SAFE_BOT:
        print("LEFT PAGE OVERFLOWS:", bgk, mode, y - 8)
    match_page(c, bgk)
    c.footer(left=PREV[bgk], right=NEXT[bgk][0], page=NEXT[bgk][1])
    return c.save(name or "r5_%s_%s" % (bgk, mode))


REC5 = {
    "AB": ["Recommended, Arathi Basin (Claude's call): the map plate carries one figure per base, chosen by a row of plaques (Taken by default, Saved, Deaths, Time there);",
           "hovering a base gives all its figures. Under the plate, three 'how it goes for you' lines; totals moved into the kicker and the plate's foot. Shelf and R1 unchanged."],
    "WSG": ["Recommended, Warsong Gulch (Claude's call): the flags where they happen (picked up at their base, brought home at yours, returned and dropped in the middle),",
            "with Deaths and Time there behind the plaques. Three 'how it goes' lines, the shelf, R1. Teal bands: the left page's blocks against the safe area."],
    "AV": ["Recommended, Alterac Valley (Claude's call): the tall plate with the column of places beside it; the plaques choose the column's figure.",
           "Two 'how it goes' lines (the third, your share of your side's killing blows, goes to the kicker's tooltip): Alterac's plate is the tallest."],
}


def rec5(bgk):
    return bg_spread(bgk, "lens", name="r5_recommended_%s" % bgk, tip=(bgk == "AB"), fit=(bgk != "AB"),
                     title="Recommended  %s" % BG[bgk]["name"], cap=REC5[bgk] + [NEEDS[bgk] + " " + NOTE5])


# ---------------------------------------------------------------- the lens itself
def lens_sheet():
    c = Canvas("The lens: three ways to choose what the plate shows",
               ["Left: Settings' plaques (recommended): paper-toned, the chosen one pressed in; quiet beside the map, and nothing like the guild spread's index tabs (joined to a sheet)",
                "or the book's bookmarks (above the cover). Right: the 3.8.5 segmented control (T1) as the footer's: approved for two choices, but four red halves on the page",
                "compete with the Share button and the footer's own control. The third way, no control (two figures per place), is r5_AB_two. States drawn under each: rest, hover, chosen.",
                NOTE5])
    page_head(c, "AB")
    ab_plate(c, (92, 142, 500, 370), lens="Deaths")
    plaques(c, 128, 378, LENS["AB"], "Deaths")
    c.text(106, 440, "STATES", F[11], FADED)
    plaques(c, 106, 452, ["Taken"], None, head="")
    c.text(170, 466, "at rest", PI[12], FADED)
    plaques(c, 236, 452, ["Saved"], None, hover="Saved", head="")
    c.text(306, 466, "hover", PI[12], FADED)
    plaques(c, 366, 452, ["Deaths"], "Deaths", head="")
    c.text(430, 466, "chosen", PI[12], FADED)
    c.text(106, 510, "Beside the other controls on this spread", F[11], FADED)
    plaques(c, 106, 524, ["Deaths"], "Deaths", head="")
    c.text(170, 538, "the lens", PI[12], FADED)
    from wireframes import itabs
    c.d.rectangle((250, 546, 486, 600), fill=SHEET, outline=BOXL)
    itabs(c, 254, 546, ["Together", "Members"], "Together")
    c.text(370, 590, "guild spread's index tabs", PI[12], FADED, "ms")
    c.text(106, 640, "The footer's T1 stays the only red toggle on the page.", PI[12], FADED)
    # right: T1 version
    heading(c, 801, 124, "Arathi Basin", "AB", kicker="the same plate with T1", crest_on=False)
    ab_plate(c, (598, 142, 1006, 370), lens="Deaths")
    segmented(c, 640, 378, LENS["AB"], "Deaths")
    c.text(610, 440, "STATES", F[11], FADED)
    segmented(c, 610, 452, ["Taken"], None)
    c.text(686, 467, "at rest", PI[12], FADED)
    segmented(c, 740, 452, ["Saved"], None, hover="Saved")
    c.text(822, 467, "hover", PI[12], FADED)
    segmented(c, 872, 452, ["Deaths"], "Deaths")
    c.text(936, 467, "chosen", PI[12], FADED)
    c.text(610, 510, "Beside the other red controls", F[11], FADED)
    share_btn(c, x0=610, y0=526, x1=687, y1=547)
    c.text(700, 541, "Share (a push button)", PI[12], FADED)
    segmented(c, 610, 566, ["Lethality", "All characters"], "Lethality")
    c.text(806, 581, "the footer's T1", PI[12], FADED)
    c.text(610, 640, "Four red halves read close to a row of buttons.", PI[12], FADED)
    c.footer(left="Warsong Gulch", right="Darkspear Islands", page="page 3 of 6")
    return c.save("r5_lens_compared")


# ---------------------------------------------------------------- states
def states_sheet(which):
    if which == "early":
        c = Canvas("Arathi's plate before any match (left) and after one (right)",
                   [                    "Before any match: names and empty marks, no zeros. After one: touched places carry their figure, the rest a dash. Until ten matches: every figure (two a place at most), no lens;",
                    "the lens and the 'how it goes' lines arrive together at ten.",
                    "Marks are one size whatever the count: the figure carries the number. " + NOTE5])
        heading(c, 296, 124, "Arathi Basin", "AB", kicker="NOT YET FOUGHT")
        ab_plate(c, (92, 142, 500, 370), mode="empty")
        c.text(296, 412, "League of Arathor · Friendly", F[13], FADED, "ms")
        c.text(296, 440, "Laurels will be struck here as you earn them.", PI[13], FADED, "ms")
        heading(c, 801, 124, "Arathi Basin", "AB", kicker="1 MATCH · WON 1 · 3 KILLING BLOWS · 2 DEATHS")
        ab_plate(c, (598, 142, 1006, 370), mode="one")
        c.text(612, 404, "HOW IT GOES FOR YOU", F[11], FADED)
        c.text(612, 423, "Lines appear after ten matches here (9 to go).", PI[13], FADED)
        c.text(612, 500, "(right page shows a left page, for comparison)", PI[12], ART)
        c.footer(left="Warsong Gulch", page="", toggle=False)
        return c.save("r5_states_AB_before_and_one")
    c = Canvas("Arathi's plate after two hundred matches (left), and Warsong's (right)",
               ["After two hundred the plate reads the same: three-digit figures fit where one-digit ones did; nothing grows or crowds. The 'how it goes' lines pick the strongest",
                "of a fixed list (a win rate needs ten matches behind it). Right: Warsong at two hundred, to show the flag figures' room.",
                NOTE5])
    heading(c, 296, 124, "Arathi Basin", "AB", kicker="200 MATCHES · WON 104 · LOST 93 · LEFT 3")
    global AB
    keep = AB
    AB = [(n, fx, fy, a * 5 + 3, d * 5 + 1, f * 5 + 7, tm, h * 5, w * 5 + 2, fm * 5) for (n, fx, fy, a, d, f, tm, h, w, fm) in keep]
    ab_plate(c, (92, 142, 500, 370), lens="Deaths")
    AB = keep
    plaques(c, 128, 378, LENS["AB"], "Deaths")
    how_lines(c, "AB", 428, lines=["Your takes held best at the **Stables**: **41 of 53**",
                                    "Saved the **Blacksmith** with **2 seconds** to spare, Mar 14",
                                    "With a guildmate beside you, you won **71 of 112**"])
    heading(c, 801, 124, "Warsong Gulch", "WSG", kicker="200 MATCHES · WON 117 · LOST 79 · LEFT 4")
    global WSG
    keepw = WSG
    WSG = [("Silverwing Hold", .19, [("104", "brought home"), ("66", "returned")], 213, 35),
           ("the middle", .50, [("81", "returned"), ("37", "dropped")], 402, 40),
           ("Warsong Lumber Mill", .81, [("148", "picked up")], 230, 25)]
    wsg_plate(c, (598, 142, 1006, 352), lens="Flags")
    WSG = keepw
    plaques(c, 666, 360, LENS["WSG"], "Flags")
    how_lines(c, "WSG", 410, x0=612, x1=992, lines=["Their flag in your hands **148** times; **104** came home",
                                                       "Fastest capture: **33 seconds**, Feb 2",
                                                       "Best lost run: **nine tenths** of the way home"])
    c.footer(page="", toggle=False)
    return c.save("r5_states_200")


# ---------------------------------------------------------------- first spread
def first_spread5():
    c = Canvas("First spread: the Record with figures worth reading",
               ["The plain totals shrink to the kicker; under it, three figures across every battleground, each a short line with its number: your best field by win rate,",
                "the guildmate you win most beside, the time of day you win most. Then old acquaintances, matches of note and the laurels' line, as round 4. Cards unchanged.",
                "Needs: the winner (check 16), names matched to the roster (9), your own clock (no check needed). A line shows only with ten matches behind it. " + NOTE5])
    artbox(c, (176, 330, 416, 600), "emblem", "", "", "", fade=0.22, labels="")
    c.heading(296, 130, "The Record", "112 MATCHES · WON 64 · LOST 46 · 31 HOURS · SINCE DEC 3")
    y = 176
    feats = [("YOUR BEST FIELD", "**Alterac Valley**: won 22 of 34", "Warsong 24 of 41 · Arathi 18 of 37"),
             ("BESIDE YOU", "With **Dabonk** you won **16 of 22**", "your surest pairing, of those beside you five times or more"),
             ("YOUR HOUR", "After 8 pm you win **6 in 10**", "before noon, 4 in 10")]
    for k, s, sub in feats:
        c.text(106, y, k, F[11], FADED)
        rich(c, 106, y + 21, s, 16)
        c.text(106, y + 38, sub, PI[12], FADED)
        y += 62
    c.d.line((106, y - 12, 486, y - 12), fill=BOXL)
    c.sub(106, 486, y + 8, "Old acquaintances")
    y += 32
    for n, cl, s, g in [("Bluey", "rogue", "met in 14 · your side won 9", True), ("Thornak", "warrior", "met in 11 · won 4", False),
                        ("Seraphine", "priest", "met in 9 · won 7", False)]:
        c.text(110, y, n, FB[13], RUBRIC if g else INK)
        c.text(110 + c.d.textlength(n, font=FB[13]) + 6, y, cl + (" · grudge" if g else ""), PI[13], RUBRIC if g else FADED)
        c.text(486, y, s, F[13], INK, "rs")
        y += 21
    c.sub(106, 486, y + 8, "Matches of note")
    y += 32
    for a, b in [("Longest", "Dec 3, Warsong: 24 minutes, lost"), ("Best day", "Dec 9: four won of five"),
                 ("Most blows", "Dec 8, Warsong: 12, none fell")]:
        c.text(110, y, a, FB[13])
        c.text(210, y, b, PI[13])
        y += 21
    c.sub(106, 486, y + 8, "Laurels")
    y += 34
    medallion(c, 124, y - 4, "WSG", "rare", r=12)
    c.text(152, y + 1, "37 earned · latest Three standards, Dec 8", F[13])
    c.text(486, y + 1, "The Laurels >", FB[13], RUBRIC, "rs")
    if y + 6 > SAFE_BOT:
        print("FIRST SPREAD OVERFLOWS", y)
    c.heading(801, 130, "The Fields")
    gap, n = 8, 5
    ch = (636 - 158 - gap * (n - 1)) // n
    yy = 158
    for bgk, played, latest, count in CARD_BGS:
        card4(c, yy, ch, bgk, played, latest, count)
        yy += ch + gap
    c.box((606, yy, 996, yy + ch), "")
    artbox(c, (612, yy + 6, 680, yy + ch - 6), "tabard", "", "", "", soft=False, labels="")
    c.text(692, yy + 26, "The Guild", FB[16])
    c.text(692, yy + 51, "7 guildmates beside you · 26 won of 38", F[13])
    c.text(990, yy + ch / 2 + 6, ">", FB[16], RUBRIC, "rs")
    share_btn(c)
    c.footer(right="The Laurels", page="page 1 of 6")
    return c.save("r5_first_spread")


# ---------------------------------------------------------------- contact sheet
def contact5(groups, per=4):
    tw = 300
    th = round(tw * (H + CAP) / W)
    lab = 26
    sheet = Image.new("RGB", (per * (tw + 10) + 10, len(groups) * (th + lab + 12) + 50), (28, 28, 30))
    d = ImageDraw.Draw(sheet)
    d.text((10, 10), "PLACEHOLDER  ·  Battlegrounds tab, round 5 (the map plate as the place the stats live)", font=FB[16], fill=(240, 200, 90))
    y = 44
    for name, paths in groups:
        d.text((10, y), name, font=FB[14], fill=(230, 230, 230))
        for i, p in enumerate(paths):
            im = Image.open(p)
            im.thumbnail((tw, th))
            sheet.paste(im, (10 + i * (tw + 10), y + lab - 6))
        y += th + lab + 12
    p = os.path.join(OUT, "r5_contact_sheet.png")
    sheet.save(p)
    return p


def main():
    recs = [rec5("WSG"), rec5("AB"), rec5("AV")]
    two = [bg_spread("WSG", "two"), bg_spread("AB", "two"), bg_spread("AV", "two")]
    notes = bg_spread("AB", "notes")
    lens = lens_sheet()
    st = [states_sheet("early"), states_sheet("late")]
    fs = first_spread5()
    cs = contact5([("Recommended, one per battleground (Claude's call): the lens on the plate", recs + [lens]),
                   ("No control: two figures per place, Warsong, Arathi, Alterac  ·  Arathi with notes on the plate", two + [notes]),
                   ("States: before any match and after one  ·  after two hundred  ·  the first spread", st + [fs])])
    for p in recs + two + [notes, lens] + st + [fs, cs]:
        print(p)


if __name__ == "__main__":
    main()
