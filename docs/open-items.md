# Open items

Only what is open: work in progress, investigations, and checks waiting on Joe. Delete an item when it closes. What shipped is in `CHANGELOG.txt`.

**Released: 3.11.0** (2026-12-28, tag on `745b9bd`, on CurseForge).

## In progress

### Who killed you, for certain
- 3.11.1-test7 names the killer from the game's death recap, with the guess as the backup. To check in game: the next death to a player names the right one, and the death still shows up about half a second after falling. The probe addon (`WarpathRecapProbe`, branch `death-recap-probe`) can go from Joe's AddOns folder once he's happy.

### Farming a dungeon (3.11.1-test22)
- Tested in simulation only. To check in game: start inside a run and outside one; the two lines on the dungeon overlay and the war table fit; "Runs this hour" matches the game's own limit of 5, above all when the leader resets; selling adds no gold; after a farm the dungeon's Fastest and Average are what they were.
- Who Rolled What (test24): it stays shut during a farm and alone in a dungeon, and opens as before in a group, also right after a login inside a dungeon.

### This run's time and gold, and the farm's (3.11.1-test29)
- Joe, 2026-12-30: "I want to know my current reset/gold as well as overall for the farming session". On test27: "I dont see a timer for this reset, only this run on gold" (the clock was there, a bare "1:29" with no label). Now labelled rows; to check in game: the gold goes up as you loot, and nothing is cut off at his size.
- Joe, 2026-12-30: "the current instance counter in farm mode needs to reset when you re-enter". His save: all 12 resets that day were seen, and the clock then waited for the first fight (1 to 7 minutes); one new copy (14:56, 29.5 minutes after leaving, no reset message) was only told apart at the first boss. To check in game: after a reset "This run" starts at 0:00 with no gold as you walk in; back in without one, it goes on.
- Joe, 2026-12-30: "Can we also add a pb for a single reset?" In test30, by the rule in how-it-works ("The best farm run"). On his save: 11:23 (16:35), average 16:26 over 8 runs, one of them 40 minutes long. To check in game: the "Best time" row fits at his size, and "new best" shows on the war table after a quicker run.
- Run times (test31, tested in simulation and on his save): to check in game, the chart on the left changes with the Farming tab and back, a click on a figure charts it, and the strip drags as on the other tabs.
- The counters' row (test32, B a plain count since test34): to check in game, `B 4  W 0  D 0  M 48` reads at a glance at his size, on the raid overlay too, and while farming B carries on from run to run.
- Mobs a run is right for Joe's farm: 13 to 21 in Zul'Farrak, the same as the Dungeon Journal's for every run but one (off by one), and he sneaks past most of the trash. In a group both miss about one in ten: the game doesn't announce those kills (155 of 1,521 kills that gave experience, November). Not fixed; `UNIT_DIED` might tell, and needs a probe.

### Loot stopped counting after town (3.11.1-test25)
- Joe, 2026-12-30: "The farming calculator isnt adding any loot". His save against the Dungeon Journal's: 8 runs since 2026-12-16 have no coin and no items (12-16 09:54, 12-20 17:04 and 18:40, 12-29 11:57, 13:21 and 19:03, 12-30 14:21 and 14:56). A window that never said it closed is the only thing that stops both; not the vendor's, whose events the Journal also follows. Most likely the mailbox: this client's own mail window doesn't use MAIL_CLOSED. To check in game: use the mailbox, then farm without a /reload; the gold goes up.
- Joe, 2026-12-30: the runs saved with no gold stay as they are. Don't fill them in.

### Boss loot on a solo run (3.11.1-test23)
- Tested in simulation only; the Dungeon Journal's saved runs show this client does tell addons which corpse loot came from. To check in game: after a solo run, "You looted" on the Runs page has each boss's items with the right boss on hover, also from a corpse looted during the next pull, and nothing from trash.

### Rares in a dungeon (3.11.1-test21, hidden names from test26)
- Tested in simulation only. To check in game, with enemy nameplates on: the star sits right on the nameplate, the overlay's silver and the name read at a glance. Until test26 a rare whose name the client hides got its star but no silver overlay (five times in Joe's log, 2026-12-30); see it once with one.

