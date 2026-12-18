"""A dungeon page's Loot view. Its rows' tooltips show (3.9.0-test14: none did), and "Your rolls here" (Loot view) stays inside the page's margin (3.9.0-test14: the
Need bar's "100% won · 1 rolled" ran to the page's edge and "Luckiest win  won on an 80" past it).
Measured at the widths the game draws, with the longest figures a dungeon can hold."""
import sys, os, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import book_render as B

SEED = r"""
local me = ns.myFull or ns.myName
local t = time() - 3600
local L = function(q, id, n) return "|cnIQ" .. q .. ":|Hitem:" .. id .. "::|h[" .. n .. "]|h|r" end
local drops = {}
-- Greed: twelve rolls, every one won (the widest note, "100% won · 12 rolled")
for i = 1, 12 do drops[#drops + 1] = { item = L(2, 133440 + i, "Hat " .. i), q = 2, me = true, winner = me, wclass = "DRUID",
    wroll = 100, wkind = "greed", roll = 100, kind = "greed" } end
-- Need: eleven won on a 100 and one lost on a 99 to a 100: the widest loss
-- and the widest luckiest win on one row
for i = 1, 11 do drops[#drops + 1] = { item = L(3, 135660 + i, "Blade " .. i), q = 3, me = true, winner = me, wclass = "DRUID",
    wroll = 100, wkind = "need", roll = 100, kind = "need" } end
drops[#drops + 1] = { item = L(3, 135690, "Crown"), q = 3, winner = "Goonie Guuguu", wclass = "ROGUE",
    wroll = 100, wkind = "need", roll = 99, kind = "need" }
ns.gdb.dgChars = { [me] = { class = "DRUID",
  dg = { [289] = { name = "Scholomance", runs = 1, secs = 2100, best = 2100, bestAt = t, bosses = {}, kills = 1, deaths = 0, first = t, last = t,
    log = { { t = t, len = 2100, bosses = {}, party = {}, drops = drops } } } },
  rolls = { need = { n = 0, sum = 0, won = 0 }, greed = { n = 0, sum = 0, won = 0 } }, mates = {}, kept = {}, notes = {} } }
"""


class DungeonRollsFit(unittest.TestCase):
    def setUp(self):
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde")
        self.w.run(SEED)
        B.open_book(self.w, "dungeons")
        self.w.run("ns.ChronDungeons.Open(289) ns.ChronDungeons.Topic('loot') ns.Chron.Render()")
        self.tree = B.Tree(self.w, self.w.lua.globals()["WarpathChronicle"], self.typ)

    def strings(self):
        """Every shown string on the page: (text, (left, top, right, baseline)) in the page's px, as Book.Put placed it."""
        self.w.run("""
            S = {}
            local function vis(o) while o do if o.__shown == false then return false end o = o.__parent end return true end
            local function walk(o)
                for _, c in ipairs(o.__children or {}) do
                    if c.__kind == "FontString" then
                        if c.bx and c.__text and c.__text ~= "" and vis(c) then
                            local w = ns.Book.Wpx(c)
                            local j = c:GetJustifyH()
                            local l = j == "RIGHT" and c.bx - w or j == "CENTER" and c.bx - w / 2 or c.bx
                            S[#S + 1] = { c.__text, l, c.by - (c.bpx or 12), l + w, c.by }
                        end
                    else walk(c) end
                end
            end
            walk(WarpathChronicle)""")
        n = self.w.eval("#S")
        return [(self.w.eval(f"S[{i}][1]"), tuple(self.w.eval(f"S[{i}][{k}]") for k in (2, 3, 4, 5))) for i in range(1, n + 1)]

    def find(self, text):
        return [r for s, r in self.strings() if text in s]

    def test_the_notes_and_the_luckiest_win_end_inside_the_margin(self):
        x1 = self.w.eval("ns.ChronDungeons.PAGE.hist.x1")
        notes = self.find("rolled")
        self.assertEqual(len(notes), 2, "a note beside each bar")
        for r in notes:
            self.assertLessEqual(r[2], x1 + 0.5, "a bar's note runs past the margin")
        for s, r in self.strings():
            if r[0] > 594 and r[3] > 480:
                self.assertLessEqual(r[2], x1 + 0.5, f"{s!r} runs past the margin")

    def test_the_luckiest_win_stays_clear_of_the_cruellest_loss(self):
        # the widest loss, "99 lost to 100", beside a luckiest win of 100
        cruel = max(self.find(" lost to "), key=lambda r: r[2])
        row = [r for s, r in self.strings() if abs(r[3] - cruel[3]) < 1 and r[0] > cruel[2]]
        self.assertTrue(row, "the luckiest win shares the loss's row")
        self.assertGreaterEqual(min(r[0] for r in row) - cruel[2], 8, "under 8 px between the pair")
    def test_the_loot_tables_heads_and_columns_stay_apart(self):
        # test14: the ROLL and YOURS heads touched. Heads 10 px apart; a column's
        # widest cell ("greed 100", a cut winner's name) 8 px clear of the next
        self.w.run("""
            local C, h, fs = ns.ChronDungeons.LOOTCOLS, ns.ChronLedger.Head(UIParent, 10, ns.Book.FADED), ns.Book.Str(UIParent, 'friz', 13, ns.Book.INK)
            local function span(x, w, al) if al == 'r' then return x - w, x end return x, x + w end
            S = {}
            for i, c in ipairs(C) do
                local l, r = span(c[2], h:Set(c[1], 0, 0, 'l'), c[3])
                S[i] = { hl = l, hr = r }
            end
            ns.Book.Set(fs, 'greed 100') S[3].cl = C[3][2] - ns.Book.Wpx(fs)
            S[1].cr, S[2].cr = C[1][2] + C[1][4], C[2][2] + C[2][4]
        """)
        for i in (1, 2, 3):
            gap = self.w.eval(f"S[{i + 1}].hl - S[{i}].hr")
            self.assertGreaterEqual(gap, 10, f"heads {i} and {i + 1} are {gap:.1f} px apart")
        self.assertGreaterEqual(self.w.eval("ns.ChronDungeons.LOOTCOLS[2][2]") - self.w.eval("S[1].cr"), 10)
        self.assertGreaterEqual(self.w.eval("S[3].cl") - self.w.eval("S[2].cr"), 8, "a winner's name runs into the widest roll")

