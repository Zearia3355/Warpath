"""Break each guild-log feature in a copy of the addon and check its test in
test_log.py fails (CLAUDE.md: prove each new test can fail).

    python tools/harness/mutate_log.py            # every mutation
    python tools/harness/mutate_log.py "dup check"  # one, by name
"""
import os, shutil, subprocess, sys, tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
T = "__main__."
M = [
    ("dup check", "Log.lua", "        elseif Held(o, session, num) then", "        elseif false then", "NoDoubleCounts.test_the_same_event_live_from_its_maker_and_from_a_relayer_counts_once"),
    ("time refusal", "Log.lua", "        if t > now + Log.AHEAD then", "        if false then", "Time.test_an_event_dated_ahead_is_refused"),
    ("server time", "Log.lua", "    local ok, t = pcall(GetServerTime)", "    local ok, t = false", "Time.test_event_times_are_server_time"),
    ("daily cap", "Log.lua", "        elseif (o.perDay[day] or 0) >= Log.DAY_CAP then", "        elseif false then", "Limits.test_the_daily_cap"),
    ("circle check", "Log.lua", "    if circle ~= cur.id then", "    if false then", "Circles.test_two_guilds_on_one_account_never_meet"),
    ("circle id has the guild", "Log.lua", '"guild:" .. (UnitFactionGroup("player") or "Neutral") .. ":" .. name', '"guild:" .. (UnitFactionGroup("player") or "Neutral") .. ":"', "Circles.test_two_guilds_on_one_account_never_meet"),
    ("wait for the roster", "Log.lua", 'and type(n) == "number" and n > 0 then', "then", "Circles.test_a_late_guild_files_nothing_early"),
    ("no-guild wait", "Log.lua", "if state.noGuild >= 3 and", "if state.noGuild >= 0 and", "Circles.test_a_moment_without_a_guild_hides_nothing"),
    ("rename carries", "Log.lua", "RENAME_SHARE = 0.5,", "RENAME_SHARE = 2,", "Circles.test_a_renamed_guild_keeps_its_log"),
    ("rename needs half", "Log.lua", "RENAME_SHARE = 0.5,", "RENAME_SHARE = 0,", "Circles.test_a_different_guild_doesnt_take_the_old_log"),
    ("session from login", "Log.lua", "if state.num == 0 then state.session = Now() end", "if state.num == 0 then state.session = 1795400000 end", "Identity.test_a_crash_after_live_sends_gives_a_new_session_and_no_collision"),
    ("session from login (backup)", "Log.lua", "if state.num == 0 then state.session = Now() end", "if state.num == 0 then state.session = 1795400000 end", "Identity.test_a_restored_backup_never_reuses_a_session"),
    ("session bump", "Log.lua", "for s in pairs(o.sess) do if s >= state.session then state.session = s + 1 end end", "", "Identity.test_a_clock_gone_back_doesnt_reuse_a_session"),
    ("install kept", "Log.lua", 'if type(g.log.install) ~= "string" then', "if true then", "Identity.test_the_install_id_is_kept_account_wide"),
    ("level clamp", "LogPack.lua", "return math.min(floor(lv), 62) + 1", "return floor(lv) + 1", "Packing.test_fields_at_their_limits_come_back"),
    ("corrupt people", "Log.lua", 'if people and people ~= "" then ppl = P.SplitPeople(people) end', 'if people and people ~= "" then ppl = P.SplitPeople(people) or {} end', "Packing.test_a_cut_or_corrupted_message_is_refused_without_an_error"),
    ("record validated", "Log.lua", 'if ver == P.EV and not P.Unpack(text, session) then', "if false then", "Packing.test_a_cut_or_corrupted_message_is_refused_without_an_error"),
    ("unknown left out", "Log.lua", "            if e and not e.unknown then\n                if not t.first", "            if e then\n                if not t.first", "Packing.test_an_unknown_version_is_kept_passed_on_unchanged_and_left_out"),
    ("shared left out of lands", "Log.lua", "                    if e.shared then t.ks = t.ks + 1\n                    else", "                    if e.shared then t.ks = t.ks + 1 end do", "NoDoubleCounts.test_a_kill_three_guildmates_share_counts_once_in_guild_totals"),
    ("pins of logged mates", "Ledger.lua", "                and not logged[Norm(p.from)] and not (p.full and logged[Norm(p.full)]) then", "                then", "NoDoubleCounts.test_a_guildmate_with_a_log_has_their_old_pins_left_out"),
    ("fold held", "Log.lua", "    local f = o.foldTo[session]\n    return f ~= nil and num <= f", "    return false", "NoDoubleCounts.test_a_fold_plus_the_events_it_covers_counts_once"),
    ("UTC hours", "LogPack.lua", "local function HourOf(t) return floor((t % 86400) / 3600) end", 'local function HourOf(t) return tonumber(date("%H", t)) end', "Folding.test_two_holders_in_different_timezones_fold_identically"),
    ("fingerprint covers folds", "Log.lua", "        for i = 1, cv[2] do FpAdd(c, o, cv[1], i, 1) end", "", "Folding.test_folding_on_different_days_gives_the_same_totals"),
    ("fingerprint covers folds (exchange)", "Log.lua", "        for i = 1, cv[2] do FpAdd(c, o, cv[1], i, 1) end", "", "Exchange.test_equal_holdings_match_whatever_each_folded"),
    ("hole stops fold", "Log.lua", "        if n ~= last then return nil end", "", "Folding.test_a_hole_or_an_unknown_version_stops_the_fold"),
    ("forget", "Log.lua", "cur.forgot[norm] = (not undo) and true or nil", "cur.forgot[norm] = nil", "Forgetting.test_forget_hides_stops_relaying_and_undo_brings_it_back"),
    ("missing ranges", "Log.lua", "                local r = Minus(runs, t and t.s[session])\n                for i = 1, #r, 2 do\n                    give", "                local r = runs\n                for i = 1, #r, 2 do\n                    give", "Exchange.test_have_missing_events_fill_every_hole"),
    ("stranger", "Log.lua", "if not known and not Roster()[norm] then", "if false then", "Limits.test_a_relay_for_a_stranger_is_refused"),
    ("sharing off", "Log.lua", "if not (cfg and cfg.share) or (S and S.inInstance) or not Root() then return end", "if (S and S.inInstance) or not Root() then return end", "Limits.test_sharing_off_mints_and_files_nothing"),
    ("instance", "Log.lua", "if not (cfg and cfg.share) or (S and S.inInstance) or not Root() then return end", "if not (cfg and cfg.share) or not Root() then return end", "Limits.test_nothing_is_minted_inside_an_instance"),
    ("record shared mark", "Record.lua", "shared = heard or nil,", "shared = nil,", "Recording.test_a_kill_a_guildmate_reported_first_is_marked_shared"),
    ("record death", "Record.lua", 'local ls, ln = ns.Log.Mint("D",', "local ls, ln = (function() end)(", "Recording.test_a_pvp_death_is_minted"),
    ("seed counts once", "LogSeed.lua", "f.kills = math.max(0, (db.kills or 0) - kills)", "f.kills = math.max(0, (db.kills or 0))", "Seeding.test_the_seed_matches_kills_and_deaths"),
    ("seed window from pins", "LogSeed.lua", "local start = (anchor or 0) - days * 86400", "local start = time() - days * 86400", "Seeding.test_the_seed_run_twice_is_identical"),
    ("seed once", "Log.lua", "if ch.seed == nil and ns.cfg and ns.cfg.share and ns.LogSeed then", "if ns.cfg and ns.cfg.share and ns.LogSeed then local _ = ch.seed == nil and 1", "Seeding.test_the_seed_runs_once_per_character"),
    ("seed read-only", "LogSeed.lua", "    local me = Norm(name)\n", "    local me = Norm(name)\n    db.seeded = true\n", "Seeding.test_the_seed_leaves_character_data_unchanged"),
    ("seed under pcall", "Log.lua", "local okS, err = pcall(ns.LogSeed.Run, cur)", "local okS, err = true, ns.LogSeed.Run(cur)", "Seeding.test_a_seed_error_is_one_line_and_the_log_goes_on"),
    ("bad day kept", "Log.lua", "            c.bad[day] = str -- kept as it was, never rewritten", "", "Loading.test_a_day_this_release_cant_read_is_kept_as_it_was"),
    ("newer log left alone", "Log.lua", "if (g.log.v or 1) > Log.VERSION then state.tooNew = true return nil end", "", "Loading.test_a_log_from_a_newer_release_is_left_alone"),
    ("one string a day", "Log.lua", "for day, list in pairs(buckets) do sv.days[day] = #list > 0 and PackDay(list) or nil end",
        "for day, list in pairs(buckets) do local t = {} for i, r in ipairs(list) do t[i] = r[4] end sv.days[day] = t end", "LargeGuild.test_a_large_guild_saves_reloads_and_stays_small"),
    # WoW Forever names (UnitName the first name only; guildmates "First Last")
    ("full own name", "Log.lua", 'first = a .. " " .. b', "first = a", "ForeverNames.test_the_log_names_you_as_the_guild_does"),
    ("seed under the full name", "LogSeed.lua", "local name = Log.MyName()", "local name = ns.myName", "ForeverNames.test_the_log_names_you_as_the_guild_does"),
    ("ledger's you", "Ledger.lua", "opt.me or (ns.Log and ns.Log.MyName and ns.Log.MyName()) or ns.myName", "opt.me or ns.myName", "ForeverNames.test_the_seed_row_matches_the_roster_row"),
    ("test1 carried", "Log.lua", "local okC, errC = pcall(CarryShortNames)", "local okC, errC = true", "ForeverNames.test_test1s_short_name_entries_carry_over_once"),
    ("alts carried", "Log.lua", "do Add(k) end", "do end", "ForeverNames.test_an_alts_short_entries_carry_over_from_any_character"),
    ("carried chars entry", "Log.lua", "store.chars[long], store.chars[short] = e, nil", "", "ForeverNames.test_test1s_short_name_entries_carry_over_once"),
    ("forget a first name", "Log.lua", "    local norm = Resolve(name)", "    local norm = Norm(name)", "ForeverNames.test_a_first_name_forgets_the_one_guildmate"),
]

only = sys.argv[1:]
bad = 0
for name, f, old, new, test in M:
    if only and name not in only:
        continue
    d = Path(tempfile.mkdtemp(prefix="wp-mut-"))
    for p in REPO.iterdir():
        if p.suffix in (".lua", ".toc"):
            shutil.copy(p, d / p.name)
    shutil.copytree(REPO / "Libs", d / "Libs")
    src = (d / f).read_text(encoding="utf-8")
    if src.count(old) < 1:
        print(f"!! {name}: pattern not found")
        bad += 1
        continue
    (d / f).write_text(src.replace(old, new, 1), encoding="utf-8")
    env = dict(os.environ, WARPATH_LOG_ADDON=str(d))
    r = subprocess.run([sys.executable, str(REPO / "tools/harness/test_log.py"), test], env=env, capture_output=True, text=True)
    failed = r.returncode != 0
    print(("ok  " if failed else "!!  ") + f"{name}: {test} {'fails' if failed else 'STILL PASSES'}")
    bad += 0 if failed else 1
    shutil.rmtree(d, ignore_errors=True)
print("all mutations caught" if not bad else f"{bad} not caught")
