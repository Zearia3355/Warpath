# Warpath backlog

Future work that nobody is building yet: reported bugs, enhancements to existing features, and new feature ideas. Work in progress and release checks live in `open-items.md`; shipped behaviour lives in `how-it-works.md`.

## How to use this file

- **Add** an entry under the right heading, newest at the top of its section. Use the template below; one entry per idea or bug.
- **Bugs** are things that behave wrongly today. **Enhancements** change or tune an existing feature. **Feature requests** are new things.
- **When work starts**, move the entry to `open-items.md` (under its release or rework) and delete it here. Don't keep two copies.
- **When an idea is declined or dropped**, move it to "Declined and dropped" with the date and the reason, so it isn't rediscovered.
- `From` says who raised it: Joe, a guildmate (by character name), the test harness, or Claude ("offered, not asked for").

- **Keep it honest.** Status must say what exists, not what was true when the entry was written. Starting any work on an entry (a design doc, a branch or worktree, a probe or test build) updates its Status, and the "In progress" table, in the same turn. Work on a branch is invisible to `main`, so the table is the only place it shows here. Before reporting the backlog, check `git branch`, `git worktree list` and `docs/design/` against it.

Status values: **not started** (nothing exists) · **needs a design** (wanted, no design yet) · **designing** (a design doc or wireframes exist; name them) · **building** (code on a branch; name it and the latest test build) · **needs a test in game** (blocked on a check only Joe can do) · **only if it becomes a problem** (parked).

Template:

```
### Short title
- From: Joe, 2026-11-24
- Status: one of the values above; for designing or building, add the branch and the doc
- What: one or two plain sentences: what happens (bugs: what you expected instead, and where).
- Notes: anything known so far (cause, constraints, first step). Optional.
```

---

## In progress

Last checked against branches, worktrees and design docs: **2026-12-20**. **3.10.2** (`80abca1`) is live on CurseForge. 3.11+ feature work is parked ("no scope creep").

| Item | State | Where |
|---|---|---|
| `3.10.3` HUD & MUG revamp + Loot Roll Tracker | **ready for release.** Built and verified through `3.10.3-test8` (HUD & MUG revamp, Dungeon/Raid overlays, native Loot Roll Tracker `HudRolls.lua`, combat-safe loot & boss-name fixes, probes stripped). Release notes, `NEW_IN`, and version bump to `3.10.3` complete; awaiting final full test run and tag. | branch `release-3.10.3`, `docs/design/hud-and-mugs-revamp.md` |

---

## Bugs

_No open bugs. The guild-sharing-in-battlegrounds problem is an open investigation in `open-items.md`._

---

## Enhancements

### A better bar chart style, and a timescale control
- From: Joe, 2026-12-17 03:46Z, approving the etching rule for charts: "add backlog to improve bar chart style and add a timescale control"
- Status: needs a design
- What: the Chronicle's bar charts (the Ledger's and the Battlegrounds Tally) get a better style, plus a control for the time span they cover.
- Notes: 3.9.0 ships the current bars on cardstock plates, with the etching kept clear of them (style guide 6l).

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

