# Guild sync: a shared war log (plan, not built)

Written 2026-11-29 from a design conversation with Joe. It replaces the 2026-11-28 snapshot plan (each player sending their own totals), which Joe questioned: "Is that really the best way to maintain a common ledger of data in WoW?" Nothing here is built. Open decisions are at the end.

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

## The idea in one paragraph

Each character numbers its own kills and deaths: 1, 2, 3, and so on. Everyone keeps a copy of every guildmate's numbered events. At login you say, in a few bytes, what you already hold. Online guildmates send what you're missing, by number. One of them also passes on other people's events. Because an event is "Bob's #413" wherever it came from, a duplicate is recognised exactly and dropped; nothing can count twice. The map's guild pins are the last 3 days of the log. The chronicle's guild pages are worked out from the whole log. Old events fold into exact totals so the saved data stays small.

## Circles

A **circle** is a group that shares a log. A guild is the only circle built now.

- A circle has an ID, a kind (`guild`; later `friends` or `warband`), and a member rule. A guild circle's ID is faction plus guild name, so an Alliance and a Horde guild with the same name stay apart. Its members are the guild roster.
- Every sync message names its circle. A receiver files what arrives under that circle and nowhere else.
- **Nothing crosses between circles.** A character only loads, sends or relays the log of the circle it's in now. Your Horde alt never sends what your Alliance guild told you. This gets its own test, proven to fail when broken.
- Your **own** events go to the circle you're in when they happen. With more circle kinds later, one kill could go to several circles, each with its own sharing switch.

### Changing guilds
- **Leaving** keeps that guild's log: it stops growing, is compressed and is hidden from that character. Nothing is deleted. Rejoining picks it up again.
- **Joining** starts the new guild's log empty for that character; it fills from guildmates.
- **Wait for the guild before deciding.** Right after login the client can report no guild for a few seconds. Warpath waits for a real answer (`GetGuildInfo`, roster loaded) before choosing a character's circle. Otherwise an early kill could be filed nowhere, or a log treated as left. Tested with a guild that arrives late.

## The log

### What an event holds

| | Kill | Death |
|---|---|---|
| Who | victim: name, class, level, race, guild | killer: name, class, level, race, guild (a best guess, as now: the client hides who killed you) |
| Where | map ID and position | same |
| When | when it happened | same |
| Extras | multi-kill tier, feat, who else had credit | streak it ended, PvP or not |

