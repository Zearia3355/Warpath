# Chronicle design: the Campaigns tab

The Campaigns page, the page the canon (`chronicle.md`) was drawn from. Its design was settled with Joe on 2026-11-27 ("Settled", "The book is done", and V5 for the deeds); until now it was recorded only in the ignored design folder. This file writes it down in the form of the other page specs, with every position measured from the generator code, not by eye.

**Status: settled design, spec written 2026-11-28 for phase 2.** The positions are the generators'. Where the design was hand-placed for one campaign and the page must work for every campaign, the rule chosen is marked **Claude's call**.

## Sources

All under `tools/out/design/` (ignored), read by absolute path from the main checkout.

- **Renders:** `type/ov_V5a.png` (every zone open, at the top), `type/ov_V5b.png` (Winterspring folded, scrolled to the end), `_ingame` versions at 1.175×; `ov_V5_right.png` (both right pages). The `_raw` left page is `type/type_T5_raw.png`.
- **Generators:** `type/combo.py` (V5: the sheet, folding zones, scroll), on `type/type.py` (`content`: date, title, drop cap, prose, map, footer), `type/mix.py` (T5: T1's left page and headings with T2's right page), `type/honour.py` (S3b rows, tiles, band, diamond), `type/overflow.py` (the 21-kill night `LONG`, `rows_at`, `reckoning`, `footer`), `type/explore.py` (`TOP`, `BOT`, `base`), `type/round3.py`. The book's own pieces: `book/refine.py` (`ink_map`, `place_picture`), `book/mock3.py` (columns, colours), `book/mock4.py` (`ornament`).
- **Notes:** `type/type-final.md` (settled), `type/type-directions.md` (every round, with Joe's picks), `book/book-final.md`.
- **Joe's picks:** T1's left page and titles with T2's right page (T5); N2 names; S3b honours; V5 (V2's pasted sheet without the stack under it, V4's folding zones all open by default, V1's scroll inside); a crimson scroll bar; route map R1; one spread per campaign ("The 2-page limitation really just applied to the campaign tab"); no shrinking.

## Units

The canon's. Positions are **render px** on the 1092×748 design canvas, 1.2 px a game unit:

- Left page: game x = (render x − 42.1) / 1.2. Right page: game x = (render x − 548.1) / 1.2.
- Both pages: game y = (render y − 62) / 1.2, down from the page's top.