### Record flight legs as whole routes (3.9)
- From: Joe, 2026-11-26 (Kalimdor's continent flights around Thunder Bluff and the Crossroads: "I just don't get what the heck is happening in this region visually")
- Status: wanted, needs a design; changes saved data, so Joe agrees the upgrade before it's built
- What: one route should be one leg. Today a flight that strays more than 100 yards (`AIR_SNAP`) from a leg starts a new one, so a few real routes are stored as many fragments (Lethality's Thunder Bluff approach is 9 legs, 1412#1 to #9), each with its own days flown, and the landing circles at a flight master are recorded as tiny legs of their own (1413#3, #27, #28, #30). On a continent that draws as broken pieces starting and stopping, which drawing can tidy (3.8.3) but not join.
- Notes: candidates: legs between flight masters (a flight's start and end are taxi nodes); a wider snap scaled to the map (yards are tiny on a continent); merging existing legs once on upgrade (like the 3.7.12 lane merge, hiding over deleting). The 3.8.3 continent drawing (fitted dashes, tiny legs hidden, one look) stays useful on top. The per-leg diagnostic render that found this is in the 2026-11-26 trail session (each leg its own colour, labelled zone#leg and days flown); worth adding to `render.py` as a layer.

### Flesh out replay, and advertise it on the map
- From: Joe, 2026-11-26 (didn't know replay existed: "when did we add this feature?"; wants it fleshed out and advertised on the map)
- Status: wanted, needs a design
- What: `/warpath replay [hours]` has animated your last hours of trail on the map since 3.0.0 (20 s, up to 24 h, `Map.lua` `StartReplay`), but it's listed only in `/warpath help all`, so nobody finds it. Joe wants it **fleshed out** and **advertised on the world map, next to Warpath's map button** (crossed swords, top-right of the map; Claude's reading of "near the mini map toggle", confirm with Joe). Fleshing out is open: candidates are play/pause and speed, a time scrubber, a clock showing the time reached, kills and deaths appearing as the line reaches them, choosing the window (1 h, 6 h, today).
- Notes: replay draws the march "as one line" (`DrawReplay`) and predates the 3.8 lingering areas, trail-gives-way-to-roads and flight legs. Check in game and in a render that it still looks right with them before advertising it. It's also the base for match replay in battleground mode (Feature requests).

### A clown icon for deaths to mobs
- From: feedback passed on by Joe, 2026-11-24
- Status: needs a design
- What: a pin for dying to a mob would show a clown instead of the grey cross.
- Notes: today it's the raid-marker sheet's cross, desaturated (`TEX_RAID`, texcoords 0.5–0.75, 0.25–0.5; `Map.lua`, pin kind `mob`). Warpath uses only the game's own art, so this needs a Blizzard texture that reads as a clown, with its path checked in the Forever client; no candidate is known yet. Check at normal map size, where pins are small. Falls share the `mob` pin today, so decide whether they get the clown too.

### Tuning knobs, if Joe asks
- From: Claude
- Status: new
- What: zone line under the zone name too central → move or shrink it. Rebuilt haze too strong → `BATTLE_ALPHA`, `BATTLE_FULL`, patch size.

---

## Feature requests

### Share with friends outside the guild
- From: Joe, 2026-11-29 ("What if in the future I want a "Friends list" feature where this addon can be used with people outside of the guild I'm in?")
- Status: in progress as "allies", branch `friends` (worktree `.claude/worktrees/friends`), design `docs/design/allies.md`: steps 1, 1b, 3 and 4 built (3.8.7-test1, the Ledger in circles, pairing and the Allies page, the allies' exchange), not in the game yet; step 2 (the whisper probe) skipped by Joe; for 3.9.0.
- What: share kills, deaths and the war log with chosen players who aren't in your guild.
- Notes:
  - `docs/design/guild-sync-plan.md` builds the guild sync on "circles": a guild is one circle; friends would be another kind, with its own log. Nothing crosses between circles.
  - No group channel: friends sync by whisper. A hidden custom chat channel could carry a bigger group; whether addon messages work on custom channels on Forever is untested.
  - Both sides must add each other, or anyone could add you and receive your positions.
  - Friendships aren't shared groups (Ann and Bob may both be your friends and not each other's), so friends sync directly only, never relayed: a friend you never overlap with stays behind. An invite-only named group (a "warband") with one agreed member list could relay safely.
  - Same faction only: the game blocks most cross-faction messages, and sharing positions across factions would be spying. Battle.net game data (cross-realm and faction elsewhere) is unchecked on Forever.

### A pin for deaths to the wilds
- From: Joe, 2026-12-15 ("Don't add pins for this yet. I think we will at some point, though, and it's going to have a unique pin different from a PvP death")
- Status: new. The wilds event (3.8.7) already carries the spot, so nothing sent needs to change.
- What: guildmates' and allies' deaths to the wilds as a map pin of their own, unlike a PvP death's.

### Battleground mode (3.9.x main feature)
- From: Joe, 2026-11-26 ("we are not done tinkering with 3.8.x, but let's begin planning")
- Status: building. Branch `battlegrounds`, 3.9.0-test1, Arathi Basin first; designs in `docs/design/battlegrounds-*.md`; the in-game probe is done (3.8.6-probe3). The design there supersedes the lists below where they differ. See "In progress".
- What: Warpath does something useful in battlegrounds instead of resting. Today it records and sends nothing in any instance and draws nothing on the instance's own map (`Events.lua` `InsideMatch`; other maps draw from 3.8.3).
- Research (2026-11-26), what other addons do: objective timers (Capping, Capped), enemy frames (BattleGroundEnemies, Gladius, sArena), flag carriers (Warsong Flag Carrier, Zurk Maps), incoming calls (BG Defender), enemy detection (Spy), healer marks (Healers Have To Die), honour standing (HonorSpy), match history (REFlex, now retail-only; PVPHistoryClassic+, BG Historian, small on Classic). Nothing remembers a player's battlegrounds over time. Joe's picks from these (2026-11-26): match history, grudges, objective timers, flag carrier tracking, healer marks. Not picked: enemy frames, enemy detection, incoming calls, honour tracking.
- Targets (Joe, 2026-11-26):
  - **Match replay** (Joe: "amazing"): after a match, play your path through it on the battleground map, built on the existing replay. Keep only the last few matches.
  - **Match history and battleground stats**, in the chronicle: a page per match (result, length, killing blows, deaths, nemesis, grudges met) and totals per battleground, with win rates by battleground and faction and personal bests folded in (most killing blows, longest life, least time dead, fastest win).
  - **Grudges inside battlegrounds**: the skull on nameplates and the target frame when a grudge is on the other team (the code exists, switched off by `S.inInstance` in `Grudge.lua`), the match noted in their ledger entry. No banners or sounds mid-fight unless Joe wants them.
  - **Objective timers**: capture countdowns for bases and towers, flag respawn in Warsong Gulch. Built from the game's own status-bar art. Source to find on this client: the battleground system chat messages, or the map's landmark/POI timers.
  - **Flag carrier tracking** (Warsong Gulch): who carries each flag, from the "picked up by" system messages, which needs no addon messages. Health only while the carrier is your target, mouseover or nameplate. Sharing the carrier's health with teammates (Warsong Flag Carrier's trick) needs messages inside: wait for the open investigation.
  - **Healer marks**: mark enemy healers on nameplates, like the grudge skull. Detecting them is the open question: the scoreboard's healing column and class (no combat reads) if this client has it; the combat log likely hides it in combat.
  - **Enemies you meet again** ("decent idea"): count enemy names from the scoreboard across matches ("faced Thrall in 14 matches, your side won 9"), group by guild to spot premades. Ties in with grudges.
  - **Time spent dead**: share of the match dead, and the graveyard you came back at most. Pairs with spirit healers on the map (built 2026-11-26, see `open-items.md`).
  - **Victory screenshot**: the scoreboard open at the match's end, through the kill-shot pipeline.
  - **War table for battlegrounds**: this match's killing blows and deaths, your current life, grudges on the other team.
  - **Guild group record**: wins together when two or more guildmates share a match; an opt-in line to guild chat. Depends on messages getting through inside (open investigation in `open-items.md`).
- Known risks:
  - Honourable kills aren't kills: everyone nearby gets credit, so Warpath's kill counting (kill count going up) would inflate inside. Stats need killing blows from the scoreboard (`GetBattlefieldScore`) instead.
  - The game hides values in combat (`ns.Foes.Safe`); battlegrounds are mostly combat.
  - Battleground maps aren't in the harness's captured map rects.
- To check in game first: does the scoreboard API exist and update during the match (`UPDATE_BATTLEFIELD_SCORE`); is there a map ID and player position inside; can the winner be read at the end (`GetBattlefieldWinner`, `PVP_MATCH_COMPLETE`); which battleground system messages arrive (flag pickups, base assaults) and whether they're readable mid-fight; does the scoreboard show healing done; do enemy nameplates show inside. Run the share diagnostics in the same session (open investigation).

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

---

## 3.11 & 4.0 (imported from Claude's BACKLOG.md, 2026-12-20)

All new 3.11+ feature work is **parked** until Joe un-parks it ("no scope creep"). Older shipped items from Claude's list are omitted; only open, held, and parked items are carried over here.

### Older open items still relevant
- **Foes of Note (`Book.Plate`)**: its two tables print on bare paper (Ledger spread 5, left page). Put them on `Book.Plate` (6i), re-laying columns inside a 12 px pad.
- **Reckoning strip size**: in the Reckoning's tight band the Alliance strip draws smaller than the Horde one (`Book.HAND_TIGHT`). To draw both at one size (`hw 112`), move rows 4 px lower (514..644).
- **Hover grow vs S4**: the 4 px hover grow on Ledger contents cards and 2 px grow on Dungeons tiles leave 6 px to neighbours, tripping S4 (8 px wanted) when hovered.
- **Own emblems for Forever's 8 dungeons** (Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, Shaper's Terrace, The Drowned City): replace the shared stand-in portal-arch emblem; real instance IDs still unknown (`DungeonLore` adopts by name).
- **AB HUD ideas**: resize each AB HUD block on its own (today one grip sets every block's width, 180–320); a "grudge this player" button on the BG HUD.
- **Bar chart style & timescale control**: improve per-match bar chart styling and add timescale controls across charts. (BG charts got Bars/Line toggle in 3.10.)
- **Atlas / My Travels / roads**: Joe noted it is "good enough for 3.9 but absolutely not done overall".
- **Warpath page dress-up ideas (D/E/C)** parked: cartographer's legend + printer's device, release seals, What's New frontispiece. (Settings plaques A shipped in 3.10.)
- **Test harness follow-ups**: `affected.py` treats adding files to `.toc` as "run everything"; share renders in `CampaignsRealData` (~100 s); replay/campaign fixtures carrying class/level/race/guild like `Record.lua`; 1.0–1.15× font-width sweep in cloud. (`check.py` lint for `local a, b = x and f()` is already implemented.)

### 3.11 (parked / held)
- **Grudges banner names shrink slightly before dropping a word** (art director, 2026-12-18): let a banner name shrink up to ~1 pt (5%) before dropping a second word (e.g. `"Savage Druiduser"` 67 px vs `nameW` 66). Needs Joe's OK (changes approved B6 r6 rule).
- **Harness `GetChildren` / `GetRegions` fidelity**: stub `GetChildren` to return frames only and `GetRegions` regions only, like the client (hid the 3.10 cover bug from mocks). Test-only; needs a full run.
- **Chronicle story hooks in `db.life`**: seven Chronicle story hooks (plus personal choices/ribbons toward 4.0).
- **"Closest call" Ledger record review**: `m.hp` is saved at each kill (since 3.8.5), but Lethality had 0 kills with `hp` so far. Recheck saved data after 3.10 play: keep if `hp` arrives, else replace.
- **Spacing check `views()` & Friz re-measure**: share one `views()` between `BookSafe` and `BookSpacing` (covering Guild/Allies/All circle views, Grudges pages after 1st, Campaigns after 3rd, Warpath "so far"); re-measure `GAME_WIDTH` Friz globally (beta3 shot suggested ×1.04–1.07).
- **Home for mug gesture group switches**: `cfg.mugRuns`, `cfg.mugLevels`, `cfg.mugFirsts`, `cfg.mugFriends`, `cfg.mugFell` exist in code, but the Sharing sheet is full (620/650 px). Needs a place in a future Settings pass.
- **My Lands political map improvements** (Joe, 2026-12-18: "Approve for this push. Backlog map improvements further."): small/shut-in lands (Alterac, Deadwind, Moonglade), EK Gilneas unclaimed & zone 2548 name, Teldrassil placement vs Travels roads, busy EK road washes, regenerating TGAs from PC game art.
- **Replay: quicker flights & quiet stretches at 1×**: built and AD-passed in Claude's workspace (`replay-quiet/round1/`), not approved by Joe yet; revisit when 3.11 opens.
- **Mug column glide**: when the mug column closes up after an offer/arrival leaves, glide the block up over ~0.2 s instead of jumping.
- **Plain language for stats** (on hold, Joe 2026-12-20 "skip for 3.10.2"): 145 wording changes ready in Claude's `stat-keeper/plain-language/WORDING.md`. No reminders.
- **Replay world tour of several campaigns** (parked, Joe 2026-12-20 "skipping world tour for now, out of scope"): includes the unapproved `foot.diff` moving Replay/Share to the Campaigns footer.
- **Streak / multi-kill / Slayer / BG laurel mugs items 2–9** (parked, Joe 2026-12-20 "no scope creep"; 5+ kill-streak mugs already shipped in 3.10.2).

### 3.12 (planned)
- **Raids in the Chronicle**: placement B picked by Joe (2026-12-18) — `Dungeons | Raids` hanging tabs under the Dungeons contents list. Hyjal raid probe data is already captured in `WarpathGlobal.raidProbe`. Order: recorder + `RaidLore`, mock, build.

### 4.0 (future)
- **One-time Forever Dungeon Journal import**: read FDJ SavedVariables once, read-only, shape-checked, marked "from the Dungeon Journal". Not supported past 4.0.
- **Campaign page prose (`Chronicler.lua`)**: rework into the scribe's voice (backlogged 2026-12-18).

---

## Declined and dropped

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
