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
        self.assertEqual(a.eval("#ns.Deeds.Live().pullLog"), 1, "wipe logged in pullLog")
        self.assertFalse(a.eval("ns.Deeds.Live().pullLog[1].kill"))
        # Raid HUD layout & tooltips: default 256x124 height (pull + wipes/deaths + loot/rolls), no redundant bossBtn, singular grammar
        self.assertEqual(a.eval("WarpathRaidHUD:GetHeight()"), 124)
        self.assertFalse(a.eval("WarpathRaidHUD.bossBtn:IsShown()"), "no redundant bare bossBtn on Raid HUD")
        # Collapsed text during pull is compact (#2 · 0:00) and chrome glyph is +/-
        a.run("ns.Boxes.SetCollapsed('raid', true) ns.HudInstance.Refresh()")
        self.assertIn("#2", a.eval("WarpathRaidHUD.compact:GetText()"))
        self.assertEqual(a.eval("WarpathRaidHUD.collapseBtn.tx:GetText()"), "+")
        a.run("ns.Boxes.SetCollapsed('raid', false) ns.HudInstance.Refresh()")
        self.assertEqual(a.eval("WarpathRaidHUD.collapseBtn.tx:GetText()"), "-")
        # Kill Lucifron, then wipe on Magmadar: row2 keeps Magmadar instead of reverting
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 1)
        self.assertIn("1 boss", a.eval("WarpathRaidHUD.row1:GetText()"))
        self.assertNotIn("1 bosses", a.eval("WarpathRaidHUD.row1:GetText()"))
        a.fire("ENCOUNTER_START", 664, "Magmadar")
        a.advance(3)
        a.fire("ENCOUNTER_END", 664, "Magmadar", 1, 40, 0)
        self.assertIn("Magmadar", a.eval("WarpathRaidHUD.row2:GetText()"))
        # Interactive row tooltips fire cleanly without Lua errors
        for child in ("row1Btn", "row2Btn", "row2bBtn", "row3Left", "row3Right"):
            a.run(f"local fn = WarpathRaidHUD.{child}:GetScript('OnEnter') if fn then fn(WarpathRaidHUD.{child}) end")
        # Corner resize grip resizes width independently and saves to db.hudBoxes; Ctrl+wheel scales uniformly
        self.assertTrue(a.eval("WarpathRaidHUD.resizeGrip ~= nil"))
        a.run("""local g = WarpathRaidHUD.resizeGrip
            local L, T = ns.Boxes.Left(WarpathRaidHUD), ns.Boxes.Top(WarpathRaidHUD)
            local w, h = WarpathRaidHUD:GetWidth(), WarpathRaidHUD:GetHeight()
            local cx, cy = L + w, T - h
            GetCursorPosition = function() return cx, cy end
            g:GetScript('OnMouseDown')(g, 'LeftButton')
            cx, cy = L + w + 50 * ns.Boxes.K(WarpathRaidHUD), T - h - 40 * ns.Boxes.K(WarpathRaidHUD)
            g:GetScript('OnUpdate')(g, 0.016)
            g:GetScript('OnMouseUp')(g, 'LeftButton')""")
        self.assertEqual(a.eval("WarpathRaidHUD:GetWidth()"), 274)
        self.assertEqual(a.eval("select(1, ns.Boxes.Dims(WarpathRaidHUD))"), 274)
        self.assertEqual(a.eval("WarpathRaidHUD:GetHeight()"), 164, "overlay resizes height independently as well as width")
        self.assertEqual(a.eval("select(2, ns.Boxes.Dims(WarpathRaidHUD))"), 164)
        # Ctrl + mouse wheel still scales uniformly (from 1.2 default -> 1.3)
        a.run("IsControlKeyDown = function() return true end ns.Boxes.Wheel(WarpathRaidHUD, 1)")
        self.assertAlmostEqual(a.eval("ns.Boxes.Size(WarpathRaidHUD)"), 1.3, places=2)
        # War Table also gets a resize grip; BG HUD keeps its own width grip
        self.assertTrue(a.eval("ns.S.hud.resizeGrip ~= nil"))

    def test_mug_log_reciprocation_and_no_tofu_glyphs(self):
        root = Path(__file__).resolve().parents[2]
        bad = ("\u25b8", "\u25be", "\u2190", "\u2192", "\u2713")
        for fname in ("HudBoxes.lua", "HudInstance.lua", "HudRolls.lua", "Gesture.lua", "Hud.lua"):
            text = (root / fname).read_text(encoding="utf-8")
            # Strip Lua comments before checking runtime UI strings
            code = "\n".join(line.split("--", 1)[0] for line in text.splitlines())
            for ch in bad:
                self.assertNotIn(ch, code, f"{fname} contains unsupported Friz glyph {ch!r}")
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        group(a, "party1", ROW, "DRUID")
        # Legacy 6-field entry still parses cleanly
        a.run("table.insert(ns.db.mugs.log, '100|g|Rowena Ashby|toast||1')")
        e1 = a.eval("ns.Mugs.ReadLog(#ns.db.mugs.log)")
        self.assertEqual(e1["dir"], "g")
        self.assertFalse(e1["back"])
        # New 7-field reciprocated entry parses with back=true
        a.run("ns.Mugs.Log('got', { name = 'Rowena Ashby' }, 'toast', '', 1, true)")
        e2 = a.eval("ns.Mugs.ReadLog(#ns.db.mugs.log)")
        self.assertEqual(e2["dir"], "r")
        self.assertTrue(e2["back"])
        # CounterTip runs cleanly, Mug Pip ring uses ring.tga, and hitbox wraps icon + count
        a.run("ns.Gesture.CounterRefresh()")
        self.assertIn("ring", a.eval("WarpathMugPip.ring:GetTexture() or ''"))
        self.assertGreater(a.eval("WarpathMugPip:GetWidth()"), 16, "Mug Pip hitbox covers both icon and number")
        a.run("ns.Gesture.CounterTip(WarpathMugPip)")


