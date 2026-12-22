-- Warpath: what the Friends & Foes tab lists and says (3.10.6)
-- Four views under one swapper: Foes (your fights by day, then the names you
-- marked), Allies, Guild and Everyone (their week, then each of them). For a
-- view, Rows() gives the left page's rows; Page(item) gives the right page
-- for one of them. ChronGrudges.lua draws both; nothing here touches a frame.
-- The numbers come from Fights.lua, the marks from Grudge.lua.
--
-- A row: { full = its key, kind, head = its group's heading, name, class, lv,
-- pic ("blades", "mugs", "crest") or crest (a side), sub, green, score or n,
-- note, r = a mark's record }.
local ADDON, ns = ...
local Grudge, Fights = ns.Grudge, ns.Fights
local Book = ns.Book

local cfg, myName
ns.OnBind(function() cfg, myName = ns.cfg, ns.myName end)

local FL = {}
ns.FoesList = FL

FL.VIEWS = { "Foes", "Allies", "Guild", "Everyone" }
FL.FOES, FL.ALLIES, FL.GUILD, FL.ALL = 1, 2, 3, 4
local CIRCLE = { [2] = "allies", [3] = "guild", [4] = "all" }
FL.CIRCLE = CIRCLE
local DOT, DASH = "  \194\183  ", "\226\128\147"
FL.DASH = DASH
local WEEK, NIGHT = 7 * 86400, 6 * 3600      -- a day runs to six in the morning

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

local function Cap(s) return (s:gsub("^%l", string.upper)) end
local function Num(n) return ns.NumberWord(n) end
local function Many(n, one, many) return Num(n) .. " " .. (n == 1 and one or many or one .. "s") end
local function Times(n) return n == 1 and "once" or n == 2 and "twice" or (Num(n) .. " times") end

local function MonthDay(t)
    local d = date("*t", t)
    return ns.MonthName(d.month) .. " " .. d.day
end
local function LongDate(t) return ns.DayName(date("*t", t).wday) .. ", " .. MonthDay(t) end
local function Clock(t) return date("%H:%M", t) end

local function AgoWords(t)
    local s = math.max(0, time() - t)
    if s < 120 then return "a minute ago" end
    if s < 3600 then return math.floor(s / 60) .. " minutes ago" end
    if s < 86400 then return s >= 7200 and (math.floor(s / 3600) .. " hours ago") or "an hour ago" end
    local d = math.floor(s / 86400)
    return d == 1 and "yesterday" or (d .. " days ago")
end

local function Zone(z) return z and Cap(ns.MapName(z) or "") or "" end

-- A place said the way players shorten it, for a line with little room.
local SHORT = { ["Hillsbrad Foothills"] = "Hillsbrad", ["Eastern Plaguelands"] = "E. Plaguelands",
    ["Western Plaguelands"] = "W. Plaguelands", ["Stranglethorn Vale"] = "Stranglethorn",
    ["Arathi Highlands"] = "Arathi", ["Alterac Mountains"] = "Alterac", ["Dustwallow Marsh"] = "Dustwallow",
    ["The Hinterlands"] = "Hinterlands", ["Un'Goro Crater"] = "Un'Goro" }
FL.SHORT = SHORT
local function Place(z) local n = Zone(z) return SHORT[n] or n end

local function Shown(full) return ns.DisplayName and ns.DisplayName(full) or full end

-- "Sneedle" for Sneedle Mire, but "The Karoney" whole.
local function First(name)
    name = Shown(name) or ""
    return name:match("^The .+") or name:match("^%S+") or name
end

local function Me()
    local me = Shown(myName or "")
    return (me and me:match("^%S+")) or "You"
end

-- "Sneedle, Karoney and you"; past three names, "and four others"
local function Names(list, last)
    local out = {}
    for i, n in ipairs(list) do
        if i == 3 and #list > 3 then out[i] = Num(#list - 2) .. " others" break end
        out[i] = n
    end
    if last then out[#out + 1] = last end
    if #out < 2 then return out[1] or "" end
    return table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out]
end

-- "ten to nothing"
local function Score(k, d) return Num(k) .. " to " .. (d == 0 and "nothing" or Num(d)) end

local function LastSeen(r)
    if Grudge.Own(r) then
        local met
        for _, e in ipairs(r.log or {}) do if e.k == "p" and (not met or e.t > met) then met = e.t end end
        if met and met >= (r.seen and r.seen.t or 0) then return "in your group " .. AgoWords(met) end
    end
    if r.seen then return Zone(r.seen.z) .. ", " .. AgoWords(r.seen.t) end
    return Book.Voice("seen", "unseen since ") .. MonthDay(r.added or time()):gsub("^(%a%a%a)%a*", "%1")
end
FL.LastSeen = LastSeen

local function WhoLine(r)
    local bits = {}
    if r.lv then bits[#bits + 1] = "Level " .. (r.lv == -1 and "??" or tostring(r.lv)) end
    if r.ra then bits[#bits + 1] = r.ra end
    if r.class then bits[#bits + 1] = ns.ClassName(r.class) end
    local s = #bits > 0 and table.concat(bits, " ") or "Class unknown"
    if r.gu then s = s .. DOT .. "<" .. r.gu .. ">" end
    return s
end
FL.WhoLine = WhoLine

FL.Cap, FL.Num, FL.Times, FL.MonthDay, FL.LongDate, FL.Clock, FL.AgoWords, FL.Zone, FL.Place, FL.First, FL.Me =
    Cap, Num, Times, MonthDay, LongDate, Clock, AgoWords, Zone, Place, First, Me

-- What to do, under a short list and on an empty page.
function FL.HowTo(v)
    if v == FL.ALLIES then
        return "An ally shares the war with you from any guild: kills, deaths and sightings, both ways."
            .. " Both of you need the newest Warpath, and they must accept."
    elseif v ~= FL.FOES then
        return "Everyone here runs Warpath and shares their fights."
    end
    local g = cfg and cfg.grudge or {}
    local s = "Your fights out in the world are set down here."
    if g.auto == "add" then
        s = s .. " Whoever kills you" .. ((g.after or 1) > 1 and " again and again" or "") .. " is marked for you."
    elseif g.auto ~= "off" then
        s = s .. " Whoever kills you is named in Enemies Nearby for an hour."
    end
    return s .. " To be told about someone whenever you meet, on either side, mark their name."
end

---------------------------------------------------------------------------
-- Foes: your fights, then the names you marked
---------------------------------------------------------------------------

-- Enemies whose names nobody caught count for one: how many isn't known.
local function Enemies(f) return #f.foes + (f.unseen > 0 and 1 or 0) end
FL.Enemies = Enemies

local function FightRow(f, big)
    local one = Enemies(f) == 1 and f.foes[1]
    local it = { full = f.id, kind = "fight", fight = f, big = big or nil, head = LongDate(f.t - NIGHT),
        score = { f.kills, f.deaths }, note = big and "this week's biggest" or nil }
    if one then
        it.name, it.class, it.lv, it.who = Shown(one.full), one.class, one.lv, one.full
        it.crest = ns.faction.foe
        it.sub = Place(f.z) .. ", " .. Clock(f.t)
    else
        it.name, it.pic = Zone(f.z), "blades"
        it.sub = Clock(f.t) .. DOT .. (#f.foes == 0 and "nobody seen" or #f.foes .. (f.unseen > 0 and " enemies or more" or " enemies"))
    end
    return it
end

local function MarkRow(it)
    local r = it.r
    local made = r.why and r.why.k == "kill" or r.auto
    local own = Grudge.Own(r)
    return { full = it.full, kind = "mark", r = r, head = made and "Marked for killing you" or "Marked by hand",
        name = Shown(it.full), who = it.full, class = r.class, lv = r.lv, crest = Grudge.Side(r), last = made and 1 or 0,
        sub = own and not r.seen and "your own side" or LastSeen(r), at = r.seen and r.seen.t or r.added or 0 }
end

local function Marks(list)
    local out = {}
    for _, it in ipairs(list) do out[#out + 1] = MarkRow(it) end
    table.sort(out, function(a, b)
        if a.last ~= b.last then return a.last < b.last end
        if a.at ~= b.at then return a.at > b.at end
        return a.full < b.full
    end)
    return out
end

-- The book's preview: the made-up names' own encounters as fights.
local function SampleFights(list)
    local ev = {}
    for _, it in ipairs(list) do
        for _, e in ipairs(it.r.log) do
            if e.k == "k" or e.k == "d" then
                ev[#ev + 1] = { t = e.t, k = e.k, z = e.z, full = it.full, class = it.r.class, lv = it.r.lv, ra = it.r.ra, gu = it.r.gu }
            end
        end
    end
    return Fights.Group(ev)
end

local function FoesRows(preview)
    local held, fights, big
    if preview then
        held = FL.Samples(time())
        fights = SampleFights(held)
    else
        held = Grudge.List()
        fights, big = Fights.List()
    end
    local out = {}
    for _, f in ipairs(fights) do out[#out + 1] = FightRow(f, f == big) end
    for _, it in ipairs(Marks(held)) do out[#out + 1] = it end
    local k = #fights == 0 and "No fights yet" or Cap(Many(#fights, "fight"))
    if #held > 0 then k = k .. DOT .. Num(#held) .. " marked" end
    return out, k
end

-- One line on how a fight went. Name: how to say theirs (whole, or First).
local function FightWords(f, Name)
    local w = f.foes[1]
    Name = Name or Shown
    if w and w.d > 0 then
        local s = Name(w.full) .. " killed you" .. (w.d > 1 and " " .. Times(w.d) or "")
        if w.paid then
            local m = math.max(1, math.ceil((w.paid - w.fell) / 60))
            return s .. ", and fell to you " .. (m == 1 and "a minute" or Num(m) .. " minutes") .. " later."
        elseif w.friend then
            return s .. ". " .. First(w.friend.who) .. " avenged you."
        end
        return s .. " and got away."
    end
    if f.deaths > 0 then return "You never saw who killed you." end
    if w and w.k > 1 then return Name(w.full) .. " fell to you " .. Times(w.k) .. ", and you never fell." end
    if #f.foes == 1 then return Name(w.full) .. " fell to you." end
    return "You never fell."
end
FL.FightWords = FightWords

local function Length(s)
    local m = math.floor(s / 60 + 0.5)
    if m < 1 then return nil end
    if m == 1 then return "one minute" end
    if m < 60 then return Num(m) .. " minutes" end
    local h, r = math.floor(m / 60), m % 60
    return (h == 1 and "an hour" or Num(h) .. " hours") .. (r > 0 and " and " .. (r == 1 and "a minute" or Num(r) .. " minutes") or "")
end

local function Lead(k, d) return k > d and "Ahead" or d > k and "Behind" or "Even" end

local function FightPage(it)
    local f, foe = it.fight, ns.faction.foe
    local rows = {}
    for i = #f.ev, 1, -1 do
        local e = f.ev[i]
        rows[#rows + 1] = { t = e.t, k = e.full and e.k or e.k .. "?", z = e.z, full = e.full, class = e.class, right = "", j = i }
    end
    local alone = it.pic == nil
    local w = f.foes[1]
    local long = Length(f.last - f.t)
    local n = #f.foes
    local who
    if alone then
        who = WhoLine(w)
    elseif n == 0 then
        who = "Nobody seen" .. (long and ", " .. long or "")
    else
        who = Cap(Num(n)) .. (f.unseen > 0 and " or more" or "") .. " of the " .. tostring(foe) .. (long and ", " .. long or "")
    end
    return { geo = alone and "total" or "fight", title = it.name, class = alone and w.class or nil, who = who,
        kick = LongDate(f.t) .. DOT .. Clock(f.t), side = foe,
        left = { name = Me(), me = true, n = f.kills }, right = { name = alone and it.name or tostring(foe), class = alone and w.class or nil, key = alone and w.full or nil, n = f.deaths, lost = true },
        lead = f.deaths - f.kills, cap = it.big and "This week's biggest" or alone and Zone(f.z) or Lead(f.kills, f.deaths) .. DOT .. f.kills .. DASH .. f.deaths,
        prose = FightWords(f), prose2 = FightWords(f, First), bare = true, foes = not alone and f.foes or nil, logHead = "What happened", rows = rows, one = alone and w.full or nil, oneClass = alone and w.class or nil }
end

-- A mark: its account, your note, and every meeting, newest first. One whose
-- log has no inscription (from before the log, 3.5) gets one line, dated when
-- it was added; so does the death that made it, where the log lacks it.
function FL.MarkLog(full, r)
    local ev = {}
    local has, fell = false, false
    for j, e in ipairs(r.log or {}) do
        if e.k == "g" or e.k == "a" then has = true end
        if e.k == "d" then fell = true end
        ev[#ev + 1] = { t = e.t or 0, k = e.k, z = e.z, full = full, class = r.class, j = j }
    end
    local w = r.why
    if not fell and w and w.k == "kill" and w.t then
        ev[#ev + 1] = { t = w.t, k = "d", z = w.z, full = full, class = r.class, j = 0 }
    end
    if not has then
        ev[#ev + 1] = { t = r.added or 0, k = r.auto and "a" or "g", full = full, class = r.class, j = math.huge }
    end
    table.sort(ev, function(a, b)
        if a.t ~= b.t then return a.t > b.t end
        return a.j > b.j
    end)
    return ev
end

local function MarkPage(it)
    local r = it.r
    local own, kills, deaths = Grudge.Own(r), r.kills or 0, r.deaths or 0
    local score = " \194\183 " .. kills .. DASH .. deaths
    local function V(n) return (n or 0) == 0 and "none" or tostring(n) end
    local seen = LastSeen(r):gsub("^unseen since", "not since"):gsub("^gone since", "not since"):gsub("^last seen ", "")
    local acct
    if own then       -- nobody slays their own side: what you know of them instead
        local n = 0
        for _, e in ipairs(r.log or {}) do if e.k == "p" then n = n + 1 end end
        acct = { { "Joined your group", n == 0 and "never" or Times(n) }, { "Last seen", seen } }
    else
        acct = { { "Avenged", V(r.settled) }, { "Last seen", seen } }
    end
    return { geo = "mark", title = it.name, class = r.class, who = WhoLine(r),
        kick = "Marked " .. LongDate(r.added or time()) .. (r.auto and ", added automatically" or ""), side = Grudge.Side(r),
        own = own, left = { name = Me(), me = true, n = kills },
        right = { name = it.name, class = r.class, key = it.full, n = deaths, lost = true, side = Grudge.Side(r) },
        lead = deaths - kills, cap = own and "Your own side" or kills + deaths == 0 and "No blood yet"
            or (deaths > kills and "Blood owed" or kills > deaths and "Avenged" or "Even") .. score,
        note = r.note, prose = Grudge.Why(r), mark = it.full, acct = acct, logHead = "Encounters", rows = FL.MarkLog(it.full, r) }
end

---------------------------------------------------------------------------
-- A circle's week
---------------------------------------------------------------------------

local function Together(v, w, name, sub, pic)
    return { full = "all", kind = "week", view = v, week = w, head = "Together", name = name, sub = sub, pic = pic, n = w.kills }
end

-- What's known of someone's class and level: the log's, else your own
-- characters' or an ally's.
local function Known(name, class, lv)
    local who = Book.WhoIs(Shown(name), class, { level = lv })
    class, lv = who.class, who.level
    local k = Fights.Norm(name)
    local p = not (class and lv) and ns.Allies and ns.Allies.Player(k)
    if p then class, lv = class or p.chars[k].k, lv or p.chars[k].l end
    return class, lv and lv > 0 and lv or nil
end

-- own: one person's fights, so a line says where and how many, not who.
local function FightLines(rows, own)
    local out = {}
    for i, f in ipairs(rows) do
        out[i] = { t = f.t, k = "fr", z = f.z, kills = f.kills, deaths = f.deaths, j = i }
        if own then
            local n = Enemies(f)
            out[i].right = #f.foes > 0 and n .. (n == 1 and " enemy" or " enemies") or ""
        else
            out[i].full, out[i].class = f.who, (Known(f.who, f.class))
        end
    end
    return out
end

local function Best(b)
    if not b then return nil end
    return (b.mine and "Your best" or First(b.who) .. "'s best") .. " was " .. Score(b.kills, b.deaths) .. " in " .. Zone(b.z)
        .. ", on " .. MonthDay(b.t) .. "."
end

-- The allies among a circle's people, by first name.
local function AlliesIn(people)
    local out, seen = {}, {}
    for _, m in ipairs(people) do
        local p = not m.mine and ns.Allies and ns.Allies.Player(Fights.Norm(m.name))
        if p and not seen[p] then seen[p] = true out[#out + 1] = First(ns.Allies.NameOf(p) or m.name) end
    end
    return out
end

local function WeekPage(it)
    local w, v = it.week, it.view
    local foe, mine = ns.faction.foe, Grudge.MySide()
    local prose = Best(w.best)
    if v == FL.GUILD then
        local top = w.people[1]
        prose = nil
        if top and top.kills > 0 then
            prose = (top.mine and "You" or First(top.name)) .. " made " .. (top.kills == w.kills and (w.kills == 1 and "the only kill" or "all " .. w.kills .. " kills")
                or top.kills .. " of the " .. w.kills .. " kills") .. "."
        end
        local also = AlliesIn(w.people)
        if #also > 0 then
            prose = (prose and prose .. " " or "") .. Names(also) .. (#also == 1 and " is an ally too." or " are allies too.")
        end
    end
    local quiet = w.kills + w.deaths == 0
    return { geo = "total", title = "This Week", who = Cap(it.sub), kick = MonthDay(time() - WEEK) .. " to " .. MonthDay(time()), side = mine,
        mugs = v == FL.ALLIES, left = { name = FL.VIEWS[v], n = w.kills }, right = { name = tostring(foe), n = w.deaths, lost = true },
        lead = w.deaths - w.kills, cap = quiet and "A quiet week" or Lead(w.kills, w.deaths) .. DOT .. w.kills .. DASH .. w.deaths,
        prose = prose or "No kills this week.", logHead = "Latest fights", rows = FightLines(w.rows), none = "Nobody has fought yet." }
end

local function Sum(week, keep)
    local n = 0
    for _, m in ipairs(week.people) do if keep(m) then n = n + m.kills end end
    return n
end

---------------------------------------------------------------------------
-- Allies
---------------------------------------------------------------------------

local function CharsOf(p, week)
    local list = {}
    for k, c in pairs(p.chars or {}) do
        local m
        for _, q in ipairs(week.people) do if Fights.Norm(q.name) == k then m = q end end
        list[#list + 1] = { key = k, n = c.n, k = c.k or m and m.class, l = math.max(c.l or 0, m and m.level or 0), at = c.at or 0,
            kills = m and m.kills or 0, on = ns.Allies.Online(c.n) and true or false }
    end
    table.sort(list, function(a, b)
        if a.on ~= b.on then return a.on end
        if a.kills ~= b.kills then return a.kills > b.kills end
        if a.at ~= b.at then return a.at > b.at end
        return tostring(a.n) < tostring(b.n)
    end)
    return list
end

local function Heard(c)
    return c.on and "online now" or c.at > 0 and "last heard from " .. AgoWords(c.at) or "no word yet"
end

local function AllyRow(p, c, head, chars)
    return { full = "ally:" .. c.key, kind = "ally", ally = p, char = c, chars = chars, head = head, name = Shown(c.n), who = c.n,
        class = c.k, lv = c.l > 0 and c.l or nil, crest = Grudge.MySide(), sub = p.hide and "hidden from your pages" or Heard(c),
        green = c.on and not p.hide, n = c.kills }
end

local function AlliesRows()
    local A, week = ns.Allies, Fights.Week("allies")
    local asks, waits, players, count = {}, {}, {}, 0
    for _, p in ipairs(A and A.List() or {}) do
        local name = A.NameOf(p) or "Someone"
        local c = p.chars and p.chars[p.main] or {}
        if p.st == "req" or p.st == "asked" then
            local req = p.st == "req"
            local list = req and asks or waits
            list[#list + 1] = { full = "ally:" .. tostring(p.main), kind = "asking", ally = p, head = req and "Wants to be your ally" or "Asked, no answer yet",
                name = Shown(name), who = name, class = c.k, lv = c.l, crest = Grudge.MySide(), ask = req or nil,
                sub = req and AgoWords(p.at or time()) or "asked " .. AgoWords(p.at or time()) }
        else
            local e = { p = p, name = name, chars = CharsOf(p, week), kills = 0 }
            for _, x in ipairs(e.chars) do e.kills, e.on = e.kills + x.kills, e.on or x.on end
            count = count + #e.chars
            players[#players + 1] = e
        end
    end
    table.sort(players, function(a, b)
        if (a.p.hide or false) ~= (b.p.hide or false) then return not a.p.hide end
        if (a.on or false) ~= (b.on or false) then return a.on end
        if a.kills ~= b.kills then return a.kills > b.kills end
        return a.name < b.name
    end)
    local out, names = {}, {}
    for _, it in ipairs(asks) do out[#out + 1] = it end
    for _, e in ipairs(players) do if not e.p.hide then names[#names + 1] = First(e.name) end end
    if #names > 0 then out[#out + 1] = Together(FL.ALLIES, week, "All allies", Names(names, "you"), "mugs") end
    for _, e in ipairs(players) do
        local state = e.p.hide and "hidden" or e.on and "online now" or "away"
        if cfg and cfg.allyOne then
            local main = e.chars[1]
            for _, c in ipairs(e.chars) do if c.key == e.p.main then main = c end end
            local it = AllyRow(e.p, main, Cap(state), e.chars)
            it.n, it.green = e.kills, e.on and not e.p.hide
            if not e.p.hide then it.sub = (e.on and "online now" or Heard(e.chars[1])) .. (#e.chars > 1 and " \194\183 " .. #e.chars .. " characters" or "") end
            out[#out + 1] = it
        else
            for _, c in ipairs(e.chars) do out[#out + 1] = AllyRow(e.p, c, First(e.name) .. ", " .. state, e.chars) end
        end
    end
    for _, it in ipairs(waits) do out[#out + 1] = it end
    local k = #players == 0 and "No allies yet" or Cap(Many(#players, "ally", "allies")) .. DOT .. Many(count, "character")
    if #asks > 0 then k = Cap(Many(#asks, "request")) .. DOT .. k:sub(1, 1):lower() .. k:sub(2) end
    return out, k
end

-- A mug's reason in a word or three, or "".
local function MugWords(e)
    local a, b = tostring(e.kind or ""), tostring(e.detail or "")
    local what, more = b:match("^([^~]*)~?(.*)$")
    if a == "first" then return what == "city" and "new to " .. more or what == "dg" and "a first dungeon" or "" end
    if a == "ally" then return "new allies" end
    if a == "do:welcome" then return "welcome" end
    if a == "do:lost10" then return "ten lost rolls" end
    if a == "do:streak" or a == "do:record" then return b:lower() end
    return ""
end
FL.MugWords = MugWords

local function AllyPage(it)
    local p, c, week = it.ally, it.char, Fights.Week("allies")
    local t = Fights.Together(p.chars)
    local main = p.chars[p.main]
    local mainName = Shown(ns.Allies.NameOf(p) or c.n)
    local others = #it.chars - 1
    local more = c.key == p.main and (others > 0 and Many(others, "other character") or nil) or First(mainName) .. "'s other character"
    local theirs = 0
    for _, x in ipairs(it.chars) do theirs = theirs + x.kills end
    local rows = {}
    for i, e in ipairs(t.ev) do
        rows[i] = { t = e.t, k = e.k, z = e.z, full = e.who, class = e.class, j = i, name = e.name,
            right = e.k == "dg" and (e.clear and "cleared" or "") or (e.k == "mg" or e.k == "mr") and MugWords(e) or nil }
    end
    -- where they fight most this week, and the last time you ran together
    local by, top = {}, nil
    for _, m in ipairs(week.people) do
        if p.chars[Fights.Norm(m.name)] and m.week then
            for _, f in ipairs(m.rows) do
                by[f.z] = (by[f.z] or 0) + f.kills
                if by[f.z] > 0 and (not top or by[f.z] > by[top]) then top = f.z end
            end
        end
    end
    local prose = {}
    if top then prose[1] = "Busiest in " .. Zone(top) .. " this week." end
    for _, e in ipairs(t.ev) do
        if e.k == "dg" then prose[#prose + 1] = "Your last dungeon together was " .. MonthDay(e.t) .. "." break end
    end
    if #prose == 0 then
        prose[1] = ns.Roster and ns.Roster.Known(c.n) and "In your guild too." or "No fights of theirs have reached you this week."
    end
    local bits = {}
    if t.runs > 0 then bits[#bits + 1] = Many(t.runs, "dungeon") end
    if t.side > 0 then bits[#bits + 1] = Many(t.side, "kill side by side", "kills side by side") end
    if t.mugs > 0 then bits[#bits + 1] = Many(t.mugs, "mug") .. " from them" end
    return { geo = "ally", title = it.name, class = c.k,
        who = (c.l > 0 and "Level " .. c.l .. " " or "") .. (c.k and ns.ClassName(c.k) or "Class unknown") .. (more and DOT .. more or ""),
        kick = "Ally since " .. LongDate(p.at or time()), side = Grudge.MySide(), mugs = true, ally = p, char = c,
        left = { name = Me(), me = true, n = Sum(week, function(m) return m.mine end) },
        right = { name = mainName, class = main and main.k or c.k, key = mainName, n = theirs, side = Grudge.MySide() },
        lead = 0, cap = "Kills this week", prose = table.concat(prose, " "), logHead = "Together",
        shared = #bits > 0 and Cap(table.concat(bits, DOT)) or "Nothing yet", rows = rows }
end

local function AskingPage(it)
    local p, req = it.ally, it.ask
    local c = p.chars and p.chars[p.main] or {}
    return { geo = "ally", title = it.name, class = c.k,
        who = (c.l and c.l > 0 and "Level " .. c.l .. " " or "") .. (c.k and ns.ClassName(c.k) or "Class unknown"),
        kick = (req and "Asked you " or "Asked ") .. LongDate(p.at or time()), side = Grudge.MySide(), mugs = true, own = true, ally = p,
        cap = req and "Wants to be your ally" or "No answer yet",
        prose = req and "Allies share kills, deaths and sightings, whatever guild they're in. Your trail is never shared."
            or "They must accept, and both of you need the newest Warpath.",
        rows = {} }
end

---------------------------------------------------------------------------
-- Guild and Everyone
---------------------------------------------------------------------------

local function PeopleRows(v)
    local week = Fights.Week(CIRCLE[v])
    local out = {}
    local guild = GetGuildInfo and GetGuildInfo("player")
    if type(guild) ~= "string" or guild == "" then guild = nil end
    if #week.people == 0 then return out, "Nobody shares their war yet" end
    out[1] = Together(v, week, v == FL.GUILD and "The whole guild" or "Everyone", v == FL.GUILD and (guild or "Your guild") or "your guild and your allies", "crest")
    local me = Fights.Norm(Shown(ns.myFull or myName or ""))
    for pass = 1, 2 do
        for _, m in ipairs(week.people) do
            if m.week == (pass == 1) then
                local k = Fights.Norm(m.name)
                local p = not m.mine and ns.Allies and ns.Allies.Player(k)
                local class, lv = Known(m.name, m.class, m.level)
                local mine = m.mine and ((k == me or k == Fights.Norm(myName)) and "you" or "your other character")
                out[#out + 1] = { full = "who:" .. k, kind = "person", view = v, person = m, head = pass == 1 and "Fought this week" or "Quiet this week",
                    name = Shown(m.name), who = m.name, class = class, lv = lv, crest = Grudge.MySide(),
                    sub = mine or (m.last and "last fight " .. MonthDay(m.last) or "no fights yet") .. (p and v == FL.ALL and " \194\183 ally" or ""), n = m.kills }
            end
        end
    end
    return out, Cap(Num(#week.people)) .. (#week.people == 1 and " shares" or " share") .. " their war"
end

local function PersonPage(it)
    local m = it.person
    local who = (it.lv and "Level " .. it.lv .. " " or "") .. (it.class and ns.ClassName(it.class) or "Class unknown")
    local p = not m.mine and ns.Allies and ns.Allies.Player(Fights.Norm(m.name))
    if m.mine then who = who .. DOT .. it.sub elseif p then who = who .. DOT .. "your ally" end
    local best
    for _, f in ipairs(m.rows) do if f.kills > 0 and (not best or f.kills > best.kills or f.kills == best.kills and f.deaths < best.deaths) then best = f end end
    local prose = m.week and best and "Best fight: " .. Score(best.kills, best.deaths) .. " in " .. Zone(best.z) .. ", on " .. MonthDay(best.t) .. "."
        or m.last and "Last fight: " .. MonthDay(m.last) .. (m.rows[1] and " in " .. Zone(m.rows[1].z) or "") .. "."
        or "No fights of theirs have reached you yet."
    local rows = FightLines(m.rows, true)
    return { geo = "total", title = it.name, class = it.class, who = who, kick = MonthDay(time() - WEEK) .. " to " .. MonthDay(time()), side = Grudge.MySide(),
        left = { name = it.name, class = it.class, key = m.name, n = m.kills }, right = { name = tostring(ns.faction.foe), n = m.deaths, lost = true },
        lead = m.deaths - m.kills, cap = m.kills + m.deaths == 0 and "A quiet week" or Lead(m.kills, m.deaths) .. DOT .. m.kills .. DASH .. m.deaths,
        prose = prose, logHead = "Latest fights", rows = rows, none = "No fights yet." }
end

---------------------------------------------------------------------------
-- The pages' entry
---------------------------------------------------------------------------

-- A view's rows and the words under its heading.
function FL.Rows(v, preview)
    if v == FL.FOES then return FoesRows(preview) end
    if v == FL.ALLIES then return AlliesRows() end
    return PeopleRows(v)
end

-- Can a view say anything? Foes and Allies always can.
function FL.Open(v)
    if not CIRCLE[v] or v == FL.ALLIES then return true end
    return #(ns.Log and ns.Log.Circles and ns.Log.Circles(CIRCLE[v]) or {}) > 0
end

-- The row a view opens on: a request, else the week's biggest fight, else the first.
function FL.Start(rows)
    for i, it in ipairs(rows) do if it.ask then return i end end
    for i, it in ipairs(rows) do if it.big then return i end end
    return 1
end

local PAGE = { fight = FightPage, mark = MarkPage, week = WeekPage, ally = AllyPage, asking = AskingPage, person = PersonPage }
function FL.Page(item) return PAGE[item.kind](item) end

---------------------------------------------------------------------------
-- The samples (the book's preview): the design's made-up busy list
-- (grudges/gdata.py BUSY), First Last names, times from now
---------------------------------------------------------------------------

local BUSY = {
    -- name, class, level, race, guild, kills, deaths, settled, added (days ago), seen {ago, zone}, note, auto, log
    { "Wreckless-Dawnmere", "ROGUE", 60, "Human", "Stormwind Guard", 3, 5, 3, 6, { 20 * 60, 1424 },
        "Camped me at the Tarren Mill flight master. Twice.", nil,
        { { 6 * 86400 + 7200, "d", 1424 }, { 6 * 86400 + 7140, "g" }, { 5 * 86400, "s", 1424 },
            { 5 * 86400 - 600, "d", 1424 }, { 4 * 86400, "k", 1416 }, { 3 * 86400 + 18000, "s", 1417 },
            { 3 * 86400 + 14400, "d", 1417 }, { 2 * 86400, "k", 1424 }, { 2 * 86400 - 1800, "d", 1424 },
            { 86400 + 10800, "s", 1424 }, { 86400 + 7200, "k", 1424 }, { 45 * 60, "d", 1424 }, { 20 * 60, "s", 1424 } } },
    { "Thornhelm-Ironjaw", "PALADIN", 60, "Dwarf", "Ironforge Vanguard", 2, 1, 2, 3, { 3 * 3600, 1423 }, nil, nil,
        { { 3 * 86400, "d", 1423 }, { 3 * 86400 - 60, "g" }, { 2 * 86400, "k", 1423 }, { 3 * 3600, "k", 1423 } } },
    { "Elowen-Starfall", "PRIEST", 58, "Night Elf", nil, 0, 3, 0, 2, { 86400 + 6 * 3600, 1440 }, nil, true,
        { { 2 * 86400, "a" }, { 86400 + 6 * 3600, "s", 1440 } } },
    { "Brask-Holloway", "WARRIOR", 60, "Human", "Lions of Lordaeron", 1, 2, 1, 9, { 2 * 86400, 1434 },
        "Always with a healer.", nil,
        { { 9 * 86400, "g" }, { 2 * 86400 + 3 * 3600, "d", 1434 }, { 2 * 86400 + 2 * 3600, "k", 1434 },
            { 2 * 86400, "s", 1434 }, { 8 * 86400, "d", 1434 } } },
    { "Mirielle-Cogsworth", "MAGE", 59, "Gnome", nil, 4, 0, 4, 12, { 3 * 86400, 1452 }, nil, nil,
        { { 12 * 86400, "g" }, { 3 * 86400, "s", 1452 }, { 11 * 86400, "k", 1452 } } },
    { "Corvane-Ashby", "WARLOCK", 60, "Human", "Shadowfall", 0, 2, 0, 4, { 4 * 86400, 1448 }, nil, nil,
        { { 4 * 86400 + 3600, "d", 1448 }, { 4 * 86400 + 3540, "g" }, { 4 * 86400, "d", 1448 } } },
    { "Hask-Stonebeard", "HUNTER", 57, "Dwarf", nil, 1, 1, 1, 10, { 5 * 86400, 1425 }, nil, nil, {} },
    { "Lyssa-Moonbrook", "DRUID", 60, "Night Elf", "Moonwardens", 0, 0, 0, 8, nil, nil, nil, {} },
    { "Tobren-Fizzlewick", "ROGUE", 55, "Gnome", nil, 2, 4, 2, 14, { 8 * 86400, 1445 }, nil, nil, {} },
    { "Aldric-Vale", "PALADIN", 60, "Human", "Stormwind Guard", 0, 1, 0, 15, { 9 * 86400, 1424 }, nil, nil, {} },
    { "Vexa-Thorne", "MAGE", 60, "Human", nil, 1, 0, 1, 16, nil, nil, nil, {} },
}

-- As saved records { full, r } (the design's order, which is the sort's).
function FL.Samples(now)
    local out = {}
    for i, s in ipairs(BUSY) do
        local r = { class = s[2], lv = s[3], ra = s[4], gu = s[5], kills = s[6], deaths = s[7], settled = s[8],
            side = ns.faction.foe,
            added = now - s[9] * 86400, note = s[11], auto = s[12], log = {} }
        for j, e in ipairs(s[13]) do
            r.log[j] = { t = now - e[1], k = e[2], z = e[3] }
            if e[2] == "g" or e[2] == "a" then r.added = now - e[1] end
        end
        if s[10] then r.seen = { t = now - s[10][1], z = s[10][2], x = 0.5, y = 0.5 } end
        out[i] = { full = s[1], r = r }
    end
    return out
end
