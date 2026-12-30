-- Warpath: Hud
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Long, MapName, Print, Recent, Secret, Waypoint = ns.Long, ns.MapName, ns.Print, ns.Recent, ns.Secret, ns.Waypoint
local session, Campaign = ns.session, ns.Campaign

local db, gdb, cfg, faction, foe, myName, myFull
ns.OnBind(function()
    db, gdb, cfg, faction, foe, myName, myFull = ns.db, ns.gdb, ns.cfg, ns.faction, ns.foe, ns.myName, ns.myFull
end)

local UpdateHUD, gbtn, SeenNearby

-- 3.10.2: boxes can be sized (HudBoxes.lua), so edges are compared in
-- screen units: a box's own units times its size
local function K(f) return ns.Boxes and ns.Boxes.K(f) or 1 end
local function Top(f) local v = f:GetTop() return v and v * K(f) end
local function Bottom(f) local v = f:GetBottom() return v and v * K(f) end

---------------------------------------------------------------------------
-- War table (HUD)
---------------------------------------------------------------------------

local HUD_W, HUD_H = 240, 182
-- 3.10.4 (Joe, 2026-12-21): the size and place it starts at and resets to,
-- from his own War Table (HUD_W/HUD_H stay the layout's reference frame)
local HUD_DEF_W, HUD_DEF_H = 211, 195
local HUD_DEF_X, HUD_DEF_Y = 52, -190
local HUD_MIN_W, HUD_MAX_W = 200, 340
local HUD_MIN_H, HUD_MAX_H = 168, 320
local HUD_COL_W, HUD_COL_H = 260, 30
-- 3.10.6: a table that counts quests and creatures has two rows fewer
local PVE_CUT = 34
local function Cut() return S.hud and S.hud.pve and PVE_CUT or 0 end
local function MinH() return HUD_MIN_H - Cut() end
local function MaxH() return HUD_MAX_H - Cut() end
local function DefH() return HUD_DEF_H - Cut() end

local function CreateHUD()
    S.hud = CreateFrame("Frame", "WarpathHUD", UIParent, "BackdropTemplate")
    S.hud:SetSize(HUD_DEF_W, HUD_DEF_H) -- 3.10 concept A4: campaign rows, then all-time rows
    S.hud:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    S.hud:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    S.hud:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    local pos = db.hud
    -- 3.10.2: the size you gave it (Ctrl + wheel, HudBoxes.lua) before its
    -- place, which is saved in its own units
    if ns.Boxes then ns.Boxes.Table(S.hud) end
    S.hud:SetPoint(pos and pos[1] or "TOPLEFT", UIParent, pos and pos[1] or "TOPLEFT", pos and pos[2] or HUD_DEF_X, pos and pos[3] or HUD_DEF_Y)

    S.hud:SetMovable(true)
    S.hud:SetClampedToScreen(true)
    S.hud:EnableMouse(true)
    S.hud:RegisterForDrag("LeftButton")
    S.hud:SetScript("OnDragStart", function(self)
        if ns.Boxes and ns.Boxes.IsLocked and ns.Boxes.IsLocked() then return end
        self.dragging = true
        self:StartMoving()
    end)
    S.hud:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self:StopMovingOrSizing()
        self.dragging = nil
        self.droppedAt = GetTime and GetTime() or 0
        local point, _, _, x, y = self:GetPoint()
        db.hud = { point, x, y }
        if ns.Boxes and ns.Boxes.TableTopLeft then ns.Boxes.TableTopLeft(self) end
        if ns.Tour and ns.Tour.OnLayoutAction then ns.Tour.OnLayoutAction("move") end
    end)
    local function TableMenu(owner)
        if ns.Boxes and ns.Boxes.HUDMenu then
            local extra = ns.HudInstance and ns.HudInstance.RollMenuSub and {
                { text = "Who Rolled What panel", sub = ns.HudInstance.RollMenuSub("world") },
            } or {}
            if ns.Farm then table.insert(extra, 1, ns.Farm.MenuItem()) end
            if ns.Screen then
                local function Kind(text, kind)
                    return { text = text, checked = function() return ns.Screen.PveTable() == (kind == "pve") end,
                        func = function() ns.Screen.SetTable(kind) end }
                end
                extra[#extra + 1] = { text = "What it counts", sub = { Kind("Kills and deaths", "pvp"), Kind("Quests and creatures", "pve") } }
            end
            ns.Boxes.HUDMenu(owner, {
                ctx = "world", label = "War Table", chronLabel = "Open Chronicle (this campaign)",
                openChronicle = function() if ns.Chronicle then ns.Chronicle.Open(false, "campaigns") end end,
                onCollapse = function() UpdateHUD() end,
                onHide = function()
                    cfg.hudShown = false
                    S.hud:Hide()
                    UpdateHUD()
                end,
                extraItems = extra,
            })
        end
    end
    S.hud.OpenMenu = TableMenu
    S.hud:SetScript("OnMouseUp", function(self, button)
        if self.dragging or (ns.Boxes and ns.Boxes.JustDropped and ns.Boxes.JustDropped(self)) then return end
        if ns.Tour and ns.Tour.OnHudClick then ns.Tour.OnHudClick(button) end
        if button == "RightButton" then
            GameTooltip:Hide()
            TableMenu(self)
        elseif button == "LeftButton" then
            if ns.Chronicle then ns.Chronicle.Open(false, "campaigns") end
        end
    end)
    S.hud:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine("War Table", 1, 0.82, 0)
        GameTooltip:AddLine("Left-click: open Chronicle", 1, 1, 1)
        if not (ns.Boxes and ns.Boxes.IsLocked and ns.Boxes.IsLocked()) then
            GameTooltip:AddLine("Drag to move · Ctrl + wheel to resize", 1, 1, 1)
        end
        GameTooltip:AddLine("Right-click: menu", 1, 1, 1)
        GameTooltip:AddLine("/warpath help for everything else", 0.8, 0.8, 0.8)
        if ns.Tour and ns.Tour.TooltipHint then ns.Tour.TooltipHint("hud") end
        GameTooltip:Show()
    end)
    S.hud:HookScript("OnLeave", GameTooltip_Hide)

    local crest = S.hud:CreateTexture(nil, "ARTWORK")
    crest:SetTexture(faction.crest)
    crest:SetTexCoord(0, 0.62, 0, 0.62)
    crest:SetSize(26, 26)
    crest:SetPoint("TOPRIGHT", -8, -8)
    S.hud.crest = crest

    S.hud.title = S.hud:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    S.hud.title:SetPoint("TOPLEFT", 12, -10)
    S.hud.title:SetText("War Table")

    -- Compact collapsed strip metric (shown when db.hudCollapsed.world == true)
    S.hud.compact = S.hud:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    S.hud.compact:SetPoint("RIGHT", crest, "LEFT", -6, 0)
    S.hud.compact:SetJustifyH("RIGHT")
    S.hud.compact:SetWordWrap(false)
    S.hud.compact:Hide()

    S.hud.compactRollBtn = CreateFrame("Button", nil, S.hud)
    S.hud.compactRollBtn:SetPoint("RIGHT", S.hud.compact, "LEFT", -6, 0)
    S.hud.compactRollBtn:SetSize(24, 18)
    S.hud.compactRollIcon = S.hud.compactRollBtn:CreateTexture(nil, "ARTWORK")
    S.hud.compactRollIcon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Dice-Up")
    S.hud.compactRollIcon:SetSize(12, 12)
    S.hud.compactRollIcon:SetPoint("LEFT", 0, 0)
    S.hud.compactRollText = S.hud.compactRollBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    S.hud.compactRollText:SetPoint("LEFT", S.hud.compactRollIcon, "RIGHT", 2, 0)
    S.hud.compactRollText:SetTextColor(1.00, 0.78, 0.22)
    S.hud.compactRollBtn:Hide()

    local Y = { -32, -48, -64, -90, -106, -122, -138 }
    local W = { HUD_W - 60, HUD_W - 24, HUD_W - 24, HUD_W - 74, HUD_W - 24, HUD_W - 52, HUD_W - 52 }
    S.hud.rows = {}
    for i = 1, 7 do
        local fs = S.hud:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 12, Y[i])
        fs:SetJustifyH("LEFT")
        fs:SetWidth(W[i]) -- 1 leaves room for crest, 4 for standing bars, 6-7 for grudge button
        fs:SetWordWrap(false)
        S.hud.rows[i] = fs
    end
    S.hud.rows[1]:SetTextColor(0.63, 0.63, 0.63)
    local rule = S.hud:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(1, 0.82, 0, 0.25)
    rule:SetPoint("TOPLEFT", 12, -82)
    rule:SetSize(HUD_W - 24, 1)
    if ns.Boxes and ns.Boxes.CrispLine then ns.Boxes.CrispLine(rule) end
    S.hud.rule = rule
    local function WireRow(row, onLeft)
        row:EnableMouse(true)
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", function()
            local fn = S.hud:GetScript("OnDragStart")
            if fn then fn(S.hud) end
        end)
        row:SetScript("OnDragStop", function()
            local fn = S.hud:GetScript("OnDragStop")
            if fn then fn(S.hud) end
        end)
        row:SetScript("OnMouseWheel", function(_, d)
            if ns.Boxes and ns.Boxes.Wheel then ns.Boxes.Wheel(S.hud, d) end
        end)
        row:SetScript("OnMouseUp", function(_, button)
            if S.hud.dragging or (ns.Boxes and ns.Boxes.JustDropped and ns.Boxes.JustDropped(S.hud)) then return end
            if ns.Tour and ns.Tour.OnHudClick then ns.Tour.OnHudClick(button) end
            if button == "RightButton" then
                GameTooltip:Hide()
                TableMenu(S.hud)
            elseif button == "LeftButton" and onLeft then
                onLeft()
            end
        end)
        row:HookScript("OnEnter", function()
            if ns.Boxes and ns.Boxes.Hover then ns.Boxes.Hover(S.hud) end
        end)
        row:HookScript("OnLeave", function()
            if ns.Boxes and ns.Boxes.Unhover then ns.Boxes.Unhover(S.hud) end
        end)
    end
    S.hud.WireRow = WireRow
    -- the campaign rows answer the mouse: what a campaign is; click opens Chronicle
    local cr = CreateFrame("Frame", nil, S.hud)
    cr:SetPoint("TOPLEFT", 8, -28)
    cr:SetSize(HUD_W - 16, 52)
    cr:SetScript("OnEnter", function(self)
        if S.hud.EnableMouseWheel then S.hud:EnableMouseWheel((not (ns.Boxes and ns.Boxes.IsLocked()) and IsControlKeyDown and IsControlKeyDown()) and true or false) end
        ns.CampaignTip(self)
    end)
    cr:SetScript("OnLeave", GameTooltip_Hide)
    WireRow(cr, function()
        if ns.Chronicle then ns.Chronicle.Open(false, "campaigns") end
    end)
    S.hud.campRow = cr
    -- the zone rows (name + tally) answer the mouse: who's fighting here; click opens My Lands (Shift: World Map)
    local zr = CreateFrame("Frame", nil, S.hud)
    zr:SetPoint("TOPLEFT", 8, -88)
    zr:SetSize(HUD_W - 16, 32)
    zr:SetScript("OnEnter", function(self)
        if ns.Tour and ns.Tour.OnInteract then ns.Tour.OnInteract("zone") end
        ns.ZoneShareTip(self)
    end)
    zr:SetScript("OnLeave", GameTooltip_Hide)
    WireRow(zr, function()
        if IsShiftKeyDown and IsShiftKeyDown() then
            if ToggleWorldMap then pcall(ToggleWorldMap) end
        elseif ns.Chronicle then
            ns.Chronicle.Open(false, "ledger")
            if ns.ChronLedger and ns.ChronLedger.Open then pcall(ns.ChronLedger.Open, S.hud.pve and "travels" or "lands") end
        end
    end)
    S.hud.zoneRow = zr
    -- row 6 hover explains enemies nearby, dangerous/contested ground, or nameplates-off hint
    local nr = CreateFrame("Frame", nil, S.hud)
    nr:SetPoint("TOPLEFT", 8, -120)
    nr:SetSize(HUD_W - 44, 16)
    nr:EnableMouse(true)
    nr:SetScript("OnEnter", function(self)
        local n = #(SeenNearby())
        local ground = S.hud and S.hud.ground
        local platesOff = GetCVar and GetCVar("nameplateShowEnemies") == "0"
        if n > 0 then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(("%d enem%s nearby"):format(n, n == 1 and "y" or "ies"), 1, 0.5, 0.1)
            GameTooltip:AddLine("Enemy players detected via nameplates, target, focus, mouseover, or group targets.", 1, 1, 1, true)
            if ground == "danger" then
                GameTooltip:AddLine("Nearby fighting ground is dangerous (deaths at least twice kills).", 0.9, 0.35, 0.25, true)
            elseif ground == "contested" then
                GameTooltip:AddLine("Nearby fighting ground is contested (kills and deaths roughly even).", 1, 0.62, 0.16, true)
            end
            GameTooltip:Show()
        elseif ground == "danger" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Dangerous ground nearby", 0.9, 0.35, 0.25)
            GameTooltip:AddLine("Deaths are at least twice the kills on fighting ground near your position.", 1, 1, 1, true)
            local shared = cfg.share or (ns.Allies and ns.Allies.On and ns.Allies.On())
            GameTooltip:AddLine(shared and "Counts your fights and shared guild/ally fights in this zone." or "Counts your fights in this zone.", 0.63, 0.63, 0.63, true)
            if platesOff then
                GameTooltip:AddLine("Enemy nameplates are off (press V) — only targets and group targets are detected.", 0.85, 0.80, 0.70, true)
            end
            GameTooltip:Show()
        elseif ground == "contested" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Contested ground nearby", 1, 0.62, 0.16)
            GameTooltip:AddLine("Kills and deaths are roughly even on fighting ground near your position.", 1, 1, 1, true)
            local shared = cfg.share or (ns.Allies and ns.Allies.On and ns.Allies.On())
            GameTooltip:AddLine(shared and "Counts your fights and shared guild/ally fights in this zone." or "Counts your fights in this zone.", 0.63, 0.63, 0.63, true)
            if platesOff then
                GameTooltip:AddLine("Enemy nameplates are off (press V) — only targets and group targets are detected.", 0.85, 0.80, 0.70, true)
            end
            GameTooltip:Show()
        elseif platesOff then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("No enemies nearby", 1, 0.82, 0)
            GameTooltip:AddLine("Enemy nameplates are off (press V) — only targets and group targets are detected.", 0.85, 0.80, 0.70, true)
            GameTooltip:Show()
        end
    end)
    nr:SetScript("OnLeave", GameTooltip_Hide)
    WireRow(nr, nil)
    S.hud.nearRow = nr

    -- Open-world Loot & Rolls row (same UX as Dungeon/Raid HUDs)
    local rule2 = S.hud:CreateTexture(nil, "ARTWORK")
    rule2:SetColorTexture(1, 0.82, 0, 0.22)
    rule2:SetPoint("TOPLEFT", 12, -(HUD_H - 31))
    rule2:SetSize(HUD_W - 24, 1)
    if ns.Boxes and ns.Boxes.CrispLine then ns.Boxes.CrispLine(rule2) end
    S.hud.rule2 = rule2

    local lootText = S.hud:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    lootText:SetPoint("TOPLEFT", 12, -(HUD_H - 24))
    lootText:SetWidth(math.floor((HUD_W - 26) * 0.48))
    lootText:SetJustifyH("LEFT")
    lootText:SetWordWrap(false)
    S.hud.lootText = lootText

    local rollText = S.hud:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    rollText:SetPoint("TOPRIGHT", -14, -(HUD_H - 24))
    rollText:SetWidth(math.floor((HUD_W - 26) * 0.52))
    rollText:SetJustifyH("RIGHT")
    rollText:SetWordWrap(false)
    S.hud.rollText = rollText

    local lr = CreateFrame("Frame", nil, S.hud)
    lr:SetPoint("TOPLEFT", 8, -(HUD_H - 30))
    lr:SetSize(math.floor((HUD_W - 20) * 0.48), 24)
    lr:SetScript("OnEnter", function(self)
        local live = ns.Deeds and ns.Deeds.WorldLive and ns.Deeds.WorldLive()
        if not live then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Loot value", 1, 0.82, 0)
        if ns.HudInstance and ns.HudInstance.AddLootBreakdown then
            ns.HudInstance.AddLootBreakdown(live)
        end
        GameTooltip:Show()
    end)
    lr:SetScript("OnLeave", GameTooltip_Hide)
    WireRow(lr, function()
        if ns.Chronicle then ns.Chronicle.Open(false, "campaigns") end
    end)
    S.hud.lootRow = lr

    local function ShowWorldRollsTip(self)
        local HR = ns.HudRolls
        if not HR then return end
        if HR.ActiveCount and HR.ActiveCount() > 0 and HR.ShowActiveTip then
            HR.ShowActiveTip(self)
        elseif HR.ShowSummaryTip then
            local live = ns.Deeds and ns.Deeds.WorldLive and ns.Deeds.WorldLive()
            HR.ShowSummaryTip(self, live, "Loot rolls")
        end
    end
    local function HideWorldRollsTip()
        GameTooltip_Hide()
        if ns.HudRolls and ns.HudRolls.HideTip then ns.HudRolls.HideTip() end
    end
    local function ToggleWorldRolls()
        local wasOpen = ns.HudRolls and ns.HudRolls.IsShown and ns.HudRolls.IsShown()
        if ns.HudRolls and ns.HudRolls.Toggle then ns.HudRolls.Toggle() end
        if ns.Tour and ns.Tour.OnInteract then ns.Tour.OnInteract("lootrolls", not wasOpen) end
    end

    local rr = CreateFrame("Frame", nil, S.hud)
    rr:SetPoint("TOPRIGHT", -10, -(HUD_H - 30))
    rr:SetSize(math.ceil((HUD_W - 20) * 0.52), 24)
    rr:SetScript("OnEnter", ShowWorldRollsTip)
    rr:SetScript("OnLeave", HideWorldRollsTip)
    WireRow(rr, ToggleWorldRolls)
    S.hud.rollRow = rr

    S.hud.compactRollBtn:SetScript("OnEnter", ShowWorldRollsTip)
    S.hud.compactRollBtn:SetScript("OnLeave", HideWorldRollsTip)
    WireRow(S.hud.compactRollBtn, ToggleWorldRolls)
    -- the zone's standing, as the map's zone scores: red losing, yellow close, blue winning
    S.hud.stand = {}
    local SC = { { 1, 0.25, 0.19 }, { 1, 0.82, 0 }, { 0.25, 0.55, 1 } }
    for i = 1, 3 do
        local t = S.hud:CreateTexture(nil, "ARTWORK")
        t:SetSize(12, 5)
        t:SetPoint("TOPRIGHT", -12 - (3 - i) * 14, -94)
        t.rgb = SC[i]
        S.hud.stand[i] = t
    end
    ns.CreateGrudgeButton(S.hud)
    local function ApplyWarTableDims(w, h)
        w = math.max(HUD_MIN_W, math.min(HUD_MAX_W, math.floor((w or S.hud.curW or HUD_DEF_W) + 0.5)))
        h = math.max(MinH(), math.min(MaxH(), math.floor((h or S.hud.curH or DefH()) + 0.5)))
        S.hud.curW, S.hud.curH = w, h
        local collapsed = ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("world") or false
        local ws = { w - 60, w - 24, w - 24, w - 74, w - 24, w - 52, w - 52 }
        for i = 1, 7 do
            if S.hud.rows[i] then S.hud.rows[i]:SetWidth(math.max(60, ws[i])) end
        end
        if S.hud.rule then S.hud.rule:SetWidth(w - 24) end
        if S.hud.rule2 then S.hud.rule2:SetWidth(w - 24) end
        if S.hud.campRow then S.hud.campRow:SetWidth(w - 16) end
        if S.hud.zoneRow then S.hud.zoneRow:SetWidth(w - 16) end
        if S.hud.nearRow then S.hud.nearRow:SetWidth(w - 46) end
        if S.hud.lootText then S.hud.lootText:SetWidth(math.max(60, math.floor((w - 26) * 0.48))) end
        if S.hud.rollText then S.hud.rollText:SetWidth(math.max(60, math.ceil((w - 26) * 0.52))) end
        if S.hud.lootRow then S.hud.lootRow:SetWidth(math.max(60, math.floor((w - 20) * 0.48))) end
        if S.hud.rollRow then S.hud.rollRow:SetWidth(math.max(60, math.ceil((w - 20) * 0.52))) end
        if not collapsed then
            local extra = h + Cut() - HUD_H
            local function YAt(base, frac) return math.floor(base - extra * frac + 0.5) end
            local ys = {
                YAt(-32, 0.08),
                YAt(-48, 0.17),
                YAt(-64, 0.26),
                YAt(-90, 0.44),
                YAt(-106, 0.54),
                YAt(-122, 0.64),
                YAt(-138, 0.85),
            }
            local ruleY = YAt(-82, 0.36)
            local rule2Y = -(h - 31)
            local lootY = -(h - 24)
            for i = 1, 7 do
                if S.hud.rows[i] then
                    S.hud.rows[i]:ClearAllPoints()
                    S.hud.rows[i]:SetPoint("TOPLEFT", 12, ys[i])
                end
            end
            if S.hud.rule then
                S.hud.rule:ClearAllPoints()
                S.hud.rule:SetPoint("TOPLEFT", 12, ruleY)
            end
            if S.hud.rule2 then
                S.hud.rule2:ClearAllPoints()
                S.hud.rule2:SetPoint("TOPLEFT", 12, rule2Y)
            end
            if S.hud.lootText then
                S.hud.lootText:ClearAllPoints()
                S.hud.lootText:SetPoint("TOPLEFT", 12, lootY)
            end
            if S.hud.rollText then
                S.hud.rollText:ClearAllPoints()
                S.hud.rollText:SetPoint("TOPRIGHT", -14, lootY)
            end
            if S.hud.campRow then
                S.hud.campRow:ClearAllPoints()
                S.hud.campRow:SetPoint("TOPLEFT", 8, ys[1] + 4)
                S.hud.campRow:SetHeight(math.max(40, (ys[1] - ys[3]) + 20))
            end
            if S.hud.zoneRow then
                S.hud.zoneRow:ClearAllPoints()
                S.hud.zoneRow:SetPoint("TOPLEFT", 8, ys[4] + 2)
                S.hud.zoneRow:SetHeight(math.max(26, (ys[4] - ys[5]) + 16))
            end
            if S.hud.nearRow then
                S.hud.nearRow:ClearAllPoints()
                S.hud.nearRow:SetPoint("TOPLEFT", 8, ys[6] + 2)
            end
            if S.hud.lootRow then
                S.hud.lootRow:ClearAllPoints()
                S.hud.lootRow:SetPoint("TOPLEFT", 8, rule2Y - 1)
                S.hud.lootRow:SetHeight(24)
            end
            if S.hud.rollRow then
                S.hud.rollRow:ClearAllPoints()
                S.hud.rollRow:SetPoint("TOPRIGHT", -10, rule2Y - 1)
                S.hud.rollRow:SetHeight(24)
            end
            if S.hud.stand then
                for i, t in ipairs(S.hud.stand) do
                    t:ClearAllPoints()
                    t:SetPoint("TOPRIGHT", -12 - (3 - i) * 14, ys[4] - 4)
                end
            end
            local gb = S.hud.grudgeBtn or gbtn
            if gb then
                local gbtnY = math.max(math.floor((ys[6] + ys[7] - 11) / 2 + 12 + 0.5), rule2Y + 27)
                gb:ClearAllPoints()
                gb:SetPoint("TOPRIGHT", -12, gbtnY)
            end
        end
        if ns.SightRefresh then ns.SightRefresh() end
        if ns.HudRolls and ns.HudRolls.IsShown and ns.HudRolls.IsShown() and ns.HudRolls.Relayout then
            ns.HudRolls.Relayout()
        end
    end
    S.hud.ApplyDims = ApplyWarTableDims
    S.hud.ResetDims = function()
        S.hud:SetSize(HUD_DEF_W, DefH())
        ApplyWarTableDims(HUD_DEF_W, DefH())
    end
    S.hud.ResetPos = function()
        if db then db.hud = nil end
        S.hud:ClearAllPoints()
        S.hud:SetPoint("TOPLEFT", UIParent, "TOPLEFT", HUD_DEF_X, HUD_DEF_Y)
        if S.hud.SetUserPlaced then S.hud:SetUserPlaced(false) end
    end
    if ns.Boxes and ns.Boxes.AttachChrome then
        ns.Boxes.AttachChrome(S.hud, {
            ctx = "world", label = "War Table", crest = crest, fadeCompact = true,
            resize = { minW = HUD_MIN_W, maxW = HUD_MAX_W, minH = MinH, maxH = MaxH, onResize = ApplyWarTableDims },
            onCollapse = function() UpdateHUD() end,
            onHide = function()
                cfg.hudShown = false
                S.hud:Hide()
                UpdateHUD()
            end,
        })
    end
    S.hud.pve = ns.Screen and ns.Screen.PveTable() or false
    if ns.Boxes and ns.Boxes.Dims then
        local sw, sh = ns.Boxes.Dims(S.hud)
        if sw or sh then
            S.hud:SetSize(sw or HUD_DEF_W, sh or DefH())
            ApplyWarTableDims(sw, sh)
        else
            ApplyWarTableDims(HUD_DEF_W, DefH())
        end
    end
    local function Counter() if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end end
    S.hud:HookScript("OnShow", Counter)
    S.hud:HookScript("OnHide", Counter)
    S.hud:SetShown(cfg.hudShown and not (ns.HideWarTable and ns.HideWarTable() or S.inInstance))