class DungeonFeedbackRoundOne(unittest.TestCase):
    def test_c_item_loot_value_and_combat_bag_delta(self):
        """Global GetItemInfo is nil on Forever; C_Item.GetItemInfo + BAG_UPDATE_DELAYED track loot even in combat."""
        g, (a,) = net(ANN)
        a.run("""GetItemInfo = nil
            C_Item = C_Item or {}
            local prices = { [12808] = 5000, [7909] = 2500 }
            C_Item.GetItemInfo = function(link)
                local id = type(link) == 'number' and link or tonumber(tostring(link):match('item:(%d+)'))
                local p = id and prices[id]
                if not p then return nil end
                return 'Item ' .. id, '|cff1eff00|Hitem:' .. id .. '::|h[Item ' .. id .. ']|h|r', 2, 55, 0, 'Trade Goods', 'Other', 20, '', 0, p, 0, 0, 0
            end
            Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(_, link)
                if tostring(link):find('12808') then return 45000 end
            end } } }
            __H.bags = { [0] = {} }
            C_Container = {
                GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
                GetContainerItemInfo = function(b, s) return __H.bags[b] and __H.bags[b][s] end,
            }
            IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.S.inInstance = true""")
        a.fire("PLAYER_ENTERING_WORLD")
        # Loot Essence of Undeath (12808) during combat (CHAT_MSG_LOOT would be secret)
        a.run("""__H.combat = true
            __H.bags[0][1] = { itemID = 12808, stackCount = 2, hyperlink = '|cff1eff00|Hitem:12808::|h[Essence of Undeath]|h|r' }""")
        a.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(a.eval("ns.Deeds.Live().goods"), 10000, "2 x 50s vendor value counted via C_Item + bag delta")
        self.assertEqual(a.eval("ns.Deeds.Live().market"), 90000, "2 x 4g 50s AH market estimate via Auctionator")
        # Merchant purchase must not count as dungeon loot
        a.fire("MERCHANT_SHOW")
        a.run("__H.bags[0][2] = { itemID = 7909, stackCount = 1, hyperlink = '|cff1eff00|Hitem:7909::|h[Aquamarine]|h|r' }")
        a.fire("BAG_UPDATE_DELAYED")
        a.fire("MERCHANT_CLOSED")
        self.assertEqual(a.eval("ns.Deeds.Live().goods"), 10000, "merchant item ignored")

    def test_short_boss_name_canonicalization_feats_wings_and_chronicle(self):
        """Forever sends 'Kirtonos' for 'Kirtonos the Herald': canonicalized across Deeds, DungeonLore, HUD & Chronicle."""
        g, (a,) = net(ANN)
        a.run("""IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.S.inInstance = true""")
        a.fire("PLAYER_ENTERING_WORLD")
        a.fire("ENCOUNTER_START", 451, "Kirtonos")
        a.advance(27)
        a.fire("ENCOUNTER_END", 451, "Kirtonos", 1, 5, 1)
        self.assertEqual(a.eval("ns.Deeds.Live().bosses[1].name"), "Kirtonos the Herald")
        # Feat 'The Herald answers' is done immediately in live feat progress
        done = a.eval("""(function()
            for _, f in ipairs(ns.DungeonLore.FeatProgress(289, 'Scholomance', ns.Deeds.Live())) do
                if f.key == 'kirtonos' then return f.state end
            end
        end)()""")
        self.assertEqual(done, "done")
        # Multi-wing detection narrows Dire Maul to North wing once Guard Mol'dar dies
        wing = a.eval("select(2, ns.DungeonLore.ActiveWing(429, 'Dire Maul', { { name = \"Guard Mol'dar\" } }))")
        self.assertEqual(wing, "North")

    def test_dungeon_hud_sections_collapsed_hover_and_roll_tracker(self):
        """Configurable sections shrink height, collapsed strip has hoverable clock/boss/roll buttons, and HudRolls works."""
        g, (a,) = net(ANN)
        a.run("""IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.S.inInstance = true ns.S.hud:Hide()""")
        a.fire("PLAYER_ENTERING_WORLD")
        a.fire("PLAYER_REGEN_DISABLED")
        a.advance(10)
        a.run("ns.HudInstance.Refresh()")
        full_h = a.eval("WarpathDungeonHUD:GetHeight()")
        # Hiding stats + loot + rolls compacts height cleanly
        a.run("ns.HudInstance._SetDgShow('stats', false) ns.HudInstance._SetDgShow('loot', false) ns.HudInstance._SetDgShow('rolls', false)")
        self.assertLess(a.eval("WarpathDungeonHUD:GetHeight()"), full_h)
        a.run("ns.HudInstance._SetDgShow('stats', true) ns.HudInstance._SetDgShow('loot', true) ns.HudInstance._SetDgShow('rolls', true)")
        # Start a live loot roll -> HudRolls auto-shows and collapsed strip shows active roll pip
        a.run("""GetLootRollItemInfo = function() return 'Interface\\\\Icons\\\\INV_Misc_Gem_Crystal_02', 'Aquamarine', 1, 2 end
            GetLootRollItemLink = function() return '|cff1eff00|Hitem:7909::|h[Aquamarine]|h|r' end""")
        a.fire("START_LOOT_ROLL", 42, 60000)
        self.assertEqual(a.eval("ns.HudRolls.ActiveCount()"), 1)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "auto-pops on active roll")
        # Collapsed Dungeon HUD exposes interactive clock, boss, and roll buttons
        a.run("ns.Boxes.SetCollapsed('party', true) ns.HudInstance.Refresh()")
        self.assertTrue(a.eval("WarpathDungeonHUD.compactClockBtn:IsShown()"))
        self.assertTrue(a.eval("WarpathDungeonHUD.compactBossBtn:IsShown()"))
        self.assertTrue(a.eval("WarpathDungeonHUD.compactRollBtn:IsShown()"))
        # Hovering each collapsed button runs cleanly without errors
        for btn in ("compactClockBtn", "compactBossBtn", "compactRollBtn"):
            a.run(f"WarpathDungeonHUD.{btn}:GetScript('OnEnter')(WarpathDungeonHUD.{btn})")
        # Independent width + height resize on WarpathRollsHUD
        a.run("""local f = WarpathRollsHUD
            local g = f.resizeGrip
            local L, T = ns.Boxes.Left(f), ns.Boxes.Top(f)
            local w, h = f:GetWidth(), f:GetHeight()
            local cx, cy = L + w, T - h
            GetCursorPosition = function() return cx, cy end
            g:GetScript('OnMouseDown')(g, 'LeftButton')
            cx, cy = L + w + 40 * ns.Boxes.K(f), T - h - 60 * ns.Boxes.K(f)
            g:GetScript('OnUpdate')(g, 0.016)
            g:GetScript('OnMouseUp')(g, 'LeftButton')""")
        self.assertEqual(a.eval("select(1, ns.Boxes.Dims(WarpathRollsHUD))"), 260)
        self.assertEqual(a.eval("select(2, ns.Boxes.Dims(WarpathRollsHUD))"), 208)
        # Resolve roll via C_LootHistory ingestion -> marks winner and updates active count
        a.run("""ns.HudRolls._IngestDrop(289, 1, {
            itemHyperlink = '|cff1eff00|Hitem:7909::|h[Aquamarine]|h|r',
            winner = { playerName = 'Lethality Starunner', playerClass = 'DRUID', state = 3, roll = 97, isWinner = true },
            rollInfos = {
                { playerName = 'Lethality Starunner', playerClass = 'DRUID', state = 3, roll = 97, isWinner = true },
                { playerName = 'Dub Shammy', playerClass = 'SHAMAN', state = 3, roll = 57 },
                { playerName = 'Carl Brutanaluski', playerClass = 'PALADIN', state = 5 },
            },
        }) ns.HudRolls.Relayout()""")
        self.assertEqual(a.eval("ns.HudRolls.ActiveCount()"), 0)
        self.assertEqual(a.eval("ns.HudRolls.Sessions()[1].winner"), "Lethality Starunner")
        a.run("ns.HudRolls._Reset()")


