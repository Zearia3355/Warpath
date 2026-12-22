-- Warpath: the Campaigns tab's Shared spread (3.9.0)
-- Joe's approved round 2 mock (2026-12-16, /mnt/project-files/campaign-
-- sharing/round2/1-shared.png), laid out like Grudges: on the left one list
-- that folds like folders, Received (each friend, then their campaigns) and
-- Sent (who you shared with, then the campaigns); on the right the chosen
-- campaign: its title, who it's from, its lands printed with the blood on
-- them, The Reckoning and a line on when it came and who replayed it. The
-- footer's buttons: Replay, Read it, Remove. Reached by the footer's switch,
-- Your campaigns | Favorites | Shared (ChronCampaigns.lua).
-- 3.10.5: the Favorites tab is the same spread (view.campMode "fav"; Joe,
-- 2026-12-22): one flat list of the campaigns you bookmarked, two lines each.
local ADDON, ns = ...
local Book, Chron = ns.Book, ns.Chron
local LG, BG = ns.ChronLedger, ns.ChronBattle
local view = Chron.view
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, FADED2, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.FADED2, Book.RUBRIC, Book.SHADOW
local UISound, MapName = ns.UISound, ns.MapName

local db, cfg, myName
ns.OnBind(function() db, cfg, myName = ns.db, ns.cfg, ns.myName end)

local SH = {}
ns.ChronShared = SH

-- render px, the mock's
local G = {
    -- the head on the page-top rule (Book.TOP); both pages' content starts at its body line
    CX = 299, RCX = 793, head = Book.TOP.title,
    sheet = { 96, Book.TOP.body, 500, 628 }, win = { 102, 164, 486, 620 }, cord = { 491, 178, 606 },
    x0 = 104, x1 = 484, first = 184, row = 26, gap = 10,
    fav = { x0 = 116, x1 = 476, line = 20, foot = 29, step = 52 },     -- a favorite's two lines
    map = { 612, Book.TOP.body, 990, 338 }, reck = { sub = 378, y = 412, lh = 26, x0 = 616, x1 = 987 },
    empty = { 299, 300 }, pickNone = { 793, 380 }, how = 200, howLh = 24,
}
SH.GEOMETRY = G

local CS = function() return ns.CampShare end

-- The right page when nothing has been shared either way (test13 C7: it
-- showed a bare ornament and "Choose a campaign" with none to choose)
local HOW = {
    "Open one of your campaigns and press Share.",
    "It puts a link in chat. Friends who have",
    "Warpath can click it to keep your campaign",
    "and replay it on their map.",
}
local NOTHING = "Nothing has been shared yet."
local FAV_HOW = {
    "Open one of your campaigns and click the",
    "ribbon at the top of its page. It is listed",
    "here and kept until you take it off.",
}
local NO_FAV = "You have no favorites yet."
local P, S       -- the campaign page's frames; this spread's

---------------------------------------------------------------------------
-- What there is
---------------------------------------------------------------------------

local function Received() return CS().Store().recv end
local function Fav() return view.campMode == "fav" end

-- The chosen campaign of the list that's open: { r } a friend's, { c } yours.
local function Chosen() if Fav() then return view.favPick end return view.sharedPick end

