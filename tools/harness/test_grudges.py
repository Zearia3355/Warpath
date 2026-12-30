#!/usr/bin/env python3
"""Grudges: names match however they were typed, whoever killed you is
remembered for an hour without a word, and your own side can be marked. And
the fights and people the Friends & Foes tab lists (Fights.lua).

    python tools/harness/test_grudges.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402

UNITS = """
__H.units = {}
local function U(u) return __H.units[u] end
local old = { full = UnitFullName, class = UnitClass, player = UnitIsPlayer, group = UnitFactionGroup,
              level = UnitLevel, attack = UnitCanAttack }
UnitFullName = function(u) if U(u) then return U(u).first, U(u).last end return old.full(u) end
UnitClass = function(u) if U(u) then return U(u).class, U(u).class end return old.class(u) end
UnitIsPlayer = function(u) return U(u) ~= nil or old.player(u) end
UnitFactionGroup = function(u) if U(u) then return U(u).side, U(u).side end return old.group(u) end
UnitLevel = function(u) if U(u) then return U(u).lv or 60 end return old.level(u) end
UnitCanAttack = function(_, u) return U(u) ~= nil and U(u).foe == true end
UnitIsUnit = function(a, b) return a == b or (U(a) ~= nil and U(a).is == b) end
GetNumGroupMembers = function() return __H.groupSize or 0 end
IsInRaid = function() return false end
LOOT_ROLL_WON = "%s won: %s"
LOOT_ROLL_WON_NO_SPAM_NEED = "|HlootHistory:%d|h[Loot]|h: %s (Need - %d) Won: %s"
DUEL_WINNER_KNOCKOUT = "%1$s has defeated %2$s in a duel"
"""
ITEM = "|cffa335ee|Hitem:12345::::|h[Robe of the Archmage]|h|r"


def boot(before=""):
    w = Wow()
    w.run(UNITS + before)
    w.login()
    w.run("ns.Boxes.SLIDE_T = 0")   # 3.10.2 slides: the harness steps no frames
    w.run("function __H.die(full, class, streak) ns.Grudge.OnDeath(full, class, 1448, streak) end")
    return w


class Grudges(unittest.TestCase):
    def killer(self, w, full, field="n"):
        return w.eval(f'(ns.Grudge.Killer("{full}") or {{}}).{field}')

    def meet(self, w, first="Garroshi", last="Hellscreami"):
        w.run(f'__H.units.party1 = {{ first = "{first}", last = "{last}", class = "WARRIOR", side = __H.player.faction }}'
              " __H.groupSize = 2")
        w.fire("GROUP_ROSTER_UPDATE")

    # -- names ------------------------------------------------------------
    def test_a_typed_name_is_the_player_the_game_sees(self):
        for typed in ("Xaryu Forever-", "Xaryu Forever", "xaryu forever", "Xaryu Forever-CAMWOWUS2Realm6PvP"):
            with self.subTest(typed=typed):
                w = boot()
                w.run(f'WarpathGlobal.kos["{typed}"] = {{ added = 1, kills = 0, deaths = 0, settled = 0, log = {{}} }}')
                w.run('ns.Grudge.OnSighted("Xaryu-Forever", "Xaryu", "MAGE")')
                self.assertIsNotNone(w.eval(f'WarpathGlobal.kos["{typed}"].seen'))

    def test_typing_a_name_does_not_make_a_second_grudge(self):
        w = boot()
        w.run('SlashCmdList.WARPATH("grudge Xaryu Forever")')
        w.run('SlashCmdList.WARPATH("grudge xaryu forever")')
        self.assertEqual(w.eval("ns.Grudge.Count()"), 1)
        self.assertIsNotNone(w.eval('WarpathGlobal.kos["Xaryu-Forever"]'))

    def test_two_players_with_one_first_name_stay_apart(self):
        w = boot()
        w.run('ns.Grudge.Add("Plains-Stomper")')
        self.assertIsNone(w.eval('ns.Grudge.Get("Plains-Walker")'))

    # -- settings ---------------------------------------------------------
    def test_everyone_is_reset_to_one_death_once(self):
        w = boot('WarpathGlobal = { cfg = { grudge = { auto = "off", after = 5, again = 15 } } }')
        self.assertEqual((w.eval("ns.cfg.grudge.auto"), w.eval("ns.cfg.grudge.after")), ("offer", 1))
        self.assertEqual(w.eval("ns.cfg.grudge.again"), 1)
        w = boot('WarpathGlobal = { cfg = { sound = false, announce = false, grudge = { alert = false, map = false, '
                 'plates = false, again = 15 } } }')
        for k in ("alert", "map", "plates"):
            self.assertIs(w.eval(f"ns.cfg.grudge.{k}"), True, k)
        self.assertEqual((w.eval("ns.cfg.sound"), w.eval("ns.cfg.announce")), (False, False), "the global switches stay")
        w = boot('WarpathGlobal = { cfg = { grudge = { auto = "off", after = 5, alert = false, reset = 1 } } }')
        self.assertEqual((w.eval("ns.cfg.grudge.auto"), w.eval("ns.cfg.grudge.after")), ("off", 5),
                         "a choice made after the reset stands")
        self.assertIs(w.eval("ns.cfg.grudge.alert"), False)

    # -- who killed you ---------------------------------------------------
    def test_a_killer_is_remembered_for_an_hour_without_a_word(self):
        w = boot()
        chat = len(w.chat)
        w.run('__H.die("Radax-Luxar", "ROGUE", 5)')
        self.assertEqual(len(w.chat), chat, "nothing is asked or said")
        self.assertEqual((self.killer(w, "Radax-Luxar"), self.killer(w, "Radax-Luxar", "class")), (1, "ROGUE"))
        self.assertIsNotNone(w.eval('WarpathDB.hunt.who["Radax-Luxar"]'), "saved, so a reload keeps it")
        w.advance(3599)
        self.assertEqual(self.killer(w, "Radax-Luxar"), 1)
        w.advance(2)
        self.assertIsNone(self.killer(w, "Radax-Luxar"))
        w.run('__H.die("Radax-Luxar", "ROGUE")')
        self.assertEqual(self.killer(w, "Radax-Luxar"), 1, "a new hour starts from one")

    def test_more_blood_starts_the_hour_again(self):
        w = boot()
        w.run('__H.die("Radax-Luxar", "ROGUE")')
        w.advance(3000)
        w.run('ns.Grudge.Blood("Some-Oneelse")')
        w.advance(3000)
        self.assertEqual(self.killer(w, "Radax-Luxar"), 1, "a kill of anyone keeps the hour going")
        w.run('__H.die("Radax-Luxar", "ROGUE")')
        self.assertEqual(self.killer(w, "Radax-Luxar"), 2)

    def test_killing_them_back_pays_and_dying_again_unpays(self):
        w = boot()
        w.run('__H.die("Radax-Luxar", "ROGUE") ns.Grudge.Blood("Radax-Luxar")')
        self.assertIsNotNone(self.killer(w, "Radax-Luxar", "paid"))
        self.assertIsNone(w.eval("ns.Grudge.LastKiller()"))
        w.run('__H.die("Radax-Luxar", "ROGUE")')
        self.assertIsNone(self.killer(w, "Radax-Luxar", "paid"))
        self.assertEqual(w.eval("ns.Grudge.LastKiller().full"), "Radax-Luxar")

    def test_a_guildmates_kill_pays_for_you(self):
        w = boot()
        w.run('__H.die("Radax-Luxar", "ROGUE") __H.die("Vexalla-Shade", "WARLOCK")')
        w.run('ns.Grudge.PaidBy("Bob-Smith", "Radax Luxar") ns.Grudge.PaidBy("Bob-Smith", "Vexalla")')
        self.assertEqual(self.killer(w, "Radax-Luxar", "by"), "Bob Smith")
        self.assertEqual(self.killer(w, "Vexalla-Shade", "by"), "Bob Smith", "a first name alone, from an older Warpath")

    def test_the_slash_command_marks_the_last_killer(self):
        w = boot()
        w.run('__H.die("Radax-Luxar", "ROGUE", 5) SlashCmdList.WARPATH("grudge")')
        self.assertIn("ending a streak of 5", w.eval('ns.Grudge.Why(ns.Grudge.Get("Radax-Luxar"))'))
        self.assertIsNone(w.eval("ns.Grudge.LastKiller()"), "marked: the next one's turn")

    def test_never_remembers_nobody(self):
        w = boot()
        w.run('ns.cfg.grudge.auto = "off" __H.die("Radax-Luxar", "ROGUE")')
        self.assertIsNone(self.killer(w, "Radax-Luxar"))
        self.assertIsNone(w.eval("WarpathDB.hunt"))

    def test_old_offers_are_left_as_they_were(self):
        w = boot('WarpathGlobal = { offers = { { full = "Radax-Luxar", class = "ROGUE", t = 1, n = 1 } } }')
        w.run('__H.die("Vexalla-Shade", "WARLOCK")')
        self.assertEqual(w.eval("#WarpathGlobal.offers"), 1)

    def test_an_attacker_you_never_targeted_is_the_killer(self):
        w = boot()
        w.run("""__H.units.nameplate1 = { first = "Bobby", last = "Smooth", class = "ROGUE", foe = true }
                 __H.units.nameplate1target = { first = "T", last = "T", is = "player" }
                 ns.Foes.NoteAttacker("nameplate1") ns.OnDeath()""")
        self.assertEqual(self.killer(w, "Bobby-Smooth"), 1)

    # -- everyone on you (3.9.0: Joe died to two and was offered one) -----
    def two_on_you(self, w, plate_first="Vexalla", plate_last="Shade", plate_class="WARLOCK"):
        """You fight Radax (your target) while a second enemy's nameplate has you targeted; then you die."""
        w.run(f"""__H.units.target = {{ first = "Radax", last = "Luxar", class = "ROGUE", foe = true }}
                 ns.Foes.Track() __H.units.target = nil
                 __H.units.nameplate1 = {{ first = "{plate_first}", last = "{plate_last}", class = "{plate_class}", foe = true }}
                 __H.units.nameplate1target = {{ first = "T", last = "T", is = "player" }}
                 C_NamePlate.GetNamePlates = function() return {{ {{ namePlateUnitToken = "nameplate1" }} }} end
                 ns.OnDeath()""")

    def test_everyone_on_you_shares_the_death(self):
        w = boot()
        self.two_on_you(w)
        self.assertEqual((self.killer(w, "Radax-Luxar"), self.killer(w, "Vexalla-Shade")), (1, 1))
        self.assertEqual(w.eval('WarpathGlobal.killers["Vexalla-Shade"]'), 1, "each counts the death")
        w.run('ns.Grudge.Add("Radax-Luxar")')
        self.assertIn("with Vexalla Shade", w.eval('ns.Grudge.Why(ns.Grudge.Get("Radax-Luxar"))'))

    def test_an_enemy_fought_long_before_the_death_is_left_out(self):
        w = boot()
        w.run("""__H.units.target = { first = "Old", last = "Foe", class = "MAGE", foe = true }
                 ns.Foes.Track() __H.units.target = nil""")
        w.advance(15)
        self.two_on_you(w)
        self.assertIsNone(self.killer(w, "Old-Foe"))

    def test_at_most_four_share_one_death(self):
        w = boot()
        for i in range(6):
            w.run(f"""__H.units.target = {{ first = "Foe{i}", last = "Many", class = "MAGE", foe = true }}
                      ns.Foes.Track() __H.units.target = nil""")
            w.advance(1)
        w.run("ns.OnDeath()")
        self.assertEqual([i for i in range(6) if self.killer(w, f"Foe{i}-Many")], [2, 3, 4, 5])

    def test_a_grudge_you_hold_counts_the_death(self):
        w = boot()
        w.run('ns.Grudge.Add("Vexalla-Shade", "WARLOCK")')
        self.two_on_you(w)
        self.assertEqual(w.eval('ns.Grudge.Get("Vexalla-Shade").deaths'), 1)

    def test_auto_add_holds_everyone_on_you(self):
        w = boot()
        w.run('ns.cfg.grudge.auto = "add"')
        self.two_on_you(w)
        self.assertEqual(w.eval("ns.Grudge.Count()"), 2)

    # -- your own side ----------------------------------------------------
    def test_the_loot_they_won_is_the_reason(self):
        for line in (f"Garroshi Hellscreami won: {ITEM}",
                     f"|HlootHistory:3|h[Loot]|h: Garroshi Hellscreami (Need - 88) Won: {ITEM}"):
            with self.subTest(line=line):
                w = boot()
                self.meet(w)
                w.fire("CHAT_MSG_LOOT", line)
                w.run('SlashCmdList.WARPATH("grudge Garroshi Hellscreami")')
                r = 'ns.Grudge.Get("Garroshi-Hellscreami")'
                self.assertEqual(w.eval(r + ".side"), w.H.player.faction)
                self.assertEqual(w.eval(r + ".class"), "WARRIOR")
                self.assertIn("Won [Robe of the Archmage]", w.eval(f"ns.Grudge.Why({r})"))

    def test_a_grudges_side_holds_for_a_character_of_the_other_faction(self):
        w = boot()
        w.H.player.faction = "Horde"
        w.run('ns.faction = ns.C.FACTION.Horde')
        w.run('ns.Grudge.Add("Some-One") ns.Grudge.OnSighted("Some-One", "Some", "MAGE")')
        r = 'ns.Grudge.Get("Some-One")'
        self.assertEqual((w.eval(f"ns.Grudge.Side({r})"), w.eval(f"ns.Grudge.Own({r})")), ("Alliance", False))
        w.H.player.faction = "Alliance"
        w.run('ns.faction = ns.C.FACTION.Alliance')
        self.assertEqual((w.eval(f"ns.Grudge.Side({r})"), w.eval(f"ns.Grudge.Own({r})")), ("Alliance", True))

    def test_a_lost_duel_is_the_reason(self):
        w = boot()
        w.fire("CHAT_MSG_SYSTEM", "Bob Smith has defeated " + w.eval("ns.myName") + " in a duel")
        w.run('ns.Grudge.Add("Bob Smith")')
        self.assertEqual(w.eval('ns.Grudge.Why(ns.Grudge.Get("Bob-Smith"))'), "Beat you in a duel.")

    def test_your_note_is_said_instead_and_clearing_it_brings_the_reason_back(self):
        w = boot()
        self.meet(w)
        w.run('ns.Grudge.Add("Garroshi-Hellscreami")')
        auto = w.eval('ns.Grudge.Told(ns.Grudge.Get("Garroshi-Hellscreami"))')
        self.assertIn("Was in your group", auto)
        w.run('ns.Grudge.SetNote("Garroshi-Hellscreami", "Ninja")')
        self.assertEqual(w.eval('ns.Grudge.Told(ns.Grudge.Get("Garroshi-Hellscreami"))'), "Ninja")
        w.run('ns.Grudge.SetNote("Garroshi-Hellscreami", "")')
        self.assertEqual(w.eval('ns.Grudge.Told(ns.Grudge.Get("Garroshi-Hellscreami"))'), auto)

    def test_you_are_told_once_when_they_join_your_group(self):
        w = boot()
        w.run('ns.Grudge.Add("Garroshi-Hellscreami") ns.Grudge.SetNote("Garroshi-Hellscreami", "Ninja")')
        self.meet(w)
        self.meet(w)
        told = [c for c in w.chat if "is in your group" in c]
        self.assertEqual(len(told), 1, told)
        self.assertIn("Ninja", told[0])

    # -- seeing your own side ------------------------------------------------
    def friend(self, again=1):
        """A grudge on your own side, with every banner and sound counted. 3.10.2: the
        banner is the centre band (Overlay.lua), no longer the raid-warning frame."""
        w = boot("""__H.notes, __H.sounds = {}, 0
            RaidWarningFrame = RaidWarningFrame or {}
            RaidNotice_AddMessage = function(_, text) __H.raidWarnings = (__H.raidWarnings or 0) + 1 end
            PlaySound = function() __H.sounds = __H.sounds + 1 end""")
        w.run("""local show = ns.Overlay.Show
            ns.Overlay.Show = function(o) __H.notes[#__H.notes + 1] = (o.title or "") .. ": " .. (o.sub or "") return show(o) end""")
        w.run(f"""ns.cfg.grudge.again = {again}
            ns.Grudge.Add("Garroshi-Hellscreami") __H.notes, __H.sounds = {{}}, 0
            function __H.friend() return {{ first = "Garroshi", last = "Hellscreami", class = "WARRIOR",
                side = __H.player.faction }} end""")
        return w

    def told(self, w):
        return w.eval("#__H.notes"), w.eval("__H.sounds")

    def look(self, w, unit="mouseover", event="UPDATE_MOUSEOVER_UNIT"):
        w.run(f"__H.units.{unit} = __H.friend()")
        w.fire(event, unit)
        w.run(f"__H.units.{unit} = nil")

    def test_your_own_side_gets_the_banner_and_sound_every_way_they_are_seen(self):
        for unit, event in (("target", "PLAYER_TARGET_CHANGED"), ("mouseover", "UPDATE_MOUSEOVER_UNIT"),
                            ("nameplate1", "NAME_PLATE_UNIT_ADDED")):
            with self.subTest(unit=unit):
                w = self.friend()
                self.look(w, unit, event)
                self.assertEqual(self.told(w), (1, 1))
                self.assertIn("GRUDGE SIGHTED: Garroshi Hellscreami", w.eval("__H.notes[1]"))
                self.assertIn("your own side", w.eval("__H.notes[1]"))
                self.assertIsNone(w.eval("__H.raidWarnings"), "the raid-warning banner is retired")
                self.assertEqual(w.eval("#ns.Grudge.Live()"), 0, "no map crest")
                r = 'ns.Grudge.Get("Garroshi-Hellscreami")'
                self.assertTrue(w.eval(f"ns.Grudge.Own({r})"))
                self.assertIsNotNone(w.eval(r + ".seen"))

    def test_warnings_off_means_off(self):
        w = self.friend()
        w.run("ns.cfg.grudge.alert = false")
        self.look(w)
        self.assertEqual(self.told(w), (0, 0))

    def test_standing_by_one_warns_once(self):
        w = self.friend()
        w.run("__H.units.nameplate1 = __H.friend() "
              "C_NamePlate.GetNamePlates = function() return { { namePlateUnitToken = 'nameplate1' } } end")
        w.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
        w.advance(1800)
        self.look(w)
        self.assertEqual(self.told(w), (1, 1))

    def test_at_the_bank_with_no_nameplates_warns_once(self):
        w = self.friend()
        for _ in range(8):
            self.look(w)
            w.advance(120)
        self.assertEqual(self.told(w), (1, 1))

    def test_meeting_them_again_elsewhere_warns_again(self):
        w = self.friend()
        self.look(w)
        w.H.player.x = w.H.player.x + 0.1
        w.advance(30)
        self.look(w)
        self.assertEqual(self.told(w), (1, 1), "inside Again after")
        w.H.player.x = w.H.player.x + 0.1
        w.advance(90)
        self.look(w)
        self.assertEqual(self.told(w), (2, 2))

    def test_seen_then_grouped_sounds_once_and_leaving_is_not_a_sighting(self):
        w = self.friend()
        self.look(w)
        self.meet(w)
        self.assertEqual(self.told(w), (1, 1))
        self.assertTrue(any("is in your group" in c for c in w.chat), "still said in chat")
        w.H.player.x = w.H.player.x + 0.1
        w.advance(900)
        self.look(w)
        self.assertEqual(self.told(w), (1, 1), "in the group: you know")
        w.H.player.x = w.H.player.x + 0.1
        w.advance(900)
        w.run("__H.units.party1 = nil __H.groupSize = 0")
        w.fire("GROUP_ROSTER_UPDATE")
        self.look(w)
        self.assertEqual(self.told(w), (1, 1), "just left")

    def test_a_duel_does_not_make_a_friend_an_enemy(self):
        w = self.friend()
        w.run("__H.units.target = __H.friend() __H.units.target.foe = true")
        w.fire("PLAYER_TARGET_CHANGED")
        self.assertTrue(w.eval('ns.Grudge.Own(ns.Grudge.Get("Garroshi-Hellscreami"))'))
        self.assertEqual(w.eval("#ns.Grudge.Live()"), 0)

    def test_an_enemy_still_warns(self):
        w = self.friend()
        w.run("""__H.units.target = __H.friend() __H.units.target.foe = true
            __H.units.target.side = __H.player.faction == "Horde" and "Alliance" or "Horde" """)
        w.fire("PLAYER_TARGET_CHANGED")
        self.assertEqual(self.told(w), (1, 1))
        self.assertEqual(w.eval("#ns.Grudge.Live()"), 1, "enemies keep their crest")

    def test_a_stranger_gets_no_made_up_reason(self):
        w = boot()
        w.run('ns.Grudge.Add("Some-One")')
        self.assertIsNone(w.eval('ns.Grudge.Why(ns.Grudge.Get("Some-One"))'))

    def test_the_books_box_keeps_the_space_in_a_name(self):
        w = boot()
        w.run("""ns.Chronicle.Open(false, 'grudges')
            local d = StaticPopupDialogs.WARPATH_GRUDGE_NAME
            d.OnAccept({ editBox = { GetText = function() return " Xaryu Forever " end } })""")
        self.assertIsNotNone(w.eval('WarpathGlobal.kos["Xaryu-Forever"]'))

    def test_a_typed_name_the_game_cant_place_counts_as_an_enemy(self):
        w = boot()
        w.run('SlashCmdList.WARPATH("grudge Slash Typed")')
        self.assertFalse(w.eval('ns.Grudge.Own(ns.Grudge.Get("Slash-Typed"))'))
        # a race the game read places them
        w.run('ns.Foes.info["Orc-Seen"] = { ra = "Orc" } SlashCmdList.WARPATH("grudge Orc Seen")')
        self.assertEqual(w.eval('ns.Grudge.Side(ns.Grudge.Get("Orc-Seen"))'), "Horde")


