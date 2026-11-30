"""Round 6 of the Battlegrounds tab wireframes: "won with", and Alterac's map leads.

Joe, 2026-11-29:
  "I think the "how it goes for you" thing isnt a good use of space"
  "the mouseover tooltip makes no sense"
  "I really liked the idea of win %s with XYZ"
  "AV Map is probably most interesting"

Out: the "how it goes for you" lines and the place tooltip. In: conditional
win rates ("won N of M", a percentage, a bar against your own rate, nothing
under ten matches), on the plate as a Won lens and in a framed "Won with"
box; Alterac's valley taking the whole left page. Grey-box only; every
figure that needs a read inside a match carries the blue "?".

    python tools/design/battlegrounds/wireframes6.py

Writes r6_*.png to tools/out/design/battlegrounds/ (git-ignored).
"""
import os
import random
from PIL import Image, ImageDraw

from wireframes import (Canvas, F, FB, PI, OUT, W, H, CAP, INK, FADED, RUBRIC, BOXL, SHEET, PAPER, DIM,
                        rep_bar, scrollbar)
from wireframes4 import (ART, BG, chip, artbox, crest, medallion, shelf, heading, r1, share_btn, match_page,
                         card4, CARD_BGS, NEXT, PREV, LAURELS)
from wireframes5 import (AB, WSG, AV, KICK5, plaques, grave, base_mark, rich, fit_band, SAFE_BOT)

NOTE6 = ('Blue "?" = needs an in-game check. "Won N of M": matches with a winner read; none shown under ten. '
         'Teal = annotation. Map positions and figures are placeholders.')
MIN_N = 10
BAR = (120, 104, 78)

# ---------------------------------------------------------------- "won with" rows (placeholders)
# label, won, of, weak note (or None)
BASE = {"AB": (18, 37), "WSG": (24, 41), "AV": (22, 34), "ALL": (64, 110)}
WON = {
    "AB": [("When you took the Blacksmith", 11, 14, None),
           ("With Dabonk beside you", 9, 12, None),
           ("First match of a sitting", 3, 11, None),
           ("Blacksmith yours at the end", 10, 14, "near-circular: holding bases is winning"),
           ("With any guildmate", 13, 20, None),
           ("With no guildmate", 5, 17, None),
           ("After 8 pm", 11, 18, None),
           ("Against a side with Bluey on it", 4, 9, None)],
    "WSG": [("When you carried their flag", 17, 20, None),
            ("With Dabonk beside you", 12, 15, None),
            ("Matches over 20 minutes", 4, 11, None),
            ("When your side capped first", 19, 23, "near-circular: first cap often decides it"),
            ("With any guildmate", 15, 22, None),
            ("Weekends", 9, 13, None)],
    "AV": [("As an attacker (most of the match south of Iceblood)", 14, 18, None),
           ("As a defender (most of it north of Stonehearth)", 8, 16, None),
           ("With five or more guildmates", 7, 8, None),
           ("When Iceblood Tower burned", 9, 10, "near-circular: towers burn on the way to winning"),
           ("With any guildmate", 12, 16, None),
           ("First match of a sitting", 4, 10, None)],
    "ALL": [("In Alterac Valley", 22, 34, None),
            ("With Dabonk beside you", 16, 22, None),
            ("First match of a sitting", 9, 31, None),
            ("After 8 pm", 30, 49, None),
            ("With five or more guildmates", 12, 15, None),
            ("Against a side with a grudge on it", 7, 16, None),
            ("Weekends", 21, 33, None),
            ("On a bonus weekend", 6, 8, "only if the client says when one is on")],
}


def strongest(rows, base, k):
    """The rows that differ most from your own rate, with at least MIN_N matches."""
    b = base[0] / base[1]
    ok = [r for r in rows if r[2] >= MIN_N]
    up = sorted([r for r in ok if r[1] / r[2] >= b], key=lambda r: -(r[1] / r[2]))
    down = sorted([r for r in ok if r[1] / r[2] < b], key=lambda r: r[1] / r[2])
    nd = 1 if k <= 3 else 2          # the contrast is the point: at least one below your rate
    pick = up[:k - min(nd, len(down))] + down[:nd]
    return sorted(pick, key=lambda r: -(r[1] / r[2]))


