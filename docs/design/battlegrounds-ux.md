# Chronicle: a Battlegrounds tab (UX wireframes, 3.9.x)

Started 2026-11-29 to choose a direction for battleground mode's chronicle pages. Nothing here is built. The wireframes are grey-box placeholders, not renders: plain boxes on flat pages, a system font and made-up figures. From round 2, they draw only the ✔ and ❓ rows of `battlegrounds-data.md`; a small blue "?" marks a figure that waits on an in-game check. Once the direction is settled, the full renders follow the canon (`chronicle.md`) and the Ledger's layout rules (`chronicle-ledger.md`).

Joe's structure, 2026-11-29: "first spread: table of contents, overall stats; second spread: individual battleground; third spread: another individual battleground; ...; last spread: stats of guild or others you are syncing with."

## Where the work is

- Script: `tools/design/battlegrounds/wireframes.py` (committed). Run `python tools/design/battlegrounds/wireframes.py`. Round 1's options are in git history (commit `affedd3`); the script now draws round 2 only.
- Output: `tools/out/design/battlegrounds/` (git-ignored). Round 2 files start `r2_`; `r2_contact_sheet.png` has them all. Round 1's images are in `round1/`.
- Geometry is the book's own, in render px on the 1092 × 748 design canvas: pages 71–1021 across and 77–699 down, spine at 546, safe content rects 81–502 and 590–1012, the footer row as on the Ledger. Tab spans come from `BookChrome.lua` `A.tab`.

## Joe's decisions (2026-11-29, his words)

- Spreads: **"1B, 2A"**.
- Tab name: **"Tab "Battles" can be titled "BGs" if Battlegrounds won't fit"**.
- Reputation: **"Reputations/rep tracking might be useful to show, maybe with a game estimator for next tier of rep"**.
- Guild spread: **"For guild info, looks like we either need to be more creative with the 2-pager space to actually show what we need to do. Nested framed tabs or something?"**

## Not picked (round 1)

- 1A: a contents page as its own left page, with the overall record on the right.
- 1C: the contents as a strip of names, with the record across both pages.
- 2B: the battleground map with a replay on the left page.
- 2C: the match list on the left, with the chosen match in full on the right.
- 3A and 3B (the round-1 guild layouts): replaced by round 2's G1 to G4.
- Tab "Battles": dropped for "Battlegrounds" or "BGs".

## Corrections from the data note

- **The list of battlegrounds varies.** Darkspear Islands may be a fourth (`battlegrounds-data.md`, section 1; check 1 settles it). 1B is drawn with three and with four.
- **Figures the client can't give are gone:** nemesis, carriers slain, captains slain. The client doesn't say who killed you or whom you killed in a match. Objective figures come from whatever columns the scoreboard lists, so Darkspear Islands needs no rules known in advance.
- **The guild spread isn't wholly blocked on the sync.** In round 1 I said the whole spread waited on two unbuilt things. That was wrong. "Fought beside a guildmate, and your record together" comes from your own scoreboards and the guild roster, with no messages. Only each guildmate's *own* matches (the ones you weren't in) need the guild sync (`guild-sync-plan.md`) and messages getting out of battlegrounds (`open-items.md`). The day-one image shows the split.
- **A battleground you've never fought gets no spread** until its first match. Its card on spread 1 is faded with "not yet fought". This adopts the data note's recommendation and replaces my round-1 call (every battleground gets a spread from install). With a variable list of battlegrounds, page numbers can't stay fixed anyway, and empty spreads only add page turns. (Claude's call.)

## Spread 1: 1B, overall record | the fields

`r2_1B_three.png`, `r2_1B_four.png`.

- **Left page:** the overall record:
  - matches;
  - won / lost ❓;
  - left before the end ❓ (shown as "left", outside the win rate);
  - killing blows ❓, deaths ❓, honourable kills ❓;
  - time in battlegrounds;
  - time dead.

  Then bests: most killing blows ❓, most healing ❓, longest life ❓, fastest win ❓, best win streak ❓. Damage could replace healing, or join it; both are ❓.
- **Right page:** a card per battleground, plus a card for the Guild.
  - Each card shows the battleground's name, matches, won %, killing blows, and its faction's standing as a thin bar.
  - Clicking a card turns to its spread.
- **Card heights:** three battlegrounds get 104 px cards; four get 87 px. Five would get 72 px, too tight for a name, a figures line and a bar. **At five or more, the cards keep their size inside a framed sheet that scrolls** (Claude's call). They don't shrink, and they don't move to two columns.
- **Reputation on spread 1:** only the thin bar inside each card. There's no separate "standing with each" block: it would repeat the cards (Claude's call).

## Spread 2 onwards: 2A, one battleground, with reputation

Warsong Gulch is drawn.

- **Left page:** totals, then the battleground's own block, then bests:
  - Warsong Gulch: flags captured, returned, time carrying (all ❓);
  - Arathi Basin: bases assaulted and defended;
  - Alterac Valley: towers and graveyards assaulted and defended;
  - Darkspear Islands: whatever columns the scoreboard lists.
