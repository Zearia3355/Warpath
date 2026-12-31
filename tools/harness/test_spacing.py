#!/usr/bin/env python3
"""BookSpacing: the Chronicle's spacing rules, checked on every view.

Joe, 2026-12-16 ("The Reckoning" heading on the card above it, "show 22
quiet" running into "campaign 29 of 29", text too near the page's edge):
"Is there a UX ruleset we can develop to avoid this in the future and
correct existing spacing problems?" The rules are the visual language's
section 3a (docs/visual-language.md); this file checks the ones a render
can measure. BookSafe (test_warpath.py) already keeps everything inside the
pages' safe rects; this checks what sits next to what:

  S1 text on text      no two strings' ink overlaps; on one line separate
                       strings keep 4 px (runs of one sentence may abut, up
                       to 3 px of ink overhang, or a word space off: same
                       face and size, or a run with its space); across
                       lines their line boxes don't overlap; a drop cap sits
                       in its prose
  S2 text by a box     a string outside a card, sheet or printed frame keeps
                       12 px from its edge (the card's shadow is 3 px plus
                       its blur, and the game's faces sit up to 3 px off the
                       render's)
                       (16 px for a heading under a box: a new section)
  S3 text in a box     a string inside a box keeps 10 px from its edge
                       (rows a scrolling list cuts at its window are let be)
  S4 box by box        two boxes keep 8 px apart (the card gap)
  S5 the footer row    footer strings keep 16 px apart
  S6 art               art (an emblem, crest, ornament, icon, picture)
                       keeps 4 px from any string and doesn't overlap other art;
                       in the book: any region with bart = true, and the
                       game's POIIcons (map marks)
  S7 button labels     a red button's (UIPanelButtonTemplate) label ink keeps
                       8 px from each side of the button; any other string
                       keeps 6 px from a button
  S8 column heads      a column head (text, or a head icon) sits on its
                       cells' axis within 1 px: right edges for a
                       right-justified column, centres for a centred one.
                       Opt in: bcolhead = <key> on the head, bcol = <key> on
                       each cell (or on the frame it's drawn on)

Text is measured with the game's widths at their widest (--fonts worst: Friz
about 12% wider than the stand-in, times book_render.WORST_WIDTH's 1.07 from
Joe's beta3 shot; EB Garamond 11%), since that's where the collisions show.

Checked on the sample book (every tab, every Ledger spread, every Settings
section), the full book (FULL: battleground matches with a reputation
climb, queue waits, a dungeon with runs; every footer view of the Ledger,
BGs and Dungeons, every tab of the Arathi tally) and, with WARPATH_WTF,
every real character's book. A string no book draws is never measured, so
each page file's count of undrawn text lines (BLIND) may only go down
(Joe 2026-12-20: "we should catch this generally, dont 1-off fix").
Within a page the book lays columns and fixed lines from the client's own
widths (Book.Columns, Book.FitText), so the harness's estimate of the
client's Friz is a check, not the only guard.

    python tools/harness/test_spacing.py                  # the tests
    python tools/harness/test_spacing.py --audit [--wtf DIR] [--blind]   # list every violation (--blind: and each undrawn text line)
    python tools/harness/test_spacing.py --layout mock.json   # check a mockup's boxes

A mockup (a Pillow composite, a design render) is checked by its element
boxes, as check() takes them, in a JSON file:
    {"text": [{"name": "The Reckoning", "box": [719, 447, 883, 469], "kind": "heading"}],
     "boxes": [[590, 143, 1003, 442]],
     "foot": [{"name": "show 22 quiet", "box": [606, 670, 706, 686]}],
     "art": [{"name": "crest", "box": [760, 470, 842, 486]}]}
or from Python: `from test_spacing import check`. Measure a string's box
at the game's width (Friz about 1.15x EB Garamond Bold, see book_render's
FALLBACK_WIDTH) when the mock doesn't draw it with the game's face.
"""

import os
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:                     # the book's renderer; a mockup's check() needs nothing
    import book_render as B  # noqa: E402
except ImportError:
    B = None

# the rules (render px), as docs/visual-language.md section 3a gives them
OUTSIDE = 12           # S2: a string from a box it isn't in
HEADING = 16           # S2: a heading (Morpheus) from a box it isn't in: a section break
INSIDE = 10            # S3: a string from the edge of the box it's in (the guide's inner padding)
BOXES = 8              # S4: box from box
FOOT = 16              # S5: footer strings
ART = 4                # S6: art (emblem, crest, ornament, icon) from any string
APART = 4              # S1: separate strings on one line
ACROSS = 0             # S1: strings on different lines: their line boxes (ascender to descender) don't overlap
PAD = 8                # S7: a red button's label from each side of the button
BUTTON = 6             # S7: any other string from a game button (Settings rows stack 7 px apart)
AXIS = 1               # S8: a column head on its cells' axis
RUN = 3                # S1: runs on one line may overlap this much (ink past the measured width)
TOUCH = 1              # S1: strings closer than this on one line touch: only a run (a sentence carried on) may
TOL = 0.5              # measuring slack: a gap reported as the minimum passes
DROP_CAP = 40          # a string this size or more is a drop cap: it sits in its prose
INITIAL = 1            # S6: an illuminated initial's box and pen never touch another string (beta3's "Y")

HOLDS = ("camp", "gr", "news", "set", "ledger", "bg", "dg")

# Known violations, each its page's to fix: (view regex, rule, text regex).
# An entry nothing matches fails, so the list only shrinks.
PENDING = (
)


def gap(a, b):
    """(dx, dy): the clear space between two boxes on each axis (negative:
    they overlap on that axis)."""
    return max(a[0], b[0]) - min(a[2], b[2]), max(a[1], b[1]) - min(a[3], b[3])


def inside(box, r, tol=0.5):
    return box[0] >= r[0] - tol and box[1] >= r[1] - tol and box[2] <= r[2] + tol and box[3] <= r[3] + tol


def centre_in(box, r):
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    return r[0] <= cx <= r[2] and r[1] <= cy <= r[3]


BLOOD = "\u00d7"


