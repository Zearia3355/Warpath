#!/usr/bin/env python3
"""Mock-ups for the Ledger's five-way switch (docs/design/allies.md, The Wilds
for guild and allies).

    WARPATH_WTF="...\\WTF\\Account\\NAME" python tools/design/ledger-switch/mock.py

Not drawings: the real footer switch (BookChrome.lua Foot:Switch, the approved
look from the chrome rounds and T1), from a temporary copy of the addon patched
to take up to five parts, a centre and a lift. The Wilds spread is Lethality's
real one, text at the game's measured font widths. Saved data is only read.
Output: tools/out/design/ledger-switch/ (git-ignored).
"""
import os
import shutil
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / "tools" / "harness"))
import book_render as B  # noqa: E402

OUT = REPO / "tools" / "out" / "design" / "ledger-switch"
WTF = Path(os.environ["WARPATH_WTF"])
CHAR = "Lethality-Starunner"
SV = next(WTF.glob(f"*/{CHAR}/SavedVariables/Warpath.lua"))
GL = WTF / "SavedVariables" / "Warpath.lua"
WILDS = 6


def swap(text, old, new):
    assert text.count(old) == 1, old
    return text.replace(old, new)


def patch(lines=None):
    """lines (round 3, after collide.py): move My Lands' key and the Hours
    note up to clear the stacked switch. Default: SWITCH_LINES=1 in the env."""
    if lines is None:
        lines = os.environ.get("SWITCH_LINES") == "1"
    tmp = Path(tempfile.mkdtemp(prefix="warpath-switch-"))
    shutil.copytree(REPO, tmp / "a", ignore=shutil.ignore_patterns(".git", "tools", "docs", ".claude"))
    d = tmp / "a"
    f = d / "BookChrome.lua"
    s = f.read_text(encoding="utf-8")
    s = swap(s, "for i = 1, 2 do\n        local h = CreateFrame(\"Button\", nil, f)",
             "for i = 1, 5 do\n        local h = CreateFrame(\"Button\", nil, f)")
    s = swap(s, "for i = 1, 2 do ws[i] = math.floor(Book.Measure(\"friz\", 17, labels[i]) + 26) end\n"
                "    local tw = ws[1] + ws[2] + 2 * W.pad + W.gap\n"
                "    local x, y = math.floor(row.ctl - tw / 2), row.cy - W.h / 2",
             "local tw = 2 * W.pad - W.gap\n"
             "    for i = 1, #labels do ws[i] = math.floor(Book.Measure(\"friz\", 17, labels[i]) + 26) tw = tw + ws[i] + W.gap end\n"
             "    local x, y = math.floor((self.cx or row.ctl) - tw / 2), row.cy - W.h / 2 + (self.dy or 0)\n"
             "    if self.x0 then x = self.x0 end\n"
             "    self.span = { x, x + tw }")
    s = swap(s, "for i, h in ipairs(self.halves) do\n        local how = i == dead",
             "for i, h in ipairs(self.halves) do\n        h:SetShown(labels[i] ~= nil)\n        if not labels[i] then break end\n        local how = i == dead")
    s += SCALED
    f.write_text(s, encoding="utf-8", newline="\n")
    if lines:
        f = d / "ChronLedgerLands.lua"
        t = f.read_text(encoding="utf-8")
        t = swap(t, "maxh = 446, top = 180", "maxh = 441, top = 180")
        t = swap(t, "    key = 646,", "    key = 641,")
        f.write_text(t, encoding="utf-8", newline="\n")
        f = d / "ChronLedgerHours.lua"
        t = f.read_text(encoding="utf-8")
        t = swap(t, "only = { 296, 648 } }", "only = { 296, 642 } }")
        f.write_text(t, encoding="utf-8", newline="\n")
    return d


