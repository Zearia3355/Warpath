#!/usr/bin/env python3
"""The full suite, for a beta or release build only ("When to run what", CLAUDE.md, Testing).

    python tools/harness/run_full.py              # check.py, then every test file, in parallel
    python tools/harness/run_full.py --jobs 6
    WARPATH_WTF=<account dir> python tools/harness/run_full.py     # with the real characters (a beta needs it)

Exactly the tests a serial run has (every class of test_warpath.py, every other tools/harness/test_*.py
and mutate_*.py), split across processes by class. Each test boots its own stubbed client, so classes
are independent; only wall time changes. Logs go to tools/out/full-run/. Never sets WARPATH_TABS.
"""
import argparse, os, re, subprocess, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent

# Seconds per class from a profile (3.9.0-test9, cloud sandbox, Lethality's data only). Only the
# split uses them; a class not listed counts as 5 s. Re-profile with --durations if the split drifts.
WEIGHT = {
    "CampaignsRealData": 204, "BookSafe": 206, "LedgerSwitchClear": 173, "LedgerPages": 140,
    "CampaignsPage": 80, "SettingsPage": 75, "WarpathPage": 60, "BookTabs": 42, "LedgerContents": 36,
    "GrudgesPage": 30, "BookRender": 25, "Lingering": 30, "GrudgesRealData": 18, "WorldPrint": 16,
    "LedgerCircles": 20, "Ledger": 10, "Share": 8, "MapDrawing": 8, "Battlegrounds": 10,
}


def classes():
    src = (HERE / "test_warpath.py").read_text(encoding="utf-8")
    return re.findall(r"(?m)^class (\w+)\((?:unittest\.TestCase|\w+)\)", src)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jobs", type=int, default=max(1, min(8, (os.cpu_count() or 2) - 1)))
    ap.add_argument("--skip", action="append", default=[],
                    help="script stems to skip (e.g. Windows-font layout checks on Linux CI)")
    a = ap.parse_args()
    skip = {"test_warpath", *a.skip}
    py = sys.executable or "python"
    out = REPO / "tools" / "out" / "full-run"
    out.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ)
    env.pop("WARPATH_TABS", None)

    t0 = time.time()
    if subprocess.run([py, "tools/harness/check.py"], cwd=REPO).returncode:
        print("check.py failed; not running the suite.")
        return 1

    # longest first onto the least-loaded worker
    bins = [[0.0, []] for _ in range(a.jobs)]
    for c in sorted(classes(), key=lambda c: -WEIGHT.get(c, 5)):
        b = min(bins, key=lambda b: b[0])
        b[0] += WEIGHT.get(c, 5)
        b[1].append(c)
    jobs = [(f"warpath-{i + 1}", [py, "tools/harness/test_warpath.py", *b[1]]) for i, b in enumerate(bins) if b[1]]
    for p in sorted(HERE.glob("test_*.py")) + sorted(HERE.glob("mutate_*.py")):
        if p.stem not in skip:
            jobs.append((p.stem, [py, f"tools/harness/{p.name}"]))

    running, results = [], {}
    queue = list(jobs)
    while queue or running:
        while queue and len(running) < a.jobs:
            name, cmd = queue.pop(0)
            log = open(out / f"{name}.log", "w", encoding="utf-8")
            running.append((name, subprocess.Popen(cmd, cwd=REPO, env=env, stdout=log, stderr=subprocess.STDOUT), log))
        time.sleep(1)
        for r in running[:]:
            if r[1].poll() is not None:
                r[2].close()
                results[r[0]] = r[1].returncode
                running.remove(r)

    total = {"ran": 0, "fail": 0}
    bad = []
    for name, _ in jobs:
        text = (out / f"{name}.log").read_text(encoding="utf-8", errors="replace")
        m = re.search(r"Ran (\d+) tests?", text)
        total["ran"] += int(m.group(1)) if m else 0
        for line in re.findall(r"(?m)^(?:FAIL|ERROR): .*$", text):
            bad.append(f"{name}: {line}")
        if results[name] and not re.search(r"(?m)^(?:FAIL|ERROR): ", text):
            bad.append(f"{name}: exited {results[name]} (see {out / (name + '.log')})")
    print(f"{total['ran']} tests in {time.time() - t0:.0f} s across {a.jobs} processes; logs in {out}")
    for b in bad:
        print("  " + b)
    print("GREEN" if not bad else f"{len(bad)} problem(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
