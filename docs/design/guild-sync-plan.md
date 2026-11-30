# Guild sync: a shared war log (plan, not built)

Written 2026-11-29 from a design conversation with Joe. It replaces the 2026-11-28 snapshot plan (each player sending their own totals), which Joe questioned: "Is that really the best way to maintain a common ledger of data in WoW?"

**Revised 2026-11-29 after a review** of this plan against `Share.lua`, `Sync.lua` and Joe's real saved data. The review changed: how events are identified, what "Have" carries, who may send what, the hello, the relay, storage, and the folds. It added: sizing for a large guild, faults in today's sending code, and an upgrade plan. Changes that are Claude's proposals are marked "Claude's call" and listed under open decisions. **Built as 3.8.6** (2026-11-29; tested in game as 3.8.6-test1 and test2). What was built, where it departs from this plan and what was measured in game are in `docs/how-it-works.md` (The guild war log). The open decisions below were built with Claude's picks and are still Joe's to change.

It covers two backlog entries with one mechanism:
- "Catch up on guildmates' kills and deaths missed while offline" (the map).
- "The Ledger's guild pages may not be syncing" (the chronicle).

## Why

- **Map.** Kill and death pins go out once, live, over GUILD. Anyone offline at that moment never gets them. Only battle haze catches up at login (`Sync.lua`), and only from the guildmate who made it.
- **Chronicle.** The Guild's War and The Guild's Lands (`Ledger.lua` `Guild()`) count the guild pins (`z.gmarks`) that one character happened to receive: capped at 300 a zone, fading over 3 days, never from inside instances. Each character shows different figures (Lethality: Plains Stomper 39 slain; Derelect: 2), and the "you" row is an all-time total beside partial ones.
- **The limit WoW sets.** There's no shared storage. Data only moves between players who are online at the same time. If two guildmates never overlap, the only way one's kills reach the other is through a third player who passes them on.

## Decided with Joe (2026-11-29)

| Decision | Joe's words or choice |
|---|---|
| A numbered log per player, not snapshots of totals | "Better direction I think" |
| Guildmates pass on each other's events (relay) | Agreed; own-only misses guildmates you never overlap with |
| Events carry full detail: name, class, level, race, guild, zone | Asked for |
| No chat line at login about what was caught up | "I don't want a chat summary at all on login I think this would eventually get too big of a message." |
| Compact storage and a compact exchange (people named once, packed events) | Asked for |
| Characters in different guilds keep separate logs; nothing crosses between guilds | Asked about; this plan's answer |
| Built on "circles", so a friends list can come later without a second protocol | Asked about; friends themselves are in `backlog.md`, not built |
| **Sized for a very large active guild**, not for Joe's guild today | "It would not be a stretch at all for a very large active guild to participate, since this is just all on CurseForge." |
| An upgrade plan, so existing users lose nothing | Asked for; see "Upgrade plan" |

## The idea in one paragraph

Each character numbers its own kills and deaths within each play session. Everyone keeps a copy of every guildmate's numbered events. At login you say, in a few bytes, what you already hold. Online guildmates send what you're missing. One of them also passes on other people's events. Because an event is "Bob's session 3, #17" wherever it came from, a duplicate is recognised exactly and dropped; no copy of an event can count twice. The map's guild pins are the last 3 days of the log. The chronicle's guild pages are worked out from the whole log. Old events fold into totals so the saved data stays small.

## Sized for a large guild

Warpath is public on CurseForge, so the design target is a large guild. The figures below are estimates from this plan's packed sizes, not measurements.

| | Joe's guild today (measured) | Design target (estimate) |
|---|---|---|
| Active players | 4 senders seen | 100 active, 500 on the roster |
| Events | 56 of Lethality's own in two weeks; 79 guild pins held | about 3,000 a day |
| 90 days of detail, packed | a few KB | about 3 MB account-wide: too much, so folding is required from the first release |
| Catching up after a week away | seconds | about 950 messages; about 16 minutes at one a second |
| Hello replies per login | 4 whispers | 100 whispers if everyone answers; 20,000 over an evening of 200 logins and reloads |