class Scan:
    """What one render shows: page strings, footer strings and boxes."""

    def __init__(self, wow, painter):
        self.wow, self.painter = wow, painter
        book = wow.lua.globals()["WarpathChronicle"]
        holders = set()
        for k in HOLDS:
            h = book[k]
            for side in ("L", "R"):
                if h is not None and h[side] is not None:
                    holders.add(h[side]["__seq"])
        self.text, self.foot, self.boxes, self.art = [], [], [], []
        caps, seen_boxes, buttons, self.labels = {}, set(), {}, []
        self.columns, self.inits = {}, []
        tree = painter.tree
        for r in painter.records:
            o = r["obj"]
            if r["kind"] == "furniture" and "UIPanelButtonTemplate" in str(o["__template"] or "") and tree.alpha(o) >= 0.02:
                buttons[o["__seq"]] = {"name": str(o["__name"] or o["__text"] or "button"), "box": tuple(r["box"])}
                continue
            if r["kind"] not in ("text", "texture") or tree.alpha(o) < 0.02:
                continue
            where, w = None, o
            while w is not None:
                if w["bfoot"]:
                    where = "foot"
                    break
                if w["__seq"] in holders:
                    where = "page"
                    break
                w = w["__parent"]
            if where is None:
                continue
            col = mark(o, "bcol")
            head = mark(o, "bcolhead")
            box0 = r.get("ink") if r["kind"] == "text" else r.get("box")
            if box0 and (col is not None or head is not None):
                c = self.columns.setdefault(str(head if head is not None else col), {"head": None, "cells": []})
                if head is not None:
                    c["head"] = (str(r.get("text") or "").strip() or "head icon", tuple(box0))
                else:
                    c["cells"].append(tuple(box0))
            par = o["__parent"]
            if r["kind"] == "text" and par is not None and par["__seq"] in buttons and r.get("ink"):
                b = buttons[par["__seq"]]
                self.labels.append({"name": b["name"], "box": b["box"],
                                    "label": {"name": str(r.get("text") or "").strip(), "box": tuple(r["ink"])}})
            if r["kind"] == "texture":
                path = str(r.get("path") or o["__texture"] or "")
                # an illuminated initial's box and pen (Book.Initial, binit):
                # art for every string but its own letter and its title's caps
                # (beta3: the Ledger contents' "Y" box ran into its kicker)
                if where == "page" and o["binit"] and r.get("box"):
                    own = o["binit"]
                    self.inits.append({"name": "initial " + _short(path or "box"), "box": tuple(r["box"]),
                                       "own": None if own is True else str(own)})
                    continue
                if where == "page" and (o["bart"] or "poiicons" in path.lower()) and r.get("box"):
                    self.art.append({"name": _short(path) or "art", "box": tuple(r["box"])})
                box = o["bbox"]
                if box is not None and box["rect"] is not None and where == "page":
                    rect = tuple(float(box["rect"][i]) for i in range(1, 5))
                    if box["rel"] is not None and r.get("box"):      # a card in a scrolling list: where it's drawn
                        b, c = r["box"], r.get("clip")
                        if c and (b[3] <= c[1] or b[1] >= c[3]):
                            continue
                        rect = (b[0] - 1, b[1] - 1, b[2] + 1, b[3] + 1)
                    key = tuple(round(v) for v in rect)
                    if key not in seen_boxes and not any(
                            all(abs(a - b) <= 2 for a, b in zip(key, k)) for k in seen_boxes):
                        seen_boxes.add(key)
                        self.boxes.append(rect)
                continue
            raw = str(r.get("text") or "")
            text = raw.strip()
            # a run that carries on a sentence: starts with a space or
            # punctuation, or the run before it ends with a space
            run = raw[:1] == " " or raw[:1] in ",.;:!?)" or raw[-1:] == " "
            # a score is one figure in two inks: "7–" runs on to its "4"
            run = run or re.fullmatch(r"\d+–", raw) is not None
            # a word of hand-laid prose (bprose: Campaigns' story, one string a
            # word, a measured space apart): its ink may meet the next word's
            # at the client's widest Friz (3.10.2 full run, Derelect's
            # "Highlands went" at 0 px), as words of one sentence do
            # (punctuation after a name, "Thrall" then ".", stays a run: its
            # ink may overhang RUN px, as anywhere)
            run = run or ("prose" if o["bprose"] else False)
            ink = r.get("ink")
            if not text or not ink or o["btwin"]:
                continue
            box, cut = tuple(ink), False
            # a run's own space (" sighted", "Inscribed ") is air, not ink: the string beside it may reach into it
            if raw != text and len(r["lines"]) == 1:
                sp = lambda s: self.painter.tree.type.width(r["font"], r["size"], s) * B.SCALE if s else 0
                box = (box[0] + sp(raw[:len(raw) - len(raw.lstrip())]), box[1],
                       box[2] - sp(raw[len(raw.rstrip()):]), box[3])
            if r.get("clip"):
                cl = r["clip"]
                clipped = (max(box[0], cl[0]), max(box[1], cl[1]), min(box[2], cl[2]), min(box[3], cl[3]))
                if clipped[2] - clipped[0] < 0.5 or clipped[3] - clipped[1] < 0.5:
                    continue
                cut = any(abs(a - b) > 0.5 for a, b in zip(box, clipped))
                box = clipped
                # a row the window cuts: scrolled content, not laid out
            face = str(o["bface"] or "")
            grp = o["bgroup"] if o["bgroup"] is not None else (o["__parent"]["bgroup"] if o["__parent"] is not None else None)
            grp = str(grp) if grp is not None else None
            group = o["bcaps"]
            if group is not None:                 # a small-caps line: one string
                k = str(group)
                if k in caps:
                    item = caps[k]
                    b = item[1]
                    item[1] = (min(b[0], box[0]), min(b[1], box[1]), max(b[2], box[2]), max(b[3], box[3]))
                    item[0] += text
                    continue
                item = [text, box, where, k, 0, face, cut, grp, False]
                caps[k] = item
                (self.foot if where == "foot" else self.text).append(item)
                continue
            px = float(o["bpx"] or (o["__fontSize"] or 0) * 1.2)
            # a hanging tab's label (btab on it or its frame): the tab art is its box, not the card it hangs from
            if o["btab"] or (o["__parent"] is not None and o["__parent"]["btab"]):
                self.tabs = getattr(self, "tabs", set()); self.tabs.add(o["__seq"])
            # the kills and deaths on a chosen campaign's little map, a lone cross
            # each: they stand where they happened, so they may lie over each other
            # (one id, as one string), but over nothing else
            key = "blood" if text == BLOOD else o["__seq"]
            (self.foot if where == "foot" else self.text).append([text, box, where, key, px, face, cut, grp, run])

    # -- the rules ------------------------------------------------------------
    def violations(self):
        text = [{"name": t, "box": b, "id": k, "px": px, "kind": "heading" if face == "morph" else "text", "cut": cut,
                 "group": grp, "run": run,
                 # a small-caps label (its letters merged, id = its bcaps key) is a whole label, never
                 # a word of a sentence beside another (2026-12-20: "AVERAGE ESTIMATEQUICKEST HOURS")
                 "face": None if isinstance(k, str) else face} for t, b, _, k, px, face, cut, grp, run in self.text]
        for t in text:
            t["tab"] = t["id"] in getattr(self, "tabs", set())
        foot = [{"name": t, "box": b} for t, b, *_ in self.foot]
        return check(text, self.boxes, foot, self.art, self.labels, self.columns, self.inits)


def mark(o, key):
    """A spacing mark on a region or the frame it's drawn on."""
    v = o[key]
    if v is None and o["__parent"] is not None:
        v = o["__parent"][key]
    return v


