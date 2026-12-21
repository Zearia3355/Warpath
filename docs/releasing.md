# Test builds and releases

The repo folder and the game's AddOns folder are separate: files reach the game only by the install script or the CurseForge app. Paths are in `CLAUDE.local.md`.

## Versions
- Fixes and small features stay in the current series (3.10.x). Joe decides what each new minor version is for, so don't offer the next one by default.
- Test builds are `x.y.z-testN`. Any change to installed files gets a new label.
- `## Version:` in `Warpath.toc` is the only one the code reads; keep the comment at the top of `Warpath.lua` in step.
- Batch fixes into one release per play session.

## A test build
1. `check.py` and the affected tests pass, and the working tree holds only committed work.
2. Bump the version label.
3. Copy the SavedVariables to `tools/out/savedvars-backup-<date>-<version>/`.
4. Run `tools/install.ps1`. Tell Joe the label and that `/reload` loads it. Say so if a reload drops anything held only in memory (live enemy sightings).

If the wording is new to players, write the `NEW_IN` entry before installing: Joe reads it in game.

## A release
1. Run `run_full.py` once on the final commit with `WARPATH_WTF` set, under the release version (the What's New page picks its wording by length).
2. In one pass:
   - `CHANGELOG.txt`: newest first, plain language for guildmates, ending with a "Your saved data:" line. Say when guildmates need the new version too.
   - `NEW_IN` in `Options.lua`: one short line a change. A test fails without it.
   - `docs/how-it-works.md`, `docs/decisions.md`, `docs/open-items.md`, `docs/backlog.md`.
   - The version.
3. Give Joe a short summary: what changed, the effect on saved data, and any calls you made yourself.
4. **On his go-ahead:** back up SavedVariables, push `main`, wait for the Test workflow to go green, then tag and push the tag. CI builds and publishes.
5. Done means the log shows the CurseForge upload "Success!" **and** the version is on the [files page](https://www.curseforge.com/wow/addons/warpath-forever/files/all), usually 15 to 25 minutes later. That page refuses curl; use the browser.
6. Joe installs releases from the CurseForge app. Don't run `install.ps1` for a release unless he asks.

## Packaging facts
- Tags are the bare version (`3.10.4`), never `v3.10.4`: the packager publishes the tag as the version.
- `package-as: Warpath` never changes. The CurseForge project is called "Warpath Forever" only because the plain name was taken.
- Libraries are committed in-tree, not pulled as externals: their versions were chosen to work on this client.
- `.gitattributes` pins LF so local and CI builds match byte for byte.
- A failed publish: `gh run rerun <id>` rebuilds from the tag's commit. A packaging fix needs the tag moved.
- The **CurseForge check** workflow tells you whether the API token still works. Never paste a token in chat.
- Nobody should go back to an older version whose `db.v` is lower than their data: its upgrade step can recount totals. Restore a backup instead, with the game closed.
