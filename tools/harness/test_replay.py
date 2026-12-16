#!/usr/bin/env python3
"""The replay in the map window (Replay.lua, ReplayDraw.lua, ReplayHud.lua),
against the real addon code under Lua 5.1.

    python tools/harness/test_replay.py
    python tools/harness/mutate_replay.py     # proves each test can fail

The stub doesn't run OnUpdate: tick() calls the replay's own by hand.
"""

import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402
from test_path import ADDON_DIR  # noqa: E402
from test_replay_plan import DUSKWOOD, STV, TIRISFAL, line, world  # noqa: E402

ASHENVALE = 1440
EK = 1415


def boot():
    w = world(Wow(addon_dir=ADDON_DIR).login())
    w.run("WorldMapFrame.__shown = true")
    return w


def lua_src(strokes, events=(), trips=(), title="x"):
    """A plan's source, as Plan.FromCampaign gives it."""
    def pts(p):
        return "{" + ",".join(f"{{{x},{y},{t}}}" for x, y, t in p) + "}"
    st = ",".join(f"{{ z = {z}, k = {'nil' if not k else repr(k)}, p = {pts(p)} }}" for z, k, p in strokes)
    ev = ",".join(f"{{ kind = '{k}', t = {t}, z = {z}, x = {x}, y = {y}, n = {'nil' if not n else repr(n)}, "
                  f"key = {'nil' if not n else repr(n)}{', fell = true' if k == 'fall' else ''} }}"
                  for k, t, z, x, y, n in events)
    tr = ",".join(f"{{ {t}, {s} }}" for t, s in trips)
    return f"{{ strokes = {{ {st} }}, events = {{ {ev} }}, trips = {{ {tr} }}, title = '{title}', day = '1 December' }}"


def start(w, src, stay=None, opened=None):
    """Play src as the map button would, from map `opened` (default: the stay zone, or the continent)."""
    w.H.mapShown = opened or stay or EK
    stay = stay or "nil"
    w.run(f"""local src = {src}
        local S = ns.ReplayPlan.Build(src, {stay})
        ns.Replay.Play({{ src = src, S = S, stay = {stay} }})""")


def tick(w, secs, dt=1 / 30):
    w.run(f"""local f, n = WarpathReplay.__scripts.OnUpdate, math.floor({secs} / {dt} + 0.5)
        for i = 1, n do if ns.Replay.active then f(WarpathReplay, {dt}) end end""")


def ready(w):
    """Through the opening, to the replay's first moment."""
    w.run("""local f, R = WarpathReplay.__scripts.OnUpdate, ns.Replay
        while R.active and R.phase == 'intro' do f(WarpathReplay, 1 / 30) end""")


def cams(w, secs, dt=1 / 30):
    """The camera at each tick: (phase, x, y, width)."""
    flat = w.run(f"""local f, R, o = WarpathReplay.__scripts.OnUpdate, ns.Replay, {{}}
        for i = 1, math.floor({secs} / {dt} + 0.5) do
            if not R.active then break end
            f(WarpathReplay, {dt})
            if R.active and R.cam then o[#o + 1] = R.phase .. ' ' .. R.cam.x .. ' ' .. R.cam.y .. ' ' .. R.cam.w end
        end
        return table.concat(o, '\\n')""")
    out = []
    for row in filter(None, (flat or "").split("\n")):
        p, x, y, cw = row.split(" ")
        out.append((p, float(x), float(y), float(cw)))
    return out


def kits(w):
    return [(int(w.H.kits[i][1]), round(float(w.H.kits[i][2]), 3)) for i in range(1, len(w.H.kits) + 1)] if w.H.kits else []