# Appended to the patched BookChrome.lua (its locals are in scope there): the
# switch at scale self.k (art and label together; 1 = today's switch). The
# art keeps its source slices and is drawn smaller; labels at round(17 k).
SCALED = r"""
local function Slice3K(ts, p, cap, x, y, w, rel, k)
    local sc, sh = cap * k, p.h * k
    local mid, pm = math.max(0, w - 2 * sc), p.w - 2 * cap
    Sub(ts[1], p, 0, 0, cap, p.h)
    Book.Box(ts[1], x, y, x + sc, y + sh, rel)
    local smid = math.min(pm, mid / k)
    Sub(ts[2], p, cap + (pm - smid) / 2, 0, smid, p.h)
    Book.Box(ts[2], x + sc, y, x + sc + mid, y + sh, rel)
    Sub(ts[3], p, p.w - cap, 0, cap, p.h)
    Book.Box(ts[3], x + sc + mid, y, x + w, y + sh, rel)
end
local function Slice9K(ts, p, cut, x0, y0, x1, y1, rel, k)
    local c = cut * k
    local xs, ys = { x0, x0 + c, x1 - c, x1 }, { y0, y0 + c, y1 - c, y1 }
    local us, vs = { 0, cut, p.w - cut, p.w }, { 0, cut, p.h - cut, p.h }
    local n = 0
    for j = 1, 3 do
        for i = 1, 3 do
            local centre = i == 2 and j == 2
            local t = centre and ts[9] or ts[n + 1]
            if not centre then n = n + 1 end
            if t then
                Sub(t, p, us[i], vs[j], us[i + 1] - us[i], vs[j + 1] - vs[j])
                Book.Box(t, xs[i], ys[j], xs[i + 1], ys[j + 1], rel)
            end
        end
    end
end
function Switch:Paint(h, how)
    local W, k = A.switch, self.k or 1
    local p = how == "on" and W.well or how == "hover" and W.pillowHover or W.pillow
    Slice3K(h.art, p, p.cap, h.x0, h.y0, h.w, self.foot.frame, k)
    local c = how == "dead" and W.dead or { 1, 1, 1 }
    for _, t in ipairs(h.art) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    Book.Color(h.label, W.label[how])
    local d = how == "on" and 1 or 0
    Book.Put(h.label, h.x0 + h.w / 2 + d, h.y0 + (p.h - p.base) * k + d, "m", self.foot.frame)
end
function Switch:Set(labels, chosen, dead)
    local W, row, k = A.switch, Book.Row(), self.k or 1
    local px = math.floor(17 * k + 0.5)
    local pad, gap, H = W.pad * k, W.gap * k, W.h * k
    local ws, tw = {}, 2 * pad - gap
    for i = 1, #labels do ws[i] = math.floor(Book.Measure("friz", px, labels[i]) + 26 * k) tw = tw + ws[i] + gap end
    local x, y = math.floor((self.cx or row.ctl) - tw / 2), row.cy - H / 2 + (self.dy or 0)
    if self.x0 then x = self.x0 end
    self.span = { x, x + tw, y, y + H }
    local fr = self.foot.frame
    Book.Box(self.frame, x, y, x + tw, y + H, fr)
    Slice9K(self.rim, W.frame, W.frame.cut, x, y, x + tw, y + H, fr, k)
    local xx = x + pad
    for i, h in ipairs(self.halves) do
        h:SetShown(labels[i] ~= nil)
        if not labels[i] then break end
        local how = i == dead and "dead" or (i == chosen and "on" or "off")
        h.how, h.x0, h.y0, h.w = how, xx, y + pad, ws[i]
        Book.Box(h, xx, y + pad, xx + ws[i], y + pad + W.well.h * k, fr)
        Book.Face(h.label, "friz", px)
        Book.Set(h.label, labels[i])
        self:Paint(h, how)
        h:EnableMouse(how == "off")
        if how == "dead" then h:Disable() else h:Enable() end
        xx = xx + ws[i] + gap
    end
    self.frame:Show()
    self.chosen, self.dead = chosen, dead
end
"""


