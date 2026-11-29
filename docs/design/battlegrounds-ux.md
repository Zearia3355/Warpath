# Chronicle: a Battlegrounds tab (UX wireframes, 3.9.x)

Written 2026-11-29 to choose a direction for battleground mode's chronicle pages. Nothing here is built or settled. The wireframes are grey-box placeholders, not renders: plain boxes on flat pages, a system font, made-up figures from the backlog's stat list (`docs/backlog.md`, "Battleground mode"). The figures a battleground can actually give are being worked out separately (`docs/design/battlegrounds-data.md`, written in parallel and not read for this note). Once Joe picks a direction, the full renders follow the canon (`chronicle.md`) and the Ledger's layout rules (`chronicle-ledger.md`).

Joe's structure, 2026-11-29: "first spread: table of contents, overall stats; second spread: individual battleground; third spread: another individual battleground; ...; last spread: stats of guild or others you are syncing with."

## Where the work is

- Script: `tools/design/battlegrounds/wireframes.py` (committed). Run `python tools/design/battlegrounds/wireframes.py`.
- Output: `tools/out/design/battlegrounds/` (git-ignored). `contact_sheet.png` has every option side by side.
- Geometry is the book's own, in render px on the 1092 × 748 design canvas: pages 71–1021 across and 77–699 down, spine at 546, safe content rects 81–502 and 590–1012, the footer row as on the Ledger (arrows at 74 and 995, toggle at 250, "page N of M" at 801). Tab spans from `BookChrome.lua` `A.tab`.

The tab has five spreads, assuming the client has three battlegrounds (Warsong Gulch, Arathi Basin, Alterac Valley): **1 Contents · 2 Warsong Gulch · 3 Arathi Basin · 4 Alterac Valley · 5 The Guild.** If the data session finds more, each adds a spread.

## Spread 1: contents and overall record