def check(text, boxes=(), foot=(), art=(), buttons=(), columns=None, initials=()):
    """The rules on any layout, the book's or a mock's. Every box is
    (x0, y0, x1, y1) in render px, y down; a string's box is its ink (cap or
    ascender top to descender, its drawn width).
      text: [{"name", "box", "kind": "text" | "heading", "id"?: strings with
             one id are one string (words of a paragraph), "px"?: size,
             "cut"?: a row a scrolling window cuts, "group"?: lines of one
             label (may stack closer), "run"?: carries on the sentence of the
             string beside it (", " or " sighted"), so may sit a word space off,
             "face"?: its face; two strings in one face and size on one line
             are words of one sentence (a word space apart is fine)}]
      boxes: [(x0, y0, x1, y1)]: cards, sheets, printed frames
      foot: [{"name", "box"}]: the footer row's strings
      art: [{"name", "box"}]: emblems, crests, ornaments, icons, pictures
      buttons: [{"name", "box", "label": {"name", "box"}}]: the game's red
             buttons and their labels' ink
      columns: {key: {"head": (name, box), "cells": [box, ...]}}: a column
             head (text or a head icon) and its cells
      initials: [{"name", "box", "own"?}]: an illuminated initial's box or
             pen; art (S6) to every string but the letter inside it and the
             strings of its own title (group == own)
    Returns [(rule, what)]."""
    out = []
    boxes = [tuple(r) for r in boxes]
    T = [(t["name"], tuple(t["box"]), t.get("id", i), t.get("px", 0), t.get("group"), t.get("run"),
          (t.get("face"), t.get("px", 0)) if t.get("face") else None) for i, t in enumerate(text)]
    for i in range(len(T)):
        ta, a, ka, pa, ga, ra, fa = T[i]
        for j in range(i + 1, len(T)):
            tb, b, kb, pb, gb, rb, fb = T[j]
            if ka == kb or max(pa, pb) >= DROP_CAP:
                continue        # words of one string; a drop cap sits in its prose
            dx, dy = gap(a, b)
            same = abs(a[3] - b[3]) <= 2 and abs(a[1] - b[1]) <= 4
            if same:
                # runs of one sentence on one line (a coloured name, then ", "
                # or " sighted") abut: the client's ink can reach a px or two
                # past a run's measured width. Apart, they need clear air.
                # words of laid prose may meet but never overlap (art director,
                # 2026-12-20: 3 px of ink over reads as one merged word in game)
                prose = ra == "prose" and rb == "prose"
                if dy < -0.5 and dx < (-TOL if prose else -RUN):
                    out.append(("S1", f"{ta!r} and {tb!r} overlap"))
                # two strings that touch with no space between are two labels
                # run together ("KILLING BLOWSHONOUR KILLS", test13's
                # "DAMAGEHEALING"), unless one carries on the other's sentence
                elif dy < -0.5 and dx < TOUCH and not (ra is True or rb is True) and not (ra == "prose" and rb == "prose"):
                    out.append(("S1", f"{ta!r} and {tb!r} touch on one line ({dx:.0f} px; want {APART}, "
                                      f"or a word space as one sentence)"))
                # words of one sentence set one string each (the prose, the
                # Warpath tab) sit a Friz space apart, 2-3 px at game width:
                # same face and size on one line is one sentence
                elif dy < -0.5 and 1 < dx < APART - TOL and not (ra is True or rb is True) and not (ra == "prose" and rb == "prose") and not (fa and fa == fb):
                    out.append(("S1", f"{ta!r} and {tb!r} {dx:.0f} px apart on one line (want {APART}, or abut as one sentence)"))
            elif dx < -0.5:
                # stacked: one label's lines (a shared bgroup) may sit close;
                # separate strings keep ACROSS px (Joe: a map name 4 px over
                # its figure touched in game)
                want = 0 if (ga is not None and ga == gb) else ACROSS
                if dy < want - TOL:
                    out.append(("S1", f"{ta!r} and {tb!r} {dy:.0f} px apart across lines (want {want})"
                                if dy >= -0.5 else f"{ta!r} and {tb!r} overlap"))
    for t in text:
        name, a, cut = t["name"], tuple(t["box"]), t.get("cut")
        if t.get("tab"):          # hanging-tab labels: S2/S3 don't apply against the card they hang from
            continue
        for r in boxes:
            if centre_in(a, r):
                room = min(a[0] - r[0], a[1] - r[1], r[2] - a[2], r[3] - a[3])
                # a string inside a box whose own box is inside it too
                # (a card on a sheet) is that inner box's to judge
                if room < INSIDE - TOL and not cut and not any(
                        q is not r and inside(q, r) and centre_in(a, q) for q in boxes):
                    out.append(("S3", f"{name!r} {room:.0f} px from the edge of the box {fmt(r)} it's in (want {INSIDE})"))
            else:
                dx, dy = gap(a, r)
                # a heading after a box starts a section: more air above it
                want = HEADING if t.get("kind") == "heading" and r[3] <= a[1] else OUTSIDE
                if max(dx, dy) < want - TOL and not any(centre_in(a, q) for q in boxes):
                    out.append(("S2", f"{name!r} {max(dx, dy):.0f} px from the box {fmt(r)} (want {want})"))
    # S7 around the game's buttons: a page string that isn't a button's own
    # label keeps BUTTON px from it (the stylist's "Victories and
    # Losses" ran under the Replay and Share head buttons and passed)
    seen = set()
    for b in buttons:
        r = tuple(b["box"])
        if r in seen:
            continue
        seen.add(r)
        for t in text:
            name, a = t["name"], tuple(t["box"])
            if centre_in(a, r):
                continue
            dx, dy = gap(a, r)
            if max(dx, dy) < BUTTON - TOL:
                out.append(("S7", f"{name!r} {max(dx, dy):.0f} px from the button {b['name']!r} {fmt(r)} (want {BUTTON})"))
    for i in range(len(boxes)):
        for j in range(i + 1, len(boxes)):
            a, b = boxes[i], boxes[j]
            if inside(a, b) or inside(b, a):
                continue
            dx, dy = gap(a, b)
            if max(dx, dy) < BOXES - TOL:
                out.append(("S4", f"boxes {fmt(a)} and {fmt(b)} {max(dx, dy):.0f} px apart (want {BOXES})"))
    F = [(t["name"], tuple(t["box"])) for t in foot]
    for i in range(len(F)):
        for j in range(i + 1, len(F)):
            (ta, a), (tb, b) = F[i], F[j]
            dx, dy = gap(a, b)
            if dy < 0 and dx < FOOT - TOL:
                out.append(("S5", f"footer {ta!r} and {tb!r} {dx:.0f} px apart (want {FOOT})"))
    for b in buttons:
        r, lab = tuple(b["box"]), b["label"]
        a = tuple(lab["box"])
        room = min(a[0] - r[0], r[2] - a[2])
        if room < PAD - TOL:
            out.append(("S7", f"button {b['name']!r}: its label {lab['name']!r} {room:.0f} px from the button's side (want {PAD})"))
    for key, c in (columns or {}).items():
        if not c.get("head") or not c.get("cells"):
            continue
        name, h = c["head"][0], tuple(c["head"][1])
        cells = [tuple(x) for x in c["cells"]]
        rights, mids, lefts = [x[2] for x in cells], [(x[0] + x[2]) / 2 for x in cells], [x[0] for x in cells]
        spread = lambda v: max(v) - min(v)
        if spread(rights) <= AXIS:
            how, want, got = "right", sum(rights) / len(rights), h[2]
        elif spread(mids) <= AXIS:
            how, want, got = "centre", sum(mids) / len(mids), (h[0] + h[2]) / 2
        elif spread(lefts) <= AXIS:
            how, want, got = "left", sum(lefts) / len(lefts), h[0]
        else:
            out.append(("S8", f"column {key!r}: its cells share no axis (right, centre or left) to put {name!r} on"))
            continue
        if abs(got - want) > AXIS + TOL:
            out.append(("S8", f"column {key!r}: head {name!r}'s {how} at {got:.0f}, its cells' at {want:.0f} (want within {AXIS})"))
    for g in art:
        a = tuple(g["box"])
        for t in list(text) + list(foot):
            dx, dy = gap(a, tuple(t["box"]))
            if max(dx, dy) < ART - TOL:
                out.append(("S6", f"art {g['name']!r} {max(dx, dy):.0f} px from {t['name']!r} (want {ART})"))
        for h in art:
            if h is not g and id(h) > id(g):
                dx, dy = gap(a, tuple(h["box"]))
                if dx < 0 and dy < 0:
                    out.append(("S6", f"art {g['name']!r} and {h['name']!r} overlap"))
    for g in initials:
        a = tuple(g["box"])
        for t in list(text) + list(foot):
            b = tuple(t["box"])
            if centre_in(b, a) or (g.get("own") is not None and str(t.get("id")) == g["own"]):
                continue
            dx, dy = gap(a, b)
            if max(dx, dy) < INITIAL - TOL:
                out.append(("S6", f"{g['name']} {max(dx, dy):.0f} px from {t['name']!r} (want {INITIAL})"))
    return out


