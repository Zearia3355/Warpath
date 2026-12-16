# Replay: building it in game

Handover, 2026-12-15. Joe approved the mock ("we're in a really good spot with the replay feature now") and said "Build it", then asked for the rest to be done in a fresh session. What it should do and why: `replay.md`. This file is how, and what's left.

Everything is on branch `replay`, in the worktree `.claude/worktrees/replay`, **uncommitted**. Nothing is installed. The window was built on 2026-12-15 (Left, below).

## Done

| Piece | File | Proof |
|---|---|---|
| Each campaign keeps its own path | `Path.lua`, hooks in `Record.lua`, `Events.lua`, `Commands.lua` | `test_path.py` (12 tests), `mutate_path.py` |
| The plan: what's shown when, trips, pace, camera, names | `ReplayPlan.lua` (in the `.toc` after `Campaign.lua`) | `test_replay_plan.py` (12, one needs a real save), `mutate_replay_plan.py` |
| Effect art, drawn by script, ours to ship | `Art/replay/*.tga` (16 files, 494 KB), `tools/art/replay_art.py --sheet` | contact sheet `tools/out/art/replay-sheet.png` |
| The look, playable | `tools/design/replay/` (`stage.js` is the plan, `paint.js` the drawing) | `tools/out/design/replay/replay.html` |

`RealNight` in `test_replay_plan.py` plans real campaigns (`WARPATH_NIGHT=<a character's Warpath.lua>`): 26 November comes out as the mock has it (teleport, zeppelin, two flights as a spirit, zeppelin), planned in 0.04 s. A last "teleport" to 1448 in it is only the harness parking the character in Felwood.

## Left

Built 2026-12-15 (second session), uncommitted, not installed:

| Piece | File | Proof |
|---|---|---|
| The window, the seam at both ends, the clock | `Replay.lua` (after `MapButton.lua`, with `ReplayDraw.lua` and `ReplayHud.lua`) | `test_replay.py` (24), `mutate_replay.py` (27 caught) |
| The map: sheets, trail, blood, pins, you, impact | `ReplayDraw.lua` | the same; renders |
| Words, panels, end card | `ReplayHud.lua` | the same; renders |
| The bar, volume, sound kits | `Replay.lua` | the same |
| The Replay button, `/warpath replay [hours]`; the old replay taken out of `Map.lua`, `Commands.lua`, `Warpath.lua` | | `test_replay.py` Button, Command |
| Seeing it | `tools/harness/replay_render.py` (`--moments`, `--seam start|end`) | `tools/out/design/replay/renders/` |
| A round eye for teleports | `Art/replay/iris.tga` (`replay_art.py`) | contact sheet |

Still left: the game. `open-items.md` lists the checks. Not in this build: the Replay button on a campaign in the Chronicle, Arathi, sharing, an effects switch on the bar.

Where the build differs from these notes, and why (all in the decision log):
- The seam keeps the map's torn border: the map you start on is drawn bare over its soft-edged copy and fades as the camera leaves; the zone it ends on gets its border back before the hand-over. With only the soft edge, the edges visibly changed at both ends.
- The opening and closing moves take 1.3 to 3 s by how far they go; a fixed 1.3 s zoomed 13 times in from a continent.
- The end card holds 6 s, then the replay hands back by itself.
- The teleport's eye is a round hole (`iris.tga`) with dark lids round it, not a plain veil.
- Death greys the trail, blood and effects by colour, as well as the tiles by `SetDesaturation`.

## The plan's API

```lua
local src = Plan.FromCampaign(c)        -- or Plan.FromRecent(hours)
local S = Plan.Build(src, stayMapID)    -- stayMapID nil = follow; nil result = nothing to show
S.len, S.over                           -- seconds; the end card runs from S.over to S.len
S.ev    -- kind ("kill" | "death" | "fall"), u, px, py, z, n, c, tag, run, k, d, vk, vd (score with that
        -- foe), ended (streak lost), fell, nth, cause
S.st    -- strokes: z, k (nil | "g" | "f"), p = {{x, y, t}}, deck; Plan.Aboard(s, i): point i is on a ride
S.hops  -- kind ("zeppelin" | "boat" | "hearth" | "teleport" | "spirit" | "later"), u0, u1, A, B, gap, from, to
S.maps  -- z, u, in order;  Plan.MapAt(S, u) -> current, previous
Plan.You(S, u, out)   -> out.x, y, a, t, and h + f (a trip, its progress) or s (a stroke), deck
Plan.Shot(S, u)       -> x, y, width in yards, fight 0..1
Plan.Time(S, u), Plan.When(S, t), Plan.Gone(S, t) -> yards on foot, yards by air or sea
Plan.Names(S, u)      -- newest first: n, c, k, d, u, unnamed
Plan.Rect(mapID)      -- x, y, w, h on the plane, in yards; .on = its continent
```

