-- Warpath: Ground
-- Dangerous ground (3.7, replaces killing fields). Walk onto ground where
-- you or guildmates have fought (the battle haze, kills and deaths alike,
-- spreading and fading as on the map; from 3.8.6 the guild's part counts too
-- while sharing is on, Joe: "the default should use the data for the whole
-- guild and yourself"; until 3.8.2 your deaths only) and Warpath says what
-- that ground has been, from kills and deaths there, yours and guildmates':
--   dangerous ground (deaths at least twice the kills), contested ground,
--   or a hunting ground (kills at least twice the deaths).
-- Out of combat only, never in neutral towns, once per area per session.
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Cell, CellXY, PlayerPos, Print = ns.Cell, ns.CellXY, ns.PlayerPos, ns.Print

local db, cfg
ns.OnBind(function() db, cfg = ns.db, ns.cfg end)

local Ground = {}
local warned = {}            -- "mapID:cell" -> true, this session
local cache = {}             -- mapID -> { at, field }
local RADIUS = 2.5           -- in grid cells: what counts as "here"

local function Fields(mapID)
    local e = cache[mapID]
    if e and GetTime() - e.at < 10 then return e.field end
    local z = db.maps[mapID]
    if not z then return {} end
    -- the fighting here: your haze and, with sharing on, the guild's, whether
    -- or not the map shows guildmates' haze
    local field = ns.BattleField(z, "always")
    cache[mapID] = { at = GetTime(), field = field }
    return field
end

function Ground.Forget(mapID)
    if mapID then cache[mapID] = nil else cache = {} end
end

-- Kills and PvP deaths within RADIUS cells of a spot: yours from your marks,
-- guildmates' from their pins (z.gmarks, with sharing on; a kill several of
-- you shared is one pin, and yours replaces theirs, so nothing counts twice).
-- skipAfter: leave out kills at or after this time (the kill being judged).
-- Returns your kills, your deaths, guildmates' kills, guildmates' deaths.
local function Tally(mapID, x, y, skipAfter)
    local z = db.maps[mapID]
    local k, d, gk, gd = 0, 0, 0, 0
    if not z then return 0, 0, 0, 0 end
    local function Near(px, py)
        local dx, dy = (px - x) * C.SW, (py - y) * C.SH
        return dx * dx + dy * dy <= RADIUS * RADIUS
    end
    for _, m in ipairs(z.marks) do
        if Near(m[1], m[2]) then
            if m[4] == "kill" then
                if not (skipAfter and m[3] >= skipAfter) then k = k + 1 end
            elseif m.pvp then
                d = d + 1
            end
        end
    end
    -- 3.8.6: guildmates' part from the guild war log (LogView.Near: log
    -- events, relayed ones included, plus the pins of guildmates with no
    -- log; each event once, shared kills and off-roster pins left out).
    -- 3.9.0: accepted allies' too (LogView reads your own circle for them),
    -- each event once; who: "guild", "allies" or "both", for the wording
    local list, guildN, allyN = nil, 0, 0
    local allied = ns.Allies and ns.Allies.On()
    if ns.LogView and ns.Log and ((cfg.share and ns.Log.Active()) or allied) then
        local ok, l = pcall(ns.LogView.Near, mapID, x, y, RADIUS)
        if ok and type(l) == "table" then list = l end
    end
    if list then
        for _, g in ipairs(list) do
            local counted = false
            if g.kind == "K" then
                if not (skipAfter and (g.t or 0) >= skipAfter) then gk, counted = gk + 1, true end
            elseif g.kind == "D" then
                gd, counted = gd + 1, true
            end
            if counted then if g.ally then allyN = allyN + 1 else guildN = guildN + 1 end end
        end
    elseif cfg.share then -- no log open (no guild yet, or it failed): pins, as before
        for _, g in ipairs(z.gmarks or {}) do
            if g.x and g.y and Near(g.x, g.y) and (not ns.FromGuild or ns.FromGuild(g)) then
                if g.kind == "K" then
                    if not (skipAfter and (g.t or 0) >= skipAfter) then gk = gk + 1 end
                elseif g.kind == "D" then
                    gd = gd + 1
                end
            end
        end
    end
    local who = allyN > 0 and (guildN > 0 and "both" or "allies") or nil
    return k, d, gk, gd, who
end

local function Totals(mapID, x, y, skipAfter)
    local k, d, gk, gd = Tally(mapID, x, y, skipAfter)
    return k + gk, d + gd
end

