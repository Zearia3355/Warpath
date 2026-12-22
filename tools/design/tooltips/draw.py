"""The tooltip standard's preview: today's and the proposed one, laid out as GameTooltip lays them, from real figures.

    python draw.py facts.json inventory.json who.json out_dir FRIZ.ttf border.png

The font and the border are the game's own, read from the installed client and never committed.
"""
import json
import re
import sys
import time
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ART = Path(__file__).resolve().parents[3] / "Art/book"
F, INV, OUT, FRIZ, BORDER = json.load(open(sys.argv[1], encoding="utf-8")), json.load(open(sys.argv[2], encoding="utf-8")), Path(sys.argv[3]), sys.argv[4], sys.argv[5]
S = 3                                   # px per UI unit while drawing
WHITE, GREY, LABEL, GOLD, GREEN = (255, 255, 255), (204, 204, 204), (161, 161, 161), (255, 209, 0), (26, 255, 26)
DEATH, FAINT = (255, 128, 102), (150, 150, 150)
CLASS = {"WARRIOR": (198, 155, 109), "PALADIN": (244, 140, 186), "HUNTER": (170, 211, 114), "ROGUE": (255, 244, 104), "PRIEST": (255, 255, 255),
         "SHAMAN": (0, 112, 221), "MAGE": (63, 199, 235), "WARLOCK": (135, 136, 238), "DRUID": (255, 124, 10)}
QUAL = {1: WHITE, 2: (30, 255, 0), 3: (0, 112, 221), 4: (163, 53, 238)}
EPIC = (178, 96, 255)
fonts = {}


def font(px):
    return fonts.setdefault(px, ImageFont.truetype(FRIZ, px * S))


def runs(t, col):
    """'|cffRRGGBBtext|r' or [(text, colour)] -> [(text, colour)]"""
    if isinstance(t, list):
        return t
    out, cur = [], col
    for m in re.finditer(r"\|c(?:ff|FF)([0-9a-fA-F]{6})|\|r|\|T.*?\|t ?|([^|]+)", t):
        if m.group(1):
            cur = tuple(int(m.group(1)[i:i + 2], 16) for i in (0, 2, 4))
        elif m.group(2):
            out.append((m.group(2), cur))
        elif m.group(0) == "|r":
            cur = col
    return out


def width(rs, px=12):
    return sum(font(px).getlength(t) for t, _ in rs) / S


def wrap(rs, px, w):
    toks = [(x, c) for t, c in rs for x in re.findall(r"\S+\s*|\s+", t)]
    lines, cur = [], []
    for x, c in toks:
        if cur and width(cur + [(x.rstrip(), c)], px) > w:
            lines.append(cur)
            cur = []
        cur.append((x, c))
    return lines + [cur]


