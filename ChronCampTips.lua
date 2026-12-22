local ADDON, ns = ...
local Book, LG, Page = ns.Book, ns.ChronLedger, ns.ChronCampaigns

---------------------------------------------------------------------------
-- The Campaigns tab's tooltips (visual-language.md 8b): a row of the deeds,
-- whatever it is; a mark on the campaign's map; the Reckoning's rows.
---------------------------------------------------------------------------
local T = Book.Tip

local SLOT = { "head", "neck", "shoulders", nil, "chest", "waist", "legs", "feet", "wrists", "hands",
    "ring", "ring", "trinket", "trinket", "back", "main hand", "off hand", "ranged" }

local function Name(e) return e.f and ns.DisplayName(e.f) or e.n and ns.DisplayName(e.n) or nil end
local function Coloured(name, class)
    if not name then return "a hand unseen" end
    if not (class and class ~= "unknown" and ns.ClassColor) then return name end
    local r, g, b = ns.ClassColor(class)
    return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
end
local function Zone(z) return z and ns.MapName(z) or nil end

-- What anything without a type of its own says: its name, when, where, and
-- the words its row had no room for.
local function Plain(e)
    T.Title(e.n or "A deed")
    T.What(T.When(e.t) .. (Zone(e.z) and ", " .. Zone(e.z) or ""))
    if e.what and e.what ~= "" then T.Note(e.what, true) end
end

-- One of the deeds: a run opens as it does in Dungeons, a match as in
-- Battlegrounds, gear as the item itself. mine: your own campaign (a
-- friend's brings only its rows).
local function Deed(e, mine)
    local DG, BG = ns.ChronDungeons, ns.ChronBattle
    if mine and e.k == "run" and e.dg and DG and DG.Find then
        local run = DG.Find(e.dg, e.t)
        if run then DG.RunTip(run) return end
    elseif mine and e.k == "bg" and e.m and BG and BG.MatchTip then
        BG.MatchTip(e.m, { full = true })
        return
    elseif mine and e.k == "gear" and e.item and DG and DG.ItemTip then
        if DG.FindKept(e.item, e.t) then return end
        DG.ItemTip(e.item)
        T.Rule()
        if SLOT[e.slot] then T.Fig("Kept on as", "your " .. SLOT[e.slot]) end
        T.Fig("Put on", T.When(e.t))
        return
    end
    Plain(e)
end

-- A row of the deeds. it: Page.Groups' item; tag: words that had no room.
function Page.RowTip(owner, it, camp, me, mine, tag)
    local e = it.e
    if it.deed then
        T.Open(owner)
        Deed(e, mine)
        T.Show()
        return
    end
    local key, slain, slew = e.f or e.n, 0, 0
    for _, k in ipairs(camp.kl or {}) do if key and (k.f or k.n) == key then slain = slain + 1 end end
    for _, d in ipairs(camp.dl or {}) do if key and (d.f or d.n) == key then slew = slew + 1 end end
    Book.FoeTooltip(owner, { slain = slain, slew = slew, name = Name(e), text = e.n, key = key, class = e.c, level = e.lv,
        race = e.ra, guild = e.gu, shot = e.shot, tag = tag and tag:sub(1, 1):upper() .. tag:sub(2) or nil,
        waypoint = e.z and e.x and true }, me)
end

-- Everyone in a list of kills or deaths: { name (coloured), n, t (the last) }, the most first.
local function Who(list, z)
    local by, out = {}, {}
    for _, e in ipairs(list or {}) do
        if not z or e.z == z then
            local key = e.f or e.n or ""
            local w = by[key]
            if not w then w = { name = Coloured(Name(e), e.c), n = 0, t = 0 } by[key], out[#out + 1] = w, w end
            w.n, w.t = w.n + 1, math.max(w.t, e.t or 0)
        end
    end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.t > b.t end)
    return out
end
local function Clock(t) return (T.When(t):match(", (.+)$")) end
local function Lines(list, title, c)
    if #list == 0 then return end
    T.Rule()
    T.Head(title)
    T.List(list, 4, function(w) T.Fig(w.name, w.n > 1 and T.Times(w.n) or w.t > 0 and Clock(w.t) or "once", c, T.WHAT) end)
end

-- A mark on the campaign's map: who fell there and who felled you.
function Page.StopTip(p, camp, me)
    local yours = me == "You" or me == ns.myName
    T.Title(Zone(p.z) or "Somewhere unknown")
    local slain, fell = Who(camp.kl, p.z), Who(camp.dl, p.z)
    local lo, hi
    for _, list in ipairs({ camp.kl or {}, camp.dl or {} }) do
        for _, e in ipairs(list) do if e.z == p.z and e.t then lo, hi = math.min(lo or e.t, e.t), math.max(hi or e.t, e.t) end end
    end
    if lo then T.What(T.When(lo) .. (hi - lo >= 60 and " to " .. (T.Day(lo) == T.Day(hi) and Clock(hi) or T.When(hi)) or "")) end
    if p.k + p.d == 0 then T.Note((yours and "You" or me) .. " rode through. Nobody fell here.") return true end
    T.Rule()
    if p.k > 0 then T.Fig("Slain", p.k, T.HEAD) end
    if p.d > 0 then T.Fig((yours and "You" or me) .. " fell", T.Times(p.d), T.DEATH) end
    Lines(slain, "Slain here")
    Lines(fell, "Felled by", T.DEATH)
    return true
end

-- The Reckoning's rows that have more to say: tip functions by key.
function Page.ReckTips(camp)
    local kl, dl = camp.kl or {}, camp.dl or {}
    local out = {}
    if #kl > 0 then
        out.slain = function()
            local by, list = {}, {}
            for _, e in ipairs(kl) do
                local c = e.c or "unknown"
                if not by[c] then by[c] = { c = c, n = 0 } list[#list + 1] = by[c] end
                by[c].n = by[c].n + 1
            end
            table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.c < b.c end)
            T.Title("Slain, by class")
            T.Rule()
            T.List(list, 5, function(e)
                local name = e.c ~= "unknown" and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.c] or e.c) or "Unknown"
                T.Bar(Coloured(name, e.c), e.n / #kl, e.n, nil, T.WHAT)
            end)
            return true
        end
    end
    if #dl > 0 then
        out.fell = function()
            T.Title("Deaths")
            Lines(Who(dl), "Felled by", T.DEATH)
            return true
        end
    end
    local runs = {}
    for _, d in ipairs(Page.Deeds(camp)) do if d.k == "run" then runs[#runs + 1] = d end end
    if #runs > 0 then
        out.runs = function()
            T.Title("Dungeons and raids")
            T.Rule()
            T.List(runs, 5, function(d) T.Fig(d.n, ((d.what or ""):gsub(" \194\183 ", ", ")), nil, T.WHAT) end)
            return true
        end
    end
    return out
end
