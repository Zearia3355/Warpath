# Warpath visual language

How Warpath looks, and the rules a change has to follow. Joe's word wins where it differs, and the rule here is then corrected in place. The code cites these section numbers (`6d`, `10a`), so don't renumber them.

Warpath has three surfaces, each with its own language:
- **The Chronicle** is a book you open and read (sections 1 to 9, 11).
- **The map** and its replays sit on Blizzard's map (section 10).
- **Overlays** are glanced at while playing (section 6b). They never look like the book.

## 1. What Warpath should feel like

- **A book from Azeroth, not a web page.** Leather, parchment, ink, rubric and gilt. Everything on a page is printed into the paper or is a piece of card stock lying on it.
- **Built from the game first.** Tabs, title plate, close button, page arrows, red buttons, class icons and crests are the client's own. Our own art is drawn by our scripts in the book's printed tone-on-tone style. No public-domain engravings: they look out of place.
- **Fun, not a spreadsheet.** Every spread gets a picture, an emblem, laurels or a map. But an empty page stays quiet.
- **Calm.** Rubric carries meaning, gilt is for the rare thing. Brightness comes from saturation, never from lightening toward white or cream.
- **Fixed sizes.** Fit by structure (a second line, a scroll, a second spread), never by squeezing type.

### 1a. How Joe decides
- It has to belong with the newest approved work. Show a small difference from the approved look, not a redesign, and don't redesign pages he hasn't complained about.
- Fewer things, finished properly. No placeholders in front of him.
- Restraint in colour and weight. Heavy gilt or strong gradients shout louder than the content.
- Ornament keeps its dignity: the double rule with corner lozenges stays.
- Show disabled things with a reason; don't hide them.
- Data tells a story: what was interesting about the time played, not bookkeeping.
- Carry forward everything earlier rounds had that he didn't reject, or say plainly what was dropped.
- Aim changes at differences he'll notice, not change for its own sake.

### 1b. Plain to a newcomer
Every string, label and picture is understood on first read by someone new to Warcraft. Flavour never carries the meaning on its own.

### 1c. Names and class words in class colour
- Every character's name, the reader's included, and every class word is drawn in its class ink (`Book.CLASS_INK`): prose, rows, tables and small print alike. An unknown class stays in the line's ink. On the client's dark chrome, use the game's bright class colour.
- Use the helpers, never colour by hand: `Book.InkWords(text, who)` for a string, `Book.InkPiece` for word-by-word prose, `Book.Inked(text, class)` for one name, `Book.ClassOf(name)` for a known name's class.
- Every such name shows the player tooltip on hover. Class words don't.
- Exceptions: headings keep rubric and gilt, and controls keep their own ink. No hover on names inside tooltips, overlays, the screenshot caption or the replay's banners.

### 1d. The scribe's voice
The Chronicle has a narrator: a scribe of the reader's side who knows them like an old friend. The prose may be a little cheeky; the hardest teasing goes only in margin notes; none at serious moments. Wit never costs clarity. Full rework of the campaign prose is planned for 4.0.

## 2. Settled (don't reopen)

- The book art, the cover, the typefaces, red headings, warm paper, the game's title plate and buttons, bar charts, My Lands' zone list, the Dungeons contents grid.
- One spread per campaign. Other tabs may have several spreads with page arrows.
- Prose is third person, past tense. No prose on battleground pages.
- A figure that matters goes on the page. A hover adds the detail behind it, never the headline.
- **Motion in the book:** the cover opening and the mouse-over (8a). No page turns or leaf riffles, and no fade: the book is simply there. The cover holds shut for 0.4 s and opens in one 0.55 s turn in perspective, straight onto the page, with no bounce; only on your own first open after an install or update.
- **Never fade a frame that holds a print.** The game draws MOD art at full strength whatever its alpha, so a fading page leaves its prints standing. Hide it, or fade something over it.
- Flat navigation: one click, no hanging dropdowns for main actions.

## 3. Units and geometry

