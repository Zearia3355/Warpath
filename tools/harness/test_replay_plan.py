#!/usr/bin/env python3
"""What a replay shows and when (ReplayPlan.lua), against the real addon code
under Lua 5.1.

    python tools/harness/test_replay_plan.py
    WARPATH_NIGHT=<a character's Warpath.lua> python tools/harness/test_replay_plan.py RealNight

Builds on test_path.py's walking helpers.
"""

import math
import os
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402
from test_path import ADDON_DIR  # noqa: E402

DUSKWOOD, STV, TIRISFAL, DUROTAR, HILLSBRAD, UNDERCITY = 1431, 1434, 1420, 1411, 1424, 1458


def world(w):
    """The client's real map rectangles and continent widths."""
    w.run("""__H.mapYards = { [1414] = 36800, [1415] = 35200, [1458] = 959 }""")
    src = (Path(__file__).parent / "map_rects.lua").read_text(encoding="utf-8")
    w.run("local t = (function() " + src + """ end)()
        __H.rects = {}
        for _, r in ipairs(t.rects) do
            __H.rects[r[1]] = __H.rects[r[1]] or {}
            __H.rects[r[1]][r[2]] = { r[3], r[4], r[5], r[6] }
        end
        ns.ReplayPlan.Forget()""")
    return w


def night(w, strokes, events=(), trips=(), stay="nil"):
    """strokes: (map, mode, [(x, y, t), ...]); events: (kind, t, map, x, y, name)."""
    def pts(p):
        return "{" + ",".join(f"{{{x},{y},{t}}}" for x, y, t in p) + "}"
    st = ",".join(f"{{ z = {z}, k = {'nil' if not k else repr(k)}, p = {pts(p)} }}" for z, k, p in strokes)
    ev = ",".join(f"{{ kind = '{k}', t = {t}, z = {z}, x = {x}, y = {y}, n = {'nil' if not n else repr(n)}, "
                  f"key = {'nil' if not n else repr(n)} }}" for k, t, z, x, y, n in events)
    tr = ",".join(f"{{ {t}, {s} }}" for t, s in trips)
    w.run(f"S = ns.ReplayPlan.Build({{ strokes = {{ {st} }}, events = {{ {ev} }}, trips = {{ {tr} }}, title = 'x', day = 'x' }}, {stay})")


def line(x0, y0, x1, y1, t0, t1, n=40):
    return [(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, t0 + (t1 - t0) * i / n) for i in range(n + 1)]


def ride(w):
    """One column a sample: u, t, you x, y, view x, y, w."""
    flat = w.run("""local P, o = ns.ReplayPlan, {}
        local u = 0
        while u <= S.len do
            local y = P.You(S, u)
            local cx, cy, cw = P.Shot(S, u)
            o[#o + 1] = table.concat({ u, y.t, y.x, y.y, cx, cy, cw, y.h and y.h.kind or '-' }, ' ')
            u = u + 0.05
        end
        return table.concat(o, '\\n')""")
    out = []
    for row in flat.split("\n"):
        f = row.split(" ")
        out.append([float(v) for v in f[:7]] + [f[7]])
    return out


class Base(unittest.TestCase):
    def setUp(self):
        self.w = world(Wow(addon_dir=ADDON_DIR).login())

    def kinds(self):
        return self.w.run("local o = {} for _, h in ipairs(S.hops) do o[#o + 1] = h.kind end return table.concat(o, ',')")

    def steady(self, rows):
        """The camera never lurches and never loses you (cuts aside)."""
        cuts = [(a[0] + b[0]) / 2 for a, b in zip(rows, rows[1:])
                if a[7] in ("hearth", "teleport") and math.hypot(a[2] - b[2], a[3] - b[3]) > 1500]
        pan = zoom = lurch = 0
        was = None
        for a, b in zip(rows, rows[1:]):
            if any(abs(a[0] - c) < 0.3 for c in cuts):
                was = None
                continue
            v = (b[4] - a[4]) / a[6] / 0.05, (b[5] - a[5]) / a[6] / 0.05
            if was:
                lurch = max(lurch, math.hypot(v[0] - was[0], v[1] - was[1]) / 0.05)
            was = v
            pan = max(pan, math.hypot(a[4] - b[4], a[5] - b[5]) / a[6] / 0.05)
            zoom = max(zoom, abs(math.log(b[6] / a[6])) / 0.05)
            self.assertLess(abs(a[2] - a[4]), a[6] / 2, f"lost you at {a[0]:.1f}")
            self.assertLess(abs(a[3] - a[5]), a[6] / 3, f"lost you at {a[0]:.1f}")
        self.assertLess(pan, 0.5)
        self.assertLess(zoom, 1.5)
        self.assertLess(lurch, 2.0)


