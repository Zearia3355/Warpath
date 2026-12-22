#!/usr/bin/env python3
"""The guild sync's transport (guild-sync-plan.md, phase 0 and the sending
faults): who may whisper you, the one send queue (ns.Wire), history stamps,
nothing sent inside instances, the wire encoding and splitter, phase 0's
probes, and old guildmates still understanding everything sent.

    python tools/harness/test_sync_transport.py
    python tools/harness/test_sync_transport.py Queue Encoding

Raw bytes never cross into Python (lupa would decode them as UTF-8): byte
checks run inside Lua, and messages between two clients cross as hex.
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402


def lua_str(s):
    s = str(s)
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def set_roster(wow, names, offline=()):
    rows = ", ".join(
        f'{{ {lua_str(n)}, "Member", 60, "WARRIOR", "", "", offline = {"true" if n in offline else "false"} }}'
        for n in names)
    wow.run(f"__H.roster = {{ {rows} }}")
    wow.fire("GUILD_ROSTER_UPDATE")


def boot(name=None, roster=("Tester", "Ann Lee", "Bob Smith")):
    wow = Wow(player={"name": name} if name else None).login()
    wow.run("ns.cfg.share = true ns.cfg.shareHistory = true")
    if roster is not None:
        set_roster(wow, roster)
    return wow


def receive(wow, text, sender="Ann Lee", channel="GUILD"):
    wow.run(f"ns.OnComm('WARPATH', {lua_str(text)}, {lua_str(channel)}, {lua_str(sender)})")


def sent(wow, start=0, channel=None, target=None, kind=None):
    out = []
    for m in wow.sent[start:]:
        if channel and m["channel"] != channel:
            continue
        if target and m.get("target") != target:
            continue
        if kind and f"|{kind}|" not in m["msg"][:4]:
            continue
        out.append(m)
    return out


def gmarks(wow, mapID=1448):
    return int(wow.eval(f"#((ns.db.maps[{mapID}] or {{}}).gmarks or {{}})"))


# Cross messages between two harness clients as hex, so no byte is lost.
HEX = """
local function hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
"""


def outbox(wow, start, channel=None):
    """Messages `wow` sent from index start (1-based in Lua: start + 1), as
    (hex text, channel, target)."""
    n = int(wow.eval("#__H.sent"))
    out = []
    for i in range(start + 1, n + 1):
        m = wow.H.sent[i]
        if channel and m.channel != channel:
            continue
        h = wow.eval(f"(function() {HEX} return hex(__H.sent[{i}].msg) end)()")
        out.append((h, m.channel, m.target))
    return out, n


def deliver(wow, hexmsg, channel, sender):
    wow.run(f"""local h = {lua_str(hexmsg)}
        ns.OnComm('WARPATH', (h:gsub("..", function(x) return string.char(tonumber(x, 16)) end)), {lua_str(channel)}, {lua_str(sender)})""")


class Roster(unittest.TestCase):
    """Who may send what: whispers only from the guild roster; group members
    outside the guild are pinned but flagged."""

    def setUp(self):
        self.wow = boot()
        self.chat0 = len(self.wow.chat)

    def new_chat(self):
        return self.wow.chat[self.chat0:]

    def dropped(self):
        return int(self.wow.eval("ns.Roster.stats.dropped"))

    def layer(self, who):
        return int(self.wow.eval(f"""(function() local n = 0
            for _ in pairs(ns.GuildLayer(1448, "guildBattle", {lua_str(who)})) do n = n + 1 end return n end)()"""))

    def test_a_strangers_whispers_are_dropped(self):
        before = len(self.wow.sent)
        self.wow.run("ns.AddBattle(1448, 0.5, 0.5, 1)")
        receive(self.wow, "1|H|1|3.8.5", sender="Eve Stranger", channel="WHISPER")
        receive(self.wow, "1|B|1448|b|1|00a64", sender="Eve Stranger", channel="WHISPER")
        receive(self.wow, "1|K|1448|0.40|0.60", sender="Eve Stranger", channel="WHISPER")
        self.wow.advance(30)
        self.assertEqual(sent(self.wow, before, target="Eve Stranger"), [], "history sent to a stranger")
        self.assertEqual(self.layer("Eve Stranger"), 0, "a stranger's haze was filed")
        self.assertEqual(gmarks(self.wow), 0, "a stranger's whispered kill was pinned")
        self.assertFalse(any("Eve" in l for l in self.new_chat()), self.new_chat())
        self.assertEqual(self.dropped(), 3)
        n = len(self.wow.chat)
        self.wow.run('SlashCmdList.WARPATH("share status")')
        self.assertIn("whispers dropped from outside the guild: 3", " ".join(self.wow.chat[n:]))

    def test_a_guildmates_whispers_are_accepted(self):
        before = len(self.wow.sent)
        self.wow.run("ns.AddBattle(1448, 0.5, 0.5, 1)")
        receive(self.wow, "1|H|1|3.8.5", sender="Ann Lee", channel="WHISPER")
        receive(self.wow, "1|B|1448|b|1|00a64", sender="Ann Lee", channel="WHISPER")
        receive(self.wow, "1|K|1448|0.40|0.60", sender="Ann Lee", channel="WHISPER")
        self.wow.advance(30)
        self.assertTrue(sent(self.wow, before, target="Ann Lee", kind="B"), "no history for a guildmate")
        self.assertGreaterEqual(self.layer("Ann Lee"), 1)
        self.assertEqual(gmarks(self.wow), 1)
        self.assertEqual(self.dropped(), 0)

    def test_the_sync_entry_checks_too(self):
        self.wow.run('ns.Sync.OnMessage("1|B|1448|b|1|00a64", "Eve Stranger", "WHISPER")')
        self.assertEqual(self.layer("Eve Stranger"), 0)
        self.assertEqual(self.dropped(), 1)

    def test_whispers_wait_for_the_roster(self):
        wow = boot(roster=None)
        receive(wow, "1|B|1448|b|1|00a64", sender="Ann Lee", channel="WHISPER")
        receive(wow, "1|B|1448|b|1|00a64", sender="Eve Stranger", channel="WHISPER")
        layer = lambda who: int(wow.eval(f"""(function() local n = 0
            for _ in pairs(ns.GuildLayer(1448, "guildBattle", {lua_str(who)})) do n = n + 1 end return n end)()"""))
        self.assertEqual(layer("Ann Lee"), 0, "accepted before the roster loaded")
        self.assertEqual(int(wow.eval("ns.Roster.Held()")), 2)
        set_roster(wow, ["Tester", "Ann Lee"])
        self.assertEqual(layer("Ann Lee"), 1, "a guildmate's held whisper was lost")
        self.assertEqual(layer("Eve Stranger"), 0)
        self.assertEqual(int(wow.eval("ns.Roster.stats.dropped")), 1)

    def test_held_whispers_are_dropped_if_the_roster_never_comes(self):
        wow = boot(roster=None)
        receive(wow, "1|B|1448|b|1|00a64", sender="Ann Lee", channel="WHISPER")
        wow.advance(61)
        self.assertEqual(int(wow.eval("ns.Roster.Held()")), 0)
        self.assertEqual(int(wow.eval("ns.Roster.stats.dropped")), 1)

    def test_names_compare_without_spaces_dashes_or_case(self):
        self.assertTrue(self.wow.eval('ns.Roster.Known("annlee-")'))
        self.assertTrue(self.wow.eval('ns.Roster.Known("ANN LEE")'))
        self.assertEqual(self.wow.eval('ns.Roster.Find("ann lee")'), "Ann Lee")

    def test_a_party_kill_from_outside_the_guild_pins_but_is_flagged(self):
        receive(self.wow, "1|K|1448|0.40|0.60", sender="Pug Person", channel="PARTY")
        self.wow.advance(2.1)
        self.assertEqual(gmarks(self.wow), 1, "a group member's kill should still pin")
        self.assertTrue(any("Pug Person" in l for l in self.new_chat()), self.new_chat())
        self.assertTrue(self.wow.eval("ns.db.maps[1448].gmarks[1].ng"), "not flagged as outside the guild")
        self.assertFalse(self.wow.eval("ns.FromGuild(ns.db.maps[1448].gmarks[1])"))
        receive(self.wow, "1|D|1448|0.45|0.65|Aldric|0|1|", sender="Pug Person", channel="RAID")
        self.assertTrue(self.wow.eval("ns.db.maps[1448].gmarks[2].ng"))

    def test_guild_and_guildmates_party_kills_are_the_guilds(self):
        receive(self.wow, "1|K|1448|0.40|0.60", sender="Cid Roe", channel="GUILD")
        receive(self.wow, "1|K|1448|0.70|0.20", sender="Ann Lee", channel="PARTY")
        self.wow.advance(2.1)
        self.assertEqual(gmarks(self.wow), 2)
        for i in (1, 2):
            self.assertIsNone(self.wow.eval(f"ns.db.maps[1448].gmarks[{i}].ng"))
            self.assertTrue(self.wow.eval(f"ns.FromGuild(ns.db.maps[1448].gmarks[{i}])"))


class Queue(unittest.TestCase):
    """The one rate-aware send queue."""

    def setUp(self):
        self.wow = boot()

    def kill(self, x=0.4):
        self.wow.run(f"ns.Share('K', 1448, {x}, 0.6, nil, '|1|1|||||||Thrall')")

    def test_a_refused_send_is_retried_and_arrives(self):
        for refusal in ("3", "false", "11"):
            with self.subTest(refusal=refusal):
                wow = self.wow = boot()
                before = len(wow.sent)
                wow.run(f"__H.sendResults = {{ {refusal}, {refusal} }}")
                self.kill()
                self.assertEqual(sent(wow, before, kind="K"), [])
                self.assertEqual(int(wow.eval("#__H.refused")), 1)
                wow.advance(10)
                self.assertEqual(len(sent(wow, before, kind="K")), 1, "the refused kill never went out")
                self.assertEqual(int(wow.eval("ns.Wire.stats.refused")), 2)
                self.assertEqual(int(wow.eval("ns.Wire.Pending()")), 0)

    def test_a_permanent_refusal_is_counted_not_silent(self):
        self.wow.run("__H.sendResults = { 2 }")
        self.kill()
        self.assertEqual(int(self.wow.eval("ns.Wire.stats.dropped")), 1)
        self.assertEqual(int(self.wow.eval('ns.Wire.stats.why["invalid message"]')), 1)
        n = len(self.wow.chat)
        self.wow.run('SlashCmdList.WARPATH("share status")')
        self.assertIn("1 invalid message", " ".join(self.wow.chat[n:]))

    def test_offline_answer_drops_everything_for_that_guildmate(self):
        self.wow.run("ns.Wire.Hold(true)")
        for i in range(5):
            self.wow.run(f"ns.Wire.Send('1|B|1448|b|0|00a{i:02d}', 'WHISPER', 'Ann Lee', ns.Wire.BULK)")
        self.wow.run("__H.sendResults = { 12 } ns.Wire.Hold(false) ns.Wire.Pump()")
        self.assertEqual(int(self.wow.eval("ns.Wire.Pending('Ann Lee')")), 0)
        self.assertEqual(int(self.wow.eval('ns.Wire.stats.why["went offline"]')), 5)

    def test_the_roster_showing_offline_drops_what_waits(self):
        self.wow.run("ns.Wire.Hold(true)")
        self.wow.run("ns.Wire.Send('1|B|1448|b|0|00a64', 'WHISPER', 'Ann Lee', ns.Wire.BULK)")
        self.wow.run("ns.Wire.Send('1|B|1448|b|0|00a64', 'WHISPER', 'Bob Smith', ns.Wire.BULK)")
        set_roster(self.wow, ["Tester", "Ann Lee", "Bob Smith"], offline=("Ann Lee",))
        self.assertEqual(int(self.wow.eval("ns.Wire.Pending('Ann Lee')")), 0)
        self.assertEqual(int(self.wow.eval("ns.Wire.Pending('Bob Smith')")), 1)

    def test_no_player_named_drops_what_waits(self):
        self.wow.run("ns.Wire.Hold(true) ns.Wire.Send('1|B|1448|b|0|00a64', 'WHISPER', 'Ann Lee', ns.Wire.BULK)")
        self.wow.fire("CHAT_MSG_SYSTEM", "No player named 'Ann Lee' is currently playing.")
        self.assertEqual(int(self.wow.eval("ns.Wire.Pending()")), 0)

    def test_kills_go_before_history(self):
        before = len(self.wow.sent)
        self.wow.run("ns.Wire.Hold(true)")
        for i in range(20):
            self.wow.run(f"ns.Wire.Send('1|B|1448|b|0|00a{i:02d}', 'WHISPER', 'Ann Lee', ns.Wire.BULK)")
        self.kill()
        self.wow.run("ns.Wire.Hold(false) ns.Wire.Pump()")
        self.assertIn("|K|", sent(self.wow, before)[0]["msg"])

    def test_the_rate_holds_after_a_burst(self):
        self.wow.advance(60)  # past the login hellos: the dungeon one goes out 40 s in
        before = len(self.wow.sent)
        self.wow.run("ns.Wire.Spent()")
        self.wow.advance(30)  # a fresh burst
        mark = len(self.wow.sent)
        for i in range(60):
            self.wow.run(f"ns.Wire.Send('1|T|1448|0.5|0.{i:02d}', 'GUILD', nil, ns.Wire.LIVE)")
        burst = len(self.wow.sent) - mark
        self.assertEqual(burst, int(self.wow.eval("ns.Wire.BURST")))
        self.wow.advance(20)
        later = len(self.wow.sent) - mark - burst
        self.assertLessEqual(later, 21)
        self.assertGreaterEqual(later, 19)
        del before

    def test_bulk_leaves_room_for_a_live_kill(self):
        self.wow.run("ns.Wire.Spent()")
        self.wow.advance(30)
        for i in range(40):
            self.wow.run(f"ns.Wire.Send('1|B|1448|b|0|00a{i:02d}', 'WHISPER', 'Ann Lee', ns.Wire.BULK)")
        before = len(self.wow.sent)
        self.kill()
        self.assertEqual(len(sent(self.wow, before, kind="K")), 1, "history used up the burst a kill needs")

    def test_fair_between_two_recipients(self):
        before = len(self.wow.sent)
        self.wow.run("ns.Wire.Hold(true)")
        for who in ("Ann Lee", "Bob Smith"):
            for i in range(30):
                self.wow.run(f"ns.Wire.Send('1|B|1448|b|0|00a{i:02d}', 'WHISPER', {lua_str(who)}, ns.Wire.BULK)")
        self.wow.run("ns.Wire.Hold(false)")
        self.wow.advance(20)
        order = [m["target"] for m in sent(self.wow, before, channel="WHISPER")]
        self.assertGreaterEqual(len(order), 20)
        first = order[:20]
        self.assertLessEqual(abs(first.count("Ann Lee") - first.count("Bob Smith")), 1, first)

    def test_sightings_wait_behind_and_are_capped(self):
        self.wow.run("ns.Wire.Hold(true)")
        for i in range(15):
            self.wow.run(f"ns.Share('S', 1448, {0.05 * (i + 1):.2f}, 0.5)")
        self.assertEqual(int(self.wow.eval("ns.Wire.Count('S')")), 10)
        # live kills are never capped at 12 any more
        for i in range(30):
            self.kill(0.1 + i / 100)
        self.assertEqual(int(self.wow.eval("ns.Wire.Count('K')")), 30)

    def test_sharing_off_empties_the_queue(self):
        self.wow.run("ns.Wire.Hold(true)")
        self.kill()
        self.wow.run('SlashCmdList.WARPATH("share off")')
        self.assertEqual(int(self.wow.eval("ns.Wire.Pending()")), 0)


class Stamps(unittest.TestCase):
    """db.syncSent[to] advances only for history really sent."""

    def setUp(self):
        self.wow = boot()
        # 400 spots of battle haze on two maps: ten messages' worth
        self.wow.run("""for i = 0, 199 do
            ns.AddBattle(1448, 0.01 + (i % 40) * 0.024, 0.02 + math.floor(i / 40) * 0.04, 1)
            ns.AddBattle(1440, 0.01 + (i % 40) * 0.024, 0.02 + math.floor(i / 40) * 0.04, 1)
        end""")
        self.wow.advance(5)

    def stamp(self):
        return self.wow.eval('ns.db.syncSent and ns.db.syncSent["Ann Lee"]')

    def ask(self):
        receive(self.wow, "1|H|0|3.8.5", sender="Ann Lee", channel="GUILD")
        self.wow.advance(21)

    def test_nothing_sent_no_stamp(self):
        self.wow.run("ns.Wire.Hold(true)")
        self.ask()
        self.assertIsNone(self.stamp(), "stamped before anything was sent")
        self.wow.run('ns.Wire.DropTarget("Ann Lee", "went offline")')
        self.assertIsNone(self.stamp(), "stamped although the history was dropped")

    def test_stamp_follows_what_was_sent(self):
        before = len(self.wow.sent)
        self.wow.run("ns.Wire.Hold(true)")
        asked = float(self.wow.eval("time()"))
        self.ask()
        pieces = int(self.wow.eval("ns.Wire.Pending('Ann Lee')"))
        self.assertGreater(pieces, 2)
        self.wow.run("ns.Wire.Hold(false)")
        self.wow.run("ns.Wire.Pump()")  # part of it
        got = len(sent(self.wow, before, target="Ann Lee", kind="B"))
        self.assertGreater(got, 0)
        self.assertLess(got, pieces)
        self.assertLess(self.stamp(), asked, "stamped as if all of it went")
        self.wow.advance(pieces + 5)
        self.assertEqual(int(self.wow.eval("ns.Wire.Pending('Ann Lee')")), 0)
        self.assertGreaterEqual(self.stamp(), asked)

    def test_a_dropped_piece_is_sent_again_next_time(self):
        before = len(self.wow.sent)
        self.wow.run("ns.Wire.Hold(true)")
        self.ask()
        self.wow.run('ns.Wire.DropTarget("Ann Lee", "went offline") ns.Wire.Hold(false)')
        # Ann comes back and says hello again
        self.ask()
        self.wow.advance(60)
        cells = self.wow.eval(f"""(function() local n = 0
            for i = {before + 1}, #__H.sent do local m = __H.sent[i]
                if m.target == "Ann Lee" and m.msg:find("|B|", 1, true) then
                    n = n + (#select(6, strsplit("|", m.msg)) / 5) end end return n end)()""")
        self.assertGreaterEqual(int(cells), 400, "history dropped the first time never went out")


class Instances(unittest.TestCase):
    """Nothing is sent inside; kills wait for leaving; sightings are dropped."""

    def test_nothing_inside_and_kills_go_out_on_leaving(self):
        wow = boot()
        before = len(wow.sent)
        wow.run("__H.sendResults = { 3 }")  # the game is busy: the kill waits
        wow.run("ns.Share('K', 1448, 0.4, 0.6, nil, '|1|1|||||||Thrall')")
        wow.run("ns.Share('S', 1448, 0.2, 0.2)")
        wow.run("ns.Wire.Send('1|B|1448|b|0|00a64', 'WHISPER', 'Ann Lee', ns.Wire.BULK)")
        wow.H.instance = True
        wow.fire("PLAYER_ENTERING_WORLD", False, False)
        self.assertTrue(wow.eval("ns.S.inInstance"))
        inside = len(wow.sent)
        wow.advance(120)
        self.assertEqual(len(wow.sent), inside, [m["msg"] for m in wow.sent[inside:]])
        wow.H.instance = False
        wow.fire("PLAYER_ENTERING_WORLD", False, False)
        wow.advance(5)
        out = [m["msg"] for m in wow.sent[before:]]
        self.assertEqual(sum("|K|" in m for m in out), 1, out)
        self.assertEqual(sum("|S|" in m for m in out), 0, "a stale sighting went out after the instance")
        self.assertEqual(sum("|B|" in m for m in out), 1, out)

    def test_history_asked_for_while_inside_waits(self):
        wow = boot()
        wow.run("ns.AddBattle(1448, 0.5, 0.5, 1)")
        wow.advance(5)
        wow.run("ns.Wire.Hold(true)")
        receive(wow, "1|H|0|3.8.5", sender="Ann Lee", channel="GUILD")
        wow.advance(21)
        self.assertGreater(int(wow.eval("ns.Wire.Pending('Ann Lee')")), 0)
        wow.H.instance = True
        wow.fire("PLAYER_ENTERING_WORLD", False, False)
        wow.run("ns.Wire.Hold(false)")
        inside = len(wow.sent)
        wow.advance(60)
        self.assertEqual(len(wow.sent), inside)


class Encoding(unittest.TestCase):
    """Wire.Encode/Decode both ways for every byte, and the splitter."""

    def setUp(self):
        self.wow = boot()

    def lua(self, code):
        return self.wow.eval(f"(function() local W = ns.Wire {code} end)()")

    ALL = "local all = {} for b = 0, 255 do all[#all + 1] = string.char(b) end all = table.concat(all)"

    def test_every_byte_round_trips_in_both_encodings(self):
        for mode in ("escape", "b64"):
            with self.subTest(mode=mode):
                ok = self.lua(f"""{self.ALL}
                    W.MODE = "{mode}"
                    for cut = 0, 3 do -- every remainder of 3 for base 64
                        local s = all:sub(1, 256 - cut) .. all:reverse()
                        if W.Decode(W.Encode(s)) ~= s then return "round trip " .. cut end
                        for b = 0, 255 do
                            local one = string.char(b)
                            if W.Decode(W.Encode(one)) ~= one then return "byte " .. b end
                        end
                    end
                    local e = W.Encode(all)
                    if "{mode}" == "escape" and e:find("%z") then return "a zero byte went out" end
                    if "{mode}" == "b64" and e:find("[^%w%+/]") then return "base 64 outside its alphabet" end
                    W.MODE = "escape"
                    return "ok" """)
                self.assertEqual(ok, "ok")

    def test_escape_is_small(self):
        size = self.lua(f"""{self.ALL} return #W.EncodeEscape(all:rep(8))""")
        self.assertLessEqual(size, 256 * 8 * 1.01)
        self.assertGreater(self.lua(f"""{self.ALL} return #W.EncodeB64(all:rep(8))"""), 256 * 8 * 4 / 3 - 1)

    def test_more_unsafe_bytes_after_phase_0(self):
        ok = self.lua(f"""{self.ALL}
            W.SetUnsafe({{ 0, 10, 124, 115, 1 }})
            local e = W.EncodeEscape(all)
            for _, b in ipairs({{ 0, 10, 124, 115, 1 }}) do
                if e:find(string.char(b), 1, true) then W.SetUnsafe({{ 0 }}) return "byte " .. b .. " went out" end
            end
            local back = W.DecodeEscape(e)
            W.SetUnsafe({{ 0 }})
            return back == all and "ok" or "no round trip" """)
        self.assertEqual(ok, "ok")

    def test_malformed_text_decodes_to_nil_not_an_error(self):
        for text in ('"\\1"', '"ab\\1"', '"\\1!"'):
            self.assertIsNone(self.lua(f"return W.DecodeEscape({text})"), text)
        for text in ('"A"', '"A$=="', '"AB=C"', '"AB"'):  # "AB": stray bits
            self.assertIsNone(self.lua(f"return W.DecodeB64({text})"), text)
        self.assertEqual(self.lua('return W.DecodeB64("QQ")'), "A")

    LONG = '"1|E|" .. ("Theverylongguildnameofall"):rep(2) .. "|" .. "Aaaaaaaaaaaa Bbbbbbbbbbbb-" .. ("Realmname"):rep(3) .. "|9999999999|65535|"'

    def test_split_never_exceeds_255_and_each_piece_decodes_alone(self):
        for mode in ("escape", "b64"):
            with self.subTest(mode=mode):
                res = self.lua(f"""{self.ALL}
                    W.MODE = "{mode}"
                    local header = {self.LONG}
                    -- worst case for escaping: all zero bytes and escape bytes
                    for _, payload in ipairs({{ all:rep(9), ("\\0\\1"):rep(400), "x" }}) do
                        local msgs = assert(W.Split(header, payload))
                        local back = {{}}
                        for _, m in ipairs(msgs) do
                            if #m > 255 then W.MODE = "escape" return "too long: " .. #m end
                            if m:sub(1, #header) ~= header then W.MODE = "escape" return "header" end
                            local piece = W.Decode(m:sub(#header + 1))
                            if not piece then W.MODE = "escape" return "a piece didn't decode alone" end
                            back[#back + 1] = piece
                        end
                        if table.concat(back) ~= payload then W.MODE = "escape" return "pieces don't join up" end
                    end
                    W.MODE = "escape"
                    return "ok" """)
                self.assertEqual(res, "ok")

    def test_split_keeps_records_whole(self):
        for mode in ("escape", "b64"):
            with self.subTest(mode=mode):
                res = self.lua(f"""W.MODE = "{mode}"
                    local header = {self.LONG}
                    local recs = {{}}
                    for i = 1, 300 do -- 8 to 12 bytes each, every byte value in turn
                        local r = {{}}
                        for k = 1, 8 + i % 5 do r[k] = string.char((i * 7 + k * 31) % 256) end
                        recs[i] = string.char(#r) .. table.concat(r, "", 2)
                    end
                    local msgs = assert(W.Split(header, recs))
                    local i = 1
                    for _, m in ipairs(msgs) do
                        if #m > 255 then W.MODE = "escape" return "too long: " .. #m end
                        local piece = W.Decode(m:sub(#header + 1))
                        local at = 1
                        while at <= #piece do
                            local len = piece:byte(at)
                            if piece:sub(at, at + len - 1) ~= recs[i] then W.MODE = "escape" return "record " .. i .. " cut" end
                            at, i = at + len, i + 1
                        end
                    end
                    W.MODE = "escape"
                    if i ~= 301 then return "records lost: " .. (301 - i) end
                    if #msgs > 40 then return "pieces too small: " .. #msgs end
                    return "ok" """)
                self.assertEqual(res, "ok")

    def test_split_refuses_what_cannot_fit(self):
        self.assertIsNone(self.lua('return W.Split(("h"):rep(252), "abc")'))
        self.assertIsNone(self.lua('return W.Split("1|E|", { ("r"):rep(260) })'))


class Probes(unittest.TestCase):
    """Phase 0: bytetest, ratetest, timetest, and guildmates' answers."""

    def setUp(self):
        self.a = boot()
        self.b = boot("Ann Lee")
        self.a_at, self.b_at = int(self.a.eval("#__H.sent")), int(self.b.eval("#__H.sent"))

    def lines(self, wow, word):
        return [l for l in wow.chat if word in l]

    def pump(self, seconds, mangle=None):
        """Run both clients, echoing A's guild messages back to A and passing
        whispers between them."""
        for _ in range(int(seconds * 2)):
            out, self.a_at = outbox(self.a, self.a_at)
            for h, ch, to in out:
                if ch == "GUILD":
                    deliver(self.a, mangle(h) if mangle else h, "GUILD", "Tester")
                elif to == "Ann Lee":
                    deliver(self.b, h, "WHISPER", "Tester")
            out, self.b_at = outbox(self.b, self.b_at)
            for h, ch, to in out:
                if ch == "WHISPER" and to == "Tester":
                    deliver(self.a, h, "WHISPER", "Ann Lee")
            self.a.advance(0.5)
            self.b.advance(0.5)

    def test_bytetest_over_the_guild_echo(self):
        self.a.run('SlashCmdList.WARPATH("share bytetest")')
        self.pump(40)
        t = "WarpathGlobal.syncProbe.bytes.guild"
        self.assertEqual(int(self.a.eval(f"{t}.intact")), 255)
        self.assertEqual(int(self.a.eval(f"{t}.back")), 16)
        line = self.lines(self.a, "bytetest:")[-1]
        self.assertIn("guild echo 16 of 16 back, 255 of 255 bytes intact", line)

    def test_bytetest_names_a_byte_that_changes(self):
        # the guild channel turns "|" (7c) into "!" (21): the line says 124
        def mangle(h):
            b = bytes.fromhex(h)
            if not b.startswith(b"1|P|b|"):
                return h
            head = b.split(b"|", 5)
            return (b"|".join(head[:5]) + b"|" + head[5].replace(b"|", b"!")).hex()
        self.a.run('SlashCmdList.WARPATH("share bytetest")')
        self.pump(40, mangle)
        self.assertIn("changed: 124", self.lines(self.a, "bytetest:")[-1])
        self.assertEqual(int(self.a.eval("WarpathGlobal.syncProbe.bytes.guild.intact")), 254)

    def test_bytetest_by_whisper_is_answered(self):
        self.a.run('SlashCmdList.WARPATH("share bytetest ann lee")')
        self.pump(60)
        self.assertEqual(int(self.a.eval("WarpathGlobal.syncProbe.bytes.whisper.intact")), 255)
        self.assertEqual(self.a.eval("WarpathGlobal.syncProbe.bytes.to"), "Ann Lee")
        self.assertIn("whisper to Ann Lee 16 of 16 back, 255 of 255 bytes intact", self.lines(self.a, "bytetest:")[-1])

    def test_answers_are_rate_limited(self):
        b_at = len(self.b.sent)
        for i in range(60):
            receive(self.b, f"1|P|t|{i}", sender="Tester", channel="WHISPER")
        self.b.advance(120)
        answers = [m for m in self.b.sent[b_at:] if m["msg"].startswith("1|P|u|")]
        self.assertEqual(len(answers), 20)
        # and a stranger gets none at all
        b_at = len(self.b.sent)
        receive(self.b, "1|P|t|99", sender="Eve Stranger", channel="WHISPER")
        self.b.advance(5)
        self.assertEqual(self.b.sent[b_at:], [])

    def test_a_guild_piece_from_someone_else_is_not_answered(self):
        b_at = len(self.b.sent)
        receive(self.b, "1|P|b|1|1|abc", sender="Tester", channel="GUILD")
        self.b.advance(5)
        self.assertEqual(self.b.sent[b_at:], [])

    def test_ratetest_records_the_limit(self):
        # the client lets 10 through, then one a second
        self.a.run("""local n = 0
            local real = C_ChatInfo.SendAddonMessage
            local last = GetTime()
            local tokens = 10
            C_ChatInfo.SendAddonMessage = function(...)
                tokens = math.min(10, tokens + (GetTime() - last)) last = GetTime()
                if tokens < 1 then return 3 end
                tokens = tokens - 1
                return real(...)
            end""")
        self.a.run('SlashCmdList.WARPATH("share ratetest")')
        self.a.advance(30)
        t = "WarpathGlobal.syncProbe.rate"
        self.assertEqual(int(self.a.eval(f"{t}.burstOk")), 10)
        self.assertEqual(int(self.a.eval(f"{t}.firstRefused")), 11)
        self.assertAlmostEqual(float(self.a.eval(f"{t}.rate")), 1.0, delta=0.15)
        line = self.lines(self.a, "ratetest:")[-1]
        self.assertIn("burst 10 of 25 accepted (refused from #11)", line)
        self.assertIn("refusal codes 3", line)
        self.assertFalse(self.a.eval("ns.Wire.held"), "the queue stayed held after the test")

    def test_timetest_alone_and_with_a_guildmate(self):
        self.a.run('SlashCmdList.WARPATH("share timetest")')
        self.assertIn("GetServerTime yes, server minus your PC clock +0 s", self.lines(self.a, "timetest:")[-1])
        self.b.H.now = self.b.H.now + 3  # Ann's server clock reads 3 s ahead
        self.a.run('SlashCmdList.WARPATH("share timetest Ann Lee")')
        self.pump(5)
        line = self.lines(self.a, "timetest:")[-1]
        self.assertIn("Ann Lee's server time +3 s from yours", line)
        self.assertTrue(self.a.eval("WarpathGlobal.syncProbe.time.answered"))

    def test_timetest_without_server_time(self):
        self.a.run("GetServerTime = nil")
        self.a.run('SlashCmdList.WARPATH("share timetest")')
        self.assertIn("GetServerTime missing", self.lines(self.a, "timetest:")[-1])

    def test_status_shows_the_queue_and_the_last_probes(self):
        self.a.run('SlashCmdList.WARPATH("share timetest")')
        n = len(self.a.chat)
        self.a.run('SlashCmdList.WARPATH("share status")')
        said = " ".join(self.a.chat[n:])
        self.assertIn("send queue: 0 waiting", said)
        self.assertIn("guild roster loaded", said)
        self.assertIn("timetest: GetServerTime yes", said)

    def test_a_stranger_is_refused_as_a_target(self):
        self.a.run('SlashCmdList.WARPATH("share bytetest Eve Stranger")')
        self.assertIn("isn't on your guild roster", self.a.chat[-1])


class OldGuildmates(unittest.TestCase):
    """A guildmate on 3.8.5: its messages still pin and print here, and
    nothing this version sends (outside phase 0's commands) is anything it
    can't read, but the dungeon records (1|U|, since 3.9.0): it counts one
    as malformed and does nothing else with it."""

    @classmethod
    def setUpClass(cls):
        from render import addon_from_ref
        cls.old_dir = addon_from_ref("3.8.5")

    def old(self):
        wow = Wow(player={"name": "Ann Lee"}, addon_dir=self.old_dir).login()
        wow.run("ns.cfg.share = true ns.cfg.shareHistory = true")
        return wow

    def test_old_kills_and_deaths_still_pin_and_print(self):
        new = boot(roster=None)  # guild channel messages never wait for the roster
        old = self.old()
        at = len(old.sent)
        old.run("ns.Share('K', 1448, 0.4, 0.6, nil, '|1|1|||||||Thrall|SHAMAN')")
        old.run("ns.Share('D', 1448, 0.45, 0.65, nil, 'Aldric|0|1|')")
        old.advance(3)
        for h, ch, _ in outbox(old, at)[0]:
            deliver(new, h, ch, "Ann Lee")
        new.advance(3)
        self.assertEqual(gmarks(new), 2)
        self.assertEqual(sum("Ann Lee" in l for l in new.chat), 2, new.chat)

    def test_everything_sent_is_readable_by_3_8_5(self):
        new = boot()
        new.run("ns.AddBattle(1448, 0.5, 0.5, 1) ns.AddBattle(1440, 0.3, 0.3, 1)")
        new.advance(5)
        at = len(new.sent)
        new.run("ns.Share('K', 1448, 0.4, 0.6, nil, '|1|1|||||||Thrall|SHAMAN')")
        new.run("ns.Share('D', 1448, 0.45, 0.65, nil, 'Aldric|0|1|')")
        new.run("ns.Share('S', 1448, 0.2, 0.2)")
        new.run("ns.Share('T', 1448, 0.3, 0.3, true)")
        new.run("ns.Sync.Hello(false)")
        receive(new, "1|H|1|3.8.5", sender="Ann Lee", channel="GUILD")  # she asks for history
        new.advance(40)
        out = outbox(new, at)[0]
        kinds = {bytes.fromhex(h)[:4] for h, _, _ in out}
        self.assertEqual(kinds, {b"1|K|", b"1|D|", b"1|S|", b"1|T|", b"1|H|", b"1|B|", b"1|U|"}, kinds)
        old = self.old()
        for h, ch, _ in out:
            deliver(old, h, ch, "Tester")
        old.advance(5)
        n = len(old.chat)
        old.run("ns.DiagStatus()")
        diag = " ".join(old.chat[n:])
        records = sum(bytes.fromhex(h)[:4] == b"1|U|" for h, _, _ in out)
        self.assertIn(f" {records} malformed", diag)  # the records, and nothing else
        self.assertIn("0 errors", diag)
        self.assertEqual(gmarks(old), 2)
        self.assertGreater(int(old.eval("""(function() local n = 0
            for _ in pairs(ns.GuildLayer(1448, "guildBattle", "Tester")) do n = n + 1 end return n end)()""")), 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
