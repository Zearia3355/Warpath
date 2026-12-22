-- Warpath: BookChrome
-- The chronicle's chrome and shared furniture (3.8.5-test7, review 2 as Joe
-- approved it: docs/design/chronicle-status.md), drawn from the book's art
-- (Art/book/MANIFEST.md):
--
--   Book.ARTS     every texture the kit draws, by name: file, its rect on
--                 the sheet, where it goes from its anchor. New art is a
--                 change to this table only.
--   Book.GEO      the book's page edges, spine and footer row
--   Book.SAFE     where page content may go: L and R (each page, from the
--                 manifest, ending at the footer row), FOOT (the row);
--                 Book.FRAME: where a printed frame may go (9 px further in
--                 at the outer side and the head, clear of the book's own
--                 printed border). Nothing a page draws may leave them (the
--                 BookSafe test).
--   Book.Fit      a rect pulled inside its page's safe (or frame) rect
--   Book.Frame    the frame printed into the paper round a list or a sheet
--   Book.Emblem   a printed emblem (the empty pages' skull, blades, horn, banner)
--   Book.Tab      a bookmark tab on the book's top edge
--   Book.Close    the cast close button
--   Book.Footer   one footer row for a tab, on the paper, the same on every
--                 tab: page-turn roundels with their destinations at the
--                 outer corners, one control (a check box or the character
--                 switch) in the left page's slot, a count or note in italic
--                 on the right page, and the game's red push buttons filling
--                 from the left edge of the page they act on.
--
-- Positions are render px on the design canvas, as everywhere in the kit;
-- every texture is drawn 1:1 (a texture pixel is a canvas px).
local ADDON, ns = ...
local Book = ns.Book
local RGB = Book.RGB
local ART = Book.ART

---------------------------------------------------------------------------
-- The art table (Art/book/MANIFEST.md)
---------------------------------------------------------------------------

local A = {}
Book.ARTS = A

-- A piece of an atlas: file, the sheet's size, its rect on the sheet
-- { x, y, w, h }, and where its top-left goes from its anchor (`at`).
local function Pc(file, sw, sh, x, y, w, h, dx, dy, extra)
    local p = { file = file, sw = sw, sh = sh, x = x, y = y, w = w, h = h, at = { dx or 0, dy or 0 } }
    for k, v in pairs(extra or {}) do p[k] = v end
    return p
end
local CH, PR = ART .. "chrome", ART .. "print"
local function C(...) return Pc(CH, 512, 512, ...) end
local function M(...) return Pc(PR, 1024, 512, ...) end

-- The book: book.tga packed as four pieces { x0, y0, x1, y1 on the art,
-- u, v on the sheet }, the art's top-left at canvas px (18, 40). The page
-- block px (71, 77) to (1021, 699), the gutter at x 546; tone: the paper's
-- average inside the safe rects (pictures, Book.WorldPrint).
A.book = {
    file = ART .. "book", texel = 1024, at = { 18, 40 },
    pieces = {
        { 0, 0, 1024, 704, 0, 0 },
        { 1024, 0, 1062, 235, 2, 710 },
        { 1024, 235, 1062, 470, 48, 710 },
        { 1024, 470, 1062, 704, 94, 710 },
    },
    page = { 71, 77, 1021, 699 }, spine = 546, tone = { 213, 160, 86 },
}
-- The drop shadow on the scene: a 9-slice whose shape edge is `edge` px in.
A.bookShadow = { file = ART .. "book-shadow", size = 256, cut = 104, edge = 48, rect = { 28, 54, 1076, 747 } }
-- The game's own title plate (units, as the client sizes it).
A.plate = { file = "Interface\\DialogFrame\\UI-DialogBox-Header", w = 380, h = 64, y = 14, textY = -14 }

-- chrome.tga (BLEND). Tabs: anchored at the tab's left edge x0 and canvas
-- y 0. The chosen tab's field is the paper under it, so each tab has its own.
-- A tab is the art's 111 px or wider: its label's width plus `pad` each side
-- (from the tab's edge, past the gold rim), the piece 3-sliced (`cap` px
-- ends). The left tabs keep inside `left` (the corner's gold to the title
-- plate's dark rim at 427, less a tab's shadow), the right inside `right`; `gap`
-- apart, closing to `minGap` before a group would leave its span; then its
-- tabs go down to their labels, with `minPad` at the least.
A.tab = {
    w = 111, hit = { 18, 45 }, pad = 19, minPad = 16, cap = 30, gap = 8, minGap = 4,
    left = { 36, 419 }, right = { 675, 1041 },
    off = C(353, 202, 123, 30, -4, 15, { label = { 232, 184, 96 }, shadow = { 1.00, 1.00, 1.00, dx = 2, dy = 2 }, base = 42 }),
    hover = C(158, 202, 123, 34, -4, 11, { label = { 255, 238, 160 }, shadow = { 10, 3, 0 }, base = 38 }),
    on = { label = { 40, 22, 8 }, bold = true, base = 33, hit = { 6, 77 },
        campaigns = C(241, 2, 123, 75, -4, 3), grudges = C(368, 2, 123, 75, -4, 3), ledger = C(2, 123, 123, 75, -4, 3),
        settings = C(129, 123, 123, 75, -4, 3), warpath = C(256, 123, 123, 75, -4, 3) },
}
-- 3.9.0: the Battlegrounds tab reuses the Settings tab's piece: the paper
-- under it (206,148,75 at x 750) is within 5/255 of Settings' (201,145,73),
-- so no new piece (and no repacking of chrome.tga) was needed (Claude's call).
A.tab.on.battlegrounds = A.tab.on.settings
-- 3.9.0: Dungeons took Settings' place and Settings the Warpath tab's, so
-- each chosen bookmark keeps the piece cut for the paper at its place
A.tab.on.dungeons, A.tab.on.settings = A.tab.on.settings, A.tab.on.warpath
-- The book's top corner pieces, drawn over a chosen tab (anchor: the canvas).
A.cornerTL = C(2, 2, 116, 117, 19, 41)
A.cornerTR = C(122, 2, 115, 117, 959, 41)
-- The cast close: the box px (1046, 37) to (1080, 69) is the anchor.
A.close = { box = { 1046, 37, 1080, 69 },
    normal = C(416, 123, 43, 41, -2, -1), pushed = C(463, 123, 43, 41, -2, -1),
    highlight = C(480, 202, 29, 28, 3, 2, { blend = "ADD" }) }
-- Page arrows: roundels of radius 11 anchored at their centre.
A.arrow = {
    prev = { normal = C(41, 202, 35, 35, -16, -15), hover = C(2, 202, 35, 35, -16, -15),
        disabled = C(2, 241, 26, 26, -13, -13) },
    next = { normal = C(119, 202, 35, 35, -16, -15), hover = C(80, 202, 35, 35, -16, -15),
        disabled = C(32, 241, 26, 26, -13, -13) },
    r = 11,
}
-- The check box: anchored at the 16 px box's top-left.
A.check = { size = 16, normal = C(192, 271, 22, 22, -3, -3), hover = C(166, 271, 22, 22, -3, -3),
    tick = C(218, 271, 21, 21, -2, -3) }
-- The character switch (T1): the frame a 9-slice (cut 8) round both halves
-- with 3 px padding and 2 px between them, 30 px tall; the chosen half a
-- dark well pressed in (never a lit button), the other a raised pillow, both
-- 24 px tall 3-slices (caps 12 and 8). A half that doesn't apply: the pillow,
-- dimmed (vertex colour `dead`). Labels' baselines `base` px above a half's foot.
A.switch = {
    h = 30, pad = 3, gap = 2, frame = C(285, 202, 64, 30, 0, 0, { cut = 8 }),
    well = C(2, 271, 160, 24, 0, 0, { cap = 12, base = 6 }),
    pillow = C(62, 241, 160, 24, 0, 0, { cap = 8, base = 7 }),
    pillowHover = C(226, 241, 160, 24, 0, 0, { cap = 8, base = 7 }),
    dead = { 0.55, 0.52, 0.5 },
    label = { on = { 255, 214, 104 }, off = { 206, 164, 96 }, hover = { 246, 206, 118 }, dead = { 92, 86, 78 } },
    shadow = { 6, 1, 0 },
}
-- The scroll bar: the groove a vertical 3-slice (caps 10) from the top
-- finial's tip; the thumb in five bands (rows 0-8 cap, 8-18 body, 18-26
-- grip, 26-37 body, 37-47 cap and shadow) for a 40 px thumb; min 26.
A.scroll = { groove = C(383, 123, 8, 66, -4, -1, { cap = 10 }), thumb = C(395, 123, 17, 47, -7, -1),
    bands = { 0, 8, 18, 26, 37, 47 }, native = 40, min = 26 }
-- The game's red push button (UIPanelButtonTemplate; disabled is its grey).
-- px: its width is measured as the mock's, from a 17 px label.
-- inset: the least room a label keeps each side when a row is squeezed to
-- stay inside the margin; spineMin: how near the spine a right-page row may
-- slide back (style guide 6d)
A.button = { template = "UIPanelButtonTemplate", h = 23, min = 90, pad = 40, px = 17, gap = 8, inset = 10, spineMin = 22 }
-- The same button at row size, for an answer inside a list (Book.RowButton).
A.rowButton = { h = 20, pad = 18, min = 46, px = 13, gap = 4, rise = 15 }
-- print.tga: printed tone on tone, each piece a MOD layer and an ADD layer
-- (page x MOD + ADD), no alpha. The frame a 9-slice cut 40, min 80 x 80.
A.frame = { mod = M(830, 198, 128, 128), add = M(698, 198, 128, 128), cut = 40, min = 80 }
-- corner.tga (tools/art/corners.py): the hover flourish, penwork fleurons in
-- rubric with a gilt edge at a lifted card's four corners (Joe 2026-12-17:
-- "the red flourishes pop up when I mouse over something"; nothing at rest).
-- 40 px cells at 2 texels a px; row 1 long tendrils, row 2 short; columns tl,
-- tr, bl, br. A cell's outer corner is the card's. A tendril runs at most
-- `share` of its side (the middle of every side stays bare), so short sides
-- take the short set, cards under `small` the small set (row 3), and a card
-- under `min` either way goes without.
A.fitting = { file = ART .. "corner", px = 40, w = 512, h = 256, min = 30, small = 72, reach = { 35, 27 }, share = 0.3 }
A.emblem = {
    skull = { mod = M(746, 2, 220, 192), add = M(522, 2, 220, 192) },
    blades = { mod = M(262, 2, 256, 192), add = M(2, 2, 256, 192) },
    horn = { mod = M(524, 198, 170, 170), add = M(350, 198, 170, 170) },
    banner = { mod = M(176, 198, 170, 170), add = M(2, 198, 170, 170) },
    -- 3.9.0: The Classes' card on the Ledger's contents (a quartered shield)
    shield = { mod = M(159, 372, 153, 115), add = M(2, 372, 153, 115) },
}

