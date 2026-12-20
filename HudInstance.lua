-- Warpath: HudInstance (3.10.3)
-- Dungeon Overlay (WarpathDungeonHUD) and Raid Overlay (WarpathRaidHUD).
-- Style guide 6b: dark tooltip face (0.05, 0.03, 0.02, 0.85), thin gold edge
-- (1, 0.82, 0, 0.9), Blizzard game fonts, grey (0.63) secondary text, warm
-- amber/gold highlights. Both register with HudBoxes.lua so Lock Layout,
-- drag/snap, Ctrl+wheel scale, hover ▾/× chrome, Mug Pip, and right-click
-- menus work uniformly across all overlays.
local ADDON, ns = ...

local HI = {}
ns.HudInstance = HI

local DG_W, DG_H, COL_H = 216, 106, 30
local RD_W, RD_H = 224, 114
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
local lastBoss = nil
local splitUntil = 0

local function Clock(s)
    s = math.max(0, math.floor((s or 0) + 0.5))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local sec = s % 60
    if h > 0 then return ("%dh %02dm"):format(h, m) end
    return ("%d:%02d"):format(m, sec)
end

local function Coins(copper)
    copper = math.max(0, math.floor(copper or 0))
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    if g > 0 then return ("%dg %ds"):format(g, s) end
    if s > 0 then return ("%ds"):format(s) end
    return ("%dc"):format(copper)
end

local function InstanceKind()
    if not IsInInstance then return nil end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or inside ~= true then return nil end
    return kind
end

