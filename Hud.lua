-- Warpath: Hud
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Long, MapName, Print, Recent, Secret, Waypoint = ns.Long, ns.MapName, ns.Print, ns.Recent, ns.Secret, ns.Waypoint
local recentSight, session, Campaign = ns.recentSight, ns.session, ns.Campaign

local db, gdb, cfg, faction, foe, myName, myFull
ns.OnBind(function()
    db, gdb, cfg, faction, foe, myName, myFull = ns.db, ns.gdb, ns.cfg, ns.faction, ns.foe, ns.myName, ns.myFull
end)

local UpdateHUD

---------------------------------------------------------------------------
-- War table (HUD)
---------------------------------------------------------------------------

local function CreateHUD()
    S.hud = CreateFrame("Frame", "WarpathHUD", UIParent, "BackdropTemplate")
    S.hud:SetSize(210, 108)
    S.hud:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    S.hud:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    S.hud:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    local pos = db.hud
    S.hud:SetPoint(pos and pos[1] or "TOPLEFT", UIParent, pos and pos[1] or "TOPLEFT", pos and pos[2] or 20, pos and pos[3] or -180)

    S.hud:SetMovable(true)
    S.hud:SetClampedToScreen(true)
    S.hud:EnableMouse(true)
    S.hud:RegisterForDrag("LeftButton")
    S.hud:SetScript("OnDragStart", S.hud.StartMoving)
    S.hud:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db.hud = { point, x, y }
    end)
    S.hud:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            local d = db.lastDeath
            if d then Waypoint(d[1], d[2], d[3], "where you last fell")
            else Print("you haven't died yet. Keep it that way.") end
        end
    end)
    S.hud:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine("Warpath", 1, 0.82, 0)
        GameTooltip:AddLine("Drag to move", 1, 1, 1)
        GameTooltip:AddLine("Right-click: waypoint to where you last fell", 1, 1, 1)
        GameTooltip:AddLine("/warpath help for everything else", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    S.hud:SetScript("OnLeave", GameTooltip_Hide)

    local crest = S.hud:CreateTexture(nil, "ARTWORK")
    crest:SetTexture(faction.crest)
    crest:SetTexCoord(0, 0.62, 0, 0.62)
    crest:SetSize(30, 30)
    crest:SetPoint("TOPRIGHT", -8, -8)

    S.hud.title = S.hud:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    S.hud.title:SetPoint("TOPLEFT", 12, -10)
    S.hud.title:SetText("Warpath")

    S.hud.rows = {}
    for i = 1, 5 do
        local fs = S.hud:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 12, -14 - i * 15)
        fs:SetJustifyH("LEFT")
        fs:SetWidth(i >= 4 and 160 or 186) -- rows 4-5 leave room for the grudge button
        fs:SetWordWrap(false)
        S.hud.rows[i] = fs
    end
    ns.CreateGrudgeButton(S.hud)
    S.hud:SetShown(cfg.hudShown and not S.inInstance)
end

---------------------------------------------------------------------------
-- The grudge button on the war table: one click holds a grudge against
-- your target (or the player last offered in chat). Right-click opens
-- the chronicle's Grudges tab.
---------------------------------------------------------------------------

local gbtn

-- What a click would do now: "add", full, short | "held", full, short | nil.
local function GrudgeAction()
    if UnitExists("target") and UnitIsPlayer("target") then
        local full, short = ns.FullName("target")
        if full and short ~= myName then
            return ns.Grudge.Get(full) and "held" or "add", full, short
        end
    end
    local offer = ns.Grudge.Pending()
    if offer then return "add", offer.full, ns.Grudge.Short(offer.full) end
end

local OfferRefresh
local function GrudgeButtonRefresh()
    OfferRefresh()
    if not gbtn then return end
    local action = GrudgeAction()
    gbtn.icon:SetDesaturated(action == nil)
    gbtn.icon:SetAlpha(action == nil and 0.55 or 1)
    if action == "held" then gbtn.icon:SetVertexColor(1, 0.35, 0.25) else gbtn.icon:SetVertexColor(1, 1, 1) end
    if gbtn:IsMouseOver() and gbtn:GetScript("OnEnter") then gbtn:GetScript("OnEnter")(gbtn) end
end