- Design canvas 1092 × 748 render px. 1 UI unit = 1.2 px. Book top-left at (20.5, 40.4).
- Pages: left 71–546, right 546–1021, top 77, bottom 699.
- Page heading baseline y 120–128, ornament 13 px below. Footer row y about 692.
- Card gap 8. Padding inside a card or sheet 10–12. Rows 21–22 px apart on a sheet, 28 in a full table.
- Judge at in-game size (scale 1.175), not zoomed.

## 3a. Spacing rules

Checked by `tools/harness/test_spacing.py` on every view, and by `--layout` on a mockup. In render px on a string's ink, at the game's widest widths.

| Rule | Minimum |
|---|---|
| S1 Text on text | Never overlaps. Separate strings on one line 4 px apart. Words of one sentence sit a word space apart and may meet, never overlap. Stacked lines' boxes never overlap |
| S2 Text by a box it isn't in | 12 px; a heading under a box 16 px |
| S3 Text inside a box | 10 px from every edge, scroll windows included |
| S4 Box by box | 8 px |
| S5 Footer row | 16 px between any two pieces |
| S6 Art (emblem, crest, icon, picture, map mark) | 4 px from any string; never on other art (`bart = true` in code) |
| S7 A button's label | 8 px of clear face each side: widen the button if it's too long. Other strings stay 6 px from a button |
| S8 A column's head | On its column's axis within 1 px |
| Page margin | Inside `Book.SAFE`: left page from x 96, right page to x 996 |
| Page axis | Centred things sit on x 299 (left) and 793 (right), as the etched frame does. No other centres |

Steps to use: 4 (label to its figure), 8 (inside a group), 12 (a note to its box), 16 (a heading after a box), 22+ (between sections).

- Lay out from fixed slots or the client's own measured widths (`Book.Columns`, `Book.FitText`), never by nudging to the font in a render.
- What doesn't fit moves to a second line or drops its least-needed part, with the full text on hover. Nothing is cut with "...", in the book or on an overlay.
- Two approved exceptions may shrink: a long campaign title to fit its line, and the name on the cover (never below 75%).
- A known violation goes on the test's PENDING list, which only shrinks.

## 4. Colour

All 0–255. `Book.*` is in `Book.lua`, `BG.*` in `ChronBattle.lua`.

| Token | RGB | Use |
|---|---|---|
| `INK` | 46, 28, 10 | Body text, names of things, figures by default |
| `FADED` | 77, 56, 31 | Kickers, column heads, secondary lines, hairlines (at 0.3), rows still short of data |
| `FADED2` | 62, 44, 24 | Italics and small print |
| `COUNT` | 64, 44, 20 | The footer's "page N of M" |
| `RUBRIC` | 122, 31, 15 | Headings, names you can open, hover, the ">" on a card. **On a figure or result: lost or bad** (`BG.BAD`) |
| `BG.GOOD` | 34, 80, 26 | **Won or good** (a rate is good at 50% or above). A dark true green, never turquoise |
| `SHADOW` | 70, 12, 6 | The 1 px shadow under Morpheus headings |
| `GILT` / `GILT_EDGE` | 176, 128, 52 / 70, 40, 8 | Rare laurels, a card's lip, special bands |
| `BG.DIM` | 150, 128, 96 | Art and frames still to come. Never words |
| `BG.BAND` / `BG.PICK` | 150, 34, 16 at 0.08 / 0.18 | Banded rows / the chosen row |
| `BG.TRACK` / `BG.LINE` | 77, 56, 31 at 0.16 / 0.28 | A bar's empty track / a sheet's row rules |
| `BG.REP` | 70, 110, 60 | Reputation only |
| `LG.DEATH` | 70, 46, 22 | Deaths' bars and figures |

- A figure is ink unless its colour says won or lost. A record or best is bold ink, and says where and when it happened.
- Rubric is never decoration on a plain row.
- Never cream or white for a face, highlight or fill.
- Faction blue and red appear on crests, faction names, the map's scores and faction dress (6j).

## 5. Type

Friz (`friz`), Morpheus (`morph`), EB Garamond Italic (`gari`) and Bold (`garb`). No Arial. One font and one shadow a string. Friz 12 is the smallest label, except kickers and column heads.

