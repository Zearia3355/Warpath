# Warpath

A World of Warcraft addon for **WoW Forever** (open-world PvP, Interface `16001`, client 1.60.1). It draws your war on the world map, replays it, keeps a Chronicle book of campaigns, dungeons, battlegrounds and grudges, and shares kills, deaths and sightings with guildmates and allies. Real players run it: releases go to CurseForge as **Warpath Forever** (project 1826632).

**Git and these docs are the only source of truth.** There are no mirrors, patch stacks, ledgers, role charters or review gates. One session, one branch, commit as you go.

## Where things are

| Need | Read |
|---|---|
| How a feature behaves today | its section in `docs/how-it-works.md` (search it; don't read it whole) |
| How it should look | `docs/visual-language.md`, before any visual change |
| Why something is the way it is | search `docs/decisions.md` |
| Waiting on Joe or in progress | `docs/open-items.md` |
| Bugs, ideas, parked and declined work | `docs/backlog.md` |
| Running tests and renders, harness traps | `docs/testing.md` |
| Cutting a test build or a release | `docs/releasing.md` |
| What shipped when | `CHANGELOG.txt`, `git log`, tags |
| Original designs, as written at the time | `docs/design/` (history: the code and `how-it-works.md` win) |
| Paths and characters on Joe's PC | `CLAUDE.local.md` (untracked) |

## Working with Joe

- He wants direct analysis and real pushback. No padding, no validation.
- Small or reversible: do it and say what you did. Ask only when the choice is really his.
- Visual changes: show him first, rendered from his real saved data by the real code (`render.py`), with a few clearly different options when the look is open. A one-line text fix or a nudge doesn't need a mock. Final looks are judged in game.
- Change as little as possible from a look he has approved. A dropped control or figure reads as a lost feature.
- Your own design calls: say so in the summary and log them in `docs/decisions.md` as "Claude's call".
- Say whether a change is in his game yet, and what gets it there.
- No scope creep. New ideas go in the backlog.

## Rules that don't bend

- **Never lose saved data.** Upgrades keep all history; hide rather than delete; agree any deletion with Joe first. No `db.v` bump (now 10) without his agreement: new keys are additive with safe defaults.
- **Guildmates on older versions keep working.** The wire format stays compatible, from 3.10.2 on.
- **Never share the player's trail automatically.** The one exception is a campaign the player shares on purpose.
- **Never change `package-as: Warpath`** or the folder name: it would orphan everyone's saved data.
- **Installed files get a new version label every time.** Test builds may go into Joe's AddOns folder for a `/reload` after `check.py` and the affected tests. Releases happen only when he says so.
- **Map marks are anchored to the ground and only fade.** Nothing recomputed from "now" may move or brighten.
- Build UI from the game's own art first. Outside art needs a licence that allows redistribution in an MIT addon; name the source.

### Joe's vetoes
- No custom keybinds, no `Bindings.xml`.
- No camera-pan chat messages for Enemies Nearby, no latency or queue text in UI or chat, no mug button on loot roll rows.
- Mugs: the count shown is received only and account-wide; lists and logs stay per character; no green centre-screen banner; "Cheers!" arrives silently; sending out makes no clink.
- Replays: no edge wash, focus ring, haze or edge particles; the camera and timeline never give away a fight's outcome (`docs/visual-language.md`, 10b).

## Code

Lua 5.1, one shared namespace: each file starts `local ADDON, ns = ...`. `Warpath.toc` is the load order and the file list. `Warpath.lua` holds constants (`ns.C`), state (`ns.S`), helpers and migrations. Each module gets its saved data through `ns.OnBind(fn)`. Prefixes tell you the area: `Chron*` and `Book*` the Chronicle, `Ledger*` its data, `Hud*` overlays, `Replay*`, `Battle*`, `Log*`/`Exchange`/`Share`/`Sync`/`Allies*` sharing.

- Lua allows 200 top-level locals a file and 60 upvalues a function; `check.py` enforces both. `Map.lua` is the closest (about 164).
- Settings are built from `SPEC` in `Options.lua`; each section must fit its page.
- Don't leak globals beyond `WarpathGlobal`, `WarpathDB`, the slash commands and named frames.
- Development probes stay on a branch. They never go in `Warpath.toc` on `main`.

## WoW Forever quirks

- `/reload` loads new files and `.toc` changes. Brand-new textures are the one case not checked.
- Senders arrive as "First Last" with no realm, and `UnitName` gives the first name only. Compare with `ns.IsMe` / `ns.IsEcho`; never build a whisper target by adding a realm. Your own guild addon messages echo back.
- In combat many unit values are hidden ("secret"), and reading one is an error: go through `ns.Foes.Safe`. Messages can be secret during `InChatMessagingLockdown`.
- The combat log is closed to addons; who killed you comes from `C_DeathRecap`, about 0.5 s after the death (`Foes.Recap`), else a guess from recent targets.
- `GetItemInfo` is nil: use `C_Item.GetItemInfo`. Item links use `|cnIQ...`. `ENCOUNTER_END` can shorten boss names.
- Position never reads inside battlegrounds.
- The game ignores alpha on MOD-blend textures: show or hide them, don't fade them.
- Use `IsVisible()`, not `IsShown()`, on Blizzard font strings. Bullet and star glyphs can draw as boxes.
- `HideUIPanel` does nothing in combat.
- SavedVariables are written only at logout or `/reload`. Edit them only with the game closed.

## Testing

| When | Run |
|---|---|
| Working on something | the one test you need: `python tools/harness/test_warpath.py Class.test_name` |
| Before committing it | `python tools/harness/affected.py --run`, once |
| Docs, changelog, version bump | nothing |
| Before a release | `python tools/harness/run_full.py`, once, with `WARPATH_WTF` set |

Green tests don't prove it fits in game: fonts there are about 12% wider than the stand-ins. Get in-game screenshots early.

## Keeping this small

- This file holds only what every session needs, **under 10 KB** (`check.py` warns above that). To add a line, look for one to remove.
- Nothing here records status or history. Status goes in `open-items.md`, history in Git and `CHANGELOG.txt`.
- One fact lives in one place. Correct or delete a stale line when you meet it; don't add a second one beside it.
- `open-items.md` holds open things only. Delete an item when it closes.
- Don't add a rule for a one-off mistake. Fix the cause, or make a test catch it.