end

---------------------------------------------------------------------------
-- The grudge button on the war table: 1-click toggle (add / forgive) when
-- targeting a player; with no target, whoever killed you last (add only).
-- Right-click opens the chronicle's Friends & Foes tab.
---------------------------------------------------------------------------

-- gbtn is forward-declared at the top of this file so ApplyWarTableDims sees it.

-- What a click would do now: "add" | "forgive" | "killer" | nil, full, short.
local function GrudgeAction()
    if UnitExists("target") and UnitIsPlayer("target") then
        local full, short = ns.FullName("target")
        if full and short ~= myName then
            return ns.Grudge.Get(full) and "forgive" or "add", full, short
        end
    end
    local k = ns.Grudge.LastKiller()
    if k then return "killer", k.full, ns.Grudge.Short(k.full) end
end

local SightRefresh, Rising
local function GrudgeButtonRefresh()
    SightRefresh()
    if not gbtn then return end
    local action = GrudgeAction()
    gbtn.icon:SetDesaturated(action == nil)
    gbtn.icon:SetAlpha(action == nil and 0.55 or 1)
    if action == "forgive" then gbtn.icon:SetVertexColor(1, 0.35, 0.25) else gbtn.icon:SetVertexColor(1, 1, 1) end
    if gbtn:IsMouseOver() and gbtn:GetScript("OnEnter") then gbtn:GetScript("OnEnter")(gbtn) end
