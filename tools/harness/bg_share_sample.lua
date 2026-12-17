-- The BGs tab's circle sample (round 7 mocks and the BattleShare tests): your 26 Arathi matches, then three
-- guildmates and two allies whose match summaries arrive the real way: packed
-- as war-log records (LogPack.PackMatch), filed under their originators in
-- the guild's circle or your own (allies), and copied out by
-- BattleShare.Harvest. Some of their matches were played beside you.
return function(ns)
    -- a guild and a roster, so the log's circles open
    __H.roster = {
        { "Lethality-Starunner", "Officer", 60, "DRUID", "" }, { "Thrandor-Starunner", "Member", 60, "WARRIOR", "" },
        { "Mirelle-Starunner", "Member", 60, "PRIEST", "" }, { "Kortag-Starunner", "Member", 60, "ROGUE", "" },
    }
    ns.Roster.Refresh()
    ns.Log.Decide()
    local Battle, P = ns.Battle, ns.LogPack
    local key = Battle.MyKey()
    local b = { v = 1, class = "DRUID", matches = {}, totals = {}, laurels = {}, rep = {
        [510] = { at = 1797451109, cur = 4140, name = "The Defilers", id = 510, hi = 6000, lo = 3000, reaction = 5 } } }
    ns.gdb.bgChars = { [key] = b }
    local seed = 7
    local function R(lo, hi) seed = (seed * 1103515245 + 12345) % 2147483648 return lo + math.floor(seed / 65536) % (hi - lo + 1) end
    local BASES = { "ST", "GM", "BS", "LM", "FA" }
    local FOES = { { "Aldric-Starunner", "PALADIN" }, { "Seraphine-Starunner", "MAGE" }, { "Corwin-Dawnfire", "ROGUE" },
        { "Isolde-Dawnfire", "PRIEST" }, { "Gareth-Starunner", "WARRIOR" }, { "Elowen-Dawnfire", "DRUID" },
        { "Tobias-Starunner", "HUNTER" }, { "Maribel-Dawnfire", "WARLOCK" } }
    local MATES = { Thrandor = "WARRIOR", Mirelle = "PRIEST", Kortag = "ROGUE" }
    local function One(at, side, won, left)
        local len = R(780, 2100)
        local m = { bg = "AB", at = at, side = side, len = len, over = at + 90 + len,
            res = left and "left" or won and "won" or "lost",
            kb = R(1, 12), d = R(1, 9), hk = R(14, 52), dmg = R(42000, 168000), heal = R(4000, 61000), honor = R(180, 620), rep = R(60, 140) }
        if not left then
            m.score = won and { 2000, R(700, 1990) } or { R(900, 1990), 2000 }
        end
        m.place = {}
        for _, k in ipairs(BASES) do
            m.place[k] = { t = R(0, 1), s = R(0, 1) * R(0, 1), f = R(0, 2), secs = R(30, 420), h = 0,
                held = R(1, 100) <= (won and 75 or 40) and 1 or nil }
        end
        local ta, ts = 0, 0
        for _, pl in pairs(m.place) do ta, ts = ta + pl.t, ts + pl.s end
        m.cols = { [Battle.ASSAULTED] = ta, [Battle.DEFENDED] = ts }
        if R(1, 100) <= 20 then m.top = { dmg = true } end
        if R(1, 100) <= 15 then m.top = m.top or {} m.top.kb = true end
        return m
    end
    -- yours
    local at0 = 1797449439 - 21 * 86400
    local hours = { 20, 21, 19, 22, 14, 23, 20, 9, 21, 16, 20, 1, 22, 19, 21, 13, 20, 22, 18, 21, 0, 20, 15, 22, 21, 20 }
    local at, mine = at0, {}
    for i = 1, 26 do
        at = at + R(40000, 90000)
        local d = os.date("*t", at)
        d.hour, d.min = hours[i], R(0, 59)
        local m = One(os.time(d), "Horde", R(1, 100) <= 58, i == 9)
        m.team, m.teamC = {}, {}
        b.matches[#b.matches + 1] = m
        mine[i] = m
    end
    -- the totals and laurels as Battle.Finish would have kept them
    local t = { n = 0, w = 0, l = 0, left = 0, kb = 0, d = 0, hk = 0, dmg = 0, heal = 0, secs = 0, rep = 0, honor = 0,
        cols = {}, place = {}, unplaced = 0, streak = 0, best = 0 }
    b.totals.AB = t
    for _, m in ipairs(b.matches) do
        t.n = t.n + 1
        if m.res == "won" then t.w, t.streak = t.w + 1, t.streak + 1 t.best = math.max(t.best, t.streak)
        elseif m.res == "lost" then t.l, t.streak = t.l + 1, 0 else t.left = t.left + 1 end
        for _, k in ipairs({ "kb", "d", "hk", "dmg", "heal" }) do t[k] = t[k] + m[k] end
        t.honor, t.secs, t.rep = t.honor + m.honor, t.secs + m.len, t.rep + m.rep
        for id, v in pairs(m.cols) do t.cols[id] = (t.cols[id] or 0) + v end
        for k, pl in pairs(m.place) do
            local T = t.place[k] or { t = 0, h = 0, s = 0, f = 0, secs = 0 }
            t.place[k] = T
            for f, v in pairs(pl) do T[f] = (T[f] or 0) + v end
        end
        t.first, t.last = t.first or m.at, m.at
        ns.Laurels.Award(m)
    end
    -- the enemies you've met (yours, every character's)
    ns.gdb.bgFoes = {}
    for i, f in ipairs(FOES) do
        local met = ({ 9, 7, 6, 5, 4, 3, 3, 2 })[i]
        ns.gdb.bgFoes[Battle.Key(f[1])] = { n = f[1], c = f[2], met = met, won = math.floor(met * 0.6), first = at0,
            last = at0 + i * 86400, side = i % 3 == 0 and "Horde" or "Alliance" }
    end
    -- theirs, through the log
    local function Share(circle, name, cls, list)
        local o = ns.Log.Origin(circle, name, "inst-" .. name:lower():gsub("%W", ""))
        o.cls = cls
        local session = list[1].at - 3600
        for i, m in ipairs(list) do
            local held = {}
            for _, k in ipairs(BASES) do if m.place[k].held then held[#held + 1] = k end end
            local laurels = {}
            if (m.cols[Battle.ASSAULTED] or 0) >= 1 then laurels[#laurels + 1] = "banner" end
            if m.res == "won" and m.d <= 2 then laurels[#laurels + 1] = "dear" end
            if m.kb >= 10 then laurels[#laurels + 1] = "ten" end
            local foes = {}
            for j = 1, 4 do local f = FOES[R(1, #FOES)] foes[j] = { n = f[1]:gsub("%-Starunner$", ""), c = f[2], side = m.side == "Horde" and "Alliance" or "Horde" } end
            local rec = P.PackMatch({ num = i, t = m.at, bg = "AB", res = m.res, side = m.side, top = m.top, len = m.len, score = m.score,
                kb = m.kb, hk = m.hk, d = m.d, dmg = m.dmg, heal = m.heal, honor = m.honor,
                a = m.cols[Battle.ASSAULTED], df = m.cols[Battle.DEFENDED], held = held, laurels = laurels, cls = cls, foes = foes }, session)
            assert(rec and P.Unpack(rec, session), "a summary that doesn't pack")
            ns.Log.Put(circle, o, session, i, rec, m.at)
        end
    end
    local guild = ns.Log.Circles("guild")[1]
    local allies = ns.Log.Circles("allies")[1]
    local function Theirs(n, side, beside)
        local list, a = {}, at0 + R(0, 40000)
        for i = 1, n do
            a = a + R(60000, 130000)
            list[#list + 1] = One(a, side, R(1, 100) <= 55)
        end
        -- some beside you: the same match, started within a minute of yours
        for _, i in ipairs(beside or {}) do
            local m = mine[i]
            local x = One(m.at + R(5, 50), m.side, m.res == "won", false)
            x.res, x.score, x.len = m.res, m.score, m.len
            for _, k in ipairs(BASES) do x.place[k].held = m.place[k].held end
            list[#list + 1] = x
        end
        table.sort(list, function(p, q) return p.at < q.at end)
        return list
    end
    Share(guild, "Thrandor-Starunner", "WARRIOR", Theirs(14, "Horde", { 3, 7, 12, 20, 24 }))
    Share(guild, "Mirelle-Starunner", "PRIEST", Theirs(9, "Horde", { 7, 15, 24 }))
    Share(guild, "Kortag-Starunner", "ROGUE", Theirs(6, "Horde", { 18 }))
    Share(allies, "Velishka-Dawnfire", "MAGE", Theirs(11, "Horde"))
    Share(allies, "Brannoc-Dawnfire", "HUNTER", Theirs(7, "Horde", { 22 }))
    ns.BattleShare.Harvest()
end
