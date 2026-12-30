
-- Warpath 3.11.1-test24
-- Your war, inked on the map.
--
-- Map layers (/warpath layer <name> [on|off], or right-click the map button):
--   The map has two memories, both kept on the same grid of ground:
--
--   Long memory  builds one mark per DAY you use a piece of ground, and loses
--                half its strength every 14 days you PLAY (days away don't
--                count). Nothing is permanent.
--     battle     where fighting happens: your kills and PvP deaths, plus your
--                guildmates' (theirs count for less, and never more than
--                yours). One red that deepens with use. Sightings don't count.
--     atlas      (3.10: redone; off until you open it) your travel etched in ink:
--                stretches you travel THROUGH, darker with use, the dungeons
--                you run, the lands you travel most; the rest steps aside.
--                It replaced the gilt roads (still recorded, as before).
--   Short memory builds with every pass and fades on real time: a stretch
--                walked once stays about 7 hours (2 to 24 in options).
--     trail      today's footsteps in your faction's colour, vivid when fresh,
--                deepening after an hour and fading slowly over the trail
--                length, plus a line for your last 15 minutes (full for 5, then fading).
--     runs       corpse runs (dashed ice blue), fading along their length
--                over 24 hours.
--     flights    the flight legs you keep flying, etched into the map (3.8).
--   spirits    spirit healers, on their own zone's map (3.8.4).
--
--   marks      skulls where you died, blades where you scored honorable kills.
--   guildpins  guildmates' kills and deaths (shown with marks).
--   sightings  where you have seen hostile players.
--   guildsightings  guildmates' sightings (shown with sightings).
--   Guildmates' marks and haze show only while guild sharing is on (3.8.5).
--
-- Things the game does not let an addon know, and what Warpath does instead:
--   * What killed you. A death counts as PvP if you saw a hostile player in
--     the 20 seconds before it. The killer is the enemy you were fighting.
--   * Where an enemy is. A sighting is recorded at YOUR position.
--   * Who you killed. Read from your target, the last enemy you targeted, or
--     an enemy seen dying nearby. The game's honorable-kill counter says how
--     many died.

local ADDON, ns = ...

-- Warpath is split across the files listed in Warpath.toc, loaded in that
-- order. They share one table, ns: constants in ns.C, changing state in
-- ns.S, saved data via ns.OnBind, and each file's functions as ns.<Name>.

