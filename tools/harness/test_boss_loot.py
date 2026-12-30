#!/usr/bin/env python3
"""What you took off a dungeon's bosses with no roll for it (Deeds.lua, "what a boss had"),
and where the Dungeons tab shows it.

    python tools/harness/test_boss_loot.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_farm  # noqa: E402

LOOT = r'''
local H = ...
H.bag, H.slots, H.price, H.names, H.hidden, H.fight = {}, {}, {}, {}, false, false
SECRET = {}
issecretvalue = function(v) return v == SECRET end
InCombatLockdown = function() return H.fight end
local function L(id) return "|cnIQ" .. (H.quality[id] or 1) .. ":|Hitem:" .. id .. "::|h[" .. (H.item[id] or "Item " .. id) .. "]|h|r" end
H.link, H.quality, H.item = L, {}, {}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 200 or 0 end,
    GetContainerItemInfo = function(b, s)
        local v = b == 0 and H.bag[s]
        return v and { itemID = v[1], stackCount = v[2], hyperlink = L(v[1]) } or nil
    end,
}
C_Item = C_Item or {}
C_Item.GetItemInfo = function(l)
    local id = tonumber(l) or tonumber(tostring(l):match("item:(%d+)"))
    return "Item", L(id), H.quality[id] or 1, 1, 1, "", "", 1, "", 1, H.price[id] or 0, 1, 1, 1
end
GetNumLootItems = function() return #H.slots end
GetLootSlotLink = function(i) local v = H.slots[i] return v and v.id and L(v.id) end
GetLootSlotInfo = function(i) local v = H.slots[i] if v then return 1, "x", v.n, nil, v.id and H.quality[v.id] or 1, v.locked or false end end
GetLootSourceInfo = function(i)
    local v = H.slots[i]
    if not v then return end
    if H.nosource then return SECRET, 1 end
    if v.from2 then return v.from, v.n - 1, v.from2, 1 end
    return v.from, v.n
end
UnitNameFromGUID = function(g) if H.hidden then return SECRET end return H.names[g:match("%-(%d+)%-%x+$")] end
C_LootHistory = { GetSortedInfoForDrop = function(e, k) return H.drops and H.drops[k] end }
'''
NPC = {"Antu'sul": 8127, "Theka the Martyr": 7272, "Witch Doctor Zum'rah": 7271, "Ruuzlu": 7797, "Chief Ukorz Sandscalp": 7267,
       "Hydromancer Velratha": 7795, "Gahz'rilla": 7273, "Sandfury Guardian": 7268}
VICE, BREATH, RING, CLOTH, WOLF, PAULDRONS, ZEALOT, WHIP, JUNK = 9640, 274641, 274642, 4338, 9479, 9476, 274651, 9469, 5
ITEMS = {VICE: (3, "Vice Grips"), BREATH: (3, "Theka's Last Breath"), RING: (3, "Blood Ritual Ring"), CLOTH: (1, "Mageweave Cloth"),
         WOLF: (3, "Embrace of the Lycan"), PAULDRONS: (3, "Big Bad Pauldrons"), ZEALOT: (3, "Zealot Plate"), WHIP: (3, "Gahz'rilla Scale Armor"),
         JUNK: (0, "Cracked Bone")}


class Base(test_farm.Base):
    def boot(self):
        super().boot()
        self.stub()

    def stub(self):
        self.w.lua.execute(LOOT, self.H)
        for k, (q, name) in ITEMS.items():
            self.H.quality[k], self.H.item[k], self.H.price[k] = q, name, k % 97
        for name, npc in NPC.items():
            self.H.names[str(npc)] = name
        self.spawn, self.space = getattr(self, "spawn", 0), getattr(self, "space", 0)
        self.ev("BAG_UPDATE_DELAYED")

    def corpse(self, name, kind="Creature"):
        self.spawn += 1
        return f"{kind}-0-1-209-1-{NPC.get(name, 999)}-{self.spawn:010X}"

    def show(self, guid, *items, locked=False, from2=None):
        """What the open window holds: items are an ID, or (ID, how many); None is coin."""
        t = self.w.lua.table
        self.H.slots = t(*[t(id=i[0] if isinstance(i, tuple) else i, n=i[1] if isinstance(i, tuple) else 1, locked=locked,
                             **{"from": guid, "from2": from2}) for i in items])

    def bag(self, *items):
        for i in filter(None, items):                         # coin has no slot in the bags
            self.space += 1
            self.H.bag[self.space] = self.w.lua.table(*(i if isinstance(i, tuple) else (i, 1)))
        self.ev("BAG_UPDATE_DELAYED")

    def loot(self, name, *items, leave=(), auto=True, guid=None, lag=0.0, **k):
        """Open the corpse and take it: at once (autoloot) or slot by slot. leave: looked at, not taken."""
        guid = guid or self.corpse(name)
        self.show(guid, *items, *leave, **k)
        self.ev("LOOT_READY", auto)
        if auto:
            self.show(guid, *leave, **k)                  # emptied before the window is said to be open
            self.ev("LOOT_OPENED", auto, False)
        else:
            self.ev("LOOT_OPENED", auto, False)
            for n in range(1, len(items) + 1):
                self.w.advance(1)
                self.show(guid, *items[n:], *leave, **k)
                self.ev("LOOT_SLOT_CLEARED", n)
                self.bag(items[n - 1])
        self.show(guid)
        self.ev("LOOT_CLOSED")
        self.w.advance(lag)
        if auto: self.bag(*items)
        self.w.advance(8)
        return guid

    def looted(self, run="ns.db.run"):
        t = self.w.eval(run + ".looted")
        return None if t is None else [(self.id(t[i].item), t[i].boss, t[i].count or 1) for i in range(1, len(t) + 1)]

    @staticmethod
    def id(link): return int(link.split("item:")[1].split(":")[0])
    def last(self): return f"{self.d()}.log[#{self.d()}.log]"

    def solo(self, auto=True):
        """The run Joe reported: seven bosses, nobody else there."""
        self.enter()
        self.fight()
        for name, items in SOLO:
            if name != "Ruuzlu": self.boss(name)           # (no encounter of his own)
            self.w.advance(20)
            self.loot(name, *items, auto=auto)
        self.leave()
        self.w.advance(60)
        self.reset()


SOLO = [("Antu'sul", [VICE, None]), ("Theka the Martyr", [BREATH]), ("Witch Doctor Zum'rah", [RING, JUNK]), ("Ruuzlu", [(CLOTH, 3), WOLF]),
        ("Chief Ukorz Sandscalp", [PAULDRONS]), ("Hydromancer Velratha", [ZEALOT]), ("Gahz'rilla", [WHIP])]
TAKEN = [(VICE, "Antu'sul", 1), (BREATH, "Theka the Martyr", 1), (RING, "Witch Doctor Zum'rah", 1), (CLOTH, "Ruuzlu", 3), (WOLF, "Ruuzlu", 1),
         (PAULDRONS, "Chief Ukorz Sandscalp", 1), (ZEALOT, "Hydromancer Velratha", 1), (WHIP, "Gahz'rilla", 1)]


class Recorded(Base):
    def test_seven_bosses_autoloot(self):
        self.solo()
        self.assertEqual(self.looted(self.last()), TAKEN)
        self.assertIsNone(self.w.eval(self.last() + ".drops"))

    def test_seven_bosses_by_hand(self):
        self.solo(auto=False)
        self.assertEqual(self.looted(self.last()), TAKEN)

    def test_left_on_the_corpse(self):
        self.enter(); self.boss("Antu'sul")
        guid = self.loot("Antu'sul", VICE, leave=[(CLOTH, 2)])
        self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1)])
        self.loot("Sandfury Guardian", (CLOTH, 2))            # the same cloth, off somebody else
        self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1)])
        self.loot("Antu'sul", (CLOTH, 2), guid=guid)          # back for it after all
        self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1), (CLOTH, "Antu'sul", 2)])

    def test_left_behind_and_the_same_from_trash_at_once(self):
        self.enter(); self.boss("Antu'sul")
        guid = self.corpse("Antu'sul")
        self.show(guid, CLOTH); self.ev("LOOT_READY"); self.ev("LOOT_OPENED"); self.ev("LOOT_CLOSED")
        self.w.advance(1)                                     # well within the bags' lag
        self.loot("Sandfury Guardian", CLOTH)
        self.assertEqual(self.looted(), [])

    def test_left_behind_and_the_same_from_nowhere_later(self):
        self.enter(); self.boss("Antu'sul")
        self.loot("Antu'sul", VICE, leave=[CLOTH])
        self.w.advance(30)
        self.bag(CLOTH)                                       # made, conjured, handed over: no window
        self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1)])

    def test_bags_that_lag(self):
        self.enter(); self.boss("Antu'sul")
        self.loot("Antu'sul", VICE, lag=3)
        self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1)])

    def test_trash_coin_grey_chests(self):
        self.enter(); self.boss("Antu'sul")
        self.loot("Sandfury Guardian", RING)
        self.loot("Antu'sul", None, JUNK)
        self.loot("", WOLF, guid=self.corpse("", "GameObject"))
        self.assertEqual(self.looted(), [])

    def test_a_window_of_several_corpses(self):
        self.enter(); self.boss("Antu'sul")
        self.loot("Antu'sul", (CLOTH, 5), guid=self.corpse("Sandfury Guardian"), from2=self.corpse("Antu'sul"))
        self.assertEqual(sum(n for i, b, n in self.looted()), 1, "only the boss's one")

    def test_after_the_next_pull(self):
        self.enter(); self.boss("Antu'sul"); self.boss("Theka the Martyr")
        self.w.advance(600)
        self.H.fight = self.H.hidden = True
        self.ev("PLAYER_REGEN_DISABLED")
        self.loot("Antu'sul", VICE)
        self.w.advance(30)
        self.assertEqual(self.looted(), [], "no name for the corpse yet")
        self.H.fight = self.H.hidden = False
        self.ev("PLAYER_REGEN_ENABLED")
        self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1)])

    def test_out_of_the_door_in_a_fight(self):
        self.enter(); self.boss("Antu'sul")
        self.H.fight = self.H.hidden = True
        self.loot("Antu'sul", VICE)
        self.w.run("ns.Deeds._CloseRun()")
        self.assertEqual(self.looted(self.last()), [(VICE, "Antu'sul", 1)])

    def test_no_names_or_sources_at_all(self):
        """The backup: soon after a boss died, green or better."""
        for k in ("hidden", "nosource"):
            with self.subTest(k):
                self.boot(); self.spawn = self.space = 0
                self.enter()
                self.H[k] = True
                self.loot("Antu'sul", RING)                   # nothing has died
                self.boss("Antu'sul")
                self.w.advance(20)
                self.loot("Antu'sul", VICE, CLOTH)
                self.w.advance(60)
                self.loot("Sandfury Guardian", WOLF)
                self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1)])

    def test_a_piece_you_wear_a_copy_of(self):
        self.enter(); self.boss("Antu'sul")
        self.w.run(f"GetInventoryItemID = function(u, s) return s == 11 and {RING} or nil end")
        self.ev("PLAYER_EQUIPMENT_CHANGED", 11, False)
        self.w.advance(5)
        self.loot("Antu'sul", RING)
        self.assertEqual(self.looted(), [(RING, "Antu'sul", 1)])

    def test_a_reload_keeps_it(self):
        self.enter(); self.boss("Antu'sul"); self.loot("Antu'sul", VICE)
        self.reload(); self.stub()
        self.w.advance(1)
        self.boss("Theka the Martyr"); self.loot("Theka the Martyr", BREATH)
        self.assertEqual(self.looted(), TAKEN[:2])

    def test_another_copy_has_its_own(self):
        self.enter(); self.boss("Antu'sul"); self.loot("Antu'sul", VICE)
        self.leave(); self.w.advance(120); self.enter()
        self.boss("Antu'sul"); self.loot("Antu'sul", CLOTH)
        self.assertEqual(self.looted(self.last()), [(VICE, "Antu'sul", 1)])
        self.assertEqual(self.looted(), [(CLOTH, "Antu'sul", 1)])

    def test_another_copy_takes_what_came_since_the_door(self):
        self.enter(); self.boss("Antu'sul"); self.loot("Antu'sul", VICE)
        self.leave(); self.w.advance(120); self.enter()
        self.boss("Theka the Martyr"); self.loot("Theka the Martyr", BREATH)
        self.boss("Antu'sul")                                 # alive again: it was another copy all along
        self.assertEqual(self.looted(self.last()), [(VICE, "Antu'sul", 1)])
        self.assertEqual(self.looted(), [(BREATH, "Theka the Martyr", 1)])

    def test_open_world_and_raids_keep_none(self):
        self.loot("Antu'sul", VICE)
        self.enter("Onyxia's Lair", 249, "raid"); self.boss("Onyxia")
        self.H.names["999"] = "Onyxia"
        self.loot("Onyxia", RING)
        self.assertEqual(self.looted(), [])

    def test_capped_and_only_the_last_ten_runs(self):
        self.enter(); self.boss("Antu'sul")
        for i in range(70): self.loot("Antu'sul", 30000 + i)
        self.assertEqual(len(self.looted()), 60)
        self.leave(); self.w.advance(60); self.reset()
        for _ in range(11):
            self.enter(); self.fight(); self.boss("Antu'sul"); self.loot("Antu'sul", VICE)
            self.leave(); self.w.advance(60); self.reset()
        self.assertEqual(self.w.eval(f"#{self.d()}.log"), 10)
        self.assertEqual(self.w.eval(f"(function() local n = 0 for _, e in ipairs({self.d()}.log) do n = n + #e.looted end return n end)()"), 10)
        self.assertNotIn("looted", self.ser(f"{self.d()}.hist"))


class Names(Base):
    def test_corpse_names(self):
        for dg, name, want in ((209, "Antu'sul", "Antu'sul"), (209, "Sandfury Guardian", None), (229, "Gyth", "Warchief Rend Blackhand"),
                               (70, "Baelog", "The Lost Dwarves"), (289, "Kirtonos", "Kirtonos the Herald"), (3001, "Tor'rel", "Izha'Rel and Tor'Rel"),
                               (3001, "Cinder", "Cinder"), (3001, "Cinder Elemental", None), (189, "Herod", "Herod"), (209, "", None)):
            with self.subTest(name):
                dgname = "The Shaper's Terrace" if dg == 3001 else "?"
                self.assertEqual(self.w.eval(f'ns.DungeonLore.CorpseBoss({dg}, "{dgname}", "{name}", {{}})'), want)
        self.assertEqual(self.w.eval('ns.DungeonLore.CorpseBoss(9999, "New", "Bobby the Bad", { { name = "Bobby" } })'), "Bobby")


class Rolls(Base):
    """A group's run: rolls count and look as they did."""
    def drop(self, key, item, me=True, roll=77):
        t, L = self.w.lua.table, self.w.eval("__H.link")
        a = t(playerName="Tester", playerClass="DRUID", roll=roll, state=1, isSelf=True, isWinner=me)
        b = t(playerName="Bob Bobson", playerClass="MAGE", roll=50 if me else 99, state=1, isSelf=False, isWinner=not me)
        if self.H.drops is None: self.H.drops = t()
        self.H.drops[key] = t(itemHyperlink=L(item), winner=a if me else b, rollInfos=t(a, b))
        self.ev("LOOT_HISTORY_UPDATE_DROP", 1, key)

    def test_a_rolled_item_is_listed_once(self):
        for first in ("roll", "bags"):
            with self.subTest(first):
                self.boot(); self.spawn = self.space = 0
                self.enter(); self.boss("Antu'sul")
                if first == "roll": self.drop(1, VICE)
                self.loot("Antu'sul", VICE, CLOTH)
                if first == "bags": self.drop(1, VICE)
                self.assertEqual(self.looted(), [(CLOTH, "Antu'sul", 1)])
                self.assertEqual(self.w.eval("#ns.db.run.drops"), 1)

    def test_a_slot_being_rolled_for_is_not_loot(self):
        self.enter(); self.boss("Antu'sul")
        self.loot("Antu'sul", VICE, locked=True)
        self.assertEqual(self.looted(), [])

    def test_rolls_gold_and_everything_else_are_what_they_were(self):
        """The same group run and solo run with the client telling corpses apart and not: only `looted` differs."""
        got = []
        for on in (True, False):
            self.boot(); self.spawn = self.space = 0
            if not on: self.w.run("GetLootSourceInfo = nil")
            self.H.now = 1798700000
            self.enter(); self.fight()
            for i, name in enumerate(["Antu'sul", "Theka the Martyr"]):
                self.boss(name)
                self.drop(i + 1, (VICE, BREATH)[i], me=i == 0)
                self.loot(name, CLOTH, RING)
            self.leave(); self.w.advance(60); self.reset()
            self.solo()
            self.assertEqual(self.w.eval(f"{self.d()}.goods"), sum(ITEMS and (i % 97) * n for i, n in
                [(CLOTH, 1), (RING, 1)] * 2 + [(i, n) for i, _, n in TAKEN] + [(JUNK, 1)]))
            self.assertEqual((self.looted(self.last()) or []), TAKEN if on else [])
            self.w.run(f"for _, e in ipairs({self.d()}.log) do e.looted = nil end")
            got.append([self.ser(x) for x in ("ns.Deeds.Rec()", "ns.db.mugs or {}", "ns.db.life or {}", "ns.db.deeds",
                "{ ns.DgShare.Pack(ns.Deeds.Rec()) }")])
        self.assertEqual(got[0], got[1])

    def test_an_error_in_it_costs_nothing_else(self):
        gold = []
        for broken in (False, True):
            self.boot(); self.spawn = self.space = 0
            if broken: self.w.run("ns.DungeonLore.CorpseBoss = function() error('boom') end")
            self.solo()
            gold.append((self.w.eval(f"{self.d()}.goods"), self.w.eval(f"{self.d()}.runs"), self.w.eval(f"#{self.last()}.bosses")))
        self.assertEqual(gold[0], gold[1])
        self.assertEqual(self.looted(self.last()), [])

    def test_it_is_never_sent(self):
        self.solo()
        sent = self.ser("{ ns.DgShare.Pack(ns.Deeds.Rec()) }")
        self.w.run(f"{self.last()}.looted = nil")
        self.assertEqual(sent, self.ser("{ ns.DgShare.Pack(ns.Deeds.Rec()) }"))


