#!/usr/bin/env python3
"""A vendor, mailbox, bank or trade window that never says it closed (Deeds.lua, nonLootUI).

Joe, 2026-12-30: "The farming calculator isnt adding any loot". His save: two Zul'Farrak farm runs
with every boss and kill, and no coin and no items, where the Dungeon Journal counted both; the
last loot that counted was before a trip to town. Six runs since 12-16 were empty the same way.

    python tools/harness/test_loot_gate.py
"""
import functools
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_boss_loot  # noqa: E402
from test_boss_loot import BREATH, VICE, RING  # noqa: E402

OPEN = {"mail": "MAIL_SHOW", "merchant": "MERCHANT_SHOW", "bank": "BANKFRAME_OPENED", "trade": "TRADE_SHOW"}
CLOSED = {"mail": "MAIL_CLOSED", "merchant": "MERCHANT_CLOSED", "bank": "BANKFRAME_CLOSED", "trade": "TRADE_CLOSED"}
FRAME = {"mail": "MailFrame", "merchant": "MerchantFrame", "bank": "BankFrame", "trade": "TradeFrame"}
TYPE = {"mail": 17, "merchant": 5, "bank": 8}       # Enum.PlayerInteractionType, client 1.60.1
GOSSIP = 3


def each(kinds):
    def wrap(test):
        @functools.wraps(test)
        def run(self):
            for k in kinds:
                with self.subTest(window=k):
                    self.boot()
                    self.w.run("".join(f"{f} = CreateFrame('Frame') {f}:Hide() " for f in FRAME.values()))
                    test(self, k)
        return run
    return wrap


class Gate(test_boss_loot.Base):
    def window(self, k, up=True): self.w.run(f"{FRAME[k]}:SetShown({'true' if up else 'false'})")

    def visit(self, k, closed=False):
        """To the window and away. closed: the client says so."""
        self.window(k)
        self.ev(OPEN[k])
        self.paid(5000)
        self.bag(RING)
        self.window(k, False)
        if closed: self.ev(CLOSED[k])
        self.w.advance(5)

    def paid(self, copper):
        self.H.money = self.H.money + copper
        self.ev("PLAYER_MONEY")

    def door(self):
        """In, through the loading screen."""
        self.H.dg, self.H.id, self.H.kind = "Zul'Farrak", 209, "party"
        self.w.run("ns.S.inInstance = true")
        self.ev("PLAYER_ENTERING_WORLD", False, False)
        self.ev("ZONE_CHANGED_NEW_AREA")
        self.w.advance(5)

    def kill(self, coin=700, items=(VICE, BREATH)):
        """A boss, its coin and its items; what it should add."""
        self.fight()
        self.boss("Theka the Martyr")
        guid = self.corpse("Theka the Martyr")
        self.show(guid, None, *items)
        self.ev("LOOT_READY", True)
        self.ev("LOOT_OPENED", True, False)
        self.paid(coin)
        self.show(guid)
        self.ev("LOOT_CLOSED")
        self.bag(*items)
        self.w.advance(8)
        return coin + sum(self.H.price[i] for i in items)

    def world(self): return self.w.eval("(ns.db.worldSession.coin or 0) + (ns.db.worldSession.goods or 0)")
    def run_gold(self): return self.w.eval("(ns.db.run.gold or 0) + (ns.db.run.goods or 0)")

    @each(OPEN)
    def test_joes_farm(self, k):
        """Town, then the dungeon: its runs were empty."""
        self.visit(k)
        self.toggle()
        self.door()
        got = self.kill()
        self.assertEqual(self.run_gold(), got)
        self.assertEqual(self.farm().gold, got)
        self.assertEqual([x[0] for x in self.looted()], [VICE, BREATH])

    @each(OPEN)
    def test_joes_farm_with_the_corpse_hidden(self, k):
        """The client may not say what you're looting: the loading screen on the way in is enough."""
        self.visit(k)
        self.toggle()
        self.door()
        self.H.nosource = True
        got = self.kill()
        self.assertEqual((self.run_gold(), self.farm().gold), (got, got))

    @each(TYPE)
    def test_the_other_way_the_client_says_closed(self, k):
        """In the open world, with no corpse to go by: a herb, a quest item..."""
        self.visit(k)
        self.ev("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", TYPE[k])
        self.bag(VICE)
        self.w.advance(5)
        self.assertEqual(self.world(), self.H.price[VICE])

    @each(OPEN)
    def test_a_corpse_in_the_open_world(self, k):
        self.toggle()
        self.visit(k)
        got = self.kill()
        self.assertEqual((self.world(), self.farm().gold), (got, got))

    @each(OPEN)
    def test_inside_the_dungeon(self, k):
        """A trade with a groupmate between bosses, or a repair bot."""
        self.door()
        first = self.kill()
        self.visit(k)
        self.assertEqual(self.run_gold(), first)
        self.assertEqual(self.run_gold() + self.kill(), self.run_gold())

    @each(OPEN)
    def test_an_open_window_still_keeps_its_own_out(self, k):
        self.toggle()
        self.visit(k, closed=True)
        self.window(k)
        self.ev(OPEN[k])
        self.ev("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", GOSSIP)    # another window's end
        self.paid(9000)
        self.bag(VICE)
        self.window(k, False)
        self.ev(CLOSED[k])
        self.w.advance(5)
        self.assertEqual((self.world(), self.farm().gold), (0, 0))

    @each(OPEN)
    def test_looting_beside_an_open_window(self, k):
        """It's really up: what comes in may be from either, so it stays out, as before."""
        self.door()
        self.window(k)
        self.ev(OPEN[k])
        self.kill()
        self.assertEqual(self.run_gold(), 0)

    @each(OPEN)
    def test_closed_as_it_should(self, k):
        self.toggle()
        self.visit(k, closed=True)
        if k in TYPE: self.ev("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", TYPE[k])
        self.door()
        got = self.kill()
        self.assertEqual((self.run_gold(), self.farm().gold), (got, got))


if __name__ == "__main__":
    unittest.main()