def wonrow(c, x0, x1, y, row, base, bar_w=64, size=13, q=True):
    """One condition: label, 'won N of M', the percentage, a small bar with a
    tick at your own rate. Under ten matches: the label faded and 'N so far'."""
    lab, n, m, weak = row
    f = F[size]
    room = (x1 - bar_w - 8 - 44 - 52) - x0 - (40 if weak else 10)
    if c.d.textlength(lab, font=f) > room:
        lab = lab.split(" (")[0]
    while c.d.textlength(lab, font=f) > room:
        lab = lab[:-2].rstrip() + "…" if not lab.endswith("…") else lab[:-2] + "…"
    lw = c.d.textlength(lab, font=f)
    if m < MIN_N:
        c.text(x0, y, lab, f, DIM)
        c.text(x1, y, "%d so far, shows at %d" % (m, MIN_N), PI[12], DIM, "rs")
        return
    c.text(x0, y, lab, f, INK)
    if q:
        c.q(x0 + lw + 2, y - 11)
    if weak:
        c.text(x0 + lw + 12, y, "weak", PI[12], FADED)
    pct = round(100 * n / m)
    bx1 = x1
    bx0 = bx1 - bar_w
    c.d.rectangle((bx0, y - 8, bx1, y - 2), fill=SHEET, outline=BOXL)
    c.d.rectangle((bx0, y - 8, bx0 + bar_w * n / m, y - 2), fill=RUBRIC if n / m >= base[0] / base[1] else BAR)
    tx = bx0 + bar_w * base[0] / base[1]
    c.d.line((tx, y - 11, tx, y + 1), fill=INK, width=2)
    c.text(bx0 - 8, y, "%d%%" % pct, FB[size + 1], RUBRIC if n / m >= base[0] / base[1] else INK, "rs")
    c.text(bx0 - 44, y, "%d of %d" % (n, m), F[12], FADED, "rs")


def won_box(c, bgk, r, rows=3, title="Won with", scroll=True, step=22):
    """A framed box: your own rate on its head line, the strongest contrasts
    first, the rest scroll inside. Bars carry a tick at your own rate."""
    x0, y0, x1, y1 = r
    base = BASE[bgk]
    c.d.rectangle(r, fill=SHEET, outline=BOXL)
    c.text(x0 + 10, y0 + 17, title.upper(), F[11], FADED)
    s = "your rate %d%%, %d of %d" % (round(100 * base[0] / base[1]), base[0], base[1])
    c.text(x1 - 16, y0 + 17, s, F[11], FADED, "rs")
    y = y0 + 40
    for row in strongest(WON[bgk], base, rows):
        wonrow(c, x0 + 10, x1 - 16, y, row, base)
        y += step
    if scroll:
        scrollbar(c, x1 - 9, y0 + 4, y1 - 4)
        n = len(WON[bgk]) - rows
        if n > 0:
            c.text(x0 + 10, y - 4, "%d more inside, the strongest first" % n, PI[12], FADED)
    return y1


def won_table(c, bgk, r, rows=5):
    """(b) A compact table: condition, matches, won, bar against your rate."""
    x0, y0, x1, y1 = r
    base = BASE[bgk]
    c.d.rectangle(r, fill=SHEET, outline=BOXL)
    for x, s, a in ((x0 + 10, "WON WITH", "ls"), (x1 - 160, "MATCHES", "rs"), (x1 - 104, "WON", "rs"), (x1 - 16, "VS YOUR %d%%" % round(100 * base[0] / base[1]), "rs")):
        c.text(x, y0 + 17, s, F[11], FADED, a)
    y = y0 + 40
    for lab, n, m, weak in strongest(WON[bgk], base, rows):
        lab = lab if c.d.textlength(lab, font=F[13]) < x1 - x0 - 200 else lab.split(" (")[0]
        c.text(x0 + 10, y, lab, F[13], INK)
        if weak:
            c.text(x0 + 14 + c.d.textlength(lab, font=F[13]), y, "weak", PI[12], FADED)
        c.text(x1 - 160, y, str(m), F[13], INK, "rs")
        c.text(x1 - 104, y, "%d%%" % round(100 * n / m), FB[14], RUBRIC, "rs")
        bx0 = x1 - 16 - 80
        c.d.rectangle((bx0, y - 8, x1 - 16, y - 2), fill=SHEET, outline=BOXL)
        c.d.rectangle((bx0, y - 8, bx0 + 80 * n / m, y - 2), fill=RUBRIC if n / m >= base[0] / base[1] else BAR)
        tx = bx0 + 80 * base[0] / base[1]
        c.d.line((tx, y - 11, tx, y + 1), fill=INK, width=2)
        c.d.line((x0 + 8, y + 7, x1 - 14, y + 7), fill=(225, 205, 168))
        y += 22
    scrollbar(c, x1 - 9, y0 + 4, y1 - 4)


# ---------------------------------------------------------------- compact R1 and shelf
def r1s(c, bgk, x0, x1, y, side=0):
    """R1 compacted to three short lines: crest, faction and standing; the bar; the estimate."""
    bg = BG[bgk]
    crest(c, x0 + 8, y - 5, bgk, 16, tag=False)
    c.text(x0 + 22, y, bg["fac"][side], FB[13], RUBRIC)
    c.text(x1, y, bg["st"] + " · " + bg["cur"], F[12], FADED, "rs")
    rep_bar(c, x0, x1, y + 7, bg["fr"], 6)
    c.text(x0, y + 29, bg["est"], F[12], FADED)
    c.q(x0 + c.d.textlength(bg["est"], font=F[12]) + 2, y + 18)
    return y + 36


