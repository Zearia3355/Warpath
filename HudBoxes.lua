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
--
-- The war table itself keeps its own place (db.hud, Hud.lua); it is a snap
-- target, never snapped.
local ADDON, ns = ...
local S = ns.S

local B = {}
ns.Boxes = B
B.SNAP, B.GAP = 14, 3
B.HINT = "Drag to move this box"

local db
ns.OnBind(function() db = ns.db end)

local reg, order = {}, {}   -- name -> { f, secure }; registration order

local function Saved()
    if not db then return {} end
    if type(db.hudBoxes) ~= "table" then db.hudBoxes = {} end
    return db.hudBoxes
end
B.Saved = Saved

local function Name(f) return f and f.GetName and f:GetName() end

-- the box's spot as saved, nil while it's joined to the column
function B.Spot(f)
    local n = Name(f)
    return n and Saved()[n] or nil
end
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
    local s = B.Spot(f)
    if not s then return false end
    local t = s.to and _G[s.to]
    f:ClearAllPoints()
    if t and t ~= f and not HangsFrom(t, f) then
        local G = B.GAP
        if s.side == "below" then f:SetPoint("TOPLEFT", t, "BOTTOMLEFT", s.dx or 0, -G)
        elseif s.side == "above" then f:SetPoint("BOTTOMLEFT", t, "TOPLEFT", s.dx or 0, G)
        elseif s.side == "right" then f:SetPoint("TOPLEFT", t, "TOPRIGHT", G, s.dy or 0)
        else f:SetPoint("TOPRIGHT", t, "TOPLEFT", -G, s.dy or 0) end
    else
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x or 0, s.y or 0)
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

local function Rect(f)
    local l, t, r, b = f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom()
    if l and t and r and b then return { l, t, r, b } end
end

-- Everything a dropped box could snap to: the war table and the other shown
-- boxes, but none hanging from it (they move with it).
local function Candidates(f)
    local out = {}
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
local function Enter(f)
    if B.Locked(f) then return end
    if SetCursor then pcall(SetCursor, "UI_MOVE_CURSOR") end
    if f.GetBackdropBorderColor and f.SetBackdropBorderColor then
        local r, g, b, a = f:GetBackdropBorderColor()
        f.edgeWas = { r, g, b, a }
        f:SetBackdropBorderColor(unpack(HOVER))
    end
    if GameTooltip:IsOwned(f) then
        GameTooltip:AddLine(B.HINT, 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end
end
local function Leave(f)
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
    B.Place(f)
end

function B.Registered(name) return reg[name] and reg[name].f or nil end

-- /warpath table reset
function B.Reset()
    if db then db.hudBoxes = {} end
    B.Relayout()
end
