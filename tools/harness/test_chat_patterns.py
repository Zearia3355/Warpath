#!/usr/bin/env python3
"""Chat lines the addon reads, built from the client's own format strings.

3.10.1 audit: the skill 150/225/300, Exalted, Revered and duel mug moments
never fired in game, yet test_mugs passed. Two bugs hid behind tests that
typed the English by hand and never sent a real line through:
  - `local a, b = p and text:match(p)` keeps only the first capture;
  - Mugs.Pattern turned the client's positional "%1$s" into a dead pattern.
This file takes every client string Mugs.lua reads (each Pat("NAME", ...)),
fills it the way the client does (harness Wow.line, positional slots too),
and checks the pattern hands back EVERY slot, in the order the line prints.
check.py separately refuses the `x and f()` multi-value idiom.
"""

import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import harness  # noqa: E402

REPO = harness.REPO


def pats():
    """(name, default) for every Pat("NAME", "default") in Mugs.lua."""
    src = (REPO / "Mugs.lua").read_text(encoding="utf-8")
    return sorted(set(re.findall(r'Pat\("([A-Z0-9_]+)",\s*"((?:[^"\\]|\\.)*)"\)', src)))


def sample(fmt):
    """Distinct sample values for each slot, and what the line prints in order."""
    slots = re.findall(r"%(?:(\d)\$)?([sd])", fmt)
    vals = ["Name%d" % (i + 1) if k == "s" else str(10 * (i + 1) + 7) for i, (_, k) in enumerate(slots)]
    printed = [vals[int(n) - 1] if n else vals[i] for i, (n, _) in enumerate(slots)]
    return vals, printed


class MugsPatterns(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.w = harness.Wow(player={"level": 30, "guild": "Blood Oath"})
        cls.w.login()

    def captures(self, fmt, line):
        got = self.w.eval(f"{{ ({lua(line)}):match(ns.Mugs.Pattern({lua(fmt)}) or '^$') }}")
        return [got[i] for i in range(1, len(got) + 1)] if got else []

    def test_every_client_string_mugs_reads_is_known(self):
        names = [n for n, _ in pats()]
        self.assertGreater(len(names), 5)
        for n in names:
            self.assertIsInstance(self.w.eval(n), str, f"{n}: not in globalstrings.lua (run make_globalstrings.py)")

    def test_real_lines_give_back_every_slot(self):
        for name, _ in pats():
            fmt = self.w.eval(name)
            vals, printed = sample(fmt)
            line = self.w.line(name, *vals)
            with self.subTest(name=name, line=line):
                self.assertEqual(self.captures(fmt, line), printed)

    def test_the_fallbacks_match_too(self):
        """The default is what a client without the string uses."""
        for name, default in pats():
            default = default.encode().decode("unicode_escape")
            vals, printed = sample(default)
            it = iter(vals)
            line = re.sub(r"%(?:(\d)\$)?[sd]", lambda m: vals[int(m.group(1)) - 1] if m.group(1) else next(it), default)
            with self.subTest(name=name, default=default):
                self.assertEqual(self.captures(default, line), printed)


def lua(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


if __name__ == "__main__":
    unittest.main()
