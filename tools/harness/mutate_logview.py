"""Break each guild-log reader in a copy of the addon and check its test in
test_logview.py fails (CLAUDE.md: prove each new test can fail).

    python tools/harness/mutate_logview.py              # every mutation
    python tools/harness/mutate_logview.py "shared"     # one, by name

A mutation is one or more (file, old, new) replacements.
"""
import os, shutil, subprocess, sys, tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
LV, MAP, LED, WILD, CMD = "LogView.lua", "Map.lua", "Ledger.lua", "ChronLedgerWilds.lua", "Commands.lua"
M = [
    ("log pins drawn", [(MAP, "local logged = p and LV.Pins(mapID) or {}", "local logged = {}")],
     "Pins.test_an_event_from_two_days_ago_draws_as_a_guild_pin_at_its_place_with_the_right_fade"),
    ("fade from when it happened", [(LV, "kind = e.kind, x = e.x, y = e.y, t = e.t,", "kind = e.kind, x = e.x, y = e.y, t = time(),")],
     "Pins.test_an_event_from_two_days_ago_draws_as_a_guild_pin_at_its_place_with_the_right_fade"),
    ("victim on the pin", [(LV, "if not live then Victim(c, d) list", "if not live then list")],
     "Pins.test_an_event_from_two_days_ago_draws_as_a_guild_pin_at_its_place_with_the_right_fade"),
    ("live id dedupe", [(LV, "            if not ids[d.id] then", "            if true then")],
     "Pins.test_a_live_pin_with_the_same_id_is_not_drawn_twice"),
    ("unnumbered live match", [(LV, "if SameAsLive(d, g) then live = true break end", "")],
     "Pins.test_an_unnumbered_live_pin_of_the_same_kill_is_not_drawn_twice"),
    ("unnumbered match is per guildmate", [(LV, "    if Norm(g.full or g.from) ~= d.norm then return false end\n", "")],
     "Pins.test_an_unnumbered_live_pin_of_the_same_kill_is_not_drawn_twice"),
    ("earlier of two times", [(MAP, "(t and t < (g.t or now))", "(false)")],
     "Pins.test_a_pin_doesnt_jump_when_the_same_event_arrives_another_way"),
    ("shared left out", [(LV, "if not d.bad and not d.shared then", "if not d.bad then")],
     "Pins.test_shared_own_and_forgotten_events_are_not_drawn"),
    ("own left out", [(LV, "            if o.norm ~= me then", "            if true then")],
     "Pins.test_shared_own_and_forgotten_events_are_not_drawn"),
    ("forgotten left out", [(LV, "        if not c.forgot[o.norm] then", "        if true then")],
     "Pins.test_shared_own_and_forgotten_events_are_not_drawn"),
    ("sharing off", [(LV, "local c = Log and Log.Active() and Log.Mem and Log.Mem()", "local c = Log and Log.Mem and Log.Mem()")],
     "Pins.test_with_sharing_off_nothing_from_the_log_is_drawn"),
    ("unvisited maps", [(LV, "for mapID in pairs(s and s.byMap or {}) do", "for mapID in pairs({}) do")],
     "Pins.test_a_map_this_character_never_visited_still_shows_them"),
    ("three-day window", [(LV, 'local s = Scan("pins", time() - WINDOW)\n    if not s then return {} end',
                           'local s = Scan("pins", time() - 30 * 86400)\n    if not s then return {} end')],
     "Pins.test_older_than_three_days_is_not_drawn"),
    ("held back while new (appears later)", [
        (LV, "            if not ids[d.id] then", "            if not ids[d.id] and time() - d.t > 1800 then"),
        (LV, "if p and p.scan == s and p.n == #gm and p.last == gm[#gm] then return p.list end", "")],
     "Steadiness.test_log_pins_only_fade"),
    ("near: each event once", [(LV, " and not (g.id and s and s.byId[g.id]) and not (s and s.names[norm]) then", " then")],
     "Near.test_each_event_counts_once_and_since_is_honoured"),
    ("near: since", [(LV, "if e.t >= since then Add(e) end", "Add(e)")],
     "Near.test_each_event_counts_once_and_since_is_honoured"),
    ("near: off the roster", [(LV, "and (not ns.FromGuild or ns.FromGuild(g)) and not forgot[norm]", "and not forgot[norm]")],
     "Near.test_each_event_counts_once_and_since_is_honoured"),
    ("near: forgotten", [(LV, "        if not c.forgot[o.norm] then", "        if true then")],
     "Near.test_forgotten_and_own_events_dont_count"),
    ("ledger: off the roster", [(LED, 'if p.from and (p.kind == "K" or p.kind == "D") and FromGuild(p)', 'if p.from and (p.kind == "K" or p.kind == "D")')],
     "GuildPages.test_a_pin_from_off_the_roster_is_left_out_of_guild_counts"),
    ("ledger: lands gkills", [(LED, 'if g.kind == "K" and FromGuild(g) then land.gkills', 'if g.kind == "K" then land.gkills')],
     "GuildPages.test_a_pin_from_off_the_roster_is_left_out_of_guild_counts"),
    ("page: as it reached you", [(WILD, "if e.pins and guild.log then", "if false then")],
     "GuildPages.test_rows_from_old_pins_are_marked_as_it_reached_you"),
    ("page: rank gives way", [(WILD, "if Wpx(r.detail) > win[3] - 8 - g.name then detail = REACHED end", "")],
     "GuildPages.test_a_long_rank_gives_way_rather_than_running_out_of_the_frame"),
    ("page: no log, no marks", [(WILD, "if e.pins and guild.log then", "if e.pins then")],
     "GuildPages.test_without_a_log_rows_are_not_marked"),
    ("forget undo", [(CMD, "local n = ns.Log and ns.Log.Forget(name, undo)", "local n = ns.Log and ns.Log.Forget(name, false)")],
     "Commands.test_forget_and_undo"),
    ("help line", [(CMD, '    { nil,         "share forget <name> [undo]",', '    { nil,         "share forgetting",')],
     "Commands.test_forget_is_in_help"),
    ("status line", [(CMD, "        if cfg.share then Print(LogStatus()) end\n", "")],
     "Commands.test_the_status_line_without_the_exchange"),
    ("status uses the exchange", [(CMD, "    if ex then\n        local last", "    if false then\n        local last")],
     "Commands.test_the_status_line_with_the_exchange"),
    ("status survives an exchange error", [(CMD, "local ok, r = pcall(ns.Exchange.Status)", "local ok, r = true, ns.Exchange.Status()")],
     "Commands.test_the_status_line_with_the_exchange"),
]

