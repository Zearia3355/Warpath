-- Warpath: the chronicle's Dungeons tab (3.9.0)
-- Left: the Record. A sheet of totals, then your loot rolls, the friends you
-- ran with most, and the gear you won in a dungeon and kept on (hover: the
-- roll that won it). Right: every dungeon of the world as a contents list,
-- the ones not yet entered faint; hover a row for its bosses and best time.
-- Joe, 2026-12-16 review of the first build: a fixed contents list instead
-- of big cards for only the run ones; totals instead of runs of note;
-- companions class-coloured with their guild, two runs or more; kept gear
-- tells where it dropped and the roll. The numbers are Deeds.lua's,
-- WarpathGlobal.dgChars, this character's or every character's.
local ADDON, ns = ...
local Book, Chron, LG, BG = ns.Book, ns.Chron, ns.ChronLedger, ns.ChronBattle
local Put, Set, Str, Wpx = Book.Put, Book.Set, Book.Str, Book.Wpx
local UISound = ns.UISound
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX
local D = " \194\183 "

local gdb
ns.OnBind(function() gdb = ns.gdb end)

-- Geometry, render px.
local G = {
    -- the head on the page-top rule (Book.TOP); what follows starts at its body line
    head = Book.TOP.title, x0 = 106, x1 = 492, nameX = 110, step = 21,
    -- 3.10: the gilt head drops Book.GILT_KICK under its kicker (B3), and the Record with it
    stats = { 96, Book.TOP.body + 8, 502, 302, col = { 110, 310 }, valX = { 288, 488 }, y = 216, lh = 24 },
    -- the contents: two columns of tiles, the emblem large beside the name (Joe:
    -- "I really like the icons"); a tile opens the dungeon's own page
    tiles = { x = { 596, 798 }, w = 194, top = Book.TOP.body + 8, pitch = 48, h = 40, icon = 34, rows = 10 },
    hover = { 176, 120, 24 },
    empty = { left = 200 },
    mates = 3, kept = 3, minRuns = 2,
    -- a dungeon's own page
    page = { emblem = 210, size = 120, sheet = { 96, 280, 496, 412 }, y = 330, bosses = 452,
        loot = { 598, 238, 996, 466, head = 22, rule = 184 + 42, first = 248, step = 21, rows = 8 },
        party = 172, earlier = 490 },
}
local DG = { G = G }
ns.ChronDungeons = DG
-- who: "me", "all" (every character), "guild" or "allies" (what they shared),
-- "circles" (3.9.0, test13 D6/K2: yours, the guild's and your allies' together,
-- each player once, like the Ledger's and BGs' last tab);
-- open: the instanceID of the dungeon whose page is open, or nil for the contents
local state = { who = "me", page = 1 }
DG.WHO = { "me", "all", "guild", "allies", "circles" }
DG.state = state

