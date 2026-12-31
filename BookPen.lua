-- Warpath: the book's pen (3.10.5). A page drawn afresh each time it is
-- turned to: pen:Start() puts everything away, then the page is written from
-- top to bottom in render px, each mark taken from a pool. For pages whose
-- shape follows their data (the dungeons' and raids' tables), where a fixed
-- set of strings per row would be mostly hidden.
--   local pen = Book.Pen(frame)      the page
--   Book.Pen(row, row, ox, oy)       a row that scrolls: px are still the page's
-- pen:List(...) is the one scrolling list (Joe, 2026-12-22): more than fits
-- shows the book's red bar at the window's right, the wheel turns it over the
-- list, only the rows move; all of it on the page shows no bar.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC

local Pen = {}
Pen.__index = Pen

function Book.Pen(parent, rel, ox, oy)
    return setmetatable({ parent = parent, rel = rel, ox = ox, oy = oy, pool = {}, lists = {}, tabs = {} }, Pen)
end

-- The next free `kind` in its pool; make() a new one, away(o) puts it back.
function Pen:Take(kind, make, away)
    local p = self.pool[kind]
    if not p then p = { n = 0, away = away } self.pool[kind] = p end
    p.n = p.n + 1
    local o = p[p.n]
    if not o then o = make() p[p.n] = o end
    return o
end
function Pen:Start()
    for _, p in pairs(self.pool) do
        for i = 1, p.n do p.away(p[i]) end
        p.n = 0
    end
    for _, l in pairs(self.lists) do l.used = nil end
    for _, t in pairs(self.tabs) do t.frame:Hide() end
end
-- After the last mark: lists the page didn't write are put away.
function Pen:Done()
    for _, l in pairs(self.lists) do if not l.used then l:Hide() end end
end

local function Away(o) o:Hide() end
local function CapsAway(o) o:SetShown(false) end

---------------------------------------------------------------- words