-- dress.tga (3.9.0, page dressing): small repeated ornament printed on the
-- paper, BLEND (RGB the ink, alpha its strength), drawn 1:1. pattern: the
-- faint sigil diaper under each page; col: the fleuron columns down each
-- side of the spine (the strip outside both safe rects); corner: the outer
-- top corner piece (the right page's mirrored); flourish: the heading
-- ornament's scrolls (white, tinted rubric).
local function DR(...) return Pc(ART .. "dress", 1024, 1024, ...) end
A.dress = {
    pattern = DR(0, 0, 475, 622), patternAt = { { 71, 77 }, { 546, 77 } },
    colL = DR(488, 0, 24, 560), colR = DR(520, 0, 24, 560), colAt = { { 501, 92 }, { 568, 92 } },
    corner = DR(560, 32, 96, 96), cornerAt = { { 77, 83 }, { 919, 83 } },
    hedera = DR(672, 32, 24, 16), tail = DR(704, 32, 176, 32),
    -- pages whose outer top corner holds a control or a heading of any length
    -- (a grudge's name): no corner piece there
    noCorner = { campaigns = { false, true }, grudges = { false, true } },
    flourish = DR(560, 0, 256, 24), flourishHalf = 113, flourishA = 0.85,
}

-- The parchment's tone for the printed pictures (Book.WorldPrint).
Book.PAGE_TONE = { A.book.tone[1] / 255, A.book.tone[2] / 255, A.book.tone[3] / 255 }

---------------------------------------------------------------------------
-- Geometry and the safe rects
---------------------------------------------------------------------------

-- The footer row (chrome round 5): centred `up` px above the page's foot;
-- the control slot centred at `ctl`; labels `dx` from their arrow's centre,
-- baselines `base` below the row's centre. `disc`: the page-turn roundel's radius (its art, not
-- its cast shadow).
-- 3.9.0 (style guide 6d, Joe 2026-12-16: "Inscribe a name..." crossed the
-- page's etched margin line): nothing in the row crosses that line. Its
-- outer ends (roundels, buttons) stop at the content margin, Book.SAFE's
-- outer sides (96 / 996), about 11 px inside the line (Book.ETCH, 85 / 1006),
-- the same edge the page's text and cards keep to. One rule, applied by
-- Book.Row and Foot:Lay; no page places its own.
-- `pad`: the row's outer ends sit this far inside the content margin (Joe,
-- 2026-12-16: "slightly more padding"), about 19 px from the etched line.
A.row = { up = 23, ctl = 343, dx = 17, base = 6, disc = 12, pad = 8 }

local P = A.book.page
local G = {
    page = P, spine = A.book.spine,
    row = P[4] - A.row.up,
    left = { P[1], P[2], A.book.spine, P[4] }, right = { A.book.spine, P[2], P[3], P[4] },
}
G.rightCX = (G.spine + P[3]) / 2
Book.GEO = G

-- Where content may go: the manifest's safe rects (clear of the frayed
-- edge and the spine's shadow: px 81-502 and 590-1012 across, from y 87),
-- ending where the footer row begins (654, chrome round 5). FOOT: the row,
-- 661 down to where the fray starts (697), as the approved mock lays it out:
-- its roundels (with their cast shadow, baked into the sprite) reach past
-- the manifest's sides and its right-page buttons start at x 580 (Claude's
-- call: the approved layout kept). FRAME: where a printed frame's
-- edge may go, 9 px further in at the outer side and the head, so it stays
-- off the book's own printed border (manifest).
-- 3.9.0 (Joe, 2026-12-16: "the text is too close to the edge of the page
-- throughout the book"): the outer side moves in to the Battlegrounds
-- tab's own edges, 96 and 996 (was the manifest's 81 and 1012), for text,
-- cards, drop caps and icons alike. The spine side is unchanged.
-- The etched margin line (the page etching; Book.ETCH when the etching's
-- build defines it): x of the left page's outer line and the right page's.
-- FOOT ends at those lines (3.9.0, style guide 6d): the row's pieces, their
-- roundels' shadow included, never cross them.
local ETCH = Book.ETCH or { L = 85, R = 1006 }
local SAFE = {
    L = { 96, 87, 502, P[4] - 45 },
    R = { 590, 87, 996, P[4] - 45 },
    FOOT = { ETCH.L, P[4] - 38, ETCH.R, P[4] - 2 },
}
Book.SAFE = SAFE
Book.FRAME = {
    L = { SAFE.L[1], SAFE.L[2] + 9, SAFE.L[3], SAFE.L[4] },
    R = { SAFE.R[1], SAFE.R[2] + 9, SAFE.R[3], SAFE.R[4] },
}

-- Page tops (3.9.0, test13 A1/A2, art director's brief): one rule for every
-- spread's head, so titles stop jumping between spreads. y are render px.
--   kicker  baseline: its capitals keep 12 px of paper under the etched top
--           line (Book.ETCH.TOP 90, ink from 102); was 6 px, "crammed"
--   title   one baseline, kicker or not: the kicker takes the room above
--           it and never pushes it up (the gilt initial keeps its 6 px)
--   body    where the first content under the title's ornament starts (the
--           BGs tab's, the lead reference), and where a page with no title
--           starts its content: never in the top margin
local ETOP = (Book.ETCH and Book.ETCH.TOP) or 90
Book.TOP = { kicker = ETOP + 20, title = ETOP + 44, body = ETOP + 68 }

-- The head corner buttons (Share at the right page's top right, its Replay
-- twin at the top left): the same 77 x 21 red button, its outer side on
-- the content margin so it stays inside the etched line (style guide 6d;
-- Share was at 936-1013 on Campaigns, 942-1019 on the Battlegrounds pages,
-- across the line at 1006). corner "right" or "left" (the right page's).
A.corner = { y0 = 99, y1 = 120, w = 77 }
function Book.HeadCorner(corner)
    local C, pad = A.corner, A.row.pad   -- the footer's padding, both corners alike (symmetric on 793)
    if corner == "left" then return { SAFE.R[1] + pad, C.y0, SAFE.R[1] + pad + C.w, C.y1 } end
    return { SAFE.R[3] - pad - C.w, C.y0, SAFE.R[3] - pad, C.y1 }
end

-- r = { x0, y0, x1, y1 } (half-open): a copy pulled inside the safe rect of
-- the page its centre is on (side "L" or "R" to choose); frame: the frame
-- rect instead.
function Book.Fit(r, side, frame)
    side = side or ((r[1] + r[3]) / 2 < G.spine and "L" or "R")
    local s = (frame and Book.FRAME or SAFE)[side]
    return { math.max(r[1], s[1]), math.max(r[2], s[2]), math.min(r[3], s[3]), math.min(r[4], s[4]) }
end

---------------------------------------------------------------------------
-- Textures from the table
---------------------------------------------------------------------------

-- Point t at a sub-rect of piece p ({sx, sy, sw, sh} in the piece's px;
-- the whole piece by default).
local function Sub(t, p, sx, sy, sw, sh)
    sx, sy, sw, sh = sx or 0, sy or 0, sw or p.w, sh or p.h
    t:SetTexture(p.file)
    t:SetTexCoord((p.x + sx) / p.sw, (p.x + sx + sw) / p.sw, (p.y + sy) / p.sh, (p.y + sy + sh) / p.sh)
    t:SetBlendMode(p.blend or "BLEND")
end
Book.Sub = Sub

-- Draw piece p whole, 1:1, its top-left at the anchor (ax, ay) plus p.at.
function Book.Place(t, p, ax, ay, rel)
    Sub(t, p)
    local x, y = ax + p.at[1], ay + p.at[2]
    Book.Box(t, x, y, x + p.w, y + p.h, rel)
end

function Book.Tex(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    t:SetVertexColor(1, 1, 1, 1)
    return t
end

-- A horizontal 3-slice of p (caps `cap` px) over (x, y, w), p.h tall: the
-- middle cropped from the piece's centre when narrower, stretched past it.
-- seam: the middle runs `seam` px under each cap (ts[2] on a lower
-- sublevel), its texcoords half a texel in, so no screen pixel at a seam
-- is left uncovered (3.8.5-test8: a 1 px dark line through Grudges' "G").
local function Slice3(ts, p, cap, x, y, w, rel, seam)
    if seam then x, w = math.floor(x + 0.5), math.floor(w + 0.5) end
    local mid, pm = math.max(0, w - 2 * cap), p.w - 2 * cap
    Sub(ts[1], p, 0, 0, cap, p.h)
    Book.Box(ts[1], x, y, x + cap, y + p.h, rel)
    local s = seam or 0
    local sx, sw = cap + (pm - mid) / 2, mid
    if mid > pm then sx, sw = cap, pm end
    if s > 0 then sx, sw = sx - s + 0.5, sw + 2 * s - 1 end
    Sub(ts[2], p, sx, 0, sw, p.h)
    Book.Box(ts[2], x + cap - s, y, x + cap + mid + s, y + p.h, rel)
    Sub(ts[3], p, p.w - cap, 0, cap, p.h)
    Book.Box(ts[3], x + cap + mid, y, x + w, y + p.h, rel)
end

-- A 9-slice of p (cut px) over the half-open rect; ts: 9 textures (the
-- centre last; nil to leave it out).
local function Slice9(ts, p, cut, x0, y0, x1, y1, rel)
    local xs, ys = { x0, x0 + cut, x1 - cut, x1 }, { y0, y0 + cut, y1 - cut, y1 }
    local us, vs = { 0, cut, p.w - cut, p.w }, { 0, cut, p.h - cut, p.h }
    local k = 0
    for j = 1, 3 do
        for i = 1, 3 do
            local centre = i == 2 and j == 2
            local t = centre and ts[9] or ts[k + 1]
            if not centre then k = k + 1 end
            if t then
                Sub(t, p, us[i], vs[j], us[i + 1] - us[i], vs[j + 1] - vs[j])
                Book.Box(t, xs[i], ys[j], xs[i + 1], ys[j + 1], rel)
            end
        end
    end
end

---------------------------------------------------------------------------
-- The printed frame and emblems: page x MOD + ADD
---------------------------------------------------------------------------

local Frm = {}
Frm.__index = Frm

-- Book.Frame(parent):Set(x0, y0, x1, y1) prints a frame whose edge is the
-- half-open rect (keep it inside Book.FRAME: Book.Fit(r, side, true)).
-- :SetShown(on). .inner: the rect inside its rules.
function Book.Frame(parent)
    local fr = setmetatable({ parent = parent, mod = {}, add = {} }, Frm)
    for i = 1, 8 do
        fr.mod[i] = Book.Tex(parent, "BORDER", 1)
        fr.add[i] = Book.Tex(parent, "BORDER", 2)
        fr.mod[i].bframe, fr.add[i].bframe = true, true
    end
    fr.mod[1].bbox = fr         -- a box for the spacing check (BookSpacing): its .rect
    return fr
end

function Frm:Set(x0, y0, x1, y1)
    local F = A.frame
    x1, y1 = math.max(x1, x0 + F.min), math.max(y1, y0 + F.min)
    Slice9(self.mod, F.mod, F.cut, x0, y0, x1, y1)
    Slice9(self.add, F.add, F.cut, x0, y0, x1, y1)
    for i = 1, 8 do
        self.mod[i]:SetBlendMode("MOD")
        self.add[i]:SetBlendMode("ADD")
    end
    self.rect = { x0, y0, x1, y1 }
    self.inner = { x0 + 10, y0 + 10, x1 - 10, y1 - 10 }
    self:SetShown(true)
    if Book.EtchMark then Book.EtchMark(self, "raised", self.rect, self.mod[1]) end
end

function Frm:SetShown(on)
    for i = 1, 8 do self.mod[i]:SetShown(on) self.add[i]:SetShown(on) end
end

-- Book.Emblem(parent, "skull"|"blades"|"horn"|"banner"):Set(cx, cy) prints
-- it centred there, 1:1 (never scaled). :SetShown(on).
local Emb = {}
Emb.__index = Emb
function Book.Emblem(parent, name)
    local e = setmetatable({ name = name, mod = Book.Tex(parent, "BORDER", 1), add = Book.Tex(parent, "BORDER", 2) }, Emb)
    e.mod.bframe, e.add.bframe = true, true
    return e
end
function Emb:Set(cx, cy)
    local E = A.emblem[self.name]
    for k, blend in pairs({ mod = "MOD", add = "ADD" }) do
        local p, t = E[k], self[k]
        Sub(t, p)
        t:SetBlendMode(blend)
        Book.Box(t, math.floor(cx - p.w / 2), math.floor(cy - p.h / 2), math.floor(cx - p.w / 2) + p.w,
            math.floor(cy - p.h / 2) + p.h)
    end
    self:SetShown(true)
    -- a page's printed emblem is where its etched sketch grows from (Etch.lua)
    local p = E.mod
    if Book.EtchMark then
        Book.EtchMark(self, "emblem", { math.floor(cx - p.w / 2), math.floor(cy - p.h / 2),
            math.floor(cx - p.w / 2) + p.w, math.floor(cy - p.h / 2) + p.h }, self.mod, self.name)
    end
end
function Emb:SetShown(on) self.mod:SetShown(on) self.add:SetShown(on) end

---------------------------------------------------------------------------
-- The scroll bar (Book.Sheet's): the groove and the thumb
---------------------------------------------------------------------------

-- Lays the groove from y0 to y1 (its finials' tips) at x (its centre) on
-- rel (whose top-left is at ox, oy), and returns the thumb's textures' laying
-- function. ts: 3 groove textures; th: 5 thumb textures.
function Book.Groove(ts, x, y0, y1, rel, ox, oy)
    local S = A.scroll
    local g = S.groove
    local gx, gy = x + g.at[1], y0 + g.at[2]
    local h = y1 - y0 + 2
    local c = g.cap
    Sub(ts[1], g, 0, 0, g.w, c)
    Book.Box(ts[1], gx, gy, gx + g.w, gy + c, rel, ox, oy)
    Sub(ts[2], g, 0, c, g.w, g.h - 2 * c)
    Book.Box(ts[2], gx, gy + c, gx + g.w, gy + math.max(c, h - c), rel, ox, oy)
    Sub(ts[3], g, 0, g.h - c, g.w, c)
    Book.Box(ts[3], gx, gy + math.max(c, h - c), gx + g.w, gy + math.max(c, h - c) + c, rel, ox, oy)
end

-- The thumb, th px tall, its top at y, on bar x (the groove's centre).
function Book.Thumb(ts, x, y, th, rel, ox, oy)
    local S = A.scroll
    local p, b = S.thumb, S.bands
    th = math.max(S.min, th)
    local tx, ty = x + p.at[1], y + p.at[2]
    -- caps and grip kept whole, the two body bands share what's left
    local fixed = (b[2] - b[1]) + (b[4] - b[3]) + (b[6] - b[5])
    local body = (th + (p.h - S.native)) - fixed
    local b1 = math.floor(body / 2)
    local heights = { b[2] - b[1], b1, b[4] - b[3], body - b1, b[6] - b[5] }
    local yy = ty
    for i = 1, 5 do
        Sub(ts[i], p, 0, b[i], p.w, b[i + 1] - b[i])
        Book.Box(ts[i], tx, yy, tx + p.w, yy + math.max(0.01, heights[i]), rel, ox, oy)
        yy = yy + heights[i]
    end
    return th
end

---------------------------------------------------------------------------
-- Bookmark tabs, the corners over the chosen one, the close button
---------------------------------------------------------------------------

local Tab = {}

-- spec = { label, key, x0, x1 }; onClick(key). Book.LayTabs then sizes and
-- places the row (x0 and x1 are where the tab would go at the art's width).
-- The button covers the tallest state; it takes clicks on the tab you see
-- (x0 to x1): the unchosen one's y 18 to 45, also while hovered, so its rise
-- doesn't move the edge under the mouse; the chosen one's 6 down to the page
-- at 77 (3.10.6, Joe: "that hitbox is weirdly short, not the whole tab").
function Book.Tab(book, spec, onClick)
    local t = CreateFrame("Button", nil, book)
    for k, v in pairs(Tab) do t[k] = v end
    t.book, t.key, t.x0, t.x1 = book, spec[2], spec[3], spec[4]
    t.base = t.x1 - t.x0
    t.art = { t:CreateTexture(nil, "ARTWORK", nil, 1), t:CreateTexture(nil, "ARTWORK"), t:CreateTexture(nil, "ARTWORK", nil, 1) }
    t.text = Book.Bold(Book.Str(t, "friz", 17, A.tab.off.label))
    Book.Set(t.text, spec[1])
    t:SetScript("OnClick", function() onClick(t.key) end)
    t:SetScript("OnEnter", function() if t.state ~= "on" then t:Lay("hover") end end)
    t:SetScript("OnLeave", function() if t.state ~= "on" then t:Lay("off") end end)
    return t
end

-- The width a tab needs: its spec's (the art's), or its label (bold, the
-- widest state) with `pad` px clear each side.
function Tab:Need()
    return math.max(self.base, math.ceil(Book.Wpx(self.text) + 1 + 2 * A.tab.pad))
end

-- Lay a group of tabs (in order) inside span { a, b }: from the first's own
-- x0 (left group) or to the last's own x1 (right), moved in to fit, the
-- gaps closing to minGap if they must.
local function LayGroup(group, span, fromLeft)
    local T = A.tab
    if #group == 0 then return end
    local sum = 0
    for _, t in ipairs(group) do t.w = t:Need() sum = sum + t.w end
    local n = #group - 1
    local gap = T.gap
    -- too long even at the closest gap ("Friends & Foes", 3.10.6): give up the art's spare width, then the padding
    for pad = T.pad, T.minPad, -1 do
        for _, t in ipairs(group) do
            local over = sum + n * T.minGap - (span[2] - span[1])
            local cut = math.max(0, math.min(over, t.w - math.ceil(Book.Wpx(t.text) + 1 + 2 * pad)))
            t.w, sum = t.w - cut, sum - cut
        end
    end
    if n > 0 and sum + n * gap > span[2] - span[1] then
        gap = math.max(T.minGap, math.floor((span[2] - span[1] - sum) / n))
    end
    local total = sum + n * gap
    local x = fromLeft and group[1].x0 or (group[#group].x1 - total)
    x = math.max(span[1], math.min(x, span[2] - total))
    for _, t in ipairs(group) do
        t.x0, t.x1 = x, x + t.w
        x = x + t.w + gap
    end
end

-- Size every tab to its label and place the two groups (left and right of
-- the spine) between the corners and the title plate.
function Book.LayTabs(tabs)
    local L, R = {}, {}
    for _, t in ipairs(tabs) do
        if (t.x0 + t.x1) / 2 < A.book.spine then L[#L + 1] = t else R[#R + 1] = t end
    end
    LayGroup(L, A.tab.left, true)
    LayGroup(R, A.tab.right, false)
    for _, t in ipairs(tabs) do t:Lay(t.state or "off") end
end

-- state: "off", "hover" or "on" (chosen)
function Tab:Lay(state)
    local T, book = A.tab, self.book
    self.state = state
    local S = state == "on" and T.on or T[state]
    local piece = state == "on" and T.on[self.key] or S
    local grow = self.x1 - self.x0 - self.base
    -- the button: the chosen piece's rect at this width; clicks on the visible tab
    local on, hit = T.on[self.key], S.hit or T.hit
    local bx0, by0, bx1 = self.x0 + on.at[1], on.at[2], self.x0 + on.at[1] + on.w + grow
    Book.Box(self, bx0, by0, bx1, by0 + on.h, book)
    self:SetHitRectInsets((self.x0 - bx0) / 1.2, (bx1 - self.x1) / 1.2, (hit[1] - by0) / 1.2,
        (by0 + on.h - hit[2]) / 1.2)
    -- unchosen tabs are cut at the cover's top edge (y 45), so they read as
    -- tucked behind it; the chosen one runs down over the cover, under the
    -- corners' gold and the plate (Book.Corners)
    local lv = book:GetFrameLevel()
    self:SetFrameLevel(lv + (state == "on" and 2 or 1))
    Slice3(self.art, piece, T.cap, self.x0 + piece.at[1], piece.at[2], piece.w + grow, book, 1)
    Book.Color(self.text, S.label)
    if S.shadow then Book.Shadow(self.text, S.shadow) else self.text:SetShadowOffset(0, 0) end
    Book.Put(self.text, (self.x0 + self.x1) / 2, S.base, "m", book)
end

-- The frame over the chosen tab: the book's top corners' gold, the title
-- plate and the close button go on it.
function Book.Corners(book)
    local over = CreateFrame("Frame", nil, book)
    over:SetAllPoints(book)
    over:SetFrameLevel(book:GetFrameLevel() + 3)
    for _, k in ipairs({ "cornerTL", "cornerTR" }) do
        Book.Place(Book.Tex(over, "ARTWORK"), A[k], 0, 0, book)
    end
    return over
end

-- The cast close button (normal, pushed, highlight). onClick() on a click.
function Book.Close(parent, book, onClick)
    local X = A.close
    local b = CreateFrame("Button", nil, parent)
    local bx = X.box
    Book.Box(b, bx[1], bx[2], bx[3], bx[4], book)
    b.normal = Book.Tex(b, "ARTWORK")
    b.pushed = Book.Tex(b, "ARTWORK", 1)
    b.hl = Book.Tex(b, "HIGHLIGHT")
    Book.Place(b.normal, X.normal, bx[1], bx[2], book)
    Book.Place(b.pushed, X.pushed, bx[1], bx[2], book)
    Book.Place(b.hl, X.highlight, bx[1], bx[2], book)
    b.pushed:Hide()
    b:SetScript("OnMouseDown", function() b.pushed:Show() b.normal:Hide() end)
    b:SetScript("OnMouseUp", function() b.pushed:Hide() b.normal:Show() end)
    b:SetScript("OnClick", function() onClick() end)
    return b
end

---------------------------------------------------------------------------
-- The row button: the game's red button at row size, for a yes or no inside
-- a list (a grudge offered, an ally asking). Joe, 2026-12-15: one button for
-- this everywhere. b:Set(label, x1, y) puts its right edge at x1 on
-- baseline y, and returns its left edge. Put it on the row's
-- second line: a name can be as wide as the row (17 of 69 real names ran into
-- buttons set beside them), a place can't.
---------------------------------------------------------------------------

function Book.RowButton(parent, onClick, rel, ox, oy)
    local R = A.rowButton
    local b = CreateFrame("Button", nil, parent, A.button.template)
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints(b)
    over:SetFrameLevel(b:GetFrameLevel() + 2)
    b.label = Book.Str(over, "friz", R.px, { 255, 209, 0 })
    Book.Shadow(b.label)
    b:SetScript("OnClick", function(self) onClick(self) end)
    function b:Set(label, x1, y)
        Book.Set(self.label, label)
        local w = math.max(R.min, math.ceil(Book.Wpx(self.label) + R.pad))
        local x0, y0 = x1 - w, y - R.rise
        Book.Box(self, x0, y0, x1, y0 + R.h, rel, ox, oy)
        Book.Put(self.label, x0 + w / 2, y0 + R.h / 2 + 5, "m", rel, ox, oy)
        self:Show()
        return x0
    end
    return b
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
-- The row's outer ends sit on the content margin (style guide 6d): the
-- roundels' discs touch SAFE's outer sides, the left page's buttons start
-- there, and the right page's end there at most (btnEnd). The right page's
-- buttons start on its cards' edge (SAFE.R[1], 590) and the count centres
-- on the page axis (793), which the etching is centred on (art director).

function Book.Row()
    local R = A.row
    local l, r = SAFE.L[1] + R.pad, SAFE.R[3] - R.pad
    return { cy = G.row, prev = l + R.disc, next = r - R.disc, ctl = R.ctl, count = (SAFE.R[1] + SAFE.R[3]) / 2,
        base = G.row + R.base, btnL = l, btnR = SAFE.R[1], btnEndL = SAFE.L[3], btnEnd = r }
end

-- A page-turn roundel and its destination: side "prev" (the left page's
-- outer corner) or "next". b:Set(label, enabled) shows it; b:Hide() hides
-- it. Disabled: the roundel's disabled art, the label faded, no click.
local Arrow = {}
function Foot:Arrow(side, onClick)
    local b = CreateFrame("Button", nil, self.frame)
    for k, v in pairs(Arrow) do b[k] = v end
    b.side, b.foot = side, self
    b.arrow = Book.Tex(b, "ARTWORK")
    b.label = Book.Text(b, "label")
    -- 3.10 (Joe, 2026-12-18 01:08Z): no page-turn animation anywhere in the book
    b:SetScript("OnClick", function(self)
        if self.on and onClick then onClick(self) end
    end)
    b:SetScript("OnEnter", function(self) if self.on then self:Paint("hover") end end)
    b:SetScript("OnLeave", function(self) self:Paint(self.on and "normal" or "disabled") end)
    Book.Hover.Words(b, b.label, { on = function() return b.on end })
    self[side] = b
    return b
end

function Arrow:Paint(how)
    local row = Book.Row()
    local x = self.side == "prev" and row.prev or row.next
    Book.Place(self.arrow, A.arrow[self.side][how], x, row.cy, self.foot.frame)
    Book.Color(self.label, how == "hover" and Book.RUBRIC or how == "normal" and Book.INK or Book.FADED)
end

function Arrow:Set(label, enabled)
    local on = enabled ~= false
    self.on = on
    Book.Set(self.label, label or "")
    if on then self:Enable() else self:Disable() end
    self:Show()
    local row, R, r = Book.Row(), A.row, A.arrow.r
    local x = self.side == "prev" and row.prev or row.next
    local w = Book.Wpx(self.label)
    local bx0, bx1
    if self.side == "prev" then
        bx0, bx1 = x - r - 2, x + R.dx + w + 4
        Book.Put(self.label, x + R.dx, row.base, "l", self.foot.frame)
    else
        bx0, bx1 = x - R.dx - w - 4, x + r + 2
        Book.Put(self.label, x - R.dx, row.base, "r", self.foot.frame)
    end
    Book.Box(self, bx0, row.cy - 15, bx1, row.cy + 15, self.foot.frame)
    self:Paint(on and "normal" or "disabled")
end

-- The check box in the control slot. q:Set(label, checked) shows it.
local Check = {}
function Foot:Check(onClick, tip)
    local q = CreateFrame("Button", nil, self.frame)
    for k, v in pairs(Check) do q[k] = v end
    q.foot = self
    q.box = Book.Tex(q, "ARTWORK")
    q.check = Book.Tex(q, "OVERLAY")
    q.label = Book.Text(q, "label")
    q:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    q:SetScript("OnEnter", function(self)
        self:Paint(true)
        if tip then tip(self) end
    end)
    q:SetScript("OnLeave", function(self)
        self:Paint(false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    self.control = q
    return q
end

function Check:Paint(hover)
    Book.Place(self.box, hover and A.check.hover or A.check.normal, self.bx, self.by, self.foot.frame)
    Book.Color(self.label, hover and Book.RUBRIC or Book.INK)
end

-- x0: the box's left edge, when the control slot holds something else
function Check:Set(label, checked, x0)
    Book.Set(self.label, label or "")
    self.check:SetShown(checked and true or false)
    self:Show()
    local row, s = Book.Row(), A.check.size
    local w = Book.Wpx(self.label) + 26
    local x = x0 or math.floor(row.ctl - w / 2)
    self.bx, self.by = x, row.cy - s / 2
    Book.Box(self, x, row.cy - 15, x + w, row.cy + 15, self.foot.frame)
    self:Paint(false)
    Book.Place(self.check, A.check.tick, self.bx, self.by, self.foot.frame)
    Book.Put(self.label, x + 26, row.base, "l", self.foot.frame)
end

-- The view tabs (3.9.0, Joe's pick "A", 2026-12-16; they replace the T1
-- segmented switch, which Joe found "jank"): bookmark tabs hanging under
-- the book, the top tabs' own art turned upside down, like the game's
-- Character frame tabs. sw:Set(labels, chosen, dead, breaks) with chosen
-- the tab that's up (or nil), dead the tabs that don't apply (a number, or
-- a set { [i] = true }) and breaks a set of indices a wider gap follows
-- ({ [2] = true }: two groups). onPick(i) when another tab is clicked;
-- tips[i](owner) its tooltip. Under the book the row is centred on
-- A.vtab.cx (the spine); with two groups, the gap between them is; sw.at = { x, top, rel } hangs it from a rule on a page instead
-- (x its centre). ctl is kept for callers and no longer used.
-- Every tab in a group is as wide as the group's widest bold label plus
-- `pad` each side, so the row doesn't shift when the choice changes and keeps
-- the chapter tabs' even rhythm (Joe: the label needs room in its tab; test9:
-- word-sized tabs made the spacing feel awkward).
A.vtab = {
    cx = 546, top = 731, pad = 22, min = 70, gap = 8, group = 24, spine = 68, px = 17, ruleOut = 10, bleed = 6, footK = 0.7,
    shade = { col = { 0.04, 0.01, 0 }, alpha = 0.85, onAlpha = 0.55, h = 7, tuck = 3 },
    pageShade = { col = { 0.04, 0.01, 0 }, alpha = 0.85, onAlpha = 0, h = 5, tuck = 2 }, ruleAlpha = 0.45,
    off = { piece = A.tab.off, dy = -2, base = 17, pageDy = 0, pageBase = 15 },
    hover = { piece = A.tab.hover, dy = -2, base = 19, pageDy = 0, pageBase = 16 },
    -- under the book the chosen tab hangs from the cover's lip like the rest
    -- and stands about 8 px proud of them, as the chapter tabs do
    on = { piece = A.tab.on.dungeons, rows = 40, dy = -2, base = 19, pageRows = 36, pageDy = -2, pageBase = 15 },
    dead = { 0.55, 0.52, 0.5 }, deadLabel = { 120, 106, 82 },
}
-- side tabs (stylist, Joe 2026-12-16): each side's tab dyed in its faction's
-- colour over the tab's gilt, halfway between the game's battleground tabs
-- and the Chronicle's own
-- the game's battleground faction tab faces (Alliance blue, Horde red), laid
-- over the tab's face at dyeMix; an unchosen tab's colour darkened like its art
-- (art director: Alliance toward the game's blue, off violet; Horde a deeper
-- blood red, so the pair matches in weight)
A.vtab.dye = { Alliance = { 0.08, 0.29, 0.70 }, Horde = { 0.50, 0.05, 0.05 } }
A.vtab.dyeMix, A.vtab.dyeOff, A.vtab.dyeInset = 0.7, 0.45, { 4, 1, 5 }   -- inset: sides, top, bottom (unscaled px)
local Switch = {}
Switch.__index = Switch

-- Slice3 of p turned upside down, only rows 0..rows of the piece, drawn at
-- scale k (caps and height k times the art's).
local function Slice3Flip(ts, p, cap, x, y, w, rows, rel, k, room, extra)
    k = k or 1
    x, w = math.floor(x + 0.5), math.floor(w + 0.5)
    -- room: in a narrow tab (a row of six in Settings) the caps are drawn
    -- narrower so the label keeps 4 px of face each side
    local h, c = rows or p.h, math.max(6, math.min(cap * k, math.floor((w - (room or 0)) / 2)))
    local mid, pm = math.max(0, w - 2 * c), p.w - 2 * cap
    local function Cut(t, sx, sw, x0, x1)
        t:SetTexture(p.file)
        t:SetTexCoord((p.x + sx) / p.sw, (p.x + sx + sw) / p.sw, (p.y + h) / p.sh, (p.y) / p.sh)
        t:SetBlendMode("BLEND")
        Book.Box(t, x0, y, x1, y + h * k + (extra or 0), rel)
    end
    local sw = math.min(pm - 1, mid / k)
    Cut(ts[1], 0, cap, x, x + c)
    Cut(ts[2], cap + (pm - sw) / 2, sw, x + c - 1, x + c + mid + 1)
    Cut(ts[3], p.w - cap, cap, x + c + mid, x + w)
end

-- One hanging tab's art and label (the view tabs, and the plaques in
-- Settings and on the Battlegrounds pages): ts three textures, label a bold
-- string (Book.Bold); how "on", "off", "hover" or "dead"; x, w its span,
-- top the edge it hangs from; k its scale; onPage: hung from a printed rule
-- (the chosen tab starts at the rule, not over the book's cover).
function Book.HangTab(ts, label, how, x, top, w, rel, k, onPage)
    local V = A.vtab
    -- a hanging tab's label: the spacing check judges it on its tab (S7),
    -- not on the card or book edge it hangs from
    label.btab = true
    k = k or 1
    local S = V[how == "dead" and "off" or how]
    -- on a page every tab hangs from just under the rule; the chosen one
    -- starts over it, so the rule runs into its face with no line between
    local dy = onPage and S.pageDy or S.dy
    local rows = (onPage and how == "on") and V.on.pageRows or S.rows
    -- under the book the art is drawn V.bleed wider than the box each side,
    -- over its clear margin, so tabs V.gap apart look as close as the chapter
    -- tabs (Joe, test9). On a page the small tabs keep the approved spacing.
    local o = onPage and 0 or math.floor(V.bleed * k + 0.5)
    -- every hanging tab starts a few px up, behind what it hangs from, which
    -- is drawn back over its top and shades it, so it reads as coming out
    -- from under it, as the chapter tabs go in under the cover's top edge
    -- (Joe, test9: the flat cut where the rim met the book looked pasted on;
    -- "apply fix to all tabs"; style guide 6a). Under the book that's the
    -- cover's own edge (its art, Book.Parchment). On a page a tab hangs only
    -- from the foot of the table card it switches (6c, 6g): the card's own
    -- foot (its paper, low line and edge) is drawn back over the unchosen
    -- tabs' tops; the chosen tab's face is the card's own paper, run down
    -- from inside the card, so the two are one sheet (Joe, 23:30Z: "don't
    -- look like they naturally feed into the table", "the fill color seems
    -- to be brown").
    local CD = V.card
    local S2 = onPage and CD or V.shade
    local tuck = ts.shade and S2.tuck or 0
    local y0 = onPage and top - tuck or top + dy * k - tuck
    -- (drawn `tuck` px taller, so its foot and label stay where they were)
    -- on a card the unchosen tabs wear the lit (hover) art toned down: the
    -- plain art, flipped and shaded by the card, read near black against
    -- the paper (Joe, 23:54Z: "make them slightly more red")
    local piece, ink = S.piece, how == "dead" and V.dead or { 1, 1, 1 }
    if onPage and (how == "off" or how == "dead") then
        piece, rows = A.tab.hover, A.tab.off.h
        local t = V.card.offTint
        ink = { ink[1] * t[1], ink[2] * t[2], ink[3] * t[3] }
    end
    Slice3Flip(ts, piece, A.tab.cap, x - o, y0, w + 2 * o, rows, rel, k, Book.Wpx(label) + 8 + 2 * o, tuck)
    local c = ink
    for _, t in ipairs(ts) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    local sh, lip = ts.shade, ts.lip
    if sh then
        local x0, x1 = x - o, x + w + o
        if onPage and not ts.low then
            local p = ts[1]:GetParent()
            ts.low = p:CreateTexture(nil, "ARTWORK", nil, 4)
            ts.edge = p:CreateTexture(nil, "ARTWORK", nil, 4)
        end
        if ts.low then ts.low:SetShown(onPage and how ~= "on") ts.edge:SetShown(onPage and how ~= "on") end
        lip:Show()
        lip:SetAlpha(1)
        lip:SetVertexColor(1, 1, 1, 1)
        if onPage and how == "on" then
            -- the chosen tab: the card's paper from inside the card down
            -- over the tab's field, inside its rim (the art's field starts
            -- CD.field px in from its sides and its rounded end)
            local f = CD.field * k
            local fy1 = y0 + rows * k + tuck - f
            Book.Parchment(lip, x0 + f, top - CD.join, x1 - f, fy1, (Book.RAISED.grain or 0))
            Book.Box(lip, x0 + f, top - CD.join, x1 - f, fy1, rel)
        elseif onPage then
            -- the card's foot over the tab's top: its paper, low line, edge
            local R = Book.RAISED
            Book.Parchment(lip, x0, top - tuck, x1, top, (R.grain or 0))
            Book.Box(lip, x0, top - tuck, x1, top, rel)
            ts.low:SetColorTexture(R.low[1] / 255, R.low[2] / 255, R.low[3] / 255, R.lowA)
            Book.Box(ts.low, x0, top - 2, x1, top - 1, rel)
            ts.edge:SetColorTexture(R.edge[1] / 255, R.edge[2] / 255, R.edge[3] / 255, R.edgeA)
            Book.Box(ts.edge, x0, top - 1, x1, top, rel)
            ts.low.bsoft, ts.edge.bsoft = true, true
        else
            Book.Parchment(lip, x0, top - S2.tuck - 2, x1, top)
            Book.Box(lip, x0, top - S2.tuck - 2, x1, top, rel)
        end
        local a = how == "on" and S2.onAlpha or S2.alpha
        sh:SetShown(a > 0)
        sh:SetColorTexture(1, 1, 1, 1)
        sh:SetGradient("VERTICAL", CreateColor(S2.col[1], S2.col[2], S2.col[3], 0),
            CreateColor(S2.col[1], S2.col[2], S2.col[3], a))
        Book.Box(sh, x0, top, x1, top + S2.h, rel)
        sh.bsoft, lip.bsoft = true, true   -- the edge it hangs from and a soft shadow: no overlap
    end
    local T = how == "on" and A.tab.on or A.tab[how == "dead" and "off" or how]
    Book.Color(label, how == "dead" and V.deadLabel or T.label)
    if T.shadow and how ~= "dead" then Book.Shadow(label, T.shadow) else label:SetShadowOffset(0, 0) end
    local base = onPage and S.pageBase or S.base
    -- where the word rests: the etching reads it there, so a hover's 1 px dip
    -- doesn't lay the page's etching again (Etch.lua, TextRect)
    label.brest = onPage and how == "hover" and top + V.off.pageBase * k or nil
    Book.Put(label, x + w / 2, top + base * k, "m", rel)
end
-- A tab hung from a table card's foot (6c, 6g): tuck, its top that far up
-- under the card's foot; the unchosen tabs' shadow from it (6a: 85%, gone
-- 7 px down); field, where the chosen art's face starts inside its rim, in
-- art px; join, how far up into the card the chosen tab's paper starts.
A.vtab.card = { tuck = 3, col = { 0.04, 0.01, 0 }, alpha = 0.85, onAlpha = 0, h = 7, field = 16, join = 6, inset = 16, offTint = { 0.80, 0.58, 0.52 }, minPad = 10 }  -- minPad: the least air each side of a squeezed label (unscaled px)

local function Half(sw, f, i, onPick, tips)
    local h = CreateFrame("Button", nil, f)
    h.i = i
    h.art = { Book.Tex(h, "ARTWORK", 1), Book.Tex(h, "ARTWORK"), Book.Tex(h, "ARTWORK", 1) }
    h.art.shade = Book.Tex(h, "ARTWORK", 2)
    h.art.lip = Book.Tex(h, "ARTWORK", 3)
    h.label = Book.Bold(Book.Str(h, "friz", A.vtab.px, A.tab.off.label, "OVERLAY"))
    h:SetScript("OnClick", function() if h.how == "off" and onPick then onPick(i) end end)
    -- a grey tab doesn't light, but it says why it's grey
    if h.SetMotionScriptsWhileDisabled then h:SetMotionScriptsWhileDisabled(true) end
    h:SetScript("OnEnter", function(self)
        if h.how ~= "off" and h.how ~= "dead" then return end
        if h.how == "off" then sw:Paint(h, "hover") end
        if tips and tips[i] then tips[i](self) end
    end)
    h:SetScript("OnLeave", function()
        if h.how == "off" then sw:Paint(h, "off") end
        if GameTooltip then GameTooltip:Hide() end
    end)
    sw.halves[i] = h
    return h
end
-- n: tabs to make now. ctl: unused (the T1 switch's slot centre).
function Foot:Switch(onPick, tips, n, ctl)
    -- k: under the book the tabs are drawn smaller than the chapter tabs, so
    -- they read as a view of the chapter, not as more chapters (Joe, test9)
    local sw = setmetatable({ foot = self, halves = {}, onPick = onPick, tips = tips, k = A.vtab.footK }, Switch)
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetAllPoints(self.frame)
    f.btabs = true
    sw.frame = f
    for i = 1, n or 2 do Half(sw, f, i, onPick, tips) end
    return sw
end

-- A tab's look: "on" (up, joined to the book), "off", "hover" or "dead".
function Switch:Paint(h, how)
    local top = self.at and self.at[2] or A.vtab.top
    local rel = self.at and self.at[3] or self.foot.frame
    Book.HangTab(h.art, h.label, how, h.x0, top, h.w, rel, self.k, self.at ~= nil)
    -- Horde and Alliance flavour (stylist, Joe 2026-12-16): a side's tab is
    -- dyed in its faction's colour, as the game's battleground tabs are, but
    -- kept in the Chronicle's own tab art (no badge: "too noisy")
    -- (art director, 6j): half the game's faction colour blended into the
    -- tab's face only; the gold rim and the label stay exactly as they are
    local side = self.sides and h.side or nil
    if h.dye then h.dye:SetShown(side ~= nil) end
    if side then
        local F = A.vtab.dye[side]
        local lit = how == "on" or how == "hover"
        local v = lit and 1 or A.vtab.dyeOff
        h.dye = h.dye or h:CreateTexture(nil, "ARTWORK", nil, 1)
        h.dye:SetColorTexture(F[1] * v, F[2] * v, F[3] * v, A.vtab.dyeMix)
        local top = self.at and self.at[2] or A.vtab.top
        local rel = self.at and self.at[3] or self.foot.frame
        local I = A.vtab.dyeInset
        local k = self.k or 1
        Book.Box(h.dye, h.x0 + I[1], top + I[2] * k, h.x0 + h.w - I[1], top + (28 - I[3]) * k, rel)
        h.dye.bsoft = true
        h.dye:Show()
    end
    -- the chosen tab over its neighbours and the book's edge
    h:SetFrameLevel(self.frame:GetFrameLevel() + (how == "on" and 2 or 1))
end

function Switch:Set(labels, chosen, dead, breaks)
    local V, k = A.vtab, self.k or 1
    local px = math.floor(V.px * k + 0.5)
    local deadSet = type(dead) == "table" and dead or { [dead or 0] = true }
    breaks = breaks or {}
    -- 3.10 ribbons: under the book every row splits at the spine, where the
    -- ribbon markers hang; a row of one group breaks after its first half
    if not self.at and #labels >= 2 then
        local one = true
        for i = 1, #labels - 1 do if breaks[i] then one = false end end
        if one then
            local b = {}
            for i, v in pairs(breaks) do b[i] = v end
            b[math.floor(#labels / 2)] = true
            breaks = b
        end
    end
    -- the tabs of a group (between breaks) are one width, as the chapter tabs
    -- are (Joe, test9: tabs sized to their words made the row's rhythm
    -- awkward): the group's widest label plus pad each side, at least V.min.
    -- Per group, not per row, so short words don't become empty slabs.
    local ws, total, first = {}, 0, 1
    local least = {}   -- a group's widest label with V.card.minPad each side
    for i = 1, #labels do
        if breaks[i] or i == #labels then
            local wide, lw = math.floor(V.min * k), 0
            for j = first, i do
                lw = math.max(lw, Book.Measure("friz", px, labels[j]))
                wide = math.max(wide, math.ceil(lw + 2 + 2 * V.pad * k))
            end
            for j = first, i do ws[j], least[j] = wide, math.ceil(lw + 2 + 2 * V.card.minPad * k) end
            first = i + 1
        end
    end
    -- hung from a card, the row keeps V.card.inset clear of the card's right
    -- edge as well as its left (6g). Joe, test14: with the game's Friz the
    -- Tally's "People" ran onto the card's right border. Too wide, the tabs
    -- give up padding evenly, never below their label plus V.card.minPad.
    -- The card's right edge: sw.at[5], else the card is centred on sw.at[1].
    if self.at and self.at[4] then
        local right = self.at[5] or (2 * self.at[1] - self.at[4])
        local room, span = right - self.at[4] - 2 * V.card.inset, 0
        for i = 1, #labels do
            span = span + ws[i] + (i < #labels and math.floor((breaks[i] and V.group or V.gap) * k) or 0)
        end
        if span > room then
            local cut = math.ceil((span - room) / #labels)
            for i = 1, #labels do ws[i] = math.max(least[i], ws[i] - cut) end
        end
    end
    -- each tab's left edge: the row centred on cx; under the book a row of
    -- two groups is split by the spine instead, one group each
    -- side, the gap between them centred on it (Joe, test9: the binding
    -- splits yours from the circles)
    local groups, g = { { first = 1, w = 0 } }, nil
    for i = 1, #labels do
        g = groups[#groups]
        g.w = g.w + ws[i] + ((i < #labels and not breaks[i]) and math.floor(V.gap * k) or 0)
        if breaks[i] and i < #labels then groups[#groups + 1] = { first = i + 1, w = 0 } end
    end
    for i = 1, #labels do
        total = total + ws[i] + (i < #labels and math.floor((breaks[i] and V.group or V.gap) * k) or 0)
    end
    local xs = {}
    local split = not self.at and #groups == 2
    local x = math.floor((self.at and self.at[1] or V.cx) - total / 2)
    -- hung from a card (sw.at[4]: the card's left edge), the row starts
    -- V.card.inset px in from it, as the chapter tabs start in from the
    -- cover's corner (art director, 6g), rather than centred
    if self.at and self.at[4] then x = self.at[4] + V.card.inset end
    for gi, G in ipairs(groups) do
        -- split: the gap between the groups centred on the spine
        if split then
            -- the gap the ribbons hang in: 8 px clear of each (S4)
            local half = math.floor((V.spine or V.group) * k / 2)
            x = gi == 1 and V.cx - half - G.w or V.cx + half
        end
        local last = groups[gi + 1] and groups[gi + 1].first - 1 or #labels
        for i = G.first, last do
            xs[i] = x
            x = x + ws[i] + math.floor((i == last and V.group or V.gap) * k)
        end
    end
    x = xs[1]
    total = xs[#labels] + ws[#labels] - x
    local top = self.at and self.at[2] or V.top
    local rel = self.at and self.at[3] or self.foot.frame
    self.span = { x, x + total, top, top + 28 * k }
    if self.at then
        -- (no printed rule: on a page tabs hang only from a card's foot, 6g)
        if self.rule then self.rule:Hide() end
    end
    for i = 1, math.max(#labels, #self.halves) do
        local h = self.halves[i] or Half(self, self.frame, i, self.onPick, self.tips)
        h:SetShown(labels[i] ~= nil)
        if labels[i] then
            local how = deadSet[i] and "dead" or (i == chosen and "on" or "off")
            x = xs[i]
            h.how, h.x0, h.w = how, x, ws[i]
            -- the button: the tab's face below the edge it hangs from
            Book.Box(h, x, top, x + ws[i], top + 28 * k, rel)
            if k ~= 1 then
                Book.Face(h.label, "friz", px)
            end
            Book.Set(h.label, labels[i])
            h.side = (self.sides and Book.IsSide(labels[i])) and labels[i] or nil
            self:Paint(h, how)
            h:EnableMouse(how == "off" or how == "dead" and self.tips and self.tips[i] ~= nil or false)
            if how == "dead" then h:Disable() else h:Enable() end
        end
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
    b.lw = Book.Measure("friz", B.px, label)
    b.bw = math.max(B.min, math.floor(b.lw + B.pad))
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    if tip then
        b:SetScript("OnEnter", function(self) tip(self) end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    self.buttons[#self.buttons + 1] = b
    return b
end

-- The way home (3.9.x, Joe 2026-12-17: the Ledger's red italic "Contents"
-- after the count didn't read as a way back, and the BG pages had none):
-- a deep page of a chapter with an index carries the game's red button,
-- named for that index, first on the right page. The count keeps the row's
-- air from it (:Lay). Shown on every page but the index, even where the
-- left arrow goes home too (Joe: "< The Dungeons" alone wasn't enough).
function Foot:Home(label, onClick, tip)
    local b = self:Button(label, onClick, "right", tip)
    self.home = b
    return b
end

-- The air between two pieces of the row (docs/visual-language.md 3a):
-- 3.9.0, Joe's shot 2026-12-16: "show 22 quiet" ran into "campaign 29 of 29"
-- (Friz is wider in game than in the renders).
A.row.air = 16

-- Lays out the shown buttons, then keeps the count clear of whatever shares
-- the right page with it. Call after setting the row's pieces.
function Foot:Lay()
    local row, B = Book.Row(), A.button
    local x = { left = row.btnL, right = row.btnR }
    local y0 = row.cy - math.floor(B.h / 2)
    -- each page's shown buttons, and how wide they'd run at their own widths
    local on, w = { left = {}, right = {} }, { left = 0, right = 0 }
    for _, b in ipairs(self.buttons) do
        if b:IsShown() then
            -- measured from the label it has now (pages relabel: Move to
            -- Horde / Alliance, Share / Remove)
            b.lw = Book.Measure("friz", B.px, b:GetText() or "")
            b.bw = math.max(B.min, math.floor(b.lw + B.pad))
            local g = on[b.page]
            g[#g + 1] = b
            w[b.page] = w[b.page] + b.bw + (#g > 1 and B.gap or 0)
        end
    end
    -- style guide 6d: a page's buttons end inside the etched margin. A row
    -- that would run past its end first slides back toward the spine (the
    -- right page) or gives up padding, never below the label plus `B.inset`
    -- a side (spacing S7).
    local stop = { left = row.btnEndL, right = row.btnEnd }
    for page, g in pairs(on) do
        local over = x[page] + w[page] - stop[page]
        if over > 0 and page == "right" then
            local back = math.min(over, row.btnR - (G.spine + B.spineMin))
            x[page], over = x[page] - back, over - back
        end
        local squeeze = {}
        if over > 0 then
            local slack = 0
            for i, b in ipairs(g) do
                squeeze[i] = math.max(0, b.bw - (b.lw + 2 * B.inset))
                slack = slack + squeeze[i]
            end
            local k = slack > 0 and math.min(1, over / slack) or 0
            for i in ipairs(g) do squeeze[i] = math.ceil(squeeze[i] * k) end
        end
        for i, b in ipairs(g) do
            local at, bw = x[page], b.bw - (squeeze[i] or 0)
            Book.Box(b, at, y0, at + bw, y0 + B.h, self.frame)
            x[page] = at + bw + B.gap
        end
    end
    -- the count: centred on the right page unless that runs it into a
    -- control or the buttons there; then it moves right, keeping the air
    local fs = self.count
    if fs and fs:IsShown() then
        local w, air = Book.Wpx(fs), A.row.air
        local left = x.right > row.btnR and (x.right - B.gap) or nil
        local q = self.control
        if q and q:IsShown() and q.bx and q.bx > G.spine then
            left = math.max(left or 0, q.bx + 26 + Book.Wpx(q.label))
        end
        local cx = row.count
        -- 4 px over the air, as for the next arrow: the measured advance runs short of the ink at the game's
        -- Friz ("show 22 quiet rides" sat 13 px from the count)
        if left and cx - w / 2 < left + air + 4 then cx = math.ceil(left + air + 4 + w / 2) end
        -- 3.9.0: centred on the 793 axis, a long count ("page 1 of 8") can reach the next arrow's
        -- label, which the 6d inset moved toward the spine; then it moves left, keeping the air (S5)
        local n = self.next
        if n and n:IsShown() and (n.label:GetText() or "") ~= "" then
            local right = row.next - A.row.dx - Book.Wpx(n.label)
            -- 4 px over the air: the measured advance runs short of the ink at the game's Friz (PC run, 14 px)
            if cx + w / 2 > right - air - 4 then cx = math.floor(right - air - 4 - w / 2) end
        end
        -- squeezed from both sides: the page can swap a shorter control label and lay again (:Crowded())
        self.crowded = left ~= nil and cx - w / 2 < left + air + 4
        Book.Put(fs, cx, row.base, "m", self.frame)
    end
end

---------------------------------------------------------------------------
-- The raised card (cardstock)
---------------------------------------------------------------------------

-- A raised card (Joe, 2026-12-15: the cards should look "like they're
-- sitting on top of the page a bit more, so they look distinct and
-- clickable"; the won-with box and the match list too): a face a shade
-- paler than the page with a dark edge and a light lip at its top and left,
-- casting the book's sheet shadow (Art/book/sheet-shadow.tga, shipped since
-- 3.8.5 and unused until now) down and right. Hover lifts it: the shadow
-- falls further and the edge turns rubric. Not for anything that can't be
-- pressed or scrolled: a page to come keeps the flat printed frame.
-- 3.9.0 (Joe, 2026-12-16: "the same Battleground sort of cardstock ...
-- everywhere else in the Chronicle"): moved here from ChronBattle.lua so
-- every page can use it; Book.Sheet lays it under every table.
-- The look as data, so renders can set options side by side (Joe,
-- 2026-12-15: the first colours, cream, "not great, at all... should feel
-- part of the book"). The face is the book's own paper (Book.Parchment, the
-- same pixels as the page under it), toned by `tone`: nil (the page itself,
-- lifted only by the shadow and edge), ADD (warmer by saturation, never
-- toward white) or MOD (a heavier, darker card stock). Edge and lip in the
-- book's inks and gilt.
-- The Chronicle's look (Joe, 2026-12-16): the page's own colour ("the
-- color's better"), the printed frame's double rule kept on the card ("we've
-- lost some of the royalness to the border"), and `grain` samples the paper
-- that many px higher so the card's fibres differ from the page under it
-- ("a slightly different texture on the card stock"); upside down read as a
-- gradient on the tall Grudges list. The Battlegrounds tab
-- shares it (BG.RAISED is this table, Joe 2026-12-16).
Book.RAISED = { style = "page", add = { 34, 18, 0 }, mod = { 226, 206, 178 }, warmth = 0, sheet = "page", sheetWarmth = 0, sheetStock = 0,
    frame = true, grain = 40, sheen = 0.06, clip = true,
    edge = { 77, 46, 18 }, edgeA = 0.85, lip = Book.GILT, lipA = 0.7, low = { 70, 40, 8 }, lowA = 0.45,
    shadow = { 2, 3 }, lift = { 4, 6 }, margin = 16, cut = 26, size = 64 }
local Raised = {}
Raised.__index = Raised
-- kind: "card" (default: Book.RAISED.style, Joe's C warmed) or "sheet" (a
-- box or list: Book.RAISED.sheet, lighter, Joe 2026-12-15: "the tables look
-- darker? The Arathi Basin card is good though").
function Book.Raised(parent, kind, look)
    local r = setmetatable({ sh = {}, edge = {}, kind = kind or "card", R = look }, Raised)
    for i = 1, 9 do
        local t = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetTexture(Book.ART .. "sheet-shadow")
        t.bsoft = true   -- a soft shadow: the page-margin check passes over it
        r.sh[i] = t
    end
    local R = look or Book.RAISED
    r.face = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
    r.face.bbox = r             -- a box for the spacing check (BookSpacing): its .rect
    r.tone = Book.Solid(parent, "BACKGROUND", R.add, 1, 3)
    r.warm = Book.Solid(parent, "BACKGROUND", R.add, 1, 4)
    r.sheen = Book.Solid(parent, "BACKGROUND", { 255, 255, 255 }, 1, 5)
    for i = 1, 4 do r.edge[i] = Book.Solid(parent, "BORDER", R.edge, R.edgeA, 3) end
    r.lipT, r.lipL = Book.Solid(parent, "BORDER", R.lip, R.lipA, 2), Book.Solid(parent, "BORDER", R.lip, R.lipA, 2)
    r.lowB, r.lowR = Book.Solid(parent, "BORDER", R.low, R.lowA, 2), Book.Solid(parent, "BORDER", R.low, R.lowA, 2)
    r.fit = {}
    -- under the card's edge, its well and its art (art never sits on art): the
    -- top of the card's own BACKGROUND, over the face, tone and sheen
    for i = 1, 4 do r.fit[i] = Book.Tex(parent, "BACKGROUND", 7) r.fit[i].bframe = true end
    return r
end

-- A card in a scrolling row (Pen:List): card.rel, card.ox, card.oy as
-- Book.Box takes them; its rect stays in the page's px at scroll 0.
function Raised:Box(t, x0, y0, x1, y1) Book.Box(t, x0, y0, x1, y1, self.rel, self.ox, self.oy) end

-- The hover flourish (A.fitting) at the corners of a lifted card.
function Raised:Fit(on, k)
    local C, r = A.fitting, self.rect
    local x0, y0, x1, y1 = r[1], r[2], r[3], r[4]
    local side = math.min(x1 - x0, y1 - y0)
    on = on and side >= C.min
    -- short cards (Settings, Dungeons tiles; Joe 2026-12-17: "isnt enabled on
    -- settings pages cards") take the small set: trefoil and one curl
    local n, row = C.px, side < C.small and 2 or C.reach[1] > side * C.share and 1 or 0
    local at = { { x0, y0 }, { x1 - n, y0 }, { x0, y1 - n }, { x1 - n, y1 - n } }
    for i = 1, 4 do
        local t = self.fit[i]
        if on then
            t:SetTexture(C.file)
            t:SetBlendMode("BLEND")
            local u0, v0 = (i - 1) * 2 * n / C.w, row * 2 * n / C.h
            t:SetTexCoord(u0, u0 + 2 * n / C.w, v0, v0 + 2 * n / C.h)
            self:Box(t, at[i][1], at[i][2], at[i][1] + n, at[i][2] + n)
            t:SetAlpha(k or 1)
        end
        t:SetShown(on and true or false)
    end
    self.fitOn = on and true or nil
end
-- A card's pose: where it lies and whether it's lifted. With motion on, a
-- card that rises or settles in place eases there (lift 80 ms, settle 60 ms)
-- instead of jumping (Joe picked B, 2026-12-17 05:03Z).
function Raised:Set(x0, y0, x1, y1, lifted)
    local M, was = Book.Motion, self.pose
    lifted = lifted and true or false
    self.pose = { x0, y0, x1, y1, lifted }
    if M and was and was[5] ~= lifted and M.On()
        and math.abs((was[1] + was[3]) - (x0 + x1)) < 24 and math.abs((was[2] + was[4]) - (y0 + y1)) < 24 then
        M.Run(self, lifted and M.T.lift or M.T.drop, function(p)
            if p >= 1 then self:Draw(x0, y0, x1, y1, lifted, lifted and 1 or 0) return end
            local e = M.Out(p)
            local function L(a, b) return a + (b - a) * e end
            self:Draw(L(was[1], x0), L(was[2], y0), L(was[3], x1), L(was[4], y1), lifted, lifted and e or 1 - e)
        end)
    else
        if M then M.Finish(self) end
        self:Draw(x0, y0, x1, y1, lifted, lifted and 1 or 0)
    end
end
-- k: how far lifted, 0 to 1 (the shadow's drop and the fleurons' ink)
function Raised:Draw(x0, y0, x1, y1, lifted, k)
    local R = self.R or Book.RAISED
    self.rect = { x0, y0, x1, y1 }
    local d = { R.shadow[1] + (R.lift[1] - R.shadow[1]) * k, R.shadow[2] + (R.lift[2] - R.shadow[2]) * k }
    local m, cut, n = R.margin, R.cut, R.size
    local sx0, sy0, sx1, sy1 = x0 + d[1] - m, y0 + d[2] - m, x1 + d[1] + m, y1 + d[2] + m
    local xs, ys = { sx0, sx0 + cut, sx1 - cut, sx1 }, { sy0, sy0 + cut, sy1 - cut, sy1 }
    local ts = { 0, cut / n, 1 - cut / n, 1 }
    for j = 1, 3 do
        for i = 1, 3 do
            local t = self.sh[(j - 1) * 3 + i]
            local a0, b0, a1, b1 = xs[i], ys[j], math.max(xs[i] + 0.01, xs[i + 1]), math.max(ys[j] + 0.01, ys[j + 1])
            local u0, v0, u1, v1 = ts[i], ts[j], ts[i + 1], ts[j + 1]
            -- R.clip: the shadow stops at the page's safe rect (the frayed
            -- edge, the spine's shadow), its texcoords cut to match; at the
            -- foot it runs on to the footer row, so a card that ends at the
            -- safe rect's foot still shows its shadow (Joe, 2026-12-16:
            -- Settings' card looked flat)
            if R.clip and not self.rel then      -- (a list's window cuts its own)
                local s = Book.SAFE[(x0 + x1) / 2 < G.spine and "L" or "R"]
                local c0, d0, c1, d1 = math.max(a0, s[1]), math.max(b0, s[2]), math.min(a1, s[3]), math.min(b1, Book.SAFE.FOOT[2])
                if c1 - c0 < 0.01 or d1 - d0 < 0.01 then
                    a0 = nil
                else
                    u0, u1 = u0 + (u1 - u0) * (c0 - a0) / (a1 - a0), u0 + (u1 - u0) * (c1 - a0) / (a1 - a0)
                    v0, v1 = v0 + (v1 - v0) * (d0 - b0) / (b1 - b0), v0 + (v1 - v0) * (d1 - b0) / (b1 - b0)
                    a0, b0, a1, b1 = c0, d0, c1, d1
                end
            end
            if a0 then
                t:SetTexCoord(u0, u1, v0, v1)
                self:Box(t, a0, b0, a1, b1)
                t:Show()
                t.cut = nil
            else
                t:Hide()
                t.cut = true
            end
        end
    end
    -- the face: the page's own paper over the shadow, then its tone
    -- the grain: paper sampled R.grain px higher, or lower near the page's
    -- head, never past the book's printed border (y 92 to 684, inner rule
    -- 4 px in) or the frayed edge: test4 sampled the cover above the My
    -- Lands list (Joe, 2026-12-16: "weird text placement")
    local d = R.grain or 0
    -- far down a list there's no page left to sample: round again from its top
    if self.rel then d = y0 - 200 - (y0 - 200) % 380 + d end
    if d ~= 0 and not self.rel then
        local top, foot = 100, 680
        if y0 + 1 - d < top then
            if y1 - 1 + d <= foot then d = -d else d = math.max(0, y0 + 1 - top) end
        end
    end
    Book.Parchment(self.face, x0 + 1, y0 + 1, x1 - 1, y1 - 1, d)
    self:Box(self.face, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
    local style = self.kind == "sheet" and R.sheet or R.style
    if style == "warm" or style == "toned" then
        local c = style == "warm" and R.add or R.mod
        -- a table's stock at part strength (Joe: "make the cardstock a bit
        -- more transparent... for the tables"): the MOD colour drawn toward
        -- white, which MOD leaves as it is
        if self.kind == "sheet" and style == "toned" then
            local k = R.sheetStock or 1
            c = { 255 - (255 - c[1]) * k, 255 - (255 - c[2]) * k, 255 - (255 - c[3]) * k }
        end
        self.tone:SetColorTexture(c[1] / 255, c[2] / 255, c[3] / 255, 1)
        self.tone:SetBlendMode(style == "warm" and "ADD" or "MOD")
        self:Box(self.tone, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
        self.tone:Show()
    else
        self.tone:Hide()
    end
    -- Joe's pick (2026-12-15): C, "with a little warming... not as much as
    -- B": the card stock, then B's warmth at `warmth` of its strength (ADD)
    local w = (style == "toned" or (self.kind == "sheet" and style == "page")) and
        (self.kind == "sheet" and (R.sheetWarmth or 0) or (R.warmth or 0)) or 0
    if w > 0 then
        local c = R.add
        self.warm:SetColorTexture(c[1] * w / 255, c[2] * w / 255, c[3] * w / 255, 1)
        self.warm:SetBlendMode("ADD")
        self:Box(self.warm, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
        self.warm:Show()
    else
        self.warm:Hide()
    end
    -- the sheen (Joe, 2026-12-16: "the highlight on top"): light added at
    -- the card's top, fading to nothing at its foot
    local sh = R.sheen or 0
    if sh > 0 then
        self.sheen:SetColorTexture(1, 1, 1, 1)
        self.sheen:SetBlendMode("ADD")
        self.sheen:SetGradient("VERTICAL", CreateColor(0, 0, 0, 1), CreateColor(sh, sh * 0.8, sh * 0.5, 1))
        self:Box(self.sheen, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
        self.sheen:Show()
    else
        self.sheen:Hide()
    end
    local e = self.edge
    self:Box(e[1], x0 + 1, y0, x1 - 1, y0 + 1)
    self:Box(e[2], x0 + 1, y1 - 1, x1 - 1, y1)
    self:Box(e[3], x0, y0 + 1, x0 + 1, y1 - 1)
    self:Box(e[4], x1 - 1, y0 + 1, x1, y1 - 1)
    self:Box(self.lipT, x0 + 1, y0 + 1, x1 - 2, y0 + 2)
    self:Box(self.lipL, x0 + 1, y0 + 2, x0 + 2, y1 - 2)
    self:Box(self.lowB, x0 + 2, y1 - 2, x1 - 1, y1 - 1)
    self:Box(self.lowR, x1 - 2, y0 + 2, x1 - 1, y1 - 2)
    -- edge and fleurons follow k, so they come and go with the lift
    local a, b = R.edge, Book.RUBRIC
    for _, t in ipairs(e) do
        t:SetColorTexture((a[1] + (b[1] - a[1]) * k) / 255, (a[2] + (b[2] - a[2]) * k) / 255, (a[3] + (b[3] - a[3]) * k) / 255,
            R.edgeA + (0.95 - R.edgeA) * k)
    end
    local lip, low = R.lip, R.low
    for _, t in ipairs({ self.lipT, self.lipL }) do t:SetColorTexture(lip[1] / 255, lip[2] / 255, lip[3] / 255, R.lipA) end
    for _, t in ipairs({ self.lowB, self.lowR }) do t:SetColorTexture(low[1] / 255, low[2] / 255, low[3] / 255, R.lowA) end
    for _, t in ipairs(e) do t:Show() end
    for _, t in ipairs({ self.face, self.lipT, self.lipL, self.lowB, self.lowR }) do t:Show() end
    self:Fit(k > 0.001, k)
    -- the page etching runs on under it (Etch.lua)
    if Book.EtchMark and not self.rel then Book.EtchMark(self, "raised", self.rect, self.face) end
end
function Raised:SetShown(on)
    if not on and Book.Motion then Book.Motion.jobs[self] = nil end
    for _, t in ipairs(self.sh) do t:SetShown(on and not t.cut) end
    for _, t in ipairs(self.edge) do t:SetShown(on) end
    for _, t in ipairs({ self.face, self.lipT, self.lipL, self.lowB, self.lowR }) do t:SetShown(on) end
    if not on then self.tone:Hide() self.warm:Hide() self.sheen:Hide() end
    for _, t in ipairs(self.fit) do t:SetShown(on and self.fitOn and true or false) end
end
-- Drawn at k with no motion of its own: Book.Hover drives it.
function Raised:Pose(x0, y0, x1, y1, k)
    if Book.Motion then Book.Motion.jobs[self] = nil end
    self.pose = { x0, y0, x1, y1, k > 0 }
    self:Draw(x0, y0, x1, y1, k > 0, k)
end
function Raised:Lift(on)
    local r = self.pose or self.rect
    if r then self:Set(r[1], r[2], r[3], r[4], on) end
end

---------------------------------------------------------------------------
-- The plate: the one mount for a chart, a map or a key (style guide 6i)
---------------------------------------------------------------------------

-- 3.9.0 (Joe, 2026-12-16 23:30Z: one cardstock, everywhere): a chart, map,
-- map key or legend is never printed on bare page paper. It sits on the same
-- raised sheet as every table (Book.Raised, Book.RAISED) with the printed
-- double rule (Book.Frame), as Book.Sheet lays it. The rule is in the kit:
--   * :Around(x0, y0, x1, y1) mounts the plate round what it holds, `pad`
--     clear on every side (Book.PLATE.pad, the 10 px of S3 plus the rule's
--     2), widened to sit symmetric on its page's axis (299 / 793, the
--     centres of Book.SAFE) and kept inside Book.FRAME.
--   * :Column(y0, y1) is a plate the width of its page's frame, for a chart
--     laid across the column; :Inner() is where its contents go.
-- A page declares what it holds; it never places a plate by hand.
Book.PLATE = { pad = 12 }
local Plate = {}
Plate.__index = Plate
function Book.Plate(parent, look)
    return setmetatable({ raised = Book.Raised(parent, "sheet", look), print = Book.Frame(parent), look = look }, Plate)
end
function Plate:Set(x0, y0, x1, y1)
    local L = self.look or Book.RAISED
    self.rect = { x0, y0, x1, y1 }
    self.raised:Set(x0, y0, x1, y1)
    self.print:Set(x0, y0, x1, y1)
    self.print:SetShown(L.frame and true or false)
    self.raised:SetShown(true)
    return self.rect
end
function Plate:Around(x0, y0, x1, y1, pad, side)
    pad = pad or Book.PLATE.pad
    side = side or ((x0 + x1) / 2 < G.spine and "L" or "R")
    local s = Book.FRAME[side]
    local ax = (SAFE[side][1] + SAFE[side][3]) / 2
    local half = math.ceil(math.max(ax - x0, x1 - ax) + pad)
    half = math.min(half, ax - s[1], s[3] - ax)
    return self:Set(ax - half, math.floor(y0 - pad), ax + half, math.ceil(y1 + pad))
end
function Plate:Column(y0, y1, side)
    local s = Book.FRAME[side]
    return self:Set(s[1], y0, s[3], y1)
end
function Plate:Inner(pad)
    pad = pad or Book.PLATE.pad
    local r = self.rect
    return { r[1] + pad, r[2] + pad, r[3] - pad, r[4] - pad }
end
function Plate:SetShown(on)
    local L = self.look or Book.RAISED
    self.raised:SetShown(on)
    self.print:SetShown(on and L.frame and true or false)
end


---------------------------------------------------------------------------
-- The book's motion (3.9.x; Joe picked B, "the turning leaf", at real
-- speed, 2026-12-17 05:03Z). A blank leaf of the book's own paper turns over
-- the spine when a page changes; a chapter tab riffles three leaves; a card
-- lifts smoothly under the mouse. Never in the reader's way: the new page is
-- drawn at once, under the leaf, and a click while a leaf is turning ends it
-- there and turns the next (Joe 05:03Z: "spam clicking pages"). Off in
-- Settings ("Animate the book"), everything changes at once, as before.
---------------------------------------------------------------------------

local M = {
    T = { lift = 0.08, drop = 0.06 },
    jobs = {},
}
Book.Motion = M

-- WARPATH_STILL: the test harness holds the book still (it drives no
-- OnUpdate); motion tests clear it and step the clock themselves.
-- 3.9.0 ships without the motion: Joe develops it in 3.10 (2026-12-17 19:33Z). The code stays;
-- LIVE turns it back on (and the "Turn pages and lift cards" setting with it). Sounds are not motion.
M.LIVE = true   -- 3.10: the cover and the card lift (no page turns)
function M.On() return M.LIVE and not WARPATH_STILL and not (ns.cfg and ns.cfg.animate == false) end
function M.Out(p) return 1 - (1 - p) ^ 3 end
function M.InOut(p) return 0.5 - 0.5 * math.cos(math.pi * p) end

local driver
local function Drive()
    if not driver then
        driver = CreateFrame("Frame")
        driver:SetScript("OnUpdate", function(_, dt)
            -- a slow frame (a page being drawn) holds a motion up; it doesn't skip part of it
            local late = (dt or 0) - 0.05
            if late > 0 then for _, j in pairs(M.jobs) do j.t0 = j.t0 + late end end
            M.Step(GetTime())
        end)
    end
    driver:Show()
end

-- Run fn(p) for p from 0 to 1 over dur seconds, under `key`; a new run on
-- the same key ends the old one first (fn(1)). Off: fn(1) at once.
function M.Run(key, dur, fn)
    M.Finish(key)
    if not M.On() or dur <= 0 then fn(1) return end
    M.jobs[key] = { t0 = GetTime(), dur = dur, fn = fn }
    fn(0)
    Drive()
end
function M.Finish(key)
    local j = M.jobs[key]
    if j then M.jobs[key] = nil j.fn(1) end
end
function M.FinishAll()
    local keys = {}
    for k in pairs(M.jobs) do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do M.Finish(k) end
end
function M.Busy(key) return M.jobs[key] ~= nil end
function M.Count() local n = 0 for _ in pairs(M.jobs) do n = n + 1 end return n end
function M.Step(t)
    local due, live = {}, {}
    for k, j in pairs(M.jobs) do
        local p = (t - j.t0) / j.dur
        if p >= 1 then due[#due + 1] = k else live[#live + 1] = { j, p } end
    end
    for _, k in ipairs(due) do M.Finish(k) end
    for _, l in ipairs(live) do l[1].fn(l[2]) end
    if driver and not next(M.jobs) then driver:Hide() end
end


-- Turn the page: swap() draws the new page, at once. 3.10 (Joe, 2026-12-18
-- 01:08Z: "scrap all page turning within the book, its just jank"): no leaf
-- passes over it, between chapters or inside one; the book's opening stays.
function M.Turn(book, dir, swap)
    M.Finish("turn")
    swap()
end

---------------------------------------------------------------------------
-- The closed cover (3.10 concept A, round 2): the reader's own first open
-- after an update or a first install shows the Chronicle shut, its front
-- board (Art/book/cover.tga; r13: composited from Joe's target image by
-- tools/composite.py, SOURCE/LICENCE PENDING, not for release until Joe confirms)
-- corners, a wrapped strap clasp) with the reader's name on the gilt-edged
-- label. It opens itself after a moment (a click opens it at once), onto
-- Welcome Back. Never on an ordinary open, and
-- nothing opens by itself at login (Joe, 2026-12-17).
---------------------------------------------------------------------------

-- What it takes away is Hidden, never faded: the client draws a MOD texture
-- (the sepia map print, the cardstock tone) whatever its alpha (3.10.0-beta7,
-- the Welcome Back map print floating beside the shut cover).
Book.COVER = {
    -- round 3 (AD): the shut board lies exactly on the open book's right half
    -- (546..1070 x 44..733), its spine against the gutter, so opening only
    -- swings it left on that hinge. cover.tga is drawn at 600 render px wide and
    -- squeezed to 512 texels; tex gives its drawn size, so u/v below are render px.
    file = ART .. "cover", at = { 496, 38 }, size = { 600, 720 }, tex = { 600, 1024 },
    face = 801,                                  -- r13: the target's plaque axis (composite.py: plaque_rule centre 305 + 496)
    title = { y = 538.5, px = 16 }, of = { y = 555.5, px = 11 }, name = { y = 573, px = 15, fit = 121 },  -- r13: the target's rows; fit = inner frame 141 px less 10 px a side
    hold = 0.4,                                  -- seconds shut before it opens itself (3.10.6)
}

function Book.Cover(book, onOpen)
    local C = Book.COVER
    local c = book.cover
    if not c then
        c = CreateFrame("Button", nil, book)
        c:SetAllPoints(book)
        c:SetFrameLevel(book:GetFrameLevel() + 60)
        local t = c:CreateTexture(nil, "ARTWORK")
        c.board = t
        t:SetTexture(C.file)
        t:SetTexCoord(0, C.size[1] / C.tex[1], 0, C.size[2] / C.tex[2])
        Book.Box(t, C.at[1], C.at[2], C.at[1] + C.size[1], C.at[2] + C.size[2], c)
        c.title = Book.Str(c, "morph", C.title.px, { 240, 198, 104 })
        Book.Shadow(c.title)
        c.title:SetText("THE CHRONICLE")
        Book.Put(c.title, C.face, C.title.y, "m", c)
        c.of = Book.Str(c, "gari", C.of.px, { 206, 158, 64 })
        c.of:SetText("of")
        Book.Put(c.of, C.face, C.of.y, "m", c)
        c.name = Book.Str(c, "morph", C.name.px, { 236, 190, 92 })
        Book.Shadow(c.name)
        -- opening: the board swings open on its spine and lands as the left
        -- cover, straight onto Welcome Back (M.CoverOpen; no riffle, Joe
        -- 19:25Z); a click at any point (or "Animate the book" off) jumps to
        -- the open book
        local function Open()
            if not c:IsShown() then return end
            if M.Busy("cover") then M.Finish("cover") return end
            if onOpen then onOpen() end
            M.CoverOpen(book, c)
        end
        c:SetScript("OnClick", Open)
        c.Open = Open
        book.cover = c
    end
    -- a cover shut again before the last one opened (closed while held,
    -- /warpath cover over it) first gives back what that one hid
    if c.veil then
        M.Finish("cover")
        if c.veil then M.CoverLanded(book, c) end
    end
    local name = ns.myName or UnitName("player") or ""
    local class = UnitClass and select(2, UnitClass("player"))
    c.name:SetText(Book.GameInked(name, class))
    -- r13 (AD): fit the name inside the plaque's inner frame with 10 px clear
    -- each side; shrink, never below 75%, never cut a name short
    local px = C.name.px
    Book.Face(c.name, "morph", px)
    while c.name:GetStringWidth() > C.name.fit and px > C.name.px * 0.75 do
        px = math.max(C.name.px * 0.75, px - 0.5)
        Book.Face(c.name, "morph", px)
    end
    Book.Put(c.name, C.face, C.name.y, "m", c)
    -- 3.10.0-beta3 (Joe's screenshots: on a second opening "THE CHRONICLE"
    -- and "of" sat by the spine): the swing slides the cover's words with the
    -- board and leaves them where its last pose put them, so every shut
    -- cover lays them on the plaque again
    Book.Put(c.title, C.face, C.title.y, "m", c)
    Book.Put(c.of, C.face, C.of.y, "m", c)
    -- the etching is laid for the open page now, before any of it is hidden
    -- (a hidden page reads as bare to it), and held until the cover lands
    if Book.EtchLay then Book.EtchLay() end
    if Book.etch then Book.etch.held, Book.etch.dirty = true, true end
    Book.CoverSplit(book, c)
    c.board:Show()
    for _, k in ipairs({ c.title, c.of, c.name }) do k:SetAlpha(1) end
    c:Show()
    -- it opens itself after a moment, unless a click already has, or it was
    -- shut again since
    c.turn = (c.turn or 0) + 1
    local turn = c.turn
    if C_Timer then C_Timer.After(C.hold, function() if c.turn == turn and not c.lifted then c.Open() end end) end
    return c
end

---------------------------------------------------------------------------
-- The cover's turn (3.10.6, Joe's pick B "Quick turn", 2026-12-22: today's
-- "sucks and is clunky"; it took 2.6 s, squeezed the board flat, landed on a
-- blank page and bounced). Shut for a moment (Book.COVER.hold), then one real
-- turn on the hinge, straight onto the page (no leaves after it, no bounce):
--   0 .. 90 deg    the board, in upright strips whose corners are moved so
--                  its far edge stands taller as it comes toward the reader;
--                  the right page lies finished under it
--   90 .. 180      its inside: the open book's own left half, blank paper
--   the last 8 %   that blank half fades off the finished left page, so the
--                  writing is there as it lands
--   then           tabs, title plate, close and ribbons, together
-- Only the board is drawn on a frame. What it hides is Hidden once and shown
-- once: the client draws a MOD print whatever its alpha, so nothing of the
-- book itself is faded. Off in Settings: the open book at once.
---------------------------------------------------------------------------

M.T.swing = 0.55
M.T.chrome, M.T.settle = 0.75, 0.14              -- the tabs and plate: from this share of the turn, over this long
Book.COVER.turn = {
    strips = 22, eye = 2300,                     -- how far the eye is (px): nearer, the edge stands taller
    hinge = 546, mid = 388,                      -- the gutter, and the eye's height
    front = { len = 550, top = 38, foot = 758, dim = 0.5 },   -- cover.tga from its hinge out, strap included
    back = { len = 528, top = 40, foot = 744, dim = 0.42 },   -- book.tga's left half from the gutter out
    page = { 46, 732, 1068 },                    -- the right page the shadow falls on: top, foot, right
    spine = 50, ink = { 0.92, 0.07 },
}

-- How far round it is (0 .. 1) at share p of the time: a cubic-bezier
-- (.4, 0, .45, 1), slow off the page, quick over the top, easing down.
function M.CoverEase(p)
    if p <= 0 then return 0 elseif p >= 1 then return 1 end
    local a, b = 0, 1
    for _ = 1, 18 do
        local m = (a + b) / 2
        if 1.2 * m * (1 - m) ^ 2 + 1.35 * m * m * (1 - m) + m ^ 3 < p then a = m else b = m end
    end
    local m = (a + b) / 2
    return 3 * m * m * (1 - m) + m ^ 3
end

local function SwingParts(book, c)
    if c.sw then return c.sw end
    local N = Book.COVER.turn.strips
    local f = CreateFrame("Frame", nil, book)
    f:SetAllPoints(book)
    f:SetFrameLevel(book:GetFrameLevel() + 59)
    local P = {
        frame = f, right = {}, strips = {},
        cast = Book.Solid(f, "BORDER", { 255, 255, 255 }, 1, 2),
        spine = f:CreateTexture(nil, "ARTWORK", nil, 1),
        edge = Book.Solid(f, "ARTWORK", { 58, 18, 11 }, 1, 4),
        lip = Book.Solid(f, "ARTWORK", { 138, 58, 34 }, 1, 5),
    }
    P.spine:SetTexture(Book.COVER.file)
    for i = 1, N do
        local t = f:CreateTexture(nil, "ARTWORK", nil, 2)
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) t:SetTexelSnappingBias(0) end
        P.strips[i] = t
    end
    -- the open book's right half (the art from the gutter out), under the
    -- finished right page while the whole book's art is away
    local B, hx = A.book, Book.COVER.turn.hinge
    local ox, oy, n = B.at[1], B.at[2], B.texel
    for _, p in ipairs(B.pieces) do
        local x0, x1 = math.max(ox + p[1], hx), ox + p[3]
        if x1 - x0 >= 1 then
            local t = book:CreateTexture(nil, "BACKGROUND", nil, -5)
            t.bcover = true                                   -- the turn's own: never hidden or split with the book
            t:SetTexture(B.file)
            t:SetTexCoord((p[5] + x0 - ox - p[1]) / n, (p[5] + p[3] - p[1]) / n, p[6] / n, (p[6] + p[4] - p[2]) / n)
            Book.Box(t, x0, oy + p[2], x1, oy + p[4], book)
            t:Hide()
            P.right[#P.right + 1] = t
        end
    end
    f:Hide()
    c.sw = P
    return P
end

-- The board at angle th in strips: its front (cover.tga) or its inside
-- (book.tga's left half), at alpha a. Returns its free edge: x, top, foot.
local function Board(P, book, th, a)
    local S = Book.COVER.turn
    local cs, sn, hx, my = math.cos(th), math.sin(th), S.hinge, S.mid
    local front = th < math.pi / 2
    local F = front and S.front or S.back
    local n = #P.strips
    local step = F.len / n
    local function At(d)
        local k = S.eye / (S.eye - d * sn)
        return hx + d * cs * k, my + (F.top - my) * k, my + (F.foot - my) * k
    end
    local x0, t0, b0 = At(0)
    for i, t in ipairs(P.strips) do
        local d = i * step
        local x1, t1, b1 = At(d)
        if math.abs(x1 - x0) < 0.2 then t:Hide() else
            -- the strip's left and right edges on screen
            local l, lt, lb, r, rt, rb = x0, t0, b0, x1, t1, b1
            if not front then l, lt, lb, r, rt, rb = x1, t1, b1, x0, t0, b0 end
            if t.SetVertexOffset then
                Book.Box(t, l, lt, r, lb, book)
                t:SetVertexOffset(3, 0, (lt - rt) / 1.2)      -- upper right, up from the left's height
                t:SetVertexOffset(4, 0, (lb - rb) / 1.2)      -- lower right
            else
                Book.Box(t, l, (lt + rt) / 2, r, (lb + rb) / 2, book)
            end
            if front then
                local C = Book.COVER
                t:SetTexture(C.file)
                t:SetTexCoord((S.spine + d - step) / C.tex[1], (S.spine + d) / C.tex[1], 0, C.size[2] / C.tex[2])
            else
                local B = A.book
                t:SetTexture(B.file)
                t:SetTexCoord((F.len - d) / B.texel, (F.len - d + step) / B.texel, 0, (F.foot - F.top) / B.texel)
            end
            -- darker as it stands up, most at the lifted edge
            local lit = 1 - F.dim * sn * (0.45 + 0.55 * (d - step / 2) / F.len)
            t:SetVertexColor(lit, lit * 0.99, lit * 0.98)
            t:SetAlpha(a)
            t:Show()
        end
        x0, t0, b0 = x1, t1, b1
    end
    return x0, t0, b0
end

---------------------------------------------------------------------------
-- What the shut cover takes away. The book is split by the gutter: what lies
-- right of it is there, finished, under the board from the start, and the
-- board lifts off it. The left page is shown under the board's blank inside
-- as that lands. The tabs, the title plate, close and the ribbons are whole
-- frames and come last. Full-book frames are walked into; anything else goes
-- by its own anchor.
---------------------------------------------------------------------------
local GUT = (546 - 20.5) / 1.2                           -- the gutter, UI units from the book's left
local function Kids(o)
    local out, seen = {}, {}
    local function add(...)
        for i = 1, select("#", ...) do
            local k = select(i, ...)
            if k and not seen[k] then seen[k] = true; out[#out + 1] = k end
        end
    end
    if o.GetChildren then add(o:GetChildren()) end
    if o.GetRegions then add(o:GetRegions()) end
    return out
end
-- The left and right x of a region, UI units from the book's left edge,
-- following its anchor to the frame it hangs from (nil: it fills that frame).
local function Span(o, book, depth)
    depth = depth or 0
    if o == book or depth > 8 then return 0, 2 * GUT end
    local n = o.GetNumPoints and o:GetNumPoints() or 0
    local w = (o.GetWidth and o:GetWidth()) or 0
    if (w == 0) and o.GetStringWidth then w = o:GetStringWidth() or 0 end
    local pt, rel, rp, x
    if n > 0 then pt, rel, rp, x = o:GetPoint(1) end
    if type(rel) == "number" then x, rp, rel = rel, pt, nil end   -- SetPoint(point, x, y)
    if type(rel) == "string" then rp, rel = rel, nil end          -- SetPoint(point, relPoint, ...)
    if type(rel) ~= "table" then rel = (o.GetParent and o:GetParent()) or book end
    if n == 0 or pt == "ALL" or type(x) ~= "number" then
        return Span(rel, book, depth + 1)                -- fills its frame
    end
    local r0, r1 = Span(rel, book, depth + 1)
    local base = r0
    if rp == "TOP" or rp == "CENTER" or rp == "BOTTOM" then base = (r0 + r1) / 2
    elseif rp == "TOPRIGHT" or rp == "RIGHT" or rp == "BOTTOMRIGHT" then base = r1 end
    local ax = base + x
    if pt == "TOP" or pt == "CENTER" or pt == "BOTTOM" then return ax - w / 2, ax + w / 2
    elseif pt == "TOPRIGHT" or pt == "RIGHT" or pt == "BOTTOMRIGHT" then return ax - w, ax end
    return ax, ax + w
end
local function Side(o, book)
    if o.GetObjectType and o:GetObjectType() == "MaskTexture" then return "skip" end
    local x0, x1 = Span(o, book)
    -- round 6: a texture that seems to fill the book may be one set by two
    -- points (the etching's pieces): go by its real rect
    if x1 - x0 >= GUT * 1.8 and o.GetObjectType and o:GetObjectType() == "Texture" then
        local l, r, bl = o:GetLeft(), o:GetRight(), book:GetLeft()
        if l and r and bl and r - l > 0 then x0, x1 = l - bl, r - bl end
    end
    -- a region (a texture, a line of text) is never walked into, whatever
    -- methods it answers to
    local ty = o.GetObjectType and o:GetObjectType()
    local isFrame = o.GetChildren ~= nil and ty ~= "Texture" and ty ~= "FontString" and ty ~= "Line"
    if x1 - x0 >= GUT * 1.8 then
        if isFrame then return "walk" end
        return "L", 0                                    -- a full-width piece: it settles in with the board
    end
    if x0 >= GUT - 2 then return "R", x0 end
    return "L", x0                                       -- left, or across the gutter: comes with the board
end
-- Hidden for the cover, and only what was shown: it comes back with Unveil.
local function Veil(c, k)
    if k:IsShown() then k:Hide() c.veil[k] = true end
end
local function Unveil(c, but)
    for k in pairs(c.veil or {}) do
        if not (but and but[k]) then k:Show() c.veil[k] = nil end
    end
end

-- Take the open book away behind the shut board: the right page stays.
function Book.CoverSplit(book, c)
    c.veil, c.chrome, c.spanners = {}, {}, {}
    local over = book.plate and book.plate:GetParent()
    local function chrome(k) if k then c.chrome[k] = true end end
    for _, t in ipairs(book.tabs or {}) do chrome(t) end
    chrome(over)
    chrome(book.ribbons and book.ribbons.button:GetParent())
    chrome(book.shadow)
    local isArt = {}
    for _, t in ipairs(book.artTex or {}) do isArt[t] = true end
    local function walk(o, depth)
        -- (another chapter's pages, already hidden, are left alone)
        if o.IsShown and not o:IsShown() then return end
        if isArt[o] or c.chrome[o] then return Veil(c, o) end
        local s = Side(o, book)
        if s == "skip" or s == "R" then return end
        if s == "walk" and depth < 5 then
            for _, k in ipairs(Kids(o)) do walk(k, depth + 1) end
            return
        end
        -- an etching texture printed across both pages (its runners) can't be
        -- split by anchor: its right half gets a twin (Twins)
        if o.GetObjectType and o:GetObjectType() == "Texture"
            and o.GetTexture and tostring(o:GetTexture()):find("etch", 1, true) then
            c.spanners[#c.spanners + 1] = o
        end
        Veil(c, o)
    end
    for _, k in ipairs(Kids(book)) do
        if k ~= c and not k.bcover and k ~= (c.sw and c.sw.frame) then walk(k, 0) end
    end
end

-- The right halves of the etching's spread-wide pieces, on the right page
-- until the whole pieces are shown.
local function Twins(book, c)
    c.twins = c.twins or {}
    local bl, bt = book:GetLeft(), book:GetTop()
    local n = 0
    for _, o in ipairs(c.spanners or {}) do
        local l, r, t, b = o:GetLeft(), o:GetRight(), o:GetTop(), o:GetBottom()
        if l and r and t and b and bl and l - bl < GUT - 2 and r - bl > GUT + 2 then
            l, r = l - bl, r - bl
            n = n + 1
            local tw = c.twins[n]
            if not tw then tw = book:CreateTexture(nil, "ARTWORK") tw.bcover = true c.twins[n] = tw end
            local k = (GUT - l) / (r - l)
            local tc = { o:GetTexCoord() }
            if #tc == 4 then tc = { tc[1], tc[3], tc[1], tc[4], tc[2], tc[3], tc[2], tc[4] } end
            local ulx, uly, llx, lly, urx, ury, lrx, lry = unpack(tc)
            tw:SetDrawLayer(o:GetDrawLayer())
            tw:SetTexture(o:GetTexture())
            if o.GetBlendMode then tw:SetBlendMode(o:GetBlendMode()) end
            tw:SetVertexColor(o:GetVertexColor())
            tw:SetTexCoord(ulx + (urx - ulx) * k, uly + (ury - uly) * k, llx + (lrx - llx) * k, lly + (lry - lly) * k,
                urx, ury, lrx, lry)
            tw:ClearAllPoints()
            tw:SetPoint("TOPLEFT", book, "TOPLEFT", GUT, t - bt)
            tw:SetSize(r - GUT, t - b)
            tw:Show()
        end
    end
    for i = n + 1, #c.twins do c.twins[i]:Hide() end
end

-- The turn is over: everything back as it was.
local function Landed(book, c)
    local P = c.sw
    if P then
        P.frame:Hide()
        for _, t in ipairs(P.right) do t:Hide() end
    end
    for _, tw in ipairs(c.twins or {}) do tw:Hide() end
    Unveil(c)
    for k in pairs(c.chrome or {}) do k:SetAlpha(1) end
    c:Hide()
    c.veil, c.chrome, c.spanners, c.lifted, c.inked = nil, nil, nil, nil, nil
    if Book.etch and Book.etch.held then
        Book.etch.held, Book.etch.dirty = nil, nil
        Book.EtchDirty()                                 -- lay once more, the cover gone
    end
    -- a page drawing that waited for the cover (Chronicle's Render) runs now
    local redraw = c.redraw
    c.redraw = nil
    if redraw and book:IsShown() then redraw() end
end
M.CoverLanded = Landed

-- Pose the turn t seconds after the hold, forward only (mocks film it with
-- this).
function M.CoverPose(book, c, t)
    local C, S = Book.COVER, Book.COVER.turn
    local tabs = M.T.swing * M.T.chrome
    if t >= math.max(M.T.swing, tabs + M.T.settle) then return Landed(book, c) end
    local P = SwingParts(book, c)
    if not c.lifted then
        c.lifted = true
        c.board:Hide()
        P.frame:Show()
        for _, x in ipairs(P.right) do x:Show() end
        Twins(book, c)
    end
    local e = M.CoverEase(t / M.T.swing)
    local th = math.pi * e
    local cs, sn, hx = math.cos(th), math.sin(th), S.hinge
    local function part(u) return math.max(0, math.min(1, u)) end

    -- the left page, finished, under the board's blank inside
    local ink = part((e - S.ink[1]) / S.ink[2])
    if ink > 0 and not c.inked then
        c.inked = true
        Unveil(c, c.chrome)
        for _, x in ipairs(P.right) do x:Hide() end
        for _, tw in ipairs(c.twins or {}) do tw:Hide() end
    end

    local ex, top, foot = Board(P, book, th, 1 - ink)
    -- its thickness at the lifted edge
    local w = 9 * sn
    P.edge:SetShown(w >= 1) P.lip:SetShown(w >= 1)
    if w >= 1 then
        Book.Box(P.edge, ex - w / 2, top, ex + w / 2, foot, book)
        local lx = cs > 0 and ex - w / 2 or ex + w / 2 - 1
        Book.Box(P.lip, lx, top, lx + 1, foot, book)
    end
    -- its shadow on the right page
    local x0 = math.max(hx, hx + 524 * cs)
    local x1 = math.min(S.page[3], x0 + (cs > 0 and 90 or 50) * sn)
    P.cast:SetShown(x1 - x0 >= 1)
    if x1 - x0 >= 1 then
        P.cast:SetColorTexture(1, 1, 1, 1)
        P.cast:SetGradient("HORIZONTAL", CreateColor(0.11, 0.05, 0.02, 0.5 * sn), CreateColor(0.11, 0.05, 0.02, 0))
        Book.Box(P.cast, x0, S.page[1], x1, S.page[2], book)
    end
    -- the spine tucks into the gutter in the first third
    local sp = S.spine * math.max(0, 1 - e * 3)
    P.spine:SetShown(sp >= 1)
    if sp >= 1 then
        P.spine:SetTexCoord(0, S.spine / C.tex[1], 0, C.size[2] / C.tex[2])
        Book.Box(P.spine, hx - sp, S.front.top, hx, S.front.foot, book)
    end
    -- the words can't be tilted: they go as it lifts
    local fx, ta = hx + (C.face - hx) * cs, part(1 - th / 0.45)
    for _, k in ipairs({ "title", "of", "name" }) do
        c[k]:SetAlpha(ta)
        if ta > 0 then Book.Put(c[k], fx, C[k].y, "m", c) end
    end

    -- the book's own shadow spreads as the board comes over; then the tabs,
    -- the plate, close and the ribbons, together
    local function come(k, a)
        if a > 0 and c.veil[k] then k:Show() c.veil[k] = nil end
        k:SetAlpha(a)
    end
    if book.shadow then come(book.shadow, part((e - 0.5) * 2)) end
    local a = part((t - tabs) / M.T.settle)
    for k in pairs(c.chrome) do if k ~= book.shadow then come(k, a) end end
end

function M.CoverOpen(book, c)
    local Ts = math.max(M.T.swing, M.T.swing * M.T.chrome + M.T.settle)
    M.Run("cover", Ts, function(p)
        if p >= 1 then Landed(book, c) else M.CoverPose(book, c, p * Ts) end
    end)
end

---------------------------------------------------------------------------
-- Book.Welcome (3.10, Joe's pick B, "the scribe's welcome"): what an empty
-- page shows a new character. The page's printed emblem, scaled down; one
-- line in the scribe's voice (style guide 1d, plain first: 1b); "How this
-- page fills" and up to three numbered steps; and a dashed printed slot
-- where the first entry will be written, with one faint sample row in it
-- (made-up figures, never the reader's). One block for every tab, laid by
-- rule: a page only says what it holds.
--   local w = Book.Welcome(parent)
--   w:Set{ cx = 299, top = 170, bottom = 654, emblem = "blades", line = "...",
--          steps = { "...", "...", "..." }, slot = "...", ghost = "..." }
--   w:Hide()
-- Returns the y under the block. It never overflows: when the steps don't
-- fit, the ghost row goes first, then the emblem shrinks (to 64 px).
---------------------------------------------------------------------------
Book.WELCOME = {
    drop = 36,
    emblem = { h = 104, min = 64, w = 170, gap = 30, alpha = 1, ink = 0.5 },
    line = { face = "gari", px = 19, lh = 24, w = 360 },
    orn = { dy = 14, half = 56, after = 26 },
    how = { px = 12, track = 1.2, after = 22 },
    step = { px = 16, lh = 20, w = 326, num = 20, numX = -176, textX = -154, gap = 6 },
    slot = { half = 190, h = 74, gap = 18, dash = 6, space = 5, cap = 29, ghost = 55, a = 0.32,
        cpx = 18, gpx = 15 },
}

local Wel = {}
Wel.__index = Wel

local function WWrap(face, px, text, width)
    local lines, line = {}, ""
    for w in (text or ""):gmatch("%S+") do
        local cand = line == "" and w or (line .. " " .. w)
        if line ~= "" and Book.Measure(face, px, cand) > width then
            lines[#lines + 1] = line
            line = w
        else
            line = cand
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end

function Book.Welcome(parent)
    local W = Book.WELCOME
    local w = setmetatable({ parent = parent, strs = {}, n = 0, dashes = {}, nd = 0 }, Wel)
    w.mod = parent:CreateTexture(nil, "BORDER", nil, 1)
    w.mod2 = parent:CreateTexture(nil, "BORDER", nil, 1)
    w.add = parent:CreateTexture(nil, "BORDER", nil, 2)
    w.ink = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    w.mod.bframe, w.mod2.bframe, w.add.bframe = true, true, true
    w.how = Book.Kicker(parent, W.how.px, W.how.track)
    w.ruleL = Book.Solid(parent, "ARTWORK", Book.FADED, 0.5)
    w.ruleR = Book.Solid(parent, "ARTWORK", Book.FADED, 0.5)
    w.dia = Book.Diamond(parent, 0, 0, 3, Book.RUBRIC)
    return w
end

function Wel:Str(face, px, col)
    self.n = self.n + 1
    local fs = self.strs[self.n]
    if not fs then
        fs = Book.Str(self.parent, face, px, col)
        self.strs[self.n] = fs
    else
        Book.Face(fs, face, px)
        fs:SetTextColor(Book.RGB(col))
    end
    fs:SetAlpha(1)
    fs:Show()
    return fs
end

function Wel:Dash(x0, y0, x1, y1)
    self.nd = self.nd + 1
    local t = self.dashes[self.nd]
    if not t then
        t = Book.Solid(self.parent, "ARTWORK", Book.FADED, 0.55)
        self.dashes[self.nd] = t
    end
    Book.Box(t, x0, y0, x1, y1)
    t:Show()
end

-- How tall the block is with this emblem height and with or without the ghost.
local function Height(s, nLine, stepLines, eh, ghost)
    local W = Book.WELCOME
    local h = 0
    if s.emblem or s.art or s.ink then h = h + eh + W.emblem.gap end
    h = h + (nLine - 1) * W.line.lh + W.orn.dy + W.orn.after
    if #stepLines > 0 then
        h = h + W.how.after
        for i, ls in ipairs(stepLines) do h = h + #ls * W.step.lh + (i > 1 and W.step.gap or 0) end
    end
    if s.slot then h = h + W.slot.gap + W.slot.h - (ghost and 0 or 22) end
    return h
end

function Wel:Set(s)
    local W = Book.WELCOME
    self:Hide()
    local cx, top, bottom = s.cx or 299, s.top or 170, s.bottom or Book.SAFE.L[4]
    local lines = WWrap(W.line.face, W.line.px, s.line, W.line.w)
    local stepLines = {}
    for i, t in ipairs(s.steps or {}) do stepLines[i] = WWrap("friz", W.step.px, t, W.step.w) end
    local eh, ghost = W.emblem.h, s.ghost ~= nil
    if top + Height(s, #lines, stepLines, eh, ghost) > bottom then ghost = false end
    while top + Height(s, #lines, stepLines, eh, ghost) > bottom and eh > W.emblem.min do eh = eh - 4 end
    -- spare room: the block sits a little lower, never more than `drop`
    top = top + math.floor(math.max(0, math.min(W.drop, (bottom - top - Height(s, #lines, stepLines, eh, ghost)) / 2)))
    local y = top
    -- the emblem, printed (MOD + ADD), scaled down to fit eh
    if s.ink then
        -- a mark printed in ink (white on alpha, Art/book/<ink>.tga), as the Ledger contents' compass
        local k = math.min(W.emblem.w, eh)
        local t = self.ink
        t:SetTexture(Book.ART .. s.ink)
        t:SetTexCoord(0, 1, 0, 1)
        t:SetBlendMode("BLEND")
        t:SetVertexColor(Book.RGB(Book.INK))
        t:SetAlpha(W.emblem.ink)
        Book.Box(t, math.floor(cx - k / 2), math.floor(y), math.floor(cx - k / 2) + math.floor(k), math.floor(y) + math.floor(k))
        t:Show()
        y = y + eh + W.emblem.gap
    elseif s.art then
        -- a piece of the book's own art (a dungeon's card emblem), BLEND, scaled down only
        local p = s.art
        local k = math.min(W.emblem.w / p.w, eh / p.h, 1)
        local ew, h = p.w * k, p.h * k
        Book.Sub(self.mod, p)
        self.mod:SetBlendMode("BLEND")
        self.mod:SetAlpha(1)
        Book.Box(self.mod, math.floor(cx - ew / 2), math.floor(y + (eh - h) / 2), math.floor(cx - ew / 2) + math.floor(ew),
            math.floor(y + (eh - h) / 2) + math.floor(h))
        self.mod:Show()
        y = y + eh + W.emblem.gap
    elseif s.emblem then
        local E = Book.ARTS.emblem[s.emblem]
        local k = math.min(W.emblem.w / E.mod.w, eh / E.mod.h, 1)
        local ew, h = E.mod.w * k, E.mod.h * k
        -- the MOD layer twice: at welcome size the print reads at the Ledger contents' weight
        for key, t in pairs({ mod = self.mod, mod2 = self.mod2, add = self.add }) do
            Book.Sub(t, E[key == "mod2" and "mod" or key])
            t:SetBlendMode(key == "add" and "ADD" or "MOD")
            t:SetAlpha(W.emblem.alpha)
            Book.Box(t, math.floor(cx - ew / 2), math.floor(y + (eh - h) / 2), math.floor(cx - ew / 2) + math.floor(ew),
                math.floor(y + (eh - h) / 2) + math.floor(h))
            t:Show()
        end
        y = y + eh + W.emblem.gap
    end
    -- the scribe's line
    for i, t in ipairs(lines) do
        local fs = self:Str(W.line.face, W.line.px, Book.INK)
        Book.Set(fs, t)
        Book.Put(fs, cx, y + (i - 1) * W.line.lh, "m")
    end
    y = y + (#lines - 1) * W.line.lh + W.orn.dy
    -- a small rule each side of a rubric diamond
    local o = W.orn
    Book.Box(self.ruleL, cx - o.half, y, cx - 8, y + 1)
    Book.Box(self.ruleR, cx + 8, y, cx + o.half, y + 1)
    self.ruleL:Show() self.ruleR:Show()
    Book.MoveDiamond(self.dia, cx, y + 0.5)
    Book.ShowDiamond(self.dia, true)
    y = y + o.after
    -- how this page fills, in numbered steps
    if #stepLines > 0 then
        self.how:Set(s.how or "HOW THIS PAGE FILLS", cx, y, "m")
        self.how:SetShown(true)
        y = y + W.how.after
        local st = W.step
        for i, ls in ipairs(stepLines) do
            if i > 1 then y = y + st.gap end
            local num = self:Str("garb", st.num, Book.RUBRIC)
            Book.Set(num, tostring(i))
            Book.Put(num, cx + st.numX + 10, y + 1, "r")
            for j, t in ipairs(ls) do
                local fs = self:Str("friz", st.px, Book.INK)
                Book.Set(fs, t)
                Book.Put(fs, cx + st.textX, y + (j - 1) * st.lh, "l")
            end
            y = y + #ls * st.lh
        end
        y = y - st.lh
    end
    -- the slot: a dashed printed frame where the first entry will be written
    if s.slot then
        local sl = W.slot
        local y0 = y + sl.gap
        local h = sl.h - (ghost and 0 or 22)
        local x0, x1, y1 = cx - sl.half, cx + sl.half, y0 + h
        local step = sl.dash + sl.space
        for x = x0, x1 - sl.dash, step do
            self:Dash(x, y0, x + sl.dash, y0 + 1)
            self:Dash(x, y1 - 1, x + sl.dash, y1)
        end
        for yy = y0 + step, y1 - sl.dash - 1, step do
            self:Dash(x0, yy, x0 + 1, yy + sl.dash)
            self:Dash(x1 - 1, yy, x1, yy + sl.dash)
        end
        local cap = self:Str("gari", sl.cpx, Book.FADED2)
        Book.Set(cap, s.slot)
        Book.Put(cap, cx, y0 + sl.cap, "m")
        if ghost then
            local g = self:Str("friz", sl.gpx, Book.INK)
            Book.Set(g, s.ghost)
            Book.Put(g, cx, y0 + sl.ghost, "m")
            g:SetAlpha(sl.a)
        end
        y = y1
    end
    self.bottom = y
    -- the block is content: the etching keeps clear of it as of a card (6f, 6l)
    if Book.EtchMark then
        Book.EtchMark(self, "raised", { cx - W.slot.half - 6, top - 8, cx + W.slot.half + 6, y + 8 }, self.strs[1])
    end
    return y
end

function Wel:Hide()
    for i = 1, #self.strs do self.strs[i]:Hide() end
    for i = 1, #self.dashes do self.dashes[i]:Hide() end
    self.n, self.nd = 0, 0
    self.mod:Hide() self.mod2:Hide() self.add:Hide() self.ink:Hide()
    self.how:SetShown(false)
    self.ruleL:Hide() self.ruleR:Hide()
    Book.ShowDiamond(self.dia, false)
end
function Wel:SetShown(on) if not on then self:Hide() end end