local function Tone(k, d)
    if d >= 2 * k then return "danger" end
    if k >= 2 * d then return "hunting" end
    return "contested"
end

-- "danger" / "contested" / "hunting" for a spot you've fought on enough
-- (cfg.groundAfter fights), else nil.
function Ground.ToneAt(mapID, x, y, skipAfter)
    if not (mapID and x and y) then return end
    local field = Fields(mapID)
    local v = field[Cell(x, y, C.SW, C.SH)]
    if not v or v < (cfg.groundAfter or 2) then return end
    local k, d = Totals(mapID, x, y, skipAfter or (time() - 1))
    if k + d == 0 then return end
    return Tone(k, d)
end

-- The worst ground within a few cells of where you stand, for the war table.
function Ground.Nearby(mapID, x, y)
    if not (mapID and x and y) then return end
    local field = Fields(mapID)
    local need, best = cfg.groundAfter or 2, nil
    local town = db.maps[mapID] and db.maps[mapID].town or {}
    local cx, cy = math.floor(x * C.SW), math.floor(y * C.SH)
    for dy = -4, 4 do
        for dx = -4, 4 do
            local c = (cy + dy) * C.SW + (cx + dx)
            local v = cx + dx >= 0 and cx + dx < C.SW and field[c]
            if v and v >= need and not town[c] then
                local px, py = CellXY(c, C.SW, C.SH)
                local t = Tone(Totals(mapID, px, py))
                if t == "danger" then return t end
                if t == "contested" then best = t end
            end
        end
    end
    return best
end

-- How many separate spots of dangerous ground a zone has.
function Ground.Spots(mapID)
    local field = Fields(mapID)
    local need, n, taken = cfg.groundAfter or 2, 0, {}
    local list = {}
    for c, v in pairs(field) do if v >= need then list[#list + 1] = { c = c, v = v } end end
    table.sort(list, function(a, b) return a.v > b.v end)
    for _, e in ipairs(list) do
        if not taken[e.c] then
            local px, py = CellXY(e.c, C.SW, C.SH)
            if Tone(Totals(mapID, px, py)) == "danger" then n = n + 1 end
            local cx, cy = e.c % C.SW, math.floor(e.c / C.SW)
            for dy = -2, 2 do for dx = -2, 2 do taken[(cy + dy) * C.SW + cx + dx] = true end end
        end
    end
    return n
end

local function TimesText(n)
    return n == 1 and "once" or n == 2 and "twice" or (n .. " times")
end

local LINES = {
    danger = {
        "Dangerous ground: you've died here %s and won %s.",
        "Careful: you've fallen here %s and won %s.",
        "Dangerous ground. It has had you %s; you've won %s.",
    },
    contested = {
        "Contested ground: %d kills, %d deaths here.",
        "Hard-fought ground: %d kills to %d deaths.",
        "Even fighting here: %d kills, %d deaths.",
    },
    hunting = {
        "Your hunting ground: %d kills, %d deaths here.",
        "Good hunting here: %d kills, %d deaths.",
        "You own this ground: %d kills to %d deaths.",
    },
}
-- With guildmates' fighting in the counts (3.8.6): "the guild" means you
-- and them together; your own share follows when you have one.
local GUILD_LINES = {
    danger = {
        "Dangerous ground: the guild has died here %s and won %s.",
        "Careful: the guild has fallen here %s and won %s.",
    },
    contested = {
        "Contested ground: the guild's %d kills, %d deaths here.",
        "Hard-fought ground: the guild's %d kills to %d deaths.",
    },
    hunting = {
        "The guild's hunting ground: %d kills, %d deaths here.",
        "Good hunting for the guild here: %d kills, %d deaths.",
    },
}
local TITLES = { danger = "DANGEROUS GROUND", contested = "CONTESTED GROUND", hunting = "YOUR HUNTING GROUND" }
local GUILD_TITLES = { danger = "DANGEROUS GROUND", contested = "CONTESTED GROUND", hunting = "GUILD HUNTING GROUND" }
local COLORS = { danger = { 1, 0.25, 0.2 }, contested = { 1, 0.62, 0.16 }, hunting = { 1, 0.82, 0 } }
local turn = { danger = 0, contested = 0, hunting = 0 }

local function Count(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- 3.9.0: with allies' fighting in the counts, the same lines never call
-- them "the guild": "your allies", or "your guild and allies" with
-- guildmates' too (Claude's call on the words).
local WHO = {
    allies = { ["the guild has"] = "your allies have", ["the guild's"] = "your allies'", ["The guild's"] = "Your allies'",
        ["for the guild"] = "for your allies" },
    both = { ["the guild has"] = "your guild and allies have", ["the guild's"] = "your guild and allies'",
        ["The guild's"] = "Your guild and allies'", ["for the guild"] = "for your guild and allies" },
}
local ALLY_TITLES = { danger = "DANGEROUS GROUND", contested = "CONTESTED GROUND", hunting = "ALLIED HUNTING GROUND" }

-- k, d: yours; gk, gd: guildmates' (nil or 0: the line is yours alone, as
-- before 3.8.6). who (3.9.0): nil or "guild", "allies", "both", whose
-- fighting gk and gd are. Separate turns per wording set, so each keeps rotating.
local guildTurn = { danger = 0, contested = 0, hunting = 0 }
function Ground.Text(tone, k, d, gk, gd, who)
    gk, gd = gk or 0, gd or 0
    local guild = gk + gd > 0
    local lines, t = guild and GUILD_LINES or LINES, guild and guildTurn or turn
    t[tone] = t[tone] % #lines[tone] + 1
    local fmt = lines[tone][t[tone]]
    if guild and WHO[who or ""] then
        for a, b in pairs(WHO[who]) do fmt = fmt:gsub(a:gsub("%p", "%%%0"), b) end
    end
    local K, D = k + gk, d + gd
    local text = tone == "danger" and fmt:format(TimesText(D), K == 0 and "never" or TimesText(K))
        or fmt:format(K, D)
    if guild and k + d > 0 then
        text = text .. (" Yours: %s, %s."):format(Count(k, "kill", "kills"), Count(d, "death", "deaths"))
    end
    return text
