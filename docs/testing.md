# Testing outside the game

`tools/harness/` loads the real addon under genuine Lua 5.1 (lupa's `lua51`) against a stubbed WoW API. Setup: `pip install lupa pillow`. Nothing in `tools/` ships. When to run what is in `CLAUDE.md`.

Set this so real characters boot too (the path is in `CLAUDE.local.md`). Tests only read the files, and checksum them to prove it:

    $env:WARPATH_WTF = '<account folder>'

## Commands

| Command | What it does |
|---|---|
| `check.py` | Compiles every file in `.toc` order with the real compiler (local and upvalue limits), lists each file's locals and any `.lua` the `.toc` misses |
| `test_warpath.py [Class[.test]]` | The main suite. `test_*.py` beside it cover one system each |
| `affected.py [files] [--run]` | Picks the tests that cover your changes. `--run` runs them in parallel, core files included. It prints UNMAPPED for a file it doesn't know: add the file to its `MAP` |
| `run_full.py` | Everything, in parallel, each real character's spacing check in its own process. Logs in `tools/out/full-run/` |
| `turns.py` | Who has the test turn, who is waiting, and how many slots are in use |
| `mutate_*.py` | Put known bugs back and check the tests catch them |
| `upgrade_matrix.py [tags]` | Every past release saves a session, then today's code upgrades it. Also the `Upgrades` test |
| `render.py --char Name-Realm [--map ID]` | The map from real saved data. Repeat `--ref` for before and after; `--ref work` is the working copy; `--backdrop shot.png --canvas x1,y1,x2,y2` draws over a screenshot |
| `render.py --book <tab> [--char ...] [--page N]` | The Chronicle from the real code. `--fonts game` sizes text to the client's measured widths |
| `replay_render.py` | Frames of a replay |
| `test_spacing.py --audit` | Every spacing violation in the book. `--layout mock.json` checks a mockup's boxes |

**Big runs take turns across the whole PC**, every worktree included: a second `affected.py --run` or `run_full.py` waits, says who has the turn, and starts by itself. So run them in the background and never start a second copy. Single tests and renders don't queue, but at most 8 harness processes run at once (`turns.py`).

CI runs the full set on every push to `main`, except `test_spacing` and `test_dungeon_loot`, which need Windows fonts. Those two run only on the PC, so a local `run_full.py` before a release is not optional.

## Reading a failure

- **It may be the stub's fault.** Unknown globals stay nil, as in the client; a missing stub fails by name, so add the stub. Widgets accept any method as a no-op.
- Real-character tests can fail while Joe is playing, because a logout changes the files they checksum. Re-run that one alone.
- `math.random` differs between Windows and Linux. A test that depends on draws should install its own generator; `WARPATH_SEED=<n>` varies `test_sync_exchange.py`.
- Time is controlled: `wow.H.now` is the wall clock and `wow.advance(s)` runs timers. To simulate days of play, set `ns.db.play.days` and nudge `H.now` by a second, or the cached clock doesn't move.
- Maps are 4000 yards wide unless `__H.mapYards[id]` is set before `login()`.

## Writing a test

- **Prove it can fail** by putting the bug back for a moment. Several first versions passed against their own bug.
- Measure what is drawn (lines, positions), not pixel brightness. `book_render.measure_book` gives a page's records without painting it, about 40 times faster than `render_book`: paint only when the test reads pixels.
- Layout tests use the game's font widths and the longest wording a view can show. If a fix depends on how wide the client draws a font, it's the wrong fix: use a second line or a fixed slot.
- `Steadiness`, `RoadFading` and `Lingering` guard "anchored and only fades": time passes, nothing is walked, and no ink may appear or strengthen.
- A string no sample book draws is never measured. Give `FULL` in `test_spacing.py` data that draws it.

## What renders can and can't show

- Trust them for geometry, colour, alpha, order and text fit. Map art and icons are stand-ins.
- Judge map colours over a real screenshot (`--backdrop`): gold looked fine on the stand-in and vanished on the real parchment.
- Judge at normal size. A road is 4 to 6 px wide at default zoom.
- Final looks are checked in game, on a character that has the data in question.

## Map rects

`map_rects.lua` holds the client's real zone placement. `render.py` reports a map the capture didn't cover as "not placed". After visiting new zones, run this in game on that character and `/reload`; the harness picks up `WarpathGlobal.mapRects`:

    /run local m,t=WarpathDB.maps,{} for a in pairs(m) do for b in pairs(m) do local ok,x,X,y,Y=pcall(C_Map.GetMapRectOnMap,a,b) if ok and x then t[a]=t[a] or {} t[a][b]={x,X,y,Y} end end end WarpathGlobal.mapRects=t
