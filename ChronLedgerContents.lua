-- Warpath: the Ledger's contents (3.9.0)
-- Joe, 2026-12-16: "it's kind of annoying to navigate through the ledger...
-- you have to flip through the pages. You don't know what's in there.
-- There's no go back to the table of contents button anywhere." The front
-- matter before The Tally, unnumbered as a book's is: the chapters as
-- raised cards in the Battlegrounds tab's language (Joe's pick, layout B
-- of the 2026-12-16 mocks): four on the left page (Your War), three on the
-- right (Roads, Foes and Fellows). 3.9.0: My Travels made eight, four a page
-- (Joe: its own chapter after My Lands), and the note under the right
-- page's cards gave way to the fourth card. Each card has the book's printed art in a well,
-- its name in rubric, what its two pages hold and one live line, and opens
-- its chapter. The way back: "Contents" beside the page count, the left
-- arrow from The Tally, and the Ledger's bookmark (ChronLedger.lua).
--
-- Positions are render px on the 1092x748 design canvas (LG.CONTENTS).
local ADDON, ns = ...
local Book, LG = ns.Book, ns.ChronLedger
local Put, Set, Str = Book.Put, Book.Set, Book.Str
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX

local G = {
    head = Book.TOP.title,                        -- the page-top rule, as the BGs tab's headings
    -- 3.10: the gilt head drops Book.GILT_KICK under its kicker (B3), and the cards with it
    -- (beta3, Joe's shot: undropped, the Y's box rose into CONTENTS OF THE LEDGER)
    top = Book.TOP.body + Book.GILT_KICK, bottom = 636, gap = 16,            -- four cards a page; the right page's three keep that pitch. 16: 8 (S4) clear of a hovered neighbour grown 4 a side
    left = { 96, 502 }, right = { 590, 996 },     -- centred on the etched axis, 299 and 793 (style guide 6i, A1)
    well = { inset = 14, w = 128, pad = 9 },       -- the art's well, from the card's left edge
    text = 14,                                    -- the words, right of the well
    name = -14, pages = 8, line = 30,             -- baselines from the card's middle
    go = 20, room = 14,                           -- the ">" in from the right edge, clear of the printed rule; text stops `room` short of it
    -- hover (Joe, 2026-12-16: "a magnification and slight like border
    -- highlight"): the card grows `grow` px a side, lifts, and is edged in gilt
    hover = { grow = 4, w = 2, col = { 176, 120, 24 } },
}
LG.CONTENTS = G

-- The chapters, in page order. art: a printed emblem (Art/book/print.tga),
-- or a printed continent map ("kills": where you kill most, "wilds": where
-- the wilds take you most).
-- 3.10 (stat keeper review 1, items 6 and 7; Joe 2026-12-18): Your War on the
-- left (The Tally, The Foes, The Classes, The Hours: who and when you fought),
-- Lands, Roads and Fellows on the right; My Travels is My Lands' Travels side.
local PG = LG.PAGE
LG.CHAPTERS = {
    { n = PG.tally, key = "tally", name = "The Tally", pages = "The Tally \194\183 Records", emblem = "blades" },
    { n = PG.foes, key = "foes", name = "The Foes", pages = "Foes of Note \194\183 Who They Were", emblem = "skull" },
    { n = PG.classes, key = "classes", name = "The Classes", pages = "Classes Slain \194\183 Classes That Slew", emblem = "shield" },
    { n = PG.hours, key = "hours", name = "The Hours", pages = "The Hours \194\183 The Calendar", emblem = "horn" },
    { n = PG.lands, key = "lands", name = "My Lands", pages = "War \194\183 Travels", map = "kills" },
    { n = PG.wilds, key = "wilds", name = "The Wilds", pages = "The Wilds \194\183 Where the Wilds Strike", map = "wilds" },
    -- the Guild spread's switch also shows Allies (3.9.0): the card names both
    { n = PG.guild, key = "guild", name = "The Guild and Allies", pages = "The Guild's War \194\183 Your Allies", emblem = "banner" },
}

---------------------------------------------------------------------------
-- Words: one line a chapter, from the same figures its pages draw
---------------------------------------------------------------------------

local DOT = " \194\183 "
local function Top(t)
    local best, bn = nil, 0
    for k, v in pairs(t or {}) do
        if k ~= "unknown" and type(v) == "number" and v > bn then best, bn = k, v end
    end
    return best, bn
end
local function Hour(h)
    local x = h % 12
    if x == 0 then x = 12 end
    return x .. (h < 12 and " am" or " pm")
end
local function ClassName(c)
    local loc = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]
    return loc or (c:sub(1, 1) .. c:sub(2):lower())
