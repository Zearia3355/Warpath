# Warpath visual language

**Status: DRAFT for Joe (2026-12-16). Owner: the art director thread ("Write the Warpath visual style guide"); other threads check looks with it.** Once Joe approves it, this file goes to `docs/visual-language.md` and `CLAUDE.md` points to it. After that it is the source of truth for how Warpath looks. Where it disagrees with an older design doc (`docs/design/chronicle*.md`, `battlegrounds-ux.md`), this file wins. Where it disagrees with Joe's words in a thread, Joe wins, and this file gets updated in the same turn.

**Reference: the Battlegrounds tab (3.9.0, `ChronBattle.lua`, `ChronBattleAB.lua`).** It is the newest page and the one Joe shaped most recently, so its pieces are the kit. Older pages follow it as they are touched. Section 9 lists where they still differ and what Joe has to decide.

Reference renders (made with `tools/harness/render.py --book` from `release-3.9`, Lethality's saved data from the 3.9.0-test3 backup; the BGs tab uses 14 sample Arathi matches from the test suite, since Joe's data had no match yet):

- `kit-battlegrounds.png`: every kit piece, cut from the BGs tab
- `differences.png`: each place an older page differs, side by side
- `renders/`: full spreads of every tab

---

- **Motion work (Joe 2026-12-17 05:00Z):** stills and timings are not enough. Every motion concept and round ships a cheap real-speed looping GIF plus a 4x-slower copy, composited from mock.py renders (half size, 20 ms steps, no per-frame renders; kit stylist/motion-concepts/anim.py). Judge motion on the real-speed GIF: it must never feel like waiting.

## 1. What Warpath should feel like

- **A book from Azeroth, not a web page.** Leather, parchment, ink, rubric and gilt. Everything on a page is either printed into the paper or a piece of card stock lying on it.
- **Built from the game first.** Tabs, title plate, close, Share, page arrows, red buttons, class icons and faction crests are the client's own. Our own art is drawn by our scripts (MIT). Outside art only if it's licensed for an MIT addon, and ask Joe first.
- **Fun, not a spreadsheet.** Every spread gets a picture, an emblem, laurels or a map. A page of rows and nothing else is a failure, even when the figures are right.
- **Calm.** One accent colour (rubric) carries meaning. Gilt is for the rare thing. Brightness comes from saturation, never from lightening toward white or cream.
- **Fixed sizes. No shrinking.** Fit by structure (a second line, a scroll, a second spread), never by squeezing type or tuning a width to the font. One exception Joe approved (margins fix, 2026-12-16): a long campaign title may shrink to fit its line.

## 1a. Why Joe decides the way he does (from his calls on 2026-12-15/16)

Use these to judge a design before Joe sees it. Where he gave no reason, the reason is our reading of his choices.

1. **It has to belong.** The newest refined work (the BGs tab) is the reference, and a new page must look like it came out of the same book. A mock that ignored it was "completely different than the visual language we just spent forever refining."
2. **Make the house style better; don't bring in someone else's.** Public-domain engravings were "too out of place". He wants higher-quality versions of the book's own printed art.
3. **Polish beats quantity.** He called a round of ideas "amateur". Show fewer things, finished properly.
4. **Restraint in colour and weight.** Cardstock keeps the page's own colour and adds only feel (shadow, edge, lip). A dark reddish tint was rejected. Light comes from the top as a soft sheen, never as a strong gradient. Heavy gilt that shouts louder than the content is wrong (the old roads).
5. **Ornament with dignity.** Flattening the printed borders lost their "royalness". The double rule with corner lozenges is part of the look.
6. **Spacing is non-negotiable.** He kept seeing text near page edges, heads jammed against card tops, headings on cards, footers colliding and text overflowing cards. He wants rules that are enforced, not one-off fixes (3a).
7. **Controls should feel native.** The segmented switch was "jank". He chose bookmark tabs for every switch, but a tab has to hang from the book or from the table it switches. Free-standing choices are buttons (6c).
8. **Hover should feel tactile:** a clear lift and a slight gilt border.
9. **Nothing unfinished in front of him.** No placeholders (the grey class square became real art) and no in-house jargon ("The Spreads"). Buttons say what they do: "Replay", not "Watch".
10. **Navigation is obvious.** Long sections get a contents page and a way back. Contents entries are red and carry flavour art.
11. **Show disabled things, don't hide them.** A greyed button with a reason beats one that disappears.
12. **Data tells a story.** Show what was interesting about the player's time (dungeon runs, kills, levels, loot), not bookkeeping (miles alone). Travel is an opt-in Atlas of zones and dungeons, with no cities.
13. **Process.** Mock before building, render only the few pages that matter, render from the current approved design (12a), and write his feedback into this file as he gives it.

### 1b. Plain to a newcomer (Joe, 2026-12-17 04:09Z, applies to everything)
- Every string, label and picture must be understood at once by a player who doesn't know Warcraft lore or racial language. Flavour is welcome, but never at the cost of meaning: no lore names, racial terms or in-jokes that carry the meaning on their own. When a side word is used (6j), the plain meaning must still be obvious from the line.
- Review test: would someone new to WoW know what this line means on first read? If not, plain it.

### 1c. Names and class words in class colour (Joe, 2026-12-17 05:55Z, applies everywhere)
- Every character's name, the reader's own included, is drawn in its class's ink (`Book.CLASS_INK`, the game's class colours darkened to read on paper, no shadow). Every class word ("Druid", "paladins", "a mage") is in that class's ink too. This holds in prose, row labels, summary lines, details, tables and small print alike. A name of unknown class stays in the line's ink.
- On the client's dark chrome (the "Chronicle of ..." header plate) the name takes the game's own bright class colour instead.
- One helper does it, never colour by hand: `Book.InkWords(text, who)` for a whole string (it knows the reader and the account's characters; pass any other names a line carries in `who`, even classless ones, so a class word inside a name such as "Charkoalz Rogue" stays the name's), `Book.InkPiece` for word-by-word prose, `Book.Inked(text, class)` for one name, `Book.ClassOf(name)` for the class of a known name. Guild tags in <...> are left alone.
- Exceptions (stylist's call, open to Joe): headings and titles keep their rubric and gilt (a grudge's name as the page title), and controls keep their own ink (footer view tabs, game buttons).

- **Hover (Joe 19:38Z, 2026-12-17):** every name drawn in class ink, the reader's own included, shows the player tooltip on hover. Your own name's tooltip adds a grey line, "You" or "One of your characters". Class words ("warrior", "Druids") aren't people and get no tooltip. Exempt: names inside tooltips, the in-world HUD, the real screenshot caption and the replay's animated banners. The NameHovers test enforces this.

### 1d. The scribe's voice (Joe, 2026-12-18 02:43Z; long-term, 4.0 direction)
- The Chronicle has a narrator: the scribe, a character who writes the player's Chronicle. He's present on every page (Ledger, Battlegrounds, campaign text, everything). He knows the reader and the reader knows him, like an old friend.
- Teasing comes in two clearly separate levels. The main prose may be a little cheeky. The harshest teasing goes only in margin notes. Teasing stops at serious moments.
- Approved pitch: "Six times the ground killed him. It remains the most successful enemy he ever faced, and it never had to move."
- Chapter titles are proper titles, with no comic subtitles.
- The 1b newcomer rule still applies: wit never costs clarity.
- Nothing changes in 3.9. Reworking the campaign prose into this voice is backlogged. Notes: https://claude.ai/artifact/Fy1LmpYVKkCKr58RbZJhUg

## 2. Settled by Joe (don't reopen these)

- The book art: crimson leather, gold corners, seven-leaf stack, the burn. "The book is done."
- Type faces, the S in Morpheus, red headings, the warm paper, the game's title plate and buttons, bar charts, My Lands' zone list.
- Tabs: six bookmark tabs, 92 px. "BGs" is the Battlegrounds tab's label.
- Card stock (2026-12-15/16): clickable things are raised cards; boxes and lists are raised sheets at half stock; ships in 3.9.0 across the Chronicle.
- One spread per campaign; other tabs may have several spreads with page arrows.
- The chronicler voice: third person, past tense, numbers in words where a scribe would say them. No prose on battleground pages.
- If a figure matters, it goes on the page. A hover tip adds detail behind it (who killed you, which dungeon runs, the top five creatures), never the page's own headline figures. *(Updated 2026-12-16: Joe asked for mouseovers on The Wilds and My Travels.)*

- **Overlays aren't the book** (Joe, 2026-12-16): the HUD and anything drawn over the game world stay mostly transparent and quiet like the existing Warpath HUD, built for a glance. No parchment, cards or book type there.

