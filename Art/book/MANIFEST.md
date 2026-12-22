# Art/book: manifest (3.8.5-test7, book v4)

Written by `tools/art/export.py`; do not edit by hand. Regenerate with `python tools/art/export.py --fresh`.
Repo-only: `.pkgmeta` and `tools/install.ps1` leave this file out of the addon.

## Units

- **px**: design-canvas pixels (1092x748), the px the page specs and `Book.X`/`Book.Y` use. The book's top-left is at px (20.5, 40.4); 1.2 px a UI unit.
- **units**: UI units from the book's top-left, x right and y **down** (pass `-y` to `SetPoint`, as `Book.Y` does). `units = (px - 20.5) / 1.2` across, `(px - 40.4) / 1.2` down.
- Every texture is drawn **1:1**: a texture pixel is a canvas px, so a piece w px wide is w/1.2 units wide.
- Texcoords are `left, right, top, bottom` for `SetTexCoord`.

## Files

| File | Pixels | Bytes | What |
|---|---|---|---|
| `book.tga` | 1024 x 1024 | 2672199 | the book: cover, tooling, cast corners, seven frayed leaves, paper, printed border, light |
| `book-shadow.tga` | 256 x 256 | 86368 | the book's drop shadow, 9-slice (unchanged from test6) |
| `sheet-shadow.tga` | 64 x 64 | 5484 | the old inset sheet's shadow, 9-slice (unchanged; the approved pages use the printed frame instead) |
| `map-mask.tga` | 128 x 128 | 30992 | the map pictures' soft mask (unchanged) |
| `chrome.tga` | 512 x 512 | 220231 | tabs, top corners as overlays, close, page arrows, checkbox, switch, scroll bar (32-bit RLE, BLEND) |
| `print.tga` | 1024 x 512 | 282616 | the printed in-page frame and the five emblems, each as a MOD layer and an ADD layer |
| **total** | | **3297890** | test6's `Art/book/` was 2,506,385 bytes |

All are 32-bit RLE TGA with power-of-two sides, the format the probe proved Forever loads.

## book.tga

Anchoring is **unchanged from test6**, so `Book.Art` and `Book.Parchment` work as they are: the art is 1062 x 704 px with its top-left at canvas px (18, 40), i.e. units (-2.08, -0.33) from the book's top-left, packed as four pieces:

| Piece | Rect in the art (x0, y0, x1, y1) | At on the sheet | Texcoords | Size, units |
|---|---|---|---|---|
| main | 0, 0, 1024, 704 | 0, 0 | 0.000000, 1.000000, 0.000000, 0.687500 | 853.333 x 586.667 |
| edge1 | 1024, 0, 1062, 235 | 2, 710 | 0.001953, 0.039062, 0.693359, 0.922852 | 31.667 x 195.833 |
| edge2 | 1024, 235, 1062, 470 | 48, 710 | 0.046875, 0.083984, 0.693359, 0.922852 | 31.667 x 195.833 |
| edge3 | 1024, 470, 1062, 704 | 94, 710 | 0.091797, 0.128906, 0.693359, 0.921875 | 31.667 x 195.000 |

### The page block (changed from test6)

The approved book shows 1.5x the cover, so the top leaf is smaller than test6's: **page rect px (71, 77) to (1021, 699)**, units x 42.08 to 833.75, y 30.50 to 548.83 (test6: px 60 to 1032 across, 74 to 702 down). The gutter is still x 546 (units 437.92). The cover's outer edge is unchanged: px (22, 44) to (1070, 733).

The seven fanned leaves lie **outside** the page rect only: at most about 17 px to the sides and 25 px below at the outer foot corners (to about y 724; 12 px at mid-foot). They never come over the page.

### Safe content rects

Where text, rows and in-page frames may sit without touching the frayed edge or the spine's shadow. Measured on the shipped art: in from each page edge to where the worn band round the deckle is under 4% along that whole edge; in from the gutter to where its shadow darkens the paper by under 10%. Right and bottom edges are exclusive.

| Page | px x0, y0, x1, y1 | units x0, y0, x1, y1 (y down) | Size, units |
|---|---|---|---|
| left | 81, 87, 502, 690 | 50.42, 38.83, 401.25, 541.33 | 350.83 x 502.50 |
| right | 590, 87, 1012, 690 | 474.58, 38.83, 826.25, 541.33 | 351.67 x 502.50 |