class Page(Base):
    """The Runs page and its tooltips, drawn as the game draws them."""
    def boot(self):
        import book_render as B
        self.w, self.typ = B.boot(None, None, "Tester", 1798656000, "game", faction="Horde")
        self.w.lua.execute(test_farm.STUBS, self.w.H)
        self.H = self.w.H
        self.stub()
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.B = B

    drop = Rolls.drop

    def one(self, *looted, roll=None):
        self.enter(); self.fight(); self.boss("Antu'sul")
        if roll: self.drop(1, roll)
        if looted: self.loot("Antu'sul", *looted)
        self.leave(); self.w.advance(60); self.reset()

    def page(self):
        """(caption, the lines under it) of the open run's loot."""
        self.B.open_book(self.w, "dungeons")
        self.w.run("ns.ChronDungeons.Open(209) ns.ChronDungeons.Topic('runs') ns.Chron.Render()")
        rec = [r for r in self.B.measure_book(self.w, self.typ).records if r["kind"] == "text" and r.get("text")]
        cap = "".join(r["text"] for r in rec if len(r["text"]) == 1 and r["text"].isalpha() or r["text"] == " ")
        names = [r["text"].rstrip(",") for r in rec]
        return ("won" if "YOU WON" in cap else "looted" if "YOU LOOTED" in cap else None), names

    def tip(self, body):
        from test_tips import SIM
        if not self.w.eval("__TIPTEXT ~= nil"): self.w.run(SIM)
        self.w.run("local o for _, x in ipairs(ns.ChronDungeons.Gather().rows) do if x.id == 209 then o = x end end local e = ns.ChronDungeons.U.Runs(o)[1]"
                   " ns.Book.Tip.Open(UIParent) " + body + " ns.Book.Tip.Show()")
        return self.w.eval("__TIPTEXT()").split("\n")

    def test_a_solo_run_lists_it_all(self):
        self.solo()
        cap, names = self.page()
        self.assertEqual(cap, "looted")
        for i, _, n in TAKEN:
            self.assertIn(ITEMS[i][1] + (f" x{n}" if n > 1 else ""), names)
        self.assertFalse([x for x in names if x.endswith(" more")])
        t = self.tip("ns.ChronDungeons.RunTip(e)")
        self.assertIn("You looted=8 items", t)
        at = t.index("You looted=8 items")
        self.assertEqual(t[at + 1:at + 9], [ITEMS[i][1] + (f" x{n}" if n > 1 else "") + "=" + b for i, b, n in TAKEN])
        self.assertFalse([x for x in t if "You won" in x])

    def test_an_item_says_which_boss(self):
        self.solo()
        self.page()
        t = self.tip("ns.ChronDungeons.RollTip(ns.ChronDungeons.Looted(e.run)[5])")
        self.assertIn("Dropped by=Ruuzlu", t)
        self.assertFalse([x for x in t if x.startswith(("Need", "Greed"))], t)

    def test_a_run_with_rolls_is_as_it_was(self):
        self.one(CLOTH, RING, roll=VICE)
        cap, names = self.page()
        self.assertEqual(cap, "won")
        self.assertIn("Vice Grips", names)
        self.assertNotIn("Mageweave Cloth", names)
        t = self.tip("ns.ChronDungeons.RunTip(e)")
        self.assertIn("You won=1 drop", t)
        self.assertFalse([x for x in t if "ooted=" in x and not x.startswith("Coin")], t)

    def test_nothing_taken_and_not_recorded_are_told_apart(self):
        self.one()
        self.assertEqual(self.page()[0], "looted")
        self.assertIn("nothing from a boss on this run", self.page()[1])
        self.w.run(f"{self.last()}.looted = nil")
        cap, names = self.page()
        self.assertIn("not recorded on this run", names)
        self.assertFalse([x for x in names if x.startswith("nothing")])

    def test_an_old_run_still_going_after_the_update(self):
        self.enter(); self.fight(); self.boss("Antu'sul")
        self.w.run("ns.db.run.looted = nil")
        self.assertIn("not recorded on this run", self.page()[1])
        self.loot("Antu'sul", VICE)
        self.assertEqual(self.looted(), [(VICE, "Antu'sul", 1)])


if __name__ == "__main__":
    unittest.main()