What the target forces, each covered below:
- Folding and a fold format version from the first release.
- Hello replies that most guildmates don't send.
- A budget per relayer, and a refusal that sends the asker elsewhere.
- Bounded per-enemy counts in folds.
- A limit on what one member can put into everyone's log.
- A quieter default for chat lines and pins (open decision 12).
- The existing battle haze sync, which has the same per-login cost (open decision 11).

## Circles

A **circle** is a group that shares a log. A guild is the only circle built now.

- A circle has an ID, a kind (`guild`; later `friends` or `warband`), and a member rule. A guild circle's ID is faction plus guild name, so an Alliance and a Horde guild with the same name stay apart. Its members are the guild roster. The realm reads as empty on this client, so it can't be part of the ID; if Forever ever has more than one realm, the ID needs it.
- Every sync message names its circle. A receiver files what arrives under that circle and nowhere else.
- **Nothing crosses between circles.** A character only loads, sends or relays the log of the circle it's in now. Your Horde alt never sends what your Alliance guild told you. This gets its own test, proven to fail when broken.
- Your **own** events go to the circle you're in when they happen. With more circle kinds later, one kill could go to several circles, each with its own sharing switch. An event's identity doesn't include the circle, so the same event can sit in several.

### Changing guilds
- **Leaving** keeps that guild's log: it stops growing and is hidden from that character. Nothing is deleted. Rejoining picks it up again.
- **Joining** starts the new guild's log empty for that character; it fills from guildmates.
- **A renamed guild** looks like leaving one guild and joining another, which would hide the whole log from everyone. Claude's call: when a character's guild name changes and at least half the originators in the old log are on the new roster, the log carries over to the new name. Open decision 10.
- **Wait for the guild before deciding.** Right after login the client can report no guild for a few seconds. Warpath waits for a real answer (`GetGuildInfo`, roster loaded) before choosing a character's circle. Otherwise an early kill could be filed nowhere, or a log treated as left. Tested with a guild that arrives late.

### Who may send what (new in the review)

Today `Receive` in `Share.lua` accepts a Warpath message on any channel from anyone. A stranger who whispers a hello gets your battle haze queued to them (up to 400 messages, as often as they ask); a whispered kill message prints a guild kill line and pins it. Kills also go out on PARTY and RAID, so a non-guildmate's kill reaches you looking like a guildmate's. With a relayed log, anything accepted once is copied to the whole guild.