-- Received, by friend: { { key, from, class, list = { entry, ... }, new }, ... }
local function ByFriend()
    local out, at = {}, {}
    for _, r in ipairs(Received()) do
        local k = CS().Key(r.from)
        local g = at[k]
        if not g then
            g = { key = "r:" .. k, from = r.from, class = r.class, list = {} }
            at[k] = g
            out[#out + 1] = g
        end
        g.list[#g.list + 1] = r
        if r.new then g.new = true end
    end
    return out
end

local WHO = { guild = "To the guild", party = "To your group", say = "To those nearby" }
local function Recipient(o) return o.w == "whisper" and ("To " .. CS().Short(o.to)) or WHO[o.w] or "Elsewhere" end

-- Sent, by recipient: a campaign shared twice is in both.
local function ByRecipient()
    local out, at = {}, {}
    for _, c in ipairs(CS().Sent()) do
        local done = {}
        for _, o in ipairs(c.sent) do
            local name = Recipient(o)
            if not done[name] then
                done[name] = true
                local g = at[name]
                if not g then
                    g = { key = "s:" .. name, name = name, list = {}, seen = {} }
                    at[name] = g
                    out[#out + 1] = g
                end
                g.list[#g.list + 1] = c
                for who in pairs(c.seen or {}) do g.seen[who] = true end
            end
        end
    end
    return out
end

-- A friend's campaigns, and where r is among them (for the footer's Next).
function SH.FromSame(r)
    for _, g in ipairs(ByFriend()) do
        for i, x in ipairs(g.list) do if x == r then return g.list, i end end
    end
    return { r }, 1
end

function SH.Pick(r)
    view.sharedPick = { r = r }
    view.sharedOpen = view.sharedOpen or {}
    view.sharedOpen["r:" .. CS().Key(r.from)] = true
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function Pool(list, i, make)
    local x = list[i]
    if not x then x = make() list[i] = x end
    return x
end

function SH.Build(camp, L, R)
    P = camp
    S = { rows = {}, dots = {}, marks = {}, lands = {}, arts = {}, reck = {} }
    S.L = CreateFrame("Frame", nil, L)
    S.L:SetAllPoints(L)
    S.R = CreateFrame("Frame", nil, R)
    S.R:SetAllPoints(R)
    S.head = BG.Head(S.L, G.CX, G.head)
    S.sheet = Book.Sheet(S.L, G.sheet, G.win, G.cord)
    S.sheet.step = G.row
    -- the chosen row's ribbon end, across the frame's left edge (the
    -- Grudges list's bookmark); outside the sheet, so it follows the scroll
    local rf = CreateFrame("Frame", nil, S.L)
    rf:SetAllPoints(S.L)
    rf.bmark = 10      -- it hangs this far past the frame's edge (BookSafe)
    rf:SetFrameLevel(S.sheet.frame:GetFrameLevel() + 3)
    S.rib = { Book.Solid(rf, "OVERLAY", { 46, 6, 4 }, 1), Book.Solid(rf, "OVERLAY", { 146, 24, 14 }, 1),
        Book.Solid(rf, "OVERLAY", { 206, 72, 48 }, 1) }
    local base = S.sheet.SetScroll
    S.sheet.SetScroll = function(self, px)
        base(self, px)
        SH.Ribbon()
    end
    S.empty = Str(S.L, "gari", 16, FADED2)
    S.empty2 = Str(S.L, "gari", 16, FADED2)
    S.emblem = Book.Emblem(S.L, "horn")

    S.title = BG.Head(S.R, G.RCX, G.head)
    S.mapF = CreateFrame("Frame", nil, S.R)
    S.mapF:SetAllPoints(S.R)
    S.place = Str(S.mapF, "friz", 13, { 62, 25, 4 }, "OVERLAY")
    S.sub = LG.Sub(S.R)
    for i = 1, 4 do
        S.reck[i] = { label = Str(S.R, "friz", 17, INK), value = Book.Bold(Str(S.R, "garb", 19, INK)), dots = {} }
    end
    S.note = Str(S.R, "gari", 15, FADED2)
    S.none = Str(S.R, "gari", 16, FADED2)
    -- nothing shared yet: the right page says how (test13 C7)
    S.how = {}
    for i = 1, #HOW do S.how[i] = Str(S.R, "gari", 16, FADED2) end
    S.rEmblem = Book.Emblem(S.R, "horn")

    local ft = P.foot
    S.replay = ft:Button("Replay", function() SH.Act("replay") end, "right", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Replay")
        GameTooltip:AddLine(self.why or "Play it on the map, the way it went.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    if S.replay.SetMotionScriptsWhileDisabled then S.replay:SetMotionScriptsWhileDisabled(true) end
    S.read = ft:Button("Read it", function() SH.Act("read") end, "right", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Read it")
        GameTooltip:AddLine(self.why or "Open its page in the book.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    if S.read.SetMotionScriptsWhileDisabled then S.read:SetMotionScriptsWhileDisabled(true) end
    S.remove = ft:Button("Remove", function() SH.Act("remove") end, "right", function(self)
        if not Fav() then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Remove")
        GameTooltip:AddLine("Take it off your favorites.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    SH.Show(false)
end

function SH.Show(on)
    if not S then return end
    S.L:SetShown(on)
    S.R:SetShown(on)
    S.replay:SetShown(on)
    S.read:SetShown(on)
    S.remove:SetShown(on)
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function Row(i)
    return Pool(S.rows, i, function()
        local ch = S.sheet.child
        local o = { ch, G.win[1], G.win[2] }
        local r = CreateFrame("Button", nil, ch)
        r.pick = Book.Solid(r, "BACKGROUND", BG.BAND, 0.18)
        r.chev = Book.Chevron(r, o[1], o[2], o[3])
        r.caps = Book.Caps(r, "morph", 16, RUBRIC, { ratio = 0.76, track = 0.6, shadow = SHADOW })
        r.rule = Book.Solid(r, "ARTWORK", FADED, 0.3)
        r.tile = Book.Tile(r, o[1], o[2], o[3])
        r.name = Book.Bold(Str(r, "friz", 15, INK))
        r.date = Str(r, "gari", 14, FADED2)
        r.title = Str(r, "friz", 13, INK)
        r.ally = Str(r, "gari", 14, FADED2)
        r.new = Book.Caps(r, "friz", 10, RUBRIC, { track = 1.0 })
        r.right = Str(r, "gari", 15, FADED2)
        r.fig = Str(r, "garb", 14, INK)
        r:SetScript("OnClick", function(self) SH.Click(self.node) end)
        Book.Hover.Row(r, { on = function() return r.node ~= nil and not r.node.picked end })
        return r
    end)
end

local function Hide(r)
    r.pick:Hide() r.chev:SetShown(false) r.rule:Hide()
    r.caps:Set("", 0, 0, "l") r.tile:Hide()
    for _, f in ipairs({ r.name, r.date, r.title, r.ally, r.right, r.fig }) do f:Hide() end
    r.new:Set("", 0, 0, "l")
end

local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

local function Day(t) return (date("%b %d", t or 0):gsub(" 0", " ")) end
local function LongDay(t)
    return (date("%A, %B %d", t or 0):gsub(" 0(%d)$", " %1"))
end

local function Kills(c) return Plural(c.kills or 0, "slain", "slain") end

-- A favorite's second line: "6 slain, 3 fell . 2 dungeon runs . 7h 13m"
local function Facts(c)
    local out, k, d = {}, c.kills or 0, c.deaths or 0
    local runs, raids = ns.ChronCampaigns.Runs(c)
    if k + d > 0 then out[1] = (k == 0 and "none" or k) .. " slain, " .. (d == 0 and "none" or d) .. " fell" end
    if runs > 0 and raids > 0 then out[#out + 1] = Plural(runs, "run", "runs") .. ", " .. Plural(raids, "raid", "raids")
    elseif runs > 0 then out[#out + 1] = Plural(runs, "dungeon run", "dungeon runs")
    elseif raids > 0 then out[#out + 1] = Plural(raids, "raid", "raids") end
    out[#out + 1] = ns.Campaign.Duration((c.played or 0) + (c.cur or 0))
    return table.concat(out, " \194\183 ")
end

-- The list as rows: { kind, text..., open, key, r or c }
local function Nodes()
    if Fav() then
        local nodes = {}
        for i, c in ipairs(ns.Campaign.Favorites()) do
            nodes[i] = { kind = "fav", c = c, text = ns.Campaign.Summary(c).title, date = Day(c.start), sub = Facts(c) }
        end
        return nodes
    end
    local open = view.sharedOpen or {}
    view.sharedOpen = open
    local nodes = {}
    local friends, sent = ByFriend(), ByRecipient()
    local nr = #Received()
    if nr > 0 then
        local topOpen = open["top:r"] ~= false
        nodes[#nodes + 1] = { kind = "top", key = "top:r", text = "Received", right = Plural(nr, "campaign", "campaigns"), open = topOpen }
        if topOpen then
            for _, g in ipairs(friends) do
                if open[g.key] == nil and g.new then open[g.key] = true end
                local o = open[g.key] and true or false
                nodes[#nodes + 1] = { kind = "who", key = g.key, text = CS().Short(g.from), class = g.class, new = g.new,
                    right = tostring(#g.list), open = o }
                if o then
                    for _, r in ipairs(g.list) do
                        nodes[#nodes + 1] = { kind = "camp", r = r, c = r.c, date = Day(r.c.start), text = r.title,
                            fig = Kills(r.c), new = r.new }
                    end
                end
            end
        end
    end
    if #sent > 0 then
        local n = #CS().Sent()
        local times = 0
        for _, c in ipairs(CS().Sent()) do times = times + CS().Count(c.seen) end
        local topOpen = open["top:s"] ~= false
        nodes[#nodes + 1] = { kind = "top", key = "top:s", text = "Sent", open = topOpen,
            right = Plural(n, "campaign", "campaigns") .. (times > 0 and (" \194\183 replayed " .. Plural(times, "time", "times")) or "") }
        if topOpen then
            for _, g in ipairs(sent) do
                local o = open[g.key] and true or false
                local seen = CS().Count(g.seen)
                nodes[#nodes + 1] = { kind = "who", key = g.key, text = g.name, right = (seen > 0 and ("replayed by " .. seen .. "  \194\183  ") or "") .. #g.list,
                    open = o, sent = true }
                if o then
                    for _, c in ipairs(g.list) do
                        local names = {}
                        for who in pairs(c.seen or {}) do names[#names + 1] = (who:match("^%S+")) end
                        table.sort(names)
                        local by = #names == 0 and "not replayed yet" or #names <= 2 and table.concat(names, ", ")
                            or (names[1] .. ", " .. names[2] .. " +" .. (#names - 2))
                        nodes[#nodes + 1] = { kind = "camp", c = c, date = Day(c.start), text = ns.Campaign.Summary(c).title,
                            sub = by, dim = #names == 0 }
                    end
                end
            end
        end
    end
    return nodes
end

local function IsPick(n)
    local p = Chosen()
    if not p then return false end
    if n.r then return p.r == n.r end
    return p.c ~= nil and p.c == n.c
end

local function LayFav(r, n, y)
    local ch, ox, oy, F = S.sheet.child, G.win[1], G.win[2], G.fav
    Book.Box(r, G.win[1], y - 19, G.win[3], y + F.foot, ch, ox, oy)
    n.picked = IsPick(n)
    if n.picked then
        Book.Box(r.pick, G.x0 - 2, y - 19, G.x1 + 2, y + F.foot, ch, ox, oy) r.pick:Show()
        S.ribY = y + 10
    end
    Set(r.name, n.text)
    Book.Color(r.name, n.picked and RUBRIC or INK)
    Book.HoverName(r.name, nil, r)
    Put(r.name, F.x0, y, "l", ch, ox, oy) r.name:Show()
    Set(r.right, n.date)
    Book.Color(r.right, FADED2)
    Put(r.right, F.x1, y, "r", ch, ox, oy) r.right:Show()
    Set(r.date, n.sub) Put(r.date, F.x0, y + F.line, "l", ch, ox, oy) r.date:Show()
    Book.Hover.Refresh(r)
    r:Show()
end

local function LayRow(r, n, y)
    local ch, ox, oy = S.sheet.child, G.win[1], G.win[2]
    local x0, x1 = G.x0, G.x1
    Hide(r)
    r.node = n
    if n.kind == "fav" then LayFav(r, n, y) return end
    Book.Box(r, G.win[1], y - 19, G.win[3], y + 7, ch, ox, oy)
    if n.kind == "top" then
        r.chev:Set(n.open, x0, y)
        r.chev:SetShown(true)
        local w = r.caps:Set(n.text, x0 + 14, y, "l", ch, ox, oy)
        Set(r.right, n.right) Put(r.right, x1, y, "r", ch, ox, oy) r.right:Show()
        local a, b = math.floor(x0 + 14 + w + 10), math.floor(x1 - Wpx(r.right) - 8)
        if b > a then Book.Box(r.rule, a, y - 5, b, y - 4, ch, ox, oy) r.rule:Show() end
    elseif n.kind == "who" then
        r.chev:Set(n.open, x0 + 14, y)
        r.chev:SetShown(true)
        local tx = x0 + 28
        if n.class then
            r.tile:Set("red", n.class, tx, y - 16, 18)
            tx = tx + 26
        end
        Set(r.name, n.text)
        Book.Color(r.name, n.class and Book.ClassInk(n.class) or INK)
        Put(r.name, tx, y, "l", ch, ox, oy) r.name:Show()
        Book.HoverName(r.name, n.class and Book.WhoIs(n.text, n.class, { key = n.key }) or nil, r)
        local after = tx + Wpx(r.name) + 6
        if n.new then r.new:Set("NEW", after + 2, y - 1, "l", ch, ox, oy) end
        Set(r.right, n.right) Put(r.right, x1, y, "r", ch, ox, oy) r.right:Show()
    else
        n.picked = IsPick(n)
        if n.picked then
            Book.Box(r.pick, x0 - 6, y - 18, x1 + 4, y + 8, ch, ox, oy) r.pick:Show()
            S.ribY = y
        end
        Set(r.date, n.date) Put(r.date, x0 + 54, y, "l", ch, ox, oy) r.date:Show()
        Set(r.title, n.text)
        Book.Color(r.title, n.picked and RUBRIC or INK)
        Put(r.title, x0 + 100, y, "l", ch, ox, oy) r.title:Show()
        if n.sub then
            Set(r.right, n.sub)
            Book.Color(r.right, n.dim and BG.DIM or FADED2)
            Put(r.right, x1, y, "r", ch, ox, oy) r.right:Show()
        else
            Book.Color(r.right, FADED2)
            Set(r.fig, n.fig) Put(r.fig, x1, y, "r", ch, ox, oy) r.fig:Show()
            if n.new then r.new:Set("NEW", x1 - Wpx(r.fig) - 8, y - 1, "r", ch, ox, oy) end
        end
    end
    Book.Hover.Refresh(r)
    r:Show()
end

-- The ribbon on the chosen row, where the scroll has it (hidden when the
-- row is out of the window).
function SH.Ribbon()
    if not S then return end
    local y = S.ribY and S.ribY - S.sheet.scroll
    local show = y and y - 17 >= G.win[2] and y + 7 <= G.win[4]
    for _, t in ipairs(S.rib) do t:SetShown(show and true or false) end
    if not show then return end
    local x = G.sheet[1]
    Book.Box(S.rib[1], x - 10, y - 18, x + 4, y + 8)
    Book.Box(S.rib[2], x - 9, y - 17, x + 3, y + 7)
    Book.Box(S.rib[3], x - 7, y - 16, x + 3, y - 15)
end

local function LayList()
    local sheet = S.sheet
    sheet:Clear()
    S.ribY = nil
    local nodes = Nodes()
    local y = G.first
    for i, n in ipairs(nodes) do
        if n.kind == "top" and i > 1 then y = y + G.gap end
        local r = Row(i)
        LayRow(r, n, y)
        local fav = n.kind == "fav"
        sheet:Add(r, y - 19 - G.win[2], y + (fav and G.fav.foot or 7) - G.win[2])
        y = y + (fav and G.fav.step or G.row)
    end
    for k = #nodes + 1, #S.rows do S.rows[k]:Hide() end
    local empty = #nodes == 0
    S.empty:SetShown(empty)
    S.empty2:SetShown(false)   -- its line moved to the right page (HOW)
    S.emblem:SetShown(empty)
    if empty then
        Set(S.empty, Fav() and "The campaigns you bookmark are kept here." or "When a friend sends you a campaign, it is kept here.")
        Put(S.empty, G.empty[1], G.empty[2], "m")
        S.emblem:Set(G.empty[1], G.empty[2] + 100)
    end
    sheet:SetContent(empty and 0 or (y - (Fav() and G.fav.step - G.fav.foot or G.row) + 12 - G.win[2]))
    SH.Ribbon()
    return nodes
end

function SH.Click(n)
    if not n then return end
    if n.kind == "fav" then
        view.favPick = { c = n.c }
    elseif n.kind == "camp" then
        view.sharedPick = { r = n.r, c = (not n.r) and n.c or nil }
        if n.r and n.r.new then n.r.new = nil end
    else
        view.sharedOpen[n.key] = not n.open
    end
    Book.Sound("pick")
    Chron.Render()
end

---------------------------------------------------------------------------
-- The chosen campaign
---------------------------------------------------------------------------

local function Thumb(k, blend)
    local t = S.arts[k]
    if not t then t = S.mapF:CreateTexture(nil, "ARTWORK", nil, 1) S.arts[k] = t end
    t:SetBlendMode(blend)
    t:SetDesaturated(false)
    t:SetVertexColor(1, 1, 1, 1)
    t:SetAlpha(1)
    t:Show()
    return t
end

local function Mark(i)
    return Pool(S.marks, i, function() return Str(S.mapF, "garb", 20, { 150, 26, 14 }, "OVERLAY") end)
end

-- The lands it was fought in, printed, with a mark at each kill and death.
local WORLD = 947

-- A zone's rect on the world map, or through its continent's.
local rects = {}
local function OnWorld(z)
    if rects[z] ~= nil then return unpack(rects[z] or {}) end
    local out = false
    local ok, l, r, t, b = pcall(C_Map.GetMapRectOnMap, z, WORLD)
    if ok and l and r and (r - l) > 0 then
        out = { l, r, t, b }
    else
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(z)
        local cont = info and info.parentMapID
        if cont and cont ~= WORLD then
            local ok1, zl, zr, zt, zb = pcall(C_Map.GetMapRectOnMap, z, cont)
            local ok2, cl, cr, ct, cb = pcall(C_Map.GetMapRectOnMap, cont, WORLD)
            if ok1 and ok2 and zl and cl and (zr - zl) > 0 and (cr - cl) > 0 then
                out = { cl + (cr - cl) * zl, cl + (cr - cl) * zr, ct + (cb - ct) * zt, ct + (cb - ct) * zb }
            end
        end
    end
    rects[z] = out
    if out then return unpack(out) end
end
local function LayMap(c)
    for _, t in ipairs(S.arts) do t:Hide() end
    for _, m in ipairs(S.marks) do m:Hide() end
    S.place:Hide()
    local m = G.map
    local w, h = m[3] - m[1], m[4] - m[2]
    local pts, x0, y0, x1, y1 = {}, 1, 1, 0, 0
    local function Add(e, kill)
        if not (e.z and e.x and e.y) then return end
        local a, b, cc, d = OnWorld(e.z)
        if not a then return end
        local wx, wy = a + (b - a) * e.x, cc + (d - cc) * e.y
        pts[#pts + 1] = { wx, wy, kill }
        x0, x1, y0, y1 = math.min(x0, wx), math.max(x1, wx), math.min(y0, wy), math.max(y1, wy)
    end
    for _, k in ipairs(c.kl or {}) do Add(k, true) end
    for _, d in ipairs(c.dl or {}) do Add(d, false) end
    for _, d in ipairs(S.lands) do Book.ShowDiamond(d, false) end
    -- a favorite with no blood: a lozenge on each land its deeds were done in
    local quiet = #pts == 0 and Fav()
    if quiet then
        local seen = {}
        for _, e in ipairs(ns.ChronCampaigns.Deeds(c)) do
            if e.z and not seen[e.z] then seen[e.z] = true Add({ z = e.z, x = 0.5, y = 0.5 }) end
        end
    end
    if #pts == 0 then return false end
    -- a crop round the blood, the frame's shape, at least a zone wide
    local cw = math.max(0.22, (x1 - x0) * 1.5)
    local chh = cw * (h / w) * (1002 / 668)
    if (y1 - y0) * 1.5 > chh then chh = (y1 - y0) * 1.5 cw = chh * (w / h) * (668 / 1002) end
    local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    local crop = { cx - cw / 2, cy - chh / 2, cx + cw / 2, cy + chh / 2 }
    if crop[1] < 0 then crop[3], crop[1] = crop[3] - crop[1], 0 end
    if crop[2] < 0 then crop[4], crop[2] = crop[4] - crop[2], 0 end
    if crop[3] > 1 then crop[1], crop[3] = math.max(0, crop[1] - (crop[3] - 1)), 1 end
    if crop[4] > 1 then crop[2], crop[4] = math.max(0, crop[2] - (crop[4] - 1)), 1 end
    Book.WorldPrint(Thumb, 1, crop, m[1], m[2], w, h, S.mapF, { map = WORLD, frac = true })
    for i, p in ipairs(pts) do
        if i > 40 then break end
        local x, y = m[1] + (p[1] - crop[1]) / (crop[3] - crop[1]) * w, m[2] + (p[2] - crop[2]) / (crop[4] - crop[2]) * h
        if quiet then
            local d = Pool(S.lands, i, function() return Book.Diamond(S.mapF, 0, 0, 5, { 150, 26, 14 }, { 70, 12, 6 }, "OVERLAY", S.mapF) end)
            Book.MoveDiamond(d, x, y)
            Book.ShowDiamond(d, true)
        else
            local s = Mark(i)
            Set(s, "\195\151")
            Book.Color(s, p[3] and { 150, 26, 14 } or { 70, 40, 14 })
            Put(s, x, y + 7, "m")
            s:Show()
        end
    end
    local ground = ns.Campaign.Summary(c).groundName
    if ground then
        -- its name at the foot, or where the fewest marks lie over it
        local half, spot, least = Book.Measure("friz", 13, ground) / 2 + 8, nil, nil
        for _, at in ipairs({ { 0, m[4] - 18 }, { 0, m[2] + 26 }, { -w / 4, m[4] - 18 }, { w / 4, m[4] - 18 } }) do
            local x, y, n = (m[1] + m[3]) / 2 + at[1], at[2], 0
            for i, p in ipairs(pts) do
                if i > 40 then break end
                local px = m[1] + (p[1] - crop[1]) / (crop[3] - crop[1]) * w
                local py = m[2] + (p[2] - crop[2]) / (crop[4] - crop[2]) * h
                if math.abs(px - x) < half and math.abs(py - (y - 5)) < 16 then n = n + 1 end
            end
            if not least or n < least then spot, least = { x, y }, n end
        end
        Set(S.place, ground)
        Put(S.place, spot[1], spot[2], "m")
        S.place:Show()
    end
    return true
end

local function Dots(row, a, b, y)
    local n, x = 0, math.ceil(a / 6) * 6
    while x < b do
        n = n + 1
        local d = row.dots[n]
        if not d then d = Book.Solid(S.R, "ARTWORK", FADED2, 0.7) row.dots[n] = d end
        Book.Box(d, x - 1, y - 1, x + 1, y + 1)
        d:Show()
        x = x + 6
    end
    for k = n + 1, #row.dots do row.dots[k]:Hide() end
end

local function Times(n) return n == 1 and "once" or n == 2 and "twice" or (n .. " times") end

local function LayPick(p)
    local r, c = p.r, p.r and p.r.c or p.c
    local who = r and CS().Short(r.from) or (ns.DisplayName(myName or "") or "You"):match("^%S+")
    local s = ns.Campaign.Summary(c)
    local title = r and r.title or s.title
    S.title:Set(title, r and ("from " .. who .. " \194\183 " .. LongDay(c.start)) or LongDay(c.start))
    LayMap(c)
    S.sub:Set("The Reckoning", G.reck.x0, G.reck.sub, G.reck.x1 + 3)
    S.sub:SetShown(true)
    local foe = (r and r.foe) or (ns.faction and ns.faction.foe)
    foe = (foe == "Alliance" or foe == "Horde") and foe or "Foes"
    local rows = { { foe .. " slain", s.kills == 0 and "none" or tostring(s.kills) }, { who .. " fell", s.deaths == 0 and "none" or tostring(s.deaths) },
        { "Best streak", s.best == 0 and "none" or tostring(s.best) }, { Book.Voice("afield", "In the saddle"), ns.Campaign.Duration(s.played) } }
    if Fav() and s.kills + s.deaths == 0 then     -- no streak without a fight
        local row = ns.ChronCampaigns.RunsRow(c)
        if row[2] ~= "none" then rows[3] = row end
    end
    for i, row in ipairs(S.reck) do
        local y = G.reck.y + (i - 1) * G.reck.lh
        Set(row.label, rows[i][1]) Put(row.label, G.reck.x0, y, "l") row.label:Show()
        Set(row.value, rows[i][2]) Put(row.value, G.reck.x1, y, "r") LG.Show(row.value, true)
        Dots(row, G.reck.x0 + Wpx(row.label) + 8, G.reck.x1 - Wpx(row.value) - 8, y - 4)
    end
    local note
    if Fav() then
        note = "A favorite since " .. (date("%B %d", c.fav or time()):gsub(" 0", " ")) .. " \194\183 kept until you take it off"
    elseif r then
        local n = r.replays or 0
        note = "Received " .. (date("%B %d", r.at or time()):gsub(" 0", " ")) .. " \194\183 "
            .. (n > 0 and ("replayed " .. Times(n)) or "not replayed yet") .. " \194\183 kept until you remove it"
    else
        local to, seen = {}, {}
        for _, o in ipairs(c.sent or {}) do
            local name = Recipient(o):gsub("^To ", "")
            if not seen[name] then seen[name] = true to[#to + 1] = name end
        end
        local got, by = CS().Count(c.got), CS().Count(c.seen)
        note = "Shared with " .. table.concat(to, ", ") .. " \194\183 received by " .. got .. " \194\183 replayed by " .. by
    end
    Set(S.note, note)
    Put(S.note, G.RCX, G.reck.y + 4 * G.reck.lh + 22, "m")
    S.note:Show()
    S.none:Hide()
    for _, l in ipairs(S.how) do l:Hide() end
    S.rEmblem:SetShown(false)
    local pick, why = ns.Replay.ForCampaign(c)
    S.replay.why = not pick and why or nil
    if pick then S.replay:Enable() else S.replay:Disable() end
    S.read.why = nil
    S.read:Enable()
    S.remove:SetShown(r ~= nil or Fav())
end

local function LayNone()
    local how = Fav() and FAV_HOW or HOW
    S.title:Set(Fav() and "Bookmark a Campaign" or "Share a Campaign", nil)
    for _, d in ipairs(S.lands) do Book.ShowDiamond(d, false) end
    for _, t in ipairs(S.arts) do t:Hide() end
    for _, m in ipairs(S.marks) do m:Hide() end
    S.place:Hide()
    S.sub:SetShown(false)
    for _, row in ipairs(S.reck) do
        row.label:Hide() LG.Show(row.value, false)
        for _, d in ipairs(row.dots) do d:Hide() end
    end
    S.note:Hide()
    S.none:Hide()
    S.rEmblem:SetShown(false)   -- one horn on the spread: the left page's
    for i, l in ipairs(S.how) do
        Set(l, how[i] or "")
        Put(l, G.RCX, G.how + (i - 1) * G.howLh, "m")
        l:SetShown(how[i] ~= nil)
    end
    -- greyed, with the reason on hover (style guide 1a #11; test13 C9)
    S.replay.why = Fav() and NO_FAV or NOTHING .. " When a friend sends you one, replay it from here."
    S.replay:Disable()
    S.read.why = Fav() and NO_FAV or NOTHING .. " When a friend sends you one, read it from here."
    S.read:Disable()
    S.remove:Hide()
end

-- The pick still there? Else the newest received, else the newest sent.
local function CheckPick()
    if Fav() then
        local list, p = ns.Campaign.Favorites(), view.favPick
        for _, c in ipairs(list) do if p and p.c == c then return p end end
        view.favPick = list[1] and { c = list[1] } or nil
        return view.favPick
    end
    local p = view.sharedPick
    if p and p.r then
        for _, r in ipairs(Received()) do if r == p.r then return p end end
    elseif p and p.c then
        for _, c in ipairs(CS().Sent()) do if c == p.c then return p end end
    end
    local r = Received()[1]
    if r then SH.Pick(r) return view.sharedPick end
    local c = CS().Sent()[1]
    view.sharedPick = c and { c = c } or nil
    return view.sharedPick
end

function SH.Render()
    if not S then return end
    if S.mode ~= view.campMode then S.mode = view.campMode S.sheet.scroll = 0 end
    local p = CheckPick()
    if Fav() then
        local n = #ns.Campaign.Favorites()
        S.head:Set("Favorite Campaigns", n > 0 and Plural(n, "campaign", "campaigns") or nil)
        LayList()
        if p then LayPick(p) else LayNone() end
        return
    end
    local nr, ns_ = #Received(), #CS().Sent()
    -- no "0 received · 0 sent" kicker over an empty list (test13 C7)
    S.head:Set("Shared Campaigns", (nr + ns_ > 0) and (Plural(nr, "received", "received") .. " \194\183 " .. Plural(ns_, "sent", "sent")) or nil)
    LayList()
    if p then LayPick(p) else LayNone() end
end

---------------------------------------------------------------------------
-- The footer's buttons
---------------------------------------------------------------------------

function SH.Act(what)
    local p = Chosen()
    if not p then return end
    if what == "replay" then
        if p.r then CS().Replay(p.r) else ns.Replay.PlayCampaign(p.c) end
    elseif what == "read" then
        if p.r then
            p.r.new = nil
            view.guest = p.r
        else
            view.campMode = nil
            for i, c in ipairs(view.list) do if c == p.c then view.page = i end end
        end
        Book.Sound("card")
        Chron.Render()
    elseif what == "remove" and Fav() then
        ns.ChronCampaigns.Favorite(p.c, false)
    elseif what == "remove" and p.r then
        SH.AskRemove(p.r)
    end
end

function SH.AskRemove(r)
    if StaticPopupDialogs and not StaticPopupDialogs.WARPATH_CAMP_REMOVE then
        StaticPopupDialogs.WARPATH_CAMP_REMOVE = {
            text = "Remove %s's campaign?\nAsk them to share it again to get it back.",
            button1 = REMOVE or "Remove", button2 = CANCEL or "Cancel",
            OnAccept = function(_, entry) SH.Remove(entry) end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end
    if StaticPopup_Show then
        local d = StaticPopup_Show("WARPATH_CAMP_REMOVE", CS().Short(r.from))
        if d then d.data = r return end
    end
    SH.Remove(r)
end

function SH.Remove(r)
    CS().Remove(r)
    if view.guest == r then view.guest = nil end
    if view.sharedPick and view.sharedPick.r == r then view.sharedPick = nil end
    view.campMode = "shared"
    Chron.Render()
end

-- Open the book on Shared, with r chosen (a campaign that just arrived, or
-- a link to one you already have).
function ns.Chronicle.ShowShared(r)
    local book = Chron.book
    if not (book and book:IsShown() and view.section == "campaigns" and not view.preview) then
        ns.Chronicle.Open(false, "campaigns")
    end
    view.campMode = "shared"
    view.guest = nil
    if r then SH.Pick(r) end
    Chron.Render()
end
