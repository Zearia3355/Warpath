-- Warpath: Campaign
-- A campaign is continuous play with gaps under two hours, per character.
-- The open one is db.campaign; closed ones are db.campaigns, newest first.
local ADDON, ns = ...
local C, S = ns.C, ns.S
local MapName, Miles, Print, session = ns.MapName, ns.Miles, ns.Print, ns.session

local db, gdb, cfg, faction, foe, myName
ns.OnBind(function()
    db, gdb, cfg, faction, foe, myName = ns.db, ns.gdb, ns.cfg, ns.faction, ns.foe, ns.myName
end)

local Campaign = {}
local DASH = " \226\128\148 "   -- em dash
local KILL_CAP, DEATH_CAP = 200, 100

-- 3.10.1: your level when a campaign starts (lv0) and ends (lv1), for the
-- world tour's level presets. Nothing shows them yet.
local function Level()
    local ok, v = pcall(UnitLevel, "player")
    return ok and type(v) == "number" and v > 0 and v or nil
end

local function New()
    local now = time()
    return { start = now, stop = now, played = 0, cur = 0, lv0 = Level(),
        kills = 0, deaths = 0, best = 0, streak = 0, yards = 0, sightings = 0, avenged = 0,
        grudges = 0, zones = {}, kl = {}, dl = {} }
end

-- 3.9.0: or anything else worth keeping (a dungeon run, a level, a quest...)
local function HadFighting(c)
    if not c then return false end
    if ((c.kills or 0) + (c.deaths or 0) + (c.sightings or 0)) > 0 then return true end
    return ns.Deeds and ns.Deeds.Any(c.start or 0, c.stop or 0) or false
end

-- A real zone, not a continent or world view (flying can report those).
local function IsZone(mapID)
    local info = C_Map.GetMapInfo(mapID)
    return not (info and info.mapType and info.mapType < 3)
end

local function ZoneCount(c)
    if c.zoneCount and next(c.zones or {}) == nil then return c.zoneCount end
    local n = 0
    for mapID in pairs(c.zones or {}) do if IsZone(mapID) then n = n + 1 end end
    return n
end

local function Played(c) return (c.played or 0) + (c.cur or 0) end

-- Copy the running counters into the open campaign. Called every few seconds.
function Campaign.Save()
    local c = db and db.campaign
    if not c then return end
    local now = time()
    c.stop, c.cur = now, math.max(0, now - session.start)
    c.kills, c.deaths, c.best, c.streak = session.kills, session.deaths, session.best, session.streak
    c.yards, c.sightings, c.avenged = session.yards, session.sightings, session.avenged
    for mapID in pairs(session.zones) do
        if not c.zones[mapID] then c.zones[mapID] = { k = 0, d = 0 } end
    end
end

-- The last CAMPAIGN_KEEP campaigns stay, and every favorite beside them.
-- 3.9.0: a campaign you shared stays, so its link keeps working and its row
-- on the Shared page with it (at most 20 more than the limit).
local function Trim()
    local list, n = db.campaigns, 0
    for _, c in ipairs(list) do if not c.fav then n = n + 1 end end
    while n > C.CAMPAIGN_KEEP do
        local drop
        for i = #list, 1, -1 do
            local c = list[i]
            if not c.fav and not (c.sent and n <= C.CAMPAIGN_KEEP + 20) then drop = i break end
        end
        if not drop then break end
        table.remove(list, drop)
        n = n - 1
    end
end

local function Close(c)
    if not c then return end
    c.played, c.cur = Played(c), 0
    if not (c.fav or HadFighting(c)) then return end
    c.lv1 = c.lv1 or Level() -- the level you logged out at: nothing changes offline
    table.insert(db.campaigns, 1, c)
    Trim()
    return true
end

---------------------------------------------------------------------------
-- Favorites (3.10.5): c.fav is when you bookmarked it. A favorite is kept
-- until you take it off, with what the book and the replay read for it:
-- its deeds (Deeds.lua), its dungeon runs' details (c.runlog) and its
-- matches (Battle.lua) are spared when those lists are cut to length.
---------------------------------------------------------------------------

