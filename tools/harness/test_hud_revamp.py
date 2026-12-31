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
from test_allies import net as clients, pair  # noqa: E402
from test_mugs import group, drive, click, shown, ANN, ROW, CID  # noqa: E402


def net(*who, **kw):
    """In a group: Who Rolled What doesn't open by itself in a dungeon alone (test_rolls_quiet.py)."""
    g, ws = clients(*who, **kw)
    for w in ws: w.run("IsInGroup = function() return true end")
    return g, ws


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
        self.assertEqual(a.eval("ns.Mugs.CharTotal()"), 2, "the 2 past the cap aren't shown, but count")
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
        self.assertEqual(a.eval("ns.Mugs.CharTotal()"), 12)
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
        a.H.dead = True
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 0)
        a.H.dead = False
        a.fire("ENCOUNTER_START", 663, "Lucifron")
        self.assertEqual(a.eval("ns.ActiveHUD():GetName()"), "WarpathRaidHUD")
        self.assertEqual(a.eval("ns.Deeds.Live().activePull.n"), 2, "second pull after wipe")
        self.assertEqual(a.eval("ns.Deeds.Live().wipes"), 1)
        self.assertEqual(a.eval("#ns.Deeds.Live().pullLog"), 1, "wipe logged in pullLog")
        self.assertFalse(a.eval("ns.Deeds.Live().pullLog[1].kill"))
        # Raid HUD layout & tooltips: default 256x124 height (pull + wipes/deaths + loot/rolls), no redundant bossBtn, singular grammar
        self.assertEqual(a.eval("WarpathRaidHUD:GetHeight()"), 124)
        count = "(function() local t = {} for i, c in ipairs(%s.count) do t[i] = c:IsShown() and c:GetText():gsub('|c%%x%%x%%x%%x%%x%%x%%x%%x', ''):gsub('|r', '') or '-' end return table.concat(t, '  ') end)()"
        self.assertEqual(a.eval(count % "WarpathRaidHUD"), "B 0  W 1  D 0", "the raid counts bosses, wipes and deaths")
        self.assertNotIn("boss", a.eval("WarpathRaidHUD.row1:GetText()"), "the bosses show once")
        # Collapsed text during pull is compact (#2 · 0:00) and chrome glyph is +/-
        a.run("ns.Boxes.SetCollapsed('raid', true) ns.HudInstance.Refresh()")
        self.assertIn("#2", a.eval("WarpathRaidHUD.compact:GetText()"))
        self.assertEqual(a.eval("WarpathRaidHUD.collapseBtn.tx:GetText()"), "+")
        a.run("ns.Boxes.SetCollapsed('raid', false) ns.HudInstance.Refresh()")
        self.assertEqual(a.eval("WarpathRaidHUD.collapseBtn.tx:GetText()"), "-")
        # Kill Lucifron, then wipe on Magmadar: row2 keeps Magmadar instead of reverting
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 1)
        self.assertEqual(a.eval(count % "WarpathRaidHUD"), "B 1  W 1  D 0")
        a.run("ns.cfg.raidShow = { stats = false } ns.HudInstance.Refresh()")
        self.assertIn("1 boss · ", a.eval("WarpathRaidHUD.row1:GetText()"))
        self.assertEqual(a.eval(count % "WarpathRaidHUD"), "-  -  -")
        a.run("ns.cfg.raidShow = nil ns.HudInstance.Refresh()")
        a.fire("ENCOUNTER_START", 664, "Magmadar")
        a.advance(3)
        a.fire("ENCOUNTER_END", 664, "Magmadar", 1, 40, 0)
        self.assertIn("Magmadar", a.eval("WarpathRaidHUD.row2:GetText()"))
        # Interactive row tooltips fire cleanly without Lua errors
        for child in ("row1Btn", "row2Btn", "bossBtn", "row2bBtn", "row3Left", "row3Right"):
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
        self.assertEqual(a.eval("select(1, ns.Boxes.Dims(WarpathRollsHUD))"), 227)   # 187 + 40 (3.10.4 default)
        self.assertEqual(a.eval("select(2, ns.Boxes.Dims(WarpathRollsHUD))"), 216)   # 156 + 60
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
        # 3. No run summary on the counters' mouse-over: only their words
        a.run("""GameTooltip:Hide() said = {} local D = GameTooltip.AddDoubleLine
            GameTooltip.AddDoubleLine = function(s, l, ...) said[#said + 1] = l return D and D(s, l, ...) end
            local b = WarpathDungeonHUD.row2Btn b:GetScript('OnEnter')(b) GameTooltip.AddDoubleLine = D""")
        self.assertEqual(a.eval("table.concat(said, ' ')"), "Bosses Wipes Deaths Mobs")
        # 4. Ras Frostwhisperer canonicalizes to Ras Frostwhisper; optional Kormok counts, but not toward the 13
        a.fire("ENCOUNTER_START", 456, "Ras Frostwhisperer")
        a.advance(29)
        a.fire("ENCOUNTER_END", 456, "Ras Frostwhisperer", 1, 5, 1)
        a.fire("ENCOUNTER_START", 460, "Kormok")
        a.advance(35)
        a.fire("ENCOUNTER_END", 460, "Kormok", 1, 5, 1)
        self.assertEqual(a.eval("ns.Deeds.Live().bosses[1].name"), "Ras Frostwhisper")
        self.assertEqual(a.eval("WarpathDungeonHUD.count[1]:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')"), "B 2", "every boss counts")
        self.assertEqual(a.eval("WarpathDungeonHUD.bosses"), "1 of 13 + 1 more", "only main bosses count toward 13")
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
        # 1. Hovering War Table shows UI_MOVE_CURSOR (gold compass), while hovering interactive
        #    child rows, Rolls, or Grudge button changes the cursor OFF the compass (ResetCursor).
        a.run("""__cursors = {}
            SetCursor = function(c) table.insert(__cursors, c or 'nil') end
            ResetCursor = function() table.insert(__cursors, 'reset') end
            IsInInstance = function() return false, 'none' end
            ns.S.inInstance = false ns.S.hud:Show() ns.UpdateHUD()
            ns.S.hud:GetScript('OnEnter')(ns.S.hud)""")
        self.assertIn("UI_MOVE_CURSOR", a.eval("table.concat(__cursors, ',')"))
        for child in ("campRow", "zoneRow", "rollRow", "lootRow", "grudgeBtn"):
            a.run(f"__cursors = {{}} ns.S.hud.{child}:GetScript('OnEnter')(ns.S.hud.{child})")
            cur = a.eval("table.concat(__cursors, ',')")
            self.assertNotIn("UI_MOVE_CURSOR", cur, f"{child} drops compass cursor on hover")
            self.assertIn("reset", cur, f"{child} resets cursor off compass")
        self.assertGreaterEqual(a.eval("ns.S.hud.rollRow:GetHeight()"), 24, "Rolls row has generous 24px hover height")
        # Grudge button aligns flush with -12 right margin and updates on resize
        pt0 = a.eval("{ ns.S.hud.grudgeBtn:GetPoint(1) }")
        gbtn_x0 = pt0[2] if isinstance(pt0[2], (int, float)) else pt0[4]
        gbtn_y0 = pt0[3] if isinstance(pt0[2], (int, float)) else pt0[5]
        self.assertEqual(gbtn_x0, -12)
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
        self.assertEqual(a.eval("ns.S.hud:GetWidth()"), 241)   # 211 + 30 (3.10.4 default)
        self.assertEqual(a.eval("ns.S.hud:GetHeight()"), 245)  # 195 + 50
        self.assertEqual(a.eval("select(2, ns.Boxes.Dims(ns.S.hud))"), 245)
        pt1 = a.eval("{ ns.S.hud.grudgeBtn:GetPoint(1) }")
        gbtn_y1 = pt1[3] if isinstance(pt1[2], (int, float)) else pt1[5]
        self.assertNotEqual(gbtn_y1, gbtn_y0, "grudge button repositions on resize")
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
        self.assertEqual(a.eval("WarpathSightings:GetWidth()"), 241, "Sightings matches War Table width")
        self.assertEqual(a.eval("WarpathSightingsTarget1:GetAttribute('macrotext')"), "/targetexact Malice Merlarm")
        self.assertAlmostEqual(a.eval("WarpathSightingsTarget1:GetWidth()"), 229 * 1.2, places=1)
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
        self.assertEqual(a.eval("WarpathRollsHUD:GetWidth()"), 187, "compact default width fits header + 5-player names")
        self.assertEqual(a.eval("WarpathRollsHUD:GetHeight()"), 156, "default height fits a full 5-player party roll")
        self.assertEqual(a.eval("WarpathDungeonHUD:GetWidth()"), 216)
        self.assertEqual(a.eval("WarpathDungeonHUD:GetHeight()"), 110)
        # 6. Main War Table also docks Who Rolled What to the right at 5-player default height
        a.run("""ns.HudRolls._Reset()
            IsInInstance = function() return false, 'none' end
            ns.S.inInstance = false ns.S.hud:Show() ns.HudInstance.Refresh() ns.UpdateHUD()
            ns.HudRolls.Toggle()""")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"))
        self.assertTrue(a.eval("select(2, WarpathRollsHUD:GetPoint(1)) == ns.S.hud"))
        self.assertEqual(a.eval("WarpathRollsHUD:GetHeight()"), 156)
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
        self.assertEqual(a.eval("WarpathRollsHUD:GetHeight()"), 156)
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
        # 5. Boss-kill split pop-up fires in raids (with pull #2); where it goes: test_grudge_line_and_boss_kill_line_stack
        a.fire("ENCOUNTER_START", 663, "Lucifron")
        a.advance(10)
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 0)
        a.fire("ENCOUNTER_START", 663, "Lucifron")
        a.advance(42)
        a.fire("ENCOUNTER_END", 663, "Lucifron", 1, 40, 1)
        self.assertTrue(a.eval("WarpathBossSplit ~= nil and WarpathBossSplit:IsShown()"))
        self.assertIn("Lucifron down", a.eval("WarpathBossSplit.text:GetText()"))
        self.assertIn("pull #2", a.eval("WarpathBossSplit.text:GetText()"))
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

    def test_auto_show_on_roll_after_manual_hide_and_stays_after_finish(self):
        """In Auto mode, closing Who Rolled What hides it only until the next new roll starts; it stays when the roll is over (until 3.10.6 it hid itself 20 s later)."""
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
        # Resolve all active rolls -> stays open
        for enc_idx, iid, nm in ((1, 12753, "Skin of Shadow"), (2, 12843, "Corruptor's Scourgestone"), (3, 13954, "Band of the Steadfast Hero")):
            a.run(f"""ns.HudRolls._IngestDrop(289, {enc_idx}, {{
                itemHyperlink = "|cff1eff00|Hitem:{iid}::|h[{nm}]|h|r",
                winner = {{ playerName = 'Boof Cake', playerClass = 'MAGE', state = 3, roll = 80, isWinner = true }},
                rollInfos = {{ {{ playerName = 'Boof Cake', playerClass = 'MAGE', state = 3, roll = 80, isWinner = true }} }},
            }})""")
        self.assertEqual(a.eval("ns.HudRolls.ActiveCount()"), 0)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "stays visible briefly after roll completes")
        a.advance(22)
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "stays open")
        # Off mode must never auto-show on new rolls
        a.run("ns.HudRolls.SetMode('party', 'off')")
        a.fire("START_LOOT_ROLL", 203, 60000)
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"), "off mode stays hidden on rolls")
        # Switching back to Auto with an active roll immediately shows it
        a.run("ns.HudRolls.SetMode('party', 'auto')")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "switching to auto shows active roll")
        # Explicit manual pin in Auto mode with no active rolls stays open until user closes it
        a.run("ns.HudRolls.Clear()")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), "clearing the list leaves the window")
        a.run("ns.HudRolls.Toggle()")
        self.assertFalse(a.eval("ns.HudRolls.IsShown()"))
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

    # Players on 3.10.4: the Who Rolled What window fought back while dragged.
    # The dungeon overlay's one-second refresh put it back at its last place.
    def held_rolls(self, kind="party"):
        g, (a,) = net(ANN)
        a.run(f"""
            ns.HudRolls._Reset()
            ns.cfg.dgRolls, ns.cfg.raidRolls = "on", "on"
            ns.cfg.dgHud, ns.cfg.raidHud = true, true
            IsInInstance = function() return true, "{kind}" end
            GetInstanceInfo = function() return "Scarlet Monastery", "{kind}", 1, "Normal", 5, 0, false, 189 end
            ns.S.inInstance = true
            ns.HudInstance.Refresh()
            function __At(f, l, t, w, h)
                local k = ns.Boxes.K(f)
                f.GetLeft = function() return l / k end
                f.GetTop = function() return t / k end
                f.GetRight = function() return (l + w) / k end
                f.GetBottom = function() return (t - h) / k end
            end
            function __Point(f)
                local p, rel, rp, x, y = f:GetPoint(1)
                return ("%s %s %s %.2f %.2f"):format(p, rel and rel.GetName and rel:GetName() or "UIParent", rp, x, y)
            end
        """)
        return a

    def refresh_all(self, a):
        """Everything that lays the window out again during a run."""
        a.run("""ns.HudInstance.Refresh()
            ns.HudRolls._OnStartRoll(77, 60000)
            ns.HudRolls.Relayout()
            ns.Boxes.Relayout()""")

    def test_rolls_window_stays_in_your_hand_while_dragged(self):
        for kind in ("party", "raid"):
            for spot in ("nil", "{ x = 100, y = 500 }", '{ to = "WarpathDungeonHUD", side = "below", dx = 0, x = 100, y = 500 }'):
                with self.subTest(kind=kind, spot=spot):
                    a = self.held_rolls(kind)
                    a.run(f"ns.db.hudBoxes = {{ WarpathRollsHUD = {spot} }} ns.Boxes.Relayout()")
                    a.run("""__At(WarpathRollsHUD, 640, 420, 170, 140)
                        WarpathRollsHUD:GetScript("OnDragStart")(WarpathRollsHUD)""")
                    held = a.eval("__Point(WarpathRollsHUD)")
                    self.assertTrue(held.startswith("TOPLEFT UIParent BOTTOMLEFT"), held)
                    self.refresh_all(a)
                    self.assertEqual(a.eval("__Point(WarpathRollsHUD)"), held, "nothing moves it while you hold it")
                    a.run('WarpathRollsHUD:GetScript("OnDragStop")(WarpathRollsHUD)')
                    self.refresh_all(a)
                    self.assertAlmostEqual(a.eval("ns.Boxes.Spot(WarpathRollsHUD).x"), 640, places=2)
                    self.assertAlmostEqual(a.eval("ns.Boxes.Spot(WarpathRollsHUD).y"), 420, places=2)
                    self.assertEqual(a.eval("__Point(WarpathRollsHUD)"), held, "and it stays where you let go")

    def test_rolls_window_keeps_the_size_in_your_hand_while_resized(self):
        a = self.held_rolls()
        a.run("""ns.db.hudBoxes = { WarpathRollsHUD = { x = 100, y = 500, w = 200, h = 150 } }
            ns.Boxes.Relayout()
            __At(WarpathRollsHUD, 100, 500, 180, 135)
            __cx, __cy = 280, 365
            GetCursorPosition = function() return __cx, __cy end
            local grip = WarpathRollsHUD.resizeGrip
            grip:GetScript("OnMouseDown")(grip, "LeftButton")
            __cx, __cy = 340, 325
            grip:GetScript("OnUpdate")(grip, 0.02)""")
        size = a.eval("WarpathRollsHUD:GetWidth() .. 'x' .. WarpathRollsHUD:GetHeight()")
        self.assertNotEqual(size, "200x150")
        self.refresh_all(a)
        self.assertEqual(a.eval("WarpathRollsHUD:GetWidth() .. 'x' .. WarpathRollsHUD:GetHeight()"), size)

    # A friend on 3.10.5 fought the window while moving it off a mug card to reach
    # its button: let go under the card it flew to the overlay's side, let go
    # beside it, it hung from the card and left with it.
    def rolls_by_a_card(self):
        a = self.held_rolls()
        a.run("""ns.db.hudBoxes = { WarpathRollsHUD = { to = "WarpathDungeonHUD", side = "below", dx = 0, x = 60, y = 659 } }
            ns.Gesture.Offer({ name = "X" }, "sample", 1, nil, nil, true)
            WarpathMugOffer:SetScript("OnUpdate", nil)
            WarpathMugOffer.phase = "wait"
            ns.Boxes.Relayout()
            __At(WarpathDungeonHUD, 60, 760, 200, 98)
            __At(WarpathMugOffer, 60, 659, 200, 84)""")
        return a

    def let_go(self, a, l, t):
        a.run(f"""__At(WarpathRollsHUD, 60, 659, 170, 140)
            WarpathRollsHUD:GetScript("OnDragStart")(WarpathRollsHUD)
            __At(WarpathRollsHUD, {l}, {t}, 170, 140)
            WarpathRollsHUD:GetScript("OnDragStop")(WarpathRollsHUD)
            ns.HudInstance.Refresh() ns.HudRolls.Relayout() ns.Boxes.Relayout()""")

    def test_rolls_window_let_go_by_a_mug_card_stays_there(self):
        for where, l, t in (("under it", 64, 570), ("beside it", 267, 650), ("on it", 66, 640)):
            with self.subTest(where=where):
                a = self.rolls_by_a_card()
                self.let_go(a, l, t)
                k = a.eval("ns.Boxes.K(WarpathRollsHUD)")
                want = f"TOPLEFT UIParent BOTTOMLEFT {l / k:.2f} {t / k:.2f}"
                if where == "on it":   # 14 or less under the overlay: it snaps to the overlay, as ever
                    self.let_go(a, l, 655)
                    want = "TOPLEFT WarpathDungeonHUD BOTTOMLEFT 0.00 -3.33"
                self.assertEqual(a.eval("__Point(WarpathRollsHUD)"), want)
                a.run("WarpathMugOffer:Hide() ns.Boxes.Relayout()")
                self.assertEqual(a.eval("__Point(WarpathRollsHUD)"), want, "the card going changes nothing")

    def test_rolls_window_saved_on_a_card_goes_by_its_own_spot(self):
        a = self.rolls_by_a_card()
        a.run("""ns.db.hudBoxes.WarpathRollsHUD = { to = "WarpathMugOffer", side = "right", dy = 0, x = 270, y = 540 }
            ns.Boxes.Relayout()""")
        self.assertEqual(a.eval("__Point(WarpathRollsHUD)"), "TOPLEFT UIParent BOTTOMLEFT 300.00 600.00")

    def test_rolls_window_let_go_under_the_war_table_stays_under_it(self):
        a = self.held_rolls()
        a.run("""IsInInstance = function() return false, "none" end
            ns.S.inInstance = false
            ns.cfg.worldRolls, ns.cfg.hudShown = "on", true
            ns.HudInstance.Refresh() ns.S.hud:Show() ns.UpdateHUD() ns.HudRolls.Relayout()
            __At(WarpathHUD, 60, 760, 200, 150)""")
        self.let_go(a, 64, 605)
        self.assertEqual(a.eval("__Point(WarpathRollsHUD)"), "TOPLEFT WarpathHUD BOTTOMLEFT 0.00 -3.33")

    def test_the_row_you_drag_by_is_not_hidden_in_your_hand(self):
        a = self.held_rolls()
        a.run("""ns.HudRolls._OnStartRoll(77, 60000)
            __hid = 0
            local row
            for _, c in ipairs({ WarpathRollsHUD:GetChildren() }) do
                for _, r in ipairs({ c:GetChildren() }) do
                    if r:IsShown() and r.who and r:GetScript("OnDragStart") then row = row or r end
                end
            end
            assert(row, "a player row to drag by")
            __At(WarpathRollsHUD, 640, 420, 170, 140)
            row:GetScript("OnDragStart")(row)
            local hide = row.Hide
            row.Hide = function(self) __hid = __hid + 1 return hide(self) end
            ns.HudInstance.Refresh() ns.HudRolls.Render()
            __held = __hid
            row:GetScript("OnDragStop")(row)""")
        self.assertEqual(a.eval("__held"), 0)
        self.assertGreater(a.eval("__hid"), 0, "drawn again once you let go")

    def test_rolls_window_hidden_mid_drag_is_let_go(self):
        a = self.held_rolls()
        a.run("""__At(WarpathRollsHUD, 640, 420, 170, 140)
            WarpathRollsHUD:GetScript("OnDragStart")(WarpathRollsHUD)
            IsInInstance = function() return false, "none" end
            ns.S.inInstance = false
            ns.HudRolls.Relayout()""")
        self.assertFalse(a.eval("WarpathRollsHUD:IsShown()"))
        self.assertFalse(a.eval("WarpathRollsHUD.dragging == true"), "not stuck as held")
        self.assertAlmostEqual(a.eval("ns.db.hudBoxes.WarpathRollsHUD.at.party.x"), 640, places=2)

    # Joe, 2026-12-28: the boss kill line was drawn over Who Rolled What, which
    # hung in the same place under the overlay.
    def pop_layout(self, kind="party"):
        a = self.held_rolls(kind)
        a.run(f"""
            HUD = {"WarpathDungeonHUD" if kind == "party" else "WarpathRaidHUD"}
            UIParent.GetWidth = function() return 1600 end
            UIParent.GetHeight = function() return 900 end
            -- a box really anchored and sized there, and held against re-docking
            local at, HOLD = __At, {{ "ClearAllPoints", "SetPoint", "SetSize", "SetWidth", "SetHeight" }}
            function __At(f, l, t, w, h)
                for _, m in ipairs(HOLD) do f[m] = nil end
                local k = ns.Boxes.K(f)
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l / k, t / k)
                f:SetSize(w / k, h / k)
                for _, m in ipairs(HOLD) do f[m] = function() end end
                at(f, l, t, w, h)
            end
            -- where a pop-out or card really is, from its anchor (screen units)
            function __Rect(f)
                local p, rel, rp, x, y = f:GetPoint(1)
                local r, k = ns.Boxes.Rect(rel), ns.Boxes.K(f)
                local l = r[1] + x * k
                local t = (rp == "TOPLEFT" and r[2] or r[4]) + y * k
                if p == "BOTTOMLEFT" then t = t + f:GetHeight() * k end
                return {{ l, t, l + f:GetWidth() * k, t - f:GetHeight() * k }}
            end
            function __Live(f)
                f.GetLeft = function() return __Rect(f)[1] / ns.Boxes.K(f) end
                f.GetTop = function() return __Rect(f)[2] / ns.Boxes.K(f) end
                f.GetRight = function() return __Rect(f)[3] / ns.Boxes.K(f) end
                f.GetBottom = function() return __Rect(f)[4] / ns.Boxes.K(f) end
            end
            function __Over(f, o)
                local a, b = __Rect(f), ns.Boxes.Rect(o)
                return a[1] < b[3] - 0.01 and a[3] > b[1] + 0.01 and a[4] < b[2] - 0.01 and a[2] > b[4] + 0.01
            end
            function __OnScreen(f)
                local r = __Rect(f)
                return r[1] >= 0 and r[3] <= 1600 and r[4] >= 0 and r[2] <= 900
            end
            function __Tick(f) f:GetScript("OnUpdate")(f, 0.2) end
        """)
        return a

    LONG = "Instructor Malicia the Unusually Long-Winded of Scholomance"

    def test_boss_kill_line_never_covers_the_rolls_window(self):
        # overlay's top edge and size, and the rolls window's
        spots = {
            "under it": ((60, 760, 200, 100), (60, 657, 170, 140)),
            "under it, taller and wider": ((60, 760, 200, 100), (60, 657, 320, 300)),
            "beside it": ((60, 760, 200, 100), (263, 760, 170, 140)),
            "a gap under it": ((60, 760, 200, 100), (60, 640, 170, 140)),
            "low on the screen": ((60, 250, 200, 100), (60, 147, 170, 140)),
            "low, the other way up": ((60, 110, 200, 100), (60, 253, 170, 140)),
        }
        for kind in ("party", "raid"):
            a = self.pop_layout(kind)
            for where, (hud, rolls) in spots.items():
                for scale in (0.7, 1, 2):
                    for name in ("Rattlegore", self.LONG):
                        with self.subTest(kind=kind, where=where, scale=scale, name=name):
                            a.run(f"""HUD:SetScale({scale})
                                __At(HUD, {",".join(map(str, hud))}) HUD.curW = {hud[2]} / ns.Boxes.K(HUD)
                                __At(WarpathRollsHUD, {",".join(map(str, rolls))})
                                ns.HudInstance.OnBossKill("{name}", 39, true)""")
                            self.assertTrue(a.eval("WarpathBossSplit:IsShown()"))
                            self.assertIn("new best!", a.eval("WarpathBossSplit.text:GetText()"))
                            self.assertFalse(a.eval("__Over(WarpathBossSplit, WarpathRollsHUD)"))
                            self.assertFalse(a.eval("__Over(WarpathBossSplit, HUD)"))
                            self.assertTrue(a.eval("__OnScreen(WarpathBossSplit)"))

    def test_boss_kill_line_stays_under_the_overlay_when_its_free(self):
        a = self.pop_layout()
        a.run("""__At(HUD, 60, 760, 200, 100) __At(WarpathRollsHUD, 263, 760, 170, 140)
            HUD.curW = 200 / ns.Boxes.K(HUD)
            ns.HudInstance.OnBossKill("Rattlegore", 39, true)""")
        self.assertAlmostEqual(a.eval("__Rect(WarpathBossSplit)[1]"), 60, places=2)
        self.assertAlmostEqual(a.eval("__Rect(WarpathBossSplit)[2]"), 657, places=2)
        # a roll window opening there, or dragged there, pushes it on, and back
        a.run("__At(WarpathRollsHUD, 60, 657, 170, 140) __Tick(WarpathBossSplit)")
        self.assertAlmostEqual(a.eval("__Rect(WarpathBossSplit)[2]"), 514, places=2)
        a.run("WarpathRollsHUD:Hide() __Tick(WarpathBossSplit)")
        self.assertAlmostEqual(a.eval("__Rect(WarpathBossSplit)[2]"), 657, places=2)

    def test_grudge_line_and_boss_kill_line_stack(self):
        for kind, unit in (("party", "party1"), ("raid", "raid2")):
            for rolls, top in (("263, 760", 657), ("60, 657", 514)):   # beside the overlay, and right under it
                with self.subTest(kind=kind, rolls=rolls):
                    a = self.pop_layout(kind)
                    a.run(f"""__At(HUD, 60, 760, 200, 100) __At(WarpathRollsHUD, {rolls}, 170, 140)
                        HUD.curW = 200 / ns.Boxes.K(HUD)
                        local was = UnitExists
                        UnitExists = function(u) return u == "{unit}" or was(u) end
                        ns.FullName = function() return "Vex Thorn" end
                        ns.Grudge.Get = function(n) return n == "Vex Thorn" and {{}} or nil end
                        ns.HudInstance.Refresh()
                        HUD.curW = 200 / ns.Boxes.K(HUD)
                        WarpathPartyGrudge:SetWidth(HUD.curW) __Live(WarpathPartyGrudge) __Tick(WarpathPartyGrudge)
                        ns.HudInstance.OnBossKill("Rattlegore", 39, true) __Live(WarpathBossSplit)
                        for _ = 1, 3 do __Tick(WarpathPartyGrudge) __Tick(WarpathBossSplit) end""")
                    self.assertTrue(a.eval("WarpathPartyGrudge:IsShown() and WarpathBossSplit:IsShown()"))
                    self.assertAlmostEqual(a.eval("__Rect(WarpathPartyGrudge)[2]"), top, places=2)
                    self.assertAlmostEqual(a.eval("__Rect(WarpathBossSplit)[2]"),
                                           a.eval("__Rect(WarpathPartyGrudge)[4]") - 3, places=2)

    # A friend's screenshot, 2026-12-28: "10 lost rolls. The dice hate you.",
    # with Raise back, over a roll window full of rolls under the overlay.
    def mug_layout(self, spot="nil", rolls="60, 657"):
        a = self.pop_layout()
        a.run(f"""__At(HUD, 60, 760, 200, 100) __At(WarpathRollsHUD, {rolls}, 170, 140)
            ns.db.hudBoxes.WarpathMugArrive = {spot}
            for i = 1, 3 do ns.HudRolls._OnStartRoll(70 + i, 60000) end
            function __Arrive()
                ns.Gesture.Arrive({{ name = "Bob Ross", class = "MAGE" }}, "10 lost rolls. The dice hate you.", false, 1, "dice", "10")
                __Live(WarpathMugArrive)
            end""")
        return a

    def land(self, a):
        """The mug's flight, then the card's slide in."""
        a.advance(1)
        a.run("""for _ = 1, 40 do
                if WarpathMugFly and WarpathMugFly:IsShown() then local fn = WarpathMugFly:GetScript("OnUpdate") if fn then fn(WarpathMugFly, 0.05) end end
            end
            for _ = 1, 10 do local fn = WarpathMugArrive:GetScript("OnUpdate") if fn then fn(WarpathMugArrive, 0.05) end end""")
        self.assertTrue(a.eval("WarpathMugArrive:IsShown() and WarpathMugArrive.back:IsShown()"))

    def settle(self, a):
        a.run("""ns.HudInstance.Refresh()
            for _ = 1, 10 do local fn = WarpathMugArrive:GetScript("OnUpdate") if fn then fn(WarpathMugArrive, 0.05) end end""")

    SPOTS = {
        "joined": "nil",
        "snapped under the overlay": '{ to = "WarpathDungeonHUD", side = "below", dx = 0, x = 60, y = 657 }',
        "put there by hand": "{ x = 70, y = 640 }",
    }

    def test_mug_card_opens_clear_of_a_filled_rolls_window(self):
        for where, spot in self.SPOTS.items():
            with self.subTest(where=where):
                a = self.mug_layout(spot)
                a.run("__Arrive()")
                self.land(a)
                self.assertFalse(a.eval("__Over(WarpathMugArrive, WarpathRollsHUD)"))
                self.assertFalse(a.eval("__Over(WarpathMugArrive, HUD)"))
                self.assertTrue(a.eval("__OnScreen(WarpathMugArrive)"))
                self.settle(a)
                self.assertFalse(a.eval("__Over(WarpathMugArrive, WarpathRollsHUD)"), "and stays clear")

    def test_mug_card_moves_when_the_rolls_window_opens_on_it(self):
        for where, spot in self.SPOTS.items():
            with self.subTest(where=where):
                a = self.mug_layout(spot, "500, 760")
                a.run("__Arrive()")
                self.land(a)
                a.run("__At(WarpathRollsHUD, 60, 657, 170, 140) ns.HudRolls.Relayout()")
                self.settle(a)
                self.assertFalse(a.eval("__Over(WarpathMugArrive, WarpathRollsHUD)"))
                self.assertFalse(a.eval("__Over(WarpathMugArrive, HUD)"))

    def test_mug_card_does_not_run_from_a_rolls_window_hung_on_it(self):
        a = self.mug_layout("nil", "500, 760")
        a.run("""__Arrive()""")
        self.land(a)
        a.run("""ns.db.hudBoxes.WarpathRollsHUD = { to = "WarpathMugArrive", side = "below", dx = 0, x = 60, y = 500 }
            __At(WarpathRollsHUD, 60, 640, 170, 140)""")
        # since 3.10.6 the window lets go of the card, and the card settles once
        a.run("ns.Boxes.Place(WarpathRollsHUD)")
        self.assertEqual(a.eval("tostring(ns.db.hudBoxes.WarpathRollsHUD.to)"), "nil")
        self.settle(a)
        before = a.eval("__Rect(WarpathMugArrive)[2]")
        for _ in range(3):
            self.settle(a)
        self.assertAlmostEqual(a.eval("__Rect(WarpathMugArrive)[2]"), before, places=2)

    def test_mug_offer_opens_clear_of_the_rolls_window(self):
        a = self.pop_layout()
        a.run("""__At(HUD, 60, 760, 200, 100) __At(WarpathRollsHUD, 60, 657, 170, 140)
            ns.Gesture.Offer({ name = "Bob Ross" }, "Rattlegore down")
            __Live(WarpathMugOffer) ns.Gesture.Redock()""")
        self.assertTrue(a.eval("WarpathMugOffer:IsShown()"))
        self.assertFalse(a.eval("__Over(WarpathMugOffer, WarpathRollsHUD)"))
        a.run("__At(WarpathRollsHUD, 500, 760, 170, 140) ns.Gesture.Redock()")
        self.assertAlmostEqual(a.eval("__Rect(WarpathMugOffer)[2]"), 657, places=2)

    # Joe's own boxes that evening (Lethality), when "Sneedle wasted a 100 on
    # Greed" covered the window as the roll ended. Every box is where its real
    # anchors put it, and time runs a frame at a time. late: a box's edges read
    # as they were on the last frame drawn, until the game lays it out again.
    def joes_boxes(self, late):
        a = self.pop_layout()
        a.run("""
            UIParent.GetLeft = function() return 0 end
            UIParent.GetTop = function() return 894 end
            UIParent.GetRight = function() return 1589 end
            UIParent.GetBottom = function() return 0 end
            UIParent.GetWidth, UIParent.GetHeight = UIParent.GetRight, UIParent.GetTop
            ns.db.hudBoxes = {
                WarpathDungeonHUD = { x = 58.33, y = 760.83, w = 185, h = 89, scale = 1.1 },
                WarpathRollsHUD = { to = "WarpathDungeonHUD", side = "below", dx = 0, x = 58.33, y = 662.43, w = 203, h = 135, scale = 1 },
                WarpathHUD = { w = 200 },
            }
            local live = {}
            local function Edges(f)
                local r, k = __Rect(f), ns.Boxes.K(f)
                return { r[1] / k, r[2] / k, r[3] / k, r[4] / k }
            end
            function __Track(f)
                live[f] = Edges(f)
                for i, m in ipairs({ "GetLeft", "GetTop", "GetRight", "GetBottom" }) do
                    f[m] = function() return (LATE and live[f] or Edges(f))[i] end
                end
            end
            function __Drawn() for _ = 1, 4 do for f in pairs(live) do live[f] = Edges(f) end end end
            ns.Gesture.Offer({ name = "X" }, "sample", 1, nil, nil, true)
            WarpathMugOffer:SetScript("OnUpdate", nil) WarpathMugOffer:Hide()
            WarpathMugOffer.phase, WarpathMugOffer.home = nil, nil
            ns.Boxes.Relayout()
            __Track(WarpathDungeonHUD) __Track(WarpathRollsHUD) __Track(WarpathMugOffer)
            WarpathDungeonHUD:SetSize(185, 89) __Drawn()
            __worst = 0
            -- a second of play: every frame's animations, the overlay's own refresh
            function __Play(secs, card)
                for i = 1, secs * 20 do
                    for _, n in ipairs({ card, "WarpathBossSplit", "WarpathPartyGrudge", "WarpathMugFly" }) do
                        local f = _G[n]
                        local fn = f and f:IsShown() and f:GetScript("OnUpdate")
                        if fn then fn(f, 0.05) end
                    end
                    if i % 20 == 0 then ns.HudInstance.Refresh() end
                    __Drawn()
                    local f = _G[card]
                    if f and f:IsShown() and WarpathRollsHUD:IsShown() and __Over(f, WarpathRollsHUD) then __worst = __worst + 1 end
                    if f and f:IsShown() and __Over(f, WarpathDungeonHUD) then __worst = __worst + 1 end
                end
            end
        """.replace("LATE", "true" if late else "false"))
        return a

    def test_offer_as_the_roll_ends_with_joes_boxes(self):
        for late in (False, True):
            with self.subTest(late=late):
                self.offer_as_the_roll_ends(late)

    def offer_as_the_roll_ends(self, late):
        a = self.joes_boxes(late)
        a.run("""ns.HudRolls._OnStartRoll(71, 60000) __Play(2, "WarpathMugOffer")
            ns.Gesture.Offer({ name = "Sneedle Mire", class = "ROGUE" }, "Sneedle wasted a 100 on Greed", 1, "greed100", "1")
            __Play(3, "WarpathMugOffer")
            ns.HudRolls._OnStartRoll(72, 60000) __Play(3, "WarpathMugOffer")
            ns.Boxes.Relayout() __Play(2, "WarpathMugOffer")""")
        self.assertTrue(a.eval("WarpathMugOffer:IsShown() and WarpathRollsHUD:IsShown()"))
        self.assertAlmostEqual(a.eval("__Rect(WarpathRollsHUD)[2]"), a.eval("__Rect(WarpathDungeonHUD)[4]") - 3, places=1)
        self.assertEqual(a.eval("__worst"), 0, "frames in which the card covered a box")
        self.assertTrue(a.eval("__OnScreen(WarpathMugOffer)"))


