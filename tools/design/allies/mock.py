#!/usr/bin/env python3
"""Mock-ups for the allies circle (docs/design/allies.md).

    WARPATH_WTF="...\\WTF\\Account\\NAME" python tools/design/allies/mock.py

Not drawings: the addon's own Ledger and Settings pages, from a temporary
copy of the working tree with a few lines patched (patch(), below), drawn by
render.py --book's painter. Guild figures are read from the real war log;
allies are made up (there are none yet). Saved data is only read. Output:
tools/out/design/allies/ (git-ignored).
"""
import os
import shutil
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / "tools" / "harness"))
import book_render as B  # noqa: E402
import test_log as T  # noqa: E402

OUT = REPO / "tools" / "out" / "design" / "allies"
WTF = Path(os.environ["WARPATH_WTF"])
CHAR = "Lethality-Starunner"
OLD, NEW = "Thundertotem Waterhole", "EcIipse"
SV = next(WTF.glob(f"*/{CHAR}/SavedVariables/Warpath.lua"))
GL = WTF / "SavedVariables" / "Warpath.lua"


def swap(text, old, new, n=1):
    assert text.count(old) >= 1, old
    return text.replace(old, new) if n == 0 else text.replace(old, new, n)


def patch():
    """A copy of the addon whose guild spread reads ns.MOCK."""
    tmp = Path(tempfile.mkdtemp(prefix="warpath-friends-"))
    shutil.copytree(REPO, tmp / "a", ignore=shutil.ignore_patterns(".git", "tools", "docs", ".claude"))
    d = tmp / "a"
    f = d / "ChronLedgerWilds.lua"
    s = f.read_text(encoding="utf-8")
    s = swap(s, '"The Guild\'s War", CX', 'ns.MOCK.lh, CX')
    s = swap(s, '"The Guild\'s Lands", RCX', 'ns.MOCK.rh, RCX')
    s = swap(s, ':Set("The guild\'s hours"', ':Set(ns.MOCK.hours')
    s = swap(s, '"slain by the guild"', 'ns.MOCK.by')
    s = swap(s, 'Set(r.you, "(you)")', 'Set(r.you, e.tag or "(you)")')
    s = swap(s, "r.you:SetShown(e.me and true or false)\n        if e.me then",
             "r.you:SetShown((e.me or e.tag) and true or false)\n        Book.Color(r.you, e.me and RUBRIC or FADED)\n        if e.me or e.tag then")
    s = swap(s, "Set(r.detail, detail)\n        Put(r.detail", "detail = e.detail or detail\n        Set(r.detail, detail)\n        Put(r.detail")
    s = swap(s, 'r.d:Set(e.deaths, g.fallen, y, "r")',
             'r.d:Set(e.deaths, g.fallen, y, "r")\n        if e.ask then r.k:Hide() r.d:Hide() if ns.MOCK.ask then ns.MOCK.ask(r, e, y, ch, ox, oy) end end')
    s = swap(s, 'P7.kicker:Set((guild.log and "The guild\'s war log" or ("As it reached " .. ctx.who)) .. since,',
             "P7.kicker:Set(ns.MOCK.kicker,")
    s = swap(s, "PlaceEmblem(P7.blades, CX, foot)", "PlaceEmblem(P7.blades, CX, ns.MOCK.foot and 999 or foot)\n    if ns.MOCK.foot then ns.MOCK.foot(F.L, foot) end")
    s = swap(s, '"No word from the guild yet."', 'ns.MOCK.noword or "No word from the guild yet."')
    i = s.index("P7.line:Set(not guild.log and")
    j = s.index("RCX, gl.line", i)
    s = s[:i] + "P7.line:Set(ns.MOCK.line, " + s[j:]
    f.write_text(s, encoding="utf-8", newline="\n")
    f = d / "ChronLedger.lua"
    s = f.read_text(encoding="utf-8")
    s = swap(s, "P.toggle:Set({ Me(), \"All characters\" }, account and 2 or 1, guild and 2 or nil)",
             "if guild and ns.MOCK.seg then P.toggle:Set(ns.MOCK.seg, ns.MOCK.on, nil)\n"
             "    else P.toggle:Set({ Me(), \"All characters\" }, account and 2 or 1, guild and 2 or nil) end\n"
             "    if guild and ns.MOCK.page then P.foot:Count(ns.MOCK.page) P.prev:Set(ns.MOCK.prev) end")
    f.write_text(s, encoding="utf-8", newline="\n")
    f = d / "BookChrome.lua"
    s = f.read_text(encoding="utf-8")
    s = swap(s, "for i = 1, 2 do\n        local h = CreateFrame(\"Button\", nil, f)", "for i = 1, 3 do\n        local h = CreateFrame(\"Button\", nil, f)")
    s = swap(s, "for i = 1, 2 do ws[i] = math.floor(Book.Measure(\"friz\", 17, labels[i]) + 26) end\n    local tw = ws[1] + ws[2] + 2 * W.pad + W.gap",
             "local tw = 2 * W.pad - W.gap\n    for i = 1, #labels do ws[i] = math.floor(Book.Measure(\"friz\", 17, labels[i]) + 26) tw = tw + ws[i] + W.gap end")
    s = swap(s, "for i, h in ipairs(self.halves) do\n        local how = i == dead",
             "for i, h in ipairs(self.halves) do\n        h:SetShown(labels[i] ~= nil)\n        if not labels[i] then break end\n        local how = i == dead")
    f.write_text(s, encoding="utf-8", newline="\n")
    f = d / "Options.lua"
    s = f.read_text(encoding="utf-8")
    s = swap(s, '{ "guild",   "Guild",          "Your war shared with guildmates, and theirs with you" }',
             '{ "guild",   "Sharing",        "Your war shared with your guild and your allies" }')
    i = s.index("    guild = {\n        { \"check\", \"share\"")
    j = s.index("    -- Screenshots has its own layout", i)
    s = s[:i] + SHARING + s[j:]
    f.write_text(s, encoding="utf-8", newline="\n")
    return d


