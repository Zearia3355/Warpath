-- Warpath: HudInstance (3.10.3)
-- Dungeon Overlay (WarpathDungeonHUD) and Raid Overlay (WarpathRaidHUD).
-- Style guide 6b: dark tooltip face (0.05, 0.03, 0.02, 0.85), thin gold edge
-- (1, 0.82, 0, 0.9), Blizzard game fonts, grey (0.63) secondary text, warm
-- amber/gold highlights. Registers with HudBoxes.lua for Lock Layout, drag/snap,
-- independent width resize + Ctrl+wheel text scale, hover +/-/x chrome, Mug Pip,
-- configurable sections (FDJ-friendly), rich separated tooltips, interactive
-- collapsed strip, and click-to-toggle Loot Rolls (HudRolls.lua).
local ADDON, ns = ...

local HI = {}
ns.HudInstance = HI

local DG_W, DG_H, COL_H = 216, 110, 30
local DG_MIN_W, DG_MAX_W = 176, 340
local DG_MAX_H = 200
local RD_W, RD_H = 224, 124
local RD_MIN_W, RD_MAX_W = 196, 360
local RD_MAX_H = 220
local GOLD_EDGE = { 1.00, 0.82, 0.00, 0.90 }
local AMBER_EDGE = { 1.00, 0.78, 0.22, 1.00 }
local RED_EDGE = { 1.00, 0.18, 0.08, 1.00 }
local GREY = { 0.63, 0.63, 0.63 }

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local dgHUD, raidHUD, grudgePop, splitPop
local dismissedGrudges = {}
local lastBoss, lastRaidKey = nil, nil
local splitUntil = 0
local CLOSE = 120                -- this near your best time, the clock turns amber

local function Clock(s)
    s = math.max(0, math.floor((s or 0) + 0.5))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local sec = s % 60
    if h > 0 then return ("%dh %02dm"):format(h, m) end
    return ("%d:%02d"):format(m, sec)
end

local function Coins(copper, showCopper)
    copper = math.max(0, math.floor(copper or 0))
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then
        if showCopper and c > 0 then
            return ("|cffffd100%dg|r |cffc7c7cf%ds|r |cffeda55f%dc|r"):format(g, s, c)
        end
        return ("|cffffd100%dg|r |cffc7c7cf%ds|r"):format(g, s)
    end
    if s > 0 then
        if c > 0 then
            return ("|cffc7c7cf%ds|r |cffeda55f%dc|r"):format(s, c)
        end
        return ("|cffc7c7cf%ds|r"):format(s)
    end
    return ("|cffeda55f%dc|r"):format(c)
end

local function InstanceKind()
    if ns.Deeds and ns.Deeds.ActiveRunKind then
        return ns.Deeds.ActiveRunKind()
    end
    if not IsInInstance then return nil end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or inside ~= true then return nil end
    return kind
end

local function HasFDJ()
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "ForeverDungeonJournal")
        if ok and loaded then return true end
    elseif IsAddOnLoaded then
        local ok, loaded = pcall(IsAddOnLoaded, "ForeverDungeonJournal")
        if ok and loaded then return true end
    end
    return false
end

local function DgShow(key)
    local c = ns.cfg
    local t = c and type(c.dgShow) == "table" and c.dgShow or nil
    if t and t[key] ~= nil then return t[key] and true or false end
    return true
end

local function SetDgShow(key, on)
    local c = ns.cfg
    if not c then return end
    if type(c.dgShow) ~= "table" then c.dgShow = {} end
    c.dgShow[key] = on and true or false
    HI.Refresh()
end

local function DungeonMinH()
    local rows = (DgShow("stats") and 1 or 0) + ((DgShow("loot") or DgShow("rolls")) and 1 or 0)
    if rows == 0 then return 44 end
    if rows == 1 then return 66 end
    return 82
end

local function RaidShow(key)
    local c = ns.cfg
    local t = c and type(c.raidShow) == "table" and c.raidShow or nil
    if t and t[key] ~= nil then return t[key] and true or false end
    return true
end

local function SetRaidShow(key, on)
    local c = ns.cfg
    if not c then return end
    if type(c.raidShow) ~= "table" then c.raidShow = {} end
    c.raidShow[key] = on and true or false
    HI.Refresh()
end

local function RaidMinH()
    local rows = (RaidShow("pull") and 1 or 0) + (RaidShow("stats") and 1 or 0) + ((RaidShow("loot") or RaidShow("rolls")) and 1 or 0)
    if rows == 0 then return 44 end
    if rows == 1 then return 66 end
    if rows == 2 then return 82 end
    return 98
end

local function ShortBoss(name)
    if type(name) ~= "string" then return "Boss" end
    if #name <= 14 then return name end
    local first = name:match("^([^,%s]+)")
    if first and #first >= 4 then return first end
    return name:sub(1, 13) .. "."
end

local function SameBoss(a, b)
    if ns.DungeonLore and ns.DungeonLore.SameBoss then return ns.DungeonLore.SameBoss(a, b) end
    return a == b
end

local function ClassRGB(cls)
    if cls and ns.ClassColor then return ns.ClassColor(cls) end
    return 0.90, 0.86, 0.78
end

local function WireHover(f, child, onEnter, onLeft)
    child:EnableMouse(true)
    child:RegisterForDrag("LeftButton")
    child:SetScript("OnDragStart", function()
        if ns.Boxes and ns.Boxes.DragStart then ns.Boxes.DragStart(f) end
    end)
    child:SetScript("OnDragStop", function()
        if ns.Boxes and ns.Boxes.DragStop then ns.Boxes.DragStop(f) end
    end)
    child:SetScript("OnMouseWheel", function(_, d)
        if ns.Boxes and ns.Boxes.Wheel then ns.Boxes.Wheel(f, d) end
    end)
    child:SetScript("OnMouseUp", function(_, button)
        if f.dragging or (ns.Boxes and ns.Boxes.JustDropped and ns.Boxes.JustDropped(f)) then return end
        if button == "RightButton" then
            GameTooltip:Hide()
            if f.OpenMenu then f.OpenMenu(f) end
        elseif button == "LeftButton" then
            if onLeft then onLeft()
            elseif f.OpenChron then f.OpenChron() end
        end
    end)
    child:SetScript("OnEnter", function(self)
        if ns.Boxes and ns.Boxes.Hover then ns.Boxes.Hover(f) end
        if onEnter then onEnter(self) end
    end)
    child:SetScript("OnLeave", function()
        if ns.Boxes and ns.Boxes.Unhover then ns.Boxes.Unhover(f) end
        GameTooltip_Hide()
        if ns.HudRolls and ns.HudRolls.HideTip then ns.HudRolls.HideTip() end
    end)
end

---------------------------------------------------------------------------
-- Tooltips: Header (Party + Warpath Companions), Timer, Bosses, Loot, Rolls
---------------------------------------------------------------------------

