-- Warpath: FilmSound
-- What your film sounds like (docs/how-it-works.md, "Your film"): the game's
-- own music under it, changed only when the scene does, and its own effects on
-- the cues FilmPlan.lua set. Everything is worked out before it starts, so it's
-- one place to change: MOOD and LAND say which music, CUE what each cue plays.
--
-- What the client allows: a sound starts at its beginning, at one volume, and
-- can be stopped with a fade. It can't fade in, start partway, or change its
-- volume or pitch. Every sound here is a sound kit, so the replays' own volume
-- applies to all of it; the level beside each kit evens out how loud they are.
local ADDON, ns = ...
local W, D = ns.Film, ns.ReplayDraw
local Snd = {}
ns.FilmSound = Snd
local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local FILM = "Interface\\AddOns\\" .. ADDON .. "\\Art\\film\\"

-- The mix (Joe, 2026-12-28: the music "a bit higher volume relative to the rest of the sound"). The calm tracks
-- are near the most the game allows as it is, so the rest comes down as well; our own files have it in them.
local MUSIC, REST = 1.26, 0.75

local cfg
ns.OnBind(function() cfg = ns.cfg end)

---------------------------------------------------------------------------
-- The music: { kit, level, seconds of its shortest track, of its longest }
---------------------------------------------------------------------------
-- Nothing is heard twice in a film (Joe, 2026-12-28: "NOT repeat the ONE track
-- over and over"): each mood goes down its list, and starts over only when all
-- of it was played. A kit with several tracks picks one itself, so it gets one
-- turn as well. No two lists share a recording.
local MOOD = {
    title = { { 3402, 0.50, 41, 42 } },
    road = { { 2901, 0.42, 63, 71 }, { 2902, 0.45, 69, 70 } },
    -- battlegrounds, a 1.60 dungeon boss, war drums, then the game's old battle pieces: all there from the first seconds
    fight = { { 8233, 0.45, 37, 63 }, { 368069, 0.62, 49, 68 }, { 362999, 0.60, 65, 66 }, { 6262, 0.42, 63, 64 }, { 6350, 0.57, 63, 64 }, { 5354, 0.44, 55, 56 }, { 6253, 0.55, 45, 46 } },
    ghost = { { 3820, 0.90, 62, 63 } },
    grind = { { 367725, 0.62, 54, 67 }, { 6079, 0.70, 37, 38 } },
    tavern = { { 5234, 0.65, 40, 50 }, { 4516, 0.85, 48, 53 } },
    crawl = { { 2539, 0.7, 64, 88 }, { 368065, 0.6, 58, 78 } },
    dungeon = { { 291656, 1.0, 43, 90 }, { 368267, 0.5, 54, 85 }, { 367726, 0.6, 62, 67 } },
    climb = { { 10763, 0.60, 68, 69 }, { 6078, 0.63, 28, 29 } },
    ["end"] = { { 6081, 0.40, 63, 64 }, { 7083, 0.63, 27, 28 } },
}
local SAME = { [2529] = 2539 } -- two kits with the same recordings
local LAND = {}
for _, l in ipairs({
    { { 2523, 0.92, 57, 74 }, 1416, 1424, 1433, 1432, 1429, 1425 }, { { 2524, 0.78, 59, 77 }, 1420, 1421, 1431 }, { { 2527, 0.7, 63, 121 }, 1417, 1426, 1452 },
    { { 2528, 0.91, 54, 78 }, 1411, 1412, 1436, 1441 }, { { 2529, 0.73, 64, 88 }, 1427, 1428 }, { { 2530, 0.7, 50, 236 }, 1438, 1440 },
    { { 2535, 0.81, 46, 101 }, 1434, 1444 }, { { 2536, 0.78, 43, 68 }, 1413, 1418, 1419, 1442 }, { { 5376, 0.78, 44, 63 }, 1439, 1450 }, { { 5455, 0.92, 56, 66 }, 1448 },
    { { 4754, 0.6, 54, 83 }, 1443, 1446, 1451 }, { { 6066, 0.78, 74, 84 }, 1422, 1423, 1447 }, { { 6836, 0.7, 89, 102 }, 1435, 1437, 1445, 1449 }, { { 359855, 1, 49, 63 }, 2482 },
}) do for i = 2, #l do LAND[l[i]] = l[1] end end

-- A scene's music goes by what happens in it (Joe, 2026-12-28: "quaint running
-- around the world music during high-action moments"): blows struck or taken
-- by players make it a fight, unless quests and levels far outnumber them; a
-- land's own music is only for a quiet one.
local function Mood(c)
    if c.form == "beating" then return "ghost" end
    if c.form == "climb" then return "climb" end
    if c.form == "hunt" or c.form == "montage" then return "fight" end
    local blows, calm = 0, 0
    for _, e in ipairs(c.list or {}) do if e.kind == "kill" or e.kind == "death" and e.pvp then blows = blows + 1 elseif e.kind ~= "death" then calm = calm + 1 end end
    if blows >= 2 and blows * 2 >= calm then return "fight" end
    return c.form == "rounds" and "tavern" or "land"
end
local LEAST, FADE = 11, 1400 -- a tune gets this long at least (seconds); its fade out, ms
local RUN = 20               -- a battle track plays on through the next fight until it's had this long, then the next one takes over

-- { u, mood, land } in order: a scene's own music beats the road's
local function Tunes(S)
    local want = { { 0, "title" } }
    for i, s in ipairs(S.shots) do
        local n = S.shots[i + 1]
        if s.kind == "stage" and n and n.c then want[#want + 1] = { s.u0, Mood(n.c), s.z }
        elseif s.kind == "grind" or s.kind == "crawl" then want[#want + 1] = { s.u0, s.kind }
        elseif s.kind == "slots" then want[#want + 1] = { s.u0 + W.INTRO, "tavern" }
        elseif s.kind == "striker" then want[#want + 1] = { s.u0 + W.INTRO, "fight" }
        elseif s.kind == "ghost" then -- the Spirit Healer's own music, or a graveyard land's when a bad day had that
            local had
            for _, c in ipairs(S.cut) do had = had or c.form == "beating" end
            want[#want + 1] = had and { s.u0 + W.INTRO, "land", 1420 } or { s.u0 + W.INTRO, "ghost" }
        elseif s.kind == "arrive" then want[#want + 1] = { s.u0, "dungeon" }
        elseif s.kind == "lapse" and s.len > 5.5 then want[#want + 1] = { s.u0 + 0.8, "road" }
        elseif s.kind == "life" then want[#want + 1] = { s.u0, "end" } end
    end
    local out = { want[1] }
    for i = 2, #want do
        local w, last = want[i], out[#out]
        local gap, keep = W.Clock(w[1]) - W.Clock(last[1]), true -- in real seconds
        if w[2] == "fight" and last[2] == "fight" then keep = gap >= RUN
        elseif gap < LEAST then
            if w[2] == "road" or last[2] == "title" and w[2] ~= "fight" then keep = false
            elseif last[2] == "road" then last[2], last[3], keep = w[2], w[3], false
            elseif gap < 7 and w[2] ~= "fight" then keep = false end
        end
        if keep and not (w[2] == "road" and last[2] == "road") then out[#out + 1] = w end
    end
    return out
end

---------------------------------------------------------------------------
-- The effects
---------------------------------------------------------------------------
-- { kit, level }: never the same again until most of the others were heard
local HIT = { { 158, .69 }, { 150, .71 }, { 956, .5 }, { 160, .86 }, { 162, .88 }, { 164, .67 }, { 148, .73 }, { 958, .6 }, { 960, .7 }, { 964, .54 }, { 141, .95 }, { 144, 1 }, { 167, .69 }, { 966, .68 } }
local LIGHT = { { 157, .93 }, { 143, .88 }, { 145, .76 }, { 147, 1 }, { 955, .64 }, { 957, .76 }, { 959, .7 }, { 161, 1.1 }, { 163, .85 } }
local WOOD = { { 981, .84 }, { 985, .95 }, { 987, .95 }, { 991, .76 } }
-- The drum: one low hit. The preview's war drum has no kit, so no volume; this is the closest that has.
local GONG, QUEST, LEVEL, LEVEL2, RISE, BELL, THUNDER, DRUM = { 4654, .89 }, { 618, .86 }, { 1440, .7 }, { 888, .7 }, { 37, .78 }, { 6595, .93 }, { 3090, 1 }, { 130867, 0.97 }

-- Our own, for the camera and the gold rings (made from noise by tools/art/film_sounds.py): a swell into the
-- picture, and a rush past you. AIR: seconds into the file where it's loudest; that's when the camera lands.
local IN, PAN = { "zoom1", "zoom2", "zoom3" }, { "pan1", "pan2", "pan3", "pan4" }
local AIR = { zoom = 0.62, pan = 0.24, ring = 0.03 }

-- every cue of the plan as what it plays: { u, kit, volume, length, fade } or { u, rush }; and { u, file, its loudest } of our own
local function Effects(S)
    local air = {}
    local function Air(u, file) air[#air + 1] = { u, file, AIR[file:match("%a+")] } end
    local out, bags, seed = {}, {}, 5
    local function From(l) -- out of the bag
        local b = bags[l]
        if not b then b = {} bags[l] = b end
        local left = {}
        for _, k in ipairs(l) do
            local used
            for _, q in ipairs(b) do if q == k then used = true end end
            if not used then left[#left + 1] = k end
        end
        seed = (seed * 16807) % 2147483647
        local k = left[seed % #left + 1]
        b[#b + 1] = k
        if #b > floor(#l * 2 / 3) then table.remove(b, 1) end
        return k
    end
    local function Put(k, u, v, len, fade) out[#out + 1] = { u, k[1], v * k[2] * REST, len, fade } end
    local since, last = {}, {}
    local function Since(k, u) local d = u - (last[k] or -99) last[k] = u return d end
    local cues = {} -- each shot's cues of a kind, in order
    local at = 1
    for _, c in ipairs(S.cue) do
        while S.shots[at + 1] and c[1] >= S.shots[at + 1].u0 - 1e-3 do at = at + 1 end
        c.shot = S.shots[at]
        local key = at .. c[2]
        c.like = cues[key] or {}
        cues[key] = c.like
        c.like[#c.like + 1] = c
        c.nth = #c.like
    end
    local fell = {} -- the deaths the Spirit Healer sees to
    for _, e in ipairs(S.stops) do if e.heal then fell[floor(e.u * 100 + 0.5)] = e.nth end end
    local run, gongs = 0, 0
    for _, c in ipairs(S.cue) do
        local u, n, v, q, like = c[1], c[2], c[3], c.shot, c.like
        local kind, form = q.kind, q.c and q.c.form
        local first, end_ = c.nth == 1, c.nth == #like
        local gap = like[c.nth + 1] and like[c.nth + 1][1] - u or 9
        local big = kind == "zone" or kind == "montage" or kind == "striker"
        if n == "hit" then
            local d = Since("hit", u)
            run = d < 4 and run + 1 or 1
            Put(From(HIT), u, big and (d > 0.5 and 0.9 or 0.7) or 0.3)
            if big and (run == 3 or run == 6 or run == 10) then Put(DRUM, u, 0.55, 1.0, 400) end
        elseif n == "fall" then
            run = 0
            Put(From(HIT), u, 0.8)
            local h = fell[floor(u * 100 + 0.5)]
            if h == 1 or not h and Since("bell", u) > 14 then Put(BELL, u + 0.05, 0.5, 2.2, 800) end
        elseif n == "bump" then Put(From((kind == "trip" or kind == "grind" or kind == "crawl") and LIGHT or WOOD), u, (kind == "life" and 0.3 or 0.5) * v)
        elseif n == "chime" then
            if first or end_ or form == "rounds" then Put(QUEST, u, 0.6, gap < 2 and gap + 0.05 or nil, 250) else Put(From(WOOD), u, 0.35) end
        elseif n == "ding" then
            if kind == "life" then if Since("lv", u) > 1.6 then Put(From(WOOD), u, 0.3) end
            elseif form == "climb" and not (first or end_) and c.nth % 5 ~= 0 then Put(From(WOOD), u, 0.55)
            elseif first or end_ or Since("lv", u) > 3 or form == "climb" then Put(LEVEL, u, 0.7, min(3.2, gap + 0.05), 300)
            else Put(LEVEL2, u, 0.45, min(2.2, gap + 0.05), 250) end
        elseif n == "drum" then
            local prev = like[c.nth - 1]
            if gap < 0.35 or prev and u - prev[1] < 0.35 then Put(DRUM, u, 0.75 * v, 0.45, 250)
            elseif kind == "open" then Put(DRUM, u, 0.8, 1.6, 600)
            elseif kind == "grind" then Put(From(HIT), u, 0.4) end
        elseif n == "gong" then -- two in all: the title and the last page
            if kind == "poster" or kind == "open" and gongs == 0 then gongs = gongs + 1 Put(GONG, u, 0.6) end
        elseif n == "boom" then
            if big or kind == "stage" then Put(DRUM, u, 0.7, 1.2, 500)
            elseif kind ~= "poster" then Put(DRUM, u, 0.95, 1.8, 800) Put(THUNDER, u, 0.35, 1.8, 900) end
        elseif n == "whoosh" then
            if kind ~= "lapse" or v >= 0.7 then
                seed = (seed * 16807) % 2147483647
                out[#out + 1] = { max(0, u - 0.12), "rush" .. (seed % 3 + 1) }
            end
        elseif n == "in" then Air(u, From(IN))
        elseif n == "pan" then Air(u, From(PAN))
        elseif n == "ring" then Air(u, "ring" .. min(5, v))
        elseif n == "land" then Put(DRUM, u, 0.6, 1.0, 500)
        elseif n == "kit" then Put(v, u, 1, v[3], v[4]) -- its own: { kit, level, length, fade }
        elseif n == "rise" then Put(RISE, u, 0.5) end
    end
    table.sort(out, function(p, q) return p[1] < q[1] end)
    table.sort(air, function(p, q) return p[1] - p[3] < q[1] - q[3] end)
    return out, air
end

---------------------------------------------------------------------------
-- Playing it
---------------------------------------------------------------------------
local now = nil -- { plan, tune index, handle, kit, since }
local ends = {} -- sounds to stop: { when, handle, fade }
Snd.log = { played = 0, refused = 0, tunes = 0 }

local function Vol(v)
    if not cfg.sound then return 0 end
    return min(1, (cfg.replay.vol or 60) / 100 * v)
end
local function Kit(kit, v)
    v = Vol(v)
    if v <= 0.001 then return end
    local handle
    local function Took(ok, plays, h) if ok and plays then handle = h or true end return ok and plays end
    local did = C_Sound and C_Sound.PlaySoundWithOptions and Took(pcall(C_Sound.PlaySoundWithOptions, { soundKitID = kit, volumeOverride = v }))
    if not did and PlaySound then did = Took(pcall(PlaySound, kit)) end
    if did then Snd.log.played = Snd.log.played + 1
    else
        Snd.log.refused = Snd.log.refused + 1
        Snd.log.last = kit
    end
    return handle
end
local function File(name, sized) -- one of ours. The client plays a file at one volume: sized ones come in three
    local v = Vol(1)
    if v <= 0.001 or not PlaySoundFile then return end
    local ok, did = pcall(PlaySoundFile, FILM .. name .. (sized and (v > 0.8 and "a" or v > 0.42 and "b" or "c") or "") .. ".ogg", "SFX")
    if ok and did then Snd.log.played = Snd.log.played + 1 end
end
local function Stop(handle, fade) if handle and handle ~= true and StopSound then pcall(StopSound, handle, fade or 0) end end
local function Playing(handle)
    if not handle then return false end
    if handle == true or not (C_Sound and C_Sound.IsPlaying) then return true end
    local ok, on = pcall(C_Sound.IsPlaying, handle)
    return not ok or on
end

-- The next track for a mood: the first on its list not heard in this film, else the one heard longest ago.
local function Pick(mood, land)
    local l, best, when = {}, nil, nil
    if mood == "land" then
        l[1] = LAND[land]
        for _, k in ipairs(MOOD.road) do l[#l + 1] = k end
    else l = MOOD[mood] or MOOD.road end
    for _, k in ipairs(l) do
        local w = now.played[SAME[k[1]] or k[1]] or 0
        if not when or w < when then best, when = k, w end
    end
    now.turn = now.turn + 1
    now.played[SAME[best[1]] or best[1]] = now.turn
    return best
end
local function Tune(i, u, again) -- music for tune i of the plan; again: the same track once more (cut off, or a new volume)
    local t = now.plan.tunes[i]
    if not again or not now.kit then now.kit = Pick(t[2], t[3]) Snd.log.tunes = Snd.log.tunes + 1 end
    now.i, now.since, now.on = i, GetTime(), false
    now.handle = Kit(now.kit[1], now.kit[2] * MUSIC)
    local l = Snd.log.list
    if #l < 40 then l[#l + 1] = ("%.0f %s %d%s%s"):format(u, t[2], now.kit[1], again and " again" or "", now.handle and "" or " refused") end
end

function Snd.Plan(S)
    local fx, air = Effects(S)
    return { tunes = Tunes(S), fx = fx, air = air }
end

function Snd.Start(plan)
    Snd.Stop(0)
    now = { plan = plan, i = 0, heard = 0, vol = cfg.replay.vol, played = {}, turn = 0 }
    Snd.log = { played = 0, refused = 0, tunes = 0, list = {} }
    -- a silent track holds the game's own music back while ours plays
    if PlayMusic and Vol(1) > 0 then
        local ok, did = pcall(PlayMusic, FILM .. "quiet.ogg")
        now.hush, Snd.log.hush = ok, ok and tostring(did)
    end
end

-- Film second u, moving at rate; playing false while it's paused or dragged.
function Snd.Tick(u, rate, playing)
    if not now then return end
    local t = GetTime()
    for i = #ends, 1, -1 do
        if t >= ends[i][1] then
            Stop(ends[i][2], ends[i][3])
            table.remove(ends, i)
        end
    end
    local tunes, fx = now.plan.tunes, now.plan.fx
    if playing then
        local i = 1
        while tunes[i + 1] and tunes[i + 1][1] <= u do i = i + 1 end
        if now.vol ~= cfg.replay.vol then -- the volume was moved: the tune starts again at the new one
            now.vol, now.moved = cfg.replay.vol, t
        end
        if i ~= now.i or now.moved and t - now.moved > 0.4 then
            Stop(now.handle, now.moved and 200 or FADE)
            local again = now.moved and i == now.i
            now.moved = nil
            Tune(i, u, again)
        else
            -- Did it end? The client is only believed about that once the track could be over: asked too early, it
            -- started a new one every few seconds. With the game in the background, and its sound off there, it says no as
            -- well: the same track then starts over, unheard, until you're back.
            local had, on = t - now.since, Playing(now.handle)
            if on then now.on, Snd.log.told = true, true end -- told: the client does say when a track is playing
            if had > now.kit[4] + 1 or not on and now.handle and had >= now.kit[3] - 1 then
                local n = tunes[i + 1]
                if not n or (n[1] - u) / max(0.1, rate) > 4 then Stop(now.handle, 300) Tune(i, u) end
            elseif not on and (now.on or not now.handle) and had > 3 then Tune(i, u, true) end -- cut off, or refused
        end
    end
    -- what came by since the last tick; a jump or a drag is silent
    local from = now.heard
    now.heard = u
    if not playing or u < from or u - from > 0.6 then
        now.at, now.air = nil, nil
        return
    end
    -- the swells begin early, by the wall clock, to be at their loudest when the camera gets there
    local air = now.plan.air
    if not now.air then
        now.air = 1
        while air[now.air] and W.Until(from, air[now.air][1], W.player.rate, 1) < air[now.air][3] * 0.5 do now.air = now.air + 1 end
    end
    while air[now.air] and W.Until(u, air[now.air][1], W.player.rate, 1) <= air[now.air][3] do
        File(air[now.air][2], true)
        now.air = now.air + 1
    end
    if not now.at then
        now.at = 1
        while fx[now.at] and fx[now.at][1] <= from do now.at = now.at + 1 end
    end
    while fx[now.at] and fx[now.at][1] <= u do
        local e = fx[now.at]
        now.at = now.at + 1
        if type(e[2]) == "string" then
            File(e[2])
        else
            local h = Kit(e[2], e[3])
            if h and e[4] then ends[#ends + 1] = { t + e[4] / max(0.1, rate), h, e[5] or 250 } end
        end
    end
end

-- Everything quiet again, and the game's music back.
function Snd.Stop(fade)
    if not now then return end
    Stop(now.handle, fade or 900)
    for _, e in ipairs(ends) do Stop(e[2], e[3]) end
    ends = {}
    if now.hush and StopMusic then pcall(StopMusic) end
    now = nil
end
