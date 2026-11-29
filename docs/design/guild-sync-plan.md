# Guild sync for the Ledger's guild pages: plan (not built)

Written 2026-11-28 after Joe's report ("I'm not entirely sure the syncing for the guild pages is working"). Nothing here is built. Three decisions are open for Joe at the end. The backlog entry is "The Ledger's guild pages may not be syncing".

## Why

The Guild's War and The Guild's Lands are not synced today. `Ledger.lua` `Guild()` counts the guild pins (`z.gmarks`) one character received while online with sharing on, capped at 300 a zone, never from inside instances. So each of Joe's characters shows different figures (Lethality: Plains Stomper 39 slain; Derelect: 2), the "you" row is an all-time total beside guildmates' partial ones, and "All characters" is greyed on the spread.

## The idea

Each player is the only source of truth for their own figures and sends a **snapshot**, never a delta. A lost message heals on the next send and nothing can count twice.

## The message

A new guild message `T` (tally), proto `1`, one or two messages per character (255 characters each):

- kills, deaths, best streak;
- kills and deaths per land (base 36: map 3 characters, kills 2, deaths 2);
- kills per hour of day (24 values);
- a counter that rises on every change, so a receiver keeps only the newest;
- an epoch (first-install time), so a reinstall's lower counter still replaces the old entry.

Never the trail. Older versions ignore the unknown message.

## When it syncs

| Moment | What happens |
|---|---|
| Login | The existing hello goes out (8 to 16 s after login). Everyone online whispers back their tally with the existing 3 to 20 s spread, and you broadcast yours once. |
| After a fight settles | 60 s after your last kill or death, one broadcast; at most one per 5 minutes; behind kills, deaths and sightings in the send queue. |
| Leaving a battleground or dungeon | One broadcast if anything changed. Sending stays off inside. |
| Opening the Guild spread | If the last sync is over 10 minutes old, ask again. The page shows "as of 21:40". |

Logout is not a trigger: the client doesn't reliably deliver messages sent while logging out.

## Storage

Account-wide (`WarpathGlobal`), per guild, keyed by character. All of an account's characters then show the same page and "All characters" can be enabled on the spread. Members no longer on the roster are hidden, not deleted. No change to per-character saved data, so no `db.v` step.

## The page

- A synced guildmate shows exact all-time figures, the same scope as your own row.
- A guildmate on an older version falls back to today's pin counts, marked "as it reached you".

## Phase 2 (optional): members you never overlap with

Phase 1 covers anyone online at the same time as you at least once. For the rest, one online member chosen by a fixed rule (first name alphabetically among those online, from the roster) relays the stored tallies the requester is missing, counter and epoch unchanged, capped at about 40 entries a request. Ship phase 1 first; add this only if the page still has gaps.

## Tests

Newest counter wins; a lost message heals; sharing off sends and shows nothing; instances defer; an older version ignores `T`; the 255-character limit with many lands; a reinstall (new epoch); the account-wide page on a second character. Each proven to fail with its feature off. Unchecked: whether the harness can run two clients talking to each other; if not, feed messages by hand as the `Share` tests do. In game it needs one guildmate on the new version. The battleground receive problem (`docs/open-items.md`) is separate and stays open.

## Release

3.8.6 (3.9 is battleground mode). Receiver-side for exact rows, so the patch notes say guildmates need the new version too. "Your saved data:" nothing changed; a new account-wide table.

## Open decisions (Joe)

1. One row per character (as the roster) or per player? Claude's pick: per character.
2. All-time figures or since a date? Claude's pick: all-time, matching your own row.
3. Phase 2 relay now or later? Claude's pick: later.