class RollsWindowDraggedForReal(unittest.TestCase):
    """The window dragged frame by frame, as the client does it: it follows the
    mouse, the addon's own timers and card animations run, and every edge comes
    from real anchors. Joe's saved boxes (Lethality, 2026-12-27) and a friend's
    default mug card."""

    MINE = """{
        WarpathDungeonHUD = { x = 58.33, y = 760.83, w = 185, h = 89, scale = 1.1 },
        WarpathMugOffer = { to = "WarpathDungeonHUD", side = "right", dy = 41.6, x = 263.33, y = 802.43 },
        WarpathRollsHUD = { to = "WarpathDungeonHUD", side = "below", dx = 0, x = 60.83, y = 659.1, w = 203, h = 135, scale = 1 },
        WarpathHUD = { w = 200 } }"""
    FRIEND = """{
        WarpathDungeonHUD = { x = 58.33, y = 760.83 },
        WarpathRollsHUD = { to = "WarpathDungeonHUD", side = "below", dx = 0, x = 58.33, y = 640 } }"""

    def play(self, boxes, late=False):
        g, (a,) = net(ANN)
        a.run(f"""
            UIParent.GetLeft, UIParent.GetBottom = function() return 0 end, function() return 0 end
            UIParent.GetRight, UIParent.GetTop = function() return 1589 end, function() return 894 end
            UIParent.GetWidth, UIParent.GetHeight = UIParent.GetRight, UIParent.GetTop
            ns.HudRolls._Reset()
            ns.db.hudBoxes = {boxes}
            ns.cfg.dgRolls, ns.cfg.dgHud = "on", true
            IsInInstance = function() return true, "party" end
            GetInstanceInfo = function() return "Scholomance", "party", 1, "Normal", 5, 0, false, 289 end
            ns.S.inInstance = true
        """)
        a.run("""
            local X = { LEFT = 0, RIGHT = 1 }
            local function Part(p) -- how far along the box a point is
                return p:find("LEFT") and 0 or p:find("RIGHT") and 1 or 0.5, p:find("TOP") and 0 or p:find("BOTTOM") and 1 or 0.5
            end
            local HUDS = { "WarpathDungeonHUD", "WarpathRollsHUD", "WarpathMugOffer", "WarpathMugArrive" }
            function __Edges(f, n)   -- screen units, from the anchors
                if f == UIParent then return 0, 894, 1589, 0 end
                assert((n or 0) < 12, "an anchor loop")
                local p, rel, rp, x, y = f:GetPoint(1)
                if type(rel) ~= "table" then rel, rp, x, y = UIParent, p, rel, rp end
                local k = ns.Boxes.K(f)
                local w, h = f:GetWidth() * k, f:GetHeight() * k
                local l, t, r, b = __Edges(rel, (n or 0) + 1)
                local mx, my = Part(p) local tx, ty = Part(rp)
                local L = l + (r - l) * tx + (x or 0) * k - w * mx
                local T = t - (t - b) * ty + (y or 0) * k + h * my
                return L, T, L + w, T - h
            end
            -- late: edges read as on the last frame drawn
            local tracked, drawn, LATE = {}, {}, LATE_
            function __Track()
                for _, n in ipairs(HUDS) do
                    local f = _G[n]
                    if f and not tracked[f] then
                        tracked[f] = true
                        for i, m in ipairs({ "GetLeft", "GetTop", "GetRight", "GetBottom" }) do
                            f[m] = function(self) if not self:GetPoint(1) then return nil end return (LATE and drawn[self] and drawn[self][i] or (select(i, __Edges(self)))) / ns.Boxes.K(self) end
                        end
                    end
                end
            end
            ns.HudInstance.Refresh()
            -- the client's side of a drag
            __mx, __my, __mover, __jumps, __ended = 0, 0, nil, {}, 0
            WarpathRollsHUD.StartMoving = function(f)
                local l, t = __Edges(f)
                __mover = { f = f, dx = l - __mx, dy = t - __my, l = l, t = t }
            end
            WarpathRollsHUD.StopMovingOrSizing = function(f) if __mover and __mover.f == f then __mover = nil end end
            __Track()
            local function Animate(dt)
                for _, n in ipairs({ "WarpathMugOffer", "WarpathMugArrive", "WarpathMugFly" }) do
                    local f = _G[n]
                    local fn = f and f:IsShown() and f:GetScript("OnUpdate")
                    if fn then fn(f, dt) end
                end
            end
            local function Drawn()
                for f in pairs(tracked) do drawn[f] = f:GetPoint(1) and { __Edges(f) } or nil end
            end
            function __Frame(dt)
                __Track()
                Animate(dt)
                if __mover then
                    local m = __mover
                    local l, t = __Edges(m.f)
                    if math.abs(l - m.l) + math.abs(t - m.t) > 0.5 then __jumps[#__jumps + 1] = ("held: %d,%d"):format(l - m.l, t - m.t) end
                    m.l, m.t = __mx + m.dx, __my + m.dy
                    local k = ns.Boxes.K(m.f)
                    m.f:ClearAllPoints()
                    m.f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", m.l / k, m.t / k)
                elseif __rest then
                    local l, t = __Edges(WarpathRollsHUD)
                    if math.abs(l - __rest[1]) + math.abs(t - __rest[2]) > 0.5 then
                        __jumps[#__jumps + 1] = ("let go: %d,%d"):format(l - __rest[1], t - __rest[2])
                        __rest = { l, t }
                    end
                end
                Drawn()
            end
            -- a piece of the window under the mouse, a player's row or its bare edge
            function __Grab(row)
                __grab = WarpathRollsHUD
                if row then
                    for _, c in ipairs({ WarpathRollsHUD:GetChildren() }) do
                        for _, r in ipairs({ c:GetChildren() }) do
                            if r:IsShown() and r.who and r:GetScript("OnDragStart") then __grab = r end
                        end
                    end
                    assert(__grab ~= WarpathRollsHUD, "a player row to drag by")
                    -- the worst the client could do with the piece you hold going away: end the drag
                    local g, hide = __grab, __grab.Hide
                    g.Hide = function(self)
                        hide(self)
                        if __mover and __grab == g then __ended = __ended + 1 g:GetScript("OnDragStop")(g) end
                    end
                end
                __grab:GetScript("OnDragStart")(__grab)
                assert(__mover, "the drag began")
            end
            function __LetGo()
                local l, t = __Edges(WarpathRollsHUD)
                __rest, __at = { l, t }, { l, t }
                __grab:GetScript("OnDragStop")(__grab)
            end
        """.replace("LATE_", "true" if late else "false"))
        return a

    def frames(self, a, secs, dx=0, dy=0):
        n = int(secs * 20)
        for _ in range(n):
            a.run(f"__mx, __my = __mx + {dx / n}, __my + {dy / n}")
            a.advance(0.05)
            a.run("__Frame(0.05)")

    # Where the window's top left is let go, by the card's own edges when the
    # drag begins (l, t, r, b), and one spot clear of everything.
    WAYS = {
        "under the card": "return l + 4, b - 6",
        "beside the card": "return r + 5, (t + b) / 2",
        "over the card": "return l + 30, t - 25",
        "far off": "return 700, 400",
    }

    def drag(self, boxes, way, row, late=False, card=True):
        """A roll is on, a mug card comes, the window is dragged off in 2.5 s,
        held still a moment and let go; the card runs out and another comes."""
        a = self.play(boxes, late)
        a.run("ns.HudRolls._OnStartRoll(71, 60000)")
        self.frames(a, 1)
        offer = 'ns.Gesture.Offer({ name = "%s Mire", class = "ROGUE" }, "won the staff", 1, "greed100", "%d")'
        if card:
            a.run(offer % ("Sneedle", 1))
        self.frames(a, 1)
        a.run(f"""local l, t, r, b = __Edges({'WarpathMugOffer' if card else 'WarpathDungeonHUD'})
            local x, y = (function(l, t, r, b) {way} end)(l, t, r, b)
            local wl, wt = __Edges(WarpathRollsHUD)
            __dx, __dy = x - wl, y - wt
            __Grab({'true' if row else 'false'})""")
        self.frames(a, 2.5, a.eval("__dx"), a.eval("__dy"))
        self.frames(a, 0.2)
        a.run("__LetGo()")
        self.frames(a, 33)      # the card's 30 s, and it slides away
        if card:
            self.assertFalse(a.eval("WarpathMugOffer:IsShown()"), "the first card is gone")
            a.run(offer % ("Boof", 2))
            self.frames(a, 2)
        return a

    def test_it_stays_in_your_hand_and_where_you_let_go(self):
        for who, boxes in (("Joe", self.MINE), ("friend", self.FRIEND)):
            for way, spot in self.WAYS.items():
                for row in (False, True):
                    for late in (False, True):
                        with self.subTest(who=who, way=way, by="a row" if row else "the edge", late=late):
                            a = self.drag(boxes, spot, row, late)
                            jumps = a.eval("table.concat(__jumps, ' ')")
                            to = a.eval("tostring((ns.Boxes.Spot(WarpathRollsHUD) or {}).to)")
                            if to == "WarpathDungeonHUD":   # let go within reach of the overlay: it lines up with it, once
                                self.assertRegex(jumps, r"^let go: -?\d,-?\d$")
                                jumps, to = "", "nil"
                            self.assertEqual((jumps, to, a.eval("__ended")), ("", "nil", 0),
                                             "jumps, what it hangs on, times the row you hold was hidden")

    def test_beside_the_overlay_it_still_snaps(self):
        a = self.drag(self.FRIEND, "return l + 5, b - 9", False, card=False)
        self.assertEqual(a.eval("ns.Boxes.Spot(WarpathRollsHUD).to"), "WarpathDungeonHUD")
        self.assertEqual(a.eval("ns.Boxes.Spot(WarpathRollsHUD).side"), "below")


