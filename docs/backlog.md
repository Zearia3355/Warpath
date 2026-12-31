# Warpath backlog

Work nobody is doing yet. Work in progress and checks waiting on Joe are in `open-items.md`.

- Add one entry per bug or idea: who raised it, what happens or what's wanted, and anything known so far.
- When work starts, move the entry to `open-items.md`. When it ships, delete it. When it's declined, move it to the end with the reason.
- **New feature work is parked until Joe un-parks it** ("no scope creep").

## Bugs

Guild sharing inside battlegrounds is an investigation in `open-items.md`.
- `Mugs.lua:3289` (in 3.11.0 too, no error shown): `M.Bound` calls `AskRaids`, a local defined further down, so it stops there at every login. The game is never asked for its raid locks then, and the long-time-away moment never comes (`store.n.seen` is never written). The fix is one line, but it wakes both for the first time, so try it with a raid already cleared. Found 2026-12-30 beside the war table's bug of the same kind.
- Mugs.lua keeps its own list of open windows from the same events as the loot did (3.11.1-test25), so a mailbox that never says it closed also stops its spending moments until a login.
- Spacing test, 2026-12-29, Lethality's save of 14:27: on the Ledger's fourth page ("ledger 4") a "1" sits 4 px from the edge of the right-hand box (10 wanted). It fails the same on 3.11.0 with a later save (2026-12-30, the only failure of 3.12.0's full run), so it comes from his data: likely a death's seal on the calendar's last week, low on its plate.

## Enhancements

### The Guild's War list in a large guild
- From: Claude, 2026-11-29, after Joe asked whether the list gets a scroll bar; Joe: "add both to the backlog, not important now"
- Status: not started
- What: with the guild war log (3.8.6), every guildmate who has ever had a kill or death gets a row on The Guild's War, not only those whose pins reached you. The list shows 8 rows and scrolls past that (`ChronLedgerWilds.lua`, `G.guild.max`). With 100 active players that's a hundred rows in an 8-row window. Cap it (for example the top 20, with a way to show all) before it matters.
- Notes: the scrolling itself is built in 3.8.5 but has never been seen with more than 8 rows in game.

### "As it reached you" rows differ between your own characters
- From: Joe, 2026-11-29, comparing The Guild's War on Lethality and Derelect in 3.8.6-test2 ("Why dont these match across characters in the same guild?"); "Let's backlog that if it ends up becoming an issue"
- Status: not started; only if it becomes a problem
- What: a guildmate with no war log (on 3.8.5 or older) is counted from the pins each character received (`z.gmarks`, per character), so the same guildmate reads 39 and 14 on Lethality and 2 and 1 on Derelect. The Guild's Lands and the hours chart differ the same way. It fixes itself per guildmate once they update; one who never updates stays different.
- Idea: each character copies the old-style pins it holds into the account-wide data at login, and the "as it reached you" rows count from that pool, so all your characters agree. A live pin only reaches the character you're logged in on, so pooling can't double count. It would not make your page match a guildmate's (only the log does), and it adds a little account-wide data, capped as pins are.

### Your own row on The Guild's War
- From: Claude, 2026-11-29 (same conversation; Joe: "add both to the backlog")
- Status: not started
- What: rows are sorted by kills, then fewest deaths, then name, so your own row can sit far down a long list. It's highlighted, but nothing scrolls to it or keeps it in view. Pin it (top or foot of the frame) or open the list scrolled to it.

### Record flight legs as whole routes
- From: Joe, 2026-11-26 (Kalimdor's continent flights around Thunder Bluff and the Crossroads: "I just don't get what the heck is happening in this region visually")
- Status: wanted, needs a design; changes saved data, so Joe agrees the upgrade before it's built
- What: one route should be one leg. Today a flight that strays more than 100 yards (`AIR_SNAP`) from a leg starts a new one, so a few real routes are stored as many fragments (Lethality's Thunder Bluff approach is 9 legs, 1412#1 to #9), each with its own days flown, and the landing circles at a flight master are recorded as tiny legs of their own (1413#3, #27, #28, #30). On a continent that draws as broken pieces starting and stopping, which drawing can tidy (3.8.3) but not join.
- Notes: candidates: legs between flight masters (a flight's start and end are taxi nodes); a wider snap scaled to the map (yards are tiny on a continent); merging existing legs once on upgrade (like the 3.7.12 lane merge, hiding over deleting). The 3.8.3 continent drawing (fitted dashes, tiny legs hidden, one look) stays useful on top. The per-leg diagnostic render that found this is in the 2026-11-26 trail session (each leg its own colour, labelled zone#leg and days flown); worth adding to `render.py` as a layer.

### A clown icon for deaths to mobs
- From: feedback passed on by Joe, 2026-11-24
- Status: needs a design
- What: a pin for dying to a mob would show a clown instead of the grey cross.
- Notes: today it's the raid-marker sheet's cross, desaturated (`TEX_RAID`, texcoords 0.5–0.75, 0.25–0.5; `Map.lua`, pin kind `mob`). Warpath uses only the game's own art, so this needs a Blizzard texture that reads as a clown, with its path checked in the Forever client; no candidate is known yet. Check at normal map size, where pins are small. Falls share the `mob` pin today, so decide whether they get the clown too.

### Smaller items
- **Foes of Note (`Book.Plate`)**: its two tables print on bare paper (Ledger spread 5, left page). Put them on `Book.Plate` (6i), re-laying columns inside a 12 px pad.
- **Reckoning strip size**: in the Reckoning's tight band the Alliance strip draws smaller than the Horde one (`Book.HAND_TIGHT`). To draw both at one size (`hw 112`), move rows 4 px lower (514..644).
- **Own emblems for Forever's 8 dungeons** (Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, Shaper's Terrace, The Drowned City): replace the shared stand-in portal-arch emblem. Instance IDs known from Joe's runs are in `DungeonLore.lua` (`NAMES`); Hall of Thanes, Krol'dok and the Drowned City are still unknown and adopted by name.
- **AB HUD ideas**: resize each AB HUD block on its own (today one grip sets every block's width, 180–320); a "grudge this player" button on the BG HUD.
- **Bar chart style & timescale control**: Joe, 2026-12-17: a better bar style and a control for the time span, across the Ledger's and the Tally's charts. The battleground charts got a Bars/Line toggle in 3.10.
- **Atlas / My Travels / roads**: Joe noted it is "good enough for 3.9 but absolutely not done overall".
- **Warpath page dress-up ideas (D/E/C)** parked: cartographer's legend + printer's device, release seals, What's New frontispiece. (Settings plaques A shipped in 3.10.)
- **Harness:** share renders in `CampaignsRealData` (about 100 s); replay and campaign fixtures that carry class, level, race and guild like `Record.lua`.
- **`z.roadOld`:** drop the pre-3.8 roads kept as a fallback (Joe agreed 2026-11-24; about 0.6 MB on Lethality). It deletes data, so say so in that release's notes.

## Feature requests

### The other battlegrounds
- From: Joe, 2026-11-26. Arathi Basin, its overlay, match history, laurels and its replay have shipped.
- What: pages for Warsong Gulch, Darkspear and Alterac Valley. Every match is already recorded, so the pages will open with history.
- Also picked by Joe and not built: flag carriers in Warsong, healer marks on nameplates, the grudge skull on nameplates inside a match, a victory screenshot, a guild group record.
- Notes: `docs/design/battlegrounds-*.md`. More research (per-place stats, laurels, art) is on branch `claude/bg-data-f1367f`, and the in-game probe on `claude/xenodochial-heisenberg-640dde`. Honourable kills aren't kills: count killing blows from the scoreboard.

### A pin for deaths to the wilds
- From: Joe, 2026-12-15 ("Don't add pins for this yet. I think we will at some point, though, and it's going to have a unique pin different from a PvP death")
- Status: new. The wilds event (3.8.7) already carries the spot, so nothing sent needs to change.
- What: guildmates' and allies' deaths to the wilds as a map pin of their own, unlike a PvP death's.

### What you did in a lingering area, on hover
- From: Joe, 2026-11-25
- Status: needs a design
- What: hovering a lingering area ("zone") shows more than how long you were there: gold looted, items looted, XP gained, and other stats useful while levelling and at end game.
- Notes:
  - Today the hover shows only the visit list and time spent (`z.areas`, visits `{ s, e, t }`).
  - Candidates, per visit or per area: gold gained (money before and after, so vendoring counts unless loot is read separately), items looted (count, best quality), XP gained and mobs killed (XP messages), quests turned in, levels gained, reputation gained, deaths, and PvP kills already on the map. Possibly XP per hour while levelling, rep or gold per hour at end game.
  - Check every event exists and reads cleanly on the Forever client, including in combat, where the game hides values (`ns.Foes.Safe`).
  - Areas are pruned after 24 h, so the stats would go with them. Decide whether anything rolls up into the zone's lifetime totals (the zone-entry chat line, the chronicle).
  - Saved-data size: a few numbers per visit is small, item lists aren't; prefer counts.
  - Keep the tooltip short: a few lines, zeros left out, like the zone-entry line.

### Victory pose in kill screenshots
- From: Joe (deferred backlog)
- Status: needs a test in game
- What: strike an emote on a kill and take the screenshot mid-pose.
- Notes: most unknowns, least payoff. First step before any design: test in game whether an addon can fire an emote on this client without a keypress (fallback: keybind or macro).
  - Approach: emote on the kill, delay the screenshot ~0.5–1 s to catch mid-pose (`cfg.shot.delay` already exists), then caption, banner and sound.
  - Constraints: emotes don't animate while moving, mounted or casting, so skip the pose then; emotes are public, so nearby players see "Joe flexes" and it should be a setting; the default camera shows your back; a delayed shot can miss the corpse.
  - Possible settings: off / on / notable only; which emote, or random; per race.

### Screenshot renamer
- From: Joe (deferred backlog)
- Status: needs a design
- What: give kill screenshots readable names. Addons can't rename files, so this is a small companion program outside WoW. The in-game data it needs shipped in 3.4.
- Notes:
  - Reads SavedVariables (per character and `WarpathGlobal`): each kill's predicted file name, shot number, victim, class, zone, tag, streak, times killed.
  - Output names like `2026-11-20 23.31 - Thrall (Shaman) - Arathi Highlands - Grudge.jpg`, optionally into `Screenshots\Warpath\2026-11\`, or by victim or zone. ISO date first; no Windows-forbidden characters; realm suffix optional.
  - Runs after play, since SavedVariables are only written at logout or `/reload`: manual, scheduled, or a launcher shortcut.
  - Match by time within ±2 s plus shot number (the predicted name can be off by a second).
  - Prefer **copying** into a Warpath folder over renaming, since renaming breaks the hover file name on the map unless written back, which is only safe with WoW closed.
  - Non-kill screenshots untouched. PowerShell (nothing to install) or Python (easier to maintain).

## 3.11 (parked)
- **Grudges banner names shrink slightly before dropping a word** (art director, 2026-12-18): let a banner name shrink up to ~1 pt (5%) before dropping a second word (e.g. `"Savage Druiduser"` 67 px vs `nameW` 66). Needs Joe's OK (changes approved B6 r6 rule).
- **Harness `GetChildren` / `GetRegions` fidelity**: stub `GetChildren` to return frames only and `GetRegions` regions only, like the client (hid the 3.10 cover bug from mocks). Test-only; needs a full run.
- **Chronicle story hooks in `db.life`**: seven Chronicle story hooks (plus personal choices/ribbons toward 4.0).
- **"Closest call" Ledger record review**: `m.hp` is saved at each kill (since 3.8.5), but Lethality had 0 kills with `hp` so far. Recheck saved data after 3.10 play: keep if `hp` arrives, else replace.
- **Spacing check `views()` & Friz re-measure**: share one `views()` between `BookSafe` and `BookSpacing` (covering Guild/Allies/All circle views, Grudges pages after 1st, Campaigns after 3rd, Warpath "so far"); re-measure `GAME_WIDTH` Friz globally (beta3 shot suggested ×1.04–1.07).
- **Home for mug gesture group switches**: `cfg.mugRuns`, `cfg.mugLevels`, `cfg.mugFirsts`, `cfg.mugFriends`, `cfg.mugFell` exist in code, but the Sharing sheet is full (620/650 px). Needs a place in a future Settings pass.
- **My Lands political map improvements** (Joe, 2026-12-18: "Approve for this push. Backlog map improvements further."): small/shut-in lands (Alterac, Deadwind, Moonglade), EK Gilneas unclaimed & zone 2548 name, Teldrassil placement vs Travels roads, busy EK road washes, regenerating TGAs from PC game art.
- **Campaign and dungeon replays: faster between events, with time to read** (Joe, 2026-12-28, after watching the world tour film: "I want to run it at 2x, but then when something happens I want a pause to read it"). The time to read is in (`ReplayRead.lua`, 3.10.6). Left: the stretches between events run faster. The film gets that first; he hasn't clearly felt it in the other replays. Older related work: quicker flights and quiet stretches at 1×, never approved, in the project library at `archive/replay-quiet/round1/replay-quiet.diff`.
- **Mug column glide**: when the mug column closes up after an offer/arrival leaves, glide the block up over ~0.2 s instead of jumping.
- **Plain language for stats** (on hold, Joe 2026-12-20 "skip for 3.10.2"): 145 wording changes ready in Claude's `stat-keeper/plain-language/WORDING.md`. No reminders.
- **Replay world tour of several campaigns** (parked, Joe 2026-12-20 "skipping world tour for now, out of scope"): includes the unapproved `foot.diff` moving Replay/Share to the Campaigns footer.
- **Streak / multi-kill / Slayer / BG laurel mugs items 2–9** (parked, Joe 2026-12-20 "no scope creep"; 5+ kill-streak mugs already shipped in 3.10.2).

## 4.0 (future)
- **Clean sweep in Sunken Temple can't be earned**: Weaver and Hazzas die with Dreamscythe and Morphaz and the game never reports them. `DungeonLore.OPTIONAL` knows; the feat doesn't use it.
- **Campaign page prose (`Chronicler.lua`)**: rework into the scribe's voice (backlogged 2026-12-18).

## Declined and dropped

- Can't be done, 2026-12-22: telling two copies of a dungeon apart by the number in creature IDs (server and zone fields), to replace the 30-minute rule. It worked until about 2026-11-17; from 2026-11-27 on the client gives every creature its own random numbers (Forever Dungeon Journal's saved IDs on both characters, the latest 2026-12-20). No probe needed.
- Declined 2026-11-26: kill pins on battleground maps from scoreboard killing blows. Too much activity in battlegrounds; the map would fill with pins.
- Declined 2026-11-26: lingering areas on battleground maps (which bases you held). Joe doesn't want to muddy the battleground map.
- Not picked by Joe 2026-11-26 for battleground mode: enemy frames (BattleGroundEnemies, Gladius), enemy detection (Spy), incoming calls (BG Defender), honour tracking (HonorSpy).
- Not offered, Claude's judgement 2026-11-26: battle haze across matches (objectives would just colour in), strategy notes on battleground maps (clutter), live team calls or carrier tracking (Capping and BG Defender do it better, and they need messages inside).
- Declined 2026-11-25: roads dimming inside lingering areas (option C for the Plaguelands pile-up). Rendered on Lethality's real trail it barely changed anything; Joe picked trail giving way to roads instead.
- Declined 2026-11-25: a warning when the old Wake addon is loaded. Only Joe ever had Wake or PvPKillShot, so 3.8.3 removes every mention of both from the addon instead.
- Declined 2026-11-22: receiver-side multi-kill counting for guildmates still on 3.6.
- Dropped: map presets.
- Dropped 2026-11-21: the explainer one-pager.

## Previously rejected ideas

Renamed from "Rejected designs — don't revisit" on 2026-11-23, at Joe's request: this is a reference list, not a prohibition. Anything here can be reopened. The reasons are kept because they are findings worth not rediscovering — particularly the first group, which is the same lesson three times over.

**Road looks (2026-11-24).** Cartographer's ink (vanishes on dark maps like Felwood); trodden earth (blends into the map, tiers hard to tell apart); gold rims beyond gold (busy, like rail track); an engraved groove with deeper red-gold (reads as bronze, a lower metal); gems of any shape or arrangement (at normal map size a road is 4–6 px, so stones read as specks, and even spacing looked uncanny). Faction enamel with gold wires lost to a plain streak.

**Roads and shine.** Thicker solid black border; dark border with light rim; soft halo glow; white or cream sheen line with white star glints. All read as *silver* rather than bright gold. The underlying finding: on this map art, lightening toward white reads as a different metal, not a brighter one. Shine has to stay warm.

**Footsteps.** Soft glow or halo behind fresh dots; lifting colour toward a lighter tint — read as a white-ish haze. Footsteps were removed entirely in 3.7.6.

**Trail.** 3.7.5's footsteps with age-based spacing visibly jumped, because spacing was recomputed per redraw from "now". Trail "option 1" (dashes for the whole life, two tones) lost to option 2 in 3.7.6 on renders.

**Zone entry.** Green and red verdict colouring; live or dynamic zone messages (recent sightings, grudge sightings, guildmate deaths); enemy busy hours (judged worthless and removed, with `z.hours` no longer recorded).

**Map.** Hard-edged heat-map zone dots (unattractive in game); a trail heat map, which turned the map into scribbles while questing; 100% permanent map memory.
