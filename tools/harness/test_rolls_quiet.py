#!/usr/bin/env python3
"""Who Rolled What doesn't open by itself while you farm, or in a dungeon alone
(HudRolls.lua, Quiet). By hand it opens at any time, and stays.

    python tools/harness/test_rolls_quiet.py
"""
import functools
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402
from test_farm import STUBS, Base as FarmBase  # noqa: E402
from test_log import save_char, save_global  # noqa: E402

ROLLS = r'''
__rolls = {}
GetLootRollItemLink = function(id) return __rolls[id] end
GetLootRollItemInfo = function(id) return 1, "Item " .. id, 1, 3 end
'''


def each(test):
    """Under every setting that opens it, on a fresh client each."""
    @functools.wraps(test)
    def run(self):
        for m in ("auto", "on"):
            with self.subTest(mode=m):
                self.boot()
                self.mode(m)
                test(self, m)
                self.assertEqual(self.modes(), m * 3, "the saved setting changed")
    return run


class Base(FarmBase):
    def boot(self):
        super().boot()
        self.w.run(ROLLS)
        self.n = 0

    def reload(self, away=0, known=0):
        """Out and back in, through the saved files. known: how many seconds
        after the world comes up the client knows of your group."""
        now, dg, id, kind, grouped = self.H.now + away, self.H.dg, self.H.id, self.H.kind, self.H.grouped
        account, char = save_global(self.w, "rolls")[0], save_char(self.w, "rolls")
        self.w = Wow(char, account)
        self.w.lua.execute(STUBS, self.w.H)
        self.H = self.w.H
        self.H.now, self.H.dg, self.H.id, self.H.kind, self.H.grouped = now, dg, id, kind, grouped and not known
        self.w.run(ROLLS + f"ns.S.inInstance = {'true' if dg else 'false'}")
        self.w.login(settle=known)
        if known: self.group(grouped)
        self.w.advance(10)

    def fresh(self, m):
        self.boot()
        self.mode(m)

    def mode(self, m): self.w.run(f"ns.cfg.dgRolls, ns.cfg.raidRolls, ns.cfg.worldRolls = '{m}', '{m}', '{m}'")
    def modes(self): return self.w.eval("ns.cfg.dgRolls .. ns.cfg.raidRolls .. ns.cfg.worldRolls")
    def shown(self): return bool(self.w.eval("ns.HudRolls.IsShown()"))
    def click(self): self.w.run("ns.HudRolls.Toggle()")
    def close(self): self.click() if self.shown() else None
    def tick(self, s=3): self.w.advance(s)

    def group(self, on=True):
        self.H.grouped = on
        self.ev("GROUP_ROSTER_UPDATE")

    def roll(self):
        self.n += 1
        self.w.run(f"__rolls[{self.n}] = '|cff0070dd|Hitem:{9000 + self.n}::::::::60:::::|h[Item {self.n}]|h|r'")
        self.ev("START_LOOT_ROLL", self.n, 60000)
        self.tick(1)

    def recorded(self): return self.w.eval("#ns.HudRolls.Sessions()")

    def never(self, what):
        self.assertFalse(self.shown(), what)
        self.tick()
        self.assertFalse(self.shown(), what + ", a moment later")