class Clock(Base):
    def test_time_only_runs_forward_and_stops_on_each_fight(self):
        night(self.w, [(DUSKWOOD, None, line(0.2, 0.5, 0.7, 0.5, 0, 3000))],
              [("kill", 1500, DUSKWOOD, 0.45, 0.5, "Thrall"), ("death", 1530, DUSKWOOD, 0.455, 0.5, "Jaina")])
        rows = ride(self.w)
        self.assertEqual([r[1] for r in rows], sorted(r[1] for r in rows))
        for at in (1500, 1530):
            self.assertGreater(sum(abs(r[1] - at) < 0.01 for r in rows) * 0.05, 1.0, "held")

    def test_standing_still_is_skipped(self):
        night(self.w, [(DUSKWOOD, None, line(0.2, 0.5, 0.4, 0.5, 0, 600)), (DUSKWOOD, None, line(0.4, 0.5, 0.6, 0.5, 7800, 8400))])
        self.assertEqual(self.kinds(), "later")
        self.assertLess(self.w.eval("S.len"), 45)

    def test_a_bloody_night_doesnt_drag(self):
        ev = [("kill", 100 + i * 170, DUSKWOOD, 0.2 + i * 0.01, 0.5, f"Foe{i}") for i in range(40)]
        night(self.w, [(DUSKWOOD, None, line(0.2, 0.5, 0.7, 0.5, 0, 7200, 400))], ev)
        self.assertLess(self.w.eval("S.len"), 125)   # 140 without the quicker fights


class Trips(Base):
    def test_a_zeppelin_is_a_crossing_and_you_board_it(self):
        night(self.w, [(TIRISFAL, None, line(0.62, 0.65, 0.78, 0.668, 0, 120)), (STV, None, line(0.146, 0.271, 0.322, 0.284, 123, 300))])
        self.assertEqual(self.kinds(), "zeppelin")
        self.assertTrue(self.w.eval("S.st[1].deck ~= nil and S.st[2].deck ~= nil"))
        rows = ride(self.w)
        self.assertGreater(max(r[6] for r in rows), 12000, "the view opens to the crossing")
        self.steady(rows)

    def test_a_tower_passed_long_before_the_jump_is_no_zeppelin(self):
        # 3.9.0-test14: "By zeppelin, Eastern Plaguelands to Moonglade". The first stroke walked past the
        # Tirisfal tower an hour before the jump, the second flew past the Orgrimmar one long after landing
        night(self.w, [(TIRISFAL, None, line(0.615, 0.64, 0.9, 0.5, 0, 3600)),
                       (DUROTAR, None, line(0.9, 0.9, 0.50, 0.135, 3620, 7200))])
        self.assertEqual(self.kinds(), "teleport")

    def test_a_hearthstone_is_named_by_its_cast(self):
        walks = [(HILLSBRAD, None, line(0.3, 0.3, 0.5, 0.5, 0, 600)), (DUROTAR, None, line(0.52, 0.42, 0.6, 0.5, 620, 900))]
        night(self.w, walks, trips=[(611, 8690)])
        self.assertEqual(self.kinds(), "hearth")
        rows = ride(self.w)
        self.steady(rows)
        # flown in one shot (3.10.5, Joe's teleport A): both ends of the way are passed over, no cut
        seen = [r for r in rows if r[7] == "hearth"]
        steps = [math.hypot(a[2] - b[2], a[3] - b[3]) for a, b in zip(seen, seen[1:])]
        self.assertLess(max(steps), 0.2 * math.hypot(seen[0][2] - seen[-1][2], seen[0][3] - seen[-1][3]))
        night(self.w, walks)
        self.assertEqual(self.kinds(), "teleport")

    def test_a_ghost_flies_to_the_graveyard(self):
        night(self.w, [(DUSKWOOD, None, line(0.2, 0.5, 0.5, 0.5, 0, 600)), (DUSKWOOD, "g", line(0.75, 0.59, 0.5, 0.5, 640, 800))],
              [("death", 601, DUSKWOOD, 0.5, 0.5, None)])
        self.assertEqual(self.kinds(), "spirit")