local C = {
    GOLD = "|cffffd100",
    COMM = "WARPATH",
    PROTO = "1",
    SAMPLE_INTERVAL = 0.5,
    MIN_STEP        = 0.003,   -- map units; ignore smaller moves
    JUMP_STEP       = 0.08,    -- map units; bigger = teleport, break the stroke
    STROKE_MAX      = 300,     -- points per walking stroke
    RUN_MAX         = 1200,    -- points per corpse run or flight
    SIMPLIFY_TOL    = 0.0015,  -- map units; trail simplification tolerance
    KEEP_HOURS      = 24,      -- trail history kept on the map (campaigns keep their own: Path.lua)
    GW = 96, GH = 64,  -- travel heat grid
    SW = 48, SH = 32,  -- sighting heat grid
    ROAD_COOLDOWN   = 300,     -- seconds before the same stretch counts another pass
    DWELL_SAMPLES   = 40,      -- samples (20 s) in one cell = lingering there
    HIST            = 60,      -- samples (30 s) of position history
    TRAVEL_CELLS    = 3,       -- net cells moved in that time = travelling
    LINE_SOLID      = 150,     -- today's trail: a solid line for your last 2.5 minutes (3.8; was 5),
                               -- then dashes fading out over the trail length (cfg.trailMin, 3.7.7)
    TRAIL_STEP      = 0.15,    -- where it turns to dashes, a small jump along the colour gradient (3.8)
    TRAIL_SMOOTH    = 1.0,     -- dashes follow the path smoothed over this many dash slots either side (3.8)
    TRAIL_MIN_CHOICES = { 15, 30, 60, 240, 720, 1440 }, -- trail lengths offered, in minutes
    DASH_PERIOD     = 5,       -- one dash every 5 x thin (about 10 px on a zone map)
    DASH_BUDGET     = 4000,    -- past this the oldest (faintest) dashes are dropped
    TRAIL_CASE      = 1.7,     -- each dash sits on a dark casing this many times its width (3.8.3)
    TRAIL_YIELD     = 2,       -- older trail gives way where a newer pass runs within this many dash slots,
    TRAIL_YIELD_T   = 120,     -- at least this many seconds newer,
    TRAIL_YIELD_COS = 0.85,    -- and running alongside it (within about 30 degrees, either way) (3.8.3)
    TURN_SHARP      = 1.4,     -- a turn sharper than this (radians, about 80 degrees, over a dash slot
    TURN_PAD        = 1.0,     -- either side) stays a solid line, from this many slots before it to after (3.8.3)
    TEX_RAID   = "Interface\\TargetingFrame\\UI-RaidTargetingIcons",
    RECENT_CAP      = 30,      -- short memory saturates here
    RECENT_MIN      = 0.2,     -- short memory below this is not drawn
    HEAT_MIN        = 1.5,     -- long-memory strength before heat shows
    HEAT_FULL       = 10,
    ROAD_FULL       = 12,
    ROAD_SCRAP      = 2,       -- a road piece this short (stretches), on its own, is a scrap: not drawn
    ROAD_SPUR       = 3,       -- a dead-end stub this short (stretches) off a road is not drawn, unless gold
    ROAD_BRIDGE     = 4,       -- a gap between two roads this short (stretches), walked even once, is drawn as road
    ROAD_BRIDGE_END = 12,      -- ...and this long where two road ends face each other along one walked line
    ROAD_WALKED     = 0.3,     -- ...counting ground walked at least this much (one day, within about 24 days played)
    ROAD_BUBBLE     = 10,      -- a loop this short all round (stretches) is one road: its weaker side is not drawn
    ROAD_THREAD     = 0.5,     -- a lynchpin stretch stays at least this visible while what it joins is drawn
    ROAD_STYLE      = "gilt",  -- how roads are drawn: "gilt" (raised gold trim, 3.7.12) or "plate" (flat, 3.7)
    GILT_RELIEF     = 1.0,     -- how strongly gilt roads stand out, 0-1 (Joe picked deep)
    ROAD_SMOOTH     = 3,       -- a road's look is averaged over this many stretches either side
    LN2             = math.log(2),
    LOG2_5          = math.log(5) / math.log(2), -- short memory 1 -> 0.2 (RECENT_MIN) takes this many half-lives
    SILVER_SHARE    = 0.6,     -- silver appears at this share of the gold threshold
    GILD_START      = 2.28,    -- gilt roads (3.7.12): a gold thread from this many times db.roadMin,
    GILD_FULL       = 3.82,    -- fully gold from this many,
    GILD_TOP        = 8,       -- and the faction mark's band ends at this many
    SHOT_THROTTLE   = 1.5,     -- one screenshot per burst of kills
    COMBAT_GRACE    = 3,       -- seconds after combat that a kill still counts as yours
    MARK_CAP        = 300,
    LINE_BUDGET     = 5000,    -- roads and the walking line
    ROAD_RESERVE    = 800,     -- lines roads leave free for the walking line
    RUN_BUDGET      = 2500,    -- corpse runs
    GLINT_CAP       = 6,       -- amber glints per zone
    DOT_BUDGET      = 3500,
    MARK_BUDGET     = 400,
    TRAIL_ROAD_KEEP = 600,    -- trail along a road you can see: kept this many seconds,
    TRAIL_ROAD_FADE = 300,    -- then fades out over this many (3.8.3)
    ROAD_NEAR       = 0.8,    -- "along a road": within this many road cells of it
    CONTINENTS      = { 1414, 1415 }, -- Kalimdor, Eastern Kingdoms: one score each on the world view
    CELL            = 0.04,    -- killing-field grid size
    FIELD_DAYS      = 30,
    FIELD_RADIUS    = 0.03,
    FIELD_COOLDOWN  = 600,
    PVP_WINDOW      = 20,      -- hostile player seen this recently = PvP death
    SIGHT_DEDUPE    = 120,     -- one sighting per player per this many seconds
    SIGHT_LIVE      = 900,     -- recent sightings shown as crests
    SHARED_DEATH    = 7200,    -- shared deaths shown this long
    AVENGE_WINDOW   = 300,
    AVENGE_RADIUS   = 0.10,
    GRUDGE_COOLDOWN = 60,
    AIR_STEP        = 30,      -- yards between the points of a flight leg (3.8)
    AIR_SNAP        = 100,     -- a flight this close to a leg flies that leg
    AIR_SHOW        = 2,       -- a leg is fully etched once flown on about two days...
    AIR_FADE        = 0.6,     -- ...fading in over this much strength below that
    AIR_BUDGET      = 1500,    -- lines for flight legs
    TRAIL_CHOICES   = { 2, 4, 7, 12, 24 }, -- hours a stretch walked once stays
    GRUDGE_SEEN     = 900,     -- a grudge sighting stays named on the map this long
    GRUDGE_LOG      = 30,      -- encounters kept per grudge
    GRUDGE_ASSAILANTS = 4,     -- most enemies who share one death (3.9.0)
    ASSAIL_WINDOW   = 10,      -- an enemy on you this recently shares your death (3.9.0)
    RECAP_WAIT      = 0.5,     -- the game's death recap is read this long after a death (3.11.1)
    GRUDGE_COMPANY  = 7200,    -- people you grouped with are remembered this long (this session)
    BATTLE_MIN      = 0.6,     -- battle heat (spread, below) under this isn't drawn:
                               -- one kill shows faintly, a lone sighting doesn't
    BATTLE_FULL     = 4,       -- ...and is darkest from here (was 6 before 3.6.4)
    BATTLE_SPREAD   = 1.2,     -- each fight also warms the cells around it (Gaussian,
    BATTLE_REACH    = 2,       -- this many cells each way), so a running fight adds up
    BATTLE_ALPHA    = { 0.14, 0.22 }, -- faintest and darkest drawn patch (was 0.16-0.42 before
                               -- 3.10.6: patches pile up, and a busy zone went solid red)
    -- on a continent or the world: one patch a square of `grid` px, this big and strong
    BATTLE_FAR      = { grid = 14, size = { 26, 40 }, alpha = { 0.40, 0.70 } },
    BATTLE_W        = { kill = 1, death = 1 }, -- heat each of your fights adds (3.7: sightings don't)
    -- Guildmates' haze (3.7): 3/4 of the strongest guildmate's heat on a spot,
    -- plus a little of everyone else's, never above this, so your own fights
    -- always read darkest at equal size.
    GUILD_TOP       = 0.75,
    GUILD_REST      = 0.15,
    GUILD_CAP       = 3.6,
    CHAIN           = 120,     -- kills within 2 minutes of the one before make a chain (double, triple...)
    SAME_VICTIM     = 10,      -- the same victim twice within this is one kill
    GROUND_GUILD    = 0.5,     -- a guildmate's death counts half of yours on dangerous ground
    CAMPAIGN_GAP    = 7200,    -- back within 2 hours = the same campaign
    CAMPAIGN_KEEP   = 30,
    ZONE_REENTRY    = 1800,    -- zone stats again after 30 minutes away
    SHARE_COOLDOWN  = 5,
    DAY             = 86400,
    -- Map pins fade (3.7.4), on the calendar: yours stay full for 2 days and
    -- fade over the next 5; notable ones (avenged, grudge, first kill of a
    -- player, streaks, multi-kills, feats) take twice as long; mob and fall
    -- deaths are gone within a day. Guildmates' kills and deaths stay full
    -- for 2 hours and fade over 3 days. Fading only hides: every pin stays
    -- saved (300 per zone each), and "Show all history" draws them all.
    PIN_FULL        = 2 * 86400,
    PIN_FADE        = 5 * 86400,
    PIN_NOTABLE     = 2,
    PIN_MINOR       = 43200,   -- mob/fall deaths: full 12 h, fade 12 h
    GPIN_FULL       = 7200,
    GPIN_FADE       = 3 * 86400,
    GMARK_CAP       = 300,
    TEX_SKULL  = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
    TEX_BLADES = "Interface\\CURSOR\\Attack",
    TEX_GLOW   = "Interface\\Cooldown\\star4",
    TEX_STEP   = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask",  -- solid round dot
    TEX_DOT    = "Interface\\AddOns\\" .. ADDON .. "\\glow",  -- soft radial glow shipped with the addon
    TEX_SWORDS = "Interface\\Icons\\Ability_DualWield",
    FACTION = {
        Horde    = { r = 1.00, g = 0.16, b = 0.10, deep = { 0.65, 0.03, 0.13 }, cry = "Lok'tar ogar!",     crest = "Interface\\TargetingFrame\\UI-PVP-Horde",    foe = "Alliance" },
        Alliance = { r = 0.25, g = 0.55, b = 1.00, deep = { 0.10, 0.22, 0.72 }, cry = "For the Alliance!", crest = "Interface\\TargetingFrame\\UI-PVP-Alliance", foe = "Horde" },
        Neutral  = { r = 1.00, g = 0.82, b = 0.00, deep = { 0.70, 0.50, 0.00 }, cry = "Victory!",          crest = "Interface\\TargetingFrame\\UI-PVP-FFA",      foe = "Neutral" },
    },
    -- Saved layer keys, and how they're typed (/warpath layer). 3.8.5: corpse
    -- runs, flights and spirit healers became three layers (one, "runs",
    -- before), and guildmates' marks two, under pins and sightings (one,
    -- "shared", before; still saved, untouched, for older builds to read).
    LAYERS = { "battle", "atlas", "recent", "runs", "flights", "spirits", "marks", "guildMarks",
        "sightings", "guildSights", "replay" },
    LAYER_NAMES = { battle = "battle", atlas = "atlas", recent = "trail", runs = "runs",
        flights = "flights", spirits = "spirits", marks = "marks", guildMarks = "guildpins",
        sightings = "sightings", guildSights = "guildsightings", replay = "replay" },
    LAYER_LABELS = { battle = "Battle haze", atlas = "Atlas of your travels", recent = "Today's trail",
        runs = "Corpse runs", flights = "Flights", spirits = "Spirit healers",
        marks = "Kill and death pins", guildMarks = "Guildmates' and allies' kills and deaths",
        sightings = "Enemy sightings", guildSights = "Guildmates' and allies' sightings",
        -- 3.9.0 (Joe, 2026-12-16): the map's Replay button, always there
        -- unless this is off; new, so on for everyone (a missing layer fills in on)
        replay = "Replay button" },
    -- 3.9.0: layers that start off (Joe 2026-12-17: the trail, corpse runs
    -- and flights start off; the Atlas is a view you open)
    LAYER_OFF = { atlas = true, recent = true, runs = true, flights = true },
    -- 3.9.0 (Joe 2026-12-17): layers with no switch anywhere (map menu,
    -- Settings, /warpath layer), kept off at every load. 3.10: none; the
    -- redone Atlas has its switch back (off until you open it, LAYER_OFF).
    LAYER_HIDDEN = {},
    -- 3.9.0: map layer settings come back to these once (Events.lua)
    MAP_RESET = "3.9",
    -- 3.8.3: "announce" replaces quiet mode and the big-text switch;
    -- sharing is on for new installs (Joe), existing accounts keep theirs.
    CFG_DEFAULTS = { sound = true, hudShown = true, bgHud = true, announce = true, share = true, guildChat = true, shown = true,
        zoneChat = true, zoneText = true, chronLogin = true, chronOpen = false, animate = true, shimmer = true,
        runHours = 24, flightHours = 24, fieldAlert = true,
        iconScale = 100, overlaySize = "medium",
        groundScreen = true, groundChat = true, groundAfter = 2,
        guildHaze = true, shareHistory = true, selfChat = true, trailMin = 720, -- 3.8: trail 12 h (was 1 h)
        allyShare = true, allyAlts = true, allyOne = false, allyAsk = true, -- 3.9.0: allies
        plateReach = true, -- 3.10.2: nameplates reach as far as the client allows (Hud.lua)
        mugStay = false, -- 3.10.6: the mug counter stays up while no panel is (Screen.lua)
        centreCues = true }, -- 3.10.2: a line in the middle when a war-table box comes up (Overlay.lua)
    GRUDGE_DEFAULTS = { alert = true, again = 1, map = true, plates = true, auto = "offer", after = 1 },
    SHOT_DEFAULTS = { on = true, mode = "all", card = "text", delay = 0.5, combat = true },
}
C.PREFIX = C.GOLD .. "Warpath|r: "
ns.C = C