MARKS = """
-- a kill or a death on the map, at minutes before now
function __H.mark(z, min, k, full, class)
    ns.db.maps[z] = ns.db.maps[z] or { marks = {} }
    local m = { 0.5, 0.5, time() - min * 60, k == "k" and "kill" or "death" }
    if k == "k" then m.f, m.n, m.c, m.lv = full, full:match("^%w+"), class, 40
    else m.kf, m.kn, m.kc, m.pvp, m.lv = full, full and full:match("^%w+"), class, true, 40 end
    table.insert(ns.db.maps[z].marks, m)
end
"""


class Fights(unittest.TestCase):
    """What the Friends & Foes tab counts (Fights.lua)."""

    def setUp(self):
        self.w = boot()
        self.w.run(MARKS)

    def mark(self, *a):
        self.w.run("__H.mark(%s)" % ", ".join("nil" if x is None else repr(x) for x in a))

    def f(self, lua):
        return self.w.eval(f"ns.Fights.List(){lua}")

    def test_blows_within_an_hour_in_one_zone_are_one_fight(self):
        for min_, k in ((300, "k"), (250, "k"), (200, "d")):
            self.mark(1448, min_, k, "Foe-One", "MAGE")
        self.mark(1448, 100, "k", "Foe-One", "MAGE")        # 100 minutes later: another fight
        self.mark(1423, 250, "k", "Foe-Two", "MAGE")        # elsewhere: another
        self.assertEqual(self.w.eval("#ns.Fights.List()"), 3)
        self.assertEqual((self.f("[1].kills"), self.f("[1].deaths")), (1, 0), "newest first")
        got = {(self.f(f"[{i}].z"), self.f(f"[{i}].kills"), self.f(f"[{i}].deaths")) for i in (2, 3)}
        self.assertEqual(got, {(1448, 2, 1), (1423, 1, 0)})

    def test_whoever_killed_you_leads_and_a_kill_after_pays(self):
        self.mark(1448, 50, "k", "Foe-One", "MAGE")
        self.mark(1448, 40, "d", "Foe-Two", "ROGUE")
        self.mark(1448, 30, "k", "Foe-Two", "ROGUE")
        self.assertEqual(self.f("[1].foes[1].full"), "Foe-Two")
        self.assertIsNotNone(self.f("[1].foes[1].paid"))
        self.assertEqual(self.w.eval("ns.FoesList.FightWords(ns.Fights.List()[1])"),
                         "Foe Two killed you, and fell to you ten minutes later.")
        self.mark(1448, 20, "d", "Foe-Two", "ROGUE")
        self.assertIsNone(self.f("[1].foes[1].paid"), "they got you again")

    def test_a_death_with_no_name_counts_and_names_nobody(self):
        self.mark(1448, 40, "d", None, None)
        self.assertEqual((self.f("[1].deaths"), self.w.eval("#ns.Fights.List()[1].foes"), self.f("[1].unseen")), (1, 0, 1))
        self.assertEqual(self.w.eval("ns.FoesList.FightWords(ns.Fights.List()[1])"), "You never saw who killed you.")
        self.assertEqual(self.w.eval("ns.FoesList.Rows(1)[1].sub:match('nobody seen')"), "nobody seen")

    def test_a_fall_in_the_wild_is_no_fight(self):
        self.w.run("ns.db.maps[1448] = { marks = { { 0.5, 0.5, time() - 60, 'death' } } }")
        self.assertEqual(self.w.eval("#ns.Fights.List()"), 0)

    def test_the_weeks_biggest_has_the_most_blows(self):
        for m in range(5):
            self.mark(1448, 3000 + m, "k", "Foe-One", "MAGE")
        for m in range(3):
            self.mark(1448, 100 + m, "k", "Foe-One", "MAGE")
        for m in range(9):
            self.mark(1448, 20000 + m, "k", "Foe-One", "MAGE")    # two weeks ago
        self.assertEqual(self.w.eval("select(2, ns.Fights.List()).kills"), 5)