Places are yards on one plane, y down. `fall` means any death with no enemy player in it: `fell` is true for a real fall, otherwise `cause` may name the creature.

## The window

Checked in the Forever client's UI source (`Gethe/wow-ui-source`, branch `forever`); the reasoning is in `replay.md`, Inside the game's map window.

- **Root:** a frame on `WorldMapFrame.ScrollContainer`, `SetAllPoints`, `SetClipsChildren(true)`, an opaque background, mouse and wheel enabled so nothing reaches the map below. Strata `HIGH` and a level above `host + 3000`: Warpath's map button and the zone standing sit there (`MapButton.lua`).
- **Stage:** one child scaled by `root width / 1002`, so every number from `paint.js` can be used as it is, at any window size. Its height in those units is `1002 * root height / root width`, usually about 668.
- **World:** a child of the stage holding maps, trail, pins and effects. Shaking moves this one frame.
- **Sheets:** one frame per map, 1002 x 668, holding its tiles at fixed places. To move the camera, set the sheet's scale and one anchor: about six frames a tick, not forty tiles. With `k = 1002 / view width`: `scale = rect.w * k / 1002`, and the anchor's offsets are divided by that scale.
  - Tiles: `C_Map.GetMapArtLayers(id)[1]` and `GetMapArtLayerTextures(id, 1)`, laid out as `Book.lua` `WorldPrint` reads them.
  - Explored areas: `C_MapExplorationInfo.GetExploredMapTextures(id)`. Copy the size and texcoord arithmetic from Blizzard's `MapExplorationDataProvider.lua` (the last tile of a row is cut, its file the next power of two from 16). Skip `isShownByMouseOver`.
  - A mask with `Art/replay/soft` on every tile hides the torn border and lets a zone melt into its continent. Kalimdor (1414) uses `soft-west`, the Eastern Kingdoms (1415) `soft-east`; their maps overlap in open sea.
  - Show both continents, the current zone (fading in over 0.7 s) over the previous one, and a city's surrounding zone under it (`Plan.CITY`). Zones fade out as the view passes about 12,000 to 21,000 yards wide. In a stay, only that zone and its continent.
- **Trail:** `Line`s, always opaque (see-through ones bead at each joint).
  - Walked more than 3.2 s ago: one thin dark red line a segment (about 2.6 px, 0.37/0.11/0.06), in a frame per zone with the sheet's transform. Made once, shown as `u` passes them, hidden again when seeking back. Their thickness is in the frame's units, so reset it only when the zone's scale has changed by more than 3%.
  - Newer than that: a small pool in stage space, a dark casing and a bright line, redrawn each tick, the last piece reaching the arrow. Colours and widths: `trail()` in `paint.js`.
  - Flights blue, rides gold, both dashed: cut them into dashes by distance. Crossings stay on the map as a dashed gold line.
- **Order:** maps, old trail, blood, new trail, pins, you, effects, then the screen layers: grey, vignette, flash, letterbox, words, panels, bar.
- **Grey when you die:** `SetDesaturation` on the visible sheets' tiles (only when it has changed by 0.02), plus a dark veil. There's no screen-wide grey in the client.
- **Teleports:** `paint.js` closes an eye of light. Without a cut-out circle that's a black veil, motes (`spark`, additive) round you, and a flash at the middle.
- **Words that land:** a font string in its own frame, scaled; divide its offsets by the scale. Cap the opening scale so a long name fits the width.

## Starting, ending

- **The seam.** Before showing: where the real map is looking. Middle from `GetNormalizedHorizontalScroll()` and `GetNormalizedVerticalScroll()`, width from `host width / (Child width * GetCanvasScale())`, all through `pcall`. Start the replay's camera there and ease to `Plan.Shot(S, 0)` over about 1.3 s while the root fades in over 0.3 s and the bar slides up. If the open map isn't on the plane (the world map), just fade.
- **Ending or closing:** ease to the whole last zone over about 1 s, set the real map to that zone (only out of combat, behind a flag so our own `OnMapChanged` handling ignores it), fade.
- **Stops at once:** the map closing, `PLAYER_REGEN_DISABLED`, the player changing the map.
- **Which campaign:** on a zone, the newest with a kill or death there, else the newest with a path there; on a continent or from `/warpath replay`, the newest with a path, the open one included (`Path.Read` adds the stroke being walked). `/warpath replay 3` uses `Plan.FromRecent`. Nothing to play: one chat line saying so.
- **Map closed:** open it with `ToggleWorldMap` out of combat; in combat, say so (the old `StartReplay` has the wording).