-- Print-safe item qualities (the game's, darkened to read on the page).
DG.QUALITY = { [2] = { 30, 90, 20 }, [3] = { 24, 60, 120 }, [4] = { 88, 40, 120 } }

-- Every dungeon, in the order a character meets them (the contents).
-- id: GetInstanceInfo's instanceID; art: its emblem in Art/book/dungeons.tga
-- (the stylist's tinted set, style guide 6e: 32 px, run and not-yet-run).
DG.LIST = {
    { id = 389, name = "Ragefire Chasm", art = "ragefire" }, { id = 43, name = "Wailing Caverns", art = "wailing" },
    { id = 36, name = "The Deadmines", art = "deadmines" }, { id = 33, name = "Shadowfang Keep", art = "shadowfang" },
    { id = 48, name = "Blackfathom Deeps", art = "blackfathom" }, { id = 34, name = "The Stockade", art = "stockade" },
    { id = 90, name = "Gnomeregan", art = "gnomeregan" }, { id = 47, name = "Razorfen Kraul", art = "kraul" },
    { id = 2959, name = "City of Dalaran", art = "dalaran" },
    { id = 189, name = "Scarlet Monastery", art = "scarlet" }, { id = 129, name = "Razorfen Downs", art = "downs" },
    { id = 70, name = "Uldaman", art = "uldaman" }, { id = 209, name = "Zul'Farrak", art = "zulfarrak" },
    { id = 349, name = "Maraudon", art = "maraudon" }, { id = 109, name = "Sunken Temple", art = "sunken" },
    { id = 230, name = "Blackrock Depths", art = "brd" }, { id = 229, name = "Blackrock Spire", art = "lbrs" },
    { id = 429, name = "Dire Maul", art = "diremaul" }, { id = 289, name = "Scholomance", art = "scholomance" },
    { id = 329, name = "Stratholme", art = "stratholme" },
}
-- The atlas's cells, packed by tools (notable-events build/art/pack_rows.py): 8 a row.
local PACK = { "ragefire", "wailing", "deadmines", "shadowfang", "blackfathom", "stockade", "gnomeregan", "kraul",
    "scarlet", "downs", "uldaman", "zulfarrak", "maraudon", "sunken", "brd", "lbrs", "ubrs", "diremaul",
    "scholomance", "stratholme", "dalaran", "forever" }
local ATLAS = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\dungeons"
local TILES, CARDS = ATLAS:gsub("dungeons$", "dungeon-tiles"), ATLAS:gsub("dungeons$", "dungeon-cards")
DG.ICON, DG.TILE, DG.CARD = {}, {}, {}
for i, key in ipairs(PACK) do
    local function Cell(file, size, sw, sh, j)
        local c = (i - 1) * 2 + j
        return { file = file, sw = sw, sh = sh, x = (c % 8) * size, y = math.floor(c / 8) * size, w = size, h = size }
    end
    DG.ICON[key] = { run = Cell(ATLAS, 32, 256, 256, 0), unrun = Cell(ATLAS, 32, 256, 256, 1) }
    DG.TILE[key] = { run = Cell(TILES, 64, 512, 512, 0), unrun = Cell(TILES, 64, 512, 512, 1) }
    local c = i - 1
    DG.CARD[key] = { file = CARDS, sw = 1024, sh = 512, x = (c % 8) * 128, y = math.floor(c / 8) * 128, w = 128, h = 128 }
end

local SLOT = { "head", "neck", "shoulders", nil, "chest", "waist", "legs", "feet", "wrist", "hands",
    "finger", "finger", "trinket", "trinket", "back", "main hand", "off hand", "ranged" }

---------------------------------------------------------------- words

local function Day(t) return (date("%b %d", t):gsub(" 0", " ")) end

local function Dur(s, long)
    s = math.floor((s or 0) / 60 + 0.5)
    if s < 60 then return s .. (long and (s == 1 and " minute" or " minutes") or "m") end
    return ("%dh %02dm"):format(math.floor(s / 60), s % 60)
end

local function Rim(rim, x0, y0, x1, y1)
    Book.Box(rim[1], x0, y0, x1, y0 + 2) Book.Box(rim[2], x0, y1 - 2, x1, y1)
    Book.Box(rim[3], x0, y0, x0 + 2, y1) Book.Box(rim[4], x1 - 2, y0, x1, y1)
end

-- Time spent in a dungeon. Runs saved before 3.9.0's recorder kept it
-- (test12) have no secs: then the runs' own lengths, else the one run's
-- length (its best), else the fastest times the runs (a floor).
local function Secs(d)
    if d.secs then return d.secs end
    local s = 0
    for _, run in ipairs(d.log or {}) do s = s + (run.len or 0) end
    if s > 0 then return s end
    local best = d.bestWas and d.bestWas.len or d.best
    if best and (d.runs or 0) > 0 then return best * d.runs end
    return 0
end
DG.Secs = Secs

-- A run saved before 3.9.0's recorder kept each run (test12): only the
-- dungeon's totals, its fastest time and when. With one run those totals
-- are that run, so it comes back as a history row, with the party and the
-- loot the character's own records place inside it (items won, the best
-- winning and cruellest losing rolls). Its drops are marked early: they're
-- only the ones that were kept, so they don't count toward rolls won.
local function Early(id, d, r)
    local was = d.bestWas or { len = d.best, t = d.bestAt }
    local t0 = was.t or d.last or d.first
    if not t0 then return nil end
    local t1 = t0 + was.len + 300
    local function In(t) return type(t) == "number" and t >= t0 - 60 and t <= t1 end
    local names = {}
    for b, n in pairs(d.bosses or {}) do if n > 0 then names[#names + 1] = b end end
    table.sort(names)
    local run = { t = t0, len = was.len, bosses = names, kills = d.kills, deaths = d.deaths, early = true, party = {}, drops = {} }
    for name, m in pairs(r.mates or {}) do
        if type(m) == "table" and In(m.last) then run.party[#run.party + 1] = { name = name, class = m.class, guild = m.guild } end
    end
    table.sort(run.party, function(a, b) return a.name < b.name end)
    local function Q(link) return link and tonumber(link:match("|cnIQ(%d)")) end
    local function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end
    local rl, got = r.rolls or {}, {}
    local function Won(e)
        if type(e) ~= "table" or not In(e.t) or not e.item then return end
        local id = ItemID(e.item)
        if id then got[id] = true end
        run.drops[#run.drops + 1] = { item = e.item, q = Q(e.item), me = true, winner = r.key, wclass = r.class,
            wroll = e.roll, wkind = e.kind, roll = e.roll, kind = e.kind, t = e.t, early = true }
    end
    Won(rl.best)
    if rl.robbery and ItemID(rl.robbery.item) ~= ItemID(rl.best and rl.best.item) then Won(rl.robbery) end
    for id, e in pairs(r.loot or {}) do
        if type(e) == "table" and not got[id] and In(e.t) and (not e.dg or e.dg == id) then
            local gii = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local ok, link
            if gii then ok, _, link = pcall(gii, id) end
            if not ok or type(link) ~= "string" then link = nil end
            run.drops[#run.drops + 1] = { item = link or ("item:" .. id), q = Q(link), me = true, roll = e.roll, kind = e.kind,
                wroll = e.roll, wkind = e.kind, t = e.t, early = true }
        end
    end
    local c = rl.cruel
    if type(c) == "table" and In(c.t) and c.item then
        run.drops[#run.drops + 1] = { item = c.item, q = Q(c.item), roll = c.roll, kind = c.kind, wroll = c.beat, wkind = c.kind,
            winner = "someone else", t = c.t, early = true }
    end
    table.sort(run.drops, function(a, b) return a.t < b.t end)
    return run
end

local function Times(n) return n == 1 and "once" or n == 2 and "twice" or (n .. " times") end
-- "an 80", "an 11", "a 96"
local function An(n) n = tonumber(n) or 0 return (n == 8 or n == 11 or n == 18 or (n >= 80 and n <= 89)) and "an" or "a" end
local function Plural(n, one, many) return n .. " " .. (n == 1 and one or (many or one .. "s")) end
local function ItemName(link) return link and link:match("%[(.-)%]") or "an item" end

---------------------------------------------------------------- the data

-- One record from this character's (or every character's) dgChars.
local function Gather()
    -- me / all: this account's characters; guild / allies: what they shared
    -- (WarpathGlobal.dgShared[who][their name] = a record of the same shape)
    local who = state.who
    local chars
    if who == "guild" or who == "allies" then
        chars = ns.DgShare and ns.DgShare.Records(who) or {}
    elseif who == "circles" then
        -- every record once, keyed by player: your own characters win over
        -- what was shared, and a guildmate who's also an ally counts once
        chars = {}
        for _, circle in ipairs({ "allies", "guild" }) do
            for k, r in pairs(ns.DgShare and ns.DgShare.Records(circle) or {}) do chars[k] = r end
        end
        for k, r in pairs(gdb and type(gdb.dgChars) == "table" and gdb.dgChars or {}) do chars[k] = r end
    else
        chars = gdb and type(gdb.dgChars) == "table" and gdb.dgChars or {}
    end
    local me = ns.myFull or ns.myName
    local mine = who == "me"
    local out = { dg = {}, need = { n = 0, sum = 0, won = 0 }, greed = { n = 0, sum = 0, won = 0 },
        mates = {}, kept = {}, nemesis = {}, ones = 0, hairWon = 0, hairLost = 0, dry = 0, hot = 0, hundreds = 0, runs = 0, secs = 0, bosses = 0, kills = 0, deaths = 0, gold = 0 }
    -- a name with a comma loses it when shared ("Bandalar, Summit Guardian"):
    -- your own record has it whole
    local whole = {}
    for _, r in pairs(gdb and type(gdb.dgChars) == "table" and gdb.dgChars or {}) do
        for _, d in pairs(type(r) == "table" and r.dg or {}) do
            for b in pairs(d.bosses or {}) do if b:find("[,;:|]") then whole[(b:gsub("[,;:|]", ""))] = b end end
        end
    end
    for key, r in pairs(chars) do
        if type(r) == "table" and (not mine or key == me) then
            r = ns.Deeds.View(r)
            for id, d in pairs(r.dg or {}) do
                local raid = ns.Deeds.IsRaid(id) or d.raid
                -- a shared record has no names, only IDs
                local name = d.name or (ns.DungeonLore and ns.DungeonLore.NameOf(id))
                local o = out.dg[id]
                if not o then
                    o = { id = id, name = name, runs = 0, secs = 0, bosses = {}, log = {}, kills = 0, deaths = 0, gold = 0,
                        wipes = 0, bwipes = {}, bfast = {}, feats = {}, rolls = { n = 0, won = 0, sum = 0 } }
                    out.dg[id] = o
                end
                local secs = Secs(d)
                o.runs, o.secs = o.runs + (d.runs or 0), o.secs + secs
                o.entered, o.raid = true, raid or nil
                o.kills, o.deaths, o.gold = o.kills + (d.kills or 0), o.deaths + (d.deaths or 0), o.gold + (d.gold or 0)
                o.goods = (o.goods or 0) + (d.goods or 0)
                -- the 3.10 run clock: first fight to last boss (d.clk); older times were door to door
                if d.clk then o.cn, o.csecs = (o.cn or 0) + (d.clk.n or 0), (o.csecs or 0) + (d.clk.secs or 0) end
                for _, run in ipairs(d.log or {}) do o.log[#o.log + 1] = run end
                -- a dungeon Forever added: its lore by name (Dalaran is known by ID)
                if ns.DungeonLore and ns.DungeonLore.Adopt(id, name) and not o.art then
                    o.art = ns.DungeonLore.BY[id].forever and "forever" or nil
                end
                local early = (not d.log or #d.log == 0) and (d.runs or 0) == 1 and (d.bestWas or d.best) and Early(id, d, { key = key, class = r.class, mates = r.mates, rolls = r.rolls, loot = r.loot })
                if early then
                    o.log[#o.log + 1] = early
                    -- its feats, worked out now (the old recorder kept none)
                    if ns.DungeonLore then
                        for _, k in ipairs(ns.DungeonLore.Earned(id, early, d)) do
                            if not (d.feats and d.feats[k]) then
                                local m = o.feats[k] or { n = 0 }
                                m.n, m.first, m.last = m.n + 1, m.first or early.t, early.t
                                o.feats[k] = m
                            end
                        end
                    end
                end
                o.wipes = o.wipes + (d.wipes or 0)
                for b, n in pairs(d.bwipes or {}) do o.bwipes[b] = (o.bwipes[b] or 0) + n end
                for b, s in pairs(d.bfast or {}) do if not o.bfast[b] or s < o.bfast[b] then o.bfast[b] = s end end
                for k, e in pairs(d.feats or {}) do
                    local m = o.feats[k] or { n = 0 }
                    m.n = m.n + (e.n or 0)
                    if e.first and (not m.first or e.first < m.first) then m.first = e.first end
                    if e.last and (not m.last or e.last > m.last) then m.last = e.last end
                    o.feats[k] = m
                end
                if d.rolls then
                    o.rolls.n, o.rolls.won, o.rolls.sum = o.rolls.n + (d.rolls.n or 0), o.rolls.won + (d.rolls.won or 0), o.rolls.sum + (d.rolls.sum or 0)
                end
                if not o.first or (d.first and d.first < o.first) then o.first = d.first end
                -- Fastest: a best on the new clock wins over any older (door-to-door) one
                if d.best and not raid then
                    local k = d.bestOld and "oldBest" or "newBest"
                    if not o[k] or d.best < o[k] then o[k] = d.best end
                    o.best, o.bestOld = o.newBest or o.oldBest, not o.newBest
                end
                -- and by kind of full clear (a shared record has only the one time)
                for k, f in pairs(not raid and d.fast or {}) do
                    o.fast = o.fast or {}
                    local e = o.fast[k]
                    if not e or (e.old and not f.old) or (not e.old) == (not f.old) and f.len < e.len then o.fast[k] = f end
                end
                for b, n in pairs(d.bosses or {}) do
                    b = whole[b] or b
                    o.bosses[b] = (o.bosses[b] or 0) + n
                    if not raid then out.bosses = out.bosses + n end
                end
                -- raids stay out of the dungeon totals (Joe, 2026-12-21)
                if not raid then
                    out.runs, out.secs = out.runs + (d.runs or 0), out.secs + secs
                    out.kills, out.deaths, out.gold = out.kills + (d.kills or 0), out.deaths + (d.deaths or 0), out.gold + (d.gold or 0)
                    if d.first and (not out.since or d.first < out.since) then out.since = d.first end
                end
            end
            local rl = r.rolls or {}
            for _, k in ipairs({ "need", "greed" }) do
                local b = rl[k]
                if b then
                    out[k].n, out[k].sum, out[k].won = out[k].n + b.n, out[k].sum + b.sum, out[k].won + b.won
                end
            end
            if rl.best and (not out.best or rl.best.roll > out.best.roll) then out.best = rl.best end
            if rl.cruel and (not out.cruel or rl.cruel.roll > out.cruel.roll) then out.cruel = rl.cruel end
            if rl.robbery and (not out.robbery or rl.robbery.roll < out.robbery.roll) then out.robbery = rl.robbery end
            out.ones, out.hairWon, out.hairLost = out.ones + (rl.ones or 0), out.hairWon + (rl.hairWon or 0), out.hairLost + (rl.hairLost or 0)
            if (rl.dry or 0) > out.dry then out.dry = rl.dry end
            if (rl.hot or 0) > out.hot then out.hot = rl.hot end
            out.hundreds = out.hundreds + (rl.hundreds or 0)
            for who, e in pairs(rl.nemesis or {}) do
                local m = out.nemesis[who] or { n = 0, items = {} }
                m.n, m.class, m.guild = m.n + (e.n or 0), e.class or m.class, e.guild or m.guild
                if e.t and (not m.t or e.t > m.t) then m.t = e.t end
                for _, it in ipairs(e.items or {}) do if #m.items < 3 then m.items[#m.items + 1] = it end end
                out.nemesis[who] = m
            end
            for name, m in pairs(r.mates or {}) do
                local o = out.mates[name] or { name = name, n = 0 }
                o.n, o.class, o.guild = o.n + (m.n or 0), m.class or o.class, m.guild or o.guild
                out.mates[name] = o
            end
            for _, k in ipairs(r.kept or {}) do out.kept[#out.kept + 1] = k end
        end
    end
    -- the contents: every dungeon, then any the list doesn't know
    local rows, known, entered, halls, top = {}, {}, 0, 0, nil
    for _, e in ipairs(DG.LIST) do
        local o = out.dg[e.id] or { id = e.id, runs = 0, secs = 0, bosses = {}, log = {}, kills = 0, deaths = 0, gold = 0,
            wipes = 0, bwipes = {}, bfast = {}, feats = {}, rolls = { n = 0, won = 0, sum = 0 } }
        o.name, o.art = e.name, e.art
        rows[#rows + 1] = o
        known[e.id] = true
    end
    for id, o in pairs(out.dg) do if not known[id] then rows[#rows + 1] = o end end
    for _, o in ipairs(rows) do
        if not o.raid then halls = halls + 1 end
        if o.entered and not o.raid then entered = entered + 1 end
        if o.runs > 0 and not o.raid and (not top or o.runs > top.runs) then top = o end
    end
    for _, o in ipairs(rows) do table.sort(o.log, function(a, b) return a.t > b.t end) end
    out.rows, out.entered, out.halls, out.top = rows, entered, halls, top
    local mates = {}
    for _, m in pairs(out.mates) do if m.n >= G.minRuns then mates[#mates + 1] = m end end
    table.sort(mates, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    out.mateList = mates
    table.sort(out.kept, function(a, b) return a.t > b.t end)
    return out
end
DG.Gather = Gather

local function NameOf(rec, id)
    for _, e in ipairs(DG.LIST) do if e.id == id then return e.name end end
    local d = rec.dg[id]
    return d and d.name or "a dungeon"
end

local function Gold(c)
    c = math.floor(c or 0)
    local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
    -- no zero coin at the end, as the game writes it (art director, 3.10)
    if g > 0 then return s > 0 and (g .. "g " .. s .. "s") or (g .. "g") end
    if c <= 0 then return "none" end
    if s == 0 then return (c % 100) .. "c" end
    return c % 100 > 0 and (s .. "s " .. (c % 100) .. "c") or (s .. "s")
end

local function Hex(rgb) return ("|cff%02x%02x%02x"):format(rgb[1], rgb[2], rgb[3]) end
local function ClassHex(class)
    if class and ns.ClassColor then
        local r, g, b = ns.ClassColor(class)
        if r then return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255) end
    end
    return "|cffcccccc"
end

---------------------------------------------------------------- tooltips

-- "Fastest (full clear) 1h 14m", a line for each kind (each wing, or the
-- Emperor run). A shared record sends one time and not its kind.
local function FastTip(o)
    local keys = {}
    for k in pairs(o.fast or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local f = o.fast[k]
        LG.Tip("Fastest (" .. ns.DungeonLore.FullName(o.id, k) .. ") " .. (f.old and "about " or "") .. Dur(f.len), 0.8, 0.8, 0.8)
    end
    if #keys == 0 and o.best then LG.Tip("Fastest " .. (o.bestOld and "about " or "") .. Dur(o.best), 0.8, 0.8, 0.8) end
end
DG.FastTip = FastTip

local function DungeonTip(o)
    LG.Tip(o.name or "?")
    if not o.entered then
        LG.Tip(state.all and "Not yet entered on any character." or "Not yet entered on this character.", 0.8, 0.8, 0.8, true)
        return
    end
    LG.Tip(Plural(o.runs, o.raid and "night" or "run") .. (o.secs > 0 and (D .. Dur(o.secs) .. " inside") or ""), 0.8, 0.8, 0.8)
    if (o.cn or 0) > 0 then LG.Tip("Average run " .. Dur(o.csecs / o.cn), 0.8, 0.8, 0.8)
    elseif o.runs > 0 and o.secs > 0 then LG.Tip("Average run about " .. Dur(o.secs / o.runs), 0.8, 0.8, 0.8) end
    FastTip(o)
    local list = {}
    for b, n in pairs(o.bosses) do list[#list + 1] = { b, n } end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    if #list > 0 then
        LG.Tip(" ")
        for _, e in ipairs(list) do GameTooltip:AddDoubleLine(e[1], "slain " .. Times(e[2]), 1, 0.82, 0, 1, 1, 1) end
    end
    LG.Tip(" ")
    LG.Tip("Click to open its page.", 0.5, 0.8, 1)
end

-- The game's own tooltip for an item, at the top of ours; false (and the
-- item's name instead) when the game can't show it. 3.9.0-test14: given the
-- whole coloured link, the client's lookup failed and hid the tooltip, which
-- also dropped its owner, so every line after it went nowhere (no tooltip at
-- all on the Loot rows). So: the link's own "item:..." part first, then the
-- bare item id, and after any miss the tooltip is owned again.
function DG.ItemTip(link)
    local tip = GameTooltip
    local owner, anchor = tip:GetOwner(), tip.GetAnchorType and tip:GetAnchorType() or "ANCHOR_RIGHT"
    local function Lines() return (tip.NumLines and tip:NumLines()) or 0 end
    local function Reown() if owner and not tip:GetOwner() then tip:SetOwner(owner, anchor) end end
    local id = type(link) == "string" and link:match("item:(%d+)")
    if id and tip.SetHyperlink then
        local tries = { link:match("|H(item:[^|]+)|h"), "item:" .. id }
        for _, h in ipairs(tries) do
            local ok = pcall(tip.SetHyperlink, tip, h)
            if ok and Lines() > 0 and tip:GetOwner() then return true end
            Reown()
            tip:ClearLines()
        end
    end
    Reown()
    tip:AddLine(ItemName(link), 1, 1, 1)
    return false
end

local function KeptTip(k, rec)
    if DG.ItemTip(k.item) then GameTooltip:AddLine(" ") end
    LG.Tip(NameOf(rec, k.dg) .. (k.boss and (D .. k.boss) or "") .. D .. Day(k.t), 0.8, 0.8, 0.8)
    if k.roll then
        LG.Tip(("You won it on a %s of %d"):format(k.kind or "roll", k.roll), 1, 0.82, 0)
        for _, r in ipairs(k.rivals or {}) do
            local what = r.kind == "pass" and "passed" or ((r.kind or "") .. " " .. (r.roll or "?"))
            GameTooltip:AddDoubleLine(ClassHex(r.class) .. (r.name or "?") .. "|r", what, 1, 1, 1, 0.8, 0.8, 0.8)
        end
    end
end

---------------------------------------------------------------- build

local P

local function Build(book)
    local L = CreateFrame("Frame", nil, book) L:SetAllPoints(book)
    local R = CreateFrame("Frame", nil, book) R:SetAllPoints(book)
    P = { L = L, R = R }
    book.dg = P
    -- the contents' left page: the Record
    local I = CreateFrame("Frame", nil, L) I:SetAllPoints(L)
    local IR = CreateFrame("Frame", nil, R) IR:SetAllPoints(R)
    P.I, P.IR = I, IR
    P.head = BG.Head(I, CX, G.head, nil, true, Book.GILT_KICK)    -- the tab's opener: gold leaf (6k)
    local s = G.stats
    P.sheet = Book.Sheet(I, s, { s[1] + 6, s[2] + 30, s[3] - 16, s[4] - 4 }, { s[3] - 9, s[2] + 8, s[4] - 8 })
    P.sheet:SetContent(0)
    local o = CreateFrame("Frame", nil, I)
    o:SetAllPoints(I)
    o:SetFrameLevel(P.sheet.frame:GetFrameLevel() + 1)
    P.shead = LG.Head(o, 10, FADED)
    P.stats = {}
    for i = 1, 8 do
        P.stats[i] = { label = Str(o, "gari", 15, FADED), value = Book.Bold(Str(o, "friz", 14, INK)),
            band = Book.Solid(o, "BACKGROUND", BG.BAND, BG.BANDA) }
    end
    P.subs = { LG.Sub(I), LG.Sub(I), LG.Sub(I) }
    P.rolls = {}
    for i = 1, 7 do
        P.rolls[i] = { label = Book.Bold(Str(I, "friz", 13, INK)), of = Str(I, "gari", 14, FADED),
            avg = Book.Bold(Str(I, "garb", 15, RUBRIC)), line = Str(I, "gari", 14, INK),
            edge = Book.Solid(I, "ARTWORK", FADED, 0.5), track = Book.Solid(I, "ARTWORK", BG.TRACK, BG.TRACKA, 1),
            fill = Book.Solid(I, "ARTWORK", RUBRIC, 1, 2), tick = Book.Solid(I, "ARTWORK", INK, 1, 3) }
        local row = P.rolls[i]
        row.hot = LG.Hot(I, function() if row.k then return row.k() end return false end)
        row.hot:Hide()
    end
    P.with, P.kept = {}, {}
    for i = 1, G.mates do
        P.with[i] = { name = Book.Bold(Str(I, "friz", 13, INK)), what = Str(I, "gari", 14, FADED), line = Str(I, "friz", 13, INK) }
    end
    for i = 1, G.kept do
        local row = { name = Book.Bold(Str(I, "friz", 13, INK)), what = Str(I, "gari", 14, FADED), line = Str(I, "gari", 14, INK) }
        row.hot = LG.Hot(I, function() if row.k then KeptTip(row.k, P.rec) return true end return false end)
        P.kept[i] = row
    end
    P.leftNote = { Str(I, "gari", 15, FADED), Str(I, "gari", 15, FADED) }
    -- the contents: tiles
    P.halls = BG.Head(IR, RCX, G.head, nil, nil, Book.GILT_KICK)   -- level with the Record's dropped title (3.10, B3)
    P.tiles = {}
    for i = 1, G.tiles.rows * 2 do
        local t = { card = Book.Raised(IR, "card"), icon = Book.Tex(IR, "ARTWORK", 1),
            name = Book.Bold(Str(IR, "friz", 13, RUBRIC)), line = Str(IR, "gari", 13, FADED), rim = {},
            go = Book.Bold(Str(IR, "friz", 14, RUBRIC)) }
        for k = 1, 4 do t.rim[k] = Book.Solid(IR, "BORDER", G.hover, 1, 7) t.rim[k]:Hide() end
        t.hot = LG.Hot(IR, function() if t.o then DungeonTip(t.o) return true end return false end,
            function() if t.o then DG.Open(t.o.id) end end)
        -- 6h, as the Ledger's contents: the card grows and lifts, edged in gilt
        local function Hover(on)
            local r = t.rect
            if not r then return end
            local g = on and 2 or 0
            local x0, y0, x1, y1 = r[1] - g, r[2] - g, r[3] + g, r[4] + g
            t.card:Set(x0, y0, x1, y1, on)
            Rim(t.rim, x0, y0, x1, y1)
            for k = 1, 4 do t.rim[k]:SetShown(on) end
        end
        t.hot:HookScript("OnEnter", function() if t.o then Hover(true) Book.Sound("hover", t) end end)
        t.hot:HookScript("OnLeave", function() Hover(false) end)
        P.tiles[i] = t
    end
    P.empty = Str(IR, "gari", 15, FADED)

    local ft = Book.Footer(L)
    P.foot = ft
    -- a dungeon's own pages (ChronDungeonPage.lua)
    DG.BuildPage(L, R, ft)
    P.prev = ft:Arrow("prev", function()
        if state.open then DG.Open(nil) else DG.Turn(state.page - 1) end
    end)
    P.next = ft:Arrow("next", function() DG.Turn(state.page + 1) end)
    P.count = ft:Count("")
    -- back to the index from a dungeon's page (Foot:Home; Joe 2026-12-17:
    -- "no easy way to get to the index from the dungeon pages")
    P.home = ft:Home("The Dungeons", function() DG.Open(nil) end, function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("The Dungeons", 1, 1, 1)
        GameTooltip:AddLine("Back to the dungeons' index.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    P.toggle = ft:Switch(function(i)
        Chron.who = i
        local who = DG.WHO[i]
        if state.who == who then return end
        state.who, state.page = who, 1
        Book.Sound("view")
        Chron.Render()
    end, { nil, function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        LG.Tip(LG.MINE_LABEL)
        LG.Tip("Every character's dungeon runs and loot rolls added together.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end, function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        LG.Tip("Guild")
        LG.Tip("The dungeon records your guildmates with Warpath have shared.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end, function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        LG.Tip("Allies")
        LG.Tip("The dungeon records your allies have shared.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end, function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        LG.Tip(LG.CIRCLE_LABELS[3])
        LG.Tip("Your characters, your guild and your allies together, each player once.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end }, 5)
end

---------------------------------------------------------------- draw
local function HideRow(row)
    for k, v in pairs(row) do
        if k ~= "o" and k ~= "k" and type(v) == "table" and v.Hide then LG.Show(v, false) end
    end
end

-- Centred lines, one font string each (book text doesn't wrap); no text hides them.
local function Lines(list, text, x, y, step)
    for i, fs in ipairs(list) do
        if text and text[i] then
            Set(fs, text[i]) Put(fs, x, y + (i - 1) * step, "m") fs:Show()
        else
            fs:Hide()
        end
    end
end

local function Stats(rec)
    local s = G.stats
    P.sheet:Repaint()
    P.shead:Set("TOTALS", s[1] + 12, s[2] + 22, "l")
    local won = rec.need.won + rec.greed.won
    local list = {
        -- every run counts (five Deadmines runs are five), and the average run
        { "Runs", tostring(rec.runs) }, { "Average run", rec.runs > 0 and Dur(rec.secs / rec.runs) or "none" },
        { "Time inside", rec.secs > 0 and Dur(rec.secs) or "none" }, { "Bosses slain", tostring(rec.bosses) },
        { "Mobs slain", tostring(rec.kills) }, { state.who == "me" and "Your deaths" or "Deaths", tostring(rec.deaths) },
        { "Rolls won", (rec.need.n + rec.greed.n) > 0 and (math.floor(won / (rec.need.n + rec.greed.n) * 100 + 0.5) .. "%") or "none" }, { "Gold looted", Gold(rec.gold) },
    }
    for i, row in ipairs(P.stats) do
        local col = (i - 1) % 2 + 1
        local line = math.floor((i - 1) / 2)
        local y = s.y + line * s.lh
        local e = list[i]
        Set(row.label, e[1]) Put(row.label, s.col[col], y, "l") row.label:Show()
        Set(row.value, e[2]) Put(row.value, s.valX[col], y, "r") LG.Show(row.value, true)
        if col == 1 then
            Book.Box(row.band, s[1] + 6, y - 17, s[3] - 16, y + 6) row.band:SetShown(line % 2 == 0)
        else
            row.band:Hide()
        end
    end
end

-- The three lists under the sheet; a list with nothing in it is left out.
local function Lists(rec)
    local y = G.stats[4] + 21
    local sub = 0
    local function Head(text)
        sub = sub + 1
        P.subs[sub]:Set(text, G.x0, y + 8, G.x1)
        P.subs[sub]:SetShown(true)
        y = y + 30
    end
    for _, s in ipairs(P.subs) do s:SetShown(false) end
    for _, t in ipairs({ P.rolls, P.with, P.kept }) do for _, row in ipairs(t) do HideRow(row) row.k = nil end end
    -- loot rolls
    local lines = {}
    for _, k in ipairs({ "need", "greed" }) do
        local b = rec[k]
        if b.n > 0 then
            lines[#lines + 1] = { bar = true, label = k == "need" and "Need" or "Greed",
                of = b.n .. " rolled, won " .. b.won, avg = math.floor(b.sum / b.n + 0.5) }
        end
    end
    -- the fun ones, in plain words (Joe, 22:57Z: "below average IQ friends
    -- are going to struggle"); the best roll ends at 100 for everyone
    if rec.cruel then
        lines[#lines + 1] = { label = "Cruellest loss",
            line = ("your %d lost to %s %d"):format(rec.cruel.roll, An(rec.cruel.beat or 100), rec.cruel.beat or 100) }
    end
    if rec.robbery then
        lines[#lines + 1] = { label = "Luckiest win",
            line = ("your %d beat %s %d"):format(rec.robbery.roll, An(rec.robbery.beat or 0), rec.robbery.beat or 0) }
    end
    local nem, nn = nil, 0
    for who, e in pairs(rec.nemesis) do if e.n > nn or (e.n == nn and nem and who < nem) then nem, nn = who, e.n end end
    if nem and nn >= 2 then
        local e = rec.nemesis[nem]
        lines[#lines + 1] = { label = "Nemesis", name = nem, ink = Book.ClassInk(e.class), line = "beat you " .. Times(nn),
            tip = function()
                LG.Tip(nem)
                LG.Tip((e.class and (e.class:sub(1, 1) .. e.class:sub(2):lower()) or "") .. (e.guild and (D .. "<" .. e.guild .. ">") or ""), 0.8, 0.8, 0.8)
                LG.Tip("Beat you on " .. Plural(nn, "roll") .. (e.t and (D .. "last " .. Day(e.t)) or ""), 1, 1, 1)
                for _, it in ipairs(e.items or {}) do LG.Tip("Took " .. it, 0.8, 0.8, 0.8) end
                return true
            end }
    end
    if rec.hot >= 2 or rec.hundreds > 0 then
        local bits = {}
        if rec.hot >= 2 then bits[#bits + 1] = "won " .. rec.hot .. " in a row" end
        if rec.hundreds > 0 then bits[#bits + 1] = "rolled 100 " .. Times(rec.hundreds) end
        lines[#lines + 1] = { label = "Good luck", line = table.concat(bits, D) }
    end
    if rec.dry >= 3 or rec.ones > 0 then
        local bits = {}
        if rec.dry >= 3 then bits[#bits + 1] = "lost " .. rec.dry .. " in a row" end
        if rec.ones > 0 then bits[#bits + 1] = "rolled 1 " .. Times(rec.ones) end
        lines[#lines + 1] = { label = "Bad luck", line = table.concat(bits, D) }
    end
    if #lines > 0 then
        Head("Loot rolls")
        local lx, rx = G.nameX, G.x1
        for i, e in ipairs(lines) do
            local row = P.rolls[i]
            Set(row.label, e.label) Put(row.label, lx, y, "l") LG.Show(row.label, true)
            if e.bar then
                Set(row.of, e.of) Put(row.of, lx + 58, y, "l") row.of:Show()
                local bx0, bx1 = rx - 100, rx
                Set(row.avg, "average " .. e.avg) Put(row.avg, bx0 - 12, y, "r") LG.Show(row.avg, true)
                Book.Box(row.edge, bx0, y - 11, bx1, y - 1) Book.Box(row.track, bx0 + 1, y - 10, bx1 - 1, y - 2)
                Book.Box(row.fill, bx0 + 1, y - 10, bx0 + 1 + math.floor(98 * e.avg / 100), y - 2)
                Book.Box(row.tick, bx0 + 50, y - 14, bx0 + 51, y + 2)
                row.edge:Show() row.track:Show() row.fill:Show() row.tick:Show()
            else
                local lx2 = lx + 104
                row.k = nil
                if e.name then
                    -- a name you can hover: who they are, what they took
                    Set(row.of, e.name) Book.Color(row.of, e.ink or INK) Put(row.of, lx2, y, "l") row.of:Show()
                    lx2 = lx2 + Wpx(row.of) + 6
                    row.k = e.tip
                    Book.Box(row.hot, lx + 100, y - 16, lx2, y + 5) row.hot:Show()
                end
                Set(row.line, e.line) Book.Color(row.line, FADED) Put(row.line, lx2, y, "l") row.line:Show()
            end
            y = y + G.step
        end
    end
    -- companions: two runs together or more, most first, the top few
    local function Note(row, text)
        Set(row.what, text) Book.Color(row.what, FADED) Put(row.what, G.nameX, y, "l") row.what:Show()
        y = y + G.step
    end
    if #rec.mateList == 0 then
        Head("Companions")
        Note(P.with[1], "Anyone you clear a boss with twice is named here.")
    else
        Head("Companions")
        for i, row in ipairs(P.with) do
            local m = rec.mateList[i]
            if m then
                Set(row.name, m.name:match("^[^%-]+")) Book.Color(row.name, Book.ClassInk(m.class) or INK)
                Put(row.name, G.nameX, y, "l") LG.Show(row.name, true)
                Book.HoverName(row.name, m.class and Book.WhoIs(row.name:GetText(), m.class, { key = m.name, guild = m.guild }) or nil)
                local what = m.guild and ("<" .. m.guild .. ">") or (m.class and m.class:lower() or "")
                Set(row.what, Book.InkWords(what)) Put(row.what, G.nameX + Wpx(row.name) + 6, y, "l") row.what:Show()
                Set(row.line, Plural(m.n, "run") .. " together") Put(row.line, G.x1, y, "r") LG.Show(row.line, true)
                y = y + G.step
            end
        end
    end
    -- kept from the dungeons: the latest few; hover for the roll
    if #rec.kept == 0 then
        Head("Kept from the dungeons")
        Note(P.kept[1], "Gear you win and wear for half an hour is written here.")
    else
        Head("Kept from the dungeons")
        for i, row in ipairs(P.kept) do
            local k = rec.kept[i]
            if k then
                row.k = k
                Set(row.name, ItemName(k.item)) Book.Color(row.name, DG.QUALITY[k.q] or INK)
                Put(row.name, G.nameX, y, "l") LG.Show(row.name, true)
                Set(row.what, SLOT[k.slot] or "") Put(row.what, G.nameX + Wpx(row.name) + 6, y, "l") row.what:Show()
                Set(row.line, NameOf(rec, k.dg) .. ", " .. Day(k.t)) Put(row.line, G.x1, y, "r") row.line:Show()
                Book.Box(row.hot, G.nameX - 4, y - 16, G.x1 + 4, y + 5) row.hot:Show()
                y = y + G.step
            end
        end
    end
end


-- Show or hide a Book.Raised card (it has no SetShown of its own).
local function RaisedShown(r, on)
    for _, x in ipairs(r.sh) do x:SetShown(on) end
    for _, x in ipairs(r.edge) do x:SetShown(on) end
    for _, k in ipairs({ "face", "tone", "warm", "sheen", "lipT", "lipL", "lowB", "lowR" }) do
        if r[k] then r[k]:SetShown(on) end
    end
end

-- A gilt rim round a box (the hover).

local function Tiles(rec)
    local T = G.tiles
    local per = #P.tiles
    local pages = math.max(1, math.ceil(#rec.rows / per))
    state.page = math.max(1, math.min(state.page, pages))
    local first = (state.page - 1) * per
    for i, t in ipairs(P.tiles) do
        -- down the left column, then the right: the contents read in order
        local col = i <= T.rows and 1 or 2
        local r = (i - 1) % T.rows
        local o = rec.rows[first + i]
        t.o = o
        if o then
            local x0, y0 = T.x[col], T.top + r * T.pitch
            local x1, y1 = x0 + T.w, y0 + T.h
            -- every tile opens its dungeon, so every tile is a raised card
            -- (6h); the ones not yet entered print faded
            RaisedShown(t.card, true)
            t.card:Set(x0, y0, x1, y1)
            t.rect = { x0, y0, x1, y1 }
            for k = 1, 4 do t.rim[k]:Hide() end
            Set(t.go, ">") Book.Color(t.go, o.entered and RUBRIC or FADED) Put(t.go, x1 - 11, (y0 + y1) / 2 + 6, "r") LG.Show(t.go, true)
            local E = DG.TILE[o.art or ""]
            if E then
                local cy = (y0 + y1) / 2
                Book.Sub(t.icon, o.entered and E.run or E.unrun)
                t.icon:SetBlendMode("BLEND")
                Book.Box(t.icon, x0 + 4, cy - T.icon / 2, x0 + 4 + T.icon, cy + T.icon / 2)
                t.icon:Show()
            else
                t.icon:Hide()
            end
            local tx = x0 + T.icon + 10
            Set(t.name, o.name or "?") Book.Color(t.name, o.entered and RUBRIC or FADED)
            t.name:SetAlpha(o.entered and 1 or 0.75)
            -- one line: the name, centred on the tile (runs and times are on
            -- its page and in its tooltip); entered in rubric, not yet faded
            local my = math.floor((y0 + y1) / 2 + 5)
            -- a long name keeps 6 px from its ">" (S1; "Blackfathom Deeps" at
            -- the game's width, D4): nearer the emblem first, then cut
            local room = (x1 - 11 - Book.Wpx(t.go) - 6) - tx
            local over = Book.Wpx(t.name) - room
            if over > 0 then
                local pull = math.min(over, 4)
                tx, room, over = tx - pull, room + pull, over - pull
                if over > 0 then
                    local cut = o.name or "?"
                    while #cut > 1 and Book.Wpx(t.name) > room do cut = cut:sub(1, -2) Set(t.name, cut .. "\226\128\166") end
                end
            end
            Put(t.name, tx, my, "l")
            if o.entered then LG.Show(t.name, true) else t.name:Show() end
            t.line:Hide()
            Book.Box(t.hot, x0, y0, x1, y1) t.hot:Show()
        else
            RaisedShown(t.card, false) t.icon:Hide() LG.Show(t.name, false) t.line:Hide() t.hot:Hide() LG.Show(t.go, false)
            t.rect = nil
            for k = 1, 4 do t.rim[k]:Hide() end
        end
    end
    return pages
end

local function Find(rec, id)
    for _, o in ipairs(rec.rows) do if o.id == id then return o end end
end

-- A dungeon's own page: its emblem and figures, the bosses; the last run.
local function SheetShown(sh, on)
    for _, part in ipairs({ "frame", "raised" }) do if sh[part] then sh[part]:SetShown(on) end end
    if sh.print then sh.print:SetShown(on and Book.RAISED.frame and true or false) end
end

local function Render()
    local book = Chron.book
    book.left.number:SetText("") book.right.number:SetText("")
    local rec = Gather()
    P.rec = rec
    local o = state.open and Find(rec, state.open)
    if state.open and not o then state.open = nil end
    P.I:SetShown(not o) P.IR:SetShown(not o)
    if not o then DG.HidePage() end
    P.next:Hide()
    if o then
        DG.RenderPage(rec, o)
        P.prev:Set("The Dungeons", true)
        P.foot:Count("")
        P.home:Show()
    else
        local kick
        if rec.runs > 0 then
            kick = (rec.top and ("most run: " .. rec.top.name .. D) or "") .. "since " .. Day(rec.since or time())
        else
            kick = "begins with your first dungeon"
        end
        P.head:Set("The Record", kick)
        local shared = state.who == "guild" or state.who == "allies" or state.who == "circles"
        if rec.runs == 0 and rec.need.n + rec.greed.n == 0 then
            for _, row in ipairs(P.stats) do HideRow(row) end
            P.shead:SetShown(false)
            for _, part in ipairs({ "frame", "raised" }) do if P.sheet[part] then P.sheet[part]:SetShown(false) end end
            if P.sheet.print then P.sheet.print:SetShown(false) end
            for _, s in ipairs(P.subs) do s:SetShown(false) end
            for _, t in ipairs({ P.rolls, P.with, P.kept }) do for _, row in ipairs(t) do HideRow(row) end end
            Lines(P.leftNote, shared and { "Nothing shared yet. Their dungeon records", "arrive when they're online with Warpath." }
                or { "The first dungeon you enter begins this record:", "your totals, loot rolls and the friends at your side." }, CX, G.empty.left, 20)
        else
            Lines(P.leftNote)
            for _, part in ipairs({ "frame", "raised" }) do if P.sheet[part] then P.sheet[part]:SetShown(true) end end
            if P.sheet.print then P.sheet.print:SetShown(Book.RAISED.frame and true or false) end
            P.shead:SetShown(true)
            Stats(rec)
            Lists(rec)
        end
        -- every row counts: the Classic list plus any other dungeon this realm
        -- has that you've entered (Forever's own, as City of Dalaran)
        P.home:Hide()
        P.halls:Set("The Dungeons", rec.entered .. " of " .. rec.halls .. " entered")
        local pages = Tiles(rec)
        if state.page > 1 then P.prev:Set("Earlier", true) else P.prev:Hide() end
        if state.page < pages then P.next:Set("More", true) end
        P.foot:Count(pages > 1 and ("page " .. state.page .. " of " .. pages) or "")
        P.empty:Hide()
    end
    local chosen = 1
    for i, w in ipairs(DG.WHO) do if w == state.who then chosen = i end end
    P.toggle:Set({ BG.Me(), LG.MINE_LABEL, LG.CIRCLE_LABELS[1], LG.CIRCLE_LABELS[2], LG.CIRCLE_LABELS[3] }, chosen, nil, { [2] = true })
    P.foot:Lay()
end

-- Page the contents (the Record stays).
function DG.Turn(n)
    if n == state.page then return end
    state.page = n
    Book.Sound("turn")
    Chron.Render()
end

-- Open a dungeon's own page (nil: back to the contents).
function DG.Open(id)
    if id ~= state.open then DG.Topic("runs") end
    state.open = id
    Book.Sound(id and "card" or "back")
    Chron.Render()
end

Chron.pages.dungeons = { Build = Build, Render = Render,
    Home = function() if state.open or state.page ~= 1 then state.open, state.page = nil, 1 Chron.Render() end end,
    -- the top bookmark from another chapter: the contents
    First = function() state.open, state.page = nil, 1 end,
    -- the shared footer choice (Chron.who); a new choice starts at page 1
    Who = function(i)
        local who = DG.WHO[i] or "me"
        if state.who ~= who then state.who, state.page = who, 1 end
    end }

function DG.Frames() return P end

-- for ChronDungeonPage.lua
local function Clock(s) s = math.floor(s + 0.5) return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
DG.U = { Dur = Dur, Day = Day, Plural = Plural, Gold = Gold, ItemName = ItemName, ClassHex = ClassHex, Times = Times,
    Clock = Clock, RaisedShown = RaisedShown }