- Edge zone: 10 px at the outer sides, 10 px at the head, 9 px at the foot (the deckle wobbles about 4 px; the worn band does the rest).
- Spine: 44 px each side of x 546. The shadow's strength by distance from the gutter (share of the way to (60,28,10)): 30 px 26%, 36 px 18%, 40 px 14%, 44 px 10%, 50 px 6%, 55 px 3%. Text set closer than the safe rect sits in visible shadow; the approved mocks run text columns to x 510 / from x 586 (18% / 14%), which is a layout choice, not art.
- The book's own **printed border** (tone-on-tone double rule, lozenges, corner medallions) runs 15 px inside each page edge and 22 px either side of the gutter: px x 86 to 524 and 568 to 1006, y 92 to 684 (its outer rule; the inner rule 4 px further in). A printed in-page frame laid along the safe rect's edge sits over that border's outer rule; inset it 9 px further (px x 90 / y 96 and in) to keep the two apart.
- The paper's average inside the safe rects is **(213, 160, 86)** (0-255). `Book.PAGE_TONE` is test6's (226,161,78): re-measure the map print's fit against this paper.
- The approved footer row (chrome round 5): centred on y 676, controls 661 to 691; page content ends by y 654. That row is inside the safe rect (it ends at y 690).

## chrome.tga (512 x 512, BLEND)

Each piece's own rect on the sheet (a 2 px apron of its edge pixels surrounds it, so stretching and filtering never read a neighbour). **At** is where the piece's top-left goes, in px, relative to its anchor; shadows are inside the piece (alpha), so draw it whole.

