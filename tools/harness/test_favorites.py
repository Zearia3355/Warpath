"""Favorite campaigns (3.10.5): the ribbon on a campaign's page, the Favorites tab, and that a favorite is never let go."""
import sys, unittest
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import harness
from test_deeds import STUBS


def seed(w, n, kills=1):
    """n closed campaigns, newest first, a day apart."""
    w.run(f"""
        local now = time()
        WarpathDB.campaigns = {{}}
        for i = 1, {n} do
            WarpathDB.campaigns[i] = {{ id = i, start = now - (i + 1) * 86400, stop = now - (i + 1) * 86400 + 3600, played = 3600, cur = 0,
                kills = {kills}, deaths = 0, best = {kills}, streak = 0, yards = 5000, sightings = 0, avenged = 0, grudges = 0,
                zones = {{ [1424] = {{ k = {kills}, d = 0 }} }}, dl = {{}},
                kl = {kills} > 0 and {{ {{ n = "Foe", f = "Foe-R", c = "MAGE", z = 1424, x = 0.5, y = 0.5, t = now - (i + 1) * 86400 + 60 }} }} or {{}} }}
        end
        ns.db.campaigns = WarpathDB.campaigns""")


def close_one(w):
    """The open campaign, with a kill, ends and is filed."""
    w.run("""local c = ns.db.campaign c.kills, c.stop, c.start, c.id = 1, time() - 8000, time() - 9000, "new"
        ns.session.kills = 1 ns.Campaign.Begin()""")


