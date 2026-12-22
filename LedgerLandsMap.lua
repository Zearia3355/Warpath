-- Warpath: My Lands' political map (3.10)
-- Joe approved concept G r3 (2026-12-18 05:54Z): the continent as a
-- cartographer's political map, every land its own bordered piece in its own
-- colour, the colour's strength your record there; the chosen land outlined
-- in rubric and lifted; a land under the mouse outlined in gilt; clickable
-- like the game's own map. Both continents are our own drawing
-- (tools/art/political.py, traced from the game's maps; LedgerLandsData.lua).
--
-- Layers, bottom up (MOD can't take a mask, so the print goes on top):
-- every land's wash (BLEND, its colour), the chosen land's lift shadow, the
-- chosen land's deeper wash, then the print (MOD: white leaves the washes,
-- ink draws the sea, coast, borders and leaders), then on OVERLAY the gilt
-- or rubric outlines and the names.
local ADDON, ns = ...
local Book, LG = ns.Book, ns.ChronLedger
local INK, RUBRIC, FADED = Book.INK, Book.RUBRIC, Book.FADED

local LM = { PW = 382, PH = 399, TEX = 512, K = 1.28 }
LG.LANDMAP = LM

-- the page's paper (Book.RAISED's mod tone): a wash is the land's colour
-- printed onto it, so BLEND gives paper x tint, as the concept's multiply did
LM.PAPER = { 226, 206, 178 }
LM.CHOSEN = RUBRIC
LM.GILT = { 176, 128, 28 }
LM.GILT_WASH = { 236, 196, 96 }
LM.NAME_PX, LM.FIG_PX, LM.LINE = 14, 12, 15

local function Data(cont) return ns.LandsMapData and ns.LandsMapData[cont] end
LM.Data = Data

local function Wash(hue, a)
    local m = math.max(hue[1], hue[2], hue[3], 1)
    local p = LM.PAPER
    local r, g, b = {}, {}, {}
    local out = {}
    for i = 1, 3 do out[i] = p[i] / 255 * (0.35 + 0.65 * hue[i] / m) end
    return out[1], out[2], out[3], a
end

local M = {}
M.__index = M

