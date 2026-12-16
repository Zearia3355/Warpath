# Allies: a war log that outlives the guild (steps 1, 1b, 3 and 4 built on branch `friends`; step 2 skipped; for 3.9.0)

Started 2026-12-15 with Joe: "having like a separate sort of friends list or tracking or syncing mechanism so that the Chronicle can still work even if you leave the guild and join a different one ... there should still definitely be like a guild mode. But there also should be a separate friends list." Open then: combine guild and allies, or keep them apart.

It builds on the guild war log (`guild-sync-plan.md`, released in 3.8.6). Everything here is Claude's proposal until it's under "Decided".

## Decided with Joe

2026-12-15:

| Decision | Joe's words |
|---|---|
| The word is **allies** | "Allies" |
| The Ledger's last spread gets a three-way switch: **Guild / Allies / All** | "I think I want guild, allies, all. So A but with a tri-switch." |
| Allies see your other characters; by default every character has its own row | "Yes, but the default should be separated characters" |
| A new ally gets your whole record | "whole record" |
| The Wilds gets Guild / Allies / All too | "I want the guild allies all switch states for this as well" |
| A death to the wilds carries its spot and named place, for lines like "died five times in the same cave" | "I want to know the spot of the death too" |
| No map pins for guildmates' deaths to the wilds yet; later, a pin of their own, unlike a PvP death's | "Don't add pins for this yet ... it's going to have a unique pin different from a PvP death" |
| Every spread gets Guild / Allies / All in one release with the Wilds | "All in one release" |
| The Ledger's switch: two rows stacked in the footer at 75% (yours above, Guild / Allies / All below), My Lands' key and the Hours note moved up | "Go with C at 75%" |
| Everything saved and sent is used in the Ledger | "make sure we're actually using all the data that we're saving in the ledger" |

Claude's reading of the third: your other characters are shared by default, and "separated" is about the rows. "One row for each player" is an option, off by default.

## What happens today when you leave a guild

Checked 2026-12-15 on Joe's own saved data, read only. Lethality has left Thundertotem Waterhole for EcIipse.

- **Your own chronicle is unaffected.** Campaigns, Grudges and Ledger spreads 1 to 6 come from the character's own data. Only spread 7, guild pins, guild haze and the guild's part of ground warnings depend on a guild.
- **The old guild's log is kept but can't be opened.** Thundertotem's log is whole on disk (601 events in detail, 10 people, 13 KB). No page shows it to Lethality.
- **With no guild, nothing of yours is logged.** `Log.Mint` files only into an open guild.

Three faults in 3.8.6, each reproduced in the harness:

| Fault | Where | Effect |
|---|---|---|
| Old guildmates show as the new guild's | `Ledger.lua` `Guild()`: saved pins (`z.gmarks`) don't say which guild they came from, and only `g.ng` is checked | EcIipse's page on Lethality lists five Thundertotem players |
| Changing guild without logging out leaves a hole | `Log.lua` `SetCircle` keeps counting the session's numbers | Three kills in the old guild, then two in the new one, are filed there as #4 and #5. Guildmates ask for #1 to #3, which never come, and that week never folds |
| A small guild's log can follow you | `Log.lua` `MaybeCarry`: half the old log's people on the new roster reads as a renamed guild, and you count | With you and one other in the old log, you alone are half: the other player's events are copied into the new guild's log and shared there. This breaks "nothing crosses between circles" |

## The model

**Keep the logs apart; bring people together only when drawing.**

- A **circle** decides who you send to and whom you accept. There are two kinds: your guild, and your allies.
- The **map, chat and ground warnings** use everyone, each event once, whichever circle brought it.
- The **Ledger** shows one circle at a time. A guild's page is a shared figure, the same for every member. Your allies list is yours alone, so one combined total would match nobody else's.

### Circles on disk