These are the fields `Record.lua` already saves on your own pins (`n c f lv ra gu`; `kn kc kf lv ra gu pvp`). Level, race and guild are there only when the game showed them at the time. Deaths are the ones Warpath already shares today. Never in the log: the trail, sightings (they're 15-minute marks), grudge notes.

### Numbering
- An event's identity is **originator + number**. The originator is the character's full name plus an **install ID**: a random number saved account-wide in `WarpathGlobal` at first run. A reinstall that wiped saved data gets a new install ID, so numbers never collide with the old ones.
- Numbers are given in order with no gaps on the originator's side. A receiver can say "I have Bob up to 412" and mean every event 1 to 412.

### People, named once
- Each originator's log has a **people list**: "#37 = Grimtusk, orc, warrior, <Blood Oath>". Events say "#37". Class, race and guild are stored once per enemy; level changes, so it stays on the event.
- Numbers belong to the originator (Bob's #37), so relaying needs no agreement between players.
- A message that carries an event about a person the receiver may not have yet also carries that person's entry. A receiver missing an entry asks for it.

### Packed events
An event is only numbers once people are in the list: kind, person, seconds since the originator's previous event (usually small), map, x and y to 1/4096 of the map, level, tier, feat. About **8 to 10 bytes**, against about 50 characters as text.

## Storage

- **Account-wide**, in `WarpathGlobal`, one table per circle, one log per originator. Lethality, Dabank and Derelect in one guild share one copy (today each character keeps its own guild pins).
- Events are kept as **packed strings, one per originator per day**, written in printable characters, because saved data is Lua source and raw bytes would be escaped and grow.
- **Finished days are compressed** (`LibDeflate`) and unpacked only when the chronicle needs them (cached for the session).
- **Detail window** (open decision: 30 or 90 days). Past it, events fold into **totals**:
  - kills and deaths; per map; per hour of day; per enemy class; per enemy guild; best streak;
  - **counts per enemy**, not only a top 20, so folding is exact and two players' folds of the same events always agree;
  - the number range they cover ("Bob, 1 to 400").
- **Folding rule:** only a run of events with no gaps, starting from the oldest, folds. Anyone can fold it, and anyone gets the same result from the same events. A received fold covering events you hold replaces them. A fold you can't make (you have a gap) waits.
- **Starting the log** (first run of the new version): your all-time figures from your own saved data (`db.kills`, `db.deaths`, `z.kills`, `z.pdeaths`, best streaks) become a starting fold, and your own pins (`z.marks`, capped at 300 a zone) inside the detail window become numbered events. The fold counts only what the events don't, so nothing counts twice. Seeds only the guild the character is in at first run (see open decisions).

### Size (estimates, not measured)

| | Today's approach, as text | This plan |
|---|---|---|
| 30 days, 10 active players (~9,000 events) | ~450 KB per character | ~150–200 KB for the whole account |
| 90 days, same guild | ~1.3 MB per character | ~400–500 KB for the whole account |
| A guild you've left | grows nothing, kept as is | compressed, frozen |

Lethality's saved data is about 1.8 MB today, for scale. Measure the real figures with the harness on a synthetic busy guild before choosing the window.

## Sync

### Messages
New addon messages, proto `1`, kinds not used today. Old versions ignore unknown kinds (they count them as malformed in `/warpath share status`; harmless), and the new ones are only sent to guildmates whose hello shows they understand them (below).

| Message | Channel | Carries |
|---|---|---|
| Hello (existing `H`, two fields added) | GUILD, whisper reply | circle fingerprint; seconds online this session |
| Have | whisper | circle; per originator: install ID, highest number held, fold bound |
| Events | whisper | circle; originator; first number; people entries needed; packed events |
| Relay request | whisper | circle; the asker's "have" |

Old versions read only the hello's first fields, so the two new ones are invisible to them (as the version field was in 3.8.1).

### At login
1. The existing hello goes out (8 to 16 s after login). It now ends with a **fingerprint**: a short hash of everything you hold for this circle (each originator's install ID, highest number and fold bound). Plain arithmetic, no bit library: Lua 5.1 has none and the client's `bit` library isn't checked on Forever.
2. Each online guildmate on the new version already whispers a hello back. **Same fingerprint: done.** Most logins and `/reload`s of active players end here, at almost no cost.
3. Different fingerprint: both sides send **Have**.
4. **Everyone sends their own missing events to anyone.** That covers the other direction: your evening's play reaches a guildmate who logs in later while you're online.
5. **One guildmate relays.** After about 20 s the asker knows who answered. It picks one, chosen by a hash of the asker's name over those who answered, so an evening rush of logins spreads over several relayers instead of piling on one. It sends that one a **relay request**, and the relayer sends every originator's events the asker lacks. At most two copies of any event arrive (its maker's and the relayer's); the second is dropped by number.
6. Never sent: your own events back to you; another circle's anything.

### Live
- Your kill and death messages (`K`, `D`) keep their current fields, so old versions keep working, and gain two fields at the end: install ID and event number. Old versions ignore extra fields.
- A receiver on the new version files a live event straight into the log by number. Live and caught-up copies of the same event can no longer double up, so the fuzzy duplicate matching first proposed for pins isn't needed.
- Live chat lines are unchanged. Caught-up events print nothing, at login or later.
- Events from guildmates on old versions keep arriving as today (guild pins, `gmarks`), with no number.

### Leaving a battleground or dungeon
The same hello goes out on leaving an instance. Whatever didn't arrive inside comes in through the normal exchange. That works whether the open investigation's cause is (a) GUILD messages not delivered inside or (b) messages unreadable during chat lockdown. Recording and sending stay off inside, as now.

### Rate and limits
- Sync messages trickle behind kills, deaths and sightings, as the haze sync does (one every 0.5 s when nothing else waits, about 500 bytes a second).
- A separate queue for log messages, fair between recipients, so one big catch-up doesn't starve another. The haze sync's queue (400 messages) is unchanged.
- **Per request:** at most about 60 messages, newest days first. The asker asks again (the next relayer) if it's still behind.
- Estimate: a busy 3 days (~900 events) is about 40 messages packed, about 25 s; about 180 messages, about 90 s, in base 64 if the byte test fails.

### Wire format
- Packed events go out as **near-binary text** (`LibDeflate`'s addon-channel encoding: escapes only the bytes addon messages can't carry, about 1% overhead). About 20 to 25 events per 255-byte message.
- **Not proven on Forever.** Phase 0 checks in game that every byte survives GUILD and WHISPER, including during chat lockdown. GUILD messages echo back to the sender on this client, so the check can run alone; whispers need one guildmate. If any byte fails, use base 64 (about 30% bigger, certain to work).
- Each message stands alone (no message needs another to decode), so a lost message loses only its own events, and the next exchange fills the gap.

## What the player sees

- **Map:** guildmates' kills and deaths from the log show as today's guild pins: full for 2 hours, then fading over 3 days of real time (`GPIN_FULL`, `GPIN_FADE`), from when they happened, not when they arrived. Caught-up pins look like live ones.
- **Chronicle:** The Guild's War and The Guild's Lands come from the log, the same scope for everyone, you included, and the same on every character in the guild. "All characters" can be enabled on the spread. A guildmate on an old version falls back to today's pin counts, marked "as it reached you".
- **Ground warnings** (dangerous, contested, hunting ground; `Ground.lua`): the tone stays **yours only**, from your own haze, kills and deaths, as decided on 2026-11-26. Guildmates count only in the extra sentence ("Guildmates have died here twice"), which today comes from the guild death layers of the haze sync (`DeathField`, `guildDeaths`): from the guildmate who died, only when you've overlapped. From this plan, that sentence also counts guildmates' deaths from the log within `RADIUS`, relayed ones included, each death once (a death in both the haze layer and the log counts once: the log wins for guildmates who have one). The log knows when each death happened, so the sentence could say "twice this week"; wording is Joe's to pick in game. A warning set off by guildmates' fighting on ground you've never fought on would be a new feature, not part of this plan (open decision 6).
- **`/warpath share status`:** one line for the log: how many guildmates, events held, last sync, waiting messages, and a decoded summary of the last message received (packed messages can't be read by eye).
- **No new chat lines.**

## Older versions and saved data

- Guildmates on older versions keep working: they send and receive `K`/`D` as now and never get the new messages. Patch notes say guildmates need the new version for the catch-up and the exact guild pages.
- **Your saved data:** a new account-wide table (`WarpathGlobal`, per circle) and an install ID. Per-character data is unchanged: existing guild pins stay where they are and keep showing until they fade; Ledger counts from them are used only for guildmates with no log. Nothing is deleted. No `db.v` step (the per-character data doesn't change); the account-wide table carries its own version number for later upgrades.
- Built under `pcall` like every upgrade: on error, one chat line, and the log starts empty.

## Libraries

- `LibDeflate` (zlib licence; fine to ship in an MIT addon), committed in-tree like the other libraries, never pulled as an external. Used for compressing finished days and for the addon-channel encoding. Untested on Forever: phase 0 loads it and round-trips data in game.
- No serialiser library: the event format is fixed, so a small packer of our own (in Lua 5.1, arithmetic and `string.char`/`string.byte`) is simpler to test.

## Phases

| Phase | What | Joe checks in game |
|---|---|---|
| 0 | Test build: `/warpath share bytetest` (every byte value over GUILD echo and a whisper; during combat for lockdown), `LibDeflate` round-trip | nothing to look at; one guildmate for the whisper |
| 1 | Circles, the log, numbering, people lists, packed storage, starting the log from saved data, live `K`/`D` with numbers, the Ledger's guild pages from the log | the same guild page on every character; your row matching your own |
| 2 | The exchange: fingerprint, Have, own events, one relayer, the battleground-exit hello, map pins from the log, ground warnings' guild sentence from the log | a guildmate's evening kills on your map the next morning; a death of theirs you weren't online for counted on that ground |
| 3 | Folding past the detail window, compressing finished days, measured sizes | file size after a week |

Phase 1 alone fixes the guild pages for guildmates you overlap with; phase 2 does the rest. They can ship in one release.

## Tests (harness)

Each proven to fail with its feature switched off or its bug put back.

- **Packing:** pack and unpack every field at its limits; a corrupted or cut message is rejected without an error.
- **No double counts:** the same event live, from its maker and from a relayer counts once; a fold plus the events it covers counts once.
- **Folding is the same everywhere:** two holders folding the same events get identical totals; a gap stops the fold.
- **Catch-up:** A plays while B is offline; C overlaps both; B gets A's events through C. A never overlaps anyone: B doesn't get them (the known limit).
- **Fingerprint:** equal holdings exchange nothing past the hello; any difference triggers Have.
- **Circles:** a character never sends, relays or loads another guild's log (two guilds on one account, messages captured); a late guild at login files nothing early.
- **Old versions:** a 3.8.5 guildmate gets no new messages and its `K`/`D` still pin and print; a new receiver handles a hello with no new fields.
- **Instances:** nothing sent inside; the exit hello fires once.
- **Ground warnings:** a relayed guildmate death adds to the sentence; the same death in the haze layer and the log counts once; guildmates' events never change the tone.
- **Limits:** 255 characters per message with long names; queue caps; an evening rush of ten logins spreads across relayers.
- **Saved data:** real characters (`RealData`) boot and start their logs, with per-character SavedVariables unchanged; the first-run fold matches `db.kills` and `db.deaths`.

Two clients talking can be simulated by feeding one's captured messages to another, as the `Share` tests do; whether the harness can hold two addon instances at once is unchecked.

## Release

**3.8.6** (Claude's call: it extends sharing, an existing feature, and 3.9 is battleground mode; open to veto). Probably several test builds. Needs a full restart (new files and a library). Receiver-side, so the patch notes say guildmates need the new version too.

## Related

- **Open investigation, battleground receive** (`open-items.md`). Joe, 2026-11-24: debug that first, before a catch-up design. This plan doesn't depend on which cause holds, and the exit hello covers both; the diagnostics stay in either way. Whether to build before the debugging is open decision 1.
- **Battle haze sync** (`Sync.lua`) stays as it is. Fights that weren't kills aren't in the log, so the haze can't be worked out from it. Relaying haze is not planned.
- **Friends list** (`backlog.md`): built on circles later. Friends would sync by whisper, both sides must add each other, events are never relayed between friends (friendships aren't shared groups), and same faction only.

## Open decisions (Joe)

1. **Build before the battleground debugging?** You said to debug first (2026-11-24). Claude's pick: build; the exit hello fixes either cause, and the debugging can still run.
2. **Detail window: 30 or 90 days?** Claude's pick: 90, if the measured size in phase 3 is close to the estimate (~400–500 KB for the account).
3. **Your past in a guild you join later:** count it, or start from the day you join? Saved pins don't record which guild you were in. Claude's pick: everything for the guild you're in at first run, nothing for one you join later.
4. **Rows per character or per player** on the guild pages? Guildmates don't know which characters are one player's alts. Claude's pick: per character, as the roster.
5. **Release number:** 3.8.6, or does a sync this size deserve a planned minor version?
6. **Ground warnings from guildmates' fighting** on ground you've never fought on ("Guildmates have died here 5 times this week")? Claude's pick: not in this plan; it changes the 2026-11-26 rule that the tone is yours. Into `backlog.md` if wanted.
