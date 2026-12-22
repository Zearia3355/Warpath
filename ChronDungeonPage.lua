-- Warpath: a dungeon's own pages in the Dungeons tab (3.9.0)
-- Joe, 2026-12-16 (22:28Z, 22:57Z): not just the last run, and like the
-- Battlegrounds Tally. The left page is the dungeon at a glance: its emblem,
-- figures and its feats as small printed cards (DungeonLore.lua: the
-- community's own, Strat 45, the tribute run, the Emperor run...; the lore
-- on hover). The right page is one table card with its views as tabs hung
-- from its foot (style guide 6g): History, Bosses, Loot, Party.
-- ChronDungeons.lua builds the tab and calls DG.BuildPage / DG.RenderPage.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local INK, FADED, FADED2, RUBRIC = Book.INK, Book.FADED, Book.FADED2, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX
local D = " \194\183 "
local DG = ns.ChronDungeons

-- render px
local G = {
    -- the head on the page-top rule (Book.TOP)
    head = Book.TOP.title,
    -- the hero plate (Joe 05:57Z "FLEX it", picked B + side banners 06:24Z):
    -- an engraved roundel in a laurel medallion, centred on the page axis,
    -- gilt arms springing from its sides, a banner hung from each carrying the figures.
    -- Art is 1:1 (tools/art/hero.py); boxes are render px.
    hero = { top = 182, cy = 298, arm = 222, banTop = 234, banW = 92, banH = 194, banL = 98, banR = 408,
        figTop = 263, figStep = 38, ribbon = 384, tag = 401 },
    -- the feats: a gallery of wells, four to a row, the name under each
    -- (up to two lines, centred: fit by structure, never "..."), the goal
    -- and lore on hover
    feats = { sub = 450, top = 474, x = 106, w = 97, h = 78, well = 40, name = 58, nameW = 90, line = 14 },
    right = { 594, 160, 992, 604, head = 22, rule = 30, first = 52, step = 21 },
    -- History: at most `rows` runs in the table, then the run-time strip
    -- (one stem per run) and its tiles, fixed to the card's foot
    hist = { rows = 8, sub = 388, top = 412, base = 468, x0 = 618, x1 = 968, tiles = 506, tileX = 610, tileW = 94, hint = 590 },
}
DG.PAGE = G

-- the right page's views, as tabs under its table (6g)
local TOPICS = { { key = "runs", name = "History" }, { key = "bosses", name = "Bosses" }, { key = "loot", name = "Loot" },
    { key = "with", name = "Party" } }
local RING = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\feat-ring"
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\"
-- hero-frame.tga (512 x 512): the shared pieces
local HF = { frame = { 0, 0, 256, 256 }, banner = { 256, 0, 92, 194 }, ribbon = { 0, 256, 208, 28 }, arch = { 0, 288, 404, 40 } }
-- hero-scenes-N.tga: 192 px cells, 5 x 2 per 1024 x 512 sheet, in this order
-- (tools/art/hero.py ORDER; never reorder)
local SCENES = { "scholomance", "stratholme", "brd", "diremaul", "deadmines", "zulfarrak", "wailing", "shadowfang", "ragefire",
    "blackfathom", "stockade", "gnomeregan", "kraul", "scarlet", "downs", "uldaman", "maraudon", "sunken", "lbrs",
    "dalaran", "forever", "thanes", "lordaeron", "excavation", "kroldok", "alcaz", "blackmaw", "shaper", "drowned" }
local SCENE = {}
for i, k in ipairs(SCENES) do SCENE[k] = i end
-- Forever's own, known by name before their IDs are seen
local BYNAME = { ["Hall of Thanes"] = "thanes", ["Ruins of Lordaeron"] = "lordaeron", ["Excavation Site: Wetlands"] = "excavation",
    ["Krol'dok Stronghold"] = "kroldok", ["Alcaz Prison"] = "alcaz", ["Blackmaw Hold"] = "blackmaw", ["Shaper's Terrace"] = "shaper",
    ["The Drowned City"] = "drowned" }
-- the ribbon's caption: what the place is, in plain words (style guide 1b)
DG.TAG = { scholomance = "The school of the dead", stratholme = "The burning city", brd = "The mountain forge",
    diremaul = "The ruined elven city", deadmines = "The outlaws' mine", zulfarrak = "The desert troll city",
    wailing = "The caves of bad dreams", shadowfang = "The cursed keep", ragefire = "The fire under the city",
    blackfathom = "The drowned temple", stockade = "The city jail", gnomeregan = "The fallen gnome city",
    kraul = "The thorn warrens", scarlet = "The zealots' abbey", downs = "The barrows of the dead",
    uldaman = "The buried vault", maraudon = "The crystal caves", sunken = "The sunken temple",
    lbrs = "The dragon spire", dalaran = "The city of mages", forever = "A deep of the Forever lands",
    thanes = "The hall of the dwarf lords", lordaeron = "The ruined capital", excavation = "The dig site",
    kroldok = "The ogre stronghold", alcaz = "The island prison", blackmaw = "The furbolg hold",
    shaper = "The terrace of giants", drowned = "The drowned troll city" }
function DG.HeroKey(o)
    local k = o and (BYNAME[o.name or ""] or o.art)
    if k == "ubrs" then k = "lbrs" end
    return SCENE[k] and k or "forever"
end
local function Cell(t, file, sw, sh, r, flip)
    t:SetTexture(ART .. file)
    local x0, x1 = r[1] / sw, (r[1] + r[3]) / sw
    if flip then x0, x1 = x1, x0 end
    t:SetTexCoord(x0, x1, r[2] / sh, (r[2] + r[4]) / sh)
end
local P            -- frames
local topic = "runs"

local function U() return DG.U end

---------------------------------------------------------------- a table card

-- Every card on these pages is the same cardstock: a raised sheet with the
-- printed double rule, as Book.Sheet draws it (Joe 23:30Z: one look).
local function Stock(parent)
    local c = { raised = Book.Raised(parent, "sheet"), print = Book.Frame(parent) }
    function c:Set(x0, y0, x1, y1)
        U().RaisedShown(self.raised, true)
        self.raised:Set(x0, y0, x1, y1)
        self.print:Set(x0, y0, x1 + 1, y1 + 1)
        self.print:SetShown(Book.RAISED.frame and true or false)
    end
    function c:Hide() U().RaisedShown(self.raised, false) self.print:SetShown(false) end
    return c
end

-- cols: { { head, x, align } }; a raised card that ends with its rows
local function Table(parent, cols, rows)
    local t = { card = Stock(parent), cols = cols, heads = {}, rows = {} }
    local top = CreateFrame("Frame", nil, parent) top:SetAllPoints(parent)
    for i = 1, #cols do t.heads[i] = LG.Head(top, 10, FADED) end
    t.rule = Book.Solid(top, "BORDER", BG.LINE, BG.LINEA)
    for r = 1, rows do
        local row = { band = Book.Solid(top, "BACKGROUND", BG.BAND, BG.BANDA), cells = {} }
        for c = 1, #cols do
            -- figures in roman, as the BG Matches table
            row.cells[c] = c == 1 and Book.Bold(Str(top, "friz", 13, INK)) or Str(top, "friz", 13, INK)
        end
        row.hot = LG.Hot(top, function() if row.tip then row.tip() return true end return false end)
        Book.Hover.Row(row.hot, { click = false })
        t.rows[r] = row
    end
    return t