class Card:
    """Rows: ('t', runs, px) text; ('f', left, right) two columns; ('b', left, share, right, colour) with a bar; ('r',) a hairline; ('g', h) air."""

    def __init__(self, head=(), tile=None, gold=True, room=250):
        self.rows, self.head, self.tile, self.gold, self.room = [], list(head), tile, gold, room

    def text(self, t, col=GREY, px=12, indent=0):
        for ln in wrap(runs(t, col), px, self.room - indent):
            self.rows.append(("t", ln, px, indent))
        return self

    def fig(self, a, b, col=WHITE, acol=LABEL):
        self.rows.append(("f", runs(a, acol), runs(b, col)))
        return self

    def bar(self, a, share, b, col=WHITE, acol=LABEL, fill=GOLD):
        self.rows.append(("b", runs(a, acol), share, runs(b, col), fill))
        return self

    def rule(self):
        self.rows.append(("r",))
        return self

    def hint(self, t):
        self.rows.append(("g", 9))
        return self.text(t, GREEN)

    def draw(self):
        BAR = 74
        ind = 42 if self.tile else 0
        w = max([ind + width(runs(t, c), px) for t, c, px in self.head] or [0])
        bl = max([width(r[1]) for r in self.rows if r[0] == "b"] or [0])
        br = max([width(r[3]) for r in self.rows if r[0] == "b"] or [0])
        for r in self.rows:
            w = max(w, r[3] + width(r[1], r[2]) if r[0] == "t" else width(r[1]) + 18 + width(r[2]) if r[0] == "f" else bl + 10 + BAR + 10 + br if r[0] == "b" else 0)
        hh = sum(px + 3 for _, _, px in self.head)
        if self.tile:
            hh = max(hh, 34)
        h = hh + sum({"t": lambda r: r[2] + 3, "f": lambda r: 15, "b": lambda r: 15, "r": lambda r: 11, "g": lambda r: r[1]}[r[0]](r) for r in self.rows)
        W, H = int(w + 20) + 1, int(h + 18)
        im = frame(W, H, self.gold)
        d = ImageDraw.Draw(im)
        y = 10

        def put(rs, x, yy, px=12, right=False):
            f, x = font(px), x * S
            if right:
                x -= width(rs, px) * S
            base = (yy + px * 0.86) * S
            for t, c in rs:
                d.text((x + S, base + S), t, font=f, fill=(0, 0, 0, 255), anchor="ls")
                d.text((x, base), t, font=f, fill=c + (255,), anchor="ls")
                x += f.getlength(t)
        if self.tile:
            im.alpha_composite(tile(self.tile), (10 * S, 10 * S))
        ty = y + (max(0, 34 - sum(px + 3 for _, _, px in self.head)) / 2 if self.tile else 0)
        for t, c, px in self.head:
            put(runs(t, c), 10 + ind, ty, px)
            ty += px + 3
        y += hh
        for r in self.rows:
            if r[0] == "t":
                put(r[1], 10 + r[3], y, r[2])
                y += r[2] + 3
            elif r[0] == "f":
                put(r[1], 10, y)
                put(r[2], W - 10, y, right=True)
                y += 15
            elif r[0] == "b":
                put(r[1], 10, y)
                x0, y0 = W - 10 - br - 10 - BAR, y + 3
                d.rectangle([x0 * S, y0 * S, (x0 + BAR) * S, (y0 + 7) * S], fill=(0, 0, 0, 160), outline=(110, 92, 50, 255), width=S)
                if r[2] > 0:
                    f1 = max(1, (BAR - 2) * r[2])
                    d.rectangle([(x0 + 1) * S, (y0 + 1) * S, (x0 + 1 + f1) * S, (y0 + 6) * S], fill=tuple(int(v * .82) for v in r[4]) + (255,))
                    d.rectangle([(x0 + 1) * S, (y0 + 1) * S, (x0 + 1 + f1) * S, (y0 + 2.4) * S], fill=r[4] + (255,))
                put(r[3], W - 10, y, right=True)
                y += 15
            elif r[0] == "r":
                d.rectangle([10 * S, (y + 4.5) * S, (W - 10) * S, (y + 5.5) * S], fill=(191, 154, 20, 255))
                y += 11
            else:
                y += r[1]
        return im


def frame(W, H, gold):
    """The game's tooltip box: UI-Tooltip-Border's eight pieces round a dark fill."""
    im = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle([3 * S, 3 * S, (W - 3) * S, (H - 3) * S], 2 * S, fill=(17, 17, 33, 238))
    b = Image.open(BORDER).convert("RGBA")
    tint = Image.new("RGBA", b.size, (255, 209, 0, 255) if gold else (255, 255, 255, 255))
    b = ImageChops.multiply(b, tint)
    E = 16
    p = [b.crop((i * 16, 0, i * 16 + 16, 16)) for i in range(8)]     # L R T B TL TR BL BR
    rs = lambda x, w, h: x.resize((int(w * S), int(h * S)), Image.LANCZOS)
    im.alpha_composite(rs(p[0], E, H - 2 * E), (0, E * S))
    im.alpha_composite(rs(p[1], E, H - 2 * E), ((W - E) * S, E * S))
    im.alpha_composite(rs(p[2].rotate(-90), W - 2 * E, E), (E * S, 0))
    im.alpha_composite(rs(p[3].rotate(-90), W - 2 * E, E), (E * S, (H - E) * S))
    for q, at in zip(p[4:], ((0, 0), (W - E, 0), (0, H - E), (W - E, H - E))):
        im.alpha_composite(rs(q, E, E), (at[0] * S, at[1] * S))
    return im


