#!/usr/bin/env python3
"""What a replay says between the fights (ReplayVoice.lua): which words, how
long they're up, and where they stand; and the teleport's pictures.

    python tools/harness/test_replay_voice.py
"""

import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_replay import boot, lua_src, start  # noqa: E402
from test_replay_plan import DUROTAR, DUSKWOOD, HILLSBRAD, STV, TIRISFAL, UNDERCITY, line  # noqa: E402

TB, FERALAS, HEARTH = 1456, 1444, 8690


def crossings(n, wait=120, first=1000):
    """n zeppelins between Tirisfal and Stranglethorn, `wait` seconds on the ground between."""
    out, t, at = [], first, TIRISFAL
    for _ in range(n + 1):
        a, b = ((0.62, 0.65), (0.78, 0.668)) if at == TIRISFAL else ((0.322, 0.284), (0.146, 0.271))
        pts = (line(*b, *a, t, t + wait / 2, 20) + line(*a, *b, t + wait / 2 + 1, t + wait, 20))
        out.append((at, None, pts))
        t += wait + 3
        at = STV if at == TIRISFAL else TIRISFAL
    return out


class Base(unittest.TestCase):
    def setUp(self):
        self.w = boot()

    def play(self, strokes, events=(), trips=(), stay=None):
        start(self.w, lua_src(strokes, events, trips), stay=stay)
        return self.lines()

    def lines(self):
        """Each line as (lane, words, real seconds at 2x it's up)."""
        flat = self.w.run("""local S, P, o = ns.Replay.S, ns.ReplayPlan, {}
            for _, l in ipairs(S.lines) do
                local u, r = l.u0, 0
                while u < l.u1 do u, r = u + P.EffectiveRate(S, u, 2) / 60, r + 1 / 60 end
                o[#o + 1] = table.concat({ l.lane, table.concat({ l.big or l.fact or '', l.small or '', l.wit or l.text or '' }, ' | '), r, l.u0, l.u1 }, '\\t')
            end
            return table.concat(o, '\\n')""")
        return [(a, b, float(c), float(d), float(e)) for a, b, c, d, e in (r.split("\t") for r in filter(None, flat.split("\n")))]

    def said(self, lines):
        return " / ".join(x[1] for x in lines)