local function AddPartyLines(live)
    if not (UnitExists and UnitName) then return end
    local mates = live and live.mates or {}
    local rows = {}
    local isRaid = IsInRaid and IsInRaid()
    local maxN = isRaid and 40 or 4
    local prefix = isRaid and "raid" or "party"
    local wpCount = 0
    for i = 1, maxN do
        local u = prefix .. i
        if UnitExists(u) and not (UnitIsUnit and UnitIsUnit(u, "player")) then
            local full = (ns.FullName and ns.FullName(u)) or UnitName(u)
            if type(full) == "string" and full ~= "" and not (ns.Secret and ns.Secret(full)) then
                local cls
                if UnitClass then _, cls = UnitClass(u) end
                local hasWP = ns.Mugs and ns.Mugs.HasWarpath and ns.Mugs.HasWarpath(full)
                if hasWP then wpCount = wpCount + 1 end
                local first = full:match("^%s*(%S+)") or full
                local m = mates[full] or mates[first]
                rows[#rows + 1] = { name = full, class = cls, wp = hasWP, runs = m and m.n or 0 }
            end
        end
    end
    if #rows == 0 then return end
    GameTooltip:AddLine(" ")
    if isRaid then
        GameTooltip:AddLine(("Raid group (%d) · %d with Warpath"):format(#rows + 1, wpCount), 1, 0.82, 0)
        local wpNames = {}
        for _, r in ipairs(rows) do if r.wp then wpNames[#wpNames + 1] = r.name end end
        if #wpNames > 0 then
            GameTooltip:AddLine(table.concat(wpNames, ", "), 0.82, 0.78, 0.70, true)
        end
    else
        GameTooltip:AddLine("Party", 1, 0.82, 0)
        for _, r in ipairs(rows) do
            local cr, cg, cb = ClassRGB(r.class)
            local right = {}
            if r.wp then right[#right + 1] = "|cffffd100Warpath|r" end
            if r.runs > 0 then right[#right + 1] = (r.runs == 1 and "1 past run" or (r.runs .. " past runs")) end
            GameTooltip:AddDoubleLine(r.name, #right > 0 and table.concat(right, " · ") or "First run together",
                cr, cg, cb, 0.63, 0.63, 0.63)
        end
    end
end

-- A farm's best time and average, of the same runs (Farm.Best).
function HI.FarmBest(B)
    if not B then return end
    GameTooltip:AddDoubleLine("Best farm run", Clock(B.best.secs), 0.82, 0.78, 0.70, 1, 0.82, 0)
    if B.n > 1 then GameTooltip:AddDoubleLine("Average farm run", Clock(B.avg), 0.82, 0.78, 0.70, 0.82, 0.78, 0.70) end
end

local function DungeonTimerTip(self)
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
    if not live then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Run clock", 1, 0.82, 0)
    if live.spiritRun then
        GameTooltip:AddDoubleLine("Status", "Spirit run (outside)", 0.82, 0.78, 0.70, 1, 0.78, 0.22)
    elseif live.farm then     -- (a farm's run counts from the door)
        GameTooltip:AddDoubleLine("Since you came in", Clock(live.elapsed or 0), 0.82, 0.78, 0.70, 1, 1, 1)
    elseif live.go then
        GameTooltip:AddDoubleLine("First fight to now", Clock(live.elapsed or 0), 0.82, 0.78, 0.70, 1, 1, 1)
    else
        GameTooltip:AddDoubleLine("Status", "Waiting for first fight", 0.82, 0.78, 0.70, 0.63, 0.63, 0.63)
    end
    if (live.doorElapsed or 0) > 0 and (live.spiritRun or not live.farm) then
        GameTooltip:AddDoubleLine("Door to now", Clock(live.doorElapsed), 0.82, 0.78, 0.70, 0.63, 0.63, 0.63)
    end
    -- the best and the average are of the same runs: full clears of the kind
    -- this one is. No average of fewer than two: it would only be the best again.
    if live.farm then      -- a farm's run: only its farms' own figures (Farm.lua)
        HI.FarmBest(ns.Farm.BestIn(live.id, live))
        GameTooltip:AddLine("A farm run: not counted for your best or average here.", 0.63, 0.63, 0.63, true)
    elseif live.best and live.best > 0 then
        GameTooltip:AddDoubleLine("Personal best", Clock(live.best), 0.82, 0.78, 0.70, 1, 0.82, 0)
        if live.cleared then
            local r, g, b = 0.63, 0.63, 0.63
            if live.cleared < live.best then r, g, b = 0.25, 1, 0.25 end
            GameTooltip:AddDoubleLine("This full clear", Clock(live.cleared), 0.82, 0.78, 0.70, r, g, b)
        elseif live.go then
            local left = live.best - (live.elapsed or 0)
            if left > 0 then
                local r, g, b = 0.25, 1, 0.25
                if left < CLOSE then r, g, b = 1, 0.78, 0.22 end
                GameTooltip:AddDoubleLine("Left to beat it", Clock(left), 0.82, 0.78, 0.70, r, g, b)
            else
                GameTooltip:AddDoubleLine("Past your best by", Clock(-left), 0.82, 0.78, 0.70, 0.63, 0.63, 0.63)
            end
        end
    elseif live.bestOld then
        GameTooltip:AddDoubleLine("Personal best", "about " .. Clock(live.bestOld), 0.82, 0.78, 0.70, 1, 0.82, 0)
    elseif live.aim or not live.kinds then
        -- (where the run to one boss is what's timed, it's that run you haven't done)
        local what = live.aim and live.aim:find(" run$") and live.aim or "full clear"
        GameTooltip:AddDoubleLine("Personal best", "No " .. what .. " yet", 0.82, 0.78, 0.70, 0.63, 0.63, 0.63)
    elseif #(live.bosses or {}) == 0 then
        -- run by wing: which one shows at the first boss
        GameTooltip:AddDoubleLine("Personal best", "Shown after the first boss", 0.82, 0.78, 0.70, 0.63, 0.63, 0.63)
    end
    if live.avgFull then
        GameTooltip:AddDoubleLine("Average, " .. live.aim, Clock(live.avgFull), 0.82, 0.78, 0.70, 0.82, 0.78, 0.70)
    end
    if live.go and (live.elapsed or 0) >= 60 and (live.kills or 0) > 0 then
        local mpm = (live.kills * 60) / live.elapsed
        GameTooltip:AddDoubleLine("Kill pace", ("%.1f mobs/min"):format(mpm), 0.82, 0.78, 0.70, 1, 1, 1)
    end
    if live.activePull then
        local pt = math.max(0, time() - (live.activePull.start or time()))
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Active fight: " .. (live.activePull.name or "Boss"), Clock(pt), 1, 0.78, 0.22, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function LookupBossMap(tbl, bname)
    if type(tbl) ~= "table" then return nil end
    if tbl[bname] ~= nil then return tbl[bname] end
    for k, v in pairs(tbl) do
        if SameBoss(k, bname) then return v end
    end
end

-- Farming, B counts the farm and its mouse-overs say this run's too.
local function BossRows()
    GameTooltip:AddDoubleLine("Bosses this farm", tostring(dgHUD.farmBosses), 0.82, 0.78, 0.70, 1, 0.82, 0)
    GameTooltip:AddDoubleLine("Bosses this run", tostring(dgHUD.bosses or 0), 0.82, 0.78, 0.70, 1, 1, 1)
end

local function DungeonBossTip(self)
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
    if not live then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local wingBosses, wingLabel = nil, nil
    if ns.DungeonLore and ns.DungeonLore.ActiveWing then
        wingBosses, wingLabel = ns.DungeonLore.ActiveWing(live.id, live.name, live.bosses)
    end
    local head = (live.name or "Dungeon") .. (wingLabel and (" · " .. wingLabel) or " bosses")
    if dgHUD.farmBosses then
        GameTooltip:AddLine(head, 1, 0.82, 0)
        BossRows()
    else
        GameTooltip:AddDoubleLine(head, tostring(dgHUD.bosses or 0), 1, 0.82, 0, 1, 1, 1)
    end

    local killed = {}
    for _, b in ipairs(live.bosses or {}) do
        if b.name then killed[#killed + 1] = b end
    end
    local function FindKill(bname)
        for _, b in ipairs(killed) do if SameBoss(b.name, bname) then return b end end
    end

    local shown = {}
    local PB = live.farm and "farm best" or "PB"      -- (what live.bfast is, on a farm's run)
    local function AddBossRow(bname, isExtra)
        shown[#shown + 1] = bname
        local k = FindKill(bname)
        local best = LookupBossMap(live.bfast, bname)
        local runWipes = LookupBossMap(live.wiped, bname) or 0
        local careerN = LookupBossMap(live.careerBosses, bname) or 0
        if k then
            local parts = {}
            if k.dur and k.dur > 0 then
                local dstr = Clock(k.dur)
                if best and best > 0 then
                    if k.dur < best then
                        dstr = dstr .. " |cff40ff40(-" .. Clock(best - k.dur) .. " " .. PB .. "!)|r"
                    elseif k.dur == best then
                        dstr = dstr .. " |cffffd100(" .. PB .. ")|r"
                    else
                        dstr = dstr .. " |cffa1a1a1(+" .. Clock(k.dur - best) .. ")|r"
                    end
                end
                parts[#parts + 1] = dstr
            else
                parts[#parts + 1] = "Down"
            end
            if runWipes > 0 then
                parts[#parts + 1] = "|cffff4030" .. runWipes .. (runWipes == 1 and " wipe|r" or " wipes|r")
            end
            GameTooltip:AddDoubleLine("|cff40ff40" .. bname .. "|r", table.concat(parts, " · "), 1, 1, 1, 0.82, 0.78, 0.70)
        else
            local left = isExtra and (bname .. " (opt)") or bname
            local right = ""
            if runWipes > 0 then
                right = "|cffff4030" .. runWipes .. (runWipes == 1 and " wipe|r" or " wipes|r")
            elseif best and best > 0 then
                right = "best " .. Clock(best)
            elseif careerN > 0 then
                right = careerN == 1 and "1 kill" or (careerN .. " kills")
            end
            if right ~= "" then
                GameTooltip:AddDoubleLine(left, right, 0.63, 0.63, 0.63, 0.55, 0.55, 0.55)
            else
                GameTooltip:AddLine(left, unpack(GREY))
            end
        end
    end

    if wingBosses then
        for _, bname in ipairs(wingBosses) do AddBossRow(bname, false) end
    elseif live.wings and live.wingNames then
        for wi, wlist in ipairs(live.wings) do
            if wi > 1 then GameTooltip:AddLine(" ") end
            GameTooltip:AddLine(live.wingNames[wi] or ("Wing " .. wi), 0.85, 0.75, 0.45)
            for _, bname in ipairs(wlist) do AddBossRow(bname, false) end
        end
    else
        for _, bname in ipairs(live.bossList or {}) do AddBossRow(bname, false) end
    end

    -- Any killed bosses not yet listed (optional/rare/custom)
    for _, b in ipairs(killed) do
        local already = false
        for _, sn in ipairs(shown) do if SameBoss(sn, b.name) then already = true break end end
        if not already then AddBossRow(b.name, true) end
    end
    if #shown == 0 then
        GameTooltip:AddLine("No bosses downed yet.", unpack(GREY))
    end
    if dgHUD.farmBosses then GameTooltip:AddLine("Wipes, deaths and mobs: this run", unpack(GREY)) end

    -- Live Dungeon Feats progress
    if ns.DungeonLore and ns.DungeonLore.FeatProgress then
        local feats = ns.DungeonLore.FeatProgress(live.id, live.name, live)
        if #feats > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Run feats", 1, 0.82, 0)
            for _, f in ipairs(feats) do
                local r, g, b = 0.82, 0.78, 0.70
                if f.state == "done" then r, g, b = 0.25, 1.00, 0.25
                elseif f.state == "timed" then r, g, b = 1.00, 0.78, 0.22
                elseif f.state == "failed" then r, g, b = 0.55, 0.55, 0.55 end
                GameTooltip:AddDoubleLine(f.name, f.text or "", f.state == "failed" and 0.55 or 0.92,
                    f.state == "failed" and 0.55 or 0.88, f.state == "failed" and 0.55 or 0.80, r, g, b)
            end
        end
    end
    GameTooltip:Show()
end

local function AddLootBreakdown(live)
    local coin, goods, mkt = live.coin or 0, live.goods or 0, live.market
    GameTooltip:AddDoubleLine("Coin looted", Coins(coin, true), 0.82, 0.78, 0.70, 1, 1, 1)
    GameTooltip:AddDoubleLine("Items (vendor)", Coins(goods, true), 0.82, 0.78, 0.70, 1, 1, 1)
    if mkt and mkt > goods then
        GameTooltip:AddDoubleLine("Items (AH est.)", Coins(mkt, true), 0.82, 0.78, 0.70, 1, 0.82, 0)
    end
    GameTooltip:AddDoubleLine("Total (vendor)", Coins(coin + goods, true), 0.90, 0.86, 0.78, 1, 0.82, 0)
    if mkt and mkt > goods then
        GameTooltip:AddDoubleLine("Total (with AH)", Coins(coin + mkt, true), 0.90, 0.86, 0.78, 1, 0.82, 0)
    end
    local won = {}
    for _, d in ipairs(live.drops or {}) do if d.me then won[#won + 1] = d end end
    if #won > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Won this run", 1, 0.82, 0)
        for i = #won, math.max(1, #won - 5), -1 do
            local d = won[i]
            local valStr = "|cffa1a1a1-|r"
            if d.item and ns.Deeds and ns.Deeds.ItemValue then
                local vend, ah = ns.Deeds.ItemValue(d.item)
                if ah and ah > (vend or 0) then
                    valStr = Coins(ah, true) .. " |cffa1a1a1(AH)|r"
                elseif vend and vend > 0 then
                    valStr = Coins(vend, true)
                end
            end
            GameTooltip:AddDoubleLine(d.item or "Item", valStr, 1, 1, 1, 1, 1, 1)
        end
    end
end

local function ShowRollsHover(self, titleOverride)
    local HR = ns.HudRolls
    if not HR then return end
    if HR.ActiveCount and HR.ActiveCount() > 0 and HR.ShowActiveTip then
        HR.ShowActiveTip(self)
    elseif HR.ShowSummaryTip then
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        HR.ShowSummaryTip(self, live, titleOverride)
    end
end

---------------------------------------------------------------------------
-- Menus & Base Overlay Construction
---------------------------------------------------------------------------

local function RollMenuSub(kind)
    local function Mode()
        local c = ns.cfg
        if not c then return "auto" end
        if kind == "party" then return c.dgRolls or "on" end
        if kind == "raid" then return c.raidRolls or "on" end
        return c.worldRolls or "auto"
    end
    return {
        { text = (ns.HudRolls and ns.HudRolls.IsShown and ns.HudRolls.IsShown()) and "Hide Who Rolled What now" or "Show Who Rolled What now",
            func = function() if ns.HudRolls and ns.HudRolls.Toggle then ns.HudRolls.Toggle() end end },
        { sep = true },
        { text = "Auto-show on rolls", checked = function() return Mode() == "auto" end,
            func = function() if ns.HudRolls then ns.HudRolls.SetMode(kind, "auto") end end },
        { text = "Always show", checked = function() return Mode() == "on" end,
            func = function() if ns.HudRolls then ns.HudRolls.SetMode(kind, "on") end end },
        { text = "Off (manual only)", checked = function() return Mode() == "off" end,
            func = function() if ns.HudRolls then ns.HudRolls.SetMode(kind, "off") end end },
    }
end

local function DungeonExtraMenu()
    return {
        ns.Farm.MenuItem(),
        { text = "Who Rolled What panel", sub = RollMenuSub("party") },
        { text = "Point out rares", checked = function() return ns.HudRares and ns.HudRares.On() end,
            func = function() if ns.HudRares then ns.HudRares.Set(not ns.HudRares.On()) end end },
        { text = "Sections", sub = {
            { text = "Wipes / Deaths / Mobs", checked = function() return DgShow("stats") end,
                func = function() SetDgShow("stats", not DgShow("stats")) end },
            { text = "Loot value", checked = function() return DgShow("loot") end,
                func = function() SetDgShow("loot", not DgShow("loot")) end },
            { text = "Rolls summary", checked = function() return DgShow("rolls") end,
                func = function() SetDgShow("rolls", not DgShow("rolls")) end },
            { text = "Boss-kill split pop-up", checked = function() return DgShow("splits") end,
                func = function() SetDgShow("splits", not DgShow("splits")) end },
            { sep = true },
            { text = "FDJ Companion preset (hide Loot value)", func = function()
                SetDgShow("loot", false)
                SetDgShow("stats", true)
                SetDgShow("rolls", true)
            end },
            { text = "Show all sections", func = function()
                SetDgShow("stats", true)
                SetDgShow("loot", true)
                SetDgShow("rolls", true)
                SetDgShow("splits", true)
            end },
        } },
    }
end

local function RaidExtraMenu()
    return {
        { text = "Who Rolled What panel", sub = RollMenuSub("raid") },
        { text = "Sections", sub = {
            { text = "Boss pull tracker", checked = function() return RaidShow("pull") end,
                func = function() SetRaidShow("pull", not RaidShow("pull")) end },
            { text = "Wipes / Deaths", checked = function() return RaidShow("stats") end,
                func = function() SetRaidShow("stats", not RaidShow("stats")) end },
            { text = "Loot value", checked = function() return RaidShow("loot") end,
                func = function() SetRaidShow("loot", not RaidShow("loot")) end },
            { text = "Rolls summary", checked = function() return RaidShow("rolls") end,
                func = function() SetRaidShow("rolls", not RaidShow("rolls")) end },
            { text = "Boss-kill split pop-up", checked = function() return RaidShow("splits") end,
                func = function() SetRaidShow("splits", not RaidShow("splits")) end },
            { sep = true },
            { text = "Show all sections", func = function()
                SetRaidShow("pull", true)
                SetRaidShow("stats", true)
                SetRaidShow("loot", true)
                SetRaidShow("rolls", true)
                SetRaidShow("splits", true)
            end },
        } },
    }
end

local function ApplyOverlayWidth(f, w, isRaid)
    local minW = isRaid and RD_MIN_W or DG_MIN_W
    local maxW = isRaid and RD_MAX_W or DG_MAX_W
    w = math.floor(math.max(minW, math.min(maxW, w or f.baseW or DG_W)) + 0.5)
    f.curW = w
    f:SetWidth(w)
    if f.row1 then f.row1:SetWidth(isRaid and (w - 24) or math.max(80, w - 76)) end
    if f.row1Btn then f.row1Btn:SetWidth(isRaid and (w - 20) or math.max(76, w - 72)) end
    if f.rule then f.rule:SetWidth(math.max(40, w - 24)) end
    if f.row2 then f.row2:SetWidth(math.max(60, w - 24)) end
    if f.row2Btn then f.row2Btn:SetWidth(math.max(60, w - 20)) end
    if f.row2bBtn then f.row2bBtn:SetWidth(math.max(60, w - 20)) end
    if f.row3 then f.row3:SetWidth(math.max(60, w - 24)) end
    if f.row3RText then f.row3RText:SetWidth(math.max(60, math.floor((w - 24) * 0.55))) end
    local half = math.floor((w - 20) * 0.45)
    if f.row3Left then f.row3Left:SetWidth(half) end
    if f.row3Right then f.row3Right:SetWidth((w - 20) - half) end
end

local function BaseOverlay(name, w, h, ctx, label, chronLabel)
    local isRaid = ctx == "raid"
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f.baseW, f.curW = w, w
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -180)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    f:SetBackdropBorderColor(unpack(GOLD_EDGE))
    f.DefaultBorder = function(self) self:SetBackdropBorderColor(unpack(GOLD_EDGE)) end
    f.ResetDims = function(self)
        self.curH = nil
        ApplyOverlayWidth(self, self.baseW, isRaid)
        HI.Refresh()
    end

    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetTextColor(1, 0.82, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)

    -- Collapsed strip: dedicated hoverable clock, boss & active-roll widgets,
    -- anchored left of the +/x chrome slot so they never vanish on hover.
    f.compact = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.compact:SetPoint("RIGHT", -42, 0)
    f.compact:SetJustifyH("RIGHT")
    f.compact:SetWordWrap(false)
    f.compact:Hide()

    f.compactBossBtn = CreateFrame("Button", nil, f)
    f.compactBossBtn:SetPoint("RIGHT", -40, 0)
    f.compactBossBtn:SetSize(38, 22)
    f.compactBossText = f.compactBossBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.compactBossText:SetPoint("RIGHT")
    f.compactBossText:SetJustifyH("RIGHT")
    f.compactBossBtn:Hide()

    f.compactDot = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.compactDot:SetPoint("RIGHT", f.compactBossBtn, "LEFT", -2, 0)
    f.compactDot:SetText("·")
    f.compactDot:SetTextColor(unpack(GREY))
    f.compactDot:Hide()

    f.compactClockBtn = CreateFrame("Button", nil, f)
    f.compactClockBtn:SetPoint("RIGHT", f.compactDot, "LEFT", -2, 0)
    f.compactClockBtn:SetSize(38, 22)
    f.compactClockText = f.compactClockBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.compactClockText:SetPoint("RIGHT")
    f.compactClockText:SetJustifyH("RIGHT")
    f.compactClockBtn:Hide()

    f.compactRollBtn = CreateFrame("Button", nil, f)
    f.compactRollBtn:SetPoint("RIGHT", f.compactClockBtn, "LEFT", -6, 0)
    f.compactRollBtn:SetSize(24, 18)
    f.compactRollIcon = f.compactRollBtn:CreateTexture(nil, "ARTWORK")
    f.compactRollIcon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Dice-Up")
    f.compactRollIcon:SetSize(12, 12)
    f.compactRollIcon:SetPoint("LEFT", 0, 0)
    f.compactRollText = f.compactRollBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.compactRollText:SetPoint("LEFT", f.compactRollIcon, "RIGHT", 2, 0)
    f.compactRollText:SetTextColor(1.00, 0.78, 0.22)
    f.compactRollBtn:Hide()

    f.row1 = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.row1:SetPoint("TOPLEFT", 12, -28)
    f.row1:SetWidth(isRaid and (w - 24) or (w - 76))
    f.row1:SetJustifyH("LEFT")
    f.row1:SetWordWrap(false)

    f.bossBtn = CreateFrame("Button", nil, f)
    f.bossBtn:SetPoint("TOPRIGHT", -10, -26)
    f.bossBtn:SetSize(60, 16)
    f.bossText = f.bossBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.bossText:SetPoint("RIGHT")
    f.bossText:SetJustifyH("RIGHT")
    if isRaid then f.bossBtn:Hide() end

    f.wing = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")   -- the wing a dungeon's run is in, on a wide box

    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetColorTexture(1, 0.82, 0, 0.28)
    f.rule:SetPoint("TOPLEFT", 12, -45)
    f.rule:SetSize(w - 24, 1)
    if ns.Boxes and ns.Boxes.CrispLine then ns.Boxes.CrispLine(f.rule) end

    f.row2 = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.row2:SetPoint("TOPLEFT", 12, -52)
    f.row2:SetWidth(w - 24)
    f.row2:SetJustifyH("LEFT")
    f.row2:SetWordWrap(false)

    f.row3 = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.row3:SetPoint("TOPLEFT", 12, isRaid and -86 or -69)
    f.row3:SetWidth(w - 24)
    f.row3:SetJustifyH("LEFT")
    f.row3:SetWordWrap(false)

    f.row3RText = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.row3RText:SetPoint("TOPRIGHT", -14, isRaid and -86 or -69)
    f.row3RText:SetJustifyH("RIGHT")
    f.row3RText:SetWordWrap(false)
    f.row3RText:Hide()

    local function OpenChron()
        if ns.Chronicle then ns.Chronicle.Open(false, "dungeons") end
    end
    local function HideThis()
        if ns.cfg then
            if ctx == "party" then ns.cfg.dgHud = false else ns.cfg.raidHud = false end
        end
        f:Hide()
        HI.Refresh()
    end
    local function OpenMenu(owner)
        if ns.Boxes and ns.Boxes.HUDMenu then
            ns.Boxes.HUDMenu(owner, {
                ctx = ctx, label = label, chronLabel = chronLabel,
                openChronicle = OpenChron,
                onCollapse = function() HI.Refresh() end,
                onHide = HideThis,
                extraItems = isRaid and RaidExtraMenu() or DungeonExtraMenu(),
            })
        end
    end
    f.OpenChron, f.OpenMenu = OpenChron, OpenMenu

    f:SetScript("OnMouseUp", function(self, button)
        if self.dragging or (ns.Boxes and ns.Boxes.JustDropped and ns.Boxes.JustDropped(self)) then return end
        if button == "RightButton" then
            GameTooltip:Hide()
            OpenMenu(self)
        elseif button == "LeftButton" then
            OpenChron()
        end
    end)
    f:SetScript("OnEnter", function(self)
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.title:GetText() or label, 1, 0.82, 0)
        GameTooltip:AddLine("Left-click: open Chronicle · Right-click: menu", 1, 1, 1)
        AddPartyLines(live)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)

    f.row1Btn = CreateFrame("Frame", nil, f)
    f.row1Btn:SetPoint("TOPLEFT", 10, -26)
    f.row1Btn:SetSize(isRaid and (w - 20) or (w - 72), 16)

    f.row2Btn = CreateFrame("Frame", nil, f)
    f.row2Btn:SetPoint("TOPLEFT", 10, -50)
    f.row2Btn:SetSize(w - 20, 16)

    if isRaid then
        f.row2bBtn = CreateFrame("Frame", nil, f)
        f.row2bBtn:SetPoint("TOPLEFT", 10, -67)
        f.row2bBtn:SetSize(w - 20, 16)
    end

    f.row3Left = CreateFrame("Frame", nil, f)
    f.row3Left:SetPoint("TOPLEFT", 10, isRaid and -81 or -64)
    f.row3Left:SetSize(math.floor((w - 20) * 0.45), 22)

    f.row3Right = CreateFrame("Frame", nil, f)
    f.row3Right:SetPoint("TOPRIGHT", -10, isRaid and -81 or -64)
    f.row3Right:SetSize(math.ceil((w - 20) * 0.55), 22)

    if ns.Gesture and ns.Gesture.AttachPip then ns.Gesture.AttachPip(f, f.title, 6) end
    if ns.Boxes then
        ns.Boxes.Register(f, { solo = true })
        local sw, sh
        if ns.Boxes.Dims then sw, sh = ns.Boxes.Dims(f) end
        if sw then ApplyOverlayWidth(f, sw, isRaid) end
        if sh then f.curH = sh end
        if ns.Boxes.AttachChrome then
            ns.Boxes.AttachChrome(f, {
                ctx = ctx, label = label,
                resize = {
                    minW = isRaid and RD_MIN_W or DG_MIN_W,
                    maxW = isRaid and RD_MAX_W or DG_MAX_W,
                    minH = isRaid and RaidMinH or DungeonMinH,
                    maxH = isRaid and RD_MAX_H or DG_MAX_H,
                    onResize = function(nw, nh)
                        ApplyOverlayWidth(f, nw, isRaid)
                        if nh then f.curH = nh end
                        HI.Refresh()
                    end,
                },
                onCollapse = function() HI.Refresh() end,
                onHide = HideThis,
            })
        end
    end
    f:Hide()
    return f
end

local function CreateDungeonHUD()
    if dgHUD then return dgHUD end
    dgHUD = BaseOverlay("WarpathDungeonHUD", DG_W, DG_H, "party", "Dungeon Overlay", "Open Chronicle (this dungeon)")
    WireHover(dgHUD, dgHUD.bossBtn, DungeonBossTip)
    WireHover(dgHUD, dgHUD.row1Btn, DungeonTimerTip)
    WireHover(dgHUD, dgHUD.compactBossBtn, DungeonBossTip)
    WireHover(dgHUD, dgHUD.compactClockBtn, DungeonTimerTip)
    WireHover(dgHUD, dgHUD.compactRollBtn, function(self)
        ShowRollsHover(self)
    end, function()
        if ns.HudRolls and ns.HudRolls.Toggle then ns.HudRolls.Toggle() end
    end)
    WireHover(dgHUD, dgHUD.row2Btn, function(self)
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        if not live then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local farm = dgHUD.farmBosses
        if farm then BossRows() end
        for _, e in ipairs({ not farm and { "Bosses", dgHUD.bosses } or false, { "Wipes", live.wipes }, { "Deaths", live.deaths }, { "Mobs", live.kills } }) do
            if e then GameTooltip:AddDoubleLine(e[1] .. (farm and " this run" or ""), tostring(e[2] or 0), 0.82, 0.78, 0.70, 1, 1, 1) end
        end
        GameTooltip:Show()
    end)
    WireHover(dgHUD, dgHUD.row3Left, function(self)
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        if DgShow("loot") then
            if not live then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Loot value", 1, 0.82, 0)
            AddLootBreakdown(live)
            GameTooltip:Show()
        else
            ShowRollsHover(self)
        end
    end, function()
        if not DgShow("loot") and ns.HudRolls and ns.HudRolls.Toggle then
            ns.HudRolls.Toggle()
        elseif dgHUD.OpenChron then
            dgHUD.OpenChron()
        end
    end)
    WireHover(dgHUD, dgHUD.row3Right, function(self)
        ShowRollsHover(self)
    end, function()
        if ns.HudRolls and ns.HudRolls.Toggle then ns.HudRolls.Toggle() end
    end)
    return dgHUD
end

local function RaidBossTip(self)
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
    if not live then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine((live.name or "Raid") .. " tonight", 1, 0.82, 0)
    if live.spiritRun then
        GameTooltip:AddDoubleLine("Status", "Spirit run (outside)", 0.82, 0.78, 0.70, 1, 0.78, 0.22)
    end
    local killed = {}
    for _, b in ipairs(live.bosses or {}) do
        if b.name then killed[#killed + 1] = b end
    end
    local function FindKill(bname)
        for _, b in ipairs(killed) do if SameBoss(b.name, bname) then return b end end
    end
    local shown = {}
    local function AddRaidBossRow(bname)
        shown[#shown + 1] = bname
        local k = FindKill(bname)
        local best = LookupBossMap(live.bfast, bname)
        local pr = LookupBossMap(live.pulls, bname)
        local runWipes = LookupBossMap(live.wiped, bname) or 0
        local careerN = LookupBossMap(live.careerBosses, bname) or 0
        if k then
            local parts = {}
            if pr and pr.n and pr.n > 0 then
                parts[#parts + 1] = "pull #" .. pr.n
            end
            if k.dur and k.dur > 0 then
                local dstr = Clock(k.dur)
                if best and best > 0 then
                    if k.dur < best then
                        dstr = dstr .. " |cff40ff40(-" .. Clock(best - k.dur) .. " PB!)|r"
                    elseif k.dur == best then
                        dstr = dstr .. " |cffffd100(PB)|r"
                    else
                        dstr = dstr .. " |cffa1a1a1(+" .. Clock(k.dur - best) .. ")|r"
                    end
                end
                parts[#parts + 1] = dstr
            else
                parts[#parts + 1] = "Down"
            end
            if runWipes > 0 then
                parts[#parts + 1] = "|cffff4030" .. runWipes .. (runWipes == 1 and " wipe|r" or " wipes|r")
            end
            GameTooltip:AddDoubleLine("|cff40ff40" .. bname .. "|r", table.concat(parts, " · "), 1, 1, 1, 0.82, 0.78, 0.70)
        else
            local right = ""
            if runWipes > 0 then
                right = "|cffff4030" .. runWipes .. (runWipes == 1 and " wipe|r" or " wipes|r")
            elseif best and best > 0 then
                right = "best " .. Clock(best)
            elseif careerN > 0 then
                right = careerN == 1 and "1 kill" or (careerN .. " kills")
            end
            if right ~= "" then
                GameTooltip:AddDoubleLine(bname, right, 0.63, 0.63, 0.63, 0.55, 0.55, 0.55)
            else
                GameTooltip:AddLine(bname, unpack(GREY))
            end
        end
    end
    for _, bname in ipairs(live.bossList or {}) do AddRaidBossRow(bname) end
    for _, b in ipairs(killed) do
        local already = false
        for _, sn in ipairs(shown) do if SameBoss(sn, b.name) then already = true break end end
        if not already then AddRaidBossRow(b.name) end
    end
    for bname, n in pairs(live.wiped or {}) do
        if n > 0 then
            local already = false
            for _, sn in ipairs(shown) do if SameBoss(sn, bname) then already = true break end end
            if not already then AddRaidBossRow(bname) end
        end
    end
    if #shown == 0 then
        GameTooltip:AddLine("No bosses downed yet tonight.", unpack(GREY))
    end
    if live.go and (live.elapsed or 0) > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("First fight to now", Clock(live.elapsed), 0.82, 0.78, 0.70, 1, 1, 1)
    end
    if (live.doorElapsed or 0) > 0 then
        if not (live.go and (live.elapsed or 0) > 0) then GameTooltip:AddLine(" ") end
        GameTooltip:AddDoubleLine("Door to now", Clock(live.doorElapsed), 0.82, 0.78, 0.70, 0.63, 0.63, 0.63)
    end
    AddPartyLines(live)
    GameTooltip:Show()
end

local function RaidPullTip(self)
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
    if not live then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Pull history tonight", 1, 0.82, 0)
    if live.spiritRun then
        GameTooltip:AddDoubleLine("Status", "Spirit run (outside)", 0.82, 0.78, 0.70, 1, 0.78, 0.22)
    end
    local ap = live.activePull
    if ap then
        local pt = Clock(math.max(0, time() - (ap.start or time())))
        local best = LookupBossMap(live.bfast, ap.name)
        local right = ("Pull #%d · %s"):format(ap.n or 1, pt) .. (best and best > 0 and (" |cffa1a1a1(PB " .. Clock(best) .. ")|r") or "")
        GameTooltip:AddDoubleLine(ap.name or "Boss", right, 1, 0.82, 0, 1, 1, 1)
    end
    local log = live.pullLog or {}
    if #log > 0 then
        for i = #log, math.max(1, #log - 9), -1 do
            local p = log[i]
            local left = ("%s · Pull #%d"):format(p.name or "Boss", p.n or 1)
            local dstr = p.dur and p.dur > 0 and (" · " .. Clock(p.dur)) or ""
            local right = (p.kill and "|cff40ff40Kill|r" or p.reset and "|cffa1a1a1Reset|r" or "|cffff4030Wipe|r") .. dstr
            GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 0.63, 0.63, 0.63)
        end
    elseif next(live.pulls or {}) then
        for bname, pr in pairs(live.pulls) do
            local bstr = pr.best and pr.best > 0 and ("best " .. Clock(pr.best)) or (pr.cleared and "down" or "in progress")
            GameTooltip:AddDoubleLine(("%s · %d %s"):format(bname, pr.n or 1, (pr.n or 1) == 1 and "pull" or "pulls"), bstr, 1, 1, 1, 0.63, 0.63, 0.63)
        end
    elseif not ap then
        GameTooltip:AddLine("No boss pulls yet tonight.", unpack(GREY))
    end
    GameTooltip:Show()
end

local function RaidWipesTip(self)
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
    if not live then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Wipes & deaths tonight", 1, 0.82, 0)
    GameTooltip:AddDoubleLine("Total wipes", tostring(live.wipes or 0), 0.82, 0.78, 0.70,
        1, (live.wipes or 0) > 0 and 0.25 or 1, (live.wipes or 0) > 0 and 0.19 or 1)
    GameTooltip:AddDoubleLine("Your deaths", tostring(live.deaths or 0), 0.82, 0.78, 0.70, 1, 1, 1)
    if next(live.wiped or {}) then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Wipes by boss", 1, 0.82, 0)
        local rest = live.wipes or 0
        for bname, n in pairs(live.wiped) do
            GameTooltip:AddDoubleLine(bname, tostring(n), 1, 1, 1, 1, 0.35, 0.25)
            rest = rest - n
        end
        if rest > 0 then GameTooltip:AddDoubleLine("Between bosses", tostring(rest), 0.82, 0.78, 0.70, 1, 0.35, 0.25) end
    end
    GameTooltip:Show()
end

local function CreateRaidHUD()
    if raidHUD then return raidHUD end
    raidHUD = BaseOverlay("WarpathRaidHUD", RD_W, RD_H, "raid", "Raid Overlay", "Open Chronicle (Dungeons & Raids)")
    WireHover(raidHUD, raidHUD.row1Btn, RaidBossTip)
    WireHover(raidHUD, raidHUD.bossBtn, RaidBossTip)
    WireHover(raidHUD, raidHUD.row2Btn, RaidPullTip)
    WireHover(raidHUD, raidHUD.row2bBtn, RaidWipesTip)
    WireHover(raidHUD, raidHUD.compactBossBtn, RaidBossTip)
    WireHover(raidHUD, raidHUD.compactClockBtn, RaidPullTip)
    WireHover(raidHUD, raidHUD.compactRollBtn, function(self)
        ShowRollsHover(self, "Loot & rolls tonight")
    end, function()
        if ns.HudRolls and ns.HudRolls.Toggle then ns.HudRolls.Toggle() end
    end)
    WireHover(raidHUD, raidHUD.row3Left, function(self)
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        if RaidShow("loot") then
            if not live then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Loot value tonight", 1, 0.82, 0)
            AddLootBreakdown(live)
            GameTooltip:Show()
        else
            ShowRollsHover(self, "Loot & rolls tonight")
        end
    end, function()
        if not RaidShow("loot") and ns.HudRolls and ns.HudRolls.Toggle then
            ns.HudRolls.Toggle()
        elseif raidHUD.OpenChron then
            raidHUD.OpenChron()
        end
    end)
    WireHover(raidHUD, raidHUD.row3Right, function(self)
        ShowRollsHover(self, "Loot & rolls tonight")
    end, function()
        if ns.HudRolls and ns.HudRolls.Toggle then ns.HudRolls.Toggle() end
    end)
    return raidHUD
end

---------------------------------------------------------------------------
-- Pop-outs: Grudge in Party & Boss Split Toast
---------------------------------------------------------------------------

-- While one is up it keeps clear of whatever opens, moves or grows near it
-- (a roll window, a mug card): B.PlacePop, ten times a second.
local function PopTick(self, el)
    self.acc = (self.acc or 0) + el
    if self.acc < 0.1 then return end
    self.acc = 0
    if self.anchor and self.anchor:IsShown() then ns.Boxes.PlacePop(self, self.anchor) end
end
local function PlacePop(p, anchor)
    p.anchor = anchor
    ns.Boxes.PlacePop(p, anchor)
end

local function EnsureGrudgePop()
    if grudgePop then return grudgePop end
    local f = CreateFrame("Frame", "WarpathPartyGrudge", UIParent, "BackdropTemplate")
    f:SetSize(DG_W, 24)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.90)
    f:SetBackdropBorderColor(unpack(RED_EDGE))
    f.text = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.text:SetPoint("LEFT", 10, 0)
    f.text:SetWidth(DG_W - 34)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(false)
    f.x = CreateFrame("Button", nil, f)
    f.x:SetSize(14, 14)
    f.x:SetPoint("RIGHT", -6, 0)
    f.x.tx = f.x:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.x.tx:SetPoint("CENTER")
    f.x.tx:SetText("x")
    f.x.tx:SetTextColor(1, 0.35, 0.25)
    f.x:SetScript("OnClick", function()
        if f.who then dismissedGrudges[f.who] = true end
        f:Hide()
    end)
    f:SetScript("OnUpdate", PopTick)
    f:Hide()
    grudgePop = f
    return f
end

local function EnsureSplitPop()
    if splitPop then return splitPop end
    local f = CreateFrame("Frame", "WarpathBossSplit", UIParent, "BackdropTemplate")
    f:SetSize(DG_W, 26)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.90)
    f:SetBackdropBorderColor(unpack(GOLD_EDGE))
    f.text = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.text:SetPoint("LEFT", 10, 0)
    f.text:SetPoint("RIGHT", -10, 0)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(true)
    f:SetScript("OnUpdate", PopTick)
    f:Hide()
    splitPop = f
    return f
end

local function FindGroupGrudge(isRaid)
    if not (ns.Grudge and ns.Grudge.Get and UnitExists and UnitName) then return nil end
    local prefix = isRaid and "raid" or "party"
    local maxN = isRaid and 40 or 4
    for i = 1, maxN do
        local u = prefix .. i
        if UnitExists(u) and not (UnitIsUnit and UnitIsUnit(u, "player")) then
            local full = (ns.FullName and ns.FullName(u)) or UnitName(u)
            if type(full) == "string" and full ~= "" and not (ns.Secret and ns.Secret(full)) then
                if ns.Grudge.Get(full) and not dismissedGrudges[full] then
                    return full
                end
            end
        end
    end
end

local function SyncSplitPop(p, anchor)
    if not (p and anchor) then return end
    local w = anchor.curW or anchor:GetWidth() or DG_W
    local sc = (anchor.GetScale and anchor:GetScale()) or 1
    if p.SetScale then p:SetScale(sc) end
    p:SetWidth(w)
    p.text:SetWidth(math.max(80, w - 20))
    local th = (p.text.GetStringHeight and p.text:GetStringHeight()) or 12
    p:SetHeight(math.max(26, math.ceil(th) + 12))
    PlacePop(p, anchor)
end

local function UpdatePopouts(f, isRaid)
    local gname = FindGroupGrudge(isRaid)
    if gname then
        local gp = EnsureGrudgePop()
        gp.who = gname
        local w = f.curW or f:GetWidth() or (isRaid and RD_W or DG_W)
        if gp.SetScale and f.GetScale then gp:SetScale(f:GetScale() or 1) end
        gp:SetWidth(w)
        gp.text:SetWidth(math.max(80, w - 34))
        gp.text:SetText((ns.DisplayName and ns.DisplayName(gname) or gname) .. (isRaid and " is in your raid · grudge" or " is in your party · grudge"))
        PlacePop(gp, f)
        gp:Show()
    elseif grudgePop then
        grudgePop:Hide()
    end
    if splitPop and splitPop:IsShown() then
        if (GetTime and GetTime() or 0) >= splitUntil then
            splitPop:Hide()
        else
            SyncSplitPop(splitPop, f)
        end
    end
end

function HI.OnBossKill(name, dur, isBest)
    local kind = InstanceKind()
    if not name or (kind ~= "party" and kind ~= "raid") then return end
    local isRaid = kind == "raid"
    if ns.cfg and ((isRaid and ns.cfg.raidHud == false) or (not isRaid and ns.cfg.dgHud == false)) then return end
    if isRaid and not RaidShow("splits") then return end
    if not isRaid and not DgShow("splits") then return end
    local p = EnsureSplitPop()
    local dstr = dur and dur > 0 and Clock(dur) or "down"
    local extra = ""
    if isRaid then
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        local pr = live and LookupBossMap(live.pulls, name)
        local pnum = pr and pr.n and pr.n > 1 and ("pull #" .. pr.n) or nil
        if pnum and isBest then extra = " (" .. pnum .. ", new best!)"
        elseif pnum then extra = " (" .. pnum .. ")"
        elseif isBest then extra = " (new best!)" end
    elseif isBest then
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        extra = live and live.farm and " (new farm best!)" or " (new best!)"
    end
    p.text:SetText(("%s down · %s%s"):format(name, dstr, extra))
    local anchor = isRaid and (raidHUD and raidHUD:IsShown() and raidHUD) or (dgHUD and dgHUD:IsShown() and dgHUD)
    if anchor then SyncSplitPop(p, anchor) end
    splitUntil = (GetTime and GetTime() or 0) + 6
    p:Show()
end

---------------------------------------------------------------------------
-- Layout & Update Loops
---------------------------------------------------------------------------

local function FitHeaderTitle(f, collapsed)
    local w = f.curW or f:GetWidth() or f.baseW or RD_W
    local pip = ns.Gesture and ns.Gesture.pips and ns.Gesture.pips[f]
    local pipW = 0
    if pip and pip:IsShown() then
        pipW = 6 + (pip:GetWidth() or 28)
    end
    local rightW = 46
    if collapsed then
        local bw = (f.compactBossBtn and f.compactBossBtn:IsShown() and f.compactBossBtn:GetWidth()) or 0
        local cw = (f.compactClockBtn and f.compactClockBtn:IsShown() and f.compactClockBtn:GetWidth()) or 0
        local rw = (f.compactRollBtn and f.compactRollBtn:IsShown() and (f.compactRollBtn:GetWidth() + 6)) or 0
        local dw = (f.compactDot and f.compactDot:IsShown()) and 10 or 0
        rightW = 44 + bw + cw + rw + dw
    end
    local maxTitle = math.max(54, w - 12 - pipW - rightW)
    if f == dgHUD and ns.HudRares then
        if collapsed and ns.HudRares.Showing() then   -- the strip's figures make room too
            for _, b in ipairs({ f.compactBossBtn, f.compactDot, f.compactClockBtn, f.compactRollBtn }) do b:Hide() end
            maxTitle, pipW = w - 12 - 46, 0
        end
        if ns.HudRares.Title(f, maxTitle + pipW, pip) then return end
    end
    f.title:SetWidth(0)
    local tw = f.title.GetStringWidth and f.title:GetStringWidth() or 0
    if tw > maxTitle then f.title:SetWidth(maxTitle) end
end

local function SetCollapsedMetrics(f, clockText, bossText, activeRolls)
    f.compact:SetText((clockText and clockText ~= "" and bossText and bossText ~= "") and (clockText .. " · " .. bossText) or (clockText or bossText or ""))
    f.compact:Hide() -- interactive buttons render the same text so each segment has its own hover
    if bossText and bossText ~= "" then
        f.compactBossText:SetText(bossText)
        local bw = math.max(22, (f.compactBossText.GetStringWidth and f.compactBossText:GetStringWidth() or 26) + 4)
        f.compactBossBtn:SetWidth(bw)
        f.compactBossBtn:Show()
    else
        f.compactBossBtn:Hide()
    end
    if clockText and clockText ~= "" then
        f.compactClockText:SetText(clockText)
        local cw = math.max(26, (f.compactClockText.GetStringWidth and f.compactClockText:GetStringWidth() or 30) + 4)
        f.compactClockBtn:SetWidth(cw)
        f.compactClockBtn:ClearAllPoints()
        if f.compactBossBtn:IsShown() then
            f.compactDot:Show()
            f.compactClockBtn:SetPoint("RIGHT", f.compactDot, "LEFT", -2, 0)
        else
            f.compactDot:Hide()
            f.compactClockBtn:SetPoint("RIGHT", -40, 0)
        end
        f.compactClockBtn:Show()
    else
        f.compactDot:Hide()
        f.compactClockBtn:Hide()
    end
    if (activeRolls or 0) > 0 then
        f.compactRollText:SetText(tostring(activeRolls))
        local rw = 14 + math.max(8, (f.compactRollText.GetStringWidth and f.compactRollText:GetStringWidth()) or 8) + 2
        f.compactRollBtn:SetWidth(rw)
        f.compactRollBtn:ClearAllPoints()
        local leftAnchor = f.compactClockBtn:IsShown() and f.compactClockBtn or (f.compactBossBtn:IsShown() and f.compactBossBtn or nil)
        if leftAnchor then
            f.compactRollBtn:SetPoint("RIGHT", leftAnchor, "LEFT", -6, 0)
        else
            f.compactRollBtn:SetPoint("RIGHT", -40, 0)
        end
        f.compactRollBtn:Show()
    else
        f.compactRollBtn:Hide()
    end
end

local function HideCollapsedMetrics(f)
    if f.compact then f.compact:Hide() end
    if f.compactBossBtn then f.compactBossBtn:Hide() end
    if f.compactDot then f.compactDot:Hide() end
    if f.compactClockBtn then f.compactClockBtn:Hide() end
    if f.compactRollBtn then f.compactRollBtn:Hide() end
end

-- The overlay's edge, silver while HudRares.lua names a rare.
local function Edge(f, color)
    if ns.HudRares then return ns.HudRares.Edge(f, color) end
    f:SetBackdropBorderColor(unpack(color))
end

-- Farming's rows, on the dungeon overlay and the war table: the time on the
-- left, the gold on the right. This run (or the last one), the whole farm, the
-- gold an hour, the copies entered this hour.
local function FarmTip(self)
    local F = ns.Farm.Live()
    if not F then return end
    local function Two(l, r, gold) GameTooltip:AddDoubleLine(l, r, 0.82, 0.78, 0.70, 1, gold and 0.82 or 1, gold and 0 or 1) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Farming" .. (F.name and " " .. F.name or ""), 1, 0.82, 0)
    Two("Gold looted", Coins(F.gold, true), true)
    Two("An hour", Coins(F.hour, true), true)
    GameTooltip:AddLine("Coin, and items at vendor price. The time between runs counts.", 0.63, 0.63, 0.63, true)
    if F.id then
        local best = ns.Farm.BestHour(F.id)
        if best then Two("Best farm", Coins(best, true) .. " an hour") end
        GameTooltip:AddLine(" ")
        Two("Runs this hour", F.n .. " of " .. ns.Farm.LIMIT)
        if F.free then Two("1 more in", math.max(1, math.ceil(F.free / 60)) .. "m") end
        GameTooltip:AddLine("The game lets you into 5 new copies of a dungeon an hour.", 0.63, 0.63, 0.63, true)
    end
    GameTooltip:AddLine("Right-click the overlay, or /warpath farm, to stop.", 0.63, 0.63, 0.63, true)
    GameTooltip:Show()
end
local function RunTip(self)
    local v = self.run
    if not v then return FarmTip(self) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(v.here and "Loot value, this run" or "Loot value, last run", 1, 0.82, 0)
    AddLootBreakdown(v)
    local F = ns.Farm.Live()
    if F then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("The farm so far", Coins(F.gold, true), 0.90, 0.86, 0.78, 1, 0.82, 0)
    end
    GameTooltip:Show()
end
-- (inside, the clock's own hover: DungeonTimerTip)
local function LastTip(self)
    local v = self.run
    if not v then return FarmTip(self) end
    local F = ns.Farm.Live()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Last run", 1, 0.82, 0)
    GameTooltip:AddDoubleLine("From coming in to leaving", Clock(v.secs), 0.82, 0.78, 0.70, 1, 1, 1)
    HI.FarmBest(F and ns.Farm.BestIn(F.id))
    GameTooltip:Show()
end

-- The farm's bests, and which runs count for them.
local function BestTip(self)
    local B = self.best
    if not B then return end
    local function Two(l, r, gold) GameTooltip:AddDoubleLine(l, r, 0.82, 0.78, 0.70, 1, gold and 0.82 or 1, gold and 0 or 1) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Best farm runs here", 1, 0.82, 0)
    Two("Best time", Clock(B.best.secs), true)
    if B.n > 1 then
        Two(("Average of %d runs"):format(B.n), Clock(B.avg))
        Two("Slowest", Clock(B.slow.secs))
    end
    GameTooltip:AddLine("From coming in to leaving. " .. ns.Farm.Rule(B), 0.63, 0.63, 0.63, true)
    if B.rich then
        GameTooltip:AddLine(" ")
        Two("Most gold in a run", Coins(B.rich, true), true)
    end
    GameTooltip:Show()
end

-- The counters of a run (Joe, 2026-12-30: "I want the text/colors of it to be
-- more readable somehow"): B bosses, W wipes, D deaths, M mobs, spread evenly
-- over the row at y. A letter keeps close to its number and is quieter than it.
-- Bosses are gold, green once all are down; wipes and deaths red above none.
local LETTER = "|cffd1c7b2"
-- B goes up by one a boss, any boss: this run's, and farming the whole farm's
-- (Joe, 2026-12-30: "an overall boss counter incrementer", overall: "farm"),
-- which is never all down. The others count this run.
local function BossCount(live, all, farm)
    local n = farm and ns.Farm.Bosses() or #(live.bosses or {})
    return ("%sB|r %s%d|r"):format(LETTER, all and not farm and "|cff40ff40" or "|cffffd100", n), farm and n or nil
end
local function Counters(f, y, live, boss, mobs)
    local function Bad(l, n) return ("%s%s|r %s%d|r"):format(LETTER, l, n > 0 and "|cffff4030" or "|cffffffff", n) end
    local list = { boss, Bad("W", live.wipes or 0), Bad("D", live.deaths or 0), mobs and ("%sM|r |cffffffff%d|r"):format(LETTER, live.kills or 0) }
    f.count = f.count or {}
    local wide = 0
    for i, text in ipairs(list) do
        local c = f.count[i]
        if not c then
            c = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            c:SetWordWrap(false)
            f.count[i] = c
        end
        c:SetText(text)
        c:Show()
        wide = wide + (c:GetStringWidth() or 0)
    end
    local x, gap = 12, math.max(4, ((f.curW or f:GetWidth()) - 26 - wide) / (#list - 1))
    for i in ipairs(list) do
        local c = f.count[i]
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", x, y)
        x = x + (c:GetStringWidth() or 0) + gap
    end
    return (f.count[1]:GetStringWidth() or 0) + gap / 2   -- how far the bosses' hover goes
end
local function CountersHide(f) for _, c in ipairs(f.count or {}) do c:Hide() end end
-- The hovers: the bosses' own over B, the rest of the row's over the others.
local function CountersHover(f, y, w, rest)
    f.bossBtn:ClearAllPoints()
    f.bossBtn:SetPoint("TOPLEFT", 10, y + 2)
    f.bossBtn:SetWidth(w + 2)
    f.bossBtn:Show()
    f.bossText:Hide()
    rest:ClearAllPoints()
    rest:SetPoint("TOPLEFT", 12 + w, y + 2)
    rest:SetWidth(math.max(40, (f.curW or f:GetWidth()) - 22 - w))
    rest:Show()
end

local function FarmText(f, k, y)
    if not f[k] then
        f[k] = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        f[k]:SetWordWrap(false)
        f[k]:SetJustifyH(k:find("R") and "RIGHT" or "LEFT")
    end
    f[k]:ClearAllPoints()
    f[k]:SetPoint(k:find("R") and "TOPRIGHT" or "TOPLEFT", k:find("R") and -14 or 12, y)
    f[k]:Show()
end
local function FarmHover(f, k, Wire, Tip)
    if not f[k] then
        f[k] = CreateFrame("Frame", nil, f)
        if Wire then
            Wire(f[k])
            f[k]:HookScript("OnEnter", Tip)
            f[k]:HookScript("OnLeave", GameTooltip_Hide)
        else WireHover(f, f[k], Tip) end
    end
    f[k]:ClearAllPoints()
    f[k]:Show()
    return f[k]
end
local function Fit(f, a, b) return (a:GetStringWidth() or 0) + (b:GetStringWidth() or 0) <= (f:GetWidth() or 0) - 26 - 6 end

local RUN = { "farm0", "farm0R", "farm0Btn", "farm0BtnR" }
local FARM = { "farm1", "farm1R", "farm2", "farm2R", "farm3", "farm3R", "farmBtn", "farm4", "farm4R", "farm4Btn" }
local function HideAll(f, keys) for _, k in ipairs(keys) do if f[k] then f[k]:Hide() end end end
function HI.FarmHide(f)
    HideAll(f, RUN)
    HideAll(f, FARM)
    f.farmH = nil
end

-- One row: the first pair { left, right } that fits, or the last.
local function FarmRow(f, n, y, pairs)
    local l, r = "farm" .. n, "farm" .. n .. "R"
    FarmText(f, l, y)
    FarmText(f, r, y)
    for _, p in ipairs(pairs) do
        f[l]:SetText(p[1])
        f[r]:SetText(p[2])
        if Fit(f, f[l], f[r]) then break end
    end
end
local function Whole(c) return c >= 10000 and ("|cffffd100%dg|r"):format(math.floor(c / 10000)) or Coins(c) end

-- The run's row: v as Farm.LastRun gives it. gold: is it wanted? now: what else
-- the clock says (a pull, a feat against the clock), long and short; it goes
-- when there's no room.
function HI.FarmRun(f, y, Wire, v, gold, now)
    if not v then HideAll(f, RUN) return end
    local left = (v.here and "This run " or "Last run ") .. Clock(v.secs)
    local full, whole = gold and Coins(v.gold) or "", gold and Whole(v.gold) or ""
    local rows = {}
    if v.new then now = { "|cff40ff40new best|r" } end
    for _, more in ipairs(now or {}) do rows[#rows + 1] = { left .. "  " .. more, full } end
    rows[#rows + 1] = { left, full }
    rows[#rows + 1] = { left, whole }
    FarmRow(f, 0, y, rows)
    local w = (f:GetWidth() or 0) - 20
    local l = FarmHover(f, "farm0Btn", Wire, f == dgHUD and DungeonTimerTip or LastTip)
    l.run = v
    l:SetPoint("TOPLEFT", 10, y + 2)
    l:SetSize(gold and math.ceil(w / 2) or w, 16)
    if gold then
        local g = FarmHover(f, "farm0BtnR", Wire, RunTip)
        g.run = v
        g:SetPoint("TOPRIGHT", -10, y + 2)
        g:SetSize(math.floor(w / 2), 16)
    elseif f.farm0BtnR then f.farm0BtnR:Hide() end
end

-- The farm's three rows. The total loses its silver when it doesn't fit; when
-- there is room for one more run is in the tooltip then. Once a run counts for
-- the best time, a fourth with it and the most gold in one. Returns how many.
local function FarmTime(F) return "Farm " .. Clock(F.secs) end
function HI.FarmLines(f, y, step, Wire, F, gold, live)
    FarmRow(f, 1, y, { { FarmTime(F), gold and Coins(F.gold) or "" }, { FarmTime(F), gold and Whole(F.gold) or "" } })
    FarmRow(f, 2, y - step, { { "Gold an hour", "|cffffd100" .. ns.Farm.Gold(F.hour) .. "|r" } })
    local runs = F.id and ("Runs this hour %d of %d"):format(F.n, ns.Farm.LIMIT) or "|cffa1a1a1No dungeon entered yet|r"
    FarmRow(f, 3, y - 2 * step, { { runs, F.free and ("1 more in %dm"):format(math.max(1, math.ceil(F.free / 60))) or "" }, { runs, "" } })
    f.farm3R:SetTextColor(unpack(GREY))
    local b = FarmHover(f, "farmBtn", Wire, FarmTip)
    b:SetPoint("TOPLEFT", 10, y + 2)
    b:SetPoint("TOPRIGHT", -10, y + 2)
    b:SetHeight(3 * step)
    local B = ns.Farm.BestIn(F.id, live)
    if not B then HideAll(f, { "farm4", "farm4R", "farm4Btn" }) return 3 end
    local best, rich, rows = "Best time " .. Clock(B.best.secs), gold and B.rich, {}
    if rich then rows = { { best, "Best gold " .. Coins(rich) }, { best, "Best gold " .. Whole(rich) } } end
    rows[#rows + 1] = { best, "" }
    y = y - 3 * step
    FarmRow(f, 4, y, rows)
    local t = FarmHover(f, "farm4Btn", Wire, BestTip)
    t.best = B
    t:SetPoint("TOPLEFT", 10, y + 2)
    t:SetPoint("TOPRIGHT", -10, y + 2)
    t:SetHeight(step)
    return 4
end

-- While farming the rolls only have a line when somebody else could roll (and
-- when the tour shows them). Who Rolled What is in the right-click menu too.
function HI.FarmRolls(active)
    if (active or 0) > 0 or ns.Tour and ns.Tour.Active and ns.Tour.Active() then return true end
    local ok, grouped = pcall(function() return IsInGroup and IsInGroup() end)
    return ok and not (ns.Secret and ns.Secret(grouped)) and grouped and true or false
end

local function RollsText(live, active)
    local r = live.rolls
    if active > 0 then return ("|cff66ccffRolling (%d)|r"):format(active) end
    if r and (r.n or 0) > 0 then return ("Rolls %d/%d won"):format(r.won or 0, r.n or 0) end
    return "Rolls 0"
end

-- The boss count by itself, where the other counters are hidden.
local function BossAlone(f, text, point, x, y)
    f.bossText:SetText(text)
    f.bossText:ClearAllPoints()
    f.bossText:SetPoint(point == "TOPLEFT" and "LEFT" or "RIGHT", point == "TOPLEFT" and 2 or 0, 0)
    f.bossText:Show()
    f.bossBtn:ClearAllPoints()
    f.bossBtn:SetPoint(point, x, y)
    f.bossBtn:SetWidth(math.max(36, (f.bossText:GetStringWidth() or 36) + 8))
    f.bossBtn:Show()
end

-- The dungeon overlay while farming: the run where the clock was, then under
-- the rule the rolls (in a group), the farm's rows, and the wipes with the
-- bosses. at: { run, body, step } where they go. Returns how many are under the rule.
local function FarmDungeon(f, live, F, at, b, active)
    local gold = DgShow("loot")
    for _, w in ipairs({ f.row1, f.row1Btn, f.row3, f.row3Left }) do w:Hide() end
    local now, ap = {}, live.activePull
    if ap then
        local pt = Clock(math.max(0, time() - (ap.start or time())))
        now = { ("|cffffc738%s · %s|r"):format(ShortBoss(ap.name), pt), ("|cffffc738%s|r"):format(pt) }
    elseif live.go and ns.DungeonLore and ns.DungeonLore.FeatProgress then
        for _, ft in ipairs(ns.DungeonLore.FeatProgress(live.id, live.name, live)) do
            if ft.state == "timed" and ft.left and ft.left > 0 then now = { ("|cffffc738%s %s|r"):format(ft.name, ft.text) } break end
        end
    end
    f.wing:SetText("")
    HI.FarmRun(f, at.run, nil, { here = true, secs = live.elapsed or 0, gold = live.gold or 0, coin = live.coin, goods = live.goods,
        market = live.market, drops = live.drops }, gold, now)
    local y, n, w = at.body, 4, f.curW or DG_W
    local rolls = DgShow("rolls") and HI.FarmRolls(active)
    f.row3RText:SetShown(rolls)
    f.row3Right:SetShown(rolls)
    if rolls then
        f.row3RText:ClearAllPoints()
        f.row3RText:SetPoint("TOPLEFT", 12, y)
        f.row3RText:SetJustifyH("LEFT")
        f.row3RText:SetText(RollsText(live, active))
        f.row3Right:ClearAllPoints()
        f.row3Right:SetPoint("TOPLEFT", 10, y + 2)
        f.row3Right:SetSize(w - 20, 16)
        y, n = y - at.step, 5
    end
    local lines = HI.FarmLines(f, y, at.step, nil, F, gold, live)
    y, n = y - lines * at.step, n + lines - 3
    f.row2:Hide()
    if DgShow("stats") then
        CountersHover(f, y, Counters(f, y, live, b, true), f.row2Btn)
    else   -- the wipes are hidden: the bosses alone
        CountersHide(f)
        f.row2Btn:Hide()
        BossAlone(f, b, "TOPLEFT", 10, y + 2)
    end
    f.rule:Show()
    return n
end

local function UpdateDungeon()
    local f = CreateDungeonHUD()
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live() or { name = (GetInstanceInfo and select(2, pcall(GetInstanceInfo))) or "Dungeon", bosses = {}, wipes = 0, deaths = 0, kills = 0, gold = 0 }
    local collapsed = ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("party") or false
    if f.UpdateChromeGlyph then f:UpdateChromeGlyph() end
    local actRolls = ns.HudRolls and ns.HudRolls.ActiveCount and ns.HudRolls.ActiveCount() or 0

    f.title:SetText(live.name or "Dungeon")
    local wingBosses, wingLabel = nil, nil
    if ns.DungeonLore and ns.DungeonLore.ActiveWing then
        wingBosses, wingLabel = ns.DungeonLore.ActiveWing(live.id, live.name, live.bosses)
    end
    local nBoss, total
    if wingBosses then
        nBoss, total = 0, #wingBosses
        for _, wb in ipairs(wingBosses) do
            for _, kb in ipairs(live.bosses or {}) do
                if SameBoss(kb.name, wb) then nBoss = nBoss + 1 break end
            end
        end
    elseif live.bossList and #live.bossList > 0 then
        nBoss, total = 0, #live.bossList
        for _, lb in ipairs(live.bossList) do
            for _, kb in ipairs(live.bosses or {}) do
                if SameBoss(kb.name, lb) then nBoss = nBoss + 1 break end
            end
        end
    else
        nBoss = #(live.bosses or {})
        total = nil
    end
    local F = ns.Farm and ns.Farm.Live()
    local bossStr, farmBosses = BossCount(live, total and nBoss >= total, F)
    -- the mouse-overs': this run's, of those listed and any others
    local more = #(live.bosses or {}) - nBoss
    f.bosses = total and ("%d of %d"):format(nBoss, total) .. (more > 0 and (" + %d more"):format(more) or "") or nBoss
    f.farmBosses = farmBosses
    if (f.curW or DG_W) < 230 then
        wingLabel = nil
    end

    local clockStr, shortClock, briefStr
    if not live.go then
        clockStr = "|cffa1a1a1Ready|r"
        shortClock = "Ready"
    else
        local e = live.elapsed or math.max(0, time() - live.go)
        shortClock = Clock(e)
        local color = "|cffffffff"
        if live.best and live.best > 0 then
            local at = live.cleared or e   -- done: judged by the time it took
            if at <= live.best - CLOSE then color = "|cff40ff40"
            elseif at <= live.best then color = "|cffffc738"
            else color = "|cffa1a1a1" end
        end
        clockStr = color .. shortClock .. "|r"
        briefStr = clockStr
        local ap = live.activePull
        if ap then
            local pt = math.max(0, time() - (ap.start or time()))
            clockStr = clockStr .. ("  |cffffc738%s · %s|r"):format(ShortBoss(ap.name), Clock(pt))
            briefStr = briefStr .. ("  |cffffc738%s|r"):format(Clock(pt))
            Edge(f, AMBER_EDGE)
        else
            Edge(f, GOLD_EDGE)
            if live.best and live.best > 0 then
                clockStr = clockStr .. ("  |cffa1a1a1PB %s|r"):format(Clock(live.best))   -- its colour says ahead or behind
            elseif ns.DungeonLore and ns.DungeonLore.FeatProgress then
                for _, ft in ipairs(ns.DungeonLore.FeatProgress(live.id, live.name, live)) do
                    if ft.state == "timed" and ft.left and ft.left > 0 then
                        clockStr = clockStr .. ("  |cffffc738%s %s|r"):format(ft.name, ft.text)   -- named, or it's just another clock
                        break
                    end
                end
            end
        end
    end
    if not live.activePull then Edge(f, GOLD_EDGE) end

    f.title:ClearAllPoints()
    if collapsed then
        f:SetHeight(COL_H)
        f.title:SetPoint("LEFT", 12, 0)
        for _, w in ipairs({ f.row1, f.rule, f.row2, f.row3, f.row3RText, f.row1Btn, f.row2Btn, f.row3Left, f.row3Right, f.bossBtn }) do
            if w then w:Hide() end
        end
        HI.FarmHide(f)
        CountersHide(f)
        f.wing:SetText("")
        SetCollapsedMetrics(f, shortClock, bossStr, actRolls)
    else
        HideCollapsedMetrics(f)
        local showStats = DgShow("stats")
        local showLoot = DgShow("loot")
        local showRolls = DgShow("rolls")
        local showRow3 = showLoot or showRolls
        local hasBody = showStats or showRow3
        local bodyCount = (showStats and 1 or 0) + (showRow3 and 1 or 0)
        local baseH = hasBody and (52 + bodyCount * 17 + 6) or 50
        local defaultH = (bodyCount == 2) and DG_H or (bodyCount == 1 and 86 or 50)
        local minH = DungeonMinH()
        local targetH = f.curH and math.max(minH, math.min(DG_MAX_H, f.curH)) or defaultH
        local extra = targetH - baseH
        local titleY = math.min(-6, -10 - math.floor(extra * 0.12 + 0.5))
        local row1Y = -28 - math.floor(extra * 0.30 + 0.5)
        local ruleY = -45 - math.floor(extra * 0.48 + 0.5)
        local bodyY = -52 - math.floor(extra * 0.62 + 0.5)
        local bodyStep = math.max(15, 17 + math.floor(extra * 0.24 + 0.5))

        f.title:SetPoint("TOPLEFT", 12, titleY)
        f.rule:ClearAllPoints()
        f.rule:SetPoint("TOPLEFT", 12, ruleY)
        if F then
            local n = FarmDungeon(f, live, F, { run = row1Y, body = bodyY, step = bodyStep },
                bossStr, actRolls)
            f.farmH = (n - bodyCount) * bodyStep   -- (over the box's own height)
            targetH = targetH + f.farmH
        else
        f.row3RText:SetJustifyH("RIGHT")
        f.row1:ClearAllPoints()
        f.row1:SetPoint("TOPLEFT", 12, row1Y)
        -- the bosses are in the counters' row, and here only while that is hidden
        local bw = 0
        if not showStats then
            BossAlone(f, bossStr .. (wingLabel and " " .. wingLabel or ""), "TOPRIGHT", -10, row1Y + 2)
            bw = f.bossBtn:GetWidth()
        end
        f.wing:SetText(showStats and wingLabel or "")
        f.wing:ClearAllPoints()
        f.wing:SetPoint("TOPRIGHT", -14, row1Y)
        if showStats and wingLabel then bw = f.wing:GetStringWidth() + 8 end
        -- all the room up to that; what doesn't fit is left off whole
        -- (the hover has it) instead of cut short
        local room = math.max(40, (f.curW or DG_W) - 12 - 10 - bw - 4)
        f.row1:SetWidth(0)
        f.row1:SetText(clockStr)
        if briefStr and (f.row1:GetStringWidth() or 0) > room then f.row1:SetText(briefStr) end
        f.row1:SetWidth(room)
        f.row1:Show()
        f.row1Btn:ClearAllPoints()
        f.row1Btn:SetPoint("TOPLEFT", 10, row1Y + 2)
        f.row1Btn:SetWidth(room)
        f.row1Btn:Show()

        f.rule:SetShown(hasBody)

        local y = bodyY
        f.row2:Hide()
        if showStats then
            CountersHover(f, y, Counters(f, y, live, bossStr, true), f.row2Btn)
            y = y - bodyStep
        else
            CountersHide(f)
            f.row2Btn:Hide()
        end

        if showRow3 then
            local r = live.rolls
            local rstr
            if actRolls > 0 then
                rstr = ("|cff66ccffRolling (%d)|r"):format(actRolls)
            elseif r and (r.n or 0) > 0 then
                rstr = ("Rolls %d/%d won"):format(r.won or 0, r.n or 0)
            else
                rstr = "Rolls 0"
            end
            local lootStr = "Loot " .. Coins(live.gold or 0)
            f.row3:ClearAllPoints()
            f.row3:SetPoint("TOPLEFT", 12, y)
            f.row3Left:ClearAllPoints()
            f.row3Left:SetPoint("TOPLEFT", 10, y + 5)
            f.row3Left:SetHeight(22)
            f.row3Right:ClearAllPoints()
            f.row3Right:SetPoint("TOPRIGHT", -10, y + 5)
            f.row3Right:SetHeight(22)
            local w = f.curW or DG_W
            if showLoot and showRolls then
                f.row3:SetText(lootStr)
                f.row3:Show()
                f.row3RText:ClearAllPoints()
                f.row3RText:SetPoint("TOPRIGHT", -14, y)
                f.row3RText:SetText(rstr)
                f.row3RText:Show()
                f.row3Left:SetWidth(math.floor((w - 20) * 0.45))
                f.row3Right:SetWidth(math.ceil((w - 20) * 0.55))
                f.row3Left:Show()
                f.row3Right:Show()
            elseif showLoot then
                f.row3:SetText(lootStr)
                f.row3:Show()
                f.row3RText:Hide()
                f.row3Left:SetWidth(w - 20)
                f.row3Left:Show()
                f.row3Right:Hide()
            else
                f.row3:SetText(rstr)
                f.row3:Show()
                f.row3RText:Hide()
                f.row3Left:SetWidth(w - 20)
                f.row3Left:Show()
                f.row3Right:Hide()
            end
            y = y - bodyStep
        else
            f.row3:Hide()
            f.row3RText:Hide()
            f.row3Left:Hide()
            f.row3Right:Hide()
        end

        HI.FarmHide(f)
        end   -- (not farming)
        f:SetHeight(targetH)
    end
    FitHeaderTitle(f, collapsed)
    f:Show()

    -- Party grudge & boss split pop-outs
    UpdatePopouts(f, false)
end

local function UpdateRaid()
    local f = CreateRaidHUD()
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live() or { name = "Raid", bosses = {}, wipes = 0, deaths = 0, kills = 0, gold = 0 }
    local collapsed = ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("raid") or false
    if f.UpdateChromeGlyph then f:UpdateChromeGlyph() end
    local actRolls = ns.HudRolls and ns.HudRolls.ActiveCount and ns.HudRolls.ActiveCount() or 0

    local rkey = tostring(live.id or 0) .. ":" .. tostring(live.t or 0)
    if lastRaidKey ~= rkey then
        lastRaidKey = rkey
        lastBoss = nil
    end

    f.title:SetText(live.name or "Raid")
    local nBoss, total
    if live.bossList and #live.bossList > 0 then
        nBoss, total = 0, #live.bossList
        for _, lb in ipairs(live.bossList) do
            for _, kb in ipairs(live.bosses or {}) do
                if SameBoss(kb.name, lb) then nBoss = nBoss + 1 break end
            end
        end
    else
        nBoss = #(live.bosses or {})
        total = nil
    end
    local bossCount = BossCount(live, total and nBoss >= total)
    local bossStr = total and ("%d/%d bosses"):format(nBoss, total) or (nBoss == 1 and "1 boss" or (nBoss .. " bosses"))
    local tonight = live.t and Clock(math.max(0, time() - live.t)) or "0:00"
    local ap = live.activePull
    if ap then
        f:SetBackdropBorderColor(unpack(AMBER_EDGE))
        lastBoss = ap.name
    else
        f:SetBackdropBorderColor(unpack(GOLD_EDGE))
        if not lastBoss then
            local pl = live.pullLog
            if pl and #pl > 0 then lastBoss = pl[#pl].name
            elseif live.bosses and #live.bosses > 0 then lastBoss = live.bosses[#live.bosses].name end
        end
    end

    f.title:ClearAllPoints()
    if collapsed then
        f:SetHeight(COL_H)
        f.title:SetPoint("LEFT", 12, 0)
        for _, w in ipairs({ f.row1, f.rule, f.row2, f.row3, f.row3RText, f.row1Btn, f.row2Btn, f.row2bBtn, f.row3Left, f.row3Right, f.bossBtn }) do
            if w then w:Hide() end
        end
        CountersHide(f)
        local cBoss = (total or nBoss > 0) and bossCount or nil
        if ap then
            SetCollapsedMetrics(f, ("#%d · %s"):format(ap.n or 1, Clock(math.max(0, time() - (ap.start or time())))),
                cBoss, actRolls)
        else
            SetCollapsedMetrics(f, tonight, bossCount, actRolls)
        end
    else
        HideCollapsedMetrics(f)
        local showPull = RaidShow("pull")
        local showStats = RaidShow("stats")
        local showLoot = RaidShow("loot")
        local showRolls = RaidShow("rolls")
        local showRow3 = showLoot or showRolls
        local bodyCount = (showPull and 1 or 0) + (showStats and 1 or 0) + (showRow3 and 1 or 0)
        local hasBody = bodyCount > 0
        local baseH = hasBody and (52 + bodyCount * 17 + 6) or 50
        local defaultH = (bodyCount == 3) and RD_H or (bodyCount == 2 and 110 or (bodyCount == 1 and 86 or 50))
        local minH = RaidMinH()
        local targetH = f.curH and math.max(minH, math.min(RD_MAX_H, f.curH)) or defaultH
        local extra = targetH - baseH
        local titleY = math.min(-6, -10 - math.floor(extra * 0.12 + 0.5))
        local row1Y = -28 - math.floor(extra * 0.28 + 0.5)
        local ruleY = -45 - math.floor(extra * 0.44 + 0.5)
        local bodyY = -52 - math.floor(extra * 0.56 + 0.5)
        local bodyStep = math.max(15, 17 + math.floor(extra * 0.22 + 0.5))

        f.title:SetPoint("TOPLEFT", 12, titleY)
        f.row1:ClearAllPoints()
        f.row1:SetPoint("TOPLEFT", 12, row1Y)
        local spiritTag = live.spiritRun and "  |cffffc738· spirit run|r" or ""
        -- (the bosses are in the counters' row, and here only while that is hidden)
        f.row1:SetText(("%s%s tonight%s"):format(showStats and "" or bossStr .. " · ", tonight, spiritTag))
        f.row1:Show()
        f.row1Btn:ClearAllPoints()
        f.row1Btn:SetPoint("TOPLEFT", 10, row1Y + 2)
        f.row1Btn:Show()
        f.bossBtn:Hide()

        f.rule:ClearAllPoints()
        f.rule:SetPoint("TOPLEFT", 12, ruleY)
        f.rule:SetShown(hasBody)

        local y = bodyY
        if showPull then
            f.row2:ClearAllPoints()
            f.row2:SetPoint("TOPLEFT", 12, y)
            if ap then
                f.row2:SetText(("|cffffffff%s|r · Pull #%d · %s"):format(ap.name or "Boss", ap.n or 1, Clock(math.max(0, time() - (ap.start or time())))))
            elseif lastBoss and live.pulls and live.pulls[lastBoss] then
                local pr = live.pulls[lastBoss]
                local bstr = pr.best and pr.best > 0 and ("  (best " .. Clock(pr.best) .. ")") or ""
                f.row2:SetText(("%s · Pull #%d%s"):format(lastBoss, pr.n or 1, bstr))
            else
                f.row2:SetText("|cffa1a1a1Waiting for pull|r")
            end
            f.row2:Show()
            f.row2Btn:ClearAllPoints()
            f.row2Btn:SetPoint("TOPLEFT", 10, y + 2)
            f.row2Btn:Show()
            y = y - bodyStep
        else
            f.row2:Hide()
            f.row2Btn:Hide()
        end

        if showStats then
            CountersHover(f, y, Counters(f, y, live, bossCount), f.row2bBtn)
            y = y - bodyStep
        else
            CountersHide(f)
            f.row2bBtn:Hide()
        end

        if showRow3 then
            local r = live.rolls
            local rstr
            if actRolls > 0 then
                rstr = ("|cff66ccffRolling (%d)|r"):format(actRolls)
            elseif r and (r.n or 0) > 0 then
                rstr = ("Rolls %d/%d won"):format(r.won or 0, r.n or 0)
            else
                rstr = "Rolls 0"
            end
            local lootStr = "Loot " .. Coins(live.gold or 0)
            f.row3:ClearAllPoints()
            f.row3:SetPoint("TOPLEFT", 12, y)
            f.row3Left:ClearAllPoints()
            f.row3Left:SetPoint("TOPLEFT", 10, y + 5)
            f.row3Left:SetHeight(22)
            f.row3Right:ClearAllPoints()
            f.row3Right:SetPoint("TOPRIGHT", -10, y + 5)
            f.row3Right:SetHeight(22)
            local w = f.curW or RD_W
            if showLoot and showRolls then
                f.row3:SetText(lootStr)
                f.row3:Show()
                f.row3RText:ClearAllPoints()
                f.row3RText:SetPoint("TOPRIGHT", -14, y)
                f.row3RText:SetText(rstr)
                f.row3RText:Show()
                f.row3Left:SetWidth(math.floor((w - 20) * 0.45))
                f.row3Right:SetWidth(math.ceil((w - 20) * 0.55))
                f.row3Left:Show()
                f.row3Right:Show()
            elseif showLoot then
                f.row3:SetText(lootStr)
                f.row3:Show()
                f.row3RText:Hide()
                f.row3Left:SetWidth(w - 20)
                f.row3Left:Show()
                f.row3Right:Hide()
            else
                f.row3:SetText(rstr)
                f.row3:Show()
                f.row3RText:Hide()
                f.row3Left:SetWidth(w - 20)
                f.row3Left:Show()
                f.row3Right:Hide()
            end
            y = y - bodyStep
        else
            f.row3:Hide()
            f.row3RText:Hide()
            f.row3Left:Hide()
            f.row3Right:Hide()
        end

        f:SetHeight(targetH)
    end
    FitHeaderTitle(f, collapsed)
    f:Show()
    UpdatePopouts(f, true)
end

function HI.Refresh()
    local kind = InstanceKind()
    local cfg = ns.cfg
    local wantDg = kind == "party" and (not cfg or cfg.dgHud ~= false)
    local wantRaid = kind == "raid" and (not cfg or cfg.raidHud ~= false)
    if wantDg or wantRaid then
        if ns.S and ns.S.hud and ns.S.hud:IsShown() then ns.S.hud:Hide() end
    end
    if wantDg then
        if raidHUD then raidHUD:Hide() end
        UpdateDungeon()
    elseif wantRaid then
        if dgHUD then dgHUD:Hide() end
        UpdateRaid()
    else
        if dgHUD then dgHUD:Hide() end
        if raidHUD then raidHUD:Hide() end
        if grudgePop then grudgePop:Hide() end
        if splitPop then splitPop:Hide() end
        if ns.HudRolls and ns.HudRolls.HideTip then ns.HudRolls.HideTip() end
    end
    if ns.Gesture and ns.Gesture.CounterRefresh then pcall(ns.Gesture.CounterRefresh) end
    if wantDg and dgHUD then FitHeaderTitle(dgHUD, ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("party") or false) end
    if wantRaid and raidHUD then FitHeaderTitle(raidHUD, ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("raid") or false) end
    if (wantDg or wantRaid) and ns.HudRolls and ns.HudRolls.Relayout then
        pcall(ns.HudRolls.Relayout)
    end
end

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
        local k = InstanceKind()
        if k == "party" or k == "raid" then pcall(HI.Refresh)
        elseif ns.S.hud and ns.S.hud.farmH and ns.S.hud:IsShown() and not (ns.Boxes and ns.Boxes.Collapsed("world")) and ns.Farm.Live() then
            ns.S.hud.farm1:SetText(FarmTime(ns.Farm.Live()))
        end
    end)
end

HI.Coins = Coins
HI.AddLootBreakdown = AddLootBreakdown
HI.RollMenuSub = RollMenuSub
HI._CreateDungeonHUD = CreateDungeonHUD
HI._CreateRaidHUD = CreateRaidHUD
HI._Clock = Clock
HI._Coins = Coins
HI._DgShow = DgShow
HI._SetDgShow = SetDgShow
HI._RaidShow = RaidShow
HI._SetRaidShow = SetRaidShow
HI._HasFDJ = HasFDJ