| Piece | Rect x, y, w, h | Texcoords | Size, units | Anchor | At (px) | Notes |
|---|---|---|---|---|---|---|
| tab-on-campaigns | 241, 2, 123, 75 | 0.470703, 0.710938, 0.003906, 0.150391 | 102.50 x 62.50 | tab's left edge x0 (65) and canvas y 0 | -4, 3 | canvas px 61, 3; field = paper (208, 145, 68) |
| tab-on-grudges | 368, 2, 123, 75 | 0.718750, 0.958984, 0.003906, 0.150391 | 102.50 x 62.50 | tab's left edge x0 (183) and canvas y 0 | -4, 3 | canvas px 179, 3; field = paper (214, 154, 77) |
| tab-on-ledger | 2, 123, 123, 75 | 0.003906, 0.244141, 0.240234, 0.386719 | 102.50 x 62.50 | tab's left edge x0 (301) and canvas y 0 | -4, 3 | canvas px 297, 3; field = paper (212, 152, 76) |
| tab-on-settings | 129, 123, 123, 75 | 0.251953, 0.492188, 0.240234, 0.386719 | 102.50 x 62.50 | tab's left edge x0 (813) and canvas y 0 | -4, 3 | canvas px 809, 3; field = paper (201, 145, 73) |
| tab-on-warpath | 256, 123, 123, 75 | 0.500000, 0.740234, 0.240234, 0.386719 | 102.50 x 62.50 | tab's left edge x0 (931) and canvas y 0 | -4, 3 | canvas px 927, 3; field = paper (191, 133, 62) |
| tab-off | 353, 202, 123, 30 | 0.689453, 0.929688, 0.394531, 0.453125 | 102.50 x 25.00 | tab's left edge x0 and canvas y 0 | -4, 15 |  |
| tab-hover | 158, 202, 123, 34 | 0.308594, 0.548828, 0.394531, 0.460938 | 102.50 x 28.33 | tab's left edge x0 and canvas y 0 | -4, 11 |  |
| corner-tl | 2, 2, 116, 117 | 0.003906, 0.230469, 0.003906, 0.232422 | 96.67 x 97.50 | canvas | 19, 41 | canvas px 19, 41 |
| corner-tr | 122, 2, 115, 117 | 0.238281, 0.462891, 0.003906, 0.232422 | 95.83 x 97.50 | canvas | 959, 41 | canvas px 959, 41 |
| close-normal | 416, 123, 43, 41 | 0.812500, 0.896484, 0.240234, 0.320312 | 35.83 x 34.17 | close box top-left (1046, 37) | -2, -1 | canvas px 1044, 36 |
| close-pushed | 463, 123, 43, 41 | 0.904297, 0.988281, 0.240234, 0.320312 | 35.83 x 34.17 | close box top-left (1046, 37) | -2, -1 | canvas px 1044, 36 |
| close-highlight | 480, 202, 29, 28 | 0.937500, 0.994141, 0.394531, 0.449219 | 24.17 x 23.33 | close box top-left (1046, 37) | 3, 2 | canvas px 1049, 39 |
| arrow-left-normal | 41, 202, 35, 35 | 0.080078, 0.148438, 0.394531, 0.462891 | 29.17 x 29.17 | the roundel's centre | -16, -15 |  |
| arrow-left-hover | 2, 202, 35, 35 | 0.003906, 0.072266, 0.394531, 0.462891 | 29.17 x 29.17 | the roundel's centre | -16, -15 |  |
| arrow-left-disabled | 2, 241, 26, 26 | 0.003906, 0.054688, 0.470703, 0.521484 | 21.67 x 21.67 | the roundel's centre | -13, -13 |  |
| arrow-right-normal | 119, 202, 35, 35 | 0.232422, 0.300781, 0.394531, 0.462891 | 29.17 x 29.17 | the roundel's centre | -16, -15 |  |
| arrow-right-hover | 80, 202, 35, 35 | 0.156250, 0.224609, 0.394531, 0.462891 | 29.17 x 29.17 | the roundel's centre | -16, -15 |  |
| arrow-right-disabled | 32, 241, 26, 26 | 0.062500, 0.113281, 0.470703, 0.521484 | 21.67 x 21.67 | the roundel's centre | -13, -13 |  |
| check-normal | 192, 271, 22, 22 | 0.375000, 0.417969, 0.529297, 0.572266 | 18.33 x 18.33 | the 16 px box's top-left | -3, -3 |  |
| check-hover | 166, 271, 22, 22 | 0.324219, 0.367188, 0.529297, 0.572266 | 18.33 x 18.33 | the 16 px box's top-left | -3, -3 |  |
| check-tick | 218, 271, 21, 21 | 0.425781, 0.466797, 0.529297, 0.570312 | 17.50 x 17.50 | the 16 px box's top-left | -2, -3 |  |
| switch-frame | 285, 202, 64, 30 | 0.556641, 0.681641, 0.394531, 0.453125 | 53.33 x 25.00 | the switch's outer top-left | 0, 0 | 9-slice, cut 8 |
| switch-well | 2, 271, 160, 24 | 0.003906, 0.316406, 0.529297, 0.576172 | 133.33 x 20.00 | the chosen half's top-left | 0, 0 | 3-slice, caps 12 |
| switch-pillow | 62, 241, 160, 24 | 0.121094, 0.433594, 0.470703, 0.517578 | 133.33 x 20.00 | the other half's top-left | 0, 0 | 3-slice, caps 8 |
| switch-pillow-hover | 226, 241, 160, 24 | 0.441406, 0.753906, 0.470703, 0.517578 | 133.33 x 20.00 | the other half's top-left | 0, 0 | 3-slice, caps 8 |
| scroll-groove | 383, 123, 8, 66 | 0.748047, 0.763672, 0.240234, 0.369141 | 6.67 x 55.00 | bar x, top finial tip | -4, -1 | 3-slice, caps 10 |
| scroll-thumb | 395, 123, 17, 47 | 0.771484, 0.804688, 0.240234, 0.332031 | 14.17 x 39.17 | bar x, thumb top | -7, -1 |  |