SHARING = '''    guild = {
        { "topic", "Your guild" },
        { "check", "share", "Share with my guild", "Kills, deaths and enemy sightings, both ways. Never your trail. Off: theirs are hidden, not deleted.", after = ShareChanged },
        { "check", "shareHistory", "Share my battle haze", nil, indent = 24, when = Shared },
        { "topic", "Allies" },
        { "check", "allyShare", "Share with allies", "Players you've added, in any guild or none. Kills and deaths, both ways, once you've both agreed. Never your trail." },
        { "check", "allyAlts", "Include my other characters", nil, indent = 24 },
        { "check", "allyOne", "One row for each player", "Off: every character has its own row.", indent = 24 },
        { "check", "allyAsk", "Let other players ask", nil, indent = 24 },
        { "topic", "From both" },
        { "check", "guildChat", "Their kills and deaths in chat" },
    },
'''

# Drawing helpers the mock's own pieces use (real Book and Ledger kit).
KIT = r"""
local Book, LG = ns.Book, ns.ChronLedger
local function Btn(parent, text, x0, y0, w, h, px, rel, ox, oy)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    Book.Box(b, x0, y0, x0 + w, y0 + h, rel, ox, oy)
    local over = CreateFrame("Frame", nil, parent) over:SetAllPoints(parent) over:SetFrameLevel(b:GetFrameLevel() + 3)
    local fs = Book.Str(over, "friz", px or 14, { 255, 209, 0 }) Book.Shadow(fs) Book.Set(fs, text)
    Book.Put(fs, x0 + w / 2, y0 + h / 2 + 5, "m", rel, ox, oy)
end
local function Line(parent, text, x, y, align, px, col)
    local fs = Book.Str(parent, "gari", px or 16, col or Book.FADED2) Book.Set(fs, text) Book.Put(fs, x, y, align or "m")
    return fs
end
"""

ALLIES = r"""
    { name = "Bramwick Stone", class = "WARRIOR", kills = 0, deaths = 0, ask = true, detail = "asks to be your ally" },
    { name = "Rowena Ashby", class = "HUNTER", level = 60, kills = 51, deaths = 22, detail = "online now" },
    { name = "Torvald Grimm", class = "ROGUE", level = 58, kills = 40, deaths = 31, detail = "last heard from yesterday" },
    { name = "Lethality Starunner", class = "WARRIOR", level = 60, kills = 34, deaths = 34, me = true },
    { name = "Isolde Marrow", class = "PRIEST", level = 44, kills = 12, deaths = 9, detail = "online now · in your guild too" },
    { name = "Fennick Ashby", class = "MAGE", level = 41, kills = 7, deaths = 4, detail = "Rowena's other character" },
    { name = "Derelect Armstrong", class = "WARRIOR", level = 30, kills = 3, deaths = 6, detail = "your other character" },
    { name = "Cassia Thorne", kills = 0, deaths = 0, ask = true, wait = true, detail = "asked December 12, no answer yet" },
"""
# the first land and the 20:00 bar take up the difference, so each page adds up
LANDS = """[1434] = { kills = %d, deaths = %d }, [1417] = { kills = 27, deaths = 21 }, [1422] = { kills = 22, deaths = 11 },
    [1440] = { kills = 18, deaths = 16 }, [1423] = { kills = 14, deaths = 7 }, [1448] = { kills = 9, deaths = 6 },
    [1452] = { kills = 6, deaths = 5 }"""