end

---------------------------------------------------------------------------
-- 3.10: someone asks to be your ally. A panel under the war table until you
-- answer (where the table is even with the table switched off). Like the
-- request's chat line, it waits until you're out of combat and out of
-- instances. Decline is silent, as on the Allies page.
---------------------------------------------------------------------------

local askBox
local ASK_W, ASK_H = 210, 84

local function Asking()
    local sample = ns.Tour and ns.Tour.Sample("ally")   -- 3.10.2: the tour's
    if sample then return sample end
    local out = {}
    local A = ns.Allies
    if not A or not A.List then return out end
    for _, p in ipairs(A.List()) do if p.st == "req" then out[#out + 1] = p end end
    table.sort(out, function(x, y) return (x.at or 0) < (y.at or 0) end)
    return out
end

local function CreateAllyAsk()
    local f = CreateFrame("Button", "WarpathAllyAsk", UIParent, "BackdropTemplate")
    f:SetSize(ASK_W, ASK_H)
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    -- a social mark (the client's friend-request icon)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(24, 24)
    f.icon:SetPoint("TOPLEFT", 9, -8)
    if f.icon:SetTexture("Interface\\FriendsFrame\\UI-Toast-FriendRequestIcon") == false then
        f.icon:SetTexture(faction.crest)
        f.icon:SetTexCoord(0, 0.62, 0, 0.62)
    end
    local function Text(template, x, y, w)
        local fs = f:CreateFontString(nil, "ARTWORK", template)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetWidth(w)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    f.name = Text("GameFontNormal", 38, -8, 164)
    f.what = Text("GameFontHighlightSmall", 38, -23, 110)
    f.what:SetText("asks to be your ally")
    f.who = Text("GameFontHighlightSmall", 12, -38, 186)
    f.who:SetTextColor(0.63, 0.63, 0.63)
    f.more = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.more:SetPoint("TOPRIGHT", -12, -23)
    f.more:SetTextColor(0.63, 0.63, 0.63)
    local function Answer(label, w, point, x, fn)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(w, 20)
        b:SetPoint(point, x, 9)
        b:SetText(label)
        b:SetScript("OnClick", function()
            local p = f.p
            if not p then return end
            if p.sample then
                if f.sampleDone then return end
                f.sampleDone = true
                if f.accept then f.accept:Disable() end
                if f.decline then f.decline:Disable() end
                if fn == "Accept" then
                    f.what:SetText("|cff40ff60Now allies!|r")
                    f:SetBackdropBorderColor(0.3, 0.9, 0.45, 1)
                else
                    f.what:SetText("Declined.")
                end
                if ns.Tour and ns.Tour.OnSampleAction then
                    ns.Tour.OnSampleAction("ally", fn == "Accept" and "accepted" or "declined")
                end
                local delay = fn == "Accept" and 0.7 or 0.45
                C_Timer.After(delay, function()
                    if f.sampleDone and f.p and f.p.sample then
                        if ns.Boxes then ns.Boxes.Slide(f, false) else f:Hide() end
                    end
                end)
                return
            end
            local name = ns.Allies.NameOf(p)
            ns.Allies[fn](p)
            if name then Print(name .. (fn == "Accept" and " is your ally now." or " was declined. They aren't told.")) end
        end)
        return b
    end
    f.accept = Answer("Accept", 112, "BOTTOMLEFT", 10, "Accept")
    f.decline = Answer("Decline", 74, "BOTTOMRIGHT", -10, "Decline")
    f:SetScript("OnClick", function(self)
        if self.p and self.p.sample then
            if self.sampleDone then return end
            self:SetBackdropBorderColor(1, 0.92, 0.45, 1)
            C_Timer.After(0.25, function()
                if not self.sampleDone then self:SetBackdropBorderColor(1, 0.82, 0, 0.9) end
            end)
            return
        end
        ns.Allies.Open()
    end)
    f:SetScript("OnEnter", function(self)
        local p = self.p
        if not p then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine((ns.Allies.NameOf(p) or "?") .. " asks to be your ally", 1, 0.82, 0)
        GameTooltip:AddLine("Allies share their kills, deaths and enemy sightings with each other.", 1, 1, 1, true)
        GameTooltip:AddLine("Decline is silent: they aren't told.", 1, 1, 1, true)
        GameTooltip:AddLine("Click: open your allies", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)
    f:Hide()
    askBox = f
    if ns.Boxes then ns.Boxes.Register(f) end
end

local function AllyAskRefresh()
    local f = askBox
    if not f then return end
    local list = Asking()
    local busy = S.inInstance or (InCombatLockdown and InCombatLockdown()) or (ns.Screen and ns.Screen.HoldsAsks())
    local p = not busy and list[1] or nil
    if p and p.sample and f.sampleDone then return end
    f.sampleDone = nil
    f.what:SetText("asks to be your ally")
    if f.accept then f.accept:Enable() end
    if f.decline then f.decline:Enable() end
    f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    f.p = p
    if not p then
        if ns.Boxes then ns.Boxes.Slide(f, false) else f:Hide() end
        return
    end
    -- under the table; over it when there's no room
    if not (ns.Boxes and ns.Boxes.Place(f)) then
        local anchor = (ns.ActiveHUD and ns.ActiveHUD()) or S.hud
        local bottom = anchor and Bottom(anchor)
        f:ClearAllPoints()
        if bottom and bottom < ASK_H * K(f) + 6 then
            f:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 3 / K(f))
        elseif anchor then
            f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3 / K(f))
        end
    end
    if ns.Boxes then
        if f.slide and f.slide.dir == "in" then ns.Boxes.Placed(f) else ns.Boxes.Slide(f, true) end
    else
        f:Show()
    end
    local c = p.chars[p.main]
    if not c then for _, x in pairs(p.chars) do c = x break end end
    c = c or {}
    f.name:SetText(c.n or "?")
    local r, g, b = 1, 0.82, 0
    if c.k then r, g, b = ns.ClassColor(c.k) end
    f.name:SetTextColor(r, g, b)
    local who = ns.Foes.Describe(c.l, nil, c.k)
    local s = math.max(0, time() - (p.at or time()))
    local when = s < 60 and "just now" or s < 5400 and (math.floor(s / 60 + 0.5) .. " min ago") or ns.Ago(p.at)
    f.who:SetText((who ~= "" and (who .. ", ") or "") .. when)
    f.more:SetText(#list > 1 and ("+" .. (#list - 1) .. " more") or "")
    -- 3.10.2: a new request says so in the middle too (friendly: green)
    local key = tostring(p.main) .. ":" .. tostring(p.at)
    if key ~= f.cued then
        f.cued = key
        if not p.sample and ns.Overlay and ns.Overlay.Cue then
            ns.Overlay.Cue(ns.Overlay.Tone({ title = "Ally request", sub = (c.n or "Someone") .. " asks" .. ns.Overlay.ANSWER }, ns.Overlay.FRIENDLY))
        end
    end
    SightRefresh()      -- the sightings block docks under the lowest block
end
ns.AllyAskRefresh = AllyAskRefresh

---------------------------------------------------------------------------
-- 3.10 E2 "Who's out there", live (Joe 04:24Z Dec 19): the enemy players
-- the game shows you right now (a nameplate, your target, focus or
-- mouseover), in a block joined to the bottom of the column under the war
-- table (under the ally request when it shows). A
-- name joins the moment one is detected and goes the moment none is; the
-- block folds away when nobody's in view. Click a name to target them.
--
-- Targeting needs the game's own buttons (SecureActionButtonTemplate, a
-- "/targetexact" macro), laid invisibly over each row, and the game lets an
-- addon set or move those only out of combat. So:
--   * out of combat every row is clickable the moment it shows;
--   * rows keep their places (a new name takes a free row, never pushes
--     the others down), so a row never changes under the mouse;
--   * in a fight a row keeps the name it was set for; a name that arrives
--     mid-fight shows at once in a free row, and becomes clickable when the
--     fight ends; the block holds still while any row is clickable.
---------------------------------------------------------------------------

local seenBox
local SEEN_ROWS, SEEN_W, SEEN_TICK = 3, HUD_W, 0.25
local GRACE, HEAT_GRACE = 25, 15
local GREY = "|cffa1a1a1"

local live = {}        -- full -> { full, short, class, lv, at, seenAt, inView, via }
local slots = {}       -- row -> full shown there
local armed = {}       -- row -> full its target button was set for (nil: unset)
local liveSeq = 0
local pin              -- in a fight with armed rows: the block's top-left, held

-- Someone to look out for: a held grudge, or whoever killed you in the last
-- hour of blood and hasn't fallen since (Grudge.Killer).
local function Wanted(s)
    if s.sample then return s.killed ~= nil end
    local k = ns.Grudge.Killer(s.full)
    return ns.Grudge.Get(s.full) ~= nil or (k ~= nil and not k.paid)
end

local function Locked() return (InCombatLockdown and InCombatLockdown()) and true or false end

-- One unit as the live list reads it: a living enemy player, or nil.
-- Also returns deadFull when the unit is a known-dead enemy player (so grace prunes immediately).
local function ReadLive(unit)
    if not ns.Foes.Safe(UnitExists, unit) then return end
    local isDead = ns.Foes.Safe(UnitIsDeadOrGhost, unit) == true
    local full, short, class, hostile = ns.Foes.Read(unit)
    if not full or hostile ~= true then return end
    if ns.Grudge.OwnSide and ns.Grudge.OwnSide(unit) then return end   -- a duel isn't an enemy nearby
    if isDead then return nil, nil, nil, nil, full end
    local known = ns.Foes.info[full]   -- Foes.Read just noted it; hidden mid-fight, the last level read stands
    return full, short, class, known and known.lv
end

local VIA_RANK = { plate = 3, direct = 3, group = 2, indirect = 1 }
-- Everyone in view now: full -> { short, class, lv, via }, deadSet.
local function Detect(skip)
    local sample = ns.Tour and ns.Tour.Sample("nearby")   -- 3.10.2: the tour's SAMPLE names
    if sample then
        local out = {}
        for full, f in pairs(sample) do out[full] = { short = f.short, class = f.class, lv = f.lv, via = "plate", sample = true, killed = f.killed } end
        return out, {}
    end
    local found, dead = {}, {}
    local function Add(unit, via)
        if unit == skip then return end
        local full, short, class, lv, deadFull = ReadLive(unit)
        if deadFull then dead[deadFull] = true return end
        if not full then return end
        local f = found[full]
        if not f then
            found[full] = { short = short, class = class, lv = lv, via = via }
        else
            f.class, f.lv = f.class or class, f.lv or lv
            if (VIA_RANK[via] or 0) > (VIA_RANK[f.via] or 0) then f.via = via end
        end
    end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
        for _, plate in ipairs(plates) do
            local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if type(unit) == "string" then
                Add(unit, "plate")
                Add(unit .. "target", "indirect")
            end
        end
    end
    Add("target", "direct")
    Add("focus", "direct")
    Add("mouseover", "direct")
    Add("targettarget", "indirect")
    Add("focustarget", "indirect")
    Add("mouseovertarget", "indirect")
    Add("pettarget", "indirect")
    for i = 1, 4 do Add("party" .. i .. "target", "group") end
    if IsInRaid and ns.Foes.Safe(IsInRaid) then
        for i = 1, 40 do Add("raid" .. i .. "target", "group") end
    end
    -- neutral towns keep no sightings (Record.lua); only a mark or your killer shows there
    if next(found) and ns.InNeutralTown and ns.InNeutralTown() then
        for full in pairs(found) do
            if not Wanted({ full = full }) then found[full] = nil end
        end
    end
    return found, dead
end

-- Grace decay: units leaving view dim as inView=false for GRACE (25s), sorted
-- below live entries (whoever is wanted always floats first), pruned on death or expiry.
-- Zero chat output on pan/decay.
local function Arrange(found, dead)
    local now = GetTime()
    dead = dead or {}
    local inSample = (ns.Tour and ns.Tour.Sample("nearby")) ~= nil
    for full in pairs(live) do
        local l = live[full]
        if dead[full] or (l.sample and not inSample) then
            live[full] = nil
        elseif not found[full] then
            l.inView = false
            if now - (l.seenAt or now) >= GRACE then live[full] = nil end
        end
    end
    for full, f in pairs(found) do
        local l = live[full]
        if not l then
            liveSeq = liveSeq + 1
            live[full] = { full = full, short = f.short, class = f.class, lv = f.lv,
                at = liveSeq, seenAt = now, inView = true, via = f.via, sample = f.sample, killed = f.killed }
        else
            l.class, l.lv = f.class or l.class, f.lv or l.lv
            l.seenAt, l.inView, l.via, l.sample = now, true, f.via, f.sample
        end
    end
    local locked = Locked()
    local placed = {}
    for i = 1, SEEN_ROWS do
        if slots[i] and not live[slots[i]] then slots[i] = nil end
        if slots[i] then placed[slots[i]] = true end
    end
    -- out of a fight, repack slots sorted by wanted > inView > arrival
    if not locked then
        local all = {}
        for _, l in pairs(live) do all[#all + 1] = l end
        table.sort(all, function(a, b)
            local ga, gb = Wanted(a) and 1 or 0, Wanted(b) and 1 or 0
            if ga ~= gb then return ga > gb end
            local va, vb = a.inView and 1 or 0, b.inView and 1 or 0
            if va ~= vb then return va > vb end
            return a.at < b.at
        end)
        for i = 1, SEEN_ROWS do slots[i] = all[i] and all[i].full or nil end
        return all
    end
    local waiting = {}
    for full, l in pairs(live) do if not placed[full] then waiting[#waiting + 1] = l end end
    table.sort(waiting, function(a, b)
        local ga, gb = Wanted(a) and 1 or 0, Wanted(b) and 1 or 0
        if ga ~= gb then return ga > gb end
        local va, vb = a.inView and 1 or 0, b.inView and 1 or 0
        if va ~= vb then return va > vb end
        return a.at < b.at
    end)
    for _, l in ipairs(waiting) do
        for i = 1, SEEN_ROWS do
            if not slots[i] and armed[i] == l.full then slots[i] = l.full placed[l.full] = true break end
        end
    end
    for _, l in ipairs(waiting) do
        if not placed[l.full] then
            for i = 1, SEEN_ROWS do
                if not slots[i] and armed[i] == nil then
                    slots[i] = l.full
                    placed[l.full] = true
                    break
                end
            end
        end
    end
    local list = {}
    for i = 1, SEEN_ROWS do if slots[i] then list[#list + 1] = live[slots[i]] end end
    for _, l in ipairs(waiting) do if not placed[l.full] then list[#list + 1] = l end end
    return list
end

local function HeatCount()
    local now, n = GetTime(), 0
    for _, l in pairs(live) do
        if l.inView or (now - (l.seenAt or now) < HEAT_GRACE) then n = n + 1 end
    end
    return n
end

-- The name a /targetexact macro wants: on Forever (no realms: empty
-- GetNormalizedRealmName()), UnitFullName returns (first, last), so l.full is
-- "First-Last" while the targetable player name is "First Last". On realmed
-- clients, keep "Name-Realm" for cross-realm players and bare name for same-realm.
local function TargetName(l)
    local mine = GetNormalizedRealmName and GetNormalizedRealmName()
    if not mine or mine == "" then
        return (ns.DisplayName and ns.DisplayName(l.full)) or l.short or l.full
    end
    local realm = l.full:match("%-([^%-]*)$")
    if l.short and (not realm or realm == "" or realm == mine) then return l.short end
    return l.full
end

-- "killed you" (and how often) while the hour runs, "avenged" once they've
-- fallen, else "grudge" for one you marked.
local function Tag(s)
    local k = s.sample and s.killed and { n = s.killed } or not s.sample and ns.Grudge.Killer(s.full)
    if k and k.paid then return "|cff40c040avenged|r" end
    if k then return "|cffdb422ekilled you" .. (k.n == 2 and " twice" or k.n > 2 and (" " .. k.n .. " times") or "") .. "|r" end
    if ns.Grudge.Get(s.full) then return "|cffdb422egrudge|r" end
end

-- bare: the first name only, for a line whose tag would run off its row
-- level: their level first, as the block shows it ("??" when far above you,
-- nothing when it was never read); the hover list has it in Describe
local function SeenLine(s, bare, level)
    local name = ns.DisplayName(s.full) or "Someone"
    if bare then name = name:match("^%S+") or name end
    local r, g, b = 1, 0.82, 0
    if s.class then r, g, b = ns.ClassColor(s.class) end
    local k = s.inView == false and 0.55 or 1.0
    local text = ("|cff%02x%02x%02x%s|r"):format(r * 255 * k, g * 255 * k, b * 255 * k, name)
    if level and s.lv then
        local v = math.floor(0xa0 * k)
        text = ("|cff%02x%02x%02x%s|r "):format(v, v, v, ns.Foes.Describe(s.lv)) .. text
    end
    local mark = Tag(s)
    if mark then text = text .. " " .. mark end
    if s.inView ~= false and s.via == "group" then text = text .. " " .. GREY .. "· party|r" end
    local age = s.inView == false and (math.max(0, math.floor(GetTime() - (s.seenAt or GetTime()))) .. "s") or ""
    return text, ns.Foes.Describe(s.lv, nil, s.class), age
end

-- the hover list: everyone in view, level and class beside each (AD 18:59Z)
local function SeenTip(owner, row)
    local f = seenBox
    local list = f and f:IsShown() and f.list
    if not list or #list == 0 then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(f.title:GetText(), 1, 0.5, 0.1)
    for _, s in ipairs(list) do
        local text, what = SeenLine(s)
        GameTooltip:AddLine(text .. (what ~= "" and ("  " .. GREY .. what .. "|r") or ""), 1, 1, 1)
    end
    if row then
        if f.sample and slots[row] then
            GameTooltip:AddLine("Click to target " .. ns.DisplayName(slots[row]) .. " (sample)", 0.63, 0.63, 0.63)
        elseif armed[row] and armed[row] == slots[row] then
            GameTooltip:AddLine("Click to target " .. ns.DisplayName(slots[row]), 0.63, 0.63, 0.63)
        elseif slots[row] then
            GameTooltip:AddLine("You can click to target once this fight ends", 0.63, 0.63, 0.63)
        end
    else
        GameTooltip:AddLine("Click a name to target them", 0.63, 0.63, 0.63)
    end
    GameTooltip:Show()
end

-- The invisible target buttons, one a row (made out of combat).
local function RowButton(i)
    local f = seenBox
    f.btn = f.btn or {}
    if f.btn[i] or Locked() then return f.btn[i] end
    local b = CreateFrame("Button", "WarpathSightingsTarget" .. i, UIParent, "SecureActionButtonTemplate")
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "")
    b:SetAttribute("useOnKeyDown", false)
    b:RegisterForClicks("LeftButtonUp")
    b:SetFrameStrata(f:GetFrameStrata() or "MEDIUM")
    b:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetColorTexture(1, 0.82, 0, 0.12)
    hl:SetAllPoints()
    b:SetScript("OnEnter", function(self) SeenTip(self, i) end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    f.btn[i] = b
    return b
end

-- Lightweight non-secure clickable rows used only during the tour sample so
-- clicking a fake enemy shows the sample target frame without running /targetexact.
local function SampleRowButton(i)
    local f = seenBox
    f.sampleBtn = f.sampleBtn or {}
    if f.sampleBtn[i] then return f.sampleBtn[i] end
    local b = CreateFrame("Button", "WarpathSightingsSample" .. i, f)
    b:SetFrameLevel((f:GetFrameLevel() or 1) + 6)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetColorTexture(1, 0.82, 0, 0.14)
    hl:SetAllPoints()
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function()
        local full = f.sample and slots[i]
        local info = full and live[full]
        if full and info and ns.Tour and ns.Tour.ShowFakeTarget then
            ns.Tour.ShowFakeTarget(full, info)
        end
    end)
    b:SetScript("OnEnter", function(self) SeenTip(self, i) end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    f.sampleBtn[i] = b
    return b
end

-- Set and place every row's button for the block as it shows now. Out of
-- combat only; the fight's end runs it again.
local function SyncTargets()
    local f = seenBox
    if not f then return end
    f.sample = (ns.Tour and ns.Tour.Sample("nearby")) and true or nil   -- a tour sample: no real /targetexact
    local bw = (f.GetWidth and f:GetWidth()) or SEEN_W
    for i = 1, SEEN_ROWS do
        local sb = SampleRowButton(i)
        if sb then
            if f:IsShown() and f.sample and slots[i] then
                sb:ClearAllPoints()
                sb:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -26 - (i - 1) * 15)
                sb:SetSize(math.max(20, bw - 12), 15)
                sb:Show()
            else
                sb:Hide()
            end
        end
    end
    if Locked() then return end
    local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local l, t = f:GetLeft(), f:GetTop()
    -- 3.10.2: while it slides, the buttons go where it's headed
    if type(l) == "number" and ns.Boxes then l = l - ns.Boxes.SlideDx(f) end
    for i = 1, SEEN_ROWS do
        local b = RowButton(i)
        local full = f:IsShown() and not f.sample and slots[i] or nil
        if b and full and type(l) == "number" and type(t) == "number" then
            local m = "/targetexact " .. TargetName(live[full])
            if b:GetAttribute("macrotext") ~= m then b:SetAttribute("macrotext", m) end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (l + 6) * k, (t - 26 - (i - 1) * 15) * k)
            b:SetSize((bw - 12) * k, 15 * k)
            b:Show()
            armed[i] = full
        elseif b then
            b:SetAttribute("macrotext", "")
            b:Hide()
            armed[i] = nil
        end
    end
end

-- the war table's "N enemies nearby" line counts the block's way
function SeenNearby() return seenBox and seenBox.list or {} end

local function CreateSightings()
    local f = CreateFrame("Frame", "WarpathSightings", UIParent, "BackdropTemplate")
    f:SetSize(SEEN_W, 60)
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetTextColor(1, 0.5, 0.1)
    f.rows = {}
    for i = 1, SEEN_ROWS + 1 do
        local who = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        who:SetPoint("TOPLEFT", 12, -28 - (i - 1) * 15)
        who:SetWidth(SEEN_W - 44)
        who:SetJustifyH("LEFT")
        who:SetWordWrap(false)
        local age = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        age:SetPoint("TOPRIGHT", -12, -28 - (i - 1) * 15)
        age:SetJustifyH("RIGHT")
        age:SetTextColor(0.63, 0.63, 0.63)
        f.rows[i] = { who = who, age = age }
    end
    f.list = {}
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self) SeenTip(self) end)
    f:SetScript("OnLeave", GameTooltip_Hide)
    f:Hide()
    seenBox = f
    ns.Sightings = f
    for i = 1, SEEN_ROWS do RowButton(i) end
    if ns.Boxes then ns.Boxes.Register(f, { secure = true }) end
end

---------------------------------------------------------------------------
-- The one heat rule for the war table's border (A4 + B2 + E2, Joe 05:57Z
-- Dec 18; colours and the 2 px red from the art director, 18:59Z Dec 17):
--   red    a grudge or your killer in sight, 5+ enemies seen nearby, or dangerous ground
--   orange 2-4 enemies seen nearby, or contested ground
--   gold   otherwise
-- The sightings block wears the same heat, so the two read as one warning.
-- Red is drawn 2 px: the border plus a 1 px rim inside it at inset 4.
---------------------------------------------------------------------------

