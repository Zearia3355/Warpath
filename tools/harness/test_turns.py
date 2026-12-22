#!/usr/bin/env python3
"""turns.py: one big run at a time on the PC, a cap on harness processes, and nothing stuck after a crash.

Real processes that only sleep, in a private folder, so it neither loads the PC nor meets a real run's lock.
"""
import os, subprocess, sys, tempfile, time, unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUN = """
import sys, time, subprocess; sys.path.insert(0, {here!r})
import run_full, turns
turns.POLL = 0.05
from pathlib import Path
code = "import time; print('Ran 1 test'); time.sleep({secs})"
jobs = [(f"j{{i}}", ["-c", code], {{}}) for i in range({n})]
print("start", flush=True)
sys.exit(run_full.run_jobs(jobs, 3, Path({out!r})))
"""
SLOT = """
import os, sys, time, subprocess; sys.path.insert(0, {here!r})
import turns
turns.POLL, turns.SLOTS = 0.05, 2
turns.slot()
print("in", flush=True)
if {child}:
    print(subprocess.run([sys.executable, "-c", "import sys; sys.path.insert(0, {here!r}); import turns; turns.SLOTS = 0; turns.slot(); print('child in')"],
                         capture_output=True, text=True, timeout=20).stdout.strip(), flush=True)
sys.stdin.read()
"""


def wait_for(what, secs=20):
    end = time.time() + secs
    while time.time() < end:
        got = what()
        if got:
            return got
        time.sleep(0.05)
    raise AssertionError("timed out")


class Turns(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.env = {k: v for k, v in os.environ.items() if k != "WARPATH_SLOT"}
        self.env["WARPATH_TURNS"] = str(self.dir / "turns")

    def start(self, code, name):
        out, err = open(self.dir / f"{name}.out", "w"), open(self.dir / f"{name}.err", "w")
        p = subprocess.Popen([sys.executable, "-c", code], env=self.env, stdin=subprocess.PIPE,
                             stdout=out, stderr=err)
        out.close(), err.close()
        self.addCleanup(lambda: (p.poll() is None and p.kill(), p.wait(), p.stdin.close()))
        return p

    def text(self, name):
        return (self.dir / name).read_text()

    def run_code(self, name, secs, n=3):
        return RUN.format(here=HERE.as_posix(), secs=secs, n=n, out=str(self.dir / name))

    def test_big_runs_take_turns_in_order(self):
        order, runs = [], {}
        runs["a"] = self.start(self.run_code("a", 2), "a")
        wait_for(lambda: list((self.dir / "a").glob("*.log")) if (self.dir / "a").exists() else None)
        for name in "bc":
            runs[name] = self.start(self.run_code(name, 0.3), name)
            wait_for(lambda: "Waiting for the PC's test turn" in self.text(f"{name}.err"))
            self.assertFalse((self.dir / name).exists(), "a waiting run started its jobs")
        self.assertIn(f"pid {runs['a'].pid}", self.text("b.err"), "says who has the turn")
        self.assertIn("then", self.text("c.err"), "says who else is ahead")
        while len(order) < 3:
            for name, p in runs.items():
                if name not in order and p.poll() is not None:
                    order.append(name)
            time.sleep(0.02)
        self.assertEqual(order, ["a", "b", "c"])
        self.assertEqual([p.returncode for p in runs.values()], [0, 0, 0])

    def test_a_small_run_does_not_wait(self):
        self.start(self.run_code("a", 30), "a")
        wait_for(lambda: (self.dir / "a").exists())
        b = self.start(self.run_code("b", 0.1, n=2), "b")
        self.assertEqual(b.wait(20), 0)

    def test_a_killed_run_lets_go_and_leaves_nothing_going(self):
        a = self.start(self.run_code("a", 300), "a")
        wait_for(lambda: len(list((self.dir / "a").glob("*.log"))) == 3 if (self.dir / "a").exists() else None)
        b = self.start(self.run_code("b", 0.1), "b")
        wait_for(lambda: "Waiting" in self.text("b.err"))
        a.kill()
        self.assertEqual(b.wait(20), 0, "the next run starts by itself")
        if os.name == "nt":      # a log can only be deleted once no test process has it open
            for log in (self.dir / "a").glob("*.log"):
                wait_for(lambda: self.gone(log), 5)

    @staticmethod
    def gone(path):
        try:
            path.unlink()
            return True
        except PermissionError:
            return False

    def test_slots_cap_processes_and_a_child_shares_its_parents(self):
        code = SLOT.format(here=HERE.as_posix(), child=False)
        a, b = self.start(SLOT.format(here=HERE.as_posix(), child=True), "a"), self.start(code, "b")
        wait_for(lambda: "child in" in self.text("a.out"))
        wait_for(lambda: "in" in self.text("b.out"))
        c = self.start(code, "c")
        wait_for(lambda: "Waiting for a slot" in self.text("c.err"))
        self.assertEqual(self.text("c.out"), "")
        b.kill()
        wait_for(lambda: "in" in self.text("c.out"))
        self.assertIsNone(a.poll())


if __name__ == "__main__":
    unittest.main()