-- parent: the frame the map draws on; rel: the page frame (Book's TOPLEFT)
function LM.New(parent, rel, hooks)
    local m = setmetatable({ parent = parent, rel = rel, hooks = hooks or {}, wash = {}, shadow = nil,
        lines = {}, gilt = {}, names = {}, figs = {} }, M)
    m.print = parent:CreateTexture(nil, "ARTWORK", nil, 5)
    m.print:SetBlendMode("MOD")
    m.shadow = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    m.lift = parent:CreateTexture(nil, "ARTWORK", nil, 3)
    m.hoverWash = parent:CreateTexture(nil, "ARTWORK", nil, 4)
    m.chosenName = Book.Caps(parent, "friz", 11, RUBRIC, { track = 1.2, layer = "OVERLAY" })
    Book.Hover.Drive(m, function(k) m:Lit(k) end, { kind = "card" })
    -- the land under the mouse: one button over the plate, its hit grid
    local hot = CreateFrame("Button", nil, parent)
    m.hot = hot
    hot:SetScript("OnEnter", function() hot:SetScript("OnUpdate", function() m:Track() end) end)
    hot:SetScript("OnLeave", function()
        hot:SetScript("OnUpdate", nil)
        m:Over(nil)
    end)
    hot:SetScript("OnClick", function()
        local id = m:Under()
        if id and m.hooks.pick then m.hooks.pick(id) end
    end)
    return m
end

-- Which land is at page px (x, y)? nil for the sea.
function M:LandAt(x, y)
    local d = self.d
    if not d then return end
    local gx, gy = math.floor((x - self.x0) / d.grid[3]), math.floor((y - self.y0) / d.grid[3])
    if gx < 0 or gy < 0 or gx >= d.grid[1] or gy >= d.grid[2] then return end
    local c = d.hit:byte(gy * d.grid[1] + gx + 1)
    local l = c and d.lands[c - 48]
    return l and l.id
end

function M:Under()
    if not GetCursorPosition then return end
    local cx, cy = GetCursorPosition()
    local s = self.rel:GetEffectiveScale()
    local left, top = self.rel:GetLeft(), self.rel:GetTop()
    if not (cx and left and top and s and s > 0) then return end
    -- back to page px: Book.X/Y put page px p at p / 1.2 from the top-left
    return self:LandAt((cx / s - left) * 1.2, (top - cy / s) * 1.2)
end

function M:Track()
    local id = self:Under()
    if id ~= self.overId then self:Over(id) end
end

function M:Over(id)
    self.overId = id
    if self.hooks.hover then self.hooks.hover(id) else self:Hover(id) end
    if GameTooltip then
        if id and self.hooks.tip then
            GameTooltip:SetOwner(self.hot, "ANCHOR_CURSOR")
            self.hooks.tip(id)
            GameTooltip:Show()
        else
            GameTooltip:Hide()
        end
    end
end

-- The plate's print at page px (x0, y0); returns the picture's rect, as
-- LayArt did ({ x0, y0, w, h, crop }: the continent fractions it shows), so
-- roads and spots project onto it unchanged.
function M:Lay(cont, x0, y0)
    local d = Data(cont)
    self.d, self.cont, self.x0, self.y0 = d, cont, x0, y0
    if not d then return end
    local k = LM.K / LM.TEX
    self.print:SetTexture(Book.ART .. "lands-" .. cont)
    self.print:SetTexCoord(0, LM.PW * k, 0, LM.PH * k)
    self.print:SetVertexColor(1, 1, 1, 1)
    Book.Box(self.print, x0, y0, x0 + LM.PW, y0 + LM.PH, self.rel)
    self.print:Show()
    Book.Box(self.hot, x0, y0, x0 + LM.PW, y0 + LM.PH, self.rel)
    self.hot:Show()
    local fill = Book.ART .. "lands-" .. cont .. "-fill"
    for i, l in ipairs(d.lands) do
        local t = self.wash[i]
        if not t then
            t = self.parent:CreateTexture(nil, "ARTWORK", nil, 1)
            t:SetBlendMode("BLEND")
            self.wash[i] = t
        end
        t:SetTexture(fill)
        local f = l.fill
        t:SetTexCoord(f[1], f[2], f[3], f[4])
        Book.Box(t, x0 + f[5], y0 + f[6], x0 + f[7], y0 + f[8], self.rel)
        t:Show()
    end
    for i = #d.lands + 1, #self.wash do self.wash[i]:Hide() end
    for _, t in ipairs({ self.shadow, self.lift, self.hoverWash }) do t:SetTexture(fill) t:Hide() end
    return { x0, y0, LM.PW, LM.PH, d.crop }
end

local function Index(d, id)
    for i, l in ipairs(d.lands) do if l.id == id then return i, l end end
end
LM.Index = Index

local function Piece(self, t, l, dx, dy)
    local f, x0, y0 = l.fill, self.x0, self.y0
    t:SetTexCoord(f[1], f[2], f[3], f[4])
    Book.Box(t, x0 + f[5] + dx, y0 + f[6] + dy, x0 + f[7] + dx, y0 + f[8] + dy, self.rel)
    t:Show()
end

-- An outline of n turned pieces from the pool (pool: self.lines or self.gilt).
local function Outline(self, pool, l, col, a, w, layer)
    local p, x0, y0 = l.poly, self.x0, self.y0
    local n, r, g, b = 0, Book.RGB(col)
    for i = 1, #p, 2 do
        local j = i + 2 <= #p and i + 2 or 1
        n = n + 1
        local t = pool[n]
        if not t then t = self.parent:CreateTexture(nil, "OVERLAY", nil, layer) pool[n] = t end
        t:SetColorTexture(r, g, b, a)
        -- a touch long so the joins close
        local ax, ay, bx, by = x0 + p[i], y0 + p[i + 1], x0 + p[j], y0 + p[j + 1]
        local len = math.max(0.01, math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2))
        local ex, ey = (bx - ax) / len * w * 0.4, (by - ay) / len * w * 0.4
        LG.Line(t, ax - ex, ay - ey, bx + ex, by + ey, w, self.rel)
    end
    for k = n + 1, #pool do pool[k]:Hide() end
end

local function HideAll(pool) for _, t in ipairs(pool) do t:Hide() end end

function M:Hover(id)
    local d = self.d
    local l
    if d and id and id ~= self.chosen then l = select(2, Index(d, id)) end
    if l then
        self.hoverWash:SetVertexColor(Book.RGB(LM.GILT_WASH))
        Piece(self, self.hoverWash, l, 0, 0)
        Outline(self, self.gilt, l, LM.GILT, 1, 2.2, 6)
    end
    self.hoverId = l and id or nil
    Book.Hover.Light(self, l ~= nil)
    Book.Hover.Refresh(self)
