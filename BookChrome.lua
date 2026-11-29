-- Warpath: BookChrome
-- The chronicle's chrome and shared furniture (3.8.5-test7, review 2 as Joe
-- approved it: docs/design/chronicle-status.md):
--
--   Book.ARTS     every texture the kit draws, by name: file, texcoords,
--                 sizes, and for pieces whose art isn't made yet, the colours
--                 of a stand-in drawn from solids. Swapping in new art
--                 (Art/book/MANIFEST.md) is a change to this table only.
--   Book.GEO      the book's page edges, spine and footer row (from ARTS.book)
--   Book.SAFE     where page content may go: L and R (each page), FOOT (the
--                 footer row). Nothing a page draws may leave them: not the
--                 frayed leaf edges, not the spine's shadow (the BookSafe test).
--   Book.Fit      a rect pulled inside its page's safe rect
--   Book.Frame    the frame printed into the paper round a list or a sheet
--   Book.Tab      a bookmark tab on the book's top edge
--   Book.Footer   one footer row for a tab, on the paper, the same on every
--                 tab: page-turn arrows with their destinations at the outer
--                 corners, one control (a check box or the character switch)
--                 in the left page's slot, a count or note in italic on the
--                 right page, and the game's red push buttons filling from
--                 the left edge of the page they act on.
--
-- Positions are render px on the design canvas, as everywhere in the kit.
local ADDON, ns = ...
local Book = ns.Book
local RGB = Book.RGB
local ART = Book.ART

---------------------------------------------------------------------------
-- The art table
---------------------------------------------------------------------------

local A = {}
Book.ARTS = A

-- The book (today's book.tga, packed as four pieces: tools/art/README.md).
-- page, spine: the approved book's page block (review2 book_calm_v4: pages
-- 71-1021 x 77-699, the spine at 546, the fray starting about 697). Today's
-- book.tga has wider pages (52-1040 x 69-704), so everything laid out on
-- these sits inside it too. tone: the paper's mean colour (pictures, the
-- chosen tab's field).
A.book = {
    file = ART .. "book", texel = 1024, at = { 18, 40 },
    pieces = {
        { 0, 0, 1024, 704, 0, 0 },
        { 1024, 0, 1062, 235, 2, 710 },
        { 1024, 235, 1062, 470, 48, 710 },
        { 1024, 470, 1062, 704, 94, 710 },
    },
    page = { 71, 77, 1021, 699 }, spine = 546, tone = { 226, 161, 78 },
}
-- The drop shadow on the scene: a 9-slice whose shape edge is `edge` px in,
-- round the leather rect moved (6,10) and 4 px taller.
A.bookShadow = { file = ART .. "book-shadow", size = 256, cut = 104, edge = 48, rect = { 28, 54, 1076, 747 } }
-- The game's own title plate (units, as the client sizes it) and close button.
A.plate = { file = "Interface\\DialogFrame\\UI-DialogBox-Header", w = 380, h = 64, y = 14, textY = -14 }
A.close = { template = "UIPanelCloseButton", x = 2, y = 2 }
-- The corners' gold over the chosen tab: needs pieces with alpha cut from
-- the book's corners (from build-art); none yet, so nothing is drawn.
A.cornerTL = { file = nil, rect = { 22, 44, 130, 152 } }
A.cornerTR = { file = nil, rect = { 962, 44, 1070, 152 } }

-- Bookmark tabs (chrome round 3, f3): 110 px wide, a 6 px gold rim with a
-- rounded top, open at the foot. Unchosen ones stand on the cover (their
-- foot overlapping its top edge); the chosen one is taller, in the paper's
-- own colour, and runs down over the cover onto the page. Hover lifts a tab 4 px and
-- lights it. file/coords: one texture per state when the art exists; until
-- then the stand-in is drawn from solids in these colours. base: the
-- label's baseline below the tab's top.
A.tab = {
    rim = 6, outline = { 30, 10, 2 },
    off = { file = nil, top = 18, bottom = 52, rim = { 134, 100, 40 }, field = { 64, 20, 10 }, fieldBot = { 22, 7, 3 },
        label = { 232, 184, 96 }, shadow = { 10, 3, 0 }, base = 24 },
    hover = { file = nil, top = 14, bottom = 52, rim = { 214, 162, 66 }, field = { 176, 84, 30 }, fieldBot = { 52, 16, 6 },
        label = { 255, 238, 160 }, shadow = { 10, 3, 0 }, base = 24 },
    on = { file = nil, top = 6, bottom = 78, rim = { 176, 128, 52 }, field = "paper", label = { 40, 22, 8 }, bold = true,
        base = 27 },
}

