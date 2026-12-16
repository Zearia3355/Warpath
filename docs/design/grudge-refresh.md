# Grudge refresh (started 2026-12-15)

Branch `grudge-refresh`, worktree `.claude/worktrees/grudge-refresh`. Not installed, not released. It ships in 3.9.0, merged with the other branches by the 3.9 session.

Joe, 2026-12-15: grudges should also hold "people who have pissed me off on my own side"; "automated details about why a grudge might be added", which the user can overwrite; "if someone kills me once, it should offer a grudge", reset to 1 for everyone who updates; and the offer must not be missed.

## What was wrong (checked on Joe's saved data, read only)

- The offer is **off by default** (`GRUDGE_DEFAULTS.auto = "off"`). Joe's is on, after 2 deaths; 1 of his 18 killers had reached 2.
- It is one chat line, good for ten minutes, taken with the war table's skull or `/warpath grudge`.
- 20 of Lethality's 34 PvP deaths have no known killer, so nothing could be offered for them.
- **Typed names never matched the player.** "Inscribe a name" stored `Xaryu Forever-`; the game's units say `Xaryu-Forever`. Four of Joe's five grudges could never be sighted, marked or settled.

## Built: the logic

- Names compare by one form whatever the spelling. Saved keys are not rewritten, so going back to 3.8.6 is safe.
- Offer from the first death. `cfg.grudge.reset` puts every grudge setting back to `GRUDGE_DEFAULTS` once per account; a later choice stands. "Announce on screen" and "Play sounds" are not touched.
- Offers are saved (`gdb.offers`, newest 12) until taken or let go. One per enemy. Let go: not again until they kill you again.
- `r.why` keeps facts, worded by `Grudge.Why`: killed you (where, how many times, streak ended, levels above), won an item (need or greed, where), beat you in a duel, was in your group. `r.note`, the player's own words, is said instead; clearing it brings the reason back.
- `r.side`, "Horde" or "Alliance": which side they are on. You are warned when you see one, and told when one joins your group (inside instances by chat line only).
- The killer may now be an enemy whose nameplate had you targeted, when you never targeted anyone. This also names more killers on death marks and in the Ledger.

## Claude's calls (open to veto)

- No automatic offers for your own side: winning a roll or a duel isn't an offence. You add them, Warpath fills in why.
- ~~No banner for seeing one around town, only for grouping.~~ Overruled by Joe, see below.
- Whispers are never used or saved as a reason.
- Who you grouped with is remembered for two hours, in memory only: a `/reload` forgets it.
- Grudges stay private to your account. GuildBlacklist remains the shared list.

## Joe's picks (2026-12-15)

- **Offer: 2, the war table grows until you answer.** "Now sucks. I think I would go with number 2." No card while dead.
- **Buttons, not words.** Hold and Let go as plain text weren't clear as things to click. Use the allies mock's Accept / Decline button, "a more standardized button we use in many places". Built in the kit as `Book.RowButton` (`BookChrome.lua`); the allies page should use it too once the branches meet.
- **Names must not reach the buttons** (Joe, about the first button mock: "Some of those longer names, they would run into the button, right?"). They did: 17 of the 69 real names in his data, measured at the game's font width. Now the name has the top line to itself and the buttons sit on the second, beside the place, 20 px tall (were 24) and reading "Hold" and "Let go" under "Killed you lately. Hold a grudge?". Checked with "Boomshakala Bonedaddy" and "Eastern Plaguelands, twelve times" (`offers-long-names.png`). The allies mock has the same fault: Accept and Decline sit beside the name, so they should move down too.
- **Sides at a glance.** The first mock-ups didn't show which grudges are Horde and which Alliance.

- **The switch (B)**, and build it: "Yes, build it" (2026-12-15).

## Built: the page and the war table offer