`WarpathGlobal.log.circles` gains `allies:<faction>`, in the same format as a guild's log. The guild logs aren't moved or rewritten, there is no `db.v` step, and 3.8.6 ignores the new circle, so going back stays safe.

- The allies circle always holds **your own events**, in any guild or none, even before you have an ally. That is what makes your record outlive a guild.
- At first run it takes the seed plus your own events from every guild log on the account, each once by identity.
- It is account-wide and per faction. Horde and Alliance never meet.

### Several circles open at once

`Log.lua` holds one open circle (`cur`). It becomes a small set: your guild, allies, and a former guild opened read-only while its page shows.

- Your event is filed in each open circle whose sharing is on, with the same session and number.
- **A new session starts whenever that set changes** (guild joined, left or changed; a switch turned on or off). Numbers then have no gaps in any circle, which also fixes the second fault.
- Person numbers stay per circle. An event received for one circle is never filed in another, so names can't get mixed up. Pages remove doubles by identity.

## Allies

### Adding one

1. You add a name, in any of three ways: **Add an ally...** under the list on the Allies page (the box starts with your target's name), `/warpath ally <name>`, or `/warpath ally` with the player targeted. They show at the foot of the list as "asked".
2. Their Warpath says one line in chat, out of combat, and the request waits at the top of their Allies page with Accept and Decline.
3. On accepting, the two swap a random **pair key** by whisper. If both added each other, it's accepted at once.
4. Declining is silent: you see "no answer yet", the same as if they don't run Warpath.
5. Either side can remove the other. Both ends enforce it: you send only to allies and drop anything from anyone else.

Limits: one request per name per session, at most ten waiting, a switch to refuse requests, and at most 30 allies.

### Where the list is

The Allies page is the list: Ledger, last spread, Allies. Requests come first, then everyone by kills, then those who haven't answered. Clicking a name offers Whisper, Hide from my pages, and Remove ally. It's the Ledger's seventh spread, so there are shortcuts: `/warpath allies`, "Open my allies" in Settings > Sharing, and clicking the request's chat line.

**Accept and Decline go on the row's second line**, right-aligned beside the italic detail; the name has the top line to itself. The mock-ups put them beside the name, where long names run into them ("Boomshakala Bonedaddy" ends at about x 350 and Accept starts at 338). Joe spotted the same fault on the grudge offers (2026-12-15). Use `Book.RowButton` (`BookChrome.lua`, branch `grudge-refresh`), the book's one row button, and check the longest detail wording fits beside them.

### An ally is a player, not a character

The pair key identifies the player. When an ally logs in on another character of the same faction, that character proves itself with the key and gets its own row ("Rowena's other character"), or joins theirs with "One row for each player" on. Removing an ally removes the player, every character. Sharing reveals your alts to allies, so it has its own switch. If a key is lost (a restored backup, a new PC), two players who already list each other by name make a new one without asking.

### What is sent

| | Guild | Allies |
|---|---|---|
| Kills and deaths, live and caught up | yes | yes |
| All-time totals (the seed) | yes | yes |
| Enemy sightings | yes | not at first: one whisper per ally per sighting |
| Battle haze | yes | no |
| Trail, grudges and their notes | never | never |

### How it travels

- **By whisper, directly, never passed on.** Ann and Bob may both be your allies without being each other's. The cost: an ally who is never online when you are stays behind.
- **New message kinds only:** `J` for the handshake, and `W`, an envelope round the existing exchange (`O`, `E`, `F`). 3.8.6 drops whispers from outside the guild and older versions ignore kinds they don't know. A plain hello must not be used: 3.8.5 and older answer anyone's with their battle haze.
- **At login** you greet each ally once. Those online answer, and each side asks for what it lacks of the other's own events.
- **Live**, a kill is whispered to allies who are online and can't hear it on the guild channel.
- **Cost:** the client allows a burst of 10, then about one message a second (measured in 3.8.6). Ten allies online and 60 kills in an evening is 600 whispers, about ten minutes of sending in all. When several wait for one ally they go as one message (about 20 events fit).
- **Offline allies:** a whisper to someone offline prints "No player named ..." in chat. Warpath hides that line for its own greetings only. GuildBlacklist on Joe's machine does this with a `CHAT_MSG_SYSTEM` filter; it isn't proven for Warpath yet.

### Class and level

Pages take class, level and rank from the guild roster, so allies and former guildmates have none. The greeting carries class and level, and the log keeps them per person. Old logs never saved them, so Thundertotem's rows stay without a class icon.

## Pages

Mock-ups: `python tools/design/allies/mock.py` (needs `WARPATH_WTF`), into `tools/out/design/allies/`. They are the addon's own pages from a patched copy. Guild figures are Joe's real ones; the allies are made up. Game text runs about 11% wider than the renders.

- **The switch** takes the place of "Lethality / All characters", which does nothing on this spread today. The kit's footer switch grows from two parts to three.
- **Guild:** as now, with former guilds listed under the roster. They open read-only. If another of your characters is still in that guild, the page keeps growing.
- **Allies:** the list, requests and the Add button. Your own characters are on it too, with everything they've done in any guild.
- **All:** guildmates and allies in one table, allies marked, each person and event counted once. It has no Add button. It's your own view: no guildmate sees the same totals.
- **Settings:** the Guild section becomes **Sharing** and holds switches and "Open my allies".
- **Map:** the same pins; the tooltip says "ally". The layer rows say "guildmates' and allies'".
- **Ground warnings** count allies' kills and deaths. The wording that says "the guild" needs new lines.

Not picked: one combined table only (B), and a spread of its own (C).

## Battlegrounds (3.9, built in parallel on `battlegrounds`)

1. **Who was beside you is saved by name, not by guild.** Changed 2026-12-15 in the `battlegrounds` worktree (uncommitted then): a match keeps every teammate's name (`m.team`), and `BattleStats.Mates(m)` picks out guildmates when drawing. Allies plug in there.
2. **The same switch.** The Battlegrounds tab's last spread (Together, Members, Matches) has the same unused control, so it takes the same Guild / Allies / All switch.
3. **Match results travel in the same log.** A match becomes a new event version, filed in each open circle. 3.8.6 already keeps and passes on event versions it doesn't know. Members then works for guild and allies with no second protocol. Whoever builds it should agree the fields here first: `LogPack.lua` is shared.
4. **Sending inside** stays off until the probe shows whispers get through; results go out on leaving.

## The Wilds for guild and allies (proposal, 2026-12-15)

Joe, 2026-12-15: "the capability in the ledger to look at mob deaths for ... not just me and all characters, but for future allies ... as well as guild, and then we probably want that same switching capability to like an all".

**What exists.** The Wilds (spread 6) has the footer's two parts, your character and All characters, counted from each character's own death marks (`Ledger.lua` `DeathMark`: `m.how`, `m.cause`, `m.ct` since 3.8.5). Nothing about a mob death leaves your PC: `Record.lua` mints a log event and sends `D` only for a PvP death. Joe's characters have 16 deaths with a recorded cause and 40 PvP deaths (Derelect, levelling: 12 and 6), so a levelling guildmate adds about two wilds deaths per PvP death.

**Old clients would miscount them.** 3.8.6's readers ignore the PvP flag: `LogPack.lua`'s fold counts every non-kill as a death, and the guild pages and pins do the same. A mob death filed as an ordinary `D` event would read as a PvP death on every 3.8.6 guildmate's Guild's War. It must be a **new event version**, which 3.8.6 keeps, passes on and leaves out of its counts (`unknown`, `LogPack.lua` 145 and 275), like the battleground results above.

**The proposal (Claude's, not agreed):**

- **The event:** time, map, cause (the mob's name, or fall, drowning, fatigue), its kind (normal, elite, rare...), your level, **the spot (x and y, as kills and deaths carry them) and the named place** the game shows over the minimap (`GetSubZoneText`, already read on Forever by `Record.lua`'s neutral-town check), e.g. "Fargodeep Mine". Joe, 2026-12-15: "I want to know the spot of the death too. Can be like 'so and so died five times in the same cave lol' kind of thing." Your own death marks gain the named place too (one short string per death). Older deaths have a spot but no name.
- **It only travels in the log,** caught up in the exchange like any event, never live: no chat line, no pin and no ground warning for a guildmate's death to the wilds. The map is for war.
- **Seed:** your past deaths with a cause go with your seed, so a new guildmate or ally gets your whole record (as decided). Deaths before 3.8.5 have no cause and go as a count.
- **One switch, five parts, on the Wilds:** your character · All characters · Guild · Allies · All. Other spreads show only the parts they can answer, the rest greyed, as All characters is greyed on The Guild's War today: spreads 1 to 5 have the first two, The Guild's War the last three. Five parts with a character name may not fit the footer at the game's font widths, so the fix is a row of short labels, decided on a render before building.
- **The page for a circle** keeps its layout: the total, what kills you most, where, at what hour. Claude would add one line under the causes: who the wilds take most ("Grukk has died to the wilds 41 times").
- **All** is guild, allies and your own characters, each death once by identity. Your own view, like All on The Guild's War.
- **Folding** isn't switched on yet. When it is, a 3.8.6 client's fold would drop events it can't read, so a wilds fold needs its own version, and the rule "fold only events you know" must not delete the others.

**Order:** Guild works on 3.8.6's log with no allies, so it can come after step 1; Allies and All come with step 4.

Joe, 2026-12-15, on the proposal: "I want the guild allies all switch states for this as well." The Wilds keeps your character and All characters and adds Guild, Allies and All. How the five fit is below.

### The five-way switch (renders, 2026-12-15)

`python tools/design/ledger-switch/mock.py` (needs `WARPATH_WTF`), into `tools/out/design/ledger-switch/` (`sheet.png`, and one full spread per option). It's the approved footer switch itself (`BookChrome.lua` `Foot:Switch`: gold rim, raised red parts, the chosen part a dark well, never a lit button), patched to take more parts, on Lethality's real Wilds spread, at the game's font widths. Checked first: `chronicle-ledger.md` (Footer, T1), `BookChrome.lua` (the row: switch slot centred at x 343 on the left page, count centred on the right page) and the allies mocks' three-part switch.

| Option | Result |
|---|---|
| A: one row of five, the approved labels | **Doesn't fit.** 424 px: covers the left arrow's spread name and crosses the spine |
| B: one row of five, "Mine" for All characters | **Doesn't fit.** 355 px: still covers the spread name and touches the spine. Neither page has room for five (about 300 px each) |
| C: two rows in the left page's slot | **Collides.** The upper row sits 32 px into the content area, over the Tally's last streak medals; every spread would need laying out again |
| D: split, "Guild / Allies / All" from the spine on the right page | **Collides** with "page 6 of 7" |
| D2: split, "Guild / Allies / All" centred on the right page, no page count | **Fits** on every spread. Costs "page N of 7"; the spread names by the arrows still say where you are |

In D2 the five are one choice across two switches: choosing Guild leaves both of yours raised, and the other way round. Rendered with your character chosen and the mouse over Allies (`D2_yours_hover.png`). Claude's pick then: D2.

**Round 2 (Joe: "I like C, but I would want to make sure this doesn't actually collide with anything on all the other pages"; "even A might be okay if it was scaled down ... the switches could be different sizes").** `collide.py [lift] [scale]` checks a raised row against everything each Ledger spread draws (BookSafe's measure: text by its ink, textures by their rect, scroll windows by what shows), on spreads 1 to 7, this character and All characters, for every character on the account and the sample book, at game font widths, with 4 px clear. `mock.py round2|round3|final` renders.

| Try | Result |
|---|---|
| C as first rendered (full size, upper row raised 32 px) | **Collides on spreads 1 to 5**, every character: Tally's last streak medals, the chronicler lines at the foot of Hours, Classes and Foes, My Lands' print and key reach y 644 to 652; the row starts at 629 |
| A scaled (one row of five) at 100, 90, 85, 80, 75, 70% | **Never fits.** Room beside the longest spread name to 34 px short of the spine: 297 px. At 70% (12 px labels) it's 308. It would take about 65%, labels near 11 px |
| C, both rows scaled and stacked inside the footer row, the lower ending at the fray (697) | 80%: collides (Tally medals, My Lands' key, the account note). 75% and 70%: only My Lands' key (1 px) and the account note on Hours (2 px over), so smaller doesn't help |
| **Picked (Joe, 2026-12-15): C stacked at 75%, My Lands' key 5 px higher (the continent print 5 px shorter, the 20 px gap kept), the Hours account note 6 px higher** | **No collisions** anywhere. `sheet_final.png`: every spread, Guild chosen, and your character chosen with the mouse over Allies |

The 75% switch: labels Friz 13 (the footer's spread names are 18), rows 22.5 px with 2 px between, upper row y 650 to 672.5, lower 674.5 to 697, centred at x 343 as today. The moves to My Lands and Hours are page changes the build makes (`ChronLedgerLands.lua` `G.map.maxh` 446 → 441, `G.key` 646 → 641; `ChronLedgerHours.lua` `only` 648 → 642). Not checked: how small Friz 13 reads in game, and the right page (untouched). The `BookSafe` and `SettingsTab`-style tests would need a check that the footer's two rows clear every spread, from `collide.py`.

## Every field the log carries is used on a page (Joe's rule, 2026-12-15)

Joe: "we just need to make sure we're actually using all the data that we're saving in the ledger is the point here." Two ways round: whatever a circle's log carries shows on some Ledger page in Guild, Allies and All, and nothing is sent that no page uses.

**Today the guild pages use a small part of the log.** Checked 2026-12-15 against `Record.lua` (`Log.Mint`), `LogPack.lua` and `Log.lua` (`OriginTally`, `TallyOf`):

| The log carries | Shown today | Where it could go (Guild / Allies / All) |
|---|---|---|
| Kill and death counts per player, the shared mark | Guild's War rows | the same, and the Tally |
| Map of every kill and death | Guild's Lands | My Lands (continent print and zone list, as one circle) |
| Time of every kill | the hours chart of kills | Hours and Calendar: weekdays, days of the war, the busiest night |
| Time of every death | **nowhere** (deaths aren't put in hours) | Hours, as on your own page |
| Victim's name | the last few, on a row's hover | Foes of Note: who the circle has killed most |
| Victim's class | the victims' icons | Classes |
| Victim's level, race and guild | **nowhere** | Who They Were |
| Killer of a PvP death (name, class, race, guild, level) | **nowhere** | Foes of Note, "struck": who kills the circle most. Ties in with grudges |
| Multi-kill tier | **nowhere** | Tally's medals, Records |
| Feat (avenge and the like) | **nowhere** | Tally (avenged), Records |
| Streak ended by a death | **nowhere** | Records: the circle's best streak and who held it |
| x and y | map pins, ground warnings | stays map-only |
| Folds keep classes, guilds and the 50 most-killed foes per player | **nowhere** (written for pages that don't exist yet) | Classes, Who They Were, Foes of Note |

So the switch isn't only for the Wilds and The Guild's War. **Spreads 1 to 6 can all take Guild, Allies and All** from what the log already has, without sending anything new. Only what the log doesn't carry stays your own: yards walked, sightings, flights, corpse runs, screenshots, and the records built from those or from things never sent (closest call by health, odds, level gap, the longest night).

**What this means for the wilds event above:** each field has its place: time → At what hour, zone → Where the Wilds Strike, cause and kind → the causes list, spot and named place → the deadliest spot (below), level → a line or rows for "at what level the wilds take us" (or the level is left out of the event). Whoever builds it adds the page part in the same step as the field.

**The deadliest spot** (Claude's proposal; the line's place on the page needs a render). Deaths to the wilds are grouped by named place, and by spot (within about 50 yards) where there's no name, such as a road or an older death. At three or more in one place, a chronicler line names it, in the book's voice: numbers in words, third person. For one character: "Lethality has fallen to the wilds four times in Jasperlode Mine." For a circle, the player with the most deaths in one place: "Grukk has fallen to the wilds five times in Fargodeep Mine." Older deaths with no name: "five times at one spot in Elwynn Forest". The joke is in the fact; the voice stays dry. Hovering the line could list the next few spots. No map pins for guildmates' deaths to the wilds yet (Joe, 2026-12-15: "Don't add pins for this yet. I think we will at some point, though, and it's going to have a unique pin different from a PvP death"). The event carries the spot, so pins can come later with no change to what's sent; backlog, "A pin for deaths to the wilds". No chat lines either (Claude's call, open to veto).

**How a page reads a circle:** one function per spread that takes the circle's tally, like `Ledger.Stats` takes a character's. `TallyOf` grows from kills, deaths, lands and kill hours to the full set above, including the folds. Each spread says which parts of the switch it can answer; the rest are greyed.

**Decided (Joe, 2026-12-15): all in one release.** Every spread that can answer a circle gets Guild, Allies and All in the same release as the Wilds' new data: "All in one release". No release has the switch on some spreads and not others.

## Build order

| Step | What | Joe sees |
|---|---|---|
| 1 | The three faults; former guilds; your own events filed with or without a guild; class and level saved | EcIipse's page without Thundertotem's people, and Thundertotem's page back |
| 1b | The Ledger in circles: `TallyOf` grows to every field above (folds included), each spread's circle view, the five-part switch, the wilds event and its seed. Allies and All are greyed until step 4. **Built** (branch `friends`): `LedgerCircle.lua` (the tally, for every view), `ChronLedger.CIRCLES_ON` (step 4 flips it), renders `tools/design/allies/render1b.py` | every Ledger spread in Guild, with the Wilds' guild deaths |
| 2 | Probe, with one ally outside the guild: whispers both ways, the offline line hidden, what an offline whisper returns | a short test |
| 3 | Pairing, the Allies page, the Sharing settings. **Built** (branch `friends`): `Allies.lua`, `ChronAllies.lua`; what's built is in `how-it-works.md` (Allies) | adding an ally |
| 4 | Allies' exchange, live kills, map pins, ground warnings. **Built** (branch `friends`): `AlliesSync.lua`; tests `test_allies.py`; renders `render_built.py` | an ally's kills on your map |
| 5 | Battleground results in the log, after 3.9's records settle | Members for guild and allies |

Step 1 stands alone and needs no allies. Step 1b needs step 1 (circles kept apart) and ships whole: all spreads together. Tests, each proven able to fail: nothing crosses circles (two guilds and an ally on one account, every message captured); a stranger gets nothing but a request; a removed ally gets nothing more; one event held in two circles is drawn once; guild changes mid-session leave no holes; a 3.8.5 and a 3.8.6 client stay quiet when asked.

## Open decisions (Joe)

Settled 2026-12-15 for 3.9.0: the release (everything ships in 3.9.0 except the other battleground pages), and step 2, the whisper test, skipped ("I will skip test step 2. Do your best."). So whispers to allies ship unproven and must fail quietly.

1. **Sightings to allies:** Claude's pick: not at first.
2. **Where the deadliest-spot line goes** on the Wilds, and no chat lines for others' wilds deaths. Built on the left page under the causes, below "who the wilds take most" (`1b_6_guild_madeup.png`, `1b_6_wilds_me_madeup.png`): it fits in every state with about 40 px to spare above the switch.
3. The switch's label size (Friz 13), checked in the first test build.
