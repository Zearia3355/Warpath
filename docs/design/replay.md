# Replay (design; built on branch `replay` as 3.8.7-test1, not installed)

How it's being built, and what's left: `replay-build.md`.

Started 2026-12-15 with Joe: replay is one of the most popular features ("they can go into a zone, do a replay, and watch themselves run around and get a bunch of kills and die"). He wants it fleshed out, fun, working in the open world and in battlegrounds, and possibly shareable: "if you could send a campaign with a replay, that would be awesome."

Everything here is Claude's proposal until it's under "Decided".

**Playable mock** (open it in a normal browser; it's too big for the app's preview): `tools/out/design/replay/replay.html`, built by `tools/design/replay/assets.py` then `mock.py`, from real saved data: Lethality's 26 November, Derelect's 13 December, and the 14 December Arathi match from probe3's log. `assets.py` reads the real zone maps and sounds out of the installed game (`casc.py`, `db2.py`; read only). They are Blizzard's: they go only into the git-ignored `tools/out/`, never into the repo or a release. In the game Warpath asks the client for the same maps and plays the same sounds by number. The page has real names in it, so it stays local.

## Decided with Joe

2026-12-15, on the third mock:

| Joe | So |
|---|---|
| "the trail behind you is always saving, even if you have the setting to SHOW it at a shorter duration"; "really, I think, the main reason I would even want to track your position" | Path saving is separate from every display setting. Built; see What must be saved |
| The death-run zooming out and back in between Tarren Mill and the mine "is exactly what I'm going for. But... we just don't want to overdo it" | Kept. Swings are damped, and the closest shot is nearly three times wider |
| "slightly concerned we might zoom too much sometimes and not far enough out quickly enough" | Wider framing everywhere; the camera looks 3 s ahead, not 2 |
| The red trail "still kind of gets messy and scribbly" close up | The path is tidied before it's drawn: milling about becomes a point, corners are rounded, and older trail is thin and quiet |
| Kill sounds "too happy", use WoW's own | The game's sounds; four to pick from |
| Names: "I kind of want to see the history of it accumulate throughout the whole replay" | The roll of names |
| Arathi: "too much sound effects", "feels like the game is running in fast forward", the zooms "seem a little unnecessary" | One steady speed, a still map, sound only for your deaths, the end, and a flag at most every 5 s |
| Fourth mock: "Axe angle for sure" | Axe is the kill sound; the choice is gone |
| Arathi's shaking "way toned down or gone" | Gone |
| "Can we use the real arathi symbols" | Yes: the game's landmark icons, in the mock too |
| "We'll need volume controls on this map for the sound effects" | A volume slider on the replay's bar |
| Start it from a campaign in the Chronicle, from `/warpath replay` for recent history, and from a button on the map | See Starting one |
| "launch it in such a way that it looks like it's the map in the game and it is seamless to jump between" | See Inside the game's map window |
| "the filament check" (the "Film it" switch) was confusing, and off looked broken | Switch removed; the camera is always on |

Asked for earlier the same day: statistics that build up during a battleground replay, a choice between staying in a zone and following across zones, better transitions for teleports, zeppelins and boats, and impact "across the board".

## What replay does today

`Map.lua` `StartReplay`, `ReplayFrame`, `DrawReplay`; unchanged in shape since 3.0.0.

| Today | Effect |
|---|---|
| 20 seconds whatever the length, an equal share per recorded point | A kill gets the same instant as any step; a long evening is a blur |
| Always starts on the map you're standing in | Opening another zone's map and replaying it isn't possible |
| Stays on one map | You have to zoom out to follow it |
| No pause, speed, timeline or clock | Nothing to do but watch |
| `/warpath replay [hours]` only, listed in `help all` | Nobody finds it |
| The trail is dropped after 24 hours (`KEEP_HOURS`) | An old campaign can't be replayed |
| Redraws every line 25 times a second | Cost grows with the evening |

## The replay, open world

