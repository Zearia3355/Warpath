# Chronicle redesign: status (paused 2026-11-28)

**Resumed and released on 2026-11-28 as 3.8.5.** After the pause below, a review and mock-ups (git-ignored, `tools/out/design/review2/`) led to a new look, built as test7 and fixed from Joe's screenshots through test10. What changed and who decided it is in `docs/how-it-works.md` (Chronicle, and the 2026-11-28 rows of the decision log). The rest of this file is the state at the pause.

Where the 3.8.5 chronicle redesign stands, page by page, after six test builds, and what each session did. The plan and phases are in `chronicle-build-plan.md`, the settled designs in the other files in this folder.

**Paused by Joe on 2026-11-28** after checking 3.8.5-test6 in game ("Let us pause for now").

## At a glance

- **Branch:** `chronicle` (pushed), last commit `3de3d88` plus this status. 70 commits ahead of `main` (51 without merges): 51 files changed, +16,136 / −1,643 lines.
- **In Joe's game:** **3.8.5-test6** (installed by script; backup `tools/out/savedvars-backup-2026-11-28-3.8.5-test6/`).
- **Tests:** 382 pass with Joe's real characters (`WARPATH_WTF` set); `check.py` clean. The heaviest file is `ChronGrudges.lua` at 90/200 top-level locals.
- **Shipped assets:** `Art/book/` (2.5 MB, our own MIT art) and EB Garamond Italic and Bold in `Fonts/` (1.3 MB, OFL).
- **Not released.** 3.8.5 is still a test series. What's left before release is listed under "Before release".

## The pages, as seen in game

Each line says what Joe has seen in game and in which build. "Not seen in game" means only renders have checked it.

### The book (all tabs)

| Part | State | Seen in game |
|---|---|---|
| Book art (leather, corners, page stack, parchment, burn) | Done | test2 onward |
| Bottom corners under the page stack, foot fanned 75%, soft stack shadow (Joe: "all 7", the margin, "S1 soft") | Done | test4 onward |
| Five tabs, 92 units; unselected tabs 3 px taller for room above the label (Joe) | Done | test4 onward |
| Fonts: EB Garamond loads late on Forever; strings start in a game font and switch once loaded (`Book.Face`, `Book.Refont`) | Done | test2 onward |
| Small caps drawn as runs and measured in context (no gap after R) | Done | test6 (Joe's shots) |
| Per-page safety: a failing page prints one line, keeps its error in `WarpathGlobal.bookErrors`, and the rest of the book works | Done | test2's `/reload` showed it working |
| Morpheus's "8"-like capital S | Kept as the game draws it (Joe: "Keep Morpheus's S, it's fine") | — |

### Campaigns

| Part | State | Seen in game |
|---|---|---|
| Chronicler prose (zone by zone, names in class colour with tooltips, sunk drop cap) | Done | test4 onward |
| Prose at 16 on 20, the route map fixed above the footer (Joe: "B"); a guard drops the latest fighting sentences if a night could still reach the map | Done | test5 and test6 |
| Route map (world art printed in sepia, dashed road, crosses ×N, ring and flag) | Done | test5 (sepia since the print fix) |
| Deeds and Losses (folding zones, class tiles, gilt bands, raised rare tags), The Reckoning, Share, footer, "show N quiet" | Done | test4 onward |

### Grudges

| Part | State | Seen in game |
|---|---|---|
| List sheet (tiles, display names, tallies, ribbon), account, note, global encounter log, Waypoint and Forgive | Done | test5 (Lethality's four grudges) |
| Day headings with room above them | Done | test5 |
| Empty page (E1), a busy list, the note editor, Forgive | Built and tested in the harness | **Not seen in game** |

### Ledger (seven spreads)

| Spread | State | Seen in game |
|---|---|---|
| 1 The Tally / Records | Done; new counters record (Flights taken shows 2) | test5, test6 |
| 2 The Hours / The Calendar | Done | test5 |
| 3 Classes Slain / Classes That Slew | Done | test5 |
| 4 My Lands (continent prints, marks, list, chosen land) | Done; prints sepia, Eastern Kingdoms crop from the client's rects, figures apart | test6 |
| 5 Foes of Note / Who They Were | Done; long names cut before the guild; "Struck down" per character with dates | test5, test6 |
| 6 The Wilds / Where the Wilds Strike | Done; causes record from 3.8.5 (34 earlier deaths show as "Not recorded") | test5 |
| 7 The Guild's War / The Guild's Lands | Done | test5 |
| Toggles as a segmented control (Joe: "T1"): the chosen half a pressed-in well drawn by Warpath, the other the game's raised button | Done | test6 ("they now read as toggles") |
| "Only {Name} has opened the chronicle since 3.8.5." line | Done | test5 (Derelect) |

### Warpath tab

| Part | State | Seen in game |
|---|---|---|
| Welcome (three states), the teaching map and its eight-row key, map button line, Guild sharing | Done | test5 (update and later states) |
| What's New on one scrolling sheet, newest first, new releases marked, "read before" divider | Done | test4 onward |
| First-install state | Built and tested | **Not seen in game** |

### Settings

| Part | State | Seen in game |
|---|---|---|
| Six sections, smaller sub-settings, greying, whole-label clicks, Restore defaults | Done | test4 (all six sections) |
| Caption preview built by the real kill-card code over the Arathi Basin loading screen | Done | test4 |

## Open items

- **Kalimdor label:** in test6 the "Mount Hyjal" label lands across Felwood's ring (the figures are apart now, the label isn't). Owner: the Ledger session.
- **Caption preview backdrop:** Arathi Basin or Warsong Gulch is Joe's to choose (Arathi Basin is in now).
- **Not yet seen in game:** Grudges' empty page, a busy grudge list and the note editor; the Warpath tab's first-install state; the Ledger's account view with more than one character's summary; the corner shadow and every page at a full restart on another character.
- **Earlier wiring questions still open:** Flights' "kept for" length seems to draw nothing (flights draw only as legs); merging "First Last" and "First-Last" grudge keys (a migration, needs Joe's agreement; display-only today).