| Role | Face, px, colour |
|---|---|
| Page title | Morpheus small caps 25, rubric, 1 px shadow, ornament below |
| Kicker over a title | Friz caps 11, FADED, tracked 1.0 |
| Sub-heading | Morpheus small caps 16, rubric, hairline to the column's edge |
| Box head, column head | Friz caps 10, FADED, tracked 1.0 |
| Card name | Friz 16 bold, INK (rubric on hover); a contents entry is always rubric |
| Row on a sheet | Friz 13, INK |
| Reading row printed on the page | Friz 17, INK (Campaigns prose 16/20) |
| Secondary line | EB Garamond Italic 13–15, FADED |
| Figure | EB Garamond Bold 15–18, or 36+ for a hero figure |
| Small print | Friz 12, FADED |
| Footer count | EB Garamond Italic 17, COUNT |

- Two row sizes on purpose: 13 on a sheet, 17 on the page. Never a third.
- Faux bold (`Book.Bold`) offsets by exactly one screen pixel (`Book.Px1`).

## 6. Surfaces

- **Printed into the page:** headings, prose, reading rows with dot leaders, faint emblems, and the flat printed frame (`Book.Frame`), which is only for something still to come.
- **Card** (`Book.Raised(parent, "card")`): anything you click to go somewhere. A well with art or a picture, the bold name, one faded italic line, small print at the foot, a ">" at the right.
- **Sheet** (`Book.Raised(parent, "sheet")`, `Book.Sheet`): lists, boxes and tables. A sheet doesn't lift; its rows respond.
- **Plate** (`Book.Plate`): the mount for charts, maps and keys.

Don't nest cards in cards or sheets in sheets, or put a sheet round a heading or a few lone figures.

### 6a. Contact
Whatever meets another surface tucks about 3 px behind the overlapping edge and takes its shadow, gone about 7 px out. It never butts flat against it. Check at 1:1.

### 6b. Overlays are not the book
Everything shown over the game world: the War Table, the dungeon, raid and battleground overlays, Who Rolled What, offers and cues.

**Look**
- The client's tooltip backdrop, face (0.05, 0.03, 0.02) at about 0.85, a thin gold edge (1, 0.82, 0), the game's own fonts, grey for secondary text. No parchment, card stock, Morpheus or ornament.
- The one number that matters is big and the rest is small and grey. Only a changing item gets a bar. No instruction text left on screen: put it in the tooltip.
- 1 px gold dividers turn off pixel-grid snapping, so they stay crisp at any scale.
- A live boss pull turns the raid or dungeon overlay's edge warm amber.
- Silver (0.80, 0.88, 1.00) on an overlay means a rare: the dungeon overlay's edge and title for 6 seconds, over gold or amber, and the star on the rare's nameplate until it dies.

**Behaviour**
- One shared shell (`HudBoxes.lua`): drag, snap, a corner grip for size, Ctrl + wheel for scale (70% to 200%), lock layout, and a right-click menu. Collapse and hide show on hover only.
- Collapsed is one slim summary bar, whose figures stay readable and hoverable. No bare "3–2": in a battleground it reads as kills and deaths, so the Arathi strip shows the five base icons in their holders' colours.
- Nothing you need mid-fight appears only on hover. A clickable row lights up and says in its tooltip what each click does.
- Small by default. Extra information comes as its own small box docked under the active overlay (`ns.ActiveHUD()`), and leaves when it's done. Don't grow the main panel.
- Boxes slide in from the left with a fade (0.3 s each way). A box that updates while shown doesn't replay it.
- Boxes wrap and grow to fit text. Aim for two lines by wording it shorter.
- Grips and hover areas never overlap: the resize grip is 10 × 10, the Rolls area 24 px.
- An enemy who leaves view dims for 25 s with their age, sorted below live rows, then goes.

**Content**
- Battleground overlays show only what helps you play now. Personal tallies and history belong in the book; an optional stats block may exist, closed by default. The War Table may keep a few fun stats.

**Centre-screen messages** share one core style, built on the small big-text line. Only colour, icon and size step differ. Hostile lines are red with caps titles. Friendly ones have a green band (0.06, 0.24, 0.09), green hairlines (0.35, 0.95, 0.45) and a gold sentence-case title. Mugs don't use them.

