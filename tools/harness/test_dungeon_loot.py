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

    def test_the_runs_are_a_chart_with_a_range(self):
        """Joe 2026-12-22: the battlegrounds' chart style, per run, its history "controllable - like a stock chart"."""
        self.w.run("""
            local d = ns.gdb.dgChars[ns.myFull or ns.myName].dg[289]
            local t = d.log[1].t
            T0 = t
            d.runs, d.log, d.hist = 60, {}, {}
            for i = 1, 10 do d.log[i] = { t = t - (10 - i) * 86400, len = 2000 + i * 60, clk = 2, bosses = { "Rattlegore" }, kills = 200, gold = 90000 + i, party = {} } end
            -- the first 20 lines are from before a line had its mobs
            for i = 1, 50 do d.hist[i] = ("%d,%d,2,8,0,100000%s"):format(t - (60 - i) * 86400, 1500 + i * 30, i > 20 and ",150" or "") end
            for i = 1, 10 do d.hist[50 + i] = ("%d,%d,2,1,0,90000,200"):format(d.log[i].t, d.log[i].len) end
            ST, G = ns.ChronDungeons.state, ns.ChronDungeons.GRAPH
            ns.ChronDungeons.Topic('runs') ns.Chron.Render()
            function Pool(k) return ns.ChronDungeons.Frames().lp.pool[k] or { n = 0 } end
            -- the runs' own hovers, oldest first: the ones that start at the chart's top
            function Runs()
                local p, out = Pool('row'), {}
                for i = 1, p.n do if p[i].by0 == G.top - 1 then out[#out + 1] = p[i] end end
                return out
            end
            local box = ns.Book.Box
            ns.Book.Box = function(o, x0, y0, ...) o.by0 = y0 return box(o, x0, y0, ...) end
            ns.Chron.Render()""")
        ev = self.w.eval
        self.assertEqual(ev("#Runs()"), 60, "every run to start with")
        self.assertTrue(self.find("trend +") or self.find("trend -"), "with its trend")
        self.w.run("ST.span = 25 ns.Chron.Render()")
        self.assertEqual(ev("#Runs()"), 25)
        self.w.run("Runs()[24].click()")
        self.assertEqual(ev("ST.run"), ev("T0 - 86400"), "a run on the chart opens on the right")
        # the wheel shows fewer, or more, up to all of them
        self.w.run("local w = Pool('wheel')[1] w:GetScript('OnMouseWheel')(w, 1)")
        self.assertEqual(ev("#Runs()"), 20)
        self.w.run("for _ = 1, 12 do local w = Pool('wheel')[1] w:GetScript('OnMouseWheel')(w, -1) end")
        self.assertEqual(ev("ST.span"), "all")
        self.assertEqual(ev("#Runs()"), 60)
        self.w.run("for _ = 1, 30 do local w = Pool('wheel')[1] w:GetScript('OnMouseWheel')(w, 1) end")
        self.assertEqual(ev("#Runs()"), 3, "never fewer than three")
        # mobs: known for the whole runs and the lines that have them
        self.w.run("ST.span, ST.metric = 'all', 'mobs' ns.Chron.Render()")
        self.assertEqual(ev("Pool('stroke').n"), 40 - 1 + 1, "the trend, and a line through the 40 runs whose mobs are known")
        # a run's gold is its own, not an hour's
        self.w.run("ST.metric = 'gold' ns.Chron.Render()")
        self.assertTrue(self.find("10g"))
        # the trend, on and off
        n = ev("Pool('stroke').n")
        self.assertTrue(self.find("trend -"), "gold went down: it says by how much")
        self.w.run("ST.trend = false ns.Chron.Render()")
        self.assertEqual(ev("Pool('stroke').n"), n - 1)
        self.w.run("ST.trend = nil")
        # bars, one a run
        self.w.run("ST.graph = 'bars' ns.Chron.Render()")
        self.assertEqual(ev("Pool('engr').n"), 60)
        self.assertFalse(self.w.H.errors and list(self.w.H.errors.values()))

    def test_the_charts_strip_is_dragged(self):
        """The frame on the strip moves, its ends resize it, and it stays put while the page is written again."""
        self.w.run("""
            local d = ns.gdb.dgChars[ns.myFull or ns.myName].dg[289]
            local t = d.log[1].t
            d.runs, d.hist = 61, {}
            for i = 1, 59 do d.hist[i] = ("%d,%d,2,8,0,100000,150"):format(t - (60 - i) * 86400, 1500 + i * 30) end
            ST, G = ns.ChronDungeons.state, ns.ChronDungeons.GRAPH
            ST.span = 10 ns.ChronDungeons.Topic('runs') ns.Chron.Render()
            H = ns.ChronDungeons.Frames().lp.pool.strip[1]
            H.GetLeft = function() return 0 end
            H.GetEffectiveScale = function() return 1 end
            DOWN, CX = true, 0
            IsMouseButtonDown = function() return DOWN end
            GetCursorPosition = function() return CX, 0 end
            -- the cursor over run k from the newest (1 = the newest)
            function At(k) CX = (G.s1 - (k - 0.5) * (G.s1 - G.s0) / 60 - G.s0 + G.grip + 2) / 1.2 end
            function Edge(k) CX = (G.s1 - k * (G.s1 - G.s0) / 60 - G.s0 + G.grip + 2) / 1.2 end
            function Press() DOWN = true H:GetScript('OnMouseDown')(H, 'LeftButton') end
            function Step() local f = H:GetScript('OnUpdate') if f then f(H, 0.02) end end""")
        ev = self.w.eval
        self.assertEqual(ev("H.total"), 60)
        self.w.run("At(5) Press() At(25) Step()")
        self.assertEqual((ev("ST.span"), ev("ST.skip")), (10, 20), "the frame follows the mouse")
        self.assertTrue(ev("H:IsShown() and H.drag ~= nil"), "and is still held")
        self.w.run("At(500) Step()")
        self.assertEqual(ev("ST.skip"), 50, "as far as the first run")
        self.w.run("DOWN = false Step()")
        self.assertTrue(ev("H.drag == nil and H:GetScript('OnUpdate') == nil"), "let go")
        self.w.run("ST.skip = 0 ns.Chron.Render() Edge(10) Press() Edge(30) Step()")
        self.assertEqual((ev("ST.span"), ev("ST.skip")), (30, 0), "the older end shows more")
        self.w.run("DOWN = false Step() Edge(0) Press() Edge(12) Step() DOWN = false Step()")
        self.assertEqual((ev("ST.span"), ev("ST.skip")), (18, 12), "the newer end leaves the latest out")
        self.w.run("At(50) Press() DOWN = false Step()")
        self.assertGreater(ev("ST.skip"), 30, "a click on the strip brings the frame there")
        # with every run shown, a drag across the strip picks the runs it crosses
        self.w.run("ST.span, ST.skip = nil, 0 ns.Chron.Render() At(30) Press() Step()")
        self.assertIsNone(ev("ST.span"), "a click alone picks nothing")
        self.w.run("At(11) Step() DOWN = false Step()")
        self.assertEqual((ev("ST.span"), ev("ST.skip")), (20, 10))
        # what the mouse is over lights up
        self.w.run("Edge(10) H:GetScript('OnEnter')(H)")
        self.assertEqual((ev("H.part"), ev("H.lit:IsShown()")), ("new", True))
        self.w.run("At(20) H:GetScript('OnUpdate')(H)")
        self.assertEqual(ev("H.part"), "all")
        self.w.run("H:GetScript('OnLeave')(H)")
        self.assertFalse(ev("H.lit:IsShown() or H:GetScript('OnUpdate') ~= nil"))

    def test_a_table_sorts_by_its_heads(self):
        """Joe 2026-12-22: "are the tables in the dungeons tab not sortable"; and whole names in the Party tab."""
        self.w.run("""
            local d = ns.gdb.dgChars[ns.myFull or ns.myName].dg[289]
            local t = d.log[1].t
            local function P(name, full) return { name = name, full = full, class = "MAGE" } end
            d.runs, d.hist = 3, nil
            d.log = {
                { t = t - 200, len = 3000, clk = 2, bosses = { "Rattlegore" }, deaths = 5, gold = 300, party = { P("Zed", "Zed Alpha"), P("Ann", "Ann Omega") } },
                { t = t - 100, len = 1000, clk = 2, bosses = {}, gold = 100, party = { P("Zed") } },
                { t = t, len = 2000, clk = 2, bosses = { "Rattlegore", "Vectus" }, deaths = 1, gold = 200, party = { P("Zed", "Zed Alpha") } } }
            ST, DG = ns.ChronDungeons.state, ns.ChronDungeons
            function Click(head)      -- the head's own hover, by its tooltip
                local p = DG.Frames().rp.pool.row
                for i = 1, p.n do
                    GameTooltip.L, GameTooltip.own, GameTooltip.on = {}, UIParent, false
                    if p[i].click and p[i].tip then p[i].tip() if GameTooltip.L[1] == "Sort by " .. head then p[i].click() return true end end
                end
            end""")
        self.w.run(CLIENT_TOOLTIP)
        ev = self.w.eval
        rows = """(function() local l, out = DG.Frames().rp.lists.%s, {}
            for _, r in ipairs(l.rows) do if r.i then out[r.i] = r.pen.pool.tfriz13[%d]:GetText() end end return table.concat(out, ' ') end)()"""
        self.w.run("DG.Topic('runs') ns.Chron.Render()")
        time = rows % ("runs", 2)
        self.assertEqual(ev(time), "33m 17m 50m", "newest first")
        self.assertTrue(ev("Click('time')"))
        self.assertEqual(ev(time), "50m 33m 17m")
        self.w.run("Click('time')")
        self.assertEqual(ev(time), "17m 33m 50m", "then the other way")
        self.w.run("Click('time')")
        self.assertEqual(ev(time), "33m 17m 50m", "then as it was")
        self.w.run("Click('deaths')")
        self.assertEqual(ev(time), "50m 33m 17m", "a run with no count comes last")
        self.w.run("Click('deaths')")
        self.assertEqual(ev(time), "33m 50m 17m", "both ways")
        self.w.run("ST.sort = {} DG.Topic('with') ns.Chron.Render()")
        name = rows % ("with", 1)
        self.assertEqual(ev(name), "Zed Alpha Ann Omega", "a first name alone is the one companion who has it")
        self.w.run("Click('name')")
        self.assertEqual(ev(name), "Ann Omega Zed Alpha")
        # Joe 2026-12-22: "why doesn't Lethality Starunner show up on the everyone filter": your own character,
        # by all its runs, wherever your characters are together; not on its own record
        self.w.run("""
            local P = getmetatable(DG.Frames().rp)
            local title = P.Title
            function P.Title(pen, text, kick, ...) if pen == DG.Frames().rp then KICK = kick end return title(pen, text, kick, ...) end
            ST.sort = {} ST.who = 'circles' ns.Chron.Render()""")
        me = ev("ns.DisplayName(ns.myFull or ns.myName)")
        self.assertEqual(ev(name), f"{me} Zed Alpha Ann Omega")
        self.assertEqual(ev("KICK"), "2 companions in 3 runs", "but is no companion")
        self.w.run("ST.who = 'all' ns.Chron.Render()")
        self.assertIn(me, ev(name))
        self.w.run("ST.who = 'me' ns.Chron.Render()")
        self.assertNotIn(me, ev(name))
        self.assertFalse(self.w.H.errors and list(self.w.H.errors.values()))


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
        self.assertIn("Need", lines)
        self.assertTrue(any("You" in l and "100  Won" in l for l in lines), lines)

    def test_an_item_the_game_cant_show_still_gets_its_name_and_rolls(self):
        self.w.run("function GameTooltip:SetHyperlink(h) self:Hide() end")
        lines = self.tip_of("^Blade %d")
        self.assertIsNotNone(lines, "a failed item lookup took the whole tooltip with it")
        self.assertTrue(any("You" in l and "100  Won" in l for l in lines), lines)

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