local HEAT_RED, HEAT_ORANGE, GOLD_EDGE = { 0.78, 0.20, 0.14, 0.85 }, { 1, 0.5, 0.1, 0.9 }, { 1, 0.82, 0, 0.9 }

local function Rim(f)
    if f.heatRim then return f.heatRim end
    local r = {}
    for i = 1, 4 do r[i] = f:CreateTexture(nil, "BORDER") end
    r[1]:SetPoint("TOPLEFT", 4, -4) r[1]:SetPoint("TOPRIGHT", -4, -4) r[1]:SetHeight(1)
    r[2]:SetPoint("BOTTOMLEFT", 4, 4) r[2]:SetPoint("BOTTOMRIGHT", -4, 4) r[2]:SetHeight(1)
    r[3]:SetPoint("TOPLEFT", 4, -4) r[3]:SetPoint("BOTTOMLEFT", 4, 4) r[3]:SetWidth(1)
    r[4]:SetPoint("TOPRIGHT", -4, -4) r[4]:SetPoint("BOTTOMRIGHT", -4, 4) r[4]:SetWidth(1)
    f.heatRim = r
    return r
end

-- heat: 0 gold, 1 orange, 2 red
local function Heat(f, heat)
    local c = heat >= 2 and HEAT_RED or heat == 1 and HEAT_ORANGE or GOLD_EDGE
    f:SetBackdropBorderColor(c[1], c[2], c[3], c[4])
    for _, t in ipairs(Rim(f)) do
        t:SetColorTexture(HEAT_RED[1], HEAT_RED[2], HEAT_RED[3], 0.35)
        t:SetShown(heat >= 2)
    end
