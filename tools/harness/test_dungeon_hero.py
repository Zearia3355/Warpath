"""Dungeon pages' hero plates and feat gallery (stylist, Joe 2026-12-17 "FLEX it"; picked B + side banners):
every dungeon has its own engraved roundel and a plain caption that fits the ribbon, every feat name fits its
well in at most two lines (never cut with "..."), and the figures hang on the banners, dashes before a first run."""
import sys, unittest
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import harness

RIBBON_TEXT = 150      # the ribbon's band is 168 px; 9 px clear each side


class DungeonHero(unittest.TestCase):
    def setUp(self):
        # measured at the widths the game draws (book_render --fonts game)
        import book_render as B
        self.w, _ = B.boot(name="Lethality", fonts="game", faction="Horde")

    def test_every_dungeon_has_its_own_scene(self):
        self.w.run("H = {} for _, d in ipairs(ns.ChronDungeons.LIST) do H[#H + 1] = d.name .. '=' .. ns.ChronDungeons.HeroKey(d) end")
        for row in self.w.eval("table.concat(H, ';')").split(";"):
            name, key = row.split("=")
            with self.subTest(name=name):
                self.assertNotEqual(key, "forever", name)
        self.w.run("H = {} for name in pairs(ns.DungeonLore.BYNAME) do H[#H + 1] = ns.ChronDungeons.HeroKey({ name = name, art = 'forever' }) end")
        keys = self.w.eval("table.concat(H, ';')").split(";")
        self.assertEqual(len(keys), 8)
        self.assertNotIn("forever", keys)
        self.assertEqual(len(set(keys)), 8)
        self.assertEqual(self.w.eval("ns.ChronDungeons.HeroKey({ name = 'Somewhere new', art = 'forever' })"), "forever")

    def test_every_caption_fits_the_ribbon(self):
        self.w.run("fs = ns.Book.Str(UIParent, 'gari', 13, ns.Book.INK) H = {} "
                   "for k, t in pairs(ns.ChronDungeons.TAG) do ns.Book.Set(fs, t) H[#H + 1] = k .. '=' .. ns.Book.Wpx(fs) end")
        for row in self.w.eval("table.concat(H, ';')").split(";"):
            k, w = row.split("=")
            with self.subTest(key=k):
                self.assertLessEqual(float(w), RIBBON_TEXT)

    def test_every_feat_name_fits_in_two_lines(self):
        self.w.run("fs = ns.Book.Bold(ns.Book.Str(UIParent, 'friz', 12, ns.Book.INK)) H = {} local W = ns.ChronDungeons.PAGE.feats.nameW "
                   "for id in pairs(ns.DungeonLore.BY) do local fl = ns.DungeonLore.Feats(id) H[#H + 1] = 'n|' .. #fl "
                   "for _, f in ipairs(fl) do local a, b = ns.ChronDungeons.SplitName(fs, f.name, W) "
                   "ns.Book.Set(fs, a) local wa = ns.Book.Wpx(fs) local wb = 0 if b then ns.Book.Set(fs, b) wb = ns.Book.Wpx(fs) end "
                   "H[#H + 1] = f.name .. '|' .. math.max(wa, wb) end end")
        W = self.w.eval("ns.ChronDungeons.PAGE.feats.nameW")
        for row in self.w.eval("table.concat(H, ';')").split(";"):
            name, w = row.split("|")
            with self.subTest(name=name):
                if name == "n":
                    self.assertLessEqual(int(w), 8)          # two rows of four
                else:
                    self.assertLessEqual(float(w), W)

    def test_a_page_renders_its_plate_before_and_after_a_run(self):
        self.w.run("ns.Chron.Go('dungeons') ns.ChronDungeons.Open(329) ns.Chron.Render()")
        self.assertEqual(self.w.eval("ns.ChronDungeons.HeroKey({ id = 329, art = 'stratholme' })"), "stratholme")
        self.assertEqual(self.w.eval("ns.ChronDungeons.TAG.stratholme"), "The burning city")
        self.w.run("ns.ChronDungeons.Open(2959) ns.Chron.Render()")       # Dalaran: Forever's own, with its own plate
        self.assertEqual(self.w.eval("ns.ChronDungeons.HeroKey({ id = 2959, art = 'dalaran' })"), "dalaran")


if __name__ == "__main__":
    unittest.main()