local function BaseOverlay(name, w, h, ctx, label, chronLabel)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -180)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    f:SetBackdropBorderColor(unpack(GOLD_EDGE))
    f.DefaultBorder = function(self) self:SetBackdropBorderColor(unpack(GOLD_EDGE)) end

    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetTextColor(1, 0.82, 0)
    f.title:SetWordWrap(false)

    f.compact = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.compact:SetPoint("RIGHT", -10, 0)
    f.compact:SetJustifyH("RIGHT")
    f.compact:SetWordWrap(false)
    f.compact:Hide()

    f.row1 = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.row1:SetPoint("TOPLEFT", 12, -30)
    f.row1:SetWidth(w - 60)
    f.row1:SetJustifyH("LEFT")
    f.row1:SetWordWrap(false)

    f.bossBtn = CreateFrame("Button", nil, f)
    f.bossBtn:SetPoint("TOPRIGHT", -10, -28)
    f.bossBtn:SetSize(50, 16)
    f.bossText = f.bossBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.bossText:SetPoint("RIGHT")
    f.bossText:SetJustifyH("RIGHT")
    f.bossBtn:EnableMouse(true)
    f.bossBtn:SetScript("OnLeave", GameTooltip_Hide)

    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetColorTexture(1, 0.82, 0, 0.25)
    f.rule:SetPoint("TOPLEFT", 12, -48)
    f.rule:SetSize(w - 24, 1)

    f.row2 = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.row2:SetPoint("TOPLEFT", 12, -56)
    f.row2:SetWidth(w - 24)
    f.row2:SetJustifyH("LEFT")
    f.row2:SetWordWrap(false)

    f.row3 = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.row3:SetPoint("TOPLEFT", 12, -74)
    f.row3:SetWidth(w - 24)
    f.row3:SetJustifyH("LEFT")
    f.row3:SetWordWrap(false)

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

    f:SetScript("OnMouseUp", function(self, button)
        if self.dragging or (ns.Boxes and ns.Boxes.JustDropped and ns.Boxes.JustDropped(self)) then return end
        if button == "RightButton" then
            GameTooltip:Hide()
            if ns.Boxes and ns.Boxes.HUDMenu then
                ns.Boxes.HUDMenu(self, {
                    ctx = ctx, label = label, chronLabel = chronLabel,
                    openChronicle = OpenChron,
                    onCollapse = function() HI.Refresh() end,
                    onHide = HideThis,
                })
            end
        elseif button == "LeftButton" then
            OpenChron()
        end
    end)

    if ns.Gesture and ns.Gesture.AttachPip then ns.Gesture.AttachPip(f, f.title, 6) end
    if ns.Boxes then
        ns.Boxes.Register(f, { solo = true })
        if ns.Boxes.AttachChrome then
            ns.Boxes.AttachChrome(f, {
                ctx = ctx, label = label,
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
    dgHUD.bossBtn:SetScript("OnEnter", function(self)
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        if not live then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine((live.name or "Dungeon") .. " bosses", 1, 0.82, 0)
        local killed = {}
        for _, b in ipairs(live.bosses or {}) do
            if b.name then killed[b.name] = b end
        end
        local shown = {}
        for _, bname in ipairs(live.bossList or {}) do
            shown[bname] = true
            local k = killed[bname]
            if k then
                local dur = k.dur and k.dur > 0 and Clock(k.dur) or "down"
                GameTooltip:AddDoubleLine("|cff40ff40✓|r " .. bname, dur, 1, 1, 1, 0.63, 0.63, 0.63)
            else
                GameTooltip:AddLine("  " .. bname, unpack(GREY))
            end
        end
        for _, b in ipairs(live.bosses or {}) do
            if b.name and not shown[b.name] then
                local dur = b.dur and b.dur > 0 and Clock(b.dur) or "down"
                GameTooltip:AddDoubleLine("|cff40ff40✓|r " .. b.name, dur, 1, 1, 1, 0.63, 0.63, 0.63)
            end
        end
        GameTooltip:Show()
    end)
    return dgHUD
end

local function CreateRaidHUD()
    if raidHUD then return raidHUD end
    raidHUD = BaseOverlay("WarpathRaidHUD", RD_W, RD_H, "raid", "Raid Overlay", "Open Chronicle (Dungeons & Raids)")
    raidHUD.bossBtn:SetScript("OnEnter", function(self)
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        if not live then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine((live.name or "Raid") .. " tonight", 1, 0.82, 0)
        if #(live.bosses or {}) > 0 then
            for _, b in ipairs(live.bosses) do
                local pr = live.pulls and live.pulls[b.name]
                local pstr = pr and pr.n and ("pull #" .. pr.n) or ""
                local dstr = b.dur and b.dur > 0 and Clock(b.dur) or ""
                local right = (pstr ~= "" and dstr ~= "") and (pstr .. " · " .. dstr) or (pstr .. dstr)
                GameTooltip:AddDoubleLine("|cff40ff40✓|r " .. (b.name or "?"), right, 1, 1, 1, 0.63, 0.63, 0.63)
            end
        else
            GameTooltip:AddLine("No bosses downed yet tonight.", unpack(GREY))
        end
        -- Raid companions running Warpath
        if ns.Mugs and ns.Mugs.Units and ns.Mugs.HasWarpath then
            local wp = {}
            for _, u in ipairs(ns.Mugs.Units()) do
                if ns.Mugs.HasWarpath(u.name) then wp[#wp + 1] = u.name end
            end
            if #wp > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(("Warpath companions (%d): %s"):format(#wp, table.concat(wp, ", ")), 0.82, 0.78, 0.70, true)
            end
        end
        GameTooltip:Show()
    end)
    return raidHUD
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
    f.x.tx:SetText("×")
    f.x.tx:SetTextColor(1, 0.35, 0.25)
    f.x:SetScript("OnClick", function()
        if f.who then dismissedGrudges[f.who] = true end
        f:Hide()
    end)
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
    f.text:SetWidth(DG_W - 20)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(false)
    f:Hide()
    splitPop = f
    return f
end

local function FindPartyGrudge()
    if not (ns.Grudge and ns.Grudge.Get and UnitExists and UnitName) then return nil end
    for i = 1, 4 do
        local u = "party" .. i
        if UnitExists(u) then
            local full = (ns.FullName and ns.FullName(u)) or UnitName(u)
            if type(full) == "string" and full ~= "" and not (ns.Secret and ns.Secret(full)) then
                if ns.Grudge.Get(full) and not dismissedGrudges[full] then
                    return full
                end
            end
        end
    end
end

function HI.OnBossKill(name, dur, isBest)
    if not name or InstanceKind() ~= "party" then return end
    if ns.cfg and ns.cfg.dgHud == false then return end
    local p = EnsureSplitPop()
    local dstr = dur and dur > 0 and Clock(dur) or "down"
    p.text:SetText(("%s down · %s%s"):format(name, dstr, isBest and " (new best!)" or ""))
    local anchor = dgHUD and dgHUD:IsShown() and dgHUD
    if anchor then
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    end
    splitUntil = (GetTime and GetTime() or 0) + 6
    p:Show()
end

local function LayoutBody(f, collapsed, h)
    if f.UpdateChromeGlyph then f:UpdateChromeGlyph() end
    f:SetHeight(collapsed and COL_H or h)
    for _, w in ipairs({ f.row1, f.bossBtn, f.rule, f.row2, f.row3 }) do
        if w then w:SetShown(not collapsed) end
    end
    if f.compact then f.compact:SetShown(collapsed) end
end

local function UpdateDungeon()
    local f = CreateDungeonHUD()
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live() or { name = (GetInstanceInfo and select(1, pcall(GetInstanceInfo))) or "Dungeon", bosses = {}, wipes = 0, deaths = 0, kills = 0, gold = 0 }
    local collapsed = ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("party") or false
    LayoutBody(f, collapsed, DG_H)
    f.title:SetText(live.name or "Dungeon")
    local nBoss = #(live.bosses or {})
    local total = live.bossList and #live.bossList or nil
    local bossStr = total and ("%d/%d"):format(nBoss, total) or (nBoss .. " boss" .. (nBoss == 1 and "" or "es"))
    local clockStr
    if not live.go then
        clockStr = "|cffa1a1a1Ready|r"
    else
        local e = live.elapsed or math.max(0, time() - live.go)
        local color = "|cffffffff"
        if live.best and live.best > 0 then
            if e <= live.best - 120 then color = "|cff40ff40"
            elseif e <= live.best then color = "|cffffc738"
            else color = "|cffa1a1a1" end
        end
        clockStr = color .. Clock(e) .. "|r"
        if live.best and live.best > 0 then
            local delta = e <= live.best and " · ahead" or " · behind"
            clockStr = clockStr .. ("  |cffa1a1a1PB %s%s|r"):format(Clock(live.best), delta)
        end
    end
    if collapsed then
        f.compact:SetText((live.go and Clock(live.elapsed or 0) or "Ready") .. " · " .. bossStr)
    else
        f.row1:SetText(clockStr)
        f.bossText:SetText(bossStr)
        local wc = (live.wipes or 0) > 0 and "|cffff4030" or "|cffffffff"
        f.row2:SetText(("Wipes %s%d|r   Deaths %d   Mobs %d"):format(wc, live.wipes or 0, live.deaths or 0, live.kills or 0))
        local r = live.rolls
        local rstr = r and (r.n or 0) > 0 and ("Rolls %d/%d won"):format(r.won or 0, r.n or 0) or "Rolls 0"
        f.row3:SetText(("Loot %s   %s"):format(Coins(live.gold or 0), rstr))
    end
    f:Show()
    -- Party grudge pop-out
    local gname = FindPartyGrudge()
    if gname then
        local gp = EnsureGrudgePop()
        gp.who = gname
        gp.text:SetText((ns.DisplayName and ns.DisplayName(gname) or gname) .. " is in your party · grudge")
        gp:ClearAllPoints()
        gp:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -3)
        gp:Show()
    elseif grudgePop then
        grudgePop:Hide()
    end
    if splitPop and splitPop:IsShown() and (GetTime and GetTime() or 0) >= splitUntil then
        splitPop:Hide()
    end
end

local function UpdateRaid()
    local f = CreateRaidHUD()
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live() or { name = "Raid", bosses = {}, wipes = 0, deaths = 0, kills = 0, gold = 0 }
    local collapsed = ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("raid") or false
    LayoutBody(f, collapsed, RD_H)
    f.title:SetText(live.name or "Raid")
    local nBoss = #(live.bosses or {})
    local total = live.bossList and #live.bossList or nil
    local bossStr = total and ("%d/%d bosses"):format(nBoss, total) or (nBoss .. " bosses")
    local tonight = live.t and Clock(math.max(0, time() - live.t)) or "0:00"
    local ap = live.activePull
    if ap then
        f:SetBackdropBorderColor(unpack(AMBER_EDGE))
        lastBoss = ap.name
    else
        f:SetBackdropBorderColor(unpack(GOLD_EDGE))
        if live.bosses and #live.bosses > 0 then lastBoss = live.bosses[#live.bosses].name end
    end
    if collapsed then
        if ap then
            f.compact:SetText(("Pull #%d · %s"):format(ap.n or 1, Clock(math.max(0, time() - (ap.start or time())))))
        else
            f.compact:SetText(total and ("%d/%d"):format(nBoss, total) or tostring(nBoss))
        end
    else
        f.row1:SetText(("%s · %s tonight"):format(bossStr, tonight))
        f.bossText:SetText(total and ("%d/%d"):format(nBoss, total) or tostring(nBoss))
        if ap then
            f.row2:SetText(("|cffffffff%s|r · Pull #%d · %s"):format(ap.name or "Boss", ap.n or 1, Clock(math.max(0, time() - (ap.start or time())))))
        elseif lastBoss and live.pulls and live.pulls[lastBoss] then
            local pr = live.pulls[lastBoss]
            local bstr = pr.best and pr.best > 0 and ("  (best " .. Clock(pr.best) .. ")") or ""
            f.row2:SetText(("%s · Pull #%d%s"):format(lastBoss, pr.n or 1, bstr))
        else
            f.row2:SetText("|cffa1a1a1Waiting for pull|r")
        end
        local wc = (live.wipes or 0) > 0 and "|cffff4030" or "|cffffffff"
        local won = live.rolls and live.rolls.won or 0
        f.row3:SetText(("Wipes %s%d|r   Deaths %d   Loot %d won"):format(wc, live.wipes or 0, live.deaths or 0, won))
    end
    f:Show()
end

function HI.Refresh()
    local kind = InstanceKind()
    local cfg = ns.cfg
    local wantDg = kind == "party" and (not cfg or cfg.dgHud ~= false)
    local wantRaid = kind == "raid" and (not cfg or cfg.raidHud ~= false)
    if wantDg then
        if raidHUD then raidHUD:Hide() end
        UpdateDungeon()
    elseif wantRaid then
        if dgHUD then dgHUD:Hide() end
        if grudgePop then grudgePop:Hide() end
        if splitPop then splitPop:Hide() end
        UpdateRaid()
    else
        if dgHUD then dgHUD:Hide() end
        if raidHUD then raidHUD:Hide() end
        if grudgePop then grudgePop:Hide() end
        if splitPop then splitPop:Hide() end
    end
    if ns.Gesture and ns.Gesture.CounterRefresh then pcall(ns.Gesture.CounterRefresh) end
end

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
        local k = InstanceKind()
        if k == "party" or k == "raid" then pcall(HI.Refresh) end
    end)
end

HI._CreateDungeonHUD = CreateDungeonHUD
HI._CreateRaidHUD = CreateRaidHUD
HI._Clock = Clock
HI._Coins = Coins