# A night in Duskwood: three kills, then the first of them kills you; you
# run back as a ghost and walk on.
NIGHT = lua_src(
    [(DUSKWOOD, None, line(0.15, 0.5, 0.5, 0.5, 0, 1000, 120)),
     (DUSKWOOD, "g", line(0.75, 0.6, 0.52, 0.5, 1010, 1100, 30)),
     (DUSKWOOD, None, line(0.52, 0.5, 0.8, 0.45, 1105, 1700, 80))],
    [("kill", 600, DUSKWOOD, 0.36, 0.5, "Thrall"), ("kill", 700, DUSKWOOD, 0.39, 0.5, "Jaina"),
     ("kill", 800, DUSKWOOD, 0.43, 0.5, "Ann"), ("death", 1000, DUSKWOOD, 0.5, 0.5, "Thrall")])

# The same night, then a zeppelin from Tirisfal to Stranglethorn.
ROAD = lua_src(
    [(DUSKWOOD, None, line(0.15, 0.5, 0.5, 0.5, 0, 1000, 120)),
     (TIRISFAL, None, line(0.62, 0.65, 0.78, 0.668, 5000, 5120)),
     (STV, None, line(0.146, 0.271, 0.322, 0.284, 5123, 5300))],
    [("kill", 600, DUSKWOOD, 0.36, 0.5, "Thrall")])


def signature(w):
    """What the map shows at this moment: old trail, new trail, pins."""
    return w.run("""local V, o = ns.ReplayDraw.V, {}
        local function P(l) return ('%.2f,%.2f>%.2f,%.2f'):format(l.__start[1], l.__start[2], l.__end[1], l.__end[2]) end
        o[1] = V.wp .. ':' .. V.dp .. ':' .. V.evN
        for i = 1, V.wp do o[#o + 1] = P(V.walk[i].lines[1]) end
        for i = 1, V.ink.last do o[#o + 1] = P(V.ink.list[i]) end
        for i = 1, V.pins.last do local p = V.pins.list[i].__points[1] o[#o + 1] = ('%.1f,%.1f'):format(p[4], p[5]) end
        return table.concat(o, ';')""")


class Base(unittest.TestCase):
    def setUp(self):
        self.w = boot()

    def ev(self, i, key="u"):
        return float(self.w.eval(f"ns.Replay.S.ev[{i}].{key}"))


class Playing(Base):
    def test_a_night_plays_to_the_end_and_hands_back_the_map(self):
        start(self.w, ROAD)
        self.assertTrue(self.w.eval("ns.replay.active"), "the live map rests while it plays")
        tick(self.w, 2)
        self.assertTrue(self.w.eval("WarpathReplay:IsShown()"))
        length = float(self.w.eval("ns.Replay.S.len"))
        tick(self.w, length + 10)
        self.assertFalse(self.w.eval("ns.Replay.active"), "it ends by itself after the end card")
        self.assertFalse(self.w.eval("WarpathReplay:IsShown()"))
        self.assertFalse(self.w.eval("ns.replay.active"))
        self.assertEqual(self.w.H.mapShown, STV, "the real map is set to the last zone")

    def test_it_starts_where_the_map_is_looking(self):
        self.w.H.scroll = self.w.lua.table_from([0.3, 0.6])
        self.w.H.canvasScale = 2
        start(self.w, NIGHT, opened=DUSKWOOD)
        x, y, rw, rh = (float(self.w.eval(f"ns.ReplayPlan.Rect({DUSKWOOD}).{k}")) for k in "xywh")
        cam = [float(self.w.eval(f"ns.Replay.cam.{k}")) for k in "xyw"]
        self.assertAlmostEqual(cam[0], x + 0.3 * rw, delta=1)
        self.assertAlmostEqual(cam[1], y + 0.6 * rh, delta=1)
        self.assertAlmostEqual(cam[2], 0.5 * rw, delta=1)
        self.assertLess(float(self.w.eval("WarpathReplay:GetAlpha()")), 0.05, "it fades in over the map")
        self.assertAlmostEqual(float(self.w.eval(f"ns.ReplayDraw.V.sheets[{DUSKWOOD}].bare[1]:GetAlpha()")), 1,
                               msg="the map you were on, torn border and all")
        tick(self.w, float(self.w.eval("ns.Replay.into")) + 0.05)
        self.assertEqual(self.w.eval("ns.Replay.phase"), "play")
        self.assertAlmostEqual(float(self.w.eval("WarpathReplay:GetAlpha()")), 1)
        self.assertFalse(self.w.eval(f"ns.ReplayDraw.V.sheets[{DUSKWOOD}].bare[1]:IsShown()"))

    def test_it_ends_on_the_whole_zone_with_nothing_over_it(self):
        start(self.w, ROAD)
        tick(self.w, 3)
        self.w.run("ns.Replay.Close()")
        tick(self.w, float(self.w.eval("ns.Replay.outT")) + 0.05)
        x, y, rw, rh = (float(self.w.eval(f"ns.ReplayPlan.Rect({DUSKWOOD}).{k}")) for k in "xywh")
        cam = [float(self.w.eval(f"ns.Replay.cam.{k}")) for k in "xyw"]
        self.assertAlmostEqual(cam[0], x + rw / 2, delta=1)
        self.assertAlmostEqual(cam[1], y + rh / 2, delta=1)
        self.assertAlmostEqual(cam[2], rw, delta=1)
        self.assertEqual(self.w.H.mapShown, DUSKWOOD, "the real map is set to the zone you were in")
        self.assertTrue(self.w.eval("ns.Replay.active"), "our own map change doesn't cut the fade short")
        self.assertLess(float(self.w.eval("ns.ReplayHud.V.layers[1]:GetAlpha()")), 0.01, "words and panels gone first")
        self.assertGreater(float(self.w.eval(f"ns.ReplayDraw.V.sheets[{DUSKWOOD}].bare[1]:GetAlpha()")), 0.95)
        tick(self.w, 0.4)
        self.assertFalse(self.w.eval("ns.Replay.active"))