- **1A, contents page | overall record** (`s1_A_contents_page.png`). Joe's structure as stated. Left: one row per battleground and one for the guild, each turning to its spread. Right: the overall record and bests. Favours: the book's table of contents reads as a book. Costs: three or four rows fill half a page and leave most of it empty; to fill it, each row grows a line of figures (matches, win rate), which the right page and each battleground's spread repeat.
- **1B, overall record | the fields** (`s1_B_record_and_cards.png`). The contents list becomes content: one framed card per battleground with its headline figures (matches, won %, killing blows, best), and a card for the guild. Clicking a card turns to its spread. Left: the overall record and bests, with room for one chart (won by faction or by month). Favours: no half-empty index; the cards compare the battlegrounds at a glance, which is what a contents page here is really for. Costs: a few figures appear twice (card and spread); the cards are a new kind of box on the book.
- **1C, a contents strip | the record across the spread** (`s1_C_contents_strip.png`). The contents shrink to a line of names under the heading. Both pages then hold figures: the record and bests left; won and lost by battleground, by faction, and the last five matches right. Favours: the most figures. Costs: a row of names in boxes is a new control that can easily read as tabs or toggles (Joe's toggle rule); the strip is the weakest navigation of the three.

**Recommended: 1B** (Claude's call). With three battlegrounds, a contents list is not worth half a page on its own (see Pushback). 1B keeps Joe's idea, the first spread is where you choose a battleground, while giving the list a job. The bests and the overall record stay together on the left, as on the Ledger's Tally.

## Spread 2 to 4: one battleground (Warsong Gulch drawn)

- **2A, figures | recent matches** (`bg_A_figures_and_matches.png`). Left, as reckoning rows: matches, won/lost, killing blows, deaths, time dead; then the battleground's own block (Warsong Gulch: flags captured and returned); then bests. Right: every match in one framed sheet that scrolls (date, result, length, KB/D, flags, nemesis). A row's tooltip holds the rest of that match (grudges met, graveyard used most). Favours: one spread holds everything, it reads like the Ledger, nothing new to learn. Costs: no room for a map; a match's full details only appear on hover.
- **2B, map and figures | bests and matches** (`bg_B_map_and_matches.png`). Left: the battleground map, playing the chosen match's replay (your path only: pins and lingering areas on battleground maps are both declined), over a strip of totals. Right: bests and the match list; choosing a row plays it. Favours: the replay, which Joe called "amazing", gets a home in the book. Costs: half the spread for a map that is empty for all but the last few matches (replays are kept only for a few); a battleground map drawn inside the book is a new drawing surface (today's replay draws on the world map).
- **2C, matches | the chosen match** (`bg_C_matches_and_match.png`). The backlog's "page per match" folded into the spread. Left: a header of totals, then the match list filling the page. Right: the chosen match in full (result, length, KB, deaths, flags, time dead, nemesis, grudges met), with its replay map if kept. Favours: match history first, each match readable without hovering. Costs: totals and bests shrink to a header line and one box, so the spread stops being "this battleground's record".

**What differs per battleground:** only the middle block of the left page (and one match-list column).
- Warsong Gulch: flags captured, flags returned, (carriers slain, if readable).
- Arathi Basin: bases assaulted, bases defended (most held at once, if readable).
- Alterac Valley: towers and graveyards assaulted and defended (captains slain, if readable). Alterac Valley matches run long, so "fastest win" means little there; "longest life" means more.

**Recommended: 2A** (Claude's call), with the replay started from a match row (a small play mark on rows that still have one) on the world map, where replay already draws, not inside the book. That keeps the battleground spread a record and costs no new drawing surface. If Joe wants each match readable without hovering, 2C is the better second choice than 2B.

## Spread 5: the guild

- **3A, guildmates table | fought together** (`guild_A_table_and_together.png`). Like the approved Guild's War. Left: a sheet with one row per guildmate, you marked (matches, won %, killing blows, best). Right: matches fought beside a guildmate and won together, the guild's win rate per battleground, and guild bests. Favours: matches the Ledger's Guild spread Joe already approved. Costs: see Pushback, it depends on two unbuilt things.
- **3B, standings per battleground** (`guild_B_standings.png`). A short standing per battleground, each ranked by the figure that suits it (flags in Warsong Gulch, bases in Arathi Basin, killing blows in Alterac Valley), you always listed. Favours: comparisons that mean something per field. Costs: the guildmate list is split three ways and capped, so someone who isn't top four in anything disappears, which reads as a lost row.
- **Empty states** (`guild_empty_states.png`). The same frames as the full spread with faint, empty sheets (column heads only) and a chronicler line: sharing off ("Lethality shares nothing with the guild, so nothing of theirs is written here", with "Settings > Sharing" as a text link, not a button); nothing received yet ("Guildmates need Warpath 3.9 or later").

**Recommended: 3A** (Claude's call), with the empty states as drawn. Like the Ledger's Guild spread, it is this character only; "All characters" is disabled there.

## The tab strip: a sixth tab

Measured from `BookChrome.lua`: tabs are at least 110 px wide (label + 19 px padding each side), 8 px apart (closing to 4 if they must). The left group must fit 36–415 (379 px), the right 675–1041 (366 px). Today: left ~359 used, right ~230. Label widths below are estimates (about 8.4 px a character, plus 12% for the client's wider Friz); measure in game before deciding (`tabs_sixth_tab.png`).

- **T-A, "Battles" first right of the plate:** fits (right ~349 / 366). Costs: the right group was the book's own pages (Settings, Warpath); a war page joins them.
- **T-B, "Battlegrounds" in full on the right:** about 25 px over by the estimate. It would only fit by shrinking every tab, which `LayTabs` doesn't do (only the gaps close).
- **T-C, four on the left beside the other war tabs:** about 86 px over. Does not fit.
- **T-D, Settings folded into the Warpath tab, "Battlegrounds" in full on the right:** fits easily. Costs: undoes the approved five-tab structure and gives Warpath two jobs.

**Recommended: T-A** (Claude's call). It's the only option that fits without changing an approved tab. A sixth tab also needs its own chosen-tab art piece in `chrome.tga` (`A.tab.on` has one per tab).

## Moving between spreads

As on the Ledger: the game's page-turn arrows at the foot with the next spread's name beside each ("Contents", "Warsong Gulch", … "The Guild"), "page N of 5", no wrap. The first spread's cards (1B) jump straight to a battleground or the guild; every other spread's left arrow eventually returns to Contents. Mouse wheel scrolls the sheet under the cursor and never turns pages. The tab reopens on the spread you left until a `/reload` (memory only, as the Ledger). The character / All characters control (T1) sits in the footer on spreads 1 to 4; on the guild spread "All characters" is disabled.

## Before any match is recorded

Every spread exists from the first install, with its frames, so page numbers never shift and nothing looks lost. Values read "none yet" as on the Ledger; sheets are empty with their column heads; spread 1's cards say "no matches yet". One chronicler line on spread 1 (for example: "Lethality has not yet taken the field of battle."). Battlegrounds the character has never entered get their spread anyway (Claude's call: fixed pages and fixed page numbers; the alternative, adding spreads as you play, moves "The Guild" around).

## Pushback on the structure

1. **The contents spread is thin with three battlegrounds.** A table of contents earns a page when there's a lot to find. Here there are four destinations, and the arrows already reach them in at most four turns. A bare list would leave most of the left page blank, so it has to carry figures, and then it's really 1B. Keep the idea (choose a battleground from the first spread), drop the "contents page" as a separate thing.
2. **The guild spread can't show real figures until two unbuilt things land.** Guildmates' battleground figures have to leave the battleground as messages, and today guild messages from inside battlegrounds don't reach anyone (the open investigation in `open-items.md`). They also need a new "match" event in the planned guild log (`guild-sync-plan.md`, only kills and deaths today). Until both exist, spread 5 shows its empty state to everyone, so as built today it would read as broken. Recommendation: design it now, and in the build either ship 3.9.0 without spread 5 or hold the whole tab until the sync is in. Joe's call, below.
3. **Match history on the battleground spread will grow without end.** One row a match for years is fine in a scrolling sheet, but saved data matters (Lethality's saved data is already about 3 MB). Recommendation: keep every match's summary row (a few numbers), keep replays for the last few only (as the backlog says), and fold matches older than a year into totals if size becomes a problem.
4. **"Win rate" needs the winner,** which the backlog lists as unverified on this client (`GetBattlefieldWinner`, `PVP_MATCH_COMPLETE`). If it can't be read, every "won" figure on these wireframes goes. The data session should settle this before any render.
5. **Overlap with the Ledger.** Battlegrounds record nothing today, so the Ledger's Tally won't double-count. But once matches are recorded, decide whether the Ledger's figures ever include battleground killing blows (recommendation: no; honourable kills especially would swamp it, as the backlog's risks note).

## Open questions for Joe (with recommendations)

1. **Is the first spread's contents list worth half a page, or should it be cards or a strip?** Recommend cards (1B).
2. **Per character or account-wide?** Recommend per character by default, with the Ledger's T1 control for "All characters" on spreads 1 to 4. Battleground records are personal, and the control already exists.
3. **Does match history belong on the battleground spread or on its own?** Recommend on the battleground spread (2A), as a scrolling sheet with tooltips. A separate match page would bring back pagination, which the one-spread rule avoids.
4. **Where does match replay live?** Recommend on the world map, started from a match row, not drawn inside the book (2B's cost).
5. **The guild spread before sync works:** ship without it, ship with the empty state, or hold the tab? Recommend shipping the battleground spreads first and adding spread 5 with the guild sync.
6. **Tab name and place:** "Battles" right of the plate (T-A)? Recommend yes, after measuring "Battlegrounds" in game; if it fits, use the full word.
7. **Battlegrounds you've never played:** a spread anyway (fixed pages), or only once you've played one? Recommend always (Claude's call above).
8. **Does Alterac Valley get its own bests** ("longest life" over "fastest win")? Recommend yes, picked per battleground once the data note says what's readable.
9. **Others you sync with:** Joe said "guild or others you are syncing with". Friends aren't built (the guild sync plan's "circles" allow them later). Recommend the spread is titled for the guild now and grows a circle choice when friends exist.

## Decision log (Claude's calls, for Joe's veto)

- 2026-11-29: recommended 1B, 2A, 3A, T-A, as above.
- 2026-11-29: every battleground has a spread from the first install, so page numbers never shift.
- 2026-11-29: replay from a match row plays on the world map, not inside the book.
- 2026-11-29: five spreads assumed (three battlegrounds); the count follows the data note.
