-- Warpath: Book
-- The chronicle's kit (3.8.5): the art and type every page of the book
-- shares, built to the canon in docs/design/chronicle.md.
--
-- Positions are written in render pixels, copied straight from the page
-- specs (docs/design/chronicle-*.md: the 1092x748 design canvas, 1.2 px a
-- UI unit), and converted here by one pair of functions, Book.X and Book.Y.
-- A page's content frame covers the whole book (SetAllPoints), so its
-- top-left is the book's, at render (20.5, 40.4); a scroll child passes its
-- own origin instead.
--
-- Also here: the old page helpers (Font, Solid, Topic, ...) that today's
-- Grudges and Warpath pages and the Settings tab still use until their own
-- redesign phases.
local ADDON, ns = ...
local C = ns.C

local Book = {}
ns.Book = Book

-- The book's sounds (3.9.0, Joe 2026-12-17: direction C, "the scribe's
-- desk"): the client's own interface kits, one per action, never two at
-- once. Each moment is { kit, volume }; the volume needs Forever's
-- C_Sound.PlaySoundWithOptions. A soft sound plays only at its own volume:
-- where the client can't lower it, it stays silent rather than loud.
-- Nothing plays with "Play sounds" (cfg.sound) off. The palette is this
-- table and nothing else, so a swap is one line.
Book.SOUNDS = {
    open = { 829, 1 },              -- IG_SPELLBOOK_OPEN: the book opens
    close = { 830, 1 },             -- IG_SPELLBOOK_CLOSE
    turn = { 836, 1 },              -- IG_ABILITY_PAGE_TURN: next/previous spread
    chapter = { 841, 0.8 },         -- IG_CHARACTER_INFO_TAB: a chapter's bookmark
    view = { 852, 0.6 },            -- IG_MAINMENU_OPTION: a view tab (Me/All, Guild, a table's tab)
    card = { 875, 1 },              -- IG_QUEST_LIST_OPEN: a card opens its page
    back = { 876, 1 },              -- IG_QUEST_LIST_CLOSE: back to the contents
    pick = { 877, 0.8 },            -- IG_QUEST_LIST_SELECT: an entry chosen, it stays lit
    hover = { 1115, 0.3, soft = true }, -- U_CHAT_SCROLL_BUTTON: a soft tick under the mouse
}
-- Hover never chatters: one tick per HOVER_GAP seconds, and the same card
-- again (its name and its row, say) within HOVER_SAME is the same hover.
Book.HOVER_GAP, Book.HOVER_SAME = 0.12, 0.6
local hoverWho, hoverAt = nil, -1
function Book.Sound(moment, who)
    local cfg = ns.cfg
    if not (cfg and cfg.sound) then return end
    local s = Book.SOUNDS[moment]
    if not s then return end
    if moment == "hover" then
        local now = GetTime and GetTime() or 0
        if who ~= nil and who == hoverWho and now - hoverAt < Book.HOVER_SAME then return end
        if now - hoverAt < Book.HOVER_GAP then return end
        hoverWho, hoverAt = who, now
    end
    if s[2] < 1 and C_Sound and C_Sound.PlaySoundWithOptions then
        local ok, will = pcall(C_Sound.PlaySoundWithOptions, { soundKitID = s[1], volumeOverride = s[2] })
        if ok and will ~= false then return end
    end
    if s.soft then return end
    if PlaySound then pcall(PlaySound, s[1]) end
end

Book.PX = 1.2                         -- render px a UI unit (Joe's screen)
Book.OX, Book.OY = 20.5, 40.4         -- the book's top-left on the design canvas
Book.W, Book.H = 880, 580             -- the book frame, in units
Book.PAD = 18                         -- leather round the pages
Book.PW = (Book.W - 2 * Book.PAD) / 2 -- one page
Book.PH = Book.H - 2 * Book.PAD

-- The canon's colours, 0-255 as the specs write them.
Book.INK, Book.FADED, Book.RUBRIC = { 46, 28, 10 }, { 77, 56, 31 }, { 122, 31, 15 }
Book.SHADOW, Book.LEVEL = { 70, 12, 6 }, { 106, 80, 48 }
Book.GILT, Book.GILT_EDGE = { 176, 128, 52 }, { 70, 40, 8 }
-- 3.8.5-test7 (review 2, type section A, Joe's pick): a darker faded tone
-- for italics and small print, the level after a name a step darker, and
-- body ink as before (INK). The footer's count is a step darker again:
-- thin italic washes out (chrome round 5).
Book.FADED2, Book.LEVEL2, Book.COUNT = { 62, 44, 24 }, { 88, 64, 36 }, { 64, 44, 20 }
Book.BODY = Book.INK
-- Names in each class's own ink (review2/type/palette.py, the "warm" set,
-- fitted to the warm paper: contrast 4.5 each), drawn with no shadow. 2026-12-17
-- (style guide 1c, art director): Warrior, Rogue and Druid lifted toward the
-- game's hue so none sits close to body ink (contrast about 3.2 to 3.4).
Book.CLASS_INK = {
    WARRIOR = { 116, 66, 22 }, PALADIN = { 120, 24, 75 }, HUNTER = { 35, 73, 11 }, ROGUE = { 94, 80, 0 },
    PRIEST = { 59, 64, 78 }, SHAMAN = { 0, 61, 139 }, MAGE = { 0, 70, 95 }, WARLOCK = { 76, 47, 131 },
    DRUID = { 138, 54, 0 },
}
-- The kit's text styles: face, size in render px, colour. Pages make their
-- strings with Book.Text(parent, style) so a style changes in one place.
--   body    prose and row labels (Friz 17, ink)
--   small   small print: tier names, footnotes (Friz 14, FADED2; no Arial)
--   num     small numerals: times, day numbers (EB Garamond Italic 17, FADED2)
--   italic  the faded italic line (EB Garamond Italic 17, FADED2)
--   kicker  letterspaced capitals over or under a title (Friz 12, FADED)
--   label   footer labels: arrows' destinations, the check box (Friz 17, ink)
--   count   the footer's count or note (EB Garamond Italic 17, COUNT)
Book.STYLE = {
    body = { "friz", 17, Book.INK }, small = { "friz", 14, Book.FADED2 }, num = { "gari", 17, Book.FADED2 },
    italic = { "gari", 17, Book.FADED2 }, kicker = { "friz", 12, Book.FADED }, label = { "friz", 17, Book.INK },
    count = { "gari", 17, Book.COUNT },
}

local ART = "Interface\\AddOns\\Warpath\\Art\\book\\"
Book.ART = ART
Book.FACES = {
    friz = "Fonts\\FRIZQT__.TTF",
    morph = "Fonts\\MORPHEUS.TTF",
    narrow = "Fonts\\ARIALN.TTF",
    gari = "Interface\\AddOns\\Warpath\\Fonts\\EBGaramond-Italic.ttf",
    garb = "Interface\\AddOns\\Warpath\\Fonts\\EBGaramond-Bold.ttf",
}
-- Where the baseline sits below a string's top, as a share of its size:
-- Friz and Morpheus measured on Joe's screenshot, Arial Narrow and EB
-- Garamond from their own ascent (to be checked in game).
Book.ASC = { friz = 0.875, morph = 0.88, narrow = 0.905, gari = 1.01, garb = 1.01 }

---------------------------------------------------------------------------
-- Units
---------------------------------------------------------------------------

function Book.U(px) return px / 1.2 end
function Book.X(px, ox) return (px - (ox or Book.OX)) / 1.2 end
function Book.Y(py, oy) return -(py - (oy or Book.OY)) / 1.2 end

local function RGB(c) return c[1] / 255, c[2] / 255, c[3] / 255 end
Book.RGB = RGB

---------------------------------------------------------------------------
-- Type
---------------------------------------------------------------------------

-- Fonts the client hasn't loaded yet. On Forever SetFont returns false
-- for an addon's own .ttf until the file has loaded, and leaves the string
-- with no font at all: SetText on it then errors ("Font not set"), which
-- broke 3.8.5-test1's first opening. So every string gets a game font
-- first, and a face that didn't take is set again by Book.Refont().
local pending = {}

-- fs in a face at a size in render px. A size alone may change later.
function Book.Face(fs, face, px)
    if not fs.bface then fs:SetFontObject(GameFontHighlight) end
    fs.bface, fs.bpx = face, px
    if fs:SetFont(Book.FACES[face], px / 1.2, "") then
        pending[fs] = nil
    else
        pending[fs] = true
    end
end

-- Set again every face that hadn't taken; true if any took now.
function Book.Refont()
    local took = false
    for fs in pairs(pending) do
        if fs:SetFont(Book.FACES[fs.bface], fs.bpx / 1.2, "") then
            pending[fs] = nil
            took = true
        end
    end
    return took
end
function Book.Pending() local n = 0 for _ in pairs(pending) do n = n + 1 end return n end

-- A font string in a face at a size in render px, coloured, no shadow.
function Book.Str(parent, face, px, col, layer, sub)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", nil, sub)
    Book.Face(fs, face, px)
    local r, g, b = RGB(col or Book.INK)
    fs:SetTextColor(r, g, b)
    fs:SetShadowOffset(0, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- The 1 px shadow (dark red for rubric, black for names).
function Book.Shadow(fs, col)
    local r, g, b = 0, 0, 0
    if col then r, g, b = RGB(col) end
    fs:SetShadowColor(r, g, b, 1)
    fs:SetShadowOffset(1 / 1.2, -1 / 1.2)
end

-- Bold: a string that reads as bold. Until 3.9.0 this drew the string a
-- second time ("the twin") one screen pixel to the right, a faux bold. In
-- game the client snaps each copy to the pixel grid on its own, so the twin
-- landed 1 or 2 screen px over by turns, whatever offset we asked for
-- (test13 to test16: "Smalll", "Kalimdor", "Medium", "Knight falls" doubled
-- with a gap; three offset fixes in a row, none held). There is no second
-- copy any more: a Friz string marked bold draws once, in its own weight,
-- and the figures and names that want weight use EB Garamond Bold (garb),
-- a real bold face. Nothing in the book may draw a string twice to thicken
-- it (BookFonts.test_no_string_is_drawn_twice guards it).
function Book.Bold(fs)
    fs.bbold = true
    return fs
end

-- A string in one of the kit's styles (Book.STYLE), or a style table
-- { face, px, colour }.
function Book.Text(parent, style, layer, sub)
    local s = type(style) == "table" and style or Book.STYLE[style] or Book.STYLE.body
    return Book.Str(parent, s[1], s[2], s[3], layer, sub)
end

function Book.Set(fs, text)
    fs:SetText(text)
end

function Book.Color(fs, col)
    local r, g, b = RGB(col)
    fs:SetTextColor(r, g, b)
end

-- Width in render px, as the client measures it.
function Book.Wpx(fs) return (fs:GetStringWidth() or 0) * 1.2 end

-- Columns that never run together (Joe 03:58Z Dec 20, "catch this
-- generally"): xs[i] a column's designed left, wide[i] its widest head or
-- cell as the client draws it (Book.Measure, Wpx, Caps:Set's width). A
-- column keeps its place while it clears the one before by `gap`; else it
-- moves right, and if the last then runs past x1 the columns close up from
-- the right, never nearer than `gap`. The harness only estimates the
-- client's Friz, so a fixed grid that fits in a mock can still touch in game.
-- least: when they still run past x1, the gap closes, a px at a time,
-- down to this (never under the spacing rules' 4 px).
-- Returns the lefts (a new table) and whether any moved.
function Book.Columns(xs, wide, gap, x1, least)
    local out, moved, n = {}, false, #xs
    for g = gap, math.min(gap, math.max(4, least or gap)), -1 do
        moved = false
        for i = 1, n do
            out[i] = xs[i]
            local p = i > 1 and out[i - 1] + (wide[i - 1] or 0) + g
            if p and out[i] < p then out[i], moved = p, true end
        end
        if not x1 or out[n] + (wide[n] or 0) <= x1 then break end
        for i = n, 2, -1 do
            local over = out[i] + (wide[i] or 0) - (i == n and x1 or out[i + 1] - g)
            if over > 0 then out[i], moved = math.max(out[i - 1] + (wide[i - 1] or 0) + g, out[i] - over), true end
        end
        if out[n] + (wide[n] or 0) <= x1 + 0.5 then break end
    end
    for i = 1, n do out[i] = math.floor(out[i] + 0.5) end
    return out, moved
end

-- The first of the texts that fits `room` px in face/px as the client draws
-- it, else the last: a line in a box of fixed size says less rather than
-- run past the box (Joe 03:58Z Dec 20: the Fields card's climb line).
-- Book.FIT_SLACK: the ink of a line runs a little past its measured width
-- (an italic's lean, the last letter's overhang: 3% on long EB Garamond
-- lines at the client's width), so a line is taken only with that to spare.
Book.FIT_SLACK = 1.03
function Book.FitText(face, px, room, ...)
    local n = select("#", ...)
    for i = 1, n do
        local s = select(i, ...)
        if s and Book.Measure(face, px, s) * Book.FIT_SLACK <= room then return s end
    end
    return (select(n, ...))
end

local POINT = { l = "TOPLEFT", r = "TOPRIGHT", m = "TOP" }
local JUST = { l = "LEFT", r = "RIGHT", m = "CENTER" }

-- Put a string's baseline at (x, y) render px: align "l" (x is its left),
-- "r" (its right) or "m" (its centre). rel/ox/oy: the frame it's placed on
-- and where that frame's top-left is (default: the string's parent, the
-- book's top-left).
function Book.Put(fs, x, y, align, rel, ox, oy)
    align = align or "l"
    rel = rel or fs:GetParent()
    local top = y - (Book.ASC[fs.bface] or 0.875) * fs.bpx
    fs:ClearAllPoints()
    fs:SetPoint(POINT[align], rel, "TOPLEFT", Book.X(x, ox), Book.Y(top, oy))
    fs:SetJustifyH(JUST[align])
    fs.bx, fs.by = x, y
end

-- Measuring in a face without a visible string: one hidden string per face
-- and size, on the preload frame (below).
local measure = {}
local pre
function Book.Measure(face, px, text)
    local k = face .. px
    local fs = measure[k]
    if not fs then
        fs = Book.Str(pre, face, px)
        measure[k] = fs
    end
    fs:SetText(text)
    return (fs:GetStringWidth() or 0) * 1.2
end

-- Small caps and letterspaced capitals. A lower-case letter is its capital
-- at int(px * ratio); everything else is at px.
--
-- 3.8.5-test4 set one string per letter, placed by each letter's own
-- GetStringWidth: in game Morpheus's small "R" measures wider than it draws,
-- so a gap opened after every R ("Gr udges", "Encounter s"). Now:
--   * small caps (track under 1 px): each run of same-size letters is one
--     string, placed by the run's width; the design's 0.6 px between letters
--     is kept only between runs, where the size changes (Claude's call: a
--     whole run's tracking gathered at its end would read as a gap);
--   * letterspaced capitals (track 1 px or more, the date and kicker lines,
--     where the spacing is the look): still a string a letter, but each is
--     placed by the width of its run up to it, measured as one string, plus
--     the tracking; never by a letter measured alone.
-- :Set(text, x, y, align, rel, ox, oy) lays it out and returns its width in
-- px. .letters holds the strings drawn, in order; .runs the runs.
local Caps = {}
Caps.__index = Caps

function Book.Caps(parent, face, px, col, opt)
    opt = opt or {}
    return setmetatable({ parent = parent, face = face, px = px, col = col, letters = {},
        ratio = opt.ratio or 1, track = opt.track or 0, shadow = opt.shadow, layer = opt.layer,
        sub = opt.sub, deco = opt.deco }, Caps)
end

function Caps:Str(i, px)
    local l = self.letters[i]
    if not l or l.bpx ~= px then
        if l then l:Hide() end
        l = Book.Str(self.parent, self.face, px, self.col, self.layer, self.sub)
        if self.shadow then Book.Shadow(l, self.shadow) end
        if self.deco then l.btwin = true end   -- a gilt edge's copy: not text of its own
        l.bcaps = self          -- one line for the spacing check (BookSpacing)
        self.letters[i] = l
    end
    return l
end

-- text -> runs { text (upper case), px, n (letters) }
function Caps:Runs(text)
    local runs = {}
    for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local px = ch:match("^%l$") and math.floor(self.px * self.ratio) or self.px
        local r = runs[#runs]
        if r and r.px == px then
            r.text, r.n = r.text .. ch:upper(), r.n + 1
            r.chars[#r.chars + 1] = ch:upper()
        else
            runs[#runs + 1] = { text = ch:upper(), px = px, n = 1, chars = { ch:upper() } }
        end
    end
    return runs
end

-- A run's width as the client draws it: measured with a tail ("HH" at the
-- run's size) and the tail taken off. 3.8.5-test5 measured each run alone,
-- and the client measures a lone capital R wider than it draws ("R ecords",
-- "The R eckoning"), as it did the small R in test4.
function Book.RunWidth(face, px, text)
    if text == "" then return 0 end
    return Book.Measure(face, px, text .. "HH") - Book.Measure(face, px, "HH")
end

function Caps:Set(text, x, y, align, rel, ox, oy)
    local runs = self:Runs(text or "")
    self.runs = runs
    local spaced = self.track >= 1
    -- where each string goes, from the left: { px, text, dx }
    local place, w = {}, 0
    for ri, r in ipairs(runs) do
        if ri > 1 then w = w + self.track end
        if spaced then
            -- the run's width up to a letter, measured with a tail so that
            -- no letter is ever measured alone
            local pre, tail = "", Book.Measure(self.face, r.px, "HH")
            for k, ch in ipairs(r.chars) do
                local at = k == 1 and 0 or (Book.Measure(self.face, r.px, pre .. "HH") - tail)
                place[#place + 1] = { r.px, ch, w + at + (k - 1) * self.track }
                pre = pre .. ch
            end
            w = w + Book.RunWidth(self.face, r.px, r.text) + (r.n - 1) * self.track
        else
            -- a run's leading spaces are measured, not drawn: the client
            -- drops a string's leading space ("NOVEMBER24" in 3.8.5-test7's
            -- calendar heading), so the run's text starts after them
            local lead = r.text:match("^ +") or ""
            local dx = lead ~= "" and Book.RunWidth(self.face, r.px, lead) or 0
            place[#place + 1] = { r.px, r.text:sub(#lead + 1), w + dx }
            w = w + Book.RunWidth(self.face, r.px, r.text)
        end
    end
    local left = x
    if align == "m" then left = x - w / 2 elseif align == "r" then left = x - w end
    for i, p in ipairs(place) do
        local l = self:Str(i, p[1])
        l:SetText(p[2])
        l:Show()
        Book.Put(l, left + p[3], y, "l", rel, ox, oy)
    end
    for i = #place + 1, #self.letters do self.letters[i]:Hide() end
    self.n = #place
    -- the text as given, for tests and tooltips: the drawn strings leave
    -- out a run's leading spaces
    self.width, self.x0, self.text = w, left, text
    return w
end

function Caps:SetShown(on)
    -- only the strings the last Set placed: a longer earlier text leaves its
    -- tail letters behind, and showing them garbled the next title (3.9.0
    -- beta: "A Clash" read "A Pa'lash" with a gilt title's stale copies)
    for i, l in ipairs(self.letters) do l:SetShown(on and i <= (self.n or #self.letters) and l:GetText() ~= nil) end
end

---------------------------------------------------------------------------
-- Art: solids, rules, diamonds, the ornament
---------------------------------------------------------------------------

function Book.Solid(parent, layer, col, a, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    local r, g, b = RGB(col)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

-- Place a region over the render-px rect [x0, x1) x [y0, y1).
function Book.Box(t, x0, y0, x1, y1, rel, ox, oy)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", rel or t:GetParent(), "TOPLEFT", Book.X(x0, ox), Book.Y(y0, oy))
    t:SetSize(math.max(0.01, (x1 - x0) / 1.2), math.max(0.01, (y1 - y0) / 1.2))
end

function Book.Rect(parent, layer, col, a, x0, y0, x1, y1, sub)
    local t = Book.Solid(parent, layer, col, a, sub)
    Book.Box(t, x0, y0, x1, y1)
    return t
end

-- A 1 px rule, as the design's rule(x0, x1, y): pixels x0..x1-1 of row y.
function Book.Rule(parent, x0, x1, y, col, a, layer, rel, ox, oy)
    local t = Book.Solid(parent, layer or "ARTWORK", col or Book.FADED, a or 0.45)
    Book.Box(t, math.floor(x0), math.floor(y), math.max(math.floor(x0) + 0.01, math.floor(x1)), math.floor(y) + 1, rel, ox, oy)
    return t
end

-- A diamond of radius r (a square turned 45 degrees), centred on (x, y),
-- with an optional edge one px wider all round.
function Book.Diamond(parent, x, y, r, col, edge, layer, rel, ox, oy)
    local d = {}
    local function sq(c, rad, sub)
        local t = Book.Solid(parent, layer or "ARTWORK", c, 1, sub)
        local s = rad * math.sqrt(2) / 1.2
        t:SetSize(s, s)
        pcall(t.SetRotation, t, math.pi / 4)
        return t
    end
    if edge then d.edge = sq(edge, r + 1, 1) end
    d.fill = sq(col or Book.RUBRIC, r, 2)
    d.rel, d.ox, d.oy = rel, ox, oy
    Book.MoveDiamond(d, x, y)
    return d
end

function Book.MoveDiamond(d, x, y)
    for _, t in pairs({ edge = d.edge, fill = d.fill }) do
        t:ClearAllPoints()
        t:SetPoint("CENTER", d.rel or t:GetParent(), "TOPLEFT", Book.X(x, d.ox), Book.Y(y, d.oy))
    end
    d.x, d.y = x, y
end

function Book.ShowDiamond(d, on)
    if d.edge then d.edge:SetShown(on) end
    d.fill:SetShown(on)
end

-- The canon's ornament: two rules each side of a rubric diamond, with small
-- diamonds at +-11 (mock4.ornament): the upper rule at 55%, the lower at 30%.
function Book.Ornament(parent, cx, y, half)
    -- 3.9.0 (page dressing): the printer's swell and its scrolls (dress.tga's
    -- flourish, tinted rubric) in place of the double rule, scaled to half
    local F = Book.ARTS.dress
    local p, k = F.flourish, half / F.flourishHalf
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(p.file)
    t:SetTexCoord(p.x / p.sw, (p.x + p.w) / p.sw, p.y / p.sh, (p.y + p.h) / p.sh)
    local r, g, b = Book.RGB(Book.RUBRIC)
    t:SetVertexColor(r, g, b, F.flourishA)
    local hw = p.w / 2 * k
    Book.Box(t, cx - hw, y - p.h / 2 + 1, cx + hw, y + p.h / 2 + 1)
    -- returned so a page about one side can set its sigil in the centre (Book.OrnamentSide)
    -- (3.9.0 etching: Book.Ornament's wrapper in Etch.lua reads .flourish)
    return { parent = parent, cx = cx, y = y, half = half, flourish = t,
        d0 = Book.Diamond(parent, cx, y, 5), d1 = Book.Diamond(parent, cx - 11, y, 2), d2 = Book.Diamond(parent, cx + 11, y, 2) }
end

-- Show or hide a Book.Ornament whole: its swell and its three lozenges.
function Book.OrnamentShown(o, on)
    if not o then return end
    o.flourish:SetShown(on)
    for _, d in ipairs({ o.d0, o.d1, o.d2 }) do Book.ShowDiamond(d, on) end
end

---------------------------------------------------------------------------
-- Horde and Alliance flavour (3.9.0 proposal, stylist round 2: Joe picked
-- all three concepts, 2026-12-16). Each part has one job:
--   hand  (concept B): a page about one side is ruled in that side's hand,
--         its title ornament (Alliance: the book's rubric double rule with
--         lancet tracery, gilt lozenges and fleurs-de-lis; Horde: a laced
--         hide thong between bone tusks)
--   head  (concept A): the side's pennant at the centre of that ornament
--   tabs  (concept A): the side tabs under Grudges carry their pennant, dyed
--   (art director, round 2: no standards in list rows or leader lines, plain
--   kicker rules, and faction dress only on a page about one side)
--   voice (concept C): the chronicler writes from the reader's side
--   crest, ink: round 1's crest swap and side inks, off (art director: the
--         client's crests beat ours; inks alone were too quiet)
Book.FX = Book.FX or { hand = true, head = true, tabs = true, voice = true, crest = false, ink = false }
Book.SIDE_INK = { Alliance = { 50, 64, 98 }, Horde = { 140, 58, 20 } }
-- the centre lozenge on a side's strip when it carries no pennant (Alliance: its deep blue; Horde: rubric)
Book.HAND_LOZENGE = { Alliance = { 18, 30, 74 }, Horde = { 122, 31, 15 } }
-- Art/book/faction.tga, 512 x 512. y 0..127: standard cards (Alliance,
-- Horde) then row forms; y 128..255 faint cards; y 256..319 the Alliance
-- title strip, 320..383 the Horde one (each 512 x 64, a 28/240 gap in the
-- middle for the pennant).
local SIG = { Alliance = 0, Horde = 1 }
local FT = 512
function Book.IsSide(side) return SIG[side] ~= nil end
function Book.SetSigil(t, side, form)
    local i = SIG[side]
    if not i then t:Hide() return false end
    t:SetTexture(Book.ART .. "faction")
    local u = (form == "row" and 2 or 0) + i
    local v = form == "faint" and 1 or 0
    t:SetTexCoord(u * 128 / FT, (u + 1) * 128 / FT, v * 128 / FT, (v + 1) * 128 / FT)
    t:SetVertexColor(1, 1, 1, 1)
    t:Show()
    return true
end
function Book.CapsColor(caps, col)
    caps.col = col
    for _, l in ipairs(caps.letters) do Book.Color(l, col) end
end
function Book.SideInk(side, fallback)
    return Book.FX.ink and Book.SIDE_INK[side] or fallback
end
-- The chronicler's side (concept C): the reader's own faction, and the words
-- each side's scribe uses. key -> { Horde = ..., Alliance = ... } by READER.
Book.VOICE = {
    slain = { Horde = "Alliance put to the axe", Alliance = "Horde brought low" },
    held = { Horde = "Owed blood since ", Alliance = "Under oath since " },
    met = { Horde = "Alliance faces met thrice in the field are written here.",
        Alliance = "Horde faces met thrice in the field are written here." },
    -- the scribe's voice (Joe 2026-12-17 04:06Z): side words only where the book takes a side
    afield = { Horde = "On the warpath", Alliance = "On campaign" },
    gHeld = { Horde = "held", Alliance = "sworn" },
    gPaid = { Horde = "avenged", Alliance = "avenged" },
    settledRow = { Horde = "Avenged", Alliance = "Avenged" },
    owed = { Horde = "blood owed", Alliance = "unanswered" },
    seen = { Horde = "gone since ", Alliance = "last seen " },
    howMark = { Horde = "Mark an enemy with the skull on the war table, or inscribe a name below.",
        Alliance = "Mark a foe with the skull on the war table, or inscribe a name below." },
    howWho = { Horde = " Any who kill you", Alliance = " Any who slay you" },
    howWhoAgain = { Horde = " Any who kill you again and again", Alliance = " Any who slay you again and again" },
    howAdd = { Horde = " are added for you.", Alliance = " are added for you." },
    howOffer = { Horde = " are offered here.", Alliance = " are offered here." },
}
function Book.Reader()
    local s = UnitFactionGroup and UnitFactionGroup("player")
    return (s == "Horde" or s == "Alliance") and s or nil
end
function Book.Voice(key, fallback)
    local r = Book.FX.voice and Book.Reader()
    return r and Book.VOICE[key] and Book.VOICE[key][r] or fallback
end
-- The ornament of a page about one side: the side's hand in place of the
-- printer's swell, its pennant (row form, 22 px) in the gap at the centre.
-- side nil (or both off): the plain ornament.
-- the strips' inked extents in their 512 x 64 cells (faction.tga): the
-- Alliance fleur terminals reach rows 10..53, its rules 14..42
-- { col0, col1, row0, row1 } for the left terminal, the rules, the right terminal
-- (test13 G2: the rules in two pieces either side of the art's empty centre,
-- cols 225..288 / 226..286, where the pennant hangs: the pennant is art too,
-- and the check sees it sit in that gap, not on the rules)
local HAND_INK = {
    Alliance = { { 0, 64, 10, 54 }, { 64, 225, 14, 43 }, { 288, 448, 14, 43 }, { 448, 512, 10, 54 } },
    Horde = { { 0, 64, 14, 39 }, { 64, 226, 23, 42 }, { 286, 448, 23, 42 }, { 448, 512, 14, 39 } },
}
-- size 0, a tight heading (the Reckoning: 22 px between its title and first
-- row): each side's strip at the largest span whose ink keeps 4 px (S6) to both.
-- The Alliance fleurs stand 44 rows tall, so its strip is drawn smaller.
Book.HAND_TIGHT = { Alliance = { hw = 80, dy = 3 }, Horde = { hw = 120, dy = 5 } }
-- tight: draw the strip at its HAND_TIGHT span even where the pennant shows (Grudges: a long who line
-- under the Alliance fleurs, S6 on b9)
-- top (Grudges): the pennant's top edge, where the page needs it clear of the title above
function Book.OrnamentSide(o, side, size, tight, top)
    if not o then return end
    local hand = Book.FX.hand and SIG[side] ~= nil
    -- size 0: no pennant (a tight heading like the Reckoning's, where 22 px
    -- can't keep 4 px from the title); the centre lozenge in the side's ink
    local head = Book.FX.head and SIG[side] ~= nil and size ~= 0
    local s = (size and size > 0) and size or 22
    if not o.sig then
        o.knock = o.parent:CreateTexture(nil, "ARTWORK", nil, 4)
        o.hand = o.parent:CreateTexture(nil, "ARTWORK", nil, 3)
        o.handL = o.parent:CreateTexture(nil, "ARTWORK", nil, 3)
        o.handR = o.parent:CreateTexture(nil, "ARTWORK", nil, 3)
        o.handM = o.parent:CreateTexture(nil, "ARTWORK", nil, 3)
        o.handL.bsoft, o.handR.bsoft, o.handM.bsoft = true, true, true
        o.sig = o.parent:CreateTexture(nil, "ARTWORK", nil, 5)
        o.knock.bsoft, o.sig.bsoft, o.hand.bsoft = true, true, true
        o.sig.bart = true       -- the pennant is art: the spacing check (S6) holds the who line 4 px off it (G2)
    end
    o.flourish:SetShown(not hand)
    Book.ShowDiamond(o.d0, not head)
    local dc = hand and Book.HAND_LOZENGE[side] or Book.RUBRIC
    o.d0.fill:SetColorTexture(Book.RGB(dc))
    Book.ShowDiamond(o.d1, not hand)
    Book.ShowDiamond(o.d2, not hand)
    if hand then
        o.hand:SetTexture(Book.ART .. "faction")
        -- the strip is drawn in three pieces (terminal, rules, terminal), each
        -- cut to its own inked rows, so the spacing check (S6) sees the art's
        -- real extent: the Alliance fleurs drop lower than the rules
        local v0 = (256 + 64 * SIG[side]) / FT
        -- the swell's own span (half each side) plus its scrolls, 8:1 like the art
        local hw = math.floor(math.min(120, (o.half or 100) + 20))
        tight = (size == 0 or tight) and Book.HAND_TIGHT[side]
        if tight then hw = math.min(hw, tight.hw) end
        local hh = math.floor(hw / 8 + 0.5)
        -- 5 px below the swell's line (the pennant is placed on its own): the fleurs keep 4 px (S6) under the
        -- title and its illuminated initial
        local htop = math.floor(o.y - hh) + (tight and tight.dy or 5)
        local k = 2 * hh / 64
        local x0 = math.floor(o.cx - hw)
        local kx = 2 * hw / FT
        local ink = HAND_INK[side]
        for i, t in ipairs({ o.handL, o.hand, o.handM, o.handR }) do
            local c0, c1, r0, r1 = unpack(ink[i])
            local abut = ink[i + 1] and ink[i + 1][1] == c1
            t:SetTexture(Book.ART .. "faction")
            t:SetTexCoord(c0 / FT, c1 / FT, v0 + r0 / FT, v0 + r1 / FT)
            -- exact edges (the box is the ink); a piece stops 0.01 px short of the
            -- next, so the three abut and never count as overlapping art
            Book.Box(t, x0 + c0 * kx, htop + r0 * k, x0 + c1 * kx - (abut and 0.01 or 0), htop + r1 * k, o.parent)
            t.bart = true
            t:Show()
        end
    else
        o.hand:Hide(); o.handL:Hide(); o.handM:Hide(); o.handR:Hide()
    end
    -- on the plain swell the standard needs paper knocked out under it
    o.knock:SetShown(head and not hand)
    if head then
        if not hand then
            local x0, y0 = math.floor(o.cx - s / 2 - 3), math.floor(o.y - s / 2)
            Book.Parchment(o.knock, x0, y0, x0 + s + 6, y0 + s + 2)
            Book.Box(o.knock, x0, y0, x0 + s + 6, y0 + s + 2, o.parent)
        end
        Book.SetSigil(o.sig, side, "row")
        local x0, y0 = math.floor(o.cx - s / 2), top or math.floor(o.y - s / 2 + (hand and 1 or -1))
        Book.Box(o.sig, x0, y0, x0 + s, y0 + s, o.parent)
    else
        o.sig:Hide()
    end
    if not hand then
        local dx = head and math.floor(s / 2 + 7) or 11
        Book.MoveDiamond(o.d1, o.cx - dx, o.y)
        Book.MoveDiamond(o.d2, o.cx + dx, o.y)
    end
end

-- The heading family (test6's, kept by Joe): Morpheus small caps in rubric
-- with the dark-red 1 px shadow; titles carry the ornament under them.
-- Book.TitleCaps(parent, px [, ratio, track]): the caps object for a title.
function Book.TitleCaps(parent, px, ratio, track)
    return Book.Caps(parent, "morph", px, Book.RUBRIC, { ratio = ratio or 0.78, track = track or 0.6, shadow = Book.SHADOW })
end

-- A centred title with the ornament under it: baseline y, ornament orn px
-- below the baseline (default 13), half its rules' span (default 100).
-- Returns the caps object (.width after :Set).
function Book.Heading(parent, text, cx, y, px, orn, half)
    local h = Book.TitleCaps(parent, px)
    h:Set(text, cx, y, "m")
    h.orn = Book.Ornament(parent, cx, y + (orn or 13), half or 100)
    return h
end

-- A sub-heading: Morpheus small caps 15 in rubric with its shadow, and a
-- faded hairline from 10 px after it to x1 (test6's, kept by Joe in round
-- 5). :Set(text, x, y, x1) returns its width.
local Sub = {}
Sub.__index = Sub
function Book.SubHead(parent, px)
    local s = setmetatable({ caps = Book.Caps(parent, "morph", px or 15, Book.RUBRIC,
        { ratio = 0.74, track = 0.6, shadow = Book.SHADOW }) }, Sub)
    s.rule = Book.Solid(parent, "ARTWORK", Book.FADED, 0.35)
    return s
end
function Sub:Set(text, x, y, x1)
    local w = self.caps:Set(text, x, y, "l")
    local rx = math.floor(x + w + 10)
    self.ruled = x1 ~= nil and x1 > rx
    if self.ruled then Book.Box(self.rule, rx, math.floor(y - 4), math.floor(x1), math.floor(y - 3)) end
    self.rule:SetShown(self.ruled)
    return w
end
function Sub:SetShown(on) self.caps:SetShown(on) self.rule:SetShown(on and self.ruled or false) end

-- A kicker line: letterspaced Friz capitals, faded (the date over a title).
function Book.Kicker(parent, px, track, col)
    return Book.Caps(parent, "friz", px or 12, col or Book.FADED, { track = track or 1.2 })
end

-- A filled triangle from 1 px rows (the chevron: 8 px, too small for any
-- texture to beat). open: pointing down; else pointing right.
local Chevron = {}
Chevron.__index = Chevron

function Book.Chevron(parent, rel, ox, oy)
    local c = setmetatable({ rows = {}, rel = rel, ox = ox, oy = oy }, Chevron)
    for i = 1, 6 do c.rows[i] = Book.Solid(parent, "ARTWORK", Book.RUBRIC, 1) end
    return c
end

-- (x, y) as the design's zone line: x = x0 (the column's left), y the baseline.
function Chevron:Set(open, x, y)
    for k = 0, 5 do
        local t = self.rows[k + 1]
        if open then        -- (x, y-8), (x+8, y-8), (x+4, y-2)
            local hw = 4 * (1 - k / 6)
            Book.Box(t, x + 4 - hw, y - 8 + k, x + 4 + hw, y - 7 + k, self.rel, self.ox, self.oy)
        else                -- (x+2, y-10), (x+8, y-6), (x+2, y-2)
            local hh = 4 * (1 - k / 6)
            Book.Box(t, x + 2 + k, y - 6 - hh, x + 3 + k, y - 6 + hh, self.rel, self.ox, self.oy)
        end
    end
end

function Chevron:SetShown(on) for _, t in ipairs(self.rows) do t:SetShown(on) end end

---------------------------------------------------------------------------
-- Names (N2) and their tooltip
---------------------------------------------------------------------------

-- A class's name ink (Book.CLASS_INK), or nil for no class or an unknown
-- one (the caller's ink). 3.8.5-test7: replaces test6's N2 (halfway to the
-- game colour, with a black shadow), which read pale on the paper.
function Book.ClassInk(class)
    return class and Book.CLASS_INK[tostring(class):upper()] or nil
end
Book.N2 = Book.ClassInk      -- the old name, for pages not yet moved over

-- A name string: its class ink, or plain ink for an unknown class; no shadow.
function Book.NameColor(fs, class)
    Book.Color(fs, Book.ClassInk(class) or Book.INK)
    fs:SetShadowOffset(0, 0)
end

-- Names and class words in class ink, everywhere in the book (Joe,
-- 2026-12-17 05:55Z; style guide 1c). Every character's name, the reader's
-- own included, and every class word ("Druid", "paladins") is drawn in its
-- class's ink. Pages pass their strings through these instead of
-- colouring by hand. A name of unknown class stays in the line's ink.

-- "|cffRRGGBB" for a class's ink (Book.CLASS_INK), or nil.
function Book.ClassHex(class)
    local c = Book.ClassInk(class)
    return c and ("|cff%02x%02x%02x"):format(c[1], c[2], c[3]) or nil
end

-- On the client's dark chrome (the book's header plate, the map replay) a
-- name takes the game's own bright class colour, not the paper's ink:
-- r, g, b in 0..1, or nil for an unknown class.
function Book.GameColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[tostring(class):upper()]
    if c then return c.r, c.g, c.b end
end

-- text in the game's class colour (dark chrome), or as it is.
function Book.GameInked(text, class)
    local r, g, b = Book.GameColor(class)
    return r and ("|cff%02x%02x%02x%s|r"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5, text) or text
end

-- text wrapped in its class's ink, or as it is for an unknown class.
function Book.Inked(text, class)
    local hex = Book.ClassHex(class)
    return hex and (hex .. text .. "|r") or text
end

local classWord   -- "druid", "druids" (and the client's names) -> token
local function ClassWords()
    if classWord then return classWord end
    classWord = {}
    for token in pairs(Book.CLASS_INK) do
        local names = { token, ns.ClassName and ns.ClassName(token) }
        for _, t in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
            if type(t) == "table" and rawget(t, token) then names[#names + 1] = rawget(t, token) end
        end
        for _, n in ipairs(names) do
            if type(n) == "string" and n ~= "" then
                n = n:lower()
                classWord[n], classWord[n .. "s"] = token, token
            end
        end
    end
    return classWord
end

-- The class a word names ("Druid", "paladins"), or nil.
function Book.ClassWord(word)
    return word and ClassWords()[word:lower()] or nil
end

-- The reader's names (full and first word) with their class, then the
-- account's other characters: who the book can always ink without being told.
local function Known()
    local out = {}
    local _, me = pcall(UnitClass, "player")
    me = type(me) == "string" and me or nil
    local full = ns.myFull or ns.myName
    for _, n in ipairs(me and { full, ns.myName, ns.DisplayName and full and ns.DisplayName(full) } or {}) do
        if type(n) == "string" and n ~= "" then
            out[#out + 1] = { name = n, class = me }
            out[#out + 1] = { name = n:match("^%S+"), class = me }
        end
    end
    for key, c in pairs(ns.gdb and ns.gdb.chars or {}) do
        if type(c) == "table" and c.class then
            local n = ns.DisplayName and ns.DisplayName(key) or key:match("^[^%-]+")
            if n then
                out[#out + 1] = { name = n, class = c.class }
                out[#out + 1] = { name = n:match("^%S+"), class = c.class }
            end
        end
    end
    return out
end

-- The class of a name the book knows (the reader, the account's characters,
-- or who: a list of { name =, class = }), or nil.
function Book.ClassOf(name, who)
    if not name then return end
    for _, list in ipairs({ who or {}, Known() }) do
        for _, w in ipairs(list) do if w.name == name and w.class then return w.class end end
    end
end

local function Esc(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

-- A plain string with every known name (the reader, the account, who) and
-- every class word inked. Parts already coloured (|c...|r) are left alone,
-- and a class word inside a name ("Charkoalz Rogue") stays the name's, so
-- pass the names a line carries in who, even those of unknown class.
function Book.InkWords(text, who)
    if type(text) ~= "string" or text == "" then return text end
    local names, seen = {}, {}
    for _, list in ipairs({ who or {}, Known() }) do      -- the first word for a name wins
        for _, w in ipairs(list) do
            if type(w.name) == "string" and w.name ~= "" and not seen[w.name] then seen[w.name] = true names[#names + 1] = w end
        end
    end
    table.sort(names, function(a, b) return #a.name > #b.name end)   -- "Biggie Drood" before "Biggie"
    local out = {}
    local pos = 1
    while pos <= #text do
        local a, b = text:find("|c%x%x%x%x%x%x%x%x.-|r", pos)
        local plain = text:sub(pos, (a or #text + 1) - 1)
        -- names first, held as \1n\2 so their letters aren't read again
        local held = {}
        plain = plain:gsub("<[^>]*>", function(m)     -- a guild's name is its own
            held[#held + 1] = m
            return "\1" .. #held .. "\2"
        end)
        for _, w in ipairs(names) do
            plain = plain:gsub("%f[%w]" .. Esc(w.name) .. "%f[^%w]", function(m)
                held[#held + 1] = w.class and Book.Inked(m, w.class) or m
                return "\1" .. #held .. "\2"
            end)
        end
        plain = plain:gsub("%f[%a](%a+)%f[%A]", function(word)
            local token = Book.ClassWord(word)
            return token and Book.Inked(word, token) or word
        end)
        plain = plain:gsub("\1(%d+)\2", function(i) return held[tonumber(i)] end)
        out[#out + 1] = plain
        if not a then break end
        out[#out + 1] = text:sub(a, b)
        pos = b + 1
    end
    return table.concat(out)
end

-- Lines cut from one inked string: a colour left open at a line's end is
-- closed there and opened again on the next line.
function Book.CarryInk(lines)
    local open
    for i, s in ipairs(lines) do
        if open then s = open .. s end
        open = nil
        local last
        for code in s:gmatch("|c%x%x%x%x%x%x%x%x") do last = code end
        if last then
            local tail = s:match(".*(|c%x%x%x%x%x%x%x%x.*)$")
            if tail and not tail:find("|r", 1, true) then open = last s = s .. "|r" end
        end
        lines[i] = s
    end
    return lines
end

-- One word of prose laid as its own string: its class when the core of it is
-- a known name or a class word, and the punctuation around the core
-- (lead, core, trail) so only the word takes the ink. full: the word as
-- written when the page shows less of it (the drop cap took its letter).
function Book.InkPiece(word, who, full)
    local lead, core, trail = word:match("^([^%w]*)(.-)([^%w]*)$")
    local check = core
    if full then check = full:match("^[^%w]*(.-)[^%w]*$") end
    local poss = check:match("^(.-)'s$")
    local class = Book.ClassOf(check, who) or (poss and Book.ClassOf(poss, who)) or Book.ClassWord(check)
    if not class then return nil end
    if poss and core:sub(-2) == "'s" then core, trail = core:sub(1, -3), "'s" .. trail end
    return class, lead, core, trail
end

---------------------------------------------------------------------------
-- The book's tooltip (3.10; Joe picked "B, gilt hairline", 2026-12-18
-- 02:20Z; stylist/310-tooltips/). The game's own GameTooltip, its edge in
-- the war table's gold (Hud.lua, style guide 6b), in one order everywhere:
--   1 title: class, item quality or laurel tier colour; the book's own
--     emblem inline before it, where the thing has one
--   2 what it is (white)      3 context (grey): guild, "You", "Dropped by"
--   a gilt hairline           4 figures: grey label left, value right
--   5 a state, in its colour  6 the hint last, green, "Click to ..."
-- The edge goes back to the game's own when the tooltip hides or is taken
-- by anyone else, so the game's and other addons' tooltips are untouched.
---------------------------------------------------------------------------
local Tip = {}
Book.Tip = Tip
Tip.EDGE = { 1, 0.82, 0 }                -- the war table's gold edge
Tip.HAIR = { 1, 0.82, 0, 0.75 }          -- the hairline (art director: not too quiet)
Tip.WHAT = { 1, 1, 1 }
Tip.GREY = { 0.8, 0.8, 0.8 }
Tip.LABEL = { 0.63, 0.63, 0.63 }
Tip.HEAD = { 1, 0.82, 0 }
Tip.HINT = { 0.1, 1, 0.1 }
Tip.DEATH = { 1, 0.5, 0.4 }
Tip.GRUDGE = { 0.8, 0.25, 0.2 }
Tip.ICON = 18
-- a laurel's tier in the game's item-quality colours, as WoW players read them
Tip.TIER = { common = { 1, 1, 1 }, uncommon = { 0.12, 1, 0 }, rare = { 0, 0.44, 0.87 } }

local dressed, opening, hooked = false, false, false
local rules, nrules = {}, 0
local function Edge(r, g, b)
    local t = GameTooltip
    local ns9 = t.NineSlice
    if type(ns9) == "table" and type(ns9.SetBorderColor) == "function" then ns9:SetBorderColor(r, g, b)
    elseif type(t.SetBackdropBorderColor) == "function" then t:SetBackdropBorderColor(r, g, b) end
end
local function Undress()
    for i = 1, nrules do rules[i]:Hide() end
    nrules = 0
    if not dressed then return end
    dressed = false
    local c = TOOLTIP_DEFAULT_COLOR
    Edge(c and c.r or 1, c and c.g or 1, c and c.b or 1)
end
Tip.Undress = Undress

-- Open the tooltip on owner (as GameTooltip:SetOwner) and dress it.
function Tip.Open(owner, anchor)
    local t = GameTooltip
    if not t then return end
    if not hooked then
        hooked = true
        if type(t.HookScript) == "function" then t:HookScript("OnHide", Undress) end
        if type(hooksecurefunc) == "function" then hooksecurefunc(t, "SetOwner", function() if not opening then Undress() end end) end
    end
    opening = true
    t:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    opening = false
    Undress()
    dressed = true
    Edge(Tip.EDGE[1], Tip.EDGE[2], Tip.EDGE[3])
end

-- An inline emblem from the book's art: file under Art/book, the cell's
-- pixel box in it, the file's size, and an optional tint (0-1).
function Tip.Icon(file, x0, y0, x1, y1, w, h, tint)
    local s = ("|T%s%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d"):format(Book.ART, file, Tip.ICON, Tip.ICON, w, h, x0, x1, y0, y1)
    if tint then s = s .. (":%d:%d:%d"):format(tint[1] * 255, tint[2] * 255, tint[3] * 255) end
    return s .. "|t "
end
-- a side's banner from faction.tga (row 0: Alliance 256, Horde 384)
function Tip.Banner(side)
    if side ~= "Alliance" and side ~= "Horde" then return nil end
    local x = side == "Alliance" and 256 or 384
    return Tip.Icon("faction", x + 9, 3, x + 118, 125, 512, 512)
end

local function Line(text, c, wrap) GameTooltip:AddLine(text, c[1], c[2], c[3], wrap) end
function Tip.Title(text, c, icon) Line((icon or "") .. text, c or Tip.WHAT) end
function Tip.What(text) Line(text, Tip.WHAT) end
function Tip.Note(text, wrap) Line(text, Tip.GREY, wrap) end
function Tip.Head(text) Line(text, Tip.HEAD) end
function Tip.State(text, c) Line(text, c or Tip.WHAT) end
function Tip.Fig(label, value, c)
    c = c or Tip.WHAT
    GameTooltip:AddDoubleLine(label, tostring(value), Tip.LABEL[1], Tip.LABEL[2], Tip.LABEL[3], c[1], c[2], c[3])
end
-- the gilt hairline: a spacer line with a gold rule across its middle
function Tip.Rule()
    local t = GameTooltip
    t:AddLine(" ")
    local n = type(t.NumLines) == "function" and t:NumLines() or 0
    n = tonumber(n or 0) or 0
    local fs = _G["GameTooltipTextLeft" .. n]
    if type(fs) ~= "table" or type(t.CreateTexture) ~= "function" then return end
    nrules = nrules + 1
    local r = rules[nrules]
    if not r then r = t:CreateTexture(nil, "ARTWORK") rules[nrules] = r end
    r:SetColorTexture(Tip.HAIR[1], Tip.HAIR[2], Tip.HAIR[3], Tip.HAIR[4])
    r:ClearAllPoints()
    -- 6 px down the spacer line (12 px): its middle
    r:SetPoint("TOPLEFT", fs, "TOPLEFT", 0, -6)
    r:SetPoint("RIGHT", t, "RIGHT", -10, 0)
    r:SetHeight(1)
    r:Show()
end
function Tip.Hint(text)
    GameTooltip:AddLine(" ")
    Line(text, Tip.HINT)
end
function Tip.Times(n) return n == 1 and "once" or n == 2 and "twice" or (n .. " times") end

-- What a foe's tooltip says (prose and rows alike). who: Chronicler's
-- name run, or a kill/death entry turned into one.
function Book.FoeTooltip(owner, who, me)
    if not who or not GameTooltip then return end
    Tip.Open(owner, "ANCHOR_RIGHT")
    local name = who.name or ns.DisplayName(who.key) or who.text or "Unknown"
    local c = { 0.9, 0.9, 0.9 }
    if who.class and ns.ClassColor then c = { ns.ClassColor(who.class) } end
    -- the side's banner where the book knows it: yours, or a foe's (the other side)
    local ok, mine = pcall(UnitFactionGroup, "player")
    if not ok or type(mine) ~= "string" then mine = nil end
    local side = who.side or ((who.me or who.mine) and mine)
        or (((who.slain or 0) > 0 or (who.slew or 0) > 0 or who.foe) and mine and (mine == "Horde" and "Alliance" or "Horde")) or nil
    Tip.Title(name, c, Tip.Banner(side))
    local desc = ns.Foes and ns.Foes.Describe and ns.Foes.Describe(who.level, who.race, who.class) or ""
    if desc ~= "" then Tip.What((who.level and "Level " or "") .. desc) end
    if who.guild then Tip.Note("<" .. who.guild .. ">") end
    if who.me then Tip.Note("You") elseif who.mine then Tip.Note("One of your characters") end
    if who.shot then Tip.Note(("Screenshot #%d"):format(who.shot)) end
    local grudge = who.key and ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(who.key)
    if (who.slain or 0) > 0 or (who.slew or 0) > 0 or grudge then Tip.Rule() end
    if (who.slain or 0) > 0 then Tip.Fig("Slain this campaign", Tip.Times(who.slain), Tip.HEAD) end
    if (who.slew or 0) > 0 then Tip.Fig("They slew " .. (me or "you"), Tip.Times(who.slew), Tip.DEATH) end
    if grudge then Tip.State("Grudge held", Tip.GRUDGE) end
    if who.waypoint then Tip.Hint("Click to set a waypoint here") end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Every name in class ink can be hovered (Joe, 2026-12-17: "if it's a class
-- colored name, it should be able to be moused over to get a tooltip";
-- style guide 1c). A page that inks a name hangs a hover on it with
-- HoverName (the whole string is the name) or HoverInked (names inked inside
-- a line). Class words ("warrior", "Druids") are not people: no hover.
---------------------------------------------------------------------------

local function Plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- What the book knows of a name: the reader, the account's characters, a
-- grudge, someone read this session. more: what the page knows already
-- (key, level, race, guild, slain, slew, ...), which wins.
function Book.WhoIs(name, class, more)
    local who = {}
    for k, v in pairs(more or {}) do who[k] = v end
    who.name = who.name or name
    who.class = who.class or class
    name = who.name
    if type(name) ~= "string" or name == "" then return who end
    local full = ns.myFull or ns.myName
    local me = { full, ns.myName, full and ns.DisplayName and ns.DisplayName(full), full and full:match("^%S+") }
    for i = 1, 4 do if me[i] and me[i] == name then who.me = true end end
    if who.me then
        local ok, _, cls = pcall(UnitClass, "player")
        if ok and type(cls) == "string" then who.class = who.class or cls end
        local lok, lv = pcall(UnitLevel, "player")
        if lok and type(lv) == "number" and lv > 0 then who.level = who.level or lv end
        local rok, race = pcall(UnitRace, "player")
        if rok and type(race) == "string" then who.race = who.race or race end
        local gok, guild = pcall(GetGuildInfo, "player")
        if gok and type(guild) == "string" and guild ~= "" then who.guild = who.guild or guild end
        return who
    end
    for key, c in pairs(ns.gdb and ns.gdb.chars or {}) do
        local n = type(c) == "table" and (ns.DisplayName and ns.DisplayName(key) or key:match("^[^%-]+"))
        if n and (n == name or n:match("^%S+") == name) then
            who.mine, who.key = true, who.key or key
            who.class, who.level = who.class or c.class, who.level or c.level
            return who
        end
    end
    local key = who.key or name
    local r = ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(key)
    if type(r) == "table" then
        who.class, who.level, who.race, who.guild = who.class or r.class, who.level or r.lv, who.race or r.ra, who.guild or r.gu
    end
    local i = ns.Foes and ns.Foes.info and ns.Foes.info[key]
    if type(i) == "table" then
        who.level, who.race, who.guild = who.level or i.lv, who.race or i.ra, who.guild or i.gu
    end
    return who
end

-- The hover over a name: the player tooltip (FoeTooltip). under: the row or
-- card beneath the name, which keeps its highlight and its click.
local function Under(self, script, ...)
    local u = self.under
    if u and u:IsVisible() then
        local f = u:GetScript(script)
        if f then f(u, ...) end
    end
end

local function NameHot(fs, i)
    fs.nameHots = fs.nameHots or {}
    local h = fs.nameHots[i]
    if h then return h end
    h = CreateFrame("Button", nil, fs.hoverHost or fs:GetParent())   -- hoverHost: a frame to hang it on instead
    h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    h:SetScript("OnEnter", function(self)
        Under(self, "OnEnter")
        if self.who then Book.FoeTooltip(self, self.who) end
    end)
    h:SetScript("OnLeave", function(self)
        GameTooltip_Hide()
        local u = self.under
        if not (u and u.IsMouseOver and u:IsMouseOver()) then Under(self, "OnLeave") end
    end)
    h:SetScript("OnClick", function(self, button) Under(self, "OnClick", button) end)
    -- its class ink, or the ink of the string it sits in
    Book.Hover.Words(h, fs, { name = function()
        local cls = h.who and h.who.class
        return cls and Book.CLASS_INK[cls] and Book.ClassInk(cls) or Book.INK
    end })
    h:Hide()
    if i == 1 then
        -- the hovers come and go with their string
        local function Follow()
            local on = fs:IsShown()
            for _, x in ipairs(fs.nameHots) do x:SetShown(on and x.who ~= nil) end
        end
        hooksecurefunc(fs, "Show", Follow)
        hooksecurefunc(fs, "Hide", Follow)
        hooksecurefunc(fs, "SetShown", Follow)
    end
    fs.nameHots[i] = h
    return h
end

-- Where fs's text starts inside its own box (a sized, centred string).
local function Lead(fs)
    local j = fs.GetJustifyH and fs:GetJustifyH()
    local spare = (fs:GetWidth() or 0) - (fs:GetStringWidth() or 0)
    if spare <= 0 or j == "LEFT" then return 0 end
    return j == "RIGHT" and spare or spare / 2
end

-- Width in UI units of plain text in fs's own font (fs keeps its text).
local function Span(fs, text)
    if text == "" then return 0 end
    local was = fs:GetText()
    fs:SetText(text)
    local w = fs:GetStringWidth() or 0
    fs:SetText(was)
    return w
end

local function Hang(fs, i, who, under, x, w)
    local h = NameHot(fs, i)
    h.who, h.under = who, under
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", fs, "TOPLEFT", x, 0)
    h:SetPoint("BOTTOMRIGHT", fs, "BOTTOMLEFT", x + w, 0)
    local base = (under and under:GetFrameLevel()) or fs:GetParent():GetFrameLevel()
    if fs.hoverHost then base = math.max(base, fs.hoverHost:GetFrameLevel()) end
    h:SetFrameLevel(base + 2)
    h:SetShown(fs:IsShown())
end

local function Clear(fs, from)
    for k = from, #(fs.nameHots or {}) do
        local h = fs.nameHots[k]
        h.who, h.under = nil, nil
        h:Hide()
    end
end

-- fs is one name: who is Book.WhoIs's table, or a name's string (class: its
-- class), or nil for none (the hover goes).
function Book.HoverName(fs, who, under, class)
    if type(who) == "string" then who = who ~= "" and Book.WhoIs(who, class) or nil end
    local text = fs:GetText()
    if not who or not text or text == "" then Clear(fs, 1) return end
    Hang(fs, 1, who, under, Lead(fs), fs:GetStringWidth() or 0)
    Clear(fs, 2)
end

-- fs is a line with names inked in it (Book.InkWords, Inked, InkPiece): a
-- hover over each inked run that is a known name (the reader, the account,
-- who: { name =, class =, ... } as InkWords takes). Returns how many.
function Book.HoverInked(fs, who, under)
    local text = fs:GetText() or ""
    local n, pos, lead = 0, 1, nil
    while true do
        local a, b, run = text:find("|c%x%x%x%x%x%x%x%x(.-)|r", pos)
        if not a then break end
        local name = run:match("^(.-)'s$") or run
        local class = Book.ClassOf(name, who)
        if class then
            local more
            for _, e in ipairs(who or {}) do if e.name == name then more = e break end end
            lead = lead or Lead(fs)
            n = n + 1
            Hang(fs, n, Book.WhoIs(name, class, more), under, lead + Span(fs, Plain(text:sub(1, a - 1))), Span(fs, name))
        end
        pos = b + 1
    end
    Clear(fs, n + 1)
    return n
end

---------------------------------------------------------------------------
-- Class tiles: red; bevelled gold for an honour; dark for a death
---------------------------------------------------------------------------

local Tile = {}
Tile.__index = Tile

function Book.Tile(parent, rel, ox, oy)
    local t = setmetatable({ rel = rel, ox = ox, oy = oy, parts = {} }, Tile)
    for i = 1, 5 do t.parts[i] = Book.Solid(parent, "ARTWORK", Book.INK, 1, i - 4) end
    t.icon = parent:CreateTexture(nil, "ARTWORK", nil, 3)
    t.q = Book.Str(parent, "morph", 15, { 214, 168, 82 }, "OVERLAY")
    return t
end

local function Fill(t, col, x0, y0, x1, y1, tile)
    local r, g, b = RGB(col)
    t:SetColorTexture(r, g, b, 1)
    Book.Box(t, x0, y0, x1, y1, tile.rel, tile.ox, tile.oy)
    t:Show()
end

-- kind: "red", "gold" or "dark"; (x, y) the tile's top-left; size in px
-- (the design's 22: rects as PIL draws them, edges inclusive).
function Tile:Set(kind, class, x, y, size)
    local p = self.parts
    local inner
    if kind == "gold" then
        Fill(p[1], { 52, 28, 6 }, x - 4, y - 4, x + size + 5, y + size + 5, self)
        Fill(p[2], { 246, 206, 112 }, x - 3, y - 3, x + size + 4, y + size + 4, self)
        Fill(p[3], { 150, 98, 30 }, x + size + 1, y, x + size + 4, y + size + 4, self)
        Fill(p[4], { 150, 98, 30 }, x, y + size + 1, x + size + 4, y + size + 4, self)
        Fill(p[5], { 70, 40, 8 }, x, y, x + size + 1, y + size + 1, self)
        inner = { x + 1, y + 1, size - 2 }
    else
        local rim, ground = { 176, 128, 52 }, { 110, 16, 10 }
        if kind == "dark" then rim, ground = Book.FADED, Book.INK end
        Fill(p[1], { 60, 30, 10 }, x - 1, y - 1, x + size + 2, y + size + 2, self)
        Fill(p[2], rim, x, y, x + size + 1, y + size + 1, self)
        Fill(p[3], ground, x + 2, y + 2, x + size - 1, y + size - 1, self)
        p[4]:Hide()
        p[5]:Hide()
        inner = { x + 2, y + 2, size - 4 }
    end
    local tex = class and ("Interface\\Icons\\ClassIcon_" .. class)
    if kind == "dark" and not class then tex = C and C.TEX_SKULL end
    if tex then
        self.icon:SetTexture(tex)
        self.icon:SetTexCoord(0, 1, 0, 1)
        self.icon:SetAlpha(kind == "dark" and 0.6 or 1)
        Book.Box(self.icon, inner[1], inner[2], inner[1] + inner[3], inner[2] + inner[3], self.rel, self.ox, self.oy)
        self.icon:Show()
        self.q:Hide()
    else
        self.icon:Hide()
        self.q:SetText("?")
        self.q:Show()
        Book.Put(self.q, x + size / 2 + 0.5, y + size / 2 + 6, "m", self.rel, self.ox, self.oy)
    end
end

function Tile:Hide()
    for _, t in ipairs(self.parts) do t:Hide() end
    self.icon:Hide()
    self.q:Hide()
end

---------------------------------------------------------------------------
-- The gilt band behind an honour row (S3b): (222,150,44) at 160/255; in
-- over the first 6% of its width, out from 55% to the end on a power of
-- 1.4 (three straight pieces); top and bottom soften over 4 px unless it
-- joins a neighbouring band.
---------------------------------------------------------------------------

local BAND_U = { 0, 0.06, 0.55, 0.70, 0.85, 1 }
local BAND_V = { 0, 1, 1, (2 / 3) ^ 1.4, (1 / 3) ^ 1.4, 0 }
local BAND_COL, BAND_A = { 222, 150, 44 }, 160 / 255

local Band = {}
Band.__index = Band

-- col, a: another colour and strength (the Ledger's rubric band); default
-- gilt at the deeds' 160/255. A number alone in col's place is a strength
-- (the Warpath tab's "read before" divider is 150).
function Book.Band(parent, rel, ox, oy, col, a)
    if type(col) == "number" then col, a = nil, col end
    return setmetatable({ parent = parent, rel = rel, ox = ox, oy = oy, strips = {}, n = 0, col = col, a = a }, Band)
end

function Band:Strip(i)
    local s = self.strips[i]
    if not s then
        s = {}
        for k = 1, #BAND_U - 1 do
            s[k] = self.parent:CreateTexture(nil, "BACKGROUND", nil, 2)
            s[k]:SetColorTexture(1, 1, 1, 1)
        end
        self.strips[i] = s
    end
    return s
end

-- alpha (optional): the band's strength, 0-1, over the band's own (Ledger:
-- Book.Band's colour and strength) and the default 160/255 (the Grudges
-- spec's is 150/255).
function Band:Set(x0, x1, y0, y1, roundTop, roundBot, alpha)
    local r, g, b = RGB(self.col or BAND_COL)
    local strength = alpha or self.a or BAND_A
    local rows = {}
    local h = y1 - y0
    local t0, t1 = y0, y1
    if roundTop then for i = 0, 3 do rows[#rows + 1] = { y0 + i, y0 + i + 1, (i + 0.5) / 4 } end t0 = y0 + 4 end
    if roundBot then t1 = y1 - 4 end
    if t1 > t0 then rows[#rows + 1] = { t0, t1, 1 } end
    if roundBot then for i = 3, 0, -1 do rows[#rows + 1] = { y1 - i - 1, y1 - i, (i + 0.5) / 4 } end end
    if h <= 8 then rows = { { y0, y1, 0.5 } } end
    for i, row in ipairs(rows) do
        local s = self:Strip(i)
        for k = 1, #BAND_U - 1 do
            local xa, xb = x0 + (x1 - x0) * BAND_U[k], x0 + (x1 - x0) * BAND_U[k + 1]
            local a = strength * row[3]
            s[k]:SetGradient("HORIZONTAL", CreateColor(r, g, b, a * BAND_V[k]), CreateColor(r, g, b, a * BAND_V[k + 1]))
            Book.Box(s[k], xa, row[1], xb, row[2], self.rel, self.ox, self.oy)
            s[k]:Show()
        end
    end
    for i = #rows + 1, #self.strips do for _, t in ipairs(self.strips[i]) do t:Hide() end end
end

function Band:Hide()
    for _, s in ipairs(self.strips) do for _, t in ipairs(s) do t:Hide() end end
end

---------------------------------------------------------------------------
-- The inset sheet: a pasted sheet a touch paler than the page, with a soft
-- shadow and no stack, a fixed size, scrolling inside with the crimson bar.
-- rect: the sheet {x0, y0, x1, y1} (PIL's, edges inclusive); win: the
-- window the rows scroll in {x0, y0, x1, y1}; cord: {x, y0, y1} of the bar.
---------------------------------------------------------------------------

local Sheet = {}
Sheet.__index = Sheet
Book.FADE = 16                     -- px of fade at an edge with more beyond

-- A texture piece over [x0,x1) x [y0,y1) with texcoords [u0,u1] x [v0,v1],
-- less a hole (a rect it must not cover): up to four pieces.
local function Piece(parent, file, x0, y0, x1, y1, u0, u1, v0, v1, hole)
    local function Tex(a, b, c, d)
        if c - a < 0.01 or d - b < 0.01 then return end
        local t = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetTexture(file)
        local fu = function(x) return u0 + (u1 - u0) * (x - x0) / (x1 - x0) end
        local fv = function(y) return v0 + (v1 - v0) * (y - y0) / (y1 - y0) end
        t:SetTexCoord(fu(a), fu(c), fv(b), fv(d))
        Book.Box(t, a, b, c, d)
    end
    if not hole or hole[1] >= x1 or hole[3] <= x0 or hole[2] >= y1 or hole[4] <= y0 then
        return Tex(x0, y0, x1, y1)
    end
    local hx0, hy0, hx1, hy1 = math.max(x0, hole[1]), math.max(y0, hole[2]), math.min(x1, hole[3]), math.min(y1, hole[4])
    Tex(x0, y0, x1, hy0)          -- above the hole
    Tex(x0, hy1, x1, y1)          -- below
    Tex(x0, hy0, hx0, hy1)        -- left
    Tex(hx1, hy0, x1, hy1)        -- right
end

-- A 9-slice drawn 1:1 (a texture px is a render px), cut at `cut` px, over
-- [x0,x1) x [y0,y1); hole: a rect left uncovered (the sheet over its shadow).
local function NineSlice(parent, file, size, cut, x0, y0, x1, y1, hole)
    local xs, ys = { x0, x0 + cut, x1 - cut, x1 }, { y0, y0 + cut, y1 - cut, y1 }
    local ts = { 0, cut / size, 1 - cut / size, 1 }
    for j = 1, 3 do
        for i = 1, 3 do
            Piece(parent, file, xs[i], ys[j], xs[i + 1], ys[j + 1], ts[i], ts[i + 1], ts[j], ts[j + 1], hole)
        end
    end
end
Book.NineSlice = NineSlice

-- 3.8.5-test7: the sheet is a frame printed into the paper (Book.Frame),
-- no longer a pasted card, and it is kept inside its page's safe rect
-- (Book.Fit): the frame never reaches the frayed leaf edges, the spine's
-- shadow or the footer row (Joe: "the in-page frames shouldn't overlap with
-- the page leaf fraying"). A rect that reaches past it is pulled in, and the
-- window's right and foot and the bar move with the edge they sit by.
-- 3.9.0 (Joe, 2026-12-16): every sheet is raised cardstock (Book.Raised,
-- the Battlegrounds tab's look) unless `look` (or Book.SHEET_LOOK) says
-- "printed". The card is drawn on the parent's BACKGROUND layer, under
-- anything printed on the parent; s:Repaint() lays it again after a change
-- to Book.RAISED.
Book.SHEET_LOOK = "raised"
function Book.Sheet(parent, rect, win, cord, look)
    local fit = Book.Fit({ rect[1], rect[2], rect[3] + 1, rect[4] + 1 }, nil, true)
    local d = { fit[1] - rect[1], fit[2] - rect[2], fit[3] - 1 - rect[3], fit[4] - 1 - rect[4] }
    rect = { fit[1], fit[2], fit[3] - 1, fit[4] - 1 }
    -- the window keeps its top-left (the rows' origin, so a page's layout
    -- doesn't move); its right and foot come in with the frame's
    win = { win[1], win[2], win[3] + math.min(0, d[3]), win[4] + math.min(0, d[4]) }
    cord = { cord[1] + math.min(0, d[3]), cord[2] + math.max(0, d[2]), cord[3] + math.min(0, d[4]) }
    local s = setmetatable({ rect = rect, win = win, cord = cord, scroll = 0, content = 0, items = {} }, Sheet)
    -- look: "raised", "printed", or a look table (the Battlegrounds tab's BG.RAISED);
    -- 3.10: "bare", a window and its bar only, for rows that scroll on a
    -- plate already drawn round them (Foes of Note's tables): no frame, no card
    look = look or Book.SHEET_LOOK
    if look ~= "bare" then
        s.print = Book.Frame(parent)
        s.print:Set(rect[1], rect[2], rect[3] + 1, rect[4] + 1)
    end
    if look ~= "printed" and look ~= "bare" then
        local L = type(look) == "table" and look or Book.RAISED
        s.print:SetShown(L.frame and true or false)
        s.raised = Book.Raised(parent, "sheet", L)
        s:Repaint()
    end
    -- the window and its scroll child, whose top-left is the window's at scroll 0
    local sf = CreateFrame("ScrollFrame", nil, parent)
    Book.Box(sf, win[1], win[2], win[3], win[4])
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize((win[3] - win[1]) / 1.2, (win[4] - win[2]) / 1.2)
    sf:SetScrollChild(child)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, delta) s:SetScroll(s.scroll - delta * (s.step or 27)) end)
    s.frame, s.child = sf, child
    -- the bar (chrome.tga): a groove with finials and a crimson thumb, inside
    -- the sheet's right edge, centred on the cord's x
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetFrameLevel(sf:GetFrameLevel() + 2)
    Book.Box(bar, cord[1] - 8, cord[2] - 6, cord[1] + 10, cord[3] + 8)
    s.bar = bar
    s.groove = { bar:CreateTexture(nil, "ARTWORK"), bar:CreateTexture(nil, "ARTWORK"), bar:CreateTexture(nil, "ARTWORK") }
    s.thumb = CreateFrame("Button", nil, bar)
    s.thumb:SetFrameLevel(bar:GetFrameLevel() + 1)
    s.thumbArt = {}
    for i = 1, 5 do s.thumbArt[i] = s.thumb:CreateTexture(nil, "ARTWORK") end
    s.thumb:RegisterForDrag("LeftButton")
    s.thumb:SetScript("OnDragStart", function(self)
        local _, cy = GetCursorPosition()
        s.drag = { cy = cy / (self:GetEffectiveScale() or 1), at = s.scroll }
        self:SetScript("OnUpdate", function(me)
            local _, y = GetCursorPosition()
            y = y / (me:GetEffectiveScale() or 1)
            local d = s.drag
            if not d then return end
            local track = (s.cord[3] - s.cord[2]) - s.th
            if track > 0 then s:SetScroll(d.at + (d.cy - y) * 1.2 / track * s:Range()) end
        end)
    end)
    s.thumb:SetScript("OnDragStop", function(self) s.drag = nil self:SetScript("OnUpdate", nil) end)
    return s
end

function Sheet:Repaint()
    if self.raised then self.raised:Set(self.rect[1], self.rect[2], self.rect[3] + 1, self.rect[4] + 1) end
end

function Sheet:Height() return self.win[4] - self.win[2] end
function Sheet:Range() return math.max(0, self.content - self:Height()) end

-- Rows register their place in the content (px from its top) so the sheet
-- can fade them at an edge: item = { frame, top, bottom }.
function Sheet:Clear() self.items = {} end
function Sheet:Add(frame, top, bottom) self.items[#self.items + 1] = { frame, top, bottom } end

function Sheet:SetContent(h)
    self.content = h
    self.child:SetHeight(math.max(h, self:Height()) / 1.2)
    self:SetScroll(self.scroll)
end

function Sheet:SetScroll(px)
    px = math.max(0, math.min(px or 0, self:Range()))
    self.scroll = px
    self.frame:SetVerticalScroll(px / 1.2)
    self:Update()
end

-- The bar (only while the content overflows) and the fades (only at an
-- edge with more beyond it).
function Sheet:Update()
    local h, range = self:Height(), self:Range()
    local over = range > 0
    self.bar:SetShown(over)
    if over then
        local cx, c0, c1 = self.cord[1], self.cord[2], self.cord[3]
        local ox, oy = cx - 8, c0 - 6
        Book.Groove(self.groove, cx, c0, c1, self.bar, ox, oy)
        local len = c1 - c0
        local th = math.max(Book.ARTS.scroll.min, math.floor(len * math.min(1, h / self.content)))
        local ty = c0 + math.floor((len - th) * (self.scroll / range))
        self.th = th
        Book.Box(self.thumb, cx - 7, ty - 1, cx + 10, ty + th + 6, self.bar, ox, oy)
        Book.Thumb(self.thumbArt, cx, ty, th, self.thumb, cx - 7, ty - 1)
    end
    local fadeTop, fadeBot = self.scroll > 0.5, self.scroll < range - 0.5
    local top, bot = self.scroll, self.scroll + h
    for _, it in ipairs(self.items) do
        local f, a0, a1 = it[1], it[2], it[3]
        local a = 1
        local mid = (a0 + a1) / 2
        if fadeTop then a = math.min(a, math.max(0, (mid - top) / Book.FADE)) end
        if fadeBot then a = math.min(a, math.max(0, (bot - mid) / Book.FADE)) end
        f:SetAlpha(math.min(1, a))
    end
end

---------------------------------------------------------------------------
-- Reckoning rows: label, dotted leader, value (EB Garamond Bold, rubric,
-- faux bold)
---------------------------------------------------------------------------

local Reckon = {}
Reckon.__index = Reckon

-- px: the label's size (default 18; the Settings tab's ledger line is 17)
function Book.Reckon(parent, px)
    local r = setmetatable({}, Reckon)
    r.label = Book.Str(parent, "friz", px or 18, Book.INK)
    r.value = Book.Bold(Book.Str(parent, "garb", 21, Book.RUBRIC))
    -- 3.9.0 (test13): dotted, as every leader row (style guide 7, type kit ink_dots)
    r.parent, r.dots = parent, {}
    return r
end

-- labels at x0, values right at x1 (the bold copy 1 px further), baseline y
function Reckon:Set(label, value, x0, x1, y)
    Book.Set(self.label, label)
    Book.Set(self.value, value)
    Book.Put(self.label, x0, y, "l")
    Book.Put(self.value, x1 - 1, y, "r")
    local lx = math.floor(x0 + Book.Wpx(self.label) + 10)
    local rx = math.floor(x1 - (Book.Wpx(self.value) + 1) - 10)
    -- a 2 px dot every 6 px on the page's grid, on the baseline
    local x, n = math.ceil(lx / 6) * 6, 0
    while x < rx do
        n = n + 1
        local d = self.dots[n]
        if not d then d = Book.Solid(self.parent, "ARTWORK", Book.FADED2, 1) self.dots[n] = d end
        Book.Box(d, x - 1, y - 2, x + 1, y)
        d:Show()
        x = x + 6
    end
    for k = n + 1, #self.dots do self.dots[k]:Hide() end
end

---------------------------------------------------------------------------
-- The book's own art
---------------------------------------------------------------------------

-- The book's art and its drop shadow, from Book.ARTS (BookChrome.lua):
-- ARTS.book packs the art in pieces { x0, y0, x1, y1 on the art, u, v in
-- the file's px }, its top-left on the canvas at ARTS.book.at.
function Book.Art(f)
    local A = Book.ARTS.book
    local ox, oy, n = A.at[1], A.at[2], A.texel
    f.artTex = {}
    for _, p in ipairs(A.pieces) do
        local t = f:CreateTexture(nil, "BACKGROUND", nil, -6)
        f.artTex[#f.artTex + 1] = t
        t:SetTexture(A.file)
        local w, h = p[3] - p[1], p[4] - p[2]
        t:SetTexCoord(p[5] / n, (p[5] + w) / n, p[6] / n, (p[6] + h) / n)
        Book.Box(t, ox + p[1], oy + p[2], ox + p[3], oy + p[4], f)
    end
    -- the drop shadow on the scene, a 9-slice whose shape edge is .edge px in
    local S = Book.ARTS.bookShadow
    local sh = CreateFrame("Frame", nil, f)
    sh:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    sh:SetAllPoints(f)
    local r = S.rect
    NineSlice(sh, S.file, S.size, S.cut, r[1] - S.edge, r[2] - S.edge, r[3] + S.edge, r[4] + S.edge)
    return sh
end

---------------------------------------------------------------------------
-- Fonts load late on this client: the probe saw SetFont return false for
-- EB Garamond and GetStringWidth measure Friz, yet the text drew in
-- Garamond later. Set every face on strings as soon as the addon loads (so
-- the client has them by the time the book opens), and give pages a
-- signature of measured widths: when it changes, lay out again.
---------------------------------------------------------------------------

pre = CreateFrame("Frame", nil, UIParent)
pre:SetSize(1, 1)
pre:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
pre:SetAlpha(0)
Book.pre = pre
local SAMPLE = "Winterspring \226\128\148 21 slain, #11\226\128\147#31"
for _, face in ipairs({ "gari", "garb", "friz", "morph", "narrow" }) do
    local fs = Book.Str(pre, face, 18)
    fs:SetText(SAMPLE)
    fs:SetPoint("BOTTOMLEFT")
end

function Book.FontSig()
    local out = {}
    for i, face in ipairs({ "gari", "garb", "morph" }) do
        out[i] = math.floor(Book.Measure(face, 18, SAMPLE) * 10 + 0.5)
    end
    return table.concat(out, ",")
end

-- After the book opens: check the faces a few times over the next seconds
-- and call relayout() whenever what they measure has changed.
function Book.Settle(relayout)
    local last = Book.FontSig()
    local tries = 0
    local function Check()
        tries = tries + 1
        local took = Book.Refont()
        local now = Book.FontSig()
        if took or now ~= last then
            last = now
            relayout()
        end
        if tries < 6 then C_Timer.After(0.25 * tries, Check) end
    end
    C_Timer.After(0, Check)
end

---------------------------------------------------------------------------
-- A lozenge (a diamond taller than wide: the What's New notes' mark, 8 x 10)
-- from 1 px rows, as the chevron is built; :Move(cx, cy), :SetShown,
-- :Color.
---------------------------------------------------------------------------

local Lozenge = {}
Lozenge.__index = Lozenge

function Book.Lozenge(parent, w, h, col, layer, rel, ox, oy)
    local z = setmetatable({ rows = {}, w = w, h = h, rel = rel, ox = ox, oy = oy }, Lozenge)
    for i = 1, h do z.rows[i] = Book.Solid(parent, layer or "ARTWORK", col or Book.RUBRIC, 1) end
    return z
end

function Lozenge:Move(cx, cy)
    local h, w = self.h, self.w
    for k = 0, h - 1 do
        local yc = k + 0.5 - h / 2               -- the row's centre, from the middle
        local hw = w / 2 * (1 - math.abs(yc) / (h / 2))
        Book.Box(self.rows[k + 1], cx - hw, cy - h / 2 + k, cx + hw, cy - h / 2 + k + 1, self.rel, self.ox, self.oy)
    end
    self.x, self.y = cx, cy
end

function Lozenge:SetShown(on) for _, t in ipairs(self.rows) do t:SetShown(on) end end
function Lozenge:Color(col)
    local r, g, b = RGB(col)
    for _, t in ipairs(self.rows) do t:SetColorTexture(r, g, b, 1) end
end

---------------------------------------------------------------------------
-- The world map printed in sepia (the Campaigns route map, the Warpath
-- tab's picture, My Lands): a map's art tiles, desaturated and MOD-blended,
-- plus an ADD layer of the art and one of a flat colour, so the page comes
-- out as page x (a + b x grey) per channel, the straight line nearest the
-- design's sepia ramp (fitted on Joe's world map, land kept at or under the
-- paper's tone).
--
-- 3.8.5-test4 printed dark olive with hard edges on every page: in game a
-- mask only changes alpha, which MOD blending ignores (so the MOD layer was
-- never softened), and the ADD layers drew nothing through the mask (Joe's
-- screenshots fit page x the MOD layer alone, channel for channel). So the
-- print's layers carry no mask, are drawn in a fixed order (MOD, then the
-- ADDs), and the soft edge is made the other way round: the book's own
-- parchment is laid back over the picture's border, fading in from the
-- edge (BLEND with SetGradient, both proven on Forever).
---------------------------------------------------------------------------

-- 3.8.5-test7, the v4 paper (average (213,160,86), was (226,161,78)): the
-- ADD terms are the old paper's tone times the fitted factors, so they are
-- scaled by the new tone over the old, channel for channel, keeping the
-- print page x (a + b x grey) on the new paper (Claude's call; check in game).
local PRINT_MOD = { 0.89, 1, 1 }
local PRINT_ADDART = { 0, 0.157, 0.155 }
local PRINT_ADD = { 0.375, 0.132, 0.023 }   -- the fit plus 5% of the page, matched to the design render
Book.PAGE_TONE = { 213 / 255, 160 / 255, 86 / 255 }   -- the parchment under the pictures (BookChrome sets it too)
-- The soft edge: how much parchment is laid back at a distance from the
-- picture's edge, (px, alpha) pairs, the design mask's blurred rounded rect
-- (inset 14 across and 12 down, blur 10) as straight pieces.
local EDGE_X = { { 0, 1 }, { 14, 0.5 }, { 34, 0 } }
local EDGE_Y = { { 0, 1 }, { 12, 0.5 }, { 32, 0 } }
-- Sublevels in the caller's layer: the print under, the edge over.
local SUB_MOD, SUB_ADD, SUB_EDGE = -4, -3, 6

-- The parchment under render px [x0,x1) x [y0,y1): the book art's own
-- pixels there (book.tga's main piece, the art's top-left at 18, 40).
-- shift: sample the paper this many px higher (the raised card's own
-- grain: the page's light falls the same way, only the fibres differ)
function Book.Parchment(t, x0, y0, x1, y1, shift)
    local A = Book.ARTS.book
    local ox, oy, n = A.at[1], A.at[2], A.texel
    t:SetTexture(A.file)
    local d = shift or 0
    local v0, v1 = (y0 - d - oy) / n, (y1 - d - oy) / n
    t:SetTexCoord((x0 - ox) / n, (x1 - ox) / n, v0, v1)
end

-- A texture from the caller's pool, unmasked, at a sublevel of its layer.
local function PrintTex(get, i, blend, sub)
    local t = get(i, blend)
    for k = (t.GetNumMaskTextures and t:GetNumMaskTextures() or 0), 1, -1 do
        t:RemoveMaskTexture(t:GetMaskTexture(k))
    end
    t:SetDrawLayer((t:GetDrawLayer()), sub)
    t:SetBlendMode(blend)
    return t
end

-- The border laid back in parchment: two pieces a side, each fading in
-- from the edge (rel's coordinates; ox, oy its top-left in render px).
local function Edges(get, i, x0, y0, w, h, rel)
    local x1, y1 = x0 + w, y0 + h
    for side = 1, 4 do
        local prof = (side <= 2) and EDGE_X or EDGE_Y
        for k = 1, #prof - 1 do
            local d0, a0, d1, a1 = prof[k][1], prof[k][2], prof[k + 1][1], prof[k + 1][2]
            local t = PrintTex(get, i, "BLEND", SUB_EDGE)
            i = i + 1
            local bx0, by0, bx1, by1, orient, lo, hi
            if side == 1 then bx0, bx1, by0, by1, orient, lo, hi = x0 + d0, x0 + d1, y0, y1, "HORIZONTAL", a0, a1
            elseif side == 2 then bx0, bx1, by0, by1, orient, lo, hi = x1 - d1, x1 - d0, y0, y1, "HORIZONTAL", a1, a0
            elseif side == 3 then bx0, bx1, by0, by1, orient, lo, hi = x0, x1, y0 + d0, y0 + d1, "VERTICAL", a1, a0
            else bx0, bx1, by0, by1, orient, lo, hi = x0, x1, y1 - d1, y1 - d0, "VERTICAL", a0, a1 end
            Book.Parchment(t, bx0, by0, bx1, by1)
            -- VERTICAL runs from the bottom (min) to the top (max)
            t:SetGradient(orient, CreateColor(1, 1, 1, lo), CreateColor(1, 1, 1, hi))
            Book.Box(t, bx0, by0, bx1, by1, rel)
            i = Book.PrintOver(get, i, bx0, by0, bx1, by1, orient, lo, hi, rel)
        end
    end
    return i
end

---------------------------------------------------------------------------
-- The page dressing (3.9.0, Book.ARTS.dress, dress.tga): a faint diaper of
-- small sigils over the paper, a fleuron column down each side of the spine
-- and a corner piece at each page's outer top corner, printed in the book's
-- ink. Drawn on the book itself, under every page's frames, so cards and
-- sheets lying on the page cover it (their faces are the bare paper). Where
-- a picture's edge lays the parchment back (Edges), the print is laid back
-- with it at the same strength, so it runs on unbroken into the picture.
---------------------------------------------------------------------------

local prints = {}   -- the pieces shown: { file, x0, y0, x1, y1, u0, v0, u1, v1 }
function Book.Dress(f)
    local A = Book.ARTS.dress
    wipe(prints)
    local function Lay(p, x, y, flip)
        -- 3.9.0: over the page etching (Etch.lua, sublevels -5 to 0)
        local t = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetBlendMode("BLEND")
        t:SetTexture(p.file)
        local u0, v0, u1, v1 = p.x / p.sw, p.y / p.sh, (p.x + p.w) / p.sw, (p.y + p.h) / p.sh
        if flip then u0, u1 = u1, u0 end
        t:SetTexCoord(u0, u1, v0, v1)
        Book.Box(t, x, y, x + p.w, y + p.h, f)
        prints[#prints + 1] = { p.file, x, y, x + p.w, y + p.h, u0, v0, u1, v1 }
        return t
    end
    -- 3.9.0 (page etching, Joe 2026-12-16): the ground and the corner pieces
    -- are the etching's now (Book.Etch: all eight corners, always shown,
    -- controls on top); the dressing keeps the spine columns
    for side = 1, 2 do
        Lay(side == 1 and A.colL or A.colR, A.colAt[side][1], A.colAt[side][2])
    end
    return { Set = function() end }
end

-- The print over a strip of laid-back parchment [x0,x1) x [y0,y1), faded as
-- the strip is (orient, lo, hi as its SetGradient). Returns the next index.
function Book.PrintOver(get, i, x0, y0, x1, y1, orient, lo, hi, rel)
    for _, s in ipairs(prints) do
        local cx0, cy0, cx1, cy1 = math.max(x0, s[2]), math.max(y0, s[3]), math.min(x1, s[4]), math.min(y1, s[5])
        if cx1 - cx0 > 0.5 and cy1 - cy0 > 0.5 then
            local t = get(i, "BLEND")
            i = i + 1
            for k = (t.GetNumMaskTextures and t:GetNumMaskTextures() or 0), 1, -1 do
                t:RemoveMaskTexture(t:GetMaskTexture(k))
            end
            t:SetDrawLayer((t:GetDrawLayer()), 7)
            t:SetBlendMode("BLEND")
            t:SetTexture(s[1])
            local fu, fv = (s[8] - s[6]) / (s[4] - s[2]), (s[9] - s[7]) / (s[5] - s[3])
            t:SetTexCoord(s[6] + (cx0 - s[2]) * fu, s[6] + (cx1 - s[2]) * fu, s[7] + (cy0 - s[3]) * fv, s[7] + (cy1 - s[3]) * fv)
            local a, b
            if orient == "HORIZONTAL" then
                a = lo + (hi - lo) * (cx0 - x0) / (x1 - x0)
                b = lo + (hi - lo) * (cx1 - x0) / (x1 - x0)
            else   -- VERTICAL: min at the bottom (y1), max at the top (y0)
                a = lo + (hi - lo) * (y1 - cy1) / (y1 - y0)
                b = lo + (hi - lo) * (y1 - cy0) / (y1 - y0)
            end
            t:SetGradient(orient, CreateColor(1, 1, 1, a), CreateColor(1, 1, 1, b))
            Book.Box(t, cx0, cy0, cx1, cy1, rel)
        end
    end
    return i
end

-- A white piece of dress.tga tinted (col, a) on parent at render px (x, y)
-- for its top-left.
local function Tinted(parent, p, col, a, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(p.file)
    t:SetTexCoord(p.x / p.sw, (p.x + p.w) / p.sw, p.y / p.sh, (p.y + p.h) / p.sh)
    local r, g, b = Book.RGB(col)
    t:SetVertexColor(r, g, b, a)
    return t
end

-- The tailpiece under a page's closing note: two swells narrowing to the
-- ivy leaf, centred on cx, its top swell on y (where Book.Ornament's rule
-- would sit).
function Book.Tailpiece(parent, cx, y)
    local p = Book.ARTS.dress.tail
    local t = Tinted(parent, p, Book.RUBRIC, 0.9)
    Book.Box(t, math.floor(cx - p.w / 2), y - 5, math.floor(cx - p.w / 2) + p.w, y - 5 + p.h)
    return t
end

-- The ivy leaf that ends a chronicle's prose: :Put(x, baseline) sets it
-- after the last word (x: that word's end), :Hide().
function Book.EndMark(parent)
    local p = Book.ARTS.dress.hedera
    local t = Tinted(parent, p, Book.RUBRIC, 0.9)
    local m = { t = t, w = p.w + 6 }
    function m:Put(x, base, rel)
        Book.Box(t, x + 6, base - 12, x + 6 + p.w, base - 12 + p.h, rel)
        t:Show()
    end
    function m:Hide() t:Hide() end
    return m
end

-- get(i, blend): the i-th texture of the caller's pool, shown, with its
-- vertex colour reset. crop: {x0, y0, x1, y1} of the map's art layer, in its
-- px (947's is 1002 x 668), or fractions of it with opt.frac; drawn over
-- render px (x0, y0, w, h) of rel, a frame at the book's top-left.
-- opt.map: the map (default 947); opt.lighten: how far toward the bare page
-- (My Lands' 0.4: page x (0.6 x print + 0.4), never past the paper's own
-- tone); opt.edge = false: no soft edge.
-- Returns the next free index.
function Book.WorldPrint(get, i, crop, x0, y0, w, h, rel, opt)
    opt = opt or {}
    local map = opt.map or 947
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(map)
    local L1 = layers and layers[1]
    if not (files and L1) then return i end
    local tw, th = L1.tileWidth or 256, L1.tileHeight or 256
    local LW, LH = L1.layerWidth or 1002, L1.layerHeight or 668
    if opt.frac then crop = { crop[1] * LW, crop[2] * LH, crop[3] * LW, crop[4] * LH } end
    local cols = math.ceil(LW / tw)
    local l, pg = opt.lighten or 0, Book.PAGE_TONE
    local keep = 1 - l
    local sx, sy = w / (crop[3] - crop[1]), h / (crop[4] - crop[2])
    for k, file in ipairs(files) do
        local c, r = (k - 1) % cols, math.floor((k - 1) / cols)
        local lx0, ly0 = math.max(crop[1], c * tw), math.max(crop[2], r * th)
        local lx1, ly1 = math.min(crop[3], (c + 1) * tw), math.min(crop[4], (r + 1) * th)
        if lx1 > lx0 and ly1 > ly0 then
            for pass = 1, 2 do
                local add = pass == 2
                local t = PrintTex(get, i, add and "ADD" or "MOD", add and SUB_ADD or SUB_MOD)
                i = i + 1
                t:SetTexture(file)
                t:SetTexCoord((lx0 - c * tw) / tw, (lx1 - c * tw) / tw, (ly0 - r * th) / th, (ly1 - r * th) / th)
                t:SetDesaturated(true)
                local v = add and PRINT_ADDART or PRINT_MOD
                t:SetVertexColor(v[1] * keep, v[2] * keep, v[3] * keep, 1)
                Book.Box(t, x0 + (lx0 - crop[1]) * sx, y0 + (ly0 - crop[2]) * sy,
                    x0 + (lx1 - crop[1]) * sx, y0 + (ly1 - crop[2]) * sy, rel)
            end
        end
    end
    local t = PrintTex(get, i, "ADD", SUB_ADD + 1)
    t:SetColorTexture(PRINT_ADD[1] * keep + pg[1] * l, PRINT_ADD[2] * keep + pg[2] * l, PRINT_ADD[3] * keep + pg[3] * l, 1)
    Book.Box(t, x0, y0, x0 + w, y0 + h, rel)
    i = i + 1
    if opt.edge ~= false then i = Edges(get, i, x0, y0, w, h, rel) end
    return i
end

-- The sunk initial's stem (the right edge of the letter's upper half) and
-- foot as shares of its width, measured on the design's face (type.py
-- stem()): lines 1-2 tuck to the stem, line 3 clears the foot.
Book.STEM = { A = 0.758, B = 0.887, C = 0.966, D = 0.955, E = 0.917, F = 0.933, G = 0.881, H = 0.970, I = 0.903,
    J = 0.935, K = 0.952, L = 0.583, M = 0.975, N = 0.970, O = 0.940, P = 0.959, Q = 0.940, R = 0.842, S = 0.878,
    T = 0.981, U = 0.984, V = 0.984, W = 1, X = 0.981, Y = 1, Z = 0.943 }


---------------------------------------------------------------------------
-- Gold-leaf titles (3.9.0, style guide 6k; Joe picked concept A+B, variant
-- 2, 2026-12-17). Only chapter openers carry gold: each tab's first title,
-- a campaign's title and a one-side page's name. The first letter is an
-- illuminated initial (a gilt letter on a tinted ground inside a gilt
-- fillet; the ground is rubric, or the side's colour on a page about one
-- side). The rest stays rubric small caps, edged with gilt leaf. Every
-- other heading stays plain rubric.
---------------------------------------------------------------------------
if Book.FX.gilt == nil then Book.FX.gilt = true end
Book.LEAF = { light = { 240, 204, 112 }, face = { 206, 156, 58 }, deep = { 120, 76, 16 }, edge = { 70, 40, 8 } }
Book.GILT_GROUND = { house = { 122, 31, 15 }, Alliance = { 30, 52, 116 }, Horde = { 128, 22, 14 } }
-- the gilt edge: copies of the title one px round the rubric face, lit from
-- the top left, and a dark-red keyline under them where the shadow was
local LEAF_RING = { { -1, -1, "light" }, { 0, -1, "light" }, { 1, -1, "face" }, { -1, 0, "light" },
    { 1, 0, "deep" }, { -1, 1, "face" }, { 0, 1, "deep" }, { 1, 1, "deep" } }
local LEAF_KEY = { { 2, 2 }, { 2, 1 }, { 1, 2 } }
-- Morpheus' capitals as a share of its px, measured IN GAME (Joe's test14
-- shots, 2026-12-17: the BGs "T" and the Grudges "G" at px 30). CAP is a
-- flat capital's height, INK the tallest letter's (the T's flag serif, the
-- G's round top). 3.9.0 test14 sized the initial by 0.66, the harness
-- stand-in's (Palatino small caps), so in game the letter stood a fifth
-- taller than planned and broke out of its box at the top and left.
Book.GILT_CAP, Book.GILT_INK = 0.80, 0.87
-- the box (3.10, Joe picked concept B3 on 2026-12-18): solid pieces on whole
-- render px, so its edges stay crisp at any size (3.9 test14: 128 px art shrunk
-- to a 28 px box came out soft). Back to front: a soft paper shadow line under
-- the right and foot, the dark die edge, a raised gilt fillet (lit top and
-- left, deep foot and right), a dark keyline inside it, the field, and the pen
-- art from Art/book/initial.tga at true size (1 texel = 1 render px): a gilt
-- filigree curl in each corner of the field, a rubric sprig off a title
-- initial's top-left corner, a pen tail down the margin beside a drop cap.
Book.GILT_RING = { edge = 0.95, key = 0.9, shadow = { 60, 30, 8 }, shadowA = 0.30 }
-- a title's initial: its side as a share of the title's px (32 at px 25), its
-- foot GILT_FOOT under the title's baseline. Under a kicker there is no room
-- above, so the head (title, ornament, body) drops GILT_KICK px instead (B3).
Book.GILT_SIDE, Book.GILT_KICK = 1.28, 8
-- the field's inset (edge + fillet + keyline) and the letter's clear room in it
Book.GILT_INSET, Book.GILT_AIR = 3, 1.5
Book.INITIAL_ART = { file = "initial", size = 64, curl = { 0, 0, 12, 12 }, sprig = { 16, 0, 32, 16 },
    tail = { 54, 0, 64, 64 } }
Book.GILT_TALL = { fill = 0.92, pad = 4, most = 46, foot = 5 }

local GiltCaps = {}
GiltCaps.__index = GiltCaps
function Book.GiltCaps(parent, px, ratio, track)
    local g = setmetatable({ ring = {}, key = {}, px = px }, GiltCaps)
    -- The keyline, the leaf and the rubric face each get a sheet of their own,
    -- stacked by frame level. The client draws a frame's text in the order
    -- it was made and ignores a FontString's sublevel, and the face's letters
    -- are made first (on the first Set), so in the 3.9.0 beta the leaf copies
    -- covered the red and the titles read flat gold and brown.
    local function Sheet(n)
        local f = CreateFrame("Frame", nil, parent)
        f:SetAllPoints(parent)
        f:SetFrameLevel(parent:GetFrameLevel() + n)
        return f
    end
    local keyS, ringS, faceS = Sheet(1), Sheet(2), Sheet(3)
    local function C(host, col, sub, deco, shadow)
        return Book.Caps(host, "morph", px, col, { ratio = ratio or 0.78, track = track or 0.6,
            layer = "OVERLAY", sub = sub, deco = deco, shadow = shadow })
    end
    for i = 1, #LEAF_KEY do g.key[i] = C(keyS, Book.SHADOW, 1, true) end
    for i, r in ipairs(LEAF_RING) do g.ring[i] = C(ringS, Book.LEAF[r[3]], 2, true) end
    g.face = C(faceS, Book.RUBRIC, 3)
    g.plain = C(faceS, Book.RUBRIC, 3, false, Book.SHADOW)   -- Book.FX.gilt off: the plain title
    g.letters = g.face.letters
    return g
end
function GiltCaps:Set(text, x, y, align, rel, ox, oy)
    local on = Book.FX.gilt
    -- a caller may shrink the title (.px), as Campaigns does a long zone's line
    for _, c in ipairs(self.key) do c.px = self.px end
    for _, c in ipairs(self.ring) do c.px = self.px end
    self.face.px, self.plain.px = self.px, self.px
    local w = (on and self.face or self.plain):Set(text, x, y, align, rel, ox, oy)
    for i, k in ipairs(LEAF_KEY) do self.key[i]:Set(text, x + k[1], y + k[2], align, rel, ox, oy) self.key[i]:SetShown(on) end
    for i, r in ipairs(LEAF_RING) do self.ring[i]:Set(text, x + r[1], y + r[2], align, rel, ox, oy) self.ring[i]:SetShown(on) end
    self.face:SetShown(on)
    self.plain:SetShown(not on)
    self.letters = (on and self.face or self.plain).letters
    self.width, self.x0, self.text = w, (on and self.face or self.plain).x0, text
    return w
end
function GiltCaps:SetShown(on)
    local g = Book.FX.gilt
    for _, c in ipairs(self.key) do c:SetShown(on and g) end
    for _, c in ipairs(self.ring) do c:SetShown(on and g) end
    self.face:SetShown(on and g)
    self.plain:SetShown(on and not g)
end
function GiltCaps:Hide() self:SetShown(false) end
function GiltCaps:Show() self:SetShown(true) end

-- The illuminated initial. form "sq" (a title's) or "tall" (the Campaigns
-- prose drop cap). :Set(letter, x0, y0, x1, y1, ground, rel) fills the box.
local Initial = {}
Initial.__index = Initial
function Book.Initial(parent, form)
    local i = setmetatable({ form = form or "sq", parent = parent }, Initial)
    local R = Book.GILT_RING
    local function Solid(sub, col, a) return Book.Solid(parent, "ARTWORK", col, a, sub) end
    local function Art(sub, cell)
        local A = Book.INITIAL_ART
        local t = parent:CreateTexture(nil, "ARTWORK", nil, sub)
        t:SetTexture(Book.ART .. A.file)
        t.cell = cell
        return t
    end
    i.shade = { Solid(-2, R.shadow, R.shadowA), Solid(-2, R.shadow, R.shadowA) }
    i.frame = Solid(-1, Book.LEAF.edge, R.edge)            -- the whole box (tests use .frame)
    -- BookSpacing: the box is art that no other string may touch (S6); a
    -- title's own caps are let be (GiltTitle), a drop cap's prose wraps close
    i.frame.binit = true
    i.fillet = Solid(0, Book.LEAF.face)
    i.lit = { Solid(1, Book.LEAF.light), Solid(1, Book.LEAF.light) }
    i.deep = { Solid(1, Book.LEAF.deep), Solid(1, Book.LEAF.deep) }
    i.key = Solid(2, Book.LEAF.edge, R.key)
    i.ground = Solid(3, Book.GILT_GROUND.house)
    i.curls = {}
    for k = 1, 4 do i.curls[k] = Art(4, "curl") end
    i.pen = Art(4, i.form == "tall" and "tail" or "sprig")
    -- the drop cap's tail hangs 10 px into the margin, 1 px inside the etched line (BookSafe reads bmark)
    if i.form == "tall" then i.pen.bmark = Book.INITIAL_ART.tail[3] - Book.INITIAL_ART.tail[1] end
    -- the gilt letter: its dark edge, a lit rim, the leaf
    i.str = {}
    for k, s in ipairs({ { Book.LEAF.edge, 1, 1 }, { Book.LEAF.light, -1, -1 }, { Book.LEAF.face, 0, 0 } }) do
        local fs = Book.Str(parent, "morph", 20, s[1], "OVERLAY", 4 + k)
        fs.btwin = k < 3 or nil
        i.str[k] = { fs = fs, dx = s[2], dy = s[3] }
    end
    return i
end
-- an atlas cell at render px x0..x0+w, y0..y0+h; flipX/flipY mirror it
local function Cell(t, x0, y0, flipX, flipY, rel)
    local A = Book.INITIAL_ART
    local c = A[t.cell]
    local u0, v0, u1, v1 = c[1] / A.size, c[2] / A.size, c[3] / A.size, c[4] / A.size
    if flipX then u0, u1 = u1, u0 end
    if flipY then v0, v1 = v1, v0 end
    t:SetTexCoord(u0, u1, v0, v1)
    Book.Box(t, x0, y0, x0 + (c[3] - c[1]), y0 + (c[4] - c[2]), rel)
end
-- the box's pieces over whole render px [x0, x1) x [y0, y1)
function Initial:Ring(x0, y0, x1, y1, ground, rel)
    x0, y0, x1, y1 = math.floor(x0 + 0.5), math.floor(y0 + 0.5), math.floor(x1 + 0.5), math.floor(y1 + 0.5)
    Book.Box(self.shade[1], x0 + 1, y1, x1 + 1, y1 + 1, rel)        -- under the foot
    Book.Box(self.shade[2], x1, y0 + 1, x1 + 1, y1, rel)            -- right of the box
    Book.Box(self.frame, x0, y0, x1, y1, rel)
    Book.Box(self.fillet, x0 + 1, y0 + 1, x1 - 1, y1 - 1, rel)
    Book.Box(self.lit[1], x0 + 1, y0 + 1, x1 - 1, y0 + 2, rel)     -- top
    Book.Box(self.lit[2], x0 + 1, y0 + 2, x0 + 2, y1 - 1, rel)     -- left
    Book.Box(self.deep[1], x0 + 2, y1 - 2, x1 - 1, y1 - 1, rel)    -- foot
    Book.Box(self.deep[2], x1 - 2, y0 + 2, x1 - 1, y1 - 2, rel)    -- right
    Book.Box(self.key, x0 + 2, y0 + 2, x1 - 2, y1 - 2, rel)
    local n = Book.GILT_INSET
    self.ground:SetColorTexture(Book.RGB(Book.GILT_GROUND[ground or "house"] or Book.GILT_GROUND.house))
    Book.Box(self.ground, x0 + n, y0 + n, x1 - n, y1 - n, rel)
    -- the filigree curls sit in the field's corners, mirrored so each opens inward
    local c = Book.INITIAL_ART.curl
    local cw, ch = c[3] - c[1], c[4] - c[2]
    Cell(self.curls[1], x0 + n, y0 + n, false, false, rel)
    Cell(self.curls[2], x1 - n - cw, y0 + n, true, false, rel)
    Cell(self.curls[3], x0 + n, y1 - n - ch, false, true, rel)
    Cell(self.curls[4], x1 - n - cw, y1 - n - ch, true, true, rel)
    -- the pen: the sprig hangs off the box's top-left corner, the tail runs down the margin
    local p = Book.INITIAL_ART[self.pen.cell]
    Cell(self.pen, x0 - (p[3] - p[1]), y0, false, false, rel)
    return x0, y0, x1, y1
end
-- baseline: the title's baseline (a title's versal); nil for the prose initial.
-- 3.10 (B3): a title's versal is centred in its box and fills it, its ink
-- GILT_AIR px inside the field. In 3.9 it stood on the title's baseline while
-- the box dropped 5 px under it, so it filled only ~60% of the box in game.
function Initial:Set(letter, x0, y0, x1, y1, ground, rel, baseline)
    local w, h = x1 - x0, y1 - y0
    local px
    local room = math.min(w, h) - 2 * (Book.GILT_INSET + Book.GILT_AIR)
    if self.form == "tall" then
        -- the prose drop cap fills its panel: its tallest letter stands GILT_TALL.fill
        -- of the panel over the foot, and the panel widens to the letter (x0..x1 is its
        -- narrowest), so a W is as big as an L. 3.9.0 beta: the panel was a
        -- fixed 30 px and a W shrank to a lost 14 px mark in it.
        px = math.floor((h - Book.GILT_TALL.foot - Book.GILT_INSET) * Book.GILT_TALL.fill / Book.GILT_INK)
        local most = Book.GILT_TALL.most - 2 * Book.GILT_TALL.pad
        while px > 8 and Book.Measure("morph", px, letter:upper()) > most do px = px - 1 end
        x1 = math.max(x1, x0 + math.ceil(Book.Measure("morph", px, letter:upper()) + 2 * Book.GILT_TALL.pad))
        w = x1 - x0
    else
        px = math.floor(room / Book.GILT_INK)
        -- a wide capital (T, M, W) keeps inside the field too
        while px > 8 and Book.Measure("morph", px, letter:upper()) > room do px = px - 1 end
    end
    x0, y0, x1, y1 = self:Ring(x0, y0, x1, y1, ground, rel)
    local capH = px * Book.GILT_CAP
    -- the prose drop cap stands on the baseline of the last line beside it
    -- (the panel's foot is that baseline plus GILT_TALL.foot), so it reads as
    -- the first letter of its word; a title's versal is centred in its box
    local base = (self.form == "tall" and (y1 - Book.GILT_TALL.foot)) or math.floor((y0 + y1 + capH) / 2 + 0.5)
    for _, s in ipairs(self.str) do
        Book.Face(s.fs, "morph", px)
        s.fs:SetText(letter:upper())
        Book.Put(s.fs, (x0 + x1) / 2 + s.dx, base + s.dy, "m", rel)
    end
    self.letter, self.x0, self.x1, self.px, self.y0, self.y1, self.base = letter, x0, x1, px, y0, y1, base
    self:SetShown(true)
    return x1
end
function Initial:SetShown(on)
    for _, t in ipairs({ self.frame, self.fillet, self.key, self.ground, self.pen }) do t:SetShown(on) end
    for _, l in ipairs({ self.shade, self.lit, self.deep, self.curls }) do
        for _, t in ipairs(l) do t:SetShown(on) end
    end
    for _, s in ipairs(self.str) do s.fs:SetShown(on) end
end
function Initial:Hide() self:SetShown(false) end

-- A chapter opener's title: the initial, then the rest in gilt-edged rubric,
-- centred as a whole on cx, baseline y. The initial's box is GILT_SIDE x px
-- square (32 at px 25), its foot 5 px under the baseline (at 25 px its top,
-- y - 27, clears the book's printed border at y 92). ground: nil (rubric) or a side name.
-- Returns the whole width; .x0 is its left edge. With Book.FX.gilt off it
-- is the plain rubric title.
local Title = {}
Title.__index = Title
Book.GILT_GAP, Book.GILT_FOOT = 2, 5
function Book.GiltTitle(parent, px, ratio, track)
    -- the initial first, so the title's strings read in order (tests, tooltips)
    local init = Book.Initial(parent, "sq")
    local t = setmetatable({ px = px, init = init, caps = Book.GiltCaps(parent, px, ratio, track) }, Title)
    -- the spacing check reads the initial's box as art, its own title beside it excepted
    init.frame.binit, init.pen.binit = t.caps.face, t.caps.face
    t.letters = t.caps.letters
    return t
end
-- opt.bare: no initial, only the gilt edge (a grudge whose class tile already
-- marks the title). Under a kicker the caller drops the head GILT_KICK px (BG.Head).
function Title:Set(text, cx, y, ground, rel, opt)
    text = text or ""
    opt = opt or {}
    if not Book.FX.gilt or opt.bare or text == "" then
        self.init:Hide()
        local w = self.caps:Set(text, cx, y, "m", rel)
        self.letters, self.width, self.x0, self.text = self.caps.letters, w, self.caps.x0, text
        return w
    end
    local first, rest = text:match("^([%z\1-\127\194-\244][\128-\191]*)(.*)$")
    -- the versal's box stands on a foot 5 px under the title's baseline and
    -- rises above its capitals; the rest of the word tucks in 2 px after it
    local side = math.floor(self.px * Book.GILT_SIDE + 0.5)
    local foot, gap = Book.GILT_FOOT, Book.GILT_GAP
    local rw = self.caps:Set(rest, 0, y, "l", rel)
    local w = side + gap + rw
    local left = math.floor(cx - w / 2 + 0.5)
    self.init:Set(first, left, y + foot - side, left + side, y + foot, ground, rel, y)
    self.caps:Set(rest, left + side + gap, y, "l", rel)
    self.letters, self.width, self.x0, self.text = self.caps.letters, w, left, text
    return w
end
function Title:SetShown(on)
    self.caps:SetShown(on)
    if on and Book.FX.gilt then self.init:SetShown(true) else self.init:Hide() end
end
function Title:Hide() self:SetShown(false) end
function Title:Show() self:SetShown(true) end

-- Book.Heading for a chapter opener: the gilt title and the ornament.
function Book.GiltHeading(parent, text, cx, y, px, orn, half, ground)
    local h = Book.GiltTitle(parent, px)
    h:Set(text, cx, y, ground)
    h.orn = Book.Ornament(parent, cx, y + (orn or 13), half or 100)
    return h
end

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

local ROMAN = { { 1000, "m" }, { 900, "cm" }, { 500, "d" }, { 400, "cd" }, { 100, "c" }, { 90, "xc" },
    { 50, "l" }, { 40, "xl" }, { 10, "x" }, { 9, "ix" }, { 5, "v" }, { 4, "iv" }, { 1, "i" } }
function Book.Roman(n)
    local out = ""
    for _, p in ipairs(ROMAN) do while n >= p[1] do out, n = out .. p[2], n - p[1] end end
    return out
end

---------------------------------------------------------------------------
-- The old page helpers (3.8.3), for the pages not yet redesigned
---------------------------------------------------------------------------

local O = {}
Book.Old = O
O.INK, O.FADED, O.RUBRIC = { 0.18, 0.11, 0.04 }, { 0.30, 0.22, 0.12 }, { 0.48, 0.12, 0.06 }
O.GREY = { 0.52, 0.45, 0.34 }
O.GILT = { 0.84, 0.66, 0.32 }

function O.Font(parent, object, fallback, color, size)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    if not (object and pcall(fs.SetFontObject, fs, object)) then fs:SetFontObject(fallback) end
    if size then
        local path, _, flags = fs:GetFont()
        if path then pcall(fs.SetFont, fs, path, size, flags or "") end
    end
    color = color or O.INK
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetShadowOffset(0, 0)
    fs:SetJustifyH("LEFT")
    return fs
end

function O.Solid(parent, layer, r, g, b, a, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

-- Class colours darkened to ink so every class reads on parchment.
function O.Ink(r, g, b)
    local lum = 0.299 * r + 0.587 * g + 0.114 * b
    local k = lum > 0.28 and 0.28 / lum or 1
    return r * k, g * k, b * k
end

function O.Colored(name, class)
    if not name then return "|cff4d3a20a hand unseen|r" end
    local r, g, b = O.INK[1], O.INK[2], O.INK[3]
    if class then r, g, b = O.Ink(ns.ClassColor(class)) end
    return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
end

function O.Diamond(parent, size)
    local t = O.Solid(parent, "ARTWORK", O.RUBRIC[1], O.RUBRIC[2], O.RUBRIC[3], 1)
    t:SetSize(size, size)
    pcall(t.SetRotation, t, math.pi / 4)
    return t
end

function O.Ornament(parent, y)
    local l = O.Solid(parent, "ARTWORK", O.RUBRIC[1], O.RUBRIC[2], O.RUBRIC[3], 0.7)
    l:SetSize(70, 1)
    l:SetPoint("TOP", parent, "TOP", -46, y)
    local r = O.Solid(parent, "ARTWORK", O.RUBRIC[1], O.RUBRIC[2], O.RUBRIC[3], 0.7)
    r:SetSize(70, 1)
    r:SetPoint("TOP", parent, "TOP", 46, y)
    local d = O.Diamond(parent, 7)
    d:SetPoint("CENTER", parent, "TOP", 0, y)
end

-- A topic heading (3.8.3): small faded capitals, then a thin rule running
-- on to `right` (parent's x; default the page's text edge).
function O.Topic(parent, text, x, y, right)
    local t = { fs = O.Font(parent, QuestFontNormalSmall, GameFontNormalSmall, O.FADED, 11),
        rule = O.Solid(parent, "ARTWORK", O.FADED[1], O.FADED[2], O.FADED[3], 0.4) }
    t.rule:SetHeight(1)
    function t:Set(s, tx, ty, tr)
        s = s:upper()
        self.fs:ClearAllPoints()
        self.fs:SetPoint("TOPLEFT", tx, -ty)
        self.fs:SetText(s)
        local w = self.fs:GetStringWidth() or 0
        if w < 1 then w = #s * 7 end
        local from = tx + w + 8
        self.rule:ClearAllPoints()
        self.rule:SetPoint("TOPLEFT", from, -(ty + 6))
        self.rule:SetWidth(math.max(1, (tr or (Book.PW - 32)) - from))
        self:SetShown(true)
    end
    function t:SetShown(on) self.fs:SetShown(on) self.rule:SetShown(on) end
    if text then t:Set(text, x, y, right) end
    return t
end

-- A big red initial on a gilt-edged square.
function O.DropCap(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size + 4)
    local edge = O.Solid(f, "BORDER", O.GILT[1], O.GILT[2], O.GILT[3], 1)
    edge:SetAllPoints()
    local fill = O.Solid(f, "ARTWORK", 0.45, 0.08, 0.04, 1)
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    f.letter = O.Font(f, QuestTitleFont, GameFontNormalHuge, { 0.95, 0.78, 0.38 }, math.floor(size * 0.8))
    f.letter:SetPoint("CENTER", 0, -1)
    f.letter:SetJustifyH("CENTER")
    return f
end

-- A quiet page-turn control: the spellbook arrow and a word in ink.
-- size: the word's font size (default QuestFont's).
function O.TurnButton(parent, text, onLeft, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(96, 28)
    local arrow = b:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(onLeft and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    arrow:SetSize(28, 28)
    arrow:SetPoint(onLeft and "LEFT" or "RIGHT")
    b.arrow = arrow
    if size then
        b.label = Book.Str(b, "friz", size, Book.INK)
    else
        b.label = O.Font(b, QuestFont, GameFontHighlight, O.INK)
        if onLeft then b.label:SetPoint("LEFT", arrow, "RIGHT", 2, 0) else b.label:SetPoint("RIGHT", arrow, "LEFT", -2, 0) end
    end
    b.label:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints(arrow)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    b:SetScript("OnDisable", function(self) self:SetAlpha(0.3) end)
    return b
end
