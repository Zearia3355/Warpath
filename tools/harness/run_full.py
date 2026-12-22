#!/usr/bin/env python3
"""The full suite, once, before a release (CLAUDE.md, Testing).

    python tools/harness/run_full.py              # check.py, then every test file, in parallel
    python tools/harness/run_full.py --jobs 6
    WARPATH_WTF=<account dir> python tools/harness/run_full.py     # with the real characters (a beta needs it)

Exactly the tests a serial run has (every class of test_warpath.py, every other tools/harness/test_*.py
and mutate_*.py), split across processes by class. Each test boots its own stubbed client, so classes
are independent; only wall time changes. Logs go to tools/out/full-run/. Never sets WARPATH_TABS.
affected.py --run uses the same runner for its shorter list. One such run goes at a time on this PC,
whichever worktree it is in; the others wait their turn (turns.py).
"""
import argparse, os, re, subprocess, sys, time
from contextlib import nullcontext
from pathlib import Path

import turns

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent

# Rough seconds for the slow jobs, so they start first (a long one left for last runs on alone). A stale
# number costs little; each run prints its slowest jobs. Measured 2026-12-21, 6 workers, with WARPATH_WTF.
WEIGHT = {
    "mutate_replay-1": 100, "mutate_replay-2": 100, "mutate_replay-3": 100, "test_spacing": 95, "mutate_log": 95,
    "warpath-BookRender": 92, "warpath-Battlegrounds": 82, "mutate_path": 80, "mutate_exchange": 75,
    "warpath-Lingering": 73, "test_mugs": 73, "warpath-BookSafe": 59, "mutate_replay_plan": 48,
    "test_sync_exchange": 44, "warpath-LedgerPages": 44, "warpath-NameHovers": 41, "test_log": 39,
    "warpath-CampaignsRealData": 28, "test_allies": 28, "mutate_logview": 27, "warpath-Upgrades": 26,
    "warpath-GrudgesRealData": 26, "warpath-CampaignsPage": 25, "warpath-WarpathPage": 25, "test_deeds": 25,
}
PARTS = {"mutate_replay": 3}     # scripts long enough to run in parts


def classes():
    src = (HERE / "test_warpath.py").read_text(encoding="utf-8")
    return re.findall(r"(?m)^class (\w+)\((?:unittest\.TestCase|\w+)\)", src)


def warpath_jobs(names, tabs=None):
    """One job per test_warpath.py class."""
    env = {"WARPATH_TABS": tabs} if tabs else {}
    return [(f"warpath-{c}", ["tools/harness/test_warpath.py", c], env) for c in sorted(set(names))]


def script_jobs(stems, tabs=None):
    """One job per script, except test_spacing.py (each real character's book is its own job) and PARTS."""
    jobs = []
    for stem in stems:
        if stem in PARTS:
            n = PARTS[stem]
            jobs += [(f"{stem}-{i}", [f"tools/harness/{stem}.py", f"{i}/{n}"], {}) for i in range(1, n + 1)]
            continue
        if stem != "test_spacing":
            jobs.append((stem, [f"tools/harness/{stem}.py"], {}))
            continue
        env = {"WARPATH_TABS": tabs} if tabs else {}
        src = (HERE / "test_spacing.py").read_text(encoding="utf-8")
        rest = [c for c in re.findall(r"(?m)^class (\w+)\(unittest\.TestCase\)", src) if c != "RealBooks"]
        jobs.append(("test_spacing", ["tools/harness/test_spacing.py", *rest], env))
        root = os.environ.get("WARPATH_WTF")
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")) if root else []:
            who = path.parents[1].name
            jobs.append((f"test_spacing-{who}", ["tools/harness/test_spacing.py", "RealBooks"], {**env, "WARPATH_CHAR": who}))
    return jobs


STUCK = 60 * 60     # seconds after which a job counts as hung and is ended: a hung run would keep everyone waiting
SMALL = 2           # a run of this many jobs or fewer needs no turn: the slots are limit enough


def run_jobs(jobs, n, out):
    """Run [(name, args, env)] n at a time, the longest first, logs in out. Prints the result; returns the exit code."""
    turns.calm(whole_run=True)
    with turns.Turn() if len(jobs) > SMALL else nullcontext() as turn:
        return _run_jobs(jobs, min(n, turns.SLOTS), out, turn)


def _run_jobs(jobs, n, out, turn):
    py = sys.executable or "python"
    out.mkdir(parents=True, exist_ok=True)
    base = {k: v for k, v in os.environ.items() if k not in ("WARPATH_TABS", "WARPATH_CHAR")}
    t0 = time.time()
    running, results, took = [], {}, {}
    queue = sorted(jobs, key=lambda j: -WEIGHT.get(j[0], 5))
    while queue or running:
        while queue and len(running) < n:
            name, args, env = queue.pop(0)
            log = open(out / f"{name}.log", "w", encoding="utf-8")
            running.append((name, subprocess.Popen([py, *args], cwd=REPO, env={**base, **env}, stdout=log, stderr=subprocess.STDOUT), log, time.time()))
        time.sleep(0.5)
        for r in running[:]:
            if time.time() - r[3] > STUCK and r[1].poll() is None:
                r[1].kill()
                r[1].wait()
            if r[1].poll() is not None:
                r[2].close()
                results[r[0]] = r[1].returncode
                took[r[0]] = time.time() - r[3]
                running.remove(r)
                if turn:
                    turn.done(f"{len(results)} of {len(jobs)} jobs done")

    ran, bad = 0, []
    for name, _, _ in jobs:
        text = (out / f"{name}.log").read_text(encoding="utf-8", errors="replace")
        m = re.search(r"Ran (\d+) tests?", text)
        ran += int(m.group(1)) if m else 0
        for line in re.findall(r"(?m)^(?:FAIL|ERROR): .*$", text):
            bad.append(f"{name}: {line}")
        if results[name] and not re.search(r"(?m)^(?:FAIL|ERROR): ", text):
            bad.append(f"{name}: exited {results[name]} (see {out / (name + '.log')})")
    print(f"{ran} tests in {time.time() - t0:.0f} s across {n} processes; logs in {out}")
    print("slowest: " + ", ".join(f"{k} {took[k]:.0f} s" for k in sorted(took, key=took.get, reverse=True)[:5]))
    for b in bad:
        print("  " + b)
    print("GREEN" if not bad else f"{len(bad)} problem(s)")
    return 1 if bad else 0


JOBS = max(1, min(turns.JOBS, (os.cpu_count() or 2) - 1))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jobs", type=int, default=JOBS)
    ap.add_argument("--skip", action="append", default=[],
                    help="script stems to skip (e.g. Windows-font layout checks on Linux CI)")
    a = ap.parse_args()
    if subprocess.run([sys.executable or "python", "tools/harness/check.py"], cwd=REPO).returncode:
        print("check.py failed; not running the suite.")
        return 1
    skip = {"test_warpath", *a.skip}
    stems = [p.stem for p in sorted(HERE.glob("test_*.py")) + sorted(HERE.glob("mutate_*.py")) if p.stem not in skip]
    return run_jobs(script_jobs(stems) + warpath_jobs(classes()), a.jobs, REPO / "tools" / "out" / "full-run")


if __name__ == "__main__":
    sys.exit(main())
