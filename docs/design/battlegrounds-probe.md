# Battleground probe (3.8.6-probe1 to probe3, never released)

3.9's battleground tab rests on about 35 questions only the game can answer (section 4 of `battlegrounds-data.md`, on branch `claude/bg-data-f1367f`). Pasting 35 `/run` lines during a match isn't practical, so this build answers them by itself, as 3.8.4-probe1 did for the chronicle (`chronicle-build-plan.md`).

It is 3.8.6 plus one file, `BgProbe.lua`, and the `/warpath bgprobe` command. It only watches; from probe3 its one send is a test whisper to yourself under its own prefix, `WPPROBE`, which no copy of Warpath reads. It has its own event frame, its own timers and one saved key, `WarpathGlobal.bgProbe`, which Warpath ignores. Every read goes through `pcall`. A hidden ("secret") value is written down as `SEC` and never compared, printed or joined. An error is written down as `ERROR …` and never thrown. Nothing else in Warpath changes, its saved data included. The harness proves this by playing the same match with and without the probe and comparing all of `WarpathDB` and `WarpathGlobal` (`BgProbe` tests).

## Probe1's match and probe2 (2026-12-01 to 12-04)

Probe1 recorded one Arathi Basin match on Lethality (2026-12-01, 966 s, joined about 8 minutes in, Horde won) with no errors. Its answers:

- **Scoreboard mid-match:** name, race, class and faction read; killing blows, deaths, honorable kills, damage, healing and honour are hidden, out of combat and in a fight. The extra columns read (Bases Assaulted, Bases Defended).
- **Scoreboard and winner at the end:** lost. The every-30-s readings filled the `sb` and `misc` limits by about 17:00, so the END lines were dropped (100 lines in all). The tallies suggest both read: your row "yes" 3 times and another row twice (every mid-match read was "part"), `GetBattlefieldWinner` 0 (Horde).
- **Battleground messages:** readable in a fight; name 2 is "First Last". None named Joe (he clicked no flag).
- **Landmarks:** readable; each assault and capture changes the texture index.
- **Casts:** spell IDs read. **Position: never** (0 of 247, out or fight); map ID and subzone read in fights.
- **Release position:** read, but probe1 wrote the vector's methods, not x,y.
- **Buffs:** 183 read errors during the match, reason not logged; they read after it ended.
- **Reputation:** Defilers +10 four times during the match, 80 by 5 s after leaving. Left+30s missing (reloaded first).
- **Battleground list:** `GetNumBattlegroundTypes` 3, `GetBattlegroundInfo` missing. Map art: 12 tiles each for 1459, 1460, 1461.

