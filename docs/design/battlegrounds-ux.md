# Chronicle: a Battlegrounds tab (UX wireframes, 3.9.x)

Started 2026-11-29 to choose a direction for battleground mode's chronicle pages. Nothing here is built. The wireframes are grey-box placeholders, not renders: plain boxes on flat pages, system fonts (a serif stands in for the chronicler's voice) and made-up figures. They draw only the ✔ and ❓ rows of `battlegrounds-data.md`; a small blue "?" marks a figure that waits on an in-game check. Once the direction is settled, the full renders follow the canon (`chronicle.md`), the Ledger's layout rules (`chronicle-ledger.md`) and the Campaigns page (`chronicle-campaigns.md`).

Joe's structure, 2026-11-29: "first spread: table of contents, overall stats; second spread: individual battleground; third spread: another individual battleground; ...; last spread: stats of guild or others you are syncing with."

## Where the work is

- Script: `tools/design/battlegrounds/wireframes.py` (committed). `python tools/design/battlegrounds/wireframes.py` draws round 3; `--round 2` draws round 2. Round 1 is in git history (`affedd3`).
- Output: `tools/out/design/battlegrounds/` (git-ignored). Round 3 files start `r3_`; `r3_contact_sheet.png` has them all. Rounds 1 and 2 are in `round1/` and `round2/`.
- Geometry is the book's own, in render px on the 1092 × 748 design canvas: pages 71–1021 across and 77–699 down, spine at 546, safe content rects 81–502 and 590–1012, the footer row as on the Ledger.

## Joe's decisions (2026-11-29, his words)

- Spreads: **"1B, 2A"**.
- Tab name: **"Tab "Battles" can be titled "BGs" if Battlegrounds won't fit"**.
- Reputation: **"Reputations/rep tracking might be useful to show, maybe with a game estimator for next tier of rep"**.
- Guild spread: **"Nested framed tabs or something?"**
- Round 2's picks: **"Yes, R1 and G1. 1B should have all battlegrounds the game has listed. Also a good opportunity to put a small stat summary on the cards."**
- And: **"This is starting to read like spreadsheets when it's supposed to be fun - how can we add some fun?"**

**Locked:** 1B for the first spread; 2A for each battleground's spread, with reputation as R1 (a block on the left page with the estimator) plus a thin standing bar on each 1B card; G1, nested framed tabs, for the guild spread.

## Not picked

- Round 1: 1A (contents as its own page), 1C (contents as a strip), 2B (map and replay on the left), 2C (list left, chosen match right), the guild layouts 3A and 3B, the tab name "Battles".
- Round 2: reputation R2 (a band across the spread's foot) and R3 (a line under the heading, estimate on hover); guild layouts G2 (one guildmate chosen), G3 (folding sections) and G4 (one wide table across the spine).

## Spread 1 (1B): every battleground, with a summary

`r3_1B_S1_figures.png`, `r3_1B_S2_form.png`, `r3_1B_S3_standing.png`.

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

**Recommended: S2** (Claude's call). It's the only one that tells a story at card size, and the seals are the same mark the match list and spread 1 use (F3), so one sign is learned once. The seals are hand-placed: each sits a touch off the line and differs a touch in size, so the row isn't machine-regular. S1 is the fallback if Joe wants a figure on the card.

## Fun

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

## Recommended combination (Claude's call)

`r3_combo_first_spread.png`, `r3_combo_battleground.png`, `r3_combo_battleground_one_match.png`.

- **F1 + F3 lead:** each left page opens on the chronicler's paragraph; form is shown as seals (S2 cards, the first spread's "Of late"); the first spread trades its Bests for old acquaintances and matches of note.
- **F2, earned only, two tiers:** laurel tags on match rows, a seal shelf on the spread, diamonds on the cards. Nothing faint.
- **F4 on the guild spread;** F5 held back.

Every element replaces one round 2 had, so the pages are no fuller. A battleground's left page (paragraph, five figures, laurels, R1) fills to about y 500 of 654 in the stand-in fonts. The client's Friz is about 12% wider, so the paragraph is capped at four lines, and the figures go before the laurels if it runs over.

## Spread 2 onwards (2A + R1)

- **Left page:** the paragraph (F1), the totals and the battleground's own figures (whatever columns the scoreboard lists: Warsong's flags, Arathi's bases, Alterac's towers and graveyards, Darkspear Islands' unknown), the laurel shelf (F2), then R1.
- **R1, worded as in the data note's section 6:**
  - The faction as a sub-heading, the standing ("Honored", "4,200 / 12,000"), a bar, and "about 14 matches to Revered". On hover: "9 if you win them all, 22 if you lose them all, from your last 17".
  - Before 3 finished matches: "an estimate after 3 matches". Over 20: rounded to the nearest 5. Exalted: "Exalted" and no bar. Nothing gained lately: "Your recent matches gave no reputation here".
  - The estimate averages wins and losses separately (the last 10 of each) and weights them by your win rate over the last 20 (section 6; this replaces round 2's single average over 10 matches).
- **Right page:** every kept match (50 a battleground) in a framed sheet that scrolls: date, result as a seal, length, KB/D ❓, the battleground's column ❓, and a laurel tag where earned. The chosen row gets its written line (F1). Rows whose replay is kept get "play" (round 2).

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

Spread 1 shows every battleground's card as "not yet fought", the Guild card, the record as "none yet", and one chronicler line: "Lethality has not yet taken the field of battle." There are no battleground spreads yet.

## Open questions for Joe (with recommendations)

1. **Card summary:** S1 figures, S2 form, or S3 standing? Recommend S2.
2. **Fun:** the combination above (F1 + F2 earned only + F3, F4 on the guild)? Which to drop if it's too much?
3. **Laurels:** earned only, or unearned shown faintly? Recommend earned only. And is "laurels" the right name (it keeps clear of the game's Honor)?
4. **Members before the sync:** a faded tab with one line, or hidden until the sync lands (the data note's suggestion)? Recommend the faded tab.
5. **F5 epithets:** worth a render, or drop?
6. **Old acquaintances and grudges:** the list needs enemy names off the scoreboard (check 9). If the names can't be matched reliably, drop the list rather than guess? Recommend yes.
7. **"Battlegrounds" or "BGs":** measure first (unchanged).
8. **Healing and damage among the figures,** both ❓: keep both? Recommend yes, for healers (unchanged).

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