- **Right page:** every kept match, up to 50 a battleground, in a framed sheet that scrolls. Columns: date, result ❓, length, KB/D ❓, the battleground's column ❓, damage ❓, guildmates with you ❓.
  - A "play" mark sits on the rows whose replay is kept (the last 5). It plays on the battleground map, not in the book.
- **The reputation estimator:**
  - It reads "about N more matches to {next tier}". N is the reputation still needed, divided by the average gain per match in that battleground over your last 10 matches there.
  - The gain is your standing after a match minus before it.
  - It shows nothing until 3 matches have a measured gain.
  - The number of matches is a Claude's call; it's ❓ until standing is checked as readable around a match. Marks of Honor and honour stay out (honour tracking wasn't picked).

Placements:

- **R1, a block on the left page** (`r2_2A_rep_R1_block.png`). Under the bests: the faction as a sub-heading, the standing ("Honored"), points in the tier, a bar, and the estimator line with its basis ("300 a match, of late").
  - Favours: always seen, beside this battleground's own record, with room for the estimate's basis.
  - Costs: the left page is full, with rows at 23 px. A battleground with a longer objective block (Alterac Valley's four figures) loses a best or tightens further.
- **R2, a band across the foot of the spread** (`r2_2A_rep_R2_band.png`). One framed band over both pages, above the footer: the standing left of the spine, the estimator right.
  - Favours: every figure keeps its room, and the band reads as "this field's standing".
  - Costs: the match sheet loses about 4 rows, and the band crosses the spine, as G4 does. It's also one more framed thing on the page.
- **R3, a line under the heading** (`r2_2A_rep_R3_heading.png`). A second kicker, "SILVERWING SENTINELS · HONORED", with a thin bar; the estimate is in its tooltip.
  - Favours: costs no figures and no rows.
  - Costs: easy to miss, and the estimator, the part Joe asked for, needs a hover.

**Recommended: R1, plus the thin bar on 1B's cards** (Claude's call). The estimator is the point of the feature, so it has to be on the page, not in a tooltip (that rules out R3). R1 keeps reputation with the battleground it belongs to. R2 crosses the spine and costs the match list, the part of the spread that grows. If Alterac Valley's left page overflows in the real layout, its bests drop to two rows rather than the block moving.

## Last spread: the guild

All four options keep every guildmate who fought: none is dropped by a cap (a missing row reads as a lost feature). Overflow scrolls inside a framed sheet, never onto more pages.

- **G1, nested framed tabs: Joe's idea** (`r2_guild_G1_nested_tabs.png`). Each page holds one framed sheet with small paper index tabs on its top edge.
  - **Left:** the guild for All or one battleground. Columns: matches, won, KB and that battleground's own figure; you pinned on top.
  - **Right:** Beside you / Records / Bests. Beside you shows matches with a guildmate, won together, the best group, then each guildmate with matches together, won and last.
  - **At once:** one table and one panel. **One click:** another battleground or panel. Row tooltips carry the rest.
  - **10 guildmates:** fits. **50:** the sheet scrolls. **200:** the sheet scrolls; only those who have fought are listed, and the kicker says how many ("10 of 42 have fought").
  - **Tab states:** the chosen index tab is the sheet itself, paper-coloured and joined to it with no edge between. The others sit behind it, darker, with faded labels. Hover darkens the label only. Nothing is raised or lit, so the chosen tab can't read as a lit button (Joe's toggle rule). Small paper tabs fixed to a sheet inside the page can't pass for the book's bookmarks above the cover.
  - **Costs:** a second tier of tabs inside a tabbed book. Two sets of tabs on one spread is the most "web page" of the four, and each page's tab row costs about 24 px.
- **G2, one guildmate chosen** (`r2_guild_G2_chosen_guildmate.png`), as Grudges and My Lands do it.
  - **Left:** every guildmate who fought, with matches and won %, and a pointer on the chosen one.
  - **Right:** that guildmate's page: beside you, their battlegrounds in a small table, their bests.
  - **At once:** everyone's headline and one person in full. **One click:** another person.
  - **Size:** 10, 50 or 200 just scroll the list; the right page never grows.
  - **Favours:** an interaction Joe already approved, and it scales best.
  - **Costs:** comparing guildmates on any figure but the list's two is impossible without clicking through them.
