#!/usr/bin/env python3
"""Which tests a change needs: before a commit (CLAUDE.md, Testing).

    python tools/harness/affected.py                  # working copy vs HEAD (git diff --name-only HEAD)
    python tools/harness/affected.py --base release-3.9
    python tools/harness/affected.py --patch my.diff  # a patch file (what a sandbox thread hands over)
    python tools/harness/affected.py Map.lua ChronLedgerWilds.lua
    python tools/harness/affected.py --run            # run what it prints, in parallel (logs in tools/out/affected-run)
    python tools/harness/affected.py --patch my.diff --real-only   # the PC, landing a patch a sandbox thread
                                                      # already tested: only the real-character tests

Prints check.py plus the test classes that cover the changed files, and WARPATH_TABS so BookSafe
renders only the tabs the change can move. The full suite (run_full.py) is for a beta build, not
for this. A file it doesn't know prints UNMAPPED: add it to MAP below rather than guessing.
"""
import argparse, os, re, subprocess, sys
from pathlib import Path

import run_full

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent

MAPS = "MapDrawing MapSeals Steadiness TrailOnRoads OldTrail Roads RoadFading Lingering Flights FlightsOnContinents SpiritHealers LayerSplit"
SHARE = "Share Lines SharingOff LayerSplit Ledger LedgerSnapshot LedgerCircles"
SETTINGS = "Settings AlertSettings SettingsTab SettingsPage SettingsGreying NewIn KillCards MapButton"
LEDGER = "Ledger LedgerSnapshot LedgerPages LedgerContents LedgerSwitchClear LedgerCircles"
# The book's shared kit: every page draws with it, so every page's tests run (but not the map,
# sharing or probe tests, which never touch the book).
BOOK = ("BookRender BookSafe BookTabs SmallCaps GiltInitial BookFonts ArtTextures CampaignsPage WorldPrint CampaignsRealData "
        "GrudgesPage GrudgesScales GrudgesRealData WarpathPage SettingsPage SettingsTab " + LEDGER + " Battlegrounds "
        "BookMotion BookSounds CoverOpening NameHovers ClassInkRule FooterMargin FooterWho TopTabsOpenFirstPage")
ALL = None  # every class in test_warpath.py