end

-- 3.10.2 (Joe 05:46Z Dec 20, "This is a MOUTHFUL to read quickly"): the
-- line under the centre title is the score, read in a second, as the war
-- table writes it: kills green, deaths red, "Guild 18 : 17  ·  You 1 : 2".
-- The full sentence (Ground.Text) still goes to chat.
local KC, DC = "|cff40ff40", "|cffff4030"   -- the war table's
local function Score(label, k, d) return label .. " " .. KC .. k .. "|r : " .. DC .. d .. "|r" end
local SHORT_WHO = { guild = "Guild", allies = "Allies", both = "Guild + allies" }
function Ground.Short(k, d, gk, gd, who)
    gk, gd = gk or 0, gd or 0
    if gk + gd == 0 then return Score("You", k, d) end
    local text = Score(SHORT_WHO[who or "guild"] or "Guild", k + gk, d + gd)
    if k + d > 0 then text = text .. "  \194\183  " .. Score("You", k, d) end
    return text
end

-- Every 2 seconds.
function Ground.Check()
    if not (cfg.groundScreen or cfg.groundChat) or S.inInstance then return end
    if UnitAffectingCombat("player") or UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return end
    if ns.InNeutralTown() then return end
    local mapID, x, y = PlayerPos()
    if not mapID then return end
    local c = Cell(x, y, C.SW, C.SH)
    if warned[mapID .. ":" .. c] then return end
    local field = Fields(mapID)
    local v = field[c]
    if not v or v < (cfg.groundAfter or 2) then return end
    if ns.Overlay.Busy() then return end -- a kill overlay is up: wait for it
    local cx, cy = c % C.SW, math.floor(c / C.SW)
    for dy = -2, 2 do for dx = -2, 2 do warned[mapID .. ":" .. ((cy + dy) * C.SW + cx + dx)] = true end end
    local k, d, gk, gd, who = Tally(mapID, x, y)
    if k + d + gk + gd == 0 then return end -- haze spread from further off: no kill or death right here
    local tone = Tone(k + gk, d + gd)
    local text = Ground.Text(tone, k, d, gk, gd, who)
    if cfg.groundScreen and cfg.announce then
        local col = COLORS[tone]
        local sub = Ground.Short(k, d, gk, gd, who)
        local title = (gk + gd > 0 and (who and ALLY_TITLES or GUILD_TITLES) or TITLES)[tone]
        ns.Overlay.Show({ title = title, sub = sub, r = col[1], g = col[2], b = col[3], small = true,
            hold = ns.Overlay.ReadHold(sub), sound = tone ~= "hunting" and tone or nil })
    end
    if cfg.groundChat or (not cfg.announce and cfg.groundScreen) then
        local col = COLORS[tone]
        Print(("|cff%02x%02x%02x%s|r"):format(col[1] * 255, col[2] * 255, col[3] * 255, text))
    end
end

function Ground.Reset() warned = {} end

ns.Ground = Ground
