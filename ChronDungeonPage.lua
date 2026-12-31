-- Warpath: a dungeon's own pages in the Dungeons tab (3.9.0; laid out afresh
-- in 3.10.5). The left page: its hero plate with the figures on banners, its
-- runs as a chart (ChronDungeonGraph.lua), its feats as a
-- row of seals, and a small drawing standing on the page's own engraving.
-- The right page is one table with its views as tabs (style guide 6g): Runs,
-- Bosses, Loot, Party. A raid's pages (ChronRaids.lua) borrow the plate, the
-- loot page and the tooltips. ChronDungeons.lua calls DG.DungeonPage.
local ADDON, ns = ...
local Book, LG, BG = ns.Book, ns.ChronLedger, ns.ChronBattle
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX
local D = " \194\183 "
local DG = ns.ChronDungeons
local U = DG.U
local DL = ns.DungeonLore

-- render px
local G = {
    -- the hero plate (Joe 05:57Z "FLEX it", picked B + side banners 06:24Z):
    -- an engraved roundel in a laurel medallion, centred on the page axis,
    -- gilt arms springing from its sides, a banner hung from each carrying the figures.
    -- Art is 1:1 (tools/art/hero.py); boxes are render px.
    hero = { top = 182, cy = 298, arm = 222, banTop = 234, banW = 92, banH = 194, banL = 98, banR = 408,
        figTop = 263, figStep = 38, ribbon = 384, tag = 401 },
    feats = { sub = 607, x = 116, x1 = 362, y = 635, r = 17, step = 46 },
    tail = { 396, 595, 490, 689 },
    right = { 590, 160, 996, 640, x0 = 596, x1 = 990, bar = 985, head = 182, top = 193, foot = 634 },
}
DG.PAGE = G

-- the right page's views; a raid has the same four under its own names
local DungeonFigs
local TOPICS = { "runs", "bosses", "loot", "with", "farm" }
local LABELS = { "Runs", "Bosses", "Loot", "Party" }
local FARMED = { "Runs", "Bosses", "Loot", "Party", "Farming" }      -- a dungeon you have farmed
local topic = "runs"
function DG.Topic(key) topic = key or "runs" end
function DG.TopicNow() return topic end

local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\"
-- hero-frame.tga (512 x 512): the shared pieces
local HF = { frame = { 0, 0, 256, 256 }, banner = { 256, 0, 92, 194 }, ribbon = { 0, 256, 208, 28 }, arch = { 0, 288, 404, 40 } }
-- hero-scenes-N.tga: 192 px cells, 5 x 2 per 1024 x 512 sheet, in this order
-- (tools/art/hero/scenes.py ORDER; never reorder). The last nine are the raids'.
local SCENES = { "scholomance", "stratholme", "brd", "diremaul", "deadmines", "zulfarrak", "wailing", "shadowfang", "ragefire",
    "blackfathom", "stockade", "gnomeregan", "kraul", "scarlet", "downs", "uldaman", "maraudon", "sunken", "lbrs",
    "dalaran", "forever", "thanes", "lordaeron", "excavation", "kroldok", "alcaz", "blackmaw", "shaper", "drowned",
    "hyjal", "barrow", "onyxia", "core", "blackwing", "zulgurub", "ruins", "temple", "naxxramas" }
local SCENE = {}
for i, k in ipairs(SCENES) do SCENE[k] = i end
-- Forever's own, known by name before their IDs are seen
local BYNAME = { ["Hall of Thanes"] = "thanes", ["Ruins of Lordaeron"] = "lordaeron", ["Excavation Site: Wetlands"] = "excavation",
    ["Krol'dok Stronghold"] = "kroldok", ["Alcaz Prison"] = "alcaz", ["Blackmaw Hold"] = "blackmaw", ["Shaper's Terrace"] = "shaper",
    ["The Shaper's Terrace"] = "shaper", ["The Drowned City"] = "drowned" }
-- the ribbon's caption: what the place is, in plain words (style guide 1b)
DG.TAG = { scholomance = "The school of the dead", stratholme = "The burning city", brd = "The mountain forge",
    diremaul = "The ruined elven city", deadmines = "The outlaws' mine", zulfarrak = "The desert troll city",
    wailing = "The caves of bad dreams", shadowfang = "The cursed keep", ragefire = "The fire under the city",
    blackfathom = "The drowned temple", stockade = "The city jail", gnomeregan = "The fallen gnome city",
    kraul = "The thorn warrens", scarlet = "The zealots' abbey", downs = "The barrows of the dead",
    uldaman = "The buried vault", maraudon = "The crystal caves", sunken = "The sunken temple",
    lbrs = "The dragon spire", ubrs = "The black dragons' court", dalaran = "The city of mages", forever = "A deep of the Forever lands",
    thanes = "The hall of the dwarf lords", lordaeron = "The ruined capital", excavation = "The dig site",
    kroldok = "The ogre stronghold", alcaz = "The island prison", blackmaw = "The furbolg hold",
    shaper = "The terrace of giants", drowned = "The drowned troll city",
    hyjal = "The world tree", barrow = "The sleepers' barrow", onyxia = "The broodmother's den", core = "The heart of fire",
    blackwing = "The black dragon's hall", zulgurub = "The blood god's city", ruins = "The fallen kingdom",
    temple = "The old god's prison", naxxramas = "The floating necropolis" }
function DG.HeroKey(o)
    local k = o and (BYNAME[o.name or ""] or o.art)
    if k == "ubrs" then k = "lbrs" end   -- one mountain, one scene; the ribbon says which half
    return SCENE[k] and k or "forever"
end
-- the small drawing at the page's foot: its own where one is drawn, else the
-- place's emblem from the contents (Claude's call)
local STILL = { scholomance = "still-scholomance", hyjal = "still-hyjal" }

---------------------------------------------------------------- shared with the raids' pages

local function Avg(t) return math.floor(t.sum / math.max(1, t.n) + 0.5) end

-- The hero plate and the figures on its banners. figs: eight { label, value },
-- the left banner's four first; nil before a first run. tip: the roundel's.
function DG.Hero(pen, o, figs, tip)
    local H, key = G.hero, DG.HeroKey(o)
    local i = SCENE[key] - 1
    local at = i % 10
    local function F(r, x0, y0, x1, y1, sub, flip)
        local a, b = r[1] / 512, (r[1] + r[3]) / 512
        if flip then a, b = b, a end
        pen:Pic(ART .. "hero-frame", x0, y0, x1, y1, { a, b, r[2] / 512, (r[2] + r[4]) / 512 }, { sub = sub })
    end
    F(HF.arch, CX - 202, H.arm - 14, CX + 202, H.arm + 26, 0)    -- arms off the wreath; the ring's top half is the arch
    F(HF.banner, H.banL, H.banTop, H.banL + H.banW, H.banTop + H.banH, 1)
    F(HF.banner, H.banR, H.banTop, H.banR + H.banW, H.banTop + H.banH, 1, true)
    pen:Pic(ART .. "hero-scenes-" .. (math.floor(i / 10) + 1), CX - 96, H.cy - 96, CX + 96, H.cy + 96,
        { (at % 5) * 192 / 1024, (at % 5 + 1) * 192 / 1024, math.floor(at / 5) * 192 / 512, (math.floor(at / 5) + 1) * 192 / 512 }, { sub = 2 })
    F(HF.frame, CX - 128, H.cy - 128, CX + 128, H.cy + 128, 3)
    F(HF.ribbon, CX - 104, H.ribbon, CX + 104, H.ribbon + 28, 4)
    pen:Text("gari", 13, U.CREAM, DG.TAG[o.art == "ubrs" and "ubrs" or key] or "", CX, H.tag, "m")
    pen:Mark(CX, H.cy, 84, tip)
    for k = 1, 8 do
        local x = (k <= 4 and H.banL or H.banR) + H.banW / 2
        local y = H.figTop + ((k - 1) % 4) * H.figStep
        local e = figs and figs[k]
        if e then
            if e.tip then pen:Row(x - 38, y - 12, x + 38, y + 24, e.tip) end
            pen:Cap(e[1], x, y, "m")
            pen:Text("garb", 16, e[2] and INK or FADED, e[2] or "\226\128\147", x, y + 19, "m")
        elseif not figs and k % 4 == 1 then
            pen:Text("gari", 14, FADED, o.raid and "Not yet" or "Not run yet", x, H.figTop + 1.5 * H.figStep + 6, "m")
        end
    end
end
function DG.Tail(pen, o)
    local t, art = G.tail, o.art or "forever"
    if STILL[art] then
        pen:Stand(ART .. STILL[art], ART .. STILL[art] .. "-mask", t[1], t[2], t[3], t[4])
    else
        local c = DG.CARD[art] or DG.CARD.forever
        if c then pen:Cell(c, t[1], t[2], t[3], t[4], { sub = 1, art = true }) end
    end
end