def shelf_s(c, bgk, x0, x1, y, vertical=False):
    """The laurel shelf as one strip (or a column), names small, no heading rule."""
    items = LAURELS[bgk]
    rnd = random.Random(3)
    if vertical:
        c.text(x0, y, "LAURELS · %d" % sum(k for _, _, k, _ in items), F[11], FADED)
        yy = y + 26
        for n, t, k, _ in items:
            r = {"rare": 13, "uncommon": 11, "common": 9}[t]
            medallion(c, x0 + 14 + rnd.uniform(-2, 2), yy, bgk, t, r=r)
            c.text(x0 + 32, yy - 1, n, F[11], INK)
            if k > 1:
                c.text(x0 + 32, yy + 12, "×%d" % k, FB[12], RUBRIC)
            yy += 36
        return yy
    c.text(x0, y, "LAURELS · %d EARNED" % sum(k for _, _, k, _ in items), F[11], FADED)
    xs = [x0 + 30, x0 + 128, x0 + 222, x0 + 316]
    for i, (n, t, k, _) in enumerate(items[:4]):
        cx = xs[i] + rnd.uniform(-3, 3)
        medallion(c, cx, y + 28 + (1 if i % 2 else -1), bgk, t, count=k, r={"rare": 15, "uncommon": 12, "common": 10}[t])
        c.text(cx, y + 60, n, F[11], INK, "ms")
    return y + 66


# ---------------------------------------------------------------- plates
WON_AB = {"Stables": (14, 22), "Gold Mine": (5, 9), "Blacksmith": (11, 14), "Lumber Mill": (6, 11), "Farm": (3, 7)}


def won_fig(c, x, y, nm, base):
    n, m = nm
    if m < MIN_N:
        c.text(x, y, "–", FB[16], FADED, "ms")
        c.text(x + 8, y, "%d so far" % m, F[11], FADED, "ls")
        return
    c.text(x, y, "%d%%" % round(100 * n / m), FB[16], RUBRIC if n / m >= base[0] / base[1] else INK, "ms")
    c.text(x + c.d.textlength("%d%%" % round(100 * n / m), font=FB[16]) / 2 + 3, y, "of %d" % m, F[11], FADED, "ls")


def ab_plate6(c, r, lens="Taken", mode="lens"):
    x0, y0, x1, y1 = r
    w, h = x1 - x0, y1 - y0
    artbox(c, r, "map", "AB", "Arathi Basin's map, sepia print", "map art tiles", labels="tl", seed=3)
    rnd = random.Random(5)
    for (n, fx, fy, a, dfd, fell, tm, held, _w, first) in AB:
        x, y = x0 + w * fx + rnd.uniform(-3, 3), y0 + h * fy + rnd.uniform(-2, 2)
        base_mark(c, x, y, rnd)
        c.text(x, y - 15, n, PI[13], INK, "ms")
        if mode == "two":
            s = "%d · %d" % (a, dfd)
            c.text(x, y + 27, s, FB[16], RUBRIC, "ms")
            grave(c, x - 10, y + 40, s=0.8)
            c.text(x - 3, y + 45, "fell %d" % fell, F[11], FADED, "ls")
        elif lens == "Won":
            won_fig(c, x, y + 28, WON_AB[n], BASE["AB"])
        elif lens == "Deaths":
            c.text(x + 4, y + 28, str(fell), FB[16], INK, "ms")
            grave(c, x - c.d.textlength(str(fell), font=FB[16]) / 2 - 6, y + 22)
        else:
            v, word = {"Taken": (a, "taken"), "Saved": (dfd, "saved")}[lens]
            c.text(x, y + 28, str(v), FB[16], RUBRIC, "ms")
            c.text(x + c.d.textlength(str(v), font=FB[16]) / 2 + 3, y + 28, word, F[11], FADED, "ls")
    foot = {"two": "taken · saved  41 · 27  (2 unplaced)",
            "Taken": "41 taken, all matches (2 unplaced)", "Saved": "27 saved, all matches", "Deaths": "190 deaths, at the nearest base",
            "Won": "won, in matches where you took it · your rate 49%"}[mode if mode == "two" else lens]
    if mode == "two":
        c.text(x0 + 10, y1 - 9, foot, F[12], INK)
        c.q(x0 + 12 + c.d.textlength(foot, font=F[12]), y1 - 20)
    else:
        c.text(x1 - 10, y1 - 9, foot, F[12], INK, "rs")
        c.q(x1 - 8, y1 - 20)