-- State that several files read and change.
local S = { inInstance = false, ready = false, dirty = false, lastDraw = 0,
    lastCombatEnd = -1000, setupWaiting = false, hud = nil,
    showAll = false } -- "Show all history": off at every login
ns.S = S

-- Saved data and who you are. Set at load and login by Events.lua, then
-- handed to every file that registered with ns.OnBind.
local binders = {}
function ns.OnBind(fn) binders[#binders + 1] = fn end
function ns.Rebind() for _, fn in ipairs(binders) do fn() end end
local db, gdb, cfg
ns.OnBind(function() db, gdb, cfg = ns.db, ns.gdb, ns.cfg end)

local cur = { map = nil, stroke = nil, mode = nil, x = nil, y = nil, wx = nil, wy = nil, cell = nil }
local session = { kills = 0, deaths = 0, streak = 0, best = 0, start = 0, yards = 0, sightings = 0, avenged = 0, zones = {} }
local recentSight, shared, outQ = {}, {}, {}
local VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "3.7.10"

local function Print(msg) print(C.PREFIX .. msg) end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function Q(v) return math.floor(v * 10000 + 0.5) / 10000 end

local function MapName(id)
    local info = id and C_Map.GetMapInfo(id)
    return info and info.name or ("map " .. tostring(id))
end

local function Sound(name, fallback)
    if not cfg.sound or S.inInstance then return end
    local id = (SOUNDKIT and SOUNDKIT[name]) or fallback
    if id then pcall(PlaySound, id, "Master") end
end

-- Interface sounds (book, page turn) that are not alerts: only the sound
-- setting turns these off.
local function UISound(name, fallback)
    if not cfg.sound then return end
    local id = (SOUNDKIT and SOUNDKIT[name]) or fallback
    if id then pcall(PlaySound, id) end
end

-- A banner, or a chat line with "Announce on screen" off.
local function Notice(text, r, g, b)
    if S.inInstance then return end
    if not cfg.announce then
        Print(text)
    elseif RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, { r = r, g = g, b = b })
    else
        UIErrorsFrame:AddMessage(text, r, g, b)
    end
end

local function WorldXY(mapID, x, y)
    local ok, _, wp = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if ok and wp then return wp:GetXY() end
end

local function PlayerPos()
    if S.inInstance then return end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID or Secret(mapID) then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not x or Secret(x) or Secret(y) or (x == 0 and y == 0) then return end
    return mapID, x, y
end

-- Is an addon-message sender you? On WoW Forever a character's name comes
-- back as "First Last" (with a space) and the realm reads as empty, so the
-- plain "Name-Realm" test missed your own guild messages echoing back (3.7.1).
-- Compared without spaces, dashes or case against every form of your name.
local sentRecent = {}  -- text -> when you sent it (guild echo check)
local function Norm(s) return (tostring(s or ""):gsub("[%s%-]", ""):lower()) end
local function IsMe(sender)
    local n = Norm(sender)
    if n == "" then return false end
    local me = ns.myName
    if n == Norm(me) or n == Norm(ns.myFull) or n == Norm(UnitName and UnitName("player")) then return true end
    local ok, a, b = pcall(UnitFullName, "player")
    if ok and type(a) == "string" and n == Norm(a .. (type(b) == "string" and b or "")) then return true end
    return false