class CalledItems(unittest.TestCase):
    """Items called for /rolls stand with the boss they fell from (Deeds.OnCall)."""
    strings, tip_of = DungeonRollsFit.strings, DungeonItemTips.tip_of

    def setUp(self):
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde")
        self.w.run(SEED)
        self.w.run(CLIENT_TOOLTIP)
        self.w.run("""local d = ns.gdb.dgChars[ns.myFull or ns.myName].dg[289]
            local run, me = d.log[1], (ns.myFull or ns.myName):gsub('-', ' ')
            run.bosses, d.bosses = { 'Rattlegore' }, { Rattlegore = 1 }
            local L = function(id, n) return "|cnIQ4:|Hitem:" .. id .. "::|h[" .. n .. "]|h|r" end
            run.drops = nil
            local many = { "Goonie Guuguu;ROGUE;96;100;4,90", "Sarah Park;MAGE;96;100;4,12" }
            for i = 3, 33 do many[i] = "Raider R" .. i .. ";MAGE;" .. (90 - i) .. ";100;" end
            many[34], many[35] = me .. ";DRUID;2;100;", "Speen Spunt;PALADIN;99;99;"
            run.calls = {
                { t = run.t + 5, item = L(1, "Head"), q = 4, boss = "Rattlegore", n = 35, roll = 2, all = many },
                { t = run.t + 6, item = L(2, "Drape"), q = 4, boss = "Rattlegore", n = 2, roll = 40, winner = "Sarah Park", wclass = "MAGE",
                  all = { "Sarah Park;MAGE;77;100;", me .. ";DRUID;40;100;" } } }""")
        B.open_book(self.w, "dungeons")

    def page(self, topic):
        self.w.run(f"ns.ChronDungeons.Open(289) ns.ChronDungeons.Topic('{topic}') ns.Chron.Render()")

    def test_the_boss_has_them_with_everyones_rolls(self):
        for topic in ("bosses", "runs"):
            self.page(topic)
            lines = self.tip_of("^Rattlegore")
            self.assertIsNotNone(lines, topic)
            text = " ".join(lines)
            for want in ("Head", "35 rolls", "Goonie 96, then 4, 90", "you 2", "Drape", "Sarah", "77", "you 40"):
                self.assertIn(want, text, topic)
            self.assertNotIn("nobody", text)

    def test_the_loot_tab_has_them_and_says_whose_it_does_not_know(self):
        self.w.run("""local run = ns.gdb.dgChars[ns.myFull or ns.myName].dg[289].log[1]
            local me = (ns.myFull or ns.myName):gsub('-', ' ')
            table.insert(run.calls, { t = run.t + 9, item = "|cnIQ4:|Hitem:3::|h[Ring]|h|r", q = 4, boss = "Rattlegore", n = 0, all = {}, winner = me, wclass = "DRUID", me = true })""")
        self.page("loot")
        for want in ("Drape", "Head", "Ring", "unknown"):
            self.assertTrue(self.find(want), want)
        self.assertFalse(self.find("nobody"))
        self.assertFalse(self.find(" rolled, won "), "and no Need or Greed was counted")
        self.assertIn("77  Won", " ".join(self.tip_of("^ITEM 2") or self.tip_of("^Drape") or []))
        self.assertIn("without a /roll", " ".join(self.tip_of("^ITEM 3") or self.tip_of("^Ring") or []))

    find = DungeonRollsFit.find


