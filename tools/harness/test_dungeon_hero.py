"""Dungeon pages' hero plates and feat gallery (stylist, Joe 2026-12-17 "FLEX it"; picked B + side banners):
every dungeon and raid has its own engraved roundel, emblem and a plain caption that fits the ribbon, and a
dungeon's feats fit their row of seals."""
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

    def test_a_dungeons_feats_fit_their_row_of_seals(self):
        self.w.run("H = {} for id in pairs(ns.DungeonLore.BY) do H[#H + 1] = #ns.DungeonLore.Feats(id) end")
        for n in self.w.eval("table.concat(H, ';')").split(";"):
            self.assertLessEqual(int(n), 8)

    def test_every_raid_has_its_own_plate_emblem_and_caption(self):
        self.w.run("""H = {} for i, r in ipairs(ns.DungeonLore.RAID) do
            local D = ns.ChronDungeons
            H[i] = r.name .. ';' .. D.HeroKey(r) .. ';' .. tostring(D.TAG[r.art] ~= nil) .. ';' .. tostring(D.TILE[r.art] ~= nil and D.CARD[r.art] ~= nil) end""")
        rows = [r.split(";") for r in self.w.eval("table.concat(H, '|')").split("|")]
        self.assertEqual(len(rows), 9)
        self.assertEqual(len({r[1] for r in rows}), 9)
        for name, key, tag, emblem in rows:
            with self.subTest(name=name):
                self.assertNotEqual(key, "forever")
                self.assertEqual((tag, emblem), ("true", "true"))

    def test_every_emblem_cell_has_a_drawing_in_it(self):
        from pathlib import Path
        from PIL import Image
        root = Path(harness.__file__).resolve().parents[2]
        self.w.run("""H = {} for k, c in pairs(ns.ChronDungeons.CARD) do H[#H + 1] = 'dungeon-cards;' .. k .. ';' .. c.x .. ';' .. c.y .. ';' .. c.w end
            for k, t in pairs(ns.ChronDungeons.TILE) do for _, c in pairs(t) do H[#H + 1] = 'dungeon-tiles;' .. k .. ';' .. c.x .. ';' .. c.y .. ';' .. c.w end end""")
        sheet = {n: Image.open(root / "Art" / "book" / f"{n}.tga").convert("RGBA").getchannel("A") for n in ("dungeon-cards", "dungeon-tiles")}
        for row in self.w.eval("table.concat(H, '|')").split("|"):
            n, key, x, y, w = row.split(";")
            x, y, w = int(float(x)), int(float(y)), int(float(w))
            with self.subTest(sheet=n, key=key):
                self.assertIsNotNone(sheet[n].crop((x, y, x + w, y + w)).getbbox())

    def test_a_page_renders_its_plate_before_and_after_a_run(self):
        self.w.run("ns.Chron.Go('dungeons') ns.ChronDungeons.Open(329) ns.Chron.Render()")
        self.assertEqual(self.w.eval("ns.ChronDungeons.HeroKey({ id = 329, art = 'stratholme' })"), "stratholme")
        self.assertEqual(self.w.eval("ns.ChronDungeons.TAG.stratholme"), "The burning city")
        self.w.run("ns.ChronDungeons.Open(2959) ns.Chron.Render()")       # Dalaran: Forever's own, with its own plate
        self.assertEqual(self.w.eval("ns.ChronDungeons.HeroKey({ id = 2959, art = 'dalaran' })"), "dalaran")


if __name__ == "__main__":
    unittest.main()
