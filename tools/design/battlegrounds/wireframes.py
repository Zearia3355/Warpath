"""Grey-box placeholder wireframes for a Battlegrounds tab in the chronicle.

Light mocks for choosing a structure, not looks: flat pages, plain boxes,
labels in a system font. Geometry is the book's own, in render px on the
1092 x 748 design canvas (BookChrome.lua: A.book.page, spine, Book.SAFE,
A.tab, A.row; chronicle-ledger.md footer). A caption strip is added below.

    python tools/design/battlegrounds/wireframes.py

Writes PNGs to tools/out/design/battlegrounds/ (git-ignored).
Figures are placeholders from the backlog's stat list, not saved data.
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "tools", "out", "design", "battlegrounds")

W, H, CAP = 1092, 748, 92            # design canvas + caption strip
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


def font(size, bold=False):
    for name in (("arialbd.ttf" if bold else "arial.ttf"), "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


F = {s: font(s) for s in (11, 12, 13, 14, 16, 18)}
FB = {s: font(s, True) for s in (12, 14, 16, 18, 22, 28)}


class Canvas:
    def __init__(self, title, caption, tabs=None, chosen="Battles"):
        self.im = Image.new("RGB", (W, H + CAP), BG)
        self.d = ImageDraw.Draw(self.im)
        d = self.d
        d.rectangle(BOOK, fill=COVER)
        d.rectangle(PAGE, fill=PAPER)
        d.line((SPINE, PAGE[1], SPINE, PAGE[3]), fill=BOXL, width=2)
        self.tabs(tabs if tabs is not None else TABS_A, chosen)
        d.rectangle(PLATE, fill=(120, 110, 100), outline=(70, 60, 50))
        self.text(SPINE, 42, "Chronicle", FB[16], (240, 230, 200), "mm")
        # caption strip
        d.rectangle((0, H, W, H + CAP), fill=(34, 34, 36))
        self.text(14, H + 14, "PLACEHOLDER  ·  " + title, FB[18], (240, 200, 90), "lt")
        y = H + 40
        for line in caption:
            self.text(14, y, line, F[14], (220, 220, 220), "lt")
            y += 18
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
            self.text(x0, y, lab, f or F[16])
            vw = self.d.textlength(val, font=FB[16])
            lw = self.d.textlength(lab, font=f or F[16])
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
                self.text(x, y0 + 18, s, F[11], FADED, a)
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

    def note(self, x, y, s, fill=BAD):
        self.text(x, y, s, F[12], fill)

    def save(self, name):
        os.makedirs(OUT, exist_ok=True)
        p = os.path.join(OUT, name + ".png")
        self.im.save(p)
        return p


# The sixth tab, option A: "Battles" first right of the plate.
TABS_A = TABS5[:3] + [("Battles", 695, 805, "new"), ("Settings", 813, 923), ("Warpath", 931, 1041)]
BGS = ["Warsong Gulch", "Arathi Basin", "Alterac Valley"]
SPREADS_NOTE = "Spreads: 1 Contents | 2 Warsong Gulch | 3 Arathi Basin | 4 Alterac Valley | 5 The Guild"


# ---------------------------------------------------------------- spread 1
def s1_a():
    c = Canvas("1A  Contents page | Overall record",
               ["Joe's structure as stated: the left page is a table of contents, the right page the overall figures.",
                "Each contents row turns to its spread (click). Cost: three or four rows fill half a page; the figures beside them repeat the right page's."])
    c.heading(296, 130, "Contents", "THE BATTLES OF LETHALITY")
    y = 190
    for i, bg in enumerate(BGS):
        c.box((96, y, 490, y + 70), "")
        c.text(112, y + 30, bg, FB[18])
        c.text(112, y + 54, "41 matches · won 58% · last fought 3 days ago", F[13], FADED)
        c.text(476, y + 40, "page %d  >" % (i + 2), FB[14], RUBRIC, "rs")
        y += 86
    c.box((96, y, 490, y + 70), "")
    c.text(112, y + 30, "The Guild", FB[18])
    c.text(112, y + 54, "guildmates' battleground figures", F[13], FADED)
    c.text(476, y + 40, "page 5  >", FB[14], RUBRIC, "rs")
    c.note(96, y + 100, "rows are the click targets; Eye of the Storm etc. only if the client has them")
    c.heading(801, 130, "The Record")
    y = c.rows(610, 990, 190, [("Matches", "112"), ("Won", "64  (57%)"), ("Killing blows", "803"),
                               ("Deaths", "512"), ("Honourable kills", "4,210"), ("Time dead", "11%")])
    c.sub(610, 990, y + 16, "Bests")
    c.rows(610, 990, y + 50, [("Most killing blows", "23 · WSG"), ("Longest life", "6m 40s · AB"),
                              ("Fastest win", "7m 12s · WSG"), ("Least time dead", "0% · AV")])
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("s1_A_contents_page")


def s1_b():
    c = Canvas("1B  Overall record | Battlegrounds (contents as summary cards)",
               ["The contents list becomes the page's content: one framed card per battleground, with its own figures, turning to its spread.",
                "Left page is the overall record and bests. Favours: no half-page index with nothing in it. Cost: cards and the spreads repeat a few headline figures."])
    c.heading(296, 130, "The Record", "THE BATTLES OF LETHALITY · SINCE NOV 30")
    y = c.rows(106, 486, 190, [("Matches", "112"), ("Won", "64  (57%)"), ("Killing blows", "803"),
                               ("Deaths", "512"), ("Time dead", "11%")])
    c.sub(106, 486, y + 16, "Bests")
    y = c.rows(106, 486, y + 50, [("Most killing blows", "23 · WSG"), ("Longest life", "6m 40s · AB"),
                                  ("Fastest win", "7m 12s · WSG")])
    c.box((106, y + 4, 486, 640), "won by faction / by month?", "optional strip, bar chart like the Ledger", cross=True)
    c.heading(801, 130, "The Fields")
    y = 170
    for i, bg in enumerate(BGS):
        c.box((606, y, 996, y + 100), "")
        c.box((616, y + 10, 696, y + 90), "icon", fill=SHEET)
        c.text(710, y + 32, bg, FB[18])
        c.text(710, y + 56, "41 matches   won 58%   KB 290", F[14])
        c.text(710, y + 78, "best: 23 killing blows", F[13], FADED)
        c.text(986, y + 56, ">", FB[22], RUBRIC, "rs")
        y += 114
    c.box((606, y, 996, y + 60), "")
    c.text(710, y + 36, "The Guild  ·  7 guildmates fought", FB[16])
    c.text(986, y + 36, ">", FB[22], RUBRIC, "rs")
    c.note(606, y + 84, "a card is a click target; the arrows still turn spreads in order")
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("s1_B_record_and_cards")


def s1_c():
    c = Canvas("1C  Contents as a strip | Overall record across the spread",
               ["The contents shrink to a row of named markers under the heading (one per battleground and the guild), so both pages hold figures.",
                "Favours: room for win rate per battleground and per faction. Cost: the strip is a new control on the book; it must not look like toggles or buttons."])
    c.heading(296, 130, "The Record", "THE BATTLES OF LETHALITY")
    x = 96
    for s in BGS + ["The Guild"]:
        wdt = c.d.textlength(s, font=F[14]) + 24
        c.d.rectangle((x, 156, x + wdt, 180), outline=RUBRIC)
        c.text(x + wdt / 2, 168, s, F[14], RUBRIC, "mm")
        x += wdt + 8
    c.note(96, 200, "contents strip: underlined names, like a book's index line, turn to the spread")
    y = c.rows(106, 486, 236, [("Matches", "112"), ("Won", "64  (57%)"), ("Killing blows", "803"),
                               ("Deaths", "512"), ("Honourable kills", "4,210"), ("Time dead", "11%")])
    c.sub(106, 486, y + 16, "Bests")
    c.rows(106, 486, y + 50, [("Most killing blows", "23 · WSG"), ("Longest life", "6m 40s · AB"),
                              ("Fastest win", "7m 12s · WSG"), ("Least time dead", "0% · AV")])
    c.heading(801, 130, "Won and Lost")
    c.sub(610, 990, 190, "By battleground")
    y = 222
    for bg, w in zip(BGS, (0.58, 0.49, 0.66)):
        c.text(610, y, bg, F[14])
        c.d.rectangle((760, y - 11, 760 + 180 * w, y - 2), fill=RUBRIC)
        c.text(990, y, "%d%%" % (w * 100), FB[14], RUBRIC, "rs")
        y += 30
    c.sub(610, 990, y + 20, "As Alliance / as Horde")
    c.box((610, y + 36, 990, y + 110), "win rate by faction", "two bars, only if both played", cross=True)
    c.sub(610, 990, y + 150, "Lately")
    c.box((610, y + 166, 990, 640), "last 5 matches, one line each", "W/L · battleground · KB/D · length", cross=True)
    c.footer(right="Warsong Gulch", page="page 1 of 5")
    return c.save("s1_C_contents_strip")


# ---------------------------------------------------------------- per BG
MATCH_ROWS = [[(612, d, "ls"), (700, r, "ls"), (760, l, "ls"), (830, k, "ls"), (900, f, "ls"), (990, n, "rs")]
              for d, r, l, k, f, n in [
                  ("Nov 29", "Won", "14m", "9 / 3", "2 / 1", "Thrall"), ("Nov 29", "Lost", "22m", "4 / 7", "0 / 3", ""),
                  ("Nov 28", "Won", "9m", "12 / 2", "3 / 0", ""), ("Nov 27", "Won", "18m", "6 / 5", "1 / 2", "Jaina"),
                  ("Nov 27", "Lost", "25m", "3 / 9", "0 / 0", "Varok"), ("Nov 26", "Won", "11m", "8 / 1", "2 / 1", ""),
                  ("Nov 25", "Lost", "20m", "5 / 6", "1 / 1", ""), ("Nov 25", "Won", "16m", "7 / 4", "0 / 4", ""),
                  ("Nov 24", "Won", "13m", "10 / 2", "1 / 0", ""), ("Nov 23", "Lost", "24m", "2 / 8", "0 / 1", ""),
                  ("Nov 22", "Won", "12m", "6 / 3", "2 / 2", ""), ("Nov 22", "Lost", "19m", "4 / 5", "0 / 0", "")]]
MATCH_HEAD = [(612, "DATE", "ls"), (700, "RESULT", "ls"), (760, "LENGTH", "ls"), (830, "KB / D", "ls"),
              (900, "FLAGS", "ls"), (990, "NEMESIS", "rs")]
DIFF = "AB: bases assaulted / defended, most held at once.  AV: towers and graveyards assaulted / defended, captains slain."


def bg_a():
    c = Canvas("2A  Figures | Recent matches   (Warsong Gulch)",
               ["Ledger-like. Left: totals, the battleground's own figures, bests. Right: recent matches in one framed scrolling list (hover a row for its details).",
                "Favours: everything on one spread, nothing new to learn. Cost: no room for a map or replay; a match's details live only in a tooltip.",
                DIFF])
    c.heading(296, 130, "Warsong Gulch", "41 MATCHES · WON 24 · 58%")
    y = c.rows(106, 486, 190, [("Matches", "41"), ("Won / lost", "24 / 17"), ("Killing blows", "290"),
                               ("Deaths", "176"), ("Time dead", "12%")])
    c.sub(106, 486, y + 14, "The flags")
    y = c.rows(106, 486, y + 46, [("Flags captured", "19"), ("Flags returned", "31"), ("Carriers slain", "?")])
    c.note(106, y - 6, "per-battleground block: the part that differs (see caption)")
    c.sub(106, 486, y + 20, "Bests")
    c.rows(106, 486, y + 52, [("Most killing blows", "23"), ("Fastest win", "7m 12s"), ("Longest life", "5m 02s")])
    c.heading(801, 130, "The Matches")
    c.sheet((598, 160, 1004, 640), MATCH_HEAD, MATCH_ROWS)
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("bg_A_figures_and_matches")


def bg_b():
    c = Canvas("2B  Map and figures | Bests and matches   (Warsong Gulch)",
               ["Map-led. Left: the battleground map (replay of a chosen match: your path only, no pins, no areas - both declined) over a strip of totals.",
                "Right: bests and the framed match list; picking a row plays it on the left. Cost: the map takes half a spread; replay data is kept for a few matches only.",
                DIFF])
    c.heading(296, 130, "Warsong Gulch", "41 MATCHES · WON 24 · 58%")
    c.box((106, 156, 486, 470), "battleground map", "replay of the chosen match (last few kept); play / pause", cross=True)
    c.d.rectangle((106, 480, 486, 520), outline=BOXL)
    for i, (k, v) in enumerate([("matches", "41"), ("won", "58%"), ("KB", "290"), ("deaths", "176"), ("caps", "19")]):
        c.text(106 + 38 + i * 76, 500, v, FB[16], RUBRIC, "mm")
        c.text(106 + 38 + i * 76, 515, k, F[11], FADED, "mm")
    c.note(106, 546, "figures as one strip: short labels, no leaders")
    c.box((106, 560, 486, 640), "this match: result, length, KB/D, nemesis, grudges met", fill=SHEET)
    c.heading(801, 130, "Bests and Matches")
    c.rows(610, 990, 178, [("Most killing blows", "23"), ("Fastest win", "7m 12s"), ("Flags in a match", "3")], step=24)
    c.sheet((598, 262, 1004, 640), MATCH_HEAD, MATCH_ROWS, note="picked row (highlight) plays on the map")
    c.d.rectangle((600, 302 + 24 * 0 - 14, 990, 302 + 24 * 0 + 6), outline=RUBRIC)
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("bg_B_map_and_matches")


def bg_c():
    c = Canvas("2C  Matches | The chosen match   (Warsong Gulch)",
               ["Match-led. Left: the totals as a short header, then the match list filling the page. Right: the chosen match in full (the backlog's 'page per match',",
                "folded into the spread): result, length, KB/D, nemesis, grudges met, flags, with the replay map if kept. Cost: totals and bests get squeezed.", DIFF])
    c.heading(296, 130, "Warsong Gulch", "41 MATCHES · WON 24 · 58% · KB 290 · BEST 23")
    head = [(x - 506, s, a) for x, s, a in MATCH_HEAD[:5]]
    rows = [[(x - 506, s, a) for x, s, a in r[:5]] for r in MATCH_ROWS]
    c.sheet((92, 160, 498, 640), head, rows, note="every match kept; picked row shown right")
    c.d.rectangle((94, 202 + 24 - 14, 484, 202 + 24 + 6), outline=RUBRIC)
    c.heading(801, 130, "Nov 29, won", "MATCH 41 OF 41 · 14 MIN")
    y = c.rows(610, 990, 186, [("Killing blows", "9"), ("Deaths", "3"), ("Flags captured / returned", "2 / 1"),
                               ("Time dead", "8%"), ("Nemesis", "Thrall (3)"), ("Grudges met", "Jaina")], step=24)
    c.box((610, y + 4, 990, 600), "replay map (only for the last few matches)", "or the scoreboard line if no replay", cross=True)
    c.box((610, 608, 990, 640), "Bests: most KB 23 · fastest win 7m 12s", fill=SHEET, f=F[13])
    c.footer(left="Contents", right="Arathi Basin", page="page 2 of 5")
    return c.save("bg_C_matches_and_match")


# ---------------------------------------------------------------- guild
GROWS = [("Lethality (you)", "112", "57%", "803", "4"), ("Dabonk", "88", "61%", "512", "6"),
         ("Plains Stomper", "60", "52%", "410", "3"), ("Kethra", "41", "49%", "122", "2"),
         ("Marrow", "30", "70%", "201", "5"), ("Oskin", "12", "33%", "44", "1"), ("Velde", "9", "44%", "20", "1")]


def guild_a():
    c = Canvas("3A  Guildmates table | Together",
               ["Like the Ledger's Guild spread. Left: one row per guildmate (you marked), matches, win rate, killing blows. Right: the guild per battleground and wins together.",
                "Favours: matches the approved Guild's War. Cost: needs a new 'match' event in the guild log and messages getting out of battlegrounds (both unbuilt)."])
    c.heading(296, 130, "The Guild's Battles", "AS IT REACHED LETHALITY")
    head = [(130, "GUILDMATE", "ls"), (330, "MATCHES", "rs"), (390, "WON", "rs"), (450, "KB", "rs"), (486, "BEST", "rs")]
    rows = [[(100, "[c]", "ls"), (130, n, "ls"), (330, m, "rs"), (390, w, "rs"), (450, k, "rs"), (486, b, "rs")]
            for n, m, w, k, b in GROWS]
    c.sheet((92, 160, 500, 640), head, rows, step=40)
    c.heading(801, 130, "Fought Together")
    c.rows(610, 990, 186, [("Matches with a guildmate", "38"), ("Won together", "26  (68%)"), ("Most often beside you", "Dabonk")])
    c.sub(610, 990, 290, "By battleground")
    y = 322
    for bg, w in zip(BGS, (0.62, 0.51, 0.70)):
        c.text(610, y, bg, F[14])
        c.d.rectangle((760, y - 11, 760 + 180 * w, y - 2), fill=RUBRIC)
        c.text(990, y, "%d%%" % (w * 100), FB[14], RUBRIC, "rs")
        y += 30
    c.box((610, 430, 990, 600), "guild bests: most KB in a match, fastest win, most flags", "name · figure · battleground", cross=True)
    c.text(801, 628, "Only what reached Lethality is written here.", F[13], FADED, "ms")
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("guild_A_table_and_together")


def guild_b():
    c = Canvas("3B  Standings per battleground",
               ["One short standing per battleground (top few guildmates by a figure that suits it: KB in AV, flags in WSG, bases in AB), you always listed.",
                "Favours: comparisons that mean something per field. Cost: a guildmate list split three ways; the full list needs its own sheet or tooltip."])
    c.heading(296, 130, "The Guild's Battles", "AS IT REACHED LETHALITY")
    y = 170
    for bg, fig in (("Warsong Gulch", "flags captured"), ("Arathi Basin", "bases assaulted")):
        c.sub(106, 486, y + 16, bg + "  ·  " + fig)
        c.sheet((106, y + 28, 486, y + 220), None, [[(124, "%d. %s" % (i + 1, n), "ls"), (470, v, "rs")]
                                                   for i, (n, v) in enumerate([("Dabonk", "31"), ("Lethality (you)", "19"), ("Marrow", "12"), ("Kethra", "4")])],
                note="")
        y += 240
    c.heading(801, 130, "Standings")
    c.sub(610, 990, 186, "Alterac Valley  ·  killing blows")
    c.sheet((610, 198, 990, 390), None, [[(628, "%d. %s" % (i + 1, n), "ls"), (974, v, "rs")]
                                        for i, (n, v) in enumerate([("Plains Stomper", "210"), ("Lethality (you)", "180"), ("Oskin", "44")])], note="")
    c.sub(610, 990, 430, "Fought together")
    c.box((610, 446, 990, 640), "matches with a guildmate, won together", "as 3A's right page, shorter", cross=True)
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("guild_B_standings")


def guild_empty():
    c = Canvas("3   Guild spread, empty states",
               ["Left: sharing is off (one line and where to switch it on; no button that looks like a toggle). Right: sharing on, nothing received yet.",
                "Same page frame as the full spread, so turning to it never jumps. The chronicler line explains; no blank tables."])
    c.heading(296, 130, "The Guild's Battles", "SHARING IS OFF")
    c.box((106, 200, 486, 420), "faint empty sheet (column heads only)", fill=SHEET)
    c.text(296, 470, "Lethality shares nothing with the guild,", F[16], FADED, "ms")
    c.text(296, 494, "so nothing of theirs is written here.", F[16], FADED, "ms")
    c.text(296, 540, "Settings > Sharing", FB[14], RUBRIC, "ms")
    c.note(106, 600, "a link to the Settings tab, in text, not a button")
    c.heading(801, 130, "The Guild's Battles", "NOTHING YET")
    c.box((610, 200, 990, 420), "faint empty sheet (column heads only)", fill=SHEET)
    c.text(801, 470, "No guildmate's battle has reached Lethality yet.", F[16], FADED, "ms")
    c.text(801, 494, "Guildmates need Warpath 3.9 or later.", F[16], FADED, "ms")
    c.note(610, 560, "also: 'your guild has no one else running Warpath'")
    c.note(610, 580, "and before any match of your own: the same frames on every spread")
    c.footer(left="Alterac Valley", page="page 5 of 5", toggle=False)
    return c.save("guild_empty_states")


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
    im = Image.new("RGB", (W, 4 * 150 + 60), BG)
    d = ImageDraw.Draw(im)
    d.text((14, 14), "PLACEHOLDER  ·  4  The tab strip with a sixth tab (widths estimated; measure in game)",
           font=FB[18], fill=(240, 200, 90))
    opts = [
        ("T-A  'Battles' first right of the plate (fits)", ["Campaigns", "Grudges", "Ledger"], ["Battles", "Settings", "Warpath"], "Battles"),
        ("T-B  'Battlegrounds' in full on the right (estimate: just over)", ["Campaigns", "Grudges", "Ledger"], ["Battlegrounds", "Settings", "Warpath"], "Battlegrounds"),
        ("T-C  Four on the left, beside the other war tabs (does not fit)", ["Campaigns", "Grudges", "Ledger", "Battles"], ["Settings", "Warpath"], "Battles"),
        ("T-D  Settings folded into Warpath; 'Battlegrounds' in full", ["Campaigns", "Grudges", "Ledger"], ["Battlegrounds", "Warpath"], "Battlegrounds"),
    ]
    for i, (title, L, R, new) in enumerate(opts):
        y = 60 + i * 150
        d.rectangle((20, y + 30, W - 20, y + 120), fill=COVER)
        d.rectangle((427, y + 14, 665, y + 66), fill=(120, 110, 100), outline=(70, 60, 50))
        d.text((SPINE, y + 40), "Chronicle", font=FB[16], fill=(240, 230, 200), anchor="mm")
        for span in (TAB_L, TAB_R):
            d.line((span[0], y + 112, span[1], y + 112), fill=(240, 200, 90), width=2)
        lt, lf, ltot = lay(L, TAB_L, True)
        rt, rf, rtot = lay(R, TAB_R, False)
        for (s, x0, x1), ok in [(t, lf) for t in lt] + [(t, rf) for t in rt]:
            col = (214, 168, 82) if s == new else (60, 50, 40)
            if not ok:
                col = BAD
            d.rectangle((x0, y + 48, x1, y + 76), fill=TABC, outline=col, width=3 if col != (60, 50, 40) else 1)
            d.text(((x0 + x1) / 2, y + 62), s, font=FB[12], fill=(240, 228, 200), anchor="mm")
        d.text((24, y + 8), title, font=FB[14], fill=(230, 230, 230))
        d.text((24, y + 128), "left %d / %d px %s   ·   right %d / %d px %s" % (
            ltot, TAB_L[1] - TAB_L[0], "fits" if lf else "OVER", rtot, TAB_R[1] - TAB_R[0], "fits" if rf else "OVER"),
            font=F[13], fill=(200, 200, 200) if lf and rf else (255, 120, 100))
    p = os.path.join(OUT, "tabs_sixth_tab.png")
    im.save(p)
    return p


# ---------------------------------------------------------------- contact
def contact(groups):
    tw = 364  # thumbnail width: three a row
    th = round(tw * (H + CAP) / W)
    rows = len(groups)
    lab = 30
    sheet = Image.new("RGB", (tw * 3 + 40, rows * (th + lab + 10) + 50), (28, 28, 30))
    d = ImageDraw.Draw(sheet)
    d.text((10, 10), "PLACEHOLDER  ·  Battlegrounds tab: every option (" + SPREADS_NOTE + ")", font=FB[16], fill=(240, 200, 90))
    y = 44
    for name, paths in groups:
        d.text((10, y), name, font=FB[14], fill=(230, 230, 230))
        for i, p in enumerate(paths):
            im = Image.open(p)
            im.thumbnail((tw, th * 2))
            sheet.paste(im, (10 + i * (tw + 10), y + lab - 8))
        y += th + lab + 10
    p = os.path.join(OUT, "contact_sheet.png")
    sheet.save(p)
    return p


def main():
    s1 = [s1_a(), s1_b(), s1_c()]
    bg = [bg_a(), bg_b(), bg_c()]
    gd = [guild_a(), guild_b(), guild_empty()]
    tb = tab_sheet()
    cs = contact([("Spread 1: contents and overall (1A, 1B, 1C)", s1),
                  ("Per-battleground spread, Warsong Gulch (2A, 2B, 2C)", bg),
                  ("Last spread: the guild (3A, 3B, empty states)", gd),
                  ("Tab strip with a sixth tab", [tb])])
    for p in s1 + bg + gd + [tb, cs]:
        print(p)


if __name__ == "__main__":
    main()
