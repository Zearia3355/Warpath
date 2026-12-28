"""Break each exchange feature in a copy of the addon and check its test in
test_sync_exchange.py fails (docs/testing.md: prove it can fail).

    python tools/harness/mutate_exchange.py              # every mutation
    python tools/harness/mutate_exchange.py "busy"       # one, by name

A mutation is (name, file, old text, new text, test). "old FoldBefore"
puts back the first wave's fold (sessions at once, not fixed weeks), taken
from git, to show the identical-folds test catches the bug it fixes.
"""
import os, re, shutil, subprocess, sys, tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
BASE = "4e33a76"  # guild-sync before the exchange


def old_fold_before():
    src = subprocess.run(["git", "-C", str(REPO), "show", f"{BASE}:Log.lua"], capture_output=True, text=True,
                         check=True).stdout
    a = src.index("function Log.FoldBefore(cutoff)")
    b = src.index("\nend\n", a) + 5
    return src[a:b]


def new_fold_before(src):
    a = src.index("function Log.FoldBefore(cutoff)")
    b = src.index("\nend\n", a) + 5
    return src[a:b]


M = [
    ("live filed", "Exchange.lua", "    if not Log.Active() then return nil end\n    if tag ~= MyTag()", "    do return nil end\n    if tag ~= MyTag()", "Live.test_a_live_kill_is_filed_by_identity_and_stamps_its_pin"),
    ("guild only", "Exchange.lua", 'if channel ~= "GUILD" or ns.Roster.Known(sender) ~= true then return nil end', "if ns.Roster.Known(sender) ~= true then return nil end", "Live.test_party_or_raid_never_files"),
    ("filed before the dup check", "Share.lua", "    local liveId\n    if Ex and (", '    local liveId\n    if Ex and not dupSeen[sender .. "\\031" .. text] and channel ~= "PARTY" and (', "Live.test_the_guild_copy_files_even_when_the_party_copy_came_first"),
    ("dup by identity", "Log.lua", "        elseif Held(o, session, num) then", "        elseif false then", "Live.test_the_same_event_live_from_its_maker_and_from_a_relayer_counts_once"),
    ("kill identity", "Record.lua", "kfields .. ns.Exchange.LiveFields(ls, ln)", "kfields", "Recording.test_a_real_kill_goes_out_with_its_identity"),
    ("death identity", "Record.lua", "nil, fields .. ns.Exchange.LiveFields(ls, ln)", "nil, fields", "Recording.test_a_real_death_goes_out_with_its_identity"),
    ("three replies", "Exchange.lua", "if (heard[k] or 0) >= Ex.REPLIES then", "if false then", "Hello.test_a_hello_draws_at_most_three_replies_from_a_hundred"),
    ("reply waits", "Exchange.lua", "C_Timer.After(Rand(Ex.REPLY_MIN, Ex.REPLY_MAX), function() Reply(sender, k, h) end)", "Reply(sender, k, h)", "Hello.test_a_reply_waits_one_to_eight_seconds"),
    ("same fingerprint stops", "Exchange.lua", "if c.fp == mine then same = true", "if false then same = true", "Hello.test_equal_holdings_exchange_nothing_past_the_hello_whatever_each_folded"),
    ("fingerprint covers folds", "Log.lua", "        for i = 1, cv[2] do FpAdd(c, o, cv[1], i, 1) end", "", "Hello.test_equal_holdings_exchange_nothing_past_the_hello_whatever_each_folded"),
    ("hello closes", "Exchange.lua", "if h.cs > 0 and h.cl > 0 then Log.Close(Log.Key(sender, h.install), h.cs, h.cl) end", "", "Hello.test_a_hello_closes_the_session_it_names"),
    ("open never folds", "Log.lua", "        if not last then return nil end", "        if not last then last = 0 for n in pairs(recs) do if n > last then last = n end end end", "Hello.test_a_hello_closes_the_session_it_names"),
    ("relayer serves", "Exchange.lua", "local _, capped = Serve(sender, list, Ex.MAX_MSGS)", "local capped = false", "Relay.test_b_gets_as_events_through_c"),
    ("asker gives", "Exchange.lua", "    Serve(sender, give, Ex.MAX_MSGS)\n", "\n", "Relay.test_a_long_online_player_gets_what_the_asker_holds"),
    ("holes wanted", "Log.lua", "local r = Minus(runs, o and o.sess[session] and Runs(o.sess[session]) or nil)", "local r = (o and o.sess[session]) and {} or runs", "Relay.test_holes_are_reported_and_filled"),
    ("newest first", "Log.lua", "if (a.session or 0) ~= (b.session or 0) then return (a.session or 0) > (b.session or 0) end", "if (a.session or 0) ~= (b.session or 0) then return (a.session or 0) < (b.session or 0) end", "Relay.test_newest_first_then_a_second_request_leaves_none"),
    ("second request", "Exchange.lua", "ROUNDS = 3,", "ROUNDS = 1,", "Relay.test_newest_first_then_a_second_request_leaves_none"),
    ("per-request cap", "Exchange.lua", "MAX_MSGS = 60,", "MAX_MSGS = 400,", "Relay.test_newest_first_then_a_second_request_leaves_none"),
    ("folds wanted", "Log.lua", "                want[#want + 1] = { key = key, n = t.n, id = t.id, fold = true }\n", "", "Relay.test_a_fold_is_sent_where_detail_cant_be"),
    ("busy", "Exchange.lua", "    return serving and serving.key ~= k and GetTime() - serving.at < Ex.SERVE_MAX", "    return false", "Relay.test_a_busy_relayer_refuses_and_the_asker_moves_on"),
    ("next on refusal", "Exchange.lua", "if r.state == \"asked\" then stats.refused = stats.refused + 1 Choose(r) end", "if r.state == \"asked\" then stats.refused = stats.refused + 1 end", "Relay.test_a_busy_relayer_refuses_and_the_asker_moves_on"),
    ("lost pushed", "Exchange.lua", "        if s < h.session and s > h.cs then", "        if false then", "LostSessions.test_a_crashed_session_comes_back_from_a_guildmate"),
    ("adopted closes", "Log.lua", "        CloseOwn(cur)\n        pcall(Log.NoteRoster)", "        pcall(Log.NoteRoster)", "LostSessions.test_a_crashed_session_comes_back_from_a_guildmate"),
    ("own events asked", "Exchange.lua", "    if #Ranges() == 0 then return end\n    if asked[k]", "    do return end\n    if asked[k]", "LostSessions.test_own_events_are_asked_of_their_maker"),
    ("circle dropped", "Exchange.lua", "    if tag ~= MyTag() then stats.circle = stats.circle + 1 return end\n    stats.got = stats.got + 1\n    local k = NameKey(sender)\n    if kind", "    stats.got = stats.got + 1\n    local k = NameKey(sender)\n    if kind", "Circles.test_another_circles_message_is_dropped_and_counted"),
    ("nothing sent inside", ["Share.lua", "Exchange.lua"], ["Next(S.inInstance)",
        "local function Active() return Log.Active() and not S.inInstance end"], ["Next(false)",
        "local function Active() return Log.Active() end"], "Instances.test_nothing_is_sent_inside_and_the_exit_hello_fires_once"),
    ("exit hello", "Events.lua", "if was == true and ns.Exchange and not open then ns.Exchange.OnLeaveInstance() end", "", "Instances.test_leaving_without_a_battleground_match_says_hello_at_once"),
    ("exit hello once", "Exchange.lua", "if not Log.Active() or GetTime() - lastExit < Ex.EXIT_GAP then return end", "if not Log.Active() then return end", "Instances.test_nothing_is_sent_inside_and_the_exit_hello_fires_once"),
    ("old clients get whispers only", "Exchange.lua", 'Wire().Send(msg, to and "WHISPER" or "GUILD", to,', 'Wire().Send(msg, "GUILD", nil,', "OldGuildmates.test_a_3_8_5_guildmate_gets_nothing_it_cant_read_and_still_pins"),
    ("old FoldBefore", "Log.lua", None, None, "Folding.test_folding_on_different_days_gives_identical_folds_past_the_top_50"),
    ("short own name: replies", "Log.lua", 'first = a .. " " .. b', "first = a", "ForeverNames.test_a_hello_round_sees_its_own_replies_and_catches_up"),
    ("short own name: yours back", "Log.lua", 'first = a .. " " .. b', "first = a", "ForeverNames.test_your_own_events_relayed_back_are_yours"),
    ("short own name: one identity", "Log.lua", 'first = a .. " " .. b', "first = a", "ForeverNames.test_a_live_copy_and_a_relayed_copy_are_one_identity"),
    ("status relayer", "Exchange.lua", "stats.last, stats.relayer, stats.rounds = time(), sender, stats.rounds + 1", "stats.last, stats.relayer, stats.rounds = time(), nil, stats.rounds + 1", "Status.test_status_has_the_figures"),
]