HOURS = "[0]=6,[12]=3,[13]=5,[14]=7,[16]=8,[17]=9,[18]=14,[19]=19,[20]=%d,[21]=21,[22]=14,[23]=7"

ASK = r"""
ask = function(r, e, y, ch, ox, oy)
    if e.wait then return end
    Btn(r.frame, "Accept", 338, y - 15, 70, 24, 13, ch, ox, oy)
    Btn(r.frame, "Decline", 412, y - 15, 70, 24, 13, ch, ox, oy)
end,
"""


def rows(text, drop_asks=False):
    """The made-up rows' totals, then lands and hours that add up to them."""
    import re
    k = sum(int(v) for v in re.findall(r"kills = (\d+)", text))
    d = sum(int(v) for v in re.findall(r"deaths = (\d+)", text))
    return LANDS % (k - 96, d - 66), HOURS % (k - 113)


def real_guild(guild, roster):
    """The war log's rows, lands and hours for a guild this account holds, and its dates."""
    w = T.boot("Lethality", guild=guild, roster=roster, saved=SV, saved_global=GL,
               now=SV.stat().st_mtime, last="Starunner")
    w.run("""for _, z in pairs(ns.db.maps) do z.gmarks = nil end""")  # the log only: old guildmates' pins are the bug
    g = "ns.Ledger.Stats(ns.db, ns.gdb).guild"
    ser = w.eval("""(function() local g = %s local o = { "mates = {" }
        for _, e in ipairs(g.mates) do o[#o+1] = ("{ name = %%q, kills = %%d, deaths = %%d, me = %%s },"):format(e.name, e.kills, e.deaths, tostring(e.me or false)) end
        o[#o+1] = "}, lands = {" for m, l in pairs(g.lands) do o[#o+1] = ("[%%d] = { kills = %%d, deaths = %%d },"):format(m, l.kills, l.deaths) end
        o[#o+1] = "}, hours = {" for h, v in pairs(g.hours) do o[#o+1] = ("[%%d] = %%d,"):format(h, v) end
        o[#o+1] = "}" return table.concat(o) end)()""" % g)
    first = w.eval("date('%%B %%d', %s.first or time())" % g)
    last = w.eval("""(function() local t = 0 for _, o in ipairs(ns.Log.Mem().origins) do for _, s in pairs(o.times) do for _, v in pairs(s) do if v > t then t = v end end end end return date('%B %d', t) end)()""")
    cls = w.eval("(ns.gdb.chars['Lethality-Starunner'] or {}).class")
    n = w.eval("#%s.mates" % g)
    return ser, first, last, cls, n


def page(addon, out, mock, data, section=None, after=None):
    wow, typ = B.boot(SV, GL, "Lethality", SV.stat().st_mtime, "game", addon)
    wow.run(KIT + "ns.MOCK = {" + mock + "}")
    if section:
        wow.run("ns.cfg.allyShare, ns.cfg.allyAlts, ns.cfg.allyAsk = true, true, true")
        B.open_book(wow, "settings", None, section)
    else:
        wow.run("""local real = ns.Ledger.Stats
            ns.Ledger.Stats = function(...) local s = real(...) s.guild = { inGuild = true, log = true, %s } return s end
            ns.ChronLedger.state.page = 7""" % data)
        B.open_book(wow, "ledger")
        wow.run("ns.ChronLedger.state.page = 7 ns.ChronLedger.Invalidate() ns.Chron.Render()")
    if after:
        wow.run(KIT + after)
    img, _ = B.render_book(wow, typ, "shot")
    errs = [str(e) for e in wow.H.errors.values()] if wow.H.errors else []
    if errs:
        print(out, "ERRORS", errs[:3])
    img.save(OUT / out)
    print("wrote", OUT / out)


def order(text):
    """Requests first, then by kills, then those still waiting (as the page would)."""
    import re
    ls = [l for l in text.splitlines() if "name =" in l]
    return "\n".join(sorted(ls, key=lambda l: ("wait = true" in l, "ask = true" not in l, -int(re.search(r"kills = (\d+)", l)[1]))))