## Before release (3.8.5)

1. Joe's sign-off on the open items above.
2. `docs/how-it-works.md`: the chronicle's feature state and the decision log, with every "Claude's call" listed below.
3. `CHANGELOG.txt`: drop "(in progress: test builds)" from the 3.8.5 header; check the entry against the final build. `NEW_IN` 3.8.5 is written.
4. Merge `chronicle` into `main`, run the release checklist in `CLAUDE.md`, tag `3.8.5`.
5. Afterwards: remove the probe branch and worktree (`chronicle-probe`), and the session worktrees.

## Joe's decisions in this series (quoted)

| Date | Decision |
|---|---|
| 2026-11-27 | EB Garamond downloaded ("Yes, start"); release as 3.8.5 ("Yes, 3.8.5") |
| 2026-11-28 | Bottom corners under the pages, fan 75%, soft shadow ("all 7", "S1 soft"; top corners "look fine already") |
| 2026-11-28 | More margin above the unselected tabs' labels |
| 2026-11-28 | Morpheus's S kept ("Keep Morpheus's S, it's fine") |
| 2026-11-28 | Campaigns prose at 16 on 20 ("B") |
| 2026-11-28 | Toggles as a segmented control ("T1"), after "do NOT look like toggles, but buttons" |

## Claude's calls (for Joe's veto; also in the page specs)

- Conversion: the book sits at (20.5, 40.4) on the design canvas, 1.2 px per unit; the specs' formulas were corrected to it.
- Class icons from `Interface\Icons\ClassIcon_*`.
- One-zone campaign titles "The Skirmish" / "in Felwood"; numbers in words up to 999; phrases for 35 more zones.
- Bloodbath counts `mk == 5` (a chain counts once); "Longest streak" uses the latest time the best was reached; corpse run vs spirit healer by distance at unghost (100 yd).
- "Struck down" lists each character's own killers (the spec used the account-wide list, which showed another character's killers).
- Guildmates' pins hide with their parent layer; sharing off hides guild marks and guild deaths on dangerous ground, keeping the data.
- Long-night guard on Campaigns (drops the latest fighting sentences, ends on the reckoning).
- Small caps with tracking only between runs; letterspaced kickers placed letter by letter from run widths.
- The page-safety net and `WarpathGlobal.bookErrors`.

## What the sessions did

Every session worked on its own branch cut from `chronicle`; the orchestrator reviewed each (code, tests run again with Joe's characters, renders against the settled designs) before merging. Branches are kept; none were pushed except `chronicle`.

| Session | Branch | Result |
|---|---|---|
| Probe (this session) | `chronicle-probe` | 3.8.4-probe1: proved addon textures and fonts, class icons, gradients, masks, MOD, map art, loading screens, rotation and the Ledger's APIs on Forever. Never released. |
| Book renderer | `claude/chronicle-renderer-53d1f0` | `render.py --book` with `--beside`/`--onion`; measured the book's real position (2–4 px off the specs' guess). Later taught the client's rules for masks, MOD/ADD and button templates. |
| Book art | `claude/chronicle-art-dac0d1` | `tools/art/` generator; the book as one 1024² RLE TGA (2.4 MB), shadows and mask. |
| Chronicler | `claude/chronicle-chronicler-21e2a7` | `Chronicler.lua`, word for word with the approved samples; `ns.DisplayName`, number and date words. |
| Ledger data | `claude/chronicle-ledger-data-44878f` | The new recordings and `Ledger.lua` (stats, summaries, account view), tested against Joe's snapshot figures. |
| Settings behaviour | `claude/chronicle-settings-behaviour-97ea54` | Split layers, sharing off hides guild marks, lengths under their layers, kill-card refactor, grudge wording. |
| Book kit + Campaigns | `claude/chronicle-kit-650362` | `Book.lua`, the file split, five tabs, the Campaigns page and its spec; later the font, bold-twin, small-caps and print fixes and option B. |
| Warpath page | `claude/chronicle-warpath-page-a5a7d2` | The Warpath tab; `Map.lua`'s looks shared with the key (`ns.MapLook`); fixed a dash loop that could hang. |
| Grudges page | `claude/chronicle-grudges-page-709fcb` | The Grudges tab (R2a, E1); day-heading spacing. |
| Settings page | `claude/chronicle-settings-page-b220c5` | The Settings look and the live caption preview. |
| Ledger pages | `claude/chronicle-ledger-pages-60df4c` | The seven spreads; test4/test5 fixes; toggle options and T1. |

### What in-game testing found that renders missed

Each of these passed every test and looked right in renders, then failed in game. Each is now modelled in the harness so a test catches it.

| Build | Found in game | Cause |
|---|---|---|
| test1 | The book broke on opening | `SetFont` with an addon font returns false until loaded and leaves no font; a bold twin was created with `GetDrawLayer()`'s sublevel as its template ("inherited node \"0\"") |
| test4 | Gaps after "r" in small caps | the client measures Morpheus's R wider than it draws it |
| test4 | Dark olive map prints | on Forever MOD ignores a mask and a masked ADD draws nothing |
| test4 | Text running into pictures and gutters | Friz is ~12% wider than the design's stand-in; EB Garamond wider than the design's Garamond |
| test5 | Both toggle halves red | the game's button template keeps its own art whatever state the code sets |

The lesson for the remaining work: a render proves geometry and colour, not how the client treats fonts, masks, blends or templates. Check those in game early.