# (pattern on the repo-relative path, test_warpath classes, BookSafe tabs, other scripts)
MAP = [
    # harness: a change to the stub or the loader can change any result
    (r"tools/harness/(wow_stub\.lua|harness\.py|globalstrings\.lua)$", ALL, "*", ["test_*.py"]),
    (r"tools/harness/make_globalstrings\.py$", "", "", []),
    (r"tools/harness/book_render\.py$", BOOK, "*", []),
    (r"tools/harness/(render|replay_render|film_render|chronicler_samples)\.py$", "", "", []),   # render tools: no tests pin them
    (r"tools/harness/map_rects\.lua$", MAPS, "", []),
    (r"tools/harness/tooltip_sim\.lua$", "", "", ["test_tips.py"]),
    (r"tools/harness/foes_sample\.lua$", "", "", ["test_spacing.py"]),
    (r"tools/harness/test_warpath\.py$", "<hunks>", "", []),                            # the classes the hunks are in
    (r"tools/harness/(test_\w+|mutate_\w+)\.py$", "", "", ["<self>"]),
    (r"tools/harness/check\.py$", "", "", []),
    (r"tools/harness/farm_realsave\.py$", "", "", []),   # run by hand, against another checkout
    (r"tools/harness/affected\.py$", "", "", []),
    (r"tools/harness/(run_full|turns)\.py$", "", "", ["test_turns.py"]),
    (r"tools/art/", "ArtTextures BookRender", "*", []),
    (r"tools/design/", "", "", []),   # previews and checks against the client: no tests pin them
    (r"(docs/|CHANGELOG|\.md$|\.pkgmeta|LICENSE|\.github/)", "", "", []),
    # addon core: loading, saved data, commands
    (r"^(Warpath\.lua|Warpath\.toc|Events\.lua|Record\.lua|Commands\.lua)$", ALL, "*", []),
    (r"^(Libs/|Minimap\.lua|MapButton\.lua)", "Boot MapButton", "", []),
    # 3.10: the Warpath page's key draws its pins through Map.lua's Look (seals included)
    # 3.10.1 audit: rows are first-match, so Path and Linger get their own rows (Path's scripts
    # and Linger's HudAlerts were never picked while they shared this one)
    (r"^Path\.lua$", MAPS + " Overlay GroundWarnings SharingOff WarpathPage", "warpath", ["test_path.py", "mutate_path.py"]),
    (r"^Linger\.lua$", "Boot HudAlerts Overlay GroundWarnings SharingOff WarpathPage " + MAPS, "warpath", []),
    # 3.10.6: guildmates' kills and deaths on the map are pinned down in test_logview.py
    (r"^Map\.lua$", MAPS + " Overlay GroundWarnings SharingOff WarpathPage", "warpath", ["test_logview.py", "mutate_logview.py"]),
    (r"^(Zone|Flights|Spirits)\.lua$", MAPS + " Overlay GroundWarnings SharingOff WarpathPage", "warpath", []),
    (r"^(Ground|Overlay|Foes)\.lua$", "Overlay GroundWarnings SharingOff Share CentreMessages", "", []),
    (r"^(Log|LogPack|LogSeed)\.lua$", SHARE, "ledger", ["test_*sync*.py", "test_log.py", "mutate_log.py"]),
    (r"^LogView\.lua$", SHARE, "ledger", ["test_*sync*.py", "test_logview.py", "mutate_logview.py"]),
    (r"^Exchange\.lua$", SHARE, "ledger", ["test_*sync*.py", "mutate_exchange.py"]),
    (r"^(Share|Sync|Feats|Phrases)\.lua$", SHARE, "ledger", ["test_*sync*.py"]),
    (r"^(Allies|AlliesSync|ChronAllies)\.lua$", SHARE + " LedgerPages", "ledger", ["test_*allies*.py"]),
    (r"^Options\.lua$", SETTINGS + " WarpathPage BookTabs", "settings warpath", []),
    (r"^Chronicler\.lua$", "Chronicler CampaignsPage RealData", "campaigns", []),
    (r"^(Book|BookChrome|BookHover|BookTip|Chronicle|ChronShared|Etch)\.lua$", BOOK, "*", ["test_etch_speed.py", "test_hover.py", "test_favorites.py", "test_tips.py"]),
    (r"^(Art/book/|Fonts/)", BOOK, "*", []),
    (r"^(ChronCamp\w*|Campaign)\.lua$", "CampaignsPage WorldPrint CampaignsRealData BookSafe", "campaigns", ["test_favorites.py"]),
    (r"^CampShare\.lua$", "CampaignsPage BookSafe", "campaigns", ["test_campshare.py"]),
    (r"^(ChronGrudges|ChronFoesList|Fights|Grudge)\.lua$", "GrudgesPage GrudgesScales GrudgesRealData BookSafe CentreMessages", "grudges", ["test_grudges.py"]),
    (r"^ChronLedgerTravels\.lua$", LEDGER + " LedgerTravels AtlasMapMode BookSafe " + MAPS, "ledger", []),   # before ChronLedger\w*
    (r"^(Ledger|LedgerCircle|LedgerLands\w*|ChronLedger\w*)\.lua$", LEDGER + " LedgerTravels BookSafe", "ledger", []),   # 3.10 LedgerLands*: the political map
    (r"^ChronWarpath\.lua$", "WarpathPage NewIn BookSafe", "warpath", []),
    (r"^(ChronBattle\w*|Battle|BattleStats|BattleReplay|BattleFilm|Queue)\.lua$", "Battlegrounds BattlegroundsMapFrame BattleQueue BookSafe", "battlegrounds", []),
    (r"^BattleShare\.lua$|^tools/harness/bg_\w+_sample\.lua$", "Battlegrounds BattleShare BattleQueue BookSafe", "battlegrounds", []),
    (r"^HudBattle\.lua$", "BattleHUD Battlegrounds", "", []),
    (r"^Film\w*\.lua$|^Art/film/", "Boot", "", ["test_film.py"]),
    (r"^(Replay|ReplayDraw|ReplayHud|ReplayPlan|ReplayPlaces|ReplayInside|ReplayDice|ReplayRead|ReplayVoice|BattleFilm)\.lua$|^Art/replay/", "Boot", "",
     ["test_replay.py", "test_replay_plan.py", "test_replay_deeds.py", "test_replay_voice.py", "mutate_replay.py", "mutate_replay_plan.py"]),
    (r"^Hud\.lua$|^Linger\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour " + MAPS, "", ["test_screen.py"]),
    (r"^HudBoxes\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour", "", ["test_mugs.py", "test_hud_revamp.py"]),
    (r"^HudInstance\.lua$", "Boot HudBoxes", "", ["test_hud_revamp.py", "test_rollcalls.py", "test_rares.py"]),
    (r"^HudRolls\.lua$", "Boot HudBoxes", "", ["test_hud_revamp.py", "test_rollcalls.py", "test_rolls_quiet.py"]),
    # 3.11.1: a rare in a dungeon, on its nameplate and the overlay
    (r"^HudRares\.lua$", "Boot HudBoxes", "", ["test_rares.py", "test_hud_revamp.py"]),
    # 3.10.2: the war table tour
    (r"^Tour\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour", "", ["test_mugs.py", "test_screen.py"]),
    # 3.10.6: how much stays on screen, the setup card, the realm's kind
    (r"^Screen\.lua$", "Boot HudBoxes WarTableTour " + SETTINGS, "", ["test_screen.py"]),
    # 3.9.0: the Dungeons tab and its lore, Deeds and its sharing, the Atlas and My Travels
    (r"^(ChronDungeons|ChronDungeonPage|ChronDungeonGraph|ChronRaids|BookPen|DungeonLore)\.lua$", "BookTabs BookSafe LedgerTravels", "dungeons",
     ["test_dungeon_list.py", "test_dungeon_hero.py", "test_dungeon_lore.py", "test_dgshare.py", "test_dungeon_loot.py", "test_boss_loot.py", "test_deeds.py", "test_hud_revamp.py"]),
    (r"^(Deeds|OldJournal)\.lua$", "Boot CampaignsPage LedgerTravels", "campaigns ledger dungeons",
     ["test_deeds.py", "test_boss_loot.py", "test_loot_gate.py", "test_farm.py", "test_dungeon_list.py", "test_replay_deeds.py", "test_dgshare.py", "test_favorites.py"]),
    (r"^Farm\.lua$", "Boot HudBoxes", "dungeons", ["test_farm.py", "test_deeds.py", "test_hud_revamp.py", "test_rolls_quiet.py"]),
    (r"^DgShare\.lua$", "Boot", "dungeons", ["test_deeds.py", "test_dgshare.py", "test_*sync*.py"]),
    (r"^(Atlas|AtlasMap|ChronLedgerTravels)\.lua$", "LedgerTravels AtlasMapMode BookSafe " + MAPS, "ledger", []),
    (r"^Art/map/", "MapSeals WarpathPage", "warpath", []),   # 3.10 the map marks' seals
    # 3.10: the silent life recorder and its probe (no page, no chat, nothing sent)
    (r"^(Life|LifeProbe)\.lua$", "Boot", "", ["test_life.py"]),
    # 3.10: raise a mug (the gesture, its moments and its transport)
    (r"^(Mugs|Gesture)\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour", "", ["test_mugs.py", "test_chat_patterns.py", "test_screen.py"]),
    # raid probe build only: what a raid lets an addon read
    (r"^(glow\.tga|Art/)", "ArtTextures", "", []),
]