1. **Time slows for fights.** Standing still is skipped, cities pass quickly, travel runs fast, and the replay eases down before each kill or death and stops dead on it for a beat. The 26 November campaign (7 hours 17 minutes) plays in about a minute and a half.
2. **Stay in one zone, or follow me across zones.** A switch, and it can be flipped mid-replay without losing the moment. *Stay* shows only what you did on that map. *Follow* films the whole campaign. A strip under the timeline shows which zone you were in. Every stroke, kill and death is already stored under its zone with its time.
3. **A planned camera.** A replay knows everything in advance, so the camera's whole path is worked out before it plays and then smoothed in both directions: it is already moving when something happens, and never chases. It frames where you've just been and where you're about to go, so a short walk is close and a long ride pulls back; fights close together are one shot; a crossing pulls back until both continents show. Measured on the mock's two evenings: it never pans faster than about a quarter of the screen a second, and you never leave the frame. (Joe on the first version, which zoomed at each fight as it came: "just.. not very good... Not jumpy and disorientating... wouldn't be afraid to zoom out further for longer distances".)
4. **Impact, everywhere** (Joe: "lean into that vibe across the board").
   - *A kill:* a freeze, a flash, two slashes, sparks, blood that stays on the map, the name slamming in. A streak counts up and everything gets bigger and hotter with it: the trail, the glow round you, the edge of the screen.
   - *The same person again:* "Bainekx again. Three times tonight", and a running score. If they then kill you: "Bainekx strikes back. You lead 3 to 1, but your streak of 6 is over."
   - *A death:* a harder shake, then the colour drains out of the world until you're back on your feet.
   - *A fall:* "Gravity wins", grey, and not counted.
   - *Arathi* is the exception, and calm: a steady 18 times life (26 minutes in a minute and a half), a still map, the ground slowly taking the colour of whoever holds it, the battle's own messages at the foot. Only your deaths and the lead changing hands stop it (the lead never changed in this match).
   - *Sound:* the game's own. Played as sound kits through `C_Sound.PlaySound`, whose `volumeOverride` (in Forever's UI docs) is what makes a volume slider possible; a sound played by file number can't have one. Kill: kit 46 (critical axe hit) with 956 (mace); 3090 (thunderclap), low, from 3 in a row. Death: 956 and 6595 (the Horde's bell). Zeppelin horn 362252, teleport 3226, flags 8174 and 8212, victory 8455 and 8454. Untested in game: that each plays, and that the volume is obeyed.
   - Two switches: effects, and sound. Effects off keeps the replay and the words without shake, flashes or blood.
5. **Running statistics:** slain, fallen, the streak as a row of swords, how long this life has lasted, distance on foot and by air, and **the roll of names**: everyone you've killed or been killed by, newest first, with a count for each. Eight show, then "and 4 more"; the end card lists the top twelve. Kills the game gave no name for are one "Unnamed" line. Battlegrounds have no roll: the game doesn't say whom you killed.
6. **A player bar** (play, previous and next fight, a timeline to drag, speed, the clock) and **an end card** with the totals, the best streak and the top rival.

Drawing notes: trail lines must be opaque; see-through ones bead at every joint. Replay lines are added as the head passes and restyled, not redrawn every frame.

### How you got there

Every trip in the two evenings could be named from what is already saved, by where one stroke ends and the next begins:

| Trip | How it's recognised | Shown as | In the mock |
|---|---|---|---|
| Zeppelin | The trail runs past a zeppelin tower and out over the water, the map changes within seconds, and it arrives at another tower | The camera pulls back to both continents; an airship crosses on a dotted line | 4 |
| Boat | The same, between docks | The same, with a ship | none in this data |
| Flight | Already recorded as a flight | Wings on blue dashes, camera further out | several |
| Hearthstone | A far jump that lands at your inn | An eye of green light closes on you and opens at the inn | 1 |
| Portal, teleport, summon | Any other far jump | The same in violet | 1 (cause unknown) |
| Released from your body | A ghost starting at a graveyard | A pale light flies there | 6 |
| Standing about, or away | More than four minutes between strokes in one place | "48 minutes later" | several |

Better from then on: your own casts are readable (the probe logged them by spell), so noting the Hearthstone or a teleport spell as it happens removes the guess. Towers and docks need a short built-in list.

### Inside the game's map window

Joe, 2026-12-15: can it "look like it's the map in the game and... all kind of looks like it's all built into the same window?" **Yes, by design; smoothness needs a test.** This replaces the separate window proposed earlier that day.

The replay is a frame of Warpath's own laid exactly over the map picture, inside the game's map window. The border, title and quest list stay the game's; only the picture is ours. It shows the same picture, so there's no seam:

1. You press Replay. Our frame appears showing the same zone, at the same zoom and position as the map underneath: nothing seems to change except that the map's own icons fade.
2. The bar slides in at the foot, and the camera starts to move.
3. At the end, or on Close, the camera eases back to a whole zone, our frame fades, and the real map is there showing that same zone.