end

-- The hovered land at k (Book.Hover): its wash and gilt outline come and go together.
function M:Lit(k)
    if k > 0 then
        self.hoverWash:SetAlpha(0.22 * k)
        for _, t in ipairs(self.gilt) do t:SetAlpha(k) end
    else
        self.hoverWash:Hide()
        HideAll(self.gilt)
    end
end

-- How strong each land's colour is: nil = a land you haven't (a faint
-- wash, so the map still reads as lands), else 0..1 (r3's 0.45 to 0.80).
function LM.Alpha(v)
    if not v then return 0.22 end
    return 0.45 + 0.35 * math.max(0, math.min(1, v))
end

-- opt: strength = { [id] = 0..1 }, figs = { [id] = "1 \226\128\147 5" },
-- chosen = id. Names every land; figures under the ones that have them.
function M:Paint(opt)
    local d = self.d
    if not d then return end
    self.chosen = opt.chosen
    local st, figs = opt.strength or {}, opt.figs or {}
    for i, l in ipairs(d.lands) do
        local t = self.wash[i]
        local a = LM.Alpha(st[l.id])
        t:SetVertexColor(Wash(l.hue, 1))
        t:SetAlpha(a)
    end
    local ci, cl = nil, nil
    if opt.chosen then ci, cl = Index(d, opt.chosen) end
    if cl then
        self.shadow:SetVertexColor(Book.RGB(INK))
        self.shadow:SetAlpha(0.45)
        Piece(self, self.shadow, cl, 3, 2)
        local r, g, b = Wash(cl.hue, 1)
        self.lift:SetVertexColor(r * 0.85, g * 0.85, b * 0.85)
        self.lift:SetAlpha(0.35)
        Piece(self, self.lift, cl, 0, 0)
        Outline(self, self.lines, cl, LM.CHOSEN, 1, 3, 5)
    else
        self.shadow:Hide() self.lift:Hide() HideAll(self.lines)
    end
    self:Names(figs, opt.chosen)
    self:Hover(self.hoverId)
    self.boxes = self.boxes or {}
end

local function Str(self, pool, i, face, px, col)
    local s = pool[i]
    if not s then
        s = Book.Str(self.parent, face, px, col)
        s:SetDrawLayer("OVERLAY", 7)
        pool[i] = s
    end
    Book.Color(s, col)
    return s
end

-- Every land's name where the drawing placed it (inside, or out in the sea
-- at its leader's end), its figures under it; the chosen land's in rubric
-- capitals (italic in rubric when the capitals won't fit its room).
function M:Names(figs, chosen)
    local d, x0, y0 = self.d, self.x0, self.y0
    local ni, fi, li, di = 0, 0, 0, 0
    local boxes = {}
    self.leads, self.dots = self.leads or {}, self.dots or {}
    self.chosenName:SetShown(false)
    for _, l in ipairs(d.lands) do
        local nm = l.name
        local fig = figs[l.id]
        -- out in the sea on a leader: lands with no room inside, and lands whose
        -- figures have no room under their name inside
        -- a leader that must pass over other lands (deep) is drawn only for a land
        -- with figures, thin and under the print, so it reads as passing behind
        -- the borders (AD r2); a land with no figures there keeps to its hover
        if l.call and (fig or not nm) and (fig or not l.call.deep) then
            nm = l.call
            local p = nm.pts
            for k = 1, #p - 2, 2 do
                li = li + 1
                local t = self.leads[li]
                if not t then t = self.parent:CreateTexture(nil, "OVERLAY", nil, 2) self.leads[li] = t end
                t:SetDrawLayer(nm.deep and "ARTWORK" or "OVERLAY", nm.deep and 4 or 2)
                t:SetColorTexture(Book.RGB(INK))
                t:SetAlpha(nm.deep and 0.75 or 0.9)
                LG.Line(t, x0 + p[k], y0 + p[k + 1], x0 + p[k + 2], y0 + p[k + 3], nm.deep and 1 or 1.5, self.rel)
            end
            di = di + 1
            local dot = self.dots[di]
            if not dot then dot = LG.Disc(self.parent, INK, 1, "OVERLAY", 2) self.dots[di] = dot end
            LG.SetDisc(dot, x0 + p[1], y0 + p[2], 2.4, self.rel)
        end
        if nm then
            local lines = nm.lines
            -- a small land's name drew at 12 px (nm.px); its figures and line step with it
            local NPX = nm.px or LM.NAME_PX
            local FPX, LINE = NPX - 2, NPX + 1
            -- a land only the game can name (Forever's own): its own name, when it has
            -- one and it fits the room the drawing kept
            if l.client then
                local real = ns.MapName and ns.MapName(l.id)
                -- never a raw "Map 2548" or "?" (AD, 3.10): a land the game can't name stays unnamed
                if real and real ~= "?" and not real:find("^Map %d+") and not real:find("^%d+$")
                    and Book.Measure("gari", NPX, real) <= (nm.room or 0) then lines = { real }
                else lines = {} end
            end
            local n = #lines
            local top = y0 + nm.y
            -- the block keeps a line for figures (nm.below); with none, the name drops
            -- half a line to the block's middle
            if nm.below and not fig then top = top + 6 end
            local ax = x0 + nm.x
            local al = nm.a == "c" and "m" or nm.a
            local isChosen = l.id == chosen
            local y = top + NPX - 1
            local wmax, caps = 0, false
            local col = isChosen and RUBRIC or INK
            -- figures beside the name when there's no line for them under it but the
            -- land's room takes both (else they're in the land's tip)
            local beside
            if fig and not nm.below and n == 1 then
                local fw = Book.Measure("garb", FPX, fig)
                local nw = Book.Measure("gari", NPX, lines[1])
                if nw + 6 + fw <= (nm.room or 0) then beside = { nw, fw } end
            end
            if isChosen and not beside then
                local text = table.concat(lines, " "):upper()
                local cw = Book.Measure("friz", 11, text) * 1.15
                if cw <= (nm.room or 0) then
                    wmax = self.chosenName:Set(text, ax, y - 1, al, self.rel)
                    -- as drawn, not as guessed: wider than the room its label kept (beta9, the
                    -- client's Friz), the name stays in rubric italic
                    if wmax <= (nm.room or 0) + 0.5 then
                        caps = true
                        y = y + LINE * n
                    else
                        self.chosenName:SetShown(false)
                        wmax = 0
                    end
                end
            end
            if not caps then
                for _, line in ipairs(lines) do
                    ni = ni + 1
                    local s = Str(self, self.names, ni, "gari", NPX, col)
                    Book.Set(s, line)
                    local lx = ax
                    if beside then lx = al == "m" and ax - (beside[2] + 6) / 2 or al == "r" and ax - beside[2] - 6 or ax end
                    Book.Put(s, lx, y, al, self.rel)
                    s:Show()
                    wmax = math.max(wmax, Book.Wpx(s) + (beside and beside[2] + 6 or 0))
                    y = y + LINE
                end
            end
            if fig and (nm.below or beside) then
                fi = fi + 1
                local s = Str(self, self.figs, fi, "garb", FPX, col)
                Book.Set(s, fig)
                if beside then
                    local nx = al == "m" and ax - (beside[2] + 6) / 2 + beside[1] / 2 + 6 or al == "r" and ax - beside[2] or ax + beside[1] + 6
                    Book.Put(s, nx, y - LINE - 1, "l", self.rel)
                else
                    -- a full line under the name (beta9: 2 px higher, "3 \194\183 2" touched the
                    -- name's descenders at the game's widths)
                    Book.Put(s, ax, y, al, self.rel)
                    y = y + FPX
                end
                s:Show()
                wmax = math.max(wmax, Book.Wpx(s))
            end
            local bx = al == "m" and ax - wmax / 2 or al == "l" and ax or ax - wmax
            boxes[#boxes + 1] = { bx, top, bx + wmax, y - 10, id = l.id }
        end
    end
    for i = li + 1, #self.leads do self.leads[i]:Hide() end
    for i = di + 1, #self.dots do self.dots[i]:Hide() end
    for i = ni + 1, #self.names do self.names[i]:Hide() end
    for i = fi + 1, #self.figs do self.figs[i]:Hide() end
    self.boxes = boxes                            -- for tests and the spacing check
end

function M:Hide()
    self.print:Hide() self.hot:Hide()
    HideAll(self.wash) HideAll(self.lines) HideAll(self.gilt) HideAll(self.names) HideAll(self.figs) HideAll(self.leads or {}) HideAll(self.dots or {})
    self.shadow:Hide() self.lift:Hide()
    Book.Hover.Rest(self)
    self.chosenName:SetShown(false)
end