class Farming(Base):
    @each
    def test_a_farm_from_outside(self, m):
        for grouped in (False, True):
            self.fresh(m)
            self.group(grouped)
            self.toggle()
            self.never("outside, farming")
            for _ in range(2):
                self.enter()
                self.never("a new run")
                self.fight()
                self.boss("Ukorz")
                self.leave()
                self.never("outside between runs")
                self.reset()
                self.w.advance(60)

    @each
    def test_reload_and_login(self, m):
        for away in (0, 600):
            self.fresh(m)
            self.toggle()
            self.enter()
            self.reload(away)
            self.never("inside")
            self.leave()
            self.reload(away)
            self.never("outside")

    @each
    def test_turned_on_closes_what_opened_itself(self, m):
        self.group()
        self.enter()
        self.assertTrue(self.shown())
        self.toggle()
        self.never("farming turned on")

    @each
    def test_turned_on_outside(self, m):
        self.roll()
        self.assertTrue(self.shown())
        self.toggle()
        self.never("farming turned on")

    @each
    def test_turned_on_with_the_war_table_hidden(self, m):
        self.w.run("ns.cfg.hudShown = false ns.S.hud:Hide() ns.UpdateHUD()")
        self.roll()
        self.assertTrue(self.shown())
        self.toggle()
        self.never("farming turned on")

    @each
    def test_turned_on_leaves_what_you_opened(self, m):
        self.enter()
        self.close()
        self.click()
        self.toggle()
        self.tick()
        self.assertTrue(self.shown())

    @each
    def test_rolls_in_a_group_farm(self, m):
        self.group()
        self.toggle()
        self.enter()
        self.roll()
        self.never("a roll")
        self.assertEqual(self.recorded(), 1)
        self.assertEqual(self.w.eval("ns.HudRolls.ActiveCount()"), 1)

    @each
    def test_by_hand_until_you_close_it(self, m):
        self.toggle()
        self.enter()
        self.click()
        self.assertTrue(self.shown())
        for _ in range(2):
            self.boss("Ukorz")
            self.leave()
            self.tick()
            self.assertTrue(self.shown(), "outside between runs")
            self.reset()
            self.w.advance(60)
            self.enter()
            self.tick()
            self.assertTrue(self.shown(), "the next run")
        self.reload()
        self.tick()
        self.assertTrue(self.shown(), "a /reload")
        self.click()
        self.never("closed by hand")
        self.leave()
        self.never("closed by hand, outside")
        self.reset()
        self.w.advance(60)
        self.enter()
        self.never("closed by hand, the next run")

    @each
    def test_another_dungeon_keeps_what_you_opened(self, m):
        self.toggle()
        self.enter()
        self.click()
        self.leave()
        self.w.advance(60)
        self.enter("Scholomance", 289)
        self.tick()
        self.assertEqual(self.farm().id, 289)
        self.assertTrue(self.shown())

    def test_its_own_menu_doesnt_close_it(self):
        self.toggle()
        self.enter()
        self.click()
        for m in ("on", "auto", "on"):
            self.w.run(f"ns.HudRolls.SetMode('party', '{m}')")
            self.assertTrue(self.shown(), m)
        self.w.run("ns.HudRolls.SetMode('party', 'off')")
        self.assertFalse(self.shown())

    @each
    def test_stopping_doesnt_open_it(self, m):
        for inside in (True, False):
            self.fresh(m)
            self.group()
            self.toggle()
            self.enter()
            self.roll()                     # still going when the farm ends
            self.w.advance(90)
            if not inside: self.leave()
            self.toggle()
            self.assertIsNone(self.farm())
            self.never("farming stopped")
            self.roll()
            self.assertTrue(self.shown(), "the next roll")

    @each
    def test_after_the_farm_a_new_run_opens_it(self, m):
        self.group()
        self.toggle()
        self.run_zf()
        self.toggle()
        self.never("stopped")
        self.enter()
        self.assertTrue(self.shown())

    @each
    def test_a_farm_that_ends_by_itself(self, m):
        self.group()
        self.toggle()
        self.enter()
        self.w.advance(31 * 60)
        self.assertIsNone(self.farm())
        self.never("ended by itself")
        self.roll()
        self.assertTrue(self.shown())

    @each
    def test_a_raid_is_no_farm(self, m):
        self.group()
        self.toggle()
        self.enter("Molten Core", 409, "raid")
        self.assertTrue(self.shown())


class Alone(Base):
    @each
    def test_every_way_in(self, m):
        self.enter()
        self.never("a new run")
        self.boss("Theka the Martyr")
        self.leave()
        self.close()
        self.enter()
        self.never("back into the same run")
        self.reload()
        self.never("a /reload")
        self.reload(300)
        self.never("a login")

    @each
    def test_open_outside_isnt_taken_in(self, m):
        self.roll()
        self.assertTrue(self.shown())
        self.enter()
        self.never("inside")

    @each
    def test_by_hand(self, m):
        self.enter()
        self.click()
        self.assertTrue(self.shown())
        self.run_zf()
        self.enter()
        self.tick()
        self.assertTrue(self.shown(), "the next run")
        self.click()
        self.never("closed")

    @each
    def test_someone_joins(self, m):
        self.enter()
        self.w.advance(60)
        self.group()
        self.never("they joined")
        self.roll()
        self.assertTrue(self.shown(), "a roll")

    @each
    def test_someone_joins_then_a_new_run(self, m):
        self.run_zf()
        self.group()
        self.enter()
        self.assertTrue(self.shown())

    @each
    def test_the_group_leaves_you(self, m):
        """The rolls of the run you just had stay up to read."""
        self.group()
        self.enter()
        self.roll()
        self.w.advance(60)
        self.group(False)
        self.tick()
        self.assertTrue(self.shown())
        self.boss("Ukorz")
        self.leave()
        self.close()
        self.reset()
        self.w.advance(60)
        self.enter()
        self.never("alone now")

    @each
    def test_the_group_is_known_a_moment_after_login(self, m):
        self.group()
        self.enter()
        self.reload(60, known=2)
        self.assertTrue(self.shown())

    @each
    def test_the_overlay_turned_off(self, m):
        """Without it nothing asks the window every second."""
        self.w.run("ns.cfg.dgHud = false")
        self.H.dg = "Zul'Farrak"
        self.w.run("ns.S.inInstance = true")
        self.ev("PLAYER_ENTERING_WORLD")
        self.w.advance(60)
        self.group()
        self.ev("PLAYER_UNGHOST")
        self.never("they joined")
        self.roll()
        self.assertTrue(self.shown())


class Grouped(Base):
    @each
    def test_as_before(self, m):
        self.group()
        self.enter()
        self.assertTrue(self.shown(), "a new run")
        self.reload()
        self.assertTrue(self.shown(), "a /reload")
        self.click()
        self.never("closed by hand")
        self.roll()
        self.assertEqual(self.shown(), m == "auto", "a roll after closing")

    def test_off_stays_off(self):
        self.boot()
        self.mode("off")
        self.group()
        self.enter()
        self.roll()
        self.never("off")

    @each
    def test_the_open_world_alone(self, m):
        self.roll()
        self.assertTrue(self.shown())


if __name__ == "__main__":
    unittest.main()