def _short(path):
    return str(path).replace("/", "\\").rsplit("\\", 1)[-1]


def fmt(r):
    return "(" + ", ".join(str(round(v)) for v in r) + ")"


TABS_ONLY = tuple(t for t in os.environ.get("WARPATH_TABS", "").split(",") if t)   # affected.py's tab filter

# the footer's views (Chron.who): yours, all your characters, the guild's,
# your allies', everyone's. The full book draws every view of a chapter that
# has them (Joe: Me/All/Guild/Allies are on from the start, so each is a page)
WHO = ("me", "all", "guild", "allies", "everyone")
WHO_TABS = ("ledger", "battlegrounds", "dungeons")
WIDEST = r"""local best, pick
for _, m in ipairs(ns.Battle.Store().matches) do
    local w = 0
    for _, k in ipairs({ "kb", "hk", "d", "dmg", "heal" }) do w = w + #tostring(m[k] or "") end
    if not best or w > best then best, pick = w, m end
end
if pick then ns.ChronBattle.state.pick.AB = pick.at end"""
# the Arathi tally's own tabs (ChronBattleAB TABS)
TALLIES = ("basin", "bases", "win", "times", "people")


def views(wow, preview, full=False):
    """Every view of the book, as BookSafe opens them. full: every footer
    view of the chapters that have them too, and the Arathi tally's tabs."""
    for name in _views(wow, preview):
        tab = name.split()[0]
        if not full or not any(t.startswith(tab) for t in WHO_TABS):
            yield name
            continue
        for i, who in enumerate(WHO, 1):
            # the chosen match: the one with the widest figures, not whichever
            # is newest on the day the test runs (raid7 on the PC: a 10-blow
            # match's "10" ran into HONOUR KILLS; the sandbox's newest had 6)
            if name.startswith("battlegrounds"):
                wow.run(WIDEST)
            wow.run(f"ns.Chron.who = {i} ns.Chron.whoAt = nil ns.Chron.Render()")
            if name.startswith("battlegrounds") and wow.eval(f"ns.ChronBattle.Pages()[{name.split()[1]}].key == 'ABT'"):
                for t in TALLIES:
                    wow.run(f"ns.ChronBattle.state.tally = '{t}' ns.Chron.Render()")
                    yield f"{name} {who} {t}"
                wow.run("ns.ChronBattle.state.tally = 'basin' ns.Chron.Render()")
            else:
                yield f"{name} {who}"
        wow.run("ns.Chron.who = 1 ns.Chron.whoAt = nil ns.Chron.Render()")


