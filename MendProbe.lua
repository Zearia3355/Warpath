-- Warpath: MendProbe (3.11 life recorder; its own probe build only, after
-- 3.10.0 ships). Two questions before Life.lua records them (Joe approved the
-- hooks 2026-12-18 21:14Z; chronicle-400/tracking-audit.md, hook 7):
--   8. Resurrect offers: does RESURRECT_REQUEST fire on this client, and is
--      the caster's name readable (not hidden)?
--   9. Repair spend: at a repairing vendor, can GetRepairAllCost and
--      GetMoney be read, and does the money drop match the cost drop when
--      you repair (all at once, or one item)? No hook on any Blizzard
--      function: only reads and events.
-- Rules (as LifeProbe): every read under pcall; a hidden value is written as
-- SEC. One saved key, WarpathGlobal.mendProbe. It sends nothing, prints
-- nothing unasked, never registers the combat log. Own command /wpmend.
-- Two lines to take out (this file and its .toc line).
local ADDON, ns = ...
local Secret = ns.Secret or function(v) return issecretvalue and issecretvalue(v) end

local P = {}
ns.MendProbe = P
local MAX_LINES = 400

local function D(v)
    if Secret(v) then return "SEC" end
    if type(v) == "string" then return '"' .. v:gsub("|", "||"):sub(1, 80) .. '"' end
    return tostring(v)
end
local function Get(fn, ...)
    if type(fn) ~= "function" then return nil, "missing" end
    local ok, v = pcall(fn, ...)
    if not ok then return nil, "ERR" end
    if Secret(v) then return nil, "SEC" end
    return v, D(v)
end

local function Store()
    if type(WarpathGlobal) ~= "table" then return nil end
    local s = type(WarpathGlobal.mendProbe) == "table" and WarpathGlobal.mendProbe or { log = {}, n = {} }
    WarpathGlobal.mendProbe = s
    s.log, s.n = type(s.log) == "table" and s.log or {}, type(s.n) == "table" and s.n or {}
    return s
end
local function Line(fmt, ...)
    local s = Store()
    if not s then return end
    s.log[#s.log + 1] = date("%m-%d %H:%M:%S ") .. fmt:format(...)
    while #s.log > MAX_LINES do table.remove(s.log, 1) end
end
local function Count(k)
    local s = Store()
    if s then s.n[k] = (s.n[k] or 0) + 1 end
end

local shop -- the open vendor: { cost, money }
local function Look(why)
    local cost, cd = Get(GetRepairAllCost)
    local money, md = Get(GetMoney)
    local can, cand = Get(CanMerchantRepair)
    Line("Q9 %s canRepair=%s cost=%s money=%s", why, cand, cd, md)
    return cost, money
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, a)
    local ok, err = pcall(function()
        Count(event)
        if event == "RESURRECT_REQUEST" then
            local inZone = Get(IsInInstance)
            Line("Q8 RESURRECT_REQUEST name=%s instance=%s dead=%s", D(a), D(inZone), select(2, Get(UnitIsDeadOrGhost, "player")))
            if not Secret(a) and type(a) == "string" and a ~= "" then Count("Q8 name readable") end
        elseif event == "MERCHANT_SHOW" then
            local cost, money = Look("open")
            shop = { cost = cost, money = money }
        elseif event == "PLAYER_MONEY" and shop then
            local cost, money = Look("money changed")
            if type(cost) == "number" and type(money) == "number" and type(shop.cost) == "number" and type(shop.money) == "number" then
                local paid, mended = shop.money - money, shop.cost - cost
                Line("Q9 paid=%d cost dropped=%d match=%s", paid, mended, tostring(paid > 0 and paid == mended))
                if paid > 0 and paid == mended then Count("Q9 repair matched") end
            end
            shop.cost, shop.money = cost, money
        elseif event == "MERCHANT_CLOSED" then
            if shop then Look("closed") end
            shop = nil
        end
    end)
    if not ok then Line("PROBE ERROR in %s: %s", event, Secret(err) and "SEC" or tostring(err)) end
end)
for _, e in ipairs({ "RESURRECT_REQUEST", "MERCHANT_SHOW", "MERCHANT_CLOSED", "PLAYER_MONEY" }) do
    pcall(frame.RegisterEvent, frame, e)
end

-- /wpmend: the tallies and the last lines
SLASH_WARPATHMEND1 = "/wpmend"
SlashCmdList.WARPATHMEND = function()
    local s = Store()
    if not s then return end
    local parts = {}
    for k, n in pairs(s.n) do parts[#parts + 1] = k .. "=" .. n end
    table.sort(parts)
    print("Warpath mend probe: " .. table.concat(parts, ", "))
    for i = math.max(1, #s.log - 5), #s.log do print(s.log[i]) end
end