**Mugs** (`Gesture.lua`)
- The mug flies in beside the overlay, clinks off its right edge and lands in the mug counter on its header. It never crosses the player's character. With no overlay up, the mug counter slides in, the mug clinks off it and lands in it, the card opens below, and the counter leaves 3 s after the card.
- Wind-up, acceleration, a short hitstop, then bounce. Mug, two mugs and keg are 86, 96 and 108 px. The rim pulses amber gold (1, 0.78, 0.22), never neon green.
- Raise back plays a two-mug clink with sound. "Cheers!" arrives as a silent twin clink. Sending out launches with no clink. A raid's first clear, shared by the group, ends with every mug meeting at once beside the card, as if around a table, slightly uneven.
- An offer to you is quieter than an arrival. Cards wait 30 s and pause under the mouse. Several mugs for one moment share one card with a count.

**The tour** points at the real control with a pulsing beacon. Its card never covers what it describes, and samples play without saving or sending anything.

### 6c. Tabs never free-float
A tab hangs from the book's edge or from the table it switches. A choice standing on its own is a set of buttons: the chosen one is the lit game button, the others wear the game's greyed button art and stay clickable.

### 6d. Controls stay inside the etched margin
Footer buttons and page controls line up on `Book.SAFE` and never cross the etched line. Page actions (Replay, Share) are placed with `Book.HeadCorner` or on the footer row.

### 6e. Emblems
Page ornament is tone-on-tone print. An emblem that names a thing may be hand-tinted: dark sepia line with two or three muted washes (rubric, verdigris 0.36/0.52/0.44, ochre 0.72/0.55/0.25, slate 0.36/0.40/0.48, ember 0.78/0.40/0.18). Each is thematic to its subject. At row size, a bold silhouette with one wash.

### 6f. Page art and stats pages
- Sketching is drawn as if the page were empty, by rule from the layout, never placed by hand. Cards, maps and buttons sit on top of it. Text always gets clear paper: the sketch fades out round it.
- It is loose, flowing scrollwork growing out of the corner pieces, strongest in corners and open paper. No visible grid, no repeats you can spot, no gaps in an edge run.
- One emblem a page, centred in the biggest open space, left out when there's no room. An off-centre one gets a smaller, different mark to balance it.
- Stats pages: the left page is the overview and picker, the right page the full breakdown. Prefer charts to bare tables. Lists show every entry, faded if not done yet.
- Overall figures sit in an aligned grid of tiles (caps label over a bold figure). Every figure has its own label: no "Bases 1/0".
- Each battleground has a theme ink on its card name: Arathi purple, Warsong green, Alterac blue, Darkspear teal.

### 6g. Tabbed tables
Views of one table or chart are tabs hung from the **bottom edge** of its card, looking like the chapter tabs scaled down. The chosen one is lit and joined to the card; the others lean red and sit slightly lower. One or two short words each, about five at most, starting 16 px in from the card's left edge. People from both factions get Alliance and Horde tabs, not one mixed list.

### 6h. Clickable things look clickable
Anything you click is a raised card, a raised row or a game button, never plain text or a flat row. Index entries have a red name and a ">". If a list is flat, nothing in it is clickable.

### 6i. One card stock everywhere
Every table, sheet, panel, chart, map and key is the same raised stock with the printed double rule. `Book.Plate`'s `:Around` wraps content with 12 px clear; `:Column` spans the column. Full-page reading lists stay printed rows. The Chronicle's stock is the page's own colour; the Battlegrounds tab keeps its toned `BG.RAISED`.

### 6j. Faction dress
- On a one-side page the title ornament takes a side's hand: a grudge page the foe's, the Reckoning the reader's own. Alliance is lancet tracery, all in blue; Horde a laced strip with tusks, in red. The heading stays rubric. Pages about both sides keep the house ornament.
- Alliance strip: line 30, 52, 116; light 88, 112, 170; deep 18, 30, 74. Tab dye: Alliance 0.08/0.29/0.70, Horde 0.50/0.05/0.05.
- Side tabs take the side's colour and carry no badge. A record of past matches uses neutral ink symbols, not your side's colour.