only = sys.argv[1:]
bad = 0
for name, f, old, new, test in M:
    if only and name not in only:
        continue
    d = Path(tempfile.mkdtemp(prefix="wp-mutx-"))
    for p in REPO.iterdir():
        if p.suffix in (".lua", ".toc"):
            shutil.copy(p, d / p.name)
    shutil.copytree(REPO / "Libs", d / "Libs")
    if old is None:
        src = (d / f).read_text(encoding="utf-8")
        old, new = new_fold_before(src), old_fold_before()
    files, olds, news = ([f], [old], [new]) if isinstance(f, str) else (f, old, new)
    missing = False
    for ff, o, n in zip(files, olds, news):  # several guards broken together
        src = (d / ff).read_text(encoding="utf-8")
        if src.count(o) < 1:
            missing = True
            break
        (d / ff).write_text(src.replace(o, n, 1), encoding="utf-8")
    if missing:
        print(f"!! {name}: pattern not found")
        bad += 1
        continue
    env = dict(os.environ, WARPATH_LOG_ADDON=str(d))
    r = subprocess.run([sys.executable, str(REPO / "tools/harness/test_sync_exchange.py"), test], env=env,
                       capture_output=True, text=True)
    failed = r.returncode != 0
    print(("ok  " if failed else "!!  ") + f"{name}: {test} {'fails' if failed else 'STILL PASSES'}")
    bad += 0 if failed else 1
    shutil.rmtree(d, ignore_errors=True)
print("all mutations caught" if not bad else f"{bad} not caught")
sys.exit(1 if bad else 0)