def _views(wow, preview):
    for tab in B.TABS:
        if TABS_ONLY and tab not in TABS_ONLY:
            continue
        if tab == "settings":
            keys = wow.eval("(function() local t = {} for _, s in ipairs(ns.Settings.Sections) do "
                            "t[#t + 1] = s[1] end return table.concat(t, ',') end)()").split(",")
            for key in keys:
                B.open_book(wow, "settings", section=key)
                yield f"settings {key}"
            continue
        B.open_book(wow, tab, preview=preview)
        if tab == "ledger":
            # page 0 is the contents (3.9.0): its kicker and boxed initial
            # went unscanned until beta3's "Y" ran into the kicker
            n = wow.eval("#ns.ChronLedger.NAMES")
            for p in range(0, n + 1):
                wow.run(f"ns.ChronLedger.state.page = {p} ns.Chron.Render()")
                yield f"ledger {p}"
            if not preview:
                # My Lands' other side, never drawn here until 3.12.0
                for cont in (1414, 1415):
                    wow.run("local LG = ns.ChronLedger LG.state.page = LG.PAGE.lands LG.state.lmode = 'travels' "
                            f"LG.TRAVELS.state.cont, LG.TRAVELS.state.land = {cont}, nil ns.Chron.Render()")
                    yield f"ledger travels {cont}"
                wow.run("ns.ChronLedger.state.lmode = 'war'")
            wow.run("ns.ChronLedger.state.page = 1 ns.Chron.Render()")
        elif tab == "campaigns":
            for p in range(3):
                yield f"campaigns {p + 1}"
                if not wow.eval("WarpathChronicle.camp.earlier:IsEnabled()"):
                    break
                wow.run("local b = WarpathChronicle.camp.earlier b:GetScript('OnClick')(b)")
            if not preview:
                yield from favorites(wow)
        elif tab == "battlegrounds":
            # every spread (the Record, then each battleground's: 3.10's
            # Arathi summary plate, charts and laurels), not only the first
            n = wow.eval("#ns.ChronBattle.Pages()")
            for p in range(1, n + 1):
                wow.run(f"ns.ChronBattle.Turn({p})")
                yield f"battlegrounds {p}"
            wow.run("ns.ChronBattle.Turn(1)")
        elif tab == "dungeons":
            yield "dungeons"
            # the first dungeon with runs, on each of its pages
            # (the one with the most runs, so the pages are full)
            dg = wow.eval("(function() local id, n = nil, 0 for _, c in pairs(ns.gdb and ns.gdb.dgChars or {}) do "
                          "for i, d in pairs(c.dg or {}) do if (d.runs or 0) > n and not d.raid then id, n = i, d.runs end end end return id end)()")
            if not dg:
                # no runs on record: a sample run (the NameHovers fixture) so the pages are drawn
                wow.run(DG_SAMPLE)
                dg = 289
            if dg:
                for topic in ("runs", "bosses", "loot", "with"):
                    wow.run(f"ns.ChronDungeons.Open({dg}) ns.ChronDungeons.Topic('{topic}') ns.Chron.Render()")
                    yield f"dungeon {dg} {topic}"
                # 3.12.0: a farm just begun, then farms with runs of their own, the widest figures
                farmed = wow.eval(f"(function() local d = ns.Deeds.Rec().dg[{dg}] return d and d.log and d.log[2] and true or false end)()")
                if farmed:
                    wow.run(FARMING % dg)
                    for step in ("H_farm.begin()", "H_farm.full()"):
                        wow.run(f"{step} ns.ChronDungeons.Open({dg}) ns.ChronDungeons.Topic('farm') ns.Chron.Render()")
                        yield f"dungeon {dg} farm {step}"
                    wow.run("ns.ChronDungeons.Topic('runs') ns.Chron.Render()")
                    yield f"dungeon {dg} farm runs"
                    wow.run("H_farm.undo()")
                # 3.12.0: a run nothing was rolled for: more boss loot than fits, none, and one from before it was kept
                if farmed:
                    wow.run(LOOTED % dg)
                    for step in ("many", "none", "old"):
                        wow.run(f"H_loot.{step}() ns.ChronDungeons.Open({dg}) ns.ChronDungeons.Topic('runs') ns.Chron.Render()")
                        yield f"dungeon {dg} looted {step}"
                    wow.run("H_loot.undo()")
                # each figure of the chart, as a line and as bars, with its trend, and a run there is only a line for
                wow.run("ns.ChronDungeons.Topic('runs')")
                for metric in ("time", "gold", "mobs", "pace"):
                    for kind in ("line", "bars"):
                        wow.run(f"local s = ns.ChronDungeons.state s.metric, s.graph, s.trend = '{metric}', '{kind}', true ns.Chron.Render()")
                        yield f"dungeon {dg} chart {metric} {kind}"
                # and runs from before a figure was kept
                wow.run("local s = ns.ChronDungeons.state s.metric, s.graph, s.trend, s.span = 'mobs', nil, nil, 10 ns.Chron.Render() s.skip = 40 ns.Chron.Render()")
                yield f"dungeon {dg} chart without a figure"
                wow.run("local s = ns.ChronDungeons.state s.metric, s.span, s.skip = nil")
                old = wow.eval(f"(function() local o = ns.ChronDungeons.Frames().rec.dg[{dg}] return o and o.old and o.old[1] and o.old[1].t end)()")
                if old:
                    wow.run(f"ns.ChronDungeons.Night({old})")
                    yield f"dungeon {dg} older run"
                    wow.run("ns.ChronDungeons.state.run = nil")
                wow.run("ns.ChronDungeons.Open(nil)")
            # the run history, the raids, and each page of the first raid with a night (3.10.5)
            for hall, tab in (("dungeons", "history"), ("raids", "glance")):
                wow.run(f"local s = ns.ChronDungeons.state s.hall, s.tab = '{hall}', '{tab}' ns.Chron.Render()")
                yield f"dungeons {hall} {tab}"
            wow.run("local s = ns.ChronDungeons.state s.hall, s.tab = 'dungeons', 'history' "
                    "for y = 2024, 2040 do for m = 1, 12 do s.folded[('run%d-%02d'):format(y, m)] = true end end ns.Chron.Render()")
            yield "dungeons history folded"
            wow.run("ns.ChronDungeons.state.folded = {} ns.ChronDungeons.state.hall, ns.ChronDungeons.state.tab = 'raids', 'glance' ns.Chron.Render()")
            raid = wow.eval("(function() for _, r in ipairs(ns.DungeonLore.RAID) do "
                            "local d = ns.ChronDungeons.Frames().rec.dg[r.id] if d and d.log[1] then return r.id end end end)()")
            if raid:
                wow.run(f"ns.ChronDungeons.Open({raid}) ns.ChronDungeons.Night(ns.ChronDungeons.Frames().rec.dg[{raid}].log[1].t)")
                yield f"raid {raid} night"
                wow.run("ns.ChronDungeons.state.run = nil")
            for topic in ("runs", "bosses", "loot", "with"):
                wow.run(f"ns.ChronDungeons.Open({raid or 533}) ns.ChronDungeons.Topic('{topic}') ns.Chron.Render()")
                yield f"raid {raid or 533} {topic}"
            other = wow.eval(f"(function() for id, d in pairs(ns.ChronDungeons.Frames().rec.dg) do if d.raid and d.log[1] and id ~= {raid or 0} then return id end end end)()")
            if other:                  # a second raid, for a page with less on it
                wow.run(f"ns.ChronDungeons.Open({other}) ns.ChronDungeons.Topic('runs') ns.Chron.Render()")
                yield f"raid {other} runs"
            wow.run("local s = ns.ChronDungeons.state s.hall, s.tab = 'dungeons', 'glance' ns.ChronDungeons.Topic('runs') ns.ChronDungeons.Open(nil)")
            # the list by level, turned to its foot
            wow.run("local f = ns.ChronDungeons.Frames().rp.lists.cards.s.frame for i = 1, 30 do f:GetScript('OnMouseWheel')(f, -1) end")
            yield "dungeons foot"
            # and with no record but a guildmate's totals (yours count in Guild too, 2026-12-22)
            wow.run(DG_THEIRS)
            for page in ("Open(nil)", "Open(289)", "Open(229.2)", "Open(289) ns.ChronDungeons.Topic('loot')", "Open(289) ns.ChronDungeons.Topic('with')"):
                wow.run(f"ns.ChronDungeons.{page} ns.Chron.Render()")
                yield f"dungeons theirs {page}"
            wow.run("ns.ChronDungeons.Open(nil) ns.ChronDungeons.state.hall = 'raids' ns.Chron.Render()")
            yield "dungeons theirs raids"
            wow.run("local g = ns.gdb g.dgChars, g.dgShared, H_dg = H_dg[1], H_dg[2], nil ns.ChronDungeons.state.hall = 'dungeons' ns.ChronDungeons.Open(nil)")
        elif tab == "grudges":
            # Friends & Foes: each view as it opens, then one row of every kind it lists
            for v in (1, 2):
                wow.run(f"ns.ChronGrudges.ShowView({v})")
                yield f"grudges {v}"
                rows = wow.eval("""(function() local o, had = {}, {} for i, r in ipairs(ns.Chron.view.grudges) do
                    local k = r.kind .. tostring(r.st) .. tostring(r.r and (r.r.why and r.r.why.k or r.r.auto or r.r.note ~= nil))
                    if not had[k] then had[k] = true o[#o + 1] = i end end return table.concat(o, ",") end)()""")
                for i in filter(None, rows.split(",")):
                    wow.run(f"ns.ChronGrudges.Choose({i}, true)")
                    yield f"grudges {v} row {i}"
            wow.run("ns.ChronGrudges.ShowView(1)")
        else:
            yield tab