-- opt.room: the px it has; a longer text is set a size or two smaller, then
-- loses its last words (its row's tooltip has it whole; never "...").
-- opt.who: Book.WhoIs, for a name (its hover); opt.under: the row it lies on.
function Pen:Text(face, px, col, text, x, y, al, opt)
    text = tostring(text)
    local room = opt and opt.room
    if room then
        local least = face == "friz" and 12 or 13
        while px > least and Book.Measure(face, px, text) > room do px = px - 1 end
        while text:find("%s") and Book.Measure(face, px, text) > room do
            text = text:gsub("%s*%S+$", "")
            -- "Corrupted Boots of the Harbinger" is "Corrupted Boots", never "Corrupted Boots of the"
            while text:find("%s%l%l?%l?%l?$") do text = text:gsub("%s%l+$", "") end
            text = text:gsub("[:,%-]$", "")
        end
    end
    local fs = self:Take("t" .. face .. px, function() return Book.Str(self.parent, face, px, INK) end, Away)
    Book.Set(fs, text)
    Book.Color(fs, col or INK)
    Book.Put(fs, x, y, al or "l", self.rel, self.ox, self.oy)
    fs:SetAlpha(opt and opt.a or 1)
    fs:Show()
    if fs.named or (opt and opt.who) then Book.HoverName(fs, opt and opt.who or nil, opt and opt.under) fs.named = true end
    return Book.Wpx(fs), fs
end
-- Letterspaced capitals: a column's head, a figure's label.
function Pen:Cap(text, x, y, al, px, col)
    px = px or 9
    local h = self:Take("c" .. px, function() return LG.Head(self.parent, px, FADED) end, CapsAway)
    Book.CapsColor(h, col or FADED)
    local w = h:Set(text:upper(), x, y, al or "l", self.rel, self.ox, self.oy)
    h:SetShown(true)
    return w
end
function Pen:Sub(text, x, y, x1)
    local s = self:Take("sub", function() return LG.Sub(self.parent, self.rel, self.ox, self.oy) end, CapsAway)
    s:SetShown(true)
    s:Set(text, x, y, x1)
end
-- A page's title and kicker, on the page's axis; gilt: the tab's opener.
function Pen:Title(title, kick, cx, gilt)
    local h = self:Take(gilt and "gilt" .. cx or "head" .. cx, function()
        local f = CreateFrame("Frame", nil, self.parent)
        f:SetAllPoints(self.parent)
        return { f = f, h = BG.Head(f, cx, Book.TOP.title, nil, gilt, gilt and Book.GILT_KICK or nil) }
    end, function(o) o.f:Hide() end)
    h.f:Show()
    h.h:Set(title, kick)
end

---------------------------------------------------------------- marks

function Pen:Fill(col, a, x0, y0, x1, y1, layer, sub)
    layer, sub = layer or "ARTWORK", sub or 0
    local t = self:Take("f" .. layer .. sub, function() return Book.Solid(self.parent, layer, INK, 1, sub) end, Away)
    local r, g, b = Book.RGB(col)
    t:SetColorTexture(r, g, b, a or 1)
    Book.Box(t, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    t:Show()
    return t
end
function Pen:Band(x0, y0, x1, y1) return self:Fill(BG.BAND, BG.BANDA, x0, y0, x1, y1, "BORDER", 4) end
-- A bar across a list that isn't a row of it: a month's sum, or the row that is open.
function Pen:Bar(x0, y0, x1, y1, a) return self:Fill(LG.BAND, a or 0.85, x0, y0, x1, y1, "BORDER", 5) end
function Pen:Line(x0, x1, y) return self:Fill(BG.LINE, BG.LINEA, x0, y, x1, y + 1) end
function Pen:Upright(x, y0, y1) return self:Fill(BG.LINE, 0.22, x, y0, x + 1, y1) end
-- A bar on its track, v 0..1; tick: a mark at that share of it.
function Pen:Gauge(x0, x1, y, h, v, col, tick)
    self:Fill(BG.TRACK, BG.TRACKA, x0, y, x1, y + h, "ARTWORK", 1)
    self:Fill(FADED, 0.5, x0, y + h, x1, y + h + 1, "ARTWORK", 1)
    if v > 0 then self:Fill(col or RUBRIC, 1, x0, y, x0 + math.max(2, (x1 - x0) * math.min(1, v)), y + h, "ARTWORK", 2) end
    if tick then
        local x = math.floor(x0 + (x1 - x0) * tick)
        self:Fill(INK, 1, x, y - 3, x + 1, y + h + 3, "ARTWORK", 4)
    end
end
-- A picture: tc = { u0, u1, v0, v1 }; o = { sub, a }.
function Pen:Pic(file, x0, y0, x1, y1, tc, o)
    local sub = o and o.sub or 1
    local t = self:Take("p" .. sub, function() return Book.Tex(self.parent, "ARTWORK", sub) end, Away)
    t:SetTexture(file)
    if tc then t:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) else t:SetTexCoord(0, 1, 0, 1) end
    t:SetBlendMode("BLEND")
    t:SetVertexColor(1, 1, 1, 1)
    t:SetAlpha(o and o.a or 1)
    Book.Box(t, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    t.bart = o and o.art or nil
    t:Show()
    return t
end
-- A cell of one of the book's sheets (DG.TILE and its like).
function Pen:Cell(c, x0, y0, x1, y1, o)
    return self:Pic(c.file, x0, y0, x1, y1, { c.x / c.sw, (c.x + c.w) / c.sw, c.y / c.sh, (c.y + c.h) / c.sh }, o)
end
-- A picture that stands on the page's etching: the page's own paper laid back
-- in its shape (mask), then the picture.
function Pen:Stand(file, mask, x0, y0, x1, y1)
    local s = self:Take("stand", function()
        local t = Book.Tex(self.parent, "ARTWORK", 0)
        t.betch = true      -- the page's own paper, not content
        t.m = self.parent:CreateMaskTexture()
        t:AddMaskTexture(t.m)
        return t
    end, Away)
    Book.Parchment(s, x0, y0, x1, y1, 0)
    Book.Box(s, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    s.m:SetTexture(mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    Book.Box(s.m, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    s:Show()
    return self:Pic(file, x0, y0, x1, y1, nil, { sub = 1, art = true })
end
function Pen:Disc(col, a, x, y, r, sub)
    local d = self:Take("d" .. sub, function() return LG.Disc(self.parent, INK, 1, "ARTWORK", sub) end, Away)
    local cr, cg, cb = Book.RGB(col)
    d:SetVertexColor(cr, cg, cb, a)
    LG.SetDisc(d, x, y, r, self.rel, self.ox, self.oy)
    return d
end
-- A boss's seal: struck in wax once it has fallen, an open ring before;
-- tried: fought but still standing (a darker ring). n: its number.
local HOLE = { 226, 184, 116 }
function Pen:Seal(n, x, y, r, slain, tried)
    if slain then
        self:Disc({ 64, 22, 8 }, 1, x, y, r, 1)
        self:Disc({ 176, 128, 52 }, 1, x, y, r - 1, 2)
        self:Disc({ 118, 26, 12 }, 1, x, y, r - (r < 8 and 2 or 2.5), 3)
    else
        self:Disc(FADED, tried and 0.8 or 0.35, x, y, r - 0.5, 1)
        self:Disc(HOLE, 1, x, y, r - 2, 2)
    end
    if n then
        self:Text("garb", math.max(11, math.floor(r * 1.15)), slain and { 246, 226, 186 } or FADED, n, x, y + r * 0.4, "m")
    end
end
-- Bosses as a row of small squares: slain filled, the rest open.
function Pen:Pips(x, y, n, total, step, size)
    for i = 1, total do
        local x0, on = x + (i - 1) * step, i <= n
        self:Fill({ 77, 46, 18 }, on and 0.95 or 0.45, x0, y, x0 + size, y + size, "ARTWORK", 2)
        self:Fill(on and RUBRIC or HOLE, 1, x0 + 1, y + 1, x0 + size - 1, y + size - 1, "ARTWORK", 3)
    end
end
-- The round brass arrow of the footer, with its words, on a raised card at the
-- top of a page: the way back (Joe, 2026-12-22: at the foot it wasn't noticed).
-- x, y: the card's top left. Returns its right edge.
function Pen:Back(label, x, y, click)
    local x1 = x + 32 + math.ceil(Book.Measure("friz", 13, label) * 1.04) + 12
    self:Card(x, y, x1, y + 33, nil, click)
    local t = self:Take("back", function() return Book.Tex(self.parent, "ARTWORK", 7) end, Away)
    Book.Place(t, Book.ARTS.arrow.prev.normal, x + 15, y + 16, self.rel)
    t:Show()
    self:Text("friz", 13, RUBRIC, label, x + 32, y + 20)
    return x1
end
function Pen:Go(x, y, on) self:Text("friz", 14, on == false and FADED or RUBRIC, ">", x, y, "r") end
-- A fold's arrow, down while it's open, right while it's shut (y: the baseline).
function Pen:Chevron(open, x, y, col)
    local r, g, b = Book.RGB(col or RUBRIC)
    local c = self:Take("chev", function() return Book.Chevron(self.parent, self.rel, self.ox, self.oy) end, CapsAway)
    for _, t in ipairs(c.rows) do t:SetColorTexture(r, g, b, 1) end
    c:Set(open, x, y)
    c:SetShown(true)
end
-- A sum in drawn coins, gold and silver, centred at x (or ending there).
local COIN = { { { 122, 74, 4 }, { 214, 160, 52 } }, { { 78, 82, 92 }, { 190, 192, 196 } }, { { 120, 60, 28 }, { 196, 112, 62 } } }
Book.GOLD, Book.SILVER = COIN[1][1], COIN[2][1]      -- the inks of their figures
function Pen:Money(copper, x, y, px, al)
    copper = math.max(0, math.floor(copper or 0))
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local list = g > 0 and { { g, 1 }, s > 0 and { s, 2 } or nil } or s > 0 and { { s, 2 }, c > 0 and { c, 3 } or nil } or { { c, 3 } }
    local r, w = px * 0.3, 0
    for i, e in ipairs(list) do w = w + Book.Measure("garb", px, tostring(e[1])) + 4 + r * 2 + (i < #list and 4 or 0) end
    if al == "m" then x = x - w / 2 elseif al == "r" then x = x - w end
    for _, e in ipairs(list) do
        x = x + self:Text("garb", px, COIN[e[2]][1], e[1], x, y) + 4
        self:Disc({ 60, 34, 10 }, 1, x + r, y - px * 0.3, r, 3)
        self:Disc(COIN[e[2]][2], 1, x + r, y - px * 0.3, r - 1, 4)
        x = x + r * 2 + 4
    end
end

-- One of those gold coins alone: a farm's run (Farm.lua).
function Pen:Coin(x, y, r)
    self:Disc({ 60, 34, 10 }, 1, x, y, r, 3)
    self:Disc(COIN[1][2], 1, x, y, r - 1, 4)
end

---------------------------------------------------------------- charts, as the battlegrounds' are engraved (ChronBattleAB.lua)

-- An engraved box: a hatched column in its outline; cross: hatched both ways.
function Pen:Engr(x0, y0, x1, y1, col, cross)
    local e = self:Take("engr", function() return BG.Engr(self.parent, 1) end, BG.EngrHide)
    BG.EngrSet(e, x0, y0, x1, y1, col, cross)
end
function Pen:Dash(x0, x1, y, col, a)
    local t = self:Take("dash", function() return BG.Dash(self.parent) end, Away)
    BG.DashSet(t, x0, x1, math.floor(y), col, a)
end
-- An ink line from one point to another, w px wide, its edges soft
-- (soft-line.tga; Joe, 2026-12-22: a strip of plain colour looked jagged).
local atan2 = math.atan2 or math.atan
function Pen:Stroke(xa, ya, xb, yb, w, col)
    local t = self:Take("stroke", function()
        local t = Book.Tex(self.parent, "ARTWORK", 6)
        t:SetTexture(Book.ART .. "soft-line")
        -- snapped to whole pixels, each piece would step off the next
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) t:SetTexelSnappingBias(0) end
        return t
    end, Away)
    local h = w * 0.8       -- half the strip: the line and its soft edges
    local dx, dy = xb - xa, yb - ya
    local len, mx, my = math.sqrt(dx * dx + dy * dy), (xa + xb) / 2, (ya + yb) / 2
    Book.Box(t, mx - len / 2 - w * 0.3, my - h, mx + len / 2 + w * 0.3, my + h, self.rel, self.ox, self.oy)
    t:SetRotation(atan2(-dy, dx))
    local r, g, b = Book.RGB(col or INK)
    t:SetVertexColor(r, g, b, 1)
    t:Show()
end
function Pen:Dot(x, y, r, col) self:Disc(col, 1, x, y, r, 7) end
-- A wash of colour that thins from a0 at its top to a1 at its foot.
local WASH = {}
local function Wash(r, g, b, a)
    a = math.floor(a * 100 + 0.5) / 100
    local k = r .. "," .. g .. "," .. b .. "," .. a
    WASH[k] = WASH[k] or CreateColor(r, g, b, a)
    return WASH[k]
end
function Pen:Shade(col, a0, a1, x0, y0, x1, y1)
    local t = self:Take("shade", function()
        local t = Book.Tex(self.parent, "ARTWORK", 1)
        t:SetColorTexture(1, 1, 1, 1)
        return t
    end, Away)
    local r, g, b = Book.RGB(col)
    t:SetGradient("VERTICAL", Wash(r, g, b, a1), Wash(r, g, b, a0))
    Book.Box(t, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    t:Show()
end

---------------------------------------------------------------- stock and hovers

-- The raised sheet with the printed double rule: a table's.
function Pen:Sheet(r)
    local s = self:Take("sheet", function() return { a = Book.Raised(self.parent, "sheet"), b = Book.Frame(self.parent) } end,
        function(o) o.a:SetShown(false) o.b:SetShown(false) end)
    s.a:SetShown(true)
    s.a:Set(r[1], r[2], r[3], r[4])
    s.b:Set(r[1], r[2], r[3] + 1, r[4] + 1)
    s.b:SetShown(Book.RAISED.frame and true or false)
end
local function Hot(self, make)
    return function()
        local h = LG.Hot(self.parent)
        make(h)
        return h
    end
end
-- A raised card that opens something; write on it after.
function Pen:Card(x0, y0, x1, y1, tip, click)
    local c = self:Take("card", function()
        local o = { card = Book.Raised(self.parent, "card"), hot = LG.Hot(self.parent) }
        Book.Hover.Card(o.hot, o, { rim = self.parent, on = function() return o.hot.click ~= nil end })
        return o
    end, function(o) o.hot:Hide() Book.Hover.Rest(o.hot) o.card:SetShown(false) end)
    c.rect = { x0, y0, x1, y1 }
    c.card.rel, c.card.ox, c.card.oy = self.rel, self.ox, self.oy
    c.hot.tip, c.hot.click = tip, click
    c.card:SetShown(true)
    Book.Hover.Refresh(c.hot)
    Book.Box(c.hot, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    c.hot:Show()
    return c.hot
end
-- A row that answers the mouse: a tooltip, a click, or both. Write it before
-- the names on it (their opt.under).
function Pen:Row(x0, y0, x1, y1, tip, click)
    local h = self:Take("row", Hot(self, function(h)
        Book.Hover.Row(h, { click = function() return h.click ~= nil end })
    end), Away)
    h.tip, h.click = tip, click
    Book.Box(h, x0, y0, x1, y1, self.rel, self.ox, self.oy)
    h:Show()
    return h
end
function Pen:Mark(x, y, r, tip)
    local h = self:Take("mark", Hot(self, function(h)
        Book.Hover.Mark(h, self.parent, { at = function() return h.cx, h.cy, h.r end })
    end), Away)
    h.cx, h.cy, h.r, h.tip = x, y, r, tip
    Book.Box(h, x - r, y - r, x + r, y + r, self.rel, self.ox, self.oy)
    h:Show()
    return h
end
-- Views of one table, as tabs hung from its foot (style guide 6g). r: the
-- table's sheet; like: the page's footer, whose switch this is a small copy of.
function Pen:Tabs(id, labels, chosen, r, like, onPick)
    local t = self.tabs[id]
    if not t then
        local fake = setmetatable({ frame = self.parent, parent = self.parent, buttons = {} }, getmetatable(like))
        t = fake:Switch(function(i) t.pick(i) end, nil, #labels)
        t.k, t.frame.btabs = 0.7, nil
        for _, h in pairs(t.halves) do h.btab = true end
        self.tabs[id] = t
    end
    t.pick, t.at = onPick, { (r[1] + r[3]) / 2, r[4], self.parent, r[1] }
    t:Set(labels, chosen)
    t.frame:Show()
end

---------------------------------------------------------------- the scrolling list

local List = {}
List.__index = List
List.GAP = 12      -- the bar's strip at a window's right

local function NewList(parent)
    local s = Book.Sheet(parent, { 100, 100, 200, 200 }, { 100, 100, 200, 200 }, { 190, 104, 196 }, "bare")
    local l = setmetatable({ s = s, rows = {} }, List)
    local base = s.Update
    function s:Update()
        if l.draw then l:Write() end
        base(self)
    end
    -- rows of different heights stop at a row's top, so nothing is cut off up there
    local to = s.SetScroll
    function s:SetScroll(px)
        if l.tops then
            local best = 0
            for i = 1, l.n do if math.abs(l.tops[i] - px) < math.abs(best - px) then best = l.tops[i] end end
            px = best
        end
        to(self, px)
    end
    return l
end
function List:Hide() self.s.frame:Hide() self.s.bar:Hide() self.draw = nil end
-- Only the rows in the window exist, each a frame with a pen of its own; a
-- row is written again only when another takes its frame.
function List:Write()
    local s, h, n, tops = self.s, self.h, self.n, self.tops
    local count = math.ceil((s.win[4] - s.win[2]) / h) + 1
    local first = math.floor(s.scroll / h)
    if tops then
        first = 0
        while first < n - 1 and tops[first + 2] <= s.scroll do first = first + 1 end
    end
    s.items = {}
    for k = 0, math.max(count, #self.rows) - 1 do
        local i = first + (k - first) % count + 1
        local row = self.rows[k + 1]
        if k < count and i <= n then
            if not row then
                row = CreateFrame("Frame", nil, s.child)
                row.pen = Book.Pen(row, row, 0, 0)
                self.rows[k + 1] = row
            end
            if row.i ~= i then
                row.i = i
                local y0, y1 = s.win[2] + (tops and tops[i] or (i - 1) * h), s.win[2] + (tops and tops[i + 1] or i * h)
                Book.Box(row, s.win[1], y0, s.win[3], y1, s.child, s.win[1], s.win[2])
                row.pen.ox, row.pen.oy = s.win[1], tops and y0 or 0
                row.pen:Start()
                row.whole = self.draw(row.pen, i, self.right, y0) == true
                row.pen:Done()
            end
            row:Show()
            local foot = tops and tops[i + 1] or i * h
            s:Add(row, row.whole and foot or tops and tops[i] or (i - 1) * h, foot)
        elseif row then
            row:Hide()
            row.i = nil
        end
    end
end
-- id: this list on its page; sig: what it lists (the scroll goes back to the
-- top when that changes); win: its window; n rows of h px;
-- draw(pen, i, x1): row i, y from 0 to h, x as on the page, to x1.
-- Rows of different heights: h is a list of their tops (px from the first's,
-- and the last one's foot after it), and draw(pen, i, x1, y) writes row i
-- from y, the page's px at scroll 0; true from it: never shown cut at the
-- window's foot (a heading). Raised cards (pen:Card) go in either.
-- bar: the bar's x (default: inside the window's right edge, the rows ending
-- short of it; given, the rows keep the window's whole width).
function Pen:List(id, sig, win, n, h, draw, bar)
    local l = self.lists[id]
    if not l then l = NewList(self.parent) self.lists[id] = l end
    local s = l.s
    local tops, tall = nil, nil
    if type(h) == "table" then
        tops, tall, h = h, h[n + 1], math.huge
        for i = 1, n do h = math.min(h, tops[i + 1] - tops[i]) end
    end
    tall = tall or n * h
    local over = tall > win[4] - win[2]
    l.used, l.n, l.h, l.tops, l.draw = true, n, h, tops, nil
    l.right = win[3] - (over and not bar and List.GAP or 0)
    s.win, s.rect = win, win
    s.cord = { bar or win[3] - 4, win[2] + 6, win[4] - 8 }
    s.step = tops and 56 or h * 2
    Book.Box(s.frame, win[1], win[2], win[3], win[4])
    s.child:SetWidth((win[3] - win[1]) / 1.2)
    Book.Box(s.bar, s.cord[1] - 8, s.cord[2] - 6, s.cord[1] + 10, s.cord[3] + 8)
    s.frame:Show()
    for _, row in ipairs(l.rows) do row.i = nil end
    if l.sig ~= sig then l.sig, s.scroll = sig, 0 end
    l.draw = draw
    if tops and over then
        -- the last stop: the first row from whose top the rest fits
        for i = 1, n do if tall - tops[i] <= win[4] - win[2] then tall = tops[i] + win[4] - win[2] break end end
    end
    s:SetContent(tall)
    return over, s
end