class Words(Base):
    def test_a_zeppelin_says_from_where_to_where_with_its_remark_in_one_piece(self):
        got = self.play(crossings(2))
        trips = [x[1] for x in got if x[0] == "trip"]
        self.assertEqual(trips[0], "BY ZEPPELIN | Tirisfal Glades to Stranglethorn Vale | Just got here, and already leaving.")
        self.assertEqual(trips[1], "ZEPPELIN \u00d72 | Stranglethorn Vale to Tirisfal Glades | Back so soon?")

    def test_leaving_after_an_hour_is_not_just_got_here(self):
        walks = crossings(1)
        z, k, p = walks[0]
        walks[0] = (z, k, line(*p[0][:2], *p[0][:2], p[0][2] - 3600, p[0][2] - 1, 3) + p)
        self.assertNotIn("Just got here", self.said(self.play(walks)))

    def test_later_crossings_there_and_back_share_one_message(self):
        got = self.said(self.play(crossings(4)))
        self.assertIn("ZEPPELIN \u00d73 AND \u00d74 | Tirisfal Glades to Stranglethorn Vale and back", got)
        self.assertEqual(len(re.findall("ZEPPELIN", got)), 3)

    def test_a_fight_between_two_crossings_keeps_them_apart(self):
        walks = crossings(4)
        t = walks[3][2][20][2]
        got = self.said(self.play(walks, [("kill", t, STV, 0.322, 0.284, "Thrall")]))
        self.assertNotIn(" AND ", got)

    def test_a_short_break_passes_without_a_word_and_a_long_one_is_told(self):
        def broken(gap):
            return self.said(self.play([(DUSKWOOD, None, line(0.2, 0.5, 0.5, 0.5, 0, 900)),
                                        (DUSKWOOD, None, line(0.5, 0.5, 0.8, 0.5, 900 + gap, 1800 + gap))]))
        self.assertNotIn("LATER", broken(300))
        self.assertIn("48 MINUTES LATER |  | Where were we?", broken(48 * 60))

    def test_no_remark_twice(self):
        got = self.play(crossings(14))
        wits = [x[1].split(" | ")[2] for x in got if x[1].split(" | ")[2]]
        self.assertGreater(len(wits), 3)
        self.assertEqual(len(wits), len(set(wits)))

    def test_running_in_circles_is_noticed(self):
        lap = [(0.50, 0.50), (0.56, 0.50), (0.56, 0.56), (0.50, 0.56)]
        pts, t = [], 1000
        for i in range(60):
            a, b = lap[i % 4], lap[(i + 1) % 4]
            pts += line(*a, *b, t, t + 24, 4)[:-1]
            t += 24
        got = self.said(self.play([(DUSKWOOD, None, line(0.1, 0.5, 0.5, 0.5, 0, 1000) + pts[1:] + line(0.5, 0.5, 0.9, 0.5, t, t + 900))]))
        self.assertIn("This tree looks familiar.", got)
        got = self.said(self.play([(DUSKWOOD, None, line(0.1, 0.5, 0.9, 0.5, 0, 3000))]))
        self.assertNotIn("This tree", got)

    def test_nothing_tells_a_fight_before_it_lands(self):
        walk = [(DUSKWOOD, None, line(0.1, 0.5, 0.9, 0.5, 0, 9000, 200))]
        fights = [("kill" if i % 3 else "death", 3000 + i * 500, DUSKWOOD, 0.4 + i * 0.03, 0.5, "Foe%d" % i) for i in range(8)]
        self.play(walk, fights)
        bad = self.w.run("""local S = ns.Replay.S
            for _, l in ipairs(S.lines) do
                local k, d = 0, 0
                for _, e in ipairs(S.ev) do if e.u < l.u0 then if e.kind == 'kill' then k = k + 1 else d = d + 1 end end end
                local a, b = (l.fact or ''):match('^(%d+) TO (%d+) SO FAR')
                if a and (tonumber(a) ~= k or tonumber(b) ~= d) then return l.fact end
                if l.form and #l.form > k + d then return 'form' end
            end""")
        self.assertIsNone(bad)

    def test_one_zones_replay_names_no_zone_and_claims_no_peace(self):
        got = self.play([(DUSKWOOD, None, line(0.1, 0.5, 0.9, 0.5, 0, 3000))], stay=DUSKWOOD)
        self.assertFalse([x for x in got if x[0] == "title"])
        self.assertNotIn("NO PVP", self.said(got))
        self.assertEqual(self.w.eval("(ns.ReplayVoice.End(ns.Replay.S))"), "NO PVP HERE")

    def test_the_last_hours_are_no_campaign(self):
        src = lua_src([(DUSKWOOD, None, line(0.1, 0.5, 0.5, 0.5, 0, 9000)), (HILLSBRAD, None, line(0.3, 0.3, 0.6, 0.5, 9100, 9900))])
        start(self.w, src.replace("{ strokes", "{ recent = true, strokes", 1))
        self.assertNotIn("campaign", self.said(self.lines()))
        self.assertNotIn("quick session", self.said(self.lines()))


class Timing(Base):
    def test_messages_stay_long_enough_with_a_breath_between(self):
        walks = crossings(6, wait=600)
        got = self.play(walks, [("kill", walks[2][2][10][2], TIRISFAL, 0.7, 0.66, "Thrall")])
        self.assertGreaterEqual(len(got), 5)
        for a, b in zip(got, got[1:]):
            self.assertGreater(b[3], a[4], f"{a[1]!r} runs into {b[1]!r}")
        for lane, text, secs, _, _ in got:
            self.assertGreaterEqual(secs, 1.6, text)
            if text.split(" | ")[2]:
                self.assertGreaterEqual(secs, 2.4, text)

    def test_the_clock_eases_off_while_a_message_is_up_and_never_at_half_speed(self):
        self.play(crossings(2))
        r = self.w.run("""local S, P = ns.Replay.S, ns.ReplayPlan
            local q = S.reads[1]
            local mid = (q[1] + q[2]) / 2
            local was, half = P.EffectiveRate(S, mid, 2), P.EffectiveRate(S, mid, 0.5)
            local keep = S.reads S.reads = nil
            local plain = P.EffectiveRate(S, mid, 2) S.reads = keep
            return was .. ' ' .. plain .. ' ' .. half""")
        was, plain, half = map(float, r.split())
        self.assertLess(was, plain)
        self.assertEqual(half, 0.5)

    def test_fights_keep_the_stage(self):
        walk = [(DUSKWOOD, None, line(0.1, 0.5, 0.9, 0.5, 0, 9000, 200))]
        self.play(walk, [("kill", 2000 + i * 600, DUSKWOOD, 0.3 + i * 0.05, 0.5, "Foe%d" % i) for i in range(9)])
        self.assertIsNone(self.w.run("""local S = ns.Replay.S
            for _, l in ipairs(S.lines) do for _, e in ipairs(S.ev) do
                if l.u0 < e.u + 1.5 and l.u1 > e.u - 0.4 then return (l.big or l.fact or l.text) .. ' at ' .. e.u end
            end end"""))