### Barrow Deeps with the guild (3.11.1-test19)
- The guild's raid is about 2027-01-09. To check then: the night's Loot has every boss's drops, and Ravus and Darlissa count once. The client's name for them, "Torment of the Sayaad", comes from the Dungeon Journal addon's table and hasn't been seen; the raid records have it under encounter 3485.

### Loot rolls by month (3.11.1-test18)
- To check in game: the block reads at a glance on Joe's own tab and on Everyone; the next roll adds to this month, and January starts a row of its own.

### /rolls kept with the night (3.11.1-test20)
- Built on the coordinator's word; Joe can still change it. To check in game: in a dungeon or raid, link an item as the leader after a boss and roll; then the boss's line on that run or night has it, and its tooltip has everyone's numbers.
- 3.11.1-test33: on the next master loot night, the raid's Loot tab has everything handed out, to the right people, with nothing ordinary in it, and Epics counts it.
- Was the Head of Onyxia on 2026-12-28 master loot? Then its missing winner is a bug; if it was traded, that's how it should be.

### One round for a group (3.11.1-test17)
- Tested in simulation only: 29 cases, stepped through on the Mug round simulations page. To check in game, with friends on this version: after a run, one raise takes the others' offers away; on a raid's first clear, Join in and the group clink (cards approved, the animation seen only as a GIF).

### Run gold: gear swaps and disenchants (3.11.1-test15)
- Tested in simulation only. To check in game, inside a dungeon: take a ring off and put it back, wait two seconds, and Loot on the overlay stays the same. Disenchant something just looted: Loot doesn't go up again.
- Seen on the way, not fixed: a lockbox or clam counts, and then what's in it; things made from what you looted count again (cloth into bandages, ore into bars, lesser essences into greater); items given for a quest count as loot, though its coin doesn't.

### New group, new run; wipes between bosses (3.11.1-test13)
- To check in game: the overlay starts at zero when Joe goes back in with other people; a wipe on trash adds one to Wipes, once.
- The run open on 2026-12-29 at 16:30 has two groups in it. Look at what was saved after a /reload; split it only if Joe says so.

