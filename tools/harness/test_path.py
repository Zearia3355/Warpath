#!/usr/bin/env python3
"""A campaign keeps the way you went (Path.lua), whatever the map is set to
show and however old it gets. Against the real addon code under Lua 5.1.

    python tools/harness/test_path.py
    python tools/harness/mutate_path.py      # proves each test can fail
"""

import math
import os
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import REPO, Wow  # noqa: E402

ADDON_DIR = Path(os.environ.get("WARPATH_ADDON", REPO))
MAP = 1448
HOUR = 3600


def boot(**kw):
    return Wow(addon_dir=ADDON_DIR, **kw).login()


def again(w):
    """Log out and back in, through what would be on disk."""
    w.fire("PLAYER_LOGOUT")
    dump = w.run("""
        local function ser(v)
            if type(v) == "table" then
                local o = {}
                for k, x in pairs(v) do o[#o + 1] = "[" .. ser(k) .. "]=" .. ser(x) end
                return "{" .. table.concat(o, ",") .. "}"
            elseif type(v) == "string" then return string.format("%q", v) end
            return type(v) == "number" and string.format("%.17g", v) or tostring(v)
        end
        return ser(WarpathDB)""")
    return dump, w.H.now


def resume(dump, now):
    w = Wow(addon_dir=ADDON_DIR)
    w.H.now = now
    w.run("WarpathDB = " + dump)
    return w.login()


def go(w, x, y, seconds=1):
    w.H.player.x, w.H.player.y = x, y
    w.advance(seconds)


def walk(w, pts, step=0.004):
    (x0, y0), rest = pts[0], pts[1:]
    go(w, x0, y0)
    for x1, y1 in rest:
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / step))
        for i in range(1, n + 1):
            go(w, x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n)
        x0, y0 = x1, y1


def read(w, which="WarpathDB.campaign"):
    """[(map, mode, [(x, y, t), ...]), ...]"""
    flat = w.run(f"""
        local o = {{}}
        for _, s in ipairs(ns.Path.Read({which})) do
            o[#o + 1] = s.map .. ";" .. (s.k or "-") .. ";" .. table.concat(s.pts, ",")
        end
        return table.concat(o, "\\n")""")
    out = []
    for line in filter(None, (flat or "").split("\n")):
        m, k, p = line.split(";")
        v = [float(t) for t in p.split(",")]
        out.append((int(m), k, list(zip(v[0::3], v[1::3], v[2::3]))))
    return out


def walks(strokes):
    """Without the single point a login leaves before you've moved."""
    return [s for s in strokes if len(s[2]) > 1]


def off_line(p, pts):
    best = 9
    for (ax, ay, _), (bx, by, _) in zip(pts, pts[1:]):
        dx, dy = bx - ax, by - ay
        l2 = dx * dx + dy * dy
        f = 0 if l2 == 0 else max(0, min(1, ((p[0] - ax) * dx + (p[1] - ay) * dy) / l2))
        best = min(best, math.hypot(p[0] - ax - f * dx, p[1] - ay - f * dy))
    return best


ROUTE = [(0.20, 0.50), (0.30, 0.50), (0.34, 0.42), (0.30, 0.36), (0.42, 0.30)]