Outside battlegrounds (Joe's `/run`, 2026-12-01): `GetPVPSessionStats` 57 0, `GetPVPYesterdayStats` 0 0, `GetPVPLifetimeStats` 1389 0 (no rank value); `GetPVPThisWeekStats`, `GetPVPLastWeekStats` and `UnitPVPRank` missing.

**Probe2** (3.8.6-probe2) fixes what lost answers: no limits from `PVP_MATCH_COMPLETE` on; a `FIGURES … END` line with your row's and another row's killing blows, deaths, honorable kills, damage, healing, honour and objective stats written out (a row's whole text is cut at 300 characters); END readings tallied apart (`sbownEnd`, `winnerEnd` …, shown as "END:" in the summary); widgets and flags logged only when they change, each with its own limit; the release spot as x,y; the first buff read error per match written with its message; higher limits (casts 120, log 800 lines). It keeps probe1's log. Still wanted from Arathi: a match from the start, clicking a base flag yourself, one `/reload` mid-match, and 30 s outside before reloading. Warsong Gulch and Alterac Valley are unprobed.

## Probe2's match (2026-12-14)

Lethality, Arathi Basin, 09:08 to 09:36: in from before the gates, 1,672 s in the instance, a 1,546 s match, Horde won. No probe errors. Answers:

- **The end reads in full.** Your row: 5 killing blows, 5 deaths, 71 honorable kills, 64,724 damage, 20,317 healing, 718 honour, Bases Assaulted 1, Bases Defended 0 (stats 122 and 123). Another row (a Horde teammate) read in full too. Both winner calls gave 0 (Horde) at the end; `GetBattlefieldWinner` is nil until then. `GetActiveMatchDuration` is 0 until the end, then the match's length from the gates. Run time is in milliseconds.
- **Mid-match the figures stay hidden**, out of combat too; name, race, class and team (0 Horde, 1 Alliance) read.
- **Messages name you.** "Lethality Starunner claims the mine!", name 2 "Lethality Starunner" (First Last), matched as you. Four verbs in Arathi: claims (a neutral base), has assaulted, has defended, has taken (60 s later, no name). Gates: "The Battle for Arathi Basin has begun!" and match state 3. The herald: "The Horde has gathered 1800 resources, and is near victory!".
- **Your take, three ways in the same second:** Opening (21651, counted as a known spell) in the Gold Mine subzone; the Gold Mine landmark to Horde-contested; the message. Each base has five landmark IDs, one per state (Gold Mine 1624 to 1628, textures 16 to 20). Seconds left never read; every take turned 60 s after.
- **Position: never** (0 of 728). **Subzone: always**, in fights too; each Arathi base is a subzone, blank between them. **Release position reads** as map x,y (0.613, 0.254 both times, dying at the Gold Mine).
- **Buffs error in a match:** "Auras cannot be accessed when secret while tainted by 'Warpath'". They read after.
- **Reputation:** Defilers 80 to 180 (+10 about every two minutes and at the end); nothing after leaving. "You gain 100 Rank Points." at the end.
- **Lost:** the score values (the widget text was cut at 60 characters, before them, so no change was ever seen); 3 of 5 deaths' lines (the position limit, used up by tick lines; the tally has all 5).
- **A probe2 bug:** the saved `lastLeave` outlived a restart, after which `GetTime()` is lower, so every reputation gain since logged two lines. They pushed probe1's whole match out of the 800-line log (its tallies and summary survive).

## Probe3 (2026-12-14)

Probe2's faults fixed:

- `lastLeave` lives only in the session; reputation and loot lines only in a match and the minute after.
- **Each match keeps its own log** (`matches[i].lines`, up to 2,500 lines; the last 6 matches keep theirs). The general log is for outside matches.
- Deaths, releases and the end are never limited; the 5-s position tick only tallies; subzone changes have their own limit (150). Higher limits: messages and landmarks 250, score 400.
- Opening (21651) logged every time, start and finish.
- The score written out field by field and logged on `UPDATE_UI_WIDGET`, at most once per widget every 10 s (the newest kept), all of it at the end.

New readings (the limits 3.9 designs around; any circle, not just the guild):

| What | How | Decides |
|---|---|---|
| A reload, disconnect or crash mid-match | The open match is saved (`open`); entering the same battleground within 3 h writes `RESUME?` | Keep a match live and resume it, or rebuild at the end |
| A late join | Server time and run time at entering and 10 s later; `GATES` with both | "Joined late" as its own label |
| Leaving early | `LEFT before the end`; Deserter read 5 s after | "Left" with or without figures |
| A quick Leave | `PLAYER_LEAVING_WORLD`: your row read as the loading screen starts (`ROW own LEAVE`) | Whether the end survives a fast click |
| Straight into the next match | A new instance (run time starts again) or another battleground ends one match and begins the next | The real feature's match boundary |
| Taint | `ADDON_ACTION_BLOCKED` / `_FORBIDDEN`, `MACRO_ACTION_BLOCKED` | Whether reads inside break the game's own UI |
| Cost | `debugprofilestop` around every event: total, worst, busiest events; nameplates and enemies seen at most | Staying cheap in a 40-player Alterac |
| Honorable kill lines | `CHAT_MSG_COMBAT_HONOR_GAIN`, inside, and the first 10 outdoors | Names of enemies who died near you |
| Every row | At the end each row written out (name, figures, race, class); a minute after the gates, counts only. Names read, guild, friends and raid matches, mixed-faction rows, each side's classes | "Fought beside" for any circle; faced classes; mixed teams |
| Raid, guild roster, friends list | `PEOPLE` at login, entering, a minute in and the end: counts, name shapes, friends online | Matching names to any circle; the online check before a friend's whisper |
| Target and nameplates | On target change: name, class, player, faction, health, enemy; nameplates and enemy plates in fights | The nemesis guess, "outnumbered", healer marks |
| Your health | Tallied every 5 s | "Close calls" |
| Position, again | `UnitPosition` tallied every 5 s; `C_DeathInfo.GetGraveyardsForMap` once | Settles position and graveyards |
| Flag buff, again | `GetPlayerAuraBySpellID` (23333, 23335) and `UNIT_AURA`'s added auras | Warsong carrying without the index read |
| Warsong flags | `GetBattlefieldFlagPosition` for each flag | Possibly the only position-like read inside |
| Seconds per subzone | `ZONETIME` at leaving, in and out of fights | "Your base", "where you fight" |
| The click and the landmark | `LINK` when a landmark turns within 5 s of your Opening, and when a message naming you follows it | The per-base count's cross-check |
| Addon messages | Counted by prefix (Warpath or other) and channel (GUILD, WHISPER, INSTANCE_CHAT, RAID); the first 5 of each logged; other addons' text never | Guild messages inside (the open investigation); whether friends' whispers and the team channel carry |
| Sending | A whisper to yourself (`WPPROBE`, "t|tag") at login, 30 s after the gates and in your first fight, with the result code, chat lockdown and the echo's delay | Whether 3.9 can send a result inside |
| Queue | `UPDATE_BATTLEFIELD_STATUS`: each status change, time waited and estimate | Queue time; Darkspear Islands if it can be queued |
| Rewards | Marks of Honor counted on entering and 5 s after leaving; loot lines | A second word on the result |

Listen-only: Warpath messages on the battleground's team channel are counted, never answered. Sending there would reach strangers' addons.

## What Joe does

1. **Install** when you say so (by script, like any test build). Probe3 adds no file: over probe2, `/reload` loads it (the version shown stays probe2 until a restart). Going back to 3.8.6 is safe: there is no `db.v` step, and 3.8.6 ignores the key.
2. **Before queuing (optional):** `/warpath bgprobe art` opens a panel of 35 candidate textures. Screenshot it. A green square means nothing drew. If the Marks of Honor or tabards say "no icon yet", run the command again (item icons load on first ask).
3. **Play one match of each battleground you can:** Warsong Gulch, Arathi Basin, Alterac Valley and, if it's listed, Darkspear Islands. It records by itself from the moment you enter. To get the most out of it:
   - Arathi: click at least one base flag, defend one, and walk onto every base.
   - Warsong: pick up the flag once, if you get the chance.
   - Everywhere: die once, and stay to the end of the match (the winner is read at the end).
   - Once, `/reload` mid-match. The log then shows whether the scoreboard and the match clock survive it (check 15).
   - Probe3 also wants, once each: defend a base yourself; queue the next match from inside; click Leave the moment a match ends; and, if a guildmate or friend queues with you, the same match from both sides. Leaving a match early answers one more question but costs Deserter: your call.
4. **After each match,** stay out of the battleground for about 30 seconds: reputation is read again 5 s and 30 s after leaving.
5. **`/reload` or log out** so the game writes the saved file. Then either:
   - **send the file:** `WTF\Account\SWELLAND\SavedVariables\Warpath.lua` (the account-wide one; the probe's data is under `bgProbe`), or
   - **type `/warpath bgprobe`** and screenshot the summary. `/warpath bgprobe log 30` prints the last match's last 30 lines; `log general 30` the general log's.

The summary lists each check as **yes / part / hidden / no / error / missing**, separately for **out** (out of combat) and **fight** (in combat). "part" means the answer came back but some fields in it were hidden.

## What it records

From probe3 each match keeps its own log (2,500 lines at most; the last 6 matches keep theirs), and a general log holds 800 lines from outside matches (the oldest go first). Each match has a per-kind limit (messages and landmarks 250, score 400, casts 150, flag clicks 150, subzone changes 150, scoreboard lines 40, buffs 40; deaths and the end none); the match record says how many lines each kind dropped. Each line has the clock, seconds into the match, and out/fight. Also stored: a tally per check, the last 20 matches (name, map, length, whether it finished or was left early or resumed, the winner read, the server time at the gates) and the art panel's results. The table below is probe1's and probe2's; probe3's additions are in the section above.

| When | What | Section 4 check |
|---|---|---|
| Login, outside (once) | Battleground list; map art for 1459, 1460 and 1461; the eight factions' standing; how the roster and `UnitName` spell a name | 1, 2a, 18, 21 |
| Entering | Instance info, battleground list, map ID, position, subzone, minimap zone, this map's art tiles, standing, landmarks, buffs | 1, 2a, 5, 6, 11, 21 |
| Every 30 s, and when a fight starts | Scoreboard row count; your row and another player's row (in full the first time in each of out/fight, then whether they read); the extra columns; the score widgets at the top; flag positions | 7–10, 11a, 12, 33, 35 |
| Every 5 s | Map, position, subzone and minimap zone. Only tallied; a line is logged when one of them starts or stops reading | 30, 31 |
| Subzone change, death, alive, release | Where you are; at death, where you'll release to | 30 |
| `CHAT_MSG_BG_SYSTEM_*` | The text, both name fields and their shape ("First Last", "Name-Realm", "Name"), hidden or not, and whether the text names you | 3, 28 |
| `AREA_POIS_UPDATED` | Every landmark the first time; after that, each change in its look (atlas / texture index) and seconds left, with where you stood | 11, 32 |
| Your `UNIT_SPELLCAST_SUCCEEDED` / `_INTERRUPTED` / `_FAILED` | Spell ID and name, whether it's in your spellbook, and where you stood. Spellbook spells are logged twice per match, anything else every time | 29 |
| `UNIT_AURA` on you | The flag buff appearing and going (by ID 23333 / 23335 or "Flag" in its name), with position; any other buff once, so it shows whether buffs read at all | 34 |
| Match events | `PVP_MATCH_ACTIVE` / `_STATE_CHANGED`: state, winner, duration, run time. `PVP_MATCH_COMPLETE`: the same, plus the final scoreboard 1 s and 4 s later | 4, 16, 17 |
| Leaving | Standing 5 s and 30 s later; `UPDATE_FACTION` and the reputation chat line, during and in the minute after a match | 2a, 2b, 17a |

## What each answer decides

| Answer | Decides |
|---|---|
| Battleground list (does Darkspear Islands appear, and its map ID from inside) | How many cards on the first spread, and whether Darkspear gets a spread (open question 1) |
| Your row and the winner **at the end** | Whether 3.9 has match records at all: result, killing blows, deaths, damage, healing. Everything on spread 1 and the match lists rests on this |
| Your row **mid-match**, out and in a fight | Whether "partly recorded" matches (a crash, leaving early) keep anything, and route c for base counts (section 11) |
| Another row's name shape and fields | "Fought beside" and the guild spread without sync (roster names are "First Last"); old acquaintances (section 8) |
| Extra columns | Each battleground's objective figures (flag caps, bases assaulted, towers) and the laurels built on them (open question 17) |
| Winner and match state, both calls | Win/loss, win rate, streaks; the fallback card ("fought" instead of a result) if neither reads |
| Duration and run time | Match length, fastest win, time alive per life |
| Battleground messages readable, and naming you | Route a for per-base counts: if yes, it's the simplest exact route (section 11, "How a base can be counted") |
| Landmarks and their changes | Route d; "held" against "taken"; the plate's five base icons on Arathi, towers and graveyards on Alterac (sections 9 and 11) |
| Your casts, with spell ID | Route b; the flag-click spell to match on |
| Position and subzone **in a fight** | Whether per-base counts, "your base", "where you fall" and the replay can work inside. If only the subzone reads, bases are named by subzone |
| Death and release positions | "Where you fall" and "the graveyard you come back at" on the plate |
| Flag buff | Warsong pickups, carry time, best lost run |
| Reputation before and after, and its events | The rep bar and the estimator (section 6); whether a turn-in or end bonus lands after leaving |
| Map art tiles for 1459 / 1460 / 1461 (and Darkspear's map) | Whether the sepia print draws each battleground's own map (section 9) or needs the fallback |
| The art panel screenshot | Which loading screens, paintings, flags, banners, Marks of Honor, tabards, generals' portraits and honour badges each spread can use (section 9) |
| Whether the log continues after a `/reload` mid-match ("BEGIN (after reload)") | Check 15: whether a match can be picked up again after a reload |

## What the probe can't check by itself

- **Whether a texture draws.** The panel lists what `GetTexture()` returns, but only a screenshot shows a picture or a green square.
- **The queue window** (check 1): what the game shows you there, and whether higher-level battlegrounds are listed. The probe reads only `GetBattlegroundInfo`.
- **Guild messages inside** (check 14): probe3 counts whatever arrives, but only a guildmate playing at the same time can make something arrive.
- **Whether a screenshot saves inside** (check 17). Press Print Screen once. Nameplates and targets are read from probe3 on, but only when you have them on or target someone.
- **A click that loses a race.** The probe logs interrupted and failed casts too, but it only sees one if you try a contested flag.
- **The other faction's reputation** (it may read as "no"), and bonus weekends.
- **Which flag buff Forever uses.** The probe matches the vanilla IDs and any buff with "Flag" in its name. Any other buff is logged the first time it appears, so a differently named one still shows up in the log.
- **Lines over a limit.** A very long Alterac match can hit the per-kind limits. The match record says how many lines were dropped.

## Removing it

- Install the next release from the CurseForge app, or any later build by script. A later `.toc` doesn't list `BgProbe.lua`, so the game never loads it. A script install leaves the file in the folder (`install.ps1` reports it as stale), and it can be deleted any time. The CurseForge app replaces the whole folder.
- The saved key stays in `WarpathGlobal` and is ignored. To remove it: `/warpath bgprobe clear` on the probe build, or `/run WarpathGlobal.bgProbe=nil` then `/reload` on any build. Both are safe.
- The branch is never merged or released. The answers go into `battlegrounds-data.md` (section 4, and the ❓ marks they settle) once Joe sends them.