## 3. Units and geometry

- Design canvas 1092 × 748 render px. 1 UI unit = 1.2 px (Joe's screen). Book top-left at (20.5, 40.4).
- Pages: left 71–546, right 546–1021, top 77, bottom 699. **Safe content:** left 81–502, right 590–1012.
- Columns (`LG.G`): left 90–498 (centre 296), right 598–1004 (centre 801).
- Page heading baseline y 120–128, ornament 13 px below it. Footer row y ≈ 692.
- Spacing steps in use: 4, 8, 10, 16, 22 px (the rules: section 3a). Card gap 8. Inner padding of a card or sheet 10–12. Rows 21–22 px apart on a sheet, 28 in a full table.
- Judge every render at in-game size (scale 1.175), not zoomed.

## 3a. Spacing rules (Joe, 2026-12-16)

Joe: "Is there a UX ruleset we can develop to avoid this in the future and correct existing spacing problems?" (The Reckoning's heading ran into the card above it; "show 22 quiet" ran into "campaign 29 of 29".) These rules are checked by `tools/harness/test_spacing.py` on every view of the book, and by `--layout` on any mockup. Joe wants them enforced on all visual work, mockups included: run the check before showing him anything.

All in render px, measured at the game's widths (Friz about 15% wider than the renders' EB Garamond stand-in), on a string's ink.

| Rule | Minimum | Why |
|---|---|---|
| S1 Text on text | never overlap; separate strings on one line 4 px apart | runs of one sentence may abut (up to 3 px of ink overhang) or sit a word space apart; a drop cap sits in its prose; stacked lines' boxes (ascender to descender) never overlap |
| S2 Text by a box (card, sheet, frame) it isn't in | 12 px | the card's shadow is 3 px plus blur, and the game's faces land up to 3 px off the render |
| S2 A heading under a box | 16 px from the box's foot to the heading's caps | a heading starts a section; it needs more air above than below |
| S3 Text inside a box | 10 px from every edge (table heads included) | the guide's inner padding; header text never touches the top rule |
| S3 A sheet's scroll window | 10 px inside the sheet's edge | a row the window cuts never reaches the border |
| S4 Box by box | 8 px | the card gap |
| S5 Footer row | 16 px between any two pieces (a control, the count, arrow labels, buttons) | the count moves right to keep it (`Foot:Lay`), never shrinks |
| S6 Art (emblem, crest, ornament, icon, picture, map marks) | 4 px from any string; never on other art (in code: a region with `bart = true`, and the game's POIIcons) | Joe caught crests on headings in the round-1 art mocks |
| S7 A button's label | 8 px of clear face between the label's ink and the button's art on each side (inside the end caps). Too long: widen the button, or use the small font; never let ink reach the rim. Any other string keeps 6 px from a button | Joe saw "Share timers" touching both ends (AB HUD, 2026-12-16); a Campaigns heading ran under the Replay and Share buttons (2026-12-17) |
| S8 Column alignment | a column's head (word or icon) sits on its column's axis: right-aligned figures have a right-aligned head on the same right edge, and a centred icon head is centred on the figures' centre, within 1 px | Joe saw the skull head off its deaths column (AB HUD, 2026-12-16) |
| Page margin | content inside Book.SAFE: left page from x 96, right page to x 996 (the BGs tab's edges; cardstock thread, 2026-12-16) | text too close to the outer edge across the book |
| Page axis | centred things (titles, kickers, swells, emblems, maps, plates) centre on x 299 (left page) and 793 (right), the centres of Book.SAFE. The etched frame (border line and spine vines) is drawn centred on the same axes, so what Joe's eye reads as the centre and where content sits agree. No other centres (296, 801 are retired) | Joe saw the Campaigns map off-centre at both 292 and 299 (2026-12-16 22:15 to 22:22Z) |

Steps between things, so pages agree: 4 (a label to its own figure), 8 (inside a group, card gap), 12 (a caption or note to the box it explains), 16 (a heading after a box, footer pieces), 22+ (between sections). Use these; don't invent 5s and 7s.

How to keep them:
- Lay out from fixed slots, never by nudging to the font in the render: Friz is wider in game, so leave room for the longest wording at the game's width.
- When something doesn't fit, move it (a second line, the next slot), never shrink type.
- A new page or mockup isn't done until the check passes. A known violation goes on the test's PENDING list with the page that owns it, and the list only shrinks.

## 4. Colour

All 0–255. Code: `Book.*` in `Book.lua`, `BG.*` in `ChronBattle.lua`.

| Token | RGB | Use |
|---|---|---|
| `INK` | 46, 28, 10 | Body text, names of things, figures by default |
| `FADED` | 77, 56, 31 | Kickers, column heads, secondary lines, hairlines (at 0.3) |
| `FADED2` | 62, 44, 24 | Italics and small print (darker so thin italic doesn't wash out) |
| `COUNT` | 64, 44, 20 | The footer's "page N of M" |
| `RUBRIC` | 122, 31, 15 | Headings, a win, a rate at or above yours, the ">" on a card, hover |
| `SHADOW` | 70, 12, 6 | The 1 px shadow under Morpheus headings |
| `GILT` / `GILT_EDGE` | 176, 128, 52 / 70, 40, 8 | Rare laurels, a card's top-left lip, special bands |
| `BG.DIM` | 150, 128, 96 | Something still to come, or not yet earned |
| `BG.BAND` | 150, 34, 16 at 0.08 | Banded rows |
| `BG.PICK` | 150, 34, 16 at 0.18 | The chosen row |
| `BG.TRACK` | 77, 56, 31 at 0.16 | A bar's empty track |
| `BG.LINE` | 77, 56, 31 at 0.28 | A sheet's row rules |
| `BG.REP` | 70, 110, 60 | Reputation (standing) only |
| `LG.DEATH` | 70, 46, 22 | Deaths' bars and figures |
| Class ink | `Book.CLASS_INK` | Every name and class word in its class's ink, fitted to the paper, no shadow (1c) |

Rules:
- **Rubric means something.** A heading, a good result, or "this responds to you". Never as decoration on a plain row.
- **Never cream or white** for a face, highlight or fill. A card is the paper's own pixels toned darker (MOD) and warmed (ADD), not a paler colour pasted on.
- Faction blue and red appear only on crests, on the map's scores and in faction names.

## 5. Type

Faces: Friz (`friz`), Morpheus (`morph`), EB Garamond Italic (`gari`), EB Garamond Bold (`garb`, faux-bold). No Arial in the book. One font and one shadow per string; mixed styles are one string per run.

| Role | Face, px, colour | Example |
|---|---|---|
| Page title | Morpheus small caps 25, rubric, 1 px shadow, ornament below | THE RECORD |
| Kicker over a title | Friz caps 11, FADED, tracked 1.0 | 14 MATCHES · WON 10 |
| Sub-heading | Morpheus small caps 16, rubric, hairline to the column's edge | OLD ACQUAINTANCES |
| Box head / column head | Friz caps 10, FADED, tracked 1.0 | WON WITH, DATE, RESULT |
| Card name | Friz 16 bold, INK (rubric on hover). A contents/index entry's name is rubric always (Joe, 2026-12-16) | Arathi Basin |
| Row label on a sheet | Friz 13, INK (bold for a row's name) | Later in a sitting |
| Reading row / prose | Friz 17, INK (Campaigns prose 16/20) | Kill-death ratio |
| Secondary line | EB Garamond Italic 13–15, FADED | coming in a later update |
| Figure | EB Garamond Bold 15–18 (row) or 36+ (hero), INK or RUBRIC | 71%, 26m |
| Small print | Friz 12, FADED | The Defilers · Neutral |
| Footer count | EB Garamond Italic 17, COUNT | page 1 of 2 |

- Separators inside a line: " · " (middle dot with spaces).
- Dates: "Nov 23" in rows, "Tuesday, December 15" in headings and records.
- Empty states are one faded italic sentence saying what will appear and when ("Enemies you meet in three matches are written here."). Never "No data".
- Measure with the game's font widths (`--fonts game`) and the longest wording any view can show. Friz in game is about 12% wider than the stand-in.

## 6. Surfaces

There are three, and each has one job.

**Printed into the page.** Headings, sub-headings, prose, reading rows with dot leaders, emblems (skull, blades, horn, banner) as faint watermarks, and the flat printed frame (`Book.Frame`). The printed frame is now only for **something still to come** (a faint card that opens nothing).

**Card** (`Book.Raised(parent, "card")`, was `BG.Raised`): full card stock. For anything you can **click to go somewhere**: a battleground, a Ledger spread on Contents, a campaign. Its parts: the page's own parchment, toned by MOD (226, 206, 178) and warmed by ADD (34, 18, 0) at 0.4; a dark edge (77, 46, 18) at 0.85; a gilt lip on the top and left (0.7); a darker low edge on the bottom and right; the sheet shadow (`Art/book/sheet-shadow.tga`) offset (2, 3).

Card layout, left to right: a **well** (FADED at 0.1) holding a picture or the card's lead figure; the bold name; one faded italic line; small print at the foot; a rubric ">" at the right when it opens.

**Sheet** (`Book.Raised(parent, "sheet")`, `BG.RaisedSheet`): the same stock at half strength (sheetStock 0.5, warmth 0.4). *Superseded outside the BGs tab (Joe approved 2026-12-16, release-3.9 commit 0d5b7bb): every Chronicle table sits on `Book.Raised` with `Book.RAISED` = the page's own colour, the printed double rule kept, the grain sampled 40 px higher, a soft top sheen of 0.06, the shadow clipped to `Book.SAFE`. The BGs tab keeps its toned look (`BG.RAISED`) until 3.9.1.* For **boxes and tables**: a list, a "won with" box, the matches, an "at a glance" box. Head line in Friz caps inside its top edge; rows banded (`BG.BAND`) and ruled (`BG.LINE`); a crimson scroll bar when it scrolls; rows fade at the sheet's edges. A sheet doesn't lift on hover; its rows respond instead.

Don't nest cards in cards or sheets in sheets. Don't put a card around a heading or a lone figure, or a sheet that only wraps a few numbers (Joe, 2026-12-16: card stock that "just surrounds the numbers looks kind of odd").

A card that stands for a place in the book (an index entry, a battleground) carries **representative art or a picture** in its well, not just a figure.

### 6c. Tabs never free-float (Joe, 2026-12-16)
- A tab is always attached to something. The book's navigation tabs hang off the book's edge. A tab inside the book hangs deliberately off the edge of the table or card it switches, and follows the contact rule in 6a.
- A choice standing on its own in the page, such as text size in Settings, is a button or a set of buttons, never a row of tabs. Joe: "Tabs don't free float. That's what a button's for."
- Test: if you can't say which edge the tab hangs from, it's a button.
- Choice buttons (Joe, 2026-12-16): the chosen option is the plain lit game button with its gold label. The others wear the game's own greyed button art (UI-Panel-Button-Disabled, as on the LFG window's "Back") with the grey label (128,128,128). They stay clickable, and hover restores the red art and gold label. A disabled row also greys its row label.

### 6g. Tabbed tables (Joe, 2026-12-16, from the Arathi Tally; reuse everywhere)
- When one table or chart area has several views (Basin, Bases, Wins...), the views are tabs hung from the **bottom edge** of that table's card, sticking out below it like bookmark tabs. They are not a row of buttons above it, and not a list of clickable rows beside it.
- The tabs tuck behind the card's edge and take its shadow (6a). The chosen tab is lit and joined to the card. The others are dimmer and sit slightly lower.
- The labels are one or two short words in Friz, with 8 px clear each side (S7). Keep a tab row to about 5 tabs. Past that, the content needs a different layout.
- Switching a tab changes the whole spread when both pages belong to that view, as on the Tally.
- The unchosen tabs lean red, like the book's cover tabs, to keep the illusion that they belong to the book (Joe, 23:54Z). The row starts 16 px in from the card's left edge.
- They look like the Chronicle's own chapter tabs (same gold rim and faces) scaled to the table, never a separate brown style, and they tuck into the card's edge per 6a (Joe, 23:30Z).
- The reference is the BG pages round 5 Tally (/mnt/project-files/bg-pages/). Dungeons and any later stats page reuse that component. Don't redraw it.

### 6i. One cardstock, everywhere (Joe, 2026-12-16 23:30Z)
- Every table, sheet and panel on a page is the same raised sheet with the printed double rule (Book.Sheet on Book.Raised). There's no plainer variant beside a fancier one. Joe saw the border flair on some cards and not on others on the same spread, and called it inconsistent.
- Charts, maps, map keys and legends too (Joe approved 2026-12-17 03:13Z): they sit on `Book.Plate`, the raised sheet with the double rule. `:Around` wraps the content with 12 px clear, symmetric on the axis. `:Column` spans the frame's width. A page never places a plate by hand. Full-page reading lists with bars (Classes) stay printed rows (art director).
- Boxes on a page centre on the etched frame's axis: x 299 on the left page (96..502) and 793 on the right (594..992). The art director measures this on every review.

### 6l. Charts and the etching (Joe, 2026-12-17 03:11Z: "is this a chart rule?")
- Every chart, map or strip sits on a Book.Plate (6i), which covers the etching.
- Backstop in Etch.lua: any chart drawn on paper counts as content. The ground calms behind it as it does behind writing, and the page fleuron is never placed under or within 12 px of a chart. A fleuron never covers more than about a third of a page's open area. If there isn't room, it's left out.

### 6j. Faction dress (Joe, 2026-12-16 23:38-23:57Z)
- On one-side pages, the title ornament takes a side's hand. A grudge page takes the foe's side. The Campaigns Reckoning takes the reader's own side, because it's their tally (Joe, 03:18Z: "it's my reckoning and I'm Horde"). Alliance blue never appears there for a Horde reader, and Horde red never does for an Alliance reader. Alliance: lancet tracery, fleurs and lozenges, the drawn element **all in Alliance blue**, with no red, around a small pennant with a crown. Horde: a laced strip with tusk terminals, in Horde red, around a pennant with rising tusks. The heading text stays rubric. Pages about both sides keep the house ornament.
- Final inks (Joe approved 00:03Z, Alliance a little darker): Alliance strip line 30,52,116, light 88,112,170, deep 18,30,74. Tab dye: Alliance 0.08/0.29/0.70, Horde 0.50/0.05/0.05, both at 0.7 chosen and 0.45 unchosen. On a tight band (the Reckoning) the strip drops the pennant for a centre lozenge. Files are in stylist/faction-final/.
- Side tabs carry no badge or pennant (too noisy). They take the side's colour like the game's own Battleground faction tabs, pitched halfway between that look and the Chronicle tab look, so they still belong to the book.
- Voice: the scribe takes the reader's side ("Owed blood since...", "Alliance put to the axe"). A campaign won in blood ends with the side's war-cry in rubric small caps in place of the end-mark. Never on BG pages.
- The client's real PvP crests stay where the game shows them. Our marks go only where it shows none.
- A picture on a page grows to fill the open space down to the prose or footer, keeping the 12 px gap (Joe, 23:57Z, Campaigns map).

### 6k. Gold-leaf titles (Joe, 2026-12-17 00:16-00:19Z)
- Only chapter openers get gold: each tab's first-spread title, a campaign's opening title and a one-side page's name. Every other heading stays plain rubric.
- The title's first letter is an illuminated initial: gilt leaf on a small square of tinted ground with fine penwork and a gilt fillet. The ground is rubric, or the side's colour on a one-side page (Alliance blue, Horde red). The Campaigns prose drop cap takes the same initial.
- The rest of the title stays rubric small caps (Joe wants the red kept) with a thin gilt-leaf edge. The initial is the one strong gold moment. Gold alone on warm paper was too low-contrast, and a full gold title was too busy at game size. Concepts are in stylist/gilt-concepts/.

### 6h. Clickable things must look clickable (Joe, 2026-12-16: BGs index, Dungeons index)
- Joe couldn't tell that an index list was clickable, twice. Anything you can click is a raised card or a game button, never plain text rows on paper or a flat sheet row.
- Each clickable index entry is its own raised card (or a raised row inside a sheet) with a red name and a ">" chevron at its right end. On hover it lifts 4 px with the gilt border (the Ledger contents behaviour), and the chosen entry stays lit.
- Read-only lists stay flat. If a list is flat, nothing in it is clickable.

### 6d. Buttons stay inside the etched margin (Joe, 2026-12-16)
- The page has an etched margin line just inside its border. Footer buttons, and anything else on the page, keep inside it and never cross it. "Inscribe a name..." on Grudges crosses it today, and so do others across the Chronicle (evidence/grudges-button-margin.png).
- Fix is owed, but **not before the stylist's page-sketching rework lands**, since that rework may move the line. Then measure the line's x on each page edge and line the footer buttons up to Book.SAFE so they sit inside it.

### 6e. Hand-tinted emblems (art director, 2026-12-16, after Joe asked for colour on dungeon emblems)
- Page ornament and backdrop stay tone-on-tone print. Emblems that name a thing (a dungeon, a laurel, a class) may be hand-tinted like a coloured engraving: the printed line stays dark sepia, with at most 2 to 3 muted washes under it, picked from rubric red, verdigris (0.36,0.52,0.44), ochre (0.72,0.55,0.25), slate (0.36,0.40,0.48) and ember (0.78,0.40,0.18). No saturated fills, no gradients, no white highlights. The paper shows through.
- Every emblem is thematic to its subject (Blackrock Depths shows Blackrock Mountain).
- Small emblems (row size, about 20 px) are a bold silhouette with one wash. Detail is for card and page size.

### 6f. Page art and stats pages (Joe, 2026-12-16 evening)
- **Centre on what the eye reads.** People read a page's centre from the etched frame, so the etching and the content share one axis (299 / 793, section 3a).
- **Text never sits on sketching.** Every block of writing gets clear paper behind it; the sketch fades out round it.
- **Background art runs on behind buttons.** It never stops short of a control; the button sits on top of it.
- **Corners and margins get the strongest etch.** In any group of marks (an emblem's rays, a cluster of ornaments) only one is strong; the rest are quieter.
- **Stats pages:** the left page is the overview and the picker; the right page is the full breakdown of the pick. Prefer overall stats and charts to last-run lists or bare tables. Pick stats that stay interesting as numbers grow, and show big counts as percentages where that reads better. Each place gets its own flavour stats. Lists show every entry, including ones not done yet (faded).
- **Mocks fill every section with sample data.** No empty sections in a mock unless the mock is of the empty state.

### 6a. Contact: where one surface meets another (Joe, 2026-12-16)
Anything that meets another surface, whether a tab under the cover, a card on the page or a plate in a frame, tucks behind the overlapping edge and takes its shadow. It never butts flat against that edge in full light, because a flat join reads as "pasted on" (Joe: the bottom tabs' contact "looks artificial").
- The overlapping edge is drawn over the piece. The piece starts about 3 px behind it, and is drawn that much taller so its foot and label don't move.
- A shadow falls from the edge across the piece's full width, face as well as rim: dark ink (10,3,0) at about 85% on dark faces and 55% on paper faces, gone about 7 px from the edge. Mark it bsoft.
- Check it at 1:1, before and after. If you can't see the change at true size, it isn't done.
- This applies to every tab (the chapter tabs, the tabs under the book, and the small tabs hung from a rule) and to any new piece that meets an edge.

### 6b. Overlays are not the book (Joe, 2026-12-16)
"The Chronicle can look like that because when I open the book, I'm reading a book. But this is supposed to be an overlay." Anything shown in the game world while you play (the war table HUD, the grudge offer, a battleground HUD) is glanced at, not read:
- Follow the existing Warpath HUD (Hud.lua): the client's tooltip backdrop (UI-Tooltip-Background and border), a near-black face (0.05, 0.03, 0.02) mostly see-through, a thin gold edge (1, 0.82, 0), the game's own fonts (GameFontNormal / HighlightSmall) and grey (0.63) for secondary text.
- No parchment, cardstock, printed plates, Morpheus heads or ornaments on an overlay. Book styling is only for the Chronicle.
- Glanceable: the one number that matters is big, and the rest is small and grey. Faction colour carries the state. Lean towards less: nothing that competes with playing.
- Small by default, movable, remembers its place, and stays clear of the game's frames.
- **In battlegrounds, content is only for actively playing** (Joe: "useful information to people actively playing it, not cool, fun, quirky stats like we have in the book"). On an overlay: what to do next (score pace, bases, cap timers, who is where). Alerts that change what you do now, like a grudge in the match, are welcome. Personal tallies, history, lifetime records and "you've spent 3m here" belong in the book, which you open, read and close.
- That rule is for battleground overlays, which sit over competitive instanced play. The overworld HUD (war table) may keep a few fun stats such as kills, streak and miles marched (Joe, 2026-12-16).
- An optional stats block is allowed on a battleground overlay if it is off by default, closable, and only shows figures readable mid-match (Joe asked for one, 2026-12-16, AB HUD round 8).
- **Build overlays from modular blocks** (Joe, 2026-12-16). Keep the main panel small. Extra information, like the overworld grudge pop-up, comes in as a small window attached to the panel's edge, in the same tooltip style. It appears when needed and goes away after. Don't grow the main panel for occasional content.

## 7. Components

- **Page heading** (`BG.Head`): kicker above, title, ornament, optional faction crest left of the title.
- **Sub-heading** (`LG.Sub`): starts a section inside a column; the hairline runs to the column edge.
- **Label and figure pairs:** Friz caps label then a Garb figure, in a row of 2–4 (FASTEST 26m · AVERAGE 26m). Use for a short set read across.
- **Leader rows:** label, dotted leader, figure right-aligned. Use for a column of single figures read down (the Tally, the Reckoning). Empty figure: faded italic "none".
- **Hero figures:** big Garb figure with a Friz caps label under it, up to three across between thin rules (the Tally's 34 / 34 / 6). One row a spread, at most.
- **Bars:** a track (`BG.TRACK`) inside a faded edge, filled in rubric (deaths `LG.DEATH`, standing `BG.REP`). A tick in INK marks a reference, such as your own rate.
- **Medallions (laurels):** common printed in ink, uncommon struck in rubric, rare gilt in a ring of leaves; not yet earned is a faint broken ring with a progress arc. "×N" beside it past one.
- **Class and faction icons:** the client's own. Class icons sit on a small tile. **Never a grey placeholder square** in anything shown to Joe: where no one class fits (a mixed or unknown set), use a real stand-in such as several classes' icons or an emblem (Joe, 2026-12-16).
- **Buttons:** the game's red button for actions (Share, Inscribe a name, Forgive, Restore defaults).
- **View tabs** (`Foot:Switch`, `Book.HangTab`; Joe's pick "A", 2026-12-16, for ALL switches): the chapter tabs' own art turned over. Under the book for "whose data" (Ledger: you, All characters | Guild, Allies, All; BGs; Campaigns; Grudges), at 70% of the chapter tabs (Friz 12), tabs of a group one width, 8 px apart (at scale); a row of two groups sits close to the middle with the gap between the groups centred on the spine, a single group is centred on the spine; all hang from the cover's lip and the chosen tab stands ~6 px proud, ink bold label; the others red with a gold label, lit on hover, greyed when they don't apply. On a page (My Lands' continents, Settings' choices, the Arathi lens), the same tabs scaled down, hung from a printed FADED rule, the chosen one joined to the rule. A label keeps 10 px clear of the tab's rim. Greyed labels (120,106,82). Renders: /mnt/project-files/switches/split/.
- **Lens / choices** (`ns.Plaque`): now small view tabs hung from a rule (see View tabs); the tan pressed plaques are gone (3.9.0).
- **Footer:** left arrow and the destination's name, the switch in the middle, "page N of M" italic, right arrow and the next destination.
- **Scroll bar:** crimson thumb (146, 24, 14), lit (206, 72, 48), edged (46, 6, 4), on a red-tinted cord.

## 8. States

| State | Look |
|---|---|
| Card hover | It lifts clearly, like it's being magnified: shadow offset (4, 6) at least (Joe wants it stronger than the BGs tab's first version), a slight highlight on the border, and the name turns rubric. |
| Row hover (in a list you can choose from) | A faint band |
| Chosen row | Stronger band (`BG.PICK`). Where the choice fills the facing page, a marker at the row's left edge too (see 9.4) |
| Still to come | Printed frame, every colour `BG.DIM`, picture at 0.55, "coming in a later update", no ">", no click |
| Not yet earned | Faint broken ring or faded italic, `BG.DIM` |
| Empty | One faded italic sentence |
| Disabled control | The game's disabled art, grey label |
| Tooltip | Only for something that needs explaining (a laurel's rule, a foe). Never a list of figures already on the page |

## 9. Where older pages differ: settled by the art director (2026-12-17)

Joe handed these to the style guide's owner (00:23Z). Each is settled from his decisions since. `differences.png` shows the old state.

1. **Kicker:** above the title everywhere, with no rubric rules (as BGs, Campaigns, the Ledger contents, Dungeons). The lines under a grudge's name (class, "Owed blood since...") are a subtitle, not a kicker, and stay below.
2. **Row text size:** two sizes on purpose. Friz 13 for rows inside a sheet or card. Friz 17 for reading rows printed on the page with dot leaders. Never a third size.
3. **Bars:** always on a track, like the Record's Need/Greed bars, which Joe asked every bar to match (00:13Z). A tick only when there's something to compare to (your average, 50%). The Ledger's Classes bars gain the track.
4. **The chosen row:** the band everywhere. The red ribbon marks it only where the chosen row fills the facing page (Grudges, My Lands). One marker kind, never a pointer.
5. **Figure inks:** ink by default. Good or won is BG.GOOD green {34,80,26}, and bad or lost is rubric (Joe, 23:25Z and 00:07Z). A record or best is bold ink, not coloured. Rubric otherwise stays for headings, names of things you can open, and the drawn ornament.

**Drift in older docs** (fixed when this file lands, no decision needed): `chronicle.md` gives gilt as (214, 168, 82) and body as Friz 18 on 22; the code (and this file) use (176, 128, 52) and Friz 17.

## 10. The world map

The map has its own language, over Blizzard's yellow-gold parchment map art. The book's rules don't apply there; these do:

- **Marks are anchored to the ground and only fade.** Nothing moves, crawls or jumps when time passes or the map redraws.
- **Brightness from saturation.** Roads go silver → warm silver → pale gold → gold with use (`Map.lua`). No white or cream glow.
- Today's trail: crimson dashes on a dark casing. Flights: royal blue dashes with a dark casing. Zone scores: blue winning, yellow close, red losing.
- Faction colours (`Warpath.lua`): Horde (1.00, 0.16, 0.10), Alliance (0.25, 0.55, 1.00), Neutral gold.
- Don't clutter, above all in neutral towns. Hide, never erase.
- Judge map colours over a real in-game screenshot (`render.py --backdrop`), never the olive stand-in.
- The replay plays inside the game's map window and should look built into it. This draft doesn't cover the replay's own art yet.

### 10a. Printed maps: My Travels and the Atlas (Joe approved, 2026-12-16)
- Roads are fine sepia ink that gets darker with use. Never metal (silver or gold roads read as ugly).
- Dungeons are a printed portcullis in the print's ink.
- The chosen land gets a rubric ring with a lozenge.
- Names cut through the road ink by knocking the ink out. Never a paper gap, halo or haze behind a name (Joe 19:05Z and 19:48Z, Dec 17). This replaces the older 5 px paper gap and the 18:48Z "label halos stay" note.
- Hover tips follow the Wilds killer-tip style: detail behind a figure, never the page's headline figures.
- The Atlas map mode follows the same style.

- **Map marks (3.10, Joe approved A2 at 03:34Z Dec 18):** every mark is a ringed seal with the client glyph inside it. The seal's shape and rim say whose mark it is: a round seal is yours, a square is a guildmate's and a shield is an ally's. The shield ends in a clear V, so it reads apart from the square at 1:1. The enemy crest stays bare, with no seal under it. Seals nudge apart and never overlap. The gold roads, the skull, the battle haze, the blue flight dash, the red trail and the lingering ring stay. The corpse run stays today's ice-blue dashes.

## 11. Words on the page

- Titles and labels use the player's words, never our design vocabulary. "Spreads", "cards", "sheets", "kit" stay in docs and code (Joe, 2026-12-16: "The Spreads" is design language).
- Playing a campaign on the map is **"Replay"**, never "Watch" (Joe, 2026-12-16).
- **The scribe's voice** (Joe, 2026-12-17 04:06Z, picked concept "B with C's side words"; stylist/voice-concepts/): the book's words read as a measured scribe of the reader's side writing the record. Plain words, one simple image per line at most ("blade wakes", "still owed", "at your side"), numbers in words. Side-specific wording (Horde war-band, Alliance dispatch) goes only where 6j already takes a side (Reckoning, grudges), through Book.Voice. Never judge what the book can't know ("an unseen blade", not "a coward"). Empty states say what will appear and when. A line never grows past its box.
- A left page beside a contents or index page should make sense next to it; don't pair unrelated stats with navigation just to fill the page.

## 12. How a new look gets made

1. Start from this file and the kit. Change as little as possible from what Joe already approved.
2. Mock it with the baseline workflow (12a), at in-game size, before building. Joe approves a mockup before any UI design is built.
3. Show a small difference from the approved look, not a redesign. Every control and figure stays unless Joe agrees to drop it.
4. Mark your own calls "Claude's call" in the decision log.
5. A new rule Joe sets goes into this file in the same turn (Joe, 2026-12-16: keep this guide updated as he gives guidance on looks). Log it below.

## 12a. Mockup workflow (Joe, 2026-12-16: "we need a proper rendering mock-up sort of like workflow and rule set")

Mocks kept being rendered from old designs: approved changes sat as unlanded patches in other threads, and each thread rendered from its own stale copy. These rules stop that.

1. **One baseline.** Every mock renders from the design baseline: `/mnt/project-files/baseline/current/` (README there), which is release-3.9 plus every patch Joe has approved. The release thread stamps it on Joe's PC (`tools\out\baseline\`, BASELINE.md) after each landing, and the art director mirrors it here. Never render from your own repo copy, an old staging, or a previous mock.
2. **One tool.** Render with `python3 /mnt/project-files/baseline/mock.py --tab <tab> [--run <lua>] --patch <your.diff> --out <png>`. It applies your patch to a fresh copy of the baseline, renders at in-game size on Joe's sample data, runs the spacing check, and stamps the baseline version under the picture. It measures text with the PC's stand-in fonts at the game's widths; a mock measured in EB Garamond doesn't count, because EB Garamond is narrower and hides overflows (cardstock fix2 passed in the cloud and failed 11 tests on the PC). A mock without a stamp, or with an old stamp, doesn't go to Joe.
3. **Real components only.** Your change is a patch of real Lua against the baseline, built from the kit in section 7: Book.Raised cards, Book.Sheet tables, BG.Head headings, LG.Sub section heads, bookmark tabs (not the old segmented switch), and the printed emblems. Don't paint stand-ins in Pillow for anything the book already has. Pillow is only for new art assets (a new emblem or texture), and those get packed into the book's textures and used from Lua like the rest.
4. **New pages copy the newest approved page of the same kind.** A browsable record (runs, matches) copies the BGs tab. A stats spread copies the Ledger. A list with a detail page copies Grudges.
5. **Checks before Joe.** The spacing check must be clean (mock.py refuses otherwise). Then send the PNG paths to the art director thread for review. It replies "approved" or with fixes, and only an approved mock goes to Joe.
6. **When the stamp changes, re-render** anything still waiting on Joe before he sees it.
7. **Once Joe approves, land it quickly** (hand it to the release thread), so the baseline always shows what Joe approved.

## 13. Joe's guidance log

- 2026-12-16 (Ledger contents mock): stronger hover, like magnification, with a slight border highlight; red entry names on the contents page; representative art or pictures on each contents card; card stock that only wraps numbers looks odd; question whether a stats page belongs beside a table of contents; no design jargon in titles ("The Spreads"); no grey square class icons.
  - Proposed for the hover, awaiting Joe's approval (Ledger contents mocks round3/round4): the card grows 4 px on each side, its shadow drops further, and a 2 px gilt border (176, 120, 24) appears; it would go into `Book.Raised:Lift`. The Classes card's art is a new printed quartered-shield emblem.
- 2026-12-16 (cardstock): the sheet weight is too dark and reddish (Grudges' Encounters table). Joe wants the card-stock feel without the colour change; he liked the old printed frame's colour. Proposed, awaiting Joe: sheets set sheetStock = 0 and sheetWarmth = 0, so the face is the page's own colour and the sheet keeps only its shadow, edge and lip. Cards are unchanged. Renders: /mnt/project-files/cardstock/grudges-colour-options.png, cardstock/v2/.
- 2026-12-16 (cardstock, later): the Battlegrounds tab keeps its approved toned cards and sheets (`BG.RAISED`) until 3.9.1; card stock reaches it then, because the tab is still being built. For the rest of the Chronicle the page-coloured stock is the better colour, but Joe wants a slightly different texture from the page under it, and the old printed borders' flair ("royalness") back. Proposed, v3, awaiting Joe: the page's own colour with its grain flipped, the printed double rule with corner lozenges kept on the card, then shadow, dark edge and gilt lip. Renders: /mnt/project-files/cardstock/v3/.
- 2026-12-16 (campaign sharing): "Replay", not "Watch". For a growing collection (shared campaigns), one big card per item felt too heavy; Joe wants a list grouped by where each item came from, like a folder hierarchy. Proposed, awaiting Joe: a Grudges-style folding list on the left (Received > sender > campaigns, Sent > recipient > campaigns) with the chosen item on the right. Render: /mnt/project-files/campaign-sharing/round2/1-shared.png.
- 2026-12-16: cardstock v3 approved and committed (0d5b7bb), as described in section 6. Ledger contents approved: layout B, hover = card grows 4 px plus a gilt border, red names, a printed emblem or map in each well.
- 2026-12-16: the five decisions in section 9 are paused; this draft is the reference meanwhile.
- 2026-12-16 (replay map): no pixelated, blown-up map art while the replay zooms; a zone's map must blend into the overworld with a soft edge, never a hard rectangle; the in-flight icon must not share the replay arrow's gold (made flight-trail blue, body #8fb4ff, deep #4a78e0).
- 2026-12-16 (switches): Joe finds the segmented switch (`Foot:Switch`, used on the Ledger, BGs, Campaigns, Grudges and My Lands) "jank" and has never liked it; he wants something that looks like it belongs in WoW. Mocked, awaiting his pick: (A) bookmark tabs hanging under the book, in the top tabs' art, one row for all five Ledger views; (B) the choice printed on the page, chosen word in rubric with the heading's diamond; (C) one game red button with a drop-down menu. Renders: /mnt/project-files/switches/.
- 2026-12-16 (spacing): Joe wants a spacing ruleset so crowding stops recurring, with existing problems fixed, and the rules enforced on all visual work including mockups ("I thought we were going to work on a way to enforce some rules to prevent that"). Section 3a; checked by tools/harness/test_spacing.py (book renders) and `--layout` (mockups).
- 2026-12-16 (art direction): no public-domain engravings; they look out of place. Art stays in the book's own printed tone-on-tone style, just higher quality. The page backdrop (faint arcane print) should be much richer. Round 3 proposes a large faint arcane seal behind each page; ornaments on the border band stay tiny because text runs over it.
- 2026-12-16 (switches, decided): Joe chose A (bookmark tabs) "with corrected spacing on the text" (the chosen tab's label sat low and tight), and it applies to ALL switches, the Settings choices and My Lands included. Built: see section 7, View tabs.
- 2026-12-16 (workflow): mocks kept coming from stale designs. Every mock now renders from the stamped design baseline with mock.py and goes through the art director before Joe (section 12a). The art director reviews all threads' mocks and is picky.
- 2026-12-16 (philosophy): Joe asked for the reasons behind his calls to be recorded. See section 1a.
- 2026-12-16 (maps): Joe approved My Travels round 3 (/mnt/project-files/roads-atlas/round3/). See section 10a.
- 2026-12-16 (stylist, page backdrop): one big seal engraved behind the page is not what Joe wants. If we use patterns, they should be **smaller repeating patterns**. His references show richly dressed pages: borders and columns built from a small repeated motif (skulls, rose vines, knotwork), ornate corner pieces, headpieces over titles, a banner or tailpiece at the foot, and small sigils scattered in the margins. Also: **bring bigger changes per round** (several elements at once), not one element at a time with back-and-forth.
- 2026-12-16 (Joe, 09:02-09:05Z): pages should feel like an artist was told "fill in the pages": more complexity, more of the space used. Pages may differ, but the centre (spine columns) stays the same. Ornament must be rule-based, grown from each page's layout, never hand-placed per page, so pages can be edited later without breaking it.
- 2026-12-16 (Joe, 17:15Z): page sketching lives ON the page, under everything raised (cards, sheets, buttons) and under text; it must never show on top of them. Model it on the existing top-left corner piece: corners and foot get light sketching; a footer pattern may run under the footer buttons. "Empty" means real bare paper: a small gap (e.g. above Grudges' Encounters header) gets nothing; pieces should read as sketches on the page, not stamps.
- 2026-12-16 (tabs under the book): Joe wanted them smaller than the chapter tabs, so they're at 70% (Friz 12). Widths are even within each group, the rows are centred on the spine, the chosen tab stands about 6 px proud, and greyed labels use (120,106,82). Art director's rule: Friz 12 is the smallest label size in the book.
- 2026-12-16 (Joe, 18:37-18:46Z): the spine should split the Ledger's tab groups: keep both groups close to the middle, with the gap between them centred exactly on the spine.
- 2026-12-16 (Joe, 18:43Z): the fill-r3 direction (corners, footer scroll, page sketch only on bare paper) is "much better". The diaper/rune grid was too perfectly grid-like and distracting under text: the page ground should be loose, flowing, "tribal-like" scrollwork in the corner pieces' hand, with no visible lattice, faint under text.
- 2026-12-16 (contact): the bottom tabs' join with the cover looked artificial. Joe approved the tuck-and-shadow fix and asked for it on all tabs. It's now a general rule, section 6a.
- 2026-12-16 (Joe, 19:07Z): page sketching has an intensity field: strongest in the heart of big open paper (cap about the top-left corner piece's strength), fading toward content, rising again toward the outer page edges. Maps and pictures stay clean on top (no sketching shows through them).
- 2026-12-16 (Joe, 19:25-19:27Z): along long linear strips (top, foot, outer sides) the sketching should be a continuous extension of the existing corner art, not scattered marks. A page emblem in a big open area should be integrated: the surrounding scrollwork emanates from it, and it can be a stronger imprint. The most intense sketching can take a subtle engraved (cut-into-the-page) look, only in those spots, not everywhere.
- 2026-12-16 (Joe, 19:43Z, AB HUD): on-screen overlays (the war table HUD and its battleground mode) are NOT book pages. No parchment card stock, no book typography. They stay like the existing Warpath HUD: mostly transparent, dark and quiet, for a glance mid-fight ("when I open the book, I'm reading a book. But this is supposed to be an overlay"). The book's look is for the Chronicle only.
- 2026-12-16 (overlays): Joe rejected a parchment-styled AB HUD ("total wrong design direction"). Overlays follow the Warpath HUD's transparent tooltip style, and book styling is only for the Chronicle. See section 6b. (The art director had approved that mock, which was a miss.)

- 2026-12-16 (overlays): overlay content is only for actively playing. Fun stats and history go in the book. A grudge-in-match alert is welcome. See section 6b.
- 2026-12-16 (overlays): the play-only rule applies to battleground overlays only. The overworld war table can keep a few fun stats. See section 6b.
- 2026-12-16 (overlays): Joe likes modular blocks that attach to the HUD, like the grudge pop-up. See section 6b.
- 2026-12-16 (Joe, 19:51-19:54Z, AB HUD): overlays use plain rows, not a picture of the map; countdowns are bars; overlay panels are resizable and have a quick opacity control; extra info attaches as modular blocks of the same backdrop (like the overworld grudge offer). Art director: only a changing item gets a bar, quiet states are coloured text; no instruction text left on screen (put it in tooltips).
- 2026-12-16 (tabs): Joe found tabs floating mid-page in Settings (text size and others). Tabs never free-float. They attach to the book, or deliberately to a table or card. A free-standing choice is a button. Section 6c. (Bookmark tabs were applied to "all switches", Settings included, and the art director approved it without catching this. A miss.)
- 2026-12-16 (margins): Joe noticed footer buttons crossing the etched margin line ("Inscribe a name..." on Grudges, and elsewhere). Rule: buttons stay inside it. No change until the page-sketching rework lands. Section 6d.
- 2026-12-16 (Joe, 20:08Z): edge scrolls run corner to corner without gaps (fade near text, never break). Long linear chains need hand-made variation (no visible repeats). Sketching fades well before borderless pictures like the map. Engraving: slightly stronger, applied a bit more liberally.
- 2026-12-16 (overlays): Joe asked for an optional, closable, off-by-default match stats block on the AB HUD. Allowed as an exception to the play-only rule. Section 6b.
- 2026-12-16 (Joe, 19:58Z, BGs tab after his first Arathi win): (1) Words are never in the pale "to come" tone (BG.DIM, 150,128,96): "why is it so light and gray? That doesn't make sense." A row still short of data, or a laurel still to earn, uses FADED (labels) or FADED2 italic (notes). DIM stays for art and frames only. (2) A record of past matches doesn't show your side's colour on map marks ("why are they all red by default?"). Use the neutral symbol printed in ink. (3) A map plate carries names and marks. Figures go in a table beside or under it, not scattered over the print ("the map just kind of looks noisy"; names "hard to read"). (4) The BGs tab follows the same spacing rules and check as the rest of the book. It is no longer kept separate. (5) Every record page with a replayable history gets a Replay button, as Campaigns has. Rendered: /mnt/project-files/bg-pages/round1/.
- 2026-12-16 (Joe, 20:16Z): edge sketching should emanate from the corner art like a tribal tree (a stem throwing wispy, branching, spiralling tendrils, as round the emblem), not a connecting squiggle. Cards and tables sit ON TOP of the page sketching: the sketching continues under them, it doesn't stop at their edge. Engraving: the stronger max is fine, but keep it to the most intense spots.
- 2026-12-16 (buttons): Joe wants unchosen choice buttons to look off and greyed, not the chosen one ringed. Section 6c.
- 2026-12-16 (buttons): Joe: "doesn't WoW literally have a greyed out button design already?" Unchosen choices use the client's disabled button art, not a home-made veil. Section 6c.
- 2026-12-16 (buttons, tables): Joe saw a button label touching the button's ends and a column's skull head off its numbers, both passed by the review and the check. New rules S7 (8 px label padding) and S8 (column heads on their column's axis) in section 3a. Spacing thread asked to add them to the check. The art director checks both at 1:1 on every review.
- 2026-12-16 (Joe, 20:58Z): page sketching is drawn as if the page were empty; cards, maps and buttons sit on top with a soft fade at their edges (they never weaken an edge run). A page's existing printed emblem (e.g. the Record's crossed swords) is the page sketch's source, never a second emblem beside it. The spine columns should feel less like rigid pillars and match the flowing page art (structure is fine, lozenge pillars are not).
- 2026-12-16 (emblems): Joe asked for coloured dungeon emblems and thematic ones (BRD = Blackrock Mountain). Decision: hand-tinted engraving style, section 6e.
- 2026-12-16 22:08Z (Joe, page sketching): writing printed straight on the page needs clear paper behind it, so each block of text gets a calm zone where the backdrop sketch fades out. A page's emblem sits centred in the biggest open space under the writing, never among it, and is left out when there's no room. Footer buttons sit on top of the footer scroll, which runs right up to them and on behind them, not stopping short. A picture on the page, like the Campaigns map, gets a light printed border. Joe likes the tinted dungeon emblems "a lot".

### Joe, 2026-12-16 22:03Z (BG pages round 4)
- Overall figures read as an aligned grid of tiles (caps label over a bold figure), never ragged label/figure pairs.
- A map on a page must convey data (a figure under each place), not only decorate.
- Navigation between stat views uses tabs hung from the table they switch (6c), not clickable index rows; an interactive list has to look interactive.
- Favour charts (bars, columns, strips) beside tables; visuals over table-only pages.
- People are named in full (Name-Realm), in their class's ink, with guild when known.
- Don't show toggles for content that isn't designed yet (e.g. other battlegrounds).
- 2026-12-16 22:22Z (Joe, centring): he reads a page's centre from the etched border and spine vine, so the etching was moved to centre on the content axes, 299 and 793, and stray centres were normalised. Section 3a. Map plate a bit bigger (392 x 196).
- 2026-12-16 22:22-22:31Z (Joe, page sketching): he reads a page's centre from the etched frame, so the etching is centred on the content axis (299 / 793). The Campaigns map is mounted on a cardstock plate, a little bigger. Every page corner, the spine side included, carries a strongly etched corner piece, and controls in a corner sit on top of it. Margin vines keep full strength beside text. Around a page emblem, one radiating mark is strong and the rest are fainter.
- 2026-12-16 22:35Z (Joe): page art and stats-page rules gathered in section 6f.

### Joe, 2026-12-16 22:44Z (BG pages round 5)
- Results carry meaning in ink: won/good in verdigris, lost/bad in rubric; a rate is good at 50% or above. Avoid pages that are "a lot of black".
- A best or record figure always says where and when it happened, and clicks through.
- Tabs that switch a table hang from its bottom edge ("sticking out of the bottom"), not its top.
- Per-match charts must make each match distinct and show time (one column per match, day ticks on the axis).
- Battleground pages should feel thematic: lore, faction colours and the place's own palette (Arathi: wheat, timber, iron, ore, leather).
- Map labels use plain words ("60% won when held"), not "X of N".
- 2026-12-16 22:58Z (Joe, via Dungeons r4): reuse the Arathi "tabbed table" with its tabs at the bottom (6g). Index lists must look clickable (6h).
- 2026-12-16 23:30Z (Joe, Dungeons): the left-page boxes looked off-centre to the etched frame (missed in review), the table tabs looked brown and flat-joined, and the cardstock flair was uneven. Rules: 6g tab look, 6i. Also, a page with no data says so plainly ("You haven't run X yet"); no filler lists.

### Joe 23:25Z (Battlegrounds pages, round 6)
- "Good" green is a true, darker green (BG.GOOD {34,80,26}; Joe 00:07Z "darker green still"), never turquoise or verdigris.
- Lists of people from both factions get Alliance | Horde tabs hung from the card (style 6c), not one mixed list.
- Each battleground has a theme ink used on its card name: Arathi Basin purple (Defilers), Warsong green, Alterac blue, Darkspear teal.
- No slash shorthand like "Bases 1/0": every figure gets its own label.
- 2026-12-16 23:54Z (Joe, Dungeons): unchosen table tabs redder, "play into the illusion" (6g).
- 2026-12-16 23:57Z (Joe, faction r3): Alliance dress is all blue, side tabs take the BG faction colours with no pennant, and the Campaigns map fills more of the page. Section 6j.
- 2026-12-17 00:07Z (Joe): the "won/good" ink is a dark true green, BG.GOOD {34,80,26}. Earlier greens read turquoise or too bright. Lost/bad stays rubric. A win rate is good at 50% or above.
- 2026-12-17 00:19Z (Joe, gold-leaf titles): A+B combo, with the red kept. Illuminated initial + rubric titles edged in gilt, chapter openers only. Section 6k.
- 2026-12-17 00:23Z: Joe gave the style guide's open questions to its owner. Section 9 is settled from his recorded decisions. Rubric on a figure now means lost/bad, and green means won/good.
- 2026-12-17 03:11Z (Joe): the page fleuron sat behind the AB Tally charts. Made a rule (6l): charts sit on plates, and the etching treats charts as content.
- 2026-12-17 03:18Z (Joe): the Reckoning's strip is in the reader's own side colour, not the foe's (6j).
- 2026-12-17 03:31Z (Joe, replay moments): dungeons read green and battlegrounds red. Dungeon moments sit on a green-enamel roundel, BG moments on a red-enamel war shield (shape and colour both differ). Item moments show the item's real in-game icon (GetItemIcon), never a generic one.
- 2026-12-17 03:40Z (Joe, corner fittings): corner flourishes are a HOVER effect only. The red-and-gilt fleurons appear on a hoverable card while the mouse is over it, alongside the 4 px lift and the gilt border. Nothing at rest, and never on sheets, plates, the Calendar or Grudges. Built into Book.Raised's lifted state.
- 2026-12-17 04:09Z (Joe): every string stays quick to understand for players new to Warcraft lore. Standing rule, section 1b.
- 2026-12-17 05:00Z (Joe): motion is reviewed as low-budget animations (a real-speed GIF + a 4x slow copy), not timings. Section 12a.
- 2026-12-17 05:46Z (Joe, installed beta): an off-centre page fleuron is fine, but the open side then needs a smaller, different, complementary rune so the space balances (asymmetric pair, never a mirror). Etching rule; evidence/beta-campaigns-0546.png.
- 2026-12-17 05:43Z (Joe, installed beta): a selection must be obvious at a glance, never a faint ring that reads like an earned rim. The picked item in a grid gets a rubric ring and a rubric name (the Tally picked-base language). On red wax seals the ring is gilt so it does not vanish (art director). Counts keep 4 px from the ring. First applied: Arathi Laurels grid (bg-pages/laurel-pick).
- 2026-12-17 05:57Z: faux bold (Book.Bold) offsets its twin by exactly 1 SCREEN px (Book.Px1), not 1 render px; a fractional offset shimmers in game.
- 2026-12-17 05:55Z (Joe, installed beta, Grudges right page): "Lethality is a druid, we know that, same with the text 'Druid'... This should kinda be a rule everywhere." Every name and class word is in class colour. Standing rule, section 1c (added by the class-colours stylist while the art director was away; AD to confirm).
- 2026-12-17 18:59Z (Joe, replay cinematics for 3.10): the map replay is a CINEMATIC FEATURE, "not just a log of the journey": keep and grow its fun movie moments (teleport iris, kill band, death greying), never trade them for quieter ones. Its words are WoW combat text: crit pops, bold game font with dark outline, popping at the spot where things happened, scrolling up like combat text. The end is a cinematic summary (the day re-drawn with its moments popping, totals slamming in), not a summary panel. The replay stays part of the game's own world map, never a separate window. The page-to-map open (printed plate grows into the live map) is wanted on that condition.
- 2026-12-17 18:48Z (Joe, 3.10 charts): no paper halo on chart lines. Zoomed in, it reads as a white outline. Trend-line dots are hatched discs with an ink ring, in the result ink. (Label halos on maps stay, in the print's own light tone, per the My Travels fix.)
- 2026-12-17 19:11Z (Joe): elements he liked kept vanishing between rounds (the HUD zone bar, the chart's dashed average line). Rule: each round carries forward everything earlier rounds had that he didn't reject, or says plainly what it dropped and why. In the stylist charter and the AD review list.
- 2026-12-17 18:53Z/19:08Z (Joe, 3.10 cover): the cover holds shut for 1 s, only on the player's own first open after an install or update (no auto-open at login). That's his call and outranks the never-wait default. The cover opening must be real motion, not a dissolve. Ribbons come from under the leaves, over the board, and hang BEHIND the footer tabs. Tabs never move for them.
- 2026-12-17 19:05Z (Joe, 3.10 Ledger review): no white haze or halo over maps. Marks stand on the art. A map has to make its areas easy to pick out, and if it doesn't, change the map, not the marks. Comparisons stay bar charts, which read at a glance (laurel-ring grid rejected); restyling the bars is fine. Long tables scroll with the book's red scroll bar. A headline figure must say what it counts ('5 at war' read as ties; use 'Members fought'). Foes prey/bane cards approved for 3.10. Guild badges, 2 rows of 3, also show on Everyone.
- 2026-12-17 19:25Z (Joe, 3.10 cover, supersedes 19:08Z): no leaf riffle after the cover opens; it lands straight on the target page ('too cute'). Ribbons hanging behind the tabs looked weird, so spread the footer tabs slightly and let the ribbons hang in the clear gap. Restraint: one motion per action.
- 2026-12-17 19:30Z (Joe, scales): the name patch is the banner's own colour, shown as a separate stitched layer (not parchment). Banner bodies keep their full colour, never pastel. Ribbon text must fit inside its ribbon.
- 2026-12-17 19:38Z (Joe): every class-ink name is hoverable for the player tooltip, own name included (1c).
- 2026-12-17 19:48Z (Joe): no haze behind map names (e.g. Burning Steppes). Every label halo and paper gap is removed book-wide; road ink is knocked out under names instead (10a). This supersedes 18:48Z.
- 2026-12-17 22:10Z (AD, 3.9 fix): the calendar marks the chosen day with a 2 px gilt rim on its seals (both seals in a pair), not a ring. The ring couldn't clear the paired seal or the next row's date. Two-digit seal pairs sit 2 px apart; single-digit pairs still tuck.
- 2026-12-18 01:08Z (Joe): NO page turning in the book, in 3.9 or 3.10, whether between tabs or within them ('just jank'). The motion kept is the cover opening, the book's fade-in and the card hover lift. Don't propose leaf or page-turn motion again. 3.10 diff: stylist/310-page-turn/no-page-turns.diff.
- 2026-12-18 02:43Z (Joe): the scribe is the Chronicle's narrator on every page. Cheeky in the prose, harshest in the margins, never at serious moments (section 1d, 4.0 direction).
- 2026-12-18 02:48Z (Joe): write times the way people say them, "3 AM – 4 AM", not "3 to 4 in the morning". Tooltip direction B approved for 3.10. He found it a very minor change, so don't change things for change's sake. Creative rounds should aim at differences he'll notice.
- 2026-12-18 03:34Z (Joe): map marks A2 approved for 3.10. Seals show whose mark it is by shape (round = yours, square = guildmate, shield = ally), and the corpse run keeps today's dashes (10a).
- 2026-12-18 04:07Z (Joe): book cover r13 approved for 3.10. The cover is Joe's own target art composited into cover.tga, with the target's own corners and clasp. Lua draws the plaque title and name, and the name shrinks to fit (never below 75%, never cut short).
- 2026-12-18 04:53Z (Joe, Atlas overlay r2): the cards were too white, there were too many separate icons, and the roads were hard to see. In Atlas mode, each zone's marks collapse into one seal that grows with activity (zone maps and the normal map keep their pins). Map cards use the book's own page colour, never near-white. The Atlas ink roads are drawn bolder.
- 2026-12-18 05:54Z (Joe): My Lands political map r3 approved for 3.10. The map fills the frame. A rubric outline and a deeper fill mark the chosen land. On hover a land gets a gilt outline and glow (red = chosen, gold = under the mouse), and never a pale haze.
- 2026-12-18 06:43Z (Joe, Atlas): pins are their own map layer, and the Atlas draws none. With both layers on, the normal pins sit on top, never stacked or doubled. The Atlas is a ROADS overlay (06:44Z, 'really lean into' it): roads must read before the zone borders.
- 2026-12-18 07:16Z (Joe, first open): an empty page stays a quiet etched page with one or two plain faded lines (Dungeons, the BGs Record, Campaigns' first empty ride). Use the welcome block (scribe's line + 'how this page fills') only where the page would otherwise be bare tables (the Ledger chapters). No ghost art on quiet pages.
- 2026-12-18 ~09:00Z (Joe, Atlas): back to r5 'D'. Atlas roads are oxblood z.road lines, with weight shown by width only and lesser roads dotted. No haunts and no flight dashes (r6c rejected). Names and printed lettering knock out road ink. The key has 3 rows.
- 2026-12-18 18:02Z (Joe): KEEP today's Dungeons contents page (the grid of tiles). He liked it better than all three redesigns: 'the dungeon list doesn't need to be updated'. Don't redesign pages Joe hasn't complained about.
- 2026-12-18 17:58Z (Joe): Warpath landing page A5 approved for 3.10. It's the title page in every state, the 'What it keeps' steps 1-4, one full-width map plate at the foot with a MAP MARKS hover row, and a dated 'since' line. The old key page is retired.
- 2026-12-18 23:25Z (cover fix 3): the game IGNORES alpha on MOD-blend textures (print, cardstock tone, plate frames). Never fade a MOD piece with alpha: hide/show it, or use a BLEND copy. Book.Welcome's emblem sets alpha on a MOD print, so in game it prints darker than in mocks. Mocks must draw MOD the game's way (keeper asked).
- 2026-12-19 18:24Z (Joe, world tour): NO hanging dropdown menus for main actions. Keep the UI flat (one click, no nesting). Page actions (Replay, Share) sit on the page's footer row, not up in the heading.
- 2026-12-19 23:41Z (Joe, HUD): the mug counter sits ON TOP of the Warpath war table by default (its own box, still visible in raids when the table hides). This is an exception to my 'nothing rises above the table's top edge' rule; that rule still applies to transient motion (the flying mug).
- 2026-12-20 00:51Z (Joe): ONE core style for every centre-screen overlay message (grudge sighted, kills, avenged, multi-kills, streak ended, contested ground, centre cues). Differences between messages are minor only (colour, icon, size step). No mixing the game's raid-warning frame with Warpath's big-text frame; the family is built on the small big-text style (as contested ground). Applies to 6b.
- 2026-12-20 00:52Z (Joe, mug): text is NEVER cut with '...' on the HUD. Blocks wrap and grow to fit. This replaces my 05:23Z Dec 19 'two lines at most' cap. Aim stays 2 lines: wordings that run past 2 lines are shortened at the source (stat keeper), never truncated in the frame.
- 2026-12-20 01:37Z (Joe): every HUD box animates on and off with the mug blocks' approved slide (120 units in from the left, fading, 0.3 s each way): grudge offer, ally request, enemies nearby, grudge in sight. Boxes that update while shown (enemies nearby) must not replay the slide on each update; only appear and leave animate.
- 2026-12-20 02:15Z (Joe): HUD boxes resize per box with Ctrl + mouse wheel, 70% to 200%, growing from the top-left (the counter from its bottom-left). The spacing check measures a resized box in its own units (screen px / scale). Boxes are checked against each other in screen px.
- 2026-12-20 03:21Z (Joe, 6b): friendly overlay lines (Raise a mug and other friend messages) use a GREEN band (0.06, 0.24, 0.09) with green hairlines (0.35, 0.95, 0.45) and a gold sentence-case title, with the mug icons either side. Hostile lines stay red with caps titles. The pair differs in band colour and title case, inside one core style. Before the build, check the band against a bright green zone.
- 2026-12-20 03:58Z (Joe: 'catch this generally, dont 1-off fix'): text fits by RULE. Lines that would overflow drop their least-needed part (and the hover keeps the full text), grids space columns from the client's measured widths, and labels never touch: S1 now fails 'KILLING BLOWSHONOUR KILLS'-style joins. Nothing is cut with '...' (HUD or book).
