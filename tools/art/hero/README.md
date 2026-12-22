# Dungeon hero plates and feat marks (stylist, 2026-12-17)

Joe asked the dungeon pages to "FLEX" their art and picked direction B with side banners: an engraved
roundel per dungeon in a laurel medallion, a gilt rod behind it, a banner each side carrying the figures.

- `python3 tools/art/hero/gen_hero.py .` writes `Art/book/hero-frame.tga` (shared frame, banner, ribbon, rod)
  and `Art/book/hero-scenes-1..4.tga` (192 px cells, 5 x 2 per sheet, in `scenes.ORDER`: never reorder,
  ChronDungeonPage.lua's SCENES list indexes the same cells).
- `python3 tools/art/hero/gen_marks.py .` writes `Art/book/feat-marks.tga` (8 kinds; earned row, unearned row).
- `engrave.py` is the burin: each scene paints tone, line angle and spacing per region, and it cuts swelling
  parallel lines (crossed in deep shade). `scenes.py` (Stratholme, Blackrock Depths, Scholomance, CROP) and
  `scenes2.py` (the rest) and `scenes3.py` (the raids) build the scenes from `kit.py`; `stills.py` draws the still lifes.
  A rerun shifts a few pixels in old cells: keep the committed cells and paste only the new ones. All drawn by us, MIT.