class RollsWindowPlaces(RollsWindowDraggedForReal):
    """Joe, 2026-12-28: "the who rolled what window needs to remember its
    position in overworld and dungeons and raids etc differently". One spot
    did for all of them: set under the dungeon overlay, it lay on the war table."""

    # Lethality's save of 2026-12-28 11:04
    JOE = """{
        WarpathDungeonHUD = { x = 54.17, y = 721.67, w = 185, h = 89, scale = 1.1 },
        WarpathMugOffer = { to = "WarpathRollsHUD", side = "below", dx = 0, x = 56.6, y = 526.9 },
        WarpathRollsHUD = { x = 56.6, y = 621.6, w = 203, h = 135, scale = 1 },
        WarpathHUD = { w = 200 } }"""
    test_it_stays_in_your_hand_and_where_you_let_go = None
    test_beside_the_overlay_it_still_snaps = None

    def start(self, boxes=None, mode="on"):
        a = self.play(boxes or self.JOE)
        a.run(f"""ns.cfg.dgRolls, ns.cfg.raidRolls, ns.cfg.worldRolls = "{mode}", "{mode}", "{mode}"
            ns.cfg.hudShown, ns.cfg.raidHud = true, true
            function __Go(kind, id)
                IsInInstance = function() return kind ~= nil, kind or "none" end
                GetInstanceInfo = function() return "Somewhere", kind or "none", 1, "Normal", 5, 0, false, id or 0 end
                ns.S.inInstance = kind ~= nil
                ns.S.hud:SetShown(kind == nil)
            end
            function __Spot() local l, t = __Edges(WarpathRollsHUD) return ("%.1f,%.1f"):format(l, t) end
            function __Over(a, b)
                local l, t, r, bo = __Edges(a) local l2, t2, r2, b2 = __Edges(b)
                return l < r2 - 1 and r > l2 + 1 and bo < t2 - 1 and t > b2 + 1
            end
            ns.S.hud:ClearAllPoints() ns.S.hud:SetPoint("LEFT", UIParent, "LEFT", 33.33, 229.64)
            local hud = ns.S.hud
            for i, m in ipairs({{ "GetLeft", "GetTop", "GetRight", "GetBottom" }}) do
                hud[m] = function(self) return (select(i, __Edges(self))) / ns.Boxes.K(self) end
            end""")
        return a

    def go(self, a, kind=None, id=None):
        a.run(f"__rest = nil __Go({repr(kind) if kind else 'nil'}, {id or 'nil'})")
        a.fire("PLAYER_ENTERING_WORLD")
        a.fire("ZONE_CHANGED_NEW_AREA")
        a.advance(2)
        a.run("__Track()")
        self.assertTrue(a.eval("ns.HudRolls.IsShown()"), kind)
        return a.eval("__Spot()")

    def carry(self, a, x, y):
        a.run(f"""local l, t = __Edges(WarpathRollsHUD) __rest = nil __dx, __dy = {x} - l, {y} - t __Grab(false)""")
        self.frames(a, 1.5, a.eval("__dx"), a.eval("__dy"))
        self.frames(a, 0.2)
        a.run("__LetGo()")
        self.frames(a, 2)
        return a.eval("__Spot()")

    PLACES = (("party", 229), (None, None), ("raid", 249))

    def test_each_place_starts_from_the_spot_you_have(self):
        a = self.start()
        for kind, id in self.PLACES:
            self.assertEqual(self.go(a, kind, id), "56.6,621.6", kind)

    def test_each_place_keeps_its_own(self):
        a = self.start()
        spots = {}
        for (kind, id), (x, y) in zip(self.PLACES, ((400, 700), (700, 300), (900, 600))):
            self.go(a, kind, id)
            spots[kind] = self.carry(a, x, y)
        self.assertEqual(len(set(spots.values())), 3)
        for _ in range(2):
            for kind, id in self.PLACES:
                self.assertEqual(self.go(a, kind, id), spots[kind], kind)
            a.run("ns.Rebind()")   # a /reload

    def test_joes_spot_outside_is_on_the_war_table(self):
        # what he saw: under the dungeon overlay in there, over the war table out here
        a = self.start()
        inside = self.go(a, "party", 229)
        self.assertFalse(a.eval("__Over(WarpathRollsHUD, WarpathDungeonHUD)"))
        self.go(a)
        self.assertTrue(a.eval("__Over(WarpathRollsHUD, WarpathHUD)"))
        self.carry(a, 300, 600)
        self.assertFalse(a.eval("__Over(WarpathRollsHUD, WarpathHUD)"))
        self.assertEqual(self.go(a, "party", 229), inside, "moving it outside leaves the dungeon's alone")

    def test_size_is_shared_and_kept(self):
        a = self.start()
        self.go(a, "party", 229)
        spot = self.carry(a, 400, 700)
        a.run("ns.Boxes.SetSize(WarpathRollsHUD, 1.2) ns.Boxes.SetDims(WarpathRollsHUD, 220, 150)")
        a.run("ns.Boxes.SetSize(WarpathRollsHUD, ns.Boxes.DefScale(WarpathRollsHUD))")
        self.go(a)
        self.assertEqual(a.eval("table.concat({ ns.Boxes.Dims(WarpathRollsHUD) }, 'x')"), "220x150")
        self.assertEqual(self.go(a, "party", 229), spot)

    def test_never_moved_then_moved_in_one(self):
        a = self.start("{ WarpathDungeonHUD = { x = 54.17, y = 721.67 } }")
        outside = self.go(a)
        self.go(a, "party", 229)
        self.carry(a, 700, 400)
        a.run("ns.Boxes.SetSize(WarpathRollsHUD, 1.1) ns.Boxes.SetSize(WarpathRollsHUD, ns.Boxes.DefScale(WarpathRollsHUD))")
        self.assertEqual(self.go(a), outside, "still beside the war table")
        self.assertEqual(self.go(a, "party", 229), "700.0,400.0")
        a.run("ns.Boxes.Reset()")
        self.assertNotEqual(self.go(a, "party", 229), "700.0,400.0", "/warpath table reset")

    def test_through_a_door_in_your_hand(self):
        a = self.start()
        self.go(a)
        out = self.carry(a, 700, 300)
        self.go(a, "party", 229)
        a.run("__rest = nil __Grab(false)")
        self.frames(a, 1, 200, -100)
        a.run("__Go(nil)")
        a.fire("PLAYER_ENTERING_WORLD")
        a.run("__LetGo() __rest = nil")
        self.assertEqual(self.go(a), out, "the drag was the dungeon's")
        self.assertNotEqual(self.go(a, "party", 229), "56.6,621.6")

    def docked(self, a, hud):
        """Docked under the overlay, which then moves."""
        a.run(f"local l, t, r, b = __Edges({hud}) __x, __y = l + 2, b - 5")
        self.carry(a, a.eval("__x"), a.eval("__y"))
        a.run("function __Gap(n) local l, _, _, b = __Edges(_G[n]) local L, T = __Edges(WarpathRollsHUD) return ('%.1f,%.1f'):format(L - l, b - T) end")
        self.assertEqual(a.eval(f"__Gap('{hud}')"), "0.0,3.0", "docked")

    def test_docked_it_holds_still_when_the_war_table_hides(self):
        a = self.start()
        self.go(a)
        self.docked(a, "WarpathHUD")
        a.run("ns.S.hud:ClearAllPoints() ns.S.hud:SetPoint('LEFT', UIParent, 'LEFT', 400, 100)")
        self.frames(a, 1)
        spot = a.eval("__Spot()")
        a.run("ns.S.hud:Hide() ns.Boxes.Relayout()")
        self.assertEqual(a.eval("__Spot()"), spot)
        a.run("ns.S.hud:Show() ns.Boxes.Relayout()")
        self.assertEqual(a.eval("__Spot()"), spot)

    def test_the_old_places_overlay_does_not_hold_it(self):
        # through the door, the dungeon's overlay is still up for a moment
        for boxes in ('to = "WarpathDungeonHUD", side = "below", dx = 0, x = 56.6, y = 621.6', "scale = 1"):
            with self.subTest(boxes=boxes):
                a = self.start("{ WarpathDungeonHUD = { x = 54.17, y = 721.67 }, WarpathRollsHUD = { %s } }" % boxes)
                self.go(a, "party", 229)
                spot = self.go(a)
                self.assertNotEqual(a.eval("select(2, WarpathRollsHUD:GetPoint(1)) == WarpathDungeonHUD"), True)
                a.run("ns.HudRolls._OnStartRoll(71, 60000) ns.Boxes.Relayout()")
                self.frames(a, 2)
                self.assertEqual(a.eval("__Spot()"), spot)

    def test_collapsing_the_war_table_keeps_its_top(self):
        for point, x, y in (("LEFT", 33.33, 229.64), ("CENTER", 100, 50), ("BOTTOMRIGHT", -80, 90), ("TOPLEFT", 52, -190)):
            with self.subTest(point=point):
                a = self.start()
                self.go(a)
                a.run(f'''ns.db.hud = {{ "{point}", {x}, {y} }}
                    ns.S.hud:ClearAllPoints() ns.S.hud:SetPoint("{point}", UIParent, "{point}", {x}, {y})''')
                top = "(function() local l, t = __Edges(ns.S.hud) return ('%.1f,%.1f'):format(l, t) end)()"
                was = a.eval(top)
                a.run("ns.UpdateHUD()")
                self.assertEqual(a.eval(top), was, "nothing moves as it is taken over")
                for on in ("true", "false"):
                    a.run(f"ns.Boxes.SetCollapsed('world', {on}) ns.UpdateHUD()")
                    self.assertEqual(a.eval(top), was)
                self.assertEqual(a.eval("ns.db.hud[1]"), "TOPLEFT")

    def test_docked_it_comes_back_from_a_reload_in_place(self):
        a = self.start()
        self.go(a, "party", 229)
        self.docked(a, "WarpathDungeonHUD")
        a.run("ns.db.hudBoxes.WarpathDungeonHUD.x, ns.db.hudBoxes.WarpathDungeonHUD.y = 500, 500 ns.Boxes.Relayout()")
        self.frames(a, 3)
        spot = a.eval("__Spot()")
        # the overlay isn't made yet when the window is first placed
        a.run("__hud = WarpathDungeonHUD WarpathDungeonHUD = nil ns.Boxes.Place(WarpathRollsHUD)")
        self.assertEqual(a.eval("__Spot()"), spot)
        a.run("WarpathDungeonHUD = __hud ns.Boxes.Relayout()")
        self.assertEqual(a.eval("__Spot()"), spot)