- **G3, folding sections** (`r2_guild_G3_folding.png`), as Deeds does on Campaigns.
  - **Left:** a section per battleground. One is open, the rest folded to a heading with a summary ("6 guildmates · won 49%").
  - **Right:** Beside you, Records and Bests, folding the same way.
  - **At once:** every heading's summary and one open section per page. **One click:** unfold another.
  - **Size:** 10 fits open; at 50 or 200 the open section scrolls inside the sheet while the folded headings stay put.
  - **Costs:** one section open at a time (Claude's call), so it shows less at once than G1. Folding a list into headings also hides rows, which Joe has read as lost before.
- **G4, one wide table across the spine** (`r2_guild_G4_wide_table.png`). A single sheet over both pages: a row per guildmate, matches and won % for each battleground, killing blows, and matches beside you. Column heads sort.
  - **At once:** everything, comparable. **One click:** nothing (detail is in tooltips).
  - **Size:** 10, 50 or 200 scroll.
  - **Costs:** a table through the gutter reads as a spreadsheet, not a book. There's no room for each battleground's own figure. A fifth battleground doesn't fit.

**Recommended: G1, nested framed tabs** (Claude's call), drawn as above. It's the only option that shows a real comparison (everyone, by battleground) and a second view (beside you, records, bests) at the same time, in two pages. It also keeps every row. G2 is the fallback if Joe finds two rows of tabs too busy in a render: it's calmer and already approved in the book, but it gives up comparison. G4 fails the "a book from Azeroth" rule.

### G1 on day one and when empty

`r2_guild_G1_dayone_empty.png`.

**Works on day one,** from your own scoreboards and the guild roster:
- the Beside you panel;
- in the left table, "together" and "won together" for each guildmate who fought beside you.

**Waits for guild sync:**
- the left table's "their own" figures, shown as a dash until then;
- the Records and Bests panels. Their tabs are there from the start. Chosen, each says in the chronicler's voice: "Guildmates' own battles reach Lethality once guild sharing carries them."

**Empty states** keep the frames and column heads, with one line each:
- no match beside a guildmate yet: "Lethality has not yet fought beside a guildmate.";
- no guild: "Lethality rides with no guild.";
- no match at all: every spread shows "none yet", as on the Ledger.

So the guild spread can ship with 3.9.0. It's thinner until the sync lands, but nothing on it is broken.

## The tab strip

`r2_tabs.png`. Measured spans: the right tabs must fit 675–1041 (366 px), and a tab is at least 110 px. Widths are estimated at about 8.4 px a character, plus 12% for the client's wider Friz, plus 19 px padding each side.

- **"Battlegrounds"** in full, first right of the plate: about 391 px for the right group, roughly 25 px over. `LayTabs` only closes gaps (to 4 px), and that still leaves it over.
- **"BGs"**: fits easily (about 349 px).

**Recommended:** measure "Battlegrounds" in game with `GetStringWidth`; the estimate is close enough that it could fit. Use "Battlegrounds" if it fits, else "BGs" (Joe's wording). Either way the sixth tab needs its own chosen-tab art piece in `chrome.tga` (`A.tab.on`).

## Moving between spreads

As on the Ledger:
- the game's page-turn arrows at the foot, with the next spread's name beside each, and "page N of M";
- the pages don't wrap;
- the mouse wheel scrolls the sheet under the cursor and never turns pages;
- the tab reopens on the spread you left, until a `/reload`.

Spread 1's cards jump straight to a battleground or the guild. M is 2 plus the number of battlegrounds fought.

The character / All characters control (the Ledger's segmented T1) is on spreads 1 to the last battleground. On the guild spread "All characters" is disabled: characters can be in different guilds.

## Before any match is recorded

- Spread 1 shows the record with "none yet", every battleground's card faded "not yet fought", and the Guild card.
- One chronicler line: "Lethality has not yet taken the field of battle."
- No battleground spreads yet, so the book has two spreads: the contents and the guild (in its empty state).

## Open questions for Joe (with recommendations)

1. **Reputation placement:** R1, R2 or R3? Recommend R1, plus the thin bar on 1B's cards.
2. **The estimator's basis:** last 10 matches in that battleground, nothing shown before 3? Recommend yes. A rate over all time would lag behind gear and team changes.
3. **Guild layout:** G1 (your nested tabs), or G2 if two tab rows read busy? Recommend G1; judge it again at render stage.
4. **A spread for a battleground never fought?** Recommend no: a faded card on spread 1 and no spread until the first match. This reverses my round-1 call.
5. **Five or more battlegrounds on spread 1:** the cards scroll in a framed sheet at a fixed size? Recommend yes.
6. **"Battlegrounds" or "BGs":** measure in game first? Recommend measuring, using the full word if it fits.
7. **Healing and damage among the bests,** both ❓: keep both, or one? Recommend both if the scoreboard gives them, since healers otherwise have nothing on the page.
8. **Per character or account-wide:** per character by default, with the Ledger's toggle? Recommend yes (unchanged from round 1).
9. **The guild spread's Records and Bests before the sync:** ship them with the waiting line, or hide the tabs until the sync is built? Recommend shipping with the line. Hiding them now and adding them later moves the tab row.

## Decision log (Claude's calls, for Joe's veto)

- 2026-11-29, round 1: recommended 1B, 2A (both picked), 3A and T-A (superseded).
- 2026-11-29, round 2:
  - R1 for reputation, with the thin bar on 1B's cards and no separate standing summary on spread 1.
  - The estimator's basis: the last 10 matches in that battleground, nothing shown before 3.
  - G1 for the guild spread.
  - No spread for a battleground never fought (replaces round 1's "every battleground gets a spread").
  - Cards scroll in a framed sheet from five battlegrounds.
  - G3 opens one section at a time.