class Kept(unittest.TestCase):
    def setUp(self):
        self.w = harness.Wow()
        self.w.lua.execute(STUBS, self.w.H)
        self.w.login()
        self.H = self.w.H

    def ids(self):
        return self.w.eval("(function() local t = {} for _, c in ipairs(ns.db.campaigns) do t[#t + 1] = tostring(c.id) end return table.concat(t, ' ') end)()").split()

    def test_a_favorite_outlives_the_limit_and_takes_no_ones_place(self):
        seed(self.w, 30)
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaigns[30], true)")
        for _ in range(3):
            close_one(self.w)
        ids = self.ids()
        self.assertIn("30", ids, "the favorite stays")
        self.assertEqual(len(ids), 31, "30 others beside it")
        self.assertEqual(ids[-3:], ["26", "27", "30"], "the oldest others went")

    def test_without_favorites_the_limit_is_as_it_was(self):
        seed(self.w, 30)
        close_one(self.w)
        self.assertEqual(self.ids()[-1], "29")
        # a shared one stays, up to 20 past the limit
        self.w.run("ns.db.campaigns[30].sent = { { w = 'say', at = 1, text = 'x' } }")
        close_one(self.w)
        self.assertEqual(self.ids()[-2:], ["27", "29"])

    def test_the_open_campaign_can_be_one_and_stays_one(self):
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaign, true) ns.db.campaign.stop = time() - 8000 ns.Campaign.Begin()")
        self.assertEqual(self.w.eval("#ns.db.campaigns"), 1, "kept, though nothing happened in it")
        self.assertTrue(self.w.eval("ns.db.campaigns[1].fav ~= nil"))

    def test_it_says_which_would_be_lost(self):
        seed(self.w, 31)
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaigns[31], true) ns.Campaign.SetFavorite(ns.db.campaigns[5], true)")
        self.assertTrue(self.w.eval("ns.Campaign.Slips(ns.db.campaigns[31])"))
        self.assertFalse(self.w.eval("ns.Campaign.Slips(ns.db.campaigns[5])"))
        self.assertFalse(self.w.eval("ns.Campaign.Slips(ns.db.campaign)"))
        # and it's right: off the list, the next close lets it go
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaigns[31], false)")
        close_one(self.w)
        self.assertNotIn("31", self.ids())

    def test_its_deeds_are_spared_when_the_list_is_cut(self):
        seed(self.w, 2)
        self.w.run("""local f, n = ns.db.campaigns[2], ns.db.campaigns[1]
            ns.Campaign.SetFavorite(f, true)
            ns.db.deeds = { { k = "lvl", lvl = 10, t = f.start + 5 }, { k = "lvl", lvl = 11, t = f.start + 6 } }
            for i = 1, 2998 do ns.db.deeds[i + 2] = { k = "quest", t = n.start + i / 10 } end""")
        self.w.fire("PLAYER_LEVEL_UP", 42)
        self.assertEqual(self.w.eval("#ns.db.deeds"), 3000)
        self.assertEqual(self.w.eval("ns.db.deeds[1].lvl"), 10)
        self.assertEqual(self.w.eval("ns.db.deeds[2].lvl"), 11)
        self.assertAlmostEqual(self.w.eval("ns.db.deeds[3].t - ns.db.campaigns[1].start"), 0.2, places=5, msg="the oldest other deed went")
        self.assertEqual(self.w.eval("#ns.Deeds.Between(ns.db.campaigns[2].start, ns.db.campaigns[2].stop)"), 2)

    def run_once(self):
        self.H.dg = "Scholomance"
        self.w.fire("ZONE_CHANGED_NEW_AREA")
        self.w.advance(1200)
        self.w.fire("ENCOUNTER_END", 2801, "Darkmaster Gandling", 1, 5, 1)
        self.H.dg = None
        self.w.fire("ZONE_CHANGED_NEW_AREA")
        self.w.advance(31 * 60)

    def test_its_dungeon_runs_keep_their_details(self):
        self.run_once()
        t = self.w.eval("ns.Deeds.Rec().dg[289].log[1].t")
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaign, true) ns.db.campaign.stop = time() - 8000 ns.Campaign.Begin()")
        # the favorite ended after its run did, as the clock has it
        self.w.run("local c = ns.db.campaigns[1] c.stop = time() - 60")
        self.w.advance(120)
        for _ in range(11):
            self.run_once()
        self.assertEqual(self.w.eval("#ns.Deeds.Rec().dg[289].log"), 10, "the dungeon's page still has its last 10")
        self.assertEqual(self.w.eval("#ns.db.campaigns[1].runlog"), 1, "only the favorite's own run is held")
        self.assertEqual(self.w.eval("ns.Deeds.RunLog(289)[1].t"), t)
        self.assertEqual(self.w.eval("#ns.Deeds.RunLog(289)"), 11)
        self.w.lua.globals()["__t"] = t
        self.assertTrue(self.w.eval("(select(2, ns.ReplayInside.Log(289, __t))) ~= nil"), "its replay still finds the run's details")
        self.assertIsNone(self.w.eval("ns.CampShare.Clean(ns.db.campaigns[1]).runlog"), "never sent to a friend")
        self.assertIsNone(self.w.eval("ns.CampShare.Clean(ns.db.campaigns[1]).fav"))


