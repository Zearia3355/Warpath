-- Warpath: HudBoxes
-- 3.11 (Joe 22:58Z Dec 19: "Can those HUD boxes be dragged around
-- independently? They should"; 23:08Z: "Include snapping to each other").
-- Every box around the war table can be dragged on its own: the grudge
-- offer, the ally request, enemies nearby, the grudge in sight, the mug
-- offer, the mug arrival and the mug counter.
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

local db, gdb, cfg
ns.OnBind(function() db, gdb, cfg = ns.db, ns.gdb, ns.cfg end)

if ns.C and ns.C.CFG_DEFAULTS then
    for k, v in pairs({ dgHud = true, raidHud = true, hudLocked = false }) do
        if ns.C.CFG_DEFAULTS[k] == nil then ns.C.CFG_DEFAULTS[k] = v end
    end
end

local reg, order = {}, {}   -- name -> { f, secure }; registration order
local reminded = {}         -- ctx -> true once hide reminder printed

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

function B.ToggleActiveHUD()
    local c = ns.cfg
    if not c then return end
    local ok, inside, kind = pcall(IsInInstance or function() return false, "none" end)
    if ok and inside == true and kind == "party" then
        c.dgHud = (c.dgHud == false) and true or false
        if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
    elseif ok and inside == true and kind == "raid" then
        c.raidHud = (c.raidHud == false) and true or false
        if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
    elseif ok and inside == true and (kind == "pvp" or kind == "arena") then
        c.bgHud = (c.bgHud == false) and true or false
        if ns.HudBattle and ns.HudBattle.Relayout then ns.HudBattle.Relayout() end
    else
        c.hudShown = not c.hudShown
        if S.hud then S.hud:SetShown(c.hudShown and not S.inInstance) end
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
            B.SetCollapsed(opts.ctx, not B.Collapsed(opts.ctx))
            opts.onCollapse()
        end }
    end
    if opts.onHide then
        items[#items + 1] = { text = "Hide " .. (opts.label or "Overlay"), func = function()
            opts.onHide()
            if opts.ctx and not reminded[opts.ctx] and ns.Print then
                reminded[opts.ctx] = true
                ns.Print((opts.label or "Overlay") .. " hidden. Shift-click the minimap button or type /wpath hud to bring it back.")
            end
        end }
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
    col:SetPoint("TOPRIGHT", -24, -7)
    col:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    col.tx = col:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    col.tx:SetPoint("CENTER")
    col.tx:SetTextColor(1, 0.82, 0)
    col:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    col:SetAlpha(0)
    col:SetScript("OnClick", function()
        B.SetCollapsed(opts.ctx, not B.Collapsed(opts.ctx))
        if opts.onCollapse then opts.onCollapse() end
    end)
    col:SetScript("OnEnter", function(self)
        f.chromeHover = true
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
    cls:SetPoint("TOPRIGHT", -8, -7)
    cls:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    cls.tx = cls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cls.tx:SetPoint("CENTER")
    cls.tx:SetText("×")
    cls.tx:SetTextColor(0.85, 0.72, 0.35)
    cls:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    cls:SetAlpha(0)
    cls:SetScript("OnClick", function()
        if opts.onHide then opts.onHide() end
        if opts.ctx and not reminded[opts.ctx] and ns.Print then
            reminded[opts.ctx] = true
            ns.Print((opts.label or "Overlay") .. " hidden. Shift-click the minimap button or type /wpath hud to bring it back.")
        end
    end)
    cls:SetScript("OnEnter", function(self)
        f.chromeHover = true
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Hide " .. (opts.label or "Overlay"), 1, 1, 1)
        GameTooltip:Show()
    end)
    cls:SetScript("OnLeave", function()
        f.chromeHover = false
        GameTooltip_Hide()
    end)

    local function UpdateGlyph()
        col.tx:SetText(B.Collapsed(opts.ctx) and "▸" or "▾")
    end
    UpdateGlyph()

    local alpha = 0
    local fade = CreateFrame("Frame", nil, f)
    fade:SetScript("OnUpdate", function(_, el)
        local hideInCombat = B.IsLocked() and InCombatLockdown and InCombatLockdown()
        local want = (not hideInCombat and (f.chromeHover or (f.IsMouseOver and f:IsMouseOver()))) and 1 or 0
        if math.abs(alpha - want) < 0.01 then
            alpha = want
            col:SetAlpha(alpha)
            cls:SetAlpha(alpha)
            if opts.crest and opts.crest.SetAlpha then opts.crest:SetAlpha(1 - 0.65 * alpha) end
            return
        end
        local step = el / 0.15
        if want > alpha then alpha = math.min(1, alpha + step) else alpha = math.max(0, alpha - step) end
        col:SetAlpha(alpha)
        cls:SetAlpha(alpha)
        if opts.crest and opts.crest.SetAlpha then opts.crest:SetAlpha(1 - 0.65 * alpha) end
    end)
    f.collapseBtn, f.hideBtn, f.UpdateChromeGlyph = col, cls, UpdateGlyph
end

local function Saved()
    if not db then return {} end
    if type(db.hudBoxes) ~= "table" then db.hudBoxes = {} end
    return db.hudBoxes
end
B.Saved = Saved

local function Name(f) return f and f.GetName and f:GetName() end

-- the box's spot as saved, nil while it's joined to the column (an entry
-- that only holds a size is still joined)
function B.Spot(f)
    local n = Name(f)
    local s = n and Saved()[n]
    if type(s) == "table" and (s.x or s.to) then return s end
    return nil
end

-- The box's saved size (1 when never sized).
function B.Size(f)
    local n = Name(f)
    local s = n and Saved()[n]
    local k = type(s) == "table" and tonumber(s.scale) or nil
    if not k then return 1 end
    return math.max(B.MIN, math.min(B.MAX, k))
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

-- t hangs (directly or through others) from f: snapping f to t would loop
local function HangsFrom(t, f)
    local seen, n = {}, Name(t)
    while n and not seen[n] do
        if n == Name(f) then return true end
        seen[n] = true
        local s = Saved()[n]
        n = s and s.to or nil
    end
    return false
end

-- Anchor a moved box at its saved spot. false: it's joined to the column
-- (the caller docks it as before).
function B.Place(f)
    local size = B.Size(f)
    if f.GetScale and math.abs((f:GetScale() or 1) - size) > 0.001 then f:SetScale(size) end
    local s = B.Spot(f)
    if not s then return false end
    local t = s.to and _G[s.to]
    local k = B.K(f)   -- saved offsets are screen units; SetPoint takes the box's own
    f:ClearAllPoints()
    if t and t ~= f and not HangsFrom(t, f) then
        local G = B.GAP / k
        if s.side == "below" then f:SetPoint("TOPLEFT", t, "BOTTOMLEFT", (s.dx or 0) / k, -G)
        elseif s.side == "above" then f:SetPoint("BOTTOMLEFT", t, "TOPLEFT", (s.dx or 0) / k, G)
        elseif s.side == "right" then f:SetPoint("TOPLEFT", t, "TOPRIGHT", G, (s.dy or 0) / k)
        else f:SetPoint("TOPRIGHT", t, "TOPLEFT", -G, (s.dy or 0) / k) end
    else
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (s.x or 0) / k, (s.y or 0) / k)
    end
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
-- boxes, but none hanging from it (they move with it).
local function Candidates(f)
    local out = {}
    local active = B.ActiveHUD()
    if active and active ~= f and Name(active) then out[Name(active)] = Rect(active) end
    if S.hud and S.hud:IsShown() then out.WarpathHUD = Rect(S.hud) end
    for _, n in ipairs(order) do
        local o = reg[n].f
        if o ~= f and o:IsShown() and not HangsFrom(o, f) then out[n] = Rect(o) end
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
    if ns.GrudgeOfferRefresh then ns.GrudgeOfferRefresh() end
    if ns.AllyAskRefresh then ns.AllyAskRefresh() end
    if ns.SightRefresh then ns.SightRefresh() end
    if ns.Gesture and ns.Gesture.Redock then ns.Gesture.Redock() end
    if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end
    if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