WON_WSG = [(19, 21), (11, 16), (17, 20)]


def wsg_plate6(c, r, lens="Flags", mode="lens", gauge=True):
    x0, y0, x1, y1 = r
    w, h = x1 - x0, y1 - y0
    artbox(c, r, "map", "WSG", "the gulch, sepia print", "map art tiles", labels="tl", seed=3)
    rnd = random.Random(11)
    xs = []
    for i, (n, fx, flags, fell, tm) in enumerate(WSG):
        x, y = x0 + w * fx + rnd.uniform(-3, 3), y0 + h * 0.46 + rnd.uniform(-4, 4)
        xs.append((x, y))
        if i != 1:
            c.d.line((x - 7, y + 14, x - 7, y - 20), fill=INK, width=2)
            c.d.polygon([(x - 7, y - 20), (x + 15, y - 13), (x - 7, y - 5)], fill=RUBRIC if i == 0 else FADED)
            c.text(x, y - 44, "yours" if i == 0 else "theirs", F[11], FADED, "ms")
        else:
            c.d.ellipse((x - 5, y - 5, x + 5, y + 5), outline=INK, width=2)
        c.text(x, y - 28, n, PI[13], INK, "ms")
        yy = y + 34
        if mode == "two" or lens == "Flags":
            for v, word in flags:
                c.text(x - 4, yy, v, FB[15] if 15 in FB else FB[14], RUBRIC, "rs")
                c.text(x, yy, word, F[11], FADED, "ls")
                yy += 16
            if mode == "two":
                grave(c, x - 9, yy - 2, s=0.8)
                c.text(x, yy + 3, "fell %d" % fell, F[11], FADED, "ls")
        elif lens == "Won":
            won_fig(c, x, yy, WON_WSG[i], BASE["WSG"])
            c.text(x, yy + 15, ["brought one home", "returned one here", "picked theirs up"][i], F[11], FADED, "ms")
        else:
            grave(c, x - 16, yy - 6)
            c.text(x + 4, yy, str(fell), FB[16], INK, "ms")
    if gauge:   # the best lost run, as a gauge along the gulch (data note 11: "a small gauge on the plate")
        (ax, ay), (bx, by) = xs[2], xs[0]
        gx = bx + (ax - bx) * 0.2
        gy = y1 - 26
        c.d.line((ax, gy, bx, gy), fill=FADED, width=1)
        c.d.line((ax, gy, gx, gy), fill=RUBRIC, width=3)
        c.d.line((gx, gy - 6, gx, gy + 6), fill=RUBRIC, width=2)
        c.text((ax + gx) / 2, gy - 6, "your best lost run: four fifths home", PI[12], INK, "ms")
    foot = {"Flags": "picked up 27 · brought home 19 · returned 31", "Won": "your rate 59%", "Deaths": "176 deaths, at the nearest place"}
    c.text(x1 - 10, y1 - 9, "fell: deaths nearest each place" if mode == "two" else foot[lens], F[12], INK, "rs")
    c.q(x1 - 8, y1 - 20)


# Alterac per place: taken, saved (from round 5's AV), and "won" when (towers) it burned / (graveyards) your side took it
WON_AV = {"Icewing Bunker": (3, 9), "Stonehearth Bunker": (2, 6), "Dun Baldar bunkers": (0, 2),
          "Iceblood Tower": (9, 10), "Tower Point": (8, 11), "Frostwolf towers": (7, 8),
          "Stormpike Aid Station": (5, 6), "Stormpike Graveyard": (4, 7), "Stonehearth Graveyard": (11, 16),
          "Snowfall Graveyard": (12, 15), "Iceblood Graveyard": (10, 13), "Frostwolf Graveyard": (7, 9),
          "Frostwolf Relief Hut": (4, 5)}