class Camera(Base):
    def test_no_jump_from_the_map_to_the_end(self):
        self.w.H.scroll = self.w.lua.table_from([0.5, 0.5])
        start(self.w, NIGHT, opened=EK)
        rows = cams(self.w, 200)
        self.assertIn("outro", [r[0] for r in rows])
        was, lurch = None, 0
        for a, b in zip(rows, rows[1:]):
            step = math.hypot(b[1] - a[1], b[2] - a[2]) / a[3]
            self.assertLess(step, 0.06, f"the camera jumped in {a[0]}")
            self.assertLess(abs(math.log(b[3] / a[3])), 0.08, f"the camera zoomed at once in {a[0]}")
            v = ((b[1] - a[1]) / a[3], (b[2] - a[2]) / a[3], math.log(b[3] / a[3]))
            if was:
                lurch = max(lurch, max(abs(p - q) for p, q in zip(v, was)))
            was = v
        self.assertLess(lurch, 0.012, "it never lurches")


class Stops(Base):
    def test_combat_closes_it_at_once(self):
        start(self.w, NIGHT)
        tick(self.w, 2)
        self.w.fire("PLAYER_REGEN_DISABLED")
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertFalse(self.w.eval("WarpathReplay:IsShown()"))

    def test_closing_the_map_stops_it(self):
        start(self.w, NIGHT)
        tick(self.w, 2)
        self.w.run("WorldMapFrame:Hide()")
        self.assertFalse(self.w.eval("ns.Replay.active"))

    def test_changing_the_map_stops_it(self):
        start(self.w, NIGHT)
        tick(self.w, 2)
        self.w.run(f"WorldMapFrame:SetMapID({ASHENVALE})")
        self.assertFalse(self.w.eval("ns.Replay.active"))