Tests: `tools/harness/test_grudges.py` (24) and `GrudgesPage` in `test_warpath.py`. Renders of the built page: `tools/out/design/grudge-refresh/built.png`. The war table offer can't be rendered by the harness; only its behaviour is tested.

- **The switch** shows one side at a time. Offers sit above the enemy's list. The factions are saved by name (`r.side`), since characters on both sides share the list. A name nobody has met counts as an enemy until met.
- **Move to Horde / Move to Alliance** takes the Waypoint button's place when there is no sighting to go to, for a typed name filed on the wrong side.
- **Your own side** shows "Joined your group" and "Last seen" in place of the slain counts.
- **The reason** sits where the note goes, faded; your own words replace it, and it stays in the tooltip.
- **The offer** is a panel under the war table (`ns.GrudgeOffer`, `Hud.lua`), above it when there's no room below. It shows in the same place with the war table switched off, and never in instances. Clicking it opens the Grudges tab. The chat line stays.
- **"Inscribe a name..." kept no space**: "Xaryu Forever" was saved as "XaryuForever". Fixed.

Claude's calls here: the offer showing with the war table off, the Move button, and the own-side wording.

## Seeing your own side (Joe, 2026-12-15, relayed by the 3.9 session)

"if I'm Horde and I add someone on Horde to the grudge list, will I still get the warning? I would like the answer to be yes." And: "let's reset the settings for everyone so that it should pop up and it should make a noise by default. And then they can go and turn it off later."

- The same banner and sound as an enemy, on a target, a mouseover or a nameplate (`Grudge.SeeFriend`, from `See`). No map crest.
- The side is read from the faction, not from "can I attack them": a duel used to file a friend as an enemy.
- "Again after" counts from when they were last seen. `Grudge.Watch` looks every 5 s, because no event says someone is still there.
- With friendly nameplates off nothing shows they are still there, so if you are within 60 yards of where you last saw them, it takes 10 minutes before they count as met again (Claude's call).
- No second sound when they join your group right after a sighting, nothing while they are in it, and nothing for having just left.
- **What the client doesn't offer:** with friendly nameplates off, walking past one shows Warpath nothing until you target or point at them. Their say, yell or channel messages carry a name and could be a way in; not built.

## Left before a release

- Version 3.9.0, set at the merge, then `NEW_IN`, the changelog and the "Your saved data" line. Draft for players: "Grudges have two pages now: the enemy, and your own side." / "Anyone who kills you is offered as a grudge, on the war table." / "Warpath fills in why; write your own note to replace it." / "You're warned when you see a grudge on either side, or when one joins your group." / "Names you typed in now match the player. Before, most never did." / "Your grudge settings were reset: warnings and sounds are on. Change them in Settings, Grudges."
- Saved data: nothing rewritten, no `db.v` step. New: `gdb.offers`, `r.side`, `r.why`, `cfg.grudge.reset`. Every grudge setting is reset once. Draft line: "Your saved data: all your grudges, notes and history are kept. Your grudge settings were put back to their defaults once (warnings on, offers from the first death); change them in Settings, Grudges."

## Merge notes

- Branch `refs/heads/grudge-refresh`. No new addon files, no `.toc` change, no `db.v` step; new CI line for `test_grudges.py`.
- Shared files touched: `BookChrome.lua` (`Book.RowButton`, `A.rowButton`, a third argument to `Foot:Switch`), `Events.lua`, `Options.lua`, `Warpath.lua`, `Record.lua`, `Foes.lua`, `Hud.lua`, `Chronicle.lua`.
- Player text (`NEW_IN`, changelog) is drafted above, not in the code: it needs the release's entry.

## To check in game

- The offer panel: its look, its place under the war table, and both buttons.
- The row buttons at 20 px tall.
- Does the client give `nameplateNtarget` in combat? If hidden, the new killer detection does nothing.
- The loot and duel lines as this client words them. WhoRolledWhat reads loot rolls here by the same strings.
- Does a level and class come through for party members?