def av_plate6(c, r, lens="Taken", mode="lens", art_label=True, furthest=True):
    """The valley with its 17 places marked on the map itself: icon, figure, name,
    the name set to the open side of the icon."""
    x0, y0, x1, y1 = r
    w, h = x1 - x0, y1 - y0
    artbox(c, r, "map", "AV", "", "", labels="", seed=3)
    if art_label:
        chip(c, x0 + 6, y0 + 6, "ART  Alterac Valley's map, sepia print")
        chip(c, x0 + 6, y0 + 22, "%d × %d · map art tiles · tbc" % (w, h))
    d = c.d
    rnd = random.Random(7)
    base = BASE["AV"]
    for i, (n, kind, fy, fx, a, dfd, fell) in enumerate(AV):
        fx2 = 0.5 + (fx - 0.5) * 0.62 if w > 300 else 0.16 + 0.26 * fx
        x, y = x0 + w * fx2 + rnd.uniform(-2, 2), y0 + 12 + (h - 42) * fy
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
            d.rectangle((x - 10, y - 6, x + 10, y + 6), fill=RUBRIC if fy < .5 else FADED, outline=INK)
        right = fx2 >= 0.5 or w <= 300
        # figure
        if mode == "two":
            fig = None if (a is None and dfd is None) else "%s · %s" % ("–" if a is None else a, "–" if dfd is None else dfd)
            col = RUBRIC
        elif lens == "Won":
            nm = WON_AV.get(n)
            fig = None if not nm else ("%d%%" % round(100 * nm[0] / nm[1]) if nm[1] >= MIN_N else "–")
            col = RUBRIC if nm and nm[1] >= MIN_N and nm[0] / nm[1] >= base[0] / base[1] else (INK if nm and nm[1] >= MIN_N else DIM)
        else:
            v = {"Taken": a, "Saved": dfd, "Deaths": fell}[lens]
            fig = None if v is None else str(v)
            col = INK if lens == "Deaths" else RUBRIC
        fs = FB[13]
        nf = FB[12] if kind == "keep" else F[12]
        ncol = INK if kind != "gy" else FADED
        if right:
            fx_ = x + 12
            if fig:
                c.text(fx_, y + 5, fig, fs, col)
                fx_ += c.d.textlength(fig, font=fs) + 6
            c.text(fx_, y + 5, n, nf, ncol)
        else:
            fx_ = x - 12
            if fig:
                c.text(fx_, y + 5, fig, fs, col, "rs")
                fx_ -= c.d.textlength(fig, font=fs) + 6
            c.text(fx_, y + 5, n, nf, ncol, "rs")
        if mode == "two" and fell and kind != "keep" and w > 300:
            pass
    if furthest:
        # furthest pushed: one small pennant, at Frostwolf's gate (data note 11, Alterac #4)
        x, y = x0 + w * 0.5 - 24, y0 + 12 + (h - 42) * 0.97
        d.line((x, y + 8, x, y - 14), fill=RUBRIC, width=2)
        d.polygon([(x, y - 14), (x + 12, y - 10), (x, y - 6)], fill=RUBRIC)
        c.text(x - 6, y + 2, "furthest pushed", PI[12], RUBRIC, "rs")
    foot = {"two": "taken · saved; mines are never credited to you", "Taken": "taken, all matches", "Saved": "saved, all matches",
            "Deaths": "141 deaths, at the nearest place", "Won": "won when it burned (towers) or your side took it (graveyards) · your rate 65%"}[
        "two" if mode == "two" else lens]
    c.text(x0 + 10, y1 - 9, foot, F[12], INK)
    c.q(x0 + 12 + c.d.textlength(foot, font=F[12]), y1 - 20)


# ---------------------------------------------------------------- spreads
def lens_row(c, x, y, bgk, chosen):
    labels = {"AB": ["Taken", "Saved", "Deaths", "Won"], "WSG": ["Flags", "Deaths", "Won"], "AV": ["Taken", "Saved", "Deaths", "Won"]}[bgk]
    return plaques(c, x, y, labels, chosen)


def ab_spread(kind):
    if kind == "a":
        c = Canvas("Arathi Basin  (a) the Won lens, and the strongest contrasts in a framed box",
                   ["The lens gains Won: at each base, your win rate in matches where you took it, coloured against your own rate (49%); a dash and 'N so far' under ten matches.",
                    "Under the plate, where the sentence lines were: a framed 'Won with' box, your rate on its head line, the three strongest contrasts (any kind: place, company, time), the rest",
                    "scrolling inside. Each row: won N of M, the percentage, a bar with a tick at your own rate. 'weak' marks a near-circular one. No tooltip. " + NOTE6])
        heading(c, 296, 124, "Arathi Basin", "AB", kicker=KICK5["AB"])
        ab_plate6(c, (92, 142, 500, 352), lens="Won")
        lens_row(c, 150, 358, "AB", "Won")
        y = won_box(c, "AB", (96, 386, 496, 498), rows=3)
    else:
        c = Canvas("Arathi Basin  (b) two figures per base, no control, and a compact 'Won with' table",
                   ["No lens: each base carries taken · saved and 'fell N'. Won has no place on the plate, so the table carries every condition, place ones included:",
                    "condition, matches, win rate, a bar against your own rate (the tick). Four rows, strongest first (one below your rate); the rest scroll. 'weak' marks a",
                    "near-circular one. " + NOTE6])
        heading(c, 296, 124, "Arathi Basin", "AB", kicker=KICK5["AB"])
        ab_plate6(c, (92, 142, 500, 352), mode="two")
        won_table(c, "AB", (96, 360, 496, 490), rows=4)
        y = 490
    y = shelf_s(c, "AB", 106, 486, y + 22)
    y = r1s(c, "AB", 106, 486, y + 18)
    check_fit(c, y, "AB " + kind)
    match_page(c, "AB")
    c.footer(left=PREV["AB"], right=NEXT["AB"][0], page=NEXT["AB"][1])
    return c.save("r6_AB_%s" % ("won_lens" if kind == "a" else "two_table"))