end
-- A message you sent in the last 15 seconds, back from a sender whose name
-- begins with yours: your own guild message echoing back.
local function IsEcho(text, sender)
    local t = sentRecent[text]
    if not t or GetTime() - t > 15 then return false end
    local me = Norm(ns.myName)
    return me ~= "" and Norm(sender):sub(1, #me) == me
end
local function NoteSent(text)
    local now = GetTime()
    sentRecent[text] = now
    for k, t in pairs(sentRecent) do if now - t > 15 then sentRecent[k] = nil end end
end

-- How much of a pin still shows (1 = full, 0 = faded out). Calendar time.
local function Ease(t) return 0.5 * (1 + math.cos(math.pi * t)) end
local function Fade(age, full, fade)
    if age <= full then return 1 end
    if age >= full + fade then return 0 end
    return Ease((age - full) / fade)
end
-- Your own kill or death mark.
local function MarkFade(m, now)
    if S.showAll then return 1 end
    local age = now - (m[3] or now)
    if m[4] == "death" and not m.pvp then return Fade(age, C.PIN_MINOR, C.PIN_MINOR) end
    local k = (m.av or m.tag or m.mk or m.ft) and C.PIN_NOTABLE or 1
    return Fade(age, C.PIN_FULL * k, C.PIN_FADE * k)
end
-- How long your own kill's mark lasts.
function ns.MarkLife(m)
    return (C.PIN_FULL + C.PIN_FADE) * ((m.av or m.tag or m.mk or m.ft) and C.PIN_NOTABLE or 1)
end
-- A guildmate's kill or death.
local function GuildFade(g, now)
    if S.showAll then return 1 end
    return Fade(now - (g.t or now), C.GPIN_FULL, C.GPIN_FADE)
end

local function Clamp01(v) return v < 0 and 0 or (v > 0.9999 and 0.9999 or v) end
local function Cell(x, y, gw, gh) return math.floor(Clamp01(y) * gh) * gw + math.floor(Clamp01(x) * gw) end
local function CellXY(c, gw, gh) return (c % gw + 0.5) / gw, (math.floor(c / gw) + 0.5) / gh end

local function Ago(t)
    local s = math.max(0, time() - t)
    if s < 90 then return s .. " sec ago" end
    if s < 5400 then return math.floor(s / 60 + 0.5) .. " min ago" end
    if s < 2 * C.DAY then return math.floor(s / 3600 + 0.5) .. " hr ago" end
    return date("%b %d", t)
end

local function Waypoint(mapID, x, y, label)
    if not (C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(mapID)) then
        Print("can't place a waypoint on that map.")
        return
    end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    Print(("waypoint set: %s, %s (%.1f, %.1f)."):format(label, MapName(mapID), x * 100, y * 100))
end

-- "Name-Realm" and "Name" for a unit, or nil if hidden.
local function FullName(unit)
    local ok, full, short = pcall(function()
        local n, r = UnitFullName(unit)
        if not n or Secret(n) or Secret(r) then return end
        if not r or r == "" then r = GetNormalizedRealmName() or "" end
        return n .. "-" .. r, n
    end)
    if ok then return full, short end
end

local function ClassName(token)
    if not token then return end
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (names and names[token]) or (token:sub(1, 1) .. token:sub(2):lower())
end

local function ClassColor(token)
    local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function Miles(yards) return (yards or 0) / 1760 end

---------------------------------------------------------------------------
-- Zone data
---------------------------------------------------------------------------

-- Fields every zone has from 3.4 on.
local function ZoneFields(z)
    z.strokes, z.marks, z.heat, z.road = z.strokes or {}, z.marks or {}, z.heat or {}, z.road or {}
    z.cx, z.cy, z.sight = z.cx or {}, z.cy or {}, z.sight or {}
    z.runs, z.routes, z.battle = z.runs or {}, z.routes or {}, z.battle or {}
    z.deaths = z.deaths or {}
    z.yards, z.kills, z.pdeaths = z.yards or 0, z.kills or 0, z.pdeaths or 0
    z.streak, z.bestStreak, z.avenged = z.streak or 0, z.bestStreak or 0, z.avenged or 0
    z.hours = nil -- 3.4: enemy busy hours are no longer recorded
    z.heat = nil  -- 3.6: where you lingered is no longer recorded
    return z
end

local function ZoneData(mapID)
    local z = db.maps[mapID]
    if not z then
        z = ZoneFields({})
        db.maps[mapID] = z
    end
    return z
end

-- Distance along a walking stroke to each point (3.7.6), in map widths
-- (every zone map is 3:2, so this is the same on any view). Saved as s.d and
-- worked out from the points as recorded, before simplification, so the
-- trail's dashes keep their places on the ground when a stroke is closed.
local ASPECT = 668 / 1002
local function StrokeArc(s)
    local n = #s / 2
    local d = s.d
    if not d then d = { 0 } s.d = d end
    for i = #d + 1, n do
        local dx, dy = s[2 * i - 1] - s[2 * i - 3], (s[2 * i] - s[2 * i - 2]) * ASPECT
        d[i] = math.floor((d[i - 1] + math.sqrt(dx * dx + dy * dy)) * 100000 + 0.5) / 100000
    end
    return d
end

-- Douglas-Peucker on a flat {x1,y1,x2,y2,...} stroke, in place. A stroke's
-- per-point times (s.ts, seconds since s.t) and distances (s.d) are kept in step.
local function Simplify(s)
    local n = #s / 2
    if not s.k and n >= 2 then StrokeArc(s) end
    if n < 3 then return end
    local keep = { [1] = true, [n] = true }
    local stack = { 1, n }
    while #stack > 0 do
        local b = table.remove(stack)
        local a = table.remove(stack)
        local ax, ay, bx, by = s[2 * a - 1], s[2 * a], s[2 * b - 1], s[2 * b]
        local dx, dy = bx - ax, by - ay
        local len2 = dx * dx + dy * dy
        local worst, wi = 0, nil
        for i = a + 1, b - 1 do
            local px, py = s[2 * i - 1] - ax, s[2 * i] - ay
            local d
            if len2 == 0 then
                d = px * px + py * py
            else
                local cross = px * dy - py * dx
                d = cross * cross / len2
            end
            if d > worst then worst, wi = d, i end
        end
        if wi and worst > C.SIMPLIFY_TOL * C.SIMPLIFY_TOL then
            keep[wi] = true
            stack[#stack + 1] = a; stack[#stack + 1] = wi
            stack[#stack + 1] = wi; stack[#stack + 1] = b
        end
    end
    local out, ots, ods, ts, ds = {}, {}, {}, s.ts, s.d
    for i = 1, n do
        if keep[i] then
            out[#out + 1] = s[2 * i - 1]
            out[#out + 1] = s[2 * i]
            if ts then ots[#ots + 1] = ts[i] or ts[#ts] end
            if ds then ods[#ods + 1] = ds[i] or ds[#ds] end
        end
    end
    for i = #s, 1, -1 do s[i] = nil end
    for i = 1, #out do s[i] = out[i] end
    if ts then s.ts = ots end
    if ds then s.d = ods end
end

-- Time of point i of a stroke, or nil when the stroke has no per-point times.
local function PointTime(s, i)
    local ts = s.ts
    if not ts then return end
    return s.t + (ts[i] or ts[#ts] or 0)
end

-- The play clock: real time while you play, but a calendar day you don't
-- play doesn't count. Built as (days played before today) + time of day, so
-- it runs smoothly through a session and past midnight. Long memory decays
-- on this clock, so time away costs nothing.
local playAt, playCache = -1, 0
local function SecondsToday(t)
    local d = date("*t", t)
    return d.hour * 3600 + d.min * 60 + d.sec
end
local function PlayNow()
    local now = time()
    if now == playAt then return playCache end
    local p = db.play
    if not p then
        p = { days = 0, day = tonumber(date("%y%j", now)), base = now - SecondsToday(now) }
        db.play = p
    end
    local today = tonumber(date("%y%j", now))
    if p.day ~= today then
        p.days, p.day = p.days + 1, today
    end
    playAt, playCache = now, p.base + p.days * C.DAY + SecondsToday(now)
    return playCache
end

-- Current strength of a record's long and short memory. (Long ignores the
-- time passed in: it always uses the play clock.)
local function Long(e)
    if not e.l or e.l <= 0 then return 0 end
    return e.l * math.exp(-C.LN2 * (PlayNow() - e.tl) / (db.longDays * C.DAY))
end

-- Short memory's half-life from the trail setting: a stretch walked once
-- fades from 1 to RECENT_MIN in cfg.trailHours.
local function Recent(e, now)
    if not e.r or e.r <= 0 then return 0 end
    local half = (cfg.trailHours or 7) * 3600 / C.LOG2_5
    return e.r * math.exp(-C.LN2 * (now - e.tr) / half)
end

-- One mark per calendar day you play, on top of whatever has not yet faded.
local function Credit(e, now, today)
    if e.d == today then return end
    e.l, e.tl, e.d = Long(e) + 1, PlayNow(), today
end

-- Battle heat: each fight adds to its spot; fades on the play clock like roads.
-- e.ts: when it last changed (real time), so a guild sync sends only what's new.
local function AddHeat(layer, c, w)
    local e = layer[c]
    if not e then e = { l = 0, tl = PlayNow() } layer[c] = e end
    e.l, e.tl, e.ts = Long(e) + w, PlayNow(), time()
    S.dirty = true
end

local function AddBattle(mapID, x, y, w)
    if not mapID or not x or not y then return end
    AddHeat(ZoneData(mapID).battle, Cell(x, y, C.SW, C.SH), w)
end

-- Your PvP deaths on the same grid (3.7): what dangerous ground is made of.
local function AddDeathHeat(mapID, x, y, w)
    if not mapID or not x or not y then return end
    AddHeat(ZoneData(mapID).deaths, Cell(x, y, C.SW, C.SH), w)
end

-- A guildmate's layer, from their live kills and deaths and their synced
-- history: z.guildBattle[sender] / z.guildDeaths[sender], cell -> { l, tl }.
local function GuildLayer(mapID, key, sender)
    local z = ZoneData(mapID)
    z[key] = z[key] or {}
    local t = z[key][sender]
    if not t then t = {} z[key][sender] = t end
    return t
end

-- The guild part of a spot: 3/4 of the strongest guildmate, 0.15 of the rest, capped.
local function GuildPart(layers, out, town)
    if not layers then return end
    local top, sum = {}, {}
    for _, cells in pairs(layers) do
        for c, e in pairs(cells) do
            if not town[c] then
                local v = Long(e)
                if v > 0 then
                    sum[c] = (sum[c] or 0) + v
                    if v > (top[c] or 0) then top[c] = v end
                end
            end
        end
    end
    for c, t in pairs(top) do
        local g = math.min(C.GUILD_CAP, C.GUILD_TOP * t + C.GUILD_REST * (sum[c] - t))
        if g > 0 then out[c] = (out[c] or 0) + g end
    end
end

-- Spread raw cell values over their neighbours (3.6.4). Only cells with a
-- value of their own are returned, so the haze never reaches ground where
-- nothing happened.
local function Spread(raw)
    local out = {}
    local R, k = C.BATTLE_REACH, -1 / (2 * C.BATTLE_SPREAD * C.BATTLE_SPREAD)
    for c in pairs(raw) do
        local cx, cy = c % C.SW, math.floor(c / C.SW)
        local v = 0
        for dy = -R, R do
            local y = cy + dy
            if y >= 0 and y < C.SH then
                for dx = -R, R do
                    local x = cx + dx
                    local n = x >= 0 and x < C.SW and raw[y * C.SW + x]
                    if n then v = v + n * math.exp(k * (dx * dx + dy * dy)) end
                end
            end
        end
        out[c] = v
    end
    return out
end

-- One layer of heat, faded, with neutral-town ground (z.town) left out:
-- seeing the enemy there is expected, so it doesn't haze the map. Its heat
-- stays saved.
local function Own(layer, town, w)
    local raw = {}
    for c, e in pairs(layer or {}) do
        local v = not town[c] and Long(e) or 0
        if v > 0 then raw[c] = v * (w or 1) end
    end
    return raw
end

-- The haze as drawn: your heat plus the guild part (when shown), spread.
-- guild: nil = follow the setting, false = yours only, "always" = with the
-- guild part whenever sharing is on, whatever the map shows (ground warnings).
-- 3.9.0 (Joe 2026-12-17): allies' fighting is part of it, the same way,
-- while sharing with allies is on; guildmates and allies are one crowd, so
-- one strongest-plus-the-rest cap covers both.
local function BattleField(z, guild)
    local town = z.town or {}
    local raw = Own(z.battle, town)
    local withGuild = guild == "always" or (guild ~= false and cfg.guildHaze)
    if withGuild then
        local allied = z.allyBattle and ns.Allies and ns.Allies.On()
        if cfg.share and allied then
            local both = {}
            for who, cells in pairs(z.guildBattle or {}) do both[who] = cells end
            for who, cells in pairs(z.allyBattle) do both["\001" .. who] = cells end
            GuildPart(both, raw, town)
        elseif cfg.share then
            GuildPart(z.guildBattle, raw, town)
        elseif allied then
            GuildPart(z.allyBattle, raw, town)
        end
    end
    return Spread(raw)
end

-- 3.9.0: an ally's kill or death (AlliesSync.lua) in their own layer of the
-- haze, z.allyBattle[name], faded by its age (t, real time) as long memory
-- fades. Never sent on: Sync.lua sends only z.guildBattle.
local function AllyHeat(mapID, x, y, name, t, death)
    if not (mapID and x and y and type(name) == "string") then return end
    if not C_Map.GetMapInfo(mapID) then return end
    local age = math.max(0, time() - (tonumber(t) or time()))
    local w = math.exp(-C.LN2 * age / (db.longDays * C.DAY))
    if w < 0.05 then return end
    local who = ns.Log and ns.Log.Norm(name) or name
    AddHeat(GuildLayer(mapID, "allyBattle", who), Cell(x, y, C.SW, C.SH), w)
end

-- A removed ally's part of the haze goes with them.
local function DropAllyHeat(name)
    local who = ns.Log and ns.Log.Norm(name) or name
    for _, z in pairs(db.maps) do
        if z.allyBattle then
            z.allyBattle[who] = nil
            if next(z.allyBattle) == nil then z.allyBattle = nil end
        end
    end
    S.dirty = true
end

-- Your deaths, and guildmates' deaths (half weight, capped like the haze), spread.
-- With guild sharing off, theirs don't count (3.8.5, Joe: "No, ignore them");
-- z.guildDeaths is kept and counts again once sharing is back on.
local function DeathField(z)
    local town = z.town or {}
    local mine = Spread(Own(z.deaths, town))
    local graw = {}
    if cfg.share then GuildPart(z.guildDeaths, graw, town) end
    for c, v in pairs(graw) do graw[c] = v / C.GUILD_TOP * C.GROUND_GUILD end
    return mine, Spread(graw)
end

-- How long today's trail stays (3.7.7): 15 minutes to 24 hours, default 1 hour.
local function TrailSeconds()
    return math.max(15, math.min(1440, tonumber(cfg.trailMin) or 60)) * 60
end

local function RunSeconds(kind)
    return (kind == "f" and cfg.flightHours or cfg.runHours) * 3600
end

local function Prune()
    local now = time()
    local cutoff = now - C.KEEP_HOURS * 3600
    for _, z in pairs(db.maps) do
        local kept = {}
        for _, s in ipairs(z.strokes) do
            if s.e >= cutoff then kept[#kept + 1] = s end
        end
        z.strokes = kept
        if z.areas then -- where you lingered goes with the trail it replaced (3.8)
            kept = {}
            for _, a in ipairs(z.areas) do
                if a.e and a.e >= cutoff then kept[#kept + 1] = a end
            end
            z.areas = kept
        end
        kept = {}
        for _, s in ipairs(z.runs) do
            if now - s.e < RunSeconds(s.k) then kept[#kept + 1] = s end
        end
        z.runs = kept
        kept = {}
        for _, r in ipairs(z.routes) do
            if Long(r, now) >= 0.05 then kept[#kept + 1] = r end
        end
        z.routes = kept
        if ns.Flights then ns.Flights.Prune(z) end
        while #z.marks > C.MARK_CAP do table.remove(z.marks, 1) end
        for edge, e in pairs(z.road) do
            if Long(e, now) < 0.05 and Recent(e, now) < 0.05 then z.road[edge] = nil end
        end
        for c, e in pairs(z.battle) do
            if Long(e) < 0.05 then z.battle[c] = nil end
        end
        for c, e in pairs(z.deaths) do
            if Long(e) < 0.05 then z.deaths[c] = nil end
        end
        for _, key in ipairs({ "guildBattle", "guildDeaths", "allyBattle" }) do -- 3.9.0: allies'
            for sender, cells in pairs(z[key] or {}) do
                for c, e in pairs(cells) do
                    if Long(e) < 0.05 then cells[c] = nil end
                end
                if next(cells) == nil then z[key][sender] = nil end
            end
        end
    end
    for i = #shared, 1, -1 do
        if shared[i].expire < now then table.remove(shared, i) end
    end
    for i = #recentSight, 1, -1 do
        if now - recentSight[i].t > C.SIGHT_LIVE then table.remove(recentSight, i) end
    end
    if cur.map and db.maps[cur.map] and cur.stroke then
        local z, found = db.maps[cur.map], false
        for _, s in ipairs(cur.stroke.k and z.runs or z.strokes) do
            if s == cur.stroke then found = true break end
        end
        if not found then cur.stroke = nil end
    end
end

---------------------------------------------------------------------------
-- Upgrades
---------------------------------------------------------------------------

-- v1/v2 kept every point forever; v3 stored raw counts. Bring them to v4.
local function MigrateToV4()
    if db.v == 3 then
        local now, today = time(), tonumber(date("%y%j"))
        for _, z in pairs(db.maps) do
            z.road, z.cx, z.cy = z.road or {}, z.cx or {}, z.cy or {}
            for c, v in pairs(z.heat) do
                if type(v) == "number" then z.heat[c] = { l = 1, tl = now, d = today } end
            end
            for edge, n in pairs(z.road) do
                if type(n) == "number" then
                    z.road[edge] = { l = 1, tl = now, d = today, r = math.min(n, 5), tr = now }
                end
            end
        end
        if db.layers then db.layers.trail = nil end
        db.roadMin = nil
        db.v = 4
        return
    end
    for _, z in pairs(db.maps) do
        z.heat, z.sight = z.heat or {}, z.sight or {}
        z.kills, z.pdeaths, z.yards = z.kills or 0, z.pdeaths or 0, z.yards or 0
        z.points = nil
        for _, s in ipairs(z.strokes or {}) do
            s.e = s.e or s.t
            local last
            if s.k ~= "f" and s.k ~= "g" then
                for i = 1, #s - 1, 2 do
                    local c = Cell(s[i], s[i + 1], C.GW, C.GH)
                    if c ~= last then z.heat[c] = { l = 1, tl = time(), d = 0 } last = c end
                end
            end
            Simplify(s)
        end
        z.strokes = z.strokes or {}
        for _, m in ipairs(z.marks or {}) do
            if m[5] then m.n, m[5] = m[5], nil end
            if m[6] then m.c, m[6] = m[6], nil end
            if m[4] == "death" then m.pvp = true z.pdeaths = z.pdeaths + 1 else z.kills = z.kills + 1 end
        end
        z.marks = z.marks or {}
        z.road, z.cx, z.cy = z.road or {}, z.cx or {}, z.cy or {}
    end
    db.v = 4
end

-- A 3.3 session summary as a 3.4 campaign (totals only).
local function OldCampaign(s)
    if type(s) ~= "table" or not s.start then return end
    local stop = s.stop or s.start
    return { start = s.start, stop = stop, played = math.max(0, stop - s.start), cur = 0,
        kills = s.kills or 0, deaths = s.deaths or 0, best = s.best or 0, streak = 0,
        yards = s.yards or 0, sightings = s.sightings or 0, avenged = s.avenged or 0,
        grudges = 0, zoneCount = s.zones or 0, zones = {}, kl = {}, dl = {}, old = true }
end

-- 3.4 (db.v 5). Everything new is built on the side and swapped in only
-- when all of it worked; the 3.3 session fields stay for one release.
local function MigrateToV5()
    local maps = {}
    -- Corpse runs and flights move out of the trail into their own store.
    for mapID, z in pairs(db.maps) do
        local strokes, runs = {}, {}
        for _, s in ipairs(z.strokes or {}) do
            if s.k == "g" or s.k == "f" then
                local r = { t = s.t, e = s.e or s.t, k = s.k, ts = {} }
                local n = #s / 2
                for i = 1, n do
                    r[2 * i - 1], r[2 * i] = s[2 * i - 1], s[2 * i]
                    r.ts[i] = n > 1 and math.floor((r.e - r.t) * (i - 1) / (n - 1) + 0.5) or 0
                end
                runs[#runs + 1] = r
            else
                strokes[#strokes + 1] = s
            end
        end
        maps[mapID] = { strokes = strokes, runs = runs, avenged = 0, bestStreak = 0 }
    end
    -- Deaths avenged and best streak per zone, replayed from the marks.
    local events = {}
    for mapID, z in pairs(db.maps) do
        for _, m in ipairs(z.marks or {}) do
            if m[4] == "kill" then
                events[#events + 1] = { t = m[3], map = mapID, kill = true }
            elseif m.pvp then
                events[#events + 1] = { t = m[3], map = mapID }
                if m.av then maps[mapID].avenged = maps[mapID].avenged + 1 end
            end
        end
    end
    table.sort(events, function(a, b) return a.t < b.t end)
    local run = {}
    for _, ev in ipairs(events) do
        if ev.kill then
            run[ev.map] = (run[ev.map] or 0) + 1
            if run[ev.map] > maps[ev.map].bestStreak then maps[ev.map].bestStreak = run[ev.map] end
        else
            run = {}
        end
    end
    -- The last two 3.3 sessions become campaigns.
    local open = OldCampaign(db.lastSession)
    local prev = OldCampaign(db.prevSession)

    -- Everything worked: switch over.
    for mapID, z in pairs(db.maps) do
        local m = maps[mapID]
        z.strokes, z.runs = m.strokes, m.runs
        z.avenged, z.bestStreak, z.streak = m.avenged, m.bestStreak, run[mapID] or 0
        ZoneFields(z)
    end
    db.campaigns = db.campaigns or {}
    if prev and prev.kills + prev.deaths + prev.sightings > 0 then table.insert(db.campaigns, 1, prev) end
    if open then db.campaign = open end
    db.v = 5
end

-- 3.5 (db.v 6): long memory moves to the play clock. The clock starts equal
-- to real time, so every stored strength stays exactly as it was.
local function MigrateToV6()
    if not db.play then
        local now = time()
        db.play = { days = 0, day = tonumber(date("%y%j", now)), base = now - SecondsToday(now) }
    end
    db.v = 6
end

-- 3.6 (db.v 7): the battle haze, back-filled from your kill and death marks
-- (each faded by its age) and your sighting counts (no times: counted as
-- about a month old). The lingering haze goes.
local function MigrateToV7()
    local now, half = time(), db.longDays * C.DAY
    local W = C.BATTLE_W
    for _, z in pairs(db.maps) do
        local heat = {}
        for _, m in ipairs(z.marks or {}) do
            if m[4] == "kill" or m.pvp then
                local c = Cell(m[1], m[2], C.SW, C.SH)
                local age = math.max(0, now - (m[3] or now))
                heat[c] = (heat[c] or 0) + W.kill * 2 ^ (-age / half)
            end
        end
        for c, n in pairs(z.sight or {}) do
            heat[c] = (heat[c] or 0) + 0.25 * n * 0.25 -- 3.6 counted sightings a quarter
        end
        z.battle = {}
        for c, l in pairs(heat) do
            if l >= 0.05 then z.battle[c] = { l = l, tl = PlayNow() } end
        end
        z.heat = nil
    end
    db.v = 7
end

-- 3.7 (db.v 8): dangerous ground, back-filled from your PvP death marks
-- (each faded by its age). Nothing is removed or converted.
local function MigrateToV8()
    local now, half = time(), db.longDays * C.DAY
    for _, z in pairs(db.maps) do
        local heat = {}
        for _, m in ipairs(z.marks or {}) do
            if m[4] == "death" and m.pvp then
                local c = Cell(m[1], m[2], C.SW, C.SH)
                local age = math.max(0, now - (m[3] or now))
                heat[c] = (heat[c] or 0) + 2 ^ (-age / half)
            end
        end
        z.deaths = {}
        for c, l in pairs(heat) do
            if l >= 0.05 then z.deaths[c] = { l = l, tl = PlayNow() } end
        end
    end
    db.v = 8
end

-- 3.7.1 (db.v 9): the haze rebuilt from your kill and death marks, which is
-- all 3.7 counts. The old haze had enemy sightings (3.6 counted each one a
-- quarter of a kill) and your own guild messages echoing back (counted again
-- as a guildmate's) mixed in, so a spot where you once died and saw a lot of
-- enemies read as a war zone. The old haze is kept as z.battleOld, hidden.
local function MigrateToV9()
    local now, half = time(), db.longDays * C.DAY
    for _, z in pairs(db.maps) do
        if z.battleOld == nil then z.battleOld = z.battle or {} end
        local heat = {}
        for _, m in ipairs(z.marks or {}) do
            if m[4] == "kill" or m.pvp then
                local c = Cell(m[1], m[2], C.SW, C.SH)
                local age = math.max(0, now - (m[3] or now))
                heat[c] = (heat[c] or 0) + 2 ^ (-age / half)
            end
        end
        z.battle = {}
        for c, l in pairs(heat) do
            if l >= 0.05 then z.battle[c] = { l = l, tl = PlayNow(), ts = now } end
        end
    end
    db.v = 9
end

-- 3.7.12 (db.v 10): roads recorded as side-by-side lanes are folded into one
-- road each (ns.MergeLanes, in Record.lua). The roads as they were are kept,
-- hidden, as z.roadOld.
local function MigrateToV10()
    local now = time()
    for _, z in pairs(db.maps) do
        if z.road and next(z.road) then
            if z.roadOld == nil then z.roadOld = z.road end
            ns.MergeLanes(z, now)
        end
    end
    db.v = 10
end

local function Migrate()
    if db.v ~= 4 and db.v ~= 5 and db.v ~= 6 and db.v ~= 7 and db.v ~= 8 and db.v ~= 9 and db.v ~= 10 then MigrateToV4() end
    if db.v == 4 then
        local ok, err = pcall(MigrateToV5)
        if not ok then
            Print("the 3.4 upgrade of your saved data hit an error, so new features start fresh: " .. tostring(err))
            db.v = 5
        end
    end
    if db.v == 5 then MigrateToV6() end
    if db.v == 6 then
        local ok, err = pcall(MigrateToV7)
        if not ok then Print("the 3.6 upgrade hit an error, so the battle haze starts empty: " .. tostring(err)) db.v = 7 end
    end
    if db.v == 7 then
        local ok, err = pcall(MigrateToV8)
        if not ok then Print("the 3.7 upgrade hit an error, so dangerous ground starts empty: " .. tostring(err)) db.v = 8 end
    end
    if db.v == 8 then
        local ok, err = pcall(MigrateToV9)
        if not ok then Print("the 3.7.1 haze rebuild hit an error, so the haze is as it was: " .. tostring(err)) db.v = 9 end
    end
    if db.v == 9 then
        local ok, err = pcall(MigrateToV10)
        if not ok then
            for _, z in pairs(db.maps) do if z.roadOld then z.road = z.roadOld end end
            Print("the 3.7.12 road upgrade hit an error, so your roads are as they were: " .. tostring(err))
            db.v = 10
        end
    end
    for _, z in pairs(db.maps) do ZoneFields(z) end
    -- Flight routes become flight legs (3.8). No version bump: a zone is
    -- done once it has z.air, so it is safe to run again or to go back to a
    -- build that doesn't know legs (it ignores them).
    if ns.Flights then
        local ok, err = pcall(ns.Flights.Convert)
        if not ok then Print("bringing your flight routes over hit an error, so some flight paths start fresh: " .. tostring(err)) end
    end
    db.campaigns = db.campaigns or {}
end

-- Shared with the other files.
ns.MarkFade = MarkFade
ns.GuildFade = GuildFade
ns.IsMe = IsMe
ns.IsEcho = IsEcho
ns.NoteSent = NoteSent
ns.AddBattle = AddBattle
ns.AddDeathHeat = AddDeathHeat
ns.AddHeat = AddHeat
ns.BattleField = BattleField
ns.DeathField = DeathField
ns.GuildLayer = GuildLayer
ns.AllyHeat, ns.DropAllyHeat = AllyHeat, DropAllyHeat
ns.Spread = Spread
ns.Ago = Ago
ns.Cell = Cell
ns.CellXY = CellXY
ns.ClassColor = ClassColor
ns.ClassName = ClassName
ns.Credit = Credit
ns.FullName = FullName
ns.Long = Long
ns.MapName = MapName
ns.Migrate = Migrate
ns.Miles = Miles
ns.Notice = Notice
ns.PlayNow = PlayNow
ns.PlayerPos = PlayerPos
ns.PointTime = PointTime
ns.Print = Print
ns.Prune = Prune
ns.Q = Q
ns.Recent = Recent
ns.RunSeconds = RunSeconds
ns.TrailSeconds = TrailSeconds
ns.Secret = Secret
ns.Simplify = Simplify
ns.StrokeArc = StrokeArc
ns.Sound = Sound
ns.UISound = UISound
ns.VERSION = VERSION

-- Is version a older than b? "3.8.0-test4" -> 3, 8, 0 and a test build,
-- which comes before its release. Anything unreadable counts as oldest.
-- Used by the update window (Options) and the guild version check (Sync).
function ns.VersionOlder(a, b)
    local function Parts(v)
        if type(v) ~= "string" then return nil end
        local x, y, z, rest = v:match("^(%d+)%.(%d+)%.?(%d*)(.*)$")
        if not x then return nil end
        return tonumber(x), tonumber(y), tonumber(z) or 0, rest ~= ""
    end
    local a1, a2, a3, at = Parts(a)
    local b1, b2, b3, bt = Parts(b)
    if not a1 then return b1 ~= nil end
    if not b1 then return false end
    if a1 ~= b1 then return a1 < b1 end
    if a2 ~= b2 then return a2 < b2 end
    if a3 ~= b3 then return a3 < b3 end
    -- two builds of one release: by their number (3.8.3-test8 before -test9),
    -- so a new test build opens the book too
    if at and bt then
        local an, bn = tonumber(a:match("(%d+)$")), tonumber(b:match("(%d+)$"))
        return an ~= nil and bn ~= nil and an < bn
    end
    return at and not bt
end
ns.Waypoint = Waypoint
ns.WorldXY = WorldXY
ns.ZoneData = ZoneData
ns.cur = cur
ns.outQ = outQ
ns.recentSight = recentSight
ns.session = session
ns.shared = shared

---------------------------------------------------------------------------
-- Words the book shares: names, numbers and dates (3.8.5). In a do block so
-- they cost Warpath.lua no top-level locals.
---------------------------------------------------------------------------
do
    -- Names: Forever's First Last (docs/design/chronicle-grudges.md). Stored
    -- keys come as "Plains Stomper", "Plains-Stomper", "Xaryu Forever-" or
    -- "Charkoalz Rogue-CAMWOWUS2Realm6PvP"; all read as First Last, and a
    -- realm id is never shown. For display only: keys stay as they are.
    function ns.DisplayName(full)
        if type(full) ~= "string" then return nil end
        full = full:match("^%s*(.-)%s*$")
        local first, rest = full:match("^%s*([^%-]-)%s*%-(.*)$")
        if not first or first == "" then return full end
        -- 1. "Charkoalz Rogue-CAMWOWUS2Realm6PvP": a space before the hyphen
        if first:find(" ", 1, true) then return first end
        -- 2. "Savage-Druiduser": the two parts, a space between
        local last = rest:match("^%s*([^%-]-)%s*$") or rest:match("^%s*([^%-]-)%s*%-")
        -- 3. "Xaryu Forever-" was rule 1; "Name-" alone drops the hyphen
        if not last or last == "" then return first end
        return first .. " " .. last
    end

    local ONES = { [0] = "no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen" }
    local TENS = { false, "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety" }
    local NTH = { "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth",
        "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth",
        "eighteenth", "nineteenth" }
    local TENTH = { false, "twentieth", "thirtieth", "fortieth", "fiftieth", "sixtieth", "seventieth",
        "eightieth", "ninetieth" }
    local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August",
        "September", "October", "November", "December" }
    local DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

    -- 7 -> "seven", 42 -> "forty-two", 105 -> "one hundred and five", 0 -> "no".
    -- A thousand and more stays in figures, as a scribe would write it.
    local function NumberWord(n)
        n = math.floor(tonumber(n) or 0)
        if n < 0 or n >= 1000 then return tostring(n) end
        if n < 20 then return ONES[n] end
        if n < 100 then
            local t, o = math.floor(n / 10), n % 10
            return o == 0 and TENS[t] or (TENS[t] .. "-" .. ONES[o])
        end
        local h, r = math.floor(n / 100), n % 100
        return ONES[h] .. " hundred" .. (r == 0 and "" or (" and " .. NumberWord(r)))
    end
    ns.NumberWord = NumberWord

    -- 1 -> "first", 27 -> "twenty-seventh" (1 to 99; figures beyond). Not
    -- ns.Ordinal, which is Phrases.lua's "27th".
    function ns.OrdinalWord(n)
        n = math.floor(tonumber(n) or 0)
        if n < 1 or n > 99 then return tostring(n) end
        if n < 20 then return NTH[n] end
        local t, o = math.floor(n / 10), n % 10
        return o == 0 and TENTH[t] or (TENS[t] .. "-" .. NTH[o])
    end

    -- Month and weekday names in English whatever the client's locale.
    function ns.MonthName(m) return MONTHS[m] end
    function ns.DayName(wday) return DAYS[wday] end

    -- 1795805395 -> "the twenty-seventh of November"
    function ns.DateWords(t)
        local d = date("*t", t)
        return "the " .. ns.OrdinalWord(d.day) .. " of " .. MONTHS[d.month]
    end
end