def favorites(wow):
    """Favorites (3.10.5): the empty tab, the ribbon dropped down a page, and the tab with every
    campaign on it (each kind of row, the longest titles), its first and last one chosen."""
    wow.run("ns.Chron.view.campMode = 'fav' ns.Chron.Render()")
    yield "campaigns favorites empty"
    wow.run("ns.Chron.view.campMode = nil for _, c in ipairs(ns.Campaign.List()) do ns.Campaign.SetFavorite(c, true) end ns.Chron.Render()")
    yield "campaigns bookmarked"
    wow.run("ns.Chron.view.campMode = 'fav' ns.Chron.Render()")
    yield "campaigns favorites"
    wow.run("local l = ns.Campaign.Favorites() ns.ChronShared.Click({ kind = 'fav', c = l[#l] })")
    yield "campaigns favorites last"
    wow.run("for _, c in ipairs(ns.Campaign.Favorites()) do ns.Campaign.SetFavorite(c, false) end "
            "ns.Chron.view.campMode = nil ns.Chron.Render()")


DG_THEIRS = r"""local g = ns.gdb
    H_dg = { g.dgChars, g.dgShared }
    g.dgChars = {}
    g.dgShared = { guild = { ["Morgrath Ash"] = { class = "PRIEST", guild = (GetGuildInfo("player")), at = time(),
      dg = { [289] = { name = "Scholomance", runs = 12, secs = 42000, best = 2000, kills = 2600, deaths = 11, bosses = { ["Darkmaster Gandling"] = 12 } },
             [229] = { name = "Blackrock Spire", runs = 7, secs = 32000, best = 2000, kills = 2600, deaths = 11,
                       bosses = { ["Overlord Wyrmthalak"] = 4, ["General Drakkisath"] = 3 } } },
      rolls = { need = { n = 0, sum = 0, won = 0 }, greed = { n = 0, sum = 0, won = 0 } } } } }"""


DG_SAMPLE = r"""local me = ns.myFull or ns.myName
    ns.gdb.dgChars = ns.gdb.dgChars or {}
    ns.gdb.dgChars[me] = { class = "WARRIOR",
      dg = { [289] = { name = "Scholomance", runs = 2, secs = 4200, best = 2000, kills = 260, deaths = 1, first = 100, last = 200,
        bosses = { ["Darkmaster Gandling"] = 2 },
        log = { { t = 200, len = 2000, party = { { name = "Iheal More", class = "PRIEST", guild = "Dryads" } },
                  drops = { { item = "Tombstone Breastplate", q = 4, boss = "Rattlegore", winner = "Iheal More",
                              wclass = "PRIEST", wroll = 88, wkind = "need", roll = 40, kind = "need" } } },
                { t = 100, len = 2200, party = { { name = "Iheal More", class = "PRIEST", guild = "Dryads" } }, drops = {} } } } },
      mates = { ["Iheal More"] = { n = 2, class = "PRIEST", guild = "Dryads" } } }"""


# Farming (Farm.lua) on a dungeon with runs in its log: the open farm alone, or farms of every size.
FARMING = r"""local d, now = ns.Deeds.Rec().dg[%d], time()
    local was, hist = {}, d.hist
    H_farm = {
        begin = function() d.farm = { farms = { { t = now - 5000, stop = now - 4900, gold = 0, runs = 0, secs = 0, n = 0, clk = 0 } }, bfast = {} } end,
        full = function()
            local F = {}
            for i = 1, 9 do F[i] = { t = now - (10 - i) * 86400, stop = now - (10 - i) * 86400 + 35940, gold = 9999900 - i * 7, runs = 28, secs = 30000,
                n = 28, clk = 28 * 3540, rich = 1889900, richT = now - 86400, up = 0 } end
            d.farm = { farms = F, bfast = { ["Darkmaster Gandling"] = 754 } }
            for i, e in ipairs(d.log) do was[i] = { e.farm } e.farm = F[9].t end
            -- the runs as the history keeps them, door to door; a farm
            -- each (these runs are days apart); the first was left halfway (its bar is pale, with a key)
            hist, d.hist = d.hist, {}
            for i, e in ipairs(d.log) do d.hist[i] = ("%%d,%%d,3f%%d,%%d,0,1889900,248"):format(e.t, i == 1 and 700 or 5900 + i, i < 9 and F[i].t or e.t, i == 1 and 0 or 6) end
        end,
        undo = function() d.farm, d.hist = nil, hist for i, e in ipairs(d.log) do e.farm = (was[i] or {})[1] end end }"""


# What was taken off the bosses of a dungeon's last run (Deeds.lua, looted), with its rolls put away.
LOOTED = r"""local d = ns.Deeds.Rec().dg[%d]
    local e = d.log[#d.log]
    local drops, calls, looted = e.drops, e.calls, e.looted
    local function Set(l) e.drops, e.calls, e.looted = nil, nil, l end
    H_loot = {
        many = function()
            local l = {}
            for i = 1, 24 do
                local q = i %% 4 + 1
                l[i] = { item = "|cnIQ" .. q .. ":|Hitem:" .. 40000 + i .. "::|h[" .. (i %% 3 == 0 and "Bloodied Sandfury Ceremonial Breastplate of the Whale" or "Runecloth " .. i) .. "]|h|r",
                    q = q, boss = (e.bosses or {})[1] or "Darkmaster Gandling", t = e.t + i, count = i %% 2 == 0 and 20 or nil }
            end
            Set(l)
        end,
        none = function() Set({}) end,
        old = function() Set(nil) end,
        undo = function() e.drops, e.calls, e.looted = drops, calls, looted end }"""


HERE = Path(__file__).resolve().parent

# The full book (Joe 03:58Z Dec 20, "Honored 65 · Revered 165 · Exalted 340
# matches" past the Fields card: "we should catch this generally"): the
# sample book never fought a battleground, so half the book's text was never
# drawn here. This one is a Horde character with the fixtures the other tests
# use: 26 Arathi matches and a guild and allies who share theirs
# (bg_share_sample: standing at Friendly, so the whole climb is written), the
# queue waits (bg_queue_sample) and a dungeon with runs. Each chapter with
# footer views is drawn in all five.
FULL = (
    "dofile(%s)(ns)" % B.lua_str(str(HERE / "bg_share_sample.lua")) if B else "",
    "dofile(%s)(ns)" % B.lua_str(str(HERE / "bg_queue_sample.lua")) if B else "",
    "dofile(%s)(ns)" % B.lua_str(str(HERE / "journal_sample.lua")) if B else "",
    "assert(loadfile(%s))(ns)" % B.lua_str(str(HERE / "foes_sample.lua")) if B else "",
    # travels from before time was kept: the longest names, three-digit miles
    """for id, l in pairs({ [1413] = { 144, 4 }, [1442] = { 123, 6005 }, [1423] = { 103, 6 }, [1422] = { 176, 725 } }) do
        local z = WarpathDB.maps[id] or { kills = 0, pdeaths = 0, marks = {}, runs = {}, strokes = {} }
        z.yards, z.secs, WarpathDB.maps[id] = 1760 * l[1], 60 * l[2], z
    end
    WarpathDB.daysFrom = time() - 11 * 86400
    WarpathDB.play = WarpathDB.play or { days = 0, day = tonumber(date("%y%j")) }
    WarpathDB.play.base = time() - 40 * 86400
    ns.ChronLedger.Invalidate()""",
)