def wsg_spread(kind):
    if kind == "a":
        c = Canvas("Warsong Gulch  (a) the Won lens, and the strongest contrasts",
                   ["Won at each place: when you brought a flag home (your base), returned one in the middle, picked theirs up (their base). Borrowed from Alterac: the best",
                    "lost run drawn as a gauge along the gulch (the data note's 'a small gauge on the plate'). Under it the 'Won with' box. " + NOTE6])
        heading(c, 296, 124, "Warsong Gulch", "WSG", kicker=KICK5["WSG"])
        wsg_plate6(c, (92, 142, 500, 352), lens="Won")
        lens_row(c, 170, 358, "WSG", "Won")
        y = won_box(c, "WSG", (96, 386, 496, 498), rows=3)
    else:
        c = Canvas("Warsong Gulch  (b) two figures per place, no control, and the 'Won with' table",
                   ["Flags where they happen and 'fell N' at each of the three places; the best lost run as a gauge. The table carries every 'won with', place ones included.",
                    NOTE6])
        heading(c, 296, 124, "Warsong Gulch", "WSG", kicker=KICK5["WSG"])
        wsg_plate6(c, (92, 142, 500, 352), mode="two")
        won_table(c, "WSG", (96, 360, 496, 490), rows=4)
        y = 490
    y = shelf_s(c, "WSG", 106, 486, y + 22)
    y = r1s(c, "WSG", 106, 486, y + 18)
    check_fit(c, y, "WSG " + kind)
    match_page(c, "WSG")
    c.footer(left=PREV["WSG"], right=NEXT["WSG"][0], page=NEXT["WSG"][1])
    return c.save("r6_WSG_%s" % ("won_lens" if kind == "a" else "two_table"))


def check_fit(c, y, tag):
    if y - 6 > SAFE_BOT:
        print("LEFT PAGE OVERFLOWS:", tag, y - 6)


def av_spread(kind):
    if kind == "A":
        c = Canvas("Alterac Valley  A: the valley full height, a side strip",
                   ["The plate (ART: the valley's map art, 280 × 504, tbc) takes the left page's full height; the 17 places are marked on the map itself: icon, figure, name on the open side. Two figures per place",
                    "(taken · saved), no control. A strip beside it holds the shelf as a column, then R1 compacted, then the two strongest 'won with' rows. The right page stays as round 5.",
                    NOTE6])
        heading(c, 296, 124, "Alterac Valley", "AV", kicker=KICK5["AV"])
        av_plate6(c, (92, 142, 372, 646), mode="two", art_label=False, furthest=False)
        shelf_s(c, "AV", 382, 496, 156, vertical=True)
        c.text(382, 410, "STORMPIKE GUARD", F[11], FADED)
        c.text(382, 430, "Revered", FB[14], RUBRIC)
        c.text(382, 446, "4,300 / 21,000", F[11], FADED)
        rep_bar(c, 382, 496, 453, 0.20, 6)
        c.text(382, 475, "about 25 matches", F[12], FADED)
        c.text(382, 490, "to Exalted", F[12], FADED)
        c.q(382 + c.d.textlength("to Exalted", font=F[12]) + 2, 479)
        c.text(382, 522, "WON WITH", F[11], FADED)
        c.text(382, 536, "your rate 65%", F[11], FADED)
        yy = 560
        from wireframes import wrap
        for lab, n, m, weak in strongest(WON["AV"], BASE["AV"], 2):
            for ln in wrap(c, lab.split(" (")[0], F[12], 112):
                c.text(382, yy, ln, F[12], INK)
                yy += 15
            c.text(382, yy + 2, "%d of %d" % (n, m), F[12], FADED)
            c.text(496, yy + 2, "%d%%" % round(100 * n / m), FB[14], RUBRIC, "rs")
            yy += 26
        match_page(c, "AV")
        name = "r6_AV_A_valley_and_strip"
    else:
        lens = kind == "B"
        c = Canvas("Alterac Valley  %s: the valley fills the left page%s" % (kind, ", with the lens (Won chosen)" if lens else ", two figures per place"),
                   (["The whole left page is the valley (408 × 478), its 17 places marked where they stand, each with its figure and name. The lens under it now includes Won:",
                     "for a tower, your win rate when it burned; for a graveyard, when your side took it. The furthest you've pushed is one small pennant (the data note's Alterac #4).",
                     "R1 compacted and the shelf as a strip move to the right page above the matches, with the 'Won with' box. " + NOTE6] if lens else
                    ["The same full-page valley with no control: taken · saved beside each place's name (mines a dash: never credited to you). Deaths have no room on the map;",
                     "they'd need the lens. Right page as B. " + NOTE6]))
        heading(c, 296, 124, "Alterac Valley", "AV", kicker=KICK5["AV"])
        av_plate6(c, (92, 142, 500, 620 if lens else 646), lens="Won" if lens else "Taken", mode="lens" if lens else "two")
        if lens:
            lens_row(c, 150, 628, "AV", "Won")
        # right page: heading, R1, shelf strip, won box, matches
        c.heading(801, 116, "The Record")
        share_btn(c)
        y = r1s(c, "AV", 606, 996, 158)
        y = shelf_s(c, "AV", 606, 996, y + 16)
        y = won_box(c, "AV", (598, y + 6, 1004, y + 118), rows=3)
        mx = y + 10
        heading_m = mx
        c.text(606, mx + 14, "THE MATCHES", F[11], FADED)
        match_sheet(c, (598, mx + 22, 1004, 646))
        name = "r6_AV_%s_%s" % (kind, "valley_page_lens_won" if lens else "valley_page_two")
    c.footer(left=PREV["AV"], right=NEXT["AV"][0], page=NEXT["AV"][1])
    return c.save(name)


