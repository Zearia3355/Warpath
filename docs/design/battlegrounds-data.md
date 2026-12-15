# Battlegrounds tab: what it could show (3.9, research, nothing built)

Written 2026-11-29 as input for the 3.9 UX design. Joe's structure: **spread 1** is the contents and overall stats, then **one spread per battleground**, and the **last spread** compares the guild (or others you sync with). This file lists what data could fill them. No addon code was changed.

## What matters for the wireframes

- **Nothing exists yet.** Warpath records nothing inside a match, so every page starts empty on the day 3.9 is installed. Design the empty and one-match states.
- **Nothing here is proven on this client from inside a match.** Placeholders are safe for the ✔ and ❓ rows. Don't give a ✖ row space.
- **There may be four battlegrounds, not three** (below). The contents page should cope with a variable list.
- **"With guildmates" needs no sync:** your own scoreboard names your teammates, and the guild roster says which are guildmates.

Marks used below:

| Mark | Meaning |
|---|---|
| ✔ | Warpath already does this on this client (outside matches), or it's plain arithmetic on rows above |
| ❓ | Plausible: the name is in the client, or it's standard elsewhere; needs an in-game check |
| ✖ | Unlikely |

## 1. Which battlegrounds

| Battleground | Evidence | Map ID | Level, size |
|---|---|---|---|
| Warsong Gulch | ForeverDungeonJournal | 1460 | 10–60, 10v10 |
| Arathi Basin | ForeverDungeonJournal | 1461 | 20–60, 15v15 |
| **Darkspear Islands** | ForeverDungeonJournal only: its battleground list, its own rations, bandages and Mark of Honor | none given | 30–60, 15v15 |
| Alterac Valley | ForeverDungeonJournal; Joe has played it here (open investigation, `open-items.md`) | 1459 | 51–60, 40v40 |

The source for most of this is another addon in the game folder (`Interface\AddOns\ForeverDungeonJournal\Systems\PvP.lua`), not Blizzard's data. Whether Darkspear Islands can be queued today, and what its objectives are, is **not established** (check 1). Warpath's repo has no list of battlegrounds.

### The client's API

Read from names inside `Wow.exe` (read-only). A name being there doesn't prove it works for addons.

| Present | Absent |
|---|---|
| `C_PvP.GetScoreInfo`, `GetScoreInfoByPlayerGuid`, `GetMatchPVPStatColumns`, `GetActiveMatchWinner`, `GetActiveMatchDuration`, `GetActiveMatchState`; `GetNumBattlefieldScores`, `RequestBattlefieldScoreData`, `GetBattlefieldWinner`, `GetBattlefieldInstanceRunTime`, `GetBattlefieldFlagPosition`, `GetAreaPOIForMap`, `GetAreaPOISecondsLeft`; `UPDATE_BATTLEFIELD_SCORE`, `PVP_MATCH_ACTIVE`, `PVP_MATCH_COMPLETE`, `CHAT_MSG_BG_SYSTEM_*` | **`GetBattlefieldScore`** (the old call the backlog names), `GetBattlefieldStatData`, `GetBattlefieldStatInfo` |

Warpath already registers `PVP_MATCH_ACTIVE` and `PVP_MATCH_COMPLETE` (`Events.lua`), so those two events exist.

So this looks like the modern scoreboard: one table per player (`C_PvP.GetScoreInfo`). The main risk is that the modern client also hides values from addons ("secret values"), possibly the whole scoreboard until the match ends. If so, everything read **at the end** still works and everything **mid-match** doesn't.

## 2. Stat catalogue

All match stats are recorded **per character**. "All characters" adds them up, as the Ledger does. The grudge list is already account-wide.

### Spread 1: overall (and the contents)