def books(wtf=None):
    """(who, wow, typ, preview) for the sample book, the full book and each real character."""
    yield ("samples",) + B.boot(fonts="worst") + (True,)
    wow, typ = B.boot(name="Lethality", fonts="worst", faction="Horde")
    for lua in FULL:
        wow.run(lua)
    yield ("full", wow, typ, False)
    yield from real_books(wtf)


def real_books(wtf=None):
    """The real characters' part of books(); WARPATH_CHAR (run_full.py) picks one."""
    root = wtf or os.environ.get("WARPATH_WTF")
    if not root:
        return
    account = Path(root) / "SavedVariables" / "Warpath.lua"
    for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
        if os.environ.get("WARPATH_CHAR", path.parents[1].name) != path.parents[1].name:
            continue
        wow, typ = B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                          path.stat().st_mtime, fonts="worst")
        yield (path.parents[1].name, wow, typ, False)


def audit(wtf=None, chars=None):
    """{(who, view): [(rule, what)]} for every view of every book."""
    out, cov = {}, {}
    for who, wow, typ, preview in books(wtf):
        if chars and who not in ("samples", "full") and who not in chars:
            continue
        own = who in ("samples", "full")
        if own:
            cover_start(wow)
        for name in views(wow, preview, who == "full"):
            painter = B.measure_book(wow, typ)
            v = Scan(wow, painter).violations()
            if v:
                out[(who, name)] = v
        if own:
            cover_take(wow, cov)
    audit.blind = blind(cov)
    return out


def pending(view, rule, what, used):
    import re
    for i, (v, r, t) in enumerate(PENDING):
        if r == rule and re.search(v, view) and re.search(t, what):
            used.add(i)
            return True
    return False


# -- what the check never sees ------------------------------------------------
# A string the books never draw is never measured: the Fields card's climb
# line ran past its card in game while every test passed, because no sample
# here had a reputation climb. So the scan also records which of the page
# files' text lines ran (a Lua line hook), and each file's count of text
# lines no book draws may only go down. A new string needs sample data that
# draws it (FULL above, or the fixture its own test uses, added to FULL).
TEXT_LINE = r"(\bSet\(|:SetText\(|:SetFormattedText\(|:Set\(|\b(pen|p|lp|rp):(Text|Cap|Title|Sub|Money)\(|\bU\.(Num|Nothing)\()"
# The hook sees every Lua line that runs, so it only looks up which file it is
# in for a line number still wanted, and a line once seen is no longer wanted
# (asking for every line took ten times as long as the rest of the check).
COVER_HOOK = r"""
__COV = {}
local want, getinfo = {}, debug.getinfo
for file, line in __COVLINES:gmatch("(%S+):(%d+)") do
    line = tonumber(line)
    want[line] = want[line] or {}
    want[line]["@" .. file] = true
end
debug.sethook(function(_, line)
    local w = want[line]
    if not w then return end
    local s = getinfo(2, "S").source
    if not w[s] then return end
    __COV[s] = __COV[s] or {}
    __COV[s][line] = true
    w[s] = nil
    if not next(w) then want[line] = nil end
end, "l")"""

# Text lines no book draws, per file (TEXT_LINE outside comments and
# function heads). Lower a count when your sample data draws more; never
# raise one: draw the new line instead. 2026-12-20 (spacing keeper): first count.
BLIND = {
    "ChronAllies.lua": 1, "ChronBattle.lua": 10, "ChronBattleAB.lua": 13, "ChronCampaigns.lua": 9,
    "ChronDungeonPage.lua": 2, "ChronDungeons.lua": 2, "ChronGrudges.lua": 2, "ChronLedger.lua": 2,
    "ChronLedgerClasses.lua": 7, "ChronLedgerContents.lua": 1, "ChronLedgerHours.lua": 3, "ChronLedgerLands.lua": 8,
    "ChronLedgerTally.lua": 2, "ChronLedgerTravels.lua": 10, "ChronLedgerWilds.lua": 18, "ChronShared.lua": 16,
    "ChronWarpath.lua": 9,
}


def cover_start(wow):
    wow.lua.globals()["__COVLINES"] = " ".join(f"{f}:{i}" for f, lines in text_lines().items() for i, _ in lines)
    wow.lua.execute(COVER_HOOK)


def cover_take(wow, into):
    wow.lua.execute("debug.sethook()")
    C = wow.lua.globals()["__COV"]
    for src in C.keys():
        into.setdefault(str(src)[1:], set()).update(int(k) for k in C[src].keys())