end

-- Each returns its wordings, longest first: the card shows the first that
-- fits its width in the face the client actually draws (Friz runs much wider
-- in game than here: 3.9.0-test4 overflowed), then a size smaller, then trims.
local LINES = {
    function(s)
        local t = s.tally
        local a = ("%d slain%s%d fallen"):format(t.kills or 0, DOT, t.deaths or 0)
        return { a .. DOT .. "best streak " .. (t.best or 0), a .. DOT .. "streak " .. (t.best or 0), a }
    end,
    function(s)
        local h, n = Top(s.hours)
        if not h then return "no fight yet" end
        local f = n .. (n == 1 and " fight" or " fights")
        return { "busiest at " .. Hour(h) .. DOT .. f .. " in that hour", "busiest at " .. Hour(h) .. DOT .. f, "busiest at " .. Hour(h) }
    end,
    function(s)
        local c, n = Top(s.slain)
        if not c then return "no class slain yet" end
        return ("%ss slain most (%d)"):format(ClassName(c), n)
    end,
    function(s)
        local best, bk, n = nil, 0, 0
        for id, l in pairs(s.lands or {}) do
            if (l.kills or 0) + (l.deaths or 0) > 0 then n = n + 1 end
            if (l.kills or 0) > bk then best, bk = id, l.kills end
        end
        if n == 0 then return "no land fought in yet" end
        local lands = n == 1 and "1 land" or (n .. " lands")
        if not best then return lands end
        local m = ns.MapName(best) or "?"
        return { "most kills in " .. m, m }
    end,
    function(s)
        -- this character's miles (the spread is this character's only)
        local A, best, bm, total = ns.Atlas, nil, 0, 0
        for id in pairs(ns.db and ns.db.maps or {}) do
            if not A.CITY[id] then
                local m = A.Miles(id)
                total = total + m
                if m > bm then best, bm = id, m end
            end
        end
        if total == 0 then return "no road travelled yet" end
        local miles = LG.Comma(total) .. (total == 1 and " mile" or " miles")
        local runs = 0
        for _, d in ipairs(A.Doors()) do runs = runs + d.runs end
        local m = ns.MapName(best) or "?"
        local r = runs > 0 and (DOT .. runs .. (runs == 1 and " dungeon run" or " dungeon runs")) or ""
        return { miles .. DOT .. "most in " .. m .. r, miles .. DOT .. "most in " .. m, miles }
    end,
    function(s)
        local e = s.foes and s.foes.slain and s.foes.slain[1]
        local n = s.tally.foes or 0
        if n == 0 then return "no foe slain yet" end
        local who = e and ((LG.Name(e.f) or e.n or ""):match("^%S+"))
        local foes = n == 1 and "1 foe" or (n .. " different foes")
        if not who or who == "" then return foes end
        who = Book.Inked(who, e.c ~= "unknown" and e.c or nil)
        return { foes .. DOT .. "most slain: " .. who, (n == 1 and "1 foe" or (n .. " foes")) .. DOT .. "most slain: " .. who, foes }
    end,
    function(s)
        local n = s.tally.wilds or 0
        if n == 0 then return "the wilds have not taken you yet" end
        local h = Top((s.wilds or {}).hours)
        local d = (n == 1 and "1 death" or (n .. " deaths")) .. " to the wilds"
        if not h then return d end
        return { d .. DOT .. "most at " .. Hour(h), (n == 1 and "1 death" or (n .. " deaths")) .. DOT .. "most at " .. Hour(h), d }
    end,
    function(s)
        local g = s.guild or {}
        local n = #(g.mates or {})
        local mates = (not g.inGuild and n == 0) and "no guild" or (n == 1 and "1 guildmate" or (n .. " guildmates"))
        local ok, req = 0, 0
        for _, p in ipairs(ns.Allies and ns.Allies.List() or {}) do
            if type(p) == "table" then
                if p.st == "ok" then ok = ok + 1 elseif p.st == "req" then req = req + 1 end
            end
        end
        local allies = ok == 0 and "no allies yet" or (ok == 1 and "1 ally" or (ok .. " allies"))
        local both = mates .. DOT .. allies
        if req == 0 then return both end
        return { both .. DOT .. (req == 1 and "1 request" or (req .. " requests")), both }
    end,
}
-- by chapter (3.10: the cards' new order; My Lands' line names its kills and
-- your miles, the two sides of the spread)
do
    local old = LINES
    local function Lands(s)
        local w = old[4](s)
        local t = old[5](s)
        w = type(w) == "table" and w or { w }
        t = type(t) == "table" and t or { t }
        local miles = t[#t]
        if miles:find("mile") and w[1]:find("most kills") then
            -- too long for the card: how many lands you fought in, and your miles
            local n = 0
            for _, l in pairs(s.lands or {}) do
                if (l.kills or 0) + (l.deaths or 0) > 0 then n = n + 1 end
            end
            return { w[1] .. DOT .. miles, (n == 1 and "1 land" or (n .. " lands")) .. " fought in" .. DOT .. miles, w[1], w[#w] }
        end
        return w
    end
    LINES = { tally = old[1], hours = old[2], classes = old[3], lands = Lands, foes = old[6], wilds = old[7], guild = old[8] }
end
LG.CONTENTS.LINES = LINES

-- Show the first wording that fits `room` render px; else the last a size
-- smaller (down to `min` px); else that, trimmed with an ellipsis.
local function FitText(fs, words, room, face, px, min)
    if type(words) ~= "table" then words = { words } end
    for size = px, min, -1 do
        Book.Face(fs, face, size)
        for k = (size == px and 1 or #words), #words do
            Set(fs, Book.InkWords(words[k]))     -- the reader and class words in class ink (1c)
            if Book.Wpx(fs) <= room then return words[k] end
        end
    end
    local t = words[#words]
    while #t > 1 and Book.Wpx(fs) > room do t = LG.Shorten(t) Set(fs, t) end
    return t
end
LG.CONTENTS.Fit = FitText

-- The continent holding the most kills (or deaths to the wilds); Eastern
-- Kingdoms when nothing is fought yet.
local function Continent(s, what)
    local best, bn = nil, 0
    local wl = (s.wilds or {}).lands or {}
    for cid, c in pairs(s.continents or {}) do
        local n = 0
        for _, id in ipairs(c.lands or {}) do
            if what == "wilds" then n = n + (wl[id] or 0) else n = n + ((s.lands[id] or {}).kills or 0) end
        end
        if n > bn then best, bn = cid, n end
    end
    return best or 1415
end

---------------------------------------------------------------------------
-- A chapter's card
---------------------------------------------------------------------------

local P

local Card = {}
Card.__index = Card

function Card.New(parent, i)
    local under = CreateFrame("Frame", nil, parent)
    under:SetAllPoints(parent)
    under:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))
    local art = CreateFrame("Frame", nil, parent)
    art:SetAllPoints(parent)
    local c = setmetatable({ i = i, card = Book.Raised(under, "card"), print = Book.Frame(under), art = art, maps = {}, rim = {},
        well = Book.Solid(parent, "BORDER", FADED, 0.1),
        mod = Book.Tex(art, "ARTWORK", 1), add = Book.Tex(art, "ARTWORK", 2),
        name = Book.Bold(Str(parent, "friz", 18, RUBRIC)), pages = Str(parent, "gari", 13, FADED),
        line = Str(parent, "friz", 13, INK), go = Book.Bold(Str(parent, "friz", 16, RUBRIC)) }, Card)
    for k = 1, 4 do c.rim[k] = Book.Solid(parent, "BORDER", G.hover.col, 1, 7) c.rim[k]:Hide() end
    c.hot = LG.Hot(parent, nil, function() LG.TurnLeaf(1, LG.CHAPTERS[i].n, "card") end)
    c.hot:SetScript("OnEnter", function() c:Hover(true) Book.Sound("hover", c) end)
    c.hot:SetScript("OnLeave", function() c:Hover(false) end)
    return c
end

function Card:Hover(on)
    local r = self.rect
    if not r then return end
    local g = on and G.hover.grow or 0
    local x0, y0, x1, y1, w = r[1] - g, r[2] - g, r[3] + g, r[4] + g, G.hover.w
    self.card:Set(x0, y0, x1, y1, on)
    -- the printed double rule on the card (Book.RAISED.frame; Joe: "we've
    -- lost some of the royalness to the border")
    if Book.RAISED.frame then self.print:Set(x0, y0, x1, y1) else self.print:SetShown(false) end
    Book.Box(self.rim[1], x0, y0, x1, y0 + w)
    Book.Box(self.rim[2], x0, y1 - w, x1, y1)
    Book.Box(self.rim[3], x0, y0, x0 + w, y1)
    Book.Box(self.rim[4], x1 - w, y0, x1, y1)
    for k = 1, 4 do self.rim[k]:SetShown(on) end
    self.hovered = on or nil
end

local function Fit(aw, ah, x0, y0, x1, y1)
    local k = math.min((x1 - x0) / aw, (y1 - y0) / ah)
    local w, h = aw * k, ah * k
    local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2
end

-- The well's picture: an emblem scaled down to fit, or a printed continent.
function Card:Art(ch, s, x0, y0, x1, y1)
    self.mod:Hide() self.add:Hide()
    if self.ink then self.ink:Hide() end
    for _, t in ipairs(self.maps) do t:Hide() end
    if ch.emblem then
        local E = Book.ARTS.emblem[ch.emblem]
        local a0, b0, a1, b1 = Fit(E.mod.w, E.mod.h, x0 + 2, y0 + 2, x1 - 2, y1 - 2)
        for key, t in pairs({ mod = self.mod, add = self.add }) do
            Book.Sub(t, E[key])
            t:SetBlendMode(key == "mod" and "MOD" or "ADD")
            Book.Box(t, a0, b0, a1, b1)
            t:Show()
        end
        self.drawn = ch.emblem
    elseif ch.map then
        local map = Continent(s, ch.map)
        local maps, art = self.maps, self.art
        local function Get(i, blend)
            local t = maps[i]
            if not t then t = art:CreateTexture(nil, "ARTWORK", nil, 1) maps[i] = t end
            t:SetBlendMode(blend)
            t:SetDesaturated(false)
            t:SetVertexColor(1, 1, 1, 1)
            t:SetAlpha(1)
            t:Show()
            return t
        end
        local crop = { 0.12, 0.05, 0.88, 0.95 }
        local a0, b0, a1, b1 = Fit((crop[3] - crop[1]) * 1002, (crop[4] - crop[2]) * 668, x0 + 2, y0 + 2, x1 - 2, y1 - 2)
        Book.WorldPrint(Get, 1, crop, a0, b0, a1 - a0, b1 - b0, art, { map = map, frac = true })
        self.drawn = "map:" .. map
    elseif ch.ink then
        -- a printed mark in ink (art director: My Travels' compass, the
        -- Atlas cartouche's own, Art/book/<ink>.tga: white on alpha)
        local t = self.ink
        if not t then t = self.art:CreateTexture(nil, "ARTWORK", nil, 2) self.ink = t end
        t:SetTexture(Book.ART .. ch.ink)
        t:SetTexCoord(0, 1, 0, 1)
        t:SetBlendMode("BLEND")
        t:SetVertexColor(Book.RGB(INK))
        t:SetAlpha(0.5)             -- printed tone, with the other emblems
        local a0, b0, a1, b1 = Fit(1, 1, x0 + 6, y0 + 6, x1 - 6, y1 - 6)
        Book.Box(t, a0, b0, a1, b1)
        t:Show()
        self.drawn = ch.ink
    end
end

function Card:Lay(s, x0, y0, x1, y1)
    local ch = LG.CHAPTERS[self.i]
    self.rect = { x0, y0, x1, y1 }
    self:Hover(false)
    local w = G.well
    local wx0, wy0 = x0 + w.inset, y0 + w.pad
    local wx1, wy1 = wx0 + w.w, y1 - w.pad
    Book.Box(self.well, wx0, wy0, wx1, wy1)
    self.well:Show()
    self:Art(ch, s, wx0, wy0, wx1, wy1)
    local tx, mid = wx1 + G.text, (y0 + y1) / 2
    local room = x1 - G.go - G.room - tx
    self.room = room
    FitText(self.name, ch.name, room, "friz", 18, 15)
    Put(self.name, tx, mid + G.name, "l")
    LG.Show(self.name, true)
    FitText(self.pages, ch.pages, room, "gari", 13, 11)
    Put(self.pages, tx, mid + G.pages, "l")
    self.pages:Show()
    local ok, line = pcall(LINES[LG.CHAPTERS[self.i].key], s)
    FitText(self.line, ok and line or "", room, "friz", 13, 11)
    Put(self.line, tx, mid + G.line, "l")
    self.line:Show()
    Book.HoverInked(self.line, nil, self.hot)
    Set(self.go, ">")
    Put(self.go, x1 - G.go, mid + 6, "r")
    LG.Show(self.go, true)
    Book.Box(self.hot, x0, y0, x1, y1)
    self.hot:Show()
end

---------------------------------------------------------------------------
-- The spread
---------------------------------------------------------------------------

local function Build(F)
    P = { cards = {} }
    LG.CONTENTS.P = P
    local Head = ns.ChronBattle.Head     -- the BGs tab's heading: kicker above, title, ornament
    P.headL = Head(F.L, CX, G.head, nil, true, Book.GILT_KICK)    -- the Ledger's opener: gold leaf (6k)
    P.headR = Head(F.R, RCX, G.head, nil, nil, Book.GILT_KICK)   -- level with the left page's dropped title (3.10, B3)
    for i = 1, #LG.CHAPTERS do P.cards[i] = Card.New(i <= 4 and F.L or F.R, i) end
end

-- The card rects, chapter by chapter (tests compare them with the frames).
function LG.CONTENTS.Rects()
    local ch = math.floor((G.bottom - G.top - G.gap * 3) / 4)
    local out = {}
    for i = 1, #LG.CHAPTERS do
        local left = i <= 4
        local k = left and i or i - 4
        local y = G.top + (k - 1) * (ch + G.gap)
        local x = left and G.left or G.right
        out[i] = { x[1], y, x[2], y + ch }
    end
    return out
end

local function Render(F, ctx)
    P.headL:Set("Your War", "contents of the ledger")
    P.headR:Set("Lands, Roads and Fellows", "the war around " .. ctx.who)
    for i, r in ipairs(LG.CONTENTS.Rects()) do P.cards[i]:Lay(ctx.s, r[1], r[2], r[3], r[4]) end
end

LG.spreads[0] = { Build = Build, Render = Render, only = { 793, 640 } }