end

local function WantedNear()
    local now = GetTime()
    for _, l in pairs(live) do
        if (l.inView or now - (l.seenAt or now) < HEAT_GRACE) and Wanted(l) then return true end
    end
    return false
end

-- n: enemies seen nearby (by name); the ground comes from UpdateHUD
local function HeatLevel(n)
    local ground = S.hud and S.hud.ground
    if WantedNear() or n >= 5 or ground == "danger" then return 2 end
    if n >= 2 or ground == "contested" then return 1 end
    return 0
end
ns.HeatLevel = HeatLevel

-- The lowest block of the column under the war table (the ally request),
-- or the table itself; nil-safe on frames that haven't been placed yet.
local function ColumnBottom()
    local low, lowB = S.hud, Bottom(S.hud)
    local hudB = lowB
    for _, b in ipairs({ askBox }) do
        if b and b:IsShown() and b.phase ~= "out" and (not ns.Boxes or ns.Boxes.Joined(b)) then
            local top, bot = Top(b), Bottom(b)
            if top and bot and hudB and top <= hudB + 0.5 and (not lowB or bot < lowB) then low, lowB = b, bot end
        end
    end
    return low, lowB
end

-- the war table's line under the zone: who's here now, else the ground
local function NearbyRow(n)
    local row = S.hud and S.hud.rows and S.hud.rows[6]
    if not row or not S.hud.zoneMap then return end
    local ground = S.hud.ground
    if n > 0 then
        row:SetText(("|cffff8000%d enem%s nearby|r"):format(n, n == 1 and "y" or "ies"))
    elseif ground == "danger" then
        row:SetText("|cffff4030Dangerous ground nearby|r")
    elseif ground == "contested" then
        row:SetText("|cffff9f29Contested ground nearby|r")
    else
        row:SetText("|cff808080No enemies nearby|r")
    end