only = sys.argv[1:]
bad = 0
for name, edits, test in M:
    if only and name not in only:
        continue
    d = Path(tempfile.mkdtemp(prefix="wp-mutv-"))
    for p in REPO.iterdir():
        if p.suffix in (".lua", ".toc"):
            shutil.copy(p, d / p.name)
    shutil.copytree(REPO / "Libs", d / "Libs")
    missing = False
    for f, old, new in edits:
        src = (d / f).read_text(encoding="utf-8")
        if old not in src:
            print(f"!!  {name}: pattern not found in {f}")
            missing = True
            break
        (d / f).write_text(src.replace(old, new, 1), encoding="utf-8", newline="\n")
    if missing:
        bad += 1
        shutil.rmtree(d, ignore_errors=True)
        continue
    env = dict(os.environ, WARPATH_LOG_ADDON=str(d))
    r = subprocess.run([sys.executable, str(REPO / "tools/harness/test_logview.py"), test], env=env, capture_output=True, text=True)
    failed = r.returncode != 0
    print(("ok  " if failed else "!!  ") + f"{name}: {test} {'fails' if failed else 'STILL PASSES'}")
    bad += 0 if failed else 1
    shutil.rmtree(d, ignore_errors=True)
print("all mutations caught" if not bad else f"{bad} not caught")