| Stat | Source | Mark |
|---|---|---|
| Contents: each battleground with matches and win–loss | Own records | ✔ once matches are recorded |
| Matches played; last played | Entering and leaving (`IsInInstance`, already used) | ✔ |
| Wins, losses, win rate; split by faction | `GetBattlefieldWinner` / `C_PvP.GetActiveMatchWinner`, your faction | ❓ |
| Left before the end | You left with no winner read | ❓ |
| Time in battlegrounds | Own clock, enter to leave | ✔ |
| Killing blows, deaths, honourable kills | Your scoreboard row at the end | ❓ |
| Damage done, healing done | Scoreboard row | ❓ |
| Time spent dead, share of match | Your `PLAYER_DEAD` and `PLAYER_UNGHOST` | ✔ outdoors, ❓ inside |
| Personal bests: most killing blows, most damage, most healing | Scoreboard rows kept | ❓ |
| Personal bests: longest life, least time dead, fastest win | Own clock plus winner | ❓ |
| Win streak: current and best | Results in order | ❓ (needs the winner) |
| Most killing blows in one life | Scoreboard read at each death | ❓ weak: needs mid-match reads |
| Grudges met: who, how many matches | Scoreboard names against the grudge list | ❓ (name format) |
| Enemies you keep meeting, and your record against them | Scoreboard enemy names across matches | ❓ |
| Those enemies grouped by guild (premades) | The scoreboard gives no guild; only nameplates or targets could | ✖ mostly |
| Matches with guildmates, and win rate with them | Scoreboard names against the guild roster | ❓ (name format) |

### Each battleground's spread

The same figures, filtered to that battleground, plus:

| Battleground | Specific stats (per match and totals) | Source | Mark |
|---|---|---|---|
| Warsong Gulch | Flag captures, flag returns | Scoreboard extra columns | ❓ |
| | Flag pickups, drops, time you carried it | Battleground system messages | ❓ |
| | Final flag score (3–1) | On-screen score widget, or counting messages | ❓ |
| Arathi Basin | Bases assaulted, bases defended | Scoreboard extra columns | ❓ |
| | Final resource score | On-screen score widget | ❓ |
| Alterac Valley | Graveyards and towers assaulted and defended; mines, leaders and side objectives | Scoreboard extra columns | ❓ |
| Darkspear Islands | Unknown | Whatever columns the client lists | ❓ |

**Claude's pick:** store and label whatever columns `GetMatchPVPStatColumns` returns instead of hard-coding them. Darkspear Islands then works without knowing its rules in advance.

| Recent matches (one row each) | Source | Mark |
|---|---|---|
| Date, result, length, your side | Clock, winner | ✔ / ❓ |
| Killing blows, deaths, damage, healing, objective columns | Scoreboard | ❓ |
| Grudges and guildmates in it | Scoreboard names | ❓ |
| Nemesis | The enemy you had targeted when you fell (the same best guess as outdoors) | ❓ weak |
| Graveyard you came back at most | Your position after release, on the battleground map | ❓ |
| Victory screenshot's file name | The kill-shot pipeline (`Screenshot()`) | ✔ the shot; ❓ the scoreboard being on screen |
| Who killed you, as a fact | Hidden by the client | ✖ |
| Whom you killed | The scoreboard counts blows but names no victims | ✖ |

**Match replay.** It has a place: a "Replay" mark on the recent-match rows that still have a path, which opens the battleground map and plays it (built on the existing replay, `Map.lua`). It plays on the map, not in the book. It needs your position inside a match (❓) and keeps only the last few. It adds no pins or areas to the battleground map, which Joe declined.

### Last spread: guild

| Figure | Where it comes from | Mark |
|---|---|---|
| Who you've fought beside: matches together, win rate together | Your own scoreboards and roster; no messages | ❓ |
| Best group record (two or more guildmates in one match) | Same | ❓ |
| Each guildmate's own matches, wins, killing blows, deaths, by battleground, including matches you weren't in | Their Warpath, sent after the match | ❓ needs sync |
| Guild totals and a table of members | Sum of the above | ❓ needs sync |
| Live updates from inside a match | Warpath sends nothing inside, and whether messages arrive there is unexplained | ✖ |

