"""Replay events (3.9.0): dungeon runs, battleground matches, levels, gear, rolls and quests on a replay."""
import sys, os, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

# Elwynn (1429) then Westfall (1436): a walk, a dungeon in the gap, a walk on.
SEED = r'''
local Plan = ns.ReplayPlan
local T = 1765000000
H.T = T
local function walk(z, x0, y0, x1, y1, t0, t1)
    local p = {}
    for i = 0, 20 do
        local f = i / 20
        p[#p + 1] = { x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, t0 + (t1 - t0) * f }
    end
    return { z = z, k = "w", p = p }
end
function H.src(extra)
    local src = { strokes = {
            walk(1429, 0.30, 0.60, 0.45, 0.55, T, T + 900),
            walk(1429, 0.45, 0.55, 0.60, 0.50, T + 900 + 3600, T + 900 + 3600 + 900),
        }, events = {}, deeds = {}, inside = {}, trips = {}, title = "t", day = "1 December" }
    for k, v in pairs(extra or {}) do src[k] = v end
    return src
end
'''

class ReplayDeeds(unittest.TestCase):
    def setUp(self):
        self.w = harness.Wow()
        self.w.login()
        self.w.run("H = __H")
        self.w.run(SEED)

    def lua(self, code):
        return self.w.eval(code)

    def build(self, deeds_lua):
        self.w.run(r'''
local Plan, T = ns.ReplayPlan, H.T
local run = { kind = "run", t = T + 905, stop = T + 905 + 3500, z = 1429, n = "The Deadmines", dg = 36,
    count = 2, last = "Edwin VanCleef", deaths = 1,
    bosses = { { n = "Rhahk'Zor", t = T + 1300 }, { n = "Edwin VanCleef", t = T + 4000 } } }
local deeds = { run,
    { kind = "lvl", t = T + 300, z = 1429, lvl = 21 },
    { kind = "quest", t = T + 450, z = 1429, n = "The Defias Brotherhood", quiet = true },
    { kind = "gear", t = T + 5000, z = 1429, n = "Cruel Barb", link = "|cff0070dd|Hitem:5191::|h[Cruel Barb]|h|r", slot = 16, ilvl = 24, was = 19 },
}
''' + deeds_lua + r'''
local inside = {}
for _, d in ipairs(deeds) do if d.kind == "run" or d.kind == "bg" then inside[#inside + 1] = d end end
H.S = Plan.Build(H.src({ deeds = deeds, inside = inside }))
''')
        return self.w

    def test_run_card_replaces_the_later_jump(self):
        self.build("")
        kinds = self.lua("(function() local o = {} for _, h in ipairs(H.S.hops) do o[#o+1] = h.kind end return table.concat(o, ',') end)()")
        self.assertNotIn("later", kinds)
        run_hold = self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then return e.u1 - e.u end end end)()")
        self.assertAlmostEqual(run_hold, 2.6 + 0.55 * 2, places=3)

    def test_deeds_in_time_order_and_placed_on_the_trail(self):
        self.build("")
        order = self.lua("(function() local o = {} for _, e in ipairs(H.S.deeds) do o[#o+1] = e.kind end return table.concat(o, ',') end)()")
        self.assertEqual(order, "lvl,quest,run,gear")
        ok = self.lua("(function() for _, e in ipairs(H.S.deeds) do if not (e.px and e.py and e.u) then return false end end return true end)()")
        self.assertTrue(ok)
        # the run sits at the door: the last step before it
        same = self.lua("(function() local s = H.S.st[1] local q = s.p[#s.p] for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then return e.px == q[1] and e.py == q[2] end end end)()")
        self.assertTrue(same)

    def test_a_deed_inside_a_run_does_not_walk_the_gap(self):
        # a roll won inside the run: the clock jumps to it, not an hour at walking pace
        self.build('''deeds[#deeds + 1] = { kind = "roll", t = T + 3000, z = 1429, n = "Thing", link = "[Thing]", roll = 97, how = "need" }''')
        gap = self.lua("(function() local r, o for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then r = e elseif e.kind == 'roll' then o = e end end return o.u - r.u1 end)()")
        self.assertLess(gap, 0.25)

    def test_quiet_quest_does_not_stop_the_clock(self):
        self.build("")
        span = self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.kind == 'quest' then return e.u1 - e.u end end end)()")
        self.assertEqual(span, 0)
        loud = self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.kind == 'lvl' then return e.u1 - e.u end end end)()")
        self.assertGreater(loud, 1)

    def test_words(self):
        self.build("")
        w = self.lua("(function() local H2 = ns.ReplayHud for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then local a, b, c = H2.DeedWords(e) return a .. '|' .. c end end end)()")
        big, small = w.split("|", 1)
        self.assertEqual(big, "THE DEADMINES")
        self.assertIn("58 minutes inside", small)
        self.assertIn("2 bosses", small)
        self.assertIn("Edwin VanCleef slain", small)
        self.assertIn("1 fall", small)
        g = self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.kind == 'gear' then local a, b, c = ns.ReplayHud.DeedWords(e) return a .. '|' .. b .. '|' .. c end end end)()")
        self.assertTrue(g.startswith("Cruel Barb|#0070dd|Kept on"), g)
        self.assertIn("main hand", g)
        self.assertIn("item level 24, was 19", g)

    def test_from_campaign_reads_deeds_and_matches(self):
        w = self.w
        w.run(r'''
local T = H.T
local db = ns.db
db.deeds = {
    { k = "run", t = T + 905, stop = T + 4405, kind = "run", z = 1429, dg = 36, name = "The Deadmines", bosses = 1, last = "Edwin VanCleef", deaths = 0 },
    { k = "boss", t = T + 4000, z = 1429, dg = 36, name = "Edwin VanCleef" },
    { k = "run", t = T + 5000, stop = T + 5100, kind = "peek", z = 1429, dg = 36, name = "The Deadmines" },
    { k = "lvl", t = T + 200, z = 1429, lvl = 21 },
    { k = "roll", t = T + 3000, z = 1429, item = "|cff1eff00|Hitem:1::|h[Thing]|h|r", roll = 97, kind = "need", dg = 36 },
    { k = "quest", t = T + 99999, z = 1429, name = "Too late" },
}
local b = ns.Battle.Store()
b.matches = { { at = T + 6000, len = 1500, over = T + 7600, bg = "AB", res = "won", honor = 312, score = { 2000, 1450 } } }
H.c = { start = T, stop = T + 9000, kl = {}, dl = {} }
db.campaigns = db.campaigns or {}
table.insert(db.campaigns, H.c)
H.src2 = ns.ReplayPlan.FromCampaign(H.c)
''')
        kinds = self.lua("(function() local o = {} for _, e in ipairs(H.src2.deeds) do o[#o+1] = e.kind end table.sort(o) return table.concat(o, ',') end)()")
        self.assertEqual(kinds, "bg,lvl,roll,run")   # the peek and the late quest are left out
        self.assertEqual(self.lua("#H.src2.inside"), 2)
        self.assertEqual(self.lua("(function() for _, e in ipairs(H.src2.deeds) do if e.kind == 'bg' then return e.n end end end)()"), "Arathi Basin")
        self.assertEqual(self.lua("(function() for _, e in ipairs(H.src2.deeds) do if e.kind == 'run' then return e.bosses[1].n end end end)()"), "Edwin VanCleef")
        # a friend's campaign without deeds of its own shows none of yours
        self.assertEqual(self.lua("#ns.ReplayPlan.FromCampaign({ start = H.T, stop = H.T + 9000 }).deeds"), 0)

    def test_plays_through_with_cards_and_pins(self):
        self.build('''deeds[#deeds + 1] = { kind = "roll", t = T + 4700, z = 1429, n = "Thing", link = "[Thing]", roll = 97, how = "need" }
deeds[#deeds + 1] = { kind = "bg", t = T + 5100, stop = T + 5200, n = "Arathi Basin", bg = "AB", res = "won", score = { 2000, 1450 } }''')
        w = self.w
        w.run(r'''
local R, Plan = ns.Replay, ns.ReplayPlan
R.Play({ src = H.src(), S = H.S })
H.seen = {}
for _, e in ipairs(H.S.deeds) do
    local u = e.u + (e.quiet and 0.5 or (e.u1 - e.u) / 2)
    local x, y, wd, f = Plan.Shot(H.S, u)
    local o = ns.ReplayDraw.Frame(u, { x = x, y = y, w = wd })
    ns.ReplayHud.Frame(H.S, u, o, f)
    local words = {}
    for _, wf in ipairs(ns.ReplayHud.V.words.list) do
        if wf:IsShown() and wf.fs:GetText() then words[#words + 1] = wf.fs:GetText() end
    end
    H.seen[e.kind] = table.concat(words, "|")
    -- the moment's art: which textures show, on the HUD and on the map
    local art = {}
    local hv = ns.ReplayHud.V
    for _, p in ipairs({ hv.mBack, hv.mArt, hv.mTop, ns.ReplayDraw.V.add }) do
        for i = 1, p.last do
            local t = p.list[i]:GetTexture()
            if type(t) == "string" then art[#art + 1] = t:match("([^\\]+)$") end
        end
    end
    H.art = H.art or {}
    H.art[e.kind] = table.concat(art, "|")
    H.toast = H.toast or {}
    H.toast[e.kind] = hv.toast:IsShown()
end
''')
        self.assertIn("THE DEADMINES", self.lua("H.seen.run"))
        self.assertIn("Edwin VanCleef", self.lua("H.seen.run"))
        self.assertIn("LEVEL 21", self.lua("H.seen.lvl"))
        self.assertIn("Cruel Barb", self.lua("H.seen.gear"))
        # Joe, round 2: each moment has art of its own
        self.assertIn("Defias", self.lua("H.seen.quest"))          # a quest pops its "?" and its name
        self.assertIn("Quest complete: The Defias Brotherhood", self.lua("H.seen.quest"))
        self.assertIn("quest", self.lua("H.art.quest").split("|"))
        run = self.lua("H.art.run").split("|")
        self.assertIn("plate-dg", run)                         # dungeons: the green roundel
        self.assertIn("dungeon-cards", run)                        # the Deadmines' own emblem
        bg = self.lua("H.art.bg").split("|")
        self.assertIn("fields", bg)                                 # Arathi Basin's sheaf
        self.assertIn("plate-bg", bg)                               # battlegrounds: the red shield
        self.assertEqual(bg.count("faction"), 2)                    # both sides' banners
        self.assertTrue(self.lua("H.toast.gear"))                   # gear and rolls: the loot toast
        self.assertTrue(self.lua("H.toast.roll"))
        self.assertFalse(self.lua("H.toast.run"))
        self.assertIn("beam", self.lua("H.art.lvl").split("|"))     # the ding's column of light
        # one moment at a time (art director): a quest whose pop runs into a
        # louder deed is cut short, so nothing of it shows under the next
        w.run(r'''
local S = H.S
local q, l
for _, e in ipairs(S.deeds) do if e.kind == "quest" then q = e elseif e.kind == "lvl" then l = e end end
q.u = l.u - 0.5
local u = l.u + 0.2
local x, y, wd, f = ns.ReplayPlan.Shot(S, u)
local o = ns.ReplayDraw.Frame(u, { x = x, y = y, w = wd })
ns.ReplayHud.Frame(S, u, o, f)
H.cut = {}
for _, wf in ipairs(ns.ReplayHud.V.words.list) do
    if wf:IsShown() and wf.fs:GetText() then H.cut[#H.cut + 1] = wf.fs:GetText() end
end
H.cut = table.concat(H.cut, "|")
''')
        self.assertNotIn("Quest complete", self.lua("H.cut"))
        self.assertIn("LEVEL 21", self.lua("H.cut"))

    def test_quests_in_quick_succession_take_turns(self):
        # Joe: lots of quests handed in at one spot within moments each get
        # their own pop and line, stacked like scrolling combat text
        self.build('''for i = 1, 5 do
    deeds[#deeds + 1] = { kind = "quest", t = T + 600 + i, z = 1429, n = "Q" .. i, quiet = true }
end''')
        w = self.w
        w.run(r'''
ns.Replay.Play({ src = H.src(), S = H.S })
local H2 = ns.ReplayHud
local chains = H2._Chains(H.S)
local c
for _, ch in ipairs(chains) do if #ch >= 5 then c = ch end end
H.n = c and #c or 0
H.gaps = {}
for i = 2, #c do H.gaps[#H.gaps + 1] = c[i].su - c[i - 1].su end
-- the frame just after the fifth quest lands
local q5 = c[#c]
local u = q5.su + 0.3
local x, y, wd, f = ns.ReplayPlan.Shot(H.S, u)
local o = ns.ReplayDraw.Frame(u, { x = x, y = y, w = wd })
H2.Frame(H.S, u, o, f)
local words = {}
for _, wf in ipairs(H2.V.words.list) do
    if wf:IsShown() and wf.fs:GetText() and wf:GetAlpha() > 0.05 then words[#words + 1] = wf.fs:GetText() end
end
H.words = table.concat(words, "|")
-- the "?"s on show: where each one is
H.qs = {}
for i = 1, H2.V.mTop.last do
    local t = H2.V.mTop.list[i]
    if t:IsShown() and tostring(t:GetTexture()):match("quest$") then
        local _, _, _, cx, cy = t:GetPoint(1)
        H.qs[#H.qs + 1] = { x = cx, y = cy, w = t:GetWidth() }
    end
end
''')
        self.assertGreaterEqual(self.lua("H.n"), 5)
        # each quest on show has its own "?", and none overlap (Joe)
        qs = sorted(self.lua("H.qs").values(), key=lambda q: q["x"])
        self.assertEqual(len(qs), 3)
        for p, q in zip(qs, qs[1:]):
            self.assertGreaterEqual(q["x"] - p["x"], (p["w"] + q["w"]) / 2 - 0.5)
        self.assertTrue(all(g >= 0.39 for g in self.lua("H.gaps").values()))   # each waits its turn
        words = self.lua("H.words")
        self.assertIn("Quest complete: Q5", words)                  # the newest has its own line
        self.assertNotIn("Quest complete: Q1", words)                # the oldest have scrolled away
        self.assertEqual(words.count("Quest complete:"), 3)          # three lines at most

    def test_campaign_page_and_prose(self):
        w = self.w
        w.run(r'''
local T = H.T
local db = ns.db
db.deeds = {
    { k = "lvl", t = T + 200, z = 1436, lvl = 22 },
    { k = "run", t = T + 905, stop = T + 905 + 3480, kind = "run", z = 1436, dg = 36, name = "The Deadmines", bosses = 4, last = "Edwin VanCleef", deaths = 1 },
    { k = "roll", t = T + 4500, z = 1436, item = "|cff0070dd|Hitem:5191::|h[Cruel Barb]|h|r", id = 5191, roll = 97, kind = "need" },
    { k = "gear", t = T + 4600, z = 1436, slot = 16, item = "|cff0070dd|Hitem:5191::|h[Cruel Barb]|h|r", id = 5191, ilvl = 24, q = 3 },
    { k = "quest", t = T + 4700, z = 1436, name = "q" },
}
ns.Battle.Store().matches = { { at = T + 6000, len = 1500, over = T + 7600, bg = "AB", res = "won", honor = 312, score = { 2000, 1450 } } }
H.c = { start = T, stop = T + 9000, kl = {}, dl = {}, kills = 0, deaths = 0, pve = { mobs = 214, quests = 6, gold = 411200, runs = 1 } }
db.campaigns = db.campaigns or {}
table.insert(db.campaigns, H.c)
local Page = ns.ChronCampaigns
H.items = {}
for _, g in ipairs(Page.Groups(H.c)) do
    for _, it in ipairs(g.items) do H.items[#H.items + 1] = tostring(g.z) .. ":" .. it.e.n .. ":" .. table.concat(it.plain, ",") end
end
H.prose = ns.Chronicler.Write(H.c, "Lethality", "Alliance").text
''')
        items = [self.lua(f"H.items[{i}]") for i in range(1, self.lua("#H.items") + 1)]
        self.assertEqual(items, [
            "1436:Level 22:",
            "1436:The Deadmines:58 min \u00b7 Edwin VanCleef slain",
            "1436:Cruel Barb:main hand \u00b7 won on 97",
            "1436:Arathi Basin:won 2000 to 1450",   # a match sits under the zone you queued in
        ])
        prose = self.lua("H.prose")
        self.assertIn("Between patrols, Lethality went down into The Deadmines, saw Edwin VanCleef fall, and came out with a new weapon.", prose)
        self.assertIn("Arathi Basin was won, 2000 to 1450.", prose)
        self.assertIn("Along the way came level 22.", prose)
        self.assertEqual(self.lua("ns.ChronCampaigns.Coin(411200)"), "41g 12s")
        # a friend's campaign: none of yours
        self.assertEqual(self.lua("#ns.ChronCampaigns.Deeds({ start = H.T, stop = H.T + 9000 })"), 0)

    def test_match_first_on_the_page_has_a_zone(self):
        # Joe's 16 Dec campaign: two Arathi Basin matches and nothing else
        # read "map nil" over them. The heading is the zone you queued in.
        w = self.w
        w.run(r'''
local T = H.T
ns.db.deeds = {}
ns.Battle.Store().matches = { { at = T + 600, len = 1500, bg = "AB", res = "won", score = { 2000, 1390 } },
    { at = T + 6000, len = 1100, bg = "AB", res = "won", score = { 2000, 950 } } }
local Page = ns.ChronCampaigns
local function heads(c)
    local out = {}
    for _, g in ipairs(Page.Groups(c)) do out[#out + 1] = tostring(g.z) .. "=" .. Page.ZoneName(g) .. "/" .. #g.items end
    return table.concat(out, " ")
end
local stroke = function(map, t0, t1) return ns.Path.Pack({ 0.4, 0.4, 0.5, 0.5, t = t0, e = t1, ts = { 0, t1 - t0 }, k = "w" }, map, T) end
H.trail = { start = T, stop = T + 9000, kl = {}, dl = {}, kills = 0, deaths = 0,
    path = { v = ns.Path.VERSION, stroke(1458, T + 60, T + 500), stroke(1420, T + 3000, T + 5000) } }
H.bare = { start = T, stop = T + 9000, kl = {}, dl = {}, kills = 0, deaths = 0 }
ns.db.campaigns = ns.db.campaigns or {}
table.insert(ns.db.campaigns, H.trail)
table.insert(ns.db.campaigns, H.bare)
H.a, H.b = heads(H.trail), heads(H.bare)
''')
        self.assertEqual(self.lua("H.a"), "1458=" + self.lua("ns.MapName(1458)") + "/2")
        self.assertEqual(self.lua("H.b"), "nil=Battlegrounds/2")

    def pile_test(self, n):
        self.build("")
        w = self.w
        w.run(r'''
local S = H.S
-- n medallions and n seals on one spot
local base = S.deeds[1]
S.deeds = {}
for i = 1, %d do
    S.deeds[#S.deeds + 1] = { deed = true, kind = "lvl", lvl = 20 + i, z = 1429, t = H.T + i, u = i * 0.01, u1 = i * 0.01, px = base.px, py = base.py, dx = 1, dy = 0 }
end
for i = 1, %d do
    S.deeds[#S.deeds + 1] = { deed = true, kind = "quest", quiet = true, n = "Q" .. i, z = 1429, t = H.T + 100 + i, u = 1 + i * 0.01, u1 = 1 + i * 0.01, px = base.px + 2000, py = base.py, dx = 1, dy = 0 }
end
ns.Replay.Play({ src = H.src(), S = S })
local x, y, wd, f = ns.ReplayPlan.Shot(S, 5)
local o = ns.ReplayDraw.Frame(5, { x = base.px, y = base.py, w = 6000 })
ns.ReplayHud.Frame(S, 5, o, 0)
''' % (n, n))

    def test_close_deeds_fan_out_without_touching(self):
        self.pile_test(3)
        n = self.lua("#ns.ReplayDraw.marks")
        self.assertEqual(n, 6)
        boxes = [(self.lua(f"ns.ReplayDraw.marks[{i}].x"), self.lua(f"ns.ReplayDraw.marks[{i}].y"), self.lua(f"ns.ReplayDraw.marks[{i}].s")) for i in range(1, n + 1)]
        for i in range(n):
            for j in range(i):
                a, b = boxes[i], boxes[j]
                need = (a[2] + b[2]) / 2 + 4 - 0.01
                self.assertTrue(abs(a[0] - b[0]) >= need or abs(a[1] - b[1]) >= need, f"marks {i} and {j} touch: {a} {b}")
        self.assertEqual(self.lua("#ns.ReplayDraw.piles"), 0)

    def test_more_than_four_collapse_with_a_count_and_a_list(self):
        self.pile_test(6)
        self.assertEqual(self.lua("#ns.ReplayDraw.marks"), 2)
        self.assertEqual(self.lua("#ns.ReplayDraw.piles"), 2)
        self.assertEqual(self.lua("ns.ReplayDraw.piles[1].n"), 5)
        words = self.lua("(function() local o = {} for _, wf in ipairs(ns.ReplayHud.V.words.list) do if wf:IsShown() then o[#o+1] = wf.fs:GetText() end end return table.concat(o, '|') end)()")
        self.assertIn("+5", words)
        self.w.run("local b = ns.ReplayHud.V.pileBtns[2] b:GetScript('OnEnter')(b)")
        self.assertTrue(self.lua("GameTooltip:IsShown()"))

if __name__ == "__main__":
    unittest.main()
