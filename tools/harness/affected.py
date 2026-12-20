#!/usr/bin/env python3
"""Which tests a change needs: the iteration tiers of "When to run what" (CLAUDE.md, Testing).

    python tools/harness/affected.py                  # working copy vs HEAD (git diff --name-only HEAD)
    python tools/harness/affected.py --base release-3.9
    python tools/harness/affected.py --patch my.diff  # a patch file (what a sandbox thread hands over)
    python tools/harness/affected.py Map.lua ChronLedgerWilds.lua
    python tools/harness/affected.py --run            # run what it prints
    python tools/harness/affected.py --patch my.diff --real-only   # the PC, landing a patch a sandbox thread
                                                      # already tested: only the real-character tests

Prints check.py plus the test classes that cover the changed files, and WARPATH_TABS so BookSafe
renders only the tabs the change can move. The full suite (run_full.py) is for a beta build, not
for this. A file it doesn't know prints UNMAPPED: add it to MAP below rather than guessing.
"""
import argparse, os, re, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent

MAPS = "MapDrawing MapSeals Steadiness TrailOnRoads OldTrail Roads RoadFading Lingering Flights FlightsOnContinents SpiritHealers LayerSplit"
SHARE = "Share Lines SharingOff LayerSplit Ledger LedgerSnapshot LedgerCircles"
SETTINGS = "Settings AlertSettings SettingsTab SettingsPage SettingsGreying NewIn KillCards MapButton"
LEDGER = "Ledger LedgerSnapshot LedgerPages LedgerContents LedgerSwitchClear LedgerCircles"
# The book's shared kit: every page draws with it, so every page's tests run (but not the map,
# sharing or probe tests, which never touch the book).
BOOK = ("BookRender BookSafe BookTabs SmallCaps GiltInitial BookFonts ArtTextures CampaignsPage WorldPrint CampaignsRealData "
        "GrudgesPage GrudgesScales GrudgesRealData WarpathPage SettingsPage SettingsTab " + LEDGER + " Battlegrounds")
ALL = None  # every class in test_warpath.py (the fast way is still one tier below the full suite: no WTF)