def classes_in_file():
    src = (HERE / "test_warpath.py").read_text(encoding="utf-8")
    return [(src[: m.start()].count("\n") + 1, m.group(1)) for m in re.finditer(r"(?m)^class (\w+)\(", src)]


def hunk_classes(diff_text):
    """test_warpath.py classes a diff's hunks touch (by the new file's line numbers)."""
    spans = classes_in_file()
    out, inside = set(), False
    for line in diff_text.splitlines():
        if line.startswith("+++ "):
            inside = line.rstrip().endswith("test_warpath.py")
        elif inside and line.startswith("@@"):
            m = re.match(r"@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))?", line)
            start, n = int(m.group(1)), int(m.group(2) or 1)
            for ln in range(start, start + max(n, 1)):
                owner = [c for l0, c in spans if l0 <= ln]
                if owner:
                    out.add(owner[-1])
                else:
                    return None   # module-level helpers: every class may use them
    return out


def changed(args):
    if args.patch:
        text = Path(args.patch).read_text(encoding="utf-8", errors="replace")
        files = re.findall(r"(?m)^\+\+\+ (?:[^/\s]+/)?(\S+)", text)
        return [f for f in files if f != "/dev/null"], text
    if args.files:
        return args.files, None
    base = args.base or "HEAD"
    names = subprocess.run(["git", "diff", "--name-only", base], cwd=REPO, capture_output=True, text=True).stdout.split()
    names += subprocess.run(["git", "ls-files", "--others", "--exclude-standard"], cwd=REPO,
                            capture_output=True, text=True).stdout.split()
    text = subprocess.run(["git", "diff", base, "--", "tools/harness/test_warpath.py"], cwd=REPO,
                          capture_output=True, text=True).stdout
    return names, text