Why this works, checked in the Forever client's UI source:

| Need | Found |
|---|---|
| Somewhere to put it | `WorldMapFrame.ScrollContainer`, the map's picture area. Warpath's map button is already attached to it |
| The same picture | The game draws its map from `C_Map.GetMapArtLayerTextures` tiles (`Blizzard_MapCanvasDetailLayer.lua`). Warpath's chronicle already prints zones from them (`Book.lua`) |
| Explored areas | `C_MapExplorationInfo.GetExploredMapTextures`, as the game's own explored layer does it |
| The same starting view | `GetCanvasScale`, `GetNormalizedHorizontalScroll` and `GetNormalizedVerticalScroll` |
| Arathi's icons | `Interface/Minimap/POIIcons`, cut by `C_Minimap.GetPOITextureCoords`; five a base: neutral, Alliance contesting, Alliance, Horde contesting, Horde (16 Gold Mine, 21 Lumber Mill, 26 Blacksmith, 31 Farm, 36 Stables) |

Because the game's map is never moved, only covered, the camera is free to cross zones and nothing of the game's is touched while it plays.

- **The zone name in the window's bar** stays where you started, since changing it means changing the game's map. The replay shows its own zone name, and the real map is set to the last zone once, as it ends.
- **Combat:** an addon can't open the map in combat, so a replay can't start then unless the map is already open. If combat starts while one plays, it closes at once and you have your real map.
- **Windowed, full-size and Leatrix maps:** it fills whatever size the picture is.
- **Not possible as in the mock:** draining the colour works by greying each picture rather than the screen; the glowing edges and flashes are ordinary textures.
- **To test first:** that moving about 40 tiles and the trail every frame stays smooth. If it doesn't: whole zones, no camera.

## Starting one, and the defaults

Claude's proposal. **Where you start decides what you get**, so there's no setting to choose:

| Start | Plays | Map |
|---|---|---|
| **Replay** button on the map, on a zone's map | Your latest campaign with something in that zone | Stays in that zone |
| The same button on a continent or the world | Your latest campaign | Follows you |
| **Replay** on a campaign in the Chronicle | That campaign. The book closes, the map opens; ending it offers the way back to the book | Follows you |
| `/warpath replay` | Your recent history: the campaign you're on, or the last one if this one is empty | Follows you |
| `/warpath replay 3` | The last 3 hours, up to 24, as today | Follows you |
| A battleground match in the book | That match | Its own map |

| Default | Value | Remembered? |
|---|---|---|
| Zone or follow | By where you started (above); a switch on the bar | No: the place decides each time |
| Camera | Always on, no switch | |
| Effects (flash, shake, blood) | On; never in Arathi beyond your own deaths, which don't shake | Yes |
| Volume | 60% | Yes |
| Speed | 1 | Yes |

The Replay button shows only where there is something to play, beside Warpath's crossed swords, so it adds nothing to an empty map.

## The replay, battlegrounds

**Your position never reads inside a battleground** (0 of 247 and 0 of 728 tries, probes 1 and 2; "no" throughout probe3). So "play your path through it", as the backlog and `battlegrounds-data.md` have it, can't be built. What does read is enough for a different and arguably better replay, **the battle itself**:

| Shown | From | Reads |
|---|---|---|
| Bases changing hands, with the 60 s countdown | The battleground's messages | Always, in fights too |
| The score climbing | The score widget | Always |
| You, at the base you were in, moving when you changed base | Subzone | Always |
| Where you fell | Subzone at death | Always |
| Who took what | The messages name them | Always |
| Your killing blows as they happen | Hidden until the end | No: the total goes on the end card |

### Statistics that build up

| Shown | From | State |
|---|---|---|
| Reputation | The reputation message, +10 at a time | Timed, 8 in probe3's match |
| Honor | "You have been awarded N Honor." | Timed; they add up to the scoreboard's 533 exactly |
| Honorable kills | The same message: its 34 small awards are the scoreboard's 34 honorable kills; the other 6 were 80 each | Timed, by inference from one match. The end's scoreboard checks it: if the count differs, don't show it |
| Time in fights, time dead, falls | Combat state, death and release | Timed |
| Bases held, lead, lead over time | Messages and the score | Timed |
| On course to win | Each side's pace over the last 90 s | Worked out from the score |
| Most flags | The names in the messages | Timed, both teams |
| **Damage, healing, damage taken** | The client's own meter (`C_DamageMeter`, in Forever's UI docs) lists all three, and marks its figures `SecretWhenInCombat`: hidden in a fight, so possibly readable the moment it ends | **Untested.** If it works, each climbs in steps, one per fight. If not, damage and healing are end totals from the scoreboard and damage taken is unknown: the scoreboard doesn't have it. In the mock the totals are real and the climb is an example |