def text_lines(root=None):
    """{file: [(line no, text)]}: the page files' lines that write text."""
    import re
    pat = re.compile(TEXT_LINE)
    out = {}
    for f in sorted(Path(root or B.REPO).glob("Chron*.lua")):
        for i, line in enumerate(f.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            t = line.strip()
            if t.startswith("--") or "function" in t or not pat.search(t):
                continue
            out.setdefault(f.name, []).append((i, t[:100]))
    return out


def blind(cov, root=None):
    """{file: [(line no, text)]}: the page files' text lines no render ran."""
    out = {f: [(i, t) for i, t in lines if i not in cov.get(f, ())] for f, lines in text_lines(root).items()}
    return {f: lines for f, lines in out.items() if lines}


class BookSpacing(unittest.TestCase):
    """The sample book and the full book (every footer view of the chapters
    that have them), at the game's widest widths; and the text no book draws,
    which may only shrink."""

    @classmethod
    def setUpClass(cls):
        cls.found, cls.seen, cls.cov, cls.errors = {}, {}, {}, {}
        for who, wow, typ, preview in list(books(None))[:2]:
            cover_start(wow)
            found, seen = [], 0
            for name in views(wow, preview, who == "full"):
                painter = B.measure_book(wow, typ)
                seen += 1
                found.append((name, Scan(wow, painter).violations(), wow.H.errors))
            cover_take(wow, cls.cov)
            cls.found[who], cls.seen[who] = found, seen

    def check(self, who, used):
        for name, vs, errors in self.found[who]:
            with self.subTest(book=who, view=name):
                self.assertIsNone(errors)
                self.assertEqual([v for v in vs if not pending(name, v[0], v[1], used)], [])
        self.assertGreater(self.seen[who], 0 if TABS_ONLY else 10)

    def test_the_sample_book_keeps_its_spacing(self):
        used = set()
        self.check("samples", used)
        self.check("full", used)
        for i, entry in enumerate(() if TABS_ONLY else PENDING):
            with self.subTest(pending=entry):
                self.assertIn(i, used, "fixed: take it off PENDING")

    def test_no_new_text_goes_undrawn(self):
        if TABS_ONLY:
            self.skipTest("WARPATH_TABS draws only some tabs: the undrawn count needs them all")
        out = blind(self.cov)
        for f in sorted(set(out) | set(BLIND)):
            n, budget = len(out.get(f, [])), BLIND.get(f, 0)
            with self.subTest(file=f):
                listing = "\n".join(f"  {f}:{i}  {t}" for i, t in out.get(f, []))
                self.assertLessEqual(n, budget, f"{n - budget} more text line(s) no book draws, so the spacing "
                                     f"check never measures them: give FULL (test_spacing.py) the data that draws "
                                     f"them. Undrawn now:\n{listing}")
                self.assertGreaterEqual(n, budget, f"{f} draws more now: lower BLIND['{f}'] to {n}")


class RealBooks(unittest.TestCase):
    """With WARPATH_WTF, each real character's book. run_full.py runs one
    process per character (this class is why the split is by name)."""

    def test_every_real_characters_book_keeps_its_spacing(self):
        if not os.environ.get("WARPATH_WTF"):
            self.skipTest("set WARPATH_WTF to check real characters' books")
        used = set()
        for who, wow, typ, preview in real_books():
            seen = 0
            for name in views(wow, preview):
                painter = B.measure_book(wow, typ)
                seen += 1
                with self.subTest(book=who, view=name):
                    self.assertIsNone(wow.H.errors)
                    bad = [v for v in Scan(wow, painter).violations() if not pending(name, v[0], v[1], used)]
                    self.assertEqual(bad, [])
            self.assertGreater(seen, 0 if TABS_ONLY else 10)


class ProseWords(unittest.TestCase):
    """Words of hand-laid prose (bprose) may meet but never overlap; a label
    beside them may not (3.10.2 full run: Derelect's Campaigns "Highlands
    went" at 0 px, laid a measured space apart, flagged by S1 TOUCH)."""

    def test_prose_words_may_meet_but_a_label_may_not(self):
        a = {"name": "Highlands", "box": (100, 100, 177, 112), "face": "friz", "px": 16, "run": "prose"}
        b = {"name": "went", "box": (177, 100, 210, 112), "face": "friz", "px": 16, "run": "prose"}
        c = {"name": "LABEL", "box": (177, 100, 210, 112), "face": "friz", "px": 16}
        self.assertEqual(check([a, b]), [])
        b2 = dict(b, box=(175, 100, 208, 112))      # 2 px of ink over: one merged word
        self.assertEqual([r for r, _ in check([a, b2])], ["S1"])
        self.assertEqual([r for r, _ in check([a, c])], ["S1"])

    def test_the_campaign_story_marks_its_words(self):
        wow, typ = B.boot(fonts="worst")
        B.open_book(wow, "campaigns", preview=True)
        painter = B.measure_book(wow, typ)
        words = [t for t in Scan(wow, painter).text if t[8] == "prose"]
        self.assertGreater(len(words), 20)


class MapMarks(unittest.TestCase):
    """The crosses on a chosen campaign's little map (Derelect's favorites,
    2026-12-22: two kills on one spot): over each other, never over words."""

    def test_marks_may_meet_but_the_lands_name_keeps_clear(self):
        wow, typ = B.boot(name="Lethality", fonts="worst", faction="Horde")
        for lua in FULL:
            wow.run(lua)
        B.open_book(wow, "campaigns", preview=False)
        wow.run("""C_Map.GetMapRectOnMap = function() return 0.4, 0.6, 0.1, 0.9 end   -- a tall land
            local c = ns.Campaign.List()[1]
            c.kl = { { z = 1429, x = 0.5, y = 0.1, t = c.t0 }, { z = 1429, x = 0.5, y = 0.1, t = c.t0 }, { z = 1429, x = 0.5, y = 0.9, t = c.t0 } }
            c.dl, c.zones = {}, { [1429] = { k = 3, d = 0, s = 0 } }
            ns.Campaign.SetFavorite(c, true) ns.Chron.view.campMode = 'fav' ns.Chron.Render()""")
        scan = Scan(wow, B.measure_book(wow, typ))
        marks = [t for t in scan.text if t[0] == BLOOD]
        self.assertEqual(len(marks), 3)
        self.assertEqual([v for v in scan.violations() if BLOOD in v[1]], [])
        # a word under a mark is still caught
        name = next(t for t in scan.text if t[0] == "Elwynn Forest" and t[1][0] > 600)
        name[1] = marks[-1][1]
        self.assertTrue([v for v in scan.violations() if BLOOD in v[1]])


class TextFit(unittest.TestCase):
    """What a fit leaves out stays in reach (art director, 2026-12-20): the
    Fields card's climb line, shortened at the client's width, gives the
    whole climb on its hover."""

    def test_a_shortened_climb_line_gives_the_whole_climb_on_hover(self):
        wow, typ = B.boot(name="Lethality", fonts="worst", faction="Horde")
        for lua in FULL:
            wow.run(lua)
        B.open_book(wow, "battlegrounds")
        wow.run("ns.ChronBattle.Turn(1) ns.Chron.Render()")
        B.measure_book(wow, typ)
        line = wow.eval("""(function() for _, c in ipairs(ns.ChronBattle.P1.cards) do
            if c.hot.key == "AB" then return c.rep:GetText() end end end)()""")
        self.assertTrue(line and line.endswith(" matches"), line)
        wow.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, t) end")
        wow.run("""for _, c in ipairs(ns.ChronBattle.P1.cards) do
            if c.hot.key == "AB" then c.hot:GetScript("OnEnter")(c.hot) end end""")
        tip = wow.eval("table.concat(__H.tip, ' / ')")
        self.assertNotIn("Exalted", line)          # the sample's whole climb doesn't fit the card
        self.assertIn("Exalted", tip)
        self.assertIn("Honored", tip)


if __name__ == "__main__":
    if "--layout" in sys.argv:
        import json
        L = json.loads(Path(sys.argv[sys.argv.index("--layout") + 1]).read_text(encoding="utf-8"))
        found = check(L.get("text", []), L.get("boxes", []), L.get("foot", []), L.get("art", []),
                      L.get("buttons", []), L.get("columns"))
        for rule, what in found:
            print(f"  {rule}  {what}")
        print(f"{len(found)} violations")
        sys.exit(1 if found else 0)
    if "--audit" in sys.argv:
        args = sys.argv[sys.argv.index("--audit") + 1:]
        wtf = args[args.index("--wtf") + 1] if "--wtf" in args else None
        chars = args[args.index("--char") + 1].split(",") if "--char" in args else None
        found = audit(wtf, chars)
        n = 0
        for (who, view), vs in found.items():
            print(f"\n{who} / {view}")
            for rule, what in vs:
                print(f"  {rule}  {what}")
                n += 1
        print(f"\n{n} violations in {len(found)} views")
        if not TABS_ONLY:
            print("\nText lines no book draws (BLIND):")
            for f, lines in audit.blind.items():
                print(f"    {f!r}: {len(lines)},")
                if "--blind" in args:
                    for i, t in lines:
                        print(f"        {i}: {t}")
    else:
        unittest.main()