class Page(unittest.TestCase):
    """The Friends & Foes tab: its two views, measured at the widths the game draws."""

    P = "ns.ChronGrudges.Frames()"

    def setUp(self):
        import book_render as B
        self.B = B
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde")
        self.w.run(MARKS + """
            for i = 1, 4 do __H.mark(1423, 100 + i, "k", "Foe" .. i .. "-Many", "MAGE") end
            __H.mark(1423, 98, "d", "Boomshakala-Bonedaddy", "PRIEST")
            __H.mark(1424, 5000, "k", "Lonely-Wanderer", "HUNTER")
            ns.Grudge.Add("Enemy-One", "MAGE")
            ns.Grudge.Add("Friend-One", "ROGUE") ns.Grudge.Get("Friend-One").side = "Horde"
            ns.Grudge.Get("Friend-One").why = { k = "won", item = "[Robe]", choice = "Need", place = "Stratholme" }
            ns.Chronicle.Open(false, 'grudges')""")

    def view(self, i):
        self.w.run(f"ns.ChronGrudges.ShowView({i})")

    def keys(self, field="name"):
        return [self.w.eval(f"ns.Chron.view.grudges[{i}].{field}") for i in range(1, self.w.eval("#ns.Chron.view.grudges") + 1)]

    def open(self, key):
        self.w.run(f'ns.Chron.OpenGrudge("{key}")')

    def shown(self, lua):
        return self.w.eval(f"({lua}):IsShown() and true or false")

    def lines(self):
        out = []
        for i in range(1, self.w.eval(f"#{self.P}.lines") + 1):
            l = f"{self.P}.lines[{i}]"
            if self.shown(l):
                out.append("".join(self.w.eval(f"{l}.{p}:GetText()") or "" for p in ("pre", "name", "post")))
        return out

    # -- foes ------------------------------------------------------------------
    def test_fights_come_first_then_the_marked_names(self):
        self.assertEqual(self.keys("kind"), ["fight", "fight", "mark", "mark"])
        self.assertEqual(self.keys()[0], "Eastern Plaguelands")
        self.assertEqual(self.keys()[1], "Lonely Wanderer", "one enemy: the row is theirs")
        self.assertEqual(self.w.eval("(select(2, ns.FoesList.Rows(1)))"), "Two fights  \u00b7  two marked")

    def test_the_weeks_biggest_opens_with_its_scales_and_enemies(self):
        w, P = self.w, self.P
        self.assertEqual(w.eval("ns.Chron.view.pick"), 1)
        self.assertEqual([w.eval(f"{P}.plate.pans[{k}].count:GetText()") for k in (1, 2)], ["4", "1"])
        self.assertEqual(w.eval(f"{P}.plate.cap:GetText()"), "This week's biggest")
        self.assertEqual(w.eval(f"{P}.who:GetText()"), "Five of the Alliance, six minutes")
        self.assertEqual(w.eval(f"{P}.foes[1].name:GetText()"), "Boomshakala", "too long whole: the first name")
        self.assertEqual(w.eval(f"{P}.foes[1].score:GetText()"), "0\u20131")
        self.assertFalse(self.shown(f"{P}.noteRules[2]"))
        self.assertFalse(self.shown(f"{P}.forgive"))

    def test_every_enemy_stays_in_its_column(self):
        for i in range(5, 13):
            self.w.run(f'__H.mark(1423, 97, "k", "Wwwwwwwwww{chr(97 + i)}-Mmmmmmmmmm", "MAGE")')
        self.w.run("ns.Chronicle.Refresh()")
        recs = {}
        for r in self.B.measure_book(self.w, self.typ).records:
            recs.setdefault(r["obj"]["__seq"], r["box"])
        box = lambda lua: recs[self.w.eval(f"{self.P}.{lua}.__seq")]
        for i in range(1, 8):
            right = box(f"foes[{i}].score")[2]
            self.assertLess(right, 620 + 188 if i % 2 else 995, f"enemy {i}")
        self.assertEqual(self.w.eval(f"{self.P}.foesMore:GetText()"), "and six more")
        self.assertLess(box("foesMore")[3], box("enc.caps.letters[1]")[1])

    def test_one_enemys_fight_can_mark_them(self):
        w, P = self.w, self.P
        w.run("ns.ChronGrudges.Choose(2)")
        self.assertTrue(self.shown(f"{P}.markOne"))
        self.assertEqual(w.eval(f"{P}.title.letters[1]:GetText()"), "L")
        w.run(f"local b = {P}.markOne b:GetScript('OnClick')(b)")
        self.assertIsNotNone(w.eval('ns.Grudge.Get("Lonely-Wanderer")'))
        self.assertFalse(self.shown(f"{P}.markOne"))

    def test_encounters_are_the_chosen_names_own(self):
        self.open("Enemy-One")
        self.assertEqual(self.lines(), ["Marked Enemy One"])

    def test_a_grudge_taken_before_the_death_was_logged_still_shows_it(self):
        # Joe's Thunderfx Nzd: taken from an offer in test13, so his log is only the inscription
        self.w.run("""local r = ns.Grudge.Get("Enemy-One") r.why = { k = "kill", t = r.added - 60, z = 1424 }
            ns.Chron.OpenGrudge("Enemy-One")""")
        self.assertEqual(self.lines(), ["Marked Enemy One", "Fell to Enemy One"])
        self.assertEqual(self.keys("head")[-1], "Marked for killing you")

    def test_the_log_is_as_tall_as_its_rows(self):
        P = self.P
        self.w.run("ns.ChronGrudges.Choose(2)")
        self.assertLess(self.w.eval(f"{P}.log.rect[4]") + 1, self.w.eval(f"{P}.logFoot[1]") - 12, "one line: a short sheet")
        self.assertGreaterEqual(self.w.eval(f"{P}.log.rect[4] + 1 - {P}.log.rect[2]"), 80, "never under its printed frame's least")
        self.open("Enemy-One")
        self.w.run("""local r = ns.Grudge.Get("Enemy-One")
            for i = 1, 20 do r.log[#r.log + 1] = { t = r.added + i, k = "s", z = 1424 } end
            ns.Chronicle.Refresh()""")
        self.assertEqual(self.w.eval(f"{P}.log.rect[4]") + 1, self.w.eval(f"{P}.logFoot[1]"))
        self.assertTrue(self.shown(f"{P}.log.bar"), "a long log scrolls")

    def test_the_reason_shows_until_you_write_your_own(self):
        self.open("Friend-One")
        note = f"{self.P}.noteText[1]:GetText()"
        self.assertTrue(self.w.eval(note).startswith("Won [Robe] on Need"), self.w.eval(note))
        self.w.run('ns.Grudge.SetNote("Friend-One", "Ninja") ns.Chronicle.Refresh()')
        self.assertIn("Ninja", self.w.eval(note))

    def test_your_own_side_has_no_slain_tally(self):
        self.open("Friend-One")
        self.assertEqual([self.w.eval(f"{self.P}.acct[{i}].label:GetText()") for i in (1, 2)], ["Joined your group", "Last seen"])
        self.assertEqual(self.w.eval(f"{self.P}.plate.cap:GetText()"), "Your own side")

    def test_a_wrong_side_can_be_put_right(self):
        self.open("Enemy-One")
        move = f"{self.P}.move"
        self.assertTrue(self.shown(move))
        self.assertEqual(self.w.eval(f"{move}:GetText()"), "Move to Horde")
        self.w.run(f"local b = {move} b:GetScript('OnClick')(b)")
        self.assertEqual(self.w.eval('ns.Grudge.Get("Enemy-One").side'), "Horde")
        self.assertEqual(self.w.eval("ns.Chron.view.grudges[ns.Chron.view.pick].full"), "Enemy-One", "and stays chosen")

    # -- friends -----------------------------------------------------------------
    def ally(self):
        self.w.run("""__H.allies = { { st = "ok", main = "sneedlemire", at = time() - 86400, inst = {},
            chars = { sneedlemire = { n = "Sneedle Mire", k = "ROGUE", l = 57, at = time() - 9000 },
                      danikapatrik = { n = "Danika Patrik", k = "DRUID", l = 60, at = time() - 600 } } },
              { st = "ok", main = "thekaroney", at = time() - 86400, inst = {},
            chars = { thekaroney = { n = "The Karoney", k = "WARLOCK", l = 55, at = time() - 300 } } } }
            __H.on = { ["Sneedle Mire"] = "Badlands" }
            ns.Allies.List = function() return __H.allies end
            ns.Allies.Online = function(n) return __H.on[n] ~= nil end
            local zone = ns.Allies.ZoneOf
            ns.Allies.ZoneOf = function(n) return __H.on[n] or zone(n) end""")

    def sub(self, i):
        return self.w.eval(f"{self.P}.rows[{i}].sub:GetText()")

    def press(self, i):
        self.w.run(f"local b = {self.P}.switch.hit[{i}] b:GetScript('OnClick')(b)")

    def test_no_friend_yet_opens_on_foes_and_friends_says_how_to_add_one(self):
        self.assertEqual(self.w.eval("ns.ChronGrudges.View()"), 1)
        self.press(1)
        P = self.P
        self.assertEqual(self.w.eval("ns.ChronGrudges.View()"), 2)
        self.assertFalse(self.shown(f"{P}.listF"))
        self.assertEqual(self.w.eval(f"{P}.holds:GetText()"), "No friends here yet.")
        self.assertTrue(self.shown(f"{P}.add"))
        self.assertFalse(self.shown(f"{P}.inscribe"))

    def test_the_tab_opens_on_friends_each_time_and_the_medallions_switch_it(self):
        self.ally()
        P, view = self.P, "ns.ChronGrudges.View()"
        self.w.run("ns.Chronicle.Open(false, 'grudges')")
        self.assertEqual(self.w.eval(view), 2)
        self.press(2)
        self.assertEqual(self.w.eval(view), 1)
        self.assertTrue(self.shown(f"{P}.switch.big[2]"))
        self.assertFalse(self.shown(f"{P}.switch.big[1]"))
        self.w.run("ns.Chronicle.Open(false, 'grudges')")
        self.assertEqual(self.w.eval(view), 2)

    def test_only_the_medallion_not_chosen_lights(self):
        self.ally()
        self.w.run("ns.Chronicle.Open(false, 'grudges')")
        self.w.run(f"local a = {self.P}.switch.art local set = a.SetTexCoord a.SetTexCoord = function(s, u0, u1, v0, v1) __H.v = v0 return set(s, u0, u1, v0, v1) end")
        art = lambda: self.w.eval("__H.v")
        over = lambda i, how: self.w.run(f"local b = {self.P}.switch.hit[{i}] b:GetScript('{how}')(b)")
        over(1, "OnEnter")
        self.assertEqual(art(), 0, "the chosen one is still")
        over(1, "OnLeave")
        over(2, "OnEnter")
        self.assertAlmostEqual(art(), 160 / 512)
        over(2, "OnLeave")
        self.assertEqual(art(), 0)

    def test_a_friend_is_one_row_on_the_character_they_play_now(self):
        self.ally()
        self.view(2)
        self.assertEqual(self.keys(), ["Sneedle Mire", "The Karoney"])
        self.assertEqual(self.keys("head"), ["Allies", "Allies"])
        self.assertEqual([self.sub(1), self.sub(2)], ["Rogue  \u00b7  Badlands", "Warlock  \u00b7  last on 5 minutes ago"])
        self.assertEqual(self.w.eval("(select(2, ns.FoesList.Rows(2)))"), "One online  \u00b7  one away")
        self.assertIn("Also plays Danika.", self.w.eval("ns.FoesList.Page(ns.Chron.view.grudges[1]).prose"))
        self.assertIn("one other character", self.w.eval(f"{self.P}.who:GetText()"))
        for b in ("hide", "remove"):
            self.assertTrue(self.shown(f"{self.P}.{b}"), b)
        # away, the character they were on last; and the row stays theirs
        self.w.run("ns.ChronGrudges.Choose(1) __H.on = {} ns.Chronicle.Refresh()")
        self.assertEqual(self.keys(), ["The Karoney", "Danika Patrik"])
        self.assertEqual(self.w.eval("ns.Chron.view.pick"), 2)

    def test_a_hidden_ally_is_last_and_says_so(self):
        self.ally()
        self.w.run("__H.allies[1].hide = true")
        self.view(2)
        self.assertEqual(self.keys(), ["The Karoney", "Sneedle Mire"])
        self.assertEqual(self.w.eval("ns.Chron.view.grudges[2].sub"), "hidden from your pages")

    def test_a_guildmate_has_the_rosters_zone_class_and_last_time_on(self):
        self.ally()
        self.w.run("""
            local people = { { name = "Sir Boof", kills = 3, deaths = 0, rows = {} }, { name = "Plains Stomper", kills = 0, deaths = 0, rows = {}, last = time() - 86400 * 9 },
                { name = "Lethality", mine = true, kills = 9, deaths = 0, rows = {} }, { name = "Sneedle Mire", kills = 1, deaths = 0, rows = {} } }
            local week = ns.Fights.Week
            ns.Fights.Week = function(c) if c == "guild" then return { people = people, rows = {}, kills = 4, deaths = 0 } end return week(c) end
            IsInGuild = function() return true end
            GetNumGuildMembers = function() return 2 end
            GetGuildRosterInfo = function(i)
                if i == 1 then return "Sir Boof", "", 1, 41, "Warrior", "Tanaris", "", "", true, 0, "WARRIOR" end
                return "Plains Stomper", "", 1, 33, "Druid", "Durotar", "", "", false, 0, "DRUID"
            end
            GetGuildRosterLastOnline = function(i) if i == 2 then return 0, 0, 2, 5 end end
            ns.Roster.Refresh()""")
        self.view(2)
        self.assertEqual(self.keys(), ["Sneedle Mire", "The Karoney", "Sir Boof", "Plains Stomper"], "an ally is not listed twice, nor are you")
        self.assertEqual(self.keys("head")[2:], ["Guild", "Guild"])
        self.assertEqual([self.sub(3), self.sub(4)], ["Warrior  \u00b7  Tanaris", "Druid  \u00b7  last on 2 days ago"])
        self.assertEqual(self.w.eval("ns.Chron.view.grudges[4].lv"), 33)
        self.w.run("ns.ChronGrudges.Choose(3)")
        for b in ("hide", "remove"):
            self.assertFalse(self.shown(f"{self.P}.{b}"), b)

    def test_a_row_too_long_for_its_figure_drops_the_class(self):
        self.ally()
        self.w.run("__H.on['Sneedle Mire'] = 'The Hinterlands and Beyond' ns.FoesList.Rows = (function(rows) return function(v) "
                   "local r, s = rows(v) if v == 2 then r[1].note = '75 kills this week' end return r, s end end)(ns.FoesList.Rows)")
        self.view(2)
        self.assertEqual(self.sub(1), "The Hinterlands and Beyond")
        self.assertIn("\u00b7", self.sub(2))

    def test_a_long_dungeon_name_stays_clear_of_the_bar(self):
        self.ally()
        self.w.run("""local page = ns.FoesList.Page
            ns.FoesList.Page = function(it) local p = page(it) p.rows = {
                { t = time(), k = "dg", name = "The Shaper's Terrace", full = "Danikalongname Patrik", clear = true },
                { t = time() - 60, k = "dg", name = "Maraudon", full = "Danika Patrik", clear = true } } return p end""")
        self.view(2)
        P, right = self.P, self.w.eval("ns.ChronGrudges.GEOMETRY.log.x1")
        pre = lambda i: self.w.eval(f"{P}.lines[{i}].pre:GetText()")
        width = lambda i: self.w.eval(f"({P}.lines[{i}].pre:GetStringWidth() + {P}.lines[{i}].name:GetStringWidth()) * 1.2")
        self.assertLessEqual(724 + width(1), right + 1)
        self.assertIn("Shaper's Terrace", pre(1))
        self.assertEqual(pre(2), "Maraudon with ")

    def test_the_together_table_has_room_for_five_rows(self):
        self.ally()
        self.view(2)
        P = self.P
        self.assertGreaterEqual(self.w.eval(f"{P}.logFoot[1] - {P}.logFoot[2] - {P}.log.win[2]"), 5 * 23)
        L = f"{P}.logs.ally"
        self.assertTrue(self.shown(f"{L}.sum"))
        recs = {r["obj"]["__seq"]: r["box"] for r in self.B.measure_book(self.w, self.typ).records}
        box = lambda lua: recs[self.w.eval(f"{L}.{lua}.__seq")]
        self.assertAlmostEqual(box("sum")[2], 983, delta=1.2)
        self.assertLess(box("sum")[3], self.w.eval(f"{P}.log.rect[2]") - 8, "over the table")
        # all three, in words too long for the line: in figures
        self.w.run("ns.Fights.Together = function() return { runs = 12, side = 2, mugs = 14, ev = {} } end ns.Chronicle.Refresh()")
        self.assertEqual(self.w.eval(f"{L}.sum:GetText()"), "12 dungeons  \u00b7  2 kills  \u00b7  14 mugs")
        recs = {r["obj"]["__seq"]: r["box"] for r in self.B.measure_book(self.w, self.typ).records}
        self.assertGreater(box("sum")[0], max(recs[self.w.eval(f"{L}.head.caps.letters[{i}].__seq")][2] for i in range(1, self.w.eval(f"#{L}.head.caps.letters") + 1)
                                                if self.w.eval(f"{L}.head.caps.letters[{i}].__seq") in recs) + 8)

    def test_a_short_lists_card_ends_with_it(self):
        self.ally()
        self.view(1)
        self.view(2)
        s = f"{self.P}.lsheet"
        self.assertEqual(self.w.eval(f"{s}.rect[4]") + 1, 244 + 10 + 26 + 2 * 46 + 34)
        self.assertEqual(self.w.eval(f"{s}.raised.rect[4]"), self.w.eval(f"{s}.rect[4]") + 1, "the card is drawn as tall as the list")

    def test_a_request_is_answered_from_its_row(self):
        self.ally()
        self.w.run("__H.allies[1].st = 'req' ns.Allies.Accept = function(p) __H.took = p.main end")
        self.w.run("ns.Chron.OpenAllies()")
        self.assertEqual(self.w.eval("ns.ChronGrudges.View()"), 2)
        self.assertEqual(self.keys("head"), ["Wants to be your ally", "Allies"])
        self.assertEqual(self.w.eval("ns.Chron.view.pick"), 1)
        self.w.run(f"local b = {self.P}.rows[1].accept b:GetScript('OnClick')(b)")
        self.assertEqual(self.w.eval("__H.took"), "sneedlemire")

    def test_the_footer_row_does_not_overlap(self):
        self.ally()
        for i, first in ((1, "inscribe"), (2, "add")):
            self.view(i)
            for k in range(1, len(self.keys()) + 1):
                self.w.run(f"ns.ChronGrudges.Choose({k}, true)")
                recs = {r["obj"]["__seq"]: r["box"] for r in self.B.measure_book(self.w, self.typ).records}
                row = []
                for b in (first, "way", "move", "forgive", "markOne", "hide", "remove", "takeBack"):
                    seq = self.w.eval(f"{self.P}.{b}.__seq")
                    if self.shown(f"{self.P}.{b}"):
                        row.append((recs[seq][0], recs[seq][2], b))
                row.sort()
                for a, b in zip(row, row[1:]):
                    self.assertLess(a[1] + 4, b[0], (i, k, a, b))
                self.assertLessEqual(row[-1][1], 996, (i, k))


