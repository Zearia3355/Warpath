-- Warpath: HudBoxes
-- 3.11 (Joe 22:58Z Dec 19: "Can those HUD boxes be dragged around
-- independently? They should"; 23:08Z: "Include snapping to each other").
-- Every box around the war table can be dragged on its own: the ally
-- request, enemies nearby, the mug offer, the mug arrival and the mug counter.
--
--  * A box you never moved stays joined to the war table's column, as
--    before, and rides along when you drag the table.
--  * Drag a box (by its body, not its buttons) and it moves alone. Drop it
--    and it stays there: saved per character (db.hudBoxes, one spot per kind
--    of box, so the next mug offer comes up where you left the last one),
--    always on screen.
--  * Drop it within SNAP units of another box's edge (any side) and it snaps
--    flush to it (GAP apart, edges lined up), with one gold flash. Snapped
--    boxes hang from the box they snapped to: drag that one and they come
--    along; drag a snapped box and it comes off alone (with its own).
--  * Drop it under the war table (or under a box still in the column) and it
--    joins the column again.
--  * Enemies nearby holds still in a fight: its click-to-target buttons are
--    the game's secure buttons, which can't move then.
--  * /warpath table reset puts every box back in the column.
--  * You find out a box drags by hovering it (AD 23:04Z): a move cursor and a
--    brighter gold edge, and "Drag to move this box" in its hover; no grips.
--  * 3.10.2 (Joe 02:15Z Dec 20, "AGREE" to Ctrl + wheel): hold Ctrl and turn
--    the mouse wheel over any box, the war table too, to size it from 70% to
--    200% in 10% steps. The size is saved per box per character beside its
--    spot (db.hudBoxes[name].scale) and /warpath table reset undoes it. A box
--    grows from its top-left corner (a box that hangs above another, from its
--    bottom-left). Spots and snapping are measured in the screen's units, so
--    boxes of different sizes still line up and snap edge to edge. The wheel
--    is only taken while Ctrl is held over a box, so it still zooms the
--    camera everywhere else. Enemies nearby can't change size in a fight
--    (its click-to-target buttons can't follow then).
--
-- The war table itself keeps its own place (db.hud, Hud.lua); it is a snap
-- target, never snapped.
local ADDON, ns = ...
local S = ns.S

local B = {}
ns.Boxes = B
B.SNAP, B.GAP = 14, 3
B.HINT = "Drag to move this box"
B.SIZE_HINT = "Ctrl + mouse wheel to resize"
B.MIN, B.MAX, B.STEP = 0.7, 2.0, 0.1
B.DEF_SCALE = 1.2
-- 3.10.4 (Joe, 2026-12-21: "the default placement and reset sizes is not
-- very good as a default"; his own sizes, a bit smaller): the War Table and
-- Who Rolled What start (and reset) at these. Other boxes keep DEF_SCALE.
B.DEFAULTS = {
    WarpathHUD = { scale = 1.0 },
    WarpathRollsHUD = { scale = 0.9 },
}
function B.DefScale(f)
    local n = f and f.GetName and f:GetName()
    local d = n and B.DEFAULTS[n]
    return d and d.scale or B.DEF_SCALE
end

local db, gdb, cfg
ns.OnBind(function() db, gdb, cfg = ns.db, ns.gdb, ns.cfg end)

if ns.C and ns.C.CFG_DEFAULTS then
    for k, v in pairs({
        dgHud = true, raidHud = true, hudLocked = false,
        dgRolls = "on", raidRolls = "on", worldRolls = "auto",
        rollsFoldPass = true, rollsAutoCollapse = true, rollsCombatFade = true,
    }) do
        if ns.C.CFG_DEFAULTS[k] == nil then ns.C.CFG_DEFAULTS[k] = v end
    end
end

-- Keep 1 px rules visible when a HUD frame is scaled below 100%.
function B.CrispLine(tex)
    if not tex then return end
    if tex.SetSnapToPixelGrid then pcall(tex.SetSnapToPixelGrid, tex, false) end
    if tex.SetTexelSnappingBias then pcall(tex.SetTexelSnappingBias, tex, 0) end
end

local reg, order = {}, {}   -- name -> { f, secure }; registration order
local reminded = {}         -- ctx -> true once hide reminder printed
-- Primary context HUDs are root snap targets (like WarpathHUD), never snapped to child/popout boxes.
local PRIMARY = {
    WarpathHUD = true,
    WarpathDungeonHUD = true,
    WarpathRaidHUD = true,
    WarpathBattleHUD = true,
}

local function IsPrimary(f)
    local n = f and f.GetName and f:GetName()
    return n and PRIMARY[n] and true or false
end

-- Active primary overlay (War Table, Dungeon, Raid, BG), or nil when hidden.
function B.ActiveHUD()
    for _, name in ipairs({ "WarpathDungeonHUD", "WarpathRaidHUD", "WarpathBattleHUD", "WarpathHUD" }) do
        local f = _G[name]
        if f and f.IsShown and f:IsShown() then return f end
    end
    if S.hud and S.hud:IsShown() then return S.hud end
    return nil
end
ns.ActiveHUD = B.ActiveHUD

function B.IsLocked()
    return (ns.cfg and ns.cfg.hudLocked == true) or false
end

function B.Collapsed(ctx)
    if not (db and type(db.hudCollapsed) == "table" and ctx) then return false end
    return db.hudCollapsed[ctx] == true
end

function B.SetCollapsed(ctx, on)
    if not (db and ctx) then return end
    if type(db.hudCollapsed) ~= "table" then db.hudCollapsed = {} end
    db.hudCollapsed[ctx] = on and true or nil
end

-- True when the open-world War Table should stay hidden: inside any instance,
-- or while dead and spirit-running back to an active dungeon/raid run.
function B.HideWarTable()
    if S.inInstance then return true end
    return (ns.Deeds and ns.Deeds.IsSpiritRun and ns.Deeds.IsSpiritRun()) and true or false
end
ns.HideWarTable = B.HideWarTable

function B.ToggleActiveHUD()
    local c = ns.cfg
    if not c then return end
    local rk = ns.Deeds and ns.Deeds.ActiveRunKind and ns.Deeds.ActiveRunKind()
    if rk == "party" then
        c.dgHud = (c.dgHud == false) and true or false
        if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
        return
    elseif rk == "raid" then
        c.raidHud = (c.raidHud == false) and true or false
        if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
        return
    end
    local ok, inside, kind = pcall(IsInInstance or function() return false, "none" end)
    if ok and inside == true and kind == "party" then
        c.dgHud = (c.dgHud == false) and true or false
        if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
    elseif ok and inside == true and kind == "raid" then
        c.raidHud = (c.raidHud == false) and true or false
        if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
    elseif ok and inside == true and (kind == "pvp" or kind == "arena") then
        if ns.HudBattle and ns.HudBattle.Toggle then ns.HudBattle.Toggle() end
    else
        c.hudShown = not c.hudShown
        if S.hud then S.hud:SetShown(c.hudShown and not B.HideWarTable()) end
        if ns.UpdateHUD then ns.UpdateHUD() end
    end
end
ns.ToggleActiveHUD = B.ToggleActiveHUD

-- Standardized right-click context menu for any primary overlay.
function B.HUDMenu(owner, opts)
    if not (ns.Menu and opts) then return false end
    local c = ns.cfg
    local items = {}
    if opts.openChronicle then
        items[#items + 1] = { text = opts.chronLabel or "Open Chronicle", func = opts.openChronicle }
    end
    if opts.onCollapse then
        items[#items + 1] = { text = B.Collapsed(opts.ctx) and "Expand" or "Collapse", func = function()
            local on = not B.Collapsed(opts.ctx)
            B.SetCollapsed(opts.ctx, on)
            opts.onCollapse()
            if opts.ctx == "world" and ns.Tour and ns.Tour.OnLayoutAction then
                ns.Tour.OnLayoutAction(on and "collapse" or "uncollapse")
            end
        end }
    end
    if opts.onHide then
        items[#items + 1] = { text = "Hide " .. (opts.label or "Overlay"), func = function()
            if opts.onHide() == false then return end   -- held by a fight, and said so
            if opts.ctx and not reminded[opts.ctx] and ns.Print then
                reminded[opts.ctx] = true
                ns.Print((opts.label or "Overlay") .. " hidden. Shift-click the minimap button or type /wpath hud to bring it back.")
            end
        end }
    end
    if opts.extraItems then
        items[#items + 1] = { sep = true }
        for _, it in ipairs(opts.extraItems) do items[#items + 1] = it end
    end
    items[#items + 1] = { sep = true }
    items[#items + 1] = { text = "Lock HUD positions",
        checked = function() return c and c.hudLocked == true or false end,
        func = function()
            if c then c.hudLocked = not c.hudLocked end
            if ns.Boxes and ns.Boxes.Relayout then ns.Boxes.Relayout() end
        end }
    items[#items + 1] = { text = "Reset box positions & sizes", func = function() B.Reset() end }
    if opts.ctx == "world" and ns.Tour and ns.Tour.Start then
        items[#items + 1] = { text = "Replay War Table tour", func = function() ns.Tour.Start() end }
    end
    items[#items + 1] = { text = "Settings", func = function() if ns.Dispatch then ns.Dispatch("setup") end end }
    return ns.Menu(owner, opts.label or "Warpath", items)
end

-- Hover-only header chrome (collapse/expand + hide buttons fading over 0.15 s).
function B.AttachChrome(f, opts)
    if not (f and opts) then return end
    local col = CreateFrame("Button", nil, f)
    col:SetSize(14, 14)
    col:SetPoint("TOPRIGHT", -24, -8)
    col:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    col.tx = col:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    col.tx:SetPoint("CENTER")
    col.tx:SetTextColor(1, 0.82, 0)
    col:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    col:SetAlpha(0)
    col:SetScript("OnClick", function()
        local on = not B.Collapsed(opts.ctx)
        B.SetCollapsed(opts.ctx, on)
        if opts.onCollapse then opts.onCollapse() end
        if opts.ctx == "world" and ns.Tour and ns.Tour.OnLayoutAction then
            ns.Tour.OnLayoutAction(on and "collapse" or "uncollapse")
        end
    end)
    col:SetScript("OnEnter", function(self)
        f.chromeHover = true
        if ResetCursor then pcall(ResetCursor) end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(B.Collapsed(opts.ctx) and "Expand" or "Collapse", 1, 1, 1)
        GameTooltip:Show()
    end)
    col:SetScript("OnLeave", function()
        f.chromeHover = false
        GameTooltip_Hide()
    end)

    local cls = CreateFrame("Button", nil, f)
    cls:SetSize(14, 14)
    cls:SetPoint("TOPRIGHT", -8, -8)
    cls:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    cls.tx = cls:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cls.tx:SetPoint("CENTER")
    cls.tx:SetText("×")
    cls.tx:SetTextColor(0.85, 0.72, 0.35)
    cls:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    cls:SetAlpha(0)
    cls:SetScript("OnClick", function()
        if opts.onHide and opts.onHide() == false then return end
        if opts.ctx and not reminded[opts.ctx] and ns.Print then
            reminded[opts.ctx] = true
            ns.Print((opts.label or "Overlay") .. " hidden. Shift-click the minimap button or type /wpath hud to bring it back.")
        end
    end)
    cls:SetScript("OnEnter", function(self)
        f.chromeHover = true
        if ResetCursor then pcall(ResetCursor) end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Hide " .. (opts.label or "Overlay"), 1, 1, 1)
        GameTooltip:Show()
    end)
    cls:SetScript("OnLeave", function()
        f.chromeHover = false
        GameTooltip_Hide()
    end)

    local function UpdateGlyph()
        -- ASCII +/- render crisply in Forever's Friz font (triangle glyphs draw as boxes)
        local collapsed = opts.ctx and B.Collapsed(opts.ctx) or false
        col.tx:SetText(collapsed and "+" or "-")
        col:ClearAllPoints()
        cls:ClearAllPoints()
        if collapsed then
            col:SetPoint("RIGHT", -22, 0)
            cls:SetPoint("RIGHT", -6, 0)
        else
            col:SetPoint("TOPRIGHT", -24, -8)
            cls:SetPoint("TOPRIGHT", -8, -8)
        end
    end
    UpdateGlyph()

    local grip
    if not opts.noGrip then
        grip = B.AttachResizeGrip(f, {
            ctx = opts.ctx,
            resize = opts.resize,
            onChromeHover = function(on) f.chromeHover = on end,
        })
    end

    local alpha = 0
    local fade = CreateFrame("Frame", nil, f)
    fade:SetScript("OnUpdate", function(_, el)
        local hideInCombat = B.IsLocked() and InCombatLockdown and InCombatLockdown()
        local collapsed = opts.ctx and B.Collapsed(opts.ctx) or false
        local want = (not hideInCombat and (f.tourChrome or f.sizing or f.chromeHover or (f.IsMouseOver and f:IsMouseOver()))) and 1 or 0
        local wantGrip = (not collapsed and not B.IsLocked()) and want or 0
        if grip then grip:EnableMouse(not collapsed and not B.IsLocked()) end
        if math.abs(alpha - want) < 0.01 then
            alpha = want
            col:SetAlpha(alpha)
            cls:SetAlpha(alpha)
            if grip then grip:SetAlpha(wantGrip) end
            if opts.crest and opts.crest.SetAlpha then opts.crest:SetAlpha(1 - 0.65 * alpha) end
            if opts.fadeCompact and f.compact and f.compact.SetAlpha then f.compact:SetAlpha(1 - alpha) end
            return
        end
        local step = el / 0.15
        if want > alpha then alpha = math.min(1, alpha + step) else alpha = math.max(0, alpha - step) end
        col:SetAlpha(alpha)
        cls:SetAlpha(alpha)
        if grip then grip:SetAlpha((not collapsed and not B.IsLocked()) and alpha or 0) end
        if opts.crest and opts.crest.SetAlpha then opts.crest:SetAlpha(1 - 0.65 * alpha) end
        if opts.fadeCompact and f.compact and f.compact.SetAlpha then f.compact:SetAlpha(1 - alpha) end
    end)
    f.collapseBtn, f.hideBtn, f.resizeGrip, f.UpdateChromeGlyph = col, cls, grip, UpdateGlyph
end

-- Attach a bottom-right resize grip. When opts.resize = { minW, maxW, minH,
-- maxH, onResize } is given, dragging adjusts width and height independently
-- within those bounds (while Ctrl+wheel continues to scale uniformly). Without
-- opts.resize, dragging scales uniformly as before.
function B.AttachResizeGrip(f, opts)
    opts = opts or {}
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(10, 10)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    grip.tx = grip:CreateTexture(nil, "OVERLAY")
    grip.tx:SetAllPoints()
    grip.tx:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip.tx:SetVertexColor(1, 0.82, 0, 0.9)
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up", "ADD")
    grip:SetAlpha(opts.alwaysShow and 0.65 or 0)
    local drag = nil
    local function StopResize(commit)
        if not drag then return end
        local d = drag
        drag = nil
        f.sizing = nil
        grip:SetScript("OnUpdate", nil)
        if commit then
            if d.dims then
                B.SetDims(f, d.w, d.hasH and d.h or nil)
                if opts.resize and opts.resize.onResize then opts.resize.onResize(d.w, d.hasH and d.h or nil) end
            elseif d.scale then
                B.SetSize(f, d.scale, true)
            end
            if ns.Tour and ns.Tour.OnLayoutAction then ns.Tour.OnLayoutAction("resize") end
        end
        GameTooltip_Hide()
    end
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or B.Locked(f) or (opts.ctx and B.Collapsed(opts.ctx)) then return end
        local L0, T0 = B.Left(f), B.Top(f)
        if not (L0 and T0) then return end
        local ue = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
        if ue == 0 then ue = 1 end
        local cx0, cy0 = 0, 0
        if GetCursorPosition then cx0, cy0 = GetCursorPosition() end
        -- (farming's lines are under the box's own height: HudInstance, FarmLines)
        local more = f.farmH or 0
        local w0, h0 = f:GetWidth() or 210, (f:GetHeight() or 100) - more
        local r = opts.resize
        if r and r.held and r.held() then return end
        if r then
            local k = B.K(f)
            if k == 0 then k = 1 end
            local minH = type(r.minH) == "function" and r.minH() or r.minH
            local maxH = type(r.maxH) == "function" and r.maxH() or r.maxH
            local hasH = minH and maxH and maxH > minH
            drag = { dims = true, hasH = hasH, minH = minH, maxH = maxH, L0 = L0, T0 = T0, ue = ue, k = k,
                cx0 = cx0 / ue, cy0 = cy0 / ue, w0 = w0, h0 = h0, w = w0, h = h0 }
            f.sizing = true
            self:SetScript("OnUpdate", function()
                if not drag then return end
                local cx, cy = GetCursorPosition()
                local dw = ((cx / drag.ue) - drag.cx0) / drag.k
                local dh = (drag.cy0 - (cy / drag.ue)) / drag.k
                local nw = drag.w0
                if r.minW and r.maxW then
                    nw = math.floor(math.max(r.minW, math.min(r.maxW, drag.w0 + dw)) + 0.5)
                end
                local nh = drag.h0
                if drag.hasH then
                    nh = math.floor(math.max(drag.minH, math.min(drag.maxH, drag.h0 + dh)) + 0.5)
                end
                drag.w, drag.h = nw, nh
                f:SetWidth(nw)
                if drag.hasH then f:SetHeight(nh + more) end
                if r.onResize then r.onResize(nw, drag.hasH and nh or nil) end
                GameTooltip:SetOwner(grip, "ANCHOR_RIGHT")
                if drag.hasH then
                    GameTooltip:SetText(("Size: %d x %d"):format(nw, nh), 1, 0.82, 0)
                else
                    GameTooltip:SetText(("Width: %d px"):format(nw), 1, 0.82, 0)
                end
                GameTooltip:Show()
            end)
            return
        end
        local s0 = (f == S.hud and (f:GetScale() or 1)) or B.Size(f)
        local dx0 = math.max(20, (cx0 / ue) - L0)
        local dy0 = math.max(20, T0 - (cy0 / ue))
        drag = { L0 = L0, T0 = T0, ue = ue, w0 = w0, h0 = h0, s0 = s0,
            denom = dx0 * w0 + dy0 * h0, scale = s0 }
        f.sizing = true
        self:SetScript("OnUpdate", function()
            if not drag then return end
            local cx, cy = GetCursorPosition()
            local dx = math.max(10, (cx / drag.ue) - drag.L0)
            local dy = math.max(10, drag.T0 - (cy / drag.ue))
            local ratio = (dx * drag.w0 + dy * drag.h0) / drag.denom
            local ns_scale = math.max(B.MIN, math.min(B.MAX, drag.s0 * ratio))
            drag.scale = ns_scale
            f:SetScale(ns_scale)
            local k1 = B.K(f)
            f:ClearAllPoints()
            if f == S.hud then
                local top = UIParent and UIParent.GetTop and UIParent:GetTop()
                top = top and top * B.K(UIParent) or drag.T0
                f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", drag.L0 / k1, (drag.T0 - top) / k1)
            else
                f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", drag.L0 / k1, drag.T0 / k1)
            end
            GameTooltip:SetOwner(grip, "ANCHOR_RIGHT")
            GameTooltip:SetText(("Size: %d%%"):format(math.floor(ns_scale * 100 + 0.5)), 1, 0.82, 0)
            GameTooltip:Show()
        end)
    end)
    grip:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then StopResize(true) end
    end)
    grip:SetScript("OnHide", function() StopResize(false) end)
    grip:SetScript("OnEnter", function(self)
        if opts.onChromeHover then opts.onChromeHover(true) end
        if ResetCursor then pcall(ResetCursor) end
        if opts.alwaysShow then self:SetAlpha(1) end
        if B.Locked(f) or (opts.ctx and B.Collapsed(opts.ctx)) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local r = opts.resize
        local minH = r and (type(r.minH) == "function" and r.minH() or r.minH)
        local maxH = r and (type(r.maxH) == "function" and r.maxH() or r.maxH)
        if r and minH and maxH and maxH > minH then
            GameTooltip:AddLine("Drag to resize width & height", 1, 0.82, 0)
        elseif r then
            GameTooltip:AddLine("Drag to resize width", 1, 0.82, 0)
        else
            GameTooltip:AddLine("Drag to resize", 1, 0.82, 0)
        end
        GameTooltip:AddLine("Ctrl + mouse wheel to scale text", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function(self)
        if opts.onChromeHover then opts.onChromeHover(false) end
        if opts.alwaysShow then self:SetAlpha(0.65) end
        if not drag then GameTooltip_Hide() end
    end)
    return grip
end

local function Saved()
    if not db then return {} end
    if type(db.hudBoxes) ~= "table" then db.hudBoxes = {} end
    return db.hudBoxes
end
B.Saved = Saved

local function Name(f) return f and f.GetName and f:GetName() end

-- Who Rolled What has a spot for each kind of place ("party", "raid", "world"):
-- entry.at[place]. One you haven't moved it in goes by the entry's own spot, the
-- single one it had before 3.10.6. The size is shared. A drag belongs to the
-- place it began in.
local HOME = { party = "WarpathDungeonHUD", raid = "WarpathRaidHUD", world = "WarpathHUD" }
local function PlaceOf(n)
    local r = n and reg[n]
    if not (r and r.place) then return nil end
    return r.f.dragPlace or r.place()
end

-- The overlay of a kind of place, whatever else is still up as you go through a door.
function B.HomeHUD(place) return _G[HOME[place] or ""] end

local function SpotOf(n)
    local s = n and Saved()[n]
    if type(s) ~= "table" then return nil end
    local here = type(s.at) == "table" and PlaceOf(n)
    local at = here and s.at[here]
    if type(at) == "table" and (at.x or at.to) then return at end
    if s.x or s.to then return s end
    return nil
end

-- the box's spot as saved, nil while it's joined to the column (an entry
-- that only holds a size is still joined)
function B.Spot(f) return SpotOf(Name(f)) end

-- The box's saved size (B.DEF_SCALE when never sized).
function B.Size(f)
    local n = Name(f)
    local s = n and Saved()[n]
    local k = type(s) == "table" and tonumber(s.scale) or nil
    if not k then return B.DefScale(f) end
    return math.max(B.MIN, math.min(B.MAX, k))
end

-- Saved independent width / height for a resizable box (nil when default).
function B.Dims(f)
    local n = Name(f)
    local s = n and Saved()[n]
    if type(s) ~= "table" then return nil, nil end
    return tonumber(s.w), tonumber(s.h)
end

function B.SetDims(f, w, h)
    local n = Name(f)
    if not n or B.Locked(f) then return end
    local saved = Saved()
    local s = type(saved[n]) == "table" and saved[n] or {}
    if w then s.w = math.floor(w + 0.5) end
    if h then s.h = math.floor(h + 0.5) end
    saved[n] = s
end

-- How many screen units one of the box's own units is: its sized scale
-- against UIParent's. GetLeft and friends, and SetPoint offsets, are in the
-- box's own units; spots and snapping work in screen units.
function B.K(f)
    local fe = f and f.GetEffectiveScale and f:GetEffectiveScale()
    local ue = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    if not (fe and ue) or ue == 0 then return 1 end
    return fe / ue
end

-- One edge or size of a box in screen units (nil before it's placed).
function B.Top(f) local v = f:GetTop() return v and v * B.K(f) end
function B.Bottom(f) local v = f:GetBottom() return v and v * B.K(f) end
function B.Left(f) local v = f:GetLeft() return v and v * B.K(f) end
function B.Height(f) return (f:GetHeight() or 0) * B.K(f) end
-- still in the column (never moved, or put back)
function B.Joined(f) return B.Spot(f) == nil end

-- t hangs (directly or through others, or implicitly via joined docking) from f:
-- snapping f to t would create a circular anchor loop (collapsing both frames in WoW).
local function HangsFrom(t, f)
    local fn = Name(f)
    if not (t and fn) then return false end
    local tn = Name(t)
    if tn == fn then return true end
    -- A joined (unmoved) non-primary box implicitly docks to the active primary HUD (or WarpathHUD).
    if tn and not PRIMARY[tn] and B.Joined(t) then
        local active = B.ActiveHUD()
        if fn == Name(active) or fn == "WarpathHUD" or PRIMARY[fn] then return true end
    end
    local seen, n = {}, tn
    while n and not seen[n] do
        if n == fn then return true end
        seen[n] = true
        local s = SpotOf(n)
        n = s and s.to or nil
    end
    -- Also check live WoW anchor chain so no circular SetPoint can ever happen.
    local visited = {}
    local cur = t
    while cur and not visited[cur] do
        if cur == f then return true end
        visited[cur] = true
        if cur.GetPoint then
            local _, rel = cur:GetPoint(1)
            cur = (rel and rel ~= UIParent) and rel or nil
        else
            cur = nil
        end
    end
    return false
end

local function RefreshBackdrop(f)
    if f and f.OnBackdropSizeChanged then pcall(f.OnBackdropSizeChanged, f) end
end

-- Anchor a moved box at its saved spot. false: it's joined to the column
-- (the caller docks it as before). A box in your hand is left alone: the
-- refreshes that run while you drag must not pull it back.
function B.Place(f)
    if f.dragging then return true end
    local size = B.Size(f)
    if f.GetScale and math.abs((f:GetScale() or 1) - size) > 0.001 then
        f:SetScale(size)
        RefreshBackdrop(f)
    end
    local s = B.Spot(f)
    if not s then return false end
    local n = Name(f)
    -- Self-heal: primary overlays are root anchors and must never hang from another box.
    if n and PRIMARY[n] and s.to then
        s.to, s.side, s.dx, s.dy = nil, nil, nil, nil
        if not (s.x and s.y) then
            if not (s.scale or s.w or s.h) then Saved()[n] = nil end
            return false
        end
    end
    -- A box of its own saved on a mug card or the like (before 3.10.6) would
    -- move with it: it goes by the place it was dropped at.
    if n and reg[n] and reg[n].own and s.to and not PRIMARY[s.to] and s.x and s.y then
        s.to, s.side, s.dx, s.dy = nil, nil, nil, nil
    end
    local home = s.to and s.to == HOME[PlaceOf(n) or ""]   -- docked to this place's own overlay
    if home and s == Saved()[n] then
        local at = type(s.at) == "table" and s.at or {}
        s.at = at
        s = { to = s.to, side = s.side, dx = s.dx, dy = s.dy, x = s.x, y = s.y }
        at[PlaceOf(n)] = s
    end
    local t = s.to and _G[s.to]
    -- Don't anchor to a hidden primary HUD from another context (e.g. Dungeon HUD while outdoors).
    -- This place's own still says where the box goes: it stays put when that hides.
    -- (One with a spot for each place goes by its own overlay only: the last place's
    -- can still be up for a moment as you come through the door.)
    if t and s.to and PRIMARY[s.to] and not home and (PlaceOf(n) or t.IsShown and not t:IsShown()) then t = nil end
    local k = B.K(f)   -- saved offsets are screen units; SetPoint takes the box's own
    f:ClearAllPoints()
    if t and t ~= f and not HangsFrom(t, f) then
        local G = B.GAP / k
        if s.side == "below" then f:SetPoint("TOPLEFT", t, "BOTTOMLEFT", (s.dx or 0) / k, -G)
        elseif s.side == "above" then f:SetPoint("BOTTOMLEFT", t, "TOPLEFT", (s.dx or 0) / k, G)
        elseif s.side == "right" then f:SetPoint("TOPLEFT", t, "TOPRIGHT", G, (s.dy or 0) / k)
        else f:SetPoint("TOPRIGHT", t, "TOPLEFT", -G, (s.dy or 0) / k) end
        -- the overlay may have moved since the drop: keep up, for the next login,
        -- when the box can be up before the overlay is
        local r = home and B.Rect(t)
        if r then
            local w, h = (f:GetWidth() or 0) * k, (f:GetHeight() or 0) * k
            if s.side == "below" then s.x, s.y = r[1] + (s.dx or 0), r[4] - B.GAP
            elseif s.side == "above" then s.x, s.y = r[1] + (s.dx or 0), r[2] + B.GAP + h
            elseif s.side == "right" then s.x, s.y = r[3] + B.GAP, r[2] + (s.dy or 0)
            else s.x, s.y = r[1] - B.GAP - w, r[2] + (s.dy or 0) end
        end
    else
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (s.x or 0) / k, (s.y or 0) / k)
    end
    RefreshBackdrop(f)
    return true
end

---------------------------------------------------------------------------
-- Snapping: pure geometry, rects are { l, t, r, b } in UI units (y up).
-- me: the dropped box; cands: { name = rect }. Returns name, side, dx, dy
-- (dx: left edges' offset for above/below; dy: tops' offset for left/right;
-- within SNAP they line up exactly) or nil.
---------------------------------------------------------------------------
function B.FindSnap(me, cands)
    local SN, G = B.SNAP, B.GAP
    local l, t, r, b = me[1], me[2], me[3], me[4]
    local best, bd
    local function Try(name, side, d, dx, dy)
        d = math.abs(d)
        if d <= SN and (not bd or d < bd) then
            if dx and math.abs(dx) <= SN then dx = 0 end
            if dy and math.abs(dy) <= SN then dy = 0 end
            best, bd = { name, side, dx, dy }, d
        end
    end
    for name, c in pairs(cands) do
        local cl, ct, cr, cb = c[1], c[2], c[3], c[4]
        local hOver = l < cr and r > cl
        local vOver = b < ct and t > cb
        if hOver then
            Try(name, "below", t - (cb - G), l - cl, nil)
            Try(name, "above", b - (ct + G), l - cl, nil)
        end
        if vOver then
            Try(name, "right", l - (cr + G), nil, t - ct)
            Try(name, "left", r - (cl - G), nil, t - ct)
        end
    end
    if best then return best[1], best[2], best[3], best[4] end
end

-- in screen units, so boxes of different sizes compare (3.10.2)
local function Rect(f)
    local l, t, r, b = f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom()
    local k = B.K(f)
    if l and t and r and b then return { l * k, t * k, r * k, b * k } end
end
B.Rect = Rect

-- Everything a dropped box could snap to: the war table and the other shown
-- boxes, but none hanging from it (they move with it). A box of its own snaps
-- to the overlays only: the others come, go and move, and would take it along.
local function Candidates(f)
    local out = {}
    local active = B.ActiveHUD()
    if active and active ~= f and Name(active) then out[Name(active)] = Rect(active) end
    if S.hud and S.hud:IsShown() then out.WarpathHUD = Rect(S.hud) end
    local own = reg[Name(f)] and reg[Name(f)].own
    for _, n in ipairs(order) do
        local o = reg[n].f
        if o ~= f and o:IsShown() and not (own and not PRIMARY[n]) and not HangsFrom(o, f) then out[n] = Rect(o) end
    end
    return out
end

-- Put every box where it belongs: moved boxes at their spots, the column
-- docked again (Hud.lua and Gesture.lua's own docking).
function B.Relayout()
    for _, n in ipairs(order) do
        local f = reg[n].f
        if not (f.dragging or (reg[n].secure and InCombatLockdown and InCombatLockdown())) then B.Place(f) end
    end
    if ns.AllyAskRefresh then ns.AllyAskRefresh() end
    if ns.SightRefresh then ns.SightRefresh() end
    if ns.Gesture and ns.Gesture.Redock then ns.Gesture.Redock() end
    if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end
    if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
    if ns.HudRolls and ns.HudRolls.Relayout then ns.HudRolls.Relayout() end
end

-- Where a dropped box goes: snapped to a box, back in the column, or free.
function B.Drop(f)
    local n, me = Name(f), Rect(f)
    if not (n and me) then return end
    local here = PlaceOf(n)
    f.dragPlace = nil
    local to, side, dx, dy = B.FindSnap(me, Candidates(f))
    if here ~= PlaceOf(n) then to = nil end   -- carried through a door
    local spot
    local solo = reg[n] and reg[n].solo
    local own = reg[n] and reg[n].own
    if to and dx == 0 and not solo and not own and side == "below"
        and (to == "WarpathHUD" or (reg[to] and B.Joined(reg[to].f))) then
        spot = nil   -- under the table or the column's last box: joined again
    elseif to and dx == 0 and solo and side == "above" and to == "WarpathHUD" then
        spot = nil   -- the counter back on top of the table
    elseif to then
        spot = { to = to, side = side, dx = dx, dy = dy, x = me[1], y = me[2] }
    else
        spot = { x = me[1], y = me[2] }
    end
    -- Primary HUD overlays are root snap targets (like WarpathHUD): never save a
    -- `to` snap onto a child/popout box, which would form a circular anchor loop.
    if spot and IsPrimary(f) then
        spot.to, spot.side, spot.dx, spot.dy = nil, nil, nil, nil
        to, side = nil, nil
    end
    -- enemies nearby keeps a place of its own (its secure buttons follow it
    -- only out of combat, so it never hangs from a box that could move in one)
    if spot and reg[n] and reg[n].secure then spot.to, spot.side = nil, nil end
    -- the box keeps its size & dims wherever it goes (3.10.2 / 3.10.3)
    local prev = Saved()[n]
    if here and spot then   -- this place's spot; the rest of the entry stays
        prev = type(prev) == "table" and prev or {}
        prev.at = type(prev.at) == "table" and prev.at or {}
        prev.at[here] = spot
        Saved()[n] = prev
        if to then B.Flash(f) end
        B.Relayout()
        return to, side
    end
    local size = B.Size(f)
    if math.abs(size - B.DefScale(f)) > 0.001 then
        spot = spot or {}
        spot.scale = size
    end
    if type(prev) == "table" and (prev.w or prev.h) then
        spot = spot or {}
        spot.w, spot.h = prev.w, prev.h
    end
    Saved()[n] = spot
    if to then B.Flash(f) end
    B.Relayout()
    return to, side
end

function B.Flash(f)
    if not f.SetBackdropBorderColor then return end
    f:SetBackdropBorderColor(1, 0.84, 0.1, 1)
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, function()
            if ns.SightRefresh and (f == ns.Sightings) then ns.SightRefresh()
            else f:SetBackdropBorderColor(1, 0.82, 0, 0.9) end
        end)
    end
end

function B.Locked(f)
    if B.IsLocked() then return true end
    local n = Name(f)
    return n and reg[n] and reg[n].secure and InCombatLockdown and InCombatLockdown() and true or false
end

function B.DragStart(f)
    if B.Locked(f) or f.phase == "in" or f.phase == "out" then return end
    local l, t = f:GetLeft(), f:GetTop()
    if not (l and t) then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    f.dragPlace = PlaceOf(Name(f))
    f.dragging = true
    f:StartMoving()
end

function B.DragStop(f)
    if not f.dragging then return end
    f:StopMovingOrSizing()
    if f.SetUserPlaced then f:SetUserPlaced(false) end   -- our spot, not the client's layout cache
    f.dragging = nil
    f.droppedAt = GetTime and GetTime() or 0
    B.Drop(f)
    if f.home then f.home = { f:GetPoint() } end   -- a mug block's countdown slides from here
    if ns.Tour and ns.Tour.OnLayoutAction then ns.Tour.OnLayoutAction("move") end
end

-- A click that ends a drag isn't a click.
function B.JustDropped(f)
    local now = GetTime and GetTime() or 0
    return f.droppedAt and now - f.droppedAt < 0.3 or false
end

-- hover: the move cursor, a brighter edge, the hint in the box's hover
local HOVER = { 1, 0.92, 0.45, 1 }
local hovered   -- the box under the mouse (it takes the wheel while Ctrl is down)
local function KeepsWheel(f)
    local n = Name(f)
    return n and reg[n] and reg[n].keepWheel and true or false
end
local function WheelFor(f)
    if f and f.EnableMouseWheel then
        if KeepsWheel(f) then
            f:EnableMouseWheel(true)
            return
        end
        f:EnableMouseWheel((not B.IsLocked() and IsControlKeyDown and IsControlKeyDown()) and true or false)
    end
end
function B.Hover(f)
    hovered = f
    WheelFor(f)
    if ResetCursor then pcall(ResetCursor) end
end
function B.Unhover(f)
    if hovered == f then hovered = nil end
    if f and f.EnableMouseWheel and not KeepsWheel(f) then f:EnableMouseWheel(false) end
end
local function Enter(f)
    hovered = f
    WheelFor(f)
    if B.Locked(f) then return end
    if SetCursor then pcall(SetCursor, "UI_MOVE_CURSOR") end
    if not f.edgeWas and f.GetBackdropBorderColor and f.SetBackdropBorderColor then
        local r, g, b, a = f:GetBackdropBorderColor()
        f.edgeWas = { r, g, b, a }
        f:SetBackdropBorderColor(unpack(HOVER))
    end
    if GameTooltip:IsOwned(f) then
        GameTooltip:AddLine(B.HINT, 0.63, 0.63, 0.63)
        GameTooltip:AddLine(B.SIZE_HINT, 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end
end
local function Leave(f)
    if hovered == f then hovered = nil end
    if f.EnableMouseWheel and not KeepsWheel(f) then f:EnableMouseWheel(false) end
    if ResetCursor then pcall(ResetCursor) end
    local w = f.edgeWas
    f.edgeWas = nil
    if w and f.GetBackdropBorderColor then
        local r, g, b = f:GetBackdropBorderColor()
        -- put the edge back unless something (the heat rule) has changed it since
        if math.abs((r or 0) - HOVER[1]) < 0.01 and math.abs((g or 0) - HOVER[2]) < 0.01 and math.abs((b or 0) - HOVER[3]) < 0.01 then
            f:SetBackdropBorderColor(w[1], w[2], w[3], w[4])
        end
    end
end
B.Enter, B.Leave = Enter, Leave

-- opts.secure: holds still in a fight. opts.solo: never rejoins the column
-- by a drop (the mug counter sits on top of the table, not in the column).
-- opts.own: not part of the column. It snaps to the overlays only and stays
-- where it's dropped, under one too (Who Rolled What).
-- opts.place: says which kind of place you're in, for a box with a spot in each.
-- opts.keepWheel: frame owns its own OnMouseWheel (scrolling) and forwards Ctrl+wheel to B.Wheel.
function B.Register(f, opts)
    local n = Name(f)
    if not n or reg[n] then return end
    opts = opts or {}
    reg[n] = { f = f, secure = opts.secure, solo = opts.solo, own = opts.own, place = opts.place, keepWheel = opts.keepWheel }
    order[#order + 1] = n
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", B.DragStart)
    f:SetScript("OnDragStop", B.DragStop)
    f:HookScript("OnEnter", Enter)
    f:HookScript("OnLeave", Leave)
    if not opts.keepWheel then f:SetScript("OnMouseWheel", B.Wheel) end
    B.Place(f)
end

function B.Registered(name) return reg[name] and reg[name].f or nil end

---------------------------------------------------------------------------
-- Sizing (3.10.2): Ctrl + mouse wheel over a box, 70% to 200%.
---------------------------------------------------------------------------

-- The war table keeps its own place (db.hud), so it re-anchors itself here:
-- its top-left corner stays where it is on screen.
local function SizeTable(hud, size)
    local l, t, k0 = hud:GetLeft(), hud:GetTop(), B.K(hud)
    hud:SetScale(size)
    if not (l and t) then return end
    local L, T, k1 = l * k0, t * k0, B.K(hud)
    local top = UIParent:GetTop()
    top = top and top * B.K(UIParent) or T
    hud:ClearAllPoints()
    hud:SetPoint("TOPLEFT", UIParent, "TOPLEFT", L / k1, (T - top) / k1)
    if db then
        local _, _, _, x, y = hud:GetPoint(1)
        db.hud = { "TOPLEFT", x, y }
    end
end

-- Hang the war table by its top left, where it is. A drag leaves it by whichever
-- point is nearest, often the middle of an edge: collapsing it then moved its top,
-- and every box docked to it. Goes by the anchor, not by edges just changed.
function B.TableTopLeft(hud)
    local p, _, _, x, y = hud:GetPoint(1)
    if not p or p == "TOPLEFT" or hud.dragging then return end
    local k = B.K(hud)
    local W, H = (UIParent:GetWidth() or 0) / k, (UIParent:GetHeight() or 0) / k
    if W <= 0 or H <= 0 then return end
    local w, h = hud:GetWidth() or 0, hud:GetHeight() or 0
    x = (x or 0) + (p:find("LEFT") and 0 or p:find("RIGHT") and W - w or (W - w) / 2)
    y = (y or 0) - (p:find("TOP") and 0 or p:find("BOTTOM") and H - h or (H - h) / 2)
    hud:ClearAllPoints()
    hud:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
    if db and db.hud then db.hud = { "TOPLEFT", x, y } end
end

-- Size a box (or the war table) to `size` (clamped, to the step), save it.
function B.SetSize(f, size, smooth)
    local n = Name(f)
    if not n or f.dragging or B.Locked(f) then return end
    local step = smooth and 0.02 or B.STEP
    size = math.max(B.MIN, math.min(B.MAX, math.floor(size / step + 0.5) * step))
    local saved = Saved()
    local s = type(saved[n]) == "table" and saved[n] or nil
    -- Keep unmoved solo overlays anchored at their current screen top-left when resized
    if f ~= S.hud and not (s and (s.x or s.to)) and reg[n] and reg[n].solo and f.GetLeft and f.GetTop then
        local l, t, k0 = f:GetLeft(), f:GetTop(), B.K(f)
        if l and t then
            s = s or {}
            s.x, s.y = l * k0, t * k0
            saved[n] = s
        end
    end
    if math.abs(size - B.DefScale(f)) < (smooth and 0.015 or 0.001) then
        size = B.DefScale(f)
        if s then
            s.scale = nil
            if not (s.x or s.to or s.w or s.h or s.at) then saved[n] = nil end
        end
    else
        if not s then s = {} saved[n] = s end
        s.scale = size
    end
    if f == S.hud then SizeTable(f, size)
    else
        f:SetScale(size)
        RefreshBackdrop(f)
    end
    B.Relayout()
    if f.home and f.GetPoint then f.home = { f:GetPoint() } end   -- a mug block's countdown slides from here
    return size
end

-- the wheel turned over a box: only with Ctrl held (else it isn't ours)
function B.Wheel(f, delta)
    if B.IsLocked() or not (IsControlKeyDown and IsControlKeyDown()) then return end
    local now = f == S.hud and (f:GetScale() or 1) or B.Size(f)
    local nextSize = B.SetSize(f, now + (delta > 0 and B.STEP or -B.STEP))
    if nextSize and ns.Tour and ns.Tour.OnLayoutAction then ns.Tour.OnLayoutAction("rescale") end
end

-- The war table: sized like the boxes (Hud.lua calls this once it's made).
function B.Table(hud)
    local size = B.Size(hud)
    if math.abs(size - 1) > 0.001 then hud:SetScale(size) end
    hud:HookScript("OnEnter", Enter)
    hud:HookScript("OnLeave", Leave)
    hud:SetScript("OnMouseWheel", B.Wheel)
end

-- Ctrl pressed or let go while over a box: it takes the wheel, or gives it
-- back to the camera.
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("MODIFIER_STATE_CHANGED")
    ev:SetScript("OnEvent", function() if hovered then WheelFor(hovered) end end)
    B.ModEvents = ev
end

---------------------------------------------------------------------------
-- Slides (3.10.2, Joe 01:37Z Dec 20: "boxes should animate on/off"; AD
-- 01:50Z): the ally request and enemies nearby come and go as the mug blocks do (Gesture.lua): in from SLIDE
-- units left of their place, fading in, and back out the same way, SLIDE_T s
-- each. Only appearing and leaving animate: a box that's already up and
-- changes (new names, a new offer) stays where it is (AD's build rule).
-- The refresh code still places a box as before; B.Placed(f) after it keeps
-- a slide under way going from the new place. One driver frame moves them
-- all.
---------------------------------------------------------------------------
B.SLIDE, B.SLIDE_T = -120, 0.3
local sliding = {}   -- frame -> true while it slides
local driver

local function Offset(f)
    local s = f.slide
    if not s or not s.base then return end
    local b = s.base
    f:ClearAllPoints()
    f:SetPoint(b[1], b[2], b[3], (b[4] or 0) + s.dx, b[5] or 0)
    s.last = (b[4] or 0) + s.dx
end

-- After the refresh code has (re)placed a box: a slide goes on from there.
-- Idempotent when called twice in a row on the already-offset point.
function B.Placed(f)
    local s = f and f.slide
    if not s then return end
    local p, rel, rp, x, y = f:GetPoint(1)
    if not p then return end
    if s.base and s.last and p == s.base[1] and rel == s.base[2] and rp == s.base[3]
        and math.abs((x or 0) - s.last) < 0.01 and math.abs((y or 0) - (s.base[5] or 0)) < 0.01 then
        return
    end
    s.base = { p, rel, rp, x, y }
    Offset(f)
end

-- How far a box stands off its place now (its own units; 0 when still).
function B.SlideDx(f) return f and f.slide and f.slide.dx or 0 end

-- The box's resting screen rect (where it ends up, immune to mid-slide
-- clamping or stale GetLeft/GetRight on the frame that just called SetPoint).
function B.BaseRect(f)
    if not f then return nil end
    local k = B.K(f)
    local s = f.slide
    if s and s.base and f.GetWidth and f.GetHeight then
        local p, rel, rp, x, y = s.base[1], s.base[2], s.base[3], s.base[4] or 0, s.base[5] or 0
        local w, h = (f:GetWidth() or 0) * k, (f:GetHeight() or 0) * k
        local rx, ry
        if rel == UIParent then
            local uw, uh = (UIParent:GetWidth() or 1920), (UIParent:GetHeight() or 768)
            if rp == "TOPLEFT" then rx, ry = 0, uh
            elseif rp == "TOPRIGHT" then rx, ry = uw, uh
            elseif rp == "BOTTOMLEFT" then rx, ry = 0, 0
            elseif rp == "BOTTOMRIGHT" then rx, ry = uw, 0
            elseif rp == "CENTER" then rx, ry = uw / 2, uh / 2
            end
        elseif rel and rel.GetLeft then
            local pr = B.BaseRect(rel)
            if pr then
                if rp == "TOPLEFT" then rx, ry = pr[1], pr[2]
                elseif rp == "TOPRIGHT" then rx, ry = pr[3], pr[2]
                elseif rp == "BOTTOMLEFT" then rx, ry = pr[1], pr[4]
                elseif rp == "BOTTOMRIGHT" then rx, ry = pr[3], pr[4]
                end
            end
        end
        if rx and ry then
            local ax, ay = rx + x * k, ry + y * k
            local l, t
            if p == "TOPLEFT" then l, t = ax, ay
            elseif p == "TOPRIGHT" then l, t = ax - w, ay
            elseif p == "BOTTOMLEFT" then l, t = ax, ay + h
            elseif p == "BOTTOMRIGHT" then l, t = ax - w, ay + h
            end
            if l and t then return { l, t, l + w, t - h } end
        end
    end
    local r = B.Rect(f)
    if r and s and s.dx and s.dx ~= 0 then
        local dx = s.dx * k
        r = { r[1] - dx, r[2], r[3] - dx, r[4] }
    end
    return r
end

---------------------------------------------------------------------------
-- Pop-out lines (the boss kill line, a grudge in the group) hang from the
-- overlay but aren't in the column, so they look for a free place: under it,
-- past anything already there (Who Rolled What, a mug card), else over it,
-- else beside it. They always give way; the boxes don't move for them.
---------------------------------------------------------------------------
B.POPS = { "WarpathPartyGrudge", "WarpathBossSplit" }

local function Hits(l, t, r, b, c)
    return l < c[3] - 0.5 and r > c[1] + 0.5 and b < c[2] - 0.5 and t > c[4] + 0.5
end

-- Where f's anchor puts it, as a screen rect. A box placed a moment ago can
-- still read as being at its old place (GetLeft and friends, until the game
-- lays it out), so this goes by the anchor, and by its anchor's, up to one it
-- can't work out: a box in your hand, or one hung by a middle or by two points.
local CORNER = { TOPLEFT = { 1, 2 }, TOPRIGHT = { 3, 2 }, BOTTOMLEFT = { 1, 4 }, BOTTOMRIGHT = { 3, 4 } }
local function Where(f, depth)
    if f.slide or f.dragging or f.sizing or (depth or 0) > 8 or not f.GetPoint
        or (f.GetNumPoints and f:GetNumPoints() ~= 1) then return B.BaseRect(f) end
    local p, rel, rp, x, y = f:GetPoint(1)
    local mine, theirs = CORNER[p], CORNER[rp]
    if not (mine and theirs and rel) then return B.BaseRect(f) end
    local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 768
    local r = rel == UIParent and { 0, sh, sw, 0 } or Where(rel, (depth or 0) + 1)
    if not r then return B.BaseRect(f) end
    local k = B.K(f)
    local w, h = (f:GetWidth() or 0) * k, (f:GetHeight() or 0) * k
    local l = r[theirs[1]] + (x or 0) * k - (mine[1] == 3 and w or 0)
    local t = r[theirs[2]] + (y or 0) * k + (mine[2] == 4 and h or 0)
    if reg[Name(f) or ""] then   -- the game keeps these on the screen
        l = math.max(0, math.min(l, sw - w))
        t = math.min(sh, math.max(t, h))
    end
    return { l, t, l + w, t - h }
end

-- Every box on screen but f, as screen rects.
local function Taken(f)
    local out, seen = {}, { [f] = true }
    local function Add(o)
        if not o or seen[o] or not o:IsShown() then return end
        seen[o] = true
        out[#out + 1] = Where(o)
    end
    for n in pairs(PRIMARY) do Add(_G[n]) end
    for _, n in ipairs(order) do Add(reg[n].f) end
    for _, n in ipairs(B.POPS) do Add(_G[n]) end
    return out
end

-- The first top edge at or under `t` where a w x h box at `l` covers none of `rects`.
function B.Below(l, t, w, h, rects)
    for _ = 1, #rects + 1 do
        local hit
        for _, c in ipairs(rects) do
            if Hits(l, t, l + w, t - h, c) then t, hit = c[4] - B.GAP, true end
        end
        if not hit then break end
    end
    return t
end

-- Put pop-out f in the first free place round `anchor`, following it.
function B.PlacePop(f, anchor)
    local a = Where(anchor)
    if not a then return end
    local k, G = B.K(f), B.GAP
    local w, h = (f:GetWidth() or 0) * k, (f:GetHeight() or 0) * k
    local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 768
    local rects = Taken(f)
    local l, t = a[1], B.Below(a[1], a[4] - G, w, h, rects)
    if t - h < 0 then
        -- { left, top, step past a box in the way }
        local tries = {
            { a[1], a[2] + G + h, function(c, x) return x, c[2] + G + h end },
            { a[3] + G, a[2], function(c, _, y) return c[3] + G, y end },
            { a[1] - G - w, a[2], function(c, _, y) return c[1] - G - w, y end },
        }
        for _, try in ipairs(tries) do
            local x, y = try[1], try[2]
            for _ = 1, #rects + 1 do
                local hit
                for _, c in ipairs(rects) do
                    if Hits(x, y, x + w, y - h, c) then x, y = try[3](c, x, y) hit = true end
                end
                if not hit then break end
            end
            if x >= 0 and x + w <= sw and y <= sh and y - h >= 0 then l, t = x, y break end
        end
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", anchor, "TOPLEFT", (l - a[1]) / k, (t - a[2]) / k)
end

-- f was just placed: if it covers box o, it takes the first free place round
-- `anchor` instead (round o when no overlay is up). Its saved spot is kept.
function B.GiveWay(f, o, anchor)
    if f.dragging or not (o and o:IsShown()) or HangsFrom(o, f) then return end
    local r, c = Where(f), Where(o)
    if r and c and Hits(r[1], r[2], r[3], r[4], c) then B.PlacePop(f, anchor or o) end
end

local function Done(f, out)
    local s = f.slide
    sliding[f] = nil
    f.slide, f.phase = nil, nil
    if s and s.base then
        f:ClearAllPoints()
        f:SetPoint(s.base[1], s.base[2], s.base[3], s.base[4] or 0, s.base[5] or 0)
    end
    f:SetAlpha(1)
    if out then
        f:Hide()
        B.Relayout()   -- the column closes up, moved boxes go back to their spots
    end
end

function B.SlideStep(el)
    for f in pairs(sliding) do
        local s = f.slide
        if not s then sliding[f] = nil
        else
            -- placed again since the last step (a refresh): go on from the new place
            local p, rel, rp, x = f:GetPoint(1)
            if s.base and (rel ~= s.base[2] or p ~= s.base[1] or math.abs((x or 0) - (s.last or 0)) > 0.01) then B.Placed(f) end
            s.t = s.t + el
            local u = math.min(1, s.t / B.SLIDE_T)
            if s.dir == "in" then
                s.dx = B.SLIDE * (1 - u) ^ 3
                f:SetAlpha(u)
            else
                s.dx = B.SLIDE * u * u
                f:SetAlpha(1 - u)
            end
            Offset(f)
            if u >= 1 then Done(f, s.dir == "out") end
        end
    end
    if not next(sliding) and driver then driver:Hide() end
end

local function Drive(f)
    sliding[f] = true
    if not driver then
        driver = CreateFrame("Frame")
        driver:SetScript("OnUpdate", function(_, el) B.SlideStep(el) end)
        B.driver = driver
    end
    driver:Show()
end

-- show = true: the box comes (slides in unless it's up already); false: it
-- goes (slides out). Replaces f:SetShown(show) for the four boxes.
function B.Slide(f, show)
    if not f then return end
    local s = f.slide
    if show then
        if f:IsShown() and not (s and s.dir == "out") then return end   -- up already: no slide again
        local from = 0
        if s and s.dir == "out" then from = 1 - math.min(1, s.t / B.SLIDE_T) end   -- turns back where it is
        if f.dragging then f:Show() return end
        local was = f:IsShown()
        f:Show()
        if B.SLIDE_T <= 0 then Done(f, false) return end   -- no slides (the test harness has no frames to step)
        f.slide = { dir = "in", t = from * B.SLIDE_T, dx = B.SLIDE * (1 - from) ^ 3 }
        f.phase = "in"
        if not was then f:SetAlpha(from) end
        B.Placed(f)
        Drive(f)
    else
        if not f:IsShown() or (s and s.dir == "out") then return end
        if B.SLIDE_T <= 0 then Done(f, false) f:Hide() return end   -- at once, as before 3.10.2
        local from = 0
        if s and s.dir == "in" then from = 1 - math.min(1, s.t / B.SLIDE_T) end
        -- anything docked under it is pinned where it stands (Gesture.lua)
        if ns.Gesture and ns.Gesture.Unhook then ns.Gesture.Unhook(f) end
        f.slide = { dir = "out", t = from * B.SLIDE_T, dx = (s and s.dx) or 0, base = s and s.base }
        f.phase = "out"
        if not f.slide.base then
            local p, rel, rp, x, y = f:GetPoint(1)
            if p then f.slide.base = { p, rel, rp, x, y } f.slide.last = x end
        end
        Drive(f)
    end
end

-- At once, no slide (a tour sample put away, a reload).
function B.Unslide(f, show)
    if not f then return end
    if f.slide then Done(f, false) end
    f:SetShown(show and true or false)
end

-- /warpath table reset: every box back in the column at its default size, and
-- the war table back at its default spot and size.
function B.Reset()
    if db then
        db.hudBoxes = {}
        db.hud = nil
    end
    for _, n in ipairs(order) do
        local f = reg[n].f
        f:SetScale(B.DefScale(f))
        RefreshBackdrop(f)
        if f.ResetDims then pcall(f.ResetDims, f) end
    end
    if S.hud then
        local def = B.DefScale(S.hud)
        if S.hud.ResetPos then
            if math.abs((S.hud:GetScale() or 1) - def) > 0.001 then S.hud:SetScale(def) end
            pcall(S.hud.ResetPos, S.hud)
        elseif math.abs((S.hud:GetScale() or 1) - def) > 0.001 then
            SizeTable(S.hud, def)
        end
        RefreshBackdrop(S.hud)
        if S.hud.ResetDims then pcall(S.hud.ResetDims, S.hud) end
    end
    if ns.HudBattle and ns.HudBattle.ResetPlace then ns.HudBattle.ResetPlace() end
    B.Relayout()
end