### 6k. Gold-leaf titles
Only chapter openers: each tab's first title, a campaign's opening title, a one-side page's name. The first letter is an illuminated initial; the rest stays rubric small caps with a thin gilt edge. The Campaigns drop cap takes the same initial.

### 6l. Charts and the etching
Every chart, map or strip sits on a `Book.Plate`, and the etching treats it as content. No paper halo on chart lines.

## 7. Components

- **Page heading** (`BG.Head`): kicker, title, ornament, optional crest left of the title. Lines under a grudge's name are a subtitle and stay below.
- **Sub-heading** (`LG.Sub`), **leader rows** (label, dots, right-aligned figure), **hero figures** (up to three across, one row a spread).
- **Bars** always sit on a track. A tick marks a reference, only when there is one. Per-match charts show each match and the day.
- **Laurels:** common printed in ink, uncommon struck in rubric, rare gilt in leaves; not yet earned is a faint broken ring.
- **Icons:** the client's own class icons on a small tile; an item shows its real in-game icon. Never a grey placeholder.
- **View tabs** (`Foot:Switch`, `Book.HangTab`): the chapter tabs' art turned over, hung under the book at 70% (Friz 12), one width a group, 8 px apart, 10 px clear of the rim. Two groups split on the spine. The chosen one stands about 6 px proud. Ribbons hang in the clear gaps, never behind a tab.
- **Bookmark ribbon** (`ChronCampaigns.lua`, `MARK`; `Art/book/bookmark.tga`): silk over the left page's top edge, by the spine. Off: 30 px of plain linen. Mouse-over: red, 40 px. On: red with a gilt star, 92 px. It drops and lifts in 0.14 s from wherever it hangs.
- **Footer:** arrow and destination, the switch in the middle, "page N of M" italic, destination and arrow.
- **Lists that overflow** (Joe, 2026-12-22): each list scrolls on its own, by the wheel over it or its bar. The bar stands at the list's right edge and shows only when there is more than fits; the last row fades. No bar means that's all of it.
- **Tables** (Joe, 2026-12-22): the Record's lettering in columns, figures right-aligned under their heads, every other row toned, bars in rubric. No blue bars, and no ticks under a bar for each roll. The totals sit in a bordered panel of their own above the table. A figure on a page's banner isn't repeated below it.
- **Loot** (Joe, 2026-12-22): every line that shows a drop has the tooltip with who won it and the rolls.
- **Scroll bar:** crimson thumb (146, 24, 14), lit (206, 72, 48), edged (46, 6, 4), on a red-tinted cord.

## 8. States

| State | Look |
|---|---|
| Mouse-over | One of the four in 8a |
| Chosen row | A stronger band; plus the red ribbon only where it fills the facing page |
| Chosen item in a grid | A rubric ring and rubric name; on red seals the ring is gilt. Obvious at a glance |
| Still to come | Printed frame, `BG.DIM` art, no ">", no click |
| Empty | One faded italic sentence saying what will appear and when. Never "No data" |
| Disabled control | The game's disabled art, grey label |
| Tooltip | One of the seven in 8b. Only for the detail behind what's shown, or what needs explaining |

### 8a. The mouse-over
Everything in the book that takes the mouse answers it in one of four ways, all from `Book.Hover` (`BookHover.lua`). Never write a page's own.

| Kind | For | Look |
|---|---|---|
| **Card** | What opens a page | Grows 4 px a side with a deeper shadow, a 2 px gilt rim and corner flourishes, its name to rubric. A small chip grows 2. A land on the map: gilt wash and outline. Flourishes never show at rest |
| **Row** | A line in a list or table, a fold, a chart's bar or hour | A 10% rubric wash. If a click does something, a 2 px rubric bar at its left too |
| **Mark** | A seal, medal, laurel, roundel or map key | A thin rubric ring |
| **Words** | Links and names | An ink link turns rubric; a rubric link or a name is underlined in its own ink |