end

-- 3.10.2 centre cue (Joe 00:37Z Dec 20): only when the enemies' heat rises
-- a level, orange at 2-4, red at 5+ or with a grudge among them, never on
-- every change. A level counts as risen again only once nobody's been in
-- view for RISE_RESET s, so names flickering in and out don't repeat it.
local RISE_RESET = 20
local peak, quietSince = 0, nil
function Rising(list)
    if ns.Tour and ns.Tour.Sample("nearby") then return end   -- the tour's SAMPLE names aren't news
    local n, grudge = #list, false
    for _, s in ipairs(list) do if ns.Grudge.Get(s.full) then grudge = true end end
    local lvl = (n >= 5 or (n > 0 and grudge)) and 2 or n >= 2 and 1 or 0
    local now = GetTime()
    if n == 0 then
        quietSince = quietSince or now
        if now - quietSince >= RISE_RESET then peak = 0 end
        return
    end
    quietSince = nil
    if lvl <= peak then return end
    peak = lvl
    -- a grudge among fewer than 5: "GRUDGE SIGHTED" (Grudge.lua) already says it
    if grudge and n < 5 then return end
    if not (ns.Overlay and ns.Overlay.Cue) then return end
    local names = {}
    for i = 1, math.min(3, n) do names[i] = ns.DisplayName(list[i].full) or "?" end
    local sub = table.concat(names, ", ") .. (n > 3 and ("  +" .. (n - 3) .. " more") or "")
    ns.Overlay.Cue(ns.Overlay.Tone({ title = n == 1 and "1 ENEMY NEARBY" or (n .. " ENEMIES NEARBY"), sub = sub }, ns.Overlay.HOSTILE))
end
ns.HudRising = Rising

local lastSig
local function Sig(found)
    local k = {}
    for full, f in pairs(found) do k[#k + 1] = full .. ":" .. (f.lv or "") end   -- a level read late redraws too
    table.sort(k)
    return table.concat(k, "\n")
end

-- skip: a nameplate on its way out (NAME_PLATE_UNIT_REMOVED fires before it goes)
function SightRefresh(skip)
    local f = seenBox
    if not f or not S.hud then return end
    local mapID = C_Map.GetBestMapForUnit("player")
    local on = S.hud:IsShown() and mapID and not Secret(mapID) and not S.inInstance
    local found, dead = {}, {}
    if on then
        found, dead = Detect(skip)
    else
        live, slots = {}, {}
    end
    lastSig = Sig(found)
    local list = Arrange(found, dead)
    f.list = list
    local n = #list
    local heat = HeatLevel(HeatCount())
    Heat(S.hud, heat)
    Heat(f, heat)
    NearbyRow(n)
    Rising(list)
    if n == 0 then
        if ns.Boxes then ns.Boxes.Slide(f, false) else f:Hide() end
        SyncTargets()
        if GameTooltip:IsOwned(f) then GameTooltip:Hide() end
        return
    end
    f.title:SetText(n == 1 and "1 enemy nearby" or (n .. " enemies nearby"))
    local last, inRows = 0, 0
    for i = 1, SEEN_ROWS do
        local s = slots[i] and live[slots[i]]
        if s then
            local line, _, age = SeenLine(s, nil, true)
            local who = f.rows[i].who
            who:SetText(line)
            if Tag(s) and (who:GetStringWidth() or 0) > (who:GetWidth() or 0) then who:SetText((SeenLine(s, true, true))) end
            if f.rows[i].age then f.rows[i].age:SetText(age or "") end
            last, inRows = i, inRows + 1
        else
            f.rows[i].who:SetText("")
            if f.rows[i].age then f.rows[i].age:SetText("") end
        end
    end
    local more = n - inRows
    f.rows[SEEN_ROWS + 1].who:SetText(more > 0 and (GREY .. "+" .. more .. " more (hover for all)|r") or "")
    if f.rows[SEEN_ROWS + 1].age then f.rows[SEEN_ROWS + 1].age:SetText("") end
    local lines = more > 0 and (SEEN_ROWS + 1) or last
    local h = 28 + lines * 15 + 6
    if not (pin and Locked()) then
        local w = (S.hud.curW or (S.hud.GetWidth and S.hud:GetWidth()) or HUD_W)
        if not Locked() then
            f:SetWidth(w)
            for i = 1, SEEN_ROWS + 1 do
                if f.rows[i] and f.rows[i].who then f.rows[i].who:SetWidth(math.max(60, w - 44)) end
            end
        end
    end
    f:SetHeight(h)
    if pin and Locked() then
        -- a fight with clickable rows: the block holds still over its buttons
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pin[1], pin[2])
    elseif ns.Boxes and ns.Boxes.Place(f) then
        -- 3.11: moved, it stays where you put it
    else
        -- joined to the bottom of the column (6b modular blocks); over the table when there's no room
        local low, bottom = ColumnBottom()
        f:ClearAllPoints()
        if bottom and bottom < h * K(f) + 6 then
            f:SetPoint("BOTTOMLEFT", S.hud, "TOPLEFT", 0, 0)
        else
            f:SetPoint("TOPLEFT", low, "BOTTOMLEFT", 0, 0)
        end
    end
    if ns.Boxes then
        if f.slide and f.slide.dir == "in" then ns.Boxes.Placed(f) else ns.Boxes.Slide(f, true) end
    else
        f:Show()
    end
    SyncTargets()
    -- the tooltip follows the list while it's open
    local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
    if owner == f then SeenTip(f) else
        for i = 1, SEEN_ROWS do if owner and owner == (f.btn and f.btn[i]) then SeenTip(owner, i) end end
    end
    if ns.Gesture and ns.Gesture.Redock then ns.Gesture.Redock() end
end

-- What makes the list live: every way the game shows or stops showing an
-- enemy fires a refresh, and a quick tick catches the ones no event names
-- (a mouseover ending, someone dying, a stealth). The tick only redraws
-- when who's in view has changed.
do
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
        "UPDATE_MOUSEOVER_UNIT", "PLAYER_FOCUS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        ev:RegisterEvent(e)
    end
    ev:SetScript("OnEvent", function(_, e, unit)
        if not seenBox or not S.ready then return end
        if e == "PLAYER_REGEN_DISABLED" then
            -- still allowed here: set the buttons once more, then hold the block over them
            pin = nil
            SightRefresh()
            local any = false
            for i = 1, SEEN_ROWS do if armed[i] then any = true end end
            local l, t = seenBox:GetLeft(), seenBox:GetTop()
            if type(l) == "number" and ns.Boxes then l = l - ns.Boxes.SlideDx(seenBox) end
            if any and seenBox:IsShown() and type(l) == "number" and type(t) == "number" then pin = { l, t } end
        elseif e == "PLAYER_REGEN_ENABLED" then
            pin = nil
            SightRefresh()
        else
            SightRefresh(e == "NAME_PLATE_UNIT_REMOVED" and unit or nil)
        end
    end)
    local acc = 0
    ev:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < SEEN_TICK then return end
        acc = 0
        if not seenBox or not S.ready or not S.hud then return end
        local mapID = C_Map.GetBestMapForUnit("player")
        local on = S.hud:IsShown() and mapID and not Secret(mapID) and not S.inInstance
        local hasGrace = false
        for _, l in pairs(live) do if l.inView == false then hasGrace = true break end end
        if hasGrace or Sig(on and Detect() or {}) ~= lastSig then SightRefresh() end
    end)
    ns.SightingsDriver = ev
end

-- Nameplate reach (Joe 19:51Z Dec 19: "the range of the nearby is way
-- short"). The list above sees an enemy only through a nameplate (or your
-- target, focus, mouseover), and this client blocks the combat log, so the
-- game's nameplate range is how far the war table can see. Its default is
-- 20 yards. With plateReach on, raise it as far as the client allows (it
-- clamps anything higher), keeping the player's own value to put back when
-- the switch goes off. CVars can't change in a fight: wait for its end.
local REACH_CVAR, REACH = "nameplateMaxDistance", 60
local reachWait
function ns.PlateReach()
    if not cfg or not GetCVar or not SetCVar then return end
    if Locked() then reachWait = true return end
    reachWait = nil
    local now = tonumber(GetCVar(REACH_CVAR))
    if cfg.plateReach then
        if now and now >= REACH then return end
        if cfg.plateWas == nil then cfg.plateWas = now or false end
        pcall(SetCVar, REACH_CVAR, REACH)
    elseif cfg.plateWas ~= nil then
        local was = cfg.plateWas
        cfg.plateWas = nil
        if was then pcall(SetCVar, REACH_CVAR, was)
        elseif GetCVarDefault then pcall(SetCVar, REACH_CVAR, GetCVarDefault(REACH_CVAR)) end
    end
end
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, e)
        if e == "PLAYER_ENTERING_WORLD" or reachWait then ns.PlateReach() end
    end)
end

-- 3.10: the gesture's border flash returns through the heat rule, and the
-- mug blocks dock again under the column (Gesture.lua)
ns.SightRefresh = function() SightRefresh() end

