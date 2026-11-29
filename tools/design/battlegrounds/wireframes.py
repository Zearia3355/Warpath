"""Grey-box placeholder wireframes for a Battlegrounds tab in the chronicle.

Light mocks for choosing a structure, not looks: flat pages, plain boxes,
labels in a system font. Geometry is the book's own, in render px on the
1092 x 748 design canvas (BookChrome.lua: A.book.page, spine, Book.SAFE,
A.tab, A.row; chronicle-ledger.md footer). A caption strip is added below.

    python tools/design/battlegrounds/wireframes.py

Writes PNGs to tools/out/design/battlegrounds/ (git-ignored).
Figures are placeholders, not saved data; rows are the data note's
(docs/design/battlegrounds-data.md) ✔ and ❓ rows only, ❓ marked by a small
blue "?". Round 1 (options 1A-2C, 3A-3B) is in git history (affedd3). Round 2 runs
with --round 2; plain runs draw round 3.
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "tools", "out", "design", "battlegrounds")

W, H, CAP = 1092, 748, 112           # design canvas + caption strip
BOOK = (20.5, 40.4, 20.5 + 880 * 1.2, 40.4 + 580 * 1.2)
PAGE = (71, 77, 1021, 699)
SPINE = 546
SAFE_L = (81, 87, 502, 654)
SAFE_R = (590, 87, 1012, 654)
FOOT_Y = 676
PLATE = (427, 14, 665, 64)   # the plate's visible art (A.tab spans stop at its rim)
TABS5 = [("Campaigns", 65, 175), ("Grudges", 183, 293), ("Ledger", 301, 411),
         ("Settings", 813, 923), ("Warpath", 931, 1041)]
TAB_L, TAB_R = (36, 415), (675, 1041)        # spans tabs must keep inside
TAB_MIN, TAB_GAP, TAB_MINGAP, TAB_PAD = 110, 8, 4, 19

BG = (58, 58, 60)
COVER = (96, 92, 90)
PAPER = (232, 214, 176)
INK = (46, 28, 10)
FADED = (110, 92, 66)
RUBRIC = (122, 31, 15)
BOXF = (218, 196, 152)
BOXL = (150, 128, 92)
SHEET = (240, 226, 194)
TABC = (140, 120, 100)
BAD = (190, 40, 30)
QCOL = (70, 105, 160)      # "?" = needs an in-game check (battlegrounds-data.md)
WELL = (196, 172, 128)    # a pressed-in well: the chosen half of a control


def font(size, bold=False):
    for name in (("arialbd.ttf" if bold else "arial.ttf"), "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


F = {s: font(s) for s in (11, 12, 13, 14, 16, 18)}
FB = {s: font(s, True) for s in (12, 13, 14, 16, 18, 22, 28)}


class Canvas:
    def __init__(self, title, caption, tabs=None, chosen="BGs"):
        self.im = Image.new("RGB", (W, H + CAP), BG)
        self.d = ImageDraw.Draw(self.im)
        d = self.d
        d.rectangle(BOOK, fill=COVER)
        d.rectangle(PAGE, fill=PAPER)
        d.line((SPINE, PAGE[1], SPINE, PAGE[3]), fill=BOXL, width=2)
        self.tabs(tabs if tabs is not None else TABS_BGS, chosen)
        d.rectangle(PLATE, fill=(120, 110, 100), outline=(70, 60, 50))
        self.text(SPINE, 42, "Chronicle", FB[16], (240, 230, 200), "mm")
        # caption strip
        d.rectangle((0, H, W, H + CAP), fill=(34, 34, 36))
        tf = FB[18] if d.textlength("PLACEHOLDER  ·  " + title, font=FB[18]) < W - 260 else FB[14]
        self.text(14, H + 14, "PLACEHOLDER  ·  " + title, tf, (240, 200, 90), "lt")
        y = H + 38
        lines = []
        for line in caption:
            words, cur = line.split(), ""
            for w in words:
                t = (cur + " " + w).strip()
                if d.textlength(t, font=F[13]) > W - 28 and cur:
                    lines.append(cur)
                    cur = w
                else:
                    cur = t
            lines.append(cur)
        if len(lines) > 4:
            print("caption over 4 lines:", title)
        for line in lines:
            self.text(14, y, line, F[13], (220, 220, 220), "lt")
            y += 17
        self.text(W - 14, H + 14, "wireframe, not a render", FB[14], (240, 200, 90), "rt")

    def text(self, x, y, s, f=None, fill=INK, anchor="ls"):
        self.d.text((x, y), s, font=f or F[14], fill=fill, anchor=anchor)

    def tabs(self, tabs, chosen):
        for label, x0, x1, *flag in tabs:
            on = label == chosen
            bad = flag and flag[0] == "bad"
            new = flag and flag[0] == "new"
            fill = PAPER if on else TABC
            self.d.rectangle((x0, 18, x1, 45 if not on else 78), fill=fill,
                             outline=BAD if bad else ((214, 168, 82) if new else (60, 50, 40)),
                             width=3 if (bad or new) else 1)
            self.text((x0 + x1) / 2, 32, label, FB[12], INK if on else (240, 228, 200), "mm")

    def box(self, r, label="", sub="", fill=BOXF, f=None, cross=False):
        self.d.rectangle(r, fill=fill, outline=BOXL, width=1)
        if cross:
            self.d.line((r[0], r[1], r[2], r[3]), fill=BOXL)
            self.d.line((r[0], r[3], r[2], r[1]), fill=BOXL)
        cx, cy = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        if label:
            self.text(cx, cy - (8 if sub else 0), label, f or FB[14], INK, "mm")
        if sub:
            self.text(cx, cy + 10, sub, F[12], FADED, "mm")

    def heading(self, cx, y, s, kicker=None):
        if kicker:
            self.text(cx, y - 24, kicker, F[11], FADED, "mm")
        self.text(cx, y, s, FB[22], RUBRIC, "ms")
        self.d.line((cx - 90, y + 12, cx + 90, y + 12), fill=RUBRIC)

    def sub(self, x0, x1, y, s):
        self.text(x0, y, s, FB[14], RUBRIC)
        w = self.d.textlength(s, font=FB[14])
        self.d.line((x0 + w + 8, y - 5, x1, y - 5), fill=BOXL)

    def rows(self, x0, x1, y, items, step=26, f=None):
        """Reckoning rows: label ...... value."""
        for lab, val in items:
            unk = lab.endswith(" ?")
            lab = lab[:-2] if unk else lab
            self.text(x0, y, lab, f or F[16])
            vw = self.d.textlength(val, font=FB[16])
            lw = self.d.textlength(lab, font=f or F[16])
            if unk:
                self.q(x0 + lw + 2, y - 10)
                lw += 10
            self.d.line((x0 + lw + 8, y - 2, x1 - vw - 8, y - 2), fill=BOXL)
            self.text(x1, y, val, FB[16], RUBRIC, "rs")
            y += step
        return y

    def sheet(self, r, head, lines, step=24, note="scrolls inside; never turns the page"):
        self.d.rectangle(r, fill=SHEET, outline=BOXL)
        x0, y0, x1, y1 = r
        # scroll bar
        self.d.rectangle((x1 - 10, y0 + 6, x1 - 4, y1 - 6), fill=(200, 170, 150))
        self.d.rectangle((x1 - 10, y0 + 6, x1 - 4, y0 + 60), fill=RUBRIC)
        if head:
            cols = head
            for x, s, a in cols:
                unk = s.endswith(" ?")
                s = s[:-2] if unk else s
                self.text(x, y0 + 18, s, F[11], FADED, a)
                if unk:
                    w = self.d.textlength(s, font=F[11])
                    self.q(x + (w if a == "ls" else 0) + 1, y0 + 8)
        y = y0 + 42
        for ln in lines:
            if y > y1 - 8:
                break
            for x, s, a in ln:
                self.text(x, y, s, F[13], INK, a)
            self.d.line((x0 + 8, y + 7, x1 - 16, y + 7), fill=(225, 205, 168))
            y += step
        if note:
            self.text((x0 + x1) / 2, y1 + 14, note, F[11], FADED, "mm")

    def footer(self, left=None, right=None, page="page 1 of 5", toggle=True):
        if left:
            self.d.ellipse((60, FOOT_Y - 14, 88, FOOT_Y + 14), fill=TABC)
            self.text(74, FOOT_Y, "<", FB[14], (240, 230, 200), "mm")
            self.text(106, 692, left, F[16])
        if right:
            self.d.ellipse((981, FOOT_Y - 14, 1009, FOOT_Y + 14), fill=TABC)
            self.text(995, FOOT_Y, ">", FB[14], (240, 230, 200), "mm")
            self.text(970, 692, right, F[16], INK, "rs")
        self.text(801, 694, page, F[13], FADED, "ms")
        if toggle:
            self.d.rectangle((250, 663, 370, 689), fill=(120, 40, 30), outline=(30, 8, 4))
            self.d.rectangle((370, 663, 490, 689), fill=(170, 60, 40), outline=(30, 8, 4))
            self.text(310, 677, "Lethality", F[12], (255, 209, 0), "mm")
            self.text(430, 677, "All characters", F[12], (230, 214, 186), "mm")

    def q(self, x, y):
        """The light mark for a figure that waits on an in-game check (data note's ?)."""
        self.text(x, y, "?", F[11], QCOL, "lt")

    def note(self, x, y, s, fill=BAD):
        self.text(x, y, s, F[12], fill)

    def save(self, name):
        os.makedirs(OUT, exist_ok=True)
        p = os.path.join(OUT, name + ".png")
        self.im.save(p)
        return p



# ================================================================ round 2
# Joe, 2026-11-29: "1B, 2A"; reputation with an estimator; a more inventive
# guild spread ("Nested framed tabs or something?"); the tab "can be titled
# 'BGs' if Battlegrounds won't fit".

TABS_BGS = TABS5[:3] + [("BGs", 695, 805, "new"), ("Settings", 813, 923), ("Warpath", 931, 1041)]
# name, matches, won %, KB, reputation faction, standing, fraction of the tier, played
BG3 = [("Warsong Gulch", 41, 58, 290, "Silverwing Sentinels", "Honored", 0.35, True),
       ("Arathi Basin", 37, 49, 260, "League of Arathor", "Friendly", 0.70, True),
       ("Alterac Valley", 34, 66, 253, "Stormpike Guard", "Revered", 0.20, True)]
BG4 = BG3[:2] + [("Darkspear Islands", 0, 0, 0, "", "", 0, False)] + BG3[2:]
GUILD = [("Lethality (you)", 112, 57, 803, 19, 38), ("Dabonk", 88, 61, 512, 31, 22), ("Plains Stomper", 60, 52, 410, 4, 9),
         ("Kethra", 41, 49, 122, 2, 6), ("Marrow", 30, 70, 201, 12, 11), ("Oskin", 12, 33, 44, 0, 3),
         ("Velde", 9, 44, 20, 1, 0), ("Arnwen", 7, 57, 31, 0, 2), ("Tobb", 5, 40, 12, 0, 1), ("Ysolde", 3, 33, 6, 0, 0)]
Q_NOTE = 'Small blue "?" = needs an in-game check (battlegrounds-data.md). No figure the client cannot give is drawn.'
DIM = (178, 160, 130)


def rep_bar(c, x0, x1, y, frac, h=7):
    c.d.rectangle((x0, y, x1, y + h), outline=BOXL, fill=SHEET)
    c.d.rectangle((x0, y, x0 + (x1 - x0) * frac, y + h), fill=(70, 110, 60))


def itabs(c, x0, ybot, labels, chosen, off=()):
    """Index tabs on a sheet's top edge. The chosen one is the sheet itself
    (paper colour, joined, no edge below); the others sit behind it, darker,
    with faded labels. No glow, no raised face: nothing reads as a lit
    button, and small paper tabs on a sheet can't pass for the book's own
    bookmarks above the cover."""
    x = x0
    for s in labels:
        w = c.d.textlength(s, font=F[13]) + 22
        if s == chosen:
            c.d.rectangle((x, ybot - 24, x + w, ybot + 1), fill=SHEET, outline=BOXL)
            c.d.line((x + 1, ybot, x + w - 1, ybot), fill=SHEET, width=2)
            c.text(x + w / 2, ybot - 11, s, FB[12], INK, "mm")
        else:
            c.d.rectangle((x, ybot - 20, x + w, ybot), fill=(206, 184, 142), outline=BOXL)
            c.text(x + w / 2, ybot - 9, s, F[12], DIM if s in off else FADED, "mm")
        x += w + 3
    return x


def framed(c, r, joined_tab=None):
    """A framed sheet; leaves the chosen index tab joined to it."""
    c.d.rectangle(r, fill=SHEET, outline=BOXL)


# ---------------------------------------------------------------- spread 1: 1B
def s1b(bgs, tag):
    n = len(bgs)
    c = Canvas("1B  Overall record | The fields   (%d battlegrounds)" % n,
               ["Joe's pick. A card per battleground turns to its spread; a field never fought is a faded card with no spread (data note, question 2). Each card carries",
                "a thin standing bar for that field's faction: the only reputation on this spread. At five or more, the cards sit in a framed sheet that scrolls (fixed card size).",
                Q_NOTE])
    c.heading(296, 130, "The Record", "THE BATTLES OF LETHALITY · SINCE DEC 3")
    y = c.rows(106, 486, 186, [("Matches", "112"), ("Won / lost ?", "64 / 44"), ("Left before the end ?", "4"),
                               ("Killing blows ?", "803"), ("Deaths ?", "512"), ("Honourable kills ?", "4,210"),
                               ("Time in battlegrounds", "31 h"), ("Time dead", "11%")], step=25)
    c.sub(106, 486, y + 12, "Bests")
    c.rows(106, 486, y + 44, [("Most killing blows ?", "23 · WSG"), ("Most healing ?", "61k · AV"),
                              ("Longest life ?", "6m 40s · AB"), ("Fastest win ?", "7m 12s · WSG"),
                              ("Best win streak ?", "7")], step=25)
    c.heading(801, 130, "The Fields")
    cards = n + 1
    gap = 10
    ch = min(104, (476 - gap * (cards - 1)) // cards)
    y = 160
    for name, m, w, kb, fac, st, fr, played in bgs:
        if played:
            c.box((606, y, 996, y + ch), "")
            c.text(620, y + 26, name, FB[18])
            s = "%d matches   won %d%%   KB %d" % (m, w, kb)
            c.text(620, y + 48, s, F[14])
            c.q(620 + c.d.textlength(s, font=F[14]) + 2, y + 36)
            c.text(620, y + ch - 10, fac + " · " + st, F[12], FADED)
            rep_bar(c, 820, 970, y + ch - 18, fr, 6)
            c.text(986, y + 40, ">", FB[22], RUBRIC, "rs")
        else:
            c.d.rectangle((606, y, 996, y + ch), outline=(190, 170, 130), fill=PAPER)
            c.text(620, y + 26, name, FB[18], DIM)
            c.text(620, y + 48, "not yet fought", F[14], DIM)
            c.note(780, y + 48, "no spread until the first match")
        y += ch + gap
    c.box((606, y, 996, y + ch), "")
    c.text(620, y + 26, "The Guild", FB[18])
    s = "7 guildmates beside you · won 68% together"
    c.text(620, y + 48, s, F[14])
    c.q(620 + c.d.textlength(s, font=F[14]) + 2, y + 36)
    c.text(986, y + 40, ">", FB[22], RUBRIC, "rs")
    pages = 2 + sum(1 for b in bgs if b[7])
    c.footer(right="Warsong Gulch", page="page 1 of %d" % pages)
    return c.save("r2_1B_%s" % tag)


# ---------------------------------------------------------------- spread 2: 2A + reputation
MROWS = [("Dec 9", "Won", "14m", "9 / 3", "2 / 1", "41k", "2", 1), ("Dec 9", "Lost", "22m", "4 / 7", "0 / 3", "28k", "", 1),
         ("Dec 8", "Won", "9m", "12 / 2", "3 / 0", "52k", "1", 1), ("Dec 7", "Won", "18m", "6 / 5", "1 / 2", "33k", "3", 1),
         ("Dec 7", "Left", "6m", "1 / 2", "0 / 0", "8k", "", 1), ("Dec 6", "Won", "11m", "8 / 1", "2 / 1", "39k", "", 0),
         ("Dec 5", "Lost", "20m", "5 / 6", "1 / 1", "30k", "1", 0), ("Dec 5", "Won", "16m", "7 / 4", "0 / 4", "36k", "", 0),
         ("Dec 4", "Won", "13m", "10 / 2", "1 / 0", "44k", "2", 0), ("Dec 3", "Lost", "24m", "2 / 8", "0 / 1", "19k", "", 0),
         ("Dec 3", "Won", "12m", "6 / 3", "2 / 2", "35k", "", 0), ("Dec 2", "Lost", "19m", "4 / 5", "0 / 0", "27k", "1", 0)]
MX = [604, 660, 712, 760, 818, 878, 936]


def match_sheet(c, r):
    head = [(MX[0], "DATE", "ls"), (MX[1], "RESULT ?", "ls"), (MX[2], "LENGTH", "ls"), (MX[3], "KB/D ?", "ls"),
            (MX[4], "FLAGS ?", "ls"), (MX[5], "DMG ?", "ls"), (MX[6], "WITH ?", "ls")]
    rows = [[(x, s, "ls") for x, s in zip(MX, m[:7])] + [(980, "play" if m[7] else "", "rs")] for m in MROWS]
    c.sheet(r, head, rows, note="every kept match (50 a field); 'play' = replay kept (last 5), plays on the battleground map")


def bg_left(c, y, step=24):
    y = c.rows(106, 486, y, [("Matches", "41"), ("Won / lost ?", "24 / 15"), ("Killing blows ?", "290"),
                             ("Deaths ?", "176"), ("Time dead", "12%")], step=step)
    c.sub(106, 486, y + 8, "The flags")
    y = c.rows(106, 486, y + 38, [("Captured ?", "19"), ("Returned ?", "31"), ("Time carrying ?", "14m")], step=step)
    c.sub(106, 486, y + 8, "Bests")
    return c.rows(106, 486, y + 38, [("Most killing blows ?", "23"), ("Fastest win ?", "7m 12s"), ("Longest life ?", "5m 02s")], step=step)


EST = "about 14 matches to Revered"
CAP_2A = ["Joe's pick 2A. Left: totals, the field's own figures (scoreboard's extra columns: WSG flags, AB bases, AV towers and graveyards, Darkspear whatever",
          "it lists), bests. Right: every kept match in a framed sheet. No nemesis or victims (the client names neither). " + Q_NOTE]


def bg_r1():
    c = Canvas("2A + R1  Reputation as a block on the left page", CAP_2A + [
        "R1: standing, bar and estimator under the bests, with this field's record. Favours: always seen, room for the estimate's basis. Cost: the left page is full."])
    c.heading(296, 126, "Warsong Gulch", "41 MATCHES · WON 24 · 58%")
    y = bg_left(c, 170, step=23)
    c.sub(106, 486, y + 6, "Silverwing Sentinels")
    c.text(106, y + 32, "Honored", FB[16], RUBRIC)
    c.text(486, y + 32, "4,200 / 12,000", F[14], FADED, "rs")
    rep_bar(c, 106, 486, y + 40, 0.35, 9)
    c.text(106, y + 68, EST, F[14], FADED)
    c.q(106 + c.d.textlength(EST, font=F[14]) + 2, y + 56)
    c.text(486, y + 68, "(300 a match, of late)", F[12], FADED, "rs")
    c.heading(801, 126, "The Matches")
    match_sheet(c, (596, 156, 1006, 640))
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("r2_2A_rep_R1_block")


def bg_r2():
    c = Canvas("2A + R2  Reputation as a band across the foot of the spread", CAP_2A + [
        "R2: one band over both pages above the footer: standing left of the spine, estimator right. Favours: every figure keeps its room. Cost: the match sheet loses 4 rows; crosses the spine."])
    c.heading(296, 126, "Warsong Gulch", "41 MATCHES · WON 24 · 58%")
    bg_left(c, 172, step=24)
    c.heading(801, 126, "The Matches")
    match_sheet(c, (596, 156, 1006, 556))
    c.d.rectangle((96, 584, 1000, 642), outline=BOXL)
    c.text(110, 606, "Silverwing Sentinels", FB[14], RUBRIC)
    c.text(110, 630, "Honored   4,200 / 12,000", F[14])
    rep_bar(c, 300, 520, 622, 0.35, 9)
    c.text(590, 618, EST + "   (300 a match, of late)", F[14], FADED)
    c.q(590 + c.d.textlength(EST, font=F[14]) + 2, 606)
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("r2_2A_rep_R2_band")


def bg_r3():
    c = Canvas("2A + R3  Reputation as one line under the heading", CAP_2A + [
        "R3: a second kicker under the heading with a thin bar; the estimate in its tooltip. Favours: costs no figures. Cost: easy to miss; the estimate needs a hover."])
    c.text(296, 102, "41 MATCHES · WON 24 · 58%", F[11], FADED, "mm")
    c.text(296, 126, "Warsong Gulch", FB[22], RUBRIC, "ms")
    c.text(296, 150, "SILVERWING SENTINELS · HONORED", F[11], FADED, "mm")
    rep_bar(c, 206, 386, 158, 0.35, 5)
    c.note(392, 166, "hover: " + EST)
    bg_left(c, 196, step=25)
    c.heading(801, 126, "The Matches")
    match_sheet(c, (596, 156, 1006, 640))
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("r2_2A_rep_R3_heading")


# ---------------------------------------------------------------- guild
GL_NOTE = "10 shown; with 50 or 200 the sheet scrolls, you pinned on top"


def guild_rows(c, x0, x1, y0, rows, cols, step=36, you=True, ymax=630):
    y = y0
    for i, r in enumerate(rows):
        if i == 0 and you:
            c.d.rectangle((x0 + 2, y - 18, x1 - 16, y + 10), fill=(236, 206, 180))
        c.d.rectangle((x0 + 8, y - 14, x0 + 26, y + 4), fill=(150, 60, 40))
        c.text(x0 + 34, y, r[0], F[14], RUBRIC if (i == 0 and you) else INK)
        for (x, a), v in zip(cols, r[1:]):
            c.text(x, y, str(v), FB[14] if (i == 0 and you) else F[14], INK, a)
        y += step
        if y > ymax:
            break


def scrollbar(c, x, y0, y1):
    c.d.rectangle((x, y0, x + 6, y1), fill=(200, 170, 150))
    c.d.rectangle((x, y0, x + 6, y0 + 70), fill=RUBRIC)


def g1():
    c = Canvas("G1  Nested framed tabs (Joe's idea)",
               ["Each page holds one framed sheet with paper index tabs on its top edge. Left: the guild for All or one battleground. Right: Beside you / Records / Bests.",
                "At once: one table and one panel. One click: another field or panel. 10 / 50 / 200: the sheet scrolls, you pinned, only those who fought listed (kicker says how many)."])
    c.heading(296, 116, "The Guild's Battles", "AS IT REACHED LETHALITY · 10 OF 42 HAVE FOUGHT")
    itabs(c, 100, 172, ["All", "Warsong", "Arathi", "Alterac", "Darkspear"], "Warsong", off=("Darkspear",))
    c.d.rectangle((96, 172, 500, 640), outline=BOXL)
    c.d.rectangle((97, 173, 499, 639), fill=SHEET)
    itabs(c, 100, 172, ["All", "Warsong", "Arathi", "Alterac", "Darkspear"], "Warsong", off=("Darkspear",))
    for x, s in ((300, "MATCHES"), (350, "WON ?"), (405, "KB ?"), (465, "FLAGS ?")):
        c.text(x, 196, s, F[11], FADED, "rs")
    guild_rows(c, 96, 500, 224, [(g[0], g[1] // 3, "%d%%" % g[2], g[3] // 3, g[4]) for g in GUILD],
               [(300, "rs"), (350, "rs"), (405, "rs"), (465, "rs")], step=40)
    scrollbar(c, 488, 180, 632)
    c.text(298, 656, GL_NOTE, F[11], FADED, "mm")
    c.heading(801, 116, "Fought Together")
    c.d.rectangle((598, 172, 1004, 640), fill=SHEET, outline=BOXL)
    itabs(c, 604, 172, ["Beside you", "Records", "Bests"], "Beside you")
    c.rows(614, 988, 204, [("Matches with a guildmate ?", "38"), ("Won together ?", "26  (68%)"),
                           ("Best group ?", "you, Dabonk, Marrow: 9-2")], step=26, f=F[14])
    for x, s in ((830, "TOGETHER"), (900, "WON"), (980, "LAST")):
        c.text(x, 296, s, F[11], FADED, "rs")
    guild_rows(c, 598, 1004, 322, [(g[0], g[5], g[5] * 2 // 3, "Dec %d" % (9 - i % 7)) for i, g in enumerate(GUILD[1:])],
               [(830, "rs"), (900, "rs"), (980, "rs")], step=32, you=False, ymax=560)
    c.d.rectangle((604, 590, 1000, 636), fill=PAPER, outline=BAD)
    c.note(612, 608, "chosen index tab = the sheet itself (joined, paper colour); the")
    c.note(612, 626, "others sit behind it, faded; hover darkens the label. No lit face.")
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r2_guild_G1_nested_tabs")


def g2():
    c = Canvas("G2  One guildmate chosen: list left, their page right (as Grudges and My Lands)",
               ["Left: every guildmate who fought, one headline figure each. Right: the chosen guildmate's battlegrounds, your record together, their bests.",
                "At once: everyone's headline and one person in full. One click: another person. 10 / 50 / 200: the list scrolls; the right page never grows. Cost: weak side-by-side comparison."])
    c.heading(296, 116, "The Guild's Battles", "AS IT REACHED LETHALITY")
    c.d.rectangle((96, 150, 500, 640), fill=SHEET, outline=BOXL)
    for x, s in ((390, "MATCHES"), (470, "WON ?")):
        c.text(x, 172, s, F[11], FADED, "rs")
    guild_rows(c, 96, 500, 200, [(g[0], g[1], "%d%%" % g[2]) for g in GUILD], [(390, "rs"), (470, "rs")], step=42)
    c.d.polygon([(84, 236), (93, 242), (84, 248)], fill=RUBRIC)
    c.d.rectangle((98, 224, 484, 252), outline=RUBRIC)
    scrollbar(c, 488, 158, 632)
    c.text(298, 656, GL_NOTE, F[11], FADED, "mm")
    c.heading(801, 116, "Dabonk", "LEVEL 60 WARRIOR · OFFICER")
    c.sub(610, 990, 170, "Beside you")
    c.rows(610, 990, 200, [("Matches together ?", "22"), ("Won together ?", "15  (68%)")], step=24, f=F[14])
    c.sub(610, 990, 268, "By battleground")
    c.d.rectangle((604, 280, 996, 440), fill=SHEET, outline=BOXL)
    for x, s in ((800, "MATCHES"), (860, "WON"), (920, "KB"), (985, "OBJ.")):
        c.text(x, 298, s, F[11], FADED, "rs")
    for i, (bg, m) in enumerate((("Warsong Gulch", 31), ("Arathi Basin", 30), ("Alterac Valley", 27))):
        y = 326 + i * 30
        c.text(616, y, bg, F[14])
        for x, v in ((800, m), (860, "%d%%" % (55 + i * 4)), (920, 160 + i * 12), (985, 11 - i * 3)):
            c.text(x, y, str(v), F[14], INK, "rs")
    c.note(610, 458, "this table needs guild sync (their own matches)")
    c.sub(610, 990, 494, "Bests")
    c.rows(610, 990, 524, [("Most killing blows ?", "19 · AV"), ("Fastest win ?", "8m 40s · WSG")], step=24, f=F[14])
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r2_guild_G2_chosen_guildmate")


def g3():
    c = Canvas("G3  Folding sections (as Deeds on Campaigns)",
               ["Left: one framed sheet, a section per battleground; one open at a time, the rest folded to a heading with a summary. Right: Beside you, Records, Bests the same way.",
                "At once: every heading with its summary and one open section per page. One click: unfold another. 10 / 50 / 200: the open section scrolls; headings stay put."])
    c.heading(296, 116, "The Guild's Battles", "AS IT REACHED LETHALITY")
    c.d.rectangle((96, 150, 500, 640), fill=SHEET, outline=BOXL)
    c.text(108, 176, "v  Warsong Gulch", FB[14], RUBRIC)
    c.text(480, 176, "8 guildmates · won 61%", F[12], FADED, "rs")
    guild_rows(c, 96, 500, 206, [(g[0], g[1] // 3, "%d%%" % g[2], g[4]) for g in GUILD[:6]],
               [(380, "rs"), (430, "rs"), (475, "rs")], step=30)
    y = 206 + 6 * 30 + 10
    for s, t, dim in ((">  Arathi Basin", "6 guildmates · won 49%", False), (">  Alterac Valley", "9 guildmates · won 66%", False),
                      (">  Darkspear Islands", "not yet fought", True)):
        c.d.line((104, y - 22, 488, y - 22), fill=BOXL)
        c.text(108, y, s, FB[14], DIM if dim else RUBRIC)
        c.text(480, y, t, F[12], DIM if dim else FADED, "rs")
        y += 34
    c.text(298, 656, "one section open at a time (Claude's call)", F[11], FADED, "mm")
    c.heading(801, 116, "Fought Together")
    c.d.rectangle((598, 150, 1004, 640), fill=SHEET, outline=BOXL)
    c.text(610, 176, "v  Beside you", FB[14], RUBRIC)
    c.text(990, 176, "38 matches · won 68%", F[12], FADED, "rs")
    guild_rows(c, 598, 1004, 206, [(g[0], g[5], g[5] * 2 // 3) for g in GUILD[1:8]], [(900, "rs"), (980, "rs")], step=30, you=False)
    y = 206 + 7 * 30 + 10
    for s, t in ((">  Records", "each guildmate's own matches"), (">  Bests", "guild bests by battleground")):
        c.d.line((606, y - 22, 990, y - 22), fill=BOXL)
        c.text(610, y, s, FB[14], RUBRIC)
        c.text(990, y, t, F[12], FADED, "rs")
        y += 34
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r2_guild_G3_folding")


def g4():
    c = Canvas("G4  One wide table across the spine",
               ["One framed sheet over both pages: a row per guildmate, a column pair per battleground, then killing blows and matches beside you. Column heads sort.",
                "At once: everything, comparable. One click: nothing (detail in a row's tooltip). 10 / 50 / 200: scrolls. Cost: a table through the gutter reads as a spreadsheet, not a book."])
    c.heading(546, 116, "The Guild's Battles", "AS IT REACHED LETHALITY")
    c.d.rectangle((92, 150, 1000, 640), fill=SHEET, outline=BOXL)
    c.d.rectangle((528, 151, 564, 639), fill=(226, 208, 172))
    c.note(532, 654, "spine")
    groups = [(330, "WARSONG"), (450, "ARATHI"), (640, "ALTERAC"), (760, "DARKSPEAR")]
    for x, s in groups:
        c.text(x, 168, s, F[11], RUBRIC, "mm")
        c.text(x - 20, 188, "M", F[11], FADED, "rs")
        c.text(x + 34, 188, "WON ?", F[11], FADED, "rs")
    c.text(880, 188, "KB ?", F[11], FADED, "rs")
    c.text(975, 188, "BESIDE ?", F[11], FADED, "rs")
    y = 222
    for i, g in enumerate(GUILD):
        if i == 0:
            c.d.rectangle((94, y - 18, 984, y + 10), fill=(236, 206, 180))
        c.d.rectangle((100, y - 14, 118, y + 4), fill=(150, 60, 40))
        c.text(126, y, g[0], F[14], RUBRIC if i == 0 else INK)
        for j, (x, _) in enumerate(groups):
            if j == 3:
                c.text(x, y, "-", F[14], FADED, "mm")
                continue
            c.text(x - 20, y, str(g[1] // 3), F[14], INK, "rs")
            c.text(x + 34, y, "%d%%" % (g[2] + j * 3), F[14], INK, "rs")
        c.text(880, y, str(g[3]), F[14], INK, "rs")
        c.text(975, y, str(g[5]), F[14], INK, "rs")
        y += 40
    scrollbar(c, 990, 158, 632)
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r2_guild_G4_wide_table")


def g1_states():
    c = Canvas("G1  Day one, before guild sync | waiting and empty states",
               ["Left, day one: works from your own scoreboards and the guild roster: who fought beside you and your record together. Their own figures wait for guild sync.",
                "Right: the panel that waits for sync, chosen, saying so in the chronicler's voice. Before any match beside a guildmate, frames and column heads stay; one line."])
    c.heading(296, 116, "The Guild's Battles", "BESIDE LETHALITY")
    c.d.rectangle((96, 172, 500, 640), fill=SHEET, outline=BOXL)
    itabs(c, 100, 172, ["All", "Warsong", "Arathi", "Alterac"], "All")
    for x, s in ((330, "TOGETHER ?"), (400, "WON ?"), (480, "THEIR OWN")):
        c.text(x, 196, s, F[11], FADED, "rs")
    guild_rows(c, 96, 500, 224, [(g[0], g[5], g[5] * 2 // 3, "-") for g in GUILD[1:8]],
               [(330, "rs"), (400, "rs"), (480, "rs")], step=38, you=False, ymax=560)
    c.note(110, 600, "'their own': a dash until guild sync carries their matches")
    c.text(296, 656, "day one: your scoreboards + the guild roster, no messages", F[11], FADED, "mm")
    c.heading(801, 116, "Fought Together")
    c.d.rectangle((598, 172, 1004, 640), fill=SHEET, outline=BOXL)
    itabs(c, 604, 172, ["Beside you", "Records", "Bests"], "Records")
    for x, s in ((830, "MATCHES"), (900, "WON"), (980, "KB")):
        c.text(x, 196, s, F[11], DIM, "rs")
    c.text(801, 320, "Guildmates' own battles reach Lethality", F[16], FADED, "ms")
    c.text(801, 344, "once guild sharing carries them.", F[16], FADED, "ms")
    c.sub(614, 990, 420, "Other empty states")
    c.text(614, 452, "No match beside a guildmate yet:", F[13], INK)
    c.text(614, 472, "\"Lethality has not yet fought beside a guildmate.\"", F[13], FADED)
    c.text(614, 504, "No guild:", F[13], INK)
    c.text(614, 524, "\"Lethality rides with no guild.\"", F[13], FADED)
    c.text(614, 556, "No match at all: the whole tab, frames kept, \"none yet\".", F[13], INK)
    c.note(612, 610, "Records and Bests ship with their line until sync is built")
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r2_guild_G1_dayone_empty")


# ---------------------------------------------------------------- tabs
def est_tab(label):
    """Tab width estimate: ~8.4 px a character of Friz at the tab's size
    (from 'Campaigns' just fitting 110), +12% for the client's wider Friz,
    plus the art's pad each side. An estimate: measure in game."""
    return max(TAB_MIN, round(len(label) * 8.4 * 1.12 + 2 * TAB_PAD))


def lay(labels, span, from_left):
    ws = [est_tab(s) for s in labels]
    n = len(ws) - 1
    gap = TAB_GAP
    if n and sum(ws) + n * gap > span[1] - span[0]:
        gap = max(TAB_MINGAP, (span[1] - span[0] - sum(ws)) // n)
    total = sum(ws) + n * gap
    fits = total <= span[1] - span[0]
    x = span[0] if from_left else span[1] - total
    out = []
    for s, w in zip(labels, ws):
        out.append((s, x, x + w))
        x += w + gap
    return out, fits, total


def tab_sheet():
    opts = [("'Battlegrounds' in full, first right of the plate (estimate: about 25 px over)", ["Battlegrounds", "Settings", "Warpath"], "Battlegrounds"),
            ("'BGs' (Joe: if Battlegrounds won't fit)", ["BGs", "Settings", "Warpath"], "BGs")]
    im = Image.new("RGB", (W, len(opts) * 150 + 100), BG)
    d = ImageDraw.Draw(im)
    d.text((14, 14), "PLACEHOLDER  ·  The tab strip: two candidates (widths estimated; measure 'Battlegrounds' in game)",
           font=FB[18], fill=(240, 200, 90))
    L = ["Campaigns", "Grudges", "Ledger"]
    for i, (title, R, new) in enumerate(opts):
        y = 60 + i * 150
        d.rectangle((20, y + 30, W - 20, y + 120), fill=COVER)
        d.rectangle((427, y + 14, 665, y + 66), fill=(120, 110, 100), outline=(70, 60, 50))
        d.text((SPINE, y + 40), "Chronicle", font=FB[16], fill=(240, 230, 200), anchor="mm")
        for span in (TAB_L, TAB_R):
            d.line((span[0], y + 112, span[1], y + 112), fill=(240, 200, 90), width=2)
        lt, lf, ltot = lay(L, TAB_L, True)
        rt, rf, rtot = lay(R, TAB_R, False)
        for (s, x0, x1), ok in [(t, lf) for t in lt] + [(t, rf) for t in rt]:
            col = BAD if not ok else ((214, 168, 82) if s == new else (60, 50, 40))
            d.rectangle((x0, y + 48, x1, y + 76), fill=TABC, outline=col, width=1 if col == (60, 50, 40) else 3)
            d.text(((x0 + x1) / 2, y + 62), s, font=FB[12], fill=(240, 228, 200), anchor="mm")
        d.text((24, y + 8), title, font=FB[14], fill=(230, 230, 230))
        d.text((24, y + 128), "left %d / %d px   ·   right %d / %d px %s   (gold line: the span tabs must keep inside)" % (
            ltot, TAB_L[1] - TAB_L[0], rtot, TAB_R[1] - TAB_R[0], "fits" if rf else "OVER"),
            font=F[13], fill=(200, 200, 200) if rf else (255, 120, 100))
    d.text((24, len(opts) * 150 + 66), "Tabs never shrink below their label (LayTabs closes gaps only). Either way the sixth tab needs its own chosen-tab art piece in chrome.tga (A.tab.on).",
           font=F[13], fill=(200, 200, 200))
    p = os.path.join(OUT, "r2_tabs.png")
    im.save(p)
    return p


# ---------------------------------------------------------------- contact
def contact(groups, per=4):
    tw = 300
    th = round(tw * (H + CAP) / W)
    lab = 26
    sheet = Image.new("RGB", (per * (tw + 10) + 10, len(groups) * (th + lab + 12) + 50), (28, 28, 30))
    d = ImageDraw.Draw(sheet)
    d.text((10, 10), "PLACEHOLDER  ·  Battlegrounds tab, round 2 (Joe picked 1B and 2A)", font=FB[16], fill=(240, 200, 90))
    y = 44
    for name, paths in groups:
        d.text((10, y), name, font=FB[14], fill=(230, 230, 230))
        for i, p in enumerate(paths):
            im = Image.open(p)
            im.thumbnail((tw, th))
            sheet.paste(im, (10 + i * (tw + 10), y + lab - 6))
        y += th + lab + 12
    p = os.path.join(OUT, "r2_contact_sheet.png")
    sheet.save(p)
    return p


def main():
    s1 = [s1b(BG3, "three"), s1b(BG4, "four")]
    rep = [bg_r1(), bg_r2(), bg_r3()]
    gd = [g1(), g2(), g3(), g4()]
    st = [g1_states()]
    tb = tab_sheet()
    cs = contact([("Spread 1: 1B with three and with four battlegrounds", s1),
                  ("Battleground spread 2A, reputation placed three ways (R1, R2, R3)", rep),
                  ("Guild spread: G1 nested tabs, G2 chosen guildmate, G3 folding, G4 wide table", gd),
                  ("G1 day one and empty  ·  the tab strip", st + [tb])])
    for p in s1 + rep + gd + st + [tb, cs]:
        print(p)



# ================================================================ round 3
# Joe, 2026-11-29: "Yes, R1 and G1. 1B should have all battlegrounds the game
# has listed. Also a good opportunity to put a small stat summary on the
# cards." and "This is starting to read like spreadsheets when it's supposed
# to be fun - how can we add some fun?"
import random

def _f(names, size):
    for n in names:
        try:
            return ImageFont.truetype(n, size)
        except OSError:
            pass
    return font(size)

# The chronicler's voice: a serif stand-in for Friz prose / Garamond italic.
PR = {s: _f(("georgia.ttf",), s) for s in (13, 14, 15, 16)}
PI = {s: _f(("georgiai.ttf", "ariali.ttf"), s) for s in (12, 13, 14, 15, 16)}
DROP = _f(("georgiab.ttf", "arialbd.ttf"), 42)
GILT = (176, 128, 52)
GILT_D = (70, 40, 8)
BAND = (236, 206, 140)
WINC = (122, 31, 15)
LOSSC = (110, 92, 66)

# name, matches, won, lost, left, faction, standing, fraction, played, last ten (W/L/-), best
BGS = [("Warsong Gulch", 41, 24, 15, 2, "Silverwing Sentinels", "Honored", 0.35, True, "WWLWW-LWWL", "23 killing blows"),
       ("Arathi Basin", 37, 18, 19, 0, "League of Arathor", "Friendly", 0.70, True, "LWLLWLWWLW", "4 bases defended"),
       ("Darkspear Islands", 0, 0, 0, 0, "Theramore Expeditionary Force", "", 0, False, "", ""),
       ("Alterac Valley", 34, 22, 12, 0, "Stormpike Guard", "Revered", 0.20, True, "WWWLWWLWWW", "61k healing")]
CAP3 = 'Small blue "?" = needs an in-game check (battlegrounds-data.md). Darkspear Islands is listed by ForeverDungeonJournal only: whether the client lists it is check 1.'


def wrap(c, s, f, width):
    out, line = [], ""
    for w in s.split():
        t = (line + " " + w).strip()
        if c.d.textlength(t, font=f) > width and line:
            out.append(line)
            line = w
        else:
            line = t
    if line:
        out.append(line)
    return out


def prose(c, x0, x1, y, s, size=15, lead=20, drop=True, fill=INK, italic=False):
    """The chronicler's paragraph (stand-in serif), with a drop cap like the
    Campaigns page. Returns the y under the last line."""
    f = (PI if italic else PR)[size]
    if drop:
        cap, s = s[0], s[1:]
        c.text(x0, y + lead + 1, cap, DROP, RUBRIC)
        cw = c.d.textlength(cap, font=DROP) + 6
        # lines 1-2 tucked beside the cap, the rest full width
        head, rest = [], s
        for i in range(2):
            ln = wrap(c, rest, f, x1 - x0 - cw)
            if not ln:
                break
            head.append(ln[0])
            rest = rest[len(ln[0]):].strip()
        for i, ln in enumerate(head):
            c.text(x0 + cw, y + i * lead, ln, f, fill)
        lines = wrap(c, rest, f, x1 - x0)
        y += 2 * lead
        for ln in lines:
            c.text(x0, y, ln, f, fill)
            y += lead
        return y
    for ln in wrap(c, s, f, x1 - x0):
        c.text(x0, y, ln, f, fill)
        y += lead
    return y


def diamond(c, x, y, r=4, fill=GILT, edge=GILT_D):
    c.d.polygon([(x, y - r - 1), (x + r + 1, y), (x, y + r + 1), (x - r - 1, y)], fill=edge)
    c.d.polygon([(x, y - r), (x + r, y), (x, y + r), (x - r, y)], fill=fill)


def seals(c, x, y, res, r=6, step=15, seed=1):
    """Recent form as wax seals, newest on the right. Hand-placed: each sits a
    touch off the line and differs a touch in size (no machine-regular row).
    Won = filled seal, lost = an empty ring, left early = a short stroke."""
    rnd = random.Random(seed)
    for i, s in enumerate(res):
        cx = x + i * step + rnd.uniform(-1.2, 1.2)
        cy = y + rnd.uniform(-1.6, 1.6)
        rr = r + rnd.uniform(-0.7, 0.6)
        if s == "W":
            c.d.ellipse((cx - rr - 1, cy - rr - 1, cx + rr + 1, cy + rr + 1), fill=(70, 12, 6))
            c.d.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=WINC)
            c.d.ellipse((cx - rr * 0.45, cy - rr * 0.45, cx + rr * 0.45, cy + rr * 0.45), outline=(160, 60, 40))
        elif s == "L":
            c.d.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), outline=LOSSC, width=2)
        else:
            c.d.line((cx - rr * 0.7, cy + 1, cx + rr * 0.7, cy - 1), fill=LOSSC, width=2)
    return x + len(res) * step


def laurel(c, xr, y, s, f=None):
    """A raised tag, right-aligned at xr: the Campaigns page's rare tag (gilt
    diamond, small rubric capitals)."""
    f = f or FB[12]
    w = c.d.textlength(s.upper(), font=f)
    c.text(xr, y, s.upper(), f, RUBRIC, "rs")
    diamond(c, xr - w - 10, y - 5, 3)
    return xr - w - 20


def seal(c, cx, cy, glyph, label, earned=True, r=17):
    """A field laurel: a bigger gilt seal with a label under it. Unearned:
    an outline only, faint."""
    if earned:
        c.d.ellipse((cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2), fill=GILT_D)
        c.d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=GILT)
        c.d.ellipse((cx - r + 4, cy - r + 4, cx + r - 4, cy + r - 4), outline=(220, 178, 96))
        c.text(cx, cy + 1, glyph, FB[14], GILT_D, "mm")
        c.text(cx, cy + r + 15, label, F[11], INK, "ms")
    else:
        c.d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(200, 180, 140), width=1)
        c.text(cx, cy + 1, glyph, F[12], (200, 180, 140), "mm")
        c.text(cx, cy + r + 15, label, F[11], DIM, "ms")


def card(c, y, ch, bg, mode, laurels=0, epithet=None):
    name, m, w, l, left, fac, st, fr, played, form, best = bg
    if not played:
        c.d.rectangle((606, y, 996, y + ch), outline=(196, 178, 140), fill=PAPER)
        c.text(620, y + 24, name, FB[16], DIM)
        c.q(620 + c.d.textlength(name, font=FB[16]) + 3, y + 10)
        c.text(620, y + 46, "not yet fought", PI[14], DIM)
        c.text(620, y + ch - 10, fac + " · not met", F[12], DIM)
        return
    c.box((606, y, 996, y + ch), "")
    c.text(620, y + 24, name, FB[16])
    if epithet:
        c.text(620 + c.d.textlength(name, font=FB[16]) + 10, y + 24, epithet, PI[13], FADED)
    if mode == "S1":
        c.text(980, y + 24, "%d matches" % m, F[13], FADED, "rs")
        s = "won %d, lost %d  ·  %d%%" % (w, l, round(100 * w / (w + l)))
        c.text(620, y + 47, s, F[14])
        c.q(620 + c.d.textlength(s, font=F[14]) + 2, y + 35)
        c.text(962, y + 47, "best: " + best, F[13], INK, "rs")
        c.q(964, y + 35)
    elif mode == "S2":
        s = "%d won · %d lost" % (w, l)
        c.text(980, y + 24, s, F[13], FADED, "rs")
        end = seals(c, 626, y + 42, form, seed=len(name))
        c.text(end + 6, y + 47, "the last ten", PI[13], FADED)
        c.q(end + 6 + c.d.textlength("the last ten", font=PI[13]) + 2, y + 35)
    elif mode == "S3":
        c.text(980, y + 24, "%d–%d" % (w, l), F[13], FADED, "rs")
        c.text(620, y + 48, st, FB[14], RUBRIC)
        rep_bar(c, 700, 880, y + 40, fr, 8)
        s = "about %d matches to %s" % ({"Friendly": 6, "Honored": 14, "Revered": 25}[st], {"Friendly": "Honored", "Honored": "Revered", "Revered": "Exalted"}[st])
        c.text(962, y + 48, s, F[12], FADED, "rs")
        c.q(964, y + 36)
    if mode != "S3":
        c.text(620, y + ch - 10, fac + " · " + st, F[12], FADED)
        rep_bar(c, 840, 970, y + ch - 17, fr, 5)
    if laurels:
        for i in range(laurels):
            diamond(c, 980 - i * 11, y + ch - 30 + (i % 2), 3)
    c.text(990, y + ch / 2 + 6, ">", FB[16], RUBRIC, "rs")


def guild_card(c, y, ch, line="7 guildmates have fought beside you · 26 won of 38"):
    c.box((606, y, 996, y + ch), "")
    c.text(620, y + 24, "The Guild", FB[16])
    c.text(620, y + 47, line, F[14])
    c.q(620 + c.d.textlength(line, font=F[14]) + 2, y + 35)
    c.text(990, y + ch / 2 + 6, ">", FB[16], RUBRIC, "rs")


def cards(c, mode, laurels=(0, 0, 0, 0), epithets=None, y0=158, guild=None):
    n = len(BGS) + 1
    gap = 8
    ch = (636 - y0 - gap * (n - 1)) // n
    y = y0
    for i, bg in enumerate(BGS):
        card(c, y, ch, bg, mode, laurels[i], epithets[i] if epithets else None)
        y += ch + gap
    guild_card(c, y, ch, *( [guild] if guild else []))


def record_left(c, y=186, step=25):
    y = c.rows(106, 486, y, [("Matches", "112"), ("Won / lost ?", "64 / 46"), ("Left before the end ?", "2"),
                             ("Killing blows ?", "803"), ("Deaths ?", "512"), ("Time in battlegrounds", "31 h")], step=step)
    c.sub(106, 486, y + 12, "Bests")
    return c.rows(106, 486, y + 44, [("Most killing blows ?", "23 · WSG"), ("Most healing ?", "61k · AV"),
                                     ("Longest life ?", "6m 40s · AB"), ("Best win streak ?", "7")], step=step)


# ---------------------------------------------------------------- 1B summaries
SUM = {"S1": ("figures", "Record and win rate, the matches count, and one best per field (the field's own strongest figure)."),
       "S2": ("form", "Record plus the last ten results as a row of seals: won filled, lost a ring, left early a stroke. Reads at a glance, no percentage."),
       "S3": ("standing", "Record, the faction standing large with its bar and the estimator's 'about N to the next'. R1's figures, in small.")}


def s1_summary(mode):
    tag, what = SUM[mode]
    c = Canvas("1B  Every battleground, summary %s: %s" % (mode, tag),
               ["Joe: 1B should list every battleground the game has. Four cards and the guild's; the one never fought is quieter (no fill, faded) but present, with no spread behind it.",
                "%s: %s The thin standing bar is on every card (locked with R1)." % (mode, what), CAP3])
    c.heading(296, 130, "The Record", "THE BATTLES OF LETHALITY · SINCE DEC 3")
    record_left(c)
    c.heading(801, 130, "The Fields")
    cards(c, mode)
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("r3_1B_%s_%s" % (mode, tag))


# ---------------------------------------------------------------- F1 the chronicler
P1B = ("Forty-one times has Lethality entered the Gulch, and twenty-four times carried the day. The Basin has gone "
       "harder, eighteen won of thirty-seven, but in the Valley the Stormpike Guard now hold Lethality in honour. "
       "The Darkspear Islands wait, unfought.")
P2A = ("Forty-one times has Lethality entered the Gulch, and twenty-four times carried the day. Nineteen flags were "
       "brought home and thirty-one taken back from Horde hands. The last was won on the ninth, in fourteen minutes.")
LINE = "Dec 9. Won in fourteen minutes, three flags to one. Lethality struck nine blows, fell three times, and brought the flag home twice."


def f1_first():
    c = Canvas("F1  The chronicler tells it: the first spread",
               ["A short paragraph heads the left page, written from the figures (the Chronicler's rules: words for numbers, picked by seed, never random).",
                "Replaces: the heading's kicker and the first rows' prominence. Costs: about 100 px; the figures stay below, smaller (Friz 14, 21 px rows). Right page unchanged (S2).", CAP3])
    c.heading(296, 116, "The Record")
    y = prose(c, 96, 492, 152, P1B)
    c.d.line((150, y - 2, 442, y - 2), fill=(200, 176, 136))
    y = c.rows(106, 486, y + 22, [("Matches", "112"), ("Won / lost ?", "64 / 46"), ("Killing blows ?", "803"),
                                   ("Deaths ?", "512"), ("Time in battlegrounds", "31 h")], step=21, f=F[14])
    c.sub(106, 486, y + 8, "Bests")
    c.rows(106, 486, y + 34, [("Most killing blows ?", "23 · WSG"), ("Most healing ?", "61k · AV"),
                              ("Best win streak ?", "7")], step=21, f=F[14])
    c.heading(801, 130, "The Fields")
    cards(c, "S2")
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("r3_F1_chronicler_first")


def f1_bg():
    c = Canvas("F1  The chronicler tells it: a battleground's spread (2A + R1)",
               ["Left: the paragraph heads the page; figures and R1 below, smaller. Right: the chosen (or hovered) match row opens one written line in place of a tooltip of figures.",
                "Costs: ~90 px on the left; one row's height on the right while a row is chosen. 1 match: 'Lethality has entered the Gulch but once, and won.' 500: the same sentences, numbers rounded.", CAP3])
    c.heading(296, 116, "Warsong Gulch")
    y = prose(c, 96, 492, 150, P2A)
    y = c.rows(106, 486, y + 14, [("Won / lost ?", "24 / 15"), ("Killing blows ?", "290"), ("Flags captured ?", "19"),
                                   ("Flags returned ?", "31")], step=21, f=F[14])
    r1_block(c, y + 4)
    c.heading(801, 126, "The Matches")
    r = (596, 156, 1006, 640)
    match_sheet_rows(c, r, chosen=0)
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("r3_F1_chronicler_battleground")


def r1_block(c, y, compact=True):
    c.sub(106, 486, y + 10, "Silverwing Sentinels")
    c.text(106, y + 34, "Honored", FB[14], RUBRIC)
    c.text(486, y + 34, "4,200 / 12,000", F[13], FADED, "rs")
    rep_bar(c, 106, 486, y + 41, 0.35, 8)
    c.text(106, y + 66, EST, F[13], FADED)
    c.q(106 + c.d.textlength(EST, font=F[13]) + 2, y + 54)
    return y + 74


# match rows: date, result, length, kb/d, flags c/r, laurel
M3 = [("Dec 9", "W", "14m", "9 / 3", "2 / 1", "top of the board"), ("Dec 9", "L", "22m", "4 / 7", "0 / 3", ""),
      ("Dec 8", "W", "9m", "12 / 0", "3 / 0", "unbroken"), ("Dec 7", "W", "18m", "6 / 5", "1 / 2", ""),
      ("Dec 7", "-", "6m", "1 / 2", "0 / 0", ""), ("Dec 6", "W", "11m", "8 / 1", "2 / 1", "carried home"),
      ("Dec 5", "L", "20m", "5 / 6", "1 / 1", ""), ("Dec 5", "W", "16m", "7 / 4", "0 / 4", "held the line"),
      ("Dec 4", "W", "13m", "10 / 2", "1 / 0", ""), ("Dec 3", "L", "24m", "2 / 8", "0 / 1", ""),
      ("Dec 3", "W", "12m", "6 / 3", "2 / 2", ""), ("Dec 2", "L", "19m", "4 / 5", "0 / 0", ""),
      ("Dec 2", "W", "15m", "5 / 2", "1 / 1", ""), ("Dec 1", "W", "10m", "7 / 1", "2 / 0", "")]


def match_sheet_rows(c, r, chosen=None, tags=False, line=LINE, step=26, rows=M3):
    x0, y0, x1, y1 = r
    c.d.rectangle(r, fill=SHEET, outline=BOXL)
    scrollbar(c, x1 - 10, y0 + 6, y1 - 6)
    for x, s in ((606, "DATE"), (656, ""), (690, "LENGTH"), (748, "KB / D ?"), (818, "FLAGS ?")):
        c.text(x, y0 + 18, s.replace(" ?", ""), F[11], FADED)
        if s.endswith("?"):
            c.q(x + c.d.textlength(s[:-2], font=F[11]) + 1, y0 + 8)
    y = y0 + 44
    for i, m in enumerate(rows):
        if y > y1 - 10:
            break
        lt = tags and m[5]
        if lt:
            c.d.rectangle((x0 + 2, y - 17, x1 - 14, y + 8), fill=BAND)
        if i == chosen:
            c.d.rectangle((x0 + 2, y - 17, x1 - 14, y + 8), fill=(226, 204, 160))
        c.text(606, y, m[0], F[13])
        seals(c, 664, y - 5, m[1], r=5, seed=i)
        c.text(690, y, m[2], F[13])
        c.text(748, y, m[3], F[13])
        c.text(818, y, m[4], F[13])
        if lt:
            laurel(c, x1 - 18, y, m[5], FB[12] if len(m[5]) < 14 else F[11])
        if i == chosen:
            ls = wrap(c, line, PI[14], x1 - x0 - 40)
            for j, ln in enumerate(ls):
                c.text(620, y + 22 + j * 18, ln, PI[14], INK)
            y += 18 * len(ls) + 6
        c.d.line((x0 + 8, y + 8, x1 - 16, y + 8), fill=(225, 205, 168))
        y += step


# ---------------------------------------------------------------- F2 laurels
LAURELS_M = [("unbroken", "won without falling ?"), ("top of the board", "most killing blows in the match ?"),
             ("carried home", "most flags captured in the match ?"), ("held the line", "most flags returned ?")]
LAURELS_F = [("10", "ten running", True), ("C", "100 matches", False), ("E", "Exalted", False),
             ("III", "three flags", True), ("0", "no deaths", True)]


def f2_faint():
    c = Canvas("F2a  Laurels on a battleground's spread, the unearned shown faintly",
               ["Two tiers only. A match laurel: the Campaigns page's raised tag (gilt diamond, small capitals) on the match row, with the row's gilt band. A field laurel: a gilt seal on",
                "a shelf on the left page; unearned ones a faint ring (something to chase). Replaces: Bests (the shelf states them as deeds). Costs: one 70 px shelf. Named 'laurels': 'honour' is the game's Honor.", CAP3])
    c.heading(296, 126, "Warsong Gulch", "41 MATCHES · WON 24 · 58%")
    y = c.rows(106, 486, 170, [("Won / lost ?", "24 / 15"), ("Killing blows ?", "290"), ("Deaths ?", "176"),
                               ("Flags captured ?", "19"), ("Flags returned ?", "31")], step=22, f=F[14])
    c.sub(106, 486, y + 8, "Laurels")
    for i, (g, lab, e) in enumerate(LAURELS_F):
        seal(c, 136 + i * 78 + (i % 2) * 3, y + 48 + (i % 3) - 1, g, lab, e)
    y = r1_block(c, y + 96)
    c.heading(801, 126, "The Matches")
    match_sheet_rows(c, (596, 156, 1006, 640), tags=True)
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("r3_F2a_laurels_faint")


def f2_earned():
    c = Canvas("F2b  Laurels, earned only: on the cards and the spread",
               ["Only what was earned shows: a field's diamonds on its card (count of field laurels), the shelf on its spread lists only earned seals. Nothing faint, so nothing",
                "reads as a lost feature when a list is short. One match: usually no laurel at all, and the shelf is not drawn (the space goes to the figures). 500 matches: the shelf caps at 5, best first.", CAP3])
    c.heading(296, 130, "The Record", "THE BATTLES OF LETHALITY · SINCE DEC 3")
    y = record_left(c)
    c.sub(106, 486, y + 10, "Laurels")
    for i, (g, lab) in enumerate([("10", "ten won running"), ("III", "three flags"), ("0", "unbroken"), ("AV", "every tower")]):
        seal(c, 140 + i * 96 + (i % 2) * 4, y + 48 + (i % 2), g, lab)
    c.heading(801, 130, "The Fields")
    cards(c, "S2", laurels=(3, 1, 0, 2))
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("r3_F2b_laurels_earned")


# ---------------------------------------------------------------- F3 form and rivals
def f3():
    c = Canvas("F3  Form and rivals: seals for form, old acquaintances, matches of note",
               ["Left (first spread): form as seals replaces the win percentage; 'Old acquaintances' (enemies met most, your record in matches against them, grudges marked) and",
                "'Matches of note' replace the plain Bests. Costs: none extra (swaps). 1 match: one seal; acquaintances need 3 meetings. Names need check 9 (name format). Right: S2 cards.", CAP3])
    c.heading(296, 116, "The Record", "THE BATTLES OF LETHALITY · SINCE DEC 3")
    c.text(106, 160, "Of late", PI[15], FADED)
    end = seals(c, 176, 155, "WLWWLWWWLWWLWWW", r=6, step=14, seed=7)
    c.q(end + 4, 146)
    c.text(486, 160, "64 won · 46 lost", F[13], FADED, "rs")
    c.sub(106, 486, 196, "Old acquaintances")
    acq = [("Bluey", "rogue", "met in 14 matches · you won 9", True), ("Thornak", "warrior", "met in 11 · you won 4", False),
           ("Seraphine", "priest", "met in 9 · you won 7", False), ("Gruul'tak", "hunter", "met in 8 · you won 2", True)]
    y = 224
    for n, cl, s, g in acq:
        c.d.rectangle((106, y - 14, 122, y + 2), fill=(150, 60, 40))
        c.text(130, y, n, FB[14], RUBRIC if g else INK)
        c.text(130 + c.d.textlength(n, font=FB[14]) + 6, y, cl + (" · grudge" if g else ""), PI[13], RUBRIC if g else FADED)
        c.text(486, y, s, F[13], INK, "rs")
        c.q(488, y - 12)
        y += 26
    c.sub(106, 486, y + 10, "Matches of note")
    notes = [("The longest", "Dec 3, Warsong: twenty-four minutes, lost"), ("The closest ?", "Dec 7, Arathi: 1,980 to 2,000"),
             ("The best day", "Dec 9: four won of five"), ("The bloodiest ?", "Dec 8, Warsong: twelve blows, none fell")]
    y += 38
    for a, b in notes:
        unk = a.endswith("?")
        a = a.replace(" ?", "")
        c.text(106, y, a, FB[13], INK)
        if unk:
            c.q(106 + c.d.textlength(a, font=FB[13]) + 2, y - 12)
        c.text(220, y, b, PI[14], INK)
        y += 24
    c.note(106, y + 14, "each opens its battleground's spread on that match")
    c.heading(801, 130, "The Fields")
    cards(c, "S2")
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("r3_F3_form_rivals")


# ---------------------------------------------------------------- G1 reconciled
G1_TOP = ["Together", "Members", "Matches"]
G1_FIELDS = ["All", "Warsong", "Arathi", "Darkspear", "Alterac"]


def g1_frame(c, chosen, field="All", members_off=False):
    c.d.rectangle((96, 172, 500, 640), fill=SHEET, outline=BOXL)
    itabs(c, 100, 172, G1_TOP, chosen, off=("Members",) if members_off else ())
    c.d.rectangle((598, 172, 1004, 640), fill=SHEET, outline=BOXL)
    itabs(c, 604, 172, G1_FIELDS, field, off=("Darkspear",))


def g1_together():
    c = Canvas("G1  Nested framed tabs, reconciled with the data note (section 7): Together",
               ["Left sheet's tabs choose the view, for both pages: Together (A, C, H left; B right), Members (G left; E right, needs sync), Matches (D). The right sheet's tabs filter",
                "by battleground (F as a filter, not four pages). Same two rows of index tabs as round 2's G1; names now the data note's. Before sync: Together and Matches only have data.", CAP3])
    c.heading(296, 116, "The Guild's Battles", "AS IT REACHED LETHALITY")
    g1_frame(c, "Together")
    y = c.rows(112, 484, 204, [("Matches with a guildmate ?", "38"), ("Won together ?", "26  (68%)"),
                               ("Won without them ?", "38 of 72  (53%)")], step=24, f=F[14])
    c.sub(112, 484, y + 6, "Group records")
    y = c.rows(112, 484, y + 32, [("Most guildmates in a match ?", "5 · Dec 9"), ("Fastest guild win ?", "8m · WSG"),
                                  ("Longest run together ?", "6 won")], step=24, f=F[14])
    c.sub(112, 484, y + 6, "Guild bests (shared matches)")
    c.rows(112, 484, y + 32, [("Most killing blows ?", "Dabonk, 19"), ("Most healing ?", "Marrow, 58k"),
                              ("Most flags ?", "Dabonk, 3")], step=24, f=F[14])
    c.heading(801, 116, "Fought Beside You")
    for x, s in ((870, "TOGETHER"), (930, "WON"), (990, "LAST")):
        c.text(x, 196, s, F[11], FADED, "rs")
    guild_rows(c, 598, 1004, 224, [(g[0], g[5], g[5] * 2 // 3, "Dec %d" % (9 - i % 7)) for i, g in enumerate(GUILD[1:])],
               [(870, "rs"), (930, "rs"), (990, "rs")], step=34, you=False, ymax=600)
    scrollbar(c, 992, 180, 632)
    c.text(801, 656, "choosing a name opens their figures in those matches", F[11], FADED, "mm")
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r3_G1_together")


def g1_members():
    c = Canvas("G1  Members (needs guild sync), Warsong chosen on the right",
               ["Members: guild totals for the chosen field on the left (G, fixed size); each member's record on the right (E, filtered = F), you pinned, the sheet scrolls past 10.",
                "Built for ~30 with data (Joe's guild: 29); with sync only members on 3.9 with sharing on appear. Before sync: the tab sits faded with one waiting line (or hidden: open question).", CAP3])
    c.heading(296, 116, "The Guild's Battles", "AS IT REACHED LETHALITY · 10 OF 29 HAVE SHARED")
    g1_frame(c, "Members", "Warsong")
    c.rows(112, 484, 210, [("Matches ?", "214"), ("Won / lost ?", "121 / 88"), ("Killing blows ?", "1,604"),
                           ("Flags captured ?", "77"), ("Members who fought here", "10")], step=26, f=F[14])
    c.note(112, 380, "a match three of you shared counts once only with a match ID (?)")
    c.heading(801, 116, "Warsong Gulch")
    for x, s in ((840, "MATCHES"), (890, "WON"), (940, "KB"), (990, "FLAGS")):
        c.text(x, 196, s, F[11], FADED, "rs")
    guild_rows(c, 598, 1004, 224, [(g[0], g[1] // 3, "%d%%" % g[2], g[3] // 3, g[4]) for g in GUILD],
               [(840, "rs"), (890, "rs"), (940, "rs"), (990, "rs")], step=34, ymax=620)
    scrollbar(c, 992, 180, 632)
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r3_G1_members")


# ---------------------------------------------------------------- F4 war band
PWB = ("Thirty-eight times has Lethality ridden out with the guild, and twenty-six times come home the victor. "
       "Beside Dabonk the field is kind: sixty-eight won in a hundred, and forty-one without.")


def f4():
    c = Canvas("F4  The guild as a war band (G1, Together)",
               ["Together opens on sentences and laurels, not a table head: the paragraph, a best pairing, who carried most. The per-guildmate table stays, a tab behind ('Roll').",
                "Day one: works (own scoreboards + roster). One shared match: 'Lethality has fought beside Dabonk once, and won.' 200 guildmates: sentences name only the top few.", CAP3])
    c.heading(296, 116, "The War Band", "AS IT REACHED LETHALITY")
    c.d.rectangle((96, 172, 500, 640), fill=SHEET, outline=BOXL)
    itabs(c, 100, 172, G1_TOP, "Together")
    y = prose(c, 110, 486, 206, PWB, size=14, lead=19)
    y += 4
    for lab, s, g in [("best pairing ?", "Dabonk and Marrow: nine won of eleven", "II"),
                      ("carried most ?", "Dabonk, nineteen flags home beside you", "F"),
                      ("the full band ?", "five of you, Dec 9: won in eight minutes", "V")]:
        seal(c, 132, y + 16, g, "", True, r=13)
        unk = lab.endswith("?")
        c.text(156, y + 10, lab.replace(" ?", "").upper(), F[11], FADED)
        c.q(156 + c.d.textlength(lab[:-2].upper(), font=F[11]) + 2, y)
        c.text(156, y + 30, s, PI[14], INK)
        y += 52
    c.heading(801, 116, "Fought Beside You")
    c.d.rectangle((598, 172, 1004, 640), fill=SHEET, outline=BOXL)
    itabs(c, 604, 172, ["Pairings", "Roll"], "Pairings")
    y = 214
    for n, s, t in [("Dabonk", "68 won in 100 beside you · 31 matches", "carried home"),
                    ("Marrow", "70 in 100 · 12 matches", "held the line"),
                    ("Plains Stomper", "52 in 100 · 9 matches", ""),
                    ("Kethra", "49 in 100 · 6 matches", ""),
                    ("Oskin", "33 in 100 · 3 matches", "")]:
        c.d.rectangle((610, y - 14, 628, y + 4), fill=(150, 60, 40))
        c.text(636, y, n, FB[14])
        if t:
            laurel(c, 990, y, t, F[11])
        c.text(636, y + 20, s, PI[13], FADED)
        c.q(636 + c.d.textlength(s, font=PI[13]) + 2, y + 8)
        y += 50
    c.note(612, 600, "'Roll' (behind): round 2's table, every guildmate, sortable")
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("r3_F4_war_band")


# ---------------------------------------------------------------- F5 epithets
EPI = ["the Flagbearer", "the Steadfast", None, "Warden of the Pass"]


def f5():
    c = Canvas("F5  Claude's idea: a field name you earn (an epithet), on the cards and the spread's heading",
               ["One short title per battleground, earned from your own figures there and changing rarely: three tiers by matches (a Recruit, a Veteran, a Warden) shaped by what you",
                "do most (flags captured: Flagbearer; returned: the Steadfast; healing: the Mender). One line, no new boxes. 1 match: 'a Recruit'. 500: the top tier, kept. Never fought: none.", CAP3])
    c.heading(296, 112, "Warsong Gulch")
    c.text(296, 140, "Lethality the Flagbearer", PI[16], RUBRIC, "ms")
    c.text(296, 160, "nineteen flags brought home · a Veteran of 41 matches", F[12], FADED, "ms")
    c.d.line((206, 172, 386, 172), fill=(200, 176, 136))
    y = c.rows(106, 486, 204, [("Won / lost ?", "24 / 15"), ("Killing blows ?", "290"), ("Flags captured ?", "19"),
                               ("Flags returned ?", "31"), ("Time dead", "12%")], step=23, f=F[14])
    c.sub(106, 486, y + 8, "The next name")
    c.text(106, y + 36, "a Warden of the Gulch at a hundred matches; 59 to go", PI[14], FADED)
    r1_block(c, y + 50)
    c.heading(801, 130, "The Fields")
    cards(c, "S2", epithets=EPI)
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("r3_F5_epithets")


# ---------------------------------------------------------------- recommended combination
def combo_first():
    c = Canvas("Recommended: the first spread (F1 + F2b + F3)",
               ["Left: the chronicler's paragraph, form as seals, old acquaintances, matches of note (no plain Bests), earned laurels. Right: S2 cards (form seals), the thin standing",
                "bar, a diamond per field laurel. Fun from story and marks, not more boxes: every element replaces one from round 2.", CAP3])
    c.heading(296, 112, "The Record")
    y = prose(c, 96, 492, 146, P1B, size=14, lead=19)
    c.text(106, y + 11, "Of late", PI[13], FADED)
    seals(c, 164, y + 6, "WLWWLWWWLWWLWWW", r=5, step=13, seed=7)
    c.text(486, y + 11, "64 won · 46 lost", F[13], FADED, "rs")
    c.q(488, y)
    y += 30
    c.sub(106, 486, y + 6, "Old acquaintances")
    y += 30
    for n, cl, s, g in [("Bluey", "rogue", "14 matches · won 9", True), ("Thornak", "warrior", "11 · won 4", False),
                        ("Seraphine", "priest", "9 · won 7", False)]:
        c.text(110, y, n, FB[13], RUBRIC if g else INK)
        c.text(110 + c.d.textlength(n, font=FB[13]) + 6, y, cl + (" · grudge" if g else ""), PI[13], RUBRIC if g else FADED)
        c.text(486, y, s, F[13], INK, "rs")
        y += 21
    c.sub(106, 486, y + 8, "Matches of note")
    y += 32
    for a, b in [("Longest", "Dec 3, Warsong: twenty-four minutes"), ("Best day", "Dec 9: four won of five"),
                 ("Bloodiest", "Dec 8, Warsong: twelve blows, none fell")]:
        c.text(110, y, a, FB[13])
        c.text(200, y, b, PI[13])
        y += 21
    c.sub(106, 486, y + 8, "Laurels")
    for i, (g, lab) in enumerate([("10", "ten won running"), ("III", "three flags"), ("0", "unbroken")]):
        seal(c, 136 + i * 110 + (i % 2) * 4, y + 40 + (i % 2), g, lab, r=14)
    c.heading(801, 130, "The Fields")
    cards(c, "S2", laurels=(3, 1, 0, 2))
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("r3_combo_first_spread")


def combo_bg(one=False):
    tag = "one match" if one else "41 matches"
    c = Canvas("Recommended: a battleground, %s (F1 + F2b)" % tag,
               ["Left: paragraph, the field's figures (smaller), earned laurels, R1. Right: the match sheet with form seals for results, laurels as raised tags on their rows,",
                ("the chosen row's written line. " if not one else "One match: one sentence, one row, no shelf, R1 says 'an estimate after 3 matches'. ") + "Matches of note stay on spread 1.", CAP3])
    c.heading(296, 112, "Warsong Gulch")
    if one:
        y = prose(c, 96, 492, 146, "Lethality has entered the Gulch but once, and won: three flags to one, in fourteen minutes.", size=14, lead=19)
        y = c.rows(106, 486, y + 10, [("Won / lost ?", "1 / 0"), ("Killing blows ?", "9"), ("Flags captured ?", "2"),
                                       ("Flags returned ?", "1")], step=21, f=F[14])
        c.sub(106, 486, y + 10, "Silverwing Sentinels")
        c.text(106, y + 34, "Friendly", FB[14], RUBRIC)
        c.text(486, y + 34, "1,250 / 6,000", F[13], FADED, "rs")
        rep_bar(c, 106, 486, y + 41, 0.21, 8)
        c.text(106, y + 66, "an estimate after 3 matches", F[13], FADED)
        rows = M3[:1]
    else:
        y = prose(c, 96, 492, 146, P2A, size=14, lead=19)
        y = c.rows(106, 486, y + 10, [("Won / lost ?", "24 / 15"), ("Killing blows ?", "290"), ("Deaths ?", "176"),
                                       ("Flags captured ?", "19"), ("Flags returned ?", "31")], step=21, f=F[14])
        c.sub(106, 486, y + 8, "Laurels")
        for i, (g, lab) in enumerate([("10", "ten won running"), ("III", "three flags"), ("0", "unbroken")]):
            seal(c, 136 + i * 110 + (i % 2) * 4, y + 40 + (i % 2), g, lab, r=14)
        r1_block(c, y + 84)
        rows = M3
    c.heading(801, 126, "The Matches")
    match_sheet_rows(c, (596, 156, 1006, 640), chosen=0, tags=True, rows=rows)
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("r3_combo_battleground" + ("_one_match" if one else ""))


def contact3(groups, per=4):
    tw = 300
    th = round(tw * (H + CAP) / W)
    lab = 26
    sheet = Image.new("RGB", (per * (tw + 10) + 10, len(groups) * (th + lab + 12) + 50), (28, 28, 30))
    d = ImageDraw.Draw(sheet)
    d.text((10, 10), "PLACEHOLDER  ·  Battlegrounds tab, round 3 (locked: 1B, 2A + R1, G1; this round: summaries and fun)",
           font=FB[16], fill=(240, 200, 90))
    y = 44
    for name, paths in groups:
        d.text((10, y), name, font=FB[14], fill=(230, 230, 230))
        for i, p in enumerate(paths):
            im = Image.open(p)
            im.thumbnail((tw, th))
            sheet.paste(im, (10 + i * (tw + 10), y + lab - 6))
        y += th + lab + 12
    p = os.path.join(OUT, "r3_contact_sheet.png")
    sheet.save(p)
    return p


def main3():
    sm = [s1_summary(m) for m in ("S1", "S2", "S3")]
    f1 = [f1_first(), f1_bg()]
    f2 = [f2_faint(), f2_earned()]
    f3_ = [f3()]
    gd = [g1_together(), g1_members(), f4()]
    f5_ = [f5()]
    cb = [combo_first(), combo_bg(), combo_bg(one=True)]
    cs = contact3([("1B with every battleground: summaries S1 figures, S2 form, S3 standing", sm),
                   ("F1 the chronicler (first spread, a battleground)  ·  F2 laurels (faint unearned, earned only)", f1 + f2),
                   ("F3 form and rivals  ·  G1 reconciled (Together, Members)  ·  F4 war band", f3_ + gd),
                   ("F5 epithets  ·  recommended combination: first spread, a battleground, one match", f5_ + cb)])
    for p in sm + f1 + f2 + f3_ + gd + f5_ + cb + [cs]:
        print(p)


if __name__ == "__main__":
    import sys
    main() if "--round" in sys.argv and "2" in sys.argv else main3()