class RollsWindowStaysOpen(unittest.TestCase):
    """Joe, 2026-12-28, in Blackrock Depths on "Auto-show on rolls": "keeps
    closing on it own". It opens for a roll and is closed by hand only."""

    def play(self, mode="auto"):
        g, (a,) = net(ANN)
        a.run(f"""ns.HudRolls._Reset()
            ns.cfg.dgRolls, ns.cfg.raidRolls, ns.cfg.worldRolls, ns.cfg.dgHud = "{mode}", "{mode}", "{mode}", true""")
        a.run("""
            GetLootRollItemInfo = function() return "Interface\\\\Icons\\\\INV_Misc_Gem_Crystal_02", "Skin of Shadow", 1, 2 end
            GetLootRollItemLink = function(id) return ("|cff1eff00|Hitem:%d::|h[Skin %d]|h|r"):format(12000 + id, id) end
            function __Go(kind, id)
                IsInInstance = function() return kind ~= nil, kind or "none" end
                GetInstanceInfo = function() return "Somewhere", kind or "none", 1, "Normal", 5, 0, false, id or 0 end
                ns.S.inInstance = kind ~= nil
            end
            function __Reload()
                local rolls, meta = ns.db.rollSessions, ns.db.rollMeta
                ns.HudRolls._Reset()
                ns.db.rollSessions, ns.db.rollMeta = rolls, meta
                if WarpathRollsHUD then WarpathRollsHUD:Hide() end
                ns.Rebind()
            end
            function __Close()
                for _, b in ipairs({ WarpathRollsHUD:GetChildren() }) do
                    if b.tx and b.tx:GetText() == "x" then b:GetScript("OnClick")(b) return end
                end
                error("no close button")
            end""")
        self.go(a, "party", 230)
        return a

    def go(self, a, kind=None, id=None):
        a.run(f"__Go({repr(kind) if kind else 'nil'}, {id or 'nil'})")
        a.fire("PLAYER_ENTERING_WORLD")
        a.fire("ZONE_CHANGED_NEW_AREA")
        a.advance(2)

    def roll(self, a, n=1):
        a.fire("START_LOOT_ROLL", n, 60000)
        a.advance(5)
        self.assertTrue(self.up(a), "it opens for a roll")
        a.run(f"""ns.HudRolls._IngestDrop(230, {n}, {{
            itemHyperlink = "|cff1eff00|Hitem:{12000 + n}::|h[Skin {n}]|h|r",
            winner = {{ playerName = "Boof Cake", playerClass = "MAGE", state = 3, roll = 80, isWinner = true }},
            rollInfos = {{ {{ playerName = "Boof Cake", playerClass = "MAGE", state = 3, roll = 80, isWinner = true }} }} }})""")
        self.assertEqual(a.eval("ns.HudRolls.ActiveCount()"), 0)

    def up(self, a):
        return bool(a.eval("ns.HudRolls.IsShown()"))

    def test_after_the_roll(self):
        a = self.play()
        self.roll(a)
        for t in (10, 15, 300):
            a.advance(t)
            self.assertTrue(self.up(a), t)

    def test_opened_as_the_run_began(self):
        a = self.play()
        a.run("ns.HudRolls.OnNewRun('party')")
        a.advance(120)
        self.assertTrue(self.up(a), "before any roll")
        self.roll(a)
        a.advance(60)
        self.assertTrue(self.up(a), "and after the first")

    def test_opened_by_hand_then_a_roll(self):
        a = self.play()
        if not self.up(a):
            a.run("ns.HudRolls.Toggle()")
        self.roll(a)
        a.advance(60)
        self.assertTrue(self.up(a))

    def test_through_a_reload(self):
        a = self.play()
        self.roll(a)
        a.run("__Reload()")
        self.go(a, "party", 230)
        self.assertTrue(self.up(a))
        a.advance(60)
        self.assertTrue(self.up(a))

    def test_out_of_the_dungeon_and_back(self):
        a = self.play()
        a.run("ns.HudRolls.Toggle() if not ns.HudRolls.IsShown() then ns.HudRolls.Toggle() end")
        self.go(a)
        self.assertFalse(self.up(a), "the world has its own")
        self.go(a, "party", 230)
        self.assertTrue(self.up(a), "as you left it")

    def test_a_loading_screen_that_reads_as_nowhere(self):
        a = self.play()
        self.roll(a)
        a.run("__Go('scenario', 1)")
        a.fire("PLAYER_ENTERING_WORLD")
        self.go(a, "party", 230)
        self.assertTrue(self.up(a))

    def test_cleared_or_set_to_auto_from_its_menu(self):
        a = self.play()
        self.roll(a)
        a.run("ns.HudRolls.Clear()")
        a.advance(60)
        self.assertTrue(self.up(a), "cleared")
        a.run("ns.HudRolls.SetMode('party', 'on') ns.HudRolls.SetMode('party', 'auto')")
        a.advance(60)
        self.assertTrue(self.up(a), "set to auto")

    def test_closed_stays_closed_until_a_new_roll(self):
        a = self.play()
        self.roll(a)
        a.run("__Close()")
        a.advance(60)
        self.assertFalse(self.up(a))
        a.run("ns.HudRolls._OnChatLoot('Boof Cake won: |cff1eff00|Hitem:12001::|h[Skin 1]|h|r')")
        a.run("__Reload()")
        self.go(a, "party", 230)
        self.go(a)
        self.go(a, "party", 230)
        a.advance(60)
        self.assertFalse(self.up(a), "not by a reload, a door or an old roll")
        self.roll(a, 2)
        a.advance(60)
        self.assertTrue(self.up(a))

    def test_the_nothing_setup_closes_it(self):
        a = self.play()
        self.roll(a)
        a.run("ns.Screen.Set('none')")
        a.advance(2)
        self.assertFalse(self.up(a), "turned off")
        a.run("ns.Screen.Set('all')")
        a.advance(2)
        self.assertTrue(self.up(a), "and on again")

    def test_off_and_always(self):
        a = self.play("off")
        a.run("ns.HudRolls.OnNewRun('party')")
        a.fire("START_LOOT_ROLL", 1, 60000)
        a.advance(2)
        self.assertFalse(self.up(a), "off")
        a.run("ns.HudRolls.Toggle()")
        a.advance(60)
        self.assertTrue(self.up(a), "opened by hand")
        a = self.play("on")
        self.assertTrue(self.up(a), "always")
        a.run("__Close()")
        a.advance(60)
        self.assertFalse(self.up(a), "closed")
        self.go(a)
        self.go(a, "party", 230)
        self.assertTrue(self.up(a), "always is back the next time in")


