"""Replay events (3.9.0): dungeon runs, battleground matches, levels, gear, rolls and quests on a replay."""
import sys, os, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness
from test_path import ADDON_DIR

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

# one frame of the replay at u, what's on show noted in H
FRAME = r'''
local H2 = ns.ReplayHud
local u = __u
local x, y, wd, f = ns.ReplayPlan.Shot(H.S, u)
local o = ns.ReplayDraw.Frame(u, { x = x, y = y, w = wd })
H2.Frame(H.S, u, o, f)
local words = {}
for _, wf in ipairs(H2.V.words.list) do
    if wf:IsShown() and wf.fs:GetText() and wf:GetAlpha() > 0.05 then words[#words + 1] = wf.fs:GetText() end
end
H.words = table.concat(words, "|")
H.qs, H.bang = {}, 0
for i = 1, H2.V.mTop.last do
    local t = H2.V.mTop.list[i]
    if t:IsShown() then
        local tx = tostring(t:GetTexture())
        local _, _, _, cx, cy = t:GetPoint(1)
        if tx:match("quest$") then H.qs[#H.qs + 1] = { x = cx, y = cy, w = t:GetWidth() } end
        if tx:match("bang$") then H.bang = H.bang + 1 end
    end
end
-- the toasts on show: top edge, height, the name on each
H.toasts = {}
for i, p in ipairs(H2.V.toasts) do
    if p:IsShown() then
        local _, _, _, _, y = p:GetPoint(1)
        local name
        for _, wf in ipairs(H2.V.words.list) do
            local _, _, _, _, wy = wf:GetPoint(1)
            if wf:IsShown() and wy and math.abs((-wy * wf:GetScale()) - (-y + 41 - 18 * 0.34)) < 3 then name = wf.fs:GetText() end
        end
        H.toasts[#H.toasts + 1] = { y = -y, h = p:GetHeight(), name = name }
    end
end
'''

# the raids' bosses, by the names the client's own encounters have (DungeonEncounter, 1.60.1)
RAIDS = {
    249: ("Onyxia's Lair", "Onyxia"),
    409: ("Molten Core", "Lucifron|Magmadar|Gehennas|Garr|Baron Geddon|Shazzrah|Golemagg the Incinerator|Sulfuron Harbinger"
                         "|Majordomo Executus|Ragnaros"),
    469: ("Blackwing Lair", "Razorgore the Untamed|Vaelastrasz the Corrupt|Broodlord Lashlayer|Firemaw|Ebonroc|Flamegor|Chromaggus"
                            "|Nefarian"),
    309: ("Zul'Gurub", "High Priestess Jeklik|High Priest Venoxis|High Priestess Mar'li|Bloodlord Mandokir|Edge of Madness"
                       "|High Priest Thekal|Gahz'ranka|High Priestess Arlokk|Jin'do the Hexxer|Hakkar"),
    509: ("Ruins of Ahn'Qiraj", "Kurinnaxx|General Rajaxx|Moam|Buru the Gorger|Ayamiss the Hunter|Ossirian the Unscarred"),
    531: ("Temple of Ahn'Qiraj", "The Prophet Skeram|Silithid Royalty|Battleguard Sartura|Fankriss the Unyielding|Viscidus"
                                 "|Princess Huhuran|Twin Emperors|Ouro|C'thun"),
    533: ("Naxxramas", "Anub'Rekhan|Grand Widow Faerlina|Maexxna|Noth the Plaguebringer|Heigan the Unclean|Loatheb"
                       "|Instructor Razuvious|Gothik the Harvester|The Four Horsemen|Patchwerk|Grobbulus|Gluth|Thaddius|Sapphiron"
                       "|Kel'Thuzad"),
}