class DeathRecap(unittest.TestCase):
    """Who really killed you (3.11.1): the game's death recap, half a second
    after you fall, with the old guess for when it has no player to name."""

    def setUp(self):
        self.w = Wow().login()
        self.w.run("""C_DeathRecap = { GetRecapEvents = function() return __H.recap end }
            GetPlayerInfoByGUID = function(g)
                local t = { ["Player-1-A"] = { "Mage", "MAGE", "Gnome", "Gnome", 2, "Mana", "Mommi", 60 },
                            ["Player-1-B"] = { "Rogue", "ROGUE", "Human", "Human", 2, "Stabby", "Mcdaggr", 58 },
                            ["Player-1-C"] = { "Warrior", "WARRIOR", "Orc", "Orc", 2, "Friendly", "Duelist", 60 } }
                if t[g] then return unpack(t[g]) end
            end
            __H.recap = {}
            __T = time()""")

    def hits(self, *hits):
        """(guid, name, overkill, seconds before the death), the last hit first."""
        self.w.run("__H.recap = {" + ",".join(
            f'{{ sourceGUID = "{g}", sourceName = "{n}", overkill = {o}, amount = 100, timestamp = time() - {ago} }}'
            for g, n, o, ago in hits) + "}")

    def guess(self, full="Grim-Dawnmere", cls="WARRIOR"):
        self.w.run(f"""local f, now = ns.Foes, GetTime()
            f.last = {{ full = "{full}", short = "Grim", class = "{cls}", at = now }} f.Fought("{full}", "Grim", "{cls}")""")

    def die(self, wait=1):
        self.w.run("ns.cfg.grudge.auto = 'offer' ns.cfg.selfChat = true __H.shared = {} __H.killers = {}"
                   " local od = ns.Grudge.OnDeath ns.Grudge.OnDeath = function(f, c, m, s, o) __H.killers = { f }"
                   " for _, e in ipairs(o or {}) do __H.killers[#__H.killers + 1] = e.full end return od(f, c, m, s, o) end")
        self.w.fire("PLAYER_DEAD")
        if wait:
            self.w.advance(wait)

    def mark(self, field):
        return self.w.eval(f"""(function() for _, z in pairs(WarpathDB.maps) do for i = #(z.marks or {{}}), 1, -1 do
            local m = z.marks[i] if m[4] == 'death' then return m.{field} end end end return 'none' end)()""")

    def killers(self):
        return [self.w.eval(f"__H.killers[{i}]") for i in range(1, self.w.eval("#__H.killers") + 1)]

    def test_the_killing_blow_names_the_killer_not_the_guess(self):
        self.guess()
        self.hits(("Player-1-A", "Mana Mommi", 894, 0), ("Player-1-A", "Mana Mommi", -1, 1), ("Player-1-B", "Stabby Mcdaggr", -1, 4))
        self.die()
        self.assertEqual([self.mark(k) for k in ("kf", "kn", "kc", "ra", "lv", "pvp")],
                         ["Mana-Mommi", "Mana", "MAGE", "Gnome", 60, True])
        self.assertTrue(self.mark("ks"))
        self.assertTrue(self.w.eval("ns.Fights.List()[1].ev[1].sure"), "so its tooltip doesn't call it a guess")
        self.assertEqual(self.killers(), ["Mana-Mommi", "Stabby-Mcdaggr", "Grim-Dawnmere"], "then who else hit you, then who was on you")
        self.assertIsNone(self.w.H.errors)

    def test_a_death_is_one_mark_where_and_when_you_fell(self):
        self.hits(("Player-1-A", "Mana Mommi", 10, 0))
        t, x, y = self.w.eval("time()"), self.w.eval("ns.Q(__H.player.x)"), self.w.eval("ns.Q(__H.player.y)")
        self.die(wait=None)
        self.assertEqual(self.mark("kf"), "none", "not written down yet")
        self.w.run("__H.player.x, __H.player.y = 0.1, 0.1")         # released at once: at the graveyard
        self.w.fire("PLAYER_ALIVE")
        self.w.advance(2)
        self.assertEqual([self.w.eval(f"WarpathDB.lastDeath[{i}]") for i in (2, 3)], [x, y])
        self.assertLessEqual(abs(self.w.eval("WarpathDB.lastDeath[4]") - t), 0)
        self.assertEqual(self.w.eval("WarpathDB.deaths"), 1)

    def test_logging_out_at_once_still_keeps_the_death(self):
        self.hits(("Player-1-A", "Mana Mommi", 10, 0))
        self.die(wait=None)
        self.w.fire("PLAYER_LOGOUT")
        self.assertEqual(self.mark("kf"), "Mana-Mommi")
        self.w.advance(2)
        self.assertEqual(self.w.eval("WarpathDB.deaths"), 1, "and only once")

    def test_a_creatures_last_blow_leaves_the_last_player_to_hit_you(self):
        self.hits(("Creature-0-1", "Ice Thistle Yeti", 20, 0), ("Player-1-B", "Stabby Mcdaggr", -1, 2), ("Player-1-A", "Mana Mommi", -1, 5))
        self.die()
        self.assertEqual([self.mark("kf"), self.mark("ks")], ["Stabby-Mcdaggr", None], "a guess still")

    def test_the_guess_stands_when_the_game_names_no_player(self):
        for what, recap in (("nothing", "{}"), ("nil", "nil"), ("hidden", "'secret'"),
                            ("creatures", '{ { sourceGUID = "Creature-0-1", sourceName = "Yeti", overkill = 9 } }'),
                            ("a pet", '{ { sourceGUID = "Pet-0-1", sourceName = "Fluffy", overkill = 9 } }'),
                            ("an older death", '{ { sourceGUID = "Player-1-A", sourceName = "Mana Mommi", overkill = 9, timestamp = time() - 900 } }')):
            with self.subTest(what=what):
                self.setUp()
                self.guess()
                self.w.run(f"__H.recap = {recap}")
                self.die()
                self.assertEqual([self.mark("kf"), self.mark("kc"), self.mark("ks")], ["Grim-Dawnmere", "WARRIOR", None])
                self.assertIsNone(self.w.H.errors)

    def test_an_error_in_the_recap_loses_nothing(self):
        self.guess()
        self.w.run("C_DeathRecap.GetRecapEvents = function() error('no') end")
        self.die()
        self.assertEqual(self.mark("kf"), "Grim-Dawnmere")

    def test_a_death_to_a_creature_is_not_a_players(self):
        self.hits(("Creature-0-1", "Ice Thistle Yeti", 20, 0))
        self.die()
        self.assertEqual([self.mark("pvp"), self.mark("kf")], [None, None])

    def test_your_own_hits_and_a_duel_before_it_are_nobodys_kill(self):
        self.w.run("UnitFactionGroup = function() return 'Horde', 'Horde' end")
        me = self.w.eval("ns.myName")
        self.hits(("Creature-0-1", "Ice Thistle Yeti", 20, 0), ("Player-1-Z", me, -1, 1), ("Player-1-C", "Friendly Duelist", -1, 6))
        self.die()
        self.assertEqual([self.mark("pvp"), self.mark("kf")], [None, None])

    def test_a_kill_credited_as_you_fall_starts_the_next_streak(self):
        self.hits(("Player-1-A", "Mana Mommi", 10, 0))
        self.w.run("ns.session.streak = 4")
        self.die(wait=None)
        self.w.run("ns.session.streak = 5")
        self.w.advance(1)
        self.assertEqual(self.w.eval("ns.session.streak"), 1)


if __name__ == "__main__":
    unittest.main()