# The client's GameTooltip as far as these tips need it: hiding it drops its
# owner; with no owner, lines and Show do nothing; SetHyperlink fills it from
# an "item:..." link and, given anything else (test14: the whole coloured
# link), hides it. An empty tooltip doesn't show.
CLIENT_TOOLTIP = r"""
local T = GameTooltip
T.L, T.own, T.on = {}, nil, false
function T:SetOwner(o) self.own, self.L, self.on = o, {}, false end
function T:GetOwner() return self.own end
function T:Hide() self.on, self.own, self.L = false, nil, {} end
function T:IsShown() return self.on end
function T:ClearLines() self.L = {} end
function T:NumLines() return #self.L end
function T:AddLine(t) if self.own then self.L[#self.L + 1] = tostring(t) end end
function T:AddDoubleLine(a, b) if self.own then self.L[#self.L + 1] = tostring(a) .. " | " .. tostring(b) end end
function T:Show() if self.own and #self.L > 0 then self.on = true end end
function T:SetHyperlink(h)
    if type(h) ~= "string" or not h:match("^item:%d+") then self:Hide() return end
    self.L = { "ITEM " .. h:match("^item:(%d+)") }
end
"""


class DungeonItemTips(unittest.TestCase):
    def setUp(self):
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde")
        self.w.run(SEED)
        self.w.run(CLIENT_TOOLTIP)
        B.open_book(self.w, "dungeons")
        self.w.run("ns.ChronDungeons.Open(289) ns.ChronDungeons.Topic('loot') ns.Chron.Render()")

    def hover_row(self, k):
        """Hover the Loot table's k-th row; the tooltip's lines, or None if it didn't show."""
        self.w.run("""
            local function vis(o) while o do if o.__shown == false then return false end o = o.__parent end return true end
            HOT = nil
            local function walk(o)
                for _, c in ipairs(o.__children or {}) do
                    if c.__kind == "FontString" and c.__text == "Hat 1" and vis(c) then
                        local n = 0     -- the table's shown hot areas, row by row
                        for _, h in ipairs(o.__children) do
                            if h.__kind == "Button" and vis(h) then n = n + 1 if n == """ + str(k) + """ then HOT = HOT or h end end
                        end
                    end
                    walk(c)
                end
            end
            walk(WarpathChronicle)""")
        self.assertIsNotNone(self.w.eval("HOT"), f"no row {k}")
        self.w.run("HOT:GetScript('OnEnter')(HOT)")
        if not self.w.eval("GameTooltip:IsShown()"):
            return None
        n = self.w.eval("#GameTooltip.L")
        return [self.w.eval(f"GameTooltip.L[{i}]") for i in range(1, n + 1)]

    def test_an_item_shows_the_games_tooltip_then_everyones_rolls(self):
        lines = self.hover_row(1)
        self.assertIsNotNone(lines, "no tooltip on the item's row")
        self.assertEqual(lines[0], "ITEM 133441")
        self.assertTrue(any("Lethality" in l and "Greed 100" in l and "Won" in l for l in lines), lines)

    def test_an_item_the_game_cant_show_still_gets_its_name_and_rolls(self):
        self.w.run("local set = GameTooltip.SetHyperlink function GameTooltip:SetHyperlink(h) self:Hide() end")
        lines = self.hover_row(2)
        self.assertIsNotNone(lines, "a failed item lookup took the whole tooltip with it")
        self.assertEqual(lines[0], "Hat 2")
        self.assertTrue(any("Lethality" in l and "Greed 100" in l and "Won" in l for l in lines), lines)


if __name__ == "__main__":
    unittest.main()