-- Names in class ink, each with its own hover, wrapped to x1; list: { name,
-- class, guild }. Returns the last line's baseline.
function DG.Names(pen, list, x0, y, x1, px, pitch, rows)
    local x, row = x0, 1
    for i, m in ipairs(list) do
        local t = U.Short(m.name) .. (i < #list and "," or "")
        local w = Book.Measure("friz", px, t)
        if x + w > x1 and x > x0 then
            if rows and row == rows then
                pen:Text("gari", px + 1, FADED, "and " .. (#list - i + 1) .. " more", x, y)
                return y
            end
            x, y, row = x0, y + pitch, row + 1
        end
        pen:Text("friz", px, Book.ClassInk(m.class) or INK, t, x, y, "l",
            { who = U.NameHover(m.full and { name = m.full, class = m.class, guild = m.guild } or m) })
        x = x + w + 5
    end
    return y
end

-- A right page's list: rows of h from y0 to y1, the bar in the sheet's margin
-- when there are more. draw(pen, i, x1).
function DG.Rows(pen, id, sig, n, h, draw, y0, y1)
    local R = G.right
    y0, y1 = y0 or R.top, y1 or R.foot
    y1 = y0 + math.floor((y1 - y0) / h) * h
    local over = n * h > y1 - y0
    local x1 = over and 976 or R.x1
    pen:List(id, sig, { R.x0, y0, x1, y1 }, n, h, function(p, i) draw(p, i, x1) end, R.bar)
    return over
end

---------------------------------------------------------------- tooltips

-- A drop's rolls: { name, class, roll, kind, won, me }, need before greed,
-- highest first, passes last.
local ORDER = { need = 1, greed = 2, pass = 3 }
local function Rolls(d)
    local rows = {}
    for _, s in ipairs(d.all or {}) do
        local name, class, roll, kind = s:match("^([^;]*);([^;]*);([^;]*);([^;]*)$")
        if name then
            rows[#rows + 1] = { name = name, class = class ~= "" and class or nil, roll = tonumber(roll), kind = kind,
                won = d.winner ~= nil and name == d.winner, me = ns.IsMe(name) or nil }
        end
    end
    if #rows == 0 then   -- older records: the winner's roll and yours
        if d.winner then rows[1] = { name = d.winner, class = d.wclass, roll = d.wroll, kind = d.wkind, won = true, me = d.me } end
        if not d.me and d.kind then rows[#rows + 1] = { name = "You", roll = d.roll, kind = d.kind, me = true } end
    end
    table.sort(rows, function(a, b)
        local oa, ob = ORDER[a.kind] or 4, ORDER[b.kind] or 4
        if oa ~= ob then return oa < ob end
        return (a.roll or 0) > (b.roll or 0)
    end)
    return rows
end
-- "2 greeded, 11 passed", of the rolls not named one by one
local function Rest(rows, from)
    local g, p = 0, 0
    for _, e in ipairs(rows) do
        if not e.won and (ORDER[e.kind] or 4) >= from then if e.kind == "greed" then g = g + 1 elseif e.kind == "pass" then p = p + 1 end end
    end
    if g > 0 and p > 0 then return g .. " greeded, " .. p .. " passed" end
    return g > 0 and (g .. " greeded") or p > 0 and (p .. " passed") or nil
end

-- A run's drops and the items called for /rolls in it (Deeds.OnCall), as one
-- list. A called one says so (called); again: the same boss's drop is there
-- too, won by someone who gave it up; wroll: the winner's roll.
local CallRows
function DG.Loot(run)
    if not run.calls then return run.drops or {} end
    local out, by = {}, {}
    for _, d in ipairs(run.drops or {}) do
        out[#out + 1] = d
        by[U.ItemName(d.item) .. (d.boss or "")] = true
    end
    local got = {}
    for _, c in ipairs(run.calls) do if c.n == 0 then got[c.item] = (got[c.item] or 0) + 1 end end
    for _, c in ipairs(run.calls) do if c.n > 0 or got[c.item] <= ns.Deeds.GIVEN then
        local e = { called = true, again = by[U.ItemName(c.item) .. (c.boss or "")] }
        for k, v in pairs(c) do e[k] = v end
        for _, r in ipairs(CallRows(c)) do if r.won then e.wroll = r.roll end end
        out[#out + 1] = e
    end end
    return out
end
-- What you took off a run's bosses with no roll for it (Deeds.lua, looted),
-- for a run where nothing was rolled for; nil: it wasn't being recorded.
function DG.Looted(run)
    if #DG.Loot(run) > 0 then return {}, true end      -- true: this run had rolls
    if not run.looted then return nil end
    local out = {}
    for i, e in ipairs(run.looted) do
        out[i] = { item = e.item, q = e.q, boss = e.boss, t = e.t, count = e.count, looted = true }
    end
    return out
end
local function Name(d) return U.ItemName(d.item) .. (d.count and " x" .. d.count or "") end
-- Its rolls, as they were ranked: { name, class, roll, top, ties, won, me }.
function CallRows(d)
    local rows = {}
    for _, s in ipairs(d.all or {}) do
        local name, class, roll, top, ties = s:match("^([^;]*);([^;]*);([^;]*);([^;]*);([^;]*)$")
        if name then
            rows[#rows + 1] = { name = name, class = class ~= "" and class or nil, roll = tonumber(roll), top = tonumber(top) or 100,
                ties = ties ~= "" and ties:gsub(",", ", ") or nil, won = name == d.winner, me = ns.IsMe(name) or nil }
        end
    end
    return rows
end
-- "96", "96 of 99" for another range, "83, then 40" after a tie
local function CallRoll(e)
    return (e.roll or "?") .. (e.top ~= 100 and " of " .. e.top or "") .. (e.ties and ", then " .. e.ties or "")
end
local UNKNOWN = "The game doesn't say who got it."
local function CallBars(d)
    local T, rows = Book.Tip, CallRows(d)
    if #rows == 0 then
        T.Rule()
        if d.winner then T.Fig("Handed out to", U.ClassHex(d.wclass) .. (d.me and "you" or U.Short(d.winner)) .. "|r") end
        T.Note(d.winner and "By the master looter, without a /roll." or "The master looter took it. If it was traded on, the game doesn't say to whom.")
        return
    end
    local show = {}
    for i = 1, math.min(8, #rows) do show[i] = rows[i] end
    for i = 9, #rows do if rows[i].me or rows[i].won then show[#show + 1] = rows[i] end end
    T.Rule()
    T.Head("/roll")
    for _, e in ipairs(show) do
        T.Bar(U.ClassHex(e.class) .. (e.me and "You" or U.Short(e.name)) .. "|r", (e.roll or 0) / e.top, CallRoll(e) .. (e.won and "  Won" or ""),
            e.won and T.HEAD or T.WHAT, T.WHAT, not e.won and T.BAR.rest or nil)
    end
    local more = (d.n or #rows) - #show
    if more > 0 then T.Note(more .. " more") end
    if not d.winner then T.Note(UNKNOWN) end
end

-- The rolls as bars, the winner's gold. Everyone who needed is named; when
-- nobody did, the four highest greeds; your own always; the rest counted.
local function RollBars(rows)
    local T, kind = Book.Tip, "greed"
    for _, e in ipairs(rows) do if e.kind == "need" then kind = "need" end end
    local top, out = {}, {}
    for _, e in ipairs(rows) do if e.kind == kind then top[#top + 1] = e end end
    if #top == 0 then return end
    local max = kind == "need" and 8 or 4
    local show = {}
    for i = 1, math.min(max, #top) do show[i] = top[i] end
    for i = max + 1, #top do if top[i].me or top[i].won then show[max] = top[i] end end
    T.Rule()
    T.Head(kind == "need" and "Need" or "Greed")
    for _, e in ipairs(show) do
        T.Bar(U.ClassHex(e.class) .. (e.me and "You" or U.Short(e.name)) .. "|r", (e.roll or 0) / 100, (e.roll or "?") .. (e.won and "  Won" or ""),
            e.won and T.HEAD or T.WHAT, T.WHAT, not e.won and T.BAR.rest or nil)
    end
    if #top > #show then out[1] = (#top - #show) .. " more" end
    local g, p, mine = 0, 0, nil
    for _, e in ipairs(rows) do
        if e.kind ~= kind and e.kind == "greed" then g = g + 1 elseif e.kind == "pass" then p = p + 1 end
        if e.me and e.kind ~= kind then mine = e.kind == "pass" and "You passed" or e.kind == "greed" and "You greeded, " .. (e.roll or "?") or nil end
    end
    if g > 0 then out[#out + 1] = g .. " greeded" end
    if p > 0 then out[#out + 1] = p .. " passed" end
    if mine then T.Note(mine) end
    if #out > 0 then T.Note(table.concat(out, ", ")) end
end

-- One item (Joe 23:30Z: "I kind of want to see what everyone else rolled"):
-- the game's own tooltip, a gilt hairline, where it fell, then who rolled
-- what. from: { place, day }; more: another figure of the page's.
function DG.RollTip(d, from, more)
    local T = Book.Tip
    DG.ItemTip(d.item)
    if d.boss or from or more then T.Rule() end
    if d.boss then T.Fig("Dropped by", d.boss) end
    if from then if from[2] ~= "" then T.Fig(from[1], from[2]) else T.Fig("Where", from[1]) end end
    if more then T.Fig(more[1], more[2]) end
    if d.called then CallBars(d) else RollBars(Rolls(d)) end
    return true
end

-- Everything a boss dropped (Joe, 2026-12-22): who won each piece, the other
-- need rolls, and how many greeded or passed.
local QC = { [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }
function DG.QualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
    return c and { c.r, c.g, c.b } or QC[q] or { 1, 1, 1 }
end
function DG.DropsTip(title, note, drops, o)
    local T = Book.Tip
    if o then T.Emblem(DG.PlaceEmblem(o)) end
    T.Title(title)
    if note then T.What((note:gsub("^%l", string.upper))) end
    if #drops > 0 then T.Rule() end
    for i, d in ipairs(drops) do
        if i > 8 then T.Note("and " .. (#drops - 8) .. " more") break end
        local c = DG.QualityColor(d.q)
        local rows = d.called and {} or Rolls(d)
        local who = d.looted and "you looted" or d.called and ((d.n or 0) > 0 and U.Plural(d.n, "roll") or "master looter") or "nobody"
        if d.winner or d.me then
            who = U.ClassHex(d.wclass) .. (d.me and "you" or U.Short(d.winner)) .. "|r" .. (d.wroll and not d.called and (", " .. (d.wkind or "") .. " " .. d.wroll) or "")
        end
        local need = {}
        for _, e in ipairs(rows) do
            if e.kind == "need" and not e.won then need[#need + 1] = (e.me and "you" or U.Short(e.name)) .. " " .. (e.roll or "?") end
        end
        for i, e in ipairs(d.called and CallRows(d) or {}) do
            if e.won then who = who .. ", " .. CallRoll(e) end
            if (i <= 3 or e.me) and not e.won then need[#need + 1] = (e.me and "you" or U.Short(e.name)) .. " " .. CallRoll(e) end
        end
        GameTooltip:AddDoubleLine(Name(d), who, c[1], c[2], c[3], 0.95, 0.9, 0.8)
        if #need > 0 then LG.Tip("  " .. table.concat(need, ", "), 0.85, 0.82, 0.76, true) end
        local rest = Rest(rows, 2)
        if rest then T.Note("  " .. rest) end
    end
    return true
end
-- The drops of one boss among a run's or a night's (is(name): the boss's name
-- as the page has it), the best first.
function DG.DropsOf(drops, boss, is)
    local out = {}
    for _, d in ipairs(drops or {}) do if d.boss and is(d.boss) == boss then out[#out + 1] = d end end
    table.sort(out, function(a, b) return (a.q or 0) > (b.q or 0) end)
    return out
end

-- Does this run count for Fastest? (DungeonLore.Full: its kind, or what it was short of)
local function Full(o, run) return DL.Full(o.id, o.name, run.bosses) end
DG.Full = Full

-- One run or raid night; e: U.Runs' entry. hint: what a click does; fig: a
-- figure of the page's own, { label, value } (a chart's).
function DG.RunTip(e, hint, fig)
    local T, o, run = Book.Tip, e.o, e.run
    T.Emblem(DG.PlaceEmblem(o))
    T.Title(o.name or "?")
    T.What(T.When(e.t))
    local kind, short
    if run and not o.raid and not run.open then kind, short = Full(o, run) if kind then short = nil end end
    if run and run.open then T.Note("Not over yet")
    elseif kind then local name = DL.FullName(o.id, kind) T.Note(name:sub(1, 1):upper() .. name:sub(2)) end
    T.Rule()
    if fig then T.Fig(fig[1], fig[2], T.HEAD) end
    local len, mark = U.Time(o, run or e.line)
    if not (fig and fig[1] == "Time") then T.Fig("Time", (mark ~= "" and "about " or "") .. U.Dur(len), not fig and T.HEAD or nil) end
    T.Fig("Bosses", e.n)
    if run and short and #short > 0 and #short <= 2 and e.n > 0 then T.Fig("Left alive", table.concat(short, ", ")) end
    local deaths, wipes = e.deaths or run and run.deaths, run and run.wipes
    if (wipes or 0) > 0 then T.Fig("Wipes", wipes, T.DEATH) end
    if (deaths or 0) > 0 then T.Fig("Deaths", deaths, T.DEATH) end
    if e.farm then T.Note("A farm run: it counts in the totals, not in Fastest or the averages.", true) end
    if not run then
        T.Note("An older run: its figures are kept, not its party or loot.", true)
        if hint then T.Hint(hint) end
        return true
    end
    -- the run's gold, coin and items apart (3.10: items at their vendor price)
    if run.goods and run.goods > 0 then
        T.Fig("Coin looted", U.Gold(run.coin or 0))
        T.Fig("Items, at vendor price", U.Gold(run.goods))
    end
    if run.party and #run.party > 0 then
        local names, raid = {}, 0
        for i, m in ipairs(run.party) do if i <= 4 then names[i] = U.ClassHex(m.class) .. U.Short(m.name) .. "|r" end end
        for _ in pairs(ns.Deeds.Roster(run.roster)) do raid = raid + 1 end
        T.Fig("Party", table.concat(names, ", "))
        if raid > 0 then T.Fig("In the raid", raid) end
    end
    local feats = {}
    for _, k in ipairs(run.feats or {}) do
        for _, f in ipairs(DL.Feats(o.id)) do if f.key == k then feats[#feats + 1] = f.name end end
    end
    if #feats > 0 then T.Fig(#feats > 1 and "Feats" or "Feat", feats[1] .. (#feats > 1 and " and " .. (#feats - 1) .. " more" or ""), T.HEAD) end
    -- what the figures leave out, in one line
    local why = run.open and "It closes half an hour after you leave, or at a reset."
        or run.estimated and "Restored from an early test: its start and length are estimates."
        or run.early and "Saved by an early test: only its totals were kept."
        or run.journal and "From the Forever Dungeon Journal: timed from the first kill, without its wipes or loot."
        or not run.clk and "An older run, timed from the door: waiting and the walk out count."
        or not e.farm and short and #short > 0 and e.n > 0 and not o.raid and "Not a full clear, so not timed for Fastest." or nil
    if why then T.Note(why, true) end
    local won = {}
    for _, d in ipairs(run.drops or {}) do if d.me then won[#won + 1] = d end end
    if #won > 0 then
        table.sort(won, function(a, b) if (a.q or 0) ~= (b.q or 0) then return (a.q or 0) > (b.q or 0) end return (a.roll or 0) > (b.roll or 0) end)
        T.Rule()
        T.Fig("You won", U.Plural(#won, "drop"), nil, T.HEAD)
        T.List(won, 3, function(d) T.Fig(U.ItemName(d.item), d.roll and (d.kind or "") .. " " .. d.roll or " ", T.GREY, DG.QualityColor(d.q)) end)
    end
    local looted = DG.Looted(run) or {}
    if #looted > 0 then
        T.Rule()
        T.Fig("You looted", U.Plural(#looted, "item"), nil, T.HEAD)
        T.List(looted, 8, function(d) T.Fig(Name(d), d.boss, T.GREY, DG.QualityColor(d.q)) end)
    end
    if hint then T.Hint(hint) end
    return true
end

---------------------------------------------------------------- what's known of a dungeon

local function Pct(won, n) return n > 0 and (math.floor(won / n * 100 + 0.5) .. "%") or "none" end

-- A companion's whole name (Joe, 2026-12-22: the Party tab had first names
-- only). A run written before whole names were kept has the first name: it is
-- the one companion who has it, when there is just one.
local function WholeName(rec, m)
    if not rec.whole then
        rec.whole, rec.byFirst, rec.namesakes = {}, {}, {}
        local function First(name, full)
            local was = rec.byFirst[name]
            if was and was ~= full then rec.namesakes[name] = true end
            rec.byFirst[name] = full
        end
        for _, o in ipairs(rec.rows) do
            for _, run in ipairs(not o.raid and o.log or {}) do
                for _, p in ipairs(run.party or {}) do
                    if p.full then
                        rec.whole[p.full] = (rec.whole[p.full] or 0) + 1
                        First(p.name, p.full)
                    end
                end
            end
            -- a raid's roster has whole names too
            for _, run in ipairs(o.raid and o.log or {}) do
                for full in pairs(ns.Deeds.Roster(run.roster)) do
                    local name = full:match("^(%S+)%s+%S")
                    if name then First(name, full) end
                end
            end
        end
    end
    return m.full or not rec.namesakes[m.name] and rec.byFirst[m.name] or m.name
end
DG.WholeName = WholeName

-- Everything about one dungeon from its merged runs.
local function Look(rec, o)
    local info = DL.Adopt(o.id, o.name)
    local v = { info = info, bosses = {}, drops = {}, mates = {}, slain = 0, main = 0, flawless = 0, last = {}, log = {} }   -- log: its runs but the farms'
    -- bosses: the dungeon's own in order, its side fights (Forever's extra
    -- rares: listed, not counted in "N of M"), then any it doesn't know.
    -- Fold shortened ENCOUNTER_END names (e.g. "Kirtonos" -> "Kirtonos the Herald").
    local by = {}
    local function At(b)
        b = DL.CanonicalBoss(o.id, o.name, b)
        by[b] = by[b] or { name = b, n = 0, wipes = 0, deaths = 0 }
        return by[b]
    end
    for b, n in pairs(o.bosses or {}) do local e = At(b) e.n = e.n + n end
    for b, n in pairs(o.bwipes or {}) do local e = At(b) e.wipes = e.wipes + n v.wipes = true end
    for b, n in pairs(o.bdeaths or {}) do local e = At(b) e.deaths = e.deaths + n v.deaths = true end
    for b, s in pairs(o.bfast or {}) do local e = At(b) if not e.fast or s < e.fast then e.fast = s end v.fast = true end
    local seen = {}
    for _, b in ipairs(info and info.bosses or {}) do v.bosses[#v.bosses + 1] = by[b] or { name = b, n = 0, wipes = 0, deaths = 0 } seen[b] = true end
    local odd = {}
    for b, e in pairs(by) do
        local side = false
        for _, x in ipairs(info and info.extra or {}) do if x == b then side = true end end
        if not seen[b] and not side then odd[#odd + 1] = e end
    end
    table.sort(odd, function(a, b) return a.name < b.name end)
    for _, e in ipairs(odd) do v.bosses[#v.bosses + 1] = e end
    for _, e in ipairs(v.bosses) do v.main = v.main + 1 if e.n > 0 then v.slain = v.slain + 1 end end
    for _, b in ipairs(info and info.extra or {}) do
        if not seen[b] then local e = by[b] or { name = b, n = 0, wipes = 0, deaths = 0 } e.extra = true v.bosses[#v.bosses + 1] = e seen[b] = true end
    end
    -- runs, drops, companions
    for _, run in ipairs(o.log) do
        if not run.farm then v.log[#v.log + 1] = run end
        if not run.farm and run.deaths == 0 and #(run.bosses or {}) > 0 then v.flawless = v.flawless + 1 end
        for _, b in ipairs(U.Seen(o, run)) do v.last[b] = math.max(v.last[b] or 0, run.t) end
        for _, d in ipairs(DG.Loot(run)) do v.drops[#v.drops + 1] = { d = d, t = run.t } if d.early then v.early = true end end
        for _, m in ipairs(run.party or {}) do
            local name = WholeName(rec, m)
            local e = v.mates[name] or { name = name, first = m.name, class = m.class, guild = m.guild, n = 0, t = 0 }
            e.n, e.t = e.n + 1, math.max(e.t, run.t)
            v.mates[name] = e
        end
    end
    -- and the runs the log has let go: who you've met more than once
    for _, run in ipairs(o.older or {}) do
        for _, first in ipairs(run.party) do
            local name, m = WholeName(rec, { name = first }), rec.mates[first] or {}
            local e = v.mates[name] or { name = name, first = first, class = m.class, guild = m.guild, n = 0, t = 0 }
            e.n, e.t = e.n + 1, math.max(e.t, run.t)
            v.mates[name] = e
        end
    end
    v.mateList = {}
    for _, e in pairs(v.mates) do
        -- the totals know first names only: two who share one are counted by their runs
        local all = rec.mates[e.first]
        e.all = math.max(e.n, rec.namesakes[e.first] and (rec.whole[e.name] or 0) or all and all.n or 0)
        v.mateList[#v.mateList + 1] = e
    end
    v.company = #v.mateList         -- without your own characters
    for _, c in ipairs(o.own or {}) do
        if not v.mates[c.by.name] then v.mateList[#v.mateList + 1] = { name = c.by.name, class = c.by.class, n = c.n, all = c.by.all, t = c.t } end
    end
    table.sort(v.mateList, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        if a.all ~= b.all then return a.all > b.all end
        return a.name < b.name
    end)
    v.feats = DL.Feats(o.id) or {}
    for _, f in ipairs(v.feats) do
        local got = o.feats[f.key]
        if f.career then
            local ok, yes = pcall(f.career, rec)
            got = ok and yes and { n = 1, career = true } or nil
        end
        f.got = got
    end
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
DG.Timed = Timed

-- Your rolls here, from its drops ({ d, t }): need and greed apart (Joe,
-- 00:17Z, "rolls on needs are a LOT more impactful"), the highest roll that
-- lost, the lowest that won, and who beat you most.
local function RollStats(drops)
    local st = { need = { n = 0, sum = 0, won = 0 }, greed = { n = 0, sum = 0, won = 0 } }
    local rivals = {}
    for _, x in ipairs(drops) do
        local d = x.d
        -- a test12 run's drops are only the few that were kept: not counted
        local t = not d.early and st[d.kind == "need" and "need" or d.kind == "greed" and "greed" or ""] or nil
        if t and d.roll then
            t.n, t.sum = t.n + 1, t.sum + d.roll
            if d.me then
                t.won = t.won + 1
                if not st.lucky or d.roll < st.lucky.roll then st.lucky = d end
            elseif d.wroll and d.wkind == d.kind then
                if not st.cruel or d.roll > st.cruel.roll then st.cruel = d end
                if d.winner then
                    local e = rivals[d.winner] or { name = d.winner, n = 0, class = d.wclass }
                    e.n = e.n + 1
                    rivals[d.winner] = e
                end
            end
        end
    end
    for _, e in pairs(rivals) do if not st.rival or e.n > st.rival.n or (e.n == st.rival.n and e.name < st.rival.name) then st.rival = e end end
    st.n, st.won = st.need.n + st.greed.n, st.need.won + st.greed.won
    return st
end
DG.RollStats = RollStats

---------------------------------------------------------------- the left page

-- each feat's mark in its seal (feat-marks.tga: 64 px cells, earned row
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

local function Feats(pen, v)
    local F, n = G.feats, #v.feats
    if n == 0 then return end
    pen:Sub("Feats", 96, F.sub, 368)
    local step = n > 1 and math.min(F.step, (F.x1 - F.x) / (n - 1)) or F.step
    local r = math.min(F.r, step / 2 - 2)
    for i, f in ipairs(v.feats) do
        local x = F.x + (i - 1) * step
        pen:Pic(ART .. "feat-ring", x - r, F.y - r, x + r, F.y + r, { f.got and 0.5 or 0, f.got and 1 or 0.5, 0, 1 }, { sub = 1 })
        local often = f.got and not f.got.career and f.got.n > 1
        local k, q = MARKS[DG.FEATMARK[f.key] or "slay"] or 0, r * 14 / 18
        pen:Pic(ART .. "feat-marks", x - q, F.y - q, x + q, F.y + q, { k / 8, (k + 1) / 8, f.got and 0 or 0.5, f.got and 0.5 or 1 },
            { sub = 2, art = not often })     -- with a count, an opaque seal lies on it on purpose (S6)
        -- how often, on a small seal at its foot (once needs no number)
        if often then
            local q = math.max(9, Book.Measure("friz", 12, f.got.n) / 2 + 3)
            local tx, ty = x + r - 5, F.y + r - 7
            pen:Disc({ 64, 22, 8 }, 1, tx, ty, q, 3)
            pen:Disc({ 200, 150, 66 }, 1, tx, ty, q - 1, 4)
            pen:Disc({ 96, 20, 10 }, 1, tx, ty, q - 2.5, 5)
            pen:Text("friz", 12, { 250, 232, 196 }, f.got.n, tx, ty + 4, "m")
        end
        pen:Mark(x, F.y, r, function()
            local T = Book.Tip
            T.Emblem({ "feat-marks", k * 64, 0, k * 64 + 64, 64, 512, 128 })
            T.Title(f.name)
            T.What("Feat of " .. (v.info and v.info.name or "this dungeon"))
            T.Rule()
            GameTooltip:AddLine(f.how, 1, 1, 1, true)
            if f.about then T.Note(f.about, true) end
            T.Rule()
            if f.got and f.got.career then T.State("Earned", T.HEAD)
            elseif f.got then
                T.Fig("Earned", U.Times(f.got.n), T.HEAD)
                T.Fig("First", U.Day(f.got.first))
            else T.State("Not earned yet", T.GREY) end
            return true
        end)
    end
end

-- A boss here: how often it's down, and every drop of its, over all runs.
local function BossTip(o, v, b)
    local all, last = {}, v.last[b.name]
    for _, x in ipairs(v.drops) do all[#all + 1] = x.d end
    return DG.DropsTip(b.name, b.n > 0 and ("slain " .. U.Times(b.n) .. (last and (D .. "last " .. U.Day(last)) or "")) or "not slain yet",
        DG.DropsOf(all, b.name, function(n) return DL.CanonicalBoss(o.id, o.name, n) end), o)
end

---------------------------------------------------------------- the right page

-- Runs: every run with its time as a bar; one stands open under the list.
local function RunsView(pen, o)
    local list, R = U.Runs(o), G.right
    pen:Title("The Runs", #list > 0 and ((o.runs > #list and ("latest " .. #list .. " of " .. o.runs) or U.Plural(#list, "run"))
        .. (#list > 1 and D .. "click one to open it" or " since " .. U.Day(list[1].t))) or nil, RCX)
    if #list == 0 then U.Nothing(pen, RCX, 400, U.Untold(o, "runs")) return end
    local open, mx = list[1], 1
    for _, e in ipairs(list) do
        if e.t == DG.state.run then open = e end
        mx = math.max(mx, (U.Time(o, e.run or e.line)))
    end
    local cols = { { "Date", 608, "l", by = function(e) return e.t end, main = true },
        { "Time", 662, "l", by = function(e) return (U.Time(o, e.run or e.line)) end }, { "Bosses", 836, by = function(e) return e.n end },
        { "Deaths", 894, by = function(e) return e.deaths end }, { "Gold", 954, by = function(e) return e.gold end } }
    U.Heads(pen, R.head, 598, 988, cols, "runs")
    list = U.Sorted(list, cols, "runs")
    DG.Rows(pen, "runs", o.id .. DG.state.who .. U.SortSig("runs"), #list, 23, function(p, i, x1)
        local e = list[i]
        local on = e == open
        local c = on and U.CREAM or INK
        if on then p:Bar(R.x0, 0, x1, 23, 0.9) elseif i % 2 == 1 then p:Band(R.x0, 0, x1, 23) end
        p:Row(R.x0, 0, x1, 23, function() return DG.RunTip(e, not on and "Click to open the run" or nil) end, not on and function() DG.Night(e.t) end or nil)
        local len, mark = U.Time(o, e.run or e.line)
        p:Text("friz", 13, on and c or RUBRIC, U.Day(e.t), 608, 16)
        p:Gauge(662, 722, 7, 9, len / mx, on and U.CREAM or RUBRIC)
        U.Num(p, mark .. U.Dur(len), 782, 16, c)
        U.Num(p, e.n, 836, 16, c)
        if e.deaths then U.Num(p, e.deaths, 894, 16, on and c or U.Bad(e.deaths)) end
        if e.gold then U.Num(p, U.Gold(e.gold), 954, 16, c) end
        if e.farm then p:Coin(795, 11.5, 4.5) end
        if not on then p:Go(972, 16) end
    end, R.top, R.top + 6 * 23)
    -- the open run
    local run, y = open.run, 362
    pen:Sub("The run of " .. U.Day(open.t), 608, y, 978)
    if not run then
        pen:Text("gari", 14, FADED, "An older run: its figures are kept, not its party or loot.", 612, y + 23)
        return
    end
    local note = run.open and "not over yet" or open.farm and "a farm run" or (not o.bestOld and o.best and Full(o, run) and U.Time(o, run) == o.best and "fastest full clear") or nil
    local nw = note and pen:Text("gari", 14, RUBRIC, note, 978, y + 23, "r") or 0
    if run.party and #run.party > 0 then
        local w = pen:Text("gari", 14, FADED, "with", 612, y + 23)
        DG.Names(pen, run.party, 612 + w + 6, y + 23, 978 - nw - 14, 13, 16, 1)
    end
    local l = U.Seen(o, run)
    local per = math.ceil(#l / 2)
    if #l == 0 then pen:Text("gari", 14, FADED, "No boss fell on this run.", 612, y + 49) end
    local function Is(b) return DL.CanonicalBoss(o.id, o.name, b) end
    local looted, rolled = DG.Looted(run)
    pen:List("fell", o.id .. open.t, { 608, y + 35, 978, y + 35 + 7 * 19 }, per, 19, function(p, i)
        for c = 0, 1 do
            local n = i + c * per
            local b, x = l[n], 620 + c * 188
            if b then
                local drops = DG.DropsOf(rolled and DG.Loot(run) or looted, b, Is)
                p:Row(x - 11, 0, x + 170, 19, function() return DG.DropsTip(b, U.Day(open.t), drops, o) end)
                p:Seal(n, x, 9.5, 8.5, true)
                p:Text("friz", 12, INK, b, x + 14, 14, "l", { room = 154 })
            end
        end
    end, 985)
    pen:Line(608, 978, y + 176)
    pen:Cap(rolled and "You won" or "You looted", 612, y + 193, "l")
    if not rolled then
        if not looted or #looted == 0 then
            pen:Text("gari", 14, FADED, not looted and "not recorded on this run" or run.open and "nothing from a boss yet" or "nothing from a boss on this run", 612, y + 211)
        else DG.ItemList(pen, "looted", o.id .. open.t, looted, 612, y + 198, 978, 14, 18, 4) end
        return
    end
    local mine = {}
    for _, d in ipairs(DG.Loot(run)) do if d.me and not d.again then mine[#mine + 1] = d end end
    table.sort(mine, function(a, b) return (a.q or 0) > (b.q or 0) end)
    if #mine == 0 then pen:Text("gari", 14, FADED, "nothing on this run", 612, y + 211) end
    DG.Items(pen, mine, 612, y + 211, 978, 14, 18, 3)
end

-- The same names over as many lines as they take, `rows` of them in view and
-- the rest a scroll away: nothing you took is only counted. y: the list's top.
function DG.ItemList(pen, id, sig, list, x0, y, x1, px, pitch, rows)
    local lines, x = {}, x1
    for i, d in ipairs(list) do
        local t = Name(d) .. (i < #list and "," or "")
        local w = Book.Measure("gari", px, t) * 1.03
        if #lines == 0 or x + w > x1 then lines[#lines + 1] = {} x = x0 end
        table.insert(lines[#lines], { d = d, t = t, x = x, w = w })
        x = x + w + 8
    end
    pen:List(id, sig, { x0 - 4, y, x1, y + rows * pitch }, #lines, pitch, function(p, i)
        for _, e in ipairs(lines[i]) do
            p:Row(e.x - 3, 0, e.x + e.w + 2, pitch, function() return DG.RollTip(e.d) end)
            p:Text("gari", px, DG.QUALITY[e.d.q] or INK, e.t, e.x, 13, "l", { room = x1 - e.x })
        end
    end, 985)
end

-- Item names in their quality's ink, each with everyone's rolls on hover,
-- over at most `rows` lines; what doesn't fit is counted.
function DG.Items(pen, list, x0, y, x1, px, pitch, rows, ink, under)
    local x, row = x0, 1
    for i, d in ipairs(list) do
        local t = Name(d) .. (i < #list and "," or "")
        local w = Book.Measure("gari", px, t)
        local last = row == rows
        if x + w > (last and i < #list and x1 - 78 or x1) and (x > x0 or last) then
            if last then pen:Text("gari", px, FADED, "and " .. (#list - i + 1) .. " more", x, y) return end
            x, y, row = x0, y + pitch, row + 1
        end
        local hot = pen:Row(x - 3, y - 13, x + w + 2, y + 5, function() return DG.RollTip(d) end)
        if under then hot:SetFrameLevel(under:GetFrameLevel() + 3) end      -- over the row it stands on
        local tw = pen:Text("gari", px, ink and ink(d) or DG.QUALITY[d.q] or INK, t, x, y)
        w = math.max(w, tw)
        x = x + w * 1.03 + 8          -- a slanted line draws a little past its measure
    end
end

-- Bosses: kills, and what else the runs have recorded.
local function BossView(pen, o, v)
    local R = G.right
    pen:Title("The Bosses", v.slain .. " of " .. v.main .. " slain", RCX)
    if #v.bosses == 0 then U.Nothing(pen, RCX, 400, "No bosses known here yet.") return end
    -- in the order they stand; sorted, the rare ones are among the rest
    local cols = { { "Boss", 634, "l", by = function(e) return e.at end, up = true, main = true, what = "the order they stand in" } }
    local full = v.wipes or v.fast
    local function Met(k) return function(e) return e.b.n + e.b.wipes + e.b.deaths > 0 and e.b[k] or nil end end
    if full then
        cols[#cols + 1] = { "Kills", v.deaths and 816 or 850, by = Met("n") }
        cols[#cols + 1] = { "Wipes", v.deaths and 862 or 906, by = Met("wipes") }
        if v.deaths then cols[#cols + 1] = { "Deaths", 914, by = Met("deaths") } end
        cols[#cols + 1] = { "Fastest", 970, by = Met("fast"), up = true }
    else
        cols[#cols + 1] = { "Kills", v.deaths and 822 or 864, by = Met("n") }
        if v.deaths then cols[#cols + 1] = { "Deaths", 890, by = Met("deaths") } end
        cols[#cols + 1] = { "Last", 970, by = function(e) return v.last[e.b.name] end, what = "the last kill" }
    end
    U.Heads(pen, R.head, 598, 988, cols, "bosses")
    local rows, k = {}, 0
    for _, b in ipairs(v.bosses) do
        if b.extra and not rows.side then rows.side = true rows[#rows + 1] = "Rare and hidden" end
        if not b.extra then k = k + 1 end
        rows[#rows + 1] = { b = b, n = not b.extra and k or nil, at = #rows }
    end
    if U.SortSig("bosses") ~= "" then
        local all = {}
        for _, e in ipairs(rows) do if type(e) == "table" then all[#all + 1] = e end end
        local list, by = U.Sorted(all, cols, "bosses")
        if by then rows = list end
    end
    local foot = full and R.foot or R.foot - 18
    local h = math.max(20, math.min(27, math.floor((foot - R.top) / #rows)))
    local function Is(b) return DL.CanonicalBoss(o.id, o.name, b) end
    DG.Rows(pen, "bosses", o.id .. DG.state.who .. U.SortSig("bosses"), #rows, h, function(p, i, x1)
        local e, my = rows[i], math.floor(h / 2 + 5)
        if type(e) == "string" then
            p:Sub(e, 608, h - 5, x1 - 8)
            return
        end
        local b = e.b
        if i % 2 == 1 then p:Band(R.x0, 0, x1, h) end
        p:Row(R.x0, 0, x1, h, function() return BossTip(o, v, b) end)
        p:Seal(e.n, 616, h / 2, math.min(10, h / 2 - 2), b.n > 0, b.wipes > 0)
        p:Text("friz", 13, b.n > 0 and INK or b.wipes > 0 and RUBRIC or FADED, b.name, 634, my, "l", { room = cols[2][2] - 30 - 634 })
        if b.n + b.wipes + b.deaths == 0 then
            p:Text("gari", 14, FADED, "not met yet", 970, my, "r")
            return
        end
        U.Num(p, b.n, cols[2][2], my, b.n > 0 and BG.GOOD or FADED)
        if full then U.Num(p, b.wipes, cols[3][2], my, U.Bad(b.wipes)) end
        if v.deaths then U.Num(p, b.deaths, cols[full and 4 or 3][2], my, U.Bad(b.deaths)) end
        if full then if b.fast then U.Num(p, U.Clock(b.fast), 970, my, U.TIME) end
        elseif v.last[b.name] then U.Num(p, U.Day(v.last[b.name]), 970, my) end
    end, R.top, foot)
    if not full then pen:Text("gari", 13, FADED, "Wipes and kill times join the table once a run has recorded them.", 608, 626) end
end

-- Loot, a dungeon's or a raid's: your rolls as two bars, what you won and
-- what got away, each in its own scrolling window.
local function Merge(list)
    local by, out = {}, {}
    for _, e in ipairs(list) do
        local k = U.ItemName(e.d.item) .. (e.d.called and (e.d.winner and "/roll" or "?") or "")
        if by[k] then by[k].n = by[k].n + 1 else by[k] = { d = e.d, t = e.t, n = 1 } out[#out + 1] = by[k] end
    end
    return out
end
function DG.LootView(pen, o, drops, early)
    local won, lost = {}, {}
    -- a called item whose winner nobody knows is neither won nor lost: it
    -- stands in the second list, and says so
    local dark = 0
    for _, e in ipairs(drops) do
        local l = e.d.me and won or lost
        l[#l + 1] = e
        if e.d.called and not e.d.winner then dark = dark + 1 end
    end
    pen:Title("The Loot", #drops > 0 and (#won .. " won" .. D .. (#lost - dark) .. " got away") or nil, RCX)
    if #drops == 0 then
        U.Nothing(pen, RCX, 400, #o.log == 0 and o.entered and U.Untold(o, "loot") or "Nothing rolled for here yet.")
        return
    end
    local function By(a, b)
        if (a.d.q or 0) ~= (b.d.q or 0) then return (a.d.q or 0) > (b.d.q or 0) end
        if (a.d.roll or 0) ~= (b.d.roll or 0) then return (a.d.roll or 0) > (b.d.roll or 0) end
        return a.t > b.t
    end
    table.sort(won, By) table.sort(lost, By)
    won, lost = Merge(won), Merge(lost)
    -- the best items first, until a head is clicked
    local function Of(k) return function(e) return e.d[k] end end
    local wcols = { { "From", 814, "l", by = Of("boss"), up = true, what = "who dropped it" }, { "Your roll", 968, by = Of("roll") } }
    local lcols = { { "Winner", 796, "l", by = Of("winner"), up = true }, { "Theirs", 916, by = Of("wroll"), what = "their roll" },
        { "Yours", 964, by = function(e) return e.d.kind ~= "pass" and e.d.roll or nil end, what = "your roll" } }
    won, lost = U.Sorted(won, wcols, "won"), U.Sorted(lost, lcols, "lost")
    local st = RollStats(drops)
    if st.n > 0 then
        for i, k in ipairs({ "need", "greed" }) do
            local x, b = 612 + (i - 1) * 190, st[k]
            pen:Text("friz", 13, INK, i == 1 and "Need" or "Greed", x, 184)
            pen:Text("gari", 14, FADED, b.n > 0 and (b.n .. " rolled, won " .. b.won) or "no rolls yet", x + 46, 184)
            if b.n > 0 then
                pen:Row(x - 4, 170, x + 178, 207, function()
                    local T = Book.Tip
                    T.Title(i == 1 and "Need rolls" or "Greed rolls")
                    T.Rule()
                    T.Bar("Won", b.won / b.n, b.won .. " of " .. b.n, T.HEAD)
                    T.Bar("Average roll", b.sum / b.n / 100, Avg(b), nil, nil, T.BAR.rest)
                    T.Note("Anyone's average comes to about 50.")
                    return true
                end)
            end
            pen:Gauge(x, x + 122, 193, 8, b.n > 0 and b.sum / b.n / 100 or 0, nil, 0.5)
            if b.n > 0 then pen:Text("garb", 15, RUBRIC, "avg " .. Avg(b), x + 174, 203, "r") end
        end
        local c, l, r = st.cruel, st.lucky, st.rival
        pen:Cap("Cruellest loss", 612, 228) pen:Cap("Luckiest win", 742, 228) pen:Cap("Beat you most", 858, 228)
        pen:Text("friz", 13, c and INK or FADED, c and (c.roll .. " to " .. c.wroll) or "none yet", 612, 245)
        pen:Text("friz", 13, l and INK or FADED, l and l.roll or "none yet", 742, 245)
        if c then pen:Row(608, 218, 730, 250, function() return DG.RollTip(c, { o.name or "?", c.t and U.Day(c.t) or "" }) end) end
        if l then pen:Row(738, 218, 846, 250, function() return DG.RollTip(l, { o.name or "?", l.t and U.Day(l.t) or "" }) end) end
        if r then
            local w = pen:Text("friz", 13, Book.ClassInk(r.class) or INK, U.Short(r.name), 858, 245, "l", { room = 70, who = U.NameHover(r) })
            pen:Text("gari", 14, FADED, U.Times(r.n), 866 + w, 245)
        else pen:Text("friz", 13, FADED, "none yet", 858, 245) end
    elseif early then
        pen:Text("gari", 14, FADED, "An early run: only the rolls you won and", 612, 196)
        pen:Text("gari", 14, FADED, "your closest loss were kept.", 612, 216)
    end
    local function List(id, list, y, h, n, draw)
        DG.Rows(pen, id, o.id .. DG.state.who .. U.SortSig(id), #list, h, function(p, i, x1)
            local e = list[i]
            local d = e.d
            if i % 2 == 1 then p:Band(596, 0, x1, h) end
            p:Row(596, 0, x1, h, function() return DG.RollTip(d, { o.name or "?", U.Day(e.t) }, e.n > 1 and { "Seen", U.Times(e.n) } or nil) end)
            p:Text("friz", 13, DG.QUALITY[d.q] or INK, U.ItemName(d.item) .. (e.n > 1 and (" x" .. e.n) or ""), 612, 15, "l", { room = id == "won" and 194 or 178 })
            draw(p, e, d)
        end, y, y + n * h)
    end
    -- (no Need or Greed: nothing stands above the lists)
    local y1 = (st.n > 0 or early) and 270 or 190
    pen:Sub("Won by you", 608, y1, 800)
    for _, c in ipairs(wcols) do U.Head(pen, "won", c, y1 + 1) end
    if #won == 0 then pen:Text("gari", 14, FADED, "Nothing yet.", 612, y1 + 23) end
    -- few won leave their room to what got away
    local nw = math.max(1, math.min(8, #won))
    local y2 = y1 + 8 + nw * 21 + 22
    List("won", won, y1 + 8, 21, nw, function(p, e, d)
        p:Text("gari", 14, FADED, d.boss or U.Day(e.t), 814, 15, "l", { room = 122 })
        if d.roll then U.Num(p, d.roll, 968, 15) end
    end)
    pen:Sub(dark > 0 and "The rest" or "Got away", 608, y2, 782)
    for _, c in ipairs(lcols) do U.Head(pen, "lost", c, y2 + 1) end
    if #lost == 0 then pen:Text("gari", 14, FADED, "Nothing yet.", 612, y2 + 23) end
    List("lost", lost, y2 + 8, 22, math.floor((G.right.foot - y2 - 8) / 22), function(p, _, d)
        if d.winner then
            p:Text("friz", 13, Book.ClassInk(d.wclass) or INK, U.Short(d.winner), 796, 15, "l",
                { room = 70, who = U.NameHover({ name = d.winner, class = d.wclass }) })
        else p:Text("gari", 14, FADED, d.called and "unknown" or "nobody", 796, 15) end
        if d.wroll then U.Num(p, (d.wkind == "need" and d.kind ~= "need" and "need " or "") .. d.wroll, 916, 15) end
        if d.kind == "pass" then p:Text("gari", 14, FADED, "passed", 964, 15, "r")
        elseif d.roll then U.Num(p, d.roll, 964, 15) end
    end)
end

-- Who you were here with, a dungeon's party or a raid's raiders.
-- cols: { head, x, value(m), key } ... (key: what it sorts by), the page's order by the first.
function DG.MateView(pen, id, list, cols)
    local R = G.right
    local heads = { { "Name", 612, "l", by = function(m) return m.name end, up = true } }
    for i, c in ipairs(cols) do heads[#heads + 1] = { c[1], c[2], by = function(m) return m[c[4]] end, main = i == 1, what = c[5] } end
    U.Heads(pen, R.head, 598, 988, heads, "with")
    list = U.Sorted(list, heads, "with")
    DG.Rows(pen, "with", id .. DG.state.who .. U.SortSig("with"), #list, 22, function(p, i, x1)
        local m = list[i]
        if i % 2 == 1 then p:Band(R.x0, 0, x1, 22) end
        local who = U.NameHover(m)
        if who then p:Row(R.x0, 0, x1, 22, function() Book.Tip.Person(who) return true end) end
        local ink = Book.ClassInk(m.class) or INK
        local w = p:Text("friz", 13, ink, m.name:match("^[^%-]+"), 612, 16, "l", { room = cols[1][2] - 36 - 612 })
        local class = (m.class or ""):lower()
        if 620 + w + Book.Measure("gari", 14, class) < cols[1][2] - 36 then p:Text("gari", 14, FADED, class, 620 + w, 16) end
        for _, c in ipairs(cols) do
            local v = c[3](m)
            if v then U.Num(p, v, c[2], 16) end
        end
    end)
end

function DG.PageTabs(pen, id, labels)
    local chosen = 1
    for i, k in ipairs(TOPICS) do if k == topic and labels[i] then chosen = i end end
    pen:Tabs(id, labels, chosen, G.right, DG.Frames().foot, function(i)
        topic = TOPICS[i]           -- an open run or night stays open under the other tabs
        Book.Sound("view")
        ns.Chron.Render()
    end)
end

-- The bosses a figure fell on, as bars, the most first: list { name, [key] }.
function DG.ByBoss(list, key, sum)
    local T, by, known = Book.Tip, {}, 0
    for _, b in ipairs(list) do if (b[key] or 0) > 0 then by[#by + 1] = b known = known + b[key] end end
    if #by == 0 then return end
    table.sort(by, function(a, b) if a[key] ~= b[key] then return a[key] > b[key] end return a.name < b.name end)
    T.Rule()
    T.List(by, 4, function(b) T.Bar(b.name, b[key] / math.max(sum, known), b[key]) end)
    if sum > known then T.Fig("Elsewhere", sum - known) end
end
-- Need and greed: how often each won.
function DG.RollsTip(rs)
    local T = Book.Tip
    T.Title("Rolls won")
    T.Rule()
    if rs.n == 0 then T.Note("Its single rolls weren't kept.") return true end
    T.Fig("In all", rs.won .. " of " .. rs.n, T.HEAD)
    for i, k in ipairs({ "need", "greed" }) do
        local b = rs[k]
        if b.n > 0 then T.Bar(i == 1 and "Need" or "Greed", b.won / b.n, b.won .. " of " .. b.n) end
    end
    return true
end
-- The banners' figures on one character's own page (in a circle, whose they
-- are: DG.WhoTip).
function DungeonFigs(o, v, rs, slow)
    local T = Book.Tip
    local function Of(len)
        for _, run in ipairs(v.log) do if (U.Time(o, run)) == len then return run end end
    end
    local function One(run)
        if not run then return end
        T.Fig("Run", T.When(run.t))
        T.Fig("Bosses", #U.Seen(o, run))
        local names = {}
        for i, m in ipairs(run.party or {}) do if i <= 4 then names[i] = U.ClassHex(m.class) .. U.Short(m.name) .. "|r" end end
        if #names > 0 then T.Fig("Party", table.concat(names, ", ")) end
    end
    return {
        runs = function()
            T.Title("Runs")
            T.Rule()
            local list = U.Runs(o)
            if #list > 0 then
                T.Fig("First", T.Day(o.first or list[#list].t))
                T.Fig("Last", T.Day(list[1].t))
            end
            local full = 0
            for _, run in ipairs(v.log) do if Full(o, run) then full = full + 1 end end
            if #v.log > 0 then T.Bar("Full clears", full / #v.log, full .. " of " .. #v.log) end
            if o.farm then T.Fig("Farming", U.Plural(ns.Farm.Records(o.farm.farms).runs, "run")) end
            return true
        end,
        best = function()
            T.Title("Fastest")
            T.Note("Full clears only.")
            T.Rule()
            DG.FastTip(o)
            One(o.best and Of(o.best))
            return true
        end,
        avg = function()
            local n = o.fn or 0
            T.Title("Average")
            T.Note("The same runs as Fastest: full clears only.")
            T.Rule()
            if n > 0 then T.Fig("Full clears timed", n) T.Note("From the first fight to the last boss.")
            else T.Note("None yet.") end
            if n == 1 then T.Note("It shows from your second.") end
            return true
        end,
        slow = function()
            T.Title("Slowest")
            T.Note("Full clears only.")
            T.Rule()
            One(slow and Of(slow))
            return true
        end,
        flawless = function()
            T.Title("Flawless")
            T.Note("A boss down and no death of yours.")
            T.Rule()
            T.Bar("Of the runs kept", v.flawless / math.max(1, #v.log), v.flawless .. " of " .. #v.log)
            return true
        end,
        wipes = function()
            T.Title("Wipes")
            if o.wipes == 0 then T.Note("None yet.") end
            DG.ByBoss(v.bosses, "wipes", o.wipes)
            return true
        end,
        deaths = function()
            T.Title("Deaths")
            if (o.deaths or 0) == 0 then T.Note("None yet.") return true end
            DG.ByBoss(v.bosses, "deaths", o.deaths)
            T.Rule()
            if o.runs > 0 then T.Fig("A run, on average", ("%.1f"):format(o.deaths / o.runs)) end
            return true
        end,
        rolls = function() return DG.RollsTip(rs) end,
    }
end

---------------------------------------------------------------- farming (Farm.lua)

local function At(t) return (date("%I:%M %p", t):gsub("^0", "")) end
local function Rate(e) return ns.Farm.Hourly(e.gold, e.stop - e.t) end

-- Its page's figures have the contents page's inks (Joe, 2026-12-30: "the
-- text color coding ... we use on the dungeons overall page"; Panel): money in
-- coins, time blue, bosses green, counts and dates plain ink.
local TIME = U.TIME
-- money; whole: without its silver, as Farm.Gold has it (gold an hour, and a
-- farm's hundreds of gold: the hover has every coin)
local function Cash(pen, c, x, y, px, al, whole)
    c = math.floor(c or 0)
    if whole then c = c >= 10000 and math.floor(c / 10000 + 0.5) * 10000 or c >= 100 and math.floor(c / 100) * 100 or c end
    if c > 0 then pen:Money(c, x, y, px, al) else pen:Text(px < 15 and "gari" or "garb", px, FADED, "none", x, y, al) end
end
-- minutes and seconds under an hour, as the chart has them
local function Short(s) return s < 3600 and U.Clock(s) or U.Dur(s) end
local function Outside(o, f)
    local _, sum = ns.Farm.Gaps(o.farm.runs, o.farm.farms)
    return sum[f.t]
end

-- One farm, or the one going on.
local function FarmTip(e, o)
    local T = Book.Tip
    T.Title("Gold farming")
    T.What(T.When(e.t))
    if e.on then T.Note("Still going") end
    T.Rule()
    T.Fig("Gold an hour", U.Gold(Rate(e)), T.HEAD)
    T.Fig("Gold", U.Gold(e.gold))
    T.Fig("From start to stop", U.Dur(e.stop - e.t))
    if e.secs > 0 then T.Fig("Inside the dungeon", U.Dur(e.secs)) end
    if e.runs > 0 then T.Fig("Runs", e.runs) end
    local n, secs = 0, 0
    for _, x in ipairs(o.farm.runs) do if x.farm == e.t and x.secs then n, secs = n + 1, secs + x.secs end end
    if n > 0 then T.Fig("Average run", U.Clock(secs / n)) end
    local out = Outside(o, e)
    if out then T.Fig("Outside, between runs", Short(out)) end
    if e.rich then T.Fig("Most gold in a run", U.Gold(e.rich)) end
    return true
end
-- Farming's own records, and the quickest kill of each boss while farming.
local function RecordsTip(o, r, B)
    local T, by = Book.Tip, {}
    T.Title("Farming records")
    T.Note("Kept apart from this dungeon's own times.")
    T.Rule()
    if r.hour then T.Fig("Best gold an hour", U.Gold(r.hour) .. ", " .. U.Day(r.hourT), T.HEAD) end
    T.Note("A farm counts for the best an hour from 30 minutes and one finished run, also while it's still going.", true)
    if r.rich then T.Fig("Most gold in a run", U.Gold(r.rich) .. ", " .. U.Day(r.richT)) end
    if B then
        T.Fig("Best time", U.Clock(B.best.secs) .. ", " .. U.Day(B.best.t))
        if B.n > 1 then
            T.Fig("Average of " .. B.n .. " runs", U.Clock(B.avg))
            T.Fig("Slowest", U.Clock(B.slow.secs) .. ", " .. U.Day(B.slow.t))
        end
        T.Note("From coming in to leaving. " .. ns.Farm.Rule(B), true)
    end
    for b, s in pairs(o.farm.bfast) do by[#by + 1] = { b = b, s = s } end
    table.sort(by, function(a, b) if a.s ~= b.s then return a.s < b.s end return a.b < b.b end)
    if #by > 0 then
        T.Rule()
        T.Head("Quickest kills")
        T.List(by, 5, function(e) T.Fig(e.b, U.Clock(e.s)) end)
    end
    return true
end

-- Farming: the farm going on or the last one, its runs, the ones before it,
-- and what farming has made its own records.
function DG.FarmView(pen, o)
    local R, H, farms = G.right, 22, o.farm.farms      -- newest first
    local now = farms[1]
    pen:Title("Gold Farming", now.on and "on since " .. At(now.t) or "last on " .. U.Day(now.t), RCX)
    pen:Sub(now.on and "This farm" or "The last farm", 608, 186, 978)
    pen:Row(600, 196, 986, 270, function() return FarmTip(now, o) end)
    -- (no coin at this size: beside the figure it reads as another 0)
    local hour = Rate(now)
    pen:Text("garb", 44, hour >= 10000 and Book.GOLD or hour >= 100 and Book.SILVER or FADED, ns.Farm.Gold(hour), 676, 234, "m")
    pen:Cap("Gold an hour", 676, 262, "m")
    local out = Outside(o, now)
    for i, e in ipairs({ { "Runs", now.runs, INK }, { "Time", U.Dur(now.stop - now.t), TIME }, { "Outside", out and Short(out), TIME }, { "Gold", now.gold } }) do
        local x = ({ 760, 814, 877, 944 })[i]
        pen:Cap(e[1], x, 217, "m")
        if i == 4 then Cash(pen, e[2], x, 237, 17, "m", now.gold >= 1000000) else pen:Text("garb", 17, e[2] and e[3] or FADED, e[2] or "\226\128\147", x, 237, "m") end
    end
    pen:Text("gari", 14, FADED, "resets and selling included", 866, 262, "m")

    -- its runs
    local runs, mx = {}, 1
    for _, e in ipairs(U.Runs(o)) do
        if e.farm == now.t then runs[#runs + 1] = e mx = math.max(mx, e.len) end
    end
    local rows = math.max(1, math.min(#farms > 1 and 5 or 9, #runs))
    pen:Sub("Runs in this farm", 608, 292, 978)
    U.Heads(pen, 314, 598, 988, { { "Run", 608, "l" }, { "Started", 712 }, { "Bosses", 782 }, { "Time", 888 }, { "Gold", 974 } })
    if #runs == 0 then pen:Text("gari", 14, FADED, "No run of it is over yet.", 608, 339) end
    DG.Rows(pen, "farmruns", o.id .. DG.state.who .. now.t, #runs, H, function(p, i, x1)
        local e = runs[i]
        if i % 2 == 1 then p:Band(R.x0, 0, x1, H) end
        p:Row(R.x0, 0, x1, H, function() return DG.RunTip(e, "Click to open the run") end, function() DG.Topic("runs") DG.Night(e.t) end)
        p:Text("friz", 13, INK, tostring(#runs + 1 - i), 608, 16)
        U.Num(p, At(e.t), 712, 16)
        U.Num(p, e.n, 782, 16, e.n > 0 and BG.GOOD or nil)
        p:Gauge(800, 846, 7, 9, e.len / mx)
        U.Num(p, U.Dur(e.len), 888, 16, TIME)
        Cash(p, e.gold, 968, 16, 14, "r")
    end, 323, 323 + rows * H)

    -- the farms before it
    local y, r = 323 + rows * H + 27, ns.Farm.Records(farms)
    if #farms > 1 then
        pen:Sub("Earlier farms", 608, y, 978)
        U.Heads(pen, y + 22, 598, 988, { { "Date", 608, "l" }, { "Runs", 700 }, { "Time", 776 }, { "Gold", 856 }, { "Gold an hour", 974 } })
        local best = 1
        for _, f in ipairs(farms) do best = math.max(best, Rate(f)) end
        DG.Rows(pen, "farms", o.id .. DG.state.who .. "farms", #farms - 1, H, function(p, i, x1)
            local f = farms[i + 1]
            if i % 2 == 1 then p:Band(R.x0, 0, x1, H) end
            p:Row(R.x0, 0, x1, H, function() return FarmTip(f, o) end)
            p:Text("friz", 13, INK, U.Day(f.t), 608, 16)
            U.Num(p, f.runs, 700, 16)
            U.Num(p, U.Dur(f.stop - f.t), 776, 16, TIME)
            Cash(p, f.gold, 856, 16, 14, "r")
            p:Gauge(872, 926, 7, 9, Rate(f) / best)
            Cash(p, Rate(f), 968, 16, 14, "r", true)
        end, y + 31, 557)
    end

    -- farming's own records
    local B = ns.Farm.Best(o.farm.runs)
    pen:Sub("Farming records", 608, 584, 978)
    pen:Row(600, 590, 986, 623, function() return RecordsTip(o, r, B) end)
    for i, e in ipairs({ { "Best an hour", r.hour }, { "Best gold", r.rich },
        { "Best time", B and U.Clock(B.best.secs) }, { "Average time", B and B.n > 1 and U.Clock(B.avg) } }) do
        local x = ({ 654, 747, 840, 933 })[i]
        pen:Cap(e[1], x, 601, "m")
        if i < 3 and e[2] then Cash(pen, e[2], x, 618, 16, "m", i == 1)
        else pen:Text("garb", 16, e[2] and TIME or FADED, e[2] or "\226\128\147", x, 618, "m") end
    end
end

function DG.DungeonPage(lp, rp, rec, o)
    local v = Look(rec, o)
    local info = v.info
    lp:Title(o.name or "?", (info and info.place or "") .. (o.entered and (D .. U.Plural(o.runs, "run")) or ""), CX)
    local function Tip() return DG.DungeonTip(o) end
    if o.entered then
        local rs = RollStats(v.drops)
        local timed, mark = Timed(v.log)
        local slow, avg
        for _, run in ipairs(timed) do if Full(o, run) and (not slow or run.len > slow) then slow = run.len end end
        if (o.fn or 0) > 1 then avg = U.Dur(o.fsecs / o.fn) end   -- the same runs as Fastest, or none
        -- wipes nobody counted (every run from the Dungeon Journal) aren't none
        local counted = o.wipes > 0 or #o.log == 0 and not o.guess
        for _, run in ipairs(o.log) do if run.wipes then counted = true end end
        local figs = DungeonFigs(o, v, rs, slow)
        local function W(label, key) return #(o.by or {}) > 1 and DG.WhoTip(label, o.by, key) or figs[key] end
        DG.Hero(lp, o, { { "Runs", o.runs, tip = W("Runs", "runs") }, { "Fastest", o.best and ((o.bestOld and "~" or "") .. U.Dur(o.best)), tip = W("Fastest", "best") },
            { "Average", avg, tip = W("Average", "full") }, { "Slowest", slow and (mark .. U.Dur(slow)), tip = figs.slow },
            { "Flawless", #v.log > 0 and v.flawless, tip = figs.flawless }, { "Wipes", counted and U.Guess(o) .. o.wipes, tip = counted and W("Wipes", "wipes") }, { "Deaths", U.Guess(o) .. (o.deaths or 0), tip = W("Deaths", "deaths") },
            { "Rolls won", rs.n > 0 and Pct(rs.won, rs.n) or o.rolls.n > 0 and Pct(o.rolls.won, o.rolls.n), tip = figs.rolls } }, Tip)
    else
        DG.Hero(lp, o, nil, Tip)
    end
    DG.Graph(lp, o)
    Feats(lp, v)
    DG.Tail(lp, o)
    rp:Sheet(G.right)
    if not o.entered then
        -- nothing to show yet, and it says so plainly (Joe 23:30Z: a bare
        -- list of bosses said nothing)
        rp:Title("The Runs", nil, RCX)
        U.Nothing(rp, RCX, 400, U.NotYet("run", o.name or "this dungeon"))
        return
    end
    local farmed = o.farm and #o.farm.farms > 0
    local shown = (topic ~= "farm" or farmed) and topic or "runs"      -- another dungeon's farms were open
    if shown == "farm" then DG.FarmView(rp, o)
    elseif shown == "bosses" then BossView(rp, o, v)
    elseif shown == "loot" then DG.LootView(rp, o, v.drops, v.early)
    elseif shown == "with" then
        rp:Title("The Party", v.company > 0 and (U.Plural(v.company, "companion") .. (o.older and "" or " in " .. U.Plural(#o.log, "run"))) or nil, RCX)
        if #v.mateList == 0 then U.Nothing(rp, RCX, 400, #o.log == 0 and U.Untold(o, "parties") or "Your party is written down with each run.")
        else
            DG.MateView(rp, o.id, v.mateList, { { "Runs here", 822, function(m) return m.n end, "n" }, { "In all", 896, function(m) return m.all end, "all", "runs in all" },
                { "Last", 970, function(m) return U.Day(m.t) end, "t", "the last run" } })
        end
    else RunsView(rp, o) end
    DG.PageTabs(rp, "dungeon", farmed and FARMED or LABELS)
end