**The same person over and over.** In the open world, yes: kills carry the victim's name when the game gives it, and the campaign keeps deaths by name too (26 November: Bainekx three times, then killed by them). In a battleground, not reliably: the honor message and the scoreboard name nobody you killed, and who killed you is hidden. Candidates for the same probe: the meter's "enemy damage taken" and "deaths" lists (names there can be hidden), and whoever you had targeted, which is a guess and would have to be shown as one.

Not possible: your health over time (always hidden).

To keep this, the timed list also needs honor, reputation and combat start and end: about 70 more entries in probe3's match, still under 2 KB packed (estimate).

Your arrow sits beside a base. Between bases it is drawn moving between them, which is a guess, so it's drawn fainter. It plays on the battleground's own map (1461) and only while a replay runs, so it adds no pins or areas there, which Joe declined.

Warsong Gulch has flag messages instead of bases and its subzones are unprobed; Alterac has towers and graveyards. The same player takes a list of timed events, so each needs only its own drawing.

### What the Arathi build has to save now

`Battle.lua` (branch `battlegrounds`, 3.9.0-test1, not installed) counts claims, saves and deaths per base but **doesn't keep when they happened**. A match recorded by it can never be replayed. A short timed list per match fixes that:

- base events (second, base, side, contested or taken, name), from `Battle.Message`
- your base, each time it changes, and deaths, from `Tick`/`Battle.Died` (5 s is too coarse: use `ZONE_CHANGED`)
- the score every 30 s

Estimate from probe3's match: 28 base events, 15 moves and 54 scores, under 1 KB packed. Small enough for all 50 kept matches, not the last 5 planned for a path at 5 to 15 KB.

## What must be saved, open world

**Built** on branch `replay` (2026-12-15, uncommitted, not installed): `Path.lua`, hooks in `Record.lua`, `Events.lua` and `Commands.lua`, tests in `test_path.py` (12) with `mutate_path.py` proving each can fail. Nothing on screen changes.

What the trail did before, checked in the code:

| | Before | Now |
|---|---|---|
| How long the trail *shows* (`cfg.trailMin`), or Warpath hidden | Never affected saving | The same |
| Trail older than 24 hours | Deleted | Each campaign keeps its own copy |
| Flights and corpse runs | Deleted after their "kept for" setting, so a short setting made holes | The campaign's copy ignores it |
| Falls and deaths to creatures | Only on the map's own marks, 300 a zone | Kept with the campaign |
| How you travelled | Not noted | Hearthstone and teleport casts noted; the rest is read from the path |
| `/warpath clear trail` | Clears the trail | Clears the map's trail; replays keep theirs (Claude's call, open to veto) |