class Camera(Base):
    def test_staying_keeps_to_the_zone(self):
        night(self.w, [(DUSKWOOD, None, line(0.02, 0.03, 0.97, 0.95, 0, 1500, 200)), (STV, None, line(0.4, 0.03, 0.4, 0.5, 1501, 2500))],
              [("kill", 1400, DUSKWOOD, 0.9, 0.88, "Thrall")], stay=DUSKWOOD)
        self.assertEqual(self.w.eval("#S.maps"), 1)
        rows = ride(self.w)
        self.steady(rows)
        x, y, w, h = (self.w.eval(f"ns.ReplayPlan.Rect({DUSKWOOD}).{k}") for k in "xywh")
        for r in rows:
            self.assertGreater(r[4] - r[6] / 2, x - w * 0.02)
            self.assertLess(r[4] + r[6] / 2, x + w * 1.02)

    def test_a_fight_is_seen_close_and_a_long_road_from_further_out(self):
        night(self.w, [(DUSKWOOD, None, line(0.05, 0.5, 0.9, 0.5, 0, 3000, 200))], [("kill", 1500, DUSKWOOD, 0.475, 0.5, "Thrall")])
        u = self.w.eval("S.ev[1].u")
        rows = ride(self.w)
        fight = min(rows, key=lambda r: abs(r[0] - u - 0.3))[6]
        road = max(r[6] for r in rows if r[0] < u - 6)
        self.assertLess(fight, 2200)
        self.assertGreater(road, fight * 1.4)


    def test_a_zigzag_doesnt_shake_it(self):
        p = [(0.3 + 0.0012 * i, 0.5 + (0.04 if i // 12 % 2 else -0.04), i * 6) for i in range(300)]
        night(self.w, [(DUSKWOOD, None, p)], [("kill", 700, DUSKWOOD, 0.43, 0.46, "Thrall")])
        self.steady(ride(self.w))

    def test_the_end_pulls_out_over_the_whole_route(self):
        # Joe 2026-12-18 05:21Z (3.10 short ending): a 2-3 s pull-out over the day's route as the totals land
        night(self.w, [(DUSKWOOD, None, line(0.05, 0.2, 0.9, 0.8, 0, 3000, 200))], [("kill", 2900, DUSKWOOD, 0.85, 0.76, "Thrall")])
        pull = self.w.eval("ns.ReplayPlan.END_PULL")
        self.assertGreaterEqual(pull, 2)
        self.assertLessEqual(pull, 3)
        self.assertLessEqual(pull, self.w.eval("S.len - S.over"), "it ends inside the end's hold")
        x, y, w = (self.w.eval(f"select({i}, ns.ReplayPlan.Shot(S, S.over + {pull}))") for i in (1, 2, 3))
        w0 = self.w.eval("select(3, ns.ReplayPlan.Shot(S, S.over))")
        self.assertGreater(w, w0, "it pulls out")
        box = self.w.eval("(function() local a, b, c, d = 1e12, 1e12, -1e12, -1e12 for _, s in ipairs(S.st) do for _, q in ipairs(s.p) do "
                          "a, b, c, d = math.min(a, q[1]), math.min(b, q[2]), math.max(c, q[1]), math.max(d, q[2]) end end return { a, b, c, d } end)()")
        self.assertLessEqual(x - w / 2, box[1])
        self.assertGreaterEqual(x + w / 2, box[3])
        self.assertLessEqual(y - w / 3, box[2])
        self.assertGreaterEqual(y + w / 3, box[4])
        self.assertLess(w, (box[3] - box[1]) * 1.6 + 1300, "no wider than the route needs")

    def test_it_keeps_up_when_a_fight_ends_in_a_flight(self):
        night(self.w, [(HILLSBRAD, None, line(0.55, 0.2, 0.6, 0.19, 0, 300)), (HILLSBRAD, "f", line(0.6, 0.19, 0.1, 0.9, 305, 345))],
              [("kill", 299, HILLSBRAD, 0.6, 0.19, "Thrall")])
        rows = ride(self.w)
        self.steady(rows)
        self.assertTrue(all(abs(r[2] - r[4]) < r[6] * 0.45 for r in rows))


class Roll(Base):
    def test_names_gather_newest_first(self):
        night(self.w, [(DUSKWOOD, None, line(0.2, 0.5, 0.7, 0.5, 0, 3000))],
              [("kill", 500, DUSKWOOD, 0.3, 0.5, "Ann"), ("kill", 900, DUSKWOOD, 0.35, 0.5, "Bob"),
               ("kill", 1500, DUSKWOOD, 0.45, 0.5, "Ann"), ("death", 2000, DUSKWOOD, 0.5, 0.5, "Ann"), ("kill", 2500, DUSKWOOD, 0.6, 0.5, None)])
        got = self.w.run("""local o = {} for _, v in ipairs(ns.ReplayPlan.Names(S, 1e9)) do o[#o + 1] = v.n .. v.k .. v.d end
            return table.concat(o, ' ')""")
        self.assertEqual(got, "Unnamed10 Ann21 Bob10")
        self.assertEqual(self.w.eval("S.ev[4].vk .. ':' .. S.ev[4].vd .. ' ended ' .. S.ev[4].ended"), "2:1 ended 3")

    def test_a_foe_carries_who_they_were(self):
        # Joe 2026-12-17: "THALION ENDS YOU" said nothing of who Thalion was. The
        # campaign keeps level, race and guild; the replay must carry them through.
        self.w.run("""local src = ns.ReplayPlan.FromCampaign({ start = 0, stop = 3000,
            kl = { { n = 'Ann', f = 'Ann-Lee', c = 'ROGUE', lv = 34, ra = 'Night Elf', gu = 'Infinite', z = 1424, x = 0.3, y = 0.5, t = 500 } },
            dl = { { n = 'Thalion', f = 'Thalion-Starfall', c = 'PRIEST', lv = 32, ra = 'Night Elf', z = 1424, x = 0.5, y = 0.5, t = 900 },
                   { n = 'Bob', c = 'MAGE', lv = -1, z = 1424, x = 0.6, y = 0.5, t = 950 } } })
            local p = {} for i = 0, 40 do p[#p + 1] = { 0.2 + i * 0.0125, 0.5, i * 75 } end
            src.strokes = { { z = 1424, p = p } }
            S = ns.ReplayPlan.Build(src)""")
        got = self.w.run("""local o = {} for _, v in ipairs(ns.ReplayPlan.Names(S, 1e9)) do
            o[#o + 1] = v.n .. '/' .. ns.ReplayHud.Who(v) end return table.concat(o, ' | ')""")
        self.assertEqual(got, "Bob/Level ?? Mage | Thalion/Level 32 Night Elf Priest | Ann/Level 34 Night Elf Rogue <Infinite>")
        self.assertEqual(self.w.eval("ns.ReplayHud.Who({ n = 'X' })"), "")


class Pacing(Base):
    def test_repeat_zeppelins_step_down_and_jumps_keep_their_time(self):
        # 3.10.4: repeat zeppelin/boat crossings step down (3.2 -> 2.2 -> 1.6 -> 1.3),
        # while teleports and hearths always take 3.7 s (3.10.5: the arrival gets most of it).
        strokes = [
            (TIRISFAL, None, line(0.62, 0.65, 0.78, 0.668, 0, 120)),
            (STV, None, line(0.146, 0.271, 0.322, 0.284, 123, 240) + line(0.322, 0.284, 0.146, 0.271, 250, 370)[1:]),
            (TIRISFAL, None, line(0.78, 0.668, 0.62, 0.65, 373, 490) + line(0.62, 0.65, 0.78, 0.668, 500, 620)[1:]),
            (STV, None, line(0.146, 0.271, 0.322, 0.284, 623, 740) + line(0.322, 0.284, 0.146, 0.271, 750, 870)[1:]),
            (TIRISFAL, None, line(0.78, 0.668, 0.62, 0.65, 873, 990)),
            (DUROTAR, None, line(0.52, 0.42, 0.6, 0.5, 1020, 1200)),
            (DUSKWOOD, None, line(0.3, 0.5, 0.5, 0.5, 1230, 1500)),
        ]
        night(self.w, strokes, trips=[(1005, 8690)])
        durs = self.w.run("local o = {} for _, h in ipairs(S.hops) do o[#o+1] = h.kind .. ':' .. string.format('%.2f', h.u1 - h.u0) end return table.concat(o, ',')")
        self.assertEqual(durs, "zeppelin:3.20,zeppelin:2.20,zeppelin:1.60,zeppelin:1.30,hearth:3.70,teleport:3.70")

    def test_back_to_back_teleports_get_an_orientation_breather(self):
        # Quick Undercity -> Thunder Bluff -> STV chain leaves >= PORT_ORIENT of open map
        # between the two jumps so the viewer can orient where they landed.
        TB = 1456
        strokes = [
            (HILLSBRAD, None, line(0.3, 0.3, 0.5, 0.5, 0, 300)),
            (TB, None, line(0.45, 0.5, 0.48, 0.52, 320, 338, 6)),
            (STV, None, line(0.3, 0.5, 0.6, 0.5, 355, 700)),
        ]
        night(self.w, strokes, trips=[(345, 8690)])
        gap = float(self.w.eval("S.hops[2].u0 - S.hops[1].u1"))
        self.assertGreaterEqual(gap, float(self.w.eval("ns.ReplayPlan.PORT_ORIENT")) - 0.01)

    def test_waiting_at_zeppelin_tower_is_trimmed_from_deck(self):
        # Walk up to the tower, wait 3 minutes stationary, then board and fly out over water.
        approach = line(0.55, 0.64, 0.615, 0.64, 0, 30, 8)
        wait = [(0.615, 0.64, t) for t in range(45, 210, 15)]
        takeoff = line(0.615, 0.64, 0.78, 0.668, 210, 245, 15)[1:]
        night(self.w, [(TIRISFAL, None, approach + wait + takeoff), (STV, None, line(0.146, 0.271, 0.322, 0.284, 250, 330))])
        self.assertEqual(self.kinds(), "zeppelin")
        deck_dt = float(self.w.eval("S.st[1].p[S.st[1].deck[2]][3] - S.st[1].p[S.st[1].deck[1]][3]"))
        self.assertLess(deck_dt, 60, "tower wait trimmed out of deck")
        self.assertGreater(deck_dt, 15, "actual over-water takeoff kept on deck")

    def test_streaks_and_streak_ends_use_declarative_beats_and_smart_ramping(self):
        # 3-streak kill and streak-ending death get promoted beats with impact freeze-frames;
        # EffectiveRate stays 0.5x at 0.5x and dampens 4x cleanly on hits/milestones.
        ev = [
            ("kill", 300, DUSKWOOD, 0.25, 0.5, "Ann"),
            ("kill", 600, DUSKWOOD, 0.35, 0.5, "Bob"),
            ("kill", 900, DUSKWOOD, 0.45, 0.5, "Cal"),
            ("death", 1200, DUSKWOOD, 0.55, 0.5, "Judge"),
        ]
        night(self.w, [(DUSKWOOD, None, line(0.2, 0.5, 0.8, 0.5, 0, 1800, 120))], ev)
        self.assertEqual(self.w.eval("S.ev[1].beat .. ',' .. S.ev[3].beat .. ',' .. S.ev[4].beat"), "kill,streak,streakEnd")
        u_end = float(self.w.eval("S.ev[4].u"))
        # Impact freeze-frame right after the streak-end lands
        self.assertAlmostEqual(float(self.w.eval(f"ns.ReplayPlan.EffectiveRate(S, {u_end + 0.15}, 1)")), 0.24, places=2)
        # 0.5x slow-mo is never overridden
        self.assertEqual(float(self.w.eval(f"ns.ReplayPlan.EffectiveRate(S, {u_end + 0.15}, 0.5)")), 0.5)
        # 4x fast-forward slows down on the streak-end and runs full speed far from beats
        self.assertLess(float(self.w.eval(f"ns.ReplayPlan.EffectiveRate(S, {u_end + 0.6}, 4)")), 1.5)
        self.assertGreaterEqual(float(self.w.eval("ns.ReplayPlan.EffectiveRate(S, 0.1, 4)")), 3.9)

    def test_blind_anticipation_pockets_and_mark_backfill(self):
        # Pre-impact lead & rIn are identical across combat & death outcomes so
        # nothing telegraphs kill vs death vs PvE gag before impact.
        leads = self.w.run("""local B, o = ns.ReplayPlan.BEATS, {}
            for _, k in ipairs({ 'kill', 'streak', 'death', 'streakEnd', 'fall' }) do
                o[#o + 1] = B[k].lead[1] .. ':' .. B[k].rIn
            end
            return table.concat(o, ',')""")
        self.assertEqual(leads, "92:0.16,92:0.16,92:0.16,92:0.16,92:0.16")

        # Dense 4-event warzone vs sparse event, plus PvE creep-in & mark backfill.
        self.w.run("""
            ns.db.maps[1434] = { marks = {
                { 0.35, 0.30, 500, k = 'kill', my = 36, odds = { 2, 1 }, pl = 'Mizjah Ruins' },
                { 0.36, 0.30, 120, k = 'other', how = 'beast', cause = "Mosh'Ogg Brute", clv = 36, pl = 'Mizjah Ruins' },
            } }
            local c = { start = 0, stop = 1800,
                kl = {
                    { n = 'Ann', f = 'Ann-X', c = 'HUNTER', lv = 39, z = 1434, x = 0.35, y = 0.30, t = 500, mk = 2 },
                    { n = 'Bob', f = 'Bob-X', c = 'ROGUE',  lv = 38, z = 1434, x = 0.36, y = 0.30, t = 540 },
                    { n = 'Cal', f = 'Cal-X', c = 'MAGE',   lv = 37, z = 1434, x = 0.37, y = 0.30, t = 580 },
                    { n = 'Dan', f = 'Dan-X', c = 'WARRIOR',lv = 37, z = 1434, x = 0.65, y = 0.60, t = 1400 },
                },
                dl = {
                    { n = 'Ann', f = 'Ann-X', c = 'HUNTER', lv = 39, z = 1434, x = 0.37, y = 0.30, t = 588 },
                },
                other = {
                    { z = 1434, x = 0.36, y = 0.30, t = 120, how = 'beast', cause = "Mosh'Ogg Brute" },
                },
            }
            ns.db.campaign = c
            local src = ns.ReplayPlan.FromCampaign(c)
            local p = {} for i = 0, 60 do p[#p + 1] = { 0.30 + i * 0.006, 0.30 + i * 0.005, i * 30 } end
            src.strokes = { { z = 1434, p = p } }
            S = ns.ReplayPlan.Build(src)""")
        # Every event including PvE fall gets a blind creep-in span, and whip is suppressed during creep-in
        self.assertEqual(int(self.w.eval("#S.creeps")), int(self.w.eval("#S.ev")))
        self.assertLess(float(self.w.eval("ns.ReplayPlan.EffectiveRate(S, S.ev[1].u - 0.5, 1)")), 1.0)
        # Backfilled odds, level diff, subzone, trade, and 3-tier pockets
        self.assertEqual(int(self.w.eval("S.ev[2].lvDiff")), 3)
        self.assertEqual(int(self.w.eval("S.ev[2].odds[1]")), 2)
        self.assertEqual(self.w.eval("S.ev[1].clv"), 36)
        self.assertEqual(self.w.eval("S.ev[5].trade"), "Cal")
        self.assertEqual(int(self.w.eval("S.ev[2].tier")), 3, "4-event cluster is tier 3 warzone")
        self.assertEqual(int(self.w.eval("S.ev[6].tier")), 1, "isolated kill is tier 1 sparse")
        self.steady(ride(self.w))


@unittest.skipUnless(os.environ.get("WARPATH_NIGHT"), "WARPATH_NIGHT not set")
class RealNight(unittest.TestCase):
    def test_every_campaign_with_a_path_plays(self):
        import time
        w = Wow(addon_dir=ADDON_DIR)
        w.run(Path(os.environ["WARPATH_NIGHT"]).read_text(encoding="utf-8", errors="replace"))
        w.H.now = int(w.eval("(function() local t = 0 for _, z in pairs(WarpathDB.maps) do for _, s in ipairs(z.strokes or {}) do t = math.max(t, s.e) end end return t end)()")) + 60
        world(w).login()  # widths first: the first login reads and keeps them
        base = Base()
        for i in range(int(w.eval("#ns.Campaign.List()"))):
            if not w.eval(f"ns.Path.Has(ns.Campaign.List()[{i + 1}])"):
                continue
            t = time.perf_counter()
            w.run(f"S = ns.ReplayPlan.Build(ns.ReplayPlan.FromCampaign(ns.Campaign.List()[{i + 1}]))")
            took = time.perf_counter() - t
            if not w.eval("S ~= nil"):
                continue
            base.steady(ride(w))
            print("\n", w.eval("S.src.title"), f"{w.eval('S.len'):.0f} s, {w.eval('#S.ev')} events, planned in {took:.2f} s:",
                  w.run("local o = {} for _, h in ipairs(S.hops) do if h.kind ~= 'later' then o[#o + 1] = h.kind .. (h.kind == 'teleport' and (' ' .. h.from .. '>' .. h.to .. ' ' .. date('%H:%M:%S', h.A[3]) .. ' +' .. math.floor(h.gap)) or '') end end return table.concat(o, '  ')"))


if __name__ == "__main__":
    unittest.main()