def tile(which):
    """The book's own emblem on a chip of its paper, gilt edged."""
    file, box, tint = which
    n = 34 * S
    t = Image.new("RGBA", (n, n), (120, 92, 34, 255))
    d = ImageDraw.Draw(t)
    d.rectangle([S, S, n - S - 1, n - S - 1], fill=(222, 186, 124, 255))
    e = Image.open(ART / (file + ".tga")).convert("RGBA").crop(box)
    bb = e.getbbox()
    e = e.crop(bb)
    if tint:
        e = ImageChops.multiply(e, Image.new("RGBA", e.size, tint + (255,)))
    e.thumbnail((n - 6 * S, n - 6 * S), Image.LANCZOS)
    t.alpha_composite(e, ((n - e.width) // 2, (n - e.height) // 2))
    d.rectangle([0, 0, n - 1, n - 1], outline=(232, 190, 74, 255), width=S)
    return t


def cell(k, n=128, across=8):
    return (k % across * n, k // across * n, k % across * n + n, k // across * n + n)


CREST = {"Alliance": ("faction", (256, 0, 384, 128), None), "Horde": ("faction", (384, 0, 512, 128), None)}
DUNGEON = lambda k: ("dungeon-cards", cell(k), None)
LAUREL = lambda k: ("laurels", cell(k), (66, 38, 12))
mins = lambda s: int(s / 60 + 0.5)          # as the addon rounds (U.Dur)
fine = lambda s: "%dh %02dm" % divmod(mins(s), 60) if mins(s) >= 60 else "%dm" % mins(s)
gold = lambda c: "%dg %ds" % (c // 10000, c % 10000 // 100)
day = lambda t: time.strftime("%b ", time.localtime(t)) + str(time.localtime(t).tm_mday)
clock = lambda t: str(time.localtime(t).tm_hour % 12 or 12) + time.strftime(":%M %p", time.localtime(t))
item = lambda s: re.search(r"\[(.*?)\]", s).group(1)
times = lambda n: {1: "once", 2: "twice"}.get(n, "%d times" % n)
who = lambda a: dict(zip(("name", "cls", "roll", "kind"), a.split(";")))


def now(page, pick):
    """Today's tooltip, line for line, from the inventory."""
    for h in INV[page]:
        if h["tip"] and pick("\n".join(x["l"] + "|" + (x["r"] or "") for x in h["tip"])):
            break
    else:
        raise SystemExit("no tooltip on " + page)
    c = Card(gold=h["gold"], room=300)
    for i, ln in enumerate(h["tip"]):
        col, px = tuple(int(v * 255) for v in ln["c"]), 14 if i == 0 else 12
        t = ln["l"]
        if "game's own item tooltip" in t:
            c.text("(the game's own item text)", FAINT)
        elif t.strip() == "" and ln["r"] is None:
            c.rows.append(("r",) if h["gold"] and "Fell" not in t and i < 5 and page not in ("dungeons", "dungeons history") else ("g", 12))
        elif ln["r"] is not None:
            c.fig(t, ln["r"], tuple(int(v * 255) for v in ln["c2"]), col)
        else:
            c.text(t, col, px)
    return c


cards = {}
# 1 person
m = F["mate"]
cards["person"] = ([now("Ledger 2", lambda s: "Bainekx" in s and "slew" not in s), now("Ledger 2", lambda s: "Bainekx" in s and "slew" in s),
                    now("dungeons", lambda s: s.startswith("Danika"))], [
    Card([("Bainekx Execute", CLASS["PALADIN"], 14), ("Level 60 Dwarf Paladin", WHITE, 12), ("<Absurdity>", GREY, 12)], CREST["Alliance"])
    .rule().fig("You slew them", "3 times", GOLD).fig("They slew you", "once", DEATH).fig("Last met", "Nov 26, Duskwood"),
    Card([("Danika Patrik", CLASS["DRUID"], 14), ("Level 60 Druid", WHITE, 12)], CREST["Horde"])
    .rule().fig("Runs together", str(m["total"]), GOLD).fig("Last run", day(m["last"]) + ", " + m["lastAt"])])
# 2 place
b = F["brs"]
boss = sorted(b["bosses"], key=lambda e: (-e[1], e[0]))
info = json.loads(b["info"])
felled = [n for n in info["bosses"] if n in dict(b["bosses"])]
left = [n for n in info["bosses"] if n not in felled]
c = Card([(("Blackrock Spire"), WHITE, 14), ("Blackrock Mountain", WHITE, 12), ("Levels 55 to 60", GREY, 12)], DUNGEON(15)).rule()
c.fig("Runs", str(b["runs"]), GOLD).fig("Time inside", fine(b["secs"])).fig("Average run", fine(b["csecs"] / b["cn"]))
for n, s, _ in sorted(b["fast"], key=lambda e: e[1]):
    c.fig("Fastest, " + n, fine(s))
c.fig("Last run", day(b["last"])).rule()
c.bar("Bosses", len(felled) / len(info["bosses"]), "%d of %d" % (len(felled), len(info["bosses"])))
c.fig("Still standing", ", ".join(left)).fig("Most slain", "%s, %s" % (boss[0][0], times(boss[0][1]))).hint("Click to open its page")
nohint = Card(c.head, c.tile)
nohint.rows = c.rows[:-2]                 # the Record's row opens nothing
cards["place"] = (now("dungeons", lambda s: s.startswith("Blackrock Spire|") and "Click" in s), [c, nohint])
# 3 outing
r = F["run"]
won = sorted([d for d in r["drops"] if d.get("me")], key=lambda d: -d["q"])
c = Card([("Scholomance", WHITE, 14), (day(r["t"]) + ", " + clock(r["t"]), WHITE, 12), ("Full clear", GREY, 12)], DUNGEON(18)).rule()
today = now("dungeons history", lambda s: s.startswith("Scholomance") and "14 bosses" in s)
c.fig("Time", "about 1h 12m", GOLD).fig("Bosses", str(r["bosses"]))
if r.get("deaths"):
    c.fig("Deaths", str(r["deaths"]), DEATH)
c.fig("Party", [x for i, p in enumerate(r["party"]) for x in ((p["name"], CLASS[p["class"]]), (", " if i < len(r["party"]) - 1 else "", GREY))])
c.fig("Feats", "%s and %d more" % (r["feats"][-1], len(r["feats"]) - 1)).rule().fig("You won", "%d drops" % len(won), WHITE, GOLD)
for d in won[:3]:
    c.fig(item(d["item"]), "%s %s" % (d["kind"], d["roll"]), GREY, QUAL[d["q"]])
c.text("and %d more" % (len(won) - 3), GREY).hint("Click to open the run")
cards["outing"] = (now("dungeons history", lambda s: s.startswith("Scholomance") and "14 bosses" in s), [c])
# 4 loot


def loot(d, note):
    al = [who(a) for a in d["all"]]
    need, greed, passed = ([a for a in al if a["kind"] == k] for k in ("need", "greed", "pass"))
    c = Card([(item(d["item"]), EPIC if d["q"] == 4 else QUAL[d["q"]], 14)]).text("(the game's own item text)", FAINT).rule()
    c.fig("Dropped by", d["boss"]).fig(*note).rule()
    rolled = need or greed
    rolled.sort(key=lambda a: -int(a["roll"] or 0))
    c.text("Need" if need else "Greed", GOLD)
    for a in rolled[:4]:
        w = a["name"] == d["winner"]
        c.bar([(a["name"], CLASS[a["cls"]])], int(a["roll"] or 0) / 100, a["roll"] + ("  Won" if w else ""), GOLD if w else WHITE, fill=GOLD if w else (150, 140, 120))
    rest = (["%d more" % (len(rolled) - 4)] if len(rolled) > 4 else []) + (["%d greeded" % len(greed)] if need and greed else []) + (["%d passed" % len(passed)] if passed else [])
    return c.text(", ".join(rest), GREY) if rest else c


cards["loot"] = (now("raid page", lambda s: "5760" in s and "Eclipse" in s) if any("5760" in x["l"] for h in INV["raid page"] for x in h["tip"]) else now("raid night", lambda s: "5760" in s),
                 [loot(F["star"], ("Hyjal Summit", "Dec 19")), loot(F["lock"], ("Hyjal Summit", "Dec 19"))])
# 5 figure
W = {k: v for k, v in json.load(open(OUT / "who.json", encoding="utf-8"))}
c = Card([("Time inside", WHITE, 14), ("Everyone's dungeon runs", GREY, 12)]).rule()
secs = [(n, CLASS[k], x) for n, k, x in W["secs"]]
tot = sum(x for _, _, x in secs)
c.fig("In all", fine(tot), GOLD)
for n, col, x in secs:
    c.bar([(n, col)], x / tot, "%s   %d%%" % (fine(x), round(100 * x / tot)))
n0 = Card(gold=True).text("Time inside", WHITE, 14)
for (n, col, x), k in zip(secs, W["now"]):
    n0.fig([(n, col)], k, WHITE)
h = Card([("7 PM \u2013 8 PM", WHITE, 14), ("Your busiest hour", GREY, 12)]).rule().fig("Slain", "6", GOLD).bar("Share of your kills", .18, "18%")
cards["figure"] = (n0, [c, h])
# 6 honour
c = Card([("Runaway", (0, 112, 221), 14), ("Rare laurel, Arathi Basin", WHITE, 12)], LAUREL(6)).rule().text("Won with the other side under half your score.", WHITE).rule()
c.fig("Earned", "4 times", GOLD).fig("Latest", "Dec 18")
c2 = Card([("Slayer I", WHITE, 14), ("Common laurel, the open world", WHITE, 12)], LAUREL(17)).rule().text("Kill enemy players in the world. Battlegrounds and dungeons don't count.", WHITE).rule()
c2.bar("Not earned yet", .34, "34 of 100")
cards["honour"] = (now("Ledger 1", lambda s: "Slayer" in s), [c, c2])
# 7 control
cards["control"] = (Card(gold=False).text("(nothing: a grey tab never answers)", FAINT), [
    Card([("Guild", (150, 150, 150), 14)]).text("Your guildmates' battles.", GREY).text("Turn on sharing with the guild in Settings.", DEATH),
    Card([("Sort by bosses", WHITE, 14)]).text("The most first. Click again to turn it round.", GREY)])

# the battleground tab's own: a base (its Tally row's figures) and a match (its stored record, Dec 18)
FIELD = ("fields", (0, 0, 128, 128), None)
WON = (30, 255, 0)
base = Card([("Farm", WHITE, 14), ("Arathi Basin", WHITE, 12)], FIELD).rule()
base.fig("Your time there", "57m", GOLD).bar("Share of your time", .44, "44%").bar("Won when held", .80, "80% of 5").rule()
base.fig("Taken by you", "once").fig("Saved by you", "never").fig("You fell here", "7 times", DEATH)
g = F["match"]
spot = max(g["place"].items(), key=lambda e: e[1]["secs"])
match = Card([("Arathi Basin", WHITE, 14), (day(g["at"]) + ", " + clock(g["at"]), WHITE, 12), ("Won, {:,} to {:,}".format(*g["score"]), WON, 12)], FIELD).rule()
match.fig("Honor", str(g["honor"]), GOLD).fig("Honor kills", str(g["hk"])).fig("Most time at", "%s, %s" % ({"FA": "Farm"}[spot[0]], fine(spot[1]["secs"])))
match.fig("You fell", "twice at the Farm, once on the road", DEATH).fig("Laurel", "Runaway", (0, 112, 221)).hint("Click to read the match")
cards["bg"] = (Card(gold=False).text("(nothing)", FAINT), [base, match])

if __name__ == "__main__":
    for k, (a, bs) in cards.items():
        a = a if isinstance(a, list) else [a]
        ims = [x.draw() for x in a + bs]
        for i, im in enumerate(ims):
            im = im.resize((im.width * 2 // 3, im.height * 2 // 3), Image.LANCZOS)
            im.save(OUT / ("%s-%s.png" % (k, "now%d" % (i + 1) if i < len(a) else i - len(a) + 1)))
        g = 60
        sheet = Image.new("RGB", (sum(i.width for i in ims) + g * (len(ims) + 1), max(i.height for i in ims) + 2 * g), (46, 58, 42))
        x = g
        for im in ims:
            sheet.paste(im, (x, g), im)
            x += im.width + g
        sheet.resize((sheet.width * 2 // 3, sheet.height * 2 // 3), Image.LANCZOS).save(OUT / ("sheet-%s.png" % k))