- **Timing** (Joe, 2026-12-21: "Snappiest 4px"): lit in 70 ms, already 55% lit on the first frame; gone in 110 ms. Every part of the look moves together, and it turns round from wherever it is.
- The soft tick is only for what a click acts on.
- What's already chosen, or can't be opened, doesn't answer.
- The game's own red buttons, the tabs, the ribbons and the Friends & Foes medallions keep their own hover (the last in their picture).

### 8b. The tooltip
Joe, 2026-12-22 ("Yes" to the seven types and this look). Every tooltip in the book is the game's own, dressed by `Book.Tip` (`BookTip.lua`). Never call `GameTooltip` from a page.

**The order never changes:** the emblem on a paper chip beside the name; what it is, white then grey; a gold line; the figures, grey label left and value right; a gold line; the detail; "Click to ..." last, in green.

| Type | For | Shows |
|---|---|---|
| **Person** | Every name, and its whole row (`Tip.Person`) | The whole name, level, race and class, guild; what's between you; when and where you last met or ran together. A friend: your runs together, their best win, the places you went most |
| **Place** | A dungeon, a base, a land, a map mark | What it is; your time, visits and kills there; how much of it is done |
| **Outing** | A run, a raid night, a match | When, how it went, its figures, who or what stood out |
| **Loot** | Every line that shows an item | The game's own item text first, then where it dropped, then the rolls as bars, the winner's gold. A boss lists all its drops |
| **Figure** | A number, a bar, a record | What it counts in one line, then its share or what it's made of |
| **Honour** | A laurel, feat or medal | How it's earned, then when, or a bar of how far you are |
| **Control** | A button, tab or toggle | Its name and one line; greyed out, why in red (`Tip.Control`) |

- **It adds, never repeats.** If the page already says it all, there's no tooltip. A line the page had to cut is whole here.
- **One thing, one tooltip.** A match, a run or a person reads the same on every page that shows it, from the same function.
- **Colour:** gold for the main figure, red for deaths and for why a control is grey, green for the click and a win. A name in its class colour, an item in its quality's. Nothing else.
- **A bar** for every share, in one column. Bars that aren't the point are grey.
- **The face is solid** (0.045, 0.045, 0.07 at 0.97), inside the game's border: the page must not read through it (Joe, 2026-12-22).
- **The emblem** is the side's crest, for friends as for foes; the class icon when the side isn't known.
- **Short:** about twelve lines, not counting an item's own text. A list shows its first three to five, then "and n more". A land lists up to ten players: everyone's record is what its hover is for. Zeros are left out, unless none is the news.
- **Words:** "Dec 20, 5:04 PM"; "once, twice, 3 times"; "2h 08m". Spelled as the page spells it.
- It opens to the right of what it's about; a tab's opens above it.

## 9. Consistency calls

Kicker above the title everywhere. Two row sizes (section 5). Bars on a track. One kind of chosen marker. Figure inks as in section 4.

## 10. The world map

- **Marks are anchored to the ground and only fade.** Nothing moves, crawls or jumps when time passes or the map redraws.
- **Brightness from saturation.** Roads go silver, warm silver, pale gold, gold with use. No white or cream glow.
- Today's trail: crimson dashes on a dark casing. Flights: royal blue dashes on a dark casing. Corpse runs: ice-blue dashes. Scores: blue winning, yellow close, red losing.
- Horde (1.00, 0.16, 0.10), Alliance (0.25, 0.55, 1.00), neutral gold.
- Don't clutter, above all in neutral towns. Hide, never erase.
- **Marks are the client's sword and skull with a coloured edge**, small, with a thin dark line outside it. The glyph says what, the edge whose: gold your kill, red where you fell, blue a guildmate's, teal an ally's. The enemy crest stays bare. Kills close together share one sword (three sizes); a death's skull always sits on its exact spot, and swords step aside for it.
- **A whole continent shows the battle haze only:** no kills, deaths or zone scores until you zoom in.
- Judge colours over a real in-game screenshot, at normal size.