# The game's own name popup (StaticPopup) and menu can't be drawn outside the
# client: plain stand-ins, for the words and the place only.
BOX = r"""
local function Box(x0, y0, x1, y1)
    local f = CreateFrame("Frame", nil, ns.Chron.book) f:SetAllPoints(ns.Chron.book) f:SetFrameStrata("TOOLTIP")
    Book.Rect(f, "BACKGROUND", { 150, 120, 60 }, 1, x0 - 2, y0 - 2, x1 + 2, y1 + 2)
    Book.Rect(f, "BORDER", { 18, 15, 13 }, 1, x0, y0, x1, y1)
    return f
end
local function Say(f, t, x, y, al, col, px) local s = Book.Str(f, "friz", px or 16, col or { 255, 209, 0 }) Book.Set(s, t) Book.Put(s, x, y, al or "m") end
"""
POPUP = BOX + r"""
local f = Box(366, 290, 726, 440)
Say(f, "Who should be your ally?", 546, 322)
Say(f, "They'll be asked, and must accept.", 546, 344, "m", { 220, 210, 190 }, 14)
Book.Rect(f, "ARTWORK", { 110, 100, 80 }, 1, 426, 358, 666, 386) Book.Rect(f, "OVERLAY", { 0, 0, 0 }, 1, 427, 359, 665, 385)
local e = CreateFrame("Frame", nil, f) e:SetAllPoints(f) e:SetFrameLevel(f:GetFrameLevel() + 5)
Say(e, "Garrick Vane", 436, 378, "l", { 255, 255, 255 })
Btn(f, "Ask them", 416, 400, 124, 26, 15) Btn(f, "Cancel", 552, 400, 124, 26, 15)
"""
MENU = BOX + r"""
local f = Box(300, 268, 500, 362)
Say(f, "Rowena Ashby", 312, 291, "l") local w = { 255, 255, 255 }
Say(f, "Whisper", 312, 313, "l", w, 15) Say(f, "Hide from my pages", 312, 333, "l", w, 15) Say(f, "Remove ally...", 312, 353, "l", w, 15)
"""
LINK = r"""Btn(ns.Chron.book, "Open my allies", 716, 612, 170, 26, 15)"""


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    addon = patch()
    old, ofirst, olast, cls, on = real_guild(OLD, ["Lethality Starunner"])
    new, nfirst, _, _, _ = real_guild(NEW, ["Lethality Starunner"])
    allies = order(ALLIES)
    adata = "mates = {%s}, lands = {%s}, hours = {%s}" % ((allies,) + rows(allies))
    seg = 'seg = { "Guild", "Allies", "All" }, on = %d,'
    words = """noword = "No word from allies yet.", lh = "Allies at War", rh = "Allied Lands", hours = "Allied hours",
        by = "slain by you and your allies", kicker = "Three allies · one asking", line = "Each ally's war, as they sent it.", """
    foot = """foot = function(L, y) Btn(L, "Add an ally...", 211, y + 18, 170, 26, 15)
        Line(L, "Click a name to whisper, hide or remove them.", 296, y + 66) end,"""
    a = words + ASK + foot + seg % 2
    page(addon, "1_allies.png", a, adata)
    page(addon, "2_add.png", a, adata, after=POPUP)
    page(addon, "3_manage.png", a, adata, after=MENU)
    both = "\n".join(l if "me = true" in l or "your other" in l else l.replace('detail = "', 'tag = "ally", detail = "')
                     for l in allies.splitlines() if "ask = true" not in l)
    both += """
        { name = "Garrick Vane", class = "MAGE", level = 60, kills = 29, deaths = 18, detail = "Member" },
        { name = "Mirabel Thorn", class = "DRUID", level = 60, kills = 23, deaths = 25, detail = "Officer" },"""
    both = order(both)
    page(addon, "4_all.png", """lh = "All at War", rh = "All Our Lands", hours = "All our hours", by = "slain by all of you",
        kicker = "%s and your allies", line = "Guildmates and allies together, each counted once.", foot = function() end,""" % NEW + seg % 3,
         "mates = {%s}, lands = {%s}, hours = {%s}" % ((both,) + rows(both)))
    gwords = """lh = "The Guild's War", rh = "The Guild's Lands", hours = "The guild's hours", by = "slain by the guild", """
    former = """foot = function(L, y)
        LG.Sub(L):Set("Former guilds", 90, y + 46, 498)
        local a = Book.Str(L, "friz", 18, Book.INK) Book.Set(a, "%s") Book.Put(a, 106, y + 76, "l")
        Line(L, "%d riders · %s to %s", 106, y + 94, "l", 14)
        LG.PlaceArrow(LG.Arrow(L, false, function() end), false, 468, y + 62) end,""" % (OLD, on, ofirst, olast)
    page(addon, "5_guild.png", gwords + former + seg % 1 +
         'kicker = "%s · since %s", line = "Every guildmate\'s war, as the guild\'s log holds it.",' % (NEW, nfirst), new)
    page(addon, "6_sharing.png", "", "", section="guild", after=LINK)


if __name__ == "__main__":
    main()
