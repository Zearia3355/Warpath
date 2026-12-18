-- Warpath: Queue
-- Battleground queue times (3.11; Joe 2026-12-18: "can we track average
-- queue time for BGs? ... and just generally queue time stats"). Silent:
-- it draws nothing and says nothing; The Record's queue row and its
-- tooltip read what it keeps (BattleStats.Waits / QueueSum).
--
-- What the client tells an addon (Joe's probe log, 3.9.0 BgProbe "QUEUE"
-- lines): UPDATE_BATTLEFIELD_STATUS on every change; GetBattlefieldStatus(i)
-- per queue slot goes "queued" -> "confirm" (the call: Enter or Leave) ->
-- "active" (inside) -> "none". GetBattlefieldEstimatedWaitTime(i) is the
-- game's guess in milliseconds (16-19 minutes on Forever, where Joe's real
-- waits were 41-59). GetBattlefieldTimeWaited(i) is milliseconds in the
-- queue, but it reads 0 again once the call comes, so the wait is timed
-- here: joined = now - waited at the first sight of a queue (right after a
-- /reload too), answered = the first "confirm".
--
-- Saved, per character, in its battleground store (Battle.Store):
--   b.queue = the last Queue.KEEP waits, oldest first: { bg (Battle key),
--             at (joined), w (seconds until the call came, or until you
--             left), est (the game's guess when you joined, s), out ("in":
--             went in, "miss": the call came and went, "left": you left the
--             queue), g (group size, 1 alone) }
--   b.qlive = [slot] = the queue in progress { name, bg, at, est, g, pop }
--             so a /reload carries on; a queue gone at login (you logged
--             out, the server dropped it) is forgotten, never guessed.
-- Each finished wait also goes to BattleShare.QueueWait, which shares it
-- (war-log record version 4) when sharing is on.
local ADDON, ns = ...
local Secret = ns.Secret or function() return false end

local Queue = { KEEP = 300, SLOTS = 3, LONG = 4 * 3600 }
ns.Queue = Queue

local function Safe(fn, ...)
    if not fn then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok or Secret(a) then return nil end
    return a, b, c
end
local function Num(v) if type(v) == "number" and not Secret(v) then return v end end
local function Str(v) if type(v) == "string" and not Secret(v) and v ~= "" then return v end end
local function Now() return Num(GetServerTime and Safe(GetServerTime)) or time() end

-- A battleground's key from the queue's name (Battle.FIELDS); an unknown one
-- gets its initials, as the log's keys (two to four capitals).
function Queue.KeyOf(name)
    local B = ns.Battle
    for _, f in ipairs(B and B.FIELDS or {}) do
        if f.name == name or f.short == name then return f.key end
    end
    for _, f in ipairs(B and B.List and B.List() or {}) do
        if f.name == name and f.key then return f.key end
    end
    local k = ""
    for w in tostring(name or ""):gmatch("%a+") do k = k .. w:sub(1, 1):upper() end
    if #k < 2 then k = (k .. "XX"):sub(1, 2) end
    return k:sub(1, 4)
end

local function Group()
    local n = Num(Safe(GetNumGroupMembers))
    return (n and n > 1) and math.min(n, 40) or 1
end

local function Store()
    local B = ns.Battle
    local b = B and B.Store and B.Store()
    if not b then return nil end
    b.queue = type(b.queue) == "table" and b.queue or {}
    b.qlive = type(b.qlive) == "table" and b.qlive or {}
    return b
end

-- A finished wait: kept (newest Queue.KEEP) and handed to sharing.
local function Close(b, slot, out, now)
    local q = b.qlive[slot]
    b.qlive[slot] = nil
    if not q then return end
    local w = (q.pop or now) - q.at
    if w < 0 or w > Queue.LONG then return end
    local e = { bg = q.bg, at = q.at, w = w, est = q.est, out = out, g = q.g }
    b.queue[#b.queue + 1] = e
    while #b.queue > Queue.KEEP do table.remove(b.queue, 1) end
    if ns.BattleShare and ns.BattleShare.QueueWait then pcall(ns.BattleShare.QueueWait, e) end
    return e
end
Queue.Close = Close

-- Every slot read again (UPDATE_BATTLEFIELD_STATUS, entering the world).
-- login: a queue saved in progress that the game no longer shows is forgotten.
function Queue.Scan(login)
    local b = Store()
    if not b then return end
    local now = Now()
    local max = Num(Safe(GetMaxBattlefieldID)) or Queue.SLOTS
    for i = 1, math.min(max, 5) do
        local status, name = Safe(GetBattlefieldStatus, i)
        status, name = Str(status), Str(name)
        local q = b.qlive[i]
        -- another battleground in this slot: the old queue ended unseen
        if q and name and q.name ~= name and (status == "queued" or status == "confirm") then
            Close(b, i, q.pop and "miss" or "left", now)
            q = nil
        end
        if status == "queued" then
            if not q then
                local waited = Num(Safe(GetBattlefieldTimeWaited, i)) or 0
                q = { name = name, bg = Queue.KeyOf(name), at = now - math.floor(waited / 1000), g = Group() }
                b.qlive[i] = q
            end
            if not q.est then
                local est = Num(Safe(GetBattlefieldEstimatedWaitTime, i))
                if est and est > 0 then q.est = math.floor(est / 1000 + 0.5) end
            end
        elseif status == "confirm" then
            if q and not q.pop then q.pop = now end
        elseif status == "active" then
            if q then Close(b, i, "in", now) end
        elseif q then
            -- "none" (or an error): the queue is over
            if login and not q.pop then b.qlive[i] = nil
            else Close(b, i, q.pop and "miss" or "left", now) end
        end
    end
    -- slots past the client's count
    for i in pairs(b.qlive) do
        if type(i) ~= "number" or i > math.min(max, 5) then b.qlive[i] = nil end
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "UPDATE_BATTLEFIELD_STATUS", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, isLogin, isReload)
    if not ns.db then return end
    local ok, err = pcall(Queue.Scan, event == "PLAYER_ENTERING_WORLD" and isLogin == true and not isReload)
    if not ok and not Queue.warned then
        Queue.warned = true
        if ns.Print then ns.Print("queue timing hit a snag (" .. tostring(err) .. ")") end
    end
end)