Text columns (3.8.5-test7, inside `Book.SAFE`: L 96-502, R 590-996 since 3.9.0's wider margins, down to 654): left page L0 = 96 to LR = 502, centre CX = 299; right page centre RCX = 801, the deeds' column x 602-969 inside the printed frame, The Reckoning x 616-987. The approved mocks (`review2/pages/combined_campaigns.png`, `combined_patrol.png`, drawn by `camp.py` and `combined.py`) set the right page 14 px further left; the frame and its rows moved in to the safe rect, nothing shrank.

Every y is a **text baseline** unless it says "top". "Right at x" means right-aligned with its right edge at x. Sizes are render px (divide by 1.2 for the game's font size).

## Colours

- Ink (46,28,10); Faded (77,56,31); Rubric (122,31,15); Rubric shadow (70,12,6), offset 1 px right and down; Level (106,80,48).
- Gilt diamond (176,128,52), edged (70,40,8) one px wider all round.
- Names, N2: class colour taken halfway from the parchment-inked tone toward the game's colour, black 1 px shadow. The inked tone scales the game colour down so its luminance is at most 0.28 (`mock3.ink`). Unknown class: ink, no shadow.
- Map ink: road and crosses (150,26,14); labels and the flag's pole (70,40,14).

## Faces

| Key | Face | Notes |
|---|---|---|
| Friz | `Fonts\FRIZQT__.TTF` | body, labels, nav |
| Morpheus | `Fonts\MORPHEUS.TTF` | titles, headings, the drop cap, raised tags |
| Narrow | `Fonts\ARIALN.TTF` | times, footer controls |
| Garamond Italic | `Interface\AddOns\Warpath\Fonts\EBGaramond-Italic.ttf` | zones, tags, folios |
| Garamond Bold | `Interface\AddOns\Warpath\Fonts\EBGaramond-Bold.ttf` | Reckoning values |

**Small caps** (`type.py` `smallcaps`): each letter its own string, upper case; a capital at the full size, a lower-case letter as its capital at `int(size × ratio)` (ratio 0.78; 0.74 for the raised tags), each followed by 0.6 px. **Letterspaced capitals** (the date): each letter its own string, followed by its width plus 1.2 px. **Faux bold:** the string drawn again 1 px right.

## The spread

Tabs (five, 92 units each, `ledger/lbase.py` `TABS_A`), Campaigns raised: Campaigns x 65–175, Grudges 183–293, Ledger 301–411, Settings 813–923, Warpath 931–1041. Each: a dark edge (56,16,5) 1 px outside a gold rim (190,154,100); inside, 3 px in, (45,25,9) when chosen (with a (82,61,23) line along its top) or (21,15,10). Top at y 12 when chosen, 20 otherwise, foot at 45. Label Friz 16, centred, baseline top + 21 (chosen) or + 17, gold (255,209,0) when chosen, else (196,196,196), black shadow 1 px. The title plate, close button, Share button and page-turn arrows are the game's, where Joe's screenshot has them.

### Left page: the chronicle

| Element | Face, size, colour | Position (render px) |
|---|---|---|
| Date line: "WEDNESDAY, NOVEMBER 25 · A SKIRMISH" (two spaces either side of the dot) | Friz 12, letterspaced capitals (+1.2 px), faded | centred on CX, y 107 |
| Date rules | 1 px, rubric at 55% | 40 px long, 12 px from the text each side, y 103; cut short at the safe rect's sides (96, 502) on a long date, hidden under 8 px |
| Title, two lines: "From Searing Gorge" / "to Dustwallow Marsh" (`Chronicler.Write().title`; one line when the title has one) | Morpheus small caps 31 (lower case 24), rubric, rubric shadow | centred on CX, y 150 and 185 |
| Ornament | rules: 1 px rubric at 55% (y −1) and 30% (y +2), from 16 to 120 px either side of centre; diamonds: rubric, radius 5 at the centre, radius 2 at ±11 | centred on CX, y 202 (the last title line + 17) |
| Prose | **Friz 16, ink, 20 px leading** (Joe, 2026-11-28, "B"; the design drew 18 on 22), wrapped by hand to the column L0–LR (420 px), one string per word | first baseline y 242 (ornament + 40) |
| Drop cap | the prose's first letter, Morpheus, rubric, rubric shadow, sized so its ink is two leadings plus the body's cap height tall: **72** at 16 on 20 (80 at the design's 18 on 22) | baseline on the third line (y 282), left edge x 96 |
| Tuck | lines 1–2 start at the letter's stem + 5, line 3 clears its foot + 6, both from the cap's measured width (x 112 and x 131 for "L" at 72; the design's 115 and 136 at 80) | |
| Names in the prose (N2) | Friz 18, N2 colour, black shadow; punctuation after a name is ink | in the line, hover: GameTooltip |
| Route map | 372 wide, the world map's art printed in sepia (below), a soft edge, cropped round the route | centred on CX; from 12 px under the prose; foot y 652, clear of the footer row (from 661) |

The prose's words are measured with `GetStringWidth` and broken where the next word would pass the column's right edge less the line's indent (`type.py` `rich_wrap`).

### The route map (3.8.5-test7: `camp.py` `map_region`, `route_map`, `place`)

- **Art:** `C_Map.GetMapArtLayerTextures(947, 1)` (12 tiles of 256 px, layer 1002 × 668), each tile a texture cropped by texcoords to the picture's crop of the layer.
- **Crop:** the stops' box with a margin of 44 layer px across and 66 up and down, at least 240 wide, grown to the picture's shape and slid inside the layer (the mock's 70 and 380 world.png px; world.png px × 0.6325 = layer px). 3.9.0 (test13 C6): a route over both continents is zoomed to its stops the same way (no whole-world jump); a night with no stops shows the world window x 58.2-855.2, y 144.9-530.7.
- **Slot (3.9.0, test13 C6; style guide 6j):** the plate 392 wide, standing on y 652 and rising to 12 px under the prose, on every night. It is shorter only where the zoomed crop would run off the layer's height (a route spanning both continents); the open paper is then above it. A long night pushes it down to a top of 502 at most (150 tall); past that the guard below drops sentences. A night without blood takes the same slot.
- **Print:** desaturated, then MOD blend with a vertex colour, then an ADD layer of a flat colour: page × (a + b·grey) per channel. Fitted values are in the code.
- **Mask:** `Art/book/map-mask.tga` over the whole picture (the route only; the print fades by its own parchment edge).
- **Stops:** the campaign's zones in the order first fought in (kills and deaths), each at the centre of `C_Map.GetMapRectOnMap(zone, 947)`, or through its continent. **A night without blood** has no order: its lands (`c.zones`, zones only) are dots, with no road, ring, flag or names (**Claude's call**: the mock's road through the patrol's eleven lands was made up; nothing saved says which came first). A stop off the picture is left out.
- **Road:** a dashed red line (2 px) between consecutive stops, each leg a quadratic bowed by -10% (odd legs +12%) of its length, cut into steps of 3 px (at least 12), every other one drawn.
- **Cross** where something fell: two 2.6 px strokes, ±7 px. **Dot** where nothing did: radius 2.4. **"×N"** when N kills > 1: EB Garamond Bold 14, map red, the first of right, left, above right, above left at 8 then 13 px that hits nothing.
- **Start ring:** radius 11, 1.6 px, round the first stop. **End flag:** a 1.6 px pole from 2 below to 22 above the last stop, 9 px to the side away from the road coming in, a red pennant 13 px out, 9 tall.
- **Names:** Friz 14 in test6's map label ink (62,25,4) (the mock's pale knock-out, drawn as four copies a px out, read as a white outline at normal size: dropped). Each takes the first of right, left, above, below, then the diagonals (13 px out) that hits no mark, count or name and keeps 22 px (15 up and down) off the picture's soft edge; else the one that breaks those least, kept on the picture.

### Right page: Deeds and Losses, The Reckoning

| Element | Face, size, colour | Position (render px) |
|---|---|---|
| Heading "Deeds and Losses" | Morpheus small caps 25, rubric, shadow; ornament half-width 110 | centred on x 801, y 120; ornament y 133 |
| Share | the game's red button, where the approved mock (chrome `r3.share`) has it | x 942-1019, y 99-120 |
| Printed frame (`Book.Sheet`, 3.8.5-test7) | the kit's frame printed tone on tone; the same size on a full, a short and an empty night | x 590-996, y 143-384 (3.9.0: was 442, then 436 for the spacing rules' 16 px over The Reckoning; 384 since the deeds' 8-row Reckoning, 52 px higher) |
| Window | the rows scroll inside it; its foot 10 px inside the frame's, so a row cut by the clip never reaches the printed border (test8) | x 597-989, y 152-366 |
| Row fades | 16 px at an edge, **only while more lies beyond that edge** (the design always faded the foot; with nothing below there's nothing to fade, so it looks the same) | |
| Content column | x0 = 602, x1 = 975 | first zone line y 168 when unscrolled |
| Zone line | see below | baseline y |
| Rows | 26 px apart, the first 21 below its zone line; the next zone line 18 below a zone's last row's step; a folded zone's next line is 30 below it; the content ends 10 px past the last row's step | |
| Scroll bar | cord: 1 px of (110,30,18) at 40%, x 1016, y 152–410. Thumb: rounded, x 1013–1020, at least 22 tall, its length the window's share of the content of 258; edge (46,6,4), fill (146,24,14) 1 px in, a lit line (206,72,48) at x 1015 from 3 px below its top to 4 above its foot. **Only while the content overflows** (Claude's call, from the plan's tests; the design always drew it) | |
| Heading "The Reckoning" | Morpheus small caps 23, rubric, shadow; ornament half-width 100 | centred on RCX, y 418; ornament y 429 (3.9.0 deeds: two rows higher; test13 C4: 2 px higher again) |
| Reckoning rows | label Friz 18, ink; leader: dots 2 px, one every 6 px on the page's grid, centred on the baseline, faded2 at 75% (50% before "none"), each a touch different; value EB Garamond Bold 21, **ink**, faux bold, or "none" in EB Garamond Italic 18, faded2 | labels x 616; values right at x 987 (986 + the 1 px bold); y 460, 486, 512, 538, 564, 590, 616, 642 (8 rows on a night the deed recorder saw; 6 before it, from y 460; test13 C4 moved them 2 px down) |

**Zone line** (`combo.py` `zones`), baseline y:

- Chevron, rubric: open, a triangle pointing down (584, y−8), (592, y−8), (588, y−2); folded, pointing right (586, y−10), (592, y−6), (586, y−2). Clicking the line folds or opens the zone.
- Zone name: EB Garamond Italic 17, ink, x 616.
- Tally: EB Garamond Italic 15, faded2, right at x 975. "N slain"; **Claude's call** for deaths, which the design never showed: "N slain, M fell", or "M fell" with no kills.
- Honour diamonds: one gilt diamond (radius 3) per honour row in the zone, right to left from 10 px before the tally, 11 px apart, centred 5 px above the baseline (the first at the tally's left − 13).
- Rule: 1 px faded at 30%, from 8 px after the zone name to the tally's left − 14 − 11 × (number of diamonds), y − 4.

**Row** (S3b, `honour.py` `make_row("b")`), baseline y:

| Part | Look | Position |
|---|---|---|
| Gilt band (honour rows) | (222,150,44) at 63% (160/255); across, in over the first 6% and out from 55% to the end, to the power 1.4; top and bottom soften over 4 px except where it joins a neighbouring honour row (the top then starts 1 px higher) | x 596-979, y-20 to y+7 |
| Tile, ordinary | 22 px: a dark edge (60,30,10) 1 px outside a gold rim (176,128,52), red ground (110,16,10) 2 px in, the class icon over the inner 18 px | x 604, top y-17 |
| Tile, honour | bevelled gold: dark edge (52,28,6) 4 px out; a 3 px frame lit (246,206,112) top and left, (150,98,30) bottom and right; ground (70,40,8); the class icon over the inner 20 px | same box |
| Class icon | `Interface\Icons\ClassIcon_<CLASS>` (Claude's call after the probe). Unknown class: no icon, a "?" in Morpheus 15, gilt, centred | |
| Time | EB Garamond Italic 16, faded2, "17:35" | x 634 |
| Name | Friz 18, class ink, no shadow: the foe's first name (`Chronicler`'s `NameRun.text`); "someone unseen" in EB Garamond Italic 17, faded2 | x 680 |
| Level | Friz 14, level2; "??" for -1; none if unknown | 10 px after the name |
| Tag, raised part | Friz 12 capitals letterspaced 1.4, rubric, parts joined with " · " (`pbase.honour`); led by a gilt diamond (radius 3) 9 px before it, centred 4 px above the baseline | right at x 975; when two or more parts would run into the name and level (Friz is wider in game), the first goes 6 px up and the rest 6 px down, the diamond by the first (**Claude's call**: a wrap, nothing shrinks) |
| Tag, plain part | EB Garamond Italic 16, faded2; right at x 975, only on a row with nothing raised. A row with a raised part shows only that; its plain part goes to the row's tooltip (test9: beside the raised part or stacked under it, the two crowded) | |

**What a deed's tag says** (from the kill's saved fields; today's `DeedText`):

| Saved | Words | Raised? |
|---|---|---|
| `tag == "first"` | first blood | no |
| `tag == "streak"` and `st` | streak of N | yes |
| `tag == "grudge"` | grudge | yes |
| `tag == "avenged"` | revenge (the design's word; today's is "avenged") | yes |
| `mk >= 2` | double kill, triple kill, quad kill, bloodbath of N (`Campaign.Burst`) | yes |
| a feat `ft` (not the grudge or avenged one again) | the feat's name, lower case ("payback", "outnumbered") | yes |

A row with anything raised is an **honour**: gold tile, band, a diamond on its zone line. The raised parts join with ", "; plain parts likewise. **Claude's call:** feats count as raised, being rare by design; "revenge" replaces "avenged" as the design has it.

**Deaths** (Claude's call; the design's night had none): a death row has a dark tile (edge (60,30,10), rim faded (77,56,31), ground ink (46,28,10)) with the killer's class icon at 60%, or the skull when the killer is unknown; the killer's name in N2 (or "someone unseen" in Garamond Italic 17, faded); the tag "fell" in Garamond Italic 17, rubric. Never raised.

**Rows** hover: the GameTooltip as today (name in class colour, who, screenshot number, "Click to set a waypoint here"); click sets the waypoint. Not in preview.

### Footer (3.8.5-test7: the kit's row, `Book.Footer`)

One row on the paper, centred on y 676, labels on baseline 682, no folios: Earlier at the left page's corner (arrow x 89), Later at the right's (arrow x 1003), "show N quiet" with its check box in the control slot (x 343), "campaign N of M" in italic centred on the right page. **As the mocks draw it, an arrow with nowhere to go is not shown** (the newest campaign has no Later, the oldest no Earlier).

## States

- **Open campaign:** as above; the date line's tag is the campaign's scale ("a skirmish"); an open campaign adds " · in progress" after it (Claude's call: today's status words kept, in the same letterspaced capitals).
- **Nothing yet** (the patrol mock, `patrol_right` mode "frame"): the frame keeps its size and holds the printed horn (`Book.Emblem`, centred on RCX, y 262) and "No blood spilled yet." in EB Garamond Italic 19, ink, centred on RCX, y 358. The Reckoning stays in its place.
- **Before 3.4 (`camp.old`):** totals only; the same, with "Kills and deaths weren't listed before 3.4." for the line.
- **Preview** (`/warpath chronicle preview`): `Campaign.Sample()`, " · sample pages" after the date, Share disabled, no tooltips or waypoints, the quiet filter not applied.
- **Folded zone:** its rows hidden, its line 26 px tall. Fold state belongs to the open page and resets when you turn to another campaign (Claude's call). All open by default (Joe).
- **Scrolled:** mouse wheel over the sheet, or drag the thumb; 26 px a notch (one row; Claude's call). The scroll resets to the top when you turn the page.

## Behaviour

- **One spread per campaign** (Joe). Deeds scroll inside the sheet; nothing ever pages.
- **The quiet filter** (`docs/backlog.md`, "Filter chronicle campaigns by activity"): a quiet campaign is a patrol or a clash (`Chronicler.Write().quiet`). By default they're hidden: Earlier and Later step over them, and "campaign N of M" counts only those shown. The box beside "show N quiet" (N = how many are hidden) shows them all. The newest campaign always shows, so the book never opens on nothing. Remembered per account (`WarpathGlobal.cfg`-level, key `chronQuiet`; **Claude's call**, new key, nothing removed). Hidden when there are no quiet campaigns. Joe's open questions (threshold; whether the 30 kept counts only shown ones) stay open: this build hides patrols and clashes and keeps the 30 as today.
- **Names** use Forever's First Last (`ns.DisplayName`) in tooltips; the prose and rows show the first name, as the design does.
- **Name tooltip** (prose and rows): the display name in class colour; "Level 55 Warrior" (with race and guild when known; "Level ??"); "Slain twice this campaign" / "Slew <you> once"; "Grudge held" when the foe is in the grudge ledger.
- **Reckoning rows:** "<Foe faction> slain" (kills), "<you> fell" (deaths, "none" for 0), "Best streak" (`c.best`, "none" for 0), "Miles ridden" (one decimal), "In the field" (`Campaign.Duration`), "Screenshots" ("#11–#31", "#12" for one, "none").

## Fonts load late on this client

The probe found `SetFont` returning false for EB Garamond and `GetStringWidth` measuring the old face, though the text later drew in Garamond. So: both Garamond faces are set on hidden strings when the addon loads, and every measured layout (the prose's wrap and drop cap, the zone line's rule, the Reckoning's leaders, the footer's run) is laid out again on the next frames after the book first opens, until two layouts in a row measure the same. See the build report for how Joe checks it.

## A long chronicle (Joe, 2026-11-28: "B")

3.8.5-test4 set the prose at the design's 18 on 22. Friz is about 12% wider in game than the design's stand-in, so Thursday 26 November ran to 14 lines and pushed the route map over "Earlier", "campaign N of 6" and "show N quiet" (Joe's screenshot 28). Four ways were rendered for Joe (`tools/out/fix/long-chronicle-options.png`): A, a shorter map cut round the route; B, the prose at 16 on 20; C, the map in its place and the chronicle dropping sentences; D, the whole map scaled down. Joe: **"B"**, for every campaign.

- The prose is Friz 16 on 20; the drop cap is 72, still three lines tall, its tuck from its measured width.
- The map never starts below 502 (3.8.5-test7; it was fixed at 478 to 658) and ends at 652; since 3.9.0 (test13 C6) it rises to 12 px under the prose. At the game's width the narrower column (420 px) puts Lethality's longest real night past 470, so it pushes the map down rather than lose a sentence.
- At the game's width the longest real night (Lethality's Thursday 26 November) takes 11 lines and ends at y 464; with a two-line title 11 lines is the most that fits (12 with a one-line title). The chronicler keeps itself short (after a few zones it sums up: "There was more fighting after, forty blows in all"), so no real night has needed more.
- **The guard (Claude's call):** a chronicle that would still reach the map loses its latest fighting sentences, the ones just before its last two (the reckoning), one at a time, until it ends 4 px above y 502; if even that isn't enough it's cut to the lines that fit. So the map never covers the footer and the page still ends on the reckoning.

## Tests

- **Geometry:** the spec's positions are a table in `ChronCampaigns.lua` (`ns.ChronCampaigns.GEOMETRY`); a test builds the page for the reference campaign and checks that each named element lands within 1 unit of its row.
- **Sheet:** fixed size whatever the campaign; scroll range = content − window; bar only when overflowing; the top fade only once scrolled, the foot fade only while more lies below; the wheel scrolls one row.
- **Folding:** folding a zone hides its rows and closes the gap; the zone line shows its tally and diamonds either way.
- **Quiet filter:** quiet campaigns skipped by Earlier/Later, counted in "show N quiet", the newest always shown; the box shows them; the setting persists.
- **Display names and words:** First Last in tooltips; tags as the table above.
- **Every campaign of every real character** opens, renders and turns without a Lua error (`RealData`).

## Claude's calls

1. Small caps and letterspaced capitals as one string per letter, mirroring the generator exactly (it sets each letter alone with fixed tracking, no kerning).
2. Map labels by rule, not hand placement (above).
3. Map print as MOD plus an ADD layer (page × (a + b·grey)), the closest linear fit to the design's sepia ramp, because MOD alone can only darken.
4. Death rows, the "M fell" tally, and "revenge" for avenged; feats raised.
5. Row fades and the bar only where there's more to see.
6. Fold state per page; one row per wheel notch.
7. The quiet filter's key, threshold (patrol and clash) and the newest-always rule.
8. Class icons `ClassIcon_<CLASS>`; "?" for unknown.
9. The Ledger tab's page, until its phase, says in the left page's centre "The Ledger is being written." in Garamond Italic, faded, and nothing else.
10. The prose is one string per word piece, each placed at the measured width of the words before it plus a space's, as the generator sets it (merged strings drifted up to 4 px at line ends against the design).
11. The map print's flat ADD term is the fit plus 5% of the page, matched to the design render through the harness (sea and land within 4 levels of the design).
12. The sheet's shadow is cut out from under the sheet (the design pastes the paper over the unshadowed page; with the shadow under a 30% sheet the paper read grey).
13. One origin for both pages, the book's top-left at (20.5, 40.4): the canon's right-page origin (548.1) is 0.4 px left of where the book's page frame actually starts (548.5 = 20.5 + 440 × 1.2); converting every position from the book's own origin removes the difference.
14. Map labels by rule: on the reference campaign only Winterspring's lands elsewhere than the hand placement (right of its cross, 22 px lower than the design's up-right).

## Built (phase 2, 2026-11-28)

`ChronCampaigns.lua` builds this page on `Book.lua`'s kit; `GEOMETRY` is this file's numbers. Side-by-side renders and the list of remaining differences are in the build report.
