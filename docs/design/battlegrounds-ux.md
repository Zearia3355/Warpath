# Chronicle: a Battlegrounds tab (UX wireframes, 3.9.x)

Started 2026-11-29 to choose a direction for battleground mode's chronicle pages. Nothing here is built. The wireframes are grey-box placeholders, not renders: plain boxes on flat pages, system fonts (a serif stands in for the chronicler's voice) and made-up figures. They draw only the ✔ and ❓ rows of `battlegrounds-data.md`; a small blue "?" marks a figure that waits on an in-game check. Once the direction is settled, the full renders follow the canon (`chronicle.md`), the Ledger's layout rules (`chronicle-ledger.md`) and the Campaigns page (`chronicle-campaigns.md`).

Joe's structure, 2026-11-29: "first spread: table of contents, overall stats; second spread: individual battleground; third spread: another individual battleground; ...; last spread: stats of guild or others you are syncing with."

## Where the work is

- Scripts (committed): `tools/design/battlegrounds/wireframes6.py` draws round 6 and reuses the helpers in `wireframes5.py`, `wireframes4.py` and `wireframes.py`, which draw rounds 5, 4 and 3. `python tools/design/battlegrounds/wireframes.py` draws round 3, and `--round 2` draws round 2. Round 1 is in git history (`affedd3`).
- Output: `tools/out/design/battlegrounds/` (git-ignored). Round 6 files start `r6_`, and `r6_contact_sheet.png` has them all. Rounds 1 to 5 are in `round1/` to `round5/`.
- Geometry is the book's own, in render px on the 1092 × 748 design canvas: pages 71–1021 across and 77–699 down, spine at 546, safe content rects 81–502 and 590–1012, the footer row as on the Ledger.

## Joe's decisions (2026-11-29, his words)

- Spreads: **"1B, 2A"**.
- Tab name: **"Tab "Battles" can be titled "BGs" if Battlegrounds won't fit"**.
- Reputation: **"Reputations/rep tracking might be useful to show, maybe with a game estimator for next tier of rep"**.
- Guild spread: **"Nested framed tabs or something?"**
- Round 2's picks: **"Yes, R1 and G1. 1B should have all battlegrounds the game has listed. Also a good opportunity to put a small stat summary on the cards."**
- And: **"This is starting to read like spreadsheets when it's supposed to be fun - how can we add some fun?"**
- Round 3's answer: **"I don't think the prose fits in the battleground ledger. I do like the laurels idea - let's expand it if we can. This should also have a share button like the campaigns do, I think. The icons for recent win/loss streak I don't think are needed - let's do something else with that space. I like the rep bar chosen. I feel like there should be images or art on these pages as well, they're just so plain. What can we do for each battleground spread to make it feel unique to that battleground?"**

- Round 4's answer: **"That's much better. Maps are cool. Can we take a pass at making some stats that might be more interesting too? Like in arathi, how many times have I capped each base, for example."**
- Round 5's answer:
  - **"I think the "how it goes for you" thing isnt a good use of space"**
  - **"the mouseover tooltip makes no sense"**
  - **"I really liked the idea of win %s with XYZ"**
  - **"AV Map is probably most interesting"**

  He also agreed to a probe test build for the in-game checks (another session).

