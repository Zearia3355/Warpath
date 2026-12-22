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

---------------------------------------------------------------------------
-- The circles (3.9.0, the footer's Guild, Allies and All): the same pages
-- over everyone who shares (BattleShare.lua). Stats.circle: "guild",
-- "allies", "all" or nil. Your own characters' matches come from your own
-- stores (every figure, every match); everyone else's from their
-- summaries. Matches played together (the same battleground and side,
-- starting within two minutes, the same result) count once in every
-- total, with everyone's figures added; lists that name whose a match was
-- (Stats.Matches(bg, nil, true)) keep a row for each player.
---------------------------------------------------------------------------

Stats.circle = nil
Stats.TOGETHER = 120   -- seconds between two players' starts of one match

-- A kept match seen as someone's: who (Name-Realm), whoC (class), mine;
-- the kept table itself is never written (it's saved).
local wraps = setmetatable({}, { __mode = "k" })
local function As(m, who, c, mine)
    local w = wraps[m]
    if not w or w.who ~= who then
        w = setmetatable({ who = who, whoC = c, mine = mine or nil, of = m }, { __index = m })
        wraps[m] = w
    end
    return w
end

local function Norm(s) return (tostring(s or ""):gsub("[%s%-]", ""):lower()) end

-- Your characters in a view: the one you're on, and in the guild's view
-- your others the guild's log knows; in your allies' all of them (unless
-- "Include my other characters" is off), as the allies are sent.
-- Stats.MineIn(view) -> function(key) -> whether that character of yours is
-- one of the view's (the Dungeons tab asks too, so a circle means the same
-- people in every chapter).
function Stats.MineIn(view)
    local me = Battle.MyKey and Battle.MyKey() or ns.myName
    local inGuild = {}
    for _, c in ipairs(ns.Log and ns.Log.Circles and ns.Log.Circles("guild") or {}) do
        for _, o in ipairs(c.origins) do if ns.Log.Mine(o) then inGuild[o.norm] = true end end
    end
    local alts = not (ns.cfg and ns.cfg.allyAlts == false)
    return function(key)
        return key == me or (view == "guild" or view == "all") and inGuild[Norm(key)]
            or (view == "allies" or view == "all") and alts or false
    end
end
local function OwnIn(view)
    local chars = ns.gdb and type(ns.gdb.bgChars) == "table" and ns.gdb.bgChars or {}
    local ok, out = Stats.MineIn(view), {}
    for key, b in pairs(chars) do
        if type(b) == "table" and type(b.matches) == "table" then
            if ok(key) then out[#out + 1] = { who = key, c = b.class, matches = b.matches, mine = true, queue = b.queue } end
        end
    end
    return out
end

-- Everyone's stores in a view: { who, c, matches, mine }.
function Stats.CircleStores(view)
    view = view or Stats.circle
    local out = OwnIn(view)
    if ns.BattleShare then
        for _, p in ipairs(ns.BattleShare.Members(view)) do out[#out + 1] = { who = p.n, c = p.c, matches = p.matches, queue = p.queue } end
    end
    return out
end

-- Every player's matches at a battleground (bg nil: all), newest first.
local function Each(bg)
    local out = {}
    for _, st in ipairs(Stats.CircleStores()) do
        for _, m in ipairs(st.matches) do
            if not bg or m.bg == bg then out[#out + 1] = As(m, st.who, st.c, st.mine) end
        end
    end
    table.sort(out, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.who < b.who
    end)
    return out
end

local FIGS = { "kb", "hk", "d", "dmg", "heal", "honor" }

-- One match played by several: the lead (most blows) names it, `with`
-- the others, every figure added up.
local function Merge(group)
    table.sort(group, function(a, b)
        if (a.kb or -1) ~= (b.kb or -1) then return (a.kb or -1) > (b.kb or -1) end
        return a.who < b.who
    end)
    local lead = group[1]
    local g = { who = lead.who, whoC = lead.whoC, with = {}, players = group, together = true, cols = {}, top = nil }
    for _, k in ipairs(FIGS) do
        local v
        for _, m in ipairs(group) do if m[k] then v = (v or 0) + m[k] end end
        g[k] = v
    end
    local place, laurels, seenL = nil, nil, {}
    for i, m in ipairs(group) do
        if i > 1 then g.with[#g.with + 1] = m end
        if m.mine then g.mine = true if m.tl and not g.tl then g.tl = m.tl end end
        for id, v in pairs(m.cols or {}) do g.cols[id] = (g.cols[id] or 0) + v end
        for k, P in pairs(m.place or {}) do
            place = place or {}
            local T = place[k] or { t = 0, h = 0, s = 0, f = 0, secs = 0 }
            place[k] = T
            for f, v in pairs(P) do if f ~= "held" then T[f] = (T[f] or 0) + v end end
            if (P.held or 0) > 0 then T.held = 1 end
        end
        for _, key in ipairs(m.laurels or {}) do
            if not seenL[key] then seenL[key] = true laurels = laurels or {} laurels[#laurels + 1] = key end
        end
        if m.top then g.top = g.top or {} for k, v in pairs(m.top) do g.top[k] = g.top[k] or v end end
    end
    if not next(g.cols) then g.cols = nil end
    g.place, g.laurels = place, laurels
    return setmetatable(g, { __index = lead })
end

-- A list of every player's matches with those played together as one.
local function Together(list)
    local out, group = {}, nil
    local function Close()
        if group then out[#out + 1] = #group > 1 and Merge(group) or group[1] end
        group = nil
    end
    for _, m in ipairs(list) do   -- newest first
        local lead = group and group[1]
        local same = lead and lead.bg == m.bg and lead.side == m.side and lead.res == m.res
            and math.abs(lead.at - m.at) <= Stats.TOGETHER
        if same then
            for _, x in ipairs(group) do if x.who == m.who then same = false end end
        end
        if same then group[#group + 1] = m else Close() group = { m } end
    end
    Close()
    return out
end
Stats.Together = Together

-- Totals of a list of matches, in the shape of a store's totals.
local function TotalOf(list)
    if #list == 0 then return nil end
    local t = { n = 0, w = 0, l = 0, left = 0, kb = 0, d = 0, hk = 0, dmg = 0, heal = 0, secs = 0, rep = 0,
        cols = {}, place = {}, unplaced = 0, streak = 0, best = 0 }
    for i = #list, 1, -1 do   -- oldest first: the streaks
        local m = list[i]
        t.n = t.n + 1
        if m.res == "won" then t.w, t.streak = t.w + 1, t.streak + 1 t.best = math.max(t.best, t.streak)
        elseif m.res == "lost" then t.l, t.streak = t.l + 1, 0
        else t.left = t.left + 1 end
        for _, k in ipairs({ "kb", "d", "hk", "dmg", "heal" }) do t[k] = t[k] + (m[k] or 0) end
        if m.honor then t.honor = (t.honor or 0) + m.honor end
        t.secs = t.secs + (m.len or 0)
        for id, v in pairs(m.cols or {}) do t.cols[id] = (t.cols[id] or 0) + v end
        for k, P in pairs(m.place or {}) do
            local T = t.place[k] or { t = 0, h = 0, s = 0, f = 0, secs = 0 }
            t.place[k] = T
            for f, v in pairs(P) do T[f] = (T[f] or 0) + v end
        end
        t.first = t.first and math.min(t.first, m.at) or m.at
        t.last = t.last and math.max(t.last, m.at) or m.at
    end
    return t
end

-- Each player in the view at a battleground (nil: all): { who, c, n, w,
-- l, kb, d, hk, dmg, heal, honor, a, df, secs, mine }, most matches first.
function Stats.Members(bg)
    local by, out = {}, {}
    for _, m in ipairs(Each(bg)) do
        local e = by[m.who]
        if not e then
            e = { who = m.who, c = m.whoC, mine = m.mine, n = 0, w = 0, l = 0, kb = 0, d = 0, hk = 0, dmg = 0, heal = 0, honor = 0,
                a = 0, df = 0, secs = 0 }
            by[m.who] = e
            out[#out + 1] = e
        end
        e.n = e.n + 1
        if m.res == "won" then e.w = e.w + 1 elseif m.res == "lost" then e.l = e.l + 1 end
        for _, k in ipairs(FIGS) do e[k] = e[k] + (m[k] or 0) end
        e.a = e.a + (m.cols and m.cols[A] or 0)
        e.df = e.df + (m.cols and m.cols[D] or 0)
        e.secs = e.secs + (m.len or 0)
    end
    table.sort(out, function(x, y)
        if x.n ~= y.n then return x.n > y.n end
        return x.who < y.who
    end)
    return out
end

-- Matches with two or more of the view's players on one side.
function Stats.TogetherCount(bg)
    local n = 0
    for _, m in ipairs(Together(Each(bg))) do if m.together then n = n + 1 end end
    return n
end

-- A battleground's totals in scope (added up), or nil.
function Stats.Total(bg)
    if Stats.circle then return TotalOf(Stats.Matches(bg)) end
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
    if Stats.circle then return Stats.CircleLaurels() end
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
-- the laurels mean"): shown on the Laurels page, above "How to earn it", so
-- never the rule again in other words (test13 B14: Runaway said it twice).
local ABOUT = {
    banner = "You planted your side's banner on a base: the first step of every capture.",
    raiser = "Three banners raised in one match: you kept moving from base to base.",
    tireless = "Five assaults in one match. You carried the fight across the whole basin.",
    unmoved = "Three times in one match you threw attackers off a base you were guarding.",
    sword = "You took a base and defended one in the same match: attack and guard both.",
    handful = "A win by under 100 resources, decided in the last ticks.",
    runaway = "A rout: the other side never found its feet, and ended the match short of half your score.",
    odds = "A win after your side trailed by 300 or more: a comeback.",
    every = "All five bases taken by your own hand in one match: Stables, Gold Mine, Blacksmith, Lumber Mill and Farm.",
    nick = "You saved a base with under 10 seconds left before it fell.",
    raisers = "Every base you've ever assaulted here, counted up over all your matches.",
    holder = "Every defence you've ever made here, counted up over all your matches.",
    round = "You've taken each of the five bases at least once, over any number of matches.",
    unfallen = "A win in which you never died.",
    blade = "When the scoreboard closed, no one on your side had finished off more enemies than you.",
    mender = "When the scoreboard closed, no one on your side had healed more than you: you kept them standing.",
    hand = "When the scoreboard closed, no one on your side had dealt more damage than you.",
    ten = "Ten times in one match yours was the blow that finished an enemy.",
    dear = "At least five killing blows, and three for every death you took.",
    feud = "Someone you hold a grudge against fought on the other side.",
    bitter = "You stayed to the end of a match your side lost, rather than leaving.",
    firstwin = "Where your record here begins: the first time your side won with you in the fight.",
    veteran = "Every match you fight here adds to it, won or lost, and it grows in steps.",
    unbroken = "Your side won match after match with you in it, without a loss between.",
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

-- A circle's laurels: as LaurelMap, from every player's matches. n: times
-- earned; by: { [who] = n }; a standing laurel's step: the most steps one
-- player has reached.
function Stats.CircleLaurels()
    local out = {}
    for _, m in ipairs(Stats.Matches(nil, nil, true)) do
        for _, key in ipairs(m.laurels or {}) do
            local slot = m.bg .. ":" .. key
            local o = out[slot]
            if not o then o = { n = 0, by = {} } out[slot] = o end
            o.n = o.n + 1
            o.by[m.who] = (o.by[m.who] or 0) + 1
            o.first = math.min(o.first or m.at, m.at)
            o.last = math.max(o.last or 0, m.at)
            local l = BYKEY[key]
            if l and l.steps then o.step = math.min(#l.steps, math.max(o.step or 0, o.by[m.who])) end
        end
    end
    return out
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
-- In a circle: each: a row for every player's match (who names it);
-- else the matches played together as one.
function Stats.Matches(bg, all, each)
    if Stats.circle and all ~= false then
        local list = Each(bg)
        return each and list or Together(list)
    end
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
    if Stats.circle then
        local t = TotalOf(Stats.Matches())
        if t then for k in pairs(s) do s[k] = t[k] or 0 end s.first = t.first end
        return s
    end
    for _, b in ipairs(Stats.Stores()) do
        for _, t in pairs(b and b.totals or {}) do
            for k in pairs(s) do s[k] = s[k] + (t[k] or 0) end
            if t.first and (not s.first or t.first < s.first) then s.first = t.first end
        end
    end
    return s
end

---------------------------------------------------------------------------
-- Queue times (3.11): every battleground queue joined, kept per character
-- as b.queue (Queue.lua): { bg, at (when you joined), w (seconds until it
-- was answered: the call came, or you left), est (the game's guess, s),
-- out ("in": went in, "miss": the call came and went, "left": you left the
-- queue), g (group size, 1 alone) }. A circle's come from their summaries.
---------------------------------------------------------------------------

-- Every wait in scope, in no order. In a circle a group's queue (the same
-- battleground, joined within the TOGETHER window) counts once.
function Stats.Waits()
    local out = {}
    if Stats.circle then
        local seen = {}
        for _, st in ipairs(Stats.CircleStores()) do
            for _, q in ipairs(type(st.queue) == "table" and st.queue or {}) do
                local k = q.bg .. ":" .. math.floor((q.at or 0) / Stats.TOGETHER)
                if (q.g or 1) <= 1 or not seen[k] then seen[k] = true out[#out + 1] = q end
            end
        end
        return out
    end
    for _, b in ipairs(Stats.Stores()) do
        for _, q in ipairs(type(b.queue) == "table" and b.queue or {}) do out[#out + 1] = q end
    end
    return out
end

-- The sums the Record shows: n (queues), avg (wait until the call),
-- est (the game's guess, on the same queues), long, secs (all time
-- queued, left queues too), blocks[1..4] (six-hour blocks by the hour you
-- joined: n, sum), best (the block with the shortest average, two waits
-- or more), fields (per battleground: key, name, n, sum), went, miss,
-- left, leftSecs.
function Stats.QueueSum(list)
    local Q = { n = 0, sum = 0, secs = 0, went = 0, miss = 0, left = 0, leftSecs = 0, blocks = {}, fields = {} }
    for i = 1, 4 do Q.blocks[i] = { n = 0, sum = 0 } end
    local es, en, by = 0, 0, {}
    for _, q in ipairs(list or {}) do
        local w = tonumber(q.w)
        if w and w >= 0 then
            Q.n = Q.n + 1
            Q.secs = Q.secs + w
            if q.out == "left" then
                Q.left, Q.leftSecs = Q.left + 1, Q.leftSecs + w
            else
                if q.out == "miss" then Q.miss = Q.miss + 1 else Q.went = Q.went + 1 end
                Q.sum = Q.sum + w
                Q.long = math.max(Q.long or 0, w)
                if q.est and q.est > 0 then es, en = es + q.est, en + 1 end
                local b = Q.blocks[math.floor(tonumber(date("%H", q.at)) / 6) + 1]
                b.n, b.sum = b.n + 1, b.sum + w
                local f = by[q.bg]
                if not f then
                    local F = Battle.BY and Battle.BY[q.bg]
                    f = { key = q.bg, name = F and F.name or q.bg, n = 0, sum = 0 }
                    by[q.bg] = f
                    Q.fields[#Q.fields + 1] = f
                end
                f.n, f.sum = f.n + 1, f.sum + w
            end
        end
    end
    local popped = Q.went + Q.miss
    Q.avg = popped > 0 and Q.sum / popped or nil
    Q.est = en > 0 and es / en or nil
    for i, b in ipairs(Q.blocks) do
        if b.n >= 2 and (not Q.best or b.sum / b.n < Q.blocks[Q.best].sum / Q.blocks[Q.best].n) then Q.best = i end
    end
    table.sort(Q.fields, function(a, b) return a.n > b.n end)
    return Q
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
    out.est = { n = N(exp), win = N(Wv), lose = N(Lv), from = n20, only = (not Wv and "losing") or (not Lv and "winning") or nil, per = exp }
    return out
end

-- The whole climb (3.11): Friendly, Honored, Revered and Exalted, each with
-- its floor, how full its own span is, the reputation still to go and the
-- matches that takes at your recent rate (RepEstimate's; nil while there
-- are too few matches or they gave nothing). The game reads only the
-- current standing's two thresholds; the floors above use its fixed
-- ladder (Friendly 3,000, Honored 9,000, Revered 21,000, Exalted 42,000).
-- { rep, est, steps = { { reaction, name, at, top, share, left, n, done } } }
Stats.LADDER = { { 5, 3000 }, { 6, 9000 }, { 7, 21000 }, { 8, 42000 } }
Stats.EXALTED_SPAN = 1000   -- Exalted's own bar: 42,000 to 42,999
function Stats.RepClimb(bg)
    local r = Stats.RepEstimate(bg)
    local rep = r.rep
    if not rep or not rep.cur then return nil end
    local cur, me = rep.cur, rep.reaction or 4
    local per = type(r.est) == "table" and r.est.per or nil
    local out = { rep = rep, est = r.est, steps = {} }
    local L = Stats.LADDER
    for i, s in ipairs(L) do
        local at = s[2]
        local top = L[i + 1] and L[i + 1][2] or (at + Stats.EXALTED_SPAN)
        -- the game's own numbers where it gives them (this standing's span)
        if s[1] == me and rep.lo and rep.hi and rep.hi > rep.lo then at, top = rep.lo, rep.hi
        elseif s[1] == me + 1 and rep.hi then at = rep.hi end
        local done = me >= s[1]
        local left = done and 0 or math.max(0, at - cur)
        local n
        if not done and per and per > 0 then
            n = math.ceil(left / per)
            if n > 20 then n = math.floor((n + 2.5) / 5) * 5 end
        end
        local share = me > s[1] and 1 or me < s[1] and 0
            or (s[1] == 8 and 1) or math.max(0, math.min(1, (cur - at) / math.max(1, top - at)))
        out.steps[#out.steps + 1] = { reaction = s[1], name = Stats.StandingName(s[1]), at = at, top = top,
            share = share, left = left, n = n, done = done }
    end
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
    if Stats.circle then return Stats.CircleFoes(max, side) end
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

-- A circle's old acquaintances: your own (every character's) and those
-- the others' summaries name, met in three matches or more, each match
-- once: { n, c, met, won, last, side, by = { [who] = n }, most (who) }.
function Stats.CircleFoes(max, side)
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    local other = mine == "Horde" and "Alliance" or "Horde"
    local F = {}
    local me = Battle.MyKey and Battle.MyKey() or ns.myName
    for k, e in pairs(gdb and type(gdb.bgFoes) == "table" and gdb.bgFoes or {}) do
        F[k] = { n = e.n, c = e.c, side = e.side or other, met = e.met or 0, won = e.won or 0, last = e.last, by = { [me] = e.met or 0 }, seen = {} }
    end
    for _, m in ipairs(Stats.Matches(nil, nil, true)) do
        if not m.mine then
            for _, f in ipairs(m.foes or {}) do
                local k = Battle.Key(f.n)
                local e = F[k]
                if not e then e = { n = f.n, c = f.c, met = 0, won = 0, by = {}, seen = {} } F[k] = e end
                e.c = e.c or f.c
                e.side = e.side or f.side or (m.side == "Horde" and "Alliance" or m.side == "Alliance" and "Horde" or other)
                local id = m.bg .. (m.side or "") .. math.floor(m.at / Stats.TOGETHER)
                e.by[m.who] = (e.by[m.who] or 0) + 1
                if not e.seen[id] then
                    e.seen[id] = true
                    e.met = e.met + 1
                    if m.res == "won" then e.won = e.won + 1 end
                    e.last = math.max(e.last or 0, m.at)
                end
            end
        end
    end
    local out = {}
    for _, e in pairs(F) do
        if e.met >= 3 and (not side or e.side == side) then
            local best
            for who, n in pairs(e.by) do if n > 0 and (not best or n > e.by[best] or (n == e.by[best] and who < best)) then best = who end end
            e.most = best
            out[#out + 1] = e
        end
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