class DungeonFeedbackRoundTwo(unittest.TestCase):
    def test_who_rolled_what_dedup_concurrent_items_and_scrolling(self):
        """Deduplicates hyphen/space names, keeps concurrent identical items distinct, blocks delayed chat clobbering, and scrolls."""
        g, (a,) = net(ANN)
        group(a, "party1", "Braknar Nargnar", "SHAMAN")
        group(a, "party2", "Carl Brutanaluski", "PALADIN")
        a.run("""IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.FullName = function(u)
                if u == 'player' then return 'Lethality-Starunner', 'Lethality' end
                if u == 'party1' then return 'Braknar-Nargnar', 'Braknar' end
                if u == 'party2' then return 'Carl-Brutanaluski', 'Carl' end
            end
            ns.S.inInstance = true ns.S.hud:Hide()
            GetLootRollItemInfo = function() return 'Interface\\\\Icons\\\\INV_Jewelry_Talisman_14', "Corruptor's Scourgestone", 1, 2 end
            GetLootRollItemLink = function() return "|cff1eff00|Hitem:12843::|h[Corruptor's Scourgestone]|h|r" end""")
        a.fire("PLAYER_ENTERING_WORLD")
        # Two simultaneous Corruptor's Scourgestone rolls must stay TWO separate sessions
        a.fire("START_LOOT_ROLL", 101, 60000)
        a.fire("START_LOOT_ROLL", 102, 60000)
        self.assertEqual(a.eval("#ns.HudRolls.Sessions()"), 2, "concurrent identical items stay separate")
        # Window is titled "Who Rolled What"
        self.assertTrue(a.eval("WarpathRollsHUD ~= nil and WarpathRollsHUD:IsShown()"))
        # Drop #1 resolves via C_LootHistory with space-separated names -> must NOT duplicate hyphenated party names!
        a.run("""ns.HudRolls._IngestDrop(289, 1, {
            itemHyperlink = "|cff1eff00|Hitem:12843::|h[Corruptor's Scourgestone]|h|r",
            winner = { playerName = 'Braknar Nargnar', playerClass = 'SHAMAN', state = 3, roll = 71, isWinner = true },
            rollInfos = {
                { playerName = 'Braknar Nargnar', playerClass = 'SHAMAN', state = 3, roll = 71, isWinner = true },
                { playerName = 'Lethality Starunner', playerClass = 'DRUID', state = 3, roll = 41 },
                { playerName = 'Carl Brutanaluski', playerClass = 'PALADIN', state = 5 },
            },
        })""")
        # Delayed CHAT_MSG_LOOT echo from drop #1 must NOT overwrite active drop #2!
        a.run("""ns.HudRolls._OnChatLoot("Greed Roll - 71 for |cff1eff00|Hitem:12843::|h[Corruptor's Scourgestone]|h|r by Braknar Nargnar")
            ns.HudRolls._OnChatLoot("Braknar Nargnar won: |cff1eff00|Hitem:12843::|h[Corruptor's Scourgestone]|h|r")""")
        self.assertEqual(a.eval("#ns.HudRolls.Sessions()"), 2)
        self.assertEqual(a.eval("ns.HudRolls.ActiveCount()"), 1, "drop #2 still active, untouched by drop #1 chat echo")
        # Count players in drop #1 (oldest, index 2): exactly 3 unique players, zero hyphenated duplicates
        pcount = a.eval("""(function()
            local n = 0
            for _, p in pairs(ns.HudRolls.Sessions()[2].players) do
                assert(not p.name:find('-', 1, true), 'hyphen leaked into display name: ' .. p.name)
                n = n + 1
            end
            return n
        end)()""")
        self.assertEqual(pcount, 3, "no double naming between FullName and C_LootHistory")
        # Add several more drops so content overflows and verify mouse-wheel scrolling works
        for i in range(2, 8):
            a.run(f"""ns.HudRolls._IngestDrop(289, {i}, {{
                itemHyperlink = '|cff0070dd|Hitem:{13000 + i}::|h[Item {i}]|h|r',
                winner = {{ playerName = 'Carl Brutanaluski', playerClass = 'PALADIN', state = 3, roll = {50 + i}, isWinner = true }},
                rollInfos = {{
                    {{ playerName = 'Carl Brutanaluski', playerClass = 'PALADIN', state = 3, roll = {50 + i}, isWinner = true }},
                    {{ playerName = 'Braknar Nargnar', playerClass = 'SHAMAN', state = 3, roll = {20 + i} }},
                    {{ playerName = 'Lethality Starunner', playerClass = 'DRUID', state = 3, roll = {10 + i} }},
                }},
            }})""")
        a.run("WarpathRollsHUD:SetHeight(110) ns.HudRolls.Render()")
        max_off = a.eval("select(2, ns.HudRolls._ScrollOff())")
        self.assertGreater(max_off, 0, "content overflows 110px viewport")
        a.run("IsControlKeyDown = function() return false end WarpathRollsHUD:GetScript('OnMouseWheel')(WarpathRollsHUD, -1)")
        off_after = a.eval("select(1, ns.HudRolls._ScrollOff())")
        self.assertGreater(off_after, 0, "mouse wheel scrolls Who Rolled What downward")
        a.run("WarpathRollsHUD:GetScript('OnMouseWheel')(WarpathRollsHUD, 1)")
        self.assertEqual(a.eval("select(1, ns.HudRolls._ScrollOff())"), 0, "mouse wheel scrolls back to top")
        a.run("ns.HudRolls._Reset()")

    def test_dungeon_hud_vertical_resize_coins_no_summary_tip_and_roll_popovers(self):
        """Dungeon HUD resizes vertically, colors g/s/c coins, drops Run summary tooltip, tracks Need/Greed, drops Cruellest loss, and fixes Ras."""
        g, (a,) = net(ANN)
        a.run("""IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.S.inInstance = true ns.S.hud:Hide() ns.cfg.dgHud = true""")
        a.fire("PLAYER_ENTERING_WORLD")
        a.run("ns.HudInstance.Refresh()")
        # 1. Gold / silver / copper color codes
        self.assertIn("|cffffd1002g|r", a.eval("ns.HudInstance._Coins(28100)"))
        self.assertIn("|cffc7c7cf81s|r", a.eval("ns.HudInstance._Coins(28100)"))
        self.assertIn("|cffeda55f45c|r", a.eval("ns.HudInstance._Coins(8145)"))
        self.assertIn("|cffeda55f12c|r", a.eval("ns.HudInstance._Coins(12)"))
        # 2. Vertical height resize on WarpathDungeonHUD works and persists
        h0 = a.eval("WarpathDungeonHUD:GetHeight()")
        a.run("""local f = WarpathDungeonHUD
            local g = f.resizeGrip
            local L, T = ns.Boxes.Left(f), ns.Boxes.Top(f)
            local w, h = f:GetWidth(), f:GetHeight()
            local cx, cy = L + w, T - h
            GetCursorPosition = function() return cx, cy end
            g:GetScript('OnMouseDown')(g, 'LeftButton')
            cx, cy = L + w + 20 * ns.Boxes.K(f), T - h - 44 * ns.Boxes.K(f)
            g:GetScript('OnUpdate')(g, 0.016)
            g:GetScript('OnMouseUp')(g, 'LeftButton')""")
        self.assertEqual(a.eval("WarpathDungeonHUD:GetHeight()"), h0 + 44)
        self.assertEqual(a.eval("select(2, ns.Boxes.Dims(WarpathDungeonHUD))"), h0 + 44)
        # 3. Run summary mouseover tooltip is removed (row2Btn OnEnter does not open GameTooltip)
        a.run("GameTooltip:Hide() local fn = WarpathDungeonHUD.row2Btn:GetScript('OnEnter') if fn then fn(WarpathDungeonHUD.row2Btn) end")
        self.assertFalse(a.eval("GameTooltip:IsShown()"), "no Run summary tooltip on row2")
        # 4. Ras Frostwhisperer canonicalizes to Ras Frostwhisper; optional Kormok does not inflate nBoss/13
        a.fire("ENCOUNTER_START", 456, "Ras Frostwhisperer")
        a.advance(29)
        a.fire("ENCOUNTER_END", 456, "Ras Frostwhisperer", 1, 5, 1)
        a.fire("ENCOUNTER_START", 460, "Kormok")
        a.advance(35)
        a.fire("ENCOUNTER_END", 460, "Kormok", 1, 5, 1)
        self.assertEqual(a.eval("ns.Deeds.Live().bosses[1].name"), "Ras Frostwhisper")
        self.assertEqual(a.eval("WarpathDungeonHUD.bossText:GetText()"), "1/13", "only main bosses count toward /13")
        # 5. Need & Greed tracked separately on run.rolls + Summary popover renders cleanly without Cruellest loss
        a.run("""C_LootHistory = {
            GetSortedInfoForDrop = function(enc, key)
                if key == 1 then
                    return {
                        itemHyperlink = '|cff0070dd|Hitem:13954::|h[Band of the Steadfast Hero]|h|r',
                        winner = { playerName = 'Ann', playerClass = 'WARRIOR', state = 1, roll = 84, isWinner = true, isSelf = true },
                        rollInfos = {
                            { playerName = 'Ann', playerClass = 'WARRIOR', state = 1, roll = 84, isWinner = true, isSelf = true },
                            { playerName = 'Bob', playerClass = 'ROGUE', state = 1, roll = 40 },
                        },
                    }
                else
                    return {
                        itemHyperlink = '|cff1eff00|Hitem:12843::|h[Corruptor\\'s Scourgestone]|h|r',
                        winner = { playerName = 'Bob', playerClass = 'ROGUE', state = 3, roll = 88, isWinner = true },
                        rollInfos = {
                            { playerName = 'Bob', playerClass = 'ROGUE', state = 3, roll = 88, isWinner = true },
                            { playerName = 'Ann', playerClass = 'WARRIOR', state = 3, roll = 82, isSelf = true },
                        },
                    }
                end
            end,
        }""")
        a.fire("LOOT_HISTORY_UPDATE_DROP", 289, 1)
        a.fire("LOOT_HISTORY_UPDATE_DROP", 289, 2)
        self.assertEqual(a.eval("ns.Deeds.Live().rolls.need.n"), 1)
        self.assertEqual(a.eval("ns.Deeds.Live().rolls.need.won"), 1)
        self.assertEqual(a.eval("ns.Deeds.Live().rolls.greed.n"), 1)
        self.assertEqual(a.eval("ns.Deeds.Live().rolls.greed.won"), 0)
        # Hovering Rolls summary opens WarpathRollsTip table popover
        a.run("WarpathDungeonHUD.row3Right:GetScript('OnEnter')(WarpathDungeonHUD.row3Right)")
        self.assertTrue(a.eval("WarpathRollsTip ~= nil and WarpathRollsTip:IsShown()"))
        # Hovering active Rolling indicator opens WarpathRollsTip in active-item layout
        a.run("""GetLootRollItemInfo = function() return 'Interface\\\\Icons\\\\INV_Misc_Gem_Crystal_02', 'Aquamarine', 1, 2 end
            GetLootRollItemLink = function() return '|cff1eff00|Hitem:7909::|h[Aquamarine]|h|r' end""")
        a.fire("START_LOOT_ROLL", 55, 60000)
        a.run("WarpathDungeonHUD.row3Right:GetScript('OnEnter')(WarpathDungeonHUD.row3Right)")
        self.assertTrue(a.eval("WarpathRollsTip:IsShown()"))
        a.run("WarpathDungeonHUD.row3Right:GetScript('OnLeave')(WarpathDungeonHUD.row3Right)")
        self.assertFalse(a.eval("WarpathRollsTip:IsShown()"))
        # 6. Boss-kill split popup matches WarpathDungeonHUD's width AND scale even when HUD is scaled
        a.run("ns.Boxes.SetSize(WarpathDungeonHUD, 0.8) ns.HudInstance.OnBossKill('Lorekeeper Polkelt', 36, true)")
        self.assertTrue(a.eval("WarpathBossSplit ~= nil and WarpathBossSplit:IsShown()"))
        self.assertAlmostEqual(a.eval("WarpathBossSplit:GetScale()"), a.eval("WarpathDungeonHUD:GetScale()"), places=2)
        self.assertEqual(a.eval("WarpathBossSplit:GetWidth()"), a.eval("WarpathDungeonHUD:GetWidth()"))
        # 7. Loot value tooltip shows item value (AH est. / vendor) instead of roll/boss for won items
        a.run("""C_Item = C_Item or {}
            C_Item.GetItemInfo = function(link)
                if tostring(link):find('13954') then
                    return 'Band of the Steadfast Hero', link, 3, 60, 0, 'Armor', 'Misc', 1, '', 0, 14200, 0, 0, 0
                end
            end
            Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(_, link)
                if tostring(link):find('13954') then return 85000 end
            end } } }""")
        self.assertEqual(a.eval("select(1, ns.Deeds.ItemValue('|cff0070dd|Hitem:13954::|h[Band of the Steadfast Hero]|h|r'))"), 14200)
        self.assertEqual(a.eval("select(2, ns.Deeds.ItemValue('|cff0070dd|Hitem:13954::|h[Band of the Steadfast Hero]|h|r'))"), 85000)
        a.run("WarpathDungeonHUD.row3Left:GetScript('OnEnter')(WarpathDungeonHUD.row3Left)")
        self.assertTrue(a.eval("GameTooltip:IsShown()"))
        a.run("ns.HudRolls._Reset()")

    def test_overworld_war_table_loot_rolls_and_who_rolled_what_access(self):
        """Overworld War Table shows Loot/Rolls row, tracks open-world loot & rolls, opens Who Rolled What on click/roll, and shows popovers."""
        g, (a,) = net(ANN)
        a.run("""IsInInstance = function() return false, 'none' end
            ns.S.inInstance = false ns.S.hud:Show()
            __H.bags = { [0] = {} }
            C_Container = {
                GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
                GetContainerItemInfo = function(b, s) return __H.bags[b] and __H.bags[b][s] end,
            }
            C_Item = C_Item or {}
            C_Item.GetItemInfo = function(link)
                if tostring(link):find('12808') then
                    return 'Essence of Undeath', '|cff1eff00|Hitem:12808::|h[Essence of Undeath]|h|r', 2, 55, 0, 'Trade Goods', 'Other', 20, '', 0, 5000, 0, 0, 0
                end
            end
            ns.UpdateHUD()""")
        a.fire("PLAYER_ENTERING_WORLD")
        # Baseline War Table renders Loot + Rolls row
        self.assertTrue(a.eval("ns.S.hud.lootText:IsShown() and ns.S.hud.rollText:IsShown()"))
        self.assertEqual(a.eval("ns.S.hud.rollText:GetText()"), "Rolls 0")
        # Outdoor bag-delta loot updates War Table Loot value
        a.run("__H.bags[0][1] = { itemID = 12808, stackCount = 3, hyperlink = '|cff1eff00|Hitem:12808::|h[Essence of Undeath]|h|r' }")
        a.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(a.eval("ns.Deeds.WorldLive().goods"), 15000)
        self.assertIn("|cffffd1001g|r", a.eval("ns.S.hud.lootText:GetText()"))
        # Clicking Rolls row toggles Who Rolled What open & closed outdoors
        a.run("ns.S.hud.rollRow:GetScript('OnMouseUp')(ns.S.hud.rollRow, 'LeftButton')")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "left-click Rolls opens Who Rolled What outdoors")
        a.run("ns.S.hud.rollRow:GetScript('OnMouseUp')(ns.S.hud.rollRow, 'LeftButton')")
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"), "second click hides Who Rolled What")
        # Outdoor START_LOOT_ROLL auto-shows Who Rolled What and updates Rolling (1) on War Table
        a.run("""ns.HudRolls._Reset()
            GetLootRollItemInfo = function() return 'Interface\\\\Icons\\\\INV_Misc_Gem_Crystal_02', 'Aquamarine', 1, 2 end
            GetLootRollItemLink = function() return '|cff1eff00|Hitem:7909::|h[Aquamarine]|h|r' end""")
        a.fire("START_LOOT_ROLL", 77, 60000)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "auto-shows Who Rolled What on outdoor roll")
        self.assertIn("Rolling (1)", a.eval("ns.S.hud.rollText:GetText()"))
        # Hovering Rolls row opens WarpathRollsTip active popover; hovering Loot row opens Loot value tooltip
        a.run("ns.S.hud.rollRow:GetScript('OnEnter')(ns.S.hud.rollRow)")
        self.assertTrue(a.eval("WarpathRollsTip ~= nil and WarpathRollsTip:IsShown()"))
        a.run("ns.S.hud.rollRow:GetScript('OnLeave')(ns.S.hud.rollRow)")
        self.assertFalse(a.eval("WarpathRollsTip:IsShown()"))
        a.run("ns.S.hud.lootRow:GetScript('OnEnter')(ns.S.hud.lootRow)")
        self.assertTrue(a.eval("GameTooltip:IsShown()"))
        # Outdoor C_LootHistory drop records into Deeds.WorldLive() and updates War Table Rolls count
        a.run("""C_LootHistory = {
            GetSortedInfoForDrop = function()
                return {
                    itemHyperlink = '|cff1eff00|Hitem:7909::|h[Aquamarine]|h|r',
                    winner = { playerName = 'Ann', playerClass = 'WARRIOR', state = 1, roll = 92, isWinner = true, isSelf = true },
                    rollInfos = {
                        { playerName = 'Ann', playerClass = 'WARRIOR', state = 1, roll = 92, isWinner = true, isSelf = true },
                        { playerName = 'Bob', playerClass = 'ROGUE', state = 1, roll = 31 },
                    },
                }
            end,
        }""")
        a.fire("LOOT_HISTORY_UPDATE_DROP", 0, 1)
        self.assertEqual(a.eval("ns.Deeds.WorldLive().rolls.won"), 1)
        self.assertEqual(a.eval("ns.S.hud.rollText:GetText()"), "Rolls 1/1 won")
        a.run("ns.HudRolls._Reset()")

    def test_war_table_height_cursor_sightings_width_and_rolls_docking(self):
        """War Table resizes height, shows move cursor on hover, syncs Sightings width & First Last targeting, and Who Rolled What auto-shows height-matched to the right."""
        g, (a,) = net(ANN)
        # 1. Hovering War Table and its child rows triggers UI_MOVE_CURSOR (gold compass)
        a.run("""__cursors = {}
            SetCursor = function(c) table.insert(__cursors, c or 'nil') end
            ResetCursor = function() table.insert(__cursors, 'reset') end
            IsInInstance = function() return false, 'none' end
            ns.S.inInstance = false ns.S.hud:Show() ns.UpdateHUD()
            ns.S.hud:GetScript('OnEnter')(ns.S.hud)""")
        self.assertIn("UI_MOVE_CURSOR", a.eval("table.concat(__cursors, ',')"))
        a.run("__cursors = {} ns.S.hud.campRow:GetScript('OnEnter')(ns.S.hud.campRow)")
        self.assertIn("UI_MOVE_CURSOR", a.eval("table.concat(__cursors, ',')"))
        # 2. War Table supports independent width AND height resizing
        self.assertIsNotNone(a.eval("ns.S.hud.resizeGrip"))
        a.run("""local f = ns.S.hud
            local g = f.resizeGrip
            local L, T = ns.Boxes.Left(f), ns.Boxes.Top(f)
            local w, h = f:GetWidth(), f:GetHeight()
            local cx, cy = L + w, T - h
            GetCursorPosition = function() return cx, cy end
            g:GetScript('OnMouseDown')(g, 'LeftButton')
            cx, cy = L + w + 30 * ns.Boxes.K(f), T - h - 50 * ns.Boxes.K(f)
            g:GetScript('OnUpdate')(g, 0.016)
            g:GetScript('OnMouseUp')(g, 'LeftButton')""")
        self.assertEqual(a.eval("ns.S.hud:GetWidth()"), 270)
        self.assertEqual(a.eval("ns.S.hud:GetHeight()"), 232)
        self.assertEqual(a.eval("select(2, ns.Boxes.Dims(ns.S.hud))"), 232)
        # 3. Sightings box matches War Table width and targets First Last on Forever
        a.run("""local oldE, oldP, oldF, oldC, oldA = UnitExists, UnitIsPlayer, UnitFullName, UnitCanAttack, GetNormalizedRealmName
            GetNormalizedRealmName = function() return '' end
            UnitExists = function(u) if u == 'target' then return true end return oldE(u) end
            UnitIsPlayer = function(u) if u == 'target' then return true end return oldP(u) end
            UnitFullName = function(u) if u == 'target' then return 'Malice', 'Merlarm' end return oldF(u) end
            UnitCanAttack = function(x, u) if u == 'target' then return true end return oldC(x, u) end
            UnitIsDeadOrGhost = function(u) return false end
            UnitClass = function(u) if u == 'target' then return 'Priest', 'PRIEST' end return 'Warrior', 'WARRIOR' end
            UnitLevel = function() return 38 end
            C_Map.GetBestMapForUnit = function() return 1420 end
            ns.SightRefresh()""")
        self.assertEqual(a.eval("WarpathSightings:GetWidth()"), 270, "Sightings matches War Table width")
        self.assertEqual(a.eval("WarpathSightingsTarget1:GetAttribute('macrotext')"), "/targetexact Malice Merlarm")
        self.assertAlmostEqual(a.eval("WarpathSightingsTarget1:GetWidth()"), 258 * 1.2, places=1)
        # 4. Summary tooltip is compact when there are no drops (not 316px wide)
        a.run("ns.HudRolls.ShowSummaryTip(ns.S.hud.rollRow, { rolls = { n = 0, won = 0, sum = 0 }, drops = {} })")
        self.assertLessEqual(a.eval("WarpathRollsTip:GetWidth()"), 220)
        a.run("ns.HudRolls.HideTip()")
        # 5. Entering a dungeon auto-shows Who Rolled What to the right, height-matched to Dungeon HUD
        a.run("""ns.HudRolls._Reset()
            ns.cfg.dgRolls = nil
            IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.S.inInstance = false""")
        a.fire("PLAYER_ENTERING_WORLD")
        self.assertTrue(a.eval("WarpathDungeonHUD ~= nil and WarpathDungeonHUD:IsShown()"))
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "auto-shows in dungeon instance by default")
        self.assertEqual(a.eval("select(1, WarpathRollsHUD:GetPoint(1))"), "TOPLEFT")
        self.assertEqual(a.eval("select(3, WarpathRollsHUD:GetPoint(1))"), "TOPRIGHT")
        self.assertTrue(a.eval("select(2, WarpathRollsHUD:GetPoint(1)) == WarpathDungeonHUD"))
        self.assertEqual(a.eval("WarpathRollsHUD:GetWidth()"), 220, "compact default width fits header + 5-player names")
        self.assertEqual(a.eval("WarpathRollsHUD:GetHeight()"), 148, "default height fits a full 5-player party roll")
        self.assertEqual(a.eval("WarpathDungeonHUD:GetWidth()"), 216)
        self.assertEqual(a.eval("WarpathDungeonHUD:GetHeight()"), 110)
        # 6. Main War Table also docks Who Rolled What to the right at 5-player default height
        a.run("""ns.HudRolls._Reset()
            IsInInstance = function() return false, 'none' end
            ns.S.inInstance = false ns.S.hud:Show() ns.HudInstance.Refresh() ns.UpdateHUD()
            ns.HudRolls.Toggle()""")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"))
        self.assertTrue(a.eval("select(2, WarpathRollsHUD:GetPoint(1)) == ns.S.hud"))
        self.assertEqual(a.eval("WarpathRollsHUD:GetHeight()"), 148)
        a.run("ns.HudRolls._Reset()")

    def test_spirit_run_stays_dungeon_hud_and_coin_tracking_parity(self):
        """Spirit running after a dungeon death keeps Dungeon HUD + Who Rolled What active; coin counts without LOOT_OPENED; new dungeon runs open WRW."""
        g, (a,) = net(ANN)
        a.run("""ns.HudRolls._Reset()
            ns.cfg.dgRolls = 'auto'
            ns.cfg.dgHud = true
            ns.cfg.hudShown = true
            __H.dead = false
            UnitIsDeadOrGhost = function(u) if u == 'player' then return __H.dead end return false end
            IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            __H.money = 10000
            GetMoney = function() return __H.money end
            ns.S.inInstance = true""")
        a.fire("PLAYER_ENTERING_WORLD")
        # 1. Zoning in to start a new dungeon run opens Who Rolled What even with dgRolls='auto'
        self.assertTrue(a.eval("WarpathDungeonHUD:IsShown()"))
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "Who Rolled What opens when zoning into a new dungeon run")
        self.assertEqual(a.eval("WarpathRollsHUD:GetHeight()"), 148)
        # 2. Party coin split / combat-delayed coin without LOOT_OPENED or CHAT_MSG_MONEY counts into run.gold
        a.run("__H.money = 16500")
        a.fire("PLAYER_MONEY")
        self.assertEqual(a.eval("ns.Deeds.Live().coin"), 6500, "dungeon coin delta counted even without LOOT_OPENED/CHAT_MSG_MONEY")
        # Merchant sale must still be ignored
        a.fire("MERCHANT_SHOW")
        a.run("__H.money = 26500")
        a.fire("PLAYER_MONEY")
        a.fire("MERCHANT_CLOSED")
        self.assertEqual(a.eval("ns.Deeds.Live().coin"), 6500, "merchant gold ignored inside dungeon")
        # 3. Die inside Scholomance and release spirit outside -> stays on Dungeon HUD mode, War Table stays hidden
        a.run("__H.dead = true")
        a.fire("PLAYER_DEAD")
        a.run("""IsInInstance = function() return false, 'none' end
            GetInstanceInfo = function() return 'Eastern Kingdoms', 'none', 0, '', 0, 0, false, 0 end
            ns.S.inInstance = false""")
        a.fire("PLAYER_ENTERING_WORLD")
        self.assertTrue(a.eval("ns.Deeds.IsSpiritRun()"))
        self.assertEqual(a.eval("ns.Deeds.ActiveRunKind()"), "party")
        self.assertTrue(a.eval("WarpathDungeonHUD:IsShown()"), "stays on Dungeon HUD during spirit run")
        self.assertFalse(a.eval("ns.S.hud:IsShown()"), "War Table stays hidden during spirit run")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "Who Rolled What stays open during spirit run")
        # 4. Resurrect outside (Spirit Healer) -> clears deadOut and switches cleanly to War Table
        a.run("__H.dead = false")
        a.fire("PLAYER_UNGHOST")
        self.assertFalse(a.eval("ns.Deeds.IsSpiritRun()"))
        self.assertIsNone(a.eval("ns.Deeds.ActiveRunKind()"))
        self.assertFalse(a.eval("WarpathDungeonHUD:IsShown()"))
        self.assertTrue(a.eval("ns.S.hud:IsShown()"))
        # 5. Dying outdoors in open-world PvP after leaving dungeon alive does NOT hijack to Dungeon HUD
        a.run("__H.dead = true")
        a.fire("PLAYER_DEAD")
        self.assertFalse(a.eval("ns.Deeds.IsSpiritRun()"), "open-world death after leaving alive is not a dungeon spirit run")
        self.assertEqual(a.eval("ns.Deeds.Live().deaths"), 1, "outdoor death does not increment dungeon run deaths")
        # 6. Active roll label shortens at narrow widths so it cannot overlap Clear
        a.run("""__H.dead = false
            GetLootRollItemInfo = function() return 'Interface\\\\Icons\\\\INV_Misc_Gem_Crystal_02', 'Aquamarine', 1, 2 end
            GetLootRollItemLink = function() return '|cff1eff00|Hitem:7909::|h[Aquamarine]|h|r' end
            ns.HudRolls.Toggle()""")
        a.fire("START_LOOT_ROLL", 99, 60000)
        a.run("WarpathRollsHUD:SetWidth(280) ns.HudRolls.Render()")
        self.assertTrue(a.eval("WarpathRollsHUD ~= nil and WarpathRollsHUD:IsShown()"))
        a.run("WarpathRollsHUD:SetWidth(230) ns.HudRolls.Render()")
        # 7. WorldLive marks world=true so summary tooltip wording matches open world
        self.assertTrue(a.eval("ns.Deeds.WorldLive().world"))
        a.run("ns.HudRolls._Reset()")

    def test_roll_and_loot_persistence_across_reload_and_mug_card_fit(self):
        """Who Rolled What persists in db.rollSessions and hydrates from db.run.drops; world loot persists in db.worldSession; mug cards match active HUD width and Cheers! hides countdown."""
        g, (a,) = net(ANN)
        # 1. Hydrate Who Rolled What from pre-existing db.run.drops on reload (upgrade mid-run)
        a.run("""ns.HudRolls._Reset()
            ns.db.run = {
                t = 1000, id = 289, kind = 'party', name = 'Scholomance',
                gold = 4500, goods = 8600, kills = 42, deaths = 1, bosses = {},
                rolls = { n = 2, won = 1, sum = 140 },
                drops = {
                    { item = '|cff1eff00|Hitem:12843::|h[Corruptor\\'s Scourgestone]|h|r', q = 2,
                      winner = 'Boof Cake', wclass = 'MAGE', wroll = 97, wkind = 'greed',
                      all = { 'Boof Cake;MAGE;97;greed', 'Lethality Starunner;DRUID;62;greed' } },
                    { item = '|cff0070dd|Hitem:13954::|h[Band of the Steadfast Hero]|h|r', q = 3,
                      winner = 'Lethality Starunner', wclass = 'DRUID', wroll = 78, wkind = 'need', me = true,
                      all = { 'Lethality Starunner;DRUID;78;need', 'Boof Cake;MAGE;41;greed' } },
                },
            }
            ns.db.rollSessions = nil
            ns.Rebind()""")
        self.assertEqual(a.eval("#ns.HudRolls.Sessions()"), 2, "hydrated both drops from db.run.drops")
        self.assertEqual(a.eval("ns.HudRolls.Sessions()[1].winner"), "Lethality Starunner")
        self.assertEqual(a.eval("ns.HudRolls.Sessions()[2].winner"), "Boof Cake")
        self.assertIsNotNone(a.eval("ns.db.rollSessions"), "persisted hydrated sessions into db.rollSessions")
        self.assertEqual(a.eval("#ns.db.rollSessions"), 2)
        # 2. Reload again with db.rollSessions present -> keeps rollSessions intact
        a.run("ns.Rebind()")
        self.assertEqual(a.eval("#ns.HudRolls.Sessions()"), 2)
        # 3. Open-world loot & rolls persist in db.worldSession across reload (Rebind)
        a.run("""ns.db.campaign = { start = 5000 }
            ns.db.worldSession = { campStart = 5000, coin = 1234, goods = 5678, market = 9000, rolls = { n = 3, won = 1, sum = 200 }, drops = {} }
            ns.Rebind()""")
        self.assertEqual(a.eval("ns.Deeds.WorldLive().coin"), 1234)
        self.assertEqual(a.eval("ns.Deeds.WorldLive().goods"), 5678)
        self.assertEqual(a.eval("ns.Deeds.WorldLive().rolls.n"), 3)
        # New campaign resets worldSession cleanly
        a.run("ns.db.campaign.start = 9999 ns.Rebind()")
        self.assertEqual(a.eval("ns.Deeds.WorldLive().coin"), 0)
        # 4. Mug Cheers! card matches WarpathDungeonHUD width and hides countdown text (no overlap over mug icon)
        a.run("""IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            ns.S.inInstance = false ns.cfg.dgHud = true""")
        a.fire("PLAYER_ENTERING_WORLD")
        a.run("ns.Gesture.Arrive({ name = 'The Guy', class = 'PALADIN' }, 'for a toast', true, 1, 'toast', '', true)")
        drive(a, "WarpathMugFly", 0.5)
        self.assertTrue(shown(a, "WarpathMugArrive"))
        self.assertEqual(a.eval("WarpathMugArrive:GetWidth()"), a.eval("WarpathDungeonHUD:GetWidth()"), "mug card width matches Dungeon HUD")
        self.assertIn("The Guy", a.eval("WarpathMugArrive.why:GetText()"), "prefix-named Forever characters keep full name instead of truncating to 'The'")
        a.run("WarpathMugArrive:GetScript('OnUpdate')(WarpathMugArrive, 0.3)")
        a.run("WarpathMugArrive:GetScript('OnUpdate')(WarpathMugArrive, 0.5)")
        self.assertEqual(a.eval("WarpathMugArrive.count:GetText() or ''"), "", "Cheers! card hides countdown timer so it never overlaps icon")
        a.run("ns.HudRolls._Reset()")

    def test_raid_hud_reconciliation_with_dungeon_hud(self):
        """Raid HUD matches Dungeon HUD updates: configurable sections, Loot/Rolls split row, boss-kill split toast, grudge-in-raid pop-out, WRW on new raid, and spirit-run indicator."""
        g, (a,) = net(ANN)
        a.run("""ns.HudRolls._Reset()
            ns.cfg.raidRolls = 'auto'
            ns.cfg.raidHud = true
            ns.cfg.hudShown = true
            __H.dead = false
            UnitIsDeadOrGhost = function(u) if u == 'player' then return __H.dead end return false end
            IsInInstance = function() return true, 'raid', 1, '40 Player', 40, 0, false, 409 end
            GetInstanceInfo = function() return 'Molten Core', 'raid', 1, '40 Player', 40, 0, false, 409 end
            __H.money = 10000
            GetMoney = function() return __H.money end
            ns.S.inInstance = true ns.S.hud:Hide()""")
        a.fire("PLAYER_ENTERING_WORLD")
        # 1. Zoning into a new raid opens Who Rolled What even with raidRolls='auto'
        self.assertTrue(a.eval("WarpathRaidHUD:IsShown()"))
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "Who Rolled What opens on new raid run")
        # 2. Split Loot value + Rolls summary on row3/row3RText
        a.run("__H.money = 35000")
        a.fire("PLAYER_MONEY")
        a.run("ns.HudInstance.Refresh()")
        self.assertIn("|cffffd1002g|r", a.eval("WarpathRaidHUD.row3:GetText()"))
        self.assertTrue(a.eval("WarpathRaidHUD.row3RText:IsShown()"))
        self.assertEqual(a.eval("WarpathRaidHUD.row3RText:GetText()"), "Rolls 0")
        # Hovering row3Left opens Loot value tooltip; hovering row3Right opens WarpathRollsTip
        a.run("GameTooltip:Hide() WarpathRaidHUD.row3Left:GetScript('OnEnter')(WarpathRaidHUD.row3Left)")
        self.assertTrue(a.eval("GameTooltip:IsShown()"))
        a.run("WarpathRaidHUD.row3Right:GetScript('OnEnter')(WarpathRaidHUD.row3Right)")
        self.assertTrue(a.eval("WarpathRollsTip ~= nil and WarpathRollsTip:IsShown()"))
        a.run("WarpathRaidHUD.row3Right:GetScript('OnLeave')(WarpathRaidHUD.row3Right)")
        # 3. Configurable sections shrink height cleanly
        full_h = a.eval("WarpathRaidHUD:GetHeight()")
        a.run("""ns.HudInstance._SetRaidShow('pull', false)
            ns.HudInstance._SetRaidShow('stats', false)
            ns.HudInstance._SetRaidShow('loot', false)
            ns.HudInstance._SetRaidShow('rolls', false)""")
        self.assertLess(a.eval("WarpathRaidHUD:GetHeight()"), full_h)
        a.run("""ns.HudInstance._SetRaidShow('pull', true)
            ns.HudInstance._SetRaidShow('stats', true)
            ns.HudInstance._SetRaidShow('loot', true)
            ns.HudInstance._SetRaidShow('rolls', true)""")
        # 4. Grudge in raid1..40 triggers WarpathPartyGrudge pop-out with raid wording
        a.run("""ns.Grudge.Add('Sneaky-Rogue', 'ROGUE')
            local oldE, oldN, oldF, oldU = UnitExists, UnitName, ns.FullName, UnitIsUnit
            UnitExists = function(u) if u == 'raid2' then return true end return oldE(u) end
            UnitIsUnit = function(u, v) if u == 'raid2' and v == 'player' then return false end return oldU and oldU(u, v) or false end
            UnitName = function(u) if u == 'raid2' then return 'Sneaky' end return oldN(u) end
            ns.FullName = function(u) if u == 'raid2' then return 'Sneaky-Rogue', 'Sneaky' end return oldF(u) end
            ns.HudInstance.Refresh()""")
        self.assertTrue(a.eval("WarpathPartyGrudge ~= nil and WarpathPartyGrudge:IsShown()"))
        self.assertIn("in your raid", a.eval("WarpathPartyGrudge.text:GetText()"))
        # 5. Boss-kill split pop-up fires in raids (with pull #2) and stacks below grudge pop-out
        a.fire("ENCOUNTER_START", 663, "Lucifron")
        a.advance(10)
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 0)
        a.fire("ENCOUNTER_START", 663, "Lucifron")
        a.advance(42)
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 1)
        self.assertTrue(a.eval("WarpathBossSplit ~= nil and WarpathBossSplit:IsShown()"))
        self.assertIn("Lucifron down", a.eval("WarpathBossSplit.text:GetText()"))
        self.assertIn("pull #2", a.eval("WarpathBossSplit.text:GetText()"))
        self.assertTrue(a.eval("select(2, WarpathBossSplit:GetPoint(1)) == WarpathPartyGrudge"), "split pop stacks below raid grudge pop")
        # 6. Spirit running outside after a raid death keeps WarpathRaidHUD active with spirit-run indicator
        a.run("__H.dead = true")
        a.fire("PLAYER_DEAD")
        a.run("""IsInInstance = function() return false, 'none' end
            GetInstanceInfo = function() return 'Eastern Kingdoms', 'none', 0, '', 0, 0, false, 0 end""")
        a.fire("PLAYER_ENTERING_WORLD")
        self.assertTrue(a.eval("ns.Deeds.IsSpiritRun()"))
        self.assertEqual(a.eval("ns.Deeds.ActiveRunKind()"), "raid")
        self.assertTrue(a.eval("WarpathRaidHUD:IsShown()"), "stays on Raid HUD during raid spirit run")
        self.assertIn("spirit run", a.eval("WarpathRaidHUD.row1:GetText()"))
        self.assertFalse(a.eval("ns.S.hud:IsShown()"), "War Table stays hidden during raid spirit run")
        a.run("ns.HudRolls._Reset()")

    def test_auto_show_on_roll_after_manual_hide_and_auto_hide_after_finish(self):
        """In Auto mode, closing Who Rolled What hides it only until the next new roll starts; finishing auto-hides it after 20s."""
        g, (a,) = net(ANN)
        a.run("""ns.HudRolls._Reset()
            ns.cfg.dgRolls = 'auto'
            ns.cfg.dgHud = true
            IsInInstance = function() return true, 'party', 1, 'Normal', 5, 0, false, 289 end
            GetInstanceInfo = function() return 'Scholomance', 'party', 1, 'Normal', 5, 0, false, 289 end
            GetLootRollItemInfo = function() return 'Interface\\\\Icons\\\\INV_Misc_Gem_Crystal_02', 'Skin of Shadow', 1, 2 end
            GetLootRollItemLink = function() return '|cff1eff00|Hitem:12753::|h[Skin of Shadow]|h|r' end
            ns.S.inInstance = true ns.S.hud:Hide()""")
        a.fire("PLAYER_ENTERING_WORLD")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "opens once on entering new dungeon")
        # User closes WRW while clearing trash (sets pinned=false)
        a.run("ns.HudRolls.Toggle()")
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"))
        # First roll starts -> auto-show wakes up and displays WRW
        a.fire("START_LOOT_ROLL", 201, 60000)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "auto-shows on new START_LOOT_ROLL after closing")
        # User dismisses mid-roll -> stays hidden on further chat choices for the same roll
        a.run("ns.HudRolls.Toggle()")
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"))
        a.run("ns.HudRolls._OnChatLoot('Boof Cake has selected Greed for: |cff1eff00|Hitem:12753::|h[Skin of Shadow]|h|r')")
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"), "stays hidden for updates on the dismissed roll")
        # Second new roll starts -> auto-show wakes up again
        a.run("""GetLootRollItemInfo = function() return 'Interface\\\\Icons\\\\INV_Jewelry_Talisman_14', "Corruptor's Scourgestone", 1, 2 end
            GetLootRollItemLink = function() return "|cff1eff00|Hitem:12843::|h[Corruptor's Scourgestone]|h|r" end""")
        a.fire("START_LOOT_ROLL", 202, 60000)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "auto-shows on next new roll")
        # Also wakes on a brand-new active CHAT_MSG_LOOT roll after being closed
        a.run("ns.HudRolls.Toggle()")
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"))
        a.run("ns.HudRolls._OnChatLoot('Boof Cake has selected Greed for: |cff1eff00|Hitem:13954::|h[Band of the Steadfast Hero]|h|r')")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "auto-shows on new active CHAT_MSG_LOOT roll")
        # Resolve all active rolls -> stays visible during 20s delay, then auto-hides
        for enc_idx, iid, nm in ((1, 12753, "Skin of Shadow"), (2, 12843, "Corruptor's Scourgestone"), (3, 13954, "Band of the Steadfast Hero")):
            a.run(f"""ns.HudRolls._IngestDrop(289, {enc_idx}, {{
                itemHyperlink = "|cff1eff00|Hitem:{iid}::|h[{nm}]|h|r",
                winner = {{ playerName = 'Boof Cake', playerClass = 'MAGE', state = 3, roll = 80, isWinner = true }},
                rollInfos = {{ {{ playerName = 'Boof Cake', playerClass = 'MAGE', state = 3, roll = 80, isWinner = true }} }},
            }})""")
        self.assertEqual(a.eval("ns.HudRolls.ActiveCount()"), 0)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "stays visible briefly after roll completes")
        a.advance(22)
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"), "auto-hides after AUTO_HIDE_DELAY")
        # Off mode must never auto-show on new rolls
        a.run("ns.HudRolls.SetMode('party', 'off')")
        a.fire("START_LOOT_ROLL", 203, 60000)
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"), "off mode stays hidden on rolls")
        # Switching back to Auto with an active roll immediately shows it
        a.run("ns.HudRolls.SetMode('party', 'auto')")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "switching to auto shows active roll")
        # Explicit manual pin in Auto mode with no active rolls stays open until user closes it
        a.run("ns.HudRolls.Clear()")
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"), "clearing active rolls hides auto panel")
        a.run("ns.HudRolls.Toggle()")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"))
        a.advance(25)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "manual pin stays open in auto mode")
        a.run("ns.HudRolls._Reset()")

    def test_primary_hud_never_snaps_into_cycle_with_rolls_and_self_heals(self):
        # 3.10.3: WarpathDungeonHUD dropped beside joined WarpathRollsHUD used to
        # save to="WarpathRollsHUD", creating a circular WoW anchor loop that
        # collapsed both frames to 0x0 on drop, relayout, and Ctrl+wheel scaling.
        g, (a,) = net(ANN)
        a.run("""
            ns.HudRolls._Reset()
            ns.cfg.dgRolls = "on"
            ns.cfg.dgHud = true
            IsInInstance = function() return true, "party" end
            GetInstanceInfo = function() return "Scarlet Monastery", "party", 1, "Normal", 5, 0, false, 189 end
            ns.S.inInstance = true
            ns.HudInstance.Refresh()
            ns.HudRolls.Relayout()
            -- Simulate the exact broken SavedVariables state from Derelect-Armstrong
            ns.db.hudBoxes = {
                WarpathDungeonHUD = { to = "WarpathRollsHUD", side = "left", dy = 0, scale = 1.3, w = 189, h = 94, x = 103.65, y = 864.40 },
                WarpathRollsHUD = { w = 186, h = 124 },
            }
            ns.Boxes.Relayout()
        """)
        self.assertIsNone(a.eval("ns.db.hudBoxes.WarpathDungeonHUD.to"), "stale primary->child snap self-healed")
        self.assertEqual(a.eval("select(2, WarpathDungeonHUD:GetPoint(1)) == UIParent"), True, "Dungeon HUD anchored to UIParent")
        self.assertEqual(a.eval("select(2, WarpathRollsHUD:GetPoint(1)) == WarpathDungeonHUD"), True, "Rolls HUD docked cleanly to Dungeon HUD")
        # Dropping Dungeon HUD right next to Rolls HUD must never save to="WarpathRollsHUD"
        a.run("""
            WarpathDungeonHUD.GetLeft = function() return 100 end
            WarpathDungeonHUD.GetRight = function() return 289 end
            WarpathDungeonHUD.GetTop = function() return 860 end
            WarpathDungeonHUD.GetBottom = function() return 766 end
            WarpathRollsHUD.GetLeft = function() return 292 end
            WarpathRollsHUD.GetRight = function() return 478 end
            WarpathRollsHUD.GetTop = function() return 860 end
            WarpathRollsHUD.GetBottom = function() return 736 end
            ns.Boxes.Drop(WarpathDungeonHUD)
        """)
        self.assertIsNone(a.eval("ns.db.hudBoxes.WarpathDungeonHUD.to"), "primary HUD never saves snap target")
        self.assertEqual(a.eval("select(2, WarpathDungeonHUD:GetPoint(1)) == UIParent"), True)
        # Scaling via SetSize keeps both anchored cleanly without cycle
        a.run("ns.Boxes.SetSize(WarpathDungeonHUD, 1.4)")
        self.assertAlmostEqual(a.eval("WarpathDungeonHUD:GetScale()"), 1.4)
        self.assertEqual(a.eval("select(2, WarpathDungeonHUD:GetPoint(1)) == UIParent"), True)
        self.assertEqual(a.eval("select(2, WarpathRollsHUD:GetPoint(1)) == WarpathDungeonHUD"), True)


if __name__ == "__main__":
    unittest.main()