-- The favorite that was running at time t, or nil.
function Campaign.FavoriteAt(t)
    if not (db and t) then return end
    local o = db.campaign
    if o and o.fav and t >= (o.start or 0) then return o end
    for _, c in ipairs(db.campaigns or {}) do
        if c.fav and t >= (c.start or 0) and t <= (c.stop or 0) then return c end
    end
end

-- One of your own campaigns, not a friend's or the sample.
function Campaign.Mine(c)
    if not c then return false end
    if c == db.campaign then return true end
    for _, o in ipairs(db.campaigns) do if o == c then return true end end
    return false
end

-- Newest first.
function Campaign.Favorites()
    local out = {}
    if db.campaign and db.campaign.fav then out[1] = db.campaign end
    for _, c in ipairs(db.campaigns) do if c.fav then out[#out + 1] = c end end
    return out
end

function Campaign.SetFavorite(c, on)
    if c and not c.sample then c.fav = on and time() or nil end
end

-- Would this favorite, once off the list, be let go when the next campaign
-- is filed (it's older than the ones kept anyway)?
function Campaign.Slips(c)
    if not c or c.sent or c == db.campaign then return false end
    local newer = 0
    for _, o in ipairs(db.campaigns) do
        if o == c then break end
        if not o.fav then newer = newer + 1 end
    end
    return newer >= C.CAMPAIGN_KEEP - 1
end

-- At login and /reload: back within two hours continues the campaign.
-- Returns true when a new campaign started and the one before it had fighting.
function Campaign.Begin()
    local c, now = db.campaign, time()
    if c and now - (c.stop or 0) < C.CAMPAIGN_GAP then
        c.played, c.cur = Played(c), 0
        if c.old then c.old, c.partial = nil, true end -- began under 3.3: lists only from now on
        session.kills, session.deaths, session.best = c.kills or 0, c.deaths or 0, c.best or 0
        session.streak, session.yards, session.sightings = c.streak or 0, c.yards or 0, c.sightings or 0
        session.avenged = c.avenged or 0
        for mapID in pairs(c.zones or {}) do session.zones[mapID] = true end
        return false
    end
    local closed = Close(c)
    db.campaign = New()
    for k in pairs(session.zones) do session.zones[k] = nil end
    session.kills, session.deaths, session.best, session.streak = 0, 0, 0, 0
    session.yards, session.sightings, session.avenged = 0, 0, 0
    return closed and true or false
end

local function ZoneEntry(c, mapID)
    if not mapID then return end
    local e = c.zones[mapID]
    if not e then e = { k = 0, d = 0 } c.zones[mapID] = e end
    return e
end

-- e = { n, f, c, z, x, y, t, tag, st, grudge }. Returns the stored entry
-- (the screenshot number is filled in once the picture is taken).
function ns.CampaignKill(e)
    local c = db.campaign
    if not c then return end
    local z = ZoneEntry(c, e.z)
    if z then z.k = z.k + 1 end
    if e.grudge then c.grudges = (c.grudges or 0) + 1 end
    e.grudge = nil
    if e.st and e.st >= (session.best or 0) then
        -- a new best: remember where, and that nobody has ended it yet
        c.bestZone, c.bestBy, c.bestEnded = e.z, nil, nil
    end
    c.kl[#c.kl + 1] = e
    if #c.kl > KILL_CAP then table.remove(c.kl, 1) end
    return e
end

-- e = { n, c, z, x, y, t }; streak = your streak at the moment you fell.
function ns.CampaignDeath(e, streak)
    local c = db.campaign
    if not c then return end
    local z = ZoneEntry(c, e.z)
    if z then z.d = z.d + 1 end
    if streak and streak > 0 and streak >= (session.best or 0) and not c.bestEnded then
        c.bestEnded, c.bestBy = true, e.n
    end
    c.dl[#c.dl + 1] = e
    if #c.dl > DEATH_CAP then table.remove(c.dl, 1) end
end

---------------------------------------------------------------------------
-- Writing it up
---------------------------------------------------------------------------

-- Two-word zone names that read badly cut to their first word.
local KEEP_FULL = { Dun = true, Loch = true, Thousand = true, Blasted = true, Swamp = true,
    Mount = true, Isle = true, Ruins = true, Valley = true, Lake = true,
    Eastern = true, Western = true, Northern = true, Southern = true, Searing = true, Burning = true }

local function ShortZone(name)
    name = (name or ""):gsub("^The ", "")
    local first = name:match("^(%S+)")
    if not first or KEEP_FULL[first] or first == name then return name end
    return first
end

local function Most(counts)
    local who, n = nil, 0
    for k, v in pairs(counts) do
        if v > n or (v == n and who and tostring(k) < tostring(who)) then who, n = k, v end
    end
    return who, n
end

-- Everything the window, the chat report and sharing need, in one place.
function Campaign.Summary(c)
    local s = { c = c }
    s.kills, s.deaths = c.kills or 0, c.deaths or 0
    s.best, s.miles, s.played = c.best or 0, Miles(c.yards), Played(c)
    s.sightings, s.avenged, s.grudges = c.sightings or 0, c.avenged or 0, c.grudges or 0
    s.zones = ZoneCount(c)

    local victims, vclass, killers, kclass = {}, {}, {}, {}
    for _, k in ipairs(c.kl or {}) do
        if k.n then victims[k.n] = (victims[k.n] or 0) + 1 vclass[k.n] = k.c end
    end
    for _, d in ipairs(c.dl or {}) do
        if d.n then killers[d.n] = (killers[d.n] or 0) + 1 kclass[d.n] = d.c end
    end
    s.nemesis, s.nemesisN = Most(killers)
    s.nemesisClass = s.nemesis and kclass[s.nemesis]
    s.victim, s.victimN = Most(victims)
    s.victimClass = s.victim and vclass[s.victim]

    local blood = {}
    for mapID, e in pairs(c.zones or {}) do
        if e.k + e.d > 0 then blood[mapID] = e.k + e.d end
    end
    s.ground = Most(blood)
    s.groundName = s.ground and MapName(s.ground)
    s.bestZone = c.bestZone and MapName(c.bestZone)
    s.bestBy = c.bestBy

    local lo, hi
    for _, k in ipairs(c.kl or {}) do
        if k.shot then lo, hi = math.min(lo or k.shot, k.shot), math.max(hi or k.shot, k.shot) end
    end
    s.shotLo, s.shotHi = lo, hi

    -- the best multi-kill (3.7)
    local burst, burstZ = 0, nil
    for _, k in ipairs(c.kl or {}) do
        if (k.mk or 0) > burst then burst, burstZ = k.mk, k.z end
    end
    s.burst, s.burstZone = burst >= 2 and burst or nil, burstZ and MapName(burstZ)

    -- The headline: "The Hillsbrad Skirmish".
    local fights = s.kills + s.deaths
    local word = fights == 0 and "Patrol" or fights <= 2 and "Clash" or fights <= 12 and "Skirmish"
        or fights <= 24 and "Battle" or "War"
    local where
    if s.groundName then
        where = ShortZone(s.groundName)
    else
        local most, n = nil, -1
        for mapID in pairs(c.zones or {}) do
            local z = db.maps[mapID]
            local y = z and z.yards or 0
            if y > n then most, n = mapID, y end
        end
        where = most and ShortZone(MapName(most))
    end
    s.title = where and ("The " .. where .. " " .. word) or ("A " .. word:lower())
    s.tally = ("%d kill%s, %d death%s"):format(s.kills, s.kills == 1 and "" or "s", s.deaths, s.deaths == 1 and "" or "s")
    -- 3.10.6: little or no PvP but a dungeon, a match, a level or quests: named for that
    s.done = ns.Chronicler and ns.Chronicler.Done(c) or nil
    if s.done then
        s.title = table.concat(s.done.title, " ")
        s.tally = fights == 0 and s.done.tally or (s.tally .. ", " .. s.done.tally)
    end
    s.headline = s.title .. DASH .. s.tally
    return s
end

function Campaign.Duration(sec)
    local mins = math.floor((sec or 0) / 60)
    if mins < 60 then return mins .. "m" end
    return ("%dh %02dm"):format(math.floor(mins / 60), mins % 60)
end

-- The six highlights as { label, text } (text nil when there is nothing).
function Campaign.Highlights(s)
    local list = {}
    list[1] = { "Nemesis of the night", s.nemesis and (s.nemesis .. (s.nemesisN > 1 and (" (" .. s.nemesisN .. " deaths)") or "")) }
    list[2] = { "Favourite victim", s.victim and (s.victim .. (s.victimN > 1 and (" (" .. s.victimN .. " kills)") or "")) }
    list[3] = { "Bloodiest ground", s.groundName }
    local streak
    if s.best > 0 then
        streak = tostring(s.best)
        if s.bestBy then streak = streak .. ", ended by " .. s.bestBy
        elseif s.c.bestEnded then streak = streak .. ", ended" end
        if s.bestZone then streak = streak .. " in " .. s.bestZone end
    end
    list[4] = { "Longest streak", streak }
    local settled = {}
    if s.grudges > 0 then settled[#settled + 1] = s.grudges .. (s.grudges == 1 and " grudge settled" or " grudges settled") end
    if s.avenged > 0 then settled[#settled + 1] = s.avenged .. (s.avenged == 1 and " death avenged" or " deaths avenged") end
    list[5] = { "Vengeance", #settled > 0 and table.concat(settled, ", ") or nil }
    list[6] = { "Screenshots", s.shotLo and (s.shotLo == s.shotHi and ("#" .. s.shotLo) or ("#" .. s.shotLo .. "\226\128\147#" .. s.shotHi)) }
    list[7] = { "Best burst", s.burst and (Campaign.Burst(s.burst) .. (s.burstZone and (" in " .. s.burstZone) or "")) }
    return list
end

---------------------------------------------------------------------------
-- The campaign as a short paragraph, for the book
---------------------------------------------------------------------------

local WORDS = { "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
    "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty" }
local function Word(n) return WORDS[n] or tostring(n) end
Campaign.Word = Word

-- "Double kill", "Triple kill", "Quad kill", "Bloodbath of 6"
function Campaign.Burst(n)
    if n == 2 then return "Double kill" end
    if n == 3 then return "Triple kill" end
    if n == 4 then return "Quad kill" end
    return "Bloodbath of " .. n
end

local function Times(n) return n == 1 and "once" or n == 2 and "twice" or (Word(n) .. " times") end

local function Span(sec)
    local mins = math.floor((sec or 0) / 60 + 0.5)
    if mins < 50 then return Word(math.max(1, mins)) .. (mins == 1 and " minute" or " minutes") end
    local hours = math.floor(mins / 60 + 0.5)
    if hours <= 1 then return "an hour" end
    return Word(hours) .. " hours"
end

function Campaign.Prose(s)
    local c = s.c
    local out = {}
    -- where you went
    local names = {}
    local zones = {}
    for mapID, e in pairs(c.zones or {}) do
        if IsZone(mapID) then zones[#zones + 1] = { id = mapID, n = (e.k or 0) + (e.d or 0) } end
    end
    table.sort(zones, function(a, b) return a.n > b.n end)
    for i, z in ipairs(zones) do if i <= 2 then names[#names + 1] = MapName(z.id) end end
    local through = ""
    if #zones == 1 then through = " through " .. names[1]
    elseif #zones == 2 then through = " through " .. names[1] .. " and " .. names[2]
    elseif #zones > 2 then through = (" through %s, %s and %s other zone%s"):format(names[1], names[2], Word(#zones - 2), #zones == 3 and "" or "s") end
    local first = ("You rode out at %s"):format(date("%H:%M", c.start))
    if s.miles >= 0.1 then
        first = first .. (" and marched %.1f miles%s over %s"):format(s.miles, through, Span(s.played))
    else
        first = first .. (" and spent %s%s"):format(Span(s.played), through ~= "" and (" in" .. through:sub(9)) or "")
    end
    if s.sightings > 0 then
        first = first .. (", watching %s pass"):format(s.sightings == 1 and "one enemy" or (Word(s.sightings) .. " enemies"))
    end
    out[#out + 1] = first .. "."
    -- blood
    local k, d = s.kills, s.deaths
    local took = k == 1 and "one life" or (Word(k) .. " lives")
    if k == 0 and d == 0 then
        out[#out + 1] = "No blood was spilled."
    elseif d == 0 then
        out[#out + 1] = ("You took %s and gave none."):format(took)
    else
        local to = ""
        if s.nemesis then
            if d == 1 then to = ", to " .. s.nemesis
            elseif s.nemesisN > 1 then to = ", most often to " .. s.nemesis end
        end
        if k == 0 then
            out[#out + 1] = ("You took no lives and fell %s%s."):format(Times(d), to)
        else
            out[#out + 1] = ("You took %s and gave %s%s."):format(took, Word(d), to)
        end
    end
    -- the streak
    if s.best >= 3 then
        if s.bestBy then
            out[#out + 1] = ("Your best streak, %s, was ended by %s%s."):format(Word(s.best), s.bestBy,
                s.bestZone and (" in " .. s.bestZone) or "")
        elseif c.bestEnded then
            out[#out + 1] = ("Your best streak was %s."):format(Word(s.best))
        else
            out[#out + 1] = ("Your streak of %s was never broken."):format(Word(s.best))
        end
    end
    -- the best burst
    if s.burst then
        local b = Campaign.Burst(s.burst):lower()
        out[#out + 1] = ("Your fiercest moment was a %s%s."):format(b,
            s.burstZone and (" in " .. s.burstZone) or "")
    end
    -- debts paid
    local paid = {}
    if s.grudges > 0 then paid[#paid + 1] = ("settled %s"):format(s.grudges == 1 and "a grudge" or (Word(s.grudges) .. " grudges")) end
    if s.avenged > 0 then paid[#paid + 1] = ("avenged %s"):format(s.avenged == 1 and "a death" or (Word(s.avenged) .. " deaths")) end
    if #paid > 0 then out[#out + 1] = "You " .. table.concat(paid, " and ") .. "." end
    return table.concat(out, " ")
end

-- All campaigns for paging: the open one first, then the closed ones.
function Campaign.List()
    Campaign.Save()
    local list = {}
    if db.campaign and (db.campaign.fav or HadFighting(db.campaign) or #db.campaigns == 0) then list[1] = db.campaign end
    for _, c in ipairs(db.campaigns) do list[#list + 1] = c end
    return list
end

function Campaign.IsOpen(c) return c == db.campaign end

-- The full report in chat.
function Campaign.ChatReport(c, label)
    if not c then Print("no campaign recorded yet.") return end
    local s = Campaign.Summary(c)
    Print(("%s%s|r: %s%s|r"):format(C.GOLD, label or "Campaign", C.GOLD, s.headline))
    Print(("%s, played %s. %.1f miles, %d zone%s, %d enemies sighted, best streak %d.")
        :format(date("%b %d, %H:%M", c.start), Campaign.Duration(s.played), s.miles, s.zones,
            s.zones == 1 and "" or "s", s.sightings, s.best))
    for _, h in ipairs(Campaign.Highlights(s)) do
        if h[2] then Print("  " .. h[1] .. ": " .. h[2]) end
    end
    if c.old then Print("  (recorded before 3.4: totals only)") end
    if c.partial then Print("  (began before 3.4: kills and deaths are listed from the update on)") end
end

-- One line at login, about the campaign that just ended.
function Campaign.LoginLine()
    local c = db.campaigns[1]
    if not c then return end
    local s = Campaign.Summary(c)
    local line = "Last campaign: " .. C.GOLD .. s.headline .. "|r"
    if s.nemesis then line = line .. ", nemesis " .. s.nemesis end
    Print(line .. ". |cffa0a0a0/warpath chronicle|r")
end

---------------------------------------------------------------------------
-- Sharing (plain chat text, readable by anyone)
---------------------------------------------------------------------------

local lastShare = -1000

local function Clip(text)
    text = text:gsub("|", "||")
    if #text > 250 then text = text:sub(1, 247) .. "..." end
    return text
end

Campaign.Clip = Clip

function Campaign.ShareLines(c)
    local s = Campaign.Summary(c)
    -- 3.9.0: the campaign's link, which a Warpath reader can click to get
    -- the whole campaign with its replay (CampShare.lua); plain text to anyone else
    local link = ns.CampShare and not c.sample and ns.CampShare.Link(c) or "[Warpath] " .. s.title .. DASH
    local one = s.done and s.best == 0 and ("%s %s, %.1f miles."):format(link, s.tally, s.miles)
        or ("%s %s, best streak %d, %.1f miles."):format(link, s.tally, s.best, s.miles)
    local bits = {}
    if s.nemesis then bits[#bits + 1] = "Nemesis: " .. s.nemesis .. "." end
    if s.victim then bits[#bits + 1] = "Favourite victim: " .. s.victim .. "." end
    if s.groundName then bits[#bits + 1] = "Bloodiest ground: " .. s.groundName .. "." end
    if s.grudges > 0 then bits[#bits + 1] = s.grudges .. (s.grudges == 1 and " grudge settled." or " grudges settled.") end
    if s.avenged > 0 then bits[#bits + 1] = s.avenged .. (s.avenged == 1 and " death avenged." or " deaths avenged.") end
    local two = #bits > 0 and table.concat(bits, " ") or nil
    return Clip(one), two and Clip(two)
end

-- where: guild | party | say | whisper; target: whisper name.
function Campaign.Share(c, where, target)
    if not c then Print("no campaign to share yet.") return end
    local one, two = Campaign.ShareLines(c)
    local ok, how, to = Campaign.Send({ one, two }, where, target)
    if ok and ns.CampShare then ns.CampShare.Offered(c, how, to) end
end

-- Plain chat lines (each under 255 bytes) to a channel, at most once every
-- few seconds and never from inside an instance. The Battlegrounds tab
-- shares through this too (3.9.0).
function Campaign.Send(lines, where, target)
    if S.inInstance then Print("sharing is off in battlegrounds and arenas.") return end
    where = (where == nil or where == "") and "guild" or where:lower()
    local channel
    if where == "guild" or where == "g" then
        if not IsInGuild() then Print("you're not in a guild. Try /warpath chronicle share party.") return end
        channel = "GUILD"
    elseif where == "party" or where == "p" or where == "group" then
        if not IsInGroup() then Print("you're not in a group.") return end
        channel = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
    elseif where == "say" or where == "s" then
        channel = "SAY"
    elseif where == "whisper" or where == "w" then
        target = Campaign.WhisperName(target) or Campaign.TargetName()
        if not target then Print("usage: /warpath chronicle share whisper <name> (or target them first)") return end
        channel = "WHISPER"
    else
        Print("usage: /warpath chronicle share [guild|party|say|whisper <name>]")
        return
    end
    if GetTime() - lastShare < C.SHARE_COOLDOWN then
        Print("one share every few seconds, please.")
        return
    end
    lastShare = GetTime()
    for _, line in ipairs(lines) do
        if line then SendChatMessage(line, channel, nil, channel == "WHISPER" and target or nil) end
    end
    -- what it went to, for CampShare: guild, party, say or whisper
    return true, (channel == "GUILD" and "guild") or (channel == "WHISPER" and "whisper") or (channel == "SAY" and "say") or "party",
        channel == "WHISPER" and target or nil
end

-- 3.9.0 (Joe 19:49Z Dec 17): whisper a share to anyone by name, with no
-- target and wherever they are. A whisper reaches any player online on
-- the realm, and so does the addon whisper the campaign comes back by.
local whisperSend, lastWhisper

-- Your player target's name, or nil.
function Campaign.TargetName()
    -- Allies' reading: same faction only, and the full "First Last"
    if ns.Allies and ns.Allies.TargetName then return ns.Allies.TargetName() end
    if not (UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")) then return nil end
    local n = UnitName("target")
    if type(n) ~= "string" or ns.Secret(n) or n == myName then return nil end
    return n
end

-- A name as typed: trimmed, spaces folded; nil if there's nothing to whisper.
function Campaign.WhisperName(s)
    if type(s) ~= "string" or ns.Secret(s) then return nil end
    s = s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    if #s < 2 or #s > 60 or s:find("[%c]") then return nil end
    return s
end

local function WhisperTo(text)
    local name, send = Campaign.WhisperName(text), whisperSend
    if not send then return end
    if not name then Print("type the name of the player to whisper.") return end
    if ns.IsMe and ns.IsMe(name) then Print("that's you.") return end
    whisperSend, lastWhisper = nil, name
    send(name)
end
Campaign.WhisperTo = WhisperTo

local function WhisperPopup()
    if not StaticPopupDialogs or StaticPopupDialogs.WARPATH_SHARE_WHISPER then return end
    local function EditBoxOf(self) return self.editBox or self.EditBox end
    StaticPopupDialogs.WARPATH_SHARE_WHISPER = {
        text = "%s\n(First and last name)",
        button1 = "Whisper", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 60,
        OnShow = function(self)
            local e = EditBoxOf(self)
            if e then e:SetText(Campaign.TargetName() or lastWhisper or "") e:HighlightText() end
        end,
        OnAccept = function(self) WhisperTo(EditBoxOf(self):GetText()) end,
        EditBoxOnEnterPressed = function(self) WhisperTo(self:GetText()) self:GetParent():Hide() end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
        OnHide = function() whisperSend = nil end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

-- Ask for a name, then send(name). question: the box's first line.
function Campaign.AskWhisper(question, send)
    WhisperPopup()
    whisperSend = send
    if StaticPopup_Show then StaticPopup_Show("WARPATH_SHARE_WHISPER", question) end
end

-- A share menu's whisper rows: "Whisper <target>" when a player is
-- targeted, and always "Whisper someone..." (a name box).
function Campaign.WhisperItems(items, question, send)
    local target = Campaign.TargetName()
    if target then items[#items + 1] = { text = "Whisper " .. target, func = function() send(target) end } end
    items[#items + 1] = { text = target and "Whisper someone else..." or "Whisper someone...",
        func = function() Campaign.AskWhisper(question, send) end }
    return items
end

-- Sample data for /warpath chronicle preview.
function Campaign.Sample()
    local now = time()
    local mapA, mapB = C_Map.GetBestMapForUnit("player") or 1424, 1416
    if ns.Secret(mapA) then mapA = 1424 end
    local function K(n, c, z, ago, tag, st, shot)
        return { n = n, c = c, z = z, t = now - ago, tag = tag, st = st, shot = shot, x = 0.5, y = 0.5 }
    end
    return {
        start = now - 3 * 3600, stop = now - 600, played = 8040, cur = 0,
        kills = 9, deaths = 3, best = 4, streak = 0, yards = 21650, sightings = 21, avenged = 1, grudges = 2,
        zones = { [mapA] = { k = 6, d = 2 }, [mapB] = { k = 3, d = 1 } },
        bestZone = mapB, bestBy = "Thrall", bestEnded = true, sample = true,
        kl = {
            K("Jaina", "MAGE", mapA, 10500, "first", 1, 41), K("Uther", "PALADIN", mapA, 10200, nil, 2, 42),
            (function() local k = K("Jaina", "MAGE", mapA, 9000, "streak", 3, 43) k.mk = 3 return k end)(),
            (function() local k = K("Varian", "WARRIOR", mapB, 8600, "grudge", 4, 44) k.ft = "payback" return k end)(),
            K("Tyrande", "PRIEST", mapB, 6000, "avenged", 1, 45), K("Jaina", "MAGE", mapB, 5000, nil, 2, 46),
            K("Mathias", "ROGUE", mapA, 3000, "grudge", 3, 47), K("Muradin", "WARRIOR", mapA, 2200, nil, 4, 48),
            K("Genn", "DRUID", mapA, 1200, nil, 1, 49),
        },
        dl = {
            { n = "Thrall", c = "SHAMAN", z = mapB, t = now - 8000, x = 0.4, y = 0.4 },
            { n = "Thrall", c = "SHAMAN", z = mapA, t = now - 4000, x = 0.4, y = 0.4 },
            { z = mapA, t = now - 900, x = 0.4, y = 0.4 },
        },
    }
end

ns.Campaign = Campaign
