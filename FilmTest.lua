-- Warpath: FilmTest (branch only: never on main)
-- Measures your film in the client while it plays: how long each tick takes in
-- Lua, frames that came late, garbage, art that wasn't there yet, sounds the
-- client refused. Kept in WarpathGlobal.filmTest, the last three plays.
local ADDON, ns = ...
local W, D, Snd = ns.Film, ns.ReplayDraw, ns.FilmSound
local floor, max = math.floor, math.max
local T

local function Mem() local ok, k = pcall(collectgarbage, "count") return ok and k or 0 end
function W.TestStart()
    T = { v = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"), t = time(), who = UnitName("player"), len = floor(W.S.len * 10) / 10,
        made = floor(W.player.made * 10) / 10, kinds = {}, late = {}, garbage = 0, n = 0, art = 0, mem0 = floor(Mem()) }
    T.mem = Mem()
end
function W.Test(s, dt, ms)
    if not T then return end
    local k = T.kinds[s.kind]
    if not k then k = { n = 0, ms = 0, worst = 0, slow = 0, dt = 0 } T.kinds[s.kind] = k end
    k.n, k.ms, k.dt = k.n + 1, k.ms + ms, k.dt + dt
    if ms > k.worst then k.worst, k.at = ms, floor(W.t * 100) / 100 end
    if dt > 0.034 then -- under 30 a second
        k.slow = k.slow + 1
        if #T.late < 40 then T.late[#T.late + 1] = ("%.2f %s %d ms, ours %.1f"):format(W.t, s.kind, dt * 1000, ms) end
    end
    local m = Mem()
    if m > T.mem then T.garbage = T.garbage + m - T.mem end
    T.mem, T.n = m, T.n + 1
    T.top = max(T.top or 0, m)
    if s.kind == "stage" or s.kind == "life" then -- is the raised land's art there by the time it's seen?
        for z in pairs(W.V.used) do
            local l = W.V.lands[z]
            if l and not l.checked then
                l.checked = true
                for _, t in ipairs(l.tiles) do if t.IsObjectLoaded and not t:IsObjectLoaded() then T.art = T.art + 1 end end
            end
        end
    end
end
function W.TestDone()
    if not T then return end
    local g = ns.gdb
    T.mem, T.top, T.garbage = nil, floor(T.top or 0), floor(T.garbage / max(1, T.n) * 10) / 10 -- KB a tick
    local worst, at, slow, sum = 0, 0, 0, 0
    for _, k in pairs(T.kinds) do
        if k.worst > worst then worst, at = k.worst, k.at end
        slow, sum = slow + k.slow, sum + k.ms
        k.ms, k.fps = floor(k.ms / k.n * 100) / 100, floor(k.n / max(0.001, k.dt))
        k.worst, k.dt = floor(k.worst * 100) / 100, nil
    end
    T.sound, T.reached = Snd.log, floor(W.t)
    T.music, T.volume = GetCVar and GetCVar("Sound_EnableMusic"), GetCVar and GetCVar("Sound_MusicVolume")
    g.filmTest = type(g.filmTest) == "table" and g.filmTest or {}
    table.insert(g.filmTest, 1, T)
    g.filmTest[4] = nil
    ns.Print(("film test: %.1f ms a tick, worst %.0f ms at %.0f s, %d late frames of %d, sounds %d played, %d refused. Written down; it's saved at your next /reload."):format(
        sum / max(1, T.n), worst, at, slow, T.n, Snd.log.played, Snd.log.refused))
    T = nil
end
