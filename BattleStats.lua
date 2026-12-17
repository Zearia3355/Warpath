-- Warpath: BattleStats
-- What the Battlegrounds tab reads from the recorded matches (Battle.lua):
-- laurels (earned, never lost), "won with" rates, the reputation estimate,
-- old acquaintances and matches of note. The rules are the design's
-- (docs/design/battlegrounds-data.md sections 6, 8 and 11;
-- battlegrounds-ux.md round 6); thresholds marked as proposals there are
-- Claude's calls, logged in docs/how-it-works.md.
local ADDON, ns = ...
local Battle = ns.Battle

local db, gdb
ns.OnBind(function() db, gdb = ns.db, ns.gdb end)

local Laurels = {}
ns.Laurels = Laurels
local Stats = {}
ns.BattleStats = Stats

local A, D = Battle.ASSAULTED, Battle.DEFENDED

local function Col(m, id) return m.cols and m.cols[id] or 0 end
local function Won(m) return m.res == "won" end
local function Margin(m) return m.score and m.score[1] and m.score[2] and (m.score[1] - m.score[2]) end

---------------------------------------------------------------------------
-- Whose matches: this character's, or every character's added together
-- (the tab's footer switch). Standing is always this character's.
---------------------------------------------------------------------------

Stats.all = false

-- The stores in scope: { store, ... }.
function Stats.Stores(all)
    if all == nil then all = Stats.all end
    local mine = Battle.Store()
    if not all then return { mine } end
    local out = {}
    for _, b in pairs(ns.gdb and type(ns.gdb.bgChars) == "table" and ns.gdb.bgChars or {}) do
        if type(b) == "table" then out[#out + 1] = b end
    end
    if #out == 0 and mine then out[1] = mine end
    return out
end

-- Characters with any match on record (for "Only X has fought since 3.9").
function Stats.Fighters()
    local out = {}
    for key, b in pairs(ns.gdb and type(ns.gdb.bgChars) == "table" and ns.gdb.bgChars or {}) do
        if type(b) == "table" and b.matches and #b.matches > 0 then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

-- A battleground's totals in scope (added up), or nil.
function Stats.Total(bg)
    local out
    for _, b in ipairs(Stats.Stores()) do
        local t = b and b.totals and b.totals[bg]
        if t then
            if not out then
                out = { cols = {}, place = {}, best = 0, streak = 0 }
            end
            for k, v in pairs(t) do
                if type(v) == "number" then
                    if k == "best" then out.best = math.max(out.best, v)
                    elseif k == "first" then out.first = math.min(out.first or v, v)
                    elseif k == "last" then out.last = math.max(out.last or v, v)
                    else out[k] = (out[k] or 0) + v end
                end
            end
            for id, v in pairs(t.cols or {}) do out.cols[id] = (out.cols[id] or 0) + v end
            if t.road then
                out.road = out.road or { secs = 0, f = 0 }
                out.road.secs, out.road.f = out.road.secs + (t.road.secs or 0), out.road.f + (t.road.f or 0)
            end
            for key, P in pairs(t.place or {}) do
                local T = out.place[key] or {}
                out.place[key] = T
                for f, v in pairs(P) do T[f] = (T[f] or 0) + v end
            end
        end
    end
    return out
end

-- Laurels in scope: { [slot] = { first, last, n, step } }, added up.
function Stats.LaurelMap()
    local out = {}
    for _, b in ipairs(Stats.Stores()) do
        for slot, e in pairs(b and b.laurels or {}) do
            local o = out[slot]
            if not o then o = { n = 0 } out[slot] = o end
            o.n = o.n + (e.n or 0)
            o.first = math.min(o.first or e.first or 0, e.first or o.first or 0)
            o.last = math.max(o.last or 0, e.last or 0)
            if e.step then o.step = math.max(o.step or 0, e.step) end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Laurels
---------------------------------------------------------------------------

-- f: earned in a match (counted each time); s: a standing laurel with up
-- to three steps (steps), or one (no steps), from the totals. bg: "AB", or
-- "*" for every battleground (counted apart in each). tier: common,
-- uncommon or rare (a standing laurel takes its step's). hidden: never
-- shown until earned. place: needs Arathi's per-base figures.
Laurels.LIST = {
    -- Arathi Basin
    { key = "banner", bg = "AB", name = "Banner raised", rule = "Assault a base", tier = "common",
        f = function(m) return Col(m, A) >= 1 end },
    { key = "raiser", bg = "AB", name = "Banner raiser", rule = "Three assaults in one match", tier = "uncommon",
        f = function(m) return Col(m, A) >= 3 end },
    { key = "tireless", bg = "AB", name = "Tireless banner", rule = "Five assaults in one match", tier = "rare",
        f = function(m) return Col(m, A) >= 5 end },
    { key = "unmoved", bg = "AB", name = "Unmoved", rule = "Three defences in one match", tier = "uncommon",
        f = function(m) return Col(m, D) >= 3 end },
    { key = "sword", bg = "AB", name = "Sword and shield", rule = "An assault and a defence in one match",
        tier = "common", f = function(m) return Col(m, A) >= 1 and Col(m, D) >= 1 end },
    { key = "handful", bg = "AB", name = "By a handful", rule = "Won by under 100 resources", tier = "uncommon",
        f = function(m) local g = Margin(m) return Won(m) and g ~= nil and g < 100 end },
    { key = "runaway", bg = "AB", name = "Runaway", rule = "Won with the other side under half your score",
        tier = "rare", f = function(m) return Won(m) and m.score and m.score[2] and m.score[1]
            and m.score[2] * 2 < m.score[1] end },
    { key = "odds", bg = "AB", name = "Against the odds", rule = "Won after trailing by 300 or more",
        tier = "rare", f = function(m) return Won(m) and (m.behind or 0) >= 300 end },
    { key = "every", bg = "AB", name = "Every banner", rule = "Took all five bases in one match", tier = "rare",
        place = true, f = function(m)
            local n = 0
            for _, P in pairs(m.place or {}) do if P.t > 0 then n = n + 1 end end
            return n >= 5
        end },
    { key = "nick", bg = "AB", name = "In the nick of time", rule = "Saved a base with under 10 seconds to spare",
        tier = "rare", place = true, f = function(m) return m.spare ~= nil and m.spare < 10 end },
    { key = "raisers", bg = "AB", name = "Raiser of banners", rule = "Assaults in all", steps = { 25, 100, 250 },
        s = function(t) return t.cols[A] or 0 end },
    { key = "holder", bg = "AB", name = "Holder of the Basin", rule = "Defences in all", steps = { 25, 100, 250 },
        s = function(t) return t.cols[D] or 0 end },
    { key = "round", bg = "AB", name = "Round of the Basin", rule = "Taken every base at least once",
        tier = "uncommon", place = true, of = 5, s = function(t)
            local n = 0
            for _, P in pairs(t.place or {}) do if (P.t or 0) > 0 then n = n + 1 end end
            return n
        end },
    -- every battleground
    { key = "unfallen", bg = "*", name = "Unfallen", rule = "Won without dying", tier = "rare",
        f = function(m) return Won(m) and m.d == 0 end },
    { key = "blade", bg = "*", name = "Foremost blade", rule = "Most killing blows on your side", tier = "uncommon",
        f = function(m) return m.top and m.top.kb end },
    { key = "mender", bg = "*", name = "Chief mender", rule = "Most healing on your side", tier = "uncommon",
        f = function(m) return m.top and m.top.heal end },
    { key = "hand", bg = "*", name = "Heaviest hand", rule = "Most damage on your side", tier = "uncommon",
        f = function(m) return m.top and m.top.dmg end },
    { key = "ten", bg = "*", name = "Ten blows", rule = "Ten killing blows in one match", tier = "uncommon",
        f = function(m) return (m.kb or 0) >= 10 end },
    { key = "dear", bg = "*", name = "Dearly bought", rule = "Five killing blows or more, three for every death",
        tier = "uncommon", f = function(m) return (m.kb or 0) >= 5 and (m.kb or 0) >= 3 * (m.d or 0) end },
    { key = "feud", bg = "*", name = "Old feud", rule = "Someone you hold a grudge against stood on the other side",
        tier = "uncommon", hidden = true, f = function(m) return m.grudges ~= nil end },
    { key = "bitter", bg = "*", name = "To the bitter end", rule = "Stayed to the end of a lost match",
        tier = "common", hidden = true, f = function(m) return m.res == "lost" end },
    { key = "firstwin", bg = "*", name = "First victory", rule = "Your first win here", tier = "common",
        s = function(t) return t.w end, of = 1 },
    { key = "veteran", bg = "*", name = "Veteran", rule = "Matches fought here", steps = { 10, 50, 100 },
        s = function(t) return t.n end },
    { key = "unbroken", bg = "*", name = "Unbroken", rule = "Wins running", steps = { 3, 5, 10 },
        s = function(t) return t.best end },
}
-- What each laurel means, in plain words (Joe, test11: "I don't know what
-- the laurels mean"): shown on the Laurels page.
local ABOUT = {
    banner = "You planted your side's banner on a base: the first step of every capture.",
    raiser = "Three banners raised in one match: you kept moving from base to base.",
    tireless = "Five assaults in one match. You carried the fight across the whole basin.",
    unmoved = "Three times in one match you threw attackers off a base you were guarding.",
    sword = "You took a base and defended one in the same match: attack and guard both.",
    handful = "A win by under 100 resources, decided in the last ticks.",
    runaway = "A win where the other side finished with under half your score.",
    odds = "A win after your side trailed by 300 or more: a comeback.",
    every = "All five bases taken by your own hand in one match: Stables, Gold Mine, Blacksmith, Lumber Mill and Farm.",
    nick = "You saved a base with under 10 seconds left before it fell.",
    raisers = "Every base you've ever assaulted here, counted up over all your matches.",
    holder = "Every defence you've ever made here, counted up over all your matches.",
    round = "You've taken each of the five bases at least once, over any number of matches.",
    unfallen = "A win in which you never died.",
    blade = "More killing blows than anyone else on your side.",
    mender = "More healing than anyone else on your side.",
    hand = "More damage than anyone else on your side.",
    ten = "Ten killing blows or more in one match.",
    dear = "At least five killing blows, and three for every death you took.",
    feud = "Someone you hold a grudge against fought on the other side.",
    bitter = "You stayed to the end of a match your side lost, rather than leaving.",
    firstwin = "Your first win on this battleground.",
    veteran = "Matches fought here, counted up.",
    unbroken = "Wins in a row on this battleground.",
}
for _, l in ipairs(Laurels.LIST) do l.about = ABOUT[l.key] end
local BYKEY = {}
for _, l in ipairs(Laurels.LIST) do BYKEY[l.key] = l end
Laurels.BY = BYKEY
Laurels.TIERS = { "common", "uncommon", "rare" }
Laurels.RANK = { common = 1, uncommon = 2, rare = 3 }

-- The laurels that apply to a battleground, in the list's order.
function Laurels.For(bg)
    local out = {}
    for _, l in ipairs(Laurels.LIST) do
        if l.bg == bg or l.bg == "*" then
            if not (l.place and not Battle.PLACES[bg]) then out[#out + 1] = l end
        end
    end
    return out
end

-- The step a standing laurel stands at: step (0 = none), value, next goal.
function Laurels.Step(l, t)
    local v = l.s(t) or 0
    if l.steps then
        local step = 0
        for i, goal in ipairs(l.steps) do if v >= goal then step = i end end
        return step, v, l.steps[step + 1]
    end
    local goal = l.of or 1
    return v >= goal and 1 or 0, v, v < goal and goal or nil
end

-- A standing laurel's tier at a step: steps run common, uncommon, rare.
function Laurels.Tier(l, step)
    if l.steps then return Laurels.TIERS[math.max(1, math.min(3, step or 1))] end
    return l.tier
end

local function Slot(bg, key) return bg .. ":" .. key end

-- After a match (Battle.Finish): its field laurels, and any standing
-- laurel that reached a new step. Writes m.laurels (keys, rarest first).
function Laurels.Award(m)
    local b = Battle.Store()
    local t = Battle.Total(m.bg)
    local got = {}
    for _, l in ipairs(Laurels.For(m.bg)) do
        local slot = Slot(m.bg, l.key)
        local e = b.laurels[slot]
        if l.f then
            local ok = m.res ~= "left" and l.f(m) and not (l.place and m.place == nil)
            if ok then
                e = e or { first = m.at, n = 0 }
                e.n, e.last = e.n + 1, m.at
                b.laurels[slot] = e
                got[#got + 1] = l.key
            end
        else
            local step = Laurels.Step(l, t)
            if step > 0 and (not e or (e.step or 0) < step) then
                e = e or { first = m.at, n = 1 }
                e.step, e.last = step, m.at
                b.laurels[slot] = e
                got[#got + 1] = l.key
            end
        end
    end
    table.sort(got, function(x, y)
        local rx, ry = Laurels.RANK[Laurels.Tier(BYKEY[x], (b.laurels[Slot(m.bg, x)] or {}).step)],
            Laurels.RANK[Laurels.Tier(BYKEY[y], (b.laurels[Slot(m.bg, y)] or {}).step)]
        if rx ~= ry then return rx > ry end
        return x < y
    end)
    if #got > 0 then m.laurels = got end
end

-- Earned laurels at a battleground: { l, e, tier, step }, rarest first,
-- then the latest.
function Laurels.Earned(bg)
    local map = Stats.LaurelMap()
    local out = {}
    for _, l in ipairs(Laurels.For(bg)) do
        local e = map[Slot(bg, l.key)]
        if e then out[#out + 1] = { l = l, e = e, step = e.step, tier = Laurels.Tier(l, e.step) } end
    end
    table.sort(out, function(x, y)
        local rx, ry = Laurels.RANK[x.tier], Laurels.RANK[y.tier]
        if rx ~= ry then return rx > ry end
        return (x.e.last or 0) > (y.e.last or 0)
    end)
    return out
end

-- The next standing laurel in reach: the one nearest its next step, by
-- share of the way. { l, v, goal, step } or nil.
function Laurels.Next(bg)
    local t = Stats.Total(bg)
    if not t then return nil end
    local best
    for _, l in ipairs(Laurels.For(bg)) do
        if l.s then
            local step, v, goal = Laurels.Step(l, t)
            if goal and v > 0 then
                local share = v / goal
                if not best or share > best.share then best = { l = l, v = v, goal = goal, step = step, share = share } end
            end
        end
    end
    return best
end

-- Every battleground's laurels: count and the latest { l, e, bg }.
function Laurels.Summary()
    local n, latest = 0, nil
    for slot, e in pairs(Stats.LaurelMap()) do
        local bg, key = slot:match("^(.-):(.+)$")
        local l = BYKEY[key]
        if l then
            n = n + 1
            if not latest or (e.last or 0) > (latest.e.last or 0) then latest = { l = l, e = e, bg = bg } end
        end
    end
    return n, latest
end

---------------------------------------------------------------------------
-- The matches
---------------------------------------------------------------------------

-- Matches at a battleground (or all with bg nil), newest first.
function Stats.Matches(bg, all)
    local out = {}
    for _, b in ipairs(Stats.Stores(all)) do
        for _, m in ipairs(b and b.matches or {}) do
            if not bg or m.bg == bg then out[#out + 1] = m end
        end
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    return out
end

-- Every battleground's totals together.
function Stats.All()
    local s = { n = 0, w = 0, l = 0, left = 0, kb = 0, d = 0, secs = 0 }
    for _, b in ipairs(Stats.Stores()) do
        for _, t in pairs(b and b.totals or {}) do
            for k in pairs(s) do s[k] = s[k] + (t[k] or 0) end
            if t.first and (not s.first or t.first < s.first) then s.first = t.first end
        end
    end
    return s
end

-- A "sitting": matches with under an hour between one's end and the next's start.
local function Sittings(list)
    local first = {}
    local prev
    for i = #list, 1, -1 do   -- oldest first
        local m = list[i]
        first[m] = not prev or (m.at - (prev.at + (prev.len or 0))) > 3600
        prev = m
    end
    return first
end

-- A match's guildmates: its team as the guild roster knows them now (a
-- guildmate who has left drops out; friends will be a second circle).
function Stats.Mates(m)
    local out = {}
    local R = ns.Roster
    for _, name in ipairs(m.team or {}) do
        if R and R.Known and R.Known(name) then out[#out + 1] = name end
    end
    return out
end

Stats.MIN = 10   -- a rate shows only from ten matches with a winner read

-- "Won with": your own rate, then each condition's { label, won, n, rate,
-- weak, short }. bg: one battleground, or nil for every one (the
-- contents spread: by battleground, company, hour and sitting).
function Stats.WonWith(bg)
    local list = Stats.Matches(bg)
    local decided = {}
    for _, m in ipairs(list) do if m.res == "won" or m.res == "lost" then decided[#decided + 1] = m end end
    local W = 0
    for _, m in ipairs(decided) do if Won(m) then W = W + 1 end end
    local own = { won = W, n = #decided, rate = #decided > 0 and W / #decided or nil }
    local conds, order = {}, {}
    local function Add(key, label, m, weak)
        local c = conds[key]
        if not c then c = { label = label, won = 0, n = 0, weak = weak } conds[key] = c order[#order + 1] = key end
        c.n = c.n + 1
        if Won(m) then c.won = c.won + 1 end
    end
    local sit = Sittings(list)
    local mates = {}
    for _, m in ipairs(decided) do
        if not bg then Add("bg:" .. m.bg, "In " .. (Battle.BY[m.bg] and Battle.BY[m.bg].name or m.bg), m) end
        local mt = Stats.Mates(m)
        if #mt > 0 then
            Add("guild", "With a guildmate beside you", m)
            for _, name in ipairs(mt) do
                local k = Battle.Key(name)
                mates[k] = mates[k] or name
                Add("mate:" .. k, "With " .. ((ns.DisplayName and ns.DisplayName(name)) or name), m)
            end
        else
            Add("noguild", "With no guildmate", m)
        end
        Add(sit[m] and "sit1" or "sitn", sit[m] and "Your first match of a sitting" or "Later in a sitting", m)
        local h = tonumber(date("%H", m.at))
        Add(h >= 18 and "eve" or "day", h >= 18 and "In the evening" or "By day", m)
        if m.grudges then Add("grudge", "With a grudge on the other side", m) end
        if bg and Battle.PLACES[bg] then
            for _, p in ipairs(Battle.PLACES[bg]) do
                -- Joe, test11: the win rate when your side held the base,
                -- not when you took it yourself
                if m.place and m.place[p.key] and (m.place[p.key].held or 0) > 0 then
                    Add("held:" .. p.key, "Your side held the " .. p.name, m)
                end
                if m.first == p.key then Add("first:" .. p.key, "When your first move was the " .. p.name, m) end
            end
            if m.firstClaim == "us" then Add("claim", "Your side's first claim", m, true) end
        end
    end
    local rows = {}
    for _, k in ipairs(order) do
        local c = conds[k]
        c.key = k
        c.rate = c.n > 0 and c.won / c.n or 0
        c.short = c.n < Stats.MIN
        rows[#rows + 1] = c
    end
    -- strongest contrast with your own rate first; short ones after, most matches first
    local r0 = own.rate or 0
    table.sort(rows, function(a, b)
        if a.short ~= b.short then return not a.short end
        if a.short then
            if a.n ~= b.n then return a.n > b.n end
            return a.key < b.key
        end
        local da, db_ = math.abs(a.rate - r0), math.abs(b.rate - r0)
        if da ~= db_ then return da > db_ end
        return a.key < b.key
    end)
    -- the box's first three hold at least one below your rate, when one exists
    local top = {}
    for i = 1, math.min(3, #rows) do top[i] = rows[i] end
    local below = false
    for _, c in ipairs(top) do if not c.short and c.rate < r0 then below = true end end
    if not below and #top == 3 and not top[3].short then
        for i = 4, #rows do
            if not rows[i].short and rows[i].rate < r0 then
                table.insert(rows, 3, table.remove(rows, i))
                break
            end
        end
    end
    return own, rows
end

---------------------------------------------------------------------------
-- Reputation: the estimate (data note, section 6)
---------------------------------------------------------------------------

-- { rep (the standing), id, est = { n, win, lose, from } or a word: "few",
-- "none", "exalted" }.
function Stats.RepEstimate(bg)
    local rep, id = Battle.Rep(bg)
    local out = { rep = rep, id = id }
    if not rep then return out end
    if (rep.reaction or 0) >= 8 then out.est = "exalted" return out end
    local wins, losses, n20, w20 = {}, {}, 0, 0
    for _, m in ipairs(Stats.Matches(bg, false)) do   -- standing is this character's
        if m.rep and (m.res == "won" or m.res == "lost") then
            if m.res == "won" and #wins < 10 then wins[#wins + 1] = m.rep end
            if m.res == "lost" and #losses < 10 then losses[#losses + 1] = m.rep end
            if n20 < 20 then n20 = n20 + 1 if m.res == "won" then w20 = w20 + 1 end end
        end
    end
    if n20 < 3 then out.est = "few" out.from = n20 return out end
    local function Avg(t) local s = 0 for _, v in ipairs(t) do s = s + v end return #t > 0 and s / #t or nil end
    local Wv, Lv = Avg(wins), Avg(losses)
    local p = w20 / n20
    local exp = (Wv or 0) * (Wv and p or 0) + (Lv or 0) * (Lv and (1 - p) or 0)
    if not Wv then exp = Lv elseif not Lv then exp = Wv end
    local left = (rep.hi or rep.cur) - rep.cur
    if not exp or exp <= 0 then out.est = "none" return out end
    local function N(v)
        if not v or v <= 0 then return nil end
        local k = math.ceil(left / v)
        if k > 20 then k = math.floor((k + 2.5) / 5) * 5 end
        return k
    end
    out.est = { n = N(exp), win = N(Wv), lose = N(Lv), from = n20, only = (not Wv and "losing") or (not Lv and "winning") or nil }
    return out
end

-- The standing's name: "Honored".
function Stats.StandingName(reaction)
    local s = reaction and _G["FACTION_STANDING_LABEL" .. reaction]
    if type(s) == "string" then return s end
    return ({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" })[reaction or 4]
end

---------------------------------------------------------------------------
-- Old acquaintances and matches of note (the contents spread)
---------------------------------------------------------------------------

-- Enemies met three times or more, most met first: { n, c, met, won, last }.
-- side: "Horde" or "Alliance" for those of one side (an entry kept before
-- 3.9.0 has no side: it counts as the other side's from this character).
function Stats.Acquaintances(max, side)
    local out = {}
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    local other = mine == "Horde" and "Alliance" or "Horde"
    for _, e in pairs(gdb and type(gdb.bgFoes) == "table" and gdb.bgFoes or {}) do
        if (e.met or 0) >= 3 and (not side or (e.side or other) == side) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b)
        if a.met ~= b.met then return a.met > b.met end
        return (a.last or 0) > (b.last or 0)
    end)
    for i = #out, (max or 4) + 1, -1 do out[i] = nil end
    return out
end

-- { label, m, what } for each pick that has a match; ties to the earlier.
function Stats.OfNote()
    local list = Stats.Matches()
    local picks = {
        { label = "The longest", v = function(m) return m.len end },
        { label = "The fastest victory", v = function(m) return Won(m) and m.len and -m.len end },
        { label = "The most killing blows", v = function(m) return m.kb ~= nil and m.kb > 0 and m.kb end },
        { label = "The most healing", v = function(m) return m.heal ~= nil and m.heal > 0 and m.heal end },
        { label = "The closest", v = function(m) local g = Margin(m) return g and m.res ~= "left" and -math.abs(g) end },
    }
    local out = {}
    for _, p in ipairs(picks) do
        local best, bv
        for i = #list, 1, -1 do   -- oldest first, so a tie keeps the earlier
            local m = list[i]
            local v = p.v(m)
            if v and (not bv or v > bv) then best, bv = m, v end
        end
        if best then out[#out + 1] = { label = p.label, m = best } end
    end
    return out
end
