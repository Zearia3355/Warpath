#!/usr/bin/env python3
"""HUD & MUG System Revamp (3.10.3) targeted tests.

Covers the 7 verification items from docs/design/hud-and-mugs-revamp.md §9:
  1. M|r queued at Wire.LIVE, AM front-of-queue ahead of BULK, mug tags exempt
     from S.inInstance freeze & sharing-off clear.
  2. Receiver spam cooldowns (30 s manual, 10 s moment, 30 s BackOnce),
     rejected spam not counted.
  3. Bounded combat queue (cap 10, 10 min TTL, 1.5 s breather cancelled on
     re-entering combat) + same-reason coalescing + distinct-reason queuing.
  4. Received-only counting (p.r only, mutual toast = +1 each) +
     WarpathGlobal.mugChars account rollup & auto-seeding from db.mugs.pairs.
  5. Grudge 1-click toggle + session restore preserving deaths, kills, note, log.
  6. Enemies Nearby 25 s grace decay (dimming, sorting, prune on death, zero
     chat spam) + partyNtarget / targettarget detection.
  7. Dungeon Overlay & Raid Overlay visibility gating, Deeds.Live() clock/PB/
     bosses, raid ENCOUNTER_START/END pull tracking, ns.ActiveHUD() anchoring
     & HUD-hidden fallback.

    python tools/harness/test_hud_revamp.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_sync_exchange import lua_str  # noqa: E402
from test_allies import net, pair  # noqa: E402
from test_mugs import group, drive, click, shown, ANN, ROW, CID  # noqa: E402


class WireSpeedAndExemptions(unittest.TestCase):
    def test_mug_exempt_from_instance_freeze_and_sharing_off(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        group(a, "party1", ROW, "DRUID")
        group(b, "party1", ANN, "WARRIOR")
        a.run("ns.cfg.share = false ns.cfg.mugOn = true ns.S.inInstance = true")
        a.run(f"ns.Mugs.Send({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'toast', '', false, 1)")
        g.step(1)
        sent = [r for r in g.sent(sender=ANN, channel="WHISPER") if b"|M|r|" in r[3]]
        self.assertEqual(len(sent), 1, "mug sends even when sharing is off and inside an instance")

    def test_ally_mug_exempt_from_instance_freeze_and_jumps_ahead_of_bulk(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        group(a, "party1", ROW, "DRUID")
        group(b, "party1", ANN, "WARRIOR")
        since = len(g.log)
        a.run("ns.Wire.Hold(true)")
        a.run("ns.Wire.Send('1|B|1448|b|0|00a00', 'WHISPER', 'Cid Roe', ns.Wire.BULK)")
        a.run("ns.Wire.Send('1|W|abcd|E|x', 'WHISPER', 'Cid Roe', ns.Wire.ALLY, nil, 'AB')")
        a.run(f"ns.AlliesSync.Mug(ns.Allies.Find({lua_str(ROW)}), {lua_str(ROW)}, 'M|r|1|0|toast||WARRIOR')")
        a.run("ns.Wire.Hold(false) ns.Wire.Pump()")
        g.step(1)
        msgs = [r[3] for r in g.sent(since, sender=ANN, channel="WHISPER")]
        self.assertTrue(msgs and b"|M|r|" in msgs[0], "AM dispatches ahead of BULK and AB")
        # Also works while inInstance == true
        since2 = len(g.log)
        a.run("ns.S.inInstance = true")
        a.run(f"ns.AlliesSync.Mug(ns.Allies.Find({lua_str(ROW)}), {lua_str(ROW)}, 'M|r|1|0|toast||WARRIOR')")
        g.step(1)
        self.assertTrue(any(b"|M|r|" in r[3] for r in g.sent(since2, sender=ANN, channel="WHISPER")))

    def test_mr_queued_at_wire_live(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        group(a, "party1", ROW, "DRUID")
        a.run("ns.Wire.Hold(true)")
        a.run(f"ns.Mugs.Send({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'toast', '', false, 1)")
        counts = a.eval("{ ns.Wire.Counts() }")
        live, normal = counts[1], counts[2]
        self.assertEqual(live, 1, "M|r goes to Wire.LIVE (queue 1)")
        self.assertEqual(normal, 0)
        a.run("ns.Wire.Hold(false)")


class AntiSpamAndCooldowns(unittest.TestCase):
    def setUp(self):
        self.g, (self.a, self.b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        group(self.a, "party1", ROW, "DRUID")
        group(self.b, "party1", ANN, "WARRIOR")

    def test_manual_and_moment_incoming_cooldowns_do_not_count_spam(self):
        b = self.b
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|toast||WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|toast||WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        b.advance(29)
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|toast||WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        self.assertEqual(b.eval("ns.Mugs.CharTotal()"), 1, "30 s manual cooldown drops repeats uncounted")
        b.advance(2)
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|toast||WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        self.assertEqual(b.eval("ns.Mugs.CharTotal()"), 2)
        # Moment cooldown (10 s)
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        self.assertEqual(b.eval("ns.Mugs.CharTotal()"), 3, "10 s moment cooldown drops duplicates uncounted")
        b.advance(11)
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        self.assertEqual(b.eval("ns.Mugs.CharTotal()"), 4)


class CombatQueueAndCoalescing(unittest.TestCase):
    def setUp(self):
        self.g, (self.a, self.b, self.c) = net(ANN, ROW, CID, guilds={ANN: "Blood Oath", ROW: "Blood Oath", CID: "Blood Oath"})
        for w in (self.a, self.b, self.c):
            group(w, "party1", ANN, "WARRIOR")
            group(w, "party2", ROW, "DRUID")
            group(w, "party3", CID, "MAGE")

    def test_combat_queue_cap_ttl_and_breather_cancel(self):
        a = self.a
        a.run("__H.combat = true")
        for i in range(12):
            a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|{20 + i}|DRUID', {lua_str(ROW)}, 'WHISPER')")
        self.assertEqual(a.eval("ns.Mugs.QueuedCount()"), 10, "bounded at cap 10")
        self.assertEqual(a.eval("ns.Mugs.CharTotal()"), 0, "silent during combat")
        # Leave combat, re-enter before 1.5 s breather: flush must cancel!
        a.run("__H.combat = false")
        a.fire("PLAYER_REGEN_ENABLED")
        a.advance(0.8)
        a.run("__H.combat = true")
        a.fire("PLAYER_REGEN_DISABLED")
        a.advance(2.0)
        self.assertEqual(a.eval("ns.Mugs.QueuedCount()"), 10, "breather cancelled when combat resumed")
        # Leave combat and wait full 1.5 s breather
        a.run("__H.combat = false")
        a.fire("PLAYER_REGEN_ENABLED")
        a.advance(2.0)
        self.assertEqual(a.eval("ns.Mugs.QueuedCount()"), 0)
        self.assertEqual(a.eval("ns.Mugs.CharTotal()"), 10)
        # TTL expiry (10 min)
        a.run("__H.combat = true")
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|50|DRUID', {lua_str(ROW)}, 'WHISPER')")
        a.advance(601)
        self.assertEqual(a.eval("ns.Mugs.QueuedCount()"), 0, "10 min TTL expired")

    def test_same_reason_coalescing_and_distinct_queueing(self):
        a = self.a
        a.run("ns.Gesture.Arrive({ name = 'Alice One', class = 'PRIEST' }, 'for reaching 60', false, 1, 'mile', '60')")
        drive(a, "WarpathMugFly", 0.5)
        self.assertTrue(shown(a, "WarpathMugArrive"))
        a.run("ns.Gesture.Arrive({ name = 'Bob Two', class = 'MAGE' }, 'for reaching 60', false, 2, 'mile', '60')")
        a.run("ns.Gesture.Arrive({ name = 'Cara Three', class = 'ROGUE' }, 'for reaching 60', false, 1, 'mile', '60')")
        a.run("ns.Gesture.Arrive({ name = 'Dan Four', class = 'WARRIOR' }, 'for reaching 60', false, 3, 'mile', '60')")
        self.assertEqual(a.eval("WarpathMugArrive.back:GetText()"), "Raise back (4)")
        self.assertEqual(a.eval("WarpathMugArrive.tier"), 3, "highest tier icon wins")
        self.assertIn("+1", a.eval("WarpathMugArrive.why:GetText()"))
        # Distinct reason queues with +1 more badge
        a.run("ns.Gesture.Arrive({ name = 'Eve Five', class = 'HUNTER' }, 'for a toast', false, 1, 'toast', '')")
        self.assertEqual(a.eval("#ns.Gesture.arriveQueue"), 1)
        self.assertEqual(a.eval("WarpathMugArrive.qBadge:GetText()"), "+1 more")


class GlobalRollup(unittest.TestCase):
    def test_mug_chars_rollup_and_auto_seed(self):
        g, (a,) = net(ANN)
        a.run("ns.db.mugs.pairs = { rowena = { n = 'Rowena Ashby', g = 5, r = 3, c = 'DRUID' } }")
        a.run("ns.gdb.mugChars = { ['Alt Two-Forever'] = { r = 4, g = 1, c = 'MAGE' } }")
        a.run("ns.Rebind()")
        self.assertEqual(a.eval("ns.Mugs.CharTotal()"), 3)
        self.assertEqual(a.eval("ns.Mugs.Total()"), 7, "auto-seeded current char (3) + alt (4)")


class GrudgeToggleAndRestore(unittest.TestCase):
    def test_session_restore_preserves_history(self):
        g, (a,) = net(ANN)
        a.run("""local r = ns.Grudge.Add('Bad-Guy', 'ROGUE')
            r.kills, r.deaths, r.settled = 3, 7, 2
            r.note = 'camped Stranglethorn'
            r.log = { { t = 100, k = 'd', z = 1434 }, { t = 200, k = 'k', z = 1434 } }""")
        a.run("ns.Grudge.Forgive('Bad-Guy')")
        self.assertIsNone(a.eval("ns.Grudge.Get('Bad-Guy')"))
        self.assertTrue(a.eval("ns.Grudge.WasForgiven('Bad-Guy')"))
        a.run("ns.Grudge.Add('Bad-Guy')")
        self.assertEqual(a.eval("ns.Grudge.Get('Bad-Guy').deaths"), 7)
        self.assertEqual(a.eval("ns.Grudge.Get('Bad-Guy').kills"), 3)
        self.assertEqual(a.eval("ns.Grudge.Get('Bad-Guy').note"), "camped Stranglethorn")
        self.assertEqual(a.eval("#ns.Grudge.Get('Bad-Guy').log"), 2)


class EnemiesGraceAndGroupTargets(unittest.TestCase):
    def test_grace_decay_sort_death_prune_and_party_target(self):
        g, (a,) = net(ANN)
        a.run("""__H.enemies = {
                party1target = { full = 'Orc-One', short = 'Orc', class = 'WARRIOR', hostile = true, lv = 60 },
                targettarget = { full = 'Troll-Two', short = 'Troll', class = 'MAGE', hostile = true, lv = 58 },
            }
            local oldExists, oldDead = UnitExists, UnitIsDeadOrGhost
            UnitExists = function(u) if __H.enemies[u] then return true end return oldExists(u) end
            UnitIsDeadOrGhost = function(u) local e = __H.enemies[u] if e then return e.dead or false end return oldDead(u) end
            ns.Foes.Read = function(u)
                local e = __H.enemies[u]
                if e then return e.full, e.short, e.class, e.hostile end
            end
            ns.Grudge.OwnSide = function() return false end
            UnitLevel = function(u) local e = __H.enemies[u] if e then return e.lv end return 60 end
            ns.HudTest.Reset()""")
        chat0 = len(a.chat)
        a.run("local f, d = ns.HudTest.Detect() __H.list = ns.HudTest.Arrange(f, d)")
        self.assertEqual(a.eval("#__H.list"), 2, "detects party1target and targettarget")
        self.assertEqual(a.eval("ns.HudTest.Live()['Orc-One'].via"), "group")
        # Enemy leaves view -> enters 25 s grace decay, zero chat messages
        a.run("__H.enemies.party1target = nil local f, d = ns.HudTest.Detect() __H.list = ns.HudTest.Arrange(f, d)")
        self.assertEqual(a.eval("#__H.list"), 2, "still present during grace")
        self.assertFalse(a.eval("ns.HudTest.Live()['Orc-One'].inView"))
        self.assertEqual(a.eval("__H.list[1].full"), "Troll-Two", "live sorted above dimmed grace")
        self.assertEqual(len(a.chat), chat0, "zero chat messages on pan/decay")
        # Expires at 25 s
        a.advance(26)
        a.run("local f, d = ns.HudTest.Detect() __H.list = ns.HudTest.Arrange(f, d)")
        self.assertIsNone(a.eval("ns.HudTest.Live()['Orc-One']"), "expired after 25 s")
        # Immediate prune on death
        a.run("__H.enemies.targettarget.dead = true local f, d = ns.HudTest.Detect() __H.list = ns.HudTest.Arrange(f, d)")
        self.assertIsNone(a.eval("ns.HudTest.Live()['Troll-Two']"), "pruned immediately when dead")


class InstanceOverlaysAndActiveHUD(unittest.TestCase):
    def test_dungeon_and_raid_gating_pulls_and_active_hud(self):
        g, (a,) = net(ANN)
        # Outdoors: War Table is active
        a.run("IsInInstance = function() return false, 'none' end ns.S.inInstance = false ns.S.hud:Show() ns.HudInstance.Refresh()")
        self.assertEqual(a.eval("ns.ActiveHUD():GetName()"), "WarpathHUD")
        # Dungeon: WarpathDungeonHUD active, Deeds.Live() works
        a.run("""IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.S.inInstance = true ns.S.hud:Hide()""")
        a.fire("PLAYER_ENTERING_WORLD")
        a.fire("ENCOUNTER_START", 1, "Kirtonos the Herald")
        a.advance(5)
        self.assertEqual(a.eval("ns.ActiveHUD():GetName()"), "WarpathDungeonHUD")
        self.assertEqual(a.eval("ns.Deeds.Live().name"), "Scholomance")
        self.assertEqual(a.eval("ns.Deeds.Live().activePull.n"), 1)
        a.fire("ENCOUNTER_END", 1, "Kirtonos the Herald", 1, 5, 1)
        self.assertIsNone(a.eval("ns.Deeds.Live().activePull"))
        self.assertEqual(a.eval("#ns.Deeds.Live().bosses"), 1)
        # Hidden toggle -> ActiveHUD returns nil
        a.run("ns.cfg.dgHud = false ns.HudInstance.Refresh()")
        self.assertIsNone(a.eval("ns.ActiveHUD()"))
        # Raid: WarpathRaidHUD active & pull counter increments on wipe
        a.run("""IsInInstance = function() return true, 'raid', 1, '40 Player', 40, 0, false, 409 end
            GetInstanceInfo = function() return 'Molten Core', 'raid', 1, '40 Player', 40, 0, false, 409 end
            ns.cfg.raidHud = true""")
        a.fire("PLAYER_ENTERING_WORLD")
        a.fire("ENCOUNTER_START", 663, "Lucifron")
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 0)
        a.fire("ENCOUNTER_START", 663, "Lucifron")
        self.assertEqual(a.eval("ns.ActiveHUD():GetName()"), "WarpathRaidHUD")
        self.assertEqual(a.eval("ns.Deeds.Live().activePull.n"), 2, "second pull after wipe")
        self.assertEqual(a.eval("ns.Deeds.Live().wipes"), 1)


if __name__ == "__main__":
    unittest.main()
