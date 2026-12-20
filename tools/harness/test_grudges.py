#!/usr/bin/env python3
"""Grudges: names match however they were typed, an enemy is offered
from the first death, offers wait, and your own side can be on the list.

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
    def offers(self, w):
        return [w.eval(f"ns.Grudge.Offers()[{i}].full") for i in range(1, w.eval("#ns.Grudge.Offers()") + 1)]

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

    # -- offers -----------------------------------------------------------
    def test_one_death_offers_and_the_offer_waits(self):
        w = boot()
        w.run('__H.die("Radax-Luxar", "ROGUE", 5)')
        self.assertEqual(self.offers(w), ["Radax-Luxar"])
        w.advance(3600)
        self.assertEqual(self.offers(w), ["Radax-Luxar"])
        self.assertEqual(w.eval("#WarpathGlobal.offers"), 1, "saved, so a reload keeps it")
        self.assertTrue(any("Radax Luxar killed you" in c for c in w.chat), w.chat[-3:])
        w.run('SlashCmdList.WARPATH("grudge")')
        self.assertEqual(self.offers(w), [])
        self.assertIn("ending a streak of 5", w.eval('ns.Grudge.Why(ns.Grudge.Get("Radax-Luxar"))'))

    def test_letting_one_go_lasts_until_they_kill_you_again(self):
        w = boot()
        w.run('__H.die("Radax-Luxar", "ROGUE")')
        w.run('ns.Grudge.Decline("Radax-Luxar")')
        self.assertEqual(self.offers(w), [])
        w.run('__H.die("Radax-Luxar", "ROGUE")')
        self.assertEqual(self.offers(w), ["Radax-Luxar"])
        w.run('__H.die("Radax-Luxar", "ROGUE")')
        self.assertEqual(self.offers(w), ["Radax-Luxar"], "one offer per enemy")

    def test_an_attacker_you_never_targeted_is_the_killer(self):
        w = boot()
        w.run("""__H.units.nameplate1 = { first = "Bobby", last = "Smooth", class = "ROGUE", foe = true }
                 __H.units.nameplate1target = { first = "T", last = "T", is = "player" }
                 ns.Foes.NoteAttacker("nameplate1") ns.OnDeath()""")
        self.assertEqual(self.offers(w), ["Bobby-Smooth"])

    # -- everyone on you (3.9.0: Joe died to two and was offered one) -----
    def two_on_you(self, w, plate_first="Vexalla", plate_last="Shade", plate_class="WARLOCK"):
        """You fight Radax (your target) while a second enemy's nameplate has you targeted; then you die."""
        w.run(f"""__H.units.target = {{ first = "Radax", last = "Luxar", class = "ROGUE", foe = true }}
                 ns.Foes.Track() __H.units.target = nil
                 __H.units.nameplate1 = {{ first = "{plate_first}", last = "{plate_last}", class = "{plate_class}", foe = true }}
                 __H.units.nameplate1target = {{ first = "T", last = "T", is = "player" }}
                 C_NamePlate.GetNamePlates = function() return {{ {{ namePlateUnitToken = "nameplate1" }} }} end
                 ns.OnDeath()""")

    def test_everyone_on_you_is_offered_the_killer_first(self):
        w = boot()
        self.two_on_you(w)
        self.assertEqual(self.offers(w), ["Radax-Luxar", "Vexalla-Shade"])
        self.assertEqual(w.eval("ns.Grudge.Offers()[1].g"), w.eval("ns.Grudge.Offers()[2].g"), "one death")
        self.assertIsNotNone(w.eval("ns.Grudge.Offers()[1].g"))
        line = [c for c in w.chat if "Answer on the war table" in c]
        self.assertEqual(len(line), 1, "one chat line for the death")
        self.assertIn("Radax Luxar killed you", line[0])
        self.assertIn("with Vexalla Shade", line[0])
        self.assertIn("to hold grudges", line[0])
        self.assertEqual(w.eval('WarpathGlobal.killers["Vexalla-Shade"]'), 1, "each counts the death")

    def test_one_enemy_alone_is_offered_as_before(self):
        w = boot()
        w.run("""__H.units.target = { first = "Radax", last = "Luxar", class = "ROGUE", foe = true }
                 ns.Foes.Track() __H.units.target = nil ns.OnDeath()""")
        self.assertEqual(self.offers(w), ["Radax-Luxar"])
        self.assertIsNone(w.eval("ns.Grudge.Offers()[1].g"))
        self.assertIsNone(w.eval("ns.Grudge.Offers()[1].with"))

    def test_an_enemy_fought_long_before_the_death_is_left_out(self):
        w = boot()
        w.run("""__H.units.target = { first = "Old", last = "Foe", class = "MAGE", foe = true }
                 ns.Foes.Track() __H.units.target = nil""")
        w.advance(15)
        self.two_on_you(w)
        self.assertNotIn("Old-Foe", self.offers(w))

    def test_at_most_four_are_offered_for_one_death(self):
        w = boot()
        for i in range(6):
            w.run(f"""__H.units.target = {{ first = "Foe{i}", last = "Many", class = "MAGE", foe = true }}
                      ns.Foes.Track() __H.units.target = nil""")
            w.advance(1)
        w.run("ns.OnDeath()")
        self.assertEqual(len(self.offers(w)), 4)
        self.assertEqual(self.offers(w)[0], "Foe5-Many", "the one you were fighting first")

    def test_a_grudge_you_hold_counts_the_death_and_shows_as_held(self):
        w = boot()
        w.run('ns.Grudge.Add("Vexalla-Shade", "WARLOCK")')
        self.two_on_you(w)
        self.assertEqual(self.offers(w), ["Radax-Luxar"])
        self.assertEqual(w.eval('ns.Grudge.Get("Vexalla-Shade").deaths'), 1)
        box = "ns.GrudgeOffer"
        self.assertEqual(w.eval(f"{box}.title:GetText()"), "Two of them killed you")
        self.assertEqual(w.eval(f"{box}.rows[2].tag:GetText()"), "already held")
        self.assertFalse(w.eval(f"{box}.rows[2].check:IsShown() and true or false"))
        self.assertEqual(w.eval(f"{box}.hold:GetText()"), "Hold 1 grudge")

    def test_the_war_table_holds_everyone_ticked_and_lets_the_rest_go(self):
        w = boot()
        self.two_on_you(w)
        box = "ns.GrudgeOffer"
        self.assertEqual(w.eval(f"{box}.title:GetText()"), "Two of them killed you")
        self.assertEqual([w.eval(f"{box}.rows[{i}].name:GetText()") for i in (1, 2)], ["Radax Luxar", "Vexalla Shade"])
        self.assertEqual(w.eval(f"{box}.rows[1].tag:GetText()"), "60 Rogue")
        self.assertTrue(w.eval(f"{box}.rows[2].check:GetChecked()"), "everyone ticked (Joe's pick)")
        self.assertEqual(w.eval(f"{box}.hold:GetText()"), "Hold 2 grudges")
        self.assertEqual(w.eval(f"{box}.letgo:GetText()"), "Let them go")
        w.run(f"local c = {box}.rows[2].check c:SetChecked(false) c:GetScript('OnClick')(c)")
        self.assertEqual(w.eval(f"{box}.hold:GetText()"), "Hold 1 grudge")
        w.run(f'{box}.hold:GetScript("OnClick")({box}.hold)')
        self.assertIsNotNone(w.eval('ns.Grudge.Get("Radax-Luxar")'))
        self.assertIsNone(w.eval('ns.Grudge.Get("Vexalla-Shade")'))
        self.assertEqual(self.offers(w), [], "answered")
        self.assertFalse(w.eval(f"{box}:IsShown() and true or false"))
        self.assertIn("with Vexalla Shade", w.eval('ns.Grudge.Why(ns.Grudge.Get("Radax-Luxar"))'))

    def test_hold_takes_them_all_and_an_older_death_waits_its_turn(self):
        w = boot()
        w.run('__H.die("Boomshakala-Bonedaddy", "PRIEST")')
        w.advance(30)
        self.two_on_you(w)
        box = "ns.GrudgeOffer"
        self.assertIn("+1 more", w.eval(f"{box}.sub:GetText()"))
        w.run(f'{box}.hold:GetScript("OnClick")({box}.hold)')
        self.assertIsNotNone(w.eval('ns.Grudge.Get("Radax-Luxar")'))
        self.assertIsNotNone(w.eval('ns.Grudge.Get("Vexalla-Shade")'))
        self.assertEqual(w.eval(f"{box}.name:GetText()"), "Boomshakala Bonedaddy", "back to the one-name panel")
        self.assertFalse(w.eval(f"{box}.title:IsShown() and true or false"))
        self.assertEqual(w.eval(f"{box}.hold:GetText()"), "Hold a grudge")

    def test_let_them_go_answers_the_whole_death(self):
        w = boot()
        self.two_on_you(w)
        w.run('ns.GrudgeOffer.letgo:GetScript("OnClick")(ns.GrudgeOffer.letgo)')
        self.assertEqual(self.offers(w), [])
        self.assertEqual(w.eval("ns.Grudge.Count()"), 0)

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

    # -- the war table ------------------------------------------------------
    def test_the_war_table_grows_until_you_answer(self):
        w = boot()
        box = "ns.GrudgeOffer"
        shown = lambda: w.eval(f"{box}:IsShown() and true or false")
        self.assertFalse(shown())
        w.run('__H.die("Radax-Luxar", "ROGUE") __H.die("Boomshakala-Bonedaddy", "PRIEST")')
        self.assertTrue(shown())
        self.assertEqual(w.eval(f"{box}.name:GetText()"), "Boomshakala Bonedaddy")
        self.assertEqual(w.eval(f"{box}.more:GetText()"), "+1 more")
        w.run(f'{box}.letgo:GetScript("OnClick")({box}.letgo)')
        self.assertEqual(w.eval(f"{box}.name:GetText()"), "Radax Luxar", "the next one")
        self.assertIsNone(w.eval('ns.Grudge.Get("Boomshakala-Bonedaddy")'))
        w.run(f'{box}.hold:GetScript("OnClick")({box}.hold)')
        self.assertIsNotNone(w.eval('ns.Grudge.Get("Radax-Luxar")'))
        self.assertFalse(shown(), "answered")

    def test_the_offer_shows_with_the_war_table_off_but_not_in_a_battleground(self):
        w = boot()
        w.run('SlashCmdList.WARPATH("table off") __H.die("Radax-Luxar", "ROGUE")')
        self.assertTrue(w.eval("ns.GrudgeOffer:IsShown() and true or false"))
        w.run("ns.S.inInstance = true ns.GrudgeOfferRefresh()")
        self.assertFalse(w.eval("ns.GrudgeOffer:IsShown() and true or false"))

    def test_the_books_box_keeps_the_space_in_a_name(self):
        w = boot()
        w.run("""ns.Chronicle.Open(false, 'grudges')
            local d = StaticPopupDialogs.WARPATH_GRUDGE_NAME
            d.OnAccept({ editBox = { GetText = function() return " Xaryu Forever " end } })""")
        self.assertIsNotNone(w.eval('WarpathGlobal.kos["Xaryu-Forever"]'))


    def test_a_typed_name_the_game_cant_place_goes_on_the_tab_being_read(self):
        """Joe, 2026-12-17: Inscribe on your own side's tab files them there."""
        w = boot()
        accept = """local d = StaticPopupDialogs.WARPATH_GRUDGE_NAME
            d.OnAccept({ editBox = { GetText = function() return "%s" end } })"""
        w.run("ns.Chronicle.Open(false, 'grudges')" + accept % "Enemy Typed")
        self.assertFalse(w.eval('ns.Grudge.Own(ns.Grudge.Get("Enemy-Typed"))'))
        w.run("local h = ns.ChronGrudges.Frames().sides.halves[2] h:GetScript('OnClick')(h)")
        w.run(accept % "Friend Typed")
        self.assertTrue(w.eval('ns.Grudge.Own(ns.Grudge.Get("Friend-Typed"))'))
        w.run('SlashCmdList.WARPATH("grudge Slash Typed")')
        self.assertTrue(w.eval('ns.Grudge.Own(ns.Grudge.Get("Slash-Typed"))'), "slash, page open")
        w.run("ns.Chronicle.Toggle() SlashCmdList.WARPATH('grudge Closed Typed')")
        self.assertFalse(w.eval('ns.Grudge.Own(ns.Grudge.Get("Closed-Typed"))'), "book closed: enemy, as before")
        # a race the game read still wins over the tab
        w.run("ns.Chronicle.Open(false, 'grudges') local h = ns.ChronGrudges.Frames().sides.halves[1] h:GetScript('OnClick')(h)")
        w.run('ns.Foes.info["Orc-Seen"] = { ra = "Orc" } SlashCmdList.WARPATH("grudge Orc Seen")')
        self.assertEqual(w.eval('ns.Grudge.Side(ns.Grudge.Get("Orc-Seen"))'), "Horde")