class Page(unittest.TestCase):
    M = "ns.ChronCampaigns.Frames().mark"

    def setUp(self):
        self.w = harness.Wow().login()
        seed(self.w, 31)
        self.w.run("ns.cfg.chronQuiet = true")
        self.w.run("ns.Chronicle.Open(false, 'campaigns')")
        self.w.run("for _, t in ipairs(__H.timers) do if t.interval then t.cancelled = true end end WARPATH_STILL = nil")

    def fire(self, script, what=None):
        what = what or self.M
        self.w.run(f"local b = {what} b:GetScript('{script}')(b)")

    def settle(self):
        for _ in range(20):
            self.w.advance(1 / 60)
            self.w.run("ns.Book.Motion.Step(GetTime())")

    def length(self):
        return self.w.eval(self.M + ".shown")

    def tab(self, i):
        self.fire("OnClick", f"ns.ChronCampaigns.Frames().switch.halves[{i}]")

    def at(self, k):
        return self.w.eval("ns.ChronCampaigns.MARK." + k)

    def test_a_click_drops_the_ribbon_and_another_lifts_it(self):
        ev = self.w.eval
        self.assertEqual(self.length(), self.at("off"))
        self.fire("OnEnter")
        self.settle()
        self.assertEqual(self.length(), self.at("hover"))
        self.fire("OnClick")
        first = self.length()
        self.assertAlmostEqual(first, self.at("hover"), places=3, msg="the drop starts from where the ribbon hangs")
        last = first
        for _ in range(20):
            self.w.advance(1 / 60)
            self.w.run("ns.Book.Motion.Step(GetTime())")
            self.assertGreaterEqual(self.length(), last - 1e-6, "it only goes down")
            last = self.length()
        self.assertTrue(ev("ns.Chron.view.list[1].fav ~= nil"))
        self.assertTrue(ev(self.M + ".star:IsShown()"))
        self.assertFalse(ev(self.M + ".plain:IsShown()"))
        self.fire("OnLeave")
        self.settle()
        self.assertEqual(self.length(), self.at("on"))
        self.fire("OnClick")
        self.settle()
        self.assertIsNone(ev("ns.Chron.view.list[1].fav"))
        self.assertEqual(self.length(), self.at("off"))
        self.assertIsNone(self.w.H.errors)

    def test_the_ribbon_is_the_page_s_own(self):
        self.fire("OnClick")
        self.settle()
        self.w.run("ns.ChronCampaigns.Turn(1)")
        self.assertEqual(self.length(), self.at("off"), "the next campaign isn't one")
        self.w.run("ns.ChronCampaigns.Turn(-1)")
        self.assertEqual(self.length(), self.at("on"))

    def test_the_tab_lists_replays_reads_and_removes(self):
        ev = self.w.eval
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaigns[3], true) ns.Campaign.SetFavorite(ns.db.campaigns[7], true)")
        self.tab(2)
        self.assertEqual(ev("ns.Chron.view.favPick.c.id"), 3, "the newest is chosen")
        self.w.run("ns.ChronShared.Click({ kind = 'fav', c = ns.db.campaigns[7] })")
        self.assertEqual(ev("ns.Chron.view.favPick.c.id"), 7)
        self.w.run("ns.ChronShared.Act('read')")
        self.assertEqual(ev("ns.ChronCampaigns.Frames().camp.id"), 7, "Read it opens its page")
        self.assertIsNone(ev("ns.Chron.view.campMode"))
        self.tab(2)
        self.w.run("ns.ChronShared.Act('remove')")
        self.assertIsNone(ev("ns.db.campaigns[7].fav"))
        self.assertEqual(ev("#ns.db.campaigns"), 31, "off the list, not deleted")
        self.assertEqual(ev("ns.Chron.view.favPick.c.id"), 3)
        self.tab(3)
        self.assertIsNone(ev("ns.Chron.view.sharedPick"), "the Shared tab keeps its own choice")
        self.tab(1)
        self.assertIsNone(self.w.H.errors)

    def test_the_open_one_reads_before_anything_happened_in_it(self):
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaign, true) ns.Chron.pages.campaigns.Refresh()")
        self.tab(2)
        self.w.run("ns.ChronShared.Act('read')")
        self.assertTrue(self.w.eval("ns.ChronCampaigns.Frames().camp == ns.db.campaign"))

    def test_taking_off_one_that_would_be_lost_asks_first(self):
        ev = self.w.eval
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaigns[31], true)")
        self.tab(2)
        self.w.run("ns.ChronShared.Act('remove')")
        self.assertEqual(ev("__H.popups[#__H.popups].which"), "WARPATH_FAV_REMOVE")
        self.assertTrue(ev("ns.db.campaigns[31].fav ~= nil"), "nothing yet")

    def test_a_quiet_favorite_shows_without_the_quiet_box(self):
        ev = self.w.eval
        seed(self.w, 4, kills=0)
        self.w.run("ns.Campaign.SetFavorite(ns.db.campaigns[3], true) ns.cfg.chronQuiet = nil ns.Chron.pages.campaigns.Refresh()")
        self.assertEqual(ev("#ns.Chron.view.list"), 2, "the newest and the favorite")
        self.assertEqual(ev("ns.Chron.view.list[2].id"), 3)
        self.assertEqual(ev("ns.Chron.view.quietN"), 2, "the box counts only the hidden ones")


if __name__ == "__main__":
    unittest.main()
