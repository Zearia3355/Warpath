-- Warpath: the chronicle's Campaigns tab (3.8.5)
-- One spread per campaign, as docs/design/chronicle-campaigns.md sets it:
-- the date line, the two-line title, the prose hand-wrapped round a sunk
-- drop cap with each foe's name its own string, and the route map (left);
-- Deeds and Losses in a printed frame that scrolls, folding zone lines and
-- S3b rows, then The Reckoning (right); the kit's footer row with
-- Earlier/Later, "campaign N of M" and the quiet filter.
--
-- 3.8.5-test7 (review 2, Joe's approved combined_campaigns/combined_patrol):
-- every column inside Book.SAFE on the v4 art, the deeds in the printed
-- frame at a fixed size (an empty night prints the horn in it), the map a
-- crop round the route, ending clear of the footer row, and dotted leaders
-- with ink figures in The Reckoning.
--
-- Every position is the spec's, in render px (Book.X/Y convert), and the
-- spec's table is GEOMETRY below, which a test checks the built page against.
local ADDON, ns = ...
local C = ns.C
local MapName, UISound, Waypoint = ns.MapName, ns.UISound, ns.Waypoint
local Campaign = ns.Campaign
local Book, Chron = ns.Book, ns.Chron
local view = Chron.view
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW
local FADED2, LEVEL2 = Book.FADED2, Book.LEVEL2

local db, gdb, cfg, myName
ns.OnBind(function() db, gdb, cfg, myName = ns.db, ns.gdb, ns.cfg, ns.myName end)

local Page = {}
ns.ChronCampaigns = Page

-- The spec's geometry (render px on the 1092x748 design canvas; y are
-- baselines unless named top). Code and spec are compared by a test.
-- Columns sit inside Book.SAFE (L 81-502, R 590-1012, down to 654).
local G = {
    L0 = 96, LR = 502, CX = 299, RCX = 793,
    date = { y = 107, px = 12, track = 1.2, rule = 40, gap = 12, dy = -4 },
    title = { y = 150, lh = 35, px = 31, ratio = 0.78, track = 0.6 },
    orn = { below = 17, half = 120 },
    -- Joe, 2026-11-28, "B": the prose at 16 on 20 (the design's 18 on 22
    -- ran a long night's map over the footer, Friz being wider in game);
    -- the cap is still two leadings and a cap height tall: 72 (was 80)
    prose = { gap = 40, px = 16, lh = 20 },
    cap = { lines = 3, px = 72, x = 96, stem = 5, foot = 6,
        gw = 26, gtop = 14, gfoot = 5, ggap = 4 },  -- the gilt initial's panel (6k; at least gw wide, ggap to its word)
    -- the route map: a crop of the world map round the route (a margin of
    -- 44 layer px, 66 up and down, at least 240 wide). A long night pushes
    -- the map down, its top never below 502 (so at least 150 tall); past
    -- that the guard drops sentences.
    -- 3.9.0 (Joe, 2026-12-16 23:57Z; test13 C6, style guide 6j): every
    -- night's plate stands on y 652 and rises to 12 px under the prose
    -- (top 0: no other cap), the crop zoomed to the route; only the world
    -- print's own height stops it, and the paper above keeps the etching.
    map = { w = 392, top = 0, limit = 502, gap = 12, quiet = 12, bottom = 652, cx = 299, inset = 12, margin = 44, minW = 240,
        edge = 22, edgeY = 15 },
    head = { x = 793, y = 120, px = 25, orn = 133, half = 110 },
    share = Book.HeadCorner("right"),   -- inside the etched margin (style guide 6d)
    replay = Book.HeadCorner("left"),   -- Share's twin at the left of the right page
    -- the printed frame (Book.FRAME's right page: 590 to 1003), fixed size.
    -- 3.9.0 (Joe, 2026-12-16: "The Reckoning" ran into the card above it in
    -- game): 6 px shorter and the Reckoning 6 px lower, so its heading keeps
    -- the spacing rules' 16 px under the card (docs/visual-language.md 3a)
    -- 3.9.0 deeds (Joe approved the round 3 mock, 2026-12-16): the Reckoning
    -- has 8 rows, so the frame is two rows (52 px) shorter and the
    -- Reckoning 52 px higher; its last row stays at y 640
    sheet = { 590, 143, 995, 383 },
    win = { 597, 152, 989, 366 },   -- the clip 10 px inside the frame's foot (test8: a half row drew across it)
    cord = { 980, 168, 358 },
    col = { 602, 969 },
    first = 168, row = 26, zone = 21, after = 18, folded = 30, tail = 10,
    empty = { emblem = 262, line = 358 },
    -- 3.9.0 (test13 C4: the side's strip all but touched "Alliance put to the
    -- axe" at the game's font): the swell 2 px higher and the rows 2 px lower,
    -- so the strip's ink keeps 8 px over the first row; its last row at y 642
    reck = { head = 418, px = 23, orn = 429, half = 100, x0 = 616, x1 = 987, y = 460, lh = 26, dots = 6,
        quiet = 26 },   -- 3.10: a quiet ride's line, a row's air under its last row
}
Page.GEOMETRY = G

-- The drop cap's stem and foot: Book.STEM.
local STEM = Book.STEM

-- The map print: Book.WorldPrint.
-- The design's crop of the world map layer (1002 x 668 px).
local CROP = { 58.2, 144.9, 855.2, 530.7 }
-- Ink on the map, already multiplied by the page's tone under it
-- (226,161,78), as the design's print multiplies its labels.
local MAP_RED, MAP_INK, MAP_LABEL, MAP_COUNT = { 150, 26, 14 }, { 70, 40, 14 }, { 62, 25, 4 }, { 133, 16, 4 }

local TAGS = { first = "first blood", grudge = "grudge", avenged = "revenge" }

---------------------------------------------------------------------------
-- The list: newest first, quiet campaigns hidden unless asked for
---------------------------------------------------------------------------

local quietOf = setmetatable({}, { __mode = "k" })

local function Quiet(c)
    local q = quietOf[c]
    if q == nil then
        local ok, p = pcall(ns.Chronicler.Write, c, myName)
        q = ok and p.quiet or false
        if not Campaign.IsOpen(c) then quietOf[c] = q end     -- the open one can still find a fight or a dungeon
    end
    return q
end

-- 3.10 (stat keeper 9): a quiet Reckoning, for a ride with no kill, no
-- death and nothing the deed recorder saw. It says "No blood spilled." there,
-- and only there (the card's line goes).
local function QuietReckoning(camp)
    local sm = Campaign.Summary(camp)
    local pve = type(camp.pve) == "table" and camp.pve
    local runs, raids = 0, 0
    if pve then runs, raids = Page.Runs(camp) end
    return (sm.kills or 0) == 0 and (sm.deaths or 0) == 0
        and not (pve and ((pve.mobs or 0) + runs + raids + (pve.quests or 0) + (pve.gold or 0)) > 0)
end

-- The newest always shows, so the book never opens on nothing; a favorite
-- always shows too.
local function Filter(all, showQuiet)
    local out, hidden = {}, 0
    for i, c in ipairs(all) do
        if i == 1 or showQuiet or c.fav or not Quiet(c) then out[#out + 1] = c else hidden = hidden + 1 end
    end
    return out, hidden
end
Page.Filter = Filter

-- keep: stay on the campaign that's open (a refresh, the quiet box);
-- otherwise open on the newest.
local function Load(preview, keep)
    local all = preview and { Campaign.Sample() } or Campaign.List()
    if #all == 0 then all = { db.campaign } end
    view.all = all
    keep = keep and view.list and view.list[view.page]
    local quietN = 0
    for i = 2, #all do if not all[i].fav and Quiet(all[i]) then quietN = quietN + 1 end end
    view.quietN = quietN
    view.list = Filter(all, preview or (cfg and cfg.chronQuiet))
    view.page = 1
    for i, c in ipairs(view.list) do if c == keep then view.page = i end end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local P   -- the page's frames and pools, once built

local function Turn(delta)
    if view.guest then
        -- a friend's campaign: back to Shared, or the same friend's next one
        local list, at = ns.ChronShared.FromSame(view.guest)
        if delta == 1 then view.guest = nil
        elseif list[at + 1] then view.guest = list[at + 1] ns.ChronShared.Pick(view.guest)
        else return end
        P.folded, P.sheet.scroll = {}, 0
        Book.Sound("turn")
        Chron.Render()
        return
    end
    local n = #view.list
    local to = view.page + delta
    if to < 1 or to > n then return end
    view.page = to
    P.folded, P.sheet.scroll = {}, 0
    Book.Sound("turn")
    Chron.Render()
end

---------------------------------------------------------------------------
-- The bookmark (3.10.5; Joe approved the preview, 2026-12-22): a silk
-- ribbon over the left page's top edge, by the spine. A plain end shows on
-- a campaign that isn't a favorite; the mouse turns it red and draws it
-- down a little; a click drops it down the page, with its gilt star.
-- Art/book/bookmark.tga (tools/art/bookmark.py), at twice the canvas size:
-- cells of 32 x 112 canvas px, red with the star, plain linen, red.
---------------------------------------------------------------------------
local MARK = { x = 503, y = 71, w = 32, h = 112, silk = { 5, 25 }, tail = 96, sheet = 128,
    off = 30, hover = 40, on = 92, pull = 4, drop = 0.14 }
Page.MARK = MARK

-- A length of ribbon: the cloth slides over the page's edge, so its foot
-- shows and the rest of it is behind the page.
local function Cloth(t, cell, len, a)
    t:SetShown(a > 0)
    if a <= 0 then return end
    local m = MARK
    local cut = m.tail - len
    t:SetTexCoord(cell * m.w / m.sheet, (cell + 1) * m.w / m.sheet, cut / m.sheet, m.h / m.sheet)
    Book.Box(t, m.x, m.y, m.x + m.w, m.y + m.h - cut, P.L)
    t:SetAlpha(a)
end

-- k: how lit by the mouse. b.len is where a drop or a lift has got to.
local function DrawMark(k)
    local b, m = P.mark, MARK
    local on = P.camp and P.camp.fav
    local len = b.len or (on and m.on + m.pull * k or m.off + (m.hover - m.off) * k)
    Cloth(b.star, 0, len, on and 1 or 0)
    Cloth(b.plain, 1, len, on and 0 or 1)
    Cloth(b.red, 2, len, on and 0 or k)
    b.shown = len
end

local SAMPLE = "These are sample pages: your own campaigns open it."
local function MarkTip(self)
    if P.camp.fav then
        Book.Tip.Control(self, "ANCHOR_RIGHT", "One of your favorites", "Kept until you take it off. Click to take it off.")
    else
        Book.Tip.Control(self, "ANCHOR_RIGHT", "Add to your favorites",
            "Lists it under Favorites and keeps it for good. Of the others, Warpath keeps your last " .. C.CAMPAIGN_KEEP .. ".")
    end
end

-- On or off the list; asks first when taking it off means losing it soon.
function Page.Favorite(camp, on, done)
    local function Go()
        Campaign.SetFavorite(camp, on)
        Book.Sound("pick")
        if done then done() else Chron.Render() end
    end
    if on or not Campaign.Slips(camp) then Go() return end
    if StaticPopupDialogs and not StaticPopupDialogs.WARPATH_FAV_REMOVE then
        StaticPopupDialogs.WARPATH_FAV_REMOVE = {
            text = "Take %s off your favorites?\nIt's older than the campaigns Warpath keeps, so it will be deleted when your next one ends.",
            button1 = REMOVE or "Remove", button2 = CANCEL or "Cancel",
            OnAccept = function(_, go) if go then go() end end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end
    if StaticPopup_Show then
        local d = StaticPopup_Show("WARPATH_FAV_REMOVE", Campaign.Summary(camp).title)
        if d then d.data = Go end
    end
end

local function MarkClick(b)
    local camp, from = P.camp, b.shown
    Page.Favorite(camp, not camp.fav, function()
        Chron.Render()
        if P.camp ~= camp then return end
        local to = b.shown
        Book.Motion.Run(b.star, MARK.drop, function(p)
            b.len = p < 1 and from + (to - from) * Book.Motion.Out(p) or nil
            Book.Hover.Refresh(b)
        end)
        if GameTooltip:IsOwned(b) then MarkTip(b) end
    end)
end

local function BuildMark(L)
    local b, m = CreateFrame("Button", nil, L), MARK
    P.mark = b
    b.bsoft = true      -- it hangs over the page's edge, by the spine, outside the text's margins
    for i, k in ipairs({ "plain", "red", "star" }) do
        b[k] = b:CreateTexture(nil, "ARTWORK", nil, i)
        b[k]:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\bookmark")
        b[k].bart = true
    end
    b:SetScript("OnEnter", MarkTip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnClick", MarkClick)
    Book.Hover.Attach(b, DrawMark, { kind = "ribbon", sound = true })
end

-- The ribbon of the campaign on the page: none on a friend's or the sample.
local function LayMark()
    local b, m = P.mark, MARK
    local mine = not view.guest and not view.preview
    b:SetShown(mine)
    if not mine then return end
    Book.Box(b, m.x + m.silk[1] - 2, m.y, m.x + m.silk[2] + 2, m.y + (P.camp.fav and m.on or m.hover) + 2, P.L)
    Book.Hover.Refresh(b)
end

local function BuildLeft(L)
    BuildMark(L)
    P.date = Book.Caps(L, "friz", G.date.px, FADED, { track = G.date.track })
    P.dateRules = { Book.Rule(L, 0, 1, 0, RUBRIC, 0.55), Book.Rule(L, 0, 1, 0, RUBRIC, 0.55) }
    P.title = {}
    for i = 1, 2 do
        -- a campaign's title is a chapter opener: gilt-edged rubric (style guide 6k)
        P.title[i] = Book.GiltCaps(L, G.title.px, G.title.ratio, G.title.track)
    end
    P.cap = Str(L, "morph", G.cap.px, RUBRIC)
    Book.Shadow(P.cap, SHADOW)
    P.initial = Book.Initial(L, "tall")     -- the illuminated drop cap (6k)
    P.lines, P.hovers = {}, {}
    P.map = CreateFrame("Frame", nil, L)
    P.map:SetAllPoints(L)
end

-- 3.9.0: Replay plays the campaign on the map; on a friend's campaign
-- Share becomes Remove (CampShare.lua).
-- 3.10 (Joe 2026-12-18, concept A): what the page lends the replay to lift
-- into the map window: its map frame and the plate's rect on it (UI units, y
-- down from the page's top; 3.10.6: they were the art's own px, 1.2 to a
-- unit, so the plate flew off to the upper left instead of onto the window).
function Page.LiftFrom()
    local m = P.mapPool
    local r = m and m.plate and m.plate.rect
    if not (r and P.map and P.map:IsVisible()) then return end
    return { frame = P.map, home = P.map:GetParent(), page = P.L, rect = { Book.X(r[1]), -Book.Y(r[2]), Book.X(r[3]), -Book.Y(r[4]) }, guest = view.guest }
end

local function ReplayClick()
    if view.preview then return end
    if ns.Replay then ns.Replay.liftFrom = Page.LiftFrom() end
    local r = view.guest
    if r then
        ns.CampShare.Replay(r)
        -- (not while its map is lifted into the map window)
        if not (ns.Replay and ns.Replay.lift) then Chron.Render() end
        return
    end
    if P.camp and ns.Replay then ns.Replay.PlayCampaign(P.camp) end
end

local function ShareClick(self)
    local r = view.guest
    if r then
        if ns.ChronShared then ns.ChronShared.AskRemove(r) end
        return
    end
    ns.ChronicleShareMenu(self)
end

local function BuildRight(R)
    local h = Book.Caps(R, "morph", G.head.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    h:Set("Deeds and Losses", G.head.x, G.head.y, "m")
    P.head = h
    Book.Ornament(R, G.head.x, G.head.orn, G.head.half)

    local share = CreateFrame("Button", nil, R, "UIPanelButtonTemplate")
    Book.Box(share, G.share[1], G.share[2], G.share[3], G.share[4])
    share:SetText("Share")
    share:SetScript("OnClick", ShareClick)
    share:SetScript("OnEnter", function(self)
        if view.guest then
            Book.Tip.Control(self, "ANCHOR_LEFT", "Remove this campaign", "From your Shared campaigns. Ask them to share it again to get it back.")
        else
            Book.Tip.Control(self, "ANCHOR_LEFT", "Share this campaign",
                "Two lines in guild, party, say or a whisper. Friends with Warpath can click the first to get the whole campaign, its replay included.")
        end
    end)
    share:SetScript("OnLeave", GameTooltip_Hide)
    P.share = share

    -- Replay (Joe, 2026-12-16): on every campaign, greyed out with the
    -- reason when there's nothing to play. Claude's call: Share's twin at
    -- the right page's other top corner, so the heading stays centred.
    -- 3.9.0: a friend's campaign too (CampShare.Replay tells them).
    local replay = CreateFrame("Button", nil, R, "UIPanelButtonTemplate")
    Book.Box(replay, G.replay[1], G.replay[2], G.replay[3], G.replay[4])
    replay:SetText("Replay")
    if replay.SetMotionScriptsWhileDisabled then replay:SetMotionScriptsWhileDisabled(true) end
    replay:SetScript("OnClick", ReplayClick)
    replay:SetScript("OnEnter", function(self)
        Book.Tip.Control(self, "ANCHOR_RIGHT", "Replay", "Play this campaign on the map.", self.why)
    end)
    replay:SetScript("OnLeave", GameTooltip_Hide)
    P.replay = replay

    P.sheet = Book.Sheet(R, G.sheet, G.win, G.cord)
    P.sheet.step = G.row                 -- a notch of the wheel: one row
    P.zones, P.rows = {}, {}
    -- an empty night: the printed horn and one line inside the frame
    P.emblem = Book.Emblem(R, "horn")
    P.empty = Str(R, "gari", 19, INK)

    local rh = Book.Caps(R, "morph", G.reck.px, RUBRIC, { ratio = 0.78, track = 0.6, shadow = SHADOW })
    rh:Set("The Reckoning", G.RCX, G.reck.head, "m")
    P.reckHead = rh
    P.reckOrn = Book.Ornament(R, G.RCX, G.reck.orn, G.reck.half)
    P.reck = {}
    for i = 1, 8 do
        -- label (Friz 18 ink), dotted leader, figure (EB Garamond Bold 21
        -- in ink, faux bold) or "none" (EB Garamond Italic 18, faded)
        local r = { label = Str(R, "friz", 18, INK), value = Book.Bold(Str(R, "garb", 21, INK)),
            none = Str(R, "gari", 18, FADED2), dots = {} }
        P.reck[i] = r
    end
end

-- The footer row (Book.Footer): Earlier and Later at the outer corners, the
-- quiet check box in the control slot, "campaign N of M" on the right page.
local function BuildFooter(L)
    local ft = Book.Footer(L)
    P.foot = ft
    P.earlier = ft:Arrow("prev", function() Turn(1) end)
    P.later = ft:Arrow("next", function() Turn(-1) end)
    -- 3.9.0: Your campaigns | Shared (Joe's approved round 2 mock; Favorites
    -- between them from 3.10.5) takes the control slot; the quiet box stays (Joe), on the right page by
    -- the spine
    P.switch = ft:Switch(function(i)
        if view.preview then return end
        view.campMode = i == 2 and "fav" or i == 3 and "shared" or nil
        view.guest = nil
        Book.Sound("view")
        Chron.Render()
    end, {
        nil,
        function(self)
            Book.Tip.Control(self, "ANCHOR_TOP", "Favorite campaigns", "The campaigns you bookmarked, kept until you take them off.", self.how == "dead" and SAMPLE or nil)
        end,
        function(self)
            Book.Tip.Control(self, "ANCHOR_TOP", "Shared campaigns", "Campaigns friends sent you, and the ones you shared.", self.how == "dead" and SAMPLE or nil)
        end,
    }, 3)
    P.quiet = ft:Check(function()
        if view.preview or not cfg then return end
        cfg.chronQuiet = not cfg.chronQuiet or nil
        UISound(cfg.chronQuiet and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF", 856)
        Load(false, true)
        P.folded, P.sheet.scroll = {}, 0
        Chron.Render()
    end, function(self)
        Book.Tip.Control(self, "ANCHOR_TOP", "Quiet campaigns", "Little or no fighting, and no dungeon, battleground, level or quest. Hidden, never deleted.")
    end)
    P.count = ft:Count("")
end

-- 3.9.0: the campaign's spread sits in its own pair (CL, CR) so the Shared
-- spread (ChronShared.lua) can take its place under the same footer.
local function Build(book)
    local L = CreateFrame("Frame", nil, book)
    L:SetAllPoints(book)
    local R = CreateFrame("Frame", nil, book)
    R:SetAllPoints(book)
    P = { L = L, R = R, folded = {} }
    book.camp = P
    P.CL = CreateFrame("Frame", nil, L)
    P.CL:SetAllPoints(L)
    P.CR = CreateFrame("Frame", nil, R)
    P.CR:SetAllPoints(R)
    BuildLeft(P.CL)
    BuildRight(P.CR)
    BuildFooter(L)
    if ns.ChronShared then ns.ChronShared.Build(P, L, R) end
end

---------------------------------------------------------------------------
-- Pools
---------------------------------------------------------------------------

local function Pooled(list, i, make)
    local x = list[i]
    if not x then x = make() list[i] = x end
    return x
end

local function ProseStr(i)
    -- bprose: a word of laid prose, a measured space from the next (the
    -- spacing check lets its ink meet its neighbour's, as one sentence's)
    return Pooled(P.lines, i, function() local fs = Str(P.CL, "friz", G.prose.px, INK) fs.bprose = true return fs end)
end

local function Hover(i)
    return Pooled(P.hovers, i, function()
        local b = CreateFrame("Button", nil, P.CL)
        b:SetScript("OnEnter", function(self) if not view.preview then Book.FoeTooltip(self, self.who, P.me) end end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        Book.Hover.Words(b, nil, { name = function() return b.who and Book.ClassInk(b.who.class) end })
        return b
    end)
end

---------------------------------------------------------------------------
-- Left page
---------------------------------------------------------------------------

local function Status(camp)
    if view.preview then return "  \194\183  sample pages" end
    if view.guest then return "  \194\183  from " .. ns.CampShare.Short(view.guest.from) end
    if camp.sent and camp.sent[1] then
        local n = ns.CampShare.Count(camp.seen)
        return n > 0 and ("  \194\183  shared \194\183  replayed by " .. n) or "  \194\183  shared"
    end
    if Campaign.IsOpen(camp) then return "  \194\183  still riding" end
    if camp.old then return "  \194\183  before 3.4: totals only" end
    return ""
end

local function LayHead(camp, w)
    local d = w.date
    -- 3.9.0 (art direction, 2026-12-16): the date never shrinks (fixed
    -- sizes) and its rules show as a pair or not at all. A long date (Joe's
    -- "WEDNESDAY, DECEMBER 16 \194\183 A PATROL \194\183 IN PROGRESS") fits by
    -- structure, in this order: both rules go; then the weekday; then the
    -- middle part (the campaign's kind).
    local g = G.date
    local room = 2 * math.min(G.CX - G.L0, G.LR - G.CX) - 4
    -- the bookmark hangs beside it on your own campaigns (3.10.5)
    if not view.guest and not view.preview then room = math.min(room, 2 * (MARK.x + MARK.silk[1] - 5 - G.CX)) end
    local sep, status, day = "  \194\183  ", Status(camp), d.month .. " " .. d.day
    local forms = {
        d.weekday .. ", " .. day .. sep .. d.tag .. status,
        day .. sep .. d.tag .. status,
        day .. status,
    }
    P.date.px = g.px
    local dw, rules
    for i, form in ipairs(forms) do
        dw = P.date:Set(form:upper(), G.CX, g.y, "m")
        -- the rules as an even pair: each as long as both sides allow, up to
        -- g.rule; under 8 px they both go (Claude's call: shortening the pair
        -- together keeps the approved head's rules on long dates)
        rules = i == 1 and math.min(g.rule, math.floor((room - dw) / 2 - g.gap)) or 0
        rules = rules >= 8 and rules or nil
        P.dateForm = i                     -- for tests: which form fitted
        if dw <= room or i == #forms then break end
    end
    local y = g.y + g.dy
    local a1, b0 = math.floor(G.CX - dw / 2 - g.gap), math.floor(G.CX + dw / 2 + g.gap)
    local len = rules or g.rule
    Book.Box(P.dateRules[1], a1 - len, y, a1, y + 1)
    Book.Box(P.dateRules[2], b0, y, b0 + len, y + 1)
    P.dateRules[1]:SetShown(rules and true or false)
    P.dateRules[2]:SetShown(rules and true or false)
    local ty = G.title.y
    for i = 1, 2 do
        local line = w.title[i]
        -- a long zone's line ("In the Eastern Plaguelands") shrinks to fit
        -- the page's margins (Joe, 2026-12-16: text too near the edge)
        local t, room = P.title[i], 2 * math.min(G.CX - G.L0, G.LR - G.CX) - 4
        t.px = G.title.px
        local tw = t:Set(line or "", G.CX, ty, "m")
        if tw > room then
            t.px = math.floor(G.title.px * room / tw)
            t:Set(line, G.CX, ty, "m")
        end
        if line then ty = ty + G.title.lh end
    end
    local orn = ty - G.title.lh + G.orn.below
    P.orns = P.orns or {}
    for at, f in pairs(P.orns) do f:SetShown(at == orn) end
    if not P.orns[orn] then
        local f = CreateFrame("Frame", nil, P.CL)
        f:SetAllPoints(P.L)
        Book.Ornament(f, G.CX, orn, G.orn.half)
        P.orns[orn] = f
    end
    return orn + G.prose.gap
end

-- Words of the prose, each a list of pieces { text, run }; a piece is cut
-- off a foe's name when punctuation follows it in the same word.
local function Words(runs, skip)
    local words, cur = {}, nil
    for ri, run in ipairs(runs) do
        local text = run.text
        local whole = text
        if ri == 1 and skip then text = text:sub(skip + 1) end
        local pos = 1
        while pos <= #text do
            local sp = text:find(" ", pos, true)
            local piece = text:sub(pos, (sp or #text + 1) - 1)
            if piece ~= "" then
                if not cur then cur = {} words[#words + 1] = cur end
                -- [3]: the word as written, when the drop cap took its letter
                cur[#cur + 1] = { piece, run.name and run or nil, ri == 1 and skip and pos == 1 and whole:match("^%S+") or nil }
            end
            if sp then cur = nil pos = sp + 1 else pos = #text + 1 end
        end
    end
    return words
end

local function WordText(wd)
    local s = ""
    for _, p in ipairs(wd) do s = s .. p[1] end
    return s
end

-- The prose, wrapped by hand: indents[i] is line i's left indent (the drop
-- cap's tuck); at most maxLines lines. Returns the baseline after the last
-- line drawn and how many lines the whole text took.
local function LayProse(runs, top, indents, maxLines)
    local x0, width, lh = G.L0, G.LR - G.L0, G.prose.lh
    local lines, line = {}, {}
    local function Ind() return indents[#lines + 1] or 0 end
    for _, wd in ipairs(Words(runs, 1)) do
        local cand = {}
        for _, w in ipairs(line) do cand[#cand + 1] = WordText(w) end
        cand[#cand + 1] = WordText(wd)
        if #line == 0 or Book.Measure("friz", G.prose.px, table.concat(cand, " ")) <= width - Ind() then
            line[#line + 1] = wd
        else
            lines[#lines + 1] = { Ind(), line }
            line = { wd }
        end
    end
    if #line > 0 then lines[#lines + 1] = { Ind(), line } end
    local wanted = #lines
    if maxLines and #lines > maxLines then
        for k = #lines, maxLines + 1, -1 do lines[k] = nil end
    end

    -- one string per word piece, placed as the design sets them: each
    -- word's measured width, then a space's
    local space = Book.Measure("friz", G.prose.px, " ")
    local ns_, nh, y = 0, 0, top
    local endX, endY
    for _, ln in ipairs(lines) do
        local x = x0 + ln[1]
        for _, wd in ipairs(ln[2]) do
            for _, piece in ipairs(wd) do
                ns_ = ns_ + 1
                local fs = ProseStr(ns_)
                Set(fs, piece[1])
                if piece[2] then
                    Book.NameColor(fs, piece[2].class)
                    Book.HoverName(fs, nil)          -- the foe's own hover below
                    nh = nh + 1
                    local hv = Hover(nh)
                    hv.who = piece[2]
                    hv:ClearAllPoints()
                    hv:SetPoint("TOPLEFT", fs, "TOPLEFT")
                    hv:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT")
                    hv:Show()
                else
                    -- a known name or a class word takes its class ink (style guide 1c)
                    local class, lead, core, trail = Book.InkPiece(piece[1], P.meWho, piece[3])
                    Book.Color(fs, INK)
                    if class then Set(fs, lead .. Book.Inked(core, class) .. trail) end
                    fs:SetShadowOffset(0, 0)
                    -- your own name can be hovered too (1c), even when the drop cap took its letter
                    local nm = (piece[3] or piece[1]):match("^[^%w]*(.-)[^%w]*$")
                    nm = nm:match("^(.-)'s$") or nm
                    Book.HoverName(fs, (class and Book.ClassOf(nm, P.meWho)) and Book.WhoIs(nm, class) or nil)
                end
                Put(fs, x, y, "l", P.L)
                fs:Show()
                x = x + Book.Measure("friz", G.prose.px, piece[1])
            end
            x = x + space
        end
        endX, endY = x - space, y
        y = y + lh
    end
    -- the ivy leaf after the last word, when the whole text was laid and
    -- the line has room for it (3.9.0, page dressing)
    P.endMark = P.endMark or Book.EndMark(P.L)
    -- concept C (stylist round 2): after a campaign the reader's side won in
    -- blood, the scribe ends on the side's war-cry in rubric capitals
    P.cry = P.cry or Book.Caps(P.CL, "friz", 12, RUBRIC, { track = 1.2 })
    for _, l in ipairs(P.cry.letters) do l:Hide() end
    local cry = P.cryText
    local cw = cry and Book.RunWidth("friz", 12, cry:upper()) + 4 or 0
    if cry and endX and #lines == wanted and endX + 10 + cw <= x0 + width then
        P.endMark:Hide()
        P.cry:Set(cry:upper(), endX + 10, endY, "l", P.L)
    elseif endX and #lines == wanted and endX + P.endMark.w <= x0 + width then
        P.endMark:Put(endX, endY, P.L)
    else
        P.endMark:Hide()
    end
    for i = ns_ + 1, #P.lines do P.lines[i]:Hide() end
    for i = nh + 1, #P.hovers do P.hovers[i]:Hide() end
    return y, wanted
end

local function LayChronicle(w, top, maxLines, runs)
    runs = runs or w.runs or {}
    local first = runs[1] and runs[1].text or ""
    local letter = first:sub(1, 1)
    local lh = G.prose.lh
    if Book.FX.gilt then
        -- the illuminated initial: a panel from the first line's capitals to
        -- under the last line it sits beside; those lines start after it
        P.cap:Hide()
        local c = G.cap
        local x1 = c.x + c.gw
        if letter ~= "" then
            -- the panel widens to a wide capital (D, M, W): the lines start after its real edge
            x1 = P.initial:Set(letter, c.x, top - c.gtop, x1, top + (c.lines - 1) * lh + c.gfoot, nil, P.L)
        else
            P.initial:Hide()
        end
        -- the drop cap is a name's first letter (the reader's, or a foe's): it hovers as the name does (1c)
        P.capHot = P.capHot or (function()
            local b = CreateFrame("Button", nil, P.CL)
            b:SetScript("OnEnter", function(self) if self.who and not view.preview then Book.FoeTooltip(self, self.who, P.me) end end)
            b:SetScript("OnLeave", GameTooltip_Hide)
            Book.Hover.Words(b, nil, { name = function() return b.who and Book.ClassInk(b.who.class) end })
            return b
        end)()
        local head = runs[1] and runs[1].name and runs[1] or nil
        if not head and letter ~= "" then
            local nm = (first:match("^%S+") or ""):match("^[^%w]*(.-)[^%w]*$")
            nm = nm:match("^(.-)'s$") or nm
            local cls = Book.ClassOf(nm, P.meWho)
            head = cls and Book.WhoIs(nm, cls) or nil
        end
        P.capHot.who = letter ~= "" and head or nil
        Book.Box(P.capHot, c.x, top - c.gtop, x1, top + (c.lines - 1) * lh + c.gfoot, P.L)
        P.capHot:SetShown(P.capHot.who ~= nil)
        local indents = {}
        for i = 1, c.lines do indents[i] = letter ~= "" and (x1 - c.x + c.ggap) or 0 end
        local after, n = LayProse(runs, top, indents, maxLines)
        -- a short chronicle still has the initial's panel three lines deep: what follows
        -- (the map plate, which since test13 C6 rises to the prose) keeps clear of the panel (S2)
        -- (+10: the capital's own ink hangs below the panel's foot at the game's width, test13 PC run)
        if letter ~= "" then after = math.max(after, top + (c.lines - 1) * lh + c.gfoot + 10) end
        return after, n
    end
    P.initial:Hide()
    if P.capHot then P.capHot:Hide() end
    Set(P.cap, letter:upper())
    Put(P.cap, G.cap.x, top + (G.cap.lines - 1) * lh, "l", P.L)
    P.cap:SetShown(letter ~= "")
    local cw = Wpx(P.cap)
    local stem = (STEM[letter:upper()] or 1) * cw
    local indents = {}
    for i = 1, G.cap.lines - 1 do indents[i] = stem + G.cap.stem end
    indents[G.cap.lines] = cw + G.cap.foot
    local after, n = LayProse(runs, top, indents, maxLines)
    -- 3.9.0: a short chronicle (one or two lines) still has the drop cap three lines deep; what
    -- follows (a quiet night's map plate) keeps clear of the cap, not just of the last line (S2)
    if letter ~= "" then after = math.max(after, top + G.cap.lines * lh) end
    return after, n
end

-- The chronicle in sentences (lists of runs), split where a plain run has
-- a full stop and a space.
local function Sentences(runs)
    local out, cur = {}, {}
    for _, r in ipairs(runs) do
        if r.name then cur[#cur + 1] = r
        else
            local text = r.text
            while true do
                local s, e = text:find("[%.%!%?] ")
                if not s then break end
                cur[#cur + 1] = { text = text:sub(1, s) }
                out[#out + 1] = cur
                cur = {}
                text = text:sub(e + 1)
            end
            if text ~= "" then cur[#cur + 1] = { text = text } end
        end
    end
    if #cur > 0 then out[#out + 1] = cur end
    return out
end

-- The guard (Claude's call): the route map is pushed down no further than
-- G.map.limit (502), so a chronicle too long to end above that loses its latest fighting sentences, the ones
-- just before the last two (the reckoning), one at a time; if even that
-- isn't enough, it's cut to the lines that fit. Returns the baseline after
-- the prose and how many sentences were dropped.
local function LayFitted(w, top)
    local floor = G.map.limit - G.map.gap
    local fit = math.floor((floor - top) / G.prose.lh)
    local after, n = LayChronicle(w, top)
    if after <= floor then return after, n, 0 end
    local ss = Sentences(w.runs or {})
    for drop = 1, #ss - 3 do
        local runs = {}
        for i, sn in ipairs(ss) do
            if i <= #ss - 2 - drop or i > #ss - 2 then
                if #runs > 0 then runs[#runs + 1] = { text = " " } end
                for _, r in ipairs(sn) do runs[#runs + 1] = r end
            end
        end
        after, n = LayChronicle(w, top, nil, runs)
        if after <= floor then return after, n, drop end
    end
    after, n = LayChronicle(w, top, fit)
    return after, n, #ss
end

---------------------------------------------------------------------------
-- The route map
---------------------------------------------------------------------------

-- Where a zone sits on the world map (947), as a fraction: its rect's
-- centre, or through its continent.
local function OnWorld(z)
    if not (C_Map and C_Map.GetMapRectOnMap) then return end
    local ok, l, r, t, b = pcall(C_Map.GetMapRectOnMap, z, 947)
    if ok and l and r and (r - l) > 0 then return (l + r) / 2, (t + b) / 2 end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(z)
    local cont = info and info.parentMapID
    if not cont or cont == 947 then return end
    local ok1, zl, zr, zt, zb = pcall(C_Map.GetMapRectOnMap, z, cont)
    local ok2, cl, cr, ct, cb = pcall(C_Map.GetMapRectOnMap, cont, 947)
    if ok1 and ok2 and zl and cl and (zr - zl) > 0 and (cr - cl) > 0 then
        return cl + (cr - cl) * (zl + zr) / 2, ct + (cb - ct) * (zt + zb) / 2
    end
end

-- The world map's art layer (947), px.
local LW, LH = 1002, 668

-- The stops on the map, in layer px: the zones fought in, in the order
-- first fought in, with what fell there (fights = true); a night without
-- blood has no order, so its lands are only places (Claude's call: dots,
-- no road and no names, as nothing says which came first).
local function Route(camp)
    local ev = {}
    for _, k in ipairs(camp.kl or {}) do ev[#ev + 1] = { e = k, kill = true } end
    for _, d in ipairs(camp.dl or {}) do ev[#ev + 1] = { e = d } end
    table.sort(ev, function(a, b) return (a.e.t or 0) < (b.e.t or 0) end)
    local order, n = {}, {}
    for _, it in ipairs(ev) do
        local z = it.e.z
        if z then
            if not n[z] then order[#order + 1] = z n[z] = { k = 0, d = 0 } end
            if it.kill then n[z].k = n[z].k + 1 else n[z].d = n[z].d + 1 end
        end
    end
    local out = { fights = #order > 0 }
    if not out.fights then
        for z in pairs(camp.zones or {}) do
            local info = C_Map.GetMapInfo and C_Map.GetMapInfo(z)
            if not (info and info.mapType and info.mapType ~= 3) then order[#order + 1] = z end
        end
        table.sort(order)
    end
    for _, z in ipairs(order) do
        local x, y = OnWorld(z)
        if x then
            local c = n[z] or { k = 0, d = 0 }
            out[#out + 1] = { z = z, lx = x * LW, ly = y * LH, n = c.k, k = c.k, d = c.d }
        end
    end
    return out
end
Page.Route = Route

-- The crop of the layer that fills a w x h picture: the stops' box with a
-- margin, grown to the picture's shape and a least width, slid inside the
-- layer (camp.py crop_around); the whole world (the design's crop, cut to
-- the shape) when the route is too wide or there's nothing to place.
local function Spread(pts)
    if #pts == 0 then return end
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, p in ipairs(pts) do
        x0, x1 = math.min(x0, p.lx), math.max(x1, p.lx)
        y0, y1 = math.min(y0, p.ly), math.max(y1, p.ly)
    end
    return x0, y0, x1, y1
end

-- The land a route needs, in layer px: its stops and a margin round them
-- (44 each side, 66 up and down, at least 240 wide), or the world print
-- (CROP) for a night with no stops. 3.9.0 (test13 C5/C6): a route over both
-- continents is zoomed to its stops too, not shown as the whole world.
local function Need(pts)
    local M = G.map
    local x0, y0, x1, y1 = Spread(pts)
    if not x0 then
        return CROP[3] - CROP[1], CROP[4] - CROP[2], (CROP[1] + CROP[3]) / 2, (CROP[2] + CROP[4]) / 2
    end
    return math.min(math.max(x1 - x0 + 2 * M.margin, M.minW), LW), math.min(y1 - y0 + 3 * M.margin, LH),
        (x0 + x1) / 2, (y0 + y1) / 2
end

local function CropFor(pts, w, h)
    local cw, ch, cx, cy = Need(pts)
    if cw / ch < w / h then cw = ch * w / h else ch = cw * h / w end
    -- never past the layer (MapSlot keeps the box's height inside it)
    local f = math.min(1, LW / cw, LH / ch)
    cw, ch = cw * f, ch * f
    local l = math.max(0, math.min(cx - cw / 2, LW - cw))
    local t = math.max(0, math.min(cy - ch / 2, LH - ch))
    return { l, t, l + cw, t + ch }
end
Page.CropFor = CropFor

local function MapTex(i, blend)
    local m = P.mapPool
    local t = m.tex[i]
    if not t then
        t = P.map:CreateTexture(nil, "ARTWORK", nil, 1)
        t:AddMaskTexture(m.mask)
        m.tex[i] = t
    end
    t:SetDrawLayer("ARTWORK", 1)       -- the route over the print (WorldPrint sets its own)
    t:SetBlendMode(blend or "MOD")
    t:SetDesaturated(false)
    t:SetVertexColor(1, 1, 1, 1)
    t:SetRotation(0)
    t:Show()
    return t
end

-- A straight piece from (ax, ay) to (bx, by), w px thick, as a turned
-- texture (the map's coordinates: px from the picture's top-left).
local function Stroke(i, ax, ay, bx, by, w, col, x0, y0)
    local t = MapTex(i)
    t:SetColorTexture(Book.RGB(col))
    local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    t:SetSize(math.max(0.01, len / 1.2), w / 1.2)
    t:ClearAllPoints()
    t:SetPoint("CENTER", P.L, "TOPLEFT", Book.X(x0 + (ax + bx) / 2), Book.Y(y0 + (ay + by) / 2))
    t:SetRotation(-math.atan2(by - ay, bx - ax))
    return i + 1
end

-- A dot r px round: a square and the same square turned (an octagon).
local function Dot(i, x, y, r, col, x0, y0)
    for k = 0, 1 do
        local t = MapTex(i)
        i = i + 1
        t:SetColorTexture(Book.RGB(col))
        t:SetSize(2 * r * 0.92 / 1.2, 2 * r * 0.92 / 1.2)
        t:ClearAllPoints()
        t:SetPoint("CENTER", P.L, "TOPLEFT", Book.X(x0 + x), Book.Y(y0 + y))
        t:SetRotation(k * math.pi / 4)
    end
    return i
end

local function Hit(a, b) return not (a[3] < b[1] or b[3] < a[1] or a[4] < b[2] or b[4] < a[2]) end
local function HitAny(a, list)
    for _, b in ipairs(list) do if Hit(a, b) then return true end end
    return false
end

-- A name on the map: Friz 14 in the map's label ink (test6's, the page's
-- ink multiplied by the paper), straight on the print: no knock-out and no
-- paper halo (Joe, 3.9.0 test14: the pale oval behind "Burning Steppes" read
-- as white haze; style guide 10a). Placement keeps it clear of the marks and
-- the road.
local function Label(k)
    local m = P.mapPool
    local l = m.labels[k]
    if not l then
        l = { fs = Str(P.map, "friz", 14, MAP_LABEL, "OVERLAY", 2) }
        m.labels[k] = l
    end
    return l
end

-- Names clear of every mark, count, other name and the dashed road by
-- CLEAR px, and 22 px (15 up and down) off the print's soft edge: right,
-- left, above, below, then the diagonals, a step further out each round;
-- else the place that breaks those least (test8: names sat on their own
-- ring and on the road).
local CLEAR = 4         -- 3.9.0 (test13 C5): S6's 4 px, was 3
local function NearRoad(bb, road)
    local r = CLEAR + 1           -- the dash is 2 px wide
    local a0, b0, a1, b1 = bb[1] - r, bb[2] - r, bb[3] + r, bb[4] + r
    for _, d in ipairs(road) do
        for u = 0, 1, 0.5 do
            local x, y = d[1] + (d[3] - d[1]) * u, d[2] + (d[4] - d[2]) * u
            if x > a0 and x < a1 and y > b0 and y < b1 then return true end
        end
    end
    return false
end
-- how far a stop is from a box (0 inside it)
local function Off(bb, q)
    local dx = math.max(bb[1] - q.x, 0, q.x - bb[3])
    local dy = math.max(bb[2] - q.y, 0, q.y - bb[4])
    return math.sqrt(dx * dx + dy * dy)
end
local function PlaceName(text, p, w, h, boxes, road, stops)
    local M = G.map
    local tw = Book.Measure("friz", 14, text)
    local th = 15 * 0.75
    local function BB(c) return { c[1], c[2] - th, c[1] + tw, c[2] + 3 } end
    -- the far side first: away from the roads that leave this stop (test9:
    -- Desolace's name lay on its road to Winterspring)
    local ax, ay = 0, 0
    for j, q in ipairs(stops) do
        if q == p then
            for _, o in ipairs({ stops[j - 1], stops[j + 1] }) do
                local dx, dy = o.x - p.x, o.y - p.y
                local l = math.sqrt(dx * dx + dy * dy)
                if l > 0 then ax, ay = ax - dx / l, ay - dy / l end
            end
        end
    end
    local best, score
    for _, gap in ipairs({ 14, 17, 22, 28, 35, 44, 54 }) do
        local d = gap * 0.8
        local cands = { { p.x + gap, p.y + th / 2 }, { p.x - gap - tw, p.y + th / 2 }, { p.x - tw / 2, p.y - gap + 3 },
            { p.x - tw / 2, p.y + gap + th - 3 }, { p.x + d, p.y + d + th * 0.6 }, { p.x - d - tw, p.y + d + th * 0.6 },
            { p.x + d, p.y - d + 3 }, { p.x - d - tw, p.y - d + 3 } }
        local function Lean(c) return (c[1] + tw / 2 - p.x) * ax + (c[2] - th / 2 - p.y) * ay end
        for k, c in ipairs(cands) do c.k = k end
        if ax ~= 0 or ay ~= 0 then
            table.sort(cands, function(a, b)
                local la, lb = Lean(a), Lean(b)
                if math.abs(la - lb) > 1e-6 then return la > lb end
                return a.k < b.k
            end)
        end
        for _, c in ipairs(cands) do
            local bb = BB(c)
            local out = math.max(0, M.edge - bb[1]) + math.max(0, bb[3] - w + M.edge) + math.max(0, M.edgeY - bb[2])
                + math.max(0, bb[4] - h + M.edgeY)
            -- touching the road costs most, then a mark, then reading as
            -- another stop's; a px into the soft edge least (Claude's call)
            local sc = out * 0.5 + gap / 100
            local ib = { bb[1] - CLEAR, bb[2] - CLEAR, bb[3] + CLEAR, bb[4] + CLEAR }
            for _, o in ipairs(boxes) do if Hit(ib, o) then sc = sc + 10 end end
            if NearRoad(bb, road) then sc = sc + 40 end
            -- a name nearer another stop than its own reads as that stop's
            local own = Off(bb, p)
            for _, q in ipairs(stops) do
                if q ~= p and Off(bb, q) < own then sc = sc + 8 break end
            end
            if sc < 1 then best, score = c, 0 break end
            if not score or sc < score then best, score = c, sc end
        end
        if score == 0 then break end
    end
    -- never off the picture
    local x = math.max(4, math.min(best[1], w - 4 - tw))
    local y = math.max(th + 4, math.min(best[2], h - 5))
    boxes[#boxes + 1] = BB({ x, y })
    return x, y
end

-- The picture's place: a fight's map from 4 px under the prose (never
-- above 470), a quiet night's from 10 px under it; down to 652.
-- 3.9.0 (test13 C6, style guide 6j: a picture grows to fill the open space
-- down to the footer): the plate always stands on M.bottom and rises to
-- 12 px under the prose; it stops only where the route's crop, zoomed to
-- fit the box, would run off the world print (a wide route over both
-- continents), and then the open paper is above it, under the prose.
local function MapSlot(pts, after)
    local M = G.map
    local top = math.max(M.top, after + (pts.fights and M.gap or M.quiet))
    local w = M.w
    local inner = w - 2 * M.inset
    local cw = Need(pts)
    local most = math.floor(inner * LH / cw) + 2 * M.inset
    local h = math.min(M.bottom - top, most)
    return M.bottom - h, w, h
end
Page.MapSlot = MapSlot

local RED = MAP_RED

local function LayMap(camp, after)
    local m = P.mapPool
    if not m then
        m = { tex = {}, labels = {}, counts = {} }
        P.mapPool = m
        m.mask = P.map:CreateMaskTexture()
        m.mask:SetTexture(Book.ART .. "map-mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    end
    local pts = Route(camp)
    local top, w, h = MapSlot(pts, after)
    local x0, y0 = math.floor(G.map.cx - w / 2), top
    -- 3.9.0 (Joe, 2026-12-16: the map "doesn't look centred", its etched border too like the sketching):
    -- the picture is mounted on a cardstock plate, centred on the page axis (299; the etched frame is centred on it too), inset by G.map.inset
    -- 3.9.0 (6i, one cardstock): the kit's plate, with the printed double
    -- rule every table and the Warpath key's map have; the picture inside it
    if not m.plate then m.plate = Book.Plate(P.map) end
    m.plate:Set(x0, y0, x0 + w, y0 + h)
    local k_ = G.map.inset
    x0, y0, w, h = x0 + k_, y0 + k_, w - 2 * k_, h - 2 * k_
    local crop = CropFor(pts, w, h)
    local k = w / (crop[3] - crop[1])
    -- a place off the picture (the whole world's crop leaves out the far
    -- north and south) isn't drawn
    local kept = { fights = pts.fights }
    for _, p in ipairs(pts) do
        p.x, p.y = (p.lx - crop[1]) * k, (p.ly - crop[2]) * k
        if p.x >= 6 and p.x <= w - 6 and p.y >= 6 and p.y <= h - 6 then kept[#kept + 1] = p end
    end
    pts = kept
    Book.Box(m.mask, x0, y0, x0 + w, y0 + h, P.L)
    local i = 1
    -- the art: the world map's tiles, cropped round the route
    i = Book.WorldPrint(MapTex, i, crop, x0, y0, w, h, P.L)

    local boxes, road = {}, {}
    if pts.fights then
        -- the road: a bowed dashed red line, a 3 px dash every 6 px
        for j = 1, #pts - 1 do
            local a, b = pts[j], pts[j + 1]
            local dx, dy = b.x - a.x, b.y - a.y
            local len = math.sqrt(dx * dx + dy * dy)
            if len > 0 then
                local bow = ((j - 1) % 2 == 1 and 0.12 or -0.10) * len
                local cx, cy = (a.x + b.x) / 2 - dy / len * bow, (a.y + b.y) / 2 + dx / len * bow
                local function At(u)
                    return (1 - u) ^ 2 * a.x + 2 * (1 - u) * u * cx + u * u * b.x, (1 - u) ^ 2 * a.y + 2 * (1 - u) * u * cy + u * u * b.y
                end
                local n = math.max(12, math.floor(len / 3))
                for s = 0, n - 1, 2 do
                    local ax, ay = At(s / n)
                    local bx, by = At((s + 1) / n)
                    i = Stroke(i, ax, ay, bx, by, 2, RED, x0, y0)
                    road[#road + 1] = { ax, ay, bx, by }
                end
            end
        end
    end
    -- a cross where something fell (7 px), a dot where nothing did
    for _, p in ipairs(pts) do
        if p.k + p.d > 0 then
            i = Stroke(i, p.x - 7, p.y - 7, p.x + 7, p.y + 7, 2.6, RED, x0, y0)
            i = Stroke(i, p.x - 7, p.y + 7, p.x + 7, p.y - 7, 2.6, RED, x0, y0)
            boxes[#boxes + 1] = { p.x - 9, p.y - 9, p.x + 9, p.y + 9 }   -- the strokes' ink to 8.3
        else
            i = Dot(i, p.x, p.y, 2.4, RED, x0, y0)
            boxes[#boxes + 1] = { p.x - 3, p.y - 3, p.x + 3, p.y + 3 }
        end
    end
    -- a fought night's ends: a ring at the start, a flag planted at the
    -- last stop, away from the road coming in
    if pts.fights then
        local s = pts[1]
        for q = 0, 23 do
            local a1, a2 = q / 24 * 2 * math.pi, (q + 1) / 24 * 2 * math.pi
            i = Stroke(i, s.x + 11 * math.cos(a1), s.y + 11 * math.sin(a1), s.x + 11 * math.cos(a2),
                s.y + 11 * math.sin(a2), 1.6, RED, x0, y0)
        end
        boxes[#boxes + 1] = { s.x - 12, s.y - 12, s.x + 12, s.y + 12 }
        local e = pts[#pts]
        local side = (#pts < 2 or pts[#pts - 1].x <= e.x) and 1 or -1
        -- 3.9.0 (test13 C5: the flag sat on Alterac's X): the pole stands
        -- 4 px clear of the cross's ink (8.3 px out), 6 clear of a dot
        local fx = e.x + side * ((e.k + e.d > 0) and 14 or 9)
        i = Stroke(i, fx, e.y + 2, fx, e.y - 22, 1.6, MAP_INK, x0, y0)
        for r = 0, 8 do       -- the pennant: (fx, y-22), (fx + 13 side, y-17.5), (fx, y-13)
            local d = 13 * (1 - math.abs(r + 0.5 - 4.5) / 4.5)
            local t = MapTex(i)
            i = i + 1
            t:SetColorTexture(Book.RGB(RED))
            local a, b = fx, fx + side * d
            Book.Box(t, x0 + math.min(a, b), y0 + e.y - 22 + r, x0 + math.max(a, b) + 0.01, y0 + e.y - 21 + r, P.L)
        end
        boxes[#boxes + 1] = { math.min(fx, fx + side * 14) - 2, e.y - 23, math.max(fx, fx + side * 14) + 2, e.y + 2 }
    end
    for q = i, #m.tex do m.tex[q]:Hide() end

    -- counts beside the crosses ("x3"), then the names (a fought night's)
    local nc = 0
    for _, p in ipairs(pts) do
        if pts.fights and p.n > 1 then
            nc = nc + 1
            local cnt = Pooled(m.counts, nc, function() return Str(P.map, "garb", 14, MAP_COUNT, "OVERLAY", 2) end)
            local text = "\195\151" .. p.n
            Set(cnt, text)
            local tw = Book.Measure("garb", 14, text)
            local pick
            for _, gx in ipairs({ 8, 13 }) do
                for _, c in ipairs({ { p.x + gx, p.y - 4 }, { p.x - gx - tw, p.y - 4 }, { p.x + gx, p.y + 12 }, { p.x - gx - tw, p.y + 12 } }) do
                    local bb = { c[1] - 1, c[2] - 10, c[1] + tw + 1, c[2] + 1 }
                    -- 3.9.0 map plate: a count keeps 10 px from the plate's edge (S3), 3 px inside the map
                    local inside = bb[1] >= 3 and bb[2] >= 3 and bb[3] <= w - 3 and bb[4] <= h - 3
                    if not pick and inside and not HitAny(bb, boxes) then pick = { c, bb } end
                end
            end
            pick = pick or { { p.x + 8, p.y - 4 }, { p.x + 7, p.y - 14, p.x + 9 + tw, p.y - 3 } }
            Put(cnt, x0 + pick[1][1], y0 + pick[1][2], "l", P.L)
            cnt:Show()
            boxes[#boxes + 1] = pick[2]
        end
    end
    for q = nc + 1, #m.counts do m.counts[q]:Hide() end
    -- each mark answers the mouse: who fell there
    m.hots = m.hots or ns.ChronLedger.Hots(P.map)
    m.hots:Start()
    for _, p in ipairs(view.preview and {} or pts) do
        m.hots:Row(x0 + p.x - 11, y0 + p.y - 11, x0 + p.x + 11, y0 + p.y + 11, function() return Page.StopTip(p, camp, P.me) end)
    end
    m.hots:Done()
    -- what the names keep clear of, on the page (for the tests)
    local obst = { marks = {}, road = {} }
    for _, b in ipairs(boxes) do obst.marks[#obst.marks + 1] = { x0 + b[1], y0 + b[2], x0 + b[3], y0 + b[4] } end
    for _, d in ipairs(road) do obst.road[#obst.road + 1] = { x0 + d[1], y0 + d[2], x0 + d[3], y0 + d[4] } end
    P.mapObst = obst
    P.mapStops = {}
    P.mapLabelAt = {}
    local nl = 0
    for _, p in ipairs(pts) do
        if pts.fights then
            nl = nl + 1
            local l = Label(nl)
            local text = MapName(p.z) or ""
            local lx, ly = PlaceName(text, p, w, h, boxes, road, pts)
            Set(l.fs, text)
            Put(l.fs, x0 + lx, y0 + ly, "l", P.L)
            P.mapStops[nl] = { name = text, x = x0 + p.x, y = y0 + p.y }
            P.mapLabelAt[nl] = { x0 + lx, y0 + ly }
            l.fs:Show()
        end
    end
    for q = nl + 1, #m.labels do
        m.labels[q].fs:Hide()
    end
    P.mapRect = { x0, y0, x0 + w, y0 + h }
    P.mapCrop = crop
end

---------------------------------------------------------------------------
-- Right page: deeds on the sheet
---------------------------------------------------------------------------

-- What a deed's tag says, split into the plain part and the raised part
-- (spec, "What a deed's tag says").
local function Tags(item)
    local e = item.e
    -- a deed (Deeds.lua): its own words
    if item.deed then return { item.e.what }, {} end
    if not item.kill then return { "fell" }, {} end
    local plain, raised = {}, {}
    if e.tag == "first" then plain[#plain + 1] = TAGS.first
    elseif e.tag == "streak" and e.st then raised[#raised + 1] = "streak of " .. e.st
    elseif e.tag == "grudge" then raised[#raised + 1] = TAGS.grudge
    elseif e.tag == "avenged" then raised[#raised + 1] = TAGS.avenged end
    if e.mk and e.mk >= 2 then raised[#raised + 1] = Campaign.Burst(e.mk):lower() end
    local feat = e.ft and ns.Phrases.FEATS[e.ft]
    if feat and not (e.ft == "grudge" and e.tag == "grudge") and not (e.ft == "avenged" and e.tag == "avenged") then
        raised[#raised + 1] = feat[1]:lower()
    end
    return plain, raised
end
Page.Tags = Tags

-- What you did besides fight players (3.9.0, Deeds.lua): dungeon runs,
-- levels, gear kept on, battleground matches. Quests and rolls are only
-- counted (the Reckoning; the replay shows each). Your own campaigns read
-- the record; a friend's brings its own (camp.deeds) or has none.
local SLOT = { [1] = "head", [2] = "neck", [3] = "shoulders", [5] = "chest", [6] = "waist", [7] = "legs",
    [8] = "feet", [9] = "wrists", [10] = "hands", [11] = "ring", [12] = "ring", [13] = "trinket", [14] = "trinket",
    [15] = "back", [16] = "main hand", [17] = "off hand", [18] = "ranged" }
local DOT = " \194\183 "
local function Short(s)
    s = math.max(60, s or 0)
    if s < 3600 then return math.floor(s / 60 + 0.5) .. " min" end
    return ("%dh %02dm"):format(math.floor(s / 3600), math.floor(s % 3600 / 60))
end
local function Own(camp)
    local db = ns.db
    if camp == db.campaign then return true end
    for _, c in ipairs(db.campaigns or {}) do if c == camp then return true end end
    return false
end
Page.Own = Own
local function Item(link) return type(link) == "string" and (link:match("%[(.-)%]") or link) or "An item" end

function Page.Deeds(camp)
    if camp.deeds then return camp.deeds end
    if not (Own(camp) and ns.Deeds and ns.Deeds.Between) then return {} end
    local t0, t1 = camp.start or 0, camp.stop or time()
    local out, rolls = {}, {}
    local list, nights = ns.Deeds.Between(t0, t1), {}
    for _, d in ipairs(list) do
        if d.k == "roll" and d.id and d.roll then rolls[d.id] = d.roll end
    end
    for _, d in ipairs(list) do
        if d.k == "run" and d.kind ~= "peek" then
            -- a raid's visits are one entry a night, as in its record
            local raid = ns.Deeds.IsRaid(d.dg) or nil
            local night = raid and ns.Deeds.Night(d.dg, d.t)
            local e = night and nights[night]
            if not e then
                e = { k = "run", t = d.t, z = d.z, n = d.name or "A dungeon", icon = "gate", raid = raid, secs = 0, bosses = 0, dg = d.dg }
                out[#out + 1] = e
                if night then nights[night] = e end
            end
            e.secs, e.bosses, e.boss = e.secs + (d.stop or d.t) - d.t, e.bosses + (d.bosses or 0), d.last or e.boss
            local won = raid and e.bosses > 1 and (e.bosses .. " bosses") or e.boss
            e.what = Short(e.secs) .. (won and (DOT .. won .. " slain") or "")
        elseif d.k == "lvl" and d.lvl then
            out[#out + 1] = { k = "lvl", t = d.t, z = d.z, n = "Level " .. d.lvl, what = "", icon = "level" }
        elseif d.k == "gear" and d.item then
            local bits = {}
            bits[#bits + 1] = SLOT[d.slot]
            bits[#bits + 1] = rolls[d.id] and ("won on " .. rolls[d.id]) or (d.ilvl and ("item level " .. d.ilvl))
            out[#out + 1] = { k = "gear", t = d.t, z = d.z, n = Item(d.item), q = d.q, what = table.concat(bits, DOT), icon = "gear",
                slot = d.slot, item = d.item }
        end
    end
    local b = ns.Battle and ns.Battle.Store and ns.Battle.Store()
    for _, m in ipairs(b and b.matches or {}) do
        if type(m) == "table" and m.at and m.at >= t0 and m.at <= t1 then
            local f = ns.Battle.BY and ns.Battle.BY[m.bg]
            local sc = type(m.score) == "table" and m.score[1] and m.score[2] and (" " .. m.score[1] .. " to " .. m.score[2]) or ""
            local what = m.res == "won" and ("won" .. sc) or m.res == "lost" and ("lost" .. sc) or "left early"
            out[#out + 1] = { k = "bg", t = m.at, n = f and f.name or "A battleground", what = what, icon = "banner", res = m.res,
                score = sc ~= "" and m.score or nil, m = m }
        end
    end
    return out
end

-- The dungeon runs of a campaign: those its page lists. The counter
-- (camp.pve.runs) misses a run put back later, so it's only for the ones the
-- list can't show: deeds cut since, or a friend's that came without them.
-- Returns the dungeon runs and the raid nights.
function Page.Runs(camp)
    local runs, raids = 0, 0
    for _, d in ipairs(Page.Deeds(camp)) do
        if d.k == "run" then if d.raid then raids = raids + 1 else runs = runs + 1 end end
    end
    if Own(camp) and ns.Deeds and ns.Deeds.Whole and ns.Deeds.Whole(camp) then return runs, raids end
    -- (the counter knows no raids: with some listed, it can't add to the runs)
    return raids > 0 and runs or math.max(runs, type(camp.pve) == "table" and camp.pve.runs or 0), raids
end
-- The Reckoning's row for them.
function Page.RunsRow(camp)
    local runs, raids = Page.Runs(camp)
    local r = runs == 0 and "none" or runs == 1 and "1 run" or (runs .. " runs")
    if raids == 0 then return { "Dungeons", r } end
    if runs == 0 then return { "Raids", raids == 1 and "1 night" or (raids .. " nights") } end
    return { "Dungeons", r .. ", " .. raids .. (raids == 1 and " raid" or " raids") }
end

-- Coin as the game writes it, short: 41g 12s, 8s 40c.
local function Coin(c)
    c = math.floor(c or 0)
    local g, s, k = math.floor(c / 10000), math.floor(c % 10000 / 100), c % 100
    if g > 0 then return s > 0 and ("%dg %ds"):format(g, s) or (g .. "g") end
    if s > 0 then return k > 0 and ("%ds %dc"):format(s, k) or (s .. "s") end
    return c > 0 and (k .. "c") or "none"
end
Page.Coin = Coin

-- Where the trail was at time t: the zone you queued in for a match that
-- starts the page. nil with no trail.
local function ZoneAt(camp, t)
    local z
    for _, s in ipairs(ns.Path and ns.Path.Read(camp) or {}) do
        if s.t <= t then z = s.map elseif z == nil then return s.map else break end
    end
    return z
end

-- The deeds in order, grouped under the zone they happened in (a new
-- group each time the zone changes, so the night still reads in order).
local function Groups(camp)
    local ev = {}
    for _, k in ipairs(camp.kl or {}) do ev[#ev + 1] = { e = k, kill = true } end
    for _, d in ipairs(camp.dl or {}) do ev[#ev + 1] = { e = d } end
    for _, d in ipairs(Page.Deeds(camp)) do ev[#ev + 1] = { e = d, deed = true } end
    table.sort(ev, function(a, b) return (a.e.t or 0) < (b.e.t or 0) end)
    local groups, last = {}, false
    for _, it in ipairs(ev) do
        -- a match has no zone of its own: it goes under the one you queued in
        local z = it.e.z
        if z == nil and it.deed then z = #groups > 0 and last or ZoneAt(camp, it.e.t or 0) end
        if z ~= last or #groups == 0 then
            groups[#groups + 1] = { z = z, items = {}, slain = 0, fell = 0, honours = 0 }
            last = z
        end
        local g = groups[#groups]
        local plain, raised = Tags(it)
        it.plain, it.raised = plain, raised
        it.honour = #raised > 0
        g.items[#g.items + 1] = it
        if it.deed then if it.e.k == "run" then local k = it.e.raid and "raids" or "runs" g[k] = (g[k] or 0) + 1 end
        elseif it.kill then g.slain = g.slain + 1 else g.fell = g.fell + 1 end
        if it.honour then g.honours = g.honours + 1 end
    end
    return groups
end
Page.Groups = Groups

local function Clock(t)
    if not t then return "" end
    return (date("%H:%M", t):gsub("^0(%d)", "%1"))
end

local function ZoneLine(i)
    return Pooled(P.zones, i, function()
        local ch = P.sheet.child
        local z = CreateFrame("Button", nil, ch)
        z.chev = Book.Chevron(z, ch, G.win[1], G.win[2])
        z.name = Str(z, "gari", 17, INK)
        z.tally = Str(z, "gari", 15, FADED2)
        z.rule = Book.Solid(z, "ARTWORK", FADED, 0.3)
        z.dia = {}
        z:SetScript("OnClick", function(self)
            P.folded[self.index] = not P.folded[self.index] or nil
            Book.Sound("pick")
            Chron.Render()
        end)
        Book.Hover.Row(z)
        return z
    end)
end

local function Row(i)
    return Pooled(P.rows, i, function()
        local ch = P.sheet.child
        local o = { ch, G.win[1], G.win[2] }
        local r = CreateFrame("Button", nil, ch)
        r.band = Book.Band(r, o[1], o[2], o[3])
        r.tile = Book.Tile(r, o[1], o[2], o[3])
        r.glyph = r:CreateTexture(nil, "ARTWORK", nil, 3)
        r.time = Str(r, "gari", 16, FADED2)
        r.name = Str(r, "friz", 18, INK)
        r.level = Str(r, "friz", 14, LEVEL2)
        r.plain = Str(r, "gari", 16, FADED2)
        -- a rare deed raised: letterspaced Friz capitals in rubric after a
        -- gilt diamond (pbase.honour)
        r.raised = Book.Caps(r, "friz", 12, RUBRIC, { track = 1.4 })
        r.raised2 = Book.Caps(r, "friz", 12, RUBRIC, { track = 1.4 })
        r.dia = Book.Diamond(r, 0, 0, 3, Book.GILT, Book.GILT_EDGE, "OVERLAY", o[1], o[2], o[3])
        r:SetScript("OnEnter", function(self)
            local it = self.item
            if not it or view.preview then return end
            Page.RowTip(self, it, P.camp, P.me, not view.guest, self.tipTag)
        end)
        r:SetScript("OnLeave", GameTooltip_Hide)
        r:SetScript("OnClick", function(self)
            local e = self.item and self.item.e
            if e and e.z and e.x and not view.preview then
                Waypoint(e.z, e.x, e.y, self.item.kill and "a kill from your chronicle" or "a death from your chronicle")
            end
        end)
        Book.Hover.Row(r, { on = function() return r.item ~= nil and not view.preview end,
            click = function() local e = r.item and r.item.e return e and e.z and e.x and true or false end })
        return r
    end)
end

-- A group's heading. No zone (matches with no trail before them) reads
-- "Battlegrounds", never "map nil".
function Page.ZoneName(g)
    local name = g.z and MapName(g.z)
    if name then return name end
    for _, it in ipairs(g.items) do
        if not (it.deed and it.e.k == "bg") then return "Somewhere unknown" end
    end
    return "Battlegrounds"
end

local function LayZoneLine(z, g, y, open)
    local x0, x1 = G.col[1], G.col[2]
    local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
    Book.Box(z, G.win[1], y - 16, G.win[3], y + 6, ch, ox, oy)
    z.chev:Set(open, x0, y)
    Set(z.name, Page.ZoneName(g))
    Put(z.name, x0 + 14, y, "l", ch, ox, oy)
    local tally = {}
    if g.slain > 0 then tally[#tally + 1] = g.slain .. " slain" end
    if g.fell > 0 then tally[#tally + 1] = g.fell .. " fell" end
    if (g.runs or 0) > 0 then tally[#tally + 1] = g.runs .. (g.runs == 1 and " dungeon" or " dungeons") end
    if (g.raids or 0) > 0 then tally[#tally + 1] = g.raids .. (g.raids == 1 and " raid" or " raids") end
    Set(z.tally, table.concat(tally, ", "))
    Put(z.tally, x1, y, "r", ch, ox, oy)
    local rx = x1 - Wpx(z.tally) - 10
    for k = 1, math.max(g.honours, #z.dia) do
        local d = z.dia[k]
        if k <= g.honours then
            if not d then
                d = Book.Diamond(z, 0, 0, 3, Book.GILT, Book.GILT_EDGE, "ARTWORK", ch, ox, oy)
                z.dia[k] = d
            end
            Book.MoveDiamond(d, rx - 3, y - 5)
            Book.ShowDiamond(d, true)
            rx = rx - 11
        elseif d then
            Book.ShowDiamond(d, false)
        end
    end
    local from = math.floor(x0 + 14 + Wpx(z.name) + 8)
    Book.Box(z.rule, from, y - 4, math.max(from + 0.01, math.floor(rx - 4)), y - 3, ch, ox, oy)
    z.rule:SetShown(rx - 4 > from)
end

local function LayRow(r, it, y, prevHonour, nextHonour)
    local x0, x1 = G.col[1], G.col[2]
    local ch, ox, oy = P.sheet.child, G.win[1], G.win[2]
    local e = it.e
    r.item = it
    Book.Box(r, x0 - 6, y - 20, x1 + 4, y + 7, ch, ox, oy)
    if it.honour then
        r.band:Set(x0 - 6, x1 + 4, prevHonour and y - 21 or y - 20, y + 7, not prevHonour, not nextHonour)
    else
        r.band:Hide()
    end
    if it.deed then
        -- a deed: a small printed glyph in ink, no tile
        r.tile:Hide()
        r.glyph:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\deed-" .. e.icon)
        r.glyph:SetBlendMode("MOD")
        Book.Box(r.glyph, x0 + 5, y - 16, x0 + 23, y + 2, ch, ox, oy)
        r.glyph:Show()
    else
        r.glyph:Hide()
        r.tile:Set(not it.kill and "dark" or (it.honour and e.c and "gold" or "red"), e.c, x0 + 2, y - 17, 22)
    end
    Set(r.time, Clock(e.t))
    Put(r.time, x0 + 32, y, "l", ch, ox, oy)
    local nx = x0 + 78
    if it.deed then
        Set(r.name, e.n)
        Book.Face(r.name, "friz", 18)
        r.name.bface, r.name.bpx = "friz", 18
        Book.Color(r.name, e.q == 4 and { 88, 40, 120 } or e.q == 3 and { 24, 60, 120 } or INK)   -- print-safe qualities
        r.name:SetShadowOffset(0, 0)
    elseif e.n then
        Set(r.name, e.n:match("^[^%-]+"))
        Book.Face(r.name, "friz", 18)
        r.name.bface, r.name.bpx = "friz", 18
        Book.NameColor(r.name, e.c)
    else
        Set(r.name, "a hand unseen")
        Book.Face(r.name, "gari", 17)
        r.name.bface, r.name.bpx = "gari", 17
        Book.Color(r.name, FADED2)
        r.name:SetShadowOffset(0, 0)
    end
    Put(r.name, nx, y, "l", ch, ox, oy)
    local lv = (not it.deed) and e.n and e.lv and (e.lv == -1 and "??" or tostring(e.lv)) or ""
    Set(r.level, lv)
    Put(r.level, nx + Wpx(r.name) + 10, y, "l", ch, ox, oy)   -- 10 (was 6): name and level keep the spacing rules' 4 px with Friz's in-game ink
    local x, py = x1, y
    r.tipTag = #it.raised > 0 and #it.plain > 0 and table.concat(it.plain, ", ") or nil
    local plain = table.concat(it.plain, ", ")
    r.raised2:Set("", x1, y, "r", ch, ox, oy)
    if #it.raised > 0 then
        local nameEnd = nx + Wpx(r.name) + (lv ~= "" and 10 + Wpx(r.level) or 0)
        local rw = r.raised:Set(table.concat(it.raised, " 9483 "):upper(), x1, y, "r", ch, ox, oy)
        local lead, dy = rw, 0
        -- a row with a raised tag shows only that; its plain tag ("first
        -- blood", "fell") moves to the row's tooltip (test9: stacked under
        -- the raised tag, the two touched)
        -- too long to clear the name (Friz is wider in game): the raised
        -- parts wrap onto two lines, the first 6 px up, the rest 6 px down,
        -- inside the row's band (Claude's call; nothing shrinks)
        if #it.raised > 1 and x1 - rw - 17 < nameEnd + 10 then
            local rest = {}
            for k = 2, #it.raised do rest[#rest + 1] = it.raised[k] end
            lead = r.raised:Set(it.raised[1]:upper(), x1, y - 6, "r", ch, ox, oy)
            rw = math.max(lead, r.raised2:Set(table.concat(rest, " 9483 "):upper(), x1, y + 6, "r", ch, ox, oy))
            dy = -6
        end
        r.wrapped = dy ~= 0
        Book.MoveDiamond(r.dia, x1 - lead - 9, y - 4 + dy)
        Book.ShowDiamond(r.dia, true)
        plain = ""
    else
        r.raised:Set("", x1, y, "r", ch, ox, oy)
        Book.ShowDiamond(r.dia, false)
        r.wrapped = false
    end
    Set(r.plain, plain)
    -- a deed's words too long to clear its name: the first part shows,
    -- all of it on hover
    if it.deed and plain:find(DOT, 1, true) and x1 - Wpx(r.plain) < nx + Wpx(r.name) + 20 then
        r.tipTag = plain
        Set(r.plain, plain:sub(1, plain:find(DOT, 1, true) - 1))
    end
    Book.Color(r.plain, (it.kill or it.deed) and FADED2 or RUBRIC)
    Put(r.plain, x, py, "r", ch, ox, oy)
    r:Show()
end

-- The frame keeps its size on every night: tight rows (26 px), the first
-- zone line 16 px into the window, 18 px between a zone's last row and
-- the next zone line (camp.py deeds, tight).
local function LayDeeds(camp)
    local sheet = P.sheet
    sheet:Clear()
    local groups = Groups(camp)
    local y = G.first
    local nz, nr, last = 0, 0, G.win[2]
    for gi, g in ipairs(groups) do
        nz = nz + 1
        local z = ZoneLine(nz)
        z.index = gi
        local open = not P.folded[gi]
        LayZoneLine(z, g, y, open)
        z:Show()
        sheet:Add(z, y - 16 - G.win[2], y + 6 - G.win[2])
        if open then
            local ry = y + G.zone
            for k, it in ipairs(g.items) do
                nr = nr + 1
                local r = Row(nr)
                local prev, nxt = g.items[k - 1], g.items[k + 1]
                LayRow(r, it, ry, prev and prev.honour, nxt and nxt.honour)
                sheet:Add(r, ry - 20 - G.win[2], ry + 7 - G.win[2])
                ry = ry + G.row
            end
            last = ry
            y = ry + G.after
        else
            last = y + G.folded - G.after
            y = y + G.folded
        end
    end
    for k = nz + 1, #P.zones do P.zones[k]:Hide() end
    for k = nr + 1, #P.rows do P.rows[k]:Hide() end
    local empty = #groups == 0
    if empty then
        -- "yet" only while the campaign is still riding (test13 C8: a
        -- finished campaign can't spill blood later)
        -- 3.10 (AD, Joe 23:32Z Dec 18): a finished quiet ride says it once,
        -- in the Reckoning ("No blood spilled."); the card keeps its horn
        Set(P.empty, camp.old and "Before 3.4 the scribe kept only the totals."
            or Campaign.IsOpen(camp) and "No fights yet on this ride."
            or not QuietReckoning(camp) and "No fights on this ride." or "")
        Put(P.empty, G.RCX, G.empty.line, "m")
        P.emblem:Set(G.RCX, G.empty.emblem)
    end
    P.empty:SetShown(empty and P.empty:GetText() ~= "")
    P.emblem:SetShown(empty)
    -- the content runs from the window's top to 10 px past the last row's
    -- step (camp.py's total)
    sheet:SetContent(empty and 0 or (last + G.tail - G.win[2]))
    P.groups = groups
end

---------------------------------------------------------------------------
-- The Reckoning and the footer
---------------------------------------------------------------------------

local function Me()
    if view.guest then return ns.CampShare.Short(view.guest.from) end
    local me = ns.DisplayName and ns.DisplayName(myName or "") or myName or "You"
    return (me and me:match("^%S+")) or "You"
end

-- Leader dots set by hand (type kit ink_dots): one every 6 px on the
-- page's grid, centred on the baseline, each a touch different in ink.
local function Dots(r, x0, x1, y, a)
    local step, n = G.reck.dots, 0
    local x = math.ceil(x0 / step) * step
    while x < x1 - 3 + 4 do
        n = n + 1
        local d = r.dots[n]
        if not d then d = Book.Solid(P.CR, "ARTWORK", FADED2, 1) r.dots[n] = d end
        local v = 0.8 + 0.2 * (((x * 7 + y * 13) % 11) / 10)
        d:SetAlpha(a * v)
        Book.Box(d, x - 1, y - 1, x + 1, y + 1)
        d:Show()
        x = x + step
    end
    for k = n + 1, #r.dots do r.dots[k]:Hide() end
end

local FRESH = { "The Reckoning begins with your first fight:", "the foes you slay, your falls and your best streak." }

local function LayReckoning(camp)
    local s = Campaign.Summary(camp)
    local guest = view.guest and view.guest.c == camp and view.guest
    local foe = guest and guest.foe or (ns.faction and ns.faction.foe)
    foe = (foe == "Alliance" or foe == "Horde") and foe or "Foes"
    local shots = "none"
    if s.shotLo then shots = s.shotLo == s.shotHi and ("#" .. s.shotLo) or ("#" .. s.shotLo .. "\226\128\147#" .. s.shotHi) end
    local rows = {
        -- concept C: the reader's scribe names the foe's dead in its own words
        { (Book.Reader() and foe ~= Book.Reader() and Book.IsSide(foe)) and Book.Voice("slain", foe .. " slain") or (foe .. " slain"),
            s.kills == 0 and "none" or tostring(s.kills) },     -- like every other empty row (test13 C8)
        { P.me .. " fell", s.deaths == 0 and "none" or tostring(s.deaths) },
        { "Best streak", s.best == 0 and "none" or tostring(s.best) },
        { "Miles ridden", ("%.1f"):format(s.miles or 0) },
        { Book.Voice("afield", "In the saddle"), Campaign.Duration(s.played) },
        { "Screenshots", shots },
    }
    -- 3.9.0: a night the deed recorder saw (camp.pve): creatures, runs,
    -- quests and gold join in, in place of the best streak and screenshots
    local pve = type(camp.pve) == "table" and camp.pve
    if pve then
        rows = { rows[1], rows[2], { "Creatures slain", (pve.mobs or 0) == 0 and "none" or tostring(pve.mobs) },
            Page.RunsRow(camp),
            { "Quests turned in", (pve.quests or 0) == 0 and "none" or tostring(pve.quests) },
            { "Gold looted", Coin(pve.gold) }, rows[4], rows[5] }
    end
    -- their screenshots stay on their computer: what they saw instead
    if guest and not pve then rows[6] = { "Enemies sighted", (camp.sightings or 0) == 0 and "none" or tostring(camp.sightings) } end
    -- 3.10 (stat keeper 9, Joe 22:01Z Dec 18): a ride with no fight shows
    -- its miles and time, then one line, in place of a column of "none"
    local done = P.written and P.written.done
    local quiet = QuietReckoning(camp) and not done
    rows[1].tip, rows[1].foe, rows[2].tip = "slain", true, "fell"
    if pve then rows[4].tip = "runs" end
    -- 3.10.6: a day named for its dungeons or quests leads with them; its
    -- fights follow, and every row of "none" goes last
    if done then
        local order = pve and { 4, 5, 3, 6, 7, 8, 1, 2 } or { 4, 5, 1, 2, 3, 6 }
        local first, last = {}, {}
        for _, i in ipairs(order) do local l = rows[i][2] == "none" and last or first l[#l + 1] = rows[i] end
        for _, r in ipairs(last) do first[#first + 1] = r end
        rows = first
    end
    if quiet then
        local keep = { rows[#rows - (pve and 1 or 2)], rows[#rows - (pve and 0 or 1)] }
        if not pve and rows[6][2] ~= "none" then keep[3] = rows[6] end
        rows = keep
    end
    P.quietLine = P.quietLine or Str(P.CR, "gari", 18, FADED)
    P.quietLine:SetShown(quiet)
    if quiet then
        Set(P.quietLine, "No blood spilled.")
        Put(P.quietLine, G.RCX, G.reck.y + #rows * G.reck.lh + G.reck.quiet, "m")
    end
    local R = G.reck
    -- the rows with more to say answer the mouse
    P.reckHots = P.reckHots or ns.ChronLedger.Hots(P.CR)
    P.reckHots:Start()
    local tips = view.preview and {} or Page.ReckTips(camp)
    for i, row in ipairs(rows) do
        local tip = row.tip and tips[row.tip]
        if tip and not quiet then P.reckHots:Row(R.x0 - 6, R.y + (i - 1) * R.lh - 17, R.x1 + 6, R.y + (i - 1) * R.lh + 7, tip) end
    end
    P.reckHots:Done()
    -- Horde and Alliance flavour: the Reckoning is the reader's own tally, so
    -- it wears the reader's side, never the foe's (Joe 03:18Z, style guide 6j:
    -- "it's my reckoning and I'm Horde"). Unknown reader: the house ornament.
    local side = Book.Reader()
    Book.OrnamentSide(P.reckOrn, side, 0)   -- the side's strip; no pennant in so tight a heading
    for i = #rows + 1, #P.reck do
        local r = P.reck[i]
        r.label:Hide() r.value:Hide() r.none:Hide()
        for _, d in ipairs(r.dots) do d:Hide() end
    end
    for i = 1, #rows do
        local r = P.reck[i]
        local label, value = rows[i][1], rows[i][2]
        r.label:Show()
        local y = R.y + (i - 1) * R.lh
        Set(r.label, Book.InkWords(label, P.meWho))
        Put(r.label, R.x0, y, "l")
        Book.HoverInked(r.label, P.meWho)
        local lx = R.x0 + Wpx(r.label) + 10
        r.ink = rows[i].foe and side and Book.SideInk(side) or nil
        local none = value == "none"
        local vw
        if none then
            Set(r.none, value)
            Put(r.none, R.x1, y, "r")
            vw = Wpx(r.none)
        else
            Set(r.value, value)
            Put(r.value, R.x1 - 1, y, "r")
            vw = Wpx(r.value) + 1
        end
        r.none:SetShown(none)
        r.value:SetShown(not none)
        -- 3.9.0: from 8 px after the label's advance (was 6): a wide label's ink overhangs it at the game's width
        Dots(r, lx - 2, R.x1 - vw - 10 + 4, y, none and 0.5 or 0.75)
        -- the foe's row: its leader printed in the side's ink
        for _, d in ipairs(r.dots) do d:SetColorTexture(Book.RGB(r.ink or FADED2)) end
    end
end

Page.Turn = function(d) Turn(d) end   -- for mocks: page through campaigns

local TABS = { "Your campaigns", "Favorites", "Shared" }
local function LayFooter()
    P.switch:Set(TABS, view.guest and view.campMode == "shared" and 3 or 1, view.preview and { [2] = true, [3] = true } or nil)
    if view.guest then
        local list, at = ns.ChronShared.FromSame(view.guest)
        P.foot:Count("from " .. ns.CampShare.Short(view.guest.from) .. " \194\183 " .. at .. " of " .. #list)
        P.quiet:Hide()
        P.earlier:Set("Shared", true)
        P.earlier:Show()
        P.later:Set("Next", at < #list)
        P.later:SetShown(at < #list)
        P.foot:Lay()
        return
    end
    local n = #view.list
    local number = n - view.page + 1        -- 1 = the oldest shown
    P.foot:Count("campaign " .. number .. " of " .. n)
    local quietN = view.quietN or 0
    if quietN > 0 and not view.preview then
        P.quiet:Set("show " .. quietN .. " quiet rides", cfg and cfg.chronQuiet, Book.Row().btnR)
    else
        P.quiet:Hide()
    end
    -- the mock's footer: no arrow where there's nowhere to go (the newest
    -- campaign has no Later, the oldest no Earlier)
    P.earlier:Set("Earlier", view.page < n)
    P.earlier:SetShown(view.page < n)
    P.later:Set("Later", view.page > 1)
    P.later:SetShown(view.page > 1)
    P.foot:Lay()
    -- the scribe's "quiet rides" where the row has room; the plain "quiet" when the count, the box and
    -- Later can't all keep their air (S5, Lethality's 22 quiet rides at the game's width)
    if P.foot.crowded and P.quiet:IsShown() then
        P.quiet:Set("show " .. quietN .. " quiet", cfg and cfg.chronQuiet, Book.Row().btnR)
        P.foot:Lay()
    end
end

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

local function Render()
    local shared = view.campMode and not view.guest and not view.preview   -- "shared" or "fav": the list spread
    P.CL:SetShown(not shared)
    P.CR:SetShown(not shared)
    if ns.ChronShared then ns.ChronShared.Show(shared) end
    if shared then
        ns.ChronShared.Render()
        P.switch:Set(TABS, view.campMode == "fav" and 2 or 3)
        P.quiet:Hide()
        P.earlier:Hide()
        P.later:Hide()
        P.foot:Count("")
        P.foot:Lay()
        return
    end
    local guest = view.guest
    local camp = guest and guest.c or view.list[view.page]
    if not camp then return end
    P.me, P.camp = Me(), camp
    P.meWho = guest and { { name = P.me, class = guest.class } } or nil   -- a friend's campaign: their name, their class
    local w = ns.Chronicler.Write(camp, guest and guest.from or myName, guest and guest.foe)
    P.written = w
    local top = LayHead(camp, w)
    -- concept C: the war-cry ends the prose of your own campaign won in blood
    local sm = Campaign.Summary(camp)
    local reader = Book.Reader()
    P.cryText = (Book.FX.voice and not guest and reader and sm.kills > 0 and sm.kills >= sm.deaths)
        and ns.C.FACTION[reader] and ns.C.FACTION[reader].cry or nil
    local after, nLines, dropped = LayFitted(w, top)
    P.nLines, P.dropped, P.after = nLines, dropped, after
    LayMap(camp, after)
    LayDeeds(camp)
    LayReckoning(camp)
    -- a new character's first ride, nothing in it yet: two plain lines in
    -- place of a Reckoning of noughts (3.10)
    local runs, raids = Page.Runs(camp)
    local fresh = not guest and #view.list == 1 and sm.kills == 0 and sm.deaths == 0
        and not (type(camp.pve) == "table" and ((camp.pve.mobs or 0) + runs + raids + (camp.pve.quests or 0)) > 0)
    P.reckHead:SetShown(not fresh)
    if fresh then
        Book.OrnamentShown(P.reckOrn, false)
        -- the side's hand on the Reckoning's ornament goes with it
        for _, k in ipairs({ "knock", "hand", "handL", "handR", "handM", "sig" }) do
            if P.reckOrn[k] then P.reckOrn[k]:Hide() end
        end
        if P.quietLine then P.quietLine:Hide() end
        for _, r in ipairs(P.reck) do
            r.label:Hide() r.value:Hide() r.none:Hide()
            for _, d in ipairs(r.dots) do d:Hide() end
        end
    end
    -- two faded lines where the Reckoning stands, as the Dungeons Record's empty page (Joe 2026-12-18)
    P.fresh = P.fresh or { Str(P.CR, "gari", 15, Book.FADED), Str(P.CR, "gari", 15, Book.FADED) }
    for i, fs in ipairs(P.fresh) do
        fs:SetShown(fresh)
        if fresh then
            Set(fs, FRESH[i])
            Put(fs, G.RCX, G.reck.head + (i - 1) * 20, "m")
        end
    end
    LayMark()
    LayFooter()
    P.share:SetText(guest and "Remove" or "Share")
    if view.preview then P.share:Disable() else P.share:Enable() end
    -- Replay: always there; greyed out, with the reason, when there's nothing
    local pick, why
    if ns.Replay and not view.preview then pick, why = ns.Replay.ForCampaign(camp) end
    P.replay.why = not pick and (why or "No road to replay yet.") or nil
    if pick then P.replay:Enable() else P.replay:Disable() end
end

Chron.pages.campaigns = {
    Build = Build,
    Render = Render,
    Open = function(preview) Load(preview) view.campMode, view.guest = nil, nil end,
    Reset = function() if P then P.folded = {} P.sheet.scroll = 0 end end,
    Refresh = function() Load(false, true) end,
    -- the top bookmark: the newest campaign (or the Favorites or Shared list), at its top
    First = function()
        view.page, view.guest = 1, nil
        if P then P.folded = {} P.sheet.scroll = 0 end
    end,
}

function Page.Frames() return P end
