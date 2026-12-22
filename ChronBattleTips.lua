local ADDON, ns = ...
local Book, BG, LG = ns.Book, ns.ChronBattle, ns.ChronLedger
local Battle, Laurels, Stats = ns.Battle, ns.Laurels, ns.BattleStats

---------------------------------------------------------------------------
-- The Battlegrounds tab's tooltips (visual-language.md 8b): a match, a base,
-- a chart's bar, a condition of the win rates, the climb. One of each, used
-- wherever that thing is on a page.
---------------------------------------------------------------------------
local T = Book.Tip

local FIELD = { AB = 0, WSG = 1, AV = 2, DI = 3 }
function BG.FieldEmblem(bg) return FIELD[bg] and T.Cell("fields", FIELD[bg], 1024, 256) or nil end

local function FieldName(bg) return Battle.BY[bg] and Battle.BY[bg].name or "A battleground" end
local function PlaceName(bg, key)
    if key == "road" then return "the road" end
    for _, p in ipairs(Battle.PLACES[bg] or {}) do if p.key == key then return p.name end end
    return key
end
-- { key, n } of a match's places by a figure (the roads too), the most first.
local function Places(m, field)
    local out = {}
    for k, e in pairs(m.place or {}) do if (e[field] or 0) > 0 then out[#out + 1] = { k, e[field] } end end
    if m.road and (m.road[field] or 0) > 0 then out[#out + 1] = { "road", m.road[field] } end
    table.sort(out, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    return out
end

-- A match. opt.hint: what a click does; opt.full: its blows and length too,
-- where the page doesn't have them beside it.
function BG.MatchTip(m, opt)
    if not m then return false end
    opt = opt or {}
    T.Emblem(BG.FieldEmblem(m.bg))
    T.Title(FieldName(m.bg))
    T.What(T.When(m.at))
    local score = m.score and m.score[1] and m.score[2] and (", %s to %s"):format(LG.Comma(m.score[1]), LG.Comma(m.score[2])) or ""
    T.State((m.res == "won" and "Won" or m.res == "lost" and "Lost" or "Left early") .. score, m.res == "won" and T.WON or T.GREY)
    if BG.Words() and m.who then T.Note("Fought by " .. BG.Them(m.who)) end
    T.Rule()
    if (m.honor or 0) > 0 then T.Fig("Honour", LG.Comma(m.honor), T.HEAD) end
    if m.hk then T.Fig("Honour kills", m.hk) end
    if opt.full then
        if m.kb then T.Fig("Killing blows", m.kb) end
        if BG.Mins(m.len) then T.Fig("Length", BG.Mins(m.len)) end
    end
    local spent = Places(m, "secs")[1]
    if spent and spent[2] >= 30 then
        T.Fig("Most time", ("%s, %s"):format(spent[1] == "road" and "on the road" or "at the " .. PlaceName(m.bg, spent[1]), BG.Mins(spent[2])))
    end
    local falls, bits = Places(m, "f"), {}
    for i, e in ipairs(falls) do
        if i <= 3 then bits[i] = T.Times(e[2]) .. (e[1] == "road" and " on the road" or " at the " .. PlaceName(m.bg, e[1])) end
    end
    if #bits > 0 then T.Fig("You fell", table.concat(bits, ", "), T.DEATH)
    elseif (m.d or 0) > 0 then T.Fig("Deaths", m.d, T.DEATH) end
    if not (m.hk or m.kb or spent or #bits > 0) then T.Note("The scoreboard's figures weren't read at this match's end.", true) end
    local names = {}
    for _, k in ipairs(m.laurels or {}) do
        for _, l in ipairs(Laurels.For(m.bg)) do if l.key == k then names[#names + 1] = l break end end
    end
    for i, l in ipairs(names) do
        if i > 3 then T.Note("and " .. (#names - 3) .. " more laurels") break end
        T.Fig(i == 1 and (#names > 1 and "Laurels" or "Laurel") or " ", l.name, T.TIER[Laurels.Tier(l)] or T.WHAT)
    end
    if opt.hint then T.Hint(opt.hint) end
end

-- What each base of a battleground comes to over the matches: its time, the
-- matches your side held it and won those, taken, saved, fell; the roads last.
function BG.Bases(bg, list)
    local places, tot = {}, 0
    for _, p in ipairs(Battle.PLACES[bg]) do places[#places + 1] = { bg = bg, key = p.key, name = p.name } end
    places[#places + 1] = { bg = bg, key = "road", name = "The roads", road = true }
    for _, p in ipairs(places) do
        p.secs, p.held, p.hw, p.t, p.s, p.f = 0, 0, 0, 0, 0, 0
        for _, m in ipairs(list) do
            local e = p.road and m.road or (m.place and m.place[p.key])
            if e then
                p.secs, p.t, p.s, p.f = p.secs + (e.secs or 0), p.t + (e.t or 0), p.s + (e.s or 0), p.f + (e.f or 0)
                if (m.res == "won" or m.res == "lost") and (e.held or 0) > 0 then
                    p.held = p.held + 1
                    if m.res == "won" then p.hw = p.hw + 1 end
                end
            end
        end
        tot = tot + p.secs
    end
    places.tot = tot
    for _, p in ipairs(places) do p.tot = tot end
    return places
end

local function Never(n) return n > 0 and T.Times(n) or "never" end
function BG.BaseTip(p)
    T.Emblem(BG.FieldEmblem(p.bg))
    T.Title(p.name)
    T.What(FieldName(p.bg))
    T.Rule()
    T.Fig("Your time there", p.secs >= 30 and BG.Hours(p.secs) or "none yet", T.HEAD)
    if p.tot > 0 then T.Bar("Share of your time", p.secs / p.tot, BG.Pct(p.secs / p.tot)) end
    if p.held > 0 then T.Bar("Won when held", p.hw / p.held, ("%s of %d"):format(BG.Pct(p.hw / p.held), p.held)) end
    T.Rule()
    if not p.road then
        T.Fig("Taken by you", Never(p.t))
        T.Fig("Saved by you", Never(p.s))
    end
    T.Fig("You fell here", Never(p.f), p.f > 0 and T.DEATH or nil)
end

-- A bar that counts matches (a week, a length, an hour, a weekday): what it
-- is, how many, how many of them won, and its share. all: the matches the
-- bars add up to.
function BG.BarTip(title, note, n, won, all)
    if not n or n == 0 then return false end
    T.Title(title)
    if note then T.Note(note) end
    T.Rule()
    T.Fig("Matches", n, T.HEAD)
    T.Bar("Won", won / n, ("%d, %s"):format(won, BG.Pct(won / n)))
    if all and all > n then T.Bar("Share of your matches", n / all, BG.Pct(n / all), nil, nil, T.BAR.rest) end
end

-- What a condition of the win rates counts, in words.
local COND = {
    guild = "Matches with at least one guildmate on your team.",
    noguild = "Matches with nobody from your guild on your team.",
    sit1 = "The first match after an hour or more without one.",
    sitn = "Matches begun within an hour of the one before.",
    eve = "Matches you joined from 6 PM to midnight.",
    day = "Matches you joined from midnight to 6 PM.",
    grudge = "Matches with someone you hold a grudge against on the other side.",
    claim = "Matches where your side was first to claim a base.",
}
local function Counts(c)
    if COND[c.key] then return COND[c.key] end
    if c.key:match("^held:") then return "Matches where your side held it, for any length of time." end
    if c.key:match("^first:") then return "Matches where it was the first base you went to." end
    if c.key:match("^mate:") then return "Matches with them on your team." end
end
function BG.CondTip(c, own)
    T.Title(c.label)
    local what = Counts(c)
    if what then T.Note(what, true) end
    T.Rule()
    if c.short then
        T.Bar("Matches so far", c.n / Stats.MIN, ("%d of %d"):format(c.n, Stats.MIN))
        T.Fig("Won so far", ("%d, %s"):format(c.won, BG.Pct(c.rate)), T.HEAD)
    else
        T.Bar("Won", c.rate, ("%s of %d"):format(BG.Pct(c.rate), c.n), T.HEAD)
    end
    if own.rate then T.Bar("All your matches", own.rate, ("%s of %d"):format(BG.Pct(own.rate), own.n), nil, nil, T.BAR.rest) end
end

-- The climb: what is left to the next standing and what a match gives.
function BG.RepTip(bg)
    local r = Stats.RepEstimate(bg)
    local rep = r.rep
    if not rep then return false end
    local foe = ns.faction and ns.faction.foe
    T.Emblem(T.CREST[foe == "Alliance" and "Horde" or foe == "Horde" and "Alliance"])
    T.Title(rep.name or "Reputation")
    T.What(Stats.StandingName(rep.reaction))
    if r.est == "exalted" then return end
    T.Rule()
    if rep.hi and rep.cur then
        T.Fig("Left to " .. Stats.StandingName((rep.reaction or 4) + 1), LG.Comma(rep.hi - rep.cur), T.HEAD)
    end
    if type(r.est) == "table" then
        T.Fig("A match gives you", "about " .. math.floor(r.est.per + 0.5))
        T.Note(("Averaged over your last %s."):format(BG.Plural(r.est.from, "match", "matches")))
    end
end

---------------------------------------------------------------------------
-- Targets laid afresh each time a page is drawn: h:Start(), then h:Row(...)
-- for each, then h:Done(). tip() builds the tooltip (false: none); click().
---------------------------------------------------------------------------
local Hots = {}
Hots.__index = Hots
function BG.Hots(parent) return setmetatable({ p = parent, n = 0 }, Hots) end
function Hots:Start() self.n = 0 end
function Hots:Row(x0, y0, x1, y1, tip, click)
    self.n = self.n + 1
    local h = self[self.n]
    if not h then
        h = LG.Hot(self.p)
        Book.Hover.Row(h, { click = function() return h.click ~= nil end })
        self[self.n] = h
    end
    h.tip, h.click = tip, click
    Book.Box(h, x0, y0, x1, y1)
    h:Show()
    return h
end
function Hots:Done() for i = self.n + 1, #self do self[i]:Hide() end end