def match_sheet(c, r):
    """The match list as a shorter framed sheet (rows as round 5's)."""
    from wireframes4 import ROWS, RES, OBJ_ROWS
    x0, y0, x1, y1 = r
    c.d.rectangle(r, fill=SHEET, outline=BOXL)
    scrollbar(c, x1 - 10, y0 + 6, y1 - 6)
    for x, s in ((606, "DATE"), (652, "RESULT"), (708, "LENGTH"), (760, "KB / D"), (820, "TOWERS")):
        c.text(x, y0 + 17, s, F[11], FADED)
    y = y0 + 40
    for i, m in enumerate(ROWS):
        if y > y1 - 10:
            break
        c.text(606, y, m[0], F[13])
        c.text(652, y, RES[m[1]], FB[13] if m[1] == "W" else F[13], RUBRIC if m[1] == "W" else INK)
        c.text(708, y, m[2], F[13])
        c.text(760, y, m[3], F[13])
        c.text(820, y, OBJ_ROWS["AV"][i], F[13])
        c.d.line((x0 + 8, y + 8, x1 - 16, y + 8), fill=(225, 205, 168))
        y += 26


# ---------------------------------------------------------------- the catalogue and the first spread
GROUPS = [("BY PLACE", ["When you took the Blacksmith", "When your side held the Blacksmith at the end", "Your first move the Stables"]),
          ("BY COMPANY", ["With Dabonk beside you", "With any guildmate", "With no guildmate", "With five or more guildmates"]),
          ("BY CIRCUMSTANCE", ["When your side scores first", "After 8 pm", "Weekends", "Matches over 20 minutes", "First match of a sitting",
                               "As an attacker", "On a bonus weekend"]),
          ("BY OPPONENT", ["Against a side with Bluey on it", "Against a side with a grudge on it"])]
CAT = {"When you took the Blacksmith": (11, 14, None), "When your side held the Blacksmith at the end": (10, 14, "near-circular"),
       "Your first move the Stables": (14, 24, None), "With Dabonk beside you": (9, 12, None), "With any guildmate": (13, 20, None),
       "With no guildmate": (5, 17, None), "With five or more guildmates": (3, 4, None), "When your side scores first": (12, 15, "near-circular"),
       "After 8 pm": (11, 18, None), "Weekends": (6, 10, None), "Matches over 20 minutes": (5, 13, None), "First match of a sitting": (3, 11, None),
       "As an attacker": (10, 16, None), "On a bonus weekend": (2, 3, "only if detectable"), "Against a side with Bluey on it": (4, 9, None),
       "Against a side with a grudge on it": (6, 12, None)}