# Each variant: Lua run after the Wilds spread is laid out. P is the Ledger's
# frames; Me the character's name. `pick`: the chosen part (nil: none).
VARIANTS = {
    "A_one_row": ("One row of five, the approved labels",
        """P.toggle:Set({ Me, "All characters", "Guild", "Allies", "All" }, 3)"""),
    "B_short_labels": ("One row of five, shorter labels",
        """P.toggle:Set({ Me, "Mine", "Guild", "Allies", "All" }, 3)"""),
    "C_two_rows": ("Two rows, stacked in the left page's slot",
        """P.toggle.dy = -32 P.toggle:Set({ Me, "All characters" }, nil)
           local s2 = P.foot:Switch(function() end) s2:Set({ "Guild", "Allies", "All" }, 1)"""),
    "D_split": ("Split: yours on the left page, the circles on the right",
        """P.toggle:Set({ Me, "All characters" }, nil)
           local s2 = P.foot:Switch(function() end) s2.x0 = Book.Row().btnR s2:Set({ "Guild", "Allies", "All" }, 1)"""),
    "D2_split_no_count": ("Split, the circles centred on the right page, no page count",
        """P.toggle:Set({ Me, "All characters" }, nil) P.foot:Count("")
           local s2 = P.foot:Switch(function() end) s2.cx = Book.Row().count s2:Set({ "Guild", "Allies", "All" }, 1)"""),
    "D2_yours_hover": ("Split, no page count: your character chosen, hovering Allies",
        """P.toggle:Set({ Me, "All characters" }, 1) P.foot:Count("")
           local s2 = P.foot:Switch(function() end) s2.cx = Book.Row().count s2:Set({ "Guild", "Allies", "All" }, nil)""", WILDS, 2),
    "C_two_rows_tally": ("Two rows, on the Tally (page 1)",
        """P.toggle.dy = -32 P.toggle:Set({ Me, "All characters" }, nil)
           local s2 = P.foot:Switch(function() end) s2:Set({ "Guild", "Allies", "All" }, 1)""", 1),
}
PAGES = {}


def render(addon, key, lua, hover=None, page=WILDS):
    wow, typ = B.boot(SV, GL, "Lethality", SV.stat().st_mtime, "game", addon)
    B.open_book(wow, "ledger")
    wow.run("ns.ChronLedger.state.page = %d ns.ChronLedger.Invalidate() ns.Chron.Render()" % page)
    wow.run("local Book = ns.Book local P = ns.Chron.book.ledger local Me = 'Lethality' "
            + lua + ("\nlocal sw = P.foot.control sw:Paint(sw.halves[%d], 'hover')" % hover if hover else "")
            )
    span = wow.eval("(function() local P = ns.Chron.book.ledger local s = P.toggle.span return s and (s[1] .. ',' .. s[2]) or '' end)()")
    img, _ = B.render_book(wow, typ, "shot")
    errs = [str(e) for e in wow.H.errors.values()] if wow.H.errors else []
    if errs:
        print(key, "ERRORS", errs[:3])
    return img, span


# Round 2 (Joe: "even A might be okay if it was scaled down appropriately"):
# one row of five, the approved labels, art and labels at scale k. The same
# place on every spread: from the longest spread name beside the left arrow
# (+14) to 34 px short of the spine (the right page's buttons start 34 past
# it), centred between.
BOUNDS = """local Book = ns.Book local P = ns.Chron.book.ledger local row = Book.Row()
    local wide = 0 for _, n in ipairs(ns.ChronLedger.NAMES) do wide = math.max(wide, Book.Measure("friz", 18, n)) end
    local lo, hi = row.prev + 17 + wide + 14, 546 - 34
    P.toggle.cx = (lo + hi) / 2 ns.MOCKB = { lo, hi }"""
SCALES = [1.0, 0.9, 0.85, 0.8, 0.75, 0.7]


def round2(addon):
    crops, rows = [], []
    for k in SCALES:
        lua = BOUNDS + ' P.toggle.k = %s P.toggle:Set({ "Lethality", "All characters", "Guild", "Allies", "All" }, 3)' % k
        wow, typ = B.boot(SV, GL, "Lethality", SV.stat().st_mtime, "game", addon)
        B.open_book(wow, "ledger")
        wow.run("ns.ChronLedger.state.page = %d ns.ChronLedger.Invalidate() ns.Chron.Render()" % WILDS)
        wow.run(lua)
        lo, hi = wow.eval("ns.MOCKB[1]"), wow.eval("ns.MOCKB[2]")
        x0, x1 = wow.eval("ns.Chron.book.ledger.toggle.span[1]"), wow.eval("ns.Chron.book.ledger.toggle.span[2]")
        fits = x0 >= lo and x1 <= hi
        px = round(17 * k)
        rows.append((k, px, x1 - x0, hi - lo, fits))
        img, _ = B.render_book(wow, typ, "shot")
        img.save(OUT / ("A_scaled_%d.png" % round(k * 100)))
        crops.append(("A at %d%%: labels %d px, %d px wide of %d (%s)" % (k * 100, px, x1 - x0, hi - lo, "fits" if fits else "too wide"),
                      img.crop((0, 640, img.width, 720))))
    for r in rows:
        print("k %.2f  label %d px  width %d  room %d  %s" % (r[0], r[1], r[2], r[3], "fits" if r[4] else "too wide"))
    return crops