end

-- data: list of rows, each { cells = { text, ... }, colors = { [c] = rgb }, faded, tip }
local function Fill(t, y0, data, max)
    local R = G.right
    local n = math.min(#data, max or #t.rows)
    local x0, x1 = R[1], R[3]
    local foot = R[4]
    t.card:Set(x0, y0, x1, foot)
    for c, col in ipairs(t.cols) do t.heads[c]:Set(col[1], col[2], y0 + R.head, col[3]) t.heads[c]:SetShown(true) end
    Book.Box(t.rule, x0 + 8, y0 + R.rule, x1 - 8, y0 + R.rule + 1) t.rule:Show()
    for i, row in ipairs(t.rows) do
        local e = i <= n and data[i]
        if e then
            local y = y0 + R.first + (i - 1) * R.step
            Book.Box(row.band, x0 + 6, y - 16, x1 - 6, y + 5) row.band:SetShown(i % 2 == 1)
            for c, fs in ipairs(row.cells) do
                local col = t.cols[c]
                Set(fs, e.cells[c] or "")
                if col[4] and Wpx(fs) > col[4] then
                    local cut = e.cells[c]
                    while #cut > 1 and Wpx(fs) > col[4] do cut = cut:sub(1, -2) Set(fs, cut .. "\226\128\166") end
                end
                Book.Color(fs, (e.colors and e.colors[c]) or (e.faded and FADED) or INK)
                Put(fs, col[2], y, col[3])
                if c == 1 then LG.Show(fs, true) else fs:Show() end
                Book.HoverName(fs, e.who and e.who[c], row.hot)    -- a name in class ink can be hovered (1c)
            end
            row.tip = e.tip
            Book.Box(row.hot, x0 + 6, y - 16, x1 - 6, y + 5) row.hot:SetShown(e.tip ~= nil)
        else
            row.band:Hide() row.hot:Hide() row.tip = nil
            for c, fs in ipairs(row.cells) do if c == 1 then LG.Show(fs, false) else fs:Hide() end end
        end
    end
    return foot
end

local function Hide(t)
    t.card:Hide()
    for _, h in ipairs(t.heads) do h:SetShown(false) end
    t.rule:Hide()
    for _, row in ipairs(t.rows) do
        row.band:Hide() row.hot:Hide()
        for c, fs in ipairs(row.cells) do if c == 1 then LG.Show(fs, false) else fs:Hide() end end
    end
end

---------------------------------------------------------------- build

function DG.BuildPage(L, R, foot)
    P = {}
    DG._page = P     -- for tests and mocks (a run row's hover)
    local DL = CreateFrame("Frame", nil, L) DL:SetAllPoints(L)
    local DR = CreateFrame("Frame", nil, R) DR:SetAllPoints(R)
    P.DL, P.DR = DL, DR
    P.head = BG.Head(DL, CX, G.head)
    -- the hero plate: rod, banners, roundel, medallion, ribbon (drawn in that order)
    P.hero = { rod = Book.Tex(DL, "ARTWORK", 0), banL = Book.Tex(DL, "ARTWORK", 1), banR = Book.Tex(DL, "ARTWORK", 1),
        scene = Book.Tex(DL, "ARTWORK", 2), frame = Book.Tex(DL, "ARTWORK", 3), ribbon = Book.Tex(DL, "ARTWORK", 4) }
    local over = CreateFrame("Frame", nil, DL) over:SetAllPoints(DL) over:SetFrameLevel(DL:GetFrameLevel() + 2)
    P.hero.tag = Str(over, "gari", 13, INK)
    P.hero.tag:SetTextColor(0.98, 0.91, 0.77)   -- paper-light on the rubric ribbon
    P.hero.hot = LG.Hot(DL, function() if P.hero.tip then return P.hero.tip() end return false end)
    Book.Hover.Mark(P.hero.hot, over, { at = function() return CX, G.hero.cy, 84 end })
    P.figs = {}
    for i = 1, 8 do P.figs[i] = { label = LG.Head(over, 9, FADED), value = Book.Bold(Str(over, "garb", 16, INK)) } end
    -- before a first run: one quiet line on each banner, as the BG not-yet cards
    P.hero.none = { Str(over, "gari", 14, FADED), Str(over, "gari", 14, FADED) }
    P.note = Str(DL, "gari", 15, FADED)
    -- the feats: small printed cards, read-only (6h: flat, so not clickable);
    -- the lore on hover
    P.featSub = LG.Sub(DL)
    P.featBox = Stock(DL)
    P.feats = {}
    for i = 1, 8 do
        local c = { ring = Book.Tex(DL, "ARTWORK", 1), mark = Book.Tex(DL, "ARTWORK", 2), name = Book.Bold(Str(DL, "friz", 12, INK)),
            name2 = Book.Bold(Str(DL, "friz", 12, INK)) }
        c.hot = LG.Hot(DL, function() if c.f then return c.tip() end return false end)
        Book.Hover.Mark(c.hot, DL, { at = function() return c.cx, c.cy, G.feats.well / 2 + 2 end })
        P.feats[i] = c
    end
    -- right: one table card, its views as tabs hung from its foot (6g)
    P.rhead = BG.Head(DR, RCX, G.head)
    local R2 = G.right
    P.runs = Table(DR, { { "DATE", R2[1] + 14, "l" }, { "TIME", 720, "r" }, { "BOSSES", 782, "r" }, { "DEATHS", 842, "r" },
        { "WIPES", 896, "r" }, { "GOLD", R2[3] - 14, "r" } }, 19)
    P.bosses = Table(DR, { { "BOSS", R2[1] + 14, "l" }, { "KILLS", 858, "r" }, { "WIPES", 916, "r" }, { "FASTEST", R2[3] - 14, "r" } }, 20)
    -- ROLL sits 10 px clear of YOURS, and WON BY narrows to stay clear of
    -- the widest roll, "greed 100" (3.9.0-test14: the heads touched)
    DG.LOOTCOLS = { { "ITEM", R2[1] + 14, "l", 136 }, { "WON BY", 754, "l", 100 }, { "ROLL", 924, "r" }, { "YOURS", R2[3] - 14, "r" } }
    P.loot = Table(DR, DG.LOOTCOLS, 19)
    P.with = Table(DR, { { "NAME", R2[1] + 14, "l" }, { "GUILD", 786, "l" }, { "RUNS HERE", R2[3] - 14, "r" } }, 19)
    -- History's run-time strip and tiles
    local over = CreateFrame("Frame", nil, DR) over:SetAllPoints(DR) over:SetFrameLevel(DR:GetFrameLevel() + 3)
    P.strip = { sub = LG.Sub(over), base = Book.Solid(over, "ARTWORK", FADED, 0.5), avg = Book.Solid(over, "ARTWORK", INK, 0.35),
        avgL = Str(over, "friz", 11, FADED), best = Str(over, "friz", 11, RUBRIC), stems = {}, dots = {}, tiles = {} }
    for i = 1, 40 do
        P.strip.stems[i] = Book.Solid(over, "ARTWORK", FADED, 0.55)
        P.strip.dots[i] = Book.Solid(over, "ARTWORK", INK, 1, 2)
    end
    for i = 1, 4 do P.strip.tiles[i] = { label = LG.Head(over, 10, FADED), value = Book.Bold(Str(over, "garb", 18, INK)) } end
    -- Loot: your rolls here, under the table (Joe 00:05Z)
    P.rollsHere = { sub = LG.Sub(over), tiles = {}, line = Str(over, "gari", 14, INK), name = Book.Bold(Str(over, "friz", 13, INK)),
        rulers = {}, scale = {} }
    for i = 1, 2 do P.rollsHere.tiles[i] = { label = LG.Head(over, 10, FADED), value = Book.Bold(Str(over, "garb", 18, INK)) } end
    -- a ruler per kind: every roll a dot on 1..100 (won in rubric), the
    -- average a rubric rule across it
    for i = 1, 2 do
        local ru = { label = Book.Bold(Str(over, "friz", 13, INK)), track = Book.Solid(over, "ARTWORK", BG.TRACK, BG.TRACKA, 1),
            edge = Book.Solid(over, "ARTWORK", FADED, 0.5), avg = Book.Solid(over, "ARTWORK", RUBRIC, 1, 2),
            mid = Book.Solid(over, "ARTWORK", INK, 1, 3),
            avgL = Book.Bold(Str(over, "friz", 11, RUBRIC)), what = Str(over, "gari", 13, FADED), won = Str(over, "gari", 13, FADED),
            dots = {}, holes = {} }
        ru.pair = { { label = LG.Head(over, 10, FADED), value = Book.Bold(Str(over, "friz", 13, INK)) },
            { label = LG.Head(over, 10, FADED), value = Book.Bold(Str(over, "friz", 13, INK)) } }
        ru.hot = LG.Hot(over, function()
            if not ru.t then return false end
            LG.Tip(ru.name .. " rolls here")
            LG.Tip("The bar fills to your average; the tick is 50.", 0.8, 0.8, 0.8, true)
            LG.Tip("Each mark under it is one roll: green you won, red you lost.", 0.8, 0.8, 0.8, true)
            LG.Tip("Cruellest loss: your highest roll that still lost. Luckiest win: your lowest roll that still won.", 0.8, 0.8, 0.8, true)
            return true
        end)
        Book.Hover.Row(ru.hot, { click = false })
        for k = 1, 40 do
            ru.dots[k] = Book.Solid(over, "ARTWORK", INK, 1, 3)
            ru.holes[k] = Book.Solid(over, "ARTWORK", BG.TRACK, 1, 5)   -- a loss: a thin ink ring
        end
        P.rollsHere.rulers[i] = ru
    end
    for i = 1, 3 do P.rollsHere.scale[i] = Str(over, "friz", 10, FADED) end
    P.rnone = Str(DR, "gari", 15, FADED)
    P.hint = Str(DR, "gari", 13, FADED)
    local fake = setmetatable({ frame = DR, parent = DR, buttons = {} }, getmetatable(foot))
    P.tabs = fake:Switch(function(i)
        local key = TOPICS[i].key
        if topic == key then return end
        topic = key
        Book.Sound("view")
        ns.Chron.Render()
    end, nil, #TOPICS)
    P.tabs.at, P.tabs.k = { RCX, R2[4], DR, R2[1] }, 0.7   -- the row starts 16 px in from the card's left (card-tabs)
    P.tabs.frame.btabs = nil
    -- hanging tabs: their art is their labels' box (the spacing check)
    for _, h in pairs(P.tabs.halves) do h.btab = true end
    DL:Hide() DR:Hide()
    return DL, DR
end

---------------------------------------------------------------- what's on them

-- figures: label + value, side by side
local function Fig(f, label, value, x, y, col)
    f.label:Set(label:upper(), x, y, "l")
    f.label:SetShown(true)
    Set(f.value, value or "\226\128\147") Book.Color(f.value, value and (col or INK) or FADED)
    Put(f.value, x, y + 22, "l") LG.Show(f.value, true)
end
local function NoFig(f) f.label:SetShown(false) LG.Show(f.value, false) end

-- Text over two lines at most, split between words to fit width px.
local function Wrap(a, b, text, x, y, width)
    local words, line, rest = {}, "", nil
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    for i, w in ipairs(words) do
        local try = line == "" and w or (line .. " " .. w)
        Set(a, try)
        if Wpx(a) > width and line ~= "" then rest = table.concat(words, " ", i) break end
        line = try
    end
    Set(a, line) Put(a, x, y, "l") a:Show()
    if rest then
        Set(b, rest)
        -- never past the margin: a third line's worth is cut
        while Wpx(b) > width and rest:find(" ") do
            rest = rest:gsub("%s*%S+$", "")
            Set(b, rest .. "\226\128\166")
        end
        Put(b, x, y + 18, "l") b:Show()
    else
        b:Hide()
    end
    return rest ~= nil
end

local function Pct(won, n) return n > 0 and (math.floor(won / n * 100 + 0.5) .. "%") or "none" end

-- Everything about one dungeon from its merged runs.
local function Look(o)
    local u = U()
    local info = ns.DungeonLore and ns.DungeonLore.Adopt(o.id, o.name)
    local v = { bosses = {}, drops = {}, mates = {}, slain = 0, main = 0, flawless = 0 }
    -- bosses: the dungeon's own in order, its side fights (Forever's extra
    -- rares: listed, not counted in "N of M"), then any it doesn't know.
    -- Fold shortened ENCOUNTER_END names (e.g. "Kirtonos" -> "Kirtonos the Herald").
    local Canon = ns.DungeonLore and ns.DungeonLore.CanonicalBoss
    local bKills, bWipes, bFast = {}, {}, {}
    for b, n in pairs(o.bosses or {}) do
        local cb = Canon and Canon(o.id, o.name, b) or b
        bKills[cb] = (bKills[cb] or 0) + n
    end
    for b, n in pairs(o.bwipes or {}) do
        local cb = Canon and Canon(o.id, o.name, b) or b
        bWipes[cb] = (bWipes[cb] or 0) + n
    end
    for b, s in pairs(o.bfast or {}) do
        local cb = Canon and Canon(o.id, o.name, b) or b
        if not bFast[cb] or s < bFast[cb] then bFast[cb] = s end
    end
    local seen = {}
    for _, b in ipairs(info and info.bosses or {}) do
        v.bosses[#v.bosses + 1] = { name = b, n = bKills[b] or 0, wipes = bWipes[b] or 0, fast = bFast[b] }
        seen[b] = true
    end
    -- (the table holds 20: unkilled side fights are left off when they won't fit)
    local room = 20 - #v.bosses - #(info and info.extra or {}) >= 0
    for _, b in ipairs(info and info.extra or {}) do
        if not seen[b] and (room or (bKills[b] or 0) > 0) then
            v.bosses[#v.bosses + 1] = { name = b, n = bKills[b] or 0, wipes = bWipes[b] or 0, fast = bFast[b], extra = true }
            seen[b] = true
        end
    end
    for b, n in pairs(bKills) do
        if not seen[b] then v.bosses[#v.bosses + 1] = { name = b, n = n, wipes = bWipes[b] or 0, fast = bFast[b] } seen[b] = true end
    end
    for b, n in pairs(bWipes) do
        if not seen[b] and not bKills[b] then v.bosses[#v.bosses + 1] = { name = b, n = 0, wipes = n } end
    end
    v.main = 0
    for _, b in ipairs(v.bosses) do
        if not b.extra then
            v.main = v.main + 1
            if b.n > 0 then v.slain = v.slain + 1 end
        end
    end
    -- runs, drops, companions
    for _, run in ipairs(o.log) do
        if run.deaths == 0 and #(run.bosses or {}) > 0 then v.flawless = v.flawless + 1 end
        for _, d in ipairs(run.drops or {}) do v.drops[#v.drops + 1] = d if d.early then v.early = true end end
        for _, m in ipairs(run.party or {}) do
            local e = v.mates[m.name] or { name = m.name, class = m.class, guild = m.guild, n = 0 }
            e.n = e.n + 1
            v.mates[m.name] = e
        end
    end
    local ml = {}
    for _, e in pairs(v.mates) do ml[#ml + 1] = e end
    table.sort(ml, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    v.mateList = ml
    v.feats = ns.DungeonLore and ns.DungeonLore.Feats(o.id) or {}
    v.earned = 0
    for _, f in ipairs(v.feats) do
        local got = o.feats[f.key]
        if f.career then
            local ok, yes = pcall(f.career, DG.rec)
            got = ok and yes and { n = 1, career = true } or nil
        end
        f.got = got
        if got then v.earned = v.earned + 1 end
    end
    v.info = info
    return v
end

-- The 3.10 run clock: runs timed from the first fight to the last boss
-- (run.clk), or, until a dungeon has one, the older door-to-door times,
-- marked "~".
local function Timed(log)
    local new, old = {}, {}
    for _, run in ipairs(log or {}) do
        if run.len and run.len > 0 then
            local t = run.clk and new or old
            t[#t + 1] = run
        end
    end
    if #new > 0 then return new, "" end
    return old, (#old > 0 and "~" or "")
end
-- Does this run count for Fastest? (DungeonLore.Full: its kind, or what it was short of)
local function Full(o, run) return ns.DungeonLore.Full(o.id, o.name, run.bosses) end
DG.Timed, DG.Full = Timed, Full

local function RunTip(o, run)
    local u = U()
    LG.Tip(o.name .. D .. u.Day(run.t))
    LG.Tip(((run.estimated or not run.clk) and "about " or "") .. u.Dur(run.len) .. D .. u.Plural(#(run.bosses or {}), "boss", "bosses")
        .. (run.kills and (D .. u.Plural(run.kills, "mob") .. " slain") or ""), 0.8, 0.8, 0.8)
    if not o.raid and not run.open then
        local kind, short = Full(o, run)
        if not kind and short and #(run.bosses or {}) > 0 then
            LG.Tip("Not a full clear, so not timed for Fastest: " .. (#short <= 3 and (table.concat(short, ", ") .. " left alive.")
                or (#short .. " bosses left alive.")), 0.6, 0.6, 0.6, true)
        end
    end
    if run.open then LG.Tip("Not over yet: it closes half an hour after you leave, or at a reset.", 0.6, 0.6, 0.6, true) end
    if run.estimated then LG.Tip("Restored from an early test: its start and length are estimates.", 0.6, 0.6, 0.6, true)
    elseif run.early then LG.Tip("Saved by an early test: only its totals were kept.", 0.6, 0.6, 0.6, true)
    elseif run.journal then LG.Tip("From the Forever Dungeon Journal: timed from the first kill, without its wipes or loot.", 0.6, 0.6, 0.6, true)
    elseif not run.clk then LG.Tip("An older run, timed from the door: waiting and the walk out count.", 0.6, 0.6, 0.6, true) end
    -- the run's gold, coin and items apart (3.10: items at their vendor price)
    if run.goods and run.goods > 0 then
        GameTooltip:AddDoubleLine("Coin looted", u.Gold(run.coin or 0), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Items, at vendor price", u.Gold(run.goods), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    if run.party and #run.party > 0 then
        local names = {}
        for _, m in ipairs(run.party) do names[#names + 1] = u.ClassHex(m.class) .. (m.name:match("^[^%-]+")) .. "|r" end
        local raid = 0
        for _ in pairs(ns.Deeds.Roster(run.roster)) do raid = raid + 1 end
        LG.Tip("With " .. table.concat(names, ", ") .. (raid > 0 and (D .. raid .. " in the raid") or ""), 1, 1, 1, true)
    end
    for _, d in ipairs(run.drops or {}) do
        if d.me then LG.Tip("You won " .. u.ItemName(d.item) .. (d.roll and (" (" .. (d.kind or "") .. " " .. d.roll .. ")") or ""), 0.9, 0.82, 0.5) end
    end
    for _, k in ipairs(run.feats or {}) do
        for _, f in ipairs(ns.DungeonLore and ns.DungeonLore.Feats(o.id) or {}) do
            if f.key == k then LG.Tip("Feat: " .. f.name, 0.9, 0.82, 0.5) end
        end
    end
end

-- An item's rolls (Joe 23:30Z: "I kind of want to see what everyone else
-- rolled"): need before greed, highest first, the winner marked; passes last.
function DG.RollTip(d)
    local u = U()
    -- the game's own item tooltip first (Joe 23:54Z), then who rolled what
    local T = Book.Tip
    -- 3.10 (Joe's B): the game's item tooltip untouched, a gilt hairline, then the book's part
    DG.ItemTip(d.item)
    T.Rule()
    if d.boss then T.Note("Dropped by " .. d.boss) end
    local rows = {}
    for _, s in ipairs(d.all or {}) do
        local name, class, roll, kind = s:match("^([^;]*);([^;]*);([^;]*);([^;]*)$")
        if name then rows[#rows + 1] = { name = name, class = class ~= "" and class or nil, roll = tonumber(roll), kind = kind } end
    end
    if #rows == 0 then   -- older records: the winner's roll and yours
        if d.winner then rows[#rows + 1] = { name = d.winner, class = d.wclass, roll = d.wroll, kind = d.wkind, won = true } end
        if not d.me and d.kind then rows[#rows + 1] = { name = "You", roll = d.roll, kind = d.kind } end
    end
    local order = { need = 1, greed = 2, pass = 3 }
    table.sort(rows, function(a, b)
        local oa, ob = order[a.kind] or 4, order[b.kind] or 4
        if oa ~= ob then return oa < ob end
        return (a.roll or 0) > (b.roll or 0)
    end)
    if #rows > 0 then T.Head("Everyone's rolls") end
    local KIND = { need = "Need", greed = "Greed" }
    for _, e in ipairs(rows) do
        local won = e.won or (d.winner and e.name == d.winner)
        local what = e.kind == "pass" and "Passed" or ((KIND[e.kind] or e.kind or "") .. " " .. (e.roll or "?"))
        -- the winner's roll in gold with "Won" (was a bare ">" before the name)
        local c = won and T.HEAD or T.GREY
        GameTooltip:AddDoubleLine(u.ClassHex(e.class) .. (e.name:match("^[^%-]+") or e.name) .. "|r",
            what .. (won and "  \194\183  Won" or ""), 1, 1, 1, c[1], c[2], c[3])
    end
    return true
end

local function StripHide()
    local S = P.strip
    S.sub:SetShown(false) S.base:Hide() S.avg:Hide() S.avgL:Hide() S.best:Hide()
    for i = 1, #S.stems do S.stems[i]:Hide() S.dots[i]:Hide() end
    for _, t in ipairs(S.tiles) do NoFig(t) end
end

-- One stem per run, oldest on the left, its height its length; the fastest
-- in rubric with its time, the average a faint rule across.
local function Strip(o)
    local u, H, S = U(), G.hist, P.strip
    local runs, mark = Timed(o.log)
    table.sort(runs, function(a, b) return a.t < b.t end)
    while #runs > #S.stems do table.remove(runs, 1) end
    -- older door-to-door runs are left off once newer ones exist: say so, or the count looks wrong
    local left = false
    for _, run in ipairs(o.log) do if mark == "" and not run.clk and run.len and run.len > 0 then left = true end end
    S.sub:Set(left and "Run times (newer runs only)" or o.runs > #o.log and ("Run times (latest " .. #o.log .. ")") or "Run times", H.x0 - 10, H.sub, H.x1 + 10) S.sub:SetShown(true)
    Book.Box(S.base, H.x0, H.base, H.x1, H.base + 1) S.base:Show()
    local mx, sum, best = 0, 0, nil
    for _, run in ipairs(runs) do
        mx, sum = math.max(mx, run.len), sum + run.len
        if not o.raid and Full(o, run) and (not best or run.len < best.len) then best = run end
    end
    local h = H.base - H.top
    local step = #runs > 1 and math.min(72, (H.x1 - H.x0 - 100) / (#runs - 1)) or 0
    local x = H.x0 + 76      -- clear of the "average" label at the left end
    for i = 1, #S.stems do
        local run = runs[i]
        if run then
            local cx = x + (i - 1) * step
            local top = H.base - math.max(4, h * run.len / mx)
            Book.Box(S.stems[i], cx - 1, top, cx + 1, H.base) S.stems[i]:Show()
            Book.Box(S.dots[i], cx - 3, top - 3, cx + 3, top + 3) S.dots[i]:Show()
            local c = run == best and RUBRIC or INK
            S.dots[i]:SetColorTexture(c[1] / 255, c[2] / 255, c[3] / 255, 1)
            if run == best then Set(S.best, mark .. u.Dur(run.len)) Put(S.best, cx, H.base + 14, "m") S.best:Show() end
        else
            S.stems[i]:Hide() S.dots[i]:Hide()
        end
    end
    if #runs > 1 then
        local ay = H.base - h * (sum / #runs) / mx
        Book.Box(S.avg, H.x0, ay, H.x1, ay + 1) S.avg:Show()
        Set(S.avgL, "average") Put(S.avgL, H.x0, ay - 4, "l") S.avgL:Show()
    else
        S.avg:Hide() S.avgL:Hide()
    end
    local most, gold = 0, 0
    for _, run in ipairs(o.log) do most = math.max(most, #(run.bosses or {})) gold = gold + (run.gold or 0) end
    local slow
    for _, run in ipairs(runs) do if not slow or run.len > slow.len then slow = run end end
    local cells = { { "Fastest", best and (mark .. u.Dur(best.len)) }, { "Average", #runs > 0 and (mark .. u.Dur(sum / #runs)) },
        { "Slowest", slow and (mark .. u.Dur(slow.len)) }, { "Gold total", gold > 0 and u.Gold(gold) } }
    for i, t in ipairs(S.tiles) do Fig(t, cells[i][1], cells[i][2] or nil, H.tileX + (i - 1) * H.tileW, H.tiles) end
end

local function RollsHide()
    local K = P.rollsHere
    K.sub:SetShown(false) K.line:Hide() LG.Show(K.name, false)
    for _, t in ipairs(K.tiles) do NoFig(t) end
    for _, ru in ipairs(K.rulers) do
        LG.Show(ru.label, false) ru.track:Hide() ru.edge:Hide() ru.avg:Hide() ru.mid:Hide() ru.hot:Hide() ru.t = nil
        for _, p in ipairs(ru.pair) do p.label:SetShown(false) LG.Show(p.value, false) end LG.Show(ru.avgL, false) ru.what:Hide() ru.won:Hide()
        for k, d in ipairs(ru.dots) do d:Hide() ru.holes[k]:Hide() end
    end
    for _, fs in ipairs(K.scale) do fs:Hide() end
end

-- Your rolls in this dungeon, from its drops: need and greed apart, the
-- cruellest loss and luckiest win, and who beat you most here.
local function RollStats(v)
    local need, greed = { n = 0, sum = 0, won = 0 }, { n = 0, sum = 0, won = 0 }
    local cruel, lucky, rivals = nil, nil, {}
    for _, d in ipairs(v.drops) do
        -- a test12 run's drops are only the few that were kept: not counted
        local t = not d.early and (d.kind == "need" and need or d.kind == "greed" and greed) or nil
        if t and d.roll then
            t.n, t.sum = t.n + 1, t.sum + d.roll
            t.list = t.list or {}
            t.list[#t.list + 1] = { roll = d.roll, won = d.me }
            if d.me then
                t.won = t.won + 1
                -- the lowest roll that still won (need and greed apart: Joe,
                -- 00:17Z, "rolls on needs are a LOT more impactful")
                if not t.lucky or d.roll < t.lucky.roll then t.lucky = { roll = d.roll } end
                if not lucky or d.roll < lucky.roll then lucky = { roll = d.roll } end
            elseif d.wroll and d.wkind == d.kind then
                -- the highest roll that still lost
                if not t.cruel or d.roll > t.cruel.roll then t.cruel = { roll = d.roll, beat = d.wroll } end
                if not cruel or d.roll > cruel.roll then cruel = { roll = d.roll, beat = d.wroll } end
                if d.winner then
                    local e = rivals[d.winner] or { n = 0, class = d.wclass }
                    e.n = e.n + 1 rivals[d.winner] = e
                end
            end
        end
    end
    return { need = need, greed = greed, cruel = cruel, lucky = lucky, rivals = rivals,
        n = need.n + greed.n, won = need.won + greed.won, sum = need.sum + greed.sum }
end

local function RollsHere(v, st)
    local u, H, K = U(), G.hist, P.rollsHere
    local need, greed, cruel, lucky, rivals = st.need, st.greed, st.cruel, st.lucky, st.rivals
    local function Avg(t) return t.n > 0 and tostring(math.floor(t.sum / t.n + 0.5)) or nil end
    local function Of(t) return t.n > 0 and (t.won .. " of " .. t.n) or nil end
    K.sub:Set("Your rolls here", H.x0 - 10, H.sub, H.x1 + 10) K.sub:SetShown(true)
    -- the bars: Need over Greed, drawn as the Record's (filled to the
    -- average, the ink tick at 50), the average's figure over the fill's
    -- end; every roll a short mark under the bar (won in rubric)
    local x0, tx0, tx1 = H.tileX, H.tileX + 52, H.tileX + 244
    -- each bar's note ("100% won · 1 rolled") sits right of it, inside the
    -- margin: when a note is too wide, both bars end sooner (3.9.0-test14:
    -- the note ran to the page's edge)
    local notes = {}
    for i, t in ipairs({ need, greed }) do
        notes[i] = t.n > 0 and (Pct(t.won, t.n) .. " won" .. D .. t.n .. " rolled") or "no rolls yet"
        Set(K.rulers[i].what, notes[i])
        tx1 = math.min(tx1, H.x1 - 12 - math.ceil(Wpx(K.rulers[i].what)))
    end
    local function X(roll) return tx0 + 1 + (tx1 - tx0 - 2) * math.max(0, math.min(100, roll)) / 100 end
    for i, ru in ipairs(K.rulers) do
        local t, name = i == 1 and need or greed, i == 1 and "Need" or "Greed"
        local y = H.sub + 46 + (i - 1) * 60
        Set(ru.label, name) Put(ru.label, x0, y, "l") LG.Show(ru.label, true)
        ru.t, ru.name = t, name
        Book.Box(ru.hot, x0, y - 18, tx1, y + 8) ru.hot:Show()
        Book.Box(ru.edge, tx0, y - 11, tx1, y - 1) ru.edge:Show()
        Book.Box(ru.track, tx0 + 1, y - 10, tx1 - 1, y - 2) ru.track:Show()
        Book.Box(ru.mid, (tx0 + tx1) / 2, y - 14, (tx0 + tx1) / 2 + 1, y + 2) ru.mid:Show()
        local list = t.list or {}
        for k, d in ipairs(ru.dots) do
            local e = list[k]
            ru.holes[k]:Hide()
            if e then
                local cx = math.floor(X(e.roll) + 0.5)
                Book.Box(d, cx - 1, y + 2, cx + 1, y + 7)
                -- won in BG.GOOD green, lost in rubric (style guide 9.5)
                local c = e.won and { 34, 80, 26 } or RUBRIC
                d:SetColorTexture(c[1] / 255, c[2] / 255, c[3] / 255, 1) d:Show()
            else
                d:Hide()
            end
        end
        if t.n > 0 then
            local a = t.sum / t.n
            Book.Box(ru.avg, tx0 + 1, y - 10, X(a), y - 2) ru.avg:Show()
            Set(ru.avgL, "avg " .. math.floor(a + 0.5)) Put(ru.avgL, X(a), y - 15, "m") LG.Show(ru.avgL, true)
        else
            ru.avg:Hide() LG.Show(ru.avgL, false)
        end
        Set(ru.what, notes[i])
        -- centred on the bar's height
        Put(ru.what, tx1 + 12, y - 1, "l") ru.what:Show()
        ru.won:Hide()
        -- this kind's cruellest loss and luckiest win, under its bar: the
        -- loss from the left, the win ending on the margin (3.9.0-test14:
        -- "won on an 80" ran off the page; the roll alone, its meaning on
        -- the bar's hover)
        local pairs_ = { { "Cruellest loss", t.cruel and (t.cruel.roll .. " lost to " .. t.cruel.beat) },
            { "Luckiest win", t.lucky and tostring(t.lucky.roll) } }
        for k, p in ipairs(ru.pair) do
            local e = pairs_[k]
            Set(p.value, e[2] or "\226\128\147") Book.Color(p.value, e[2] and INK or FADED)
            if k == 1 then
                local w = p.label:Set(e[1]:upper(), x0, y + 26, "l")
                Put(p.value, x0 + (w or Wpx(p.label)) + 6, y + 26, "l")
            else
                Put(p.value, H.x1, y + 26, "r")
                p.label:Set(e[1]:upper(), H.x1 - Wpx(p.value) - 6, y + 26, "r")
            end
            p.label:SetShown(true) LG.Show(p.value, true)
        end
    end
    for _, fs in ipairs(K.scale) do fs:Hide() end
    for _, t in ipairs(K.tiles) do NoFig(t) end
    local top, tn
    for who, e in pairs(rivals) do if not top or e.n > tn.n then top, tn = who, e end end
    local y = H.sub + 46 + 60 + 26 + 34
    if top and tn.n >= 2 then
        Set(K.line, "Beat you most here:") Put(K.line, x0, y, "l") K.line:Show()
        Set(K.name, top:match("^[^%-]+") .. "  \194\183  " .. u.Times(tn.n)) Book.Color(K.name, Book.ClassInk(tn.class) or INK)
        Put(K.name, x0 + Wpx(K.line) + 8, y, "l") LG.Show(K.name, true)
        Book.HoverName(K.name, tn.class and Book.WhoIs(top:match("^[^%-]+"), tn.class, { key = top, guild = tn.guild }) or nil)
    else
        K.line:Hide() LG.Show(K.name, false)
    end
end

local function Right(o, v)
    local u = U()
    local R2 = G.right
    for _, t in ipairs({ P.runs, P.bosses, P.loot, P.with }) do Hide(t) end
    P.rnone:Hide() P.hint:Hide() StripHide() RollsHide()
    local function None(text) Set(P.rnone, text) Put(P.rnone, RCX, (R2[2] + R2[4]) / 2, "m") P.rnone:Show() end
    -- an empty view keeps its card, so the tabs never move
    local function Empty(t, text) Fill(t, R2[2], {}) None(text) end
    if topic == "runs" then
        local since
        for _, run in ipairs(o.log) do if not since or run.t < since then since = run.t end end
        local what = u.Plural(#o.log, o.raid and "night" or "run")
        P.rhead:Set("Run History", since and ((o.runs > #o.log and ("latest " .. what .. " of " .. o.runs .. ", since ") or (what .. " since ")) .. u.Day(since)) or nil)
        local data = {}
        for _, run in ipairs(o.log) do
            -- a restored run's time is an estimate ("~"); an early or restored
            -- run may not know its deaths or wipes
            local unsure = run.early or run.estimated or run.journal
            data[#data + 1] = { cells = { u.Day(run.t), ((run.estimated or not run.clk) and "~" or "") .. u.Dur(run.len), tostring(#(run.bosses or {})),
                run.deaths and tostring(run.deaths) or (unsure and "\226\128\147" or "0"),
                run.wipes and tostring(run.wipes) or (unsure and "\226\128\147" or "0"), run.gold and u.Gold(run.gold) or "\226\128\147" }, tip = function() RunTip(o, run) end }
        end
        if #data == 0 then Empty(P.runs, "No runs here yet.") else
            Fill(P.runs, R2[2], data, G.hist.rows)
            Strip(o)
            local est = false
            local door = false
            for _, run in ipairs(o.log) do
                if run.estimated then est = true end
                if not run.clk then door = true end
            end
            -- "~" alone means nothing to a newcomer (art director): say it
            Set(P.hint, est and "~ about: an early run, its time restored. Hover a run for more."
                or door and "~ older runs, timed from the door. Hover a run for more."
                or #data > G.hist.rows and ("The latest " .. G.hist.rows .. " runs. Hover one for its party, loot and feats.")
                or "Hover a run for its party, loot and feats.")
            Put(P.hint, R2[1] + 14, G.hist.hint, "l") P.hint:Show()
        end
    elseif topic == "bosses" then
        P.rhead:Set("The Bosses", v.slain .. " of " .. v.main .. " slain")
        local data = {}
        for _, b in ipairs(v.bosses) do
            local none = "\226\128\147"   -- the en dash the figures use (D7)
            data[#data + 1] = { cells = { b.name, b.n > 0 and tostring(b.n) or none, b.wipes > 0 and tostring(b.wipes) or none,
                b.fast and u.Clock(b.fast) or none }, faded = b.n == 0 }
        end
        if #data == 0 then Empty(P.bosses, "No bosses known here.") else Fill(P.bosses, R2[2], data) end
    elseif topic == "loot" then
        local r = RollStats(v)
        P.rhead:Set("The Loot", r.n > 0 and (u.Plural(r.n, "roll") .. " here" .. D .. "won " .. Pct(r.won, r.n) .. D .. "average "
            .. math.floor(r.sum / r.n + 0.5)) or (u.Plural(#v.drops, "drop") .. (v.early and " kept" or " seen")))
        local data = {}
        for _, d in ipairs(v.drops) do
            -- the full name in class ink, as the BG pages (realm dropped)
            local who = d.me and "you" or (d.winner and d.winner:match("^[^%-]+")) or "nobody"
            local yours = d.kind == "pass" and "passed" or (d.roll and tostring(d.roll)) or "\226\128\147"
            data[#data + 1] = { cells = { u.ItemName(d.item), who, d.wroll and ((d.wkind or "") .. " " .. d.wroll) or "\226\128\147", yours },
                colors = { [1] = DG.QUALITY[d.q] or INK, [2] = d.me and RUBRIC or (Book.ClassInk(d.wclass) or INK),
                    [4] = (d.kind == "pass" or not d.roll) and FADED or INK },
                who = { [2] = (not d.me and d.winner and d.wclass) and Book.WhoIs(who, d.wclass, { key = d.winner }) or nil },
                tip = function() DG.RollTip(d) end }
        end
        if #data == 0 then Empty(P.loot, "Nothing rolled for here yet.") else
            Fill(P.loot, R2[2], data, G.hist.rows)
            -- an early run's few kept drops say nothing about your luck here
            if r.n > 0 or not v.early then RollsHere(v, r) end
            Set(P.hint, v.early and "An early run: only the rolls you won and your closest loss were kept."
                or "Hover an item for everyone's rolls.") Put(P.hint, R2[1] + 14, G.hist.hint, "l") P.hint:Show()
        end
    elseif topic == "with" then
        P.rhead:Set("The Party", #v.mateList > 0 and ("who you ran " .. o.name .. " with") or nil)
        local data = {}
        for _, m in ipairs(v.mateList) do
            data[#data + 1] = { cells = { m.name:match("^[^%-]+"), m.guild and ("<" .. m.guild .. ">") or "", tostring(m.n) },
                colors = { [1] = Book.ClassInk(m.class) or INK, [2] = FADED },
                who = { [1] = m.class and Book.WhoIs(m.name:match("^[^%-]+"), m.class, { key = m.name, guild = m.guild }) or nil } }
        end
        if #data == 0 then Empty(P.with, "Your party is written down with each run.") else Fill(P.with, R2[2], data) end
    end
    local names, chosen = {}, 1
    for i, tp in ipairs(TOPICS) do names[i] = tp.name if tp.key == topic then chosen = i end end
    P.tabs:Set(names, chosen)
    P.tabs.frame:Show()
end

-- The feats: two columns of small printed cards.
-- each feat's mark in its well (feat-marks.tga: 64 px cells, earned row
-- tinted, unearned row a faint outline): slay one foe, the final foe, a set
-- in one run, against the clock, every wing over time, a clean sweep, no
-- deaths, and the place's own story
local MARKS = { slay = 0, crown = 1, set = 2, clock = 3, wings = 4, sweep = 5, shield = 6, story = 7 }
DG.FEATMARK = { sweep = "sweep", untouched = "shield", wings = "wings", ysida = "clock", emperor60 = "clock",
    fanglords = "set", whitemane = "set", bar = "set", barov = "set", faculty = "set", city = "set", loosemagic = "set", seven = "set",
    vancleef = "crown", emperor = "crown", drakkisath = "crown", hakkar = "crown", thermaplugg = "crown", archaedas = "crown",
    amnennar = "crown", theradras = "crown", arugal = "crown", akumai = "crown", charlga = "crown", naralex = "crown",
    taragaman = "crown", riot = "crown", kirtonos = "slay", shade = "crown", rend = "crown",
    tribute = "story", postmaster = "story", ring = "story", gong = "story", statues = "story", cookie = "story", stairs = "story" }
local function Mark(t, f)
    local k = MARKS[DG.FEATMARK[f.key] or "slay"] or 0
    t:SetTexture(ART .. "feat-marks")
    t:SetTexCoord(k * 64 / 512, (k + 1) * 64 / 512, f.got and 0 or 0.5, f.got and 0.5 or 1)
end

-- A name on one line if it fits, else split in two between the words
-- where the longer line is shortest (fs measures; it is left holding line 1).
function DG.SplitName(fs, text, width)
    Set(fs, text)
    if Wpx(fs) <= width then return text, nil end
    local words = {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    local best, bw
    for k = 1, #words - 1 do
        local a, b = table.concat(words, " ", 1, k), table.concat(words, " ", k + 1)
        Set(fs, a) local wa = Wpx(fs)
        Set(fs, b) local wb = Wpx(fs)
        local m = math.max(wa, wb)
        if not bw or m < bw then best, bw = k, m end
    end
    if not best then Set(fs, text) return text, nil end
    local a = table.concat(words, " ", 1, best)
    Set(fs, a)
    return a, table.concat(words, " ", best + 1), bw
end

-- The feats: a gallery of wells, four to a row, each name under its well.
local function Feats(o, v)
    local u = U()
    local F = G.feats
    P.featSub:Set("Feats", 96, F.sub, 492) P.featSub:SetShown(#v.feats > 0)
    local n = math.min(#v.feats, #P.feats)
    local nrows = math.ceil(n / 4)
    if nrows > 0 then
        P.featBox:Set(F.x - 10, F.top - 8, F.x + 4 * F.w + 10, F.top + nrows * F.h + 8)
    else
        P.featBox:Hide()
    end
    for i, c in ipairs(P.feats) do
        local f = i <= n and v.feats[i]
        c.f = f
        if f then
            -- a short last row sits centred under the full one
            local row = math.floor((i - 1) / 4)
            local inRow = math.min(4, n - row * 4)
            local col = (i - 1) % 4
            local x0 = F.x + col * F.w + (4 - inRow) * F.w / 2
            local y0 = F.top + row * F.h
            local cx, r = x0 + F.w / 2, F.well / 2
            c.cx, c.cy = cx, y0 + 2 + r
            c.ring:SetTexture(RING) c.ring:SetTexCoord(f.got and 0.5 or 0, f.got and 1 or 0.5, 0, 1)
            Book.Box(c.ring, cx - r, y0 + 2, cx + r, y0 + 2 + F.well) c.ring:Show()
            Mark(c.mark, f)
            Book.Box(c.mark, cx - r + 4, y0 + 6, cx + r - 4, y0 + F.well - 2) c.mark:Show()
            -- the name: one line, or two split between words where the
            -- longer line is shortest, centred
            local line, rest = DG.SplitName(c.name, f.name, F.nameW)
            Set(c.name, line)
            local col_ = f.got and RUBRIC or FADED
            Book.Color(c.name, col_) Put(c.name, cx, y0 + F.name - (rest and 0 or 0), "m")
            LG.Show(c.name, f.got and true or false) if not f.got then c.name:Show() end
            if rest then
                Set(c.name2, rest) Book.Color(c.name2, col_) Put(c.name2, cx, y0 + F.name + F.line, "m")
                LG.Show(c.name2, f.got and true or false) if not f.got then c.name2:Show() end
            else
                LG.Show(c.name2, false)
            end
            c.tip = function()
                LG.Tip(f.name)
                if f.about then LG.Tip(f.about, 0.8, 0.8, 0.8, true) end
                LG.Tip(f.how, 1, 1, 1, true)
                if f.got and f.got.career then LG.Tip("Earned", 0.9, 0.82, 0.5)
                elseif f.got then LG.Tip("Earned " .. u.Times(f.got.n) .. D .. "first " .. u.Day(f.got.first), 0.9, 0.82, 0.5)
                else LG.Tip("Not earned yet", 0.6, 0.6, 0.6) end
                return true
            end
            Book.Box(c.hot, x0 + 2, y0, x0 + F.w - 2, y0 + F.h - 4) c.hot:Show()
        else
            c.ring:Hide() c.mark:Hide() LG.Show(c.name, false) LG.Show(c.name2, false) c.hot:Hide()
        end
    end
end

-- The hero plate and the figures on its banners (dashes until a first run).
local function Hero(o, figs)
    local H, h = G.hero, P.hero
    local key = DG.HeroKey(o)
    local i = SCENE[key] - 1
    local sheet, at = math.floor(i / 10) + 1, i % 10
    Cell(h.scene, "hero-scenes-" .. sheet, 1024, 512, { (at % 5) * 192, math.floor(at / 5) * 192, 192, 192 })
    Book.Box(h.scene, CX - 96, H.cy - 96, CX + 96, H.cy + 96) h.scene:Show()
    Cell(h.frame, "hero-frame", 512, 512, HF.frame)
    Book.Box(h.frame, CX - 128, H.cy - 128, CX + 128, H.cy + 128) h.frame:Show()
    Cell(h.rod, "hero-frame", 512, 512, HF.arch)    -- arms off the wreath; the ring's top half is the arch
    Book.Box(h.rod, CX - 202, H.arm - 14, CX + 202, H.arm + 26) h.rod:Show()
    Cell(h.banL, "hero-frame", 512, 512, HF.banner)
    Book.Box(h.banL, H.banL, H.banTop, H.banL + H.banW, H.banTop + H.banH) h.banL:Show()
    Cell(h.banR, "hero-frame", 512, 512, HF.banner, true)
    Book.Box(h.banR, H.banR, H.banTop, H.banR + H.banW, H.banTop + H.banH) h.banR:Show()
    Cell(h.ribbon, "hero-frame", 512, 512, HF.ribbon)
    Book.Box(h.ribbon, CX - 104, H.ribbon, CX + 104, H.ribbon + 28) h.ribbon:Show()
    for _, t in pairs({ h.scene, h.frame, h.rod, h.banL, h.banR, h.ribbon }) do t:SetBlendMode("BLEND") t:SetAlpha(1) end
    Set(h.tag, DG.TAG[key] or "") Put(h.tag, CX, H.tag, "m") h.tag:Show()
    local info = ns.DungeonLore and ns.DungeonLore.Adopt(o.id, o.name)
    h.tip = function()
        LG.Tip(o.name or "?")
        if info and info.place then LG.Tip(info.place, 0.8, 0.8, 0.8) end
        if info and info.levels then LG.Tip("Levels " .. info.levels, 0.8, 0.8, 0.8) end
        if not o.raid then DG.FastTip(o) end
        return true
    end
    Book.Box(h.hot, CX - 92, H.cy - 92, CX + 92, H.cy + 92) h.hot:Show()
    for k, n in ipairs(h.none) do
        if figs then n:Hide() else
            Set(n, "Not run yet") Put(n, (k == 1 and H.banL or H.banR) + H.banW / 2, H.figTop + 1.5 * H.figStep + 6, "m") n:Show()
        end
    end
    for k, f in ipairs(P.figs) do
        local e = figs and figs[k]
        if e then
            local x = (k <= 4 and H.banL or H.banR) + H.banW / 2
            local y = H.figTop + ((k - 1) % 4) * H.figStep
            f.label:Set(e[1]:upper(), x, y, "m") f.label:SetShown(true)
            Set(f.value, e[2] or "\226\128\147") Book.Color(f.value, e[2] and INK or FADED)
            Put(f.value, x, y + 19, "m") LG.Show(f.value, true)
        else
            f.label:SetShown(false) LG.Show(f.value, false)
        end
    end
end

function DG.RenderPage(rec, o)
    local u = U()
    DG.rec = rec
    P.DL:Show() P.DR:Show()
    local v = Look(o)
    local info = v.info
    P.head:Set(o.name or "?", (info and info.place or "") .. (o.entered and (D .. u.Plural(o.runs, o.raid and "night" or "run")) or ""))
    if not o.entered then
        Hero(o, nil)
        P.note:Hide()
        Feats(o, v)
        -- the right page: nothing to show yet, and it says so plainly (Joe
        -- 23:30Z: a bare list of bosses said nothing)
        topic = "runs"
        Right(o, v)
        Hide(P.runs) P.hint:Hide() P.tabs.frame:Hide()
        P.rhead:Set("Run History", nil)
        local who = DG.state.who
        Set(P.rnone, "You haven't run " .. (o.name or "this dungeon") .. (who == "me" and " on this character yet." or " yet."))
        Put(P.rnone, RCX, 300, "m") P.rnone:Show()
        return
    end
    P.note:Hide()
    local r = o.rolls
    local rs = RollStats(v)
    local timed, mark = Timed(o.log)
    local slow
    for _, run in ipairs(timed) do if not slow or run.len > slow then slow = run.len end end
    local avg
    if (o.cn or 0) > 0 then avg = u.Dur(o.csecs / o.cn)
    elseif o.runs > 0 and o.secs > 0 then avg = "~" .. u.Dur(o.secs / o.runs) end
    -- wipes nobody counted (every run from the Dungeon Journal) aren't none
    local counted = o.wipes > 0 or #o.log == 0
    for _, run in ipairs(o.log) do if run.wipes then counted = true end end
    local figs = {
        { o.raid and "Nights" or "Runs", tostring(o.runs) }, { "Fastest", o.best and ((o.bestOld and "~" or "") .. u.Dur(o.best)) or nil },
        { "Average", avg }, { "Slowest", slow and (mark .. u.Dur(slow)) or nil },
        { "Flawless", tostring(v.flawless) }, { "Wipes", counted and tostring(o.wipes) or nil }, { "Deaths", tostring(o.deaths or 0) },
        { "Rolls won", rs.n > 0 and Pct(rs.won, rs.n) or nil },
    }
    Hero(o, figs)
    Feats(o, v)
    Right(o, v)
end

function DG.HidePage() if P then P.DL:Hide() P.DR:Hide() end end
function DG.Topic(key) topic = key or "runs" end
