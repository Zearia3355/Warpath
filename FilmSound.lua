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

local cfg
ns.OnBind(function() cfg = ns.cfg end)

---------------------------------------------------------------------------
-- The music: { kit, level } for each mood, and each land's own
---------------------------------------------------------------------------
local MOOD = {
    title = { { 3402, 0.32 } },
    road = { { 2901, 0.30 }, { 5354, 0.22 } },
    fight = { { 8233, 0.25 }, { 6350, 0.31 }, { 6262, 0.22 } },
    ghost = { { 3820, 0.65 } },
    grind = { { 6253, 0.30 }, { 6077, 0.32 } },
    tavern = { { 5234, 0.47 }, { 4516, 0.64 } },
    crawl = { { 2539, 0.5 } },
    dungeon = { { 291656, 1.0 } },
    climb = { { 6081, 0.22 }, { 10763, 0.41 } },
    ["end"] = { { 6081, 0.22 }, { 6262, 0.22 } },
}
local LAND = {}
for _, l in ipairs({
    { { 2523, 0.66 }, 1416, 1424, 1433, 1432, 1429, 1425 }, { { 2524, 0.56 }, 1420, 1421, 1431 }, { { 2527, 0.5 }, 1417, 1426, 1452 },
    { { 2528, 0.65 }, 1411, 1412, 1436, 1441 }, { { 2529, 0.52 }, 1427, 1428 }, { { 2530, 0.5 }, 1438, 1440 },
    { { 2535, 0.58 }, 1434, 1444 }, { { 2536, 0.56 }, 1413, 1418, 1419, 1442 }, { { 5376, 0.56 }, 1439, 1450 }, { { 5455, 0.66 }, 1448 },
    { { 4754, 0.43 }, 1443, 1446, 1451 }, { { 6066, 0.56 }, 1422, 1423, 1447 }, { { 6836, 0.5 }, 1435, 1437, 1445, 1449 }, { { 359855, 0.8 }, 2482 },
}) do for i = 2, #l do LAND[l[i]] = { l[1] } end end

local SCENE = { hunt = "fight", montage = "fight", beating = "ghost", journey = "land", climb = "climb", rounds = "tavern" }
local LEAST, FADE = 11, 1400 -- a tune gets this long at least (film seconds); its fade out, ms

-- { u, mood, land } in order: a scene's own music beats the road's
local function Tunes(S)
    local want = { { 0, "title" } }
    for i, s in ipairs(S.shots) do
        local n = S.shots[i + 1]
        if s.kind == "stage" and n and n.c then want[#want + 1] = { s.u0, SCENE[n.c.form] or "fight", s.z }
        elseif s.kind == "grind" or s.kind == "crawl" then want[#want + 1] = { s.u0, s.kind }
        elseif s.kind == "arrive" then want[#want + 1] = { s.u0, "dungeon" }
        elseif s.kind == "lapse" and s.len > 5.5 then want[#want + 1] = { s.u0 + 0.8, "road" }
        elseif s.kind == "life" then want[#want + 1] = { s.u0, "end" } end
    end
    local out = { want[1] }
    for i = 2, #want do
        local w, last = want[i], out[#out]
        local gap, keep = w[1] - last[1], true
        if gap < LEAST then
            if w[2] == "road" or last[2] == "title" then keep = false
            elseif last[2] == "road" then last[2], last[3], keep = w[2], w[3], false
            elseif gap < 7 then keep = false end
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

-- every cue of the plan as what it plays: { u, kit, volume, length, fade } or { u, rush }
local function Effects(S)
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
    local function Put(k, u, v, len, fade) out[#out + 1] = { u, k[1], v * k[2], len, fade } end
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
        local big = kind == "zone" or kind == "montage"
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
        elseif n == "rise" then Put(RISE, u, 0.5) end
    end
    table.sort(out, function(p, q) return p[1] < q[1] end)
    return out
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
local function Stop(handle, fade) if handle and handle ~= true and StopSound then pcall(StopSound, handle, fade or 0) end end
local function Playing(handle)
    if not handle then return false end
    if handle == true or not (C_Sound and C_Sound.IsPlaying) then return true end
    local ok, on = pcall(C_Sound.IsPlaying, handle)
    return not ok or on
end

local function Tune(i, u) -- tune i of the plan, its next kit
    local t = now.plan.tunes[i]
    local l = t[2] == "land" and LAND[t[3]] or MOOD[t[2]] or MOOD.road
    now.turn = now.turn or {}
    now.turn[l] = (now.turn[l] or 0) + 1
    local k = l[(now.turn[l] - 1) % #l + 1]
    now.i, now.kit, now.since = i, k[1], GetTime()
    now.handle = Kit(k[1], k[2])
    Snd.log.tunes = Snd.log.tunes + 1
end

function Snd.Plan(S) return { tunes = Tunes(S), fx = Effects(S) } end

function Snd.Start(plan)
    Snd.Stop(0)
    now = { plan = plan, i = 0, heard = 0, vol = cfg.replay.vol }
    Snd.log = { played = 0, refused = 0, tunes = 0 }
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
            now.moved = nil
            Tune(i, u)
        elseif t - (now.since or 0) > 3 and not Playing(now.handle) and t - (now.asked or 0) > 1 then
            now.asked = t
            Tune(i, u)
        end
    end
    -- what came by since the last tick; a jump or a drag is silent
    local from = now.heard
    now.heard = u
    if not playing or u < from or u - from > 0.6 then
        now.at = nil
        return
    end
    if not now.at then
        now.at = 1
        while fx[now.at] and fx[now.at][1] <= from do now.at = now.at + 1 end
    end
    while fx[now.at] and fx[now.at][1] <= u do
        local e = fx[now.at]
        now.at = now.at + 1
        if type(e[2]) == "string" then
            if Vol(1) > 0 and PlaySoundFile then pcall(PlaySoundFile, FILM .. e[2] .. ".ogg", "SFX") end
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