## Controls

A bar at the foot of the picture, about 44 high: play or pause, previous and next fight, a timeline (marks for kills, deaths and falls; the zone strip under it), speed (half, 1, 2, 4), a "Follow me" check box, a volume slider, close. A click on the picture pauses. Switching follow on or off keeps the moment: rebuild the plan and go to `Plan.When(S, t)`.

Remembered in `cfg.replay`: `vol` (60), `fx` (true), `speed` (1). Follow or stay isn't: where you started decides.

**The Replay button:** beside the crossed swords on the map, `Art/replay/play` in the same ring (`ns.MapButtonArt`). Shown only when Warpath is shown on the map and there's something to play there. It moves with the swords if Joe has dragged them.

## Sound

`C_Sound.PlaySoundWithOptions({ soundKitID = , volumeOverride = })`, through `pcall`, falling back to `PlaySound`. Nothing when `cfg.sound` is off. Volume is `cfg.replay.vol / 100` times the share below.

| When | Kits |
|---|---|
| Kill | 46 (critical axe hit) and 956 (mace) at half; from 3 in a row also 3090 (thunderclap), low |
| Death | 956 and 6595 (the Horde's bell) |
| Fall | 956 |
| Zeppelin | 362252 (its horn), low |
| Hearthstone, teleport | 3226 |

Joe: grim, never happy, and not many.

## Taking the old replay out

`Map.lua`: `DrawReplay`, `Draw`'s `limit`, `BuildScene`'s `since`, `D.replay`, and the Replay section at the end. `Redraw` must still skip while a replay plays (`ns.replay.active`). `C.REPLAY_SECONDS` goes. `KEEP_HOURS` stays: it's the trail's 24 hours. `Commands.lua` `H.replay` and its help line.

## Seeing it

The harness can't show this yet, and a green suite has hidden visible faults before (`CLAUDE.md`, lessons from 3.8.5). Write `tools/harness/replay_render.py`: boot a real night, start the replay, set `u`, walk the frame tree (scale, anchors, level, layer, alpha, masks, rotation) and paint it. Real map art is in `tools/out/design/replay/assets/map<ID>.jpg` (from `tools/design/replay/assets.py`), so let the stub's `GetMapArtLayerTextures` name each tile and cut it from there. Set it beside the mock at the same moment: first blood, the sixth kill, Bainekx striking back, a crossing, a teleport, the end card. `book_render.py` has anchors, levels and text to borrow. Keep anchors simple (one point, or all points) and it stays small.

The stub doesn't run `OnUpdate`; call the frame's script by hand.

## Traps

- `Path.Width` keeps the first answer it gets. In tests set `__H.mapYards` (1414 = 36800, 1415 = 35200, 1458 = 959) **before** `login()`.
- `GetMapRectOnMap` gives zone to continent only; no zone overlaps another on this client.
- Lua 5.1: no `goto`, 200 locals a file, 60 upvalues a function. `Replay.lua` will be big: split it (`ReplayDraw.lua`) if `check.py` shows it nearing either.
- A new file needs a full restart of the game, not `/reload`.
- Frame scale is relative to the parent; anchor offsets are in the frame's own scaled units.
- Blizzard's maps and sounds in `tools/out/` never go into the repo.
- The `battlegrounds` worktree also changes `Warpath.toc`, `Commands.lua`, `Warpath.lua`, `Options.lua` and `CHANGELOG.txt`, uncommitted. Expect to merge by hand, and don't edit that worktree.
- Joe's game has the probe build 3.8.6-probe3. Installing this replaces it.

## Done means

- The map button and the command play a real night inside the map window, follow and stay, with every control working.
- Renders beside the mock at the six moments above, looked at, not just made.
- `check.py`, `test_path.py`, `test_replay_plan.py` and a new `test_replay.py` pass, each new test shown to fail; `test_warpath.py` passes once at the end with `WARPATH_WTF` set. CI runs the new files.
- `3.8.7-test1` in the `.toc` and `Warpath.lua`; `CHANGELOG.txt`, the `NEW_IN` entry in `Options.lua`, `docs/how-it-works.md`, `docs/open-items.md` and `main`'s backlog say what exists.
- Not installed, committed or released until Joe says so.

To check in game, in this order: is it smooth; is there a visible jump at the start or end; do the sounds play and obey the volume; do explored areas look right; does entering combat close it cleanly.