**Locked:**
- 1B for the first spread.
- 2A for each battleground's spread, with reputation as R1: a block on the left page with the estimator, plus a thin standing bar on each 1B card.
- G1, nested framed tabs, for the guild spread: Together, Members, Matches.
- Laurels, to be expanded.
- A Share control, as Campaigns has.
- Art (round 4): the battleground's own map as a plate, with the objective's marks on it (round 4's recommended mix). Joe hasn't ruled on L1 against L2 for laurels: both stay open.
- Win rates "with X" (round 6), near-circular ones included for Joe to judge.

**Out** (round 6):
- the "how it goes for you" sentence lines under the plate;
- the hover tooltip listing a place's figures. No other popup replaces it: anything a place needs is on the page.

**Out** (round 4):
- the chronicler's paragraphs (F1) on every spread, and the written line under a chosen match;
- every win/loss form seal: the cards' S2 row, "Of late", and the match list's result column, which is now a plain word.

Old acquaintances and matches of note stay on spread 1. F4's war-band prose goes with F1. Its sealed lines become guild laurels (below).

## Not picked

- Round 1: 1A (contents as its own page), 1C (contents as a strip), 2B (map and replay on the left), 2C (list left, chosen match right), the guild layouts 3A and 3B, the tab name "Battles".
- Round 2: reputation R2 (a band across the spread's foot) and R3 (a line under the heading, estimate on hover); guild layouts G2 (one guildmate chosen), G3 (folding sections) and G4 (one wide table across the spine).
- Round 4: A (the painted band) and C (the map full-bleed under the page) as directions; B (the objective drawn in ink) stays only as the fallback if battleground maps give no art tiles.
- Round 3: F1's prose, S2's form seals, F5's epithets (never picked; round 4 doesn't bring them back). S1 and S3 card summaries are superseded: the seals' space now holds art and laurels.

## Round 6: "won with", and Alterac's map leads

### "Won with": conditional win rates

**Each row:**
- the condition;
- "won N of M";
- the percentage: rubric if it beats your own rate, ink if not;
- a small bar, with a tick at your own rate.

**Rules for the rows:**
- **Minimum sample:** a rate shows only from ten matches with a winner read. Under ten, the condition is faded with "N so far, shows at 10", so a short list doesn't read as lost.
- **"weak":** a near-circular condition carries a quiet "weak" after its name, shown for Joe to judge, not hidden. These are:
  - your side holding a base at the end;
  - scoring first;
  - a tower burning;
  - a bonus weekend, not yet known to be detectable.
- **No named person on the losing side:** never "without" a named person; "with no guildmate" only.

The row is drawn and labelled in `r6_won_with_catalogue.png`.

**The candidates** (all ❓). The catalogue shows them grouped as the box scrolls:

| Kind | Conditions |
|---|---|
| By place | when you took this base; when it was your first move; when your side held it at the end (weak). Alterac: when this tower burned (weak), when your side took this graveyard; as an attacker or a defender (where you spent most of the match). Warsong: when you carried their flag, brought one home, returned one in the middle; when your side capped first (weak) |
| By company | with each guildmate beside you; with any guildmate; with five or more; with no guildmate |
| By circumstance | when your side scores first (weak); by hour and weekday; by match length; the first match of a sitting against later ones; on a bonus weekend (weak: only if the client says when one is on) |
| By opponent | against the enemies you meet most; against a side with a grudge on it |

**Sources:**
- the winner (check 16) for every row;
- names (check 9) for company and opponents;
- the landmarks (11) and your cast and position (6) for places;
- the clock for circumstance, which needs no check.

**Three presentations:**

| | What | Images |
|---|---|---|
| **(a) The Won lens and a box** (recommended) | The lens gains **Won**. At each place it shows your win rate in matches where you took it (Alterac: where it burned, or your side took it); under ten, a dash and "N so far". Under the plate, where the sentence lines were, a framed **Won with** box: your own rate on its head line, then the **three strongest contrasts** of any kind, at least one below your rate. The rest scroll inside, strongest first. | `r6_AB_won_lens.png`, `r6_WSG_won_lens.png`, `r6_AV_B_valley_page_lens_won.png` |
| **(b) A compact table, no lens** | The plate keeps two figures per place with no control (taken · saved, "fell N"). A small table under it carries every condition, place ones included: condition, matches, rate, a bar against your rate. Four rows, the rest scroll. | `r6_AB_two_table.png`, `r6_WSG_two_table.png` |
| **(c) The first spread** | The Record's kicker carries the totals; under it a **Won with** box across every battleground: the four strongest contrasts (a battleground, a guildmate, an hour, the first match of a sitting), the rest scrolling. It replaces round 5's three figures. | `r6_first_spread.png` |

**Not a spreadsheet:**
- three or four rows show, chosen by contrast with your own rate;
- the rest are inside a framed box that scrolls;
- one bar per row, no columns of percentages side by side.

### Alterac's map leads

The valley is tall, and its 17 places are what makes it interesting. Three variants:

| | Layout | Image |
|---|---|---|
| **B. The valley fills the left page** (recommended) | The plate takes the whole left page (408 × 478). Each place is marked on the map where it stands: icon, figure, then its name on the open side, so no side list. The lens is under it (Taken, Saved, Deaths, Won). "Furthest pushed" is one small pennant at the place you've reached deepest (the data note's Alterac #4). The right page becomes **The Record**: R1 compacted to three lines, the shelf as one strip, the Won with box, then the matches in a shorter sheet that scrolls. | `r6_AV_B_valley_page_lens_won.png` |
| **A. The valley full height, a side strip** | The plate takes the left page's full height but 280 px of its width. Beside it, a narrow strip holds: the shelf as a column (name beside each medallion), R1 stacked small, and the two strongest Won with rows. The right page stays as round 5. Everything fits, but the strip is cramped and the names crowd the plate's edge. | `r6_AV_A_valley_and_strip.png` |
| **C. The valley fills the page, two figures, no control** | As B with taken · saved beside every name. Mines show a dash (never credited to you). Deaths have no room on the map, so without the lens they're gone. | `r6_AV_C_valley_page_two.png` |

**What Warsong and Arathi borrow from it:**
- **Names and figures on the map itself:** no lists beside it, no popups.
- **One mark for your furthest or best:**
  - Warsong's best lost run is drawn as a gauge along the gulch ("four fifths home"), the data note's own idea;
  - Arathi could mark the base where you spend most of your time.
- **R1 compacted to three lines and the shelf as one strip:** these free room for the Won with box on the left page (`r6_AB_won_lens.png`, `r6_WSG_won_lens.png`).
- **Not the full page:**
  - Warsong's map is a gulch with three places, and a full page would be mostly empty paper;
  - Arathi's five bases fill a wide plate well.

  Their plates stay at 408 × 210. If Joe wants them as large as Alterac's, Arathi could take the full page with the Won with box on the right page, as Alterac B.

### The lens or no control

The lens (now with Won) is drawn on (a) and Alterac B. Two figures per place, with no control, is drawn on (b) and Alterac C. Without the tooltip, the two-figure plate has nowhere for deaths, time there or the win rate per place. It carries taken · saved and "fell N" (Arathi, Warsong); Alterac has room for taken · saved only.

### Recommended (Claude's call)

- **"Won with":** (a) the Won lens on the plate, plus a framed box of the three strongest contrasts under it, the rest scrolling. On the first spread, (c) four rows.
- **Alterac:** B, the valley filling the left page with every place named on the map, and the right page holding R1, the shelf, the Won with box and the matches.
- **Warsong and Arathi:** (a) on their round 5 plates, with R1 and the shelf compacted. Warsong gains the best-lost-run gauge.

## Round 5: the stats live on the map plate (for reference)

Superseded in part by round 6: the "how it goes for you" lines and the place tooltip are out.

Joe liked the plates and asked for figures worth reading, "how many times have I capped each base" his example. This round makes the plate the place those figures live, puts "how it goes for you" lines under it and gives the first spread three cross-battleground figures in place of its plain totals. Everything else is round 4's.

The figures follow the data note's section 11, "Stats worth reading" (`claude/bg-data-f1367f`, `032406c`). They use its words and its top eight, and leave out what it cuts:
- a win rate for holding a base at the end, which is near-circular;
- the "without a guildmate" half of the guild line, which reads as blame;
- mines credited to you: a mine turns when its leader dies, so nothing says it was you.

Arathi's words are its own:
- **Taken:** you clicked the flag.
- **Held:** a take that turned to your side.
- **Saved:** you clicked your side's base back before it turned.

### Where each figure comes from

The scoreboard gives **totals per column** only. Every figure tied to a place needs a second source, none proven, so every one carries the "?".

| Figure | Source (data note, section 11) | Checks |
|---|---|---|
| Arathi: taken and saved, per base; how many takes held | Your own capture cast where you stand, confirmed by that base's landmark turning within a couple of seconds. A message naming you is simpler, if it's readable (check 28) | 6, 11; 28 |
| Alterac: towers and graveyards taken and saved; burned | As Arathi. Mines: who holds them only, never credited to you | 6, 11 |
| Warsong: picked up, brought home, returned, dropped | A message naming you, or the flag's buff appearing on you; position for drops and returns | 28, 34, 6 |
| Warsong: fastest capture, best lost run, longest carry | Clock; your position at the drop as a share of the way home | 6 |
| Where you fall | Your position at death, counted at the nearest named place | 6 |
| Time there | Your position every few seconds, counted at the nearest place | 6 |
| Your first move | Where you are two minutes after the gates open | 4, 6 |
| Saved with seconds to spare | When the base turned contested, when you clicked, the 60 s turn | 11 |
| Furthest pushed (Alterac), your first tower's minute | Position named by the nearest landmark; clock | 6 |
| Won with a guildmate beside you | Scoreboard names against the roster | 9 |
| Your share of your side's killing blows | Every row on your side | 8, 9 |
| Best battleground, the guildmate you win most beside, your hour | Winner, names, your own clock | 16, 9 |

**Keeping it honest** (section 11's call): at the end of a match the per-base counts are compared with your scoreboard column. A shortfall shows as "unplaced" at the plate's foot ("41 taken, all matches (2 unplaced)"); if the places add up to more, that match's per-place figures are dropped. Warpath stores **counts per landmark, never positions**, so the plate can't turn into pins, haze or lingering areas by another name.

If only the totals come back, the plate falls back to round 4's: the place names with "held at the end" and "fell" where the landmarks read, and the totals at its foot.

### Three ways to put figures on the plate

| | What it shows | Images |
|---|---|---|
| **The lens** (recommended) | One figure per place, chosen by a small row under the plate: Taken (the default), Saved, Deaths, Time there (Warsong: Flags, Deaths, Time there). The plate's foot says what it shows and gives the total. Hovering a place shows all its figures in the game's tooltip. | `r5_recommended_WSG.png`, `r5_recommended_AB.png` (with the Blacksmith's tooltip), `r5_recommended_AV.png` |
| **Two figures, no control** | Taken · saved at each place, and "fell N" quietly under it with a small grave mark. Nothing to press, but busier; time there has no room and goes to the tooltip. Alterac's 17 places leave room for two figures only, so deaths go to the tooltip there. | `r5_WSG_two.png`, `r5_AB_two.png`, `r5_AV_two.png` |
| **Notes on the plate** | Taken · saved small at each place, and up to three "how it goes" figures written beside the place they're about ("saved with 4 s to spare" by the Blacksmith). It reads like a story, but someone has to choose which three notes show, and they're placed by hand. | `r5_AB_notes.png` |

Each battleground's plate is its own shape:
- **Warsong:** a wide gulch with three places: your base, the middle, theirs. Flags shows where it happens: picked up at their base, brought home at yours, returned and dropped in the middle.
- **Arathi:** the basin with its five bases where they stand.
- **Alterac:** a tall valley with the column of 17 places beside it, one row each (towers, graveyards, both mines and the keeps). The figure sits at the row's end; a dash means nothing there yet, and mines always show a dash for takes.

**Marks:** one size whatever the count. The figure carries the number, so a mark's size never implies more precision than there is. Base marks are each turned and shifted a little, set by hand, not stamped.

### The lens control (`r5_lens_compared.png`)

- **Settings' plaques** (recommended): the choice row Joe approved in Settings (3.8.5). Paper-toned plaques with an ink edge; the chosen one pressed in (a deeper well, its label rubric and nudged), hover only darkens a little. It sits under the plate after the word "Show".
- **The segmented control (T1)**, the footer's: approved for two choices, but four red halves on the page read close to a row of buttons, and they compete with Share and with the footer's own T1.
- **No control:** the two-figures layout above.
- **Not mistaken for tabs:** the guild spread's index tabs are joined to a sheet; the book's bookmarks are above the cover. A row of loose plaques under a picture looks like neither (drawn side by side in the image).

### Under the plate, and what fits

- **Into the kicker:** matches, won, lost, killing blows, deaths ("37 MATCHES · WON 18 · LOST 19 · 260 KILLING BLOWS · 190 DEATHS"). Left early moves to the kicker's tooltip.
- **Into the plate's foot:** the objective's totals and anything unplaced (41 taken, all matches (2 unplaced)).
- **"How it goes for you":** three lines (two on Alterac), each one figure in a sentence:
  - **Arathi:** "Your takes held best at the Stables: 8 of 10"; "Saved the Blacksmith with 4 seconds to spare, Dec 6"; "With a guildmate beside you, you won 13 of 20".
  - **Warsong:** "Their flag in your hands 27 times; 19 came home"; "Fastest capture: 41 seconds, Dec 8"; "Best lost run: four fifths of the way home".
  - **Alterac:** "Furthest up the valley you have pushed: Frostwolf's gate"; "Your first tower falls about six minutes in".
- **The lines are chosen, not fixed:** each battleground's list is section 11's top eight less what the plate already shows. A rate shows only with ten matches behind it; a best (fastest, closest save) from the first match. The strongest three show.
- **To tooltips:**
  - a place's full set: taken and how many held, saved and the closest save, falls, time there, first move;
  - the kicker's: left early, damage, healing, your share of your side's killing blows (Alterac);
  - R1's estimator detail, as before.
- **The left page fits.** The teal bands on `r5_recommended_WSG.png` and `r5_recommended_AV.png` measure each block against the safe area, which ends at y 654:

| Block | Size or position |
|---|---|
| Heading | as before |
| Plate | Warsong 210 px, Arathi 218, Alterac 252 |
| Lens | 20 px |
| Lines | 3 × 19 px |
| Shelf | 90 px |
| R1 | 74 px |
| Bottom of the estimator line | Warsong 632, Arathi 638, Alterac 653 (the tightest) |

- **What gave:** the plain figure rows went into the kicker, the plates shrank from round 4 (Arathi by 44 px, Warsong by about 100, Alterac by about 90). R1 sits where it did in round 4.
- **If the client's wider font overflows:** Alterac drops its second line first. Never by tuning widths.

### States (`r5_states_AB_before_and_one.png`, `r5_states_200.png`)

- **Before any match:** the plate prints with the places' names and empty marks, and "your figures are written in after your first match". No zeros, no lens, no lines.
- **After one:** the places you touched carry their figure, the rest a dash.
- **Up to ten matches:** the plate shows every figure there is (two a place at most) and has no lens. "How it goes" says "Lines appear after ten matches here (9 to go)".
- **At ten matches:** the lens and the lines arrive together.
- **After two hundred:** the same plate. Three-digit figures fit where one-digit ones did; nothing grows.

### The first spread (`r5_first_spread.png`)

The Record's plain rows shrink to the kicker (matches, won, lost, hours, since when). Under it, three figures across every battleground, each with a quieter comparison under it:
- **Your best field:** "Alterac Valley: won 22 of 34" (Warsong 24 of 41, Arathi 18 of 37).
- **Beside you:** "With Dabonk you won 16 of 22" (your surest pairing, of those beside you five times or more; no "without" figure, as section 11 asks).
- **Your hour:** "After 8 pm you win 6 in 10" (before noon, 4 in 10).

Each shows only with ten matches behind it. Old acquaintances, matches of note, the laurels' line and the cards are unchanged.

### Recommended (Claude's call)

- **Warsong Gulch** (`r5_recommended_WSG.png`): the wide gulch plate with Flags shown where they happen, and Deaths and Time there behind the lens.
- **Arathi Basin** (`r5_recommended_AB.png`): the basin with one figure per base, Taken by default (Joe's "capped"), with Saved, Deaths and Time there behind the lens. Hovering a base gives all its figures.
- **Alterac Valley** (`r5_recommended_AV.png`): the tall valley and its column, the lens choosing the column's figure. Two "how it goes" lines.
- **All three:** the lens drawn as Settings' plaques; three lines under the plate (two on Alterac); totals in the kicker and the plate's foot.
- **The first spread:** the three cross-battleground figures.

## Round 4: art, laurels, Share

`r4_contact_sheet.png`. The wireframes show **where pictures go and how big**: each is a teal-labelled box with a sepia hatch and a rough silhouette, its size in design px and its source. No Blizzard art is pasted in. **Every art source is to be confirmed in the client.** The data session's art inventory (section 9 of `battlegrounds-data.md` on `claude/bg-data-f1367f`) wasn't written when these were drawn, so "needs" below are my guesses at where each could come from.

What it builds on:
- the Campaigns route map and My Lands, which print the game's own world-map art in sepia (desaturated, MOD plus an ADD layer, a soft mask; `chronicle-campaigns.md`, `chronicle-ledger.md`);
- Campaigns' empty frame, which prints an emblem tone on tone (`Book.Emblem`).

Not brought back under a new name (3.8.5 reverts, `how-it-works.md` 2026-11-28):
- headings stay red;
- no footer bar;
- no new plate;
- no icon grid: laurels are set by hand along a line, or listed one to a line.

The faction's colours live only in its crest, not the headings.

### What makes each battleground its own

Each battleground's spread is drawn three times, once per direction (A, B, C), across Warsong Gulch, Arathi Basin and Alterac Valley:
- A: `r4_A_WSG.png`, `r4_A_AB.png`, `r4_A_AV.png`
- B: `r4_B_*.png`
- C: `r4_C_*.png`

The right page is the same in all three: the matches, the result as a word, a laurel per row, and Share.

| | The art | The objective | Needs in the client (all to be confirmed) |
|---|---|---|---|
| **A, a painted band** | the battleground's loading-screen painting, printed sepia, as a band across the top of the left page (420 × 124); the heading under it | as rows (flags captured and returned; bases assaulted and defended; towers and graveyards) | a loading-screen texture per battleground that addons can set (a `LoadScreen` path), printed like the route map |
| **B, the objective drawn** | a faint vignette of the painting behind the heading (340 × 68, 35%) | the page's centrepiece, drawn in the book's own ink: **Warsong**'s two flags, yours and theirs, with "31 taken back" and "19 brought home" beside them; **Arathi**'s five bases as a small diagram, each with how often your side held it at the end; **Alterac** as a column of towers and graveyards up the valley, each tower's "fell N" beside it | the diagram needs no game art. The per-base and per-tower counts need what each place showed at the match's end (check 11, POIs) ❓. The scoreboard gives only totals, so these can't be *your* assaults per base. The vignette needs A's texture |
| **C, the field under the page** | the battleground's own map, printed full-bleed and faint (30%) under the whole left page | the objective's marks where the places are on the map | the map's art tiles for the battleground's map ID (`C_Map.GetMapArtLayerTextures`, as My Lands does for continents; the map ID from check 6). Text prints over the map, so the print must stay light: legibility is its cost |

Common to all three:
- **The faction's crest** beside the heading and on R1's sub-heading: Silverwing Sentinels, League of Arathor, Stormpike Guard, and Warsong Outriders, The Defilers, Frostwolf Clan for a Horde character (`r4_recommended_WSG_horde.png`: the Horde's flag is the red one at the Lumber Mill, R1 reads Warsong Outriders). Needs a crest texture per faction (candidates: the factions' tabard or standard item icons). **To be confirmed;** with no crest, the heading stands alone as today.
- **Laurels as medallions carrying the battleground's emblem** (below). Needs an emblem per battleground: its mark-of-honor item icon or its POI icon, printed into the medallion. **To be confirmed.**

**How it holds up:**
- **One match:** the art is what keeps a near-empty page from looking bare. All three fill the left page on day one. The diagram (B) and the map (C) show their places before any figures exist; with no figures, a place shows only its name.
- **500 matches:** nothing grows. The objective's figures are totals or counts of matches.

### The first spread and the guild spread

- **First spread** (`r4_first_spread.png`):
  - Your side's emblem (the PvP faction icon) is printed faint under the Record, as Campaigns' empty frame prints its horn (240 × 270, 22%).
  - **The cards use the space the seals left** for a 68 px thumbnail of the battleground's map print, its latest laurel (medallion and name) and its laurel count. The thin standing bar is kept.
  - A battleground never fought keeps a faint thumbnail and "not yet fought".
  - The Guild's card carries the guild's tabard.
  - The left page keeps old acquaintances and matches of note, and gains a one-line Laurels row: "37 earned · latest Three standards, Dec 8 · The Laurels >".
- **Guild spread** (`r4_guild_spread.png`):
  - The guild's own tabard is printed faint behind Together's rows (174 × 184, 25%), so each guild's spread looks like its guild. Needs `GetGuildTabardFiles` or the tabard textures; to be confirmed.
  - F4's sealed lines become **the band's laurels:** War band and Under one banner (the data note's two guild honours).

### Laurels, expanded

The name stays **laurels**: "honour" is the game's Honor, and honour tracking was declined. Three tiers, told apart by size *and* material, so they read at once:

| Tier | Medallion | Examples (data note section 8; names mine) |
|---|---|---|
| Common | small (r 12), printed in ink, tone on tone | Standard taken, First victory, Under one banner, To the bitter end |
| Uncommon | middle (r 15), struck in rubric | Flag warden, Unmoved, Banner raiser, Stormer, Revered |
| Rare | large (r 19), gilt inside a leaf wreath | Three standards, Shut out, Unbroken (ten), Exalted |

Each carries its battleground's emblem (a flag, five bases, a tower; crossed blades for laurels across every field; a banner for the guild's). A laurel earned more than once shows **one** medallion with a count (×7), never a row of copies. The data session is growing the list toward 40 to 50 in sets per battleground; the wireframes use a dozen.

- **L1, a shelf per battleground** (`r4_L1_shelf_earned.png`, `r4_L1_shelf_reach.png`):
  - Each spread carries its own set: biggest first, set by hand along a gently rising line, never an even row. A laurel earned in a match also marks that match's row with its medallion, name and gilt band.
  - Costs about 90 px on the left page. It replaces round 2's Bests.
- **L2, The Laurels spread** (`r4_L2_laurels_spread_earned.png`, `r4_L2_laurels_spread_reach.png`): a spread of its own straight after the Record (page 2).
  - Left: every laurel, a section per tier, one to a line: medallion, name, where, how many times, last date.
  - Right: the chosen laurel: its medallion large, its rule, when it was earned, the match it came from (choosing it opens that battleground's spread on the match), and its battleground's set. Share is here.
  - Costs one more spread (M = 3 + battlegrounds fought).
- **Progress and repeats:**
  - Standing laurels (Veteran 10/50/100, Exalted, A hundred blows, Unbroken) show their progress ("41 of 50 matches").
  - Match laurels can be earned again and carry a count.
- **Earned only, or with what's in reach:**
  - *Earned only*: nothing faint, so nothing reads as missing.
  - *In reach*: adds only the **next** standing laurel or two, faint, with a thin progress arc. It never shows the whole unearned set, which would be a grid of empty rings.
  - Match laurels you haven't earned stay unseen either way: a list of them is the checklist that makes laurels feel like chores.
- **One match:** a shelf with one or two medallions, or with none: "earned in battle" in 30 px. The Laurels spread lists them. **500 matches:** the counts grow and the medallions don't multiply. A tier's list scrolls inside the page past about ten.

### Share

`r4_share.png`.
- **One button,** the game's red push button, in Campaigns' place: top of the right page, beside the heading (x 942–1019, y 99–120).
- **It shares what's chosen,** and its menu's title says which: no row chosen, "Share this battleground"; a row chosen, "Share this match"; on The Laurels, "Share this laurel"; on spread 1, the whole record.
- **It can't read as a toggle:** it's a push button and never stays pressed. **It can't read as navigation:** it sits by the heading, away from the page arrows.
- **Like Campaigns:**
  - guild by default, from the menu Guild, Party / raid, Say, Whisper <target>;
  - plain chat lines under 255 characters, prefixed "[Warpath]";
  - one share every few seconds;
  - never posted by itself.

Example lines (made-up figures):
- A match: "[Warpath] Warsong Gulch, Dec 9: won 3 to 1 in 14 min. 9 killing blows, 3 deaths, 2 flags captured. Laurel: Standard taken."
- A battleground: "[Warpath] Warsong Gulch: 41 matches, won 24, lost 15. 19 flags captured, 31 returned. Silverwing Sentinels: Honored. 12 laurels."
- A laurel: "[Warpath] Laurel: Three standards (rare), Warsong Gulch, Dec 8: captured all three flags in one match."

A figure that wasn't read is left out of the line, never guessed (as the data note says for the chronicler).

### Recommended (Claude's call)

One image per battleground:
- `r4_recommended_WSG.png`
- `r4_recommended_AB.png`
- `r4_recommended_AV.png`
- `r4_recommended_WSG_horde.png` (Warsong for a Horde character)

**The art:** **C's art, contained, with B's centrepiece on it.**
- The battleground's own map is printed as a soft-edged plate, as the route map and My Lands print the world. The objective's marks and your figures sit on it:
  - Warsong's two flags at their forts;
  - Arathi's five bases where they stand;
  - Alterac's towers up the valley, with the column read beside it at each place's height.
- Each battleground gets its own shape on the page: Warsong a tall gulch with its figures beside it, Arathi a wide basin across the page, Alterac a tall valley with its column.
- The crest goes on the heading and R1.
- Why not the others:
  - The map is the most "this battleground" picture there is, and the figures give it a job. It's the one source already proven to print in the book (My Lands, the route map), if battleground maps return art tiles.
  - A's painting is decoration only, and depends on a texture path not yet known.
  - C full-bleed costs legibility.
  - B alone is the fallback if the map tiles don't come back: it needs no game art.

**Laurels:** **L1 + L2, with only the next one in reach.**
- A shelf of the battleground's own set on its spread.
- The Laurels spread after the Record gathering them all, with the chosen one's story and Share.
- Counts for repeats; the next standing laurel shown faint with its progress, and nothing else unearned.

## Spread 1 (1B): every battleground, with a summary

Round 3 (`round3/r3_1B_*.png`). Round 4 replaced the summaries with a thumbnail, the latest laurel and the laurel count (above). The rules below still hold.

- **Every battleground the game lists gets a card,** fought or not: Warsong Gulch, Arathi Basin, Darkspear Islands, Alterac Valley, then the Guild's card. Five cards at 88 px each fit the right page. Darkspear Islands is listed by ForeverDungeonJournal only; whether the client lists it is the data note's check 1, so its name carries a "?".
- **One never fought is quieter, not missing:** no fill, faded name, "not yet fought", its faction "not met". It has no spread behind it until its first match (round 2's call, unchanged), so it shows no arrow.
- **A list from the game, not a list in the code:** whatever battlegrounds the client returns. If it lists more than fit, the cards keep their size and scroll in a framed sheet (round 2's call).
- Every card has the thin standing bar under the faction (locked with R1).

Three summaries:

| | Shows | Reads as |
|---|---|---|
| **S1 figures** | matches, "won 24, lost 15 · 62%", and one best per battleground (its strongest figure: killing blows, bases defended, healing) | precise, but it is the spreadsheet Joe objected to, in small |
| **S2 form** | "24 won · 15 lost" and the last ten results as a row of seals: won a filled seal, lost an empty ring, left early a stroke | a glance tells how it's going lately; no percentage |
| **S3 standing** | the record, the standing large with its bar and "about N matches to Revered" | repeats R1's block from the spread behind it |

Round 3 recommended S2 (the seals). Joe dropped the seals in round 4, so all three summaries are superseded by round 4's cards.

## Fun (round 3, for reference)

Joe's round-4 answer settled these. F1's prose and F3's seals are out; F2 is expanded above; old acquaintances and matches of note stay; F4's prose went with F1; F5 wasn't picked. The images are in `round3/`.

Joe: the tab reads "like spreadsheets". The Campaigns page is the book's model for fixing that: story first (the chronicler's prose), the figures behind it, rare deeds raised in gilt. Each F below is drawn as a variant of the locked layouts so they can be combined. None adds a figure the data note doesn't mark ✔ or ❓.

### F1, the chronicler tells it

`r3_F1_chronicler_first.png`, `r3_F1_chronicler_battleground.png`.

- A short paragraph with a drop cap heads the first spread's left page and each battleground's left page, in the Chronicler's voice (`Chronicler.lua`: numbers in words, phrasing chosen by seed, never at random, so a page reads the same each time):
  - first spread: "Forty-one times has Lethality entered the Gulch, and twenty-four times carried the day. The Basin has gone harder, eighteen won of thirty-seven, but in the Valley the Stormpike Guard now hold Lethality in honour. The Darkspear Islands wait, unfought."
  - a battleground: "… Nineteen flags were brought home and thirty-one taken back from Horde hands. The last was won on the ninth, in fourteen minutes."
- The chosen (or hovered) match row opens one written line under itself instead of a tooltip of figures: "Dec 9. Won in fourteen minutes, three flags to one. Lethality struck nine blows, fell three times, and brought the flag home twice."
- **Replaces:** the heading's kicker; the figures stay, smaller (14 on 21 px rows).
- **Costs:** about 90–100 px of the left page; the chosen row grows by its line.
- **One match:** "Lethality has entered the Gulch but once, and won: three flags to one, in fourteen minutes." **Five hundred:** the same sentences, with crowds in words the Chronicler's way ("some five hundred").
- The data session is writing sentence templates (its section 8); these are my examples.

### F2, laurels

`r3_F2a_laurels_faint.png` (unearned shown faintly), `r3_F2b_laurels_earned.png` (earned only).

Named **laurels**, not honours: "honour" is the game's Honor, and honour tracking was declined (`backlog.md`). Two tiers only:

| Tier | Look | Examples (all from ❓ scoreboard figures) |
|---|---|---|
| **Match laurel** | the Campaigns page's raised tag on the match row (gilt diamond, small rubric capitals) with its gilt band; at most one per row, the rarest | *unbroken* (won without falling), *top of the board* (most killing blows in the match), *carried home* (most flag captures), *held the line* (most returns or defends) |
| **Field laurel** | a gilt seal on a "Laurels" shelf; a diamond per seal on the battleground's card | *ten won running*, *a hundred matches*, *Exalted*, *three flags in one match*, *a win with no deaths* |

- **Faint unearned (F2a)** shows what there is to chase, but a short list then shows mostly empty rings. **Earned only (F2b)** shows nothing until something is earned, so a short list can't read as a lost feature.
- **Not drawn: "a win from behind".** It needs the score during the match, which may be hidden from addons until the end (data note, "secret values").
- **Replaces:** the plain Bests list on a battleground's spread (the shelf says the same things as deeds). **Costs:** one shelf, about 70 px.
- **One match:** usually no laurel; with earned only, the shelf isn't drawn. **Five hundred:** the shelf shows the best five. A match laurel must stay rare: if more than about one row in four earns one, the rule tightens (to "most in the match by a clear margin").

### F3, form and rivals

`r3_F3_form_rivals.png`.

- **Form:** "Of late" and the last fifteen results as seals, replacing the win percentage on the first spread (and the last ten on each card, S2).
- **Old acquaintances:** the enemies you meet most across matches, and your record in the matches they were in, with grudges marked ("Bluey, rogue · grudge: met in 14 matches, you won 9"). Data note: ❓, enemy names off the scoreboard (check 9, name format). Shown from three meetings; the top four.
- **Matches of note** instead of a plain bests list: the longest, the closest (❓: the final score widget), the best day, the bloodiest. Each opens its battleground's spread on that match.
- **Costs:** nothing extra; each swaps for a list round 2 had. **One match:** one seal, no acquaintances yet, one match of note. **Five hundred:** the same fixed sizes.

### F4, the guild as a war band

`r3_F4_war_band.png`, on G1's Together view.

- The left sheet opens on a paragraph ("Thirty-eight times has Lethality ridden out with the guild, and twenty-six times come home the victor. Beside Dabonk the field is kind: sixty-eight won in a hundred, and forty-one without.") and three sealed lines: the best pairing, who carried most beside you, and the full band (most guildmates in one match).
- The right sheet: Pairings first (each guildmate as a line, with a laurel where earned), and the full table one tab behind ("Roll").
- **Day one:** all of it works without the sync (own scoreboards and the roster). **One shared match:** "Lethality has fought beside Dabonk once, and won." **200 guildmates:** the sentences name the top few; the Roll scrolls.

### F5, Claude's idea: a name you earn

`r3_F5_epithets.png`.

One short title per battleground, from your own figures there: three tiers by matches (a Recruit, a Veteran, a Warden), shaped by what you do most there (flags captured: the Flagbearer; returned: the Steadfast; healing: the Mender). It sits under the spread's heading ("Lethality the Flagbearer") and after the name on the card, with "the next name" on the spread. It costs one line, and it says who you are there, which no figure does.

**Not in my recommendation:** it invents titles the game doesn't give, and next to laurels it is a third kind of recognition (the rule is few, clearly distinct tiers). Worth a look on a render; easy to add later.

## Recommended combination (round 3, superseded by round 4)

`r3_combo_first_spread.png`, `r3_combo_battleground.png`, `r3_combo_battleground_one_match.png`.

- **F1 + F3 lead:** each left page opens on the chronicler's paragraph; form is shown as seals (S2 cards, the first spread's "Of late"); the first spread trades its Bests for old acquaintances and matches of note.
- **F2, earned only, two tiers:** laurel tags on match rows, a seal shelf on the spread, diamonds on the cards. Nothing faint.
- **F4 on the guild spread;** F5 held back.

Every element replaces one round 2 had, so the pages are no fuller. A battleground's left page (paragraph, five figures, laurels, R1) fills to about y 500 of 654 in the stand-in fonts. The client's Friz is about 12% wider, so the paragraph is capped at four lines, and the figures go before the laurels if it runs over.

## Spread 2 onwards (2A + R1)

- **Left page** (round 4):
  - the crest and heading;
  - the kicker carries the totals (matches, won, lost, killing blows, deaths);
  - the battleground's map plate with its places and one figure each, chosen by the lens (round 5); the plate's foot gives the objective's totals (whatever columns the scoreboard lists: Warsong's flags, Arathi's bases, Alterac's towers and graveyards, Darkspear Islands' unknown);
  - the "Won with" box: the three strongest contrasts, the rest scrolling (round 6);
  - the laurel shelf as a strip (L1);
  - then R1, compacted to three lines. No paragraph.
  - **Alterac** (round 6, recommended B): the valley takes the whole left page; R1, the shelf and the Won with box move to the right page above the matches.
- **R1, worded as in the data note's section 6:**
  - The faction as a sub-heading, the standing ("Honored", "4,200 / 12,000"), a bar, and "about 14 matches to Revered". On hover: "9 if you win them all, 22 if you lose them all, from your last 17".
  - Before 3 finished matches: "an estimate after 3 matches". Over 20: rounded to the nearest 5. Exalted: "Exalted" and no bar. Nothing gained lately: "Your recent matches gave no reputation here".
  - The estimate averages wins and losses separately (the last 10 of each) and weights them by your win rate over the last 20 (section 6; this replaces round 2's single average over 10 matches).
- **Right page:**
  - Share by the heading.
  - Every kept match (50 a battleground) in a framed sheet that scrolls. Columns:
    - date;
    - result as a word ❓ ("Won", "Lost", "Left");
    - length;
    - KB/D ❓;
    - the battleground's column ❓;
    - the laurel earned, with its medallion and name.
  - Choosing a row sets what Share shares; it has no written line.
  - Rows whose replay is kept get "play" (round 2).

## Last spread: G1, reconciled with the data note's section 7

`r3_G1_together.png`, `r3_G1_members.png`, `r3_F4_war_band.png`.

Two rows of framed index tabs, as round 2's G1, with section 7's names:

- **The left sheet's tabs choose the view for both pages:** **Together**, **Members**, **Matches**.
  - **Together** (no sync). Left: fought together (A: matches with a guildmate, won together, won without them), group records (C), guild bests from shared matches (H). Right: fought beside you (B: each guildmate's matches together, won, last; choosing one shows their figures in those matches).
  - **Members** (needs sync). Left: guild totals for the chosen battleground (G, fixed size). Right: each member's record (E), you pinned, the sheet scrolling past ten.
  - **Matches** (no sync for yours): recent matches with the guild (D), capped at 20.
- **The right sheet's tabs filter by battleground:** All, then each one the game lists (F as a filter, not four pages). A battleground never fought is faded.
- Round 2's names map over: Beside you → Together; Records → Members; Bests → into Together.
- **Tab states,** as in round 2: the chosen index tab is the sheet itself, joined and paper-coloured. The others sit behind it, darker, with faded labels, and hover darkens the label only. There's no lit face (Joe's toggle rule), and the tabs sit on sheets inside the page, so they can't pass for the book's bookmarks.
- **Size:** built for about 30 with data (Joe's guild had 29); with the sync, only members on 3.9 with sharing on appear. 50 or 200 scroll; nothing is capped except Matches (20).
- Dropped, as in section 7: reputation per member (I), enemies the guild meets (J), and who's in a battleground now (K).

**Before the sync:** Together and Matches work. The data note suggests showing only those two. Round 2 recommended showing Members faded with one line ("Guildmates' own battles reach Lethality once guild sharing carries them"), so the tab row doesn't change when the sync lands. See open question 4.

**Empty states** (unchanged): no match beside a guildmate: "Lethality has not yet fought beside a guildmate."; no guild: "Lethality rides with no guild."; no match at all: frames kept, "none yet".

## The tab strip

Unchanged from round 2 (`round2/r2_tabs.png`): by estimate, "Battlegrounds" is about 25 px over on the right, and "BGs" fits. Measure "Battlegrounds" in game with `GetStringWidth` and use it if it fits. Either way the sixth tab needs its own chosen-tab art piece in `chrome.tga`.

## Moving between spreads

As on the Ledger:
- the game's page-turn arrows with the next spread's name, and "page N of M";
- no wrapping;
- the wheel scrolls the sheet under the cursor and never turns pages;
- the tab reopens on the spread you left.

Spread 1's cards jump to a battleground or the guild, and a "matches of note" line jumps to its match. M is 2 plus the number of battlegrounds fought. The character / All characters control is on every spread but the guild's.

## Before any match is recorded

A battleground's plate prints with its places' names and no figures (round 5). Spread 1 shows every battleground's card as "not yet fought" (faint thumbnails), the Guild card, the record as "none yet" and the Laurels row as "earned in battle". There are no battleground spreads yet; The Laurels spread shows only what's in reach, or nothing ("none yet").

## Open questions for Joe (with recommendations)

1. **"Won with" presentation:**
   - (a) the Won lens on the plate plus a box of the strongest three;
   - (b) a compact table with no lens;
   - neither on the battleground spreads, only (c) on the first spread?

   Recommend (a) plus (c).
2. **The weak ones:** keep the near-circular rates (held a base at the end, scored first, a tower burned), marked "weak", or drop them? Recommend keeping them, marked; drop them if they always top the box.
3. **The minimum sample:** ten matches? Recommend ten. Five shows rates sooner but they swing.
4. **"With no guildmate":** it compares you with yourself, not with a person, so recommend keeping it. Never "without" a named guildmate.
5. **Alterac's layout:** B (the valley fills the left page; R1, shelf and Won with on the right), A (full height with a side strip), or C (B with no control)? Recommend B.
6. **Arathi and Warsong at full page too,** as Alterac B? Recommend no for Warsong (a gulch with three places), and maybe for Arathi.
7. **The lens or no control:** the lens is still not picked. Without the tooltip, no control means deaths, time there and Won lose their place on the plate. Recommend the lens: Taken, Saved, Deaths, Won (Warsong: Flags, Deaths, Won).
8. **Time there** left the lens to make room for Won. Bring it back as a fifth choice? Recommend not until the replay is built.
9. **Other figures that lived in tooltips** (left early, damage, healing, your share of your side's killing blows): with no popups, put them in the kicker, in Won with rows, or drop them? Recommend the kicker for left early; drop the rest from the battleground spreads.
10. **R1's estimate on hover** ("9 if you win them all…"): another popup. Keep it or drop it? Recommend keeping it: it's R1's own detail, not a list of unrelated figures.
11. **Laurels** (still open): the shelf per battleground (L1), The Laurels spread (L2), or both? Recommend both.
12. **Still open, unchanged:**
    - unearned laurels in reach;
    - Share on spread 1;
    - crests;
    - the emblem and tabard prints;
    - Members before the sync;
    - old acquaintances;
    - "Battlegrounds" or "BGs";
    - G1's "won without them" row.

## Decision log (Claude's calls, for Joe's veto)

- 2026-11-29, round 1: recommended 1B, 2A (both picked), 3A and T-A (superseded).
- 2026-11-29, round 2: R1 (picked), G1 (picked), the estimator's basis (now section 6's), no spread for a battleground never fought, cards scroll from five battlegrounds, G3 one section at a time (not picked).
- 2026-11-29, round 3:
  - S2 (form seals) for the cards; seals hand-placed, not a regular row.
  - A battleground never fought: a quieter card with no arrow, faction "not met".
  - The recommended fun combination: F1 + F2 earned only + F3 + F4; F5 held back.
  - "Laurels" for F2's awards; two tiers; at most one laurel per match row.
  - No "win from behind" laurel: it needs mid-match reads.
  - Matches of note and old acquaintances replace Bests on spread 1; the laurel shelf replaces Bests on a battleground's spread.
  - G1's tabs renamed to section 7's (Together, Members, Matches); the right sheet's tabs filter by battleground.
  - The chronicler's paragraph capped at four lines; figures before laurels if a page overflows in game.
- 2026-11-29, round 4:
  - Recommended art: the battleground's map as a soft-edged sepia plate with the objective's marks and figures on it (C contained + B), the crest on the heading and R1; B as the fallback.
  - Per-base (Arathi) and per-tower (Alterac) counts are what your side held, or what fell, at the end (POIs), never your own assaults per place: the scoreboard gives only totals.  Superseded in round 5: your own takes per place, from your cast plus the landmark (data note, section 11), all unproven.
  - Faction colour only in the crest; headings stay red.
  - Laurels: three tiers by size and material (ink, rubric, gilt with a wreath); one medallion per laurel with a count; set by hand along a line or one to a line, never a grid.
  - In reach shows only the next standing laurel or two; unearned match laurels are never listed.
  - The Laurels spread sits straight after the Record (page 2).
  - One Share button in Campaigns' place, sharing what's chosen (battleground, match, laurel, the whole record on spread 1); the menu's title says which.
  - The result column is a plain word, emphasised for a win.
  - The guild spread's war-band lines become two guild laurels (War band, Under one banner).
  - Cards: a map thumbnail, the latest laurel and the laurel count where the seals were.
- 2026-11-29, round 5:
  - Per-place figures (taken, saved, falls, time) are drawn on the plate as written figures, never sized marks or pins. Kill pins on battleground maps stay declined.
  - Every per-place figure is "?", and the plate falls back to round 4's (held at the end, fell) if only totals read.
  - Reconciled with the data note's section 11: its words (taken, held, saved), its "unplaced" check, no win rate for holding a base at the end, no "without a guildmate" figure, no mine credited to you.
  - Recommended the lens: one figure per place, drawn as Settings' plaques, not the red segmented control. Its default is the objective.
  - Totals moved into the kicker and the plate's foot; three "how it goes" lines (two on Alterac) under the plate, each shown only with ten matches behind it, the strongest three from a short list.
  - Until ten matches the plate shows every figure (two a place at most) and no lens.
  - Alterac's column at even rows, not at each place's exact height: 17 places don't fit otherwise.
  - The first spread's plain rows became the kicker plus three figures: best field, the guildmate you win most beside, your hour.
  - If the client's wider font overflows, Alterac drops a line first.
- 2026-11-29, round 6:
  - "Won with" rows: won N of M, the rate in rubric above your own rate and ink below, and a bar with a tick at your rate. Nothing under ten matches, which shows as "N so far".
  - Near-circular conditions are shown and marked "weak" rather than cut, for Joe to judge (reverses the data note's cut, at his asking).
  - The box shows the three strongest contrasts, at least one below your rate; the rest scroll. The first spread shows four.
  - The lens gains Won; Time there leaves it.
  - No popup replaces the place tooltip.
  - Recommended Alterac B: the valley fills the left page with the places named on the map; R1 compacted, the shelf as a strip and the Won with box move to the right page above a shorter match sheet, headed "The Record".
  - Warsong gains the best-lost-run gauge on its plate. Arathi and Warsong keep their plate size.