function ns.CreateGrudgeButton(hud)
    CreateAllyAsk()
    CreateSightings()
    gbtn = CreateFrame("Button", nil, hud)
    gbtn:SetSize(24, 24)
    gbtn:SetPoint("TOPRIGHT", -12, -123)
    gbtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local edge = gbtn:CreateTexture(nil, "BACKGROUND")
    edge:SetColorTexture(1, 0.82, 0, 0.6)
    edge:SetAllPoints()
    local bg = gbtn:CreateTexture(nil, "BORDER")
    bg:SetColorTexture(0.08, 0.04, 0.02, 1)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    gbtn.icon = gbtn:CreateTexture(nil, "ARTWORK")
    gbtn.icon:SetTexture(C.TEX_SKULL)
    gbtn.icon:SetPoint("TOPLEFT", 3, -3)
    gbtn.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    local hl = gbtn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetColorTexture(1, 0.82, 0, 0.18)
    hl:SetAllPoints()
    gbtn:SetScript("OnClick", function(_, button)
        if ns.Tour and ns.Tour.OnInteract then ns.Tour.OnInteract("grudgebtn") end
        if button == "RightButton" then ns.Chronicle.Open(false, "grudges") return end
        local action, full, short = GrudgeAction()
        if action == "add" then
            ns.Grudge.Add(full)
        elseif action == "forgive" then
            ns.Grudge.Forgive(full)
        elseif action == "killer" then
            ns.Grudge.Add(full)
        else
            Print("target a player to hold a grudge against them. Right-click the skull to see your fights.")
        end
        GrudgeButtonRefresh()
    end)
    gbtn:SetScript("OnEnter", function(self)
        if ns.Boxes and ns.Boxes.Hover then ns.Boxes.Hover(hud) end
        if ns.Tour and ns.Tour.OnInteract then ns.Tour.OnInteract("grudgebtn") end
        local action, _, short = GrudgeAction()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if action == "add" then
            GameTooltip:AddLine("Hold a grudge against " .. short .. " · Click to add", 1, 0.3, 0.2)
        elseif action == "forgive" then
            GameTooltip:AddLine("Holding a grudge against " .. short .. " · Click to forgive", 1, 0.3, 0.2)
        elseif action == "killer" then
            GameTooltip:AddLine("Hold a grudge against " .. short .. " (last killed you)", 1, 0.3, 0.2)
        else
            GameTooltip:AddLine("Friends & Foes", 1, 0.82, 0)
            GameTooltip:AddLine("Target a player, then click to hold a grudge.", 1, 1, 1)
        end
        GameTooltip:AddLine("Right-click: open Friends & Foes", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    gbtn:SetScript("OnLeave", function()
        if ns.Boxes and ns.Boxes.Unhover then ns.Boxes.Unhover(hud) end
        GameTooltip_Hide()
    end)
    hud.grudgeBtn = gbtn
    GrudgeButtonRefresh()
end

ns.GrudgeButtonRefresh = GrudgeButtonRefresh

-- 3.10 concept A3: everyone's part in a zone, one entry per player:
-- { name, classToken or nil, kills, deaths }, most fighting first, this
-- character left out (the "You" line). nil with guild sharing and allies
-- both off.
-- 3.10.1 (Joe's Stranglethorn report): read from the war log, the same
-- figures as the Ledger's lands (LedgerCircle "all": guildmates, allies
-- and your other characters, synced even while you were away). Before,
-- this counted only the pins this character heard live (z.gmarks), so the
-- HUD said 7:7 where the Ledger said 115:53. The pins are the fallback
-- while the log is off or not open yet.
local rosterClass, rosterAt = {}, -1000
local function ClassOf(name)
    if GetTime() - rosterAt > 60 and GetNumGuildMembers and GetGuildRosterInfo then
        rosterAt, rosterClass = GetTime(), {}
        for i = 1, GetNumGuildMembers() or 0 do
            local ok, full, _, _, _, _, _, _, _, _, _, token = pcall(GetGuildRosterInfo, i)
            if ok and full then rosterClass[(full:gsub("%-.*", ""))] = token end
        end
    end
    local token = rosterClass[(name or ""):gsub("%-.*", "")]
    if token or not (name and ns.Allies and ns.Allies.Player and ns.Log) then return token end
    -- an ally outside the guild
    local k = ns.Log.Norm(name)
    local p = ns.Allies.Player(k)
    return p and p.chars[k].k
end
ns.MateClass = ClassOf

-- The circles' figures, read at most every 30 s (a rebuild decodes the
-- whole log; LedgerCircle caches it until the log changes).
local circleS, circleAt = nil, -1000
local function CircleData()
    if GetTime() - circleAt >= 30 then
        circleAt = GetTime()
        local LC = ns.LedgerCircle
        local ok, s = false, nil
        if LC then ok, s = pcall(LC.Data, "all") end
        circleS = ok and s or nil
    end
    return circleS
end

local function SortShare(list)
    table.sort(list, function(a, b)
        if a[3] + a[4] ~= b[3] + b[4] then return a[3] + a[4] > b[3] + b[4] end
        return a[1] < b[1]
    end)
    return list
end
ns.SortShare = SortShare                 -- the Ledger's lands list players in the same order

function ns.ZoneShare(mapID)
    local guild, allies = cfg.share, ns.Allies and ns.Allies.On and ns.Allies.On()
    if not (guild or allies) then return nil end
    local list = {}
    local s = mapID and CircleData()
    if s then
        local IsMine = ns.Log and ns.Log.IsMine
        for name, r in pairs(s.landWho and s.landWho[mapID] or {}) do
            if not (IsMine and IsMine(name)) and r[3] + r[4] > 0 then
                list[#list + 1] = { r[1], r[2] or ClassOf(r[1]), r[3], r[4] }
            end
        end
        return SortShare(list)
    end
    local z = mapID and db.maps[mapID]
    local by = {}
    for _, g in ipairs(z and z.gmarks or {}) do
        if (g.kind == "K" or g.kind == "D") and g.from and (g.al and allies or (not g.al and guild and (not ns.FromGuild or ns.FromGuild(g)))) then
            local c = by[g.from]
            if not c then
                c = { g.from, g.sc or ClassOf(g.full or g.from), 0, 0 }
                by[g.from] = c
                list[#list + 1] = c
            end
            if g.kind == "K" then c[3] = c[3] + 1 else c[4] = c[4] + 1 end
        end
    end
    return SortShare(list)
end

local function ClassName(name, token)
    local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    return c and ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, name) or name
end

-- Hovering the zone rows: one line per contributor, you first, then the top
-- of the rest ("and 4 more").
function ns.CampaignTip(owner)
    local c = db.campaign
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine("This campaign", 1, 0.82, 0)
    GameTooltip:AddLine("Your play since your last two-hour break.", 1, 1, 1)
    GameTooltip:AddLine(S.hud and S.hud.pve and "Quests, creatures and miles count from its start."
        or "Kills, deaths, streak and miles count from its start.", 1, 1, 1)
    if c and c.start then
        local m = math.floor((time() - c.start) / 60)
        GameTooltip:AddLine(("Started %s ago"):format(m >= 60 and (math.floor(m / 60) .. "h " .. (m % 60) .. "m") or (m .. " min")), 0.63, 0.63, 0.63)
    end
    GameTooltip:AddLine("It ends after two hours away.", 0.63, 0.63, 0.63)
    GameTooltip:Show()
end

function ns.ZoneShareTip(owner)
    local mapID = S.hud and S.hud.zoneMap
    if not mapID then return end
    local z = db.maps[mapID]
    if S.hud.pve then
        local land = db.zstat and db.zstat[mapID] or {}
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:AddLine(MapName(mapID) .. ", all time", 1, 0.82, 0)
        local function Row(label, v) if v then GameTooltip:AddDoubleLine(label, v, 0.82, 0.78, 0.70, 1, 1, 1) end end
        local function Some(n) return n and n > 0 and tostring(n) or nil end
        Row("Quests", tostring(land.quests or 0))
        Row("Creatures", tostring(land.mobs or 0))
        Row("Levels", Some(land.lvls))
        Row("Dungeon runs", Some(land.runs))
        if (land.gold or 0) > 0 and ns.HudInstance and ns.HudInstance.Coins then Row("Gold", ns.HudInstance.Coins(land.gold)) end
        Row("Miles", z and (z.yards or 0) > 0 and ("%.1f"):format(z.yards / 1760) or nil)
        local k, d = z and z.kills or 0, z and z.pdeaths or 0
        if k + d > 0 then Row("Players", ("|cff40ff40%d|r : |cffff4030%d|r"):format(k, d)) end
        GameTooltip:AddLine("Click: My Travels", 0.63, 0.63, 0.63)
        GameTooltip:Show()
        return
    end
    local share = ns.ZoneShare(mapID)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(share and (MapName(mapID) .. ", everyone's fighting") or MapName(mapID), 1, 0.82, 0)
    local function Line(name, token, k, d)
        GameTooltip:AddDoubleLine(ClassName(name, token),
            ("|cff40ff40%d|r : |cffff4030%d|r"):format(k, d), 1, 1, 1, 1, 1, 1)
    end
    local lit = S.hud.standLit
    if lit then
        local W = { "Losing here: more deaths than kills", "Close here: kills and deaths about even", "Winning here: more kills than deaths" }
        local c = S.hud.stand[lit].rgb
        GameTooltip:AddLine(W[lit], c[1], c[2], c[3])
    end
    Line("You", select(2, UnitClass("player")), z and z.kills or 0, z and z.pdeaths or 0)
    if share then
        local SHOW = 5 -- you plus 5: six lines
        for i = 1, math.min(#share, SHOW) do Line(share[i][1], share[i][2], share[i][3], share[i][4]) end
        if #share > SHOW then GameTooltip:AddLine(("and %d more"):format(#share - SHOW), 0.63, 0.63, 0.63) end
        if #share == 0 then GameTooltip:AddLine("No guildmates have fought here yet", 0.63, 0.63, 0.63) end
    else
        GameTooltip:AddLine("Sharing is off: yours only", 0.63, 0.63, 0.63)
    end
    GameTooltip:AddLine("Kills : deaths in this zone", 0.63, 0.63, 0.63)
    GameTooltip:Show()
end

function UpdateHUD()
    Campaign.Save()
    AllyAskRefresh()
    if not S.hud or not S.hud:IsShown() then
        SightRefresh()
        if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end
        return
    end
    local collapsed = ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("world") or false
    if S.hud.UpdateChromeGlyph then S.hud.UpdateChromeGlyph() end
    local pve = ns.Screen and ns.Screen.PveTable() or false
    if pve ~= S.hud.pve then
        S.hud.pve, S.hud.curH = pve, S.hud.curH and S.hud.curH + (pve and -PVE_CUT or PVE_CUT) or nil
        if ns.Boxes and ns.Boxes.Dims then   -- a height of your own keeps its room
            local w, h = ns.Boxes.Dims(S.hud)
            if h then ns.Boxes.Saved().WarpathHUD.h = h + (pve and -PVE_CUT or PVE_CUT) end
        end
    end
    local savedW, savedH
    if ns.Boxes and ns.Boxes.Dims then savedW, savedH = ns.Boxes.Dims(S.hud) end
    local expW = savedW and math.max(HUD_MIN_W, math.min(HUD_MAX_W, savedW)) or S.hud.curW or HUD_DEF_W
    local expH = savedH and math.max(MinH(), math.min(MaxH(), savedH)) or S.hud.curH or DefH()
    S.hud:SetSize(collapsed and math.max(HUD_COL_W, expW) or expW, collapsed and HUD_COL_H or expH)
    if ns.Boxes and ns.Boxes.TableTopLeft then ns.Boxes.TableTopLeft(S.hud) end   -- a place saved before 3.10.6
    if not collapsed and S.hud.ApplyDims then S.hud.ApplyDims(expW, expH) end
    if S.hud.title then
        S.hud.title:ClearAllPoints()
        if collapsed then
            S.hud.title:SetPoint("LEFT", 12, 0)
        else
            S.hud.title:SetPoint("TOPLEFT", 12, -10)
        end
    end
    if S.hud.crest then
        S.hud.crest:ClearAllPoints()
        if collapsed then
            S.hud.crest:SetSize(18, 18)
            S.hud.crest:SetPoint("RIGHT", -8, 0)
        else
            S.hud.crest:SetSize(26, 26)
            S.hud.crest:SetPoint("TOPRIGHT", -8, -8)
        end
    end
    for i = 1, 7 do if S.hud.rows[i] then S.hud.rows[i]:SetShown(not collapsed and not (pve and i > 5)) end end
    if S.hud.rule then S.hud.rule:SetShown(not collapsed) end
    if S.hud.rule2 then S.hud.rule2:SetShown(not collapsed) end
    if S.hud.campRow then S.hud.campRow:SetShown(not collapsed) end
    if S.hud.zoneRow then S.hud.zoneRow:SetShown(not collapsed) end
    if S.hud.nearRow then S.hud.nearRow:SetShown(not collapsed and not pve) end
    if S.hud.lootText then S.hud.lootText:SetShown(not collapsed) end
    if S.hud.rollText then S.hud.rollText:SetShown(not collapsed) end
    if S.hud.lootRow then S.hud.lootRow:SetShown(not collapsed) end
    if S.hud.rollRow then S.hud.rollRow:SetShown(not collapsed) end
    if gbtn then gbtn:SetShown(not collapsed and not pve) end
    local did = pve and ns.db.campaign and ns.db.campaign.pve or {}
    local actRolls = ns.HudRolls and ns.HudRolls.ActiveCount and ns.HudRolls.ActiveCount() or 0
    if collapsed then
        if ns.HudInstance and ns.HudInstance.FarmHide then ns.HudInstance.FarmHide(S.hud) end
        for _, t in ipairs(S.hud.stand) do t:Hide() end
        local nFoe = #SeenNearby()
        if S.hud.compact then
            S.hud.compact:ClearAllPoints()
            if S.hud.crest then
                S.hud.compact:SetPoint("RIGHT", S.hud.crest, "LEFT", -6, 0)
            else
                S.hud.compact:SetPoint("RIGHT", -10, 0)
            end
            S.hud.compact:SetText(pve and ("Q %s%d|r · C %s%d|r"):format(C.GOLD, did.quests or 0, C.GOLD, did.mobs or 0)
                or ("K |cff40ff40%d|r · D |cffff4030%d|r · %d foe"):format(session.kills, session.deaths, nFoe))
            S.hud.compact:Show()
        end
        if S.hud.compactRollBtn then
            if actRolls > 0 then
                S.hud.compactRollText:SetText(tostring(actRolls))
                local rw = 14 + math.max(8, (S.hud.compactRollText.GetStringWidth and S.hud.compactRollText:GetStringWidth()) or 8) + 2
                S.hud.compactRollBtn:SetWidth(rw)
                S.hud.compactRollBtn:ClearAllPoints()
                S.hud.compactRollBtn:SetPoint("RIGHT", S.hud.compact, "LEFT", -6, 0)
                S.hud.compactRollBtn:Show()
            else
                S.hud.compactRollBtn:Hide()
            end
        end
        local heat = HeatLevel(HeatCount())
        Heat(S.hud, heat)
        if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end
        return
    end
    if S.hud.compact then S.hud.compact:Hide() end
    if S.hud.compactRollBtn then S.hud.compactRollBtn:Hide() end
    S.hud.rows[1]:SetText("This campaign")
    if pve then
        S.hud.rows[2]:SetText(("Quests %s%d|r   Creatures %s%d|r"):format(C.GOLD, did.quests or 0, C.GOLD, did.mobs or 0))
        local m = db.campaign and db.campaign.start and math.max(0, math.floor((time() - db.campaign.start) / 60)) or 0
        S.hud.rows[3]:SetText(("%.1f miles   %s"):format((session.yards or 0) / 1760, m >= 60 and (math.floor(m / 60) .. "h " .. (m % 60) .. "m") or (m .. "m")))
    else
    S.hud.rows[2]:SetText(("Kills |cff40ff40%d|r   Deaths |cffff4030%d|r   Streak %s%d|r"):format(session.kills, session.deaths, C.GOLD, session.streak))
    S.hud.rows[3]:SetText(("%.1f miles marched"):format((session.yards or 0) / 1760))
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    S.hud.ground = nil  -- read by the heat rule (HeatLevel)
    if mapID and not Secret(mapID) and not S.inInstance then
        S.hud.zoneMap = mapID
        local z = db.maps[mapID]
        S.hud.rows[4]:SetText(MapName(mapID) .. "|cffa1a1a1, all time|r")
        if pve then
            local land = db.zstat and db.zstat[mapID] or {}
            S.hud.rows[5]:SetText(("Quests %s%d|r   Creatures %s%d|r"):format(C.GOLD, land.quests or 0, C.GOLD, land.mobs or 0))
            S.hud.standLit = nil
            for _, t in ipairs(S.hud.stand) do t:Hide() end
        else
        local k, d = z and z.kills or 0, z and z.pdeaths or 0
        local you = ("|cffa0a0a0You|r  |cff40ff40%d|r : |cffff4030%d|r"):format(k, d)
        local share = ns.ZoneShare(mapID)
        if share then
            local ak, ad = k, d
            for _, c in ipairs(share) do ak, ad = ak + c[3], ad + c[4] end
            you = you .. ("     |cffa0a0a0All|r  |cff40ff40%d|r : |cffff4030%d|r"):format(ak, ad)
        end
        S.hud.rows[5]:SetText(you)
        -- standing from everyone's tally when shared, else yours
        local tk, td = k, d
        if share then for _, c in ipairs(share) do tk, td = tk + c[3], td + c[4] end end
        local lit = (tk + td > 0) and ((tk >= td * 1.5 and 3) or (td >= tk * 1.5 and 1) or 2) or nil
        S.hud.standLit = lit
        for i, t in ipairs(S.hud.stand) do
            local c = t.rgb
            t:SetColorTexture(c[1], c[2], c[3], (i == lit) and 1 or 0.25)
            t:SetShown(lit ~= nil)
        end
        local _, px, py = ns.PlayerPos()
        S.hud.ground = px and ns.Ground.Nearby(mapID, px, py)
        NearbyRow(#SeenNearby())   -- by name, as the sightings block counts them
        end
    else
        S.hud.zoneMap = nil
        S.hud.rows[4]:SetText("|cff808080Not recording here|r")
        for _, t in ipairs(S.hud.stand) do t:Hide() end
        S.hud.rows[5]:SetText("")
        S.hud.rows[6]:SetText("")
    end
    S.hud.rows[7]:SetText(("|cffa1a1a1All time|r  Best %s%d|r   %.0f miles"):format(C.GOLD, db.bestStreak, db.yards / 1760))
    if S.hud.lootText and S.hud.rollText then
        local wlive = ns.Deeds and ns.Deeds.WorldLive and ns.Deeds.WorldLive()
        local coins = ns.HudInstance and ns.HudInstance.Coins and ns.HudInstance.Coins(wlive and wlive.gold or 0) or "0c"
        S.hud.lootText:SetText("Loot " .. coins)
        local r = wlive and wlive.rolls
        if actRolls > 0 then
            S.hud.rollText:SetText(("|cff66ccffRolling (%d)|r"):format(actRolls))
        elseif r and (r.n or 0) > 0 then
            S.hud.rollText:SetText(("Rolls %d/%d won"):format(r.won or 0, r.n or 0))
        else
            S.hud.rollText:SetText("Rolls 0")
        end
    end
    -- farming: the last run and the farm's rows instead of the loot of the road
    -- alone (Farm.lua counts it), with the rolls between them in a group
    local HI, y, n = ns.HudInstance, -(expH - 24), 0
    local F = HI and HI.FarmLines and ns.Farm and ns.Farm.Live()
    if F then
        local rolls, last = HI.FarmRolls(actRolls), ns.Farm.LastRun()
        S.hud.lootText:Hide()
        S.hud.lootRow:Hide()
        S.hud.rollText:SetShown(rolls)
        S.hud.rollRow:SetShown(rolls)
        HI.FarmRun(S.hud, y, S.hud.WireRow, last, true)
        if last then y, n = y - 17, n + 1 end
        if rolls then
            S.hud.rollText:ClearAllPoints()
            S.hud.rollText:SetPoint("TOPLEFT", 12, y)
            S.hud.rollRow:ClearAllPoints()
            S.hud.rollRow:SetPoint("TOPLEFT", 10, y + 2)
            S.hud.rollRow:SetHeight(16)
            y, n = y - 17, n + 1
        end
        HI.FarmLines(S.hud, y, 17, S.hud.WireRow, F, true)
        S.hud.farmH = (n + 2) * 17   -- (three rows, one of them in the Loot row's place)
        S.hud:SetHeight(expH + S.hud.farmH)
    elseif HI and HI.FarmHide then HI.FarmHide(S.hud) end
    if S.hud.rollText and S.hud.rollText.SetJustifyH then
        S.hud.rollText:SetJustifyH(F and "LEFT" or "RIGHT")
    end
    GrudgeButtonRefresh()
    if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end
end

---------------------------------------------------------------------------
-- /warpath: your totals
---------------------------------------------------------------------------

local function Stats()
    local zones, farMap, farYards, deadMap, deadN = 0, nil, 0, nil, 0
    for mapID, z in pairs(db.maps) do
        zones = zones + 1
        if z.yards > farYards then farMap, farYards = mapID, z.yards end
        if z.pdeaths > deadN then deadMap, deadN = mapID, z.pdeaths end
    end
    Print(("%.1f miles marched, zones visited %d. Kills %d, deaths to players %d, best streak %d.")
        :format(db.yards / 1760, zones, db.kills, db.deaths, db.bestStreak))
    if farMap then Print(("Most marched: %s (%.1f mi)."):format(MapName(farMap), farYards / 1760)) end
    if deadMap then Print(("Deadliest ground: %s (%d deaths)."):format(MapName(deadMap), deadN)) end
    local who, most = nil, 0
    for name, n in pairs(db.victims) do
        if n > most then who, most = name, n end
    end
    if who then Print(("Favourite victim: %s (%d kills)."):format(who, most)) end
    Print("|cffa0a0a0Type /warpath help for commands.|r")
end

-- Shared with the other files.
ns.CreateHUD = CreateHUD
ns.Stats = Stats
ns.UpdateHUD = UpdateHUD
ns.HudTest = {
    Detect = Detect,
    Arrange = Arrange,
    HeatCount = HeatCount,
    Live = function() return live end,
    GRACE = GRACE,
    Reset = function() live, slots, armed, liveSeq, pin = {}, {}, {}, 0, nil end,
}