class Moments(Base):
    def test_dragging_to_a_moment_shows_what_playing_to_it_does(self):
        start(self.w, NIGHT)
        ready(self.w)
        at = self.ev(3) + 0.6
        self.w.run(f"ns.Replay.Seek(0) ns.Replay.playing, ns.Replay.rate = true, 1")
        self.w.run(f"""local f, R = WarpathReplay.__scripts.OnUpdate, ns.Replay
            while R.u < {at} - 1e-6 do f(WarpathReplay, math.min(1 / 30, {at} - R.u)) end
            R.playing = false f(WarpathReplay, 0)""")
        played = signature(self.w)
        self.w.run("ns.Replay.Seek(ns.Replay.S.len - 0.5) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertNotEqual(signature(self.w), played)
        self.w.run(f"ns.Replay.Seek({at}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertEqual(signature(self.w), played)

    def test_next_and_previous_fight(self):
        start(self.w, NIGHT)
        ready(self.w)
        self.w.run("ns.Replay.Seek(0) ns.Replay.Jump(1)")
        self.assertAlmostEqual(float(self.w.eval("ns.Replay.u")), self.ev(1) - 1.2, places=3)
        self.w.run("ns.Replay.Jump(1)")
        self.assertAlmostEqual(float(self.w.eval("ns.Replay.u")), self.ev(2) - 1.2, places=3)
        self.w.run("ns.Replay.Jump(-1)")
        self.assertAlmostEqual(float(self.w.eval("ns.Replay.u")), self.ev(1) - 1.2, places=3)

    def test_follow_and_stay_keep_the_moment(self):
        start(self.w, ROAD)
        ready(self.w)
        u = float(self.w.eval("ns.ReplayPlan.When(ns.Replay.S, 5200)"))
        self.w.run(f"ns.Replay.Seek({u}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        t = float(self.w.eval("ns.ReplayPlan.Time(ns.Replay.S, ns.Replay.u)"))
        self.w.run("ns.Replay.SetFollow(false)")
        self.assertEqual(self.w.eval("ns.Replay.S.stay"), STV, "stays in the zone you're in")
        self.assertAlmostEqual(float(self.w.eval("ns.ReplayPlan.Time(ns.Replay.S, ns.Replay.u)")), t, delta=2)
        self.w.run("ns.Replay.SetFollow(true)")
        self.assertIsNone(self.w.eval("ns.Replay.S.stay"))
        self.assertAlmostEqual(float(self.w.eval("ns.ReplayPlan.Time(ns.Replay.S, ns.Replay.u)")), t, delta=2)


class Sound(Base):
    def play_to(self, u):
        self.w.run(f"""local f, R = WarpathReplay.__scripts.OnUpdate, ns.Replay
            R.playing, R.rate = true, 1
            while R.u < {u} do f(WarpathReplay, 1 / 30) end""")
        self.w.advance(1)

    def test_a_kill_is_the_axe_at_the_volume_set(self):
        self.w.run("ns.cfg.replay.vol = 50")
        start(self.w, NIGHT)
        ready(self.w)
        self.w.H.kits = None
        self.play_to(self.ev(1) + 0.1)
        self.assertEqual(kits(self.w), [(46, 0.5), (956, 0.25)])

    def test_grim_and_few_a_streak_thunders_a_death_tolls(self):
        start(self.w, NIGHT)
        ready(self.w)
        self.w.H.kits = None
        self.play_to(self.ev(4) + 0.1)
        got = sorted(k for k, _ in kits(self.w))
        self.assertEqual(got, sorted([46, 956, 46, 956, 46, 956, 3090, 956, 6595]))

    def test_silence_when_jumping_or_turned_off(self):
        start(self.w, NIGHT)
        ready(self.w)
        self.w.H.kits = None
        self.w.run(f"ns.Replay.Seek({self.ev(4) + 0.3}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 1 / 30)")
        self.w.advance(1)
        self.assertEqual(kits(self.w), [], "a jump past fights is silent")
        self.w.run("ns.Replay.Seek(0) ns.cfg.replay.vol = 0")
        self.play_to(self.ev(1) + 0.1)
        self.assertEqual(kits(self.w), [], "volume 0")
        self.w.run("ns.Replay.Seek(0) ns.cfg.replay.vol = 60 ns.cfg.sound = false")
        self.play_to(self.ev(1) + 0.1)
        self.assertEqual(kits(self.w), [], "Warpath's sound off")

    def test_the_zeppelin_sounds_its_horn(self):
        start(self.w, ROAD)
        ready(self.w)
        self.w.H.kits = None
        u0 = float(self.w.eval("(function() for _, h in ipairs(ns.Replay.S.hops) do if h.kind == 'zeppelin' then return h.u0 end end end)()"))
        self.play_to(u0 + 0.1)
        self.assertIn(362252, [k for k, _ in kits(self.w)])


def campaign(w, start_t, strokes, kills=()):
    """A closed campaign with its own path; strokes: (map, [(x, y, seconds from start)])."""
    parts = []
    for z, pts in strokes:
        flat = ",".join(f"{x},{y}" for x, y, _ in pts)
        ts = ",".join(str(t - pts[0][2]) for _, _, t in pts)
        parts.append(f"c.path[#c.path + 1] = ns.Path.Pack({{ {flat}, t = {start_t + pts[0][2]}, e = {start_t + pts[-1][2]}, "
                     f"ts = {{ {ts} }} }}, {z}, c.start)")
    kl = ",".join(f"{{ t = {start_t + t}, z = {z}, x = {x}, y = {y}, n = '{n}' }}" for t, z, x, y, n in kills)
    w.run(f"""local c = {{ start = {start_t}, stop = {start_t + 4000}, kl = {{ {kl} }}, dl = {{}}, path = {{ v = ns.Path.VERSION }} }}
        {chr(10).join(parts)}
        table.insert(ns.db.campaigns, 1, c)""")


class Button(Base):
    def setUp(self):
        super().setUp()
        now = int(self.w.H.now)
        walk = [(0.2 + i * 0.01, 0.5, i * 20) for i in range(30)]
        campaign(self.w, now - 90000, [(DUSKWOOD, walk)], [(300, DUSKWOOD, 0.3, 0.5, "Thrall")])
        campaign(self.w, now - 50000, [(DUSKWOOD, walk), (STV, walk)])

    def shown_on(self, mapid):
        self.w.H.mapShown = mapid
        self.w.run("ns.Replay.RefreshButton()")
        return self.w.eval("WarpathReplayButton:IsShown()")

    def test_shown_only_where_there_is_something_to_play(self):
        self.assertTrue(self.shown_on(DUSKWOOD))
        self.assertTrue(self.shown_on(EK), "a continent: your latest campaign")
        self.assertFalse(self.shown_on(ASHENVALE), "nothing there")
        self.w.run("ns.cfg.shown = false")
        self.assertFalse(self.shown_on(DUSKWOOD), "Warpath hidden on the map")

    def test_a_zone_plays_its_latest_fight_and_stays_there(self):
        self.w.H.mapShown = DUSKWOOD
        self.w.run("WarpathReplayButton.__scripts.OnClick(WarpathReplayButton)")
        self.assertTrue(self.w.eval("ns.Replay.active"))
        self.assertEqual(self.w.eval("ns.Replay.S.stay"), DUSKWOOD)
        self.assertEqual(self.w.eval("#ns.Replay.S.ev"), 1, "the campaign with a fight there, not the newer walk")
        self.assertFalse(self.w.eval("WarpathReplayButton:IsShown()"), "hidden while it plays")

    def test_a_continent_follows_the_latest(self):
        self.w.H.mapShown = EK
        self.w.run("WarpathReplayButton.__scripts.OnClick(WarpathReplayButton)")
        self.assertIsNone(self.w.eval("ns.Replay.S.stay"))
        self.assertEqual(self.w.eval("#ns.Replay.S.ev"), 0, "the newest campaign")


class Command(Base):
    def test_it_opens_the_map_and_plays_the_latest(self):
        now = int(self.w.H.now)
        campaign(self.w, now - 50000, [(DUSKWOOD, [(0.2 + i * 0.01, 0.5, i * 20) for i in range(30)])])
        self.w.run("WorldMapFrame:Hide()")
        self.w.run("SlashCmdList.WARPATH('replay')")
        self.assertTrue(self.w.eval("WorldMapFrame:IsShown()"))
        self.assertTrue(self.w.eval("ns.Replay.active"))
        self.assertIsNone(self.w.eval("ns.Replay.S.stay"))
        self.w.run("SlashCmdList.WARPATH('replay')")
        self.assertEqual(self.w.eval("ns.Replay.phase"), "outro", "again closes it")

    def test_the_last_hours(self):
        self.w.run("SlashCmdList.WARPATH('replay 3')")
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertIn("nothing to replay in the last 3 hours", self.w.chat[-1])
        for i in range(40):
            self.w.H.player.x, self.w.H.player.y = 0.2 + i * 0.005, 0.5
            self.w.advance(5)
        self.w.run("SlashCmdList.WARPATH('replay 3')")
        self.assertTrue(self.w.eval("ns.Replay.active"))
        self.assertEqual(self.w.eval("ns.Replay.src.title"), "The last 3 hours")

    def test_nothing_to_play_or_in_combat_says_so(self):
        self.w.run("SlashCmdList.WARPATH('replay')")
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertIn("nothing to replay yet", self.w.chat[-1])
        self.w.run("WorldMapFrame:Hide() InCombatLockdown = function() return true end")
        self.w.run("SlashCmdList.WARPATH('replay')")
        self.assertIn("open your map first", self.w.chat[-1])
        self.assertFalse(self.w.eval("WorldMapFrame:IsShown()"))

    def test_the_old_replay_is_gone(self):
        self.assertIsNone(self.w.eval("ns.StartReplay"))
        self.assertIsNone(self.w.eval("ns.C.REPLAY_SECONDS"))


class Look(Base):
    def test_a_death_drains_the_colour_until_youre_back(self):
        start(self.w, NIGHT)
        ready(self.w)
        grey = f"ns.ReplayDraw.V.sheets[{DUSKWOOD}].tiles[1]:GetDesaturation()"
        self.w.run(f"ns.Replay.Seek({self.ev(4) + 0.6}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertGreater(float(self.w.eval(grey)), 0.9)
        back = float(self.w.eval("ns.ReplayPlan.When(ns.Replay.S, 1105)"))
        self.w.run(f"ns.Replay.Seek({back + 1}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertEqual(float(self.w.eval(grey)), 0)

    def test_effects_off_keeps_the_words_but_not_the_blood(self):
        self.w.run("ns.cfg.replay.fx = false")
        start(self.w, NIGHT)
        ready(self.w)
        self.w.run(f"ns.Replay.Seek({self.ev(1) + 0.2}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertEqual(self.w.eval("ns.ReplayDraw.V.blood.last"), 0)
        self.assertEqual(self.w.eval("ns.ReplayDraw.V.add.last"), 0, "no slashes or sparks")
        self.assertEqual(self.w.eval("ns.ReplayDraw.V.world.__points[1][4]"), 0, "no shake")
        said = self.w.run("""local o = {} for i = 1, ns.ReplayHud.V.words.last do o[#o + 1] = ns.ReplayHud.V.words.list[i].fs:GetText() end
            return table.concat(o, '|')""")
        self.assertIn("THRALL FALLS", said)

    def test_a_long_name_lands_inside_the_picture(self):
        # widths as a font gives them (the stub's own guess ignores the size)
        self.w.H.measure = lambda path, size, text: len(text) * size * 0.55
        name = "Bartholomews"
        src = lua_src([(DUSKWOOD, None, line(0.15, 0.5, 0.5, 0.5, 0, 1000, 120))],
                      [("kill", 600, DUSKWOOD, 0.36, 0.5, name)])
        start(self.w, src)
        ready(self.w)
        self.w.run(f"ns.Replay.Seek({self.ev(1) + 0.01}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        widest = float(self.w.eval("""(function() local m = 0 local P = ns.ReplayHud.V.words
            for i = 1, P.last do local f = P.list[i] m = math.max(m, f.fs:GetStringWidth() * f:GetScale()) end return m end)()"""))
        self.assertGreater(widest, 1002 * 0.8, "it opens big")
        self.assertLessEqual(widest, 1002 * 0.96 + 1, "but inside the picture")

if __name__ == "__main__":
    unittest.main()