**How it would travel** (`guild-sync-plan.md`, planned, not built):

| Choice | Detail |
|---|---|
| A new event kind, "match", in each player's numbered log | Battleground, end time, length, side, result, killing blows, deaths, a few objective counts. Roughly 15–20 bytes packed (estimate) |
| When | Written at the match's end, sent after you leave. The plan's "hello on leaving an instance" already carries it |
| Relay, no double counts | Comes with the plan: an event is "Bob's #413" wherever it arrives from |
| Folding old events | The plan's totals would need per-battleground counts |
| What to do now | The log's format should allow new event kinds and fold fields **before** its phase 1 is built, or matches need a format change later |
| Older versions | Ignore it; guildmates need 3.9 to appear on the spread |
| One match seen by two guildmates | Needs a shared match ID (❓); fallback: same battleground and side, ending within a minute |

Without the sync, this spread can still ship with the first two rows. In the plan an Alliance and a Horde guild are separate circles, so each character's spread shows its own guild only.

## 3. What must be saved

A rough shape for the estimate, not a migration design. **History starts when 3.9 is installed**; nothing earlier exists to import.

```
WarpathDB.bg = {                     -- per character
  totals  = { [bg] = { n, w, l, left, t, kb, d, hk, dmg, heal, dead, cols = {},
                       bests = {}, streak, bestStreak, with = {} } },
  matches = { { bg, at, len, side, res, kb, d, hk, dmg, heal, dead, cols = {},
                grudges = {}, mates = {}, nemesis, shot } },
  paths   = { [matchAt] = "packed positions" },   -- replay, last few only
  live    = { ... },                 -- the match in progress, so a /reload keeps it
}
WarpathGlobal.bgFoes = { [name] = { class, met, won, last } }   -- enemies met again
```

Totals are kept apart from the match list, so trimming old matches never lowers a total.

| Part | Suggested cap | Size (estimate, not measured) |
|---|---|---|
| Totals | one per battleground | under 5 KB |
| Match history | 50 per battleground | ~500 bytes each as saved: up to 100 KB |
| Replay paths | last 5 matches | a point every 2 s, packed: 5–15 KB a match, up to 75 KB |
| Enemies met | 1,000 names; drop the oldest met once | ~60 bytes each: up to 60 KB, account-wide |
| **Worst case** | | **about 250 KB** |

For scale, Lethality's file is now **about 3.0 MB** (2026-11-28), not the 1.8 MB noted in `CLAUDE.md`. Don't save whole scoreboards: 80 rows a match would dwarf everything above.

## 4. In-game checks for Joe

In order. Paste each as one line. If a line errors or prints nothing, that is an answer too: screenshot it. This folds in the backlog's list.

**Before queuing**

1. Which battlegrounds exist (also look at the queue window; is Darkspear Islands there?):
```
/run for i=1,GetNumBattlegroundTypes() do print(i,GetBattlegroundInfo(i)) end
```
2. Have a guildmate ready to send `/warpath share test` while you're inside.

**On entering** (set up the two listeners first; they last until a `/reload`)

3. Battleground messages (flags, bases), and whether they're readable:
```
/run local f=CreateFrame("Frame") for _,e in ipairs({"ALLIANCE","HORDE","NEUTRAL"}) do f:RegisterEvent("CHAT_MSG_BG_SYSTEM_"..e) end f:SetScript("OnEvent",function(_,e,m) print("WP",e,issecretvalue and issecretvalue(m),m) end)
```
4. Match events:
```
/run local f=CreateFrame("Frame") for _,e in ipairs({"PVP_MATCH_ACTIVE","PVP_MATCH_COMPLETE","PVP_MATCH_STATE_CHANGED"}) do f:RegisterEvent(e) end f:SetScript("OnEvent",function(_,e) print("WP",e) end)
```
5. Instance name and ID:
```
/dump GetInstanceInfo()
```
6. Map ID and your position (replay, graveyards):
```
/run local m=C_Map.GetBestMapForUnit("player") local p=m and C_Map.GetPlayerMapPosition(m,"player") print(m,p and p:GetXY())
```