How each is used (the approved mock's geometry, chrome round 5 on book v4):

- **Tabs**: five, each 111 px wide (92 units) at x 65-175, 183-293, 301-411, 813-923, 931-1041. An unchosen tab (`tab-off`, `tab-hover`) is cut at y 45, the cover's top edge, so it reads as tucked behind the cover; hover is 4 px taller. The chosen tab uses its own `tab-on-<name>` (its field is the paper's tone under it) and runs down over the cover to y 78, its foot fading out so the page shows through. Draw order: unchosen tabs, the book, the chosen tab, then `corner-tl` and `corner-tr` over it. Keep one hit rect per tab whatever its state: the unchosen tab's visible rect, px x0 to x0 + 111, y 18 to 45 (92 x 22.5 units). Labels (font strings, Friz 17 px = 14.17 units): chosen, ink (40,22,8) no shadow, set twice 0.6 px apart, baseline at y 33; unchosen (232,184,96) with a (10,3,0) shadow offset 1,1 px, baseline y 42; hover (255,238,160), baseline y 38. Centred on the tab.
- **Top corners** (`corner-tl`, `corner-tr`): exactly the book's own top corner pieces with their outline and cast shadow, for drawing over a chosen tab at the canvas px given. They match book.tga there (within 18/255). Their shadow reaches a few px into the page's edge zone, never into the safe rects.
- **Close**: the cast close, box px (1046, 37) to (1080, 69): `close-normal` as normal texture, `close-pushed` as pushed, `close-highlight` as the highlight (ADD). The mock shows only the normal state; pushed (darker field, X 1 px down-right) and highlight (a warm glow) are Claude's calls.
- **Page arrows**: roundels of radius 11 px centred on the footer row (y 676), at page x0 + 18 and x1 - 18 (px 89 and 1003 on v4). Labels Friz 17 px in ink (46,28,10), rubric (122,31,15) on hover, starting 17 px from the centre, baseline y 682. `disabled` has no shadow.
- **Checkbox**: the 16 px box; `check-tick` goes over it when checked. Label Friz 17 px ink, 26 px right of the box's left edge.
- **Switch**: `switch-frame` 9-sliced (cut 8) round both halves, 3 px padding: outer size = halves + 8 px wide (2 px between halves) x 30 px. Each half is 24 px tall, as wide as its label x 1.12 + 26 px. The chosen half is `switch-well` (label (255,214,104), shadow (6,1,0), baseline 6 px above its foot); the other `switch-pillow` / `-hover` (label (206,164,96) / (246,206,118), baseline 7 px above its foot). Both are drawn 160 px wide: crop the middle to fit (caps given), stretch only past 160.
- **Scroll bar**: `scroll-groove` is drawn for a bar from its top finial's tip (y top) to the bottom finial's tip (top + 64): 3-slice with 10 px caps, stretch the middle. `scroll-thumb` is drawn for a 40 px thumb (sprite 47 px: the thumb's top edge is sprite row 1, its shadow runs to row 46). Five bands: top cap rows 0-8, body rows 8-18, grip rows 18-26, body rows 26-37, bottom cap rows 37-47 (end exclusive). For a thumb th px tall keep the caps and the grip whole, the grip centred, and stretch the two body bands to fill. Minimum th 26 px, as the mock. Bar x is the groove's centre.

## print.tga (1024 x 512): printed tone-on-tone

Printed things are the paper a shade darker with a lit lip, which per channel is exactly `page * MOD + ADD`. Each piece is therefore **two** textures drawn over the page, in this order: the `-mod` piece with `SetBlendMode("MOD")` (white where nothing is printed) and the `-add` piece with `SetBlendMode("ADD")` (black where nothing is lit). Same rect for both. No vertex colour, no alpha (alpha is 255 throughout). This holds on any paper tone, the spine's shadow included. MOD and ADD on Forever are proven by the map prints (`Book.WorldPrint`). Unused sheet space is grey: never sample it.

| Piece | Rect x, y, w, h | Texcoords | Size, units | Use |
|---|---|---|---|---|
| frame-mod | 830, 198, 128, 128 | 0.810547, 0.935547, 0.386719, 0.636719 | 106.67 x 106.67 | 9-slice, cut 40 px: the frame of any size |
| frame-add | 698, 198, 128, 128 | 0.681641, 0.806641, 0.386719, 0.636719 | 106.67 x 106.67 | 9-slice, cut 40 px: the frame of any size |
| skull-mod | 746, 2, 220, 192 | 0.728516, 0.943359, 0.003906, 0.378906 | 183.33 x 160.00 | The Wilds, left page: centred on x 296, y 520 |
| skull-add | 522, 2, 220, 192 | 0.509766, 0.724609, 0.003906, 0.378906 | 183.33 x 160.00 | The Wilds, left page: centred on x 296, y 520 |
| blades-mod | 262, 2, 256, 192 | 0.255859, 0.505859, 0.003906, 0.378906 | 213.33 x 160.00 | The Guild's War, left page: centred on x 296, y 560 |
| blades-add | 2, 2, 256, 192 | 0.001953, 0.251953, 0.003906, 0.378906 | 213.33 x 160.00 | The Guild's War, left page: centred on x 296, y 560 |
| horn-mod | 524, 198, 170, 170 | 0.511719, 0.677734, 0.386719, 0.718750 | 141.67 x 141.67 | Campaigns, a night with no blood (the Patrol), right page: centred on x 801, y 268 |
| horn-add | 350, 198, 170, 170 | 0.341797, 0.507812, 0.386719, 0.718750 | 141.67 x 141.67 | Campaigns, a night with no blood (the Patrol), right page: centred on x 801, y 268 |
| banner-mod | 176, 198, 170, 170 | 0.171875, 0.337891, 0.386719, 0.718750 | 141.67 x 141.67 | Grudges with none held, left page: centred on x 296, y 272 |
| banner-add | 2, 198, 170, 170 | 0.001953, 0.167969, 0.386719, 0.718750 | 141.67 x 141.67 | Grudges with none held, left page: centred on x 296, y 272 |
| shield-mod | 159, 372, 153, 115 | 0.155273, 0.304688, 0.726562, 0.951172 | 127.50 x 95.83 | The Ledger's contents, The Classes card: fitted into its well (3.9.0) |
| shield-add | 2, 372, 153, 115 | 0.001953, 0.151367, 0.726562, 0.951172 | 127.50 x 95.83 | The Ledger's contents, The Classes card: fitted into its well (3.9.0) |

- **The printed in-page frame** (`frame-*`): the pages session's printed frame with plain corners (the book prints its own medallions): an outer pen rule 2 px in from the frame's edge, an inner rule 6 px in, a pale band between, and at each corner the rules crossing with a small lozenge. 9-slice both layers the same way, cut at 40 px. Its edge **is** the rect you pass: keep that rect inside the page's safe rect. Smallest frame: 80 x 80 px. A heading set in a gap of the top rule (Encounters) is two top-edge middle pieces with the gap between them; their ends are cut square (the mock tapers them: not reproduced).
- **Emblems**: centred where the table says (the approved mocks' places). Drawn 1:1; never scale them up. The Ledger's contents (3.9.0) draws every emblem scaled down to fit its card's well.

## The page etching (3.9.0, tools/art/etch.py, drawn by Etch.lua)

| file | size | what |
|---|---|---|
| etch.tga | 1024 x 1024 | ground 0,0,475,622 (one page's scrollwork at 0.5); corner 480,0,96,96 (top-left way round, flipped into all 8 corners); sprites at y 624, 336 x 400 each: vigL 0, vigR 336, ray 672 (drawn for R 92, scaled down) |
| etch-run.tga | 1024 x 1024 | the edge runners of the whole spread, 950 x 622 at 0,0 = canvas 71,77 |
| etch-fade-{t,b,l,r,tl,tr,bl,br}.tga | 32 x 32 | masks: the soft edge of a clear-paper patch (smoothstep) |
| etch-hole.tga | 128 x 128 | mask: the ground's round clearing under a page sketch (clear to 0.9 R, full at 1.6 R; box 3.2 R) |
| etch-emb-{skull,blades,horn,banner,shield}.tga | 256 x 256 | masks: each printed emblem's own ink, 3 px wider, at the top-left (the sketch never crosses its emblem) |

All BLEND, drawn 1:1 on the book frame between the paper and the spine columns. Clear paper is book.tga itself laid back over the print (Book.Parchment), so no per-page art exists: Etch.lua reads each page's strings, rules, ornaments, cards and emblems and lays it by rule.

## Dungeon pages: hero plates and feat marks (3.9.x, stylist 2026-12-17)

- `hero-frame.tga` 512x512: laurel medallion frame (0,0 256), banner (256,0 92x234; mirrored for the right), ribbon (0,256 208x28), rod (0,288 406x16).
- `hero-scenes-1..4.tga` 1024x512: one engraved roundel per dungeon, then the nine raids (from sheet 3's tenth cell), 192 px cells. Generator tools/art/hero/.
- `still-{scholomance,hyjal}.tga` 256x256 and `-mask.tga` (white, its alpha the piece's soft shape): the small still life at a page's foot. Generator tools/art/hero/stills.py.
- `dungeon-cards.tga` 1024x512, `dungeon-tiles.tga` 512x512 (run, unrun), `dungeons.tga` 256x256: the emblems; the nine raids after the 22 dungeons, from tools/art/raid_emblems.py.
- `feat-marks.tga` 512x128: the feat wells' marks, 64 px cells, earned row over unearned row.

## Illuminated initials (3.10, Joe picked B3 2026-12-18)

- `initial.tga` 64x64: the initial's pen art at true size (1 texel = 1 render px), colours baked: filigree curl (0,0 12x12, mirrored into each corner of the field), rubric sprig off a title initial (16,0 16x16), the drop cap's pen tail (54,0 10x64). Generator tools/art/initial.py. The box itself is solid colour pieces (Book.Initial). `gilt.tga` is no longer drawn.

## Grudges: the scales of blood (3.10, Joe 2026-12-18, stylist B6 r6)

- `grudge-plate.tga` 512x512: the briar wreath round the gilt ring, with the beam's post (0,0 160) and without it for your own side (160,120 160); the score ribbon (160,40 210x34) and its white silhouette for the banners' contact shadow (160,80); beam-end knobs (336,0 14 px, 16 apart: Horde, Alliance, house rubric, house ink); the device's rule (336,16 64x8); the grudge mark (0,288 64); a sword and a skull (64,288 / 86,288 22 px); two mugs raised (0,384 64) and one (64,384 22 px), for allies (3.10.6, drawn by us with the same generator).
- `grudge-banners.tga` 512x512: the side banners 106x152 at 106*i,0 (Horde, Alliance, house rubric, house ink); name patches 82 px cells at 84*i,160 (one line) and 84*i,200 (two); the tuck mask (0,256 146x200).
- `grudge-beam.tga` 512x512: the beam at 0, 5, 10 and 12 degrees, 300x128 at 0,128*i, pivot at the cell's centre.
- `friends-switch.tga` 1024x512: the Friends & Foes medallions, four whole pictures 406x150: Friends chosen (0,0), Foes chosen (512,0), and the same with the other under the pointer (0,160 and 512,160). The names are laid on the ribbons at run time. By `tools/art/hero/gen_friends_switch.py`; drawn by us, MIT.
- Generator: tools/art/hero/gen_grudge_plate.py Art/book (engrave.py's burin, as the dungeon plates).

## Battlegrounds charts (3.10, toggle r2, Joe 2026-12-18)

All white on clear, 32-bit RLE, tinted in code (ChronBattleAB.lua).

| file | size | what |
|---|---|---|
| hatch.tga | 512 x 512 | the bars' engraving: "/" every 4 px at 0..255, cross-hatch at 256..511 (the best), the dashed rule on row 300; repeats every 16 px (tools/art/hatch.py) |
| hatch-dot.tga | 64 x 64 | the line view's dot, a hatched disc in a grey ring, shown at 5 px (tools/art/hatch_dot.py) |
| soft-line.tga | 8 x 8 | a line's cross-section, white with soft edges, for the dungeon chart's lines (tools/art/soft_line.py) |
| relief-pointer.tga | 16 x 16 | the best figure's pointer, a hatched wedge (tools/art/relief_art.py) |
| chart-kind.tga | 128 x 64 | the view chip's 12 px glyphs: bars (left cell), line and dots (right cell) (tools/art/chart_kind.py) |

## Battleground map frame (3.10, stylist 2026-12-18; Joe's concept T)

- `bg-frame.tga` 256x256: the laurelled frame round a battleground's printed map on its Summary, engraved (double rule with a hatched ochre band, rubric laurel sprigs out of the corners, gilt arch with its lozenge, gilt rail at the foot). 9-slice in 0,0 144x144 cut at 64 (edges 16 px, hatched along the edge so they stretch; centre empty); the arch's centre lozenge alone at 160,0 40x64, laid over the top edge's middle. The map's rect sits 12 / 22 / 12 / 18 px inside the frame's edge (left, top, right, bottom). Drawn 1:1 by `BG.MapFrame` (ChronBattle.lua); smallest frame 168 x 168. Generator tools/art/hero/gen_bg_frame.py.

## Not in this folder

- The title plate and the red push buttons are the game's own (UIPanelButtonTemplate and today's plate): no art here.
- Row tiles and bar charts stay as test6 draws them (approved: "original bar charts kept").
- Text, headings, rules and diamonds are font strings and colour textures, as today.
