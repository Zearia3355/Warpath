"""A dungeon page's Loot view: its rows' tooltips show (3.9.0-test14: none did), its text stays inside the margin
and clear of the next word, and a list with more than it shows has a bar of its own (3.10.5).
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

    def test_nothing_on_the_page_runs_past_the_margin_or_into_the_next_word(self):
        self.assertEqual(len(self.find(" rolled, won ")), 2, "a note beside each bar")
        self.assertTrue(self.find("99 to 100"), "the cruellest loss")
        rows = {}
        for s, r in self.strings():
            if r[0] > 594 and r[3] > 200 and len(s) > 1:      # a caption is drawn letter by letter
                self.assertLessEqual(r[2], 980, f"{s!r} runs past the margin")
                rows.setdefault(round(r[3]), []).append((r[0], r[2], s))
        for y, row in rows.items():
            row.sort()
            for (_, x1, a), (x0, _, b) in zip(row, row[1:]):
                self.assertGreaterEqual(x0 - x1, 4, f"{a!r} runs into {b!r}")

    def test_a_list_with_more_than_it_shows_has_its_own_bar(self):
        """Joe 2026-12-22: "how do I scroll down": a red bar at the right edge, on the list that overflows only."""
        won, lost = "ns.ChronDungeons.Frames().rp.lists.won", "ns.ChronDungeons.Frames().rp.lists.lost"
        self.assertEqual(self.w.eval(won + ".n"), 23)
        self.assertTrue(self.w.eval(won + ".s.bar:IsShown()"))
        self.assertFalse(self.w.eval(lost + ".s.bar:IsShown()"), "one row needs no bar")
        self.assertTrue(self.find("Blade 1"))
        self.assertFalse(self.find("Hat 9"), "past the fold")
        for _ in range(12):
            self.w.run(f"local f = {won}.s.frame f:GetScript('OnMouseWheel')(f, -1)")
            self.w.advance(0.5)
        self.assertTrue(self.find("Hat 9"), "the wheel brings the rest up")
        self.assertTrue(self.find("Crown"), "and moves no other list")

    def test_the_runs_are_a_graph_that_answers_the_mouse(self):
        """Joe 2026-12-22: "we lost run vs time graph?", then: under the banners, with stats, interactive."""
        self.w.run("""
            local d = ns.gdb.dgChars[ns.myFull or ns.myName].dg[289]
            local t = d.log[1].t
            d.runs, d.log, d.hist = 60, {}, {}
            for i = 1, 10 do d.log[i] = { t = t - (10 - i) * 86400, len = 2000 + i * 60, clk = 2, bosses = { "Rattlegore" }, kills = 200, gold = 90000 + i, party = {} } end
            for i = 1, 50 do d.hist[i] = ("%d,%d,2,8,0,100000"):format(t - (60 - i) * 86400, 1500 + i * 30) end
            for i = 1, 10 do d.hist[50 + i] = ("%d,%d,2,1,0,90000"):format(d.log[i].t, d.log[i].len) end
            ns.ChronDungeons.Topic('runs') ns.Chron.Render()
            -- the rows over the graph, newest first; the chooser's are the four before them
            function Rows()
                local p, out = ns.ChronDungeons.Frames().lp.pool.row, {}
                for i = 1, p.n do out[i] = p[i] end
                return out
            end""")
        self.assertTrue(self.find("average"))
        self.assertEqual(self.w.eval("#Rows()"), 1 + 4 + 40, "the other drawing, four figures, and as many runs as fit")
        self.assertTrue(self.w.eval("Rows()[1 + 4 + 1].click ~= nil"))
        self.w.run("Rows()[1 + 4 + 3].click()")
        self.assertTrue(self.w.eval("ns.ChronDungeons.state.run == ns.gdb.dgChars[ns.myFull or ns.myName].dg[289].log[8].t"), "a stem opens its run")
        self.assertFalse(self.w.eval("Rows()[2].click"), "the chosen figure has nothing to choose")
        self.w.run("Rows()[4].click()")
        self.assertEqual(self.w.eval("ns.ChronDungeons.state.metric"), "mobs")
        self.assertEqual(self.w.eval("#Rows()"), 1 + 4 + 10, "mobs are known for the runs kept whole")
        self.w.run("Rows()[1].click()")
        self.assertEqual(self.w.eval("ns.ChronDungeons.state.draw"), "bosses")
        self.assertFalse(self.find("average"))
        self.w.run("Rows()[1].click()")
        self.assertTrue(self.find("average"), "and back")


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

    def tip_of(self, first):
        """The tooltip whose first line has this in it, of everything on the page that takes the mouse; or None."""
        self.w.run("""
            local function vis(o) while o do if o.__shown == false then return false end o = o.__parent end return true end
            H_L = nil
            local function walk(o)
                for _, c in ipairs(o.__children or {}) do
                    local on = c.GetScript and c:GetScript('OnEnter')
                    if on and vis(c) and not H_L then
                        GameTooltip:Hide() on(c)
                        if GameTooltip:IsShown() and GameTooltip.L[1]:find('%s') then H_L = GameTooltip.L end
                    end
                    walk(c)
                end
            end
            walk(WarpathChronicle)""" % first)
        n = self.w.eval("H_L and #H_L")
        return n and [self.w.eval(f"H_L[{i}]") for i in range(1, n + 1)]

    def test_an_item_shows_the_games_tooltip_then_everyones_rolls(self):
        lines = self.tip_of("ITEM 13566")
        self.assertIsNotNone(lines, "no tooltip on the item's row")
        self.assertTrue(any("Lethality" in l and "Need 100" in l and "Won" in l for l in lines), lines)

    def test_an_item_the_game_cant_show_still_gets_its_name_and_rolls(self):
        self.w.run("function GameTooltip:SetHyperlink(h) self:Hide() end")
        lines = self.tip_of("^Blade %d")
        self.assertIsNotNone(lines, "a failed item lookup took the whole tooltip with it")
        self.assertTrue(any("Lethality" in l and "Need 100" in l and "Won" in l for l in lines), lines)

    def test_a_bosss_row_shows_its_drops_and_who_won_them(self):
        """Joe 2026-12-22: "tooltip over that should show who won and other roll stuff", wherever drops are shown."""
        self.w.run("""for _, d in ipairs(ns.gdb.dgChars[ns.myFull or ns.myName].dg[289].log[1].drops) do d.boss = 'Rattlegore' end
            ns.gdb.dgChars[ns.myFull or ns.myName].dg[289].log[1].bosses = { 'Rattlegore' }
            ns.gdb.dgChars[ns.myFull or ns.myName].dg[289].bosses = { Rattlegore = 1 }""")
        for topic in ("bosses", "runs"):
            self.w.run(f"ns.ChronDungeons.Open(289) ns.ChronDungeons.Topic('{topic}') ns.Chron.Render()")
            lines = self.tip_of("^Rattlegore")
            self.assertIsNotNone(lines, topic)
            self.assertTrue(any("Crown" in l and "Goonie" in l and "need 100" in l for l in lines), (topic, lines))
            self.assertTrue(any("you 99" in l for l in lines), (topic, "your own losing roll", lines))
            self.assertTrue(any(l.startswith("and ") for l in lines), (topic, "a long list says how many more", lines))


if __name__ == "__main__":
    unittest.main()