- **Keys**, all new and optional on a campaign: `path` (one packed string a stroke, in `LogPack`'s numbers), `trips`, `other`. Plus `db.pathFrom`, so the first-login fill happens once. No `db.v` step; 3.8.6 ignores them, so going back is safe.
- **First login after updating:** campaigns still inside the trail's 24 hours get their path from it. Older ones can't have one.
- **Accuracy:** the kept line stays within 6 yards of the recorded one, and pauses are kept as pauses. The recording itself skips moves under 0.3% of the map, about 10 yards in Hillsbrad and 30 in the Barrens; unchanged.
- **Size:** 2 to 21 KB a campaign on Joe's real nights (21 KB is a ten-hour day). Thirty campaigns: roughly 200 to 300 KB, on a 3.1 MB file. Capped at 60 KB a campaign, oldest first.
- Only campaigns with fighting are kept once closed, as before. A peaceful evening can be replayed until then.

## Sending a campaign

Researched 2026-12-15 from the source of WeakAuras, Total RP 3, MDT, Plater and Details, the Forever client's UI source, and Warpath's own sync code.

**It works, and it's small:** a campaign with its replay is about 2 to 21 KB; most evenings are under 10.

| Size | Messages | Time at 1 a second after a burst of 7 |
|---|---|---|
| 2 KB | 9 | about 2 s |
| 5 KB | 23 | about 16 s |
| 10 KB | 45 | about 38 s |

That rate was measured on the guild channel. Whispers may be faster; untested.

1. You press **Send** on a campaign and pick a person, or guild or party. Chat shows plain text: `[Warpath: Lethality Starunner - Duskwood, 6 slain]`. People without Warpath just see that.
2. A Warpath reader sees it as a link. Clicking asks your game for the campaign and fills a progress bar. This is how WeakAuras and Total RP 3 do it: nothing arrives that wasn't asked for.
3. It opens as a guest page in the chronicle with **Watch**, and can be kept. It never mixes into the reader's own campaigns, totals, roads or grudges.
4. Later: the same data as a text string for Discord, and a web page that plays it for people without the addon. A long campaign's string is over Discord's message length, so it goes as a file. The web page can't use Blizzard's map art safely; it would have Warpath's own parchment.

Safety: data only, never run as code; sizes, counts, ranges and text checked before use; accepted only from someone you just asked; only campaigns you linked in the last few minutes are handed out.

Reuse: `Wire.Send`, `Wire.Encode`, `Wire.Split`, `LogPack`'s packing. New: a message kind for the request and the pieces (3.8.6 ignores kinds it doesn't know). It must work for any circle, not just the guild; `allies.md` plans the whisper envelope for people outside it. Receiver and sender both need the new version, and both must be online and outside instances.

**It conflicts with a standing rule.** `CLAUDE.md`: "Never share the player's trail." A replay is the trail. Claude's proposal: the rule becomes "never automatically". Nothing is sent unless you press Send on one finished campaign, and Send offers **fights only**: the path for two minutes either side of each kill and death, so hideouts and farming routes stay private. Joe's call.

**Decided and built (Joe, 2026-12-16; 3.9.0, `CampShare.lua`, `ChronShared.lua`).** The whole campaign goes, route included: the rule is now "never share the trail automatically". The existing Share button sends it (its first line becomes the `[Warpath: ...]` link); a friend with Warpath clicks the link and pulls the campaign by whisper (`1|C|...`, CLAUDE.md). Joe called the button **Replay**, never Watch. Received and sent campaigns live on Campaigns, footer switch **Your campaigns | Shared**: a folding list (Received > friend > campaigns, Sent > guild, group, nearby or a player > campaigns), the chosen one on the right (route print, Reckoning, Replay / Read it / Remove); Read it opens it as a guest page (Remove in Share's place, "from X · i of n"). Joe approved round 2 of the mocks; mocks and the plan are in the Warpath project's files (`campaign-sharing/`). Joe skipped the two-player test before release and tests it live. Kept per faction in the account (`WarpathGlobal.shared[faction].recv`, 20 newest); never mixed into your own campaigns, totals, roads or grudges.

## Build order

| Step | What | Joe sees |
|---|---|---|
| 1 | Save it: campaign paths (**built**, not installed), and the timed list in `Battle.lua` (not started) | Nothing yet, but every night and match from then on can be replayed |
| 2 | The player: pace, map following, pins landing, the bar, the map's Replay button | Replay of the last day, any zone |
| 3 | Replay on the Campaigns page; the end card | Any kept campaign |
| 4 | Arathi's match replay | "play" on recent matches |
| 5 | Send, the link, the guest page | A guildmate watches your night |
| 6 | Text string; web page | Anyone can |

Steps 1 to 3 improve an existing feature, so they fit 3.8.x; step 4 belongs to 3.9 (Claude's reading of the version rules).

Tests, each proven able to fail: the pace never runs backwards and every kill and death gets its beat; dragging to a moment shows the same picture as playing to it; a packed path unpacks to the same points; a campaign over 24 hours old still replays; the live map is unchanged after a replay; damaged or oversized received data is refused.

To test in game: the map's pictures moving every frame inside the map window; each sound and its volume; the damage meter after a fight in a battleground; whisper rate; the client's own compression (`C_EncodingUtil`, listed in Forever's UI docs).

## Open decisions (Joe)

2. ~~Sending a replay: change the trail rule as above, or not at all.~~ Decided 2026-12-16: the whole campaign, "never automatically"; built in 3.9.0 (see Sending a campaign).
3. Whether step 1 goes into the Arathi build before it's installed. Claude's pick: yes.