class Keeps(unittest.TestCase):
    def test_the_walk_comes_back_as_walked(self):
        w = boot()
        walk(w, ROUTE)
        got = read(w)[-1]
        self.assertEqual((got[0], got[1]), (MAP, "-"))
        for corner in ROUTE[1:]:
            # sampling skips moves under 0.003 of the map; 6 yd more for thinning
            self.assertLess(off_line(corner, got[2]), 0.003 + 6 / 4000 + 0.001, corner)
        ts = [t for _, _, t in got[2]]
        self.assertEqual(ts, sorted(ts))
        self.assertLess(abs(ts[-1] - w.H.now), 3)

    def test_standing_still_is_a_pause_not_a_slow_walk(self):
        w = boot()
        walk(w, [(0.20, 0.50), (0.30, 0.50)])
        stop = w.H.now
        w.advance(600)
        walk(w, [(0.30, 0.50), (0.40, 0.50)])
        pts = read(w)[-1][2]
        gaps = [(b[2] - a[2], math.hypot(b[0] - a[0], b[1] - a[1]), a[2]) for a, b in zip(pts, pts[1:])]
        long = max(gaps)
        self.assertGreater(long[0], 590)
        self.assertLess(long[1], 0.01, "the pause covers no ground")
        self.assertLess(abs(long[2] - stop), 4, "and starts where you stopped")

    def test_it_outlives_the_trail(self):
        w = boot()
        walk(w, ROUTE)
        w.run("ns.CampaignKill({ n = 'Thrall', z = 1448, x = 0.4, y = 0.3, t = time() }); ns.session.kills = 1; ns.Campaign.Save()")
        dump, now = again(w)
        w = resume(dump, now + 30 * HOUR)
        self.assertEqual(w.eval(f"#WarpathDB.maps[{MAP}].strokes <= 1"), True, "the trail itself is gone")
        self.assertEqual(w.eval("#WarpathDB.campaigns"), 1)
        pts = walks(read(w, "WarpathDB.campaigns[1]"))[0][2]
        self.assertLess(off_line(ROUTE[3], pts), 0.006)

    def test_what_the_map_shows_doesnt_matter(self):
        w = boot()
        w.run("""ns.cfg.trailMin, ns.cfg.runHours, ns.cfg.flightHours, ns.cfg.shown = 15, 0, 0, false
            for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end""")
        walk(w, ROUTE)
        w.H.ghost = True
        walk(w, [(0.60, 0.60), (0.50, 0.50), (0.42, 0.30)])
        w.H.ghost = False
        walk(w, [(0.42, 0.30), (0.45, 0.30)])
        w.advance(1300)  # past a prune: ghost runs are "kept for" no time
        self.assertEqual(w.eval(f"#WarpathDB.maps[{MAP}].runs"), 0, "the map's copy went")
        self.assertIn("g", [k for _, k, _ in read(w)])

    def test_a_reload_loses_nothing_and_doubles_nothing(self):
        w = boot()
        walk(w, [(0.20, 0.50), (0.30, 0.50)])
        dump, now = again(w)
        w = resume(dump, now + 5)
        walk(w, [(0.30, 0.50), (0.40, 0.50)])
        s = walks(read(w))
        self.assertEqual(len(s), 2)
        self.assertLess(abs(s[0][2][-1][0] - 0.30), 0.005)
        self.assertGreater(s[-1][2][-1][0], 0.39)

    def test_clearing_the_trail_keeps_the_path(self):
        w = boot()
        walk(w, ROUTE)
        w.run('SlashCmdList.WARPATH("clear trail")')
        self.assertEqual(w.eval(f"#WarpathDB.maps[{MAP}].strokes"), 0)
        self.assertEqual(len(walks(read(w))), 1)


class FirstLogin(unittest.TestCase):
    """The update itself: campaigns inside the trail's day get their way from it."""

    def old_save(self):
        w = boot()
        walk(w, ROUTE)
        dump, now = again(w)
        w = resume(dump, now + 1)
        w.run("WarpathDB.campaign.path, WarpathDB.pathFrom = nil, nil")  # as 3.8.6 leaves it
        dump, now = again(w)
        # the logout above wrote a stroke: take it out again
        w = Wow(addon_dir=ADDON_DIR)
        w.run("WarpathDB = " + dump + "; WarpathDB.campaign.path = nil")
        w.H.now = now + 5
        return w

    def test_yesterday_is_filled_in_once(self):
        w = self.old_save().login()
        s = [x for x in read(w) if len(x[2]) > 2]
        self.assertEqual(len(s), 1)
        self.assertLess(off_line(ROUTE[3], s[0][2]), 0.008)
        dump, now = again(w)
        w = resume(dump, now + 5)
        self.assertEqual(len([x for x in read(w) if len(x[2]) > 2]), 1, "not a second time")