### 10a. Printed maps: My Travels, My Lands and the Atlas
- Roads are sepia ink that darkens with use, never metal. In the Atlas they are oxblood, weight shown by width, lesser roads dotted: roads read before borders.
- Names cut through road ink by knocking it out. Never a paper gap, halo or haze behind a name or a mark.
- The chosen land has a rubric outline and deeper fill; the land under the mouse a gilt outline. Dungeons are a printed portcullis.
- A map on a page carries data in plain words ("60% won when held"), with longer figures in a table beside it.
- The Atlas is a roads overlay and draws no pins of its own. The normal pins are their own layer and sit on top.

### 10b. Replays
- **A cinematic feature, not a log.** Keep and grow its film moments. It plays inside the game's own map, never a separate window.
- Its words are WoW combat text: bold game font, dark outline, popping where it happened. The end re-draws the day with totals landing, not a summary panel.
- Map art never shows blown-up pixels or a zone as a hard rectangle. The flight icon is flight blue (#8fb4ff over #4a78e0), not the arrow's gold.
- Dungeon moments sit on a green-enamel roundel. Items show their real icon. Low-quality Greed rolls are left out.

The combat look Joe locked in on 2026-12-21, "Clean Cut". It is built on branch `replay-pacing` and has not shipped:
- **Clean map:** no screen-edge wash, focus ring, battle haze or edge particles.
- **Blind until impact:** the camera creeps in the same way for every fight, whoever wins. Combat ticks on the timeline stay neutral bronze until the playhead reaches them. The tension rumble is quiet and at most every 9 s.
- **Impact:** compact slashes (38 to 70 px) scaled by the moment. Kills punch in, deaths recoil out.
- **Streaks heat the trail itself:** crimson, hot crimson, ember orange, molten gold, with embers off the path. A broken streak cools to ash.
- **Text:** one torn band at the bottom for every kill and death, crit pops at the spot, and the streak headline at the top. Deaths to creatures get the same build-up and a dry punchline.

Dungeon runs, "Into the Map" (Joe, 2026-12-21; same branch line, not shipped):
- The door opens on a painting of the place, in a brass frame with its fires flickering; it grows and turns into the dungeon's own floor map. Your arrow and your group's class dots run it from room to room in the real kill order, then it folds back into the door.
- A boss's portrait and name appear only as they fall. The run's title says where you are, never how it went.
- The camera leans, it never chases: from a wide shot of the floor it drifts towards the room you're heading for, one soft move a walk, and comes a touch closer while you stand over a boss. It follows rooms, not the arrow. Joe found the chase jarring and a still shot too static. Floors fade into each other. The run pauses over each boss, and what they dropped springs out of them: icons edged in their quality, the best one named, and who won it. Greed rolls on junk stay out.
- Crit text tells the rest, where it happened: the kill time beside each portrait, and over the name at most one shout (a level, the try it took, your fastest, an epic, a perfect 100, bosses falling together). WIPE counts up without naming the boss, before you run back; YOU DIED lands on the way. A level gained stops you where you stand for the same ding as on the zone map: the column of light, its rings, the level at your feet (Joe, 2026-12-22: it had no "moment to breathe").
- Each dungeon has its own light and its own death effect (`fx` in `ReplayPlaces.lua`: souls, a bell's rings, embers, spores, bubbles, lightning, dust, thorns, runes, or two of them). They burst from the boss and are gone in 1.3 s; never at the screen's edges.
- A place the game has no floor map of stands on its own top-down pictures, warmed and dulled to sit on the parchment, with a dark soft wall round its shape (Joe, 2026-12-22: "It's fine as in preview!").
- A place with no map or top-down picture at all plays on its painting, dulled, the group running a route through it (Joe, 2026-12-22, over one big boss at a time).
- A raid's boss is rarer than a dungeon's, so it gets a longer pause (3 to 5 s at 1x) and up to four accolades in crit text, each pushing the last one up, two on show at a time (Joe, 2026-12-22). They say only what was known when that boss fell. Which side of the boss the words and drops go is settled once a kill: nothing jumps as the camera drifts.
- A hearth or a repair between two runs plays on the map at its ordinary pace; only the dungeon goes quicker (Joe, 2026-12-22).
- Runs of one dungeon in a row are one stop: the first in full, each further one quicker than the last (Joe, 2026-12-22). From the third the count "RUN 3" stays on top and the bosses stamp in without names, flashes or slashes, the camera holding each floor still. What's worth stopping for still stops it. The finished screen reads "SCHOLOMANCE x2" with the loot of them all.
- The ending mirrors the way in, 1.6 times as fast: over the finished map lands a dark torn band, the map turns back into the painting behind it, and the painting closes into the door as it opened. The band: every portrait in a gold rim, "CLEARED" only when the end boss fell, bosses, minutes and falls.

Between the fights, the Announcer with Dry Wit (Joe, 2026-12-22):
- A trip's message and its remark are one piece that pops like the game's crit text, fixed to the screen, near the middle, never where you, a quest or loot is. The camera never leaves it behind.
- Remarks are meta ("Back so soon?", "Got a loyalty card yet?"), never about the way of travel: there's nothing special about a portal. No clock times. One that's forced, or doesn't make sense where it stands, is cut.
- Always from where to where. Short breaks aren't worth telling.
- Commentary shouldn't feel like flash cards: time to read, a slow fade, a pause before the next.
- **Words are read by the wall clock.** The speed button hurries the way between moments, never what there is to read in one (Joe, 2026-12-28, of the dice: they "did NOT pause long enough for me to understand it"). A stop at a death is the exception: it gets a little shorter at 2x and up ("lingers too much on 2x").
- A teleport is a streak of light, and its weight is on the arrival. Its pictures must be recognizable at a glance: crests, not the city portal icons.

Back from the dead (Joe, 2026-12-22):
- The Spirit Healer is a cartoon like the boats and the zeppelin, never a realistic figure. So are the mounts' stand-ins: the little bird stays, and there are no realistic mounts.
- Her comments are dry and about how often you come by. She runs out of them after the tenth trip.
- The world is cold blue while you're dead. Colour comes back in a circle from where you rise.

The roll-off, cartoon dice (Joe, 2026-12-22):
- Only for a drop worth caring about that was fought over: a pattern nobody wanted gets none.
- A die for everyone there. Over five, the best five are in front and the rest shrink and fade behind them.
- **Your die is obvious at once, without reading "You":** the only gold one, bigger, ringed, the map's arrow over it, in the middle of the front row, and never dimmed, whatever you rolled.
- The numbers land from the lowest up. Nothing names the winner before the last one.

Battlegrounds, "Through the Gates" (Joe, 2026-12-22):
- Two great banners, Alliance left and Horde right as the game's score has them, part when the gates open and close when it ends. The loser's loses its colour and falls; the winner's slides to the middle and carries the result.
- A flag gets who took it in their side's ink, and over it at most one line on why it mattered (first to a flag, saved with seconds left, four bases, turned again), from what had happened by then.
- The camera leans a little towards the next thing worth seeing, slowly and at one zoom, with all five bases always in the picture. It never goes from flag to flag (Joe, 2026-12-22: "The camera sway is a bit much").
- The bar never shows who led. Its marks stay bronze until they've been played.
- In a campaign a match is short, and shorter each time in a row (5.3, 3.8, then 2.3 s at 2x).

## 11. Words

- The player's words, never our design vocabulary ("spreads", "cards", "sheets").
- A campaign on the map is **"Replay"**, never "Watch".
- A measured scribe: plain words, one simple image a line at most. Side-specific wording only where 6j takes a side (`Book.Voice`). Never judge what the book can't know.
- Separators are " · ". Dates are "Nov 23" in rows and "Tuesday, December 15" in headings. Times read "3 AM – 4 AM".
- A headline figure says what it counts ("Members fought", not "at war").

## 12. Making a new look

1. Read the section for the thing you're changing, and the code that draws it now.
2. Render it with the real code and Joe's real data, at in-game size, with every section filled. For a new page, start from the newest approved page of the same kind.
3. Run the spacing check before showing it.
4. Judge motion on a real-speed preview, never on timings. It must never feel like waiting.
5. When Joe decides something, correct the rule here in the same turn and add a row to `decisions.md`.