class Place(Base):
    def test_a_message_stands_still_clear_of_you_and_inside_the_picture(self):
        self.play(crossings(5, wait=400))
        r = self.w.run("""local S, P, o = ns.Replay.S, ns.ReplayPlan, {}
            for _, l in ipairs(S.lines) do if l.lines then
                local half, hit, n = 0, 0, 0
                for _, q in ipairs(l.lines) do half = math.max(half, ns.ReplayHud.Width(q[1], q[2]) / 2) end
                for u = l.u0, l.u1, 0.1 do
                    local cx, cy, cw = P.Shot(S, u)
                    local me = P.You(S, u)
                    local x, y = 501 + (me.x - cx) * 1002 / cw, 311 + (me.y - cy) * 1002 / cw
                    n = n + 1
                    if math.abs(x - l.x) < half and math.abs(y - l.y) < 40 then hit = hit + 1 end
                end
                o[#o + 1] = (hit / n) .. ' ' .. (l.x - half) .. ' ' .. (l.x + half)
            end end
            return table.concat(o, '\\n')""")
        rows = [tuple(map(float, x.split())) for x in r.split("\n")]
        self.assertTrue(rows)
        for hit, left, right in rows:
            self.assertLess(hit, 0.35)
            self.assertGreaterEqual(left, 0)
            self.assertLessEqual(right, 1002)


class Jumps(Base):
    def textures(self, u):
        self.w.run(f"local R = ns.Replay R.phase, R.a = 'play', 0 R.Seek({u}) R.playing = false WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        return self.w.run("""local o, V = {}, ns.ReplayHud.V
            for _, p in ipairs({ V.crests, V.stones }) do for _, t in ipairs(p.list) do
                if t:IsShown() then o[#o + 1] = tostring(t:GetTexture()):match('[^\\\\]+$') end end end
            return table.concat(o, ' ')""")

    def hop(self, i=1):
        return float(self.w.eval(f"ns.Replay.S.hops[{i}].u0"))

    def test_a_teleport_leaves_by_a_portal_and_lands_on_the_citys_crest(self):
        self.play([(HILLSBRAD, None, line(0.3, 0.3, 0.5, 0.5, 0, 900)), (TB, None, line(0.45, 0.5, 0.48, 0.52, 920, 1800))])
        u = self.hop()
        self.assertEqual(self.textures(u + 0.6), "INV_Enchant_VoidSphere")
        self.assertEqual(self.textures(u + 2.4), "INV_Misc_Tournaments_Banner_Tauren")
        self.assertEqual(self.textures(u + 6), "")

    def test_a_hearth_shows_the_stone_and_a_citys_crest(self):
        self.play([(DUROTAR, None, line(0.3, 0.3, 0.5, 0.5, 0, 900)), (STV, None, line(0.3, 0.5, 0.6, 0.5, 920, 1800))], trips=[(910, HEARTH)])
        u = self.hop()
        self.assertEqual([self.textures(u + 0.6), self.textures(u + 2.4)], ["Innkeeper", "Innkeeper"])
        self.play([(DUROTAR, None, line(0.3, 0.3, 0.5, 0.5, 0, 900)), (UNDERCITY, None, line(0.6, 0.4, 0.65, 0.45, 920, 1800))], trips=[(910, HEARTH)])
        self.assertEqual(self.textures(self.hop() + 2.4), "INV_Misc_Tournaments_Banner_Scourge")

    def test_the_arrival_gets_most_of_the_time_and_the_camera_comes_in(self):
        self.play([(HILLSBRAD, None, line(0.3, 0.3, 0.5, 0.5, 0, 900)), (TB, None, line(0.45, 0.5, 0.48, 0.52, 920, 1800))])
        r = self.w.run("""local S, P = ns.Replay.S, ns.ReplayPlan
            local h, J = S.hops[1], P.JUMP
            local _, _, mid = P.Shot(S, h.u0 + (J.off + J.land) / 2)
            local x, y, close = P.Shot(S, h.u1)
            return ((h.u1 - h.u0 - J.land) / (h.u1 - h.u0)) .. ' ' .. close / mid .. ' ' .. P.Dist({ x, y }, h.B) / close""")
        rest, zoom, off = map(float, r.split())
        self.assertGreater(rest, 0.55)
        self.assertLess(zoom, 0.6)
        self.assertLess(off, 0.33)


if __name__ == "__main__":
    unittest.main()