class Deaths(unittest.TestCase):
    def test_a_fall_is_kept_with_the_campaign(self):
        w = boot()
        go(w, 0.4, 0.4, 3)
        w.run("ns.Foes.Cause = function() return nil, 'fall' end; ns.OnDeath()")
        self.assertEqual(w.eval("WarpathDB.campaign.other[1].how"), "fall")
        self.assertEqual(w.eval("WarpathDB.campaign.deaths"), 0, "and still isn't counted")


class Trips(unittest.TestCase):
    def test_a_hearthstone_is_noted_and_other_spells_arent(self):
        w = boot()
        w.run("ns.Path.Cast('player', 8690); ns.Path.Cast('player', 133); ns.Path.Cast('target', 8690)")
        self.assertEqual(w.eval("#WarpathDB.campaign.trips"), 1)
        self.assertEqual(w.eval("WarpathDB.campaign.trips[1][2]"), 8690)


class Limits(unittest.TestCase):
    def test_a_damaged_stroke_is_skipped(self):
        w = boot()
        walk(w, ROUTE)
        w.run("ns.CloseStroke(); local p = WarpathDB.campaign.path; p[#p + 1] = 'zz|'; p[#p + 1] = 7; p[#p + 1] = p[1]:sub(1, 9)")
        self.assertEqual(len([x for x in read(w) if len(x[2]) > 3]), 1)

    def test_the_cap_drops_the_oldest(self):
        w = boot()
        w.run("ns.Path.CAP = 100")
        for i in range(12):
            walk(w, [(0.2 + i * 0.01, 0.2), (0.3, 0.3 + i * 0.01), (0.25, 0.4)])
            w.run("ns.CloseStroke()")
        size = w.run("local n = 0 for _, r in ipairs(WarpathDB.campaign.path) do n = n + #r end return n")
        self.assertLessEqual(size, 100)
        self.assertGreater(read(w)[0][2][0][2], w.H.now - 600)

    def test_a_later_format_is_left_alone(self):
        w = boot()
        w.run("WarpathDB.campaign.path = { v = 9, 'future' }")
        walk(w, ROUTE)
        w.run("ns.CloseStroke()")
        self.assertEqual(w.eval("#WarpathDB.campaign.path"), 1)


def tour_campaign(w, strokes):
    """A closed-looking campaign with these strokes in its path: each
    (k, [(x, y, t), ...]) with k None on foot, 'g' ghost, 'f' flight, and an
    optional third item, its map."""
    lua = []
    for s in strokes:
        k, pts = s[0], s[1]
        m = s[2] if len(s) > 2 else MAP
        flat = ",".join(f"{x},{y}" for x, y, _ in pts)
        ts = ",".join(str(t - pts[0][2]) for _, _, t in pts)  # from the stroke's start, as Record keeps them
        lua.append(f"do local s = {{ {flat}, ts = {{ {ts} }}, t = C + {pts[0][2]}, e = C + {pts[-1][2]}, k = {repr(k) if k else 'nil'} }}"
                   f" p[#p + 1] = ns.Path.Pack(s, {m}, C) end")
    w.run("C = time() - 20000; local p = { v = ns.Path.VERSION }; " + "\n".join(lua)
          + "; TOURC = { start = C, stop = C + 19000, path = p }")


def tour(w):
    """(line, [(map, k, t, e, [(x, y), ...], land), ...]) for TOURC."""
    line = w.eval("ns.Path.Tour(TOURC)")
    flat = w.run("""
        local o = {}
        for _, s in ipairs(ns.Path.ReadTour(ns.Path.Tour(TOURC), TOURC.start) or {}) do
            o[#o + 1] = table.concat({ s.map, s.k or "-", s.t - TOURC.start, s.e - TOURC.start, table.concat(s.pts, ","),
                s.land and (s.land.map .. "," .. s.land.x .. "," .. s.land.y) or "" }, ";")
        end
        return table.concat(o, "\\n")""")
    out = []
    for row in filter(None, (flat or "").split("\n")):
        m, k, t, e, p, land = row.split(";")
        v = [float(x) for x in p.split(",")]
        out.append((int(m), k, float(t), float(e), list(zip(v[0::2], v[1::2])),
                    tuple(float(x) for x in land.split(",")) if land else None))
    return line, out