class RollMonths(unittest.TestCase):
    """The Record's rolls by month, at the longest figures it can hold."""
    strings, tip_of = DungeonRollsFit.strings, DungeonItemTips.tip_of

    def setUp(self):
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde", at=1822000000)       # late September 2027
        self.w.run(SEED)
        self.w.run(CLIENT_TOOLTIP)
        self.w.run("""local rl = ns.gdb.dgChars[ns.myFull or ns.myName].rolls
            rl.need, rl.greed = { n = 999, sum = 1, won = 888 }, { n = 88888, sum = 1, won = 9999 }
            rl.counted = { need = { n = 999, won = 888 }, greed = { n = 88888, won = 9999 } }
            local function M(a, b, c, d) return { need = { n = a, won = b }, greed = { n = c, won = d } } end
            rl.months = { earlier = M(888, 888, 9999, 9999), ["2026-12"] = M(888, 888, 8888, 8888), ["2027-08"] = M(0, 0, 40, 4), ["2027-09"] = M(888, 444, 8888, 2222) }
            rl.cruel, rl.robbery, rl.dry, rl.hot = { roll = 98, beat = 100 }, { roll = 19, beat = 2 }, 18, 3""")
        B.open_book(self.w, "dungeons")
        self.w.run("ns.ChronDungeons.state.who = 'me' ns.ChronDungeons.Open(nil) ns.Chron.Render()")

    def test_the_longest_figures_stay_clear_of_the_bars(self):
        got = []
        for s, r in self.strings():
            if len(s) > 1 and r[3] < 20 and any(k in s for k in (" of ", "none", "September", "August", "Dec 2026", "Earlier")) and r[0] < 500:
                got.append((r[0], r[2], s))
        rows = [sorted(got[i:i + 3]) for i in range(0, len(got), 3)]
        self.assertEqual(len(rows), 4)
        self.assertEqual([r[0][2] for r in rows], ["September", "August", "Dec 2026", "Earlier"], "newest first, undated last")
        for name, need, greed in rows:
            # the bars stand at 186 to 222 and 314 to 390
            self.assertLessEqual(name[1], 182, name)
            self.assertGreaterEqual(need[0], 226, need)
            self.assertGreaterEqual(greed[0], 394, greed)
            self.assertLessEqual(greed[1], 482, greed)

    def test_a_row_has_the_month_and_the_old_records(self):
        lines = self.tip_of("^Loot rolls, September 2027")
        self.assertIsNotNone(lines, "no tooltip on a month")
        text = " ".join(lines)
        for want in ("Need won", "444 of 888", "won 3 in a row", "lost 18 in a row", "98 lost to 100", "19 beat 2"):
            self.assertIn(want, text)


if __name__ == "__main__":
    unittest.main()