# (pattern on the repo-relative path, test_warpath classes, BookSafe tabs, other scripts)
MAP = [
    # harness: a change to the stub or the loader can change any result
    (r"tools/harness/(wow_stub\.lua|harness\.py|globalstrings\.lua)$", ALL, "*", ["test_*.py"]),
    (r"tools/harness/make_globalstrings\.py$", "", "", []),
    (r"tools/harness/book_render\.py$", BOOK, "*", []),
    (r"tools/harness/(render|replay_render|chronicler_samples)\.py$", "", "", []),   # render tools: no tests pin them
    (r"tools/harness/map_rects\.lua$", MAPS, "", []),
    (r"tools/harness/test_warpath\.py$", "<hunks>", "", []),                            # the classes the hunks are in
    (r"tools/harness/(test_\w+|mutate_\w+)\.py$", "", "", ["<self>"]),
    (r"tools/harness/check\.py$", "", "", []),
    (r"tools/harness/affected\.py$|tools/harness/run_full\.py$", "", "", []),
    (r"tools/art/", "ArtTextures BookRender", "*", []),
    (r"(docs/|CHANGELOG|\.md$|\.pkgmeta|LICENSE|\.github/)", "", "", []),
    # addon core: loading, saved data, commands
    (r"^(Warpath\.lua|Warpath\.toc|Events\.lua|Record\.lua|Commands\.lua)$", ALL, "*", []),
    (r"^(Libs/|Minimap\.lua|MapButton\.lua)", "Boot MapButton", "", []),
    # 3.10: the Warpath page's key draws its pins through Map.lua's Look (seals included)
    # 3.10.1 audit: rows are first-match, so Path and Linger get their own rows (Path's scripts
    # and Linger's HudAlerts were never picked while they shared this one)
    (r"^Path\.lua$", MAPS + " Overlay GroundWarnings SharingOff WarpathPage", "warpath", ["test_path.py", "mutate_path.py"]),
    (r"^Linger\.lua$", "Boot HudAlerts Overlay GroundWarnings SharingOff WarpathPage " + MAPS, "warpath", []),
    (r"^(Map|Zone|Flights|Spirits)\.lua$", MAPS + " Overlay GroundWarnings SharingOff WarpathPage", "warpath", []),
    (r"^(Ground|Overlay|Foes)\.lua$", "Overlay GroundWarnings SharingOff Share CentreMessages", "", []),
    (r"^(Log|LogPack|LogSeed)\.lua$", SHARE, "ledger", ["test_*sync*.py", "test_log.py", "mutate_log.py"]),
    (r"^LogView\.lua$", SHARE, "ledger", ["test_*sync*.py", "test_logview.py", "mutate_logview.py"]),
    (r"^Exchange\.lua$", SHARE, "ledger", ["test_*sync*.py", "mutate_exchange.py"]),
    (r"^(Share|Sync|Feats|Phrases)\.lua$", SHARE, "ledger", ["test_*sync*.py"]),
    (r"^(Allies|AlliesSync|ChronAllies)\.lua$", SHARE + " LedgerPages", "ledger", ["test_*allies*.py"]),
    (r"^Options\.lua$", SETTINGS + " WarpathPage BookTabs", "settings warpath", []),
    (r"^Chronicler\.lua$", "Chronicler CampaignsPage RealData", "campaigns", []),
    (r"^(Book|BookChrome|Chronicle|ChronShared|Etch)\.lua$", BOOK, "*", ["test_etch_speed.py"]),
    (r"^(Art/book/|Fonts/)", BOOK, "*", []),
    (r"^(ChronCampaigns|Campaign)\.lua$", "CampaignsPage WorldPrint CampaignsRealData BookSafe", "campaigns", []),
    (r"^CampShare\.lua$", "CampaignsPage BookSafe", "campaigns", ["test_campshare.py"]),
    (r"^(ChronGrudges|Grudge)\.lua$", "GrudgesPage GrudgesScales GrudgesRealData BookSafe CentreMessages", "grudges", ["test_grudges.py"]),
    (r"^ChronLedgerTravels\.lua$", LEDGER + " LedgerTravels AtlasMapMode BookSafe " + MAPS, "ledger", []),   # before ChronLedger\w*
    (r"^(Ledger|LedgerCircle|LedgerLands\w*|ChronLedger\w*)\.lua$", LEDGER + " LedgerTravels BookSafe", "ledger", []),   # 3.10 LedgerLands*: the political map
    (r"^ChronWarpath\.lua$", "WarpathPage NewIn BookSafe", "warpath", []),
    (r"^(ChronBattle\w*|Battle|BattleStats|BattleReplay|Queue)\.lua$", "Battlegrounds BattlegroundsMapFrame BattleQueue BookSafe", "battlegrounds", []),
    (r"^BattleShare\.lua$|^tools/harness/bg_\w+_sample\.lua$", "Battlegrounds BattleShare BattleQueue BookSafe", "battlegrounds", []),
    (r"^HudBattle\.lua$", "BattleHUD Battlegrounds", "", []),
    (r"^BgProbe\.lua$|^DeedProbe\.lua$", "BgProbe Boot", "", []),
    (r"^(Replay|ReplayDraw|ReplayHud|ReplayPlan)\.lua$|^Art/replay/", "Boot", "",
     ["test_replay.py", "test_replay_plan.py", "mutate_replay.py", "mutate_replay_plan.py"]),
    (r"^Hud\.lua$|^Linger\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour " + MAPS, "", []),
    (r"^HudBoxes\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour", "", ["test_mugs.py"]),
    # 3.10.2: the war table tour
    (r"^Tour\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour", "", ["test_mugs.py"]),
    # 3.9.0: the Dungeons tab and its lore, Deeds and its sharing, the Atlas and My Travels
    (r"^(ChronDungeons|ChronDungeonPage|DungeonLore)\.lua$", "BookTabs BookSafe LedgerTravels", "dungeons",
     ["test_dungeon_hero.py", "test_dungeon_lore.py", "test_dgshare.py", "test_dungeon_loot.py"]),
    (r"^Deeds\.lua$", "Boot CampaignsPage LedgerTravels", "campaigns ledger dungeons",
     ["test_deeds.py", "test_replay_deeds.py", "test_dgshare.py"]),
    (r"^DgShare\.lua$", "Boot", "dungeons", ["test_deeds.py", "test_dgshare.py"]),
    (r"^(Atlas|AtlasMap|ChronLedgerTravels)\.lua$", "LedgerTravels AtlasMapMode BookSafe " + MAPS, "ledger", []),
    (r"^Art/map/", "MapSeals WarpathPage", "warpath", []),   # 3.10 the map marks' seals
    # 3.10: the silent life recorder and its probe (no page, no chat, nothing sent)
    (r"^(Life|LifeProbe)\.lua$", "Boot", "", ["test_life.py"]),
    # 3.10: raise a mug (the gesture, its moments and its transport)
    (r"^(Mugs|Gesture)\.lua$", "Boot HudAlerts HudBoxes CentreMessages HudSlides WarTableTour", "", ["test_mugs.py", "test_chat_patterns.py"]),
    # 3.11 probe build only: resurrect offers and repair spend
    (r"^MendProbe\.lua$", "Boot", "", ["test_mendprobe.py"]),
    # raid probe build only: what a raid lets an addon read
    (r"^RaidProbe\.lua$", "Boot", "", ["test_raidprobe.py"]),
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
    py = sys.executable or "python"
    cmds = [[py, "tools/harness/check.py"]]
    env = {}
    if everything:
        cmds.append([py, "tools/harness/test_warpath.py"])
        print("Core or harness file changed: every test_warpath class (without WARPATH_WTF unless the change is about saved data).")
    elif classes:
        cmds.append([py, "tools/harness/test_warpath.py", *sorted(classes)])
    if args.real_only and len(cmds) > 1:
        cmds[1] += ["-k", "real", "-k", "Real"]
        scripts = set()
    if tabs:
        env["WARPATH_TABS"] = ",".join(sorted(tabs))
    for s in sorted(scripts):
        for p in sorted(HERE.glob(s)):
            cmds.append([py, f"tools/harness/{p.name}"])
    print("Changed:", ", ".join(files))
    if unmapped:
        print("UNMAPPED (add to affected.py MAP; until then run what covers it by hand):", ", ".join(unmapped))
    for c in cmds:
        pre = " ".join(f"{k}={v}" for k, v in env.items())
        print("  " + (pre + " " if pre and c[1].endswith(("test_warpath.py", "test_spacing.py")) else "") + " ".join(c))
    if not args.run:
        return 0
    rc = 0
    for c in cmds:
        e = dict(os.environ, **env) if c[1].endswith(("test_warpath.py", "test_spacing.py")) else os.environ
        rc |= subprocess.run(c, cwd=REPO, env=e).returncode
    return rc


if __name__ == "__main__":
    sys.exit(main())