def wiggle(n, t0=0, x0=0.2, y=0.5, step=0.002, amp=0.004):
    """A walk east with small side steps (under the tour's 60 yd) every point."""
    return [(x0 + i * step, y + (amp if i % 2 else 0), t0 + i * 2) for i in range(n)]


class TourLine(unittest.TestCase):
    """3.10.1: the thinned line each campaign keeps for good, for the world tour."""

    def test_a_walk_keeps_its_shape_in_far_fewer_points(self):
        w = boot()
        pts = wiggle(150) + [(0.5, 0.5 - i * 0.002, 300 + i * 2) for i in range(1, 100)]
        tour_campaign(w, [(None, pts)])
        line, got = tour(w)
        self.assertEqual(len(got), 1)
        m, k, t, e, xy, _ = got[0]
        self.assertEqual((m, k, t, e), (MAP, "-", 0, pts[-1][2]))
        self.assertLess(len(xy), 8, "the side steps are under the tolerance")
        self.assertLess(off_line((0.5, 0.5), [(x, y, 0) for x, y in xy]), 60 / 4000, "the corner, within the tolerance")
        self.assertLess(off_line((0.5, 0.31), [(x, y, 0) for x, y in xy]), 0.001)
        self.assertLess(len(line), 60)

    def test_ghost_runs_go_and_a_flight_keeps_only_its_ends(self):
        w = boot()
        tour_campaign(w, [
            (None, wiggle(20)),
            ("g", [(0.3, 0.3, 100), (0.35, 0.35, 160)]),
            ("f", [(0.40, 0.40, 200), (0.45, 0.43, 230), (0.50, 0.50, 260)]),
            ("f", [(0.10, 0.90, 262), (0.20, 0.80, 300), (0.30, 0.70, 400)], 1447),
            (None, wiggle(10, t0=500), 1447),
        ])
        _, got = tour(w)
        self.assertEqual([(s[0], s[1]) for s in got], [(MAP, "-"), (MAP, "f"), (1447, "-")])
        f = got[1]
        self.assertEqual((f[2], f[3]), (200, 400), "the whole flight, both legs")
        self.assertEqual(len(f[4]), 1)
        self.assertAlmostEqual(f[4][0][0], 0.40, places=3)
        self.assertEqual(f[5][0], 1447)
        self.assertAlmostEqual(f[5][1], 0.30, places=3)
        self.assertAlmostEqual(f[5][2], 0.70, places=3)
        self.assertEqual(got[2][2], 500)

    def test_a_long_night_stays_under_the_cap(self):
        w = boot()
        strokes = []
        for i in range(120):
            zig = [(0.1 + (j % 7) * 0.1, 0.1 + ((i + j) % 9) * 0.09, i * 150 + j * 10) for j in range(12)]
            strokes.append((None, zig, MAP if i % 2 else 1447))
        tour_campaign(w, strokes)
        line, got = tour(w)
        self.assertLessEqual(len(line), w.eval("ns.Path.TOUR_CAP"))
        self.assertGreater(len(got), 2)
        self.assertEqual(got[0][2], 0, "the first stroke stays")
        self.assertEqual(got[-1][3], strokes[-1][1][-1][2], "and the last")

    def test_no_way_no_line_and_a_bad_line_reads_as_nothing(self):
        w = boot()
        self.assertIsNone(w.eval("ns.Path.Tour({ start = time() })"))
        tour_campaign(w, [("g", [(0.3, 0.3, 0), (0.4, 0.4, 60)])])
        self.assertIsNone(w.eval("ns.Path.Tour(TOURC)"))
        for bad in ("9.123", "1.zz|", "1." + "0" * 3, "", "1.!"):
            self.assertIsNone(w.eval(f"ns.Path.ReadTour({bad!r}, 1)"), bad)


if __name__ == "__main__":
    unittest.main()