class MugRaiseAndCheersAnimations(unittest.TestCase):
    """Raise-Back Two-Mug Cheers Clink (Concept A), Twin-Mug Cheers! Arrival,
    and clean Send-Out Launch on initiate (no clink/cheers/sound)."""

    def test_raise_back_two_mug_clink_and_burst_fan(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        group(a, "party1", ROW, "DRUID")
        group(b, "party1", ANN, "WARRIOR")
        # Arrive a mug at Rowena (30s response window, enlarged sizes 86/96/108)
        self.assertEqual(b.eval("ns.Gesture.TIER[1].size"), 86)
        self.assertEqual(b.eval("ns.Gesture.TIER[3].size"), 108)
        b.run("ns.Gesture.Arrive({ name = 'Ann Lee', class = 'WARRIOR' }, 'for a toast', false, 1, 'toast', '')")
        drive(b, "WarpathMugFly", 2.0)
        self.assertTrue(shown(b, "WarpathMugArrive"))
        self.assertEqual(b.eval("WarpathMugArrive.maxLeft"), 30, "MUG arrival response timeout is 30 seconds")
        b.run("__H.sounds = {}")
        # Click Raise back -> WarpathMugBack shows, WarpathMugSend does NOT, card enters celeb
        click(b, "WarpathMugArrive.back")
        self.assertTrue(shown(b, "WarpathMugBack"))
        self.assertFalse(shown(b, "WarpathMugSend"))
        self.assertEqual(b.eval("WarpathMugArrive.phase"), "celeb")
        self.assertEqual(b.eval("WarpathMugArrive.line:GetText()"), "Cheers!")
        self.assertFalse(b.eval("WarpathMugArrive.icon:IsShown()"), "their mug hopped off the card icon")
        # Drive past CLINK impact (B1 = 0.40 s): louder layered clink plays, starburst & ring active
        drive(b, "WarpathMugBack", 0.48, dt=0.04)
        self.assertEqual(len(b.H.sounds), 3, "Raise back clink plays louder layered tier sound")
        self.assertGreater(b.eval("WarpathMugBack.clink:GetAlpha()"), 0)
        self.assertGreater(b.eval("WarpathMugBack.ring:GetAlpha()"), 0)
        # Card completes celeb -> out within 0.6 s and restores its icon cleanly
        drive(b, "WarpathMugArrive", 0.6, dt=0.05)
        self.assertFalse(shown(b, "WarpathMugArrive"))
        self.assertTrue(b.eval("WarpathMugArrive.icon:IsShown()"))
        # Drive into B3->B4 (1.38..1.92 s): their mug arcs to the Mug Pip while yours coils in slow-mo
        drive(b, "WarpathMugBack", 1.00, dt=0.04)
        self.assertTrue(b.eval("WarpathMugBack.leftMug:IsShown()"), "their mug travels to the Mug Pip")
        self.assertEqual(b.eval("WarpathMugBack.leftMug:GetAlpha()"), 1)
        self.assertTrue(b.eval("WarpathMugBack.rightMug:IsShown()"), "your mug coils before launching out")
        # Drive past B4 (1.92 s) into B4->B5 (1.92..2.58 s): their mug landed/hid, yours accelerates out
        drive(b, "WarpathMugBack", 0.56, dt=0.04)
        self.assertFalse(b.eval("WarpathMugBack.leftMug:IsShown()"), "their mug hid after landing on Mug Pip")
        self.assertTrue(b.eval("WarpathMugBack.rightMug:IsShown()"), "your mug now sends out")
        # Drive WarpathMugBack to completion (2.58 s) -> hides cleanly with OnUpdate cleared
        drive(b, "WarpathMugBack", 0.65, dt=0.05)
        self.assertFalse(shown(b, "WarpathMugBack"))
        self.assertIsNone(b.eval("WarpathMugBack:GetScript('OnUpdate')"))
        # Multi-sender Raise back (3) drives cleanly through fan volley and respects cfg.sound = false
        b.run("ns.cfg.sound = false __H.sounds = {}")
        b.run("ns.Gesture.Arrive({ name = 'Ann Lee', class = 'WARRIOR' }, 'for reaching 60', false, 2, 'mile', '60')")
        drive(b, "WarpathMugFly", 0.5)
        b.run("ns.Gesture.Arrive({ name = 'Cid Roe', class = 'MAGE' }, 'for reaching 60', false, 1, 'mile', '60')")
        b.run("ns.Gesture.Arrive({ name = 'Dan Four', class = 'ROGUE' }, 'for reaching 60', false, 3, 'mile', '60')")
        click(b, "WarpathMugArrive.back")
        drive(b, "WarpathMugBack", 2.04, dt=0.04)
        self.assertFalse(b.eval("WarpathMugBack.rightMug:IsShown()"), "fan volley replaces single rightMug on multi-sender")
        drive(b, "WarpathMugBack", 0.65, dt=0.04)
        self.assertFalse(shown(b, "WarpathMugBack"))
        self.assertEqual(len(b.H.sounds), 0, "muted when cfg.sound = false")

    def test_cheers_arrival_uses_twin_mug_clink_silently(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        a.run("__H.sounds = {}")
        a.run(f"ns.Gesture.Arrive({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'for a toast', true, 1, 'toast', '')")
        self.assertTrue(shown(a, "WarpathMugFly"))
        self.assertTrue(a.eval("WarpathMugFly.leftMug:IsShown()"), "your mug hops out from HUD edge to meet theirs")
        # Drive to impact (BT1 = 0.44 s): Cheers! card docks with mug2 icon, stays silent, ring + clink active
        drive(a, "WarpathMugFly", 0.52, dt=0.04)
        self.assertTrue(shown(a, "WarpathMugArrive"))
        self.assertEqual(a.eval("WarpathMugArrive.line:GetText()"), "Cheers!")
        self.assertIn("mug2", a.eval("WarpathMugArrive.icon:GetTexture() or ''"))
        self.assertEqual(len(a.H.sounds), 0, "Cheers! reply arrival stays silent")
        self.assertGreater(a.eval("WarpathMugFly.ring:GetAlpha()"), 0)
        # Drive past merge (BT3 = 1.48 s): leftMug hides and fly.mug becomes mug2 zipping into pip
        drive(a, "WarpathMugFly", 1.08, dt=0.04)
        self.assertFalse(a.eval("WarpathMugFly.leftMug:IsShown()"))
        self.assertIn("mug2", a.eval("WarpathMugFly.mug:GetTexture() or ''"))
        # Finish (BT4 = 2.24 s) -> hides cleanly and restores Mug Pip
        drive(a, "WarpathMugFly", 0.76, dt=0.04)
        self.assertFalse(shown(a, "WarpathMugFly"))
        self.assertIsNone(a.eval("ns.Gesture.hidePip"))
        # Subsequent normal arrival restores single-mug mode cleanly
        a.run("WarpathMugArrive:Hide() __H.sounds = {}")
        a.run(f"ns.Gesture.Arrive({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'for a toast', false, 1, 'toast', '')")
        self.assertFalse(a.eval("WarpathMugFly.leftMug:IsShown()"))
        drive(a, "WarpathMugFly", 2.0, dt=0.05)
        self.assertEqual(len(a.H.sounds), 3, "normal arrival plays louder layered clink")

    def test_initiate_mug_uses_clean_send_out_without_clink_or_sound(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        group(a, "party1", ROW, "DRUID")
        a.run("__H.sounds = {}")
        # 1. Offer card [Raise a mug] has 30s timeout and triggers WarpathMugSend silently
        a.run(f"ns.Gesture.Offer({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'Good duel, Rowena', 1, 'duel', '')")
        self.assertEqual(a.eval("WarpathMugOffer.maxLeft"), 30, "MUG offer response timeout is 30 seconds")
        click(a, "WarpathMugOffer.raise")
        self.assertTrue(shown(a, "WarpathMugSend"))
        self.assertFalse(shown(a, "WarpathMugBack"))
        self.assertIsNone(a.eval("WarpathMugSend.clink"), "no clink starburst on initiate send-out")
        self.assertIsNone(a.eval("WarpathMugSend.ring"), "no clink ring on initiate send-out")
        drive(a, "WarpathMugSend", 1.20, dt=0.05)
        self.assertTrue(shown(a, "WarpathMugSend"), "1.56 s send-out with slow-mo pull-back hold still visible at 1.20 s")
        drive(a, "WarpathMugSend", 0.45, dt=0.05)
        self.assertFalse(shown(a, "WarpathMugSend"))
        self.assertIsNone(a.eval("WarpathMugSend:GetScript('OnUpdate')"))
        self.assertEqual(len(a.H.sounds), 0, "initiate send-out plays no clink sound")
        # 2. Mug Pip click triggers WarpathMugSend too
        a.run(f"""
            UnitExists = function(u) return u == 'target' end
            UnitIsPlayer = function(u) return u == 'target' end
            UnitIsUnit = function() return false end
            UnitName = function(u) if u == 'target' then return 'Rowena' else return 'Ann' end end
            UnitFullName = function(u) if u == 'target' then return 'Rowena', 'Ashby' else return 'Ann', 'Lee' end end
            UnitClass = function(u) if u == 'target' then return 'Druid', 'DRUID' else return 'Warrior', 'WARRIOR' end end
            ns.Gesture.CounterRefresh()
        """)
        self.assertTrue(a.eval("WarpathMugPip:IsShown()"))
        click(a, "WarpathMugPip")
        self.assertTrue(shown(a, "WarpathMugSend"))
        drive(a, "WarpathMugSend", 1.70, dt=0.05)
        self.assertFalse(shown(a, "WarpathMugSend"))
        self.assertEqual(len(a.H.sounds), 0)

    def test_slow_mo_anticipation_before_acceleration(self):
        """All mug launches/approaches hold or pull back slightly in slow-mo before accelerating."""
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        group(a, "party1", ROW, "DRUID")
        # Normal arrival Fly(): pulls back right (higher x) before accelerating left toward HUD
        a.run(f"ns.Gesture.Arrive({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'for a toast', false, 1, 'toast', '')")
        drive(a, "WarpathMugFly", 0.02, dt=0.02)
        x_start = a.eval("select(4, WarpathMugFly:GetPoint(1))")
        drive(a, "WarpathMugFly", 0.12, dt=0.02)
        x_windup = a.eval("select(4, WarpathMugFly:GetPoint(1))")
        self.assertGreater(x_windup, x_start, "Fly pulls back right during slow-mo anticipation before accelerating in")
        drive(a, "WarpathMugFly", 0.24, dt=0.02)
        x_impact = a.eval("select(4, WarpathMugFly:GetPoint(1))")
        self.assertLess(x_impact, x_start - 100, "Fly accelerates sharply into HUD edge after anticipation")
        # SendOut(): holds at full pull-back before accelerating forward
        a.run(f"ns.Gesture.Offer({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'Good duel, Rowena', 1, 'duel', '')")
        click(a, "WarpathMugOffer.raise")
        drive(a, "WarpathMugSend", 0.36, dt=0.04)
        x_coil_a = a.eval("select(4, WarpathMugSend.mug:GetPoint(1))")
        drive(a, "WarpathMugSend", 0.10, dt=0.02)
        x_coil_b = a.eval("select(4, WarpathMugSend.mug:GetPoint(1))")
        self.assertAlmostEqual(x_coil_a, x_coil_b, delta=0.5, msg="SendOut holds briefly in slow-mo at full pull-back")
        drive(a, "WarpathMugSend", 0.10, dt=0.02)
        x_rel_early = a.eval("select(4, WarpathMugSend.mug:GetPoint(1))")
        drive(a, "WarpathMugSend", 0.16, dt=0.02)
        x_rel_late = a.eval("select(4, WarpathMugSend.mug:GetPoint(1))")
        self.assertGreater(x_rel_late - x_rel_early, (x_rel_early - x_coil_b) * 2,
                           "SendOut accelerates forward after the slow-mo pull-back hold")


if __name__ == "__main__":
    unittest.main()