---------------------------------------------------------------------------
-- An offered grudge, in a panel under the war table until you answer it
-- (Joe's pick, 2026-12-15; before, it was one chat line). It shows where the
-- war table is even with the table switched off, so it can't be missed.
---------------------------------------------------------------------------

local offerBox
local OFFER_H = 84
-- 3.9.0: several enemies on one death (Joe's pick, 2026-12-16): a ticked
-- row each, answered together. Mock: project files grudge-all-attackers.
local GROUP_W, HEAD_H, ROW_H = 232, 48, 22
local COUNT = { "One", "Two", "Three", "Four", "Five", "Six" }

local function CreateOffer(hud)
    local f = CreateFrame("Button", "WarpathGrudgeOffer", UIParent, "BackdropTemplate")
    f:SetSize(210, OFFER_H)
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    f.skull = f:CreateTexture(nil, "ARTWORK")
    f.skull:SetTexture(C.TEX_SKULL)
    f.skull:SetSize(22, 22)
    local function Text(template, x, y, w, parent)
        local fs = (parent or f):CreateFontString(nil, "ARTWORK", template)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetWidth(w)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    -- one enemy
    f.name = Text("GameFontNormal", 38, -8, 164)      -- the whole line: names run long
    f.what = Text("GameFontHighlightSmall", 38, -23, 110)
    f.where = Text("GameFontHighlightSmall", 12, -38, 186)
    f.more = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.more:SetPoint("TOPRIGHT", -12, -23)
    f.where:SetTextColor(0.63, 0.63, 0.63)
    f.more:SetTextColor(0.63, 0.63, 0.63)
    -- several
    f.title = Text("GameFontNormal", 40, -11, GROUP_W - 52)
    f.sub = Text("GameFontHighlightSmall", 40, -28, GROUP_W - 52)
    f.sub:SetTextColor(0.63, 0.63, 0.63)
    f.ticked = {}           -- full -> false when you untick them
    f.rows = {}
    for i = 1, C.GRUDGE_ASSAILANTS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(GROUP_W - 24, 18)
        row:SetPoint("TOPLEFT", 12, -(HEAD_H + (i - 1) * ROW_H))
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(22, 22)
        row.check:SetPoint("LEFT", -3, 0)
        row.check:SetScript("OnClick", function(self)
            if row.offer then f.ticked[row.offer.full] = self:GetChecked() and true or false end
            f.Count()
        end)
        row.name = Text("GameFontNormal", 24, -2, 112, row)
        row.tag = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.tag:SetPoint("TOPRIGHT", 0, -3)
        row.tag:SetJustifyH("RIGHT")
        row.tag:SetTextColor(0.63, 0.63, 0.63)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            local o = self.offer
            if not o then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(ns.DisplayName(o.full), 1, 0.3, 0.2)
            GameTooltip:AddLine(ns.Grudge.Why({ why = ns.Grudge.Reason(o.full, {}, o), deaths = o.n }) or "", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:Hide()
        f.rows[i] = row
    end
    local function Answer(label, w, point, x, fn)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(w, 20)
        b:SetPoint(point, x, 9)
        b:SetText(label)
        b:SetScript("OnClick", function() if f.offer then fn(f.offer) end end)
        return b
    end
    -- Hold: every ticked one; the unticked are let go, so the panel is answered.
    f.hold = Answer("Hold a grudge", 112, "BOTTOMLEFT", 10, function()
        local group, ticked = f.group, f.ticked     -- each answer redraws the panel
        for _, o in ipairs(group) do
            if ticked[o.full] ~= false then ns.Grudge.Add(o.full, o.class) else ns.Grudge.Decline(o.full) end
        end
    end)
    f.letgo = Answer("Let it go", 74, "BOTTOMRIGHT", -10, function()
        local group = f.group
        for _, o in ipairs(group) do ns.Grudge.Decline(o.full) end
    end)
    -- the Hold button counts what's ticked
    function f.Count()
        if not f.several then return end
        local n = 0
        for _, o in ipairs(f.group) do if f.ticked[o.full] ~= false then n = n + 1 end end
        f.hold:SetText(n == 0 and "Hold none" or ("Hold " .. n .. (n == 1 and " grudge" or " grudges")))
        f.hold:SetEnabled(n > 0)
    end
    f:SetScript("OnClick", function() ns.Chronicle.Open(false, "grudges") end)
    f:SetScript("OnEnter", function(self)
        local o = self.offer
        if not o then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if #self.group > 1 then
            GameTooltip:AddLine(self.title:GetText(), 1, 0.3, 0.2)
        else
            GameTooltip:AddLine(ns.DisplayName(o.full), 1, 0.3, 0.2)
            GameTooltip:AddLine(ns.Grudge.Why({ why = ns.Grudge.Reason(o.full, {}, o), deaths = o.n }) or "", 1, 1, 1, true)
        end
        GameTooltip:AddLine("Click: open your grudges", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)
    f.group = {}
    f:Hide()
    offerBox = f
    ns.GrudgeOffer = f
end

local function Layout(f, several)
    f.several = several
    for _, fs in ipairs({ f.name, f.what, f.where, f.more }) do fs:SetShown(not several) end
    f.title:SetShown(several)
    f.sub:SetShown(several)
    f.skull:ClearAllPoints()
    f.skull:SetPoint("TOPLEFT", several and 12 or 10, several and -11 or -9)
    f.hold:SetWidth(several and 124 or 112)
    f.letgo:SetWidth(several and 80 or 74)
    f.hold:ClearAllPoints()
    f.hold:SetPoint("BOTTOMLEFT", several and 12 or 10, several and 12 or 9)
    f.letgo:ClearAllPoints()
    f.letgo:SetPoint("BOTTOMRIGHT", several and -12 or -10, several and 12 or 9)
    f.letgo:SetText(several and "Let them go" or "Let it go")
    if not several then
        f.hold:SetText("Hold a grudge")
        f.hold:SetEnabled(true)
    end
end

function OfferRefresh()
    local f = offerBox
    if not f then return end
    local list = ns.Grudge.Offers()
    local o = not S.inInstance and list[1] or nil
    if not o or not f.offer or o.g ~= f.offer.g or (not o.g and o.full ~= f.offer.full) then f.ticked = {} end
    f.offer = o
    f:SetShown(o ~= nil)
    if not o then f.group = {} return end
    f.group = ns.Grudge.Together(o, list)
    -- those of the same death you already hold a grudge against
    local held = {}
    if o.g then
        local mine = {}
        for _, x in ipairs(f.group) do mine[ns.Grudge.Plain(x.full)] = true end
        for _, e in ipairs(o.with or {}) do
            if not mine[ns.Grudge.Plain(e.full)] and ns.Grudge.Get(e.full) then held[#held + 1] = e end
        end
    end
    local several = #f.group + #held > 1
    Layout(f, several)
    local nrows = math.min(#f.group + #held, C.GRUDGE_ASSAILANTS)
    local h = several and (HEAD_H + nrows * ROW_H + 8 + 20 + 12) or OFFER_H
    f:SetSize(several and GROUP_W or 210, h)
    -- under the table; over it when there's no room below
    local bottom = S.hud:GetBottom()
    f:ClearAllPoints()
    if bottom and bottom < h + 6 then
        f:SetPoint("BOTTOMLEFT", S.hud, "TOPLEFT", 0, 3)
    else
        f:SetPoint("TOPLEFT", S.hud, "BOTTOMLEFT", 0, -3)
    end
    local where = (o.z and (MapName(o.z) .. ", ") or "") .. ns.Ago(o.t)
    for i, row in ipairs(f.rows) do
        local x = f.group[i] or (several and held[i - #f.group]) or nil
        row:SetShown(several and x ~= nil)
        row.offer = nil
        if several and x then
            local r, g, b = 1, 0.82, 0
            if x.class then r, g, b = ns.ClassColor(x.class) end
            row.name:SetText(ns.DisplayName(x.full))
            if f.group[i] then
                row.offer = x
                row.check:Show()
                row.check:SetChecked(f.ticked[x.full] ~= false)
                row.name:SetTextColor(r, g, b)
                row.tag:SetText(ns.Foes.Describe(x.lv, nil, x.class))
            else
                row.check:Hide()
                row.name:SetTextColor(r * 0.6, g * 0.6, b * 0.6)
                row.tag:SetText("already held")
            end
        end
    end
    if several then
        f.title:SetText((COUNT[#f.group + #held] or tostring(#f.group + #held)) .. " of them killed you")
        f.sub:SetText(where)
        f.Count()
        local rest = #list - #f.group
        if rest > 0 then f.sub:SetText(where .. "  \194\183  +" .. rest .. " more") end
        return
    end
    f.name:SetText(ns.DisplayName(o.full))
    local r, g, b = 1, 0.82, 0
    if o.class then r, g, b = ns.ClassColor(o.class) end
    f.name:SetTextColor(r, g, b)
    local n = o.n or 1
    f.what:SetText(n == 1 and "killed you" or n == 2 and "killed you twice" or ("killed you " .. n .. " times"))
    f.where:SetText(where)
    f.more:SetText(#list > 1 and ("+" .. (#list - 1) .. " more") or "")
end
ns.GrudgeOfferRefresh = function() OfferRefresh() end

---------------------------------------------------------------------------
-- 3.10: someone asks to be your ally. A panel in the same place as the
-- grudge offer (under it when both show) until you answer. Like the
-- request's chat line, it waits until you're out of combat and out of
-- instances. Decline is silent, as on the Allies page.
---------------------------------------------------------------------------

local askBox
local ASK_W, ASK_H = 210, 84

local function Asking()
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
    -- a social mark (the client's friend-request icon); the grudge offer has the skull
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
    -- the grudge offer's widths, so stacked pairs line up in a column
    local function Answer(label, w, point, x, fn)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(w, 20)
        b:SetPoint(point, x, 9)
        b:SetText(label)
        b:SetScript("OnClick", function()
            local p = f.p
            if not p then return end
            local name = ns.Allies.NameOf(p)
            ns.Allies[fn](p)
            if name then Print(name .. (fn == "Accept" and " is your ally now." or " was declined. They aren't told.")) end
        end)
        return b
    end
    f.accept = Answer("Accept", 112, "BOTTOMLEFT", 10, "Accept")
    f.decline = Answer("Decline", 74, "BOTTOMRIGHT", -10, "Decline")
    f:SetScript("OnClick", function() ns.Allies.Open() end)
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
end

local function AllyAskRefresh()
    local f = askBox
    if not f then return end
    local list = Asking()
    local busy = S.inInstance or (InCombatLockdown and InCombatLockdown())
    local p = not busy and list[1] or nil
    f.p = p
    f:SetShown(p ~= nil)
    if not p then return end
    -- under the grudge offer when it shows, else under the table; over them when there's no room
    local above = (offerBox and offerBox:IsShown()) and offerBox or S.hud
    local bottom = above:GetBottom()
    f:ClearAllPoints()
    if bottom and bottom < ASK_H + 6 then
        local top = (offerBox and offerBox:IsShown() and offerBox:GetTop() > S.hud:GetTop()) and offerBox or S.hud
        f:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 0, 3)
    else
        f:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -3)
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
end
ns.AllyAskRefresh = AllyAskRefresh

function ns.CreateGrudgeButton(hud)
    CreateOffer(hud)
    CreateAllyAsk()
    gbtn = CreateFrame("Button", nil, hud)
    gbtn:SetSize(24, 24)
    gbtn:SetPoint("BOTTOMRIGHT", -9, 9)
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
        if button == "RightButton" then ns.Chronicle.Open(false, "grudges") return end
        local action, full, short = GrudgeAction()
        if action == "add" then
            ns.Dispatch("grudge")
        elseif action == "held" then
            Print("you already hold a grudge against " .. short .. ". Right-click the skull to see your grudges.")
        else
            Print("target a player to hold a grudge against them. Right-click the skull to see your grudges.")
        end
        GrudgeButtonRefresh()
    end)
    gbtn:SetScript("OnEnter", function(self)
        local action, _, short = GrudgeAction()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if action == "add" then
            GameTooltip:AddLine("Hold a grudge against " .. short, 1, 0.3, 0.2)
        elseif action == "held" then
            GameTooltip:AddLine("You hold a grudge against " .. short, 1, 0.3, 0.2)
        else
            GameTooltip:AddLine("Grudges", 1, 0.82, 0)
            GameTooltip:AddLine("Target a player, then click to hold a grudge.", 1, 1, 1)
        end
        GameTooltip:AddLine("Right-click: open your grudges", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    gbtn:SetScript("OnLeave", GameTooltip_Hide)
    GrudgeButtonRefresh()
end

ns.GrudgeButtonRefresh = GrudgeButtonRefresh

function UpdateHUD()
    Campaign.Save()
    OfferRefresh()      -- "4 min ago" moves on, also with the table hidden
    AllyAskRefresh()
    if not S.hud or not S.hud:IsShown() then return end
    S.hud.rows[1]:SetText(("Kills |cff40ff40%d|r   Deaths |cffff4030%d|r"):format(session.kills, session.deaths))
    S.hud.rows[2]:SetText(("Streak %s%d|r   Best %s%d|r"):format(C.GOLD, session.streak, C.GOLD, db.bestStreak))
    local mapID = C_Map.GetBestMapForUnit("player")
    if mapID and not Secret(mapID) and not S.inInstance then
        local z = db.maps[mapID]
        S.hud.rows[3]:SetText(z and (z.kills + z.pdeaths > 0)
            and ("%s  %d : %d"):format(MapName(mapID), z.kills, z.pdeaths) or MapName(mapID))
        local seen, now = 0, time()
        for _, s in ipairs(recentSight) do
            if s.mapID == mapID and now - s.t <= 300 then seen = seen + 1 end
        end
        local _, px, py = ns.PlayerPos()
        local ground = px and ns.Ground.Nearby(mapID, px, py)
        if seen > 0 then
            S.hud.rows[4]:SetText(("|cffff8000%d enem%s seen (5 min)|r"):format(seen, seen == 1 and "y" or "ies"))
        elseif ground == "danger" then
            S.hud.rows[4]:SetText("|cffff4030Dangerous ground nearby|r")
        elseif ground == "contested" then
            S.hud.rows[4]:SetText("|cffff9f29Contested ground nearby|r")
        else
            S.hud.rows[4]:SetText("|cff808080No enemies seen lately|r")
        end
    else
        S.hud.rows[3]:SetText("|cff808080Not recording here|r")
        S.hud.rows[4]:SetText("")
    end
    S.hud.rows[5]:SetText(("%.1f miles marched"):format(db.yards / 1760))
    GrudgeButtonRefresh()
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