class Page(unittest.TestCase):
    """The Grudges tab, measured at the widths the game draws."""

    P = "ns.ChronGrudges.Frames()"

    def setUp(self):
        import book_render as B
        self.B = B
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde")
        self.w.run("""ns.Grudge.Add("Enemy-One", "MAGE")
            ns.Grudge.Add("Friend-One", "ROGUE") ns.Grudge.Get("Friend-One").side = "Horde"
            ns.Grudge.Get("Friend-One").why = { k = "won", item = "[Robe]", choice = "Need", place = "Stratholme" }
            function __H.die(full, class) ns.Grudge.OnDeath(full, class, 1423) end
            for i = 1, 12 do __H.die("Boomshakala-Bonedaddy", "PRIEST") end
            ns.Foes.info["Boomshakala-Bonedaddy"] = { lv = 60 } __H.die("Boomshakala-Bonedaddy", "PRIEST")
            ns.Chronicle.Open(false, 'grudges')""")

    def keys(self):
        return [self.w.eval(f"ns.Chron.view.grudges[{i}].full") for i in range(1, self.w.eval("#ns.Chron.view.grudges") + 1)]

    def side(self, i):
        self.w.run(f"local h = {self.P}.sides.halves[{i}] h:GetScript('OnClick')(h)")

    def shown(self, lua):
        return self.w.eval(f"({lua}):IsShown() and true or false")

    def test_each_side_has_its_own_list_and_offers_sit_with_the_enemy(self):
        self.assertEqual(self.keys(), ["Boomshakala-Bonedaddy", "Enemy-One"])
        self.side(2)
        self.assertEqual(self.keys(), ["Friend-One"])
        self.assertIn("your own side", self.w.eval(f"{self.P}.heads[1].text:GetText()"))
        self.assertIn("Horde", self.w.eval(f"{self.P}.rows[1].crest:GetTexture()"))
        self.side(1)
        self.assertIn("Alliance", self.w.eval(f"{self.P}.rows[2].crest:GetTexture()"))

    def test_the_longest_name_and_place_clear_the_buttons(self):
        _, painter = self.B.render_book(self.w, self.typ)
        recs = {}
        for r in painter.records:
            recs.setdefault(r["obj"]["__seq"], r["box"])
        box = lambda lua: recs[self.w.eval(f"{self.P}.rows[1].{lua}.__seq")]
        hold, go = box("hold"), box("letgo")
        self.assertLess(hold[2], go[0])
        self.assertEqual(self.w.eval(f"{self.P}.rows[1].sub:GetText()"), "Eastern Plaguelands, 13 times")
        self.assertLess(box("sub")[2], hold[0], "the place runs into the button")
        for part in ("name", "level"):
            b = box(part)
            clear = b[2] < hold[0] or b[3] <= hold[1] + 1
            self.assertTrue(clear, f"{part} {b} runs into the button {hold}")

    def test_the_buttons_answer(self):
        hold = f"{self.P}.rows[1].hold"
        self.w.run(f"local b = {hold} b:GetScript('OnClick')(b)")
        self.assertIsNotNone(self.w.eval('ns.Grudge.Get("Boomshakala-Bonedaddy")'))
        self.assertFalse(self.shown(hold), "held now: no buttons")
        self.w.run('__H.die("Radax-Luxar", "ROGUE")')
        self.w.run(f"local b = {self.P}.rows[1].letgo b:GetScript('OnClick')(b)")
        self.assertNotIn("Radax-Luxar", self.keys())

    def test_an_offer_is_not_counted_or_logged_as_held(self):
        self.assertTrue(self.w.eval("ns.ChronGrudges.Summary(ns.Chron.view.grudges)").startswith("One grudge held"))
        log = "ns.ChronGrudges.FoeLog(ns.Chron.view.grudges[1])"
        self.assertEqual(self.w.eval(f"#{log}"), 1, "the offer: its death, no inscription")
        self.assertEqual(self.w.eval(f"{log}[1].k"), "d")

    def lines(self):
        out = []
        for i in range(1, self.w.eval(f"#{self.P}.lines") + 1):
            l = f"{self.P}.lines[{i}]"
            if self.shown(l):
                out.append("".join(self.w.eval(f"{l}.{p}:GetText()") or "" for p in ("pre", "name", "post")))
        return out

    def test_encounters_are_the_chosen_foes_own(self):
        # test13 G1: the log is the chosen foe's, not every grudge's inscription
        self.w.run("ns.ChronGrudges.Choose(2)")
        self.assertEqual(self.keys()[1], "Enemy-One")
        self.assertEqual(self.lines(), ["Inscribed Enemy One"])
        self.w.run("ns.ChronGrudges.Choose(1)")
        self.assertEqual(self.lines(), ["Fell to Boomshakala Bonedaddy"])

    def test_taking_an_offer_logs_the_death_that_made_it(self):
        self.w.run('ns.Grudge.Add("Boomshakala-Bonedaddy") ns.Chron.OpenGrudge("Boomshakala-Bonedaddy")')
        ks = [self.w.eval(f'ns.Grudge.Get("Boomshakala-Bonedaddy").log[{i}].k') for i in (1, 2)]
        self.assertEqual(ks, ["d", "g"])
        self.assertEqual(self.lines(), ["Inscribed Boomshakala Bonedaddy", "Fell to Boomshakala Bonedaddy"])

    def test_a_grudge_taken_before_the_death_was_logged_still_shows_it(self):
        # Joe's Thunderfx Nzd: taken from an offer in test13, so his log is only the inscription
        self.w.run("""local r = ns.Grudge.Get("Enemy-One") r.why = { k = "kill", t = r.added - 60, z = 1424 }
            ns.Chron.OpenGrudge("Enemy-One")""")
        self.assertEqual(self.lines(), ["Inscribed Enemy One", "Fell to Enemy One"])

    def test_the_encounters_sheet_is_as_tall_as_its_rows(self):
        # test13 G3: one line, a short sheet; it grows with the log, to its old foot at most
        self.w.run('ns.Chron.OpenGrudge("Enemy-One")')
        # (3.10 scales of blood: the plate moved the sheet down to y 574-654, so a short sheet is measured
        # against its own foot, not a fixed y)
        short = self.w.eval(f"{self.P}.log.rect[4]")
        self.assertLess(short + 1, self.w.eval(f"{self.P}.logFoot[1]") - 12, "one line: shorter than the full sheet")
        self.w.run("""local r = ns.Grudge.Get("Enemy-One")
            for i = 1, 20 do r.log[#r.log + 1] = { t = r.added + i, k = "s", z = 1424 } end
            ns.Chronicle.Refresh()""")
        self.assertEqual(self.w.eval(f"{self.P}.log.rect[4]") + 1, self.w.eval(f"{self.P}.logFoot[1]"))
        self.assertTrue(self.shown(f"{self.P}.log.bar"), "a long log scrolls")

    def test_the_reason_shows_until_you_write_your_own(self):
        self.side(2)
        note = f"{self.P}.noteText[1]:GetText()"
        self.assertTrue(self.w.eval(note).startswith("Won [Robe] on Need"), self.w.eval(note))
        self.w.run('ns.Grudge.SetNote("Friend-One", "Ninja") ns.Chronicle.Refresh()')
        self.assertIn("Ninja", self.w.eval(note))

    def test_your_own_side_has_no_slain_tally(self):
        self.side(2)
        labels = [self.w.eval(f"{self.P}.acct[{i}].label:GetText()") for i in range(1, 5)]
        self.assertEqual([x for x in labels if x], ["Joined your group", "Last seen"])
        self.assertFalse(self.shown(f"{self.P}.rows[1].none"))
        self.assertFalse(self.shown(f"{self.P}.legend"))

    def test_a_wrong_side_can_be_put_right(self):
        self.w.run("ns.ChronGrudges.Choose(2)")
        move = f"{self.P}.move"
        self.assertTrue(self.shown(move))
        self.assertEqual(self.w.eval(f"{move}:GetText()"), "Move to Horde")
        self.w.run(f"local b = {move} b:GetScript('OnClick')(b)")
        self.assertEqual(self.w.eval('ns.Grudge.Get("Enemy-One").side'), "Horde")
        self.assertIn("Enemy-One", self.keys(), "the page follows it across")

    def test_the_footer_row_does_not_overlap(self):
        for i in (1, 2):
            self.side(i)
            _, painter = self.B.render_book(self.w, self.typ)
            recs = {r["obj"]["__seq"]: r["box"] for r in painter.records}
            ins = recs[self.w.eval(f"{self.P}.inscribe.__seq")]
            self.assertLess(ins[2] + 4, self.w.eval(f"{self.P}.sides.halves[1].x0"))


if __name__ == "__main__":
    unittest.main()