def catalogue():
    c = Canvas("'Won with': every kind, as the framed box holds them (Arathi), and the row itself",
               ["Left: the box scrolled through, grouped by kind. Only the strongest three show on the spread; this is what scrolls. Faded: under ten matches, shown as 'N so far'.",
                "'weak': near-circular (holding a base at the end, scoring first) or not yet known to be readable (a bonus weekend). Right: one row, labelled; and the threshold.",
                NOTE6])
    heading(c, 296, 116, "Arathi Basin", "AB", crest_on=False, kicker="WON WITH, ALL OF IT")
    x0, x1 = 96, 496
    c.d.rectangle((x0, 146, x1, 646), fill=SHEET, outline=BOXL)
    scrollbar(c, x1 - 9, 150, 642)
    c.text(x0 + 10, 163, "your rate 49%, 18 of 37", F[11], FADED)
    y = 190
    for g, labs in GROUPS:
        c.text(x0 + 10, y, g, F[11], RUBRIC)
        y += 22
        for lab in labs:
            n, m, weak = CAT[lab]
            wonrow(c, x0 + 14, x1 - 16, y, (lab, n, m, weak and "x"), BASE["AB"])
            y += 22
        y += 6
    # right: anatomy
    c.heading(801, 116, "The row")
    rx0, rx1 = 610, 990
    big = ("With Dabonk beside you", 9, 12, None)
    c.d.rectangle((600, 160, 1004, 214), fill=SHEET, outline=BOXL)
    wonrow(c, rx0, rx1, 194, big, BASE["AB"])
    for x, y, s in ((610, 236, "the condition"), (748, 236, "won N of M"), (862, 236, "the rate (rubric above"), (862, 252, "your own, ink below)"),
                    (1000, 150, "bar, tick at your rate")):
        c.text(x, y, s, PI[12], ART, "rs" if x > 990 else "ls")
    c.d.line((640, 222, 640, 200), fill=ART)
    c.d.line((790, 222, 790, 200), fill=ART)
    c.d.line((900, 222, 900, 200), fill=ART)
    c.d.line((960, 156, 960, 180), fill=ART)
    c.text(610, 300, "RULES", F[11], FADED)
    rules = ["A rate shows from ten matches with a winner read.", "Under ten: the condition faded and 'N so far'.",
             "The box's head line gives your own rate; every bar's tick is it.", "The strongest three (furthest from your rate) show;",
             "the rest scroll inside the box, grouped by kind.", "'weak': for Joe to judge, not hidden.",
             "Never 'without' a named person; 'with no guildmate' only.", "No popups: everything is on the page."]
    yy = 322
    for s in rules:
        c.text(612, yy, s, F[13], INK)
        yy += 22
    c.text(610, 530, "UNDER TEN", F[11], FADED)
    c.d.rectangle((600, 540, 1004, 580), fill=SHEET, outline=BOXL)
    wonrow(c, rx0, rx1, 566, ("With five or more guildmates", 3, 4, None), BASE["AB"])
    c.footer(page="", toggle=False)
    return c.save("r6_won_with_catalogue")


def first_spread6():
    c = Canvas("First spread (c): a cross-battleground 'Won with' block",
               ["The Record's kicker carries the totals; under it, 'Won with' across every battleground: your rate on the head line, the four strongest contrasts (a battleground,",
                "a guildmate, an hour, the first match of a sitting), the rest scrolling. Old acquaintances, matches of note and the laurels' line stay; cards unchanged.",
                NOTE6])
    artbox(c, (176, 330, 416, 600), "emblem", "", "", "", fade=0.22, labels="")
    c.heading(296, 130, "The Record", "112 MATCHES · WON 64 · LOST 46 · 31 HOURS · SINCE DEC 3")
    won_box(c, "ALL", (96, 154, 496, 288), rows=4, step=22)
    y = 300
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
    check_fit(c, y + 12, "first spread")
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
    return c.save("r6_first_spread")


# ---------------------------------------------------------------- contact sheet
def contact6(groups, per=4):
    tw = 300
    th = round(tw * (H + CAP) / W)
    lab = 26
    sheet = Image.new("RGB", (per * (tw + 10) + 10, len(groups) * (th + lab + 12) + 50), (28, 28, 30))
    d = ImageDraw.Draw(sheet)
    d.text((10, 10), "PLACEHOLDER  ·  Battlegrounds tab, round 6 ('won with'; Alterac's map leads)", font=FB[16], fill=(240, 200, 90))
    y = 44
    for name, paths in groups:
        d.text((10, y), name, font=FB[14], fill=(230, 230, 230))
        for i, p in enumerate(paths):
            im = Image.open(p)
            im.thumbnail((tw, th))
            sheet.paste(im, (10 + i * (tw + 10), y + lab - 6))
        y += th + lab + 12
    p = os.path.join(OUT, "r6_contact_sheet.png")
    sheet.save(p)
    return p


def main():
    av = [av_spread("B"), av_spread("A"), av_spread("C")]
    ab = [ab_spread("a"), ab_spread("b")]
    ws = [wsg_spread("a"), wsg_spread("b")]
    cat = catalogue()
    fs = first_spread6()
    cs = contact6([("Recommended (Claude's call): Alterac B, Arathi (a), Warsong (a), the first spread (c)", [av[0], ab[0], ws[0], fs]),
                   ("Alterac: A the valley full height with a side strip  ·  C the full-page valley, two figures, no control  ·  'Won with' catalogue", [av[1], av[2], cat]),
                   ("(b) two figures per place, no control, with a 'Won with' table: Arathi, Warsong", [ab[1], ws[1]])])
    for p in av + ab + ws + [cat, fs, cs]:
        print(p)


if __name__ == "__main__":
    main()