class ReplayDeeds(unittest.TestCase):
    def setUp(self):
        self.w = harness.Wow(addon_dir=ADDON_DIR)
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
        self.build("ns.ReplayPlaces.BY[36] = nil")   # a dungeon with no floor maps still gets the card
        kinds = self.lua("(function() local o = {} for _, h in ipairs(H.S.hops) do o[#o+1] = h.kind end return table.concat(o, ',') end)()")
        self.assertNotIn("later", kinds)
        run_hold = self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then return e.u1 - e.u end end end)()")
        self.assertAlmostEqual(run_hold, 2.0 + 0.45 * 2, places=3)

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

    def test_matches_in_a_row_go_quicker(self):
        # Joe, 2026-12-22: 5.3 s at 2x for the first, less for the second, less again "beyond 2 in a row"
        self.build('''for i = 1, 3 do
    deeds[#deeds + 1] = { kind = "bg", t = T + 5000 + i * 100, stop = T + 5080 + i * 100, n = "Arathi Basin", bg = "AB", res = "won", score = { 2000, 1450 } }
end
deeds[#deeds + 1] = { kind = "roll", t = T + 5190, z = 1429, n = "Thing", link = "[Thing]", roll = 97, how = "need" }
deeds[#deeds + 1] = { kind = "lvl", t = T + 5400, z = 1429, lvl = 23 }
deeds[#deeds + 1] = { kind = "bg", t = T + 5500, stop = T + 5580, n = "Arathi Basin", bg = "AB", res = "lost", score = { 1450, 2000 } }''')
        self.assertEqual(self.lua("(function() local o = {} for _, e in ipairs(H.S.deeds) do if e.film then "
                                  "o[#o + 1] = e.film.nth end end return table.concat(o, ',') end)()"), "1,2,3,1")   # loot doesn't part them, a level does
        # its seconds are its own: twice as quick at 2x whatever is near
        self.assertEqual(self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.film then "
                                  "return ns.ReplayPlan.EffectiveRate(H.S, e.u1 - 0.05, 2) end end end)()"), 2)

    def test_plays_through_with_cards_and_pins(self):
        self.build('''ns.ReplayPlaces.BY[36] = nil   -- a dungeon with no floor maps gets the card
deeds[#deeds + 1] = { kind = "roll", t = T + 4700, z = 1429, n = "Thing", link = "[Thing]", roll = 97, how = "need" }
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
    local film = {}
    if hv.match.root:IsShown() then
        for _, wf in ipairs(hv.match.cur.words.list) do
            if wf:IsShown() and wf.fs:GetText() then film[#film + 1] = wf.fs:GetText() end
        end
    end
    H.film = H.film or {}
    H.film[e.kind] = table.concat(film, "|")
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
        self.assertIn("VICTORY", self.lua("H.film.bg"))             # a battleground: its film (BattleFilm.lua)
        self.assertEqual(self.lua("H.film.run"), "")                # and nobody else's moment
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

    def frame_at(self, u_lua):
        """Draw the replay at u (a Lua expression); return the words on show and note the art and toasts."""
        self.w.run("local __u = " + u_lua + "\n" + FRAME)
        return self.lua("H.words")

    def qs(self):
        return sorted((self.lua("H.qs") or {}).values(), key=lambda q: q["x"])

    def sprees(self):
        return self.lua("(function() local n = 0 for _, e in ipairs(H.S.deeds) do if e.kind == 'spree' then n = n + 1 end end return n end)()")

    def test_two_quests_close_together_take_turns(self):
        # Joe (round 4): quests handed in moments apart each get their own pop and line
        self.build('for i = 1, 2 do deeds[#deeds + 1] = { kind = "quest", t = T + 800 + i, z = 1429, n = "Q" .. i, quiet = true } end')
        self.w.run("ns.Replay.Play({ src = H.src(), S = H.S })")
        gap = self.lua("(function() for _, c in ipairs(ns.ReplayHud._Chains(H.S)) do if #c == 2 then return c[2].su - c[1].su end end end)()")
        self.assertIsNotNone(gap)
        self.assertGreaterEqual(gap, 0.39)                         # the second waits its turn
        self.assertEqual(self.sprees(), 0)
        words = self.frame_at("(function() for _, ch in ipairs(ns.ReplayHud._Chains(H.S)) do if #ch == 2 then return ch[2].su + 0.3 end end end)()")
        self.assertIn("Quest complete: Q2", words)
        qs = self.qs()
        self.assertEqual(len(qs), 2)
        self.assertGreaterEqual(qs[1]["x"] - qs[0]["x"], (qs[0]["w"] + qs[1]["w"]) / 2 - 0.5)

    def test_a_burst_of_quests_is_one_spree(self):
        # Joe 2026-12-18 (concept F): six quests in a few minutes at one hub are one moment, counted
        self.build('for i = 1, 6 do deeds[#deeds + 1] = { kind = "quest", t = T + 760 + i * 20, z = 1429, n = "Q" .. i, quiet = true } end')
        self.w.run("ns.Replay.Play({ src = H.src(), S = H.S })")
        n = self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.kind == 'spree' then H.sp = e return #e.quests end end end)()")
        self.assertEqual(n, 6)
        P = self.lua("ns.ReplayPlan.SPREE")
        self.assertAlmostEqual(self.lua("H.sp.u1 - H.sp.u"), P["lead"] + P["step"] * 6 + P["slam"] + P["linger"], places=3)
        # the quests stay (their seals) but none pops on its own: only the lone one at T + 450 is a chain
        self.assertEqual(self.lua("#ns.ReplayHud._Chains(H.S)"), 1)
        us = list(self.lua("(function() local o = {} for _, q in ipairs(H.sp.quests) do o[#o + 1] = q.u end return o end)()").values())
        self.assertTrue(all(b > a for a, b in zip(us, us[1:])))   # each seal lands with its "?"
        self.assertTrue(self.lua("H.sp.quests[6].u < H.sp.u1"))
        # mid-count: four "?" side by side, never on top of each other, the counter, the newest line
        words = self.frame_at("H.sp.u + %f" % (P["lead"] + P["step"] * 3 + 0.3))
        qs = self.qs()
        self.assertEqual(len(qs), 4)
        for p, q in zip(qs, qs[1:]):
            self.assertGreaterEqual(q["x"] - p["x"], (p["w"] + q["w"]) / 2 - 0.5)
        self.assertIn("Quest complete: Q4", words)
        self.assertIn("\u00d74", words)
        # the slam: one "!" and the count, the row gone
        words = self.frame_at("H.sp.u1 - 0.8")
        self.assertEqual(self.lua("H.bang"), 1)
        self.assertEqual(len(self.qs()), 0)
        self.assertIn("6 QUESTS", words)
        self.assertIn("TURN-IN SPREE", words)
        # nothing of it left on screen after (no count badge riding the camera, Joe 00:48Z)
        words = self.frame_at("H.sp.u1 + 0.5")
        self.assertNotIn("QUESTS", words)
        self.assertEqual(self.lua("H.bang"), 0)
        # after it, the burst's own minutes go by quicker than the walk before it
        rate = self.lua("(function() local W = ns.ReplayPlan.When local t0, t1 = H.sp.t + 10, H.sp.stop - 10 return (t1 - t0) / (W(H.S, t1) - W(H.S, t0)) end)()")
        before = self.lua("(function() local W = ns.ReplayPlan.When local t0, t1 = H.T + 100, H.T + 250 return (t1 - t0) / (W(H.S, t1) - W(H.S, t0)) end)()")
        self.assertGreater(rate, before * 2)

    def test_two_quests_or_a_louder_deed_between_stay_quiet(self):
        self.build('''deeds[#deeds + 1] = { kind = "quest", t = T + 760, z = 1429, n = "A", quiet = true }
deeds[#deeds + 1] = { kind = "quest", t = T + 780, z = 1429, n = "B", quiet = true }
deeds[#deeds + 1] = { kind = "lvl", t = T + 790, z = 1429, lvl = 22 }
deeds[#deeds + 1] = { kind = "quest", t = T + 800, z = 1429, n = "C", quiet = true }
deeds[#deeds + 1] = { kind = "quest", t = T + 820, z = 1429, n = "D", quiet = true }''')
        self.assertEqual(self.sprees(), 0)

    def test_quests_far_apart_in_time_are_no_spree(self):
        # with the lone quest at T + 450: three quests, each more than 5 minutes from the next
        self.build('for _, t in ipairs({ 120, 780 }) do deeds[#deeds + 1] = { kind = "quest", t = T + t, z = 1429, n = "Q" .. t, quiet = true } end')
        self.assertEqual(self.sprees(), 0)

    def loot(self, extra):
        self.build('''deeds[#deeds + 1] = { kind = "roll", t = T + 4700, z = 1429, n = "Incendic Bracers", id = 11768, q = 3,
    link = "|cff0070dd|Hitem:11768::|h[Incendic Bracers]|h|r", roll = 91, how = "need" }
''' + extra)
        self.w.run("ns.Replay.Play({ src = H.src(), S = H.S })")

    def test_loot_toasts_stay_long_enough_to_read(self):
        # Joe 2026-12-18 (concept G): "I can't read them"
        self.loot('deeds[#deeds + 1] = { kind = "roll", t = T + 4710, z = 1429, n = "Thing", id = 5, link = "[Thing]", roll = 40, how = "greed" }')
        self.assertGreaterEqual(self.lua("ns.ReplayPlan.TOAST_FOR"), 3)
        self.assertLessEqual(self.lua("ns.ReplayPlan.HOLD.roll"), 0.6)
        ts = list(self.lua("(function() local o = {} for _, t in ipairs(ns.ReplayHud._Toasts(H.S)) do if t.e.n ~= 'Cruel Barb' then o[#o + 1] = t.u1 - t.u0 end end return o end)()").values())
        self.assertEqual(len(ts), 2)
        self.assertTrue(all(t >= 3 for t in ts))
        # the clock runs slow while a toast is up (at most 0.4 of its usual pace)
        self.w.run("for _, d in ipairs(H.S.deeds) do if d.n == 'Thing' then H.e = d end end")
        slow = self.lua("(function() local T = ns.ReplayPlan.Time local a, b = H.e.u1 + 0.1, H.e.u + 2.8 return (T(H.S, b) - T(H.S, a)) / (b - a) end)()")
        usual = self.lua("(function() local T = ns.ReplayPlan.Time local a = H.e.u + 4.5 return T(H.S, a + 1) - T(H.S, a) end)()")
        self.assertLessEqual(slow, usual * 0.4 + 1e-6)
        # both readable at once: two plates, no overlap, the newest on top
        self.frame_at("H.e.u + 1")
        t = sorted(self.lua("H.toasts").values(), key=lambda p: p["y"])
        self.assertEqual(len(t), 2)
        self.assertGreaterEqual(t[1]["y"] - t[0]["y"], t[0]["h"])
        self.assertEqual(t[0]["name"], "Thing")   # the newest is the higher one

    def test_won_then_worn_is_one_toast(self):
        # art director (concept G): the bracers won, then put on, pop again in place
        self.loot('''deeds[#deeds + 1] = { kind = "gear", t = T + 4720, z = 1429, n = "Incendic Bracers", id = 11768, q = 3, slot = 9,
    link = "|cff0070dd|Hitem:11768::|h[Incendic Bracers]|h|r", ilvl = 55, was = 47 }''')
        self.assertEqual(self.lua("(function() local n = 0 for _, t in ipairs(ns.ReplayHud._Toasts(H.S)) do if t.e.n ~= 'Cruel Barb' then n = n + 1 end end return n end)()"), 1)
        words = self.frame_at("(function() for _, d in ipairs(H.S.deeds) do if d.kind == 'gear' then return d.u + 0.5 end end end)()")
        self.assertIn("NOW WORN", words)
        self.assertIn("Need roll of 91", words)
        self.assertIn("+8", words)
        self.assertEqual(len(self.lua("H.toasts")), 1)
        # its reading time starts again from the second pop
        self.assertAlmostEqual(self.lua("(function() local t = ns.ReplayHud._Toasts(H.S)[1] return t.u1 - t.re end)()"), self.lua("ns.ReplayPlan.TOAST_FOR"), places=3)

    def test_a_toast_and_a_trip_card_never_overlap(self):
        # art director (3.10 review): the "8 MINUTES LATER" card was drawn on the loot toast
        self.w.run(r"""
local Plan, T = ns.ReplayPlan, H.T
local deeds = { { kind = "roll", t = T + 899, z = 1429, n = "Incendic Bracers", id = 11768, q = 3,
    link = "|cff0070dd|Hitem:11768::|h[Incendic Bracers]|h|r", roll = 91, how = "need" } }
H.S = Plan.Build(H.src({ deeds = deeds, inside = {} }))
ns.Replay.Play({ src = H.src(), S = H.S })
for _, h in ipairs(H.S.hops) do if h.kind == "later" then H.hop = h end end
""")
        self.assertIsNotNone(self.lua("H.hop and H.hop.u0"))
        hits = 0
        for k in range(12):
            words = self.frame_at("H.hop.u0 + %f" % (0.05 + k * 0.1))
            if "LATER" not in words or not self.lua("#H.toasts"):
                continue
            hits += 1
            top = min(t["y"] for t in self.lua("H.toasts").values())
            low = self.lua("""(function() local m = -1e9 for _, wf in ipairs(ns.ReplayHud.V.words.list) do
                if wf:IsShown() and wf:GetAlpha() > 0.05 and (wf.fs:GetText() or ""):match("LATER") or (wf:IsShown() and wf.fs:GetText() == "") then
                    local _, _, _, _, y = wf:GetPoint(1) m = math.max(m, -y * wf:GetScale() + wf.size * 0.6) end end return m end)()""")
            self.assertLessEqual(low, top - 12 + 0.5, "the card keeps 12 px over the toast")
        self.assertGreater(hits, 0, "the card and a toast were on screen together")

    def test_a_louder_moment_ends_a_toast(self):
        self.loot('deeds[#deeds + 1] = { kind = "lvl", t = T + 4705, z = 1429, lvl = 30 }')
        gap = self.lua("(function() local t = ns.ReplayHud._Toasts(H.S)[1] for _, d in ipairs(H.S.deeds) do if d.kind == 'lvl' and d.lvl == 30 then return d.u - t.u1 end end end)()")
        self.assertAlmostEqual(gap, 0, places=3)

    def test_trash_greed_rolls_filtered_and_forever_colors_parsed(self):
        self.build(r'''
deeds[#deeds + 1] = { kind = "roll", t = T + 3000, z = 1429, n = "Corruptor's Scourgestone", id = 12843,
    link = "|cnIQ2:|Hitem:12843::::::::60:1484:::::::::|h[Corruptor's Scourgestone]|h|r", roll = 62, how = "greed" }
deeds[#deeds + 1] = { kind = "roll", t = T + 3010, z = 1429, n = "Linen Cloth", id = 2589, q = 1,
    link = "|cnIQ1:|Hitem:2589::::::::60:::::::::|h[Linen Cloth]|h|r", roll = 50, how = "greed" }
deeds[#deeds + 1] = { kind = "roll", t = T + 3020, z = 1429, n = "Junk", id = 9,
    link = "|cff9d9d9d|Hitem:9::|h[Junk]|h|r", roll = 12, how = "greed" }
deeds[#deeds + 1] = { kind = "roll", t = T + 3030, z = 1429, n = "Green Need", id = 10,
    link = "|cnIQ2:|Hitem:10::::::::60:::::::::|h[Green Need]|h|r", roll = 88, how = "need" }
deeds[#deeds + 1] = { kind = "roll", t = T + 3040, z = 1429, n = "Bonechill Hammer", id = 14487,
    link = "|cnIQ3:|Hitem:14487::::::::60:1484::1:::::::|h[Bonechill Hammer]|h|r", roll = 94, how = "greed" }
deeds[#deeds + 1] = { kind = "roll", t = T + 3050, z = 1429, n = "Pattern: Robe of the Void", id = 14514,
    link = "|cnIQ4:|Hitem:14514::::::::60:1484::1:::::::|h[Pattern: Robe of the Void]|h|r", roll = 22, how = "greed" }
deeds[#deeds + 1] = { kind = "roll", t = T + 4900, z = 1429, n = "Green Worn", id = 11,
    link = "|cnIQ2:|Hitem:11::::::::60:::::::::|h[Green Worn]|h|r", roll = 77, how = "greed" }
deeds[#deeds + 1] = { kind = "gear", t = T + 5010, z = 1429, n = "Green Worn", id = 11, q = 2, slot = 9,
    link = "|cnIQ2:|Hitem:11::::::::60:::::::::|h[Green Worn]|h|r", ilvl = 55, was = 47 }
-- three quests with a filtered green greed roll between them still form one spree
deeds[#deeds + 1] = { kind = "quest", t = T + 760, z = 1429, n = "Q1", quiet = true }
deeds[#deeds + 1] = { kind = "roll", t = T + 770, z = 1429, n = "Skin of Shadow", id = 12753,
    link = "|cnIQ2:|Hitem:12753::::::::60:1484:::::::::|h[Skin of Shadow]|h|r", roll = 99, how = "greed" }
deeds[#deeds + 1] = { kind = "quest", t = T + 780, z = 1429, n = "Q2", quiet = true }
deeds[#deeds + 1] = { kind = "quest", t = T + 800, z = 1429, n = "Q3", quiet = true }
''')
        rolls = self.lua("(function() local o = {} for _, e in ipairs(H.S.deeds) do if e.kind == 'roll' then o[#o + 1] = e.n end end return table.concat(o, '|') end)()")
        self.assertEqual(rolls, "Green Need|Bonechill Hammer|Pattern: Robe of the Void|Green Worn")
        self.assertEqual(self.sprees(), 1)
        # Forever |cnIQ<N>: link colors resolve cleanly instead of falling back to gold
        self.assertEqual(self.lua('ns.ReplayHud.LinkHex("|cnIQ3:|Hitem:14487::|h[Bonechill Hammer]|h|r")'), "#0070dd")
        self.assertEqual(self.lua('ns.ReplayHud.LinkHex("|cnIQ4:|Hitem:14514::|h[Pattern: Robe of the Void]|h|r")'), "#a335ee")
        self.assertEqual(self.lua('ns.ReplayHud.LinkHex("|cff0070dd|Hitem:5191::|h[Cruel Barb]|h|r")'), "#0070dd")
        # the green greed roll that was later worn keeps its roll linkage on the gear deed
        linked = self.lua("(function() for _, e in ipairs(H.S.deeds) do if e.kind == 'gear' and e.n == 'Green Worn' then return e.won and e.won.roll end end end)()")
        self.assertEqual(linked, 77)

    def test_what_a_day_with_little_pvp_is_named_for(self):
        self.w.run(r'''
function H.day(deeds, c)
    for k, v in pairs({ start = 100, stop = 200, kl = {}, dl = {}, kills = 0, deaths = 0 }) do if c[k] == nil then c[k] = v end end
    c.deeds = deeds
    local p = ns.Chronicler.Write(c, "Lethality", "Alliance")
    H.one = p.done and p.done.one
    return table.concat(p.title, " / ") .. "; " .. p.date.tag .. "; " .. tostring(p.quiet)
end
function H.run(n, raid) return { k = "run", n = n, raid = raid, t = 110 } end
''')
        day = lambda deeds, c="{}": self.lua(f"H.day({{ {deeds} }}, {c})")
        self.assertEqual(day(""), "A Patrol; a patrol; true", "nothing done: still a quiet ride")
        self.assertEqual(day("H.run('Scholomance'), H.run('The Barrow Deeps', true)"), "The Barrow Deeps / and Scholomance; a raid; false")
        self.assertEqual(day("H.run('A'), H.run('B'), H.run('C'), H.run('A')"), "A / and two more; dungeon runs; false")
        day("H.run('The Temple of Atal\\'Hakkar'), H.run('Blackrock Depths')")
        self.assertEqual(self.lua("H.one"), "The Temple of Atal'Hakkar", "on one line, never past the lists' width")
        day("H.run('Blackrock Depths'), H.run('Lower Blackrock Spire')")
        self.assertEqual(self.lua("H.one"), "Blackrock Depths and one more")
        self.assertEqual(day("{ k = 'lvl', n = 'Level 37', t = 110 }"), "The Road / to Level 37; a level gained; false")
        self.assertEqual(day("", "{ pve = { quests = 6 } }"), "Six Quests; questing; false")
        self.assertEqual(day("", "{ pve = { mobs = 90, gold = 500 } }"), "A Patrol; a patrol; true")
        self.assertEqual(day("H.run('A')", "{ deaths = 1, dl = { { t = 120, z = 1448 } } }"), "A; a dungeon run; false")
        self.assertEqual(day("H.run('A')", "{ kills = 3, kl = { { t = 120, z = 1448 }, { t = 121, z = 1448 }, { t = 122, z = 1448 } } }"),
                         "The Skirmish / in Felwood; a skirmish; false", "three fights name the day themselves")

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
        self.assertIn("Lethality went down into The Deadmines, saw Edwin VanCleef fall, and came out with a new weapon.", prose)
        self.assertIn("Arathi Basin was won, 2000 to 1450.", prose)
        self.assertIn("Along the way came level 22.", prose)
        self.assertNotIn("Not a blade", prose)
        self.assertNotIn("No blood", prose)
        # 3.10.6: named for what was done, and never one of the quiet ones
        self.assertEqual(self.lua("""(function()
            local p, s = ns.Chronicler.Write(H.c, "Lethality", "Alliance"), ns.Campaign.Summary(H.c)
            return table.concat({ p.title[1], p.title[2], p.date.tag, tostring(p.quiet), s.headline }, "; ") end)()"""),
            "The Deadmines; and Arathi Basin; a dungeon run; false; The Deadmines and Arathi Basin \u2014 1 dungeon run, 1 battleground")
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


class InsideTheMap(unittest.TestCase):
    """A dungeon run on the dungeon's own floor map (ReplayInside.lua, ReplayPlaces.lua)."""

    def setUp(self):
        self.w = harness.Wow(addon_dir=ADDON_DIR)
        self.w.login()
        self.w.run("H = __H")
        self.w.run(SEED)
        # Forever's own are known by name until they're met under their ID
        self.w.run("for id in pairs(ns.ReplayPlaces.BY) do ns.DungeonLore.Adopt(id, ns.DungeonLore.NameOf(id)) end")
        # the places with rooms on a map; the others play on their painting
        self.w.run("function H.mapped() local o = {} for id, p in pairs(ns.ReplayPlaces.BY) do if not p.free then o[id] = p end end return o end")

    def lua(self, code):
        return self.w.eval(code)

    def build(self, dg, name, bosses):
        rows = ", ".join('{ n = "%s", t = T + %d }' % (b, 1000 + 200 * i) for i, b in enumerate(bosses))
        self.w.run("""
local T = H.T
local run = { kind = "run", t = T + 905, stop = T + 905 + 3500, z = 1429, n = "%s", dg = %d, count = %d,
    deaths = 0, bosses = { %s }, who = { "MAGE", "PRIEST" } }
run.log = H.log or { drops = H.drops }
local deeds = { run }
for _, d in ipairs(H.rolls or {}) do d.t = T + d.t deeds[#deeds + 1] = d end
H.S = ns.ReplayPlan.Build(H.src({ deeds = deeds, inside = { run } }))
for _, e in ipairs(H.S.deeds) do if e.kind == "run" then H.e = e end end
""" % (name, dg, len(bosses), rows))

    def frame(self, v):
        """What the dungeon's map shows v seconds from the door: its words and portraits."""
        self.w.run(FRAME.replace("__u", "(H.e.u + %f)" % v) + """
local V = ns.ReplayInside.V
H.in_, H.faces = {}, {}
for _, c in ipairs({ V.now, V.next, V.over }) do
    for i = 1, c.words.last do H.in_[#H.in_ + 1] = c.words.list[i].fs:GetText() end
    for i = 1, c.face.last do H.faces[#H.faces + 1] = tostring(c.face.list[i]:GetTexture()):match("[^\\\\]+$") end
end
H.in_, H.faces = table.concat(H.in_, "|"), table.concat(H.faces, "|")
""")
        return self.lua("H.in_"), self.lua("H.faces")

    def ready(self):
        self.w.run("""
local r = CreateFrame("Frame", nil, UIParent)
r:SetSize(1002, 668)
ns.ReplayDraw.Build(r, 10)
ns.ReplayInside.Build(ns.ReplayDraw.V.stage, 28)
ns.ReplayHud.Build(ns.ReplayDraw.V.stage, 22)
ns.ReplayDice.Build(ns.ReplayDraw.V.stage, 48)
ns.ReplayDraw.Layout()
ns.ReplayDraw.Load(H.S)
""")

    def test_every_boss_of_the_lore_has_a_room_and_no_room_is_a_typo(self):
        for dg, (_, names) in RAIDS.items():
            self.w.run('H.raid = H.raid or {} H.raid[%d] = { bosses = {} }' % dg)
            for b in names.split("|"):
                self.w.run('table.insert(H.raid[%d].bosses, "%s")' % (dg, b))
        self.assertEqual(self.lua("""(function()
            local bad = {}
            for id in pairs(H.raid) do if not ns.ReplayPlaces.BY[id] then bad[#bad + 1] = "no place: " .. id end end
            for id, place in pairs(H.mapped()) do
                local d, known = ns.DungeonLore.BY[id] or H.raid[id], {}
                for _, list in ipairs({ d.bosses, d.extra or {} }) do
                    for _, b in ipairs(list) do
                        known[b] = true
                        if not ns.ReplayPlaces.Room(place, b) then bad[#bad + 1] = "no room: " .. b end
                    end
                end
                for b in pairs(ns.ReplayPlaces.Net(place).room) do if not known[b] then bad[#bad + 1] = "unknown: " .. b end end
                for b in pairs(place.faces or {}) do if not known[b] then bad[#bad + 1] = "a face for: " .. b end end
            end
            return table.concat(bad, ", ")
        end)()"""), "")

    def test_every_dungeon_of_the_lore_has_its_place(self):
        self.assertEqual(self.lua("""(function()
            local bad = {}
            for id, d in pairs(ns.DungeonLore.BY) do
                if not d.half and not ns.ReplayPlaces.BY[id] then bad[#bad + 1] = "no place: " .. d.name end
            end
            for id, p in pairs(ns.ReplayPlaces.BY) do
                for _, f in ipairs(type(p.fx) == "table" and p.fx or { p.fx or "none" }) do
                    if not ns.ReplayInside.FX[f] then bad[#bad + 1] = id .. " has no such effect: " .. f end
                end
                if not p.scene or #p.scene.fires % 3 ~= 0 then bad[#bad + 1] = id .. "'s painting" end
            end
            return table.concat(bad, ", ")
        end)()"""), "")

    def test_a_floors_pictures_by_name(self):
        tile = lambda dg, f: self.lua("ns.ReplayPlaces.Tile(ns.ReplayPlaces.BY[%d], %d, 12)" % (dg, f)).split("WorldMap\\")[1]
        self.assertEqual(tile(389, 1), "Ragefire\\Ragefire1_12")
        self.assertEqual(tile(209, 0), "ZulFarrak\\ZulFarrak12")
        self.assertEqual(tile(229, 7), "BlackrockSpire\\BlackrockSpire7_12")
        self.assertEqual(tile(229, 8), "UpperBlackrockSpire\\UpperBlackrockSpire2_12")

    def test_a_dungeon_without_a_floor_map_stands_on_the_games_pictures_of_it(self):
        def ground():
            return self.lua("""(function()
                local g = ns.ReplayInside.V.now.ground
                if not g then return "none" end
                local n = 0
                for _, t in ipairs(g.all) do if t:IsShown() then n = n + 1 end end
                if n == 0 then return "hidden" end
                return tostring(g.pics[1]:GetTexture()) .. "|" .. tostring(g.shape:GetTexture()):match("[^\\\\]+$")
            end)()""")
        def at_a_kill(dg, name, boss):
            self.build(dg, name, [boss])
            self.w.run("ns.ReplayDraw.Load(H.S)")
            self.frame(self.lua("H.e.trip.kills[1].a") + 0.3)
            return ground()
        self.build(289, "Scholomance", ["Jandice Barov"])
        self.ready()
        self.assertEqual(at_a_kill(289, "Scholomance", "Jandice Barov"), "none")
        self.assertEqual(at_a_kill(3065, "Hall of Thanes", "Plunder"), "7726086|floor-thanes")
        self.assertEqual(at_a_kill(2999, "Ruins of Lordaeron", "Bjork"), "7255736|floor-lordaeron")
        self.assertEqual(at_a_kill(289, "Scholomance", "Jandice Barov"), "hidden")
        for art in ("thanes", "lordaeron", "excavation"):
            for f in (f"floor-{art}.tga", f"floor-{art}-wall.tga"):
                self.assertTrue((harness.REPO / "Art/replay" / f).exists(), f)

    def visits(self, *runs):
        """Runs as the plan gets them: (dg, name, start, bosses) each, joined."""
        self.w.run("H.src2 = H.src({ deeds = {}, inside = {} }) H.src2.events = {}")
        for dg, name, at, bosses in runs:
            rows = ", ".join('{ n = "%s", t = H.T + %d }' % (b, at + 60 * (i + 1)) for i, b in enumerate(bosses))
            self.w.run("""local r = { kind = "run", t = H.T + %d, stop = H.T + %d, z = 1429, n = "%s", dg = %d, count = %d,
                deaths = 1, bosses = { %s }, who = {}, log = { drops = { { item = "|cnIQ3:|Hitem:5191::|h[Cruel Barb]|h|r",
                boss = "%s", q = 3, me = true, wkind = "need" } } } }
                table.insert(H.src2.deeds, r) table.insert(H.src2.inside, r)"""
                       % (at, at + 60 * len(bosses) + 90, name, dg, len(bosses), rows, bosses[-1]))

    def joined(self):
        self.w.run("ns.ReplayPlan.Join(H.src2)")
        return self.lua("""(function() local o = {} for _, r in ipairs(H.src2.deeds) do
            o[#o + 1] = r.dg .. ":" .. #r.bosses .. ":" .. (r.laps and #r.laps or 0) end return table.concat(o, " ") end)()""")

    def test_runs_of_one_dungeon_in_a_row_are_one_stop(self):
        j, g = "Jandice Barov", "Darkmaster Gandling"
        self.visits((289, "Scholomance", 1000, [j, g]), (289, "Scholomance", 1500, [j, g]), (289, "Scholomance", 2000, [j, g]))
        self.assertEqual(self.joined(), "289:6:3")
        self.w.run("H.S = ns.ReplayPlan.Build(H.src2) for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then H.e = e end end")
        self.ready()
        self.assertIn("SCHOLOMANCE  x3", self.frame(self.lua("H.e.trip.done") + 2)[0])
        a = float(self.lua("(function() for _, s in ipairs(H.e.trip.seg) do if s.again == 2 then return s.a end end end)()"))
        self.assertIn("RUN 2", self.frame(a + 0.3)[0])
        self.assertEqual(self.lua("H.e.trip.haul[1].many"), 3, "the loot is summed up at the end")
        k = [float(self.lua("H.e.trip.kills[%d].hold" % i)) for i in (1, 3)]
        self.assertLess(k[1], k[0] / 2, "a repeat goes by quickly")

    def test_each_further_run_goes_quicker_and_still_stops_for_a_wipe(self):
        names = ["Jandice Barov", "Rattlegore", "Darkmaster Gandling"]
        self.visits(*[(289, "Scholomance", 1000 + 500 * i, names) for i in range(9)])
        self.w.run("""local r = H.src2.deeds[6]
            r.log.pulls = { { t = r.bosses[2].t - 20, dur = 12, name = "Rattlegore" } }""")
        self.assertEqual(self.joined(), "289:27:9")
        self.w.run("H.S = ns.ReplayPlan.Build(H.src2) for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then H.e = e end end")
        self.ready()
        at = [0.0] + [float(x) for x in self.lua("""(function() local o = {}
            for _, s in ipairs(H.e.trip.seg) do if s.again then o[#o + 1] = s.a end end
            return table.concat(o, " ") end)()""").split()]
        laps = [b - a for a, b in zip(at, at[1:])]
        self.assertEqual(len(laps), 8)
        self.assertGreater(laps[5], laps[4], "run 6 stops for its wipe")
        quiet = laps[:5] + laps[6:]
        self.assertEqual(quiet, sorted(quiet, reverse=True))
        self.assertLess(quiet[-1], quiet[1] / 2)
        # Joe, 2026-12-29: the second "wasn't quite fast enough, and by the end the pace was okay"
        self.assertLess(quiet[1], quiet[3] * 1.45, "the second is nearly the fourth's pace")
        self.assertIn("RUN 8", self.frame(at[7] + 0.6 * laps[7])[0], "the count stays up")

    def test_the_miles_of_an_errand_still_count(self):
        far = """(function() local g = ns.ReplayPlan.Build(H.src2).gone return g[#g][2] end)()"""
        for joined in (False, True):
            self.visits((289, "Scholomance", 1000, ["Jandice Barov"]), (289, "Scholomance", 1500, ["Jandice Barov"]))
            self.w.run("""table.insert(H.src2.strokes, { z = 1429, k = "r", p = { { 0.40, 0.40, H.T + 1200 },
                { 0.41, 0.40, H.T + 1230 }, { 0.42, 0.40, H.T + 1260 }, { 0.43, 0.40, H.T + 1290 } } })""")
            if joined:
                n = self.lua("#H.src2.strokes")
                self.joined()
                self.assertEqual(self.lua("#H.src2.strokes"), n - 1, "the errand isn't walked on the map")
                self.assertAlmostEqual(self.lua(far), apart, delta=apart * 0.02)
            else:
                apart = self.lua(far)

    WAY = """table.insert(H.src2.strokes, { z = 1429, k = "%s", p = { { 0.10, 0.40, H.T + 1230 },
        { 0.90, 0.40, H.T + 1260 }, { 0.12, 0.40, H.T + 1290 } } })"""

    def test_a_hearth_between_runs_is_shown_and_the_next_still_goes_quicker(self):
        j, g = "Jandice Barov", "Darkmaster Gandling"
        runs = [(289, "Scholomance", 1000, [j, g]), (289, "Scholomance", 1500, [j, g])]
        self.visits(*runs)
        self.w.run(self.WAY % "g")
        self.assertEqual(self.joined(), "289:4:2", "a ghost's run back is no errand")
        self.visits(*runs)
        self.w.run(self.WAY % "r")
        n = self.lua("#H.src2.strokes")
        self.assertEqual(self.joined(), "289:2:1 289:2:1")
        self.assertEqual(self.lua("#H.src2.strokes"), n, "the way there and back is walked on the map")
        self.w.run("""H.S, H.two = ns.ReplayPlan.Build(H.src2), {}
            for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then H.two[#H.two + 1] = e end end H.e = H.two[2]""")
        self.ready()
        self.assertLess(self.lua("H.two[2].trip.L"), 0.7 * self.lua("H.two[1].trip.L"))
        self.assertIn("RUN 2", self.frame(self.lua("H.e.trip.way.intro") + 0.2)[0])
        self.assertIn("run 2", self.lua("H.e.trip.sum"))

    def test_the_same_night_going_on_after_an_errand_isnt_hurried(self):
        self.visits((409, "Molten Core", 1000, ["Lucifron"]), (409, "Molten Core", 1500, ["Magmadar"]))
        self.w.run(self.WAY % "r")
        self.assertEqual(self.joined(), "409:2:1", "a raid's night is one stop, as on the campaign's page")
        self.visits((289, "Scholomance", 1000, ["Jandice Barov"]), (289, "Scholomance", 1500, ["Rattlegore"]))
        self.w.run(self.WAY % "r")
        self.joined()
        self.w.run("H.S = ns.ReplayPlan.Build(H.src2) for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then H.e = e end end")
        self.assertIsNone(self.lua("H.e.trip.run"))
        self.assertGreater(self.lua("H.e.trip.kills[1].hold"), 0.6)

    def test_a_raids_boss_gets_a_longer_pause_and_its_accolades(self):
        self.build(289, "Scholomance", ["Jandice Barov"])
        dungeon = self.lua("H.e.trip.kills[1].hold")
        self.visits((409, "Molten Core", 1000, ["Lucifron", "Magmadar", "Gehennas", "Garr"]))
        self.w.run("""local r = H.src2.deeds[1]
            for i = 1, 11 do r.who[i] = "MAGE" end
            r.log = { raid = true, drops = {
                { item = "|cnIQ4:|Hitem:1::|h[A]|h|r", boss = "Magmadar", q = 4, winner = "Bob", wkind = "need", wroll = 3 },
                { item = "|cnIQ4:|Hitem:2::|h[B]|h|r", boss = "Garr", q = 4, me = true, wkind = "need", wroll = 60 } },
              known = { Lucifron = { first = r.bosses[1].t, dur = 100, wipes = 0 }, Magmadar = { first = r.bosses[2].t, dur = 90, wipes = 2 },
                Gehennas = { first = 5, dur = 200 }, Garr = { first = r.bosses[4].t, dur = 80, wipes = 0 } } }""")
        self.joined()
        self.w.run("H.S = ns.ReplayPlan.Build(H.src2) for _, e in ipairs(H.S.deeds) do if e.kind == 'run' then H.e = e end end")
        says = self.lua("""(function() local o = {} for _, k in ipairs(H.e.trip.kills) do local s = {}
            for _, x in ipairs(k.says or {}) do s[#s + 1] = x[1] end o[#o + 1] = table.concat(s, "/") end return table.concat(o, "|") end)()""")
        self.assertEqual(says, "FIRST KILL, FIRST TRY|FIRST KILL/DOWN ON TRY 3/WON WITH A 3|LONGEST FIGHT SO FAR"
                               "|FIRST KILL, FIRST TRY/AN EPIC FOR YOU")
        self.assertGreater(self.lua("H.e.trip.kills[1].hold"), 1.8 * dungeon)
        self.assertEqual(self.lua("H.e.trip.pops[1].text"), "12 STRONG")
        self.assertEqual(self.lua("H.e.trip.kills[1].when"), "1:40", "the fight, not how far in")

    def test_a_raids_visits_are_one_night_and_a_fight_between_parts_them(self):
        self.visits((409, "Molten Core", 1000, ["Lucifron"]), (409, "Molten Core", 1500, ["Magmadar"]))
        self.assertEqual(self.joined(), "409:2:1", "no boss again: the same night going on")
        self.visits((289, "Scholomance", 1000, ["Jandice Barov"]), (289, "Scholomance", 1500, ["Jandice Barov"]))
        self.w.run("H.src2.events = { { t = H.T + 1300, kind = 'kill' } }")
        self.assertEqual(self.joined(), "289:1:1 289:1:1", "you fought at the door")
        self.visits((289, "Scholomance", 1000, ["Jandice Barov"]), (289, "Scholomance", 1500, ["Jandice Barov"]))
        self.w.run("table.insert(H.src2.deeds, { t = H.T + 1300, kind = 'quest', n = 'A quest' })")
        self.w.run("ns.ReplayPlan.Join(H.src2)")
        self.assertEqual(self.lua("#H.src2.inside"), 2, "you were off questing")
        self.visits((289, "Scholomance", 1000, ["Jandice Barov"]), (289, "Scholomance", 6000, ["Jandice Barov"]))
        self.assertEqual(self.joined(), "289:2:2", "a long errand is still an errand")
        self.visits((289, "Scholomance", 1000, ["Jandice Barov"]), (289, "Scholomance", 9000, ["Jandice Barov"]))
        self.assertEqual(self.joined(), "289:1:1 289:1:1", "hours apart")

    def test_a_raid_is_cleared_only_when_its_last_boss_falls(self):
        self.build(409, "Molten Core", ["Lucifron"])
        self.assertEqual(self.lua("H.e.trip.stop"), "MOLTEN CORE")
        self.build(409, "Molten Core", ["Lucifron", "Ragnaros"])
        self.assertEqual(self.lua("H.e.trip.stop"), "MOLTEN CORE CLEARED")

    def test_every_dungeon_plays_from_door_to_door(self):
        """Every boss of every dungeon in one run, drawn at each kill: nothing errors, and it says who fell."""
        self.build(289, "Scholomance", ["Jandice Barov"])
        self.ready()
        ids = [int(x) for x in self.lua("(function() local o = {} for id in pairs(H.mapped()) do o[#o+1] = id end return table.concat(o, ',') end)()").split(",")]
        for dg in ids:
            if dg in RAIDS:
                name, bosses = RAIDS[dg][0], RAIDS[dg][1].split("|")
            else:
                name = self.lua("ns.DungeonLore.BY[%d].name" % dg)
                bosses = self.lua("table.concat(ns.DungeonLore.BY[%d].bosses, '|')" % dg).split("|")
            with self.subTest(name):
                self.build(dg, name, bosses)
                self.assertTrue(self.lua("H.e.trip and true"))
                self.w.run("ns.ReplayDraw.Load(H.S)")
                for i in (1, len(bosses) // 2 + 1, len(bosses)):
                    words, _ = self.frame(self.lua("H.e.trip.kills[%d].a" % i) + 0.3)
                    self.assertIn(bosses[i - 1].upper(), words)
                self.frame(self.lua("H.e.trip.done") + 1)

    def test_any_order_of_bosses_has_a_way_between_them(self):
        self.assertTrue(self.lua("""(function()
            local R = ns.ReplayPlaces
            for _, place in pairs(H.mapped()) do
                for _, a in pairs(R.Net(place).room) do for _, b in pairs(R.Net(place).room) do
                    local p, moved = R.Route(place, a, b)
                    local s, l = p[1], p[#p]
                    if l[1] ~= b.x or l[2] ~= b.y then return false end
                    if not moved and (s[1] ~= a.x or s[2] ~= a.y) then return false end
                    if moved and (s[1] ~= b.door.x or s[2] ~= b.door.y) then return false end
                end end
            end
            return true
        end)()"""))

    def test_the_run_takes_as_long_as_its_plan_and_keeps_the_order(self):
        order = ["Rattlegore", "Kirtonos the Herald", "Jandice Barov", "Darkmaster Gandling"]
        self.build(289, "Scholomance", order)
        self.assertAlmostEqual(self.lua("H.e.u1 - H.e.u"), self.lua("H.e.trip.L"), places=3)
        got = self.lua("(function() local o, l = {}, 0 for _, k in ipairs(H.e.trip.kills) do assert(k.a > l) l = k.a o[#o+1] = k.name end return table.concat(o, '|') end)()")
        self.assertEqual(got, "|".join(order))
        self.assertEqual(self.lua("H.e.trip.stop"), "SCHOLOMANCE CLEARED")

    def test_a_run_that_stopped_short_says_no_clear(self):
        self.build(289, "Scholomance", ["Kirtonos the Herald"])
        self.assertEqual(self.lua("H.e.trip.stop"), "SCHOLOMANCE")
        self.build(189, "Scarlet Monastery", ["Houndmaster Loksey", "Arcanist Doan"])
        self.assertEqual(self.lua("H.e.trip.stop"), "LIBRARY CLEARED")

    def test_a_boss_without_a_room_keeps_the_card(self):
        self.build(289, "Scholomance", ["Kirtonos the Herald", "Somebody New"])
        self.assertFalse(self.lua("H.e.trip"))
        self.assertAlmostEqual(self.lua("H.e.u1 - H.e.u"), 2.0 + 0.45 * 2, places=3)

    def test_nobody_shows_before_they_fall(self):
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore", "Darkmaster Gandling"])
        self.ready()
        a, last = self.lua("H.e.trip.kills[2].a"), self.lua("H.e.trip.last")
        for v in (0.1, 0.7, self.lua("H.e.trip.kills[1].a") - 0.03):
            words, faces = self.frame(v)
            self.assertNotRegex(words, "JANDICE|RATTLEGORE|GANDLING|CLEARED|3 bosses")
            self.assertEqual(faces, "")
        words, faces = self.frame(a - 0.03)
        self.assertNotIn("RATTLEGORE", words)
        self.assertNotIn("Rattlegore", faces)
        words, faces = self.frame(a + 0.1)
        self.assertIn("RATTLEGORE", words)
        self.assertIn("Rattlegore", faces)
        words, faces = self.frame(last - 0.03)
        self.assertNotIn("GANDLING", words + faces.upper())
        self.assertIn("SCHOLOMANCE CLEARED", self.frame(self.lua("H.e.trip.done") + 1)[0])

    def test_a_boss_without_a_portrait_is_drawn_from_their_look(self):
        self.build(36, "The Deadmines", ["Edwin VanCleef", "Cookie"])
        self.ready()
        at = self.lua("H.e.trip.kills[1].a") + 0.3
        self.assertIn("RaidTargetingIcon_8", self.frame(at)[1])  # a client that can't: the skull
        self.w.run("""
H.drawn = {}
function SetPortraitTextureFromCreatureDisplayID(t, look)
    H.drawn[#H.drawn + 1] = look
    t:SetTexture("look:" .. look)
end
ns.ReplayInside.V.warmed = nil
""")
        self.frame(1)
        self.assertEqual(self.lua("table.concat(H.drawn, ',')"), "2029")  # loaded while the painting is up
        for _ in range(3):
            self.assertIn("look:2029", self.frame(at)[1])
        self.assertEqual(self.lua("#H.drawn"), 2)  # and not again on every frame
        faces = self.frame(self.lua("H.e.trip.kills[2].a") + 0.3)[1]
        self.assertIn("look:2029", faces)
        self.assertIn("UI-EJ-BOSS-Cookie", faces)

    def test_it_folds_away_after_the_run(self):
        self.build(289, "Scholomance", ["Jandice Barov"])
        self.ready()
        self.frame(2)
        self.assertTrue(self.lua("ns.ReplayInside.Shown()"))
        self.frame(self.lua("H.e.trip.L") + 0.2)
        self.assertFalse(self.lua("ns.ReplayInside.Shown()"))

    def test_a_boss_pauses_the_run_and_shows_what_they_dropped(self):
        self.w.run("""
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 0, id == 3 and 4 or 7 end
local function I(id, q, n) return "|cnIQ" .. q .. ":|Hitem:" .. id .. "::::|h[" .. n .. "]|h|r" end
H.drops = {
    { item = I(1, 3, "Phantasmal Cloak"), q = 3, boss = "Jandice Barov", winner = "A B", wkind = "greed", wroll = 96, me = true },
    { item = I(2, 2, "Dark Rune"), q = 2, boss = "Jandice Barov", winner = "A B", wkind = "greed", wroll = 9, me = true },
    { item = I(3, 2, "Green Gloves"), q = 2, boss = "Jandice Barov", winner = "C D", wclass = "MAGE", wkind = "greed", wroll = 50 },
    { item = I(4, 4, "Nobody's Staff"), q = 4 } }
H.rolls = {
    { kind = "roll", t = 1003, z = 1429, n = "Phantasmal Cloak", link = H.drops[1].item, id = 1, q = 3, roll = 96, how = "greed", dg = 289 },
    { kind = "roll", t = 1500, z = 1429, n = "Nobody's Staff", link = H.drops[4].item, id = 4, q = 4, roll = 7, how = "need", dg = 289 } }""")
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        self.ready()
        self.assertEqual(self.lua("(function() local o = {} for _, d in ipairs(H.e.trip.kills[1].loot) do o[#o+1] = d.n end return table.concat(o, '|') end)()"),
                         "Phantasmal Cloak|Green Gloves")
        a, hold = self.lua("H.e.trip.kills[1].a"), self.lua("H.e.trip.kills[1].hold")
        self.assertGreater(hold, self.lua("H.e.trip.kills[2].hold"))
        self.assertNotIn("Phantasmal", self.frame(a - 0.03)[0])
        words = self.frame(a + 1)[0]
        self.assertIn("Phantasmal Cloak", words)
        self.assertIn("Yours", words)
        self.assertNotIn("Phantasmal", self.frame(a + hold + 0.2)[0])
        # you stand over them the whole time
        self.assertEqual(self.lua("(ns.ReplayInside.You(H.e.trip, %f))" % (a + 0.01)),
                         self.lua("(ns.ReplayInside.You(H.e.trip, %f))" % (a + hold - 0.01)))
        # shown at the boss, so no toast at the door; the one with no boss keeps its toast
        self.assertEqual(self.lua("(function() local o = {} for _, d in ipairs(H.S.deeds) do if d.kind == 'roll' then o[#o+1] = d.n end end return table.concat(o, '|') end)()"),
                         "Nobody's Staff")

    def test_the_door_opens_on_a_painting_that_turns_into_the_map(self):
        for place in ("289", "189"):
            self.assertTrue(self.lua("ns.ReplayPlaces.BY[%s].scene ~= nil" % place))
        self.build(289, "Scholomance", ["Jandice Barov"])
        self.ready()
        self.frame(1)
        self.assertTrue(self.lua("ns.ReplayInside.V.scene.f:IsShown()"))
        self.assertAlmostEqual(self.lua("ns.ReplayInside.V.box:GetAlpha()"), 0)
        self.frame(2.4)
        self.assertTrue(self.lua("ns.ReplayInside.V.scene.f:IsShown()"))
        self.frame(3.3)
        self.assertFalse(self.lua("ns.ReplayInside.V.scene.f:IsShown()"))
        self.assertAlmostEqual(self.lua("ns.ReplayInside.V.box:GetAlpha()"), 1)

    def test_kill_times_and_what_made_a_kill_special(self):
        self.w.run("""H.log = { pulls = {
            { t = H.T + 1000 - 700, dur = 60, name = "Jandice Barov" }, { t = H.T + 1000 - 500, dur = 125, name = "Jandice Barov" },
            { t = H.T + 1000 - 300, dur = 30, reset = true, name = "Jandice Barov" },   -- she went back, nobody wiped
            { t = H.T + 1000 - 200, dur = 30, reset = true, name = "Darkmaster Gandling" },
            { t = H.T + 1000 - 100, dur = 102, kill = true, name = "Jandice Barov" },
            { t = H.T + 1150, dur = 50, kill = true, name = "Rattlegore" } },
            best = { Rattlegore = 80 }, died = { 60 }}""")
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        self.assertEqual(self.lua("H.e.trip.kills[1].when .. '|' .. H.e.trip.kills[1].tag"), "1:42|DOWN ON TRY 3")
        self.assertEqual(self.lua("H.e.trip.kills[2].when .. '|' .. H.e.trip.kills[2].tag"), "0:50|YOUR FASTEST YET")
        self.assertEqual(self.lua("(function() local o = {} for _, q in ipairs(H.e.trip.pops) do o[#o+1] = q.text or ('WIPE' .. q.wipe .. q.sub) end return table.concat(o, '|') end)()"),
                         "YOU DIED|WIPE2after 2:05")
        self.ready()
        w, k = self.lua("H.e.trip.pops[2].a"), self.lua("H.e.trip.kills[1].a")
        self.assertNotIn("WIPE", self.frame(w - 0.02)[0])
        words = self.frame(w + 0.3)[0]
        self.assertIn("WIPE", words)
        self.assertNotIn("JANDICE", words)
        self.assertIn("WIPE  x2", self.frame(w + 0.7)[0])
        words = self.frame(k + 0.5)[0]
        self.assertIn("1:42", words)
        self.assertIn("DOWN ON TRY 3", words)
        self.w.run("H.log.fastest = true H.p = ns.ReplayInside.Plan(H.e)")
        self.assertEqual(self.lua("H.p.kills[1].tag .. '|' .. H.p.kills[2].tag"), "DOWN ON TRY 3|YOUR FASTEST CLEAR")

    def test_an_old_run_says_when_each_boss_fell(self):
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        self.assertEqual(self.lua("H.e.trip.kills[1].when"), "1:35 in")
        self.assertIsNone(self.lua("H.e.trip.kills[1].tag"))
        self.assertEqual(self.lua("#H.e.trip.pops"), 0)

    def test_a_boss_left_standing_is_a_wipe_and_never_a_kill(self):
        self.w.run("""H.log = { pulls = { { t = H.T + 1000, dur = 1, kill = true, name = "Jandice Barov" },
            { t = H.T + 2000, dur = 90, name = "Darkmaster Gandling" } } }""")
        self.build(289, "Scholomance", ["Jandice Barov"])
        self.assertEqual(self.lua("#H.e.trip.kills .. H.e.trip.pops[1].wipe .. H.e.trip.stop"), "11SCHOLOMANCE")
        self.ready()
        for v in range(3, 14):
            words, faces = self.frame(v)
            self.assertNotIn("GANDLING", words + faces.upper())

    def test_a_level_gained_inside_pops_there_and_not_again_at_the_door(self):
        self.w.run("""H.rolls = { { kind = "lvl", t = 1000, z = 1429, lvl = 36 }, { kind = "lvl", t = 1100, z = 1429, lvl = 37 } }""")
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        self.assertEqual(self.lua("H.e.trip.kills[1].tag .. '|' .. H.e.trip.pops[1].text"), "LEVEL 36|LEVEL 37")
        self.assertFalse(self.lua("(function() for _, d in ipairs(H.S.deeds) do if d.kind == 'lvl' then return true end end return false end)()"))

    def test_a_level_gained_on_the_way_stops_the_run_for_its_ding(self):
        # Joe (2026-12-22): one in Scarlet Monastery was "not given a moment to breathe whatsoever"
        self.w.run("""H.rolls = { { kind = "lvl", t = 1100, z = 1429, lvl = 37 } }""")
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        self.w.run("for _, s in ipairs(H.e.trip.seg) do if s.t == 'lvl' then H.up = s end end")
        self.assertGreater(self.lua("H.up.d"), 1.5)
        a, d = self.lua("H.up.a"), self.lua("H.up.d")
        self.assertEqual(self.lua("(function() local I, p = ns.ReplayInside, H.e.trip local x, y = I.You(p, %f) local q, r = I.You(p, %f) return x == q and y == r end)()"
                                  % (a + 0.05, a + d - 0.05)), True, "you stand still for it")
        self.ready()
        beam = """(function() local c = ns.ReplayInside.V.now for i = 1, c.glow.last do
            if tostring(c.glow.list[i]:GetTexture()):find("beam") then return true end end return false end)()"""
        self.assertIn("LEVEL 37", self.frame(a + 0.6)[0])
        self.assertTrue(self.lua(beam), "the ding's column of light")
        self.frame(a + d + 0.3)
        self.assertFalse(self.lua(beam))

    def test_a_level_gained_on_a_boss_lights_up_over_it(self):
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        plain = self.lua("(function() for _, s in ipairs(H.e.trip.seg) do if s.t == 'kill' then return s.d end end end)()")
        self.w.run("""H.rolls = { { kind = "lvl", t = 1000, z = 1429, lvl = 36 } }""")
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        self.assertEqual(self.lua("H.e.trip.kills[1].lvl"), 36)
        self.assertGreater(self.lua("(function() for _, s in ipairs(H.e.trip.seg) do if s.t == 'kill' then return s.d end end end)()"), plain + 0.5)

    def test_bosses_falling_together_are_a_double_kill(self):
        self.build(289, "Scholomance", ["Vectus", "Marduk Blackpool"])
        self.w.run("H.e.bosses[2].t = H.e.bosses[1].t + 14 H.p = ns.ReplayInside.Plan(H.e)")
        self.assertEqual(self.lua("H.p.kills[2].tag"), "DOUBLE KILL")

    def test_the_log_finds_your_best_and_your_fastest(self):
        self.w.run("""local r = ns.Deeds.Rec()
            local g = { "Darkmaster Gandling" }
            r.dg[289] = { name = "Scholomance", log = {
                { t = 100, len = 900, bosses = g, pulls = "150,80,1,1,Darkmaster Gandling" },
                { t = 5000, len = 700, bosses = g, pulls = "5100,30,0,1,Darkmaster Gandling;5200,60,1,1,Darkmaster Gandling", feats = { "untouched" } },
                { t = 9000, len = 800, bosses = g } } }
            _, H.a = ns.ReplayInside.Log(289, 100)
            _, H.b = ns.ReplayInside.Log(289, 5000)
            _, H.c = ns.ReplayInside.Log(289, 9000)""")
        self.assertFalse(self.lua("H.a.fastest"))
        self.assertTrue(self.lua("H.b.fastest"))
        self.assertFalse(self.lua("H.c.fastest"))
        self.assertEqual(self.lua("H.b.best['Darkmaster Gandling'] .. '|' .. #H.b.pulls"), "80|2")

    def camera(self):
        return self.lua("""(function()
            local I, p = ns.ReplayInside, H.e.trip
            local peak, travel, out, px, py, pf = 0, 0, {}, nil, nil, nil
            for v = 3.2, p.done, 0.02 do
                local l
                for _, x in ipairs(p.vis) do if x.a <= v then l = x end end
                local z, X, Y = I.Camera(l, v, 668)
                local x, y = (501 - X) / z, (311 - Y) / z
                if pf == l then
                    local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2) * z
                    peak, travel = math.max(peak, d / 0.02), travel + d
                end
                px, py, pf = x, y, l
                if v >= l.a + l.d then
                    local ax, ay = I.You(p, math.min(v, p.last))
                    ax, ay = X + ax * z, Y + ay * z
                    if ax < 15 or ax > 987 or ay < 15 or ay > 607 then out[#out + 1] = ("%.1f: %.0f,%.0f"):format(v, ax, ay) end
                end
            end
            return peak .. ";" .. travel .. ";" .. table.concat(out, " ")
        end)()""").split(";")

    def test_the_camera_moves_softly_and_keeps_you_in_view(self):
        for dg, name, bosses in ((289, "Scholomance", ["Jandice Barov", "Rattlegore", "Lorekeeper Polkelt", "Doctor Theolen Krastinov",
                                                       "Instructor Malicia", "Darkmaster Gandling"]),
                                 (189, "Scarlet Monastery", ["Houndmaster Loksey", "Arcanist Doan"])):
            self.build(dg, name, bosses)
            peak, travel, out = self.camera()
            self.assertLess(float(peak), 700, name)
            self.assertGreater(float(travel), 300, name)
            self.assertEqual(out, "", name)

    def test_the_ending_is_the_way_in_backwards(self):
        self.build(289, "Scholomance", ["Darkmaster Gandling"])
        self.ready()
        at = "(function() local f = ns.ReplayInside.V.scene.f return ('%.0f %.0f %.2f'):format(f:GetWidth(), f:GetHeight(), f:IsShown() and f:GetAlpha() or 0) end)()"
        L = self.lua("H.e.trip.L")
        for m in (0.2, 0.5, 1.5, 2.7, 2.9):
            self.frame(m)
            way_in = self.lua(at)
            self.frame(L - m / self.lua("ns.ReplayInside.OUT"))  # the same, quicker
            self.assertEqual(self.lua(at), way_in, m)
        self.assertIn("SCHOLOMANCE CLEARED", self.frame(L - 1.5)[0])

    def test_a_shot_shows_every_room_you_go_to(self):
        self.assertEqual(self.lua("""(function()
            local out = {}
            for id, place in pairs(H.mapped()) do
                for boss, n in pairs(ns.ReplayPlaces.Net(place).room) do
                    local box = { n.x, n.y, n.x, n.y }
                    for _, o in pairs(ns.ReplayPlaces.Net(place).room) do
                        if o.f == n.f then box = { math.min(box[1], o.x), math.min(box[2], o.y), math.max(box[3], o.x), math.max(box[4], o.y) } end
                    end
                    local z, X, Y = ns.ReplayInside.Shot({ box = box }, 668)
                    local x, y = X + n.x * z, Y + n.y * z
                    if x < 30 or x > 972 or y < 20 or y > 668 - 46 - 20 then out[#out + 1] = boss .. " " .. x .. "," .. y end
                end
            end
            return table.concat(out, "; ")
        end)()"""), "")

    def test_the_group_comes_from_the_runs_own_log(self):
        self.w.run("""local r = ns.Deeds.Rec()
            r.dg[289] = { log = { { t = 5, party = { { name = "Aa", class = "Shaman" }, { name = ns.myName, class = "MAGE" }, { name = "Bb", class = "WARLOCK" } } } } }""")
        self.assertEqual(self.lua("table.concat((ns.ReplayInside.Log(289, 5)), ',')"), "SHAMAN,WARLOCK")
        self.assertIsNone(self.lua("ns.ReplayInside.Log(289, 6)"))


class Dice(InsideTheMap):
    """A drop you and somebody else both rolled Need on (ReplayDice.lua)."""

    def drop(self, rows, q=4, kind="need", me=False, winner="Mic Hael", item=1, n="Soulrip Staff"):
        """rows: (name, class, roll or "", kind); yours is "Tester"."""
        mine = [r for r in rows if r[0] == "Tester"]
        top = [r for r in rows if r[0] == winner] or mine
        return ('{ item = "|cnIQ%d:|Hitem:%d::::|h[%s]|h|r", q = %d, boss = "Jandice Barov", winner = "%s", wclass = "%s", wkind = "need", '
                'wroll = %s, me = %s, roll = %s, kind = "%s", all = { %s } }') % (
            q, item, n, q, "Tester" if me else winner, top[0][1], top[0][2] or "nil", "true" if me else "nil", mine[0][2] or "nil", kind,
            ", ".join('"%s;%s;%s;%s"' % r for r in rows))

    FEW = [("Tester", "WARRIOR", 45, "need"), ("Barson Bighorns", "DRUID", 6, "need"), ("Plain Joe", "MAGE", "", "greed")]
    MANY = [("Michael Antique", "HUNTER", 91, "need"), ("Beefy Tricks", "DRUID", 77, "need"), ("The Daedra", "DRUID", 76, "need"),
            ("Magicsam Thewise", "MAGE", 57, "need"), ("Sheriff Bob", "HUNTER", 45, "need"), ("Barson Bighorns", "DRUID", 22, "need"),
            ("Tester", "WARRIOR", 16, "need")] + [("Extra%s One" % c, "PALADIN", "", "pass") for c in "abcdefghij"]

    def plan(self, *a, **k):
        self.w.run("H.d = ns.ReplayDice.Plan(%s)" % self.drop(*a, **k))
        return self.lua("H.d ~= nil")

    def test_only_a_fought_over_rare_gets_them(self):
        self.assertTrue(self.plan(self.FEW, me=True))
        self.assertFalse(self.plan(self.FEW, me=True, q=2))              # a green
        self.assertFalse(self.plan(self.FEW[:1] + self.FEW[2:], me=True))  # nobody else on Need
        greed = [("Tester", "WARRIOR", "", "greed")] + self.FEW[1:]
        self.assertFalse(self.plan(greed, kind="greed", winner="Barson Bighorns"))
        self.assertFalse(self.lua("ns.ReplayDice.Plan({ q = 4, kind = 'need', roll = 5 }) ~= nil"))  # an old drop, without everyone's rolls

    def test_the_numbers_land_lowest_first_and_the_winner_last(self):
        for rows, me, win in ((self.FEW, True, "Tester"), (self.MANY, False, "Michael Antique")):
            self.assertTrue(self.plan(rows, me=me, winner=win))
            order = self.lua("""(function() local l = {} for _, p in ipairs(H.d.who) do if p.r then l[#l + 1] = p end end
                table.sort(l, function(a, b) return a.at < b.at end)
                local o = {} for _, p in ipairs(l) do o[#o + 1] = p.r end return table.concat(o, ",") end)()""")
            self.assertEqual(order, ",".join(str(v) for v in sorted(r[2] for r in rows if r[2] != "")))
            self.assertEqual(self.lua("H.d.win.full"), win)
            # time to read them once the last is down
            self.assertGreater(self.lua("H.d.L - H.d.won"), 3)
        self.assertLess(self.lua("H.d.L"), 9)

    def test_a_tie_goes_to_whoever_the_game_gave_it_to(self):
        rows = [("Tester", "WARRIOR", 50, "need"), ("Mic Hael", "WARLOCK", 50, "need")]
        self.plan(rows, me=True)
        self.assertTrue(self.lua("H.d.win == H.d.me"))
        self.plan(rows, me=False)
        self.assertEqual(self.lua("H.d.win.full"), "Mic Hael")

    def test_yours_stands_in_the_middle_of_the_front_row_whatever_you_rolled(self):
        self.plan(self.MANY, winner="Michael Antique")   # the lowest of seven
        front = self.lua("(function() local n = 0 for _, p in ipairs(H.d.who) do if p.front then n = n + 1 end end return n end)()")
        self.assertEqual(front, 6)                       # the five best, and you
        xs = self.lua("(function() local o = {} for _, p in ipairs(H.d.who) do if p.front then o[#o + 1] = p.x end end table.sort(o) return table.concat(o, ',') end)()")
        xs = [float(x) for x in xs.split(",")]
        self.assertEqual(xs.index(self.lua("H.d.me.x")), 2)
        self.assertGreater(min(xs), 62)
        self.assertLess(max(xs), 1002 - 62)
        self.assertLess(self.lua("H.d.me.at"), self.lua("H.d.win.at"))

    def test_a_raid_of_forty_fits(self):
        self.plan(self.MANY + [("More%d Of" % i, "PRIEST", "", "greed") for i in range(23)], winner="Michael Antique")
        self.assertEqual(self.lua("#H.d.who"), 40)
        self.assertEqual(self.lua("""(function() local bad = 0 for _, p in ipairs(H.d.who) do
            if p.hx < 20 or p.hx > 982 or p.hy < 60 or p.hy > 500 or not p.front and (p.x < 20 or p.x > 982 or p.y > 262) then bad = bad + 1 end end return bad end)()"""), 0)

    def show(self, v):
        """The dice v seconds from the door: words, and yours as { r, g, b, size, arrow }."""
        self.frame(v)
        self.w.run("""local V = ns.ReplayDice.V
            local o, die = {}, nil
            H.arrow = 0
            for _, l in ipairs({ V.back, V.front, V.top }) do
                for i = 1, l.words.last do o[#o + 1] = l.words.list[i].fs:GetText() end
                for i = 1, l.sign.last do if tostring(l.sign.list[i]:GetTexture()):match("arrow$") then H.arrow = H.arrow + 1 end end
                for i = 1, l.rim.last do if tostring(l.rim.list[i]:GetTexture()):match("die%-edge$") then
                    H.mine = l.die.list[1]
                    for j = 1, l.die.last do
                        local d, e = l.die.list[j], l.rim.list[i]
                        local _, _, _, x, y = d:GetPoint(1)
                        local _, _, _, x2, y2 = e:GetPoint(1)
                        if x == x2 and y == y2 then H.mine = d end
                    end
                end end
            end
            H.said = V.root:IsShown() and table.concat(o, "|") or "" """)
        return self.lua("H.said")

    def test_in_a_run_they_come_after_the_kill_and_before_what_dropped(self):
        self.w.run("H.drops = { %s }" % self.drop(self.MANY, winner="Michael Antique"))
        self.build(289, "Scholomance", ["Jandice Barov", "Rattlegore"])
        self.ready()
        k = "H.e.trip.kills[1]"
        at = self.lua(k + ".a + " + k + ".diceAt")
        won = at + self.lua(k + ".dice.won")
        self.assertEqual(self.show(at - 0.1), "")
        for v in (at - 0.1, at + 0.5, won - 0.05):
            words = self.show(v) + "|" + self.lua("H.in_")
            self.assertNotIn("WON", words)
            self.assertNotIn("Michael Antique", words)
            self.assertNotIn("EPIC", words)
        self.assertEqual(self.lua("H.arrow"), 1)
        gold = [self.lua("select(%d, H.mine:GetVertexColor())" % i) for i in (1, 2, 3)]
        said = self.show(won + 0.6)
        self.assertIn("MICHAEL WON", said)
        self.assertIn("You", said.split("|"))
        self.assertIn("The Daedra", said)
        self.assertEqual(self.lua("H.arrow"), 1)
        self.assertEqual(gold, [self.lua("select(%d, H.mine:GetVertexColor())" % i) for i in (1, 2, 3)])   # it never dims
        end = at + self.lua(k + ".dice.L")
        self.assertEqual(self.show(end + 0.8), "")
        self.assertIn("Michael Antique", self.lua("H.in_"))
        self.assertGreater(self.lua(k + ".a + " + k + ".hold"), end + 1)

    def test_the_clock_gives_them_their_time(self):
        self.w.run("H.drops = { %s }" % self.drop(self.FEW, me=True))
        self.build(289, "Scholomance", ["Jandice Barov"])
        u = self.lua("H.e.u + H.e.trip.kills[1].a + H.e.trip.kills[1].diceAt + 1")
        self.assertLess(self.lua("ns.ReplayPlan.EffectiveRate(H.S, %f, 2)" % u), 1.2)

    def test_a_run_without_a_map_plays_them_at_the_door(self):
        self.w.run("ns.ReplayPlaces.BY[36] = nil H.drops = { %s }" % self.drop(self.FEW, me=True))
        self.w.run("H.rolls = { { kind = 'roll', t = 1500, z = 1429, n = 'Soulrip Staff', link = H.drops[1].item, id = 1, q = 4, roll = 45, how = 'need', dg = 36 } }")
        self.build(36, "The Deadmines", ["Rhahk'Zor"])
        self.ready()
        self.w.run("for _, d in ipairs(H.S.deeds) do if d.kind == 'roll' then H.r = d end end")
        self.assertAlmostEqual(self.lua("H.r.u1 - H.r.u"), self.lua("H.r.dice.L"), places=3)
        self.assertIn("YOU WON", self.show(self.lua("H.r.u + H.r.dice.won + 0.5 - H.e.u")))
        self.assertEqual(self.lua("#H.toasts"), 0)      # not the toast as well


class TimeToRead(ReplayDeeds):
    """What there is to read stays by the wall clock, whatever the speed (ReplayRead.lua)."""

    def seconds(self, a, b, rate):
        """Real seconds the replay takes from a to b."""
        return self.lua("""(function() local u, t = %s, 0
            while u < %s do u = u + ns.ReplayPlan.EffectiveRate(H.S, u, %s) / 60 t = t + 1 / 60 end return t end)()""" % (a, b, rate))

    def test_the_dice_take_as_long_at_every_speed(self):
        d = Dice()
        d.w = self.w
        self.w.run("for id in pairs(ns.ReplayPlaces.BY) do ns.DungeonLore.Adopt(id, ns.DungeonLore.NameOf(id)) end")
        self.w.run("H.drops = { %s }" % d.drop(d.MANY, winner="Michael Antique"))
        d.build(289, "Scholomance", ["Jandice Barov"])
        d.ready()
        self.w.run("ns.ReplayRead.Load(H.S)")
        k = "H.e.trip.kills[1]"
        at = "H.e.u + %s.a + %s.diceAt" % (k, k)
        for rate in (1, 2, 4):
            self.assertAlmostEqual(self.seconds(at, "%s + %s.dice.L" % (at, k), rate), self.lua(k + ".dice.L"), delta=0.15)
            self.assertGreater(self.seconds("%s + %s.dice.won" % (at, k), "%s + %s.dice.L" % (at, k), rate), 3)

    def test_the_spirit_healer_can_be_read_on_every_trip(self):
        BackFromTheDead.setUp(self)
        BackFromTheDead.night(self, 10)
        self.w.run("ns.ReplayRead.Load(H.S)")
        for rate, least in ((1, 1.25), (2, 1.1), (4, 0.8)):
            for i in (1, 3, 10):
                h = "H.h[%d]" % i
                self.assertGreater(self.seconds(h + ".u0 + ns.ReplayPlan.SPIRIT.soul + 0.1", h + ".u1 + 0.9", rate), least, (rate, i))

    def test_a_higher_speed_shortens_the_stop_with_her(self):
        # Joe, 2026-12-28: "lingers too much on 2x", "fine for 1x"
        BackFromTheDead.setUp(self)
        BackFromTheDead.night(self, 10)
        self.w.run("ns.ReplayRead.Load(H.S)")
        for i in (1, 3, 10):
            one, two, four = (self.seconds("H.h[%d].u0" % i, "H.h[%d].u1" % i, r) for r in (1, 2, 4))
            self.assertLess(two, one * 0.88, i)
            self.assertLess(four, two * 0.88, i)
        self.w.run("H.S.holds = { { 1, 2, 0.5, true }, { 3, 4, 0.5 } }")
        self.assertAlmostEqual(self.lua("ns.ReplayPlan.EffectiveRate(H.S, 1.5, 1)"), 0.5)   # 1x as it was
        self.assertAlmostEqual(self.lua("ns.ReplayPlan.EffectiveRate(H.S, 3.5, 2)"), 0.5)   # the rest gives nothing

    def test_you_see_whose_drop_it_is_before_the_dice(self):
        d = Dice()
        d.w = self.w
        self.w.run("for id in pairs(ns.ReplayPlaces.BY) do ns.DungeonLore.Adopt(id, ns.DungeonLore.NameOf(id)) end")
        self.w.run("H.drops = { %s }" % d.drop(d.MANY, winner="Michael Antique"))
        d.build(289, "Scholomance", ["Jandice Barov"])
        d.ready()
        self.w.run("ns.ReplayRead.Load(H.S)")
        k = "H.e.trip.kills[1]"
        at = "H.e.u + %s.a" % k
        p = "H.e.trip"
        for rate in (1, 2, 4):
            self.assertGreater(self.seconds(at, "%s + %s.diceAt" % (at, k), rate), 1.15, rate)
            # and how the run ended stands as long as it does at 1x
            ends = "H.e.u + %s.done + ns.ReplayInside.BACK" % p, "H.e.u + %s.L - %s.way.intro / ns.ReplayInside.OUT" % (p, p)
            self.assertGreater(self.seconds(*ends, rate), 0.85 * self.seconds(*ends, 1), rate)

    def test_a_dungeon_boss_s_drops_are_up_a_quarter_of_a_second_less(self):
        d = Dice()
        d.w = self.w
        self.w.run("for id in pairs(ns.ReplayPlaces.BY) do ns.DungeonLore.Adopt(id, ns.DungeonLore.NameOf(id)) end")
        self.w.run("""H.drops = { { item = "|cnIQ3:|Hitem:5191::|h[Cruel Barb]|h|r", boss = "Jandice Barov", q = 3, me = true, wkind = "need" } }""")
        d.build(289, "Scholomance", ["Jandice Barov"])
        d.ready()
        k = "H.e.trip.kills[1]"
        self.assertEqual(self.lua(k + ".trim"), 0.25)
        a, b = "H.e.u + %s.a" % k, "H.e.u + %s.a + %s.hold" % (k, k)
        self.w.run("ns.ReplayRead.Load(H.S)")
        less = self.seconds(a, b, 2)
        self.w.run(k + ".trim = nil ns.ReplayRead.Load(H.S)")
        self.assertAlmostEqual(self.seconds(a, b, 2) - less, 0.25, delta=0.06)

    def test_a_matchs_name_moments_and_result_can_be_read(self):
        self.build("")
        self.w.run("H.S.holds = nil")
        self.w.run("""local P = ns.ReplayPlan
            H.S.deeds = { { kind = 'bg', u = 5, u1 = 12, film = { told = { { 1, 2, 1.1 }, { 4, 6, 2.4 } } } } }
            ns.ReplayRead.Load(H.S)""")
        for rate in (1, 2, 4):
            self.assertGreater(self.seconds(6, 7, rate), 1.0, rate)
            self.assertGreater(self.seconds(9, 11, rate), 2.2, rate)

    def test_the_way_between_isnt_slowed(self):
        self.build("")
        self.w.run("ns.ReplayRead.Load(H.S)")
        free = self.lua("""(function() local S, n, bad = H.S, 0, 0
            for u = 0, S.over, 0.05 do
                local near = false
                for _, q in ipairs(S.holds) do if u > q[1] - 0.11 and u < q[2] + 0.11 then near = true end end
                if not near then
                    local a, holds = ns.ReplayPlan.EffectiveRate(S, u, 2), S.holds
                    S.holds = nil
                    n = n + 1
                    if ns.ReplayPlan.EffectiveRate(S, u, 2) ~= a then bad = bad + 1 end
                    S.holds = holds
                end
            end
            return n > 50 and bad end)()""")
        self.assertEqual(free, 0)

    def test_words_are_counted_and_slow_motion_stays_slow(self):
        self.assertEqual(self.lua("ns.ReplayRead.Words('Mic Hael  \\194\\183  Need 2')"), 4)
        self.build("")
        self.w.run("H.S.holds = { { 1, 2, 0.8 } }")
        self.assertAlmostEqual(self.lua("ns.ReplayPlan.EffectiveRate(H.S, 1.5, 0.5)"), 0.5)
        self.w.run("H.S.holds = { { 1, 2, 0.2 } }")
        self.assertAlmostEqual(self.lua("ns.ReplayPlan.EffectiveRate(H.S, 1.5, 0.5)"), 0.2)


class BackFromTheDead(ReplayDeeds):
    """The Spirit Healer and the way back (Joe, 2026-12-22)."""

    def setUp(self):
        self.w = harness.Wow(addon_dir=ADDON_DIR)
        from test_replay_plan import world
        world(self.w).login()   # the zones at their real size: a graveyard is a walk away, not a trip
        self.w.run("H = __H")
        self.w.run(SEED)

    def night(self, n):
        self.w.run("""
local Plan, T = ns.ReplayPlan, H.T
local function walk(k, x0, y0, x1, y1, t0, t1)
    local p = {}
    for i = 0, 20 do local f = i / 20 p[#p + 1] = { x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, t0 + (t1 - t0) * f } end
    return { z = 1429, k = k, p = p }
end
local st, ev = {}, {}
for i = 0, %d - 1 do
    local t = T + i * 1000
    st[#st + 1] = walk("w", 0.30, 0.60, 0.45, 0.55, t, t + 600)
    ev[#ev + 1] = { kind = "death", t = t + 601, z = 1429, x = 0.45, y = 0.55 }
    st[#st + 1] = walk("g", 0.60, 0.40, 0.45, 0.55, t + 640, t + 800)
end
st[#st + 1] = walk("w", 0.45, 0.55, 0.30, 0.60, T + %d * 1000 - 190, T + %d * 1000 + 300)
H.S = Plan.Build(H.src({ strokes = st, events = ev }))
H.h, H.z = {}, H.S.rez
for _, h in ipairs(H.S.hops) do if h.kind == "spirit" then H.h[#H.h + 1] = h end end
""" % (n, n, n))
        InsideTheMap.ready(self)

    def test_each_trip_is_quicker_and_you_rise_once_for_each(self):
        self.night(4)
        self.assertEqual(self.lua("#H.h"), 4)
        self.assertEqual(self.lua("#H.z"), 4)
        self.assertEqual([round(self.lua("H.h[%d].u1 - H.h[%d].u0" % (i, i)), 2) for i in (1, 2, 3, 4)], [2.0, 1.3, 0.95, 0.95])
        self.assertGreater(self.lua("H.z[1].u - H.h[1].u1"), 0.3)   # the ghost's run is seen

    def test_she_has_a_line_a_trip_and_keeps_quiet_after_the_tenth(self):
        self.night(11)
        for i in (1, 2, 10, 11):
            self.w.run(FRAME.replace("__u", "(H.h[%d].u0 + 1.1)" % i))
            words = self.lua("H.words").split("|")
            self.assertIn("Spirit Healer", words)
            if i < 11:
                self.assertIn(self.lua("ns.ReplayHud.HEALS[%d]" % i), words)
            self.assertEqual(self.lua("ns.ReplayHud.V.bubble:IsShown()"), i < 11)

    def test_the_world_is_cold_until_you_rise_then_colour_runs_out(self):
        self.night(1)
        def at(u):
            self.w.run(FRAME.replace("__u", u))
            return self.lua("ns.ReplayDraw.V.drain"), self.lua("ns.ReplayDraw.V.rise and ns.ReplayDraw.V.rise.r")
        self.assertEqual(at("(H.z[1].u - 0.05)"), (1, None))
        _, r1 = at("(H.z[1].u + 0.2)")
        self.assertTrue(self.lua("(function() for _, s in pairs(ns.ReplayDraw.V.sheets) do if s and s.bloom and s.bloom.on then return true end end return false end)()"))
        _, r2 = at("(H.z[1].u + 0.7)")
        self.assertGreater(r2, r1)
        self.assertEqual(at("(H.z[1].u + 1)"), (0, None))


# (they borrow the helpers, not the tests)
for sub, base in ((Dice, InsideTheMap), (BackFromTheDead, ReplayDeeds), (TimeToRead, ReplayDeeds)):
    for name in dir(base):
        if name.startswith("test_") and name not in vars(sub):
            setattr(sub, name, None)
del sub, base   # or the loader runs the last one twice


if __name__ == "__main__":
    unittest.main()