end

-- Where a dropped box goes: snapped to a box, back in the column, or free.
function B.Drop(f)
    local n, me = Name(f), Rect(f)
    if not (n and me) then return end
    local to, side, dx, dy = B.FindSnap(me, Candidates(f))
    local spot
    local solo = reg[n] and reg[n].solo
    if to and dx == 0 and not solo and side == "below"
        and (to == "WarpathHUD" or (reg[to] and B.Joined(reg[to].f))) then
        spot = nil   -- under the table or the column's last box: joined again
    elseif to and dx == 0 and solo and side == "above" and to == "WarpathHUD" then
        spot = nil   -- the counter back on top of the table
    elseif to then
        spot = { to = to, side = side, dx = dx, dy = dy, x = me[1], y = me[2] }
    else
        spot = { x = me[1], y = me[2] }
    end
    -- enemies nearby keeps a place of its own (its secure buttons follow it
    -- only out of combat, so it never hangs from a box that could move in one)
    if spot and reg[n] and reg[n].secure then spot.to, spot.side = nil, nil end
    -- the box keeps its size wherever it goes (3.10.2)
    local size = B.Size(f)
    if math.abs(size - 1) > 0.001 then
        spot = spot or {}
        spot.scale = size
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
end

-- A click that ends a drag isn't a click (the grudge in sight opens the
-- Grudges page on a click).
function B.JustDropped(f)
    local now = GetTime and GetTime() or 0
    return f.droppedAt and now - f.droppedAt < 0.3 or false