# Round 3 (Joe: "I like C ... make sure this doesn't actually collide"): C
# collided on spreads 1 to 5 (collide.py), so both rows scaled to k and
# stacked inside the footer row, the lower one ending at the fray (y 697).
def stacked(k):
    H = 30 * k
    top = 697 - 2 * H - 2
    return 676 - (top + H / 2), (697 - H / 2) - 676   # the upper row's lift, the lower's drop


def round3(addon, scales=(0.8, 0.75, 0.7), pages=(1, 4, 6), chosen=3, hover=None):
    crops = []
    for k in scales:
        lift, drop = stacked(k)
        for pg in pages:
            wow, typ = B.boot(SV, GL, "Lethality", SV.stat().st_mtime, "game", addon)
            B.open_book(wow, "ledger")
            wow.run("ns.ChronLedger.state.page = %d ns.ChronLedger.Invalidate() ns.Chron.Render()" % pg)
            wow.run("""local P = ns.Chron.book.ledger
                P.toggle.k, P.toggle.dy = %s, -%s P.toggle:Set({ "Lethality", "All characters" }, %s)
                local s2 = P.foot:Switch(function() end) s2.k, s2.dy = %s, %s s2:Set({ "Guild", "Allies", "All" }, %s)
                ns.MOCK2 = s2""" % (k, lift, chosen if chosen in (1, 2) else "nil", k, drop,
                                     chosen - 2 if chosen > 2 else "nil"))
            if hover:
                wow.run("local sw = %s sw:Paint(sw.halves[%d], 'hover')" % hover)
            img, _ = B.render_book(wow, typ, "shot")
            name = "C_stacked_%d_p%d%s.png" % (round(k * 100), pg, "_hover" if hover else "")
            img.save(OUT / name)
            crops.append(("C stacked at %d%%: %s" % (k * 100, LG_NAMES[pg - 1]) + (", hovering" if hover else ""),
                          img.crop((0, 560, img.width, 720))))
    return crops


LG_NAMES = ["The Tally", "The Hours", "The Classes", "My Lands", "The Foes", "The Wilds", "The Guild"]


def sheet_of(crops, path):
    w = crops[0][1].width
    sheet = Image.new("RGB", (w, sum(c.height + 26 for _, c in crops)), (24, 20, 16))
    d = ImageDraw.Draw(sheet)
    y = 0
    for title, c in crops:
        d.text((12, y + 7), title, fill=(235, 220, 190))
        sheet.paste(c, (0, y + 26))
        y += c.height + 26
    sheet.save(path)
    print("wrote", path)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    if sys.argv[1:] == ["final"]:   # SWITCH_LINES=1: C stacked at 75%, every spread, then the hover
        addon = patch()
        crops = round3(addon, (0.75,), (1, 2, 3, 4, 5, 6, 7), chosen=3)
        crops += round3(addon, (0.75,), (6,), chosen=1, hover=("ns.MOCK2", 2))
        sheet_of(crops, OUT / "sheet_final.png")
        return
    if sys.argv[1:2] == ["round3"]:
        ks = tuple(float(v) for v in sys.argv[2:]) or (0.8, 0.75, 0.7)
        sheet_of(round3(patch(), ks), OUT / "sheet_stacked.png")
        return
    if sys.argv[1:] == ["round2"]:
        sheet_of(round2(patch()), OUT / "sheet_scaled.png")
        return
    addon = patch()
    crops, full = [], None
    for key, v in VARIANTS.items():
        title, lua = v[0], v[1]
        img, span = render(addon, key, lua, page=v[2] if len(v) > 2 else WILDS, hover=v[3] if len(v) > 3 else None)
        img.save(OUT / f"{key}.png")
        print(key, "switch spans x", span)
        crops.append((title, img.crop((0, 600 if "tally" not in key else 520, img.width, img.height))))
        if key == "A_one_row":
            full = img
    key_of = list(VARIANTS)
    w = crops[0][1].width
    h = sum(c.height + 30 for _, c in crops)
    sheet = Image.new("RGB", (w, h), (24, 20, 16))
    d = ImageDraw.Draw(sheet)
    y = 0
    for i, (title, c) in enumerate(crops):
        d.text((12, y + 8), "%s  %s" % (key_of[i], title), fill=(235, 220, 190))
        sheet.paste(c, (0, y + 30))
        y += c.height + 30
    sheet.save(OUT / "sheet.png")
    print("wrote", OUT / "sheet.png")


if __name__ == "__main__":
    main()