### What counts as one run (proposed 2026-12-28, waits for Joe)
- One run = one copy of the dungeon, judged by proof (reset message, a dead boss alive again, a corpse run, a raid's lock number, nobody of the old group), then by the game's own half hour with everyone outside. Lower and Upper Spire, and wings with their own doors, stay runs of their own.
- 26 odd cases and both characters' history tried in `tools/out/design/run-rules` (untracked): today's rules get 19, the proposal 26 (24 if the client won't say which groupmates are still inside), and the 79 runs in the history come out the same.
- Branch `run-rules` holds a first try at two of the rules, not for a build.

### Film: Lower and Upper Spire (3.11.1-test12)
- `/warpath film`: the Blackrock Spire scene says Lower Blackrock Spire. Sneedle's day (film showed more Lower Spires than were run) fits the two being added up; to confirm once Sneedle has a version with this.

### Companions (3.11.1-test10)
- Hover Danika in Companions on The Record: 17 runs, places that add up to it, last together Dec 4 in Lower Spire.

### Travels' times (3.11.1-test9)
- The page reads as before; hovering the TIME head, a land or a row says "since Dec 17". Verdict open.
- About 39 hours outdoors from Nov 22 to Dec 17 could be put back on Lethality from the save backups (Eastern Plaguelands about 4h 25m), roughly 40% of the miles from then. Only if Joe wants it: it writes to his saved data.

### Your film
- Ships with only `/warpath film` leading to it. He found the pace uneven (2026-12-28); evened out in 3.11.1-test1, verdict open, as on the sounds, pop-ups and full-screen scenes.
- Then: a way in from the Chronicle, our own pictures for the dungeons without one, Alliance city music, who isn't offered a film.

### Replays, for the next release
- Krol'dok Stronghold, Blackmaw Hold, Shaper's Terrace and the Drowned City could play over their paintings, which the game can draw. They keep the card for now, as does Alcaz Prison, which has none.
- The approved motion previews are `tools/out/design/replay/*.html`, on Joe's PC only.

## Investigation: guildmates' kills don't reach Joe inside battlegrounds
Joe, 2026-11-24: find the cause before designing a fix.
- In Alterac, `/warpath share status` showed 0 received while a guildmate outside sent a test. Outside, delivery works.
- In a 26-minute Arathi match no GUILD addon message from any addon arrived, against 23 on INSTANCE_CHAT. That suggests the client doesn't deliver guild messages inside, but nobody may have sent one.
- The other possibility: they arrive as secret values during chat lockdown and are dropped.
- **Next:** a guildmate sends `/warpath share test` while Joe is inside, then Joe reads `/warpath share status`.
- The war log already catches up on leaving, so what's missed is live kills only.

## To check in game

When they come up in normal play; none blocks a release.

- Everyone's record on the Ledger's lands (3.11.1-test3, branch `lands-hover`): hover Stranglethorn on Everyone. Is the list right, and not too long?
- Replays over another addon's map (e347969): in a dungeon with the Dungeon Journal's map up, play the film, a campaign's replay and a match. Is the replay on top, and is their map back as it was at the end, when closed early and when a fight starts?
**3.10.6**
- Wipes (test45): does a boss that resets, or a messy pull the group survives, leave the Wipes count alone, and does a real wipe still count? The raid overlay's pull history says "Reset" for the first.
- The boss kill line and mug cards (test32): with Who Rolled What right under the overlay, both come up clear of it, also when a roll opens while a mug card is up.
- Dragging Who Rolled What (test33) during a roll with a mug card up, by its header and by a player's row: does it follow the mouse, and stay where it's dropped once the card leaves?
- Who Rolled What on Auto (test37): it opens for a roll and stays until you close it, also through a /reload. In the open world too: is that too much there?
- Who Rolled What's place (test53): move it in the open world, then go into a dungeon and back out. Each keeps its own, also after a /reload. Collapse the war table: does its top stay put?
- /rolls in Who Rolled What (test39): in a group, link an item as the leader and roll. Does the window open at the first roll, with the full names? On a master loot night, is the winner marked when the item is handed out? If nothing shows in a dungeon or raid between bosses, `/run print(C_ChatInfo.InChatMessagingLockdown())` there: true means the client hides the rolls.
- Upper Blackrock Spire's times (test46): after the first login with the Dungeon Journal on, Fastest says 51m and Average 57m, not 2h 16m.
- The run clock (test27): does "PB 1h 12m" fit on the overlay's line, past an hour too? And with a boss pulled, are its name and the fight's time whole?
- The mug counter (test28): target a friend who just raised one to you and click it. It says "Click to raise one back" and answers theirs.
- Fewer mugs (test34, test35): an ordinary dungeon with a friend on Warpath brings no "Good run" card; a first clear does. Only the day's first battleground win offers one. "X joins you" (test42) comes once a day per friend, also after a /reload.
- One round of mugs a moment (test26): group up with a friend who has it too. One raises, the other's offer goes and Raise back answers it, and that's the end of it.
- The life recorder (test24; nothing to see in game): after each character's next logout, read its save. One row a level, `db.life.me` filled in, and the Dungeon Journal's runs and Need rolls there (`odd.oldJournal`).
- The reputation recorder (test38; nothing to see in game): after a session with a quest that gives reputation, read the save. Does `db.life.rep` hold every faction in the reputation window (also under folded headers), did the quest land in `db.life.repq` and its gain in `db.life.repw` (at 60; test41), and are there no false losses after a loading screen?
- First mount and quest rewards (test44; nothing to see in game): in a save after some quests, do `db.life.repq` lines hold coin, experience and items? When a character buys its first mount, does `Life.FirstRide()` have the price (is it 5 gold or more in Forever?)
- The Spirit Healer and the dice in replays (test23): do her four new pictures load after a /reload (restart the game if she or the dice are blank), is your die found at once, and does the winning sound play?
- Dungeon replays (3.11.1-test14): are the drops gone at the right moment, and does the second run of a place feel quick enough at 2x (Lethality, Dec 29)?
- Time to read in replays (test49): are the dice, a boss with its drops and a fight up long enough at 2x, and does a busy night (Derelect, Dec 16) still keep moving? Is the stop with the Spirit Healer right at 2x now (test50)? Do the dice still feel fast at 2x, now that the boss's name leads into them (test52)? Do the Battlegrounds tab's replays read well at 2x without dragging?
- The battle haze on continents (test18): does it read without being loud?
- The map's marks (test16): do the coloured edges read at normal size, is a battle's sword easy to hover beside its skulls, and does zooming split and gather battles smoothly? If the edges look wrong after a /reload, restart the game (the picture file changed).
- The tooltips (test10): are they solid enough to read over a page? Does the emblem sit beside the name and do the bars line up, in game's fonts? Is any of them too long, or in the way?
- Friends & Foes (the page itself is approved): are the right people online, in the right zones, and does the list keep up as they come and go?
- Enemies Nearby's levels (test25): do they fit beside long names and "killed you twice"?
- Enemies Nearby (test12): die to a player, then meet them again. Is "killed you" noticed, and is an hour right?
- The dungeon list by level (test3): does it scroll smoothly by wheel and bar, does a hovered card grow cleanly, and do all the names fit? After the next Blackrock Spire run: it's on the right page, Lower or Upper, without a "~" of its own.

**3.10.5**
- The dungeons and raids journal on Lethality: does all the text fit, do the lists scroll by wheel and bar, and do the new plates and emblems load after a /reload (a full restart if they're blank)? And a dungeon's chart: are its lines smooth now (test18; a new picture, so restart the game if they're missing), does the strip look and feel draggable, with the resize cursor on its handles, and does the wheel zoom?
- After the next dungeon: the run is on top of the Run history, and a death on a boss is in the Bosses tab's Deaths column.
- After the next raid night: Hyjal's Nights tab has two rows, and each opens its own night.
- Dungeon and raid replays: the faces drawn from models, the top-down floors, whether the Barrow Deeps opens on the right painting, and wipes and fight lengths from a run made on this version.
- "Save to favorites" at the end of a replay (the ribbon and the Favorites tab are confirmed).
- First login of each character with the Dungeon Journal on: one chat line with how many runs were added (57 for Lethality, 14 for Derelect), Dec 17's Scholomance among them, and no mugs or firsts for them.
- A raid night with a break of over 30 minutes: one night on its page, with everyone in the hover's count.
- Leave a dungeon with a boss down and no end boss: the run is in the Dungeons tab straight away.
- Arathi: left-click and right-click on a base post Inc and Help, in and out of a fight.
- Arathi: join late or /reload mid-match: every base shows its holder at once, and the stats clock matches the match.
- Two partial runs of the same dungeon back to back, someone else resetting: two rows in the run log.
- Die on the last boss, release, run back and loot: one run, with the loot.
- After a dungeon with several Warpath players: one card, "Raise to all N", and each of them gets a mug.
- Different moments at once, or after a fight: the list, big ones on top. Do the text and buttons fit, and does the wheel scroll it?
- A raid's last boss dies: a keg goes out for its first full clear.
- You and a friend both raise a mug after a run: theirs shows and counts once.
- Alt-Z, or a cutscene, while a mug is flying in: it carries on when the interface is back, and later mugs still arrive.

**3.10.4**
- `/warpath tour` with the War Table locked or collapsed: every step completes, and both states come back at the end or on pause.
- Raise back: is the clink too loud? "Cheers!" stays silent.
- A replay of a dungeon run hides Greed rolls on junk and keeps Need rolls, worn gear and Rare or better.

**3.10.3**
- A raid night: the pull timer and counter, the amber edge, Pass rows folding in Who Rolled What, and held mugs arriving about 1.5 s after a boss.
- Three or more guildmates raising a mug for the same moment share one card.
- A party member outside the guild who runs Warpath is recognised, and ally mugs arrive inside instances.

**Allies and shared campaigns (3.9)**
- Pairing with someone outside the guild: asking, accepting, past kills arriving, a live kill's pin marked "(ally)". If a whisper is refused, `/warpath allies status` gives the code.
- A shared campaign link: a friend clicks it and gets the campaign with its replay.

**Guild war log (3.8.6)**
- A catch-up after being offline: the pin appears with no chat line. Also through a third guildmate.
