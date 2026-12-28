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

BARRENS = 1413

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


# A zeppelin from Tirisfal to Grom'gol, a walk to Booty Bay, then the boat to Ratchet.
SHIPS = lua_src(
    [(TIRISFAL, None, line(0.62, 0.65, 0.78, 0.668, 5000, 5120)),
     (STV, None, line(0.146, 0.271, 0.322, 0.284, 5123, 5300) + line(0.30, 0.35, 0.259, 0.73, 5310, 6000)[1:]),
     (BARRENS, None, line(0.637, 0.386, 0.6, 0.3, 6020, 6200))],
    [])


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

    SAVE = "ns.ReplayHud.V.save"

    def to_the_end_of(self, c):
        """Play a campaign's own replay to its end card. c: Lua for the campaign."""
        self.w.H.mapShown = EK
        self.w.run(f"""local src, c = {ROAD}, {c}
            ns.Replay.Play({{ src = src, S = ns.ReplayPlan.Build(src), c = c }})""")
        ready(self.w)
        self.w.run("ns.Replay.Seek(ns.Replay.S.len) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")

    def saving(self):
        return bool(self.w.eval(f"{self.SAVE} ~= nil and {self.SAVE}:IsShown()"))

    def test_the_end_card_saves_your_campaign_to_your_favorites(self):
        ev = self.w.eval
        self.w.run("ns.db.campaigns = { { id = 1, start = 10, stop = 20, kills = 1, zones = {} } } ns.Campaign.Save()")
        self.to_the_end_of("ns.Campaign.List()[1]")
        self.assertTrue(self.saving())
        # it waits while the mouse is on the button, then closes as before
        self.w.run(f"{self.SAVE}:GetScript('OnEnter')({self.SAVE})")
        tick(self.w, 15)
        self.assertTrue(ev("ns.Replay.active"), "the end card stays under the mouse")
        self.w.run(f"{self.SAVE}:GetScript('OnClick')({self.SAVE})")
        tick(self.w, 0.5)
        self.assertTrue(ev("ns.Replay.camp.fav ~= nil"))
        self.assertEqual(ev("#ns.Campaign.Favorites()"), 1)
        self.assertFalse(self.saving(), "the button gives way to words")
        self.assertTrue(ev("ns.Replay.active"), "a click on it doesn't play the replay again or close it")
        tick(self.w, 10)
        self.assertFalse(ev("ns.Replay.active"), "and it still ends by itself")
        # one of them already: no button
        self.to_the_end_of("ns.Campaign.Favorites()[1]")
        self.assertFalse(self.saving())
        self.assertIsNone(self.w.H.errors)

    def test_only_your_own_campaign_can_be_saved_and_only_at_the_end(self):
        self.to_the_end_of("{ start = 1, stop = 2, zones = {} }")       # a friend's
        self.assertFalse(self.saving())
        self.to_the_end_of("nil")                                       # the last hours
        self.assertFalse(self.saving())
        self.to_the_end_of("ns.db.campaign")
        self.assertTrue(self.saving())
        self.w.run("ns.Replay.Seek(0) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertFalse(self.saving(), "not while it plays")
        self.w.run("ns.Replay.Seek(ns.Replay.S.len) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0) ns.Replay.Stop()")
        self.assertFalse(self.saving())

    def test_a_kill_and_a_named_death_with_class_colours_play_through(self):
        # test13 next build: ClassHex kept only GameColor's first value, so the
        # first kill a replay showed (and a death to a named foe) raised a Lua error
        src = lua_src([(DUSKWOOD, None, line(0.15, 0.5, 0.5, 0.5, 0, 1000, 120))],
                      [("kill", 600, DUSKWOOD, 0.36, 0.5, "Aldren"), ("death", 900, DUSKWOOD, 0.45, 0.5, "Thrall")])
        src = src.replace("n = 'Aldren',", "n = 'Aldren', c = 'WARLOCK',").replace("n = 'Thrall',", "n = 'Thrall', c = 'SHAMAN',")
        self.assertIn("c = 'WARLOCK'", src)
        start(self.w, src)
        ready(self.w)
        for i in (1, 2):
            self.w.run(f"ns.Replay.Seek({self.ev(i) + 0.01}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
            tick(self.w, 1)
        self.assertTrue(self.w.eval("ns.Replay.active"), "still playing after both moments")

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
        self.assertAlmostEqual(float(self.w.eval("ns.Replay.u")), self.ev(1) - 2.4, places=3)
        self.w.run("ns.Replay.Jump(1)")
        self.assertAlmostEqual(float(self.w.eval("ns.Replay.u")), self.ev(2) - 2.4, places=3)
        self.w.run("ns.Replay.Jump(-1)")
        self.assertAlmostEqual(float(self.w.eval("ns.Replay.u")), self.ev(1) - 2.4, places=3)

    def test_spoiler_free_timeline_reveals_ticks_only_when_passed(self):
        start(self.w, NIGHT)
        ready(self.w)
        self.w.run("ns.Replay.Seek(0) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertEqual(self.w.eval("ns.Replay.bar.evTicks[1].revealed"), False)
        self.w.run(f"ns.Replay.Seek({self.ev(1) + 0.1}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.assertEqual(self.w.eval("ns.Replay.bar.evTicks[1].revealed"), True)
        self.assertEqual(self.w.eval("ns.Replay.bar.evTicks[2].revealed"), False)

    def test_unified_pve_comedic_banner_and_on_map_crit_pops(self):
        self.w.run("""
            local src = { title = 'Test', day = '20 December', trips = {}, deeds = {}, inside = {},
                strokes = { { z = 1434, p = { { 0.30, 0.30, 0 }, { 0.40, 0.35, 300 }, { 0.50, 0.40, 600 } } } },
                events = {
                    { kind = 'fall', how = 'beast', cause = "Mosh'Ogg Brute", clv = 36, pl = 'Mizjah Ruins', z = 1434, x = 0.35, y = 0.32, t = 150 },
                    { kind = 'kill', n = 'Duecemix', key = 'Duecemix-X', c = 'HUNTER', lv = 39, my = 36, mk = 2, tag = 'grudge', z = 1434, x = 0.45, y = 0.37, t = 450 },
                } }
            ns.Replay.Play({ src = src, S = ns.ReplayPlan.Build(src) })
        """)
        ready(self.w)
        self.w.run("ns.Replay.Seek(ns.Replay.S.ev[1].u + 0.35) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        words1 = self.w.run("local o = {} for i = 1, ns.ReplayHud.V.words.last do o[#o + 1] = ns.ReplayHud.V.words.list[i].fs:GetText() or '' end return table.concat(o, '|')")
        self.assertIn("OUTSMARTED BY AN OGRE", words1)
        self.assertIn("NOT A PLAYER!", words1)
        self.w.run("ns.Replay.Seek(ns.Replay.S.ev[2].u + 0.35) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        words2 = self.w.run("local o = {} for i = 1, ns.ReplayHud.V.words.last do o[#o + 1] = ns.ReplayHud.V.words.list[i].fs:GetText() or '' end return table.concat(o, '|')")
        self.assertIn("DUECEMIX FALLS", words2)
        self.assertIn("DOUBLE KILL!", words2)
        self.assertIn("GRUDGE SETTLED!", words2)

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
        # Quiet pre-impact tension rumble (0.12 share * 0.5 = 0.06) precedes the first fight after quiet travel
        self.assertEqual(kits(self.w), [(3090, 0.06), (46, 0.5), (956, 0.25)])

    def test_grim_and_few_a_streak_thunders_a_death_tolls(self):
        start(self.w, NIGHT)
        ready(self.w)
        self.w.H.kits = None
        self.play_to(self.ev(4) + 0.1)
        # 1 quiet tension rumble before fight 1 (9s anti-spam gate suppresses it on rapid follow-ups)
        # + 3 kills (3rd thunders) + 1 death toll
        got = sorted(k for k, _ in kits(self.w))
        self.assertEqual(got, sorted([3090, 46, 956, 46, 956, 46, 956, 3090, 956, 6595]))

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


class Rides(Base):
    def test_each_ride_keeps_its_own_vessel_on_deck(self):
        # Joe 2026-12-19: a zeppelin trip sometimes turned into a boat. The deck
        # (boarding and landing) drew one vessel for the whole replay: a boat
        # if the night had any boat in it.
        start(self.w, SHIPS)
        ready(self.w)
        self.assertEqual(self.w.run("local o = {} for _, h in ipairs(ns.Replay.S.hops) do o[#o + 1] = h.kind or '-' end return table.concat(o, ',')"),
                         "zeppelin,boat")
        flat = self.w.run("""local f, R, V, o = WarpathReplay.__scripts.OnUpdate, ns.Replay, ns.ReplayDraw.V, {}
            local P = ns.ReplayPlan
            while R.active and R.u < R.S.len do
                f(WarpathReplay, 1 / 30)
                if V.ride:IsShown() then
                    local me = P.You(R.S, R.u)
                    local want, best = me.h and me.h.kind, 1e9
                    for _, h in ipairs(me.h and {} or R.S.hops) do
                        local d = math.min(math.abs(me.t - h.A[3]), math.abs(me.t - h.B[3]))
                        if (h.kind == 'zeppelin' or h.kind == 'boat') and d < best then want, best = h.kind, d end
                    end
                    o[#o + 1] = want .. ' ' .. tostring(V.ride.__texture):match('(%a+)$')
                end
            end
            return table.concat(o, '\\n')""")
        rows = [r.split(" ") for r in flat.split("\n") if r]
        seen = {want for want, _ in rows}
        self.assertEqual(seen, {"zeppelin", "boat"}, "both rides and their decks were drawn")
        wrong = [r for r in rows if r[0] != r[1]]
        self.assertEqual(wrong, [], "a ride drawn as the other vessel")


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


class Speed(unittest.TestCase):
    """2x is the ordinary speed from 3.10.5 on, set for everyone once (Joe, 2026-12-22)."""

    def speed(self, replay):
        w = Wow()
        w.run('WarpathGlobal = { installed = "3.9.0", seenVersion = "3.9.0", cfg = { replay = %s } }' % replay)
        w.login()
        return w.eval("ns.cfg.replay.speed"), w.eval("ns.cfg.replay.vol")

    def test_everyone_starts_at_2x_once_and_a_later_choice_stays(self):
        self.assertEqual(self.speed("nil"), (2, 60))
        self.assertEqual(self.speed("{ speed = 1, vol = 25 }"), (2, 25), "their volume isn't touched")
        self.assertEqual(self.speed("{ speed = 0.5, set2x = true, vol = 25 }"), (0.5, 25))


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

    def test_always_there_greyed_where_there_is_nothing_to_play(self):
        """3.9.0 (Joe, 2026-12-16): "perma on by default"."""
        for mapid, can in ((DUSKWOOD, True), (EK, True), (ASHENVALE, False)):
            with self.subTest(map=mapid):
                self.assertTrue(self.shown_on(mapid))
                self.assertEqual(self.w.eval("WarpathReplayButton.can"), can)
                self.assertEqual(bool(self.w.eval("WarpathReplayButton.icon.__desat")), not can)
        self.w.run("ns.cfg.shown = false")
        self.assertTrue(self.shown_on(DUSKWOOD), "stays when Warpath's marks are hidden")
        self.w.H.mapShown = ASHENVALE
        self.w.run("WarpathReplayButton.__scripts.OnClick(WarpathReplayButton)")
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertIn("nothing to replay on this map", self.w.chat[-1])

    def test_a_layer_in_the_swords_menu_hides_it(self):
        self.assertTrue(self.w.eval("ns.cfg.layers.replay"), "on for a new install")
        self.w.run("""for _, it in ipairs(ns.LayerItems()) do
            if it.key == 'replay' then __H.item = it.text it.func() end end""")
        self.assertEqual(self.w.eval("__H.item"), "Replay button")
        self.assertFalse(self.w.eval("ns.cfg.layers.replay"))
        self.assertFalse(self.shown_on(DUSKWOOD))
        self.w.run("SlashCmdList.WARPATH('layer replay on')")
        self.assertTrue(self.shown_on(DUSKWOOD))


    def test_a_zone_plays_its_latest_campaign_there_and_stays_there(self):
        """3.10.1 (players, Joe 2026-12-19): replays reached further back than they should.
        A zone you only rode through tonight played an older campaign's fight there."""
        self.w.H.mapShown = DUSKWOOD
        self.w.run("WarpathReplayButton.__scripts.OnClick(WarpathReplayButton)")
        self.assertTrue(self.w.eval("ns.Replay.active"))
        self.assertEqual(self.w.eval("ns.Replay.S.stay"), DUSKWOOD)
        self.assertTrue(self.w.eval("ns.Replay.src == ns.Replay.ForCampaign(ns.db.campaigns[1]).src or "
                                    "ns.Replay.src.day == ns.Replay.ForCampaign(ns.db.campaigns[1]).src.day"),
                        "the newest campaign that went there, not an older one with a fight")
        self.assertEqual(self.w.eval("#ns.Replay.S.ev"), 0)
        self.assertFalse(self.w.eval("WarpathReplayButton:IsShown()"), "hidden while it plays")

    def test_a_zone_only_an_older_campaign_went_to_plays_that_one(self):
        self.w.H.mapShown = STV
        self.w.run("WarpathReplayButton.__scripts.OnClick(WarpathReplayButton)")
        self.assertEqual(self.w.eval("ns.Replay.S.stay"), STV)

    def test_a_continent_follows_the_latest(self):
        self.w.H.mapShown = EK
        self.w.run("WarpathReplayButton.__scripts.OnClick(WarpathReplayButton)")
        self.assertIsNone(self.w.eval("ns.Replay.S.stay"))
        self.assertEqual(self.w.eval("#ns.Replay.S.ev"), 0, "the newest campaign")


class ReplayLayerUpgrade(unittest.TestCase):
    def test_an_account_from_before_gets_the_button_on(self):
        w = Wow(addon_dir=ADDON_DIR)
        w.run("""WarpathGlobal = { installed = "3.9.0-test3", seenVersion = "3.9.0-test3", cfg = { mapReset = "3.9",
            layers = { battle = false, roads = true, recent = true, runs = true, flights = true, spirits = true,
                       marks = true, guildMarks = true, sightings = true, guildSights = true } } }""")
        w.login()
        self.assertTrue(w.eval("ns.cfg.layers.replay"))
        self.assertFalse(w.eval("ns.cfg.layers.battle"), "the player's own choices are kept")


class ChronicleButton(Base):
    """Replay on every campaign's page (Joe, 2026-12-16): greyed out, with
    the reason, when there's nothing to play."""

    def setUp(self):
        super().setUp()
        now = int(self.w.H.now)
        walk = [(0.2 + i * 0.01, 0.5, i * 20) for i in range(30)]
        campaign(self.w, now - 90000, [(DUSKWOOD, walk)], [(300, DUSKWOOD, 0.3, 0.5, "Thrall")])
        # from before paths were kept: no path, ended before db.pathFrom
        self.w.run(f"""ns.db.pathFrom = {now - 80000}
            table.insert(ns.db.campaigns, {{ start = {now - 200000}, stop = {now - 196000},
                kl = {{ {{ t = {now - 199000}, z = {DUSKWOOD}, x = 0.3, y = 0.5, n = 'Jaina' }} }}, dl = {{}} }})
            ns.cfg.chronQuiet = true
            WorldMapFrame:Hide()
            ns.Chronicle.Open(false, 'campaigns')""")

    def show(self, start):
        """Turn to the campaign that started at `start`; the button's state."""
        self.w.run(f"""local v = ns.Chron.view
            for i, c in ipairs(v.list) do if c.start == {start} then v.page = i end end
            ns.Chron.Render()""")
        P = "ns.ChronCampaigns.Frames().replay"
        return self.w.eval(f"{P}:IsShown()"), self.w.eval(f"{P}:IsEnabled()"), self.w.eval(f"{P}.why")

    def test_a_campaign_with_its_way_kept_plays_from_the_book(self):
        start = int(self.w.H.now) - 90000
        shown, on, why = self.show(start)
        self.assertTrue(shown)
        self.assertTrue(on)
        self.assertIsNone(why)
        self.click()
        self.assertTrue(self.w.eval("WorldMapFrame:IsShown()"), "the map opens")
        self.assertTrue(self.w.eval("ns.Replay.active"))
        self.assertEqual(self.w.eval("#ns.Replay.S.ev"), 1, "this campaign's own kill")
        tick(self.w, 1)
        self.assertFalse(self.w.eval("ns.Chron.book:IsShown()"), "the book has gone once the plate lands")

    def click(self):
        self.w.run("ns.ChronCampaigns.Frames().replay.__scripts.OnClick(ns.ChronCampaigns.Frames().replay)")

    def lent(self):
        """Is the page's map frame lent to the screen, and its art pinned to it?"""
        return self.w.eval("""(function()
            local P = ns.ChronCampaigns.Frames()
            local f = ns.ChronCampaigns.LiftFrom and P.map
            local m = f
            local out, pinned = m:GetParent() == WarpathReplayLift, 0
            for _, r in ipairs({ m:GetChildren() }) do
                local _, rel = r:GetPoint(1)
                if rel == m then pinned = pinned + 1 end
            end
            return (out and 'lent' or 'home') .. ':' .. pinned
        end)()""")

    def test_the_page_plate_grows_into_the_map_over_the_book(self):
        # Joe 2026-12-18 (concept A): the printed plate lifts off the page into the replay
        self.show(int(self.w.H.now) - 90000)
        home = self.lent()
        self.assertEqual(home.split(":")[0], "home")
        self.click()
        self.assertTrue(self.w.eval("ns.Replay.lift ~= nil"), "the plate is lifted")
        state, pinned = self.lent().split(":")
        self.assertEqual(state, "lent")
        self.assertGreater(int(pinned), int(home.split(":")[1]), "the print moves with its frame")
        self.w.run("ns.Replay.lift.covers = true")
        tick(self.w, 0.3)
        # 3.10.6: the client can't fade a MOD print, so neither the book nor the plate ever fades
        self.assertTrue(self.w.eval("ns.Chron.book:IsShown()"), "the book lies still until the plate covers it")
        self.assertEqual(self.w.eval("ns.Chron.book:GetAlpha()"), 1)
        self.assertEqual(self.w.eval("ns.Chron.book:GetScale()"), 1)
        self.assertEqual(self.w.eval("ns.ChronCampaigns.Frames().map:GetAlpha()"), 1)
        tick(self.w, 0.15)
        self.assertFalse(self.w.eval("ns.Chron.book:IsShown()"), "and goes under it")
        self.assertTrue(self.w.eval("ns.Replay.sepia:IsShown()"), "the map comes in sepia")
        tick(self.w, float(self.w.eval("ns.Replay.LIFT.len")))
        self.assertTrue(self.w.eval("ns.Replay.lift == nil"), "landed in time")
        self.assertEqual(self.lent(), home, "the page has its map frame back, pinned to the page again")
        self.assertEqual(self.w.eval("WarpathReplay:GetAlpha()"), 1)
        self.assertFalse(self.w.eval("ns.Replay.sepia:IsShown()"))

    # Another addon's map laid over the map window, by the Dungeon Journal's rules: 20 above
    # whatever it finds there but within 9300 to 9600, in its layer, its marks 65 more.
    OVERLAY = """OVER = CreateFrame('Frame', nil, WorldMapFrame) OVER:SetAllPoints(WorldMapFrame.ScrollContainer)
        MARK = CreateFrame('Frame', nil, OVER)
        function RAISE()
            local top, high = 1, WorldMapFrame:GetFrameStrata()
            for _, f in ipairs({ WorldMapFrame.ScrollContainer:GetChildren() }) do
                if f:IsShown() then top = math.max(top, f:GetFrameLevel()) high = f:GetFrameStrata() end
            end
            OVER:SetFrameStrata(high) OVER:SetFrameLevel(math.max(9300, math.min(top + 20, 9600)))
            MARK:SetFrameLevel(OVER:GetFrameLevel() + 65)
        end
        RAISE()"""

    def over(self, frame="WarpathReplay"):
        self.w.run(f"""RAISE()
            assert({frame}:IsShown(), "no replay")
            assert(OVER:IsShown() and OVER:GetParent() == WorldMapFrame, "the other map was touched")
            assert({frame}:GetFrameStrata() == OVER:GetFrameStrata(), "in another layer")
            local function Top(f) local t = f:GetFrameLevel() for _, c in ipairs({{ f:GetChildren() }}) do t = math.max(t, Top(c)) end return t end
            assert({frame}:GetFrameLevel() > Top(OVER), "the other map lies over the replay")
            assert(Top({frame}) < 10000, "past the client's top: " .. Top({frame}))""")

    def test_another_addons_map_stays_under_the_replay(self):
        # Joe 2026-12-28: every replay played under the Dungeon Journal's map in a dungeon
        self.show(int(self.w.H.now) - 90000)
        self.w.run("ToggleWorldMap() " + self.OVERLAY)
        self.click()
        self.assertTrue(self.w.eval("ns.Replay.active and ns.Replay.lift == nil"), "no plate: it can't grow into a covered map")
        self.assertFalse(self.w.eval("ns.Chron.book:IsShown()"))
        self.over()
        tick(self.w, 1)
        self.over()
        self.w.H.Fire("PLAYER_REGEN_DISABLED")
        self.assertFalse(self.w.eval("ns.Replay.active or WarpathReplay:IsShown()"), "a fight ends it")
        self.assertTrue(self.w.eval("OVER:IsShown() and OVER:GetAlpha() == 1"), "and the other map is there as it was")

    def test_a_click_skips_the_lift(self):
        self.show(int(self.w.H.now) - 90000)
        home = self.lent()
        self.click()
        self.w.run("WarpathReplay.__scripts.OnMouseDown(WarpathReplay)")
        self.assertTrue(self.w.eval("ns.Replay.lift == nil"))
        self.assertEqual(self.lent(), home)
        self.assertTrue(self.w.eval("ns.Replay.playing"), "the click only skipped; it plays on")

    def test_when_it_finishes_it_goes_back_onto_the_page(self):
        start = int(self.w.H.now) - 90000
        self.show(start)
        home = self.lent()
        self.click()
        tick(self.w, 1)
        self.w.run("ns.Replay.Close()")
        self.assertEqual(self.w.eval("ns.Replay.phase"), "back")
        self.assertTrue(self.w.eval("ns.Chron.book:IsShown()"), "the book opens again under the plate")
        self.assertEqual(self.lent().split(":")[0], "lent")
        self.assertEqual(self.w.eval("ns.Chron.view.list[ns.Chron.view.page].start"), start, "on the same campaign")
        tick(self.w, 1)
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertFalse(self.w.eval("WorldMapFrame:IsShown()"), "the map window goes")
        self.assertTrue(self.w.eval("ns.Chron.book:IsShown()"))
        self.assertEqual(self.w.eval("ns.Chron.book:GetAlpha()"), 1)
        self.assertEqual(self.lent(), home)

    def test_combat_puts_everything_back_at_once(self):
        self.show(int(self.w.H.now) - 90000)
        home = self.lent()
        self.click()
        tick(self.w, 0.2)
        self.w.run("ns.Replay.Stop()")
        self.assertTrue(self.w.eval("ns.Replay.lift == nil"))
        self.assertEqual(self.lent(), home)
        self.assertEqual(self.w.eval("ns.Chron.book:GetAlpha()"), 1)

    def test_the_plate_is_measured_as_the_page_lays_it(self):
        # 3.10.6: its rect went over in the art's px, so it landed to the upper left of the map window
        got = self.w.eval("""(function() ns.Chron.Render()
            local P = ns.ChronCampaigns.Frames()
            local r, f = P.mapPool.plate.rect, ns.ChronCampaigns.LiftFrom().rect
            local t = P.map:CreateTexture() ns.Book.Box(t, r[1], r[2], r[3], r[4], P.map)
            local _, _, _, x, y = t:GetPoint(1)
            return math.abs(f[1] - x) + math.abs(f[2] + y) + math.abs(f[3] - f[1] - t:GetWidth()) + math.abs(f[4] - f[2] - t:GetHeight()) end)()""")
        self.assertLess(got, 0.01)

    def leave(self, how):
        """Watch from the page with a scrolled box, then leave; one frame later."""
        start = int(self.w.H.now) - 90000
        self.show(start)
        self.w.run("local P = ns.ChronCampaigns.Frames() P.sheet.scroll = 7 P.folded.x = true")
        self.click()
        tick(self.w, 1)
        self.assertFalse(self.w.eval("ns.Chron.book:IsShown()"))
        self.w.run(how)
        self.w.advance(0.1)
        tick(self.w, 1)
        return start

    def test_the_book_comes_back_as_you_left_it_however_you_leave(self):
        for how in ("ns.Replay.Close()", "WorldMapFrame:Hide()", "ToggleWorldMap()"):
            with self.subTest(how):
                start = self.leave(how)
                self.assertFalse(self.w.eval("ns.Replay.active"))
                self.assertFalse(self.w.eval("WorldMapFrame:IsShown()"))
                self.assertTrue(self.w.eval("ns.Chron.book:IsShown()"))
                self.assertEqual(self.w.eval("ns.Chron.view.list[ns.Chron.view.page].start"), start)
                self.assertTrue(self.w.eval("ns.ChronCampaigns.Frames().folded.x"), "its folds are kept")
                self.assertTrue(self.w.eval("WarpathReplay:GetParent() == WorldMapFrame.ScrollContainer"), "the replay's frame is back on the map")

    def test_a_fight_ends_the_replay_and_leaves_the_book_shut(self):
        self.leave("ns.Replay.Stop()")
        self.assertFalse(self.w.eval("ns.Chron.book:IsShown()"))
        self.w.run("WorldMapFrame:Hide()")
        self.w.advance(0.1)
        self.assertFalse(self.w.eval("ns.Chron.book:IsShown()"), "nor later, when the map is closed")

    def test_a_click_on_the_way_back_ends_it(self):
        # it used to leave the replay running for good, on top of the page
        self.show(int(self.w.H.now) - 90000)
        self.click()
        tick(self.w, 1)
        self.w.run("ns.Replay.Close()")
        tick(self.w, 0.1)
        self.w.run("WarpathReplay.__scripts.OnMouseDown(WarpathReplay)")
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertTrue(self.w.eval("ns.Chron.book:IsShown()"))

    def test_the_book_closed_on_the_way_back_ends_it(self):
        self.show(int(self.w.H.now) - 90000)
        self.click()
        tick(self.w, 1)
        self.w.run("ns.Replay.Close()")
        tick(self.w, 0.1)
        self.w.run("ns.Chronicle.Hide()")
        tick(self.w, 0.1)
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertFalse(self.w.eval("ns.Chron.book:IsShown()"))

    def test_lift_timing(self):
        L = self.w.eval("ns.Replay.LIFT")
        self.assertLessEqual(L["len"], 0.85, "art director: 0.85 s ceiling")
        o = self.w.eval("ns.Replay.LiftAt(0, {0, 0, 10, 10}, {0, 0, 100, 60})")
        self.assertEqual(o["map"], 0)
        o = self.w.eval("ns.Replay.LiftAt(ns.Replay.LIFT.len, {0, 0, 10, 10}, {0, 0, 100, 60})")
        self.assertEqual(o["sepia"], 0)
        self.assertEqual(o["map"], 1)
        self.assertEqual([o["rect"][i] for i in (1, 2, 3, 4)], [0, 0, 100, 60])

    def test_an_old_campaign_shows_it_greyed_out_and_says_why(self):
        shown, on, why = self.show(int(self.w.H.now) - 200000)
        self.assertTrue(shown, "always there")
        self.assertFalse(on)
        self.assertIn("recorded before replays existed", why)
        self.w.run("ns.Replay.PlayCampaign(ns.Chron.view.list[ns.Chron.view.page])")
        self.assertFalse(self.w.eval("ns.Replay.active"))
        self.assertIn("recorded before replays existed", self.w.chat[-1])

    def test_a_new_campaign_with_nothing_walked_says_nothing_yet(self):
        now = int(self.w.H.now)
        self.w.run(f"""table.insert(ns.db.campaigns, 1, {{ start = {now - 40000}, stop = {now - 39000},
            kl = {{ {{ t = {now - 39500}, z = {DUSKWOOD}, x = 0.3, y = 0.5, n = 'Ann' }} }}, dl = {{}} }})
            ns.Chronicle.Hide() ns.Chronicle.Open(false, 'campaigns')""")
        shown, on, why = self.show(now - 40000)
        self.assertTrue(shown)
        self.assertFalse(on)
        self.assertEqual(why, "No road to replay yet.")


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

ELWYNN = 1429
ART = Path(__file__).resolve().parents[2] / "Art" / "replay"

# Duskwood, then over its northern edge into Elwynn: the two maps overlap
# there (Duskwood 0.10 down is Elwynn 0.85 down, on the Eastern Kingdoms).
BORDER = lua_src(
    [(DUSKWOOD, None, line(0.5, 0.5, 0.51, 0.10, 0, 400, 60)),
     (ELWYNN, None, line(0.60, 0.847, 0.6, 0.6, 402, 700, 40))])


def shown(w):
    """The maps drawn now: {map: alpha}."""
    flat = w.run("""local o = {}
        for z, s in pairs(ns.ReplayDraw.V.sheets) do
            if s and s.shown then o[#o + 1] = z .. '=' .. s.f:GetAlpha() end
        end
        return table.concat(o, ';')""")
    return {int(z): float(a) for z, a in (x.split("=") for x in filter(None, (flat or "").split(";")))}


class Maps(Base):
    """Up close every bit of land is a zone's own art (not the continent's,
    magnified ten times), each zone melts in along its real outline, and
    nothing snaps to pixels."""

    def view(self):
        cx, cy, cw = (float(self.w.eval(f"ns.Replay.cam.{k}")) for k in "xyw")
        ch = cw * float(self.w.eval("ns.ReplayDraw.V.SH")) / 1002
        return cx - cw / 2, cy - ch / 2, cx + cw / 2, cy + ch / 2, cw

    def in_view(self, cont):
        x0, y0, x1, y1, _ = self.view()
        n = int(self.w.eval(f"#ns.ReplayDraw.ZonesOn({cont})"))
        out = set()
        for i in range(1, n + 1):
            z = int(self.w.eval(f"ns.ReplayDraw.ZonesOn({cont})[{i}].z"))
            rx, ry, rw, rh = (float(self.w.eval(f"ns.ReplayPlan.Rect({z}).{k}")) for k in "xywh")
            if rx < x1 and rx + rw > x0 and ry < y1 and ry + rh > y0:
                out.add(z)
        return out

    def test_up_close_every_zone_in_view_is_drawn_and_no_other(self):
        start(self.w, NIGHT)
        ready(self.w)
        tick(self.w, 1)
        self.assertLess(self.view()[4], 12000, "the camera is close")
        want = self.in_view(EK)
        self.assertIn(DUSKWOOD, want)
        self.assertIn(ELWYNN, want)
        self.assertGreaterEqual(len(want), 3, "Duskwood has neighbours in view")
        got = shown(self.w)
        for z in want:
            self.assertIn(z, got, f"zone {z} is in view")
            self.assertGreater(got[z], 0.95, f"zone {z} up close at full strength")
        self.assertIn(EK, got)
        self.assertLessEqual(set(got) - want, {1414, 1415}, "only the continents besides")

    def test_from_far_away_only_the_continents(self):
        start(self.w, NIGHT, opened=EK)
        tick(self.w, 1 / 30)
        self.assertGreater(self.view()[4], 21000)
        got = {z for z, a in shown(self.w).items() if a > 0.01}
        self.assertIn(EK, got)
        self.assertLessEqual(got, {1414, 1415})

    def test_walking_into_a_neighbour_it_doesnt_fade_in_again(self):
        start(self.w, BORDER)
        ready(self.w)
        change = float(self.w.eval(f"(function() for _, m in ipairs(ns.Replay.S.maps) do if m.z == {ELWYNN} then return m.u end end end)()"))
        self.w.run(f"ns.Replay.Seek({change - 1.5}) WarpathReplay.__scripts.OnUpdate(WarpathReplay, 0)")
        self.w.run("ns.Replay.playing = true")
        seen = []
        for _ in range(90):
            tick(self.w, 1 / 30)
            seen.append((float(self.w.eval("ns.Replay.u")), shown(self.w).get(ELWYNN, 0)))
        self.assertGreater(seen[-1][0], change + 0.7, "past the change and its fade")
        self.assertGreater(min(a for _, a in seen), 0.95, "Elwynn was there all along and stays")

    def test_each_zone_melts_in_along_its_own_outline(self):
        start(self.w, NIGHT)
        ready(self.w)
        tick(self.w, 1)
        mask = lambda z: str(self.w.eval(f"ns.ReplayDraw.V.sheets[{z}].tiles[1].__masks[1].__texture"))
        self.assertTrue(mask(DUSKWOOD).endswith("Art\\replay\\zone\\%d" % DUSKWOOD), mask(DUSKWOOD))
        self.assertTrue(mask(ELWYNN).endswith("zone\\%d" % ELWYNN))
        self.assertTrue(mask(EK).endswith("Art\\replay\\soft-east"), "the continents keep their soft edge")
        self.assertTrue(str(self.w.eval("ns.ReplayDraw.MaskArt(1458)")).endswith("Art\\replay\\soft"),
                        "a city has no outline of its own")

    def test_every_outline_ships_and_every_shipped_outline_is_used(self):
        listed = set()
        self.w.run("OUT = {} for z in pairs(ns.ReplayDraw.OUTLINE) do OUT[#OUT + 1] = z end")
        for i in range(1, int(self.w.eval("#OUT")) + 1):
            listed.add(int(self.w.eval(f"OUT[{i}]")))
        files = {int(f.stem) for f in (ART / "zone").glob("*.tga")}
        self.assertEqual(listed, files)
        self.assertGreater(len(files), 40)

    def test_nothing_snaps_to_pixels_and_tiles_stop_short_of_their_edge(self):
        start(self.w, NIGHT, opened=DUSKWOOD)
        tick(self.w, 1 / 30)
        rows = self.w.run(f"""local o = {{}}
            for z, s in pairs(ns.ReplayDraw.V.sheets) do
                if s then
                    for _, t in ipairs(s.tiles) do
                        local m = t.__masks and t.__masks[1]
                        o[#o + 1] = tostring(t.__snap) .. ' ' .. tostring(t.__texelBias) .. ' '
                            .. tostring(m and m.__snap) .. ' ' .. tostring(m and m.__texelBias)
                    end
                end
            end
            return table.concat(o, ';')""").split(";")
        self.assertGreater(len(rows), 20)
        for r in rows:
            snap, bias, msnap, mbias = r.split(" ")
            self.assertEqual((snap, bias), ("false", "0"), "a map tile snaps")
            self.assertIn(msnap, ("false", "nil"), "a mask snaps")
        self.assertTrue(self.w.eval(f"ns.ReplayDraw.V.sheets[{DUSKWOOD}].bare[1].__snap") is False,
                        "the seam's bare tiles too")
        tc = [float(self.w.eval(f"ns.ReplayDraw.V.sheets[{DUSKWOOD}].tiles[1].__texcoord[{i}]")) for i in range(1, 5)]
        self.assertAlmostEqual(tc[0], 0.5 / 256)
        self.assertAlmostEqual(tc[1], 255.5 / 256)
        self.assertAlmostEqual(tc[2], 0.5 / 256)
        self.assertAlmostEqual(tc[3], 255.5 / 256)

    def test_only_the_zones_in_view_are_ever_made(self):
        # opened on Duskwood, so the camera is never wide
        start(self.w, NIGHT, opened=DUSKWOOD)
        ready(self.w)
        tick(self.w, 1)
        made = self.w.run("local o = {} for z, s in pairs(ns.ReplayDraw.V.sheets) do if s then o[#o + 1] = z end end "
                          "return table.concat(o, ' ')").split()
        self.assertNotIn("1423", made, "the Eastern Plaguelands are nowhere near Duskwood")
        self.assertLessEqual(len(made), 10)

    def test_the_maps_stay_under_the_trail_however_many(self):
        # zooming in from the whole continent: a dozen zones in view at once
        start(self.w, BORDER, opened=EK)
        trail = int(self.w.eval("ns.ReplayDraw.V.plane:GetFrameLevel()"))
        most = 0
        while self.w.eval("ns.Replay.phase") == "intro":
            tick(self.w, 1 / 30)
            got = shown(self.w)
            most = max(most, len(got))
            for z in got:
                self.assertLess(int(self.w.eval(f"ns.ReplayDraw.V.sheets[{z}].f:GetFrameLevel()")), trail, f"map {z}")
        self.assertGreaterEqual(most, 8)
        tick(self.w, 1)
        cur = int(self.w.eval(f"ns.ReplayDraw.V.sheets[{DUSKWOOD}].f:GetFrameLevel()"))
        self.assertGreater(cur, int(self.w.eval(f"ns.ReplayDraw.V.sheets[{ELWYNN}].f:GetFrameLevel()")),
                           "the zone you're in on top")


class Art(unittest.TestCase):
    def test_the_flight_wings_are_blue_not_the_arrows_gold(self):
        from PIL import Image
        def body(name):
            im = Image.open(ART / f"{name}.tga").convert("RGBA")
            data = im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata()
            px = [p for p in data if p[3] > 250 and sum(p[:3]) > 200]
            return tuple(sum(p[i] for p in px) / len(px) for i in range(3))
        r, g, b = body("wings")
        self.assertGreater(b, r + 60, "wings blue like the flight trail")
        ar, ag, ab = body("arrow")
        self.assertGreater(ar, ab + 100, "the arrow stays gold")


if __name__ == "__main__":
    unittest.main()