-- The footer row's page-turn arrows (stand-in: the game's spellbook arrows,
-- their visible square `vis` of the texture; approved: a crimson roundel with
-- a gold rim, 24 px). size: the visible px.
A.arrow = {
    size = 24, disabled = 0.45,
    prev = { file = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", vis = { 0.09, 0.13, 0.87, 0.87 } },
    next = { file = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up", vis = { 0.13, 0.13, 0.91, 0.87 } },
    hl = { file = "Interface\\Buttons\\UI-Common-MouseHilight", blend = "ADD" },
}
-- The check box: a gold-rimmed sunk box, 16 px, ticked with the game's check.
A.check = { size = 16, rim = 2, edge = { 134, 100, 40 }, edgeHover = { 226, 176, 84 }, field = { 20, 8, 4 },
    tick = { file = "Interface\\Buttons\\UI-CheckBox-Check", pad = 4 } }
-- The character switch (T1): a gold bezel; the chosen half a dark well
-- pressed in (never a lit button), the other a raised leather pillow drawn
-- by Warpath (the game's button template keeps its own art whatever state
-- is set). Gradients run top to bottom.
A.switch = {
    h = 30, pad = 3, gap = 2, bezel = { 150, 112, 46 }, bed = { 14, 4, 2 },
    well = { { 4, 1, 0 }, { 26, 7, 4 } }, wellLip = { 0, 0, 0 }, wellLit = { 255, 196, 110 },
    pillow = { { 110, 44, 22 }, { 40, 12, 5 } }, pillowHover = { { 132, 56, 28 }, { 52, 17, 7 } },
    pillowDead = { { 62, 44, 34 }, { 34, 24, 18 } }, pillowLit = { 214, 150, 90 }, pillowFoot = { 10, 2, 0 },
    label = { on = { 255, 214, 104 }, off = { 206, 164, 96 }, hover = { 246, 206, 118 }, dead = { 92, 86, 78 } },
}
-- The game's red push button (UIPanelButtonTemplate; disabled is its grey).
A.button = { template = "UIPanelButtonTemplate", h = 23, min = 90, pad = 40, px = 17, gap = 8 }   -- px: the width is measured as the mock does, a 17 px label
-- The frame printed into the paper (review2 pages: printed_frame, plain
-- corners): an outer rule 2 px, an inner rule 1 px 4 px inside it, a faint
-- lit lip under the rules, all a darker shade of the paper (a dark umber
-- laid over it at `a`, the stand-in for printing tone on tone).
A.frame = { file = nil, col = { 115, 46, 0 }, a = 0.42, inner = 0.30, gap = 2, lip = { 255, 236, 190 }, lipA = 0.16 }

-- The parchment's tone for the printed pictures (Book.WorldPrint).
Book.PAGE_TONE = { A.book.tone[1] / 255, A.book.tone[2] / 255, A.book.tone[3] / 255 }

---------------------------------------------------------------------------
-- Geometry and the safe rects
---------------------------------------------------------------------------

-- The footer row (chrome round 5): centred `up` px above the page's foot;
-- the control slot centred at `ctl`; labels `dx` from their arrow's centre,
-- baselines `base` below the row's centre; buttons start `btnL` in from the
-- left page's edge and `btnR` right of the spine.
A.row = { up = 23, ctl = 343, dx = 17, base = 6, btnL = 8, btnR = 34, arrowIn = 18 }

local P = A.book.page
local G = {
    page = P, spine = A.book.spine,
    row = P[4] - A.row.up,
    left = { P[1], P[2], A.book.spine, P[4] }, right = { A.book.spine, P[2], P[3], P[4] },
}
G.rightCX = (G.spine + P[3]) / 2
Book.GEO = G

-- Where content may go (Claude's call, measured on the approved book: the
-- fray reaches about 2 px into the page rect at the sides and the top, the
-- spine's shadow fades out 30 px either side of it, the footer row needs
-- the page's last 45 px): 8 px in from the sides, 9 from the top, 30 from
-- the spine; content ends by 654. The row spans 661-692 and reaches 4 px
-- from the page's sides, where the approved mock puts the arrows.
local SAFE = {
    L = { P[1] + 8, P[2] + 9, G.spine - 30, P[4] - 45 },
    R = { G.spine + 30, P[2] + 9, P[3] - 8, P[4] - 45 },
    FOOT = { P[1] + 4, P[4] - 38, P[3] - 4, P[4] - 7 },
}
Book.SAFE = SAFE

-- r = { x0, y0, x1, y1 } (half-open): a copy pulled inside the safe rect of
-- the page its centre is on (side "L" or "R" to choose).
function Book.Fit(r, side)
    local s = SAFE[side or ((r[1] + r[3]) / 2 < G.spine and "L" or "R")]
    return { math.max(r[1], s[1]), math.max(r[2], s[2]), math.min(r[3], s[3]), math.min(r[4], s[4]) }
end

---------------------------------------------------------------------------
-- Textures from the table
---------------------------------------------------------------------------

-- A texture for an art entry (a table with file, coords, blend) or a solid
-- colour stand-in (col, a).
function Book.Tex(parent, art, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    Book.Skin(t, art)
    return t
end

function Book.Skin(t, art)
    if art.file then
        t:SetTexture(art.file)
        local c = art.coords
        if c then t:SetTexCoord(c[1], c[2], c[3], c[4]) else t:SetTexCoord(0, 1, 0, 1) end
        t:SetVertexColor(1, 1, 1, 1)
    else
        local r, g, b = RGB(art.col or { 255, 255, 255 })
        t:SetColorTexture(r, g, b, art.a or 1)
    end
    if art.blend then t:SetBlendMode(art.blend) end
end

-- A solid filled top to bottom from c0 to c1 (SetGradient's VERTICAL runs
-- from the bottom up).
local function Grad(t, c0, c1, a)
    t:SetColorTexture(1, 1, 1, 1)
    local r0, g0, b0 = RGB(c0)
    local r1, g1, b1 = RGB(c1)
    t:SetGradient("VERTICAL", CreateColor(r1, g1, b1, a or 1), CreateColor(r0, g0, b0, a or 1))
end
Book.Grad = Grad

local function Paint(t, col, a)
    local r, g, b = RGB(col)
    t:SetColorTexture(r, g, b, a or 1)
end

---------------------------------------------------------------------------
-- The printed frame
---------------------------------------------------------------------------

local Frm = {}
Frm.__index = Frm

-- Book.Frame(parent):Set(x0, y0, x1, y1) prints a frame round the half-open
-- rect; it must lie inside a safe rect (Book.Fit). :SetShown(on).
function Book.Frame(parent)
    local fr = setmetatable({ parent = parent, parts = {} }, Frm)
    local F = A.frame
    for i = 1, 12 do
        local lip = i > 8
        local t = parent:CreateTexture(nil, "BORDER", nil, lip and 2 or 1)
        Paint(t, lip and F.lip or F.col, lip and F.lipA or (i <= 4 and F.a or F.inner))
        t.bframe = true
        fr.parts[i] = t
    end
    return fr
end

function Frm:Set(x0, y0, x1, y1)
    local p, g = self.parts, A.frame.gap
    local i0, j0, i1, j1 = x0 + 4, y0 + 4, x1 - 4, y1 - 4          -- the inner rule's rect
    local boxes = {
        { x0, y0, x1, y0 + 2 }, { x0, y1 - 2, x1, y1 }, { x0, y0 + 2, x0 + 2, y1 - 2 }, { x1 - 2, y0 + 2, x1, y1 - 2 },
        { i0, j0, i1, j0 + 1 }, { i0, j1 - 1, i1, j1 }, { i0, j0 + 1, i0 + 1, j1 - 1 }, { i1 - 1, j0 + 1, i1, j1 - 1 },
        { x0 + 2, y0 + 2, x1 - 2, y0 + 3 }, { x0 + 2, y0 + 3, x0 + 3, y1 - 2 },       -- lips under the outer rule
        { i0 + 1, j0 + 1, i1 - 1, j0 + 2 }, { i0 + 1, j0 + 2, i0 + 2, j1 - 1 },       -- and the inner
    }
    for i, b in ipairs(boxes) do Book.Box(p[i], b[1], b[2], b[3], b[4]) end
    self.rect = { x0, y0, x1, y1 }
    self.inner = { i0 + g, j0 + g, i1 - g, j1 - g }
    self:SetShown(true)
end

function Frm:SetShown(on) for _, t in ipairs(self.parts) do t:SetShown(on) end end

---------------------------------------------------------------------------
-- Bookmark tabs
---------------------------------------------------------------------------

local Tab = {}

-- spec = { label, key, x0, x1 }; onClick(key). The button's own rect is the
-- tallest state's; it takes clicks only on the unchosen tab's rect, so a
-- click lands the same whatever the state.
function Book.Tab(book, spec, onClick)
    local t = CreateFrame("Button", nil, book)
    for k, v in pairs(Tab) do t[k] = v end
    t.book, t.key, t.x0, t.x1 = book, spec[2], spec[3], spec[4]
    local T = A.tab
    Book.Box(t, t.x0, T.on.top, t.x1 + 1, T.on.bottom, book)
    t:SetHitRectInsets(0, 0, (T.off.top - T.on.top) / 1.2, (T.on.bottom - T.off.bottom) / 1.2)
    t.art = t:CreateTexture(nil, "ARTWORK", nil, 3)
    t.outline = { Book.Solid(t, "BACKGROUND", T.outline, 1), Book.Solid(t, "BACKGROUND", T.outline, 1) }
    t.rim = { Book.Solid(t, "BORDER", T.off.rim, 1), Book.Solid(t, "BORDER", T.off.rim, 1),
        Book.Solid(t, "BORDER", T.off.rim, 1) }
    t.field = { Book.Solid(t, "ARTWORK", T.off.field, 1), Book.Solid(t, "ARTWORK", T.off.field, 1) }
    t.text = Book.Bold(Book.Str(t, "friz", 17, T.off.label))
    Book.Set(t.text, spec[1])
    t:SetScript("OnClick", function() onClick(t.key) end)
    t:SetScript("OnEnter", function() if t.state ~= "on" then t:Lay("hover") end end)
    t:SetScript("OnLeave", function() if t.state ~= "on" then t:Lay("off") end end)
    return t
end

-- state: "off", "hover" or "on" (chosen)
function Tab:Lay(state)
    local T, book = A.tab, self.book
    local S = T[state]
    self.state = state
    local x0, x1, top, bot = self.x0, self.x1 + 1, S.top, S.bottom
    -- every tab stands on the cover's top edge (over the book's art), the
    -- chosen one over its neighbours; the corners' gold and the plate are
    -- over the chosen one (Book.Corners)
    local lv = book:GetFrameLevel()
    self:SetFrameLevel(lv + (state == "on" and 2 or 1))
    local function Bx(tex, a, b, c, d) Book.Box(tex, a, b, c, d, book) end
    local stand = not S.file
    self.art:SetShown(not stand)
    for _, list in ipairs({ self.outline, self.rim, self.field }) do
        for _, tex in ipairs(list) do tex:SetShown(stand) end
    end
    if stand then
        local o, r, f, rim = self.outline, self.rim, self.field, T.rim
        Bx(o[1], x0 + 4, top - 1, x1 - 4, top + 5)
        Bx(o[2], x0 - 1, top + 3, x1 + 1, bot)
        Bx(r[1], x0 + 5, top, x1 - 5, top + 2)        -- the rounded top, in steps
        Bx(r[2], x0 + 2, top + 2, x1 - 2, top + 5)
        Bx(r[3], x0, top + 5, x1, bot)
        for _, tex in ipairs(r) do Paint(tex, S.rim) end
        Bx(f[1], x0 + rim + 2, top + rim - 1, x1 - rim - 2, top + rim + 2)
        Bx(f[2], x0 + rim, top + rim + 2, x1 - rim, bot)
        if S.field == "paper" then
            Paint(f[1], A.book.tone)
            Paint(f[2], A.book.tone)
        else
            Paint(f[1], S.field)
            Grad(f[2], S.field, S.fieldBot)
        end
    else
        Book.Skin(self.art, S)
        Bx(self.art, x0, top, x1, bot)
    end
    Book.Color(self.text, S.label)
    if S.shadow then Book.Shadow(self.text, S.shadow) else self.text:SetShadowOffset(0, 0) end
    self.text.twin:SetShadowOffset(0, 0)
    self.text.twin:SetShown(S.bold and true or false)
    Book.Put(self.text, (self.x0 + self.x1) / 2, top + S.base, "m", book)
end

-- The corners' gold over the chosen tab (when the art has the pieces).
function Book.Corners(book)
    local over = CreateFrame("Frame", nil, book)
    over:SetAllPoints(book)
    over:SetFrameLevel(book:GetFrameLevel() + 3)
    for _, k in ipairs({ "cornerTL", "cornerTR" }) do
        local c = A[k]
        if c.file then
            local t = Book.Tex(over, c, "OVERLAY")
            Book.Box(t, c.rect[1], c.rect[2], c.rect[3], c.rect[4], book)
        end
    end
    return over
end

---------------------------------------------------------------------------
-- The footer row
---------------------------------------------------------------------------

local Foot = {}
Foot.__index = Foot
Book.footers = {}

-- One per tab, on the tab's left frame (a frame over the whole book).
-- Make its pieces at Build, set them at Render, then :Lay().
function Book.Footer(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(parent:GetFrameLevel() + 6)
    f.bfoot = true
    local ft = setmetatable({ frame = f, parent = parent, buttons = {} }, Foot)
    Book.footers[#Book.footers + 1] = ft
    return ft
end

-- The row's numbers, for pages and tests: centre y, arrows' x, the control
-- slot, the right page's centre, where buttons start.
function Book.Row()
    local R = A.row
    return { cy = G.row, prev = P[1] + R.arrowIn, next = P[3] - R.arrowIn, ctl = R.ctl, count = G.rightCX,
        base = G.row + R.base, btnL = P[1] + R.btnL, btnR = G.spine + R.btnR }
end

-- A page-turn arrow and its destination: side "prev" (the left page's outer
-- corner) or "next". b:Set(label, enabled) shows it; b:Hide() hides it.
-- Disabled: the arrow at half strength, the label faded, no click.
local Arrow = {}
function Foot:Arrow(side, onClick)
    local b = CreateFrame("Button", nil, self.frame)
    for k, v in pairs(Arrow) do b[k] = v end
    b.side, b.foot = side, self
    b.arrow = Book.Tex(b, A.arrow[side], "ARTWORK")
    b.hl = Book.Tex(b, A.arrow.hl, "HIGHLIGHT")
    b.label = Book.Text(b, "label")
    b:SetScript("OnClick", function(self) if self.on and onClick then onClick(self) end end)
    b:SetScript("OnEnter", function(self) if self.on then Book.Color(self.label, Book.RUBRIC) end end)
    b:SetScript("OnLeave", function(self) Book.Color(self.label, self.on and Book.INK or Book.FADED) end)
    b:SetScript("OnEnable", nil)
    b:SetScript("OnDisable", nil)
    self[side] = b
    return b
end

function Arrow:Set(label, enabled)
    local on = enabled ~= false
    self.on = on
    Book.Set(self.label, label or "")
    if on then self:Enable() else self:Disable() end
    self:Show()
    local row, R, S = Book.Row(), A.row, A.arrow.size
    local x = self.side == "prev" and row.prev or row.next
    local V = A.arrow[self.side].vis or { 0, 0, 1, 1 }
    -- the texture's visible square is S px, centred on (x, cy)
    local tw, th = S / (V[3] - V[1]), S / (V[4] - V[2])
    local tx, ty = x - S / 2 - V[1] * tw, row.cy - S / 2 - V[2] * th
    local w = Book.Wpx(self.label)
    local bx0, bx1
    if self.side == "prev" then
        bx0, bx1 = x - S / 2 - 2, x + R.dx + w + 4
        Book.Put(self.label, x + R.dx, row.base, "l", self.foot.frame)
    else
        bx0, bx1 = x - R.dx - w - 4, x + S / 2 + 2
        Book.Put(self.label, x - R.dx, row.base, "r", self.foot.frame)
    end
    Book.Box(self, bx0, row.cy - 15, bx1, row.cy + 15, self.foot.frame)
    Book.Box(self.arrow, tx, ty, tx + tw, ty + th, self.foot.frame)
    Book.Box(self.hl, x - S / 2, row.cy - S / 2, x + S / 2, row.cy + S / 2, self.foot.frame)
    self.arrow:SetAlpha(on and 1 or A.arrow.disabled)
    self.arrow:SetDesaturated(not on)
    Book.Color(self.label, on and Book.INK or Book.FADED)
end

-- The check box in the control slot. q:Set(label, checked) shows it.
local Check = {}
function Foot:Check(onClick, tip)
    local q = CreateFrame("Button", nil, self.frame)
    for k, v in pairs(Check) do q[k] = v end
    q.foot = self
    local C = A.check
    q.box = Book.Solid(q, "ARTWORK", C.edge, 1)
    q.fill = Book.Solid(q, "ARTWORK", C.field, 1, 1)
    q.check = Book.Tex(q, C.tick, "OVERLAY")
    q.label = Book.Text(q, "label")
    q:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    q:SetScript("OnEnter", function(self)
        Paint(self.box, A.check.edgeHover)
        Book.Color(self.label, Book.RUBRIC)
        if tip then tip(self) end
    end)
    q:SetScript("OnLeave", function(self)
        Paint(self.box, A.check.edge)
        Book.Color(self.label, Book.INK)
        if GameTooltip then GameTooltip:Hide() end
    end)
    self.control = q
    return q
end

function Check:Set(label, checked)
    Book.Set(self.label, label or "")
    self.check:SetShown(checked and true or false)
    self:Show()
    local row, C = Book.Row(), A.check
    local w = Book.Wpx(self.label) + 26
    local x = math.floor(row.ctl - w / 2)
    local s, y = C.size, row.cy - C.size / 2
    local o = { self, x, row.cy - 15 }
    Book.Box(self, x, row.cy - 15, x + w, row.cy + 15, self.foot.frame)
    Book.Box(self.box, x, y, x + s, y + s, o[1], o[2], o[3])
    Book.Box(self.fill, x + C.rim, y + C.rim, x + s - C.rim, y + s - C.rim, o[1], o[2], o[3])
    local pd = C.tick.pad
    Book.Box(self.check, x - pd, y - pd, x + s + pd, y + s + pd, o[1], o[2], o[3])
    Book.Put(self.label, x + 26, row.base, "l", o[1], o[2], o[3])
end

-- The character switch (T1) in the control slot: sw:Set(labels, chosen,
-- dead) with chosen 1 or 2 and dead the half that doesn't apply (or nil).
-- onPick(i) when the unchosen half is clicked; tips[i](owner) its tooltip.
local Switch = {}
Switch.__index = Switch
function Foot:Switch(onPick, tips)
    local sw = setmetatable({ foot = self, halves = {} }, Switch)
    local W = A.switch
    local f = CreateFrame("Frame", nil, self.frame)
    sw.frame = f
    sw.bezel = Book.Solid(f, "BACKGROUND", W.bezel, 1)
    sw.bed = Book.Solid(f, "BORDER", W.bed, 1)
    for i = 1, 2 do
        local h = CreateFrame("Button", nil, f)
        h.i = i
        h.fill = Book.Solid(h, "ARTWORK", W.pillow[1], 1)
        h.lit = Book.Solid(h, "ARTWORK", W.pillowLit, 0.43, 1)
        h.dark = Book.Solid(h, "ARTWORK", W.pillowFoot, 0.78, 1)
        h.lipT = Book.Solid(h, "ARTWORK", W.wellLip, 0.7, 2)
        h.lipL = Book.Solid(h, "ARTWORK", W.wellLip, 0.5, 2)
        h.label = Book.Str(h, "friz", 17, W.label.off, "OVERLAY")
        Book.Shadow(h.label, { 6, 1, 0 })
        h:SetScript("OnClick", function() if h.how == "off" and onPick then onPick(i) end end)
        h:SetScript("OnEnter", function(self)
            if h.how ~= "off" then return end
            sw:Paint(h, "hover")
            if tips and tips[i] then tips[i](self) end
        end)
        h:SetScript("OnLeave", function()
            if h.how == "off" then sw:Paint(h, "off") end
            if GameTooltip then GameTooltip:Hide() end
        end)
        sw.halves[i] = h
    end
    self.control = sw
    return sw
end

-- A half's look: "on" (the well), "off", "hover" or "dead" (a pillow).
function Switch:Paint(h, how)
    local W = A.switch
    local well = how == "on"
    if well then
        Grad(h.fill, W.well[1], W.well[2])
        Paint(h.lit, W.wellLit, 0.43)
        Paint(h.dark, W.wellLit, 0.23)
    else
        local g = how == "hover" and W.pillowHover or how == "dead" and W.pillowDead or W.pillow
        Grad(h.fill, g[1], g[2])
        Paint(h.lit, W.pillowLit, how == "dead" and 0.15 or 0.43)
        Paint(h.dark, W.pillowFoot, 0.78)
    end
    h.lipT:SetShown(well)
    h.lipL:SetShown(well)
    Book.Color(h.label, W.label[how])
end

function Switch:Set(labels, chosen, dead)
    local W, row = A.switch, Book.Row()
    local ws = {}
    for i = 1, 2 do ws[i] = math.floor(Book.Measure("friz", 17, labels[i]) + 26) end
    local tw = ws[1] + ws[2] + 2 * W.pad + W.gap
    local x, y = math.floor(row.ctl - tw / 2), row.cy - W.h / 2
    local fr = self.foot.frame
    Book.Box(self.frame, x, y, x + tw, y + W.h, fr)
    Book.Box(self.bezel, x, y, x + tw, y + W.h, fr)
    Book.Box(self.bed, x + 2, y + 2, x + tw - 2, y + W.h - 2, fr)
    local xx, hy0, hy1 = x + W.pad, y + W.pad, y + W.h - W.pad
    for i, h in ipairs(self.halves) do
        local how = i == dead and "dead" or (i == chosen and "on" or "off")
        h.how = how
        local a, b = xx, xx + ws[i]
        Book.Box(h, a, hy0, b, hy1, fr)
        local o = { h, a, hy0 }
        local function Bx(t, p, q, r, s) Book.Box(t, p, q, r, s, o[1], o[2], o[3]) end
        Bx(h.fill, a, hy0, b, hy1)
        if how == "on" then
            Bx(h.lit, a, hy1 - 1, b, hy1)            -- a lit rim along the foot
            Bx(h.dark, b - 1, hy0, b, hy1)           -- and the right
            Bx(h.lipT, a, hy0, b, hy0 + 3)           -- the lips' shadow: top and left
            Bx(h.lipL, a, hy0 + 3, a + 3, hy1)
        else
            Bx(h.lit, a, hy0, b, hy0 + 1)            -- the pillow's lit top
            Bx(h.dark, a, hy1 - 1, b, hy1)           -- and shadowed foot
        end
        self:Paint(h, how)
        h:EnableMouse(how == "off")
        if how == "dead" then h:Disable() else h:Enable() end
        Book.Set(h.label, labels[i])
        local d = how == "on" and 1 or 0             -- pressed in: a pixel lower and right
        Book.Put(h.label, (a + b) / 2 + d, row.base + d, "m", o[1], o[2], o[3])
        xx = b + W.gap
    end
    self.frame:Show()
    self.chosen, self.dead = chosen, dead
end

function Switch:Show() self.frame:Show() end
function Switch:Hide() self.frame:Hide() end
function Switch:IsShown() return self.frame:IsShown() end

-- The count or note: one italic line centred on the right page.
-- Foot:Count(text) sets it ("" or nil hides it); the string is foot.count.
function Foot:Count(text)
    if not self.count then self.count = Book.Text(self.frame, "count") end
    local fs = self.count
    Book.Set(fs, text or "")
    fs:SetShown(text ~= nil and text ~= "")
    local row = Book.Row()
    Book.Put(fs, row.count, row.base, "m", self.frame)
    return fs
end

-- A push button: the game's red button, acting on page "left" or "right".
-- Shown ones are laid out left to right from that page's left edge, in the
-- order made, 8 px apart (:Lay). tip(owner): its tooltip. The button is
-- returned; Enable/Disable/Show/Hide it as usual.
function Foot:Button(label, onClick, page, tip)
    local B = A.button
    local b = CreateFrame("Button", nil, self.frame, B.template)
    b:SetText(label)
    b.page = page or "left"
    b.bw = math.max(B.min, math.floor(Book.Measure("friz", B.px, label) + B.pad))
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    if tip then
        b:SetScript("OnEnter", function(self) tip(self) end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    self.buttons[#self.buttons + 1] = b
    return b
end

-- Lays out the shown buttons. Call after setting the row's pieces.
function Foot:Lay()
    local row, B = Book.Row(), A.button
    local x = { left = row.btnL, right = row.btnR }
    local y0 = row.cy - math.floor(B.h / 2)
    for _, b in ipairs(self.buttons) do
        if b:IsShown() then
            local at = x[b.page]
            Book.Box(b, at, y0, at + b.bw, y0 + B.h, self.frame)
            x[b.page] = at + b.bw + B.gap
        end
    end
end