**During the match, out of combat, then again in a fight**

7. Does the scoreboard exist mid-match:
```
/run RequestBattlefieldScoreData() C_Timer.After(1,function() print("rows",GetNumBattlefieldScores()) end)
```
8. Your row: killing blows, deaths, healing, damage, the extra stats:
```
/dump C_PvP.GetScoreInfoByPlayerGuid(UnitGUID("player"))
```
9. Someone else's row: name format, faction, class, any guild:
```
/dump C_PvP.GetScoreInfo(1)
```
10. This battleground's extra columns:
```
/dump C_PvP.GetMatchPVPStatColumns()
```
11. Objectives and capture timers:
```
/run local m=C_Map.GetBestMapForUnit("player") for _,i in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(m)) do local p=C_AreaPoiInfo.GetAreaPOIInfo(m,i) print(i,p and p.name,p and p.textureIndex,C_AreaPoiInfo.GetAreaPOISecondsLeft(i)) end
```
12. Warsong only, flag positions:
```
/dump GetNumBattlefieldFlagPositions()
```
13. Enemy nameplates (turn them on), then target an enemy:
```
/dump #C_NamePlate.GetNamePlates(), UnitName("target"), UnitClass("target"), GetGuildInfo("target")
```
14. The guildmate sends `/warpath share test`; you run `/warpath share status` (the open investigation).
15. Once, `/reload` mid-match, then repeat 7: does the scoreboard and match time survive?

**At the end, before leaving**

16. Winner and length:
```
/run print(GetBattlefieldWinner(), C_PvP.GetActiveMatchWinner(), C_PvP.GetActiveMatchState(), C_PvP.GetActiveMatchDuration(), GetBattlefieldInstanceRunTime())
```
17. Repeat 8 and 9. Note whether the scoreboard opens by itself (victory screenshot).

**After leaving**

18. How the roster writes a name, to compare with 9:
```
/dump GetGuildRosterInfo(1)
```

Healer marks (a backlog target, not part of this tab) depend on the answers to 9 and 13.

## 5. Open questions for Joe

| # | Question | Claude's recommendation |
|---|---|---|
| 1 | Does Darkspear Islands get a spread? | Yes, if check 1 lists it |
| 2 | A spread for a battleground you've never played? | List it on the contents page, greyed "not yet fought"; no spread until the first match |
| 3 | This character or all characters? | Both, with the Ledger's toggle |
| 4 | Arenas, dungeons, raids, open-world PvP on this tab? | Battlegrounds only. Open-world is already the Ledger |
| 5 | Do battleground kills and deaths count in the Ledger, campaigns or war totals? | No. Keep them on this tab: inside, honourable kills come from standing nearby and would swamp the war |
| 6 | Who are "others you sync with"? | The guild only in 3.9. Friends later, as the sync plan's circles |
| 7 | Build the guild sync before this tab's last spread? | Not required. Ship "fought beside" from your own scoreboards first; reserve the match event in the sync plan now |
| 8 | Does leaving early count as a loss? | Show it as "left", outside the win rate |
| 9 | How much history? | 50 matches per battleground, totals kept for good, replays for the last 5 |
| 10 | Honour or Marks of Honor per match? | Leave out: you didn't pick honour tracking |

## Not re-proposed

Declined or not picked (`backlog.md`): kill pins and lingering areas on battleground maps, battle haze across matches, strategy notes, enemy frames, enemy detection, incoming calls, honour tracking, live team calls. Objective timers, flag carrier tracking, healer marks and the war table for battlegrounds are still targets for 3.9, but they are live features, not pages of this tab.
