-- Warpath: Chronicle
-- The chronicle as a book (3.8.5): the book art (Art/book, drawn by
-- tools/art), five tabs on its top edge (Campaigns, Grudges and Ledger left
-- of the title plate, Settings and Warpath right of it), routing between
-- the pages, opening, What's New after an update, refreshing, and the
-- popups. Each page is its own file (ChronCampaigns, ChronGrudges,
-- ChronLedger, ChronWarpath; Settings in Options.lua) and registers in Chron.pages.
-- The shared art and type are Book.lua.
local ADDON, ns = ...
local C = ns.C
local Print, UISound = ns.Print, ns.UISound
local Campaign, Grudge = ns.Campaign, ns.Grudge
local Book = ns.Book
local O = Book.Old

local db, gdb, cfg, myName
ns.OnBind(function() db, gdb, cfg, myName = ns.db, ns.gdb, ns.cfg, ns.myName end)

local W, H, PAD, PW, PH = Book.W, Book.H, Book.PAD, Book.PW, Book.PH

local view = { section = "campaigns", list = {}, page = 1, preview = false, grudges = {}, pick = 1 }

-- What the page files share: the view, the book once built, Render, and
-- each page's Build/Render/Reset.
local Chron = { view = view, pages = {} }
ns.Chron = Chron
-- Whose war the footer tabs show, one choice shared by every chapter with
-- the five view tabs (the Ledger, Battlegrounds, Dungeons): 1 your
-- character, 2 My characters, 3 Guild, 4 Allies, 5 Everyone. Joe,
-- 3.10.0-beta3: "its kinda annoying that the bottom filters swap when I
-- change tabs". A tab picks it (Chron.who); a chapter takes it up when it
-- comes into view (its page's Who), and where a page can't show it, falls
-- back there and keeps it for the next.
Chron.who = 1

---------------------------------------------------------------------------
-- The book: art, two page frames, title plate, close, tabs
---------------------------------------------------------------------------

local Render

-- A page frame: where the old pages anchor (Grudges, Warpath, Settings).
-- The parchment itself is the book art. (.number, the old folio, stays
-- empty: test7's pages have no folios.)
local function Page(f, left)
    local p = CreateFrame("Frame", nil, f)
    p:SetSize(PW, PH)
    if left then p:SetPoint("TOPLEFT", PAD, -PAD) else p:SetPoint("TOPRIGHT", -PAD, -PAD) end
    p.number = O.Font(p, QuestFontNormalSmall, GameFontNormalSmall, O.FADED)
    p.number:SetPoint("BOTTOM", 0, 14)
    p.number:Hide()
    return p
end

-- The five tabs (ledger/lbase.py TABS_A): 92 units wide, render px.
local TABS = {
    { "Campaigns", "campaigns", 65, 175 }, { "Grudges", "grudges", 183, 293 }, { "Ledger", "ledger", 301, 411 },
    { "Battlegrounds", "battlegrounds", 695, 805 },
    { "Dungeons", "dungeons", 813, 923 }, { "Settings", "settings", 931, 1041 },
}
-- 3.9.0: the Warpath page (welcome, map key, What's New) gave its bookmark
-- to Dungeons (Joe, 2026-12-16) and is now the page after Settings: the
-- Settings footer turns to it, and its bookmark is Settings'.
Chron.UNDER = { warpath = "settings" }
-- 3.9.0: the sixth tab says "Battlegrounds" when the right group fits it,
-- else "BGs" (Joe, 2026-11-29: "Battlegrounds", "BGs" if it won't fit),
-- measured as the client draws it.
Chron.BG_SHORT = "BGs"
Chron.TABS = TABS

-- 3.8.5-test7: bookmarks drawn by Warpath (Book.Tab, BookChrome.lua), the
-- open one taller in the paper's colour and joined to the page.
-- A chapter changes at once (3.10, Joe 2026-12-18: no page turns in the book).
local function Riffle(key)
    local from, to
    for i, t in ipairs(TABS) do
        if t[2] == (Chron.UNDER[view.section] or view.section) then from = i end
        if t[2] == key then to = i end
    end
    local dir = (from and to and to < from) and -1 or 1
    view.section = key
    Book.Sound("chapter")
    if Book.Motion and Chron.book then
        Book.Motion.Turn(Chron.book, dir, Render)
    else
        Render()
    end
end
Chron.Riffle = Riffle

-- A chapter's first page (its index, contents or newest), set without
-- drawing: each page's First puts its own page state back (3.9.0 hotfix,
-- Joe 2026-12-17: "if I click a tab on the top it should take me to the
-- first page of that tab, not the last page I was on in that tab").
-- Choices that filter (Me/Guild/Allies, Your campaigns/Shared) are kept.
local function First(key)
    local p = Chron.pages[key]
    if p and p.First and not p.broken then
        local ok, err, stack = Chron.Try(p.First)
        if not ok then Chron.Fail(key, "open", err, stack) end
    end
end
Chron.First = First

-- Only the top bookmarks go to a chapter's first page. Chron.Go (a row or
-- arrow inside a page) and reopening the book keep their own ways.
local function PickTab(key)
    if view.section ~= key or Chron.UNDER[view.section] == key then
        First(key)
        Riffle(key)
        return
    end
    -- the open tab's bookmark again: its first page too
    local p = Chron.pages[key]
    if p and p.Home then p.Home() else First(key) Render() end
end

-- The right group's span holds its tabs at the closest gap, or the long
-- label gives way to the short one.
function Chron.FitTabs(tabs)
    local T = Book.ARTS.tab
    local sum, n, bg = 0, 0, nil
    for _, t in ipairs(tabs) do
        if t.key == "battlegrounds" then bg = t Book.Set(t.text, "Battlegrounds") end
    end
    for _, t in ipairs(tabs) do
        if (t.x0 + t.x1) / 2 >= Book.ARTS.book.spine then sum, n = sum + t:Need(), n + 1 end
    end
    if bg and sum + (n - 1) * T.minGap > T.right[2] - T.right[1] then Book.Set(bg.text, Chron.BG_SHORT) end
    Book.LayTabs(tabs)
end

---------------------------------------------------------------------------
-- 3.10 ribbons (stylist, round 4): two silk ribbon markers come out from
-- under the page block at the spine foot, lie over the cover board (their
-- shadow on the leather), roll over its foot edge and hang free in the gap
-- the view tabs leave at the spine (Joe 19:25Z: spread the tabs slightly). The leaves' foot (cut from book.tga,
-- paper only) is drawn over their tucked ends, with its 6a contact shadow
-- baked into the silk. The rubric one is the reader's place: hover pulls
-- it 3 px, click goes back to the chapter the book was last closed on.
-- Art: Art/book/ribbons.tga (128x128); cells { x, y, w, h } and where
-- they lie, in canvas px.
---------------------------------------------------------------------------
local RIB = { file = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\ribbons", n = 128,
    red = { 0, 0, 16, 96, at = { 530, 698 } }, ochre = { 16, 0, 16, 96, at = { 543, 698 } },
    leaf = { 32, 0, 32, 24, at = { 528, 694 } } }
Chron.RIBBON = RIB

local function RibPiece(f, cell, sub, dy, host)
    local t = (host or f):CreateTexture(nil, "ARTWORK", nil, sub)
    t:SetTexture(RIB.file)
    t:SetTexCoord(cell[1] / RIB.n, (cell[1] + cell[3]) / RIB.n, cell[2] / RIB.n, (cell[2] + cell[4]) / RIB.n)
    t.Place = function(_, d)
        local x, y = cell.at[1], cell.at[2] + (d or 0)
        Book.Box(t, x, y, x + cell[3], y + cell[4], f)
    end
    t:Place(dy)
    return t
end

local function Ribbons(f)
    -- in front of the book and the view tabs (Joe 19:25Z: the tabs spread
    -- at the spine to leave the ribbons a clear gap, A.vtab.spine), under
    -- the leaves' foot, which is redrawn over their tucked ends
    local host = CreateFrame("Frame", nil, f)
    host:SetAllPoints(f)
    host:SetFrameLevel(f:GetFrameLevel() + 20)
    local ochre = RibPiece(f, RIB.ochre, 1, nil, host)
    local red = RibPiece(f, RIB.red, 2, nil, host)
    local leaf = RibPiece(f, RIB.leaf, 3, nil, host)
    -- the red tail below the cover takes the mouse
    local b = CreateFrame("Button", nil, host)
    Book.Box(b, 532, 736, 544, 790, f)
    b:SetScript("OnEnter", function(self)
        red:Place(3)
        red:SetVertexColor(1.12, 1.06, 1.0)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Back to where you left off")
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        red:Place(0)
        red:SetVertexColor(1, 1, 1)
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function()
        local m = gdb and gdb.ribbon
        if m and m.section and Chron.pages[m.section] then Chron.Go(m.section) end
    end)
    f.ribbons = { red = red, ochre = ochre, leaf = leaf, button = b }
end
Chron.Ribbons = Ribbons

local function BuildBook()
    local f = CreateFrame("Frame", "WarpathChronicle", UIParent)
    f:SetSize(W, H)
    f:SetPoint("CENTER", -40, 20)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    -- 3.9.0: the view tabs hang ~36 render px under the book; keep them on screen
    -- 3.10: the ribbons hang ~44 render px under the book
    f:SetClampRectInsets(0, 0, 0, -38)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "WarpathChronicle")
    f:SetScript("OnHide", function()
        if not Chron.quiet then Book.Sound("close") end
        if gdb then gdb.ribbon = { section = view.section, page = view.page } end
        -- closing is instant: any leaf or fade ends where it would
        if Book.Motion then Book.Motion.FinishAll() end
        -- opened by an update: closing the book, however, marks it seen
        if view.newsPending then
            view.newsPending = nil
            gdb.seenVersion = ns.VERSION
            gdb.newsWaiting = nil
            gdb.installed = gdb.installed or ns.VERSION
        end
    end)

    f.shadow = Book.Art(f)
    Ribbons(f)
    f.dress = Book.Dress(f)
    f.etch = Book.Etch(f)
    f.left, f.right = Page(f, true), Page(f, false)

    -- the title plate (the game's, Book.ARTS.plate) and the close button,
    -- over the chosen tab
    local over = Book.Corners(f)
    local A = Book.ARTS
    local plate = over:CreateTexture(nil, "OVERLAY")
    plate:SetTexture(A.plate.file)
    plate:SetSize(A.plate.w, A.plate.h)
    plate:SetPoint("TOP", f, "TOP", 0, A.plate.y)
    f.plate = plate
    f.title = over:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOP", plate, "TOP", 0, A.plate.textY)
    -- the cast close (Book.Close). Never the template's click: it goes
    -- through HideUIPanel, which the secure panel manager ignores in combat;
    -- the book is a plain frame, so it is hidden directly
    f.close = Book.Close(over, f, function() f:Hide() end)

    f.tabs = {}
    for i, spec in ipairs(TABS) do f.tabs[i] = Book.Tab(f, spec, PickTab) end
    Chron.FitTabs(f.tabs)
    return f
end

---------------------------------------------------------------------------
-- Settings: built by Options.lua (3.8.5: chronicle-settings.md), on two
-- frames that cover the book, as the kit's positions expect
---------------------------------------------------------------------------

local function BuildSettingsPages(f)
    local L = CreateFrame("Frame", nil, f)
    L:SetAllPoints(f)
    local R = CreateFrame("Frame", nil, f)
    R:SetAllPoints(f)
    f.set = { L = L, R = R }
    if ns.Settings then ns.Settings.Build(L, R) end
end
Chron.pages.settings = {
    Build = BuildSettingsPages,
    Render = function()
        Chron.book.left.number:SetText("")
        Chron.book.right.number:SetText("")
        if ns.Settings then ns.Settings.Render() end
    end,
    -- the top bookmark: the first section (Alerts)
    First = function() if ns.Settings and ns.Settings.First then ns.Settings.First() end end,
}

---------------------------------------------------------------------------
-- Rendering and opening
---------------------------------------------------------------------------

-- Each page's frames: the pairs Build left in book[key] ({ L, R }).
local HOLDS = { campaigns = "camp", grudges = "gr", warpath = "news", settings = "set", ledger = "ledger",
    battlegrounds = "bg", dungeons = "dg" }

function Render()
    local book = Chron.book
    if not book then return end
    -- 3.10.0-beta4 (Joe's screenshot: part of the page showing beside the
    -- shut cover): while the cover is shut or swinging (Book.Cover holds
    -- what it hid), drawing the page again (a font settling, an event)
    -- would light its parts where the cover hid them. It waits, and draws
    -- once the cover has landed (M.CoverLanded).
    local c = book.cover
    if c and c.hid and c:IsShown() and book:IsShown() then c.redraw = Render return end
    -- the reader's name in the game's own class colour: the header sits on the
    -- client's dark plate, not on paper (style guide 1c)
    local who = myName or "you"
    local _, cls = pcall(UnitClass, "player")
    if myName and type(cls) == "string" then who = Book.GameInked(who, cls) end
    book.title:SetText("Chronicle of " .. who)
    if Book.HoverInked then Book.HoverInked(book.title) end
    local sec = view.section
    book.dress:Set(sec)
    for key, hold in pairs(HOLDS) do
        local pages = book[hold]
        if pages then
            if pages.L then pages.L:SetShown(sec == key) end
            if pages.R then pages.R:SetShown(sec == key) end
        end
    end
    -- the tabs again: an addon font may have settled since they were laid
    Chron.FitTabs(book.tabs)
    local mark = Chron.UNDER[sec] or sec
    for _, t in ipairs(book.tabs) do t:Lay(t.key == mark and "on" or "off") end
    local page = Chron.pages[sec] or Chron.pages.warpath
    if page.broken then return end
    -- a chapter coming into view takes up the shared footer choice
    if sec ~= Chron.whoAt then
        Chron.whoAt = sec
        if page.Who then Chron.Try(page.Who, Chron.who or 1) end
    end
    local ok, err, stack = Chron.Try(page.Render)
    if not ok then Chron.Fail(sec, "draw", err, stack) end
    -- the etching grows from what the page now holds (Etch.lua)
    Chron.Try(Book.EtchLay)
end
Chron.Render = Render
-- open another section of the open book, as its bookmark does
function Chron.Go(key)
    if view.section == key then return end
    Riffle(key)
end

local function Popups()
    if not StaticPopupDialogs or StaticPopupDialogs.WARPATH_GRUDGE_NAME then return end
    local function EditBoxOf(self) return self.editBox or self.EditBox end
    StaticPopupDialogs.WARPATH_GRUDGE_NAME = {
        text = "Inscribe a grudge against whom?\n(First and last name)",
        button1 = "Inscribe", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 60,
        OnAccept = function(self)
            local name = EditBoxOf(self):GetText():match("^%s*(.-)%s*$")
            if name ~= "" then ns.Dispatch("grudge " .. name) end
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            local name = self:GetText():match("^%s*(.-)%s*$")
            if name ~= "" then ns.Dispatch("grudge " .. name) end
            parent:Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.WARPATH_GRUDGE_FORGIVE = {
        text = "Forgive %s?\nTheir name is struck off.",
        button1 = "Forgive", button2 = CANCEL or "Cancel",
        OnAccept = function(_, full) if full then Grudge.Forgive(full) end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local ORDER = { "campaigns", "grudges", "warpath", "settings", "ledger", "battlegrounds", "dungeons" }

-- One page that fails to build or draw doesn't take the book down with it
-- (3.8.5-test1 lost every tab to one font error): one chat line, the rest
-- of the book works, and the error is kept for whoever fixes it.
-- fn(...) under xpcall: ok, the error, and where it happened
function Chron.Try(fn, ...)
    local args, stack = { ... }, nil
    local ok, err = xpcall(function() return fn(unpack(args)) end,
        function(e) stack = debugstack and debugstack(2, 12, 0) or nil return e end)
    return ok, err, stack
end

function Chron.Fail(key, what, err, stack)
    local page = Chron.pages[key]
    if page then page.broken = true end
    ns.Print(("the chronicle couldn't %s its %s page: %s"):format(what, key, tostring(err)))
    if gdb then
        gdb.bookErrors = gdb.bookErrors or {}
        table.insert(gdb.bookErrors, 1, { t = time(), v = ns.VERSION, page = key, what = what, err = tostring(err),
            stack = stack })
        while #gdb.bookErrors > 5 do table.remove(gdb.bookErrors) end
    end
end

local function Build()
    local book = BuildBook()
    Chron.book = book
    for _, key in ipairs(ORDER) do
        local p = Chron.pages[key]
        if p and p.Build then
            local ok, err, stack = Chron.Try(p.Build, book)
            if not ok then Chron.Fail(key, "build", err, stack) end
        end
    end
    Popups()
end

local Chronicle = {}

-- section: "campaigns" (default), "grudges", "ledger", "battlegrounds", "dungeons", "settings" or "warpath".
function Chronicle.Open(preview, section)
    -- 3.10: after an update or a first install the reader's own first plain
    -- open (minimap, /warpath chronicle) goes to the closed cover and Welcome
    -- Back; opens that ask for a page (a grudge alert, a shared campaign) go
    -- there, and the welcome waits for the next plain open.
    if not preview and not section and gdb and gdb.newsWaiting then
        return Chronicle.News(gdb.newsWaiting.since)
    end
    -- 3.8.3: opens by hand inside a battleground too (it only reads). It
    -- still closes on the way in and never opens there by itself.
    local first = not Chron.book
    if first then Build() end
    local book = Chron.book
    view.preview = preview and true or false
    view.section = section or (preview and view.section) or "campaigns"
    view.page, view.pick = 1, 1
    view.newSince = nil
    for key, p in pairs(Chron.pages) do
        if p.Open and not p.broken then
            local ok, err, stack = Chron.Try(p.Open, preview)
            if not ok then Chron.Fail(key, "open", err, stack) end
        end
    end
    for key, p in pairs(Chron.pages) do
        if p.Reset and not p.broken then
            local ok, err, stack = Chron.Try(p.Reset, book)
            if not ok then Chron.Fail(key, "open", err, stack) end
        end
    end
    Render()
    -- a new frame starts shown, so the first open counts as opening too
    local opening = first or not book:IsShown()
    if opening then Book.Sound("open") end
    book:Show()
    -- the etching reads the page as it shows (Etch.lua: a hidden book lays
    -- nothing); a client without OnShow on this path still gets it here
    Chron.Try(Book.EtchLay)
    if opening and Book.Motion then Book.Motion.Open(book) end
    -- an addon font may apply only after the first draw: lay out again if
    -- what the faces measure changes
    Book.Settle(function() if book:IsShown() then Render() end end)
end

function Chronicle.Toggle()
    local book = Chron.book
    if book and book:IsShown() and not view.preview then book:Hide() else Chronicle.Open() end
end

function Chronicle.Hide() if Chron.book then Chron.book:Hide() end end

-- For a campaign's replay (Replay.lua; 3.10.6): the book goes and comes back
-- without its own sounds (the map window's are heard), and as you left it.
-- Opening it afresh put the page's folds and scroll back to the start.
function Chronicle.Shut()
    Chron.quiet = true
    Chronicle.Hide()
    Chron.quiet = nil
end
-- c, guest: the campaign the replay came from (guest: a friend's, as sent)
function Chronicle.Back(c, guest)
    local book = Chron.book
    if not book or book:IsShown() then return end
    if view.section == "campaigns" and view.guest == guest and ns.ChronCampaigns.Frames().camp == c then
        book:Show()
        Chron.Try(Book.EtchLay)
        return
    end
    -- something else was opened and closed meanwhile
    Chronicle.Open(false, "campaigns")
    for i, x in ipairs(view.list or {}) do if x == c then view.page = i end end
    view.guest = guest
    Render()
end

-- After an update (or a first install): open on the Warpath tab, marking
-- the releases newer than `since` (nil on a first install: nothing marked).
-- Closing the book marks this release seen (OnHide).
function Chronicle.News(since)
    Chronicle.Open(false, "warpath")
    local book = Chron.book
    if not (book and book:IsShown()) then return end
    view.newSince, view.newsPending = since, true
    Render()
    -- 3.10 concept A: shut until the reader opens it
    if Book.Cover then
        -- the board swings open and lands straight on Welcome Back
        -- (Book.Motion.CoverOpen); the open sound as it lifts
        Book.Cover(book, function() Book.Sound("open") end)
    end
end

-- 3.10 (Joe 2026-12-18): /warpath cover plays the cover opening again on
-- demand: the book shuts, then opens on its Warpath page the same way it does
-- after an update. It marks nothing seen.
function Chronicle.PlayCover()
    if not Book.Cover then return end
    if Chron.book and Chron.book:IsShown() then Chronicle.Hide() end
    Chronicle.Open(false, "warpath")
    local book = Chron.book
    if not (book and book:IsShown()) then return end
    Book.Cover(book, function() Book.Sound("open") end)
end

function Chronicle.Shown() return Chron.book and Chron.book:IsShown() and view.section end

function Chronicle.Refresh()
    local book = Chron.book
    if book and book:IsShown() and not view.preview then
        local p = Chron.pages[view.section]
        if p and p.Refresh then p.Refresh() end
        Render()
    end
end

-- The campaign on the open page (for /warpath chronicle share).
function Chronicle.Current()
    local book = Chron.book
    if book and book:IsShown() and not view.preview and view.section == "campaigns" then return view.list[view.page] end
end

function ns.ChronicleShareMenu(owner)
    if view.preview then Print("these are sample pages; there's nothing real to share.") return end
    local c = view.list[view.page]
    local function To(where, who) return function() Campaign.Share(c, where, who) end end
    local items = {
        { text = "Guild", func = To("guild") },
        { text = "Party / raid", func = To("party") },
        { text = "Say", func = To("say") },
    }
    Campaign.WhisperItems(items, "Whisper this campaign to whom?", function(name) Campaign.Share(c, "whisper", name) end)
    if not ns.Menu(owner, "Share this campaign", items) then Campaign.Share(c, "guild") end
end

ns.Chronicle = Chronicle