end

-- hover: the move cursor, a brighter edge, the hint in the box's hover
local HOVER = { 1, 0.92, 0.45, 1 }
local hovered   -- the box under the mouse (it takes the wheel while Ctrl is down)
local function WheelFor(f)
    if f and f.EnableMouseWheel then
        f:EnableMouseWheel((not B.IsLocked() and IsControlKeyDown and IsControlKeyDown()) and true or false)
    end
end
local function Enter(f)
    hovered = f
    WheelFor(f)
    if B.Locked(f) then return end
    if SetCursor then pcall(SetCursor, "UI_MOVE_CURSOR") end
    if f.GetBackdropBorderColor and f.SetBackdropBorderColor then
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
    if f.EnableMouseWheel then f:EnableMouseWheel(false) end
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

-- opts.secure: holds still in a fight. opts.solo: never rejoins the column
-- by a drop (the mug counter sits on top of the table, not in the column).
function B.Register(f, opts)
    local n = Name(f)
    if not n or reg[n] then return end
    opts = opts or {}
    reg[n] = { f = f, secure = opts.secure, solo = opts.solo }
    order[#order + 1] = n
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", B.DragStart)
    f:SetScript("OnDragStop", B.DragStop)
    f:HookScript("OnEnter", Enter)
    f:HookScript("OnLeave", Leave)
    f:SetScript("OnMouseWheel", B.Wheel)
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

-- Size a box (or the war table) to `size` (clamped, to the step), save it.
function B.SetSize(f, size)
    local n = Name(f)
    if not n or f.dragging or B.Locked(f) then return end
    size = math.max(B.MIN, math.min(B.MAX, math.floor(size / B.STEP + 0.5) * B.STEP))
    local saved = Saved()
    local s = type(saved[n]) == "table" and saved[n] or nil
    if math.abs(size - 1) < 0.001 then
        if s then
            s.scale = nil
            if not (s.x or s.to) then saved[n] = nil end
        end
    else
        if not s then s = {} saved[n] = s end
        s.scale = size
    end
    if f == S.hud then SizeTable(f, size)
    else
        f:SetScale(size)
    end
    B.Relayout()
    if f.home and f.GetPoint then f.home = { f:GetPoint() } end   -- a mug block's countdown slides from here
    return size
end

-- the wheel turned over a box: only with Ctrl held (else it isn't ours)
function B.Wheel(f, delta)
    if B.IsLocked() or not (IsControlKeyDown and IsControlKeyDown()) then return end
    local now = f == S.hud and (f:GetScale() or 1) or B.Size(f)
    B.SetSize(f, now + (delta > 0 and B.STEP or -B.STEP))
end

-- The war table: sized like the boxes (Hud.lua calls this once it's made).
function B.Table(hud)
    local size = B.Size(hud)
    if math.abs(size - 1) > 0.001 then hud:SetScale(size) end
    hud:HookScript("OnEnter", function(self) hovered = self WheelFor(self) end)
    hud:HookScript("OnLeave", function(self)
        if hovered == self then hovered = nil end
        if self.EnableMouseWheel then self:EnableMouseWheel(false) end
    end)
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
-- 01:50Z): the grudge offer, the ally request, enemies nearby and the grudge
-- in sight come and go as the mug blocks do (Gesture.lua): in from SLIDE
-- units left of their place, fading in, and back out the same way, SLIDE_T s
-- each. Only appearing and leaving animate: a box that's already up and
-- changes (new names, a new offer) stays where it is (AD's build rule).
-- The refresh code still places a box as before; B.Placed(f) after it keeps
-- a slide under way going from the new place. One driver frame moves them
-- all (the grudge in sight has its own OnUpdate).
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
function B.Placed(f)
    local s = f and f.slide
    if not s then return end
    local p, rel, rp, x, y = f:GetPoint(1)
    if not p then return end
    s.base = { p, rel, rp, x, y }
    Offset(f)
end

-- How far a box stands off its place now (its own units; 0 when still).
function B.SlideDx(f) return f and f.slide and f.slide.dx or 0 end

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
            if s.base and (rel ~= s.base[2] or p ~= s.base[1] or x ~= s.last) then B.Placed(f) end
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

-- /warpath table reset: every box back in the column at its own size, and
-- the war table at its own size where it is.
function B.Reset()
    if db then db.hudBoxes = {} end
    for _, n in ipairs(order) do reg[n].f:SetScale(1) end
    if S.hud and math.abs((S.hud:GetScale() or 1) - 1) > 0.001 then SizeTable(S.hud, 1) end
    B.Relayout()
end