def plan(files, diff_text):
    classes, tabs, scripts, unmapped, everything = set(), set(), set(), [], False
    for f in files:
        f = f.replace("\\", "/")
        for pat, cls, tb, sc in MAP:
            if re.search(pat, f):
                if cls is ALL:
                    everything = True
                elif cls == "<hunks>":
                    got = hunk_classes(diff_text or "") if diff_text is not None else None
                    if got is None:
                        everything = True
                    else:
                        classes |= got
                else:
                    classes |= set(cls.split())
                tabs |= set(tb.split()) if tb != "*" else {"*"}
                for s in sc:
                    scripts.add(Path(f).name if s == "<self>" else s)
                break
        else:
            unmapped.append(f)
    # every change that can move a page runs the spacing check on it too
    # (2026-12-20, Joe: overflow caught generally; until then BookSpacing ran
    # only in the full suite and in mocks, so a page change never met it)
    if everything or "BookSafe" in classes or tabs:
        scripts.add("test_spacing.py")
    if "*" in tabs:
        tabs = set()          # no filter: BookSafe renders every tab
    elif tabs and "BookSafe" not in classes:
        tabs = set()
    return everything, classes, tabs, scripts, unmapped


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="*")
    ap.add_argument("--base")
    ap.add_argument("--patch")
    ap.add_argument("--run", action="store_true")
    ap.add_argument("--real-only", action="store_true",
                    help="only the picked tests that boot real characters (needs WARPATH_WTF); for landing a patch whose "
                         "other tests already passed on the same baseline in a sandbox")
    args = ap.parse_args()
    files, diff_text = changed(args)
    if not files:
        print("No changes.")
        return 0
    everything, classes, tabs, scripts, unmapped = plan(files, diff_text)
    names = run_full.classes() if everything else sorted(classes)
    if everything:
        print("Core or harness file changed: every test_warpath class.")
    tabs = ",".join(sorted(tabs)) or None
    stems = {p.stem for s in scripts for p in HERE.glob(s)} - {"test_warpath"}
    if args.real_only:
        # one process: a class with no real-character test would count as a failure on its own
        jobs = [("warpath-real", ["tools/harness/test_warpath.py", *([] if everything else names), "-k", "real", "-k", "Real"],
                 {"WARPATH_TABS": tabs} if tabs else {})] if names else []
    else:
        jobs = run_full.script_jobs(sorted(stems), tabs) + run_full.warpath_jobs(names, tabs)
    print("Changed:", ", ".join(files))
    if unmapped:
        print("UNMAPPED (add to affected.py MAP; until then run what covers it by hand):", ", ".join(unmapped))
    print("  tools/harness/check.py")
    for name, cmd, env in jobs:
        print("  " + " ".join([f"{k}={v}" for k, v in env.items()] + cmd))
    if not args.run:
        return 0
    if subprocess.run([sys.executable or "python", "tools/harness/check.py"], cwd=REPO).returncode:
        return 1
    return run_full.run_jobs(jobs, run_full.JOBS, REPO / "tools" / "out" / "affected-run") if jobs else 0


if __name__ == "__main__":
    sys.exit(main())