- **Whispers are accepted only from someone on the guild roster.** Anything else is counted in `/warpath share status` and dropped. This covers today's haze sync too.
- **An event is filed in the guild log only when it arrives on GUILD, or by whisper from a roster member.** Live kills and deaths that arrive on PARTY or RAID still pin and print as now, and are never filed or relayed.
- **A relayed event is accepted only for an originator on the roster**, or one already in the log (a guildmate who has since left).
- **A cap per originator per day** (Claude's call: 500 events). Past it, that originator's events for the day are refused. A real player doesn't reach it; a flood does.
- **`/warpath share forget <name>`** hides one originator's log on your account and stops you relaying it. Hidden, not deleted; `forget` again with `undo` brings it back.
- **The limit that stays.** Nothing can be signed in the game, so any guildmate can make up events in someone else's name, and a relayer passes on what it holds. The checks above keep strangers out and bound the damage; they don't make a guildmate trustworthy.

## The log

### What an event holds

| | Kill | Death |
|---|---|---|
| Who | victim: name, class, level, race, guild | killer: name, class, level, race, guild (a best guess, as now: the client hides who killed you) |
| Where | map ID and position | same |
| When | when it happened, in server time | same |
| Extras | multi-kill tier, feat, shared-kill mark (below) | streak it ended, PvP or not |

These are the fields `Record.lua` already saves on your own pins (`n c f lv ra gu`; `kn kc kf lv ra gu pvp`). Level, race and guild are there only when the game showed them at the time. Deaths are the ones Warpath already shares today. Never in the log: the trail, sightings (they're 15-minute marks), grudge notes.

### Identity: originator, session, number (changed in the review)

The first version gave each character one running number. That fails because saved data is written only at logout. Send events 413 to 420 live, then crash: the counter on disk still says 412, the next session reuses 413 to 420 for different events, and guildmates drop the new ones as duplicates. Restoring a SavedVariables backup (Warpath's own way to go back a version) or copying `WTF` to a second PC does the same.

- An event's identity is **originator + session + number**.
- The **originator** is the character's name plus an **install ID**: a random number saved account-wide in `WarpathGlobal` at first run. Names are compared in one form (no spaces, dashes or case, as `ns.IsMe` does), because this client gives the same character as "First Last" in one place and with a trailing dash in another.
- The **session** is the server time at login. It needs nothing saved, so a crash, a restored backup or a second PC always gets a new one.
- The **number** runs 1, 2, 3 within the session, with no gaps on the originator's side.
- **Lost sessions come back.** After a crash the originator no longer has that session's events, but guildmates do. This is the one case where your own events are sent to you: a guildmate holding sessions of yours that you lack sends them, and they rejoin your log. Your own all-time totals (`db.kills`) are not changed by it; the guild page's "you" row is worked out from the log like everyone else's.
- Rows on the guild pages are by character name, so two install IDs for one character (a reinstall, a second PC) show as one row.

### Time (new in the review)
- Event times are **server time** (`GetServerTime`; other addons on this client use it; phase 0 confirms it exists and agrees between two players). Today's code uses the PC's clock (`time()`).
- A receiver refuses an event dated more than 10 minutes ahead of its own server time. A future-dated pin would otherwise never fade (`GuildFade` treats a negative age as new).
- Anything derived from a time inside the log (hour of day, the day an event belongs to, the detail window) is worked out in server time, never the reader's local time. `Ledger.lua`'s `Hour()` uses local time today; two players in different timezones would fold the same events differently.

### Shared kills (new in the review)
When several guildmates get credit for one enemy, each sends a kill. Since 3.8.3 the map folds these into one pin. In the log they are separate events, one per player, so a guild total built by adding them up would count one death three times.

- Claude's call (open decision 7): each kill event carries a **shared mark**, set by the originator when another guildmate's report of the same enemy was heard first (the rule `NoteKill` already uses). A player's row counts every kill they had credit for. Guild totals, lands and per-enemy counts leave out marked events.
- Two reports sent in the same instant can both be unmarked and count twice. Accepted: it's rare and small.

### People, named once
- Each originator's log has a **people list**: "#37 = Grimtusk, orc, warrior, <Blood Oath>". Events say "#37". Class, race and guild are stored once per enemy; level changes, so it stays on the event.
- Numbers belong to the originator (Bob's #37), so relaying needs no agreement between players.
- A message that carries an event about a person the receiver may not have yet also carries that person's entry. A receiver missing an entry asks for it.

### Packed events, with a version (changed in the review)
An event is only numbers once people are in the list: kind, person, seconds since the originator's previous event (usually small), map, x and y to 1/4096 of the map, level, tier, feat, marks. About **8 to 10 bytes**, against about 50 characters as text.

- Every packed event starts with its **length and a format version**. A client that meets a version it doesn't know keeps the bytes, relays them unchanged and leaves the event out of its own pages. So a later release can add fields without older clients losing or damaging events.
- Every message and every stored block carries the format version too.

## Storage

- **Account-wide**, in `WarpathGlobal`, one table per circle, one log per originator. Lethality, Dabank and Derelect in one guild share one copy (today each character keeps its own guild pins).
- Events are kept as **packed strings in printable characters**, because saved data is Lua source and raw bytes would be escaped and grow. Printable costs a third more than raw bytes.
- **One string per day for the whole circle**, not one per originator per day (changed in the review). A saved file is loaded as one piece of Lua, and Lua 5.1 allows 262,144 distinct values in it; past that the file fails to load (confirmed in the harness's Lua 5.1; not confirmed in the client). 500 members over 90 days as one string each would be 45,000 of those. One string per day is 90.
- **No compression for storage** (changed in the review; Claude's call). A day's packed events are already dense, deflate gains little on them, and its output has to be made printable again at a third more. Phase 3 measures real blocks; `LibDeflate` goes in only if a month at a time comes out clearly smaller. ForeverDungeonJournal ships `LibDeflate` on this client, so the library itself loads on Forever.
- **Detail window** (open decision 2: 30 or 90 days). Past it, events fold into **totals**.

### Folds (changed in the review)
- A fold holds, per originator: kills and deaths; per map; per hour of day (server time); per enemy class; per enemy guild; best streak; the sessions and numbers it covers.
- **Per-enemy counts are bounded.** Exact counts for every enemy, for every originator, for ever, grow as large as the events they replace: in a large guild they would be the biggest thing saved. Claude's call (open decision 8): a fold keeps exact counts for an originator's 50 most-killed enemies and one figure for the rest. The cut is by count, then by name, so everyone makes the same cut from the same events.
- **Folding rule:** only whole sessions fold, oldest first, and only sessions held complete. Anyone can fold them, and anyone gets the same result from the same events. A received fold covering events you hold replaces them. A fold you can't make (you have a hole) waits.
- **Folds carry a fold version.** A fold can't be rebuilt once its events are gone, so the format is fixed before the first release. A client never folds events of an event version it doesn't know, and a fold of a higher version replaces a lower one for the same sessions.
- **Folding doesn't depend on who's looking.** The fold boundary is a server-time date, not "when I last logged in", so two players fold the same sessions on the same day.

### Size (estimates, not measured)

| | Today's approach, as text | This plan |
|---|---|---|
| 30 days, 10 active players (~9,000 events) | ~450 KB per character | ~150–200 KB for the whole account |
| 90 days, same guild | ~1.3 MB per character | ~400–500 KB for the whole account |
| 30 days, 100 active players (~90,000 events) | not workable | ~1 MB of detail, plus folds |
| A guild you've left | grows nothing, kept as is | frozen |

Measured 2026-11-29 for scale: Lethality's saved file is 2.8 MB (the notes said 1.8), about 85% of it roads and flight legs, with about 52,000 distinct values of the 262,144 allowed. The account-wide file is 80 KB. Measure the log's real figures with the harness on a synthetic large guild before choosing the window.

## Sync

### Messages
New addon messages, proto `1`, kinds not used today. Old versions ignore unknown kinds (they count them as malformed in `/warpath share status`; harmless), and the new ones are only sent to guildmates whose hello shows they understand them.

| Message | Channel | Carries |
|---|---|---|
| Hello (existing `H`, fields added) | GUILD | circle fingerprint; your own newest session and number; seconds online this session; events held |
| Hello reply | GUILD | the same fields |
| Have | whisper, to the relayer only | circle; per originator: what's held, as ranges |
| Events | whisper | circle; originator; session; first number; people entries needed; packed events |
| Relay request | whisper | circle; the asker's Have |
| Relay refusal | whisper | circle; "busy" |

Old versions read only the hello's first fields, so the new ones are invisible to them (as the version field was in 3.8.1).

### What "Have" says (changed in the review)
The first version said "I have Bob up to 412", meaning every event 1 to 412. That can't be true: the plan also sends newest days first, caps a request, and accepts that a lost message loses its events. All three leave holes.

- Have lists, per originator, the **ranges** held: the fold boundary, then for each session after it the runs of numbers held. A player with no holes sends one line per originator.
- Have goes to **one guildmate, the relayer**, never to everyone online.

### At login (changed in the review)
1. The hello goes out on GUILD (8 to 16 s after login). It carries a **fingerprint** of what you hold for this circle, and **your own newest session and number**. Plain arithmetic, no bit library: Lua 5.1 has none and the client's `bit` library isn't checked on Forever. The fingerprint leaves out fold boundaries, so two players holding the same events match whenever they folded.
2. **A few guildmates reply, on GUILD, not everyone.** Today every online guildmate whispers a hello back. With 100 online that is 100 whispers per login. Each guildmate now waits a random 1 to 8 s before replying on GUILD, and stays quiet if three replies to that hello have already gone by. Replies are on GUILD so they can be heard and counted.
3. **Own events need no question.** Everyone who hears a hello or a reply sees that player's newest session and number. Anyone missing some asks that player for them directly. That covers your evening's play reaching a guildmate who logs in later while you're online.
4. **Same fingerprint as a replier: nothing more to do with them.** In a busy guild this is the exception, not the rule: someone has always played since you were last on.
5. **One guildmate relays, both ways.** After about 10 s the asker picks the replier that holds the most events and has been online longest (both are in the reply), and sends it a **relay request** with its Have. The relayer sends every originator's events the asker lacks, and asks the asker for anything the asker holds that it lacks. The first version only sent toward the player logging in, so someone who stayed online for days learned nothing from relays.
6. **A relayer has a budget.** Sending is limited per player (below), and a relayer's own live kills share that limit. A relayer serves one catch-up at a time; a second request gets a **refusal**, and the asker tries its next choice.
7. Never sent: another circle's anything.

### Live
- Your kill and death messages (`K`, `D`) keep their current fields, so old versions keep working, and gain fields at the end: install ID, session, number, shared mark. Old versions ignore extra fields. `Share()` cuts a message at 250 characters; kill and death messages are far shorter today, and the new fields are checked on receipt, so a cut message is treated as an unnumbered one.
- A receiver on the new version files a live event straight into the log by its identity. Live and caught-up copies of the same event can no longer double up.
- Live chat lines are unchanged. Caught-up events print nothing, at login or later.
- Events from guildmates on old versions keep arriving as today (guild pins, `gmarks`), with no number.

### Leaving a battleground or dungeon
The same hello goes out on leaving an instance. Whatever didn't arrive inside comes in through the normal exchange. That works whether the open investigation's cause is (a) GUILD messages not delivered inside or (b) messages unreadable during chat lockdown. Recording and sending stay off inside, as now.

### Rate and limits (changed in the review)
- **The client limits addon messages per sender.** Current clients allow a short burst, then about one a second, and return a result code when they refuse (3 = throttled, 11 = lockdown; GuildBlacklist on Joe's machine retries on both). Today's sync sends two a second (`Events.lua`, every tick) and doesn't look at the result. Forever's real limit is unmeasured: phase 0 measures it.
- **A refused message is kept and tried again**, with a pause; never dropped.
- Log messages trickle behind kills, deaths and sightings, at the measured rate.
- A separate queue for log messages, fair between recipients, so one big catch-up doesn't starve another.
- **Per request:** at most about 60 messages, newest days first. The map's 3 days come first; older days follow in later requests, a few per login, so a week away doesn't mean 16 minutes of sending from one guildmate.
- A fold is sent in place of events the receiver can't get in detail (a new member receives each originator's fold, then the detail window). With bounded per-enemy counts a fold is a few messages per originator.

### Wire format
- Packed events go out as **near-binary text**: only the bytes addon messages can't carry are escaped, about 1% overhead. About 20 to 25 events per 255-byte message. The escape is a few lines of our own; it doesn't need a library.
- **Not proven on Forever.** Phase 0 checks in game that every byte survives GUILD and WHISPER, including during chat lockdown. GUILD messages echo back to the sender on this client, so the check can run alone; whispers need one guildmate. If any byte fails, use base 64 (about 30% bigger, certain to work).
- Each message stands alone (no message needs another to decode), so a lost message loses only its own events, and the next exchange fills the hole.

## Faults in today's sending code (found in the review)

These exist in 3.8.5 whatever happens to this plan. They can be fixed in phase 1 or sooner.

| Fault | Where | Effect |
|---|---|---|
| The "sent to this guildmate" time is stamped when history is queued, not when it's sent | `Sync.lua` `Answer`, `db.syncSent[to]` | Anything then lost (a refused send, the 400-message cap, the guildmate logging off) is never sent again unless that spot changes |
| A refused sync send is dropped without a count | `Sync.lua` `Send`, `FlushOne` | Silent loss; `/warpath share status` shows nothing |
| History still goes out inside instances | `Events.lua` ticker: the odd-tick `Sync.FlushOne` has no instance check | Breaks "sending is off inside" |
| The live queue holds 12, newest first, and is emptied on entering an instance | `Share.lua` `Share`, `Events.lua` `RefreshInstance` | A kill just before a battleground starts, or the 13th in a burst, is never shared. The log's catch-up heals this |
| No check on who sent a message | `Share.lua` `Receive` | See "Who may send what" |
| A guildmate's haze fades on the receiver's play clock | `Sync.lua` `OnHistory` | Two players see the same guildmate's haze at different strengths. Left as is |

## What the player sees

- **Map:** guildmates' kills and deaths from the log show as today's guild pins: full for 2 hours, then fading over 3 days of real time (`GPIN_FULL`, `GPIN_FADE`), from when they happened, not when they arrived. Caught-up pins look like live ones.
- **Chronicle:** The Guild's War and The Guild's Lands come from the log, the same scope for everyone, you included, and the same on every character in the guild. "All characters" can be enabled on the spread. A guildmate on an old version, or one who hasn't logged in since updating, falls back to today's pin counts, marked "as it reached you".
- **Ground warnings** (dangerous, contested, hunting ground; `Ground.lua`): from 3.8.6 they already use the whole guild's fighting and yours (Joe, 2026-11-29; built in another session on branch `chronicle`, uncommitted when this was written): the tone counts guildmates' pins (`z.gmarks`) within `RADIUS`, and the guild's haze can set a warning off. Today that's only what reached you live. From this plan the counts come from the log within the detail window, relayed events included, each event once (by identity; guildmates with no log still count from their pins; shared-marked kills are left out, as in guild totals). The log knows when each event happened, so the line could say "this week"; wording is Joe's to pick in game.
- **`/warpath share status`:** one line for the log: how many guildmates, events held, holes, last sync, waiting and refused messages, messages dropped from senders not on the roster, and a decoded summary of the last message received (packed messages can't be read by eye).
- **No new chat lines.**
- **In a large guild** a chat line for every guildmate's kill and up to 300 guild pins a zone are too much. Open decision 12.

## The sharing switch (new in the review)

Claude's call (open decision 9): with sharing off, your events are not put in the log, and turning sharing on never publishes what happened while it was off. Your own pages use your own totals as now. Turning sharing off keeps the logs you hold, hidden, as guild pins are today.

## Upgrade plan (new; Joe asked)

**Nothing existing is changed or deleted.** The log is added beside today's data. The work is in the first run, which can't be redone once guildmates have copied it.

### What stays as it is
- Per-character data: no `db.v` step. Existing guild pins (`z.gmarks`) and haze layers stay and keep showing until they fade.
- **Going back to an older release is safe**, because it ignores the new account-wide table. That holds only while this plan adds no `db.v` step. Rule: the log never moves or rewrites per-character data.
- The account-wide table carries its own version number for later upgrades.
- Built under `pcall` like every upgrade: on error, one chat line, and the log starts empty.

### The first run (the seed)
On a character's first login with the new version, its all-time figures (`db.kills`, `db.deaths`, `z.kills`, `z.pdeaths`, `db.victims`, best streaks) become a starting fold, and its own pins (`z.marks`, capped at 300 a zone) inside the detail window become numbered events in a seed session. The fold counts only what the events don't, so nothing counts twice. It seeds only the guild the character is in at first run (open decision 3).

- **The seed can't be recalled.** Guildmates copy and relay it. So:
  - it's checked against `db.kills` and `db.deaths` on real characters (`RealData`) before release;
  - it carries a **seed version**, and a later release can replace a character's seed with a corrected one of a higher version.
- **A crash in the first session** loses the seed from disk; it runs again at the next login. The seed session has a fixed identity (not a login time) and is built in a fixed order from saved data, so the second run produces the same events and guildmates see nothing new.
- **Characters seed one at a time, as each logs in.** Until then that character's row comes from old pin counts, marked "as it reached you".
- **What the seed can't know:** hour of day and enemy class for kills older than the saved pins. Those totals start from what the pins hold.

### A mixed guild
- Guildmates on older versions keep working: they send and receive `K`/`D` as now and never get the new messages.
- A guildmate's kills that reached you as unnumbered pins, and then arrive again in their seed once they update, must count once. Rule: for a guildmate who has a log, the pages use the log and ignore their old pins; the pins stay on the map until they fade.
- Patch notes say guildmates need the new version for the catch-up and the exact guild pages.

### If the haze sync changes (open decision 11)
Merging or capping the per-guildmate haze layers would change per-character data: a `db.v` 11 step, the old layers hidden rather than deleted, and Joe's agreement first. Not part of this plan unless that decision says so.

### Patch notes
**Your saved data:** a shared guild log is added, account-wide. Nothing you have is changed or removed.

## Libraries

- **None planned** (changed in the review). The packer, the printable encoding and the wire escape are small and our own, in Lua 5.1 arithmetic with `string.char`/`string.byte`, which is simpler to test.
- `LibDeflate` (zlib licence; fine to ship in an MIT addon) only if phase 3's measurements show compression pays; committed in-tree if so.

## Phases

| Phase | What | Joe checks in game |
|---|---|---|
| 0 | Test build: `/warpath share bytetest` (every byte value over GUILD echo and a whisper; during combat for lockdown); `/warpath share ratetest` (how many messages a second before a refusal, and the result codes); `GetServerTime` exists and agrees with a guildmate's | nothing to look at; one guildmate for the whisper |
| 1 | Sender checks; the faults in today's sending; circles, the log, identity, people lists, packed storage with versions, the seed, live `K`/`D` with identity, the Ledger's guild pages from the log | the same guild page on every character; your row matching your own |
| 2 | The exchange: hello fields and quiet replies, own events, Have as ranges, one relayer both ways with a budget, the battleground-exit hello, map pins from the log, ground warnings counting from the log | a guildmate's evening kills on your map the next morning; a death of theirs you weren't online for counted on that ground |
| 3 | Folding past the detail window, measured sizes on a synthetic large guild, the compression question | file size after a week |

The fold format is fixed in phase 1 even though folding is built in phase 3. Phases 1 and 2 can ship in one release.

## Tests (harness)

Each proven to fail with its feature switched off or its bug put back.

- **Packing:** pack and unpack every field at its limits; a corrupted or cut message is rejected without an error; an event of an unknown version is kept, relayed unchanged and left out of the pages.
- **Identity:** a crash after live sends (saved data rolled back) gives a new session and no collision; a restored backup the same; the lost session's events come back from a guildmate.
- **No double counts:** the same event live, from its maker and from a relayer counts once; a fold plus the events it covers counts once; a kill three guildmates share counts once in guild totals and once on each player's row.
- **Folding is the same everywhere:** two holders folding the same events get identical totals, in different timezones and on different days; a hole stops the fold; the per-enemy cut is the same for both; a higher fold version replaces a lower.
- **Time:** an event dated ahead is refused; a pin never shows as newer than now.
- **Catch-up:** A plays while B is offline; C overlaps both; B gets A's events through C. A never overlaps anyone: B doesn't get them (the known limit). A long-online player gets what the asker holds.
- **Have:** holes are reported and filled; newest-first sending followed by a second request leaves none.
- **Fingerprint:** equal holdings exchange nothing past the hello, whatever each has folded; any difference starts an exchange.
- **Who may send:** a whisper from someone off the roster is dropped (hello, history, events); a PARTY kill pins and is never filed or relayed; the per-day cap refuses a flood; `forget` hides and stops relaying.
- **Circles:** a character never sends, relays or loads another guild's log (two guilds on one account, messages captured); a late guild at login files nothing early; a renamed guild keeps its log.
- **Old versions:** a 3.8.5 guildmate gets no new messages and its `K`/`D` still pin and print; a new receiver handles a hello with no new fields.
- **Instances:** nothing sent inside, queued history included; the exit hello fires once.
- **Ground warnings:** a relayed guildmate death counts; the same event as a pin and in the log counts once; a guildmate on an old version still counts from their pins.
- **Limits:** 255 characters per message with long names; a refused send is retried, not lost; with 100 guildmates online a hello draws at most three replies; a busy relayer refuses and the asker moves on.
- **Saved data:** real characters (`RealData`) boot and seed, with per-character SavedVariables unchanged; the seed matches `db.kills` and `db.deaths`; a seed run twice gives identical events; a guildmate updating mid-week isn't counted twice; the `Upgrades` matrix gains the seed for every release tag.
- **Size:** a synthetic large guild's saved file loads, and stays under a set share of the 262,144-value limit.

Two clients talking can be simulated by feeding one's captured messages to another, as the `Share` tests do; whether the harness can hold two addon instances at once is unchecked.

## Release

**3.8.6 or 3.8.7** (Claude's call: it extends sharing, an existing feature, and 3.9 is battleground mode; open to veto). The guild-wide ground warnings are already collecting for 3.8.6 on branch `chronicle`; whether the sync joins them or follows as 3.8.7 is open decision 5. Probably several test builds. Needs a full restart (new files). Receiver-side, so the patch notes say guildmates need the new version too.

## Related

- **Open investigation, battleground receive** (`open-items.md`). Joe, 2026-11-24: debug that first, before a catch-up design. This plan doesn't depend on which cause holds, and the exit hello covers both; the diagnostics stay in either way. Whether to build before the debugging is open decision 1.
- **Battle haze sync** (`Sync.lua`). Fights that weren't kills aren't in the log, so the haze can't be worked out from it. Its sending faults are fixed with this plan; its cost in a large guild is open decision 11. Relaying haze is not planned.
- **Friends list** (`backlog.md`): built on circles later. Friends would sync by whisper, both sides must add each other, events are never relayed between friends (friendships aren't shared groups), and same faction only. A whisper to someone offline prints "No player named" in chat, so friends need an online check before every send.

## Open decisions (Joe)

1. **Build before the battleground debugging?** You said to debug first (2026-11-24). Claude's pick: build; the exit hello fixes either cause, and the debugging can still run.
2. **Detail window: 30 or 90 days?** Claude's pick: 30 for a large guild's sake, unless phase 3 measures 90 as affordable.
3. **Your past in a guild you join later:** count it, or start from the day you join? Saved pins don't record which guild you were in. Claude's pick: everything for the guild you're in at first run, nothing for one you join later.
4. **Rows per character or per player** on the guild pages? Guildmates don't know which characters are one player's alts. Claude's pick: per character, as the roster.
5. **Release number:** 3.8.6, or does a sync this size deserve a planned minor version? 3.8.6 now also carries the guild-wide ground warnings, so the sync may be 3.8.7.
6. **Decided** (Joe, 2026-11-29: "the default should use the data for the whole guild and yourself"): ground warnings use guildmates' fighting. Built separately; this plan only changes where the counts come from.
7. **Shared kills: do guild totals count kills or credits?** Claude's pick: kills, by the shared mark; each player's own row counts every kill they had credit for.
8. **Per-enemy counts in folds:** exact for every enemy for ever (large), or exact for each player's 50 most-killed and one figure for the rest? Claude's pick: the 50.
9. **Sharing off:** are your events left out of the log for good, or held back and published when you turn it on? Claude's pick: left out.
10. **A renamed guild:** carry the log over when half its members are on the new roster? Claude's pick: yes.
11. **The battle haze sync in a large guild:** every online guildmate answers each login with their haze, and each character stores a layer per guildmate per zone. Leave it, cap it to the guildmates whose haze matters most, or merge the layers? Changing it means a `db.v` step. Claude's pick: fix its sending faults now, cap replies as the new hello does, decide storage after measuring.
12. **Chat lines and pins in a large guild:** a quieter default (lines only for notable kills, fewer pins a zone)? Claude's pick: yes, with today's behaviour as a setting.
13. **Who may send:** roster-only whispers, the 500-a-day cap and `/warpath share forget`, as written? Claude's pick: yes.
