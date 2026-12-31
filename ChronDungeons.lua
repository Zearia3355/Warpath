-- Warpath: the chronicle's Dungeons tab (3.9.0; laid out afresh in 3.10.5)
-- Left: the Record. A bordered panel of totals, then a sheet with two tabs:
-- At a glance (where the hours went, your loot rolls, companions, gear kept)
-- and Run history (every run, by month). Right: the dungeons as cards, and
-- behind their second tab the raids (ChronRaids.lua, which has a Record of
-- its own). A card opens its place: ChronDungeonPage.lua for a dungeon,
-- ChronRaids.lua for a raid. Joe's picks over five rounds, 2026-12-21/22: the
-- Record's own lettering in tables, a border round the totals, red bars,
-- lists that scroll in their own window. Drawn with Book.Pen (BookPen.lua).
-- The numbers are Deeds.lua's, WarpathGlobal.dgChars.
local ADDON, ns = ...
local Book, Chron, LG, BG = ns.Book, ns.Chron, ns.ChronLedger, ns.ChronBattle
local INK, FADED, RUBRIC = Book.INK, Book.FADED, Book.RUBRIC
local CX, RCX = LG.G.CX, LG.G.RCX
local D = " \194\183 "

local gdb
ns.OnBind(function() gdb = ns.gdb end)

-- Geometry, render px.
local G = {
    panel = { 96, 166, 502, 252 }, sheet = { 96, 264, 502, 640 },      -- the Record: its totals, its tables
    right = { 590, 160, 996, 640 },                                    -- the right page's table, and where the cards' tabs hang
    cards = { x = { 594, 790 }, w = 188, h = 48, gap = 8, art = 44, head = 29, air = 7, pad = 6, win = { 578, 154, 984, 638 }, bar = 989 },
    minRuns = 2,
}
local DG = { G = G }
ns.ChronDungeons = DG
-- who: "me", "all" (every character), "guild" or "allies" (what they shared
-- and your own characters among them: Joe, 2026-12-22, "the whole group together"),
-- "circles" (3.9.0, test13 D6/K2: yours, the guild's and your allies' together,
-- each player once, like the Ledger's and BGs' last tab);
-- open: the instanceID of the place whose page is open, or nil for the cards;
-- run: the time of the run that is open on its page (a raid's night too);
-- hall: which cards, "dungeons" or "raids"; tab: the Record's, "glance" or
-- "history"; folded: the months put away in a list
local state = { who = "me", hall = "dungeons", tab = "glance", folded = {} }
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
    { id = 230, name = "Blackrock Depths", art = "brd" }, { id = 229.1, name = "Lower Blackrock Spire", art = "lbrs" },
    { id = 229.2, name = "Upper Blackrock Spire", art = "ubrs" },
    { id = 429, name = "Dire Maul", art = "diremaul" }, { id = 289, name = "Scholomance", art = "scholomance" },
    { id = 329, name = "Stratholme", art = "stratholme" },
}
-- Where Forever's own go among them, by level (after how many of the list).
local AFTER = { ["Hall of Thanes"] = 6.1, ["Ruins of Lordaeron"] = 6.2, ["Excavation Site: Wetlands"] = 8.1, ["Krol'dok Stronghold"] = 13.1,
    ["The Drowned City"] = 13.2, ["Alcaz Prison"] = 15.1, ["Blackmaw Hold"] = 15.2, ["The Shaper's Terrace"] = 20.1, ["Shaper's Terrace"] = 20.1 }
-- The atlas's cells, packed by tools (notable-events build/art/pack_rows.py): 8 a row.
local PACK = { "ragefire", "wailing", "deadmines", "shadowfang", "blackfathom", "stockade", "gnomeregan", "kraul",
    "scarlet", "downs", "uldaman", "zulfarrak", "maraudon", "sunken", "brd", "lbrs", "ubrs", "diremaul",
    "scholomance", "stratholme", "dalaran", "forever",
    "hyjal", "barrow", "onyxia", "core", "blackwing", "zulgurub", "ruins", "temple", "naxxramas" }     -- the raids: tools/art/raid_emblems.py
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
    local whole = math.floor(id)      -- (a half of Blackrock Spire: its loot is filed under the game's own ID)
    for id, e in pairs(r.loot or {}) do
        if type(e) == "table" and not got[id] and In(e.t) and (not e.dg or e.dg == whole) then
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

-- The runs with a boss of the character you're on that its dungeons' logs
-- have let go (ten a dungeon), from Life's list, which has every one: into
-- o.older = { { t, party = { first names } } }. Returns how many raid visits
-- each companion was on.
local function Older(r, dg)
    local raids = {}
    for _, x in ipairs(ns.Life and ns.Life.Company and ns.Life.Company() or {}) do
        local d = r.dg and r.dg[x.dg]
        if ns.Deeds.IsRaid(x.dg) or d and d.raid then
            for _, name in ipairs(x.party) do raids[name] = (raids[name] or 0) + 1 end
        else
            local halves, logged = ns.DungeonLore and ns.DungeonLore.HALVES[x.dg], false
            for _, id in ipairs(halves or { x.dg }) do
                for _, run in ipairs(r.dg and r.dg[id] and r.dg[id].log or {}) do
                    -- (Life's times are to the minute)
                    if run.t <= x.stop + 60 and x.t <= run.t + math.max(run.door or 0, run.len or 0) then logged = true end
                end
            end
            local o = dg[halves and halves[x.half or 1] or x.dg]
            if o and not logged then
                o.older = o.older or {}
                o.older[#o.older + 1] = { t = x.t, party = x.party }
            end
        end
    end
    return raids
end
-- The same from a log, for a character Life isn't open for.
local function RaidVisits(r)
    local raids = {}
    for id, d in pairs(r.dg or {}) do
        if ns.Deeds.IsRaid(id) or d.raid then
            for _, run in ipairs(d.log or {}) do
                for _, p in ipairs(#(run.bosses or {}) > 0 and run.party or {}) do raids[p.name] = (raids[p.name] or 0) + 1 end
            end
        end
    end
    return raids
end

-- One record from this character's (or every character's) dgChars.
local function Gather()
    -- me / all: this account's characters; guild / allies: what they shared
    -- (WarpathGlobal.dgShared[who][their name] = a record of the same shape)
    -- and your characters among them; circles: all of these. Every record
    -- once, keyed by player: your own win over what was shared, and a
    -- guildmate who's also an ally counts once.
    local who = state.who
    local mychars = gdb and type(gdb.dgChars) == "table" and gdb.dgChars or {}
    local chars = mychars
    if who ~= "me" and who ~= "all" then
        chars = {}
        for _, circle in ipairs(who == "circles" and { "allies", "guild" } or { who }) do
            for k, r in pairs(ns.DgShare and ns.DgShare.Records(circle) or {}) do chars[k] = r end
        end
        -- without a guild, Guild has nobody in it
        local In = who == "circles" and function() return true end
            or not (who == "guild" and not IsInGuild()) and ns.BattleStats.MineIn(who) or function() end
        for k, r in pairs(mychars) do if In(k) then chars[k] = r end end
    end
    local me = ns.myFull or ns.myName
    local mine = who == "me"
    local out = { dg = {}, need = { n = 0, sum = 0, won = 0 }, greed = { n = 0, sum = 0, won = 0 },
        by = {}, months = {}, mates = {}, kept = {}, nemesis = {}, ones = 0, hairWon = 0, hairLost = 0, dry = 0, hot = 0, hundreds = 0, runs = 0, secs = 0, bosses = 0, kills = 0, deaths = 0, gold = 0 }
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
            r = ns.Deeds.Split(ns.Deeds.View(r))
            -- your characters together: each is in its own dungeons' Party tabs
            -- (Joe, 2026-12-22; a run writes down only who was with you)
            local shown = ns.DisplayName and ns.DisplayName(key) or key
            local own = not mine and mychars[key] and { name = shown, class = r.class, all = 0 }
            -- whose the figures are (DG.WhoTip); what isn't shared stays nil
            local none = mychars[key] and 0 or nil
            local pr = r.rolls or {}
            local part = { name = shown, class = r.class, rolls = (pr.need and pr.need.n or 0) + (pr.greed and pr.greed.n or 0),
                won = (pr.need and pr.need.won or 0) + (pr.greed and pr.greed.won or 0) }
            out.by[#out.by + 1] = part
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
                if d.last and d.last > (o.last or 0) then o.last = d.last end
                o.guess = o.guess or d.guess
                o.kills, o.deaths, o.gold = o.kills + (d.kills or 0), o.deaths + (d.deaths or 0), o.gold + (d.gold or 0)
                o.goods = (o.goods or 0) + (d.goods or 0)
                local slain = 0
                for _, n in pairs(d.bosses or {}) do slain = slain + n end
                o.by = o.by or {}
                o.by[#o.by + 1] = { part = part, runs = d.runs or 0, secs = secs, bosses = slain, kills = d.kills or 0, deaths = d.deaths or 0,
                    guess = d.guess, gold = d.gold or none, wipes = d.wipes or none, best = not raid and d.best or nil, old = d.bestOld,
                    fn = 0, fsecs = 0, cn = d.clk and d.clk.n, csecs = d.clk and d.clk.secs, rolls = d.rolls and d.rolls.n or none, won = d.rolls and d.rolls.won or none }
                -- your farms here (Farm.lua): their own page, and out of every average
                if mychars[key] and d.farm and not raid then
                    local e, fr = o.by[#o.by], ns.Farm.Records(d.farm.farms)
                    e.farmN, e.farmSecs = fr.runs, fr.secs
                    out.farmN, out.farmSecs = (out.farmN or 0) + fr.runs, (out.farmSecs or 0) + fr.secs
                    -- (yours alone: a circle's page has no Farming tab)
                    o.farm = (mine or who == "all") and (o.farm or { farms = {}, bfast = {}, door = {}, runs = {} }) or nil
                    for _, f in ipairs(o.farm and d.farm.farms or {}) do o.farm.farms[#o.farm.farms + 1] = f end
                    for t, s in pairs(o.farm and d.farm.door or {}) do o.farm.door[t] = s end
                    for _, x in ipairs(o.farm and ns.Farm.Runs(d) or {}) do o.farm.runs[#o.farm.runs + 1] = x end
                    for b, s in pairs(o.farm and d.farm.bfast or {}) do if not o.farm.bfast[b] or s < o.farm.bfast[b] then o.farm.bfast[b] = s end end
                end
                -- the average beside Fastest: the same runs, full clears (a shared record has none)
                if not raid and ns.Deeds.Fulls then
                    local e = o.by[#o.by]
                    for k, f in pairs(ns.Deeds.Fulls(id, d)) do
                        o.full = o.full or {}
                        local m = o.full[k] or { n = 0, secs = 0 }
                        m.n, m.secs = m.n + f.n, m.secs + f.secs
                        o.full[k], e.fn, e.fsecs = m, e.fn + f.n, e.fsecs + f.secs
                    end
                    o.fn, o.fsecs = (o.fn or 0) + e.fn, (o.fsecs or 0) + e.fsecs
                end
                -- the 3.10 run clock: first fight to last boss (d.clk); older times were door to door
                if d.clk then o.cn, o.csecs = (o.cn or 0) + (d.clk.n or 0), (o.csecs or 0) + (d.clk.secs or 0) end
                if own and not raid and (d.runs or 0) > 0 then
                    local last = d.last or 0
                    for _, run in ipairs(d.log or {}) do last = math.max(last, run.t or 0) end
                    own.all = own.all + d.runs
                    o.own = o.own or {}
                    o.own[#o.own + 1] = { by = own, n = d.runs, t = last }
                end
                local logged = {}
                for _, run in ipairs(d.log or {}) do o.log[#o.log + 1] = run logged[run.t or 0] = true end
                -- runs the log has let go: one line each (Deeds.Hist)
                for _, h in ipairs(ns.Deeds.Hist(d)) do
                    if not logged[h.t] then o.old = o.old or {} o.old[#o.old + 1] = h end
                end
                for b, n in pairs(d.bdeaths or {}) do o.bdeaths = o.bdeaths or {} o.bdeaths[b] = (o.bdeaths[b] or 0) + n end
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
            ns.Deeds.RollMonths(r.rolls)
            for id, m in pairs(rl.months or {}) do
                local o = out.months[id] or { id = id, need = { n = 0, won = 0 }, greed = { n = 0, won = 0 }, by = {} }
                out.months[id] = o
                for _, k in ipairs({ "need", "greed" }) do o[k].n, o[k].won = o[k].n + m[k].n, o[k].won + m[k].won end
                o.by[#o.by + 1] = { name = shown, class = r.class, n = m.need.n + m.greed.n, won = m.need.won + m.greed.won }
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
            -- the saved count has raid visits in it; raids stay out of the dungeon totals
            local raids = key == me and Older(r, out.dg) or {}
            if not next(raids) then raids = RaidVisits(r) end
            for name, m in pairs(r.mates or {}) do
                local o = out.mates[name] or { name = name, n = 0 }
                o.n, o.class, o.guild = o.n + math.max(0, (m.n or 0) - (raids[name] or 0)), m.class or o.class, m.guild or o.guild
                if (m.last or 0) > (o.last or 0) then o.last = m.last end
                out.mates[name] = o
            end
            for _, k in ipairs(r.kept or {}) do
                local half = ns.DungeonLore and ns.DungeonLore.HALVES[k.dg]
                if half then k = setmetatable({ dg = half[k.boss and ns.DungeonLore.HalfOf(k.dg, k.boss) or 1] }, { __index = k }) end
                out.kept[#out.kept + 1] = k
            end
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
    local place = {}
    for i, e in ipairs(DG.LIST) do place[e.id] = i end
    for id, o in pairs(out.dg) do
        if not known[id] then rows[#rows + 1] = o place[id] = AFTER[o.name or ""] or 30 end
        local r = o.raid and ns.DungeonLore and ns.DungeonLore.Raid(id)
        if r then o.art, o.name = r.art, r.name end
        -- a raid only looked into (no night of it) isn't entered yet
        if o.raid and o.runs == 0 then o.entered = nil end
    end
    table.sort(rows, function(a, b)
        if place[a.id] ~= place[b.id] then return place[a.id] < place[b.id] end
        return a.id < b.id
    end)
    for _, o in ipairs(rows) do
        if not o.raid then halls = halls + 1 end
        if o.entered and not o.raid then entered = entered + 1 end
        if o.runs > 0 and not o.raid and (not top or o.runs > top.runs) then top = o end
    end
    for _, o in ipairs(rows) do
        table.sort(o.log, function(a, b) return a.t > b.t end)
        if o.farm then table.sort(o.farm.farms, function(a, b) return a.t > b.t end) end
    end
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

---------------------------------------------------------------- shared by the pages

-- A name as a table has it: the first name, unless it starts with "The".
local function Short(name)
    name = tostring(name or "?"):match("^[^%-]+")
    return name:find("^The ") and name or name:match("^%S+") or name
end
-- "Hall of Thanes" stays; "The Shaper's Terrace" drops its article in a table.
local function Name(o)
    local info = ns.DungeonLore and ns.DungeonLore.BY[o.id]
    return info and info.brief or ((o.name or "?"):gsub("^The Shaper", "Shaper"))
end
-- "~" before a figure that's partly shared out by estimate (Deeds.Halves)
local function Guess(o) return o.guess and "~" or "" end
-- Why a place that was entered has no runs to show: a circle's records are
-- totals; your own runs may be older than the ones kept whole.
local function Untold(o, what)
    if o.guess or state.who == "me" or state.who == "all" then return "Only the totals of these older runs were kept." end
    return "Only " .. (what == "runs of it" and "its totals are shared, not its runs." or "their totals are shared, not their " .. what .. ".")
end

-- A run's time as every page gives it: seconds, and "~" when it's no more than
-- a guess. A restored run within minutes of the fastest full clear is that
-- clear, so it says the same time.
local function Time(o, run)
    -- (a farm's run: door to door, also one saved by the other clock)
    local door = run.farm and o.farm and o.farm.door[run.t]
    if door then return door, "" end
    if o.best and not o.bestOld and run.estimated and run.len and math.abs(run.len - o.best) < 180 then return o.best, "" end
    return run.len or 0, (run.estimated or not run.clk) and "~" or ""
end
-- The bosses of a run, each once, by the names its place has them under.
local function Seen(o, run)
    local s, l = {}, {}
    for _, b in ipairs(run.bosses or {}) do
        local c = o.raid and ns.DungeonLore.RaidBoss(o.id, b) or ns.DungeonLore.CanonicalBoss(o.id, o.name, b)
        if not s[c] then s[c] = true l[#l + 1] = c end
    end
    return l
end
-- Every run of a place, newest first: the whole ones and the one-line ones.
local function Runs(o)
    local out = {}
    for _, run in ipairs(o.log) do
        out[#out + 1] = { o = o, run = run, t = run.t, len = run.farm and Time(o, run) or run.len or 0, n = #Seen(o, run), deaths = run.deaths, gold = run.gold, farm = run.farm }
    end
    for _, h in ipairs(o.old or {}) do
        out[#out + 1] = { o = o, t = h.t, len = h.farm and Time(o, h) or h.len, n = h.n, deaths = h.deaths, gold = h.gold, line = h, farm = h.farm }
    end
    table.sort(out, function(a, b) return a.t > b.t end)
    return out
end
-- Figures in coloured ink on the summary (Joe, round three).
local TIME, EPIC, CREAM = { 52, 66, 104 }, DG.QUALITY[4], { 250, 232, 196 }

-- The summary panel: eight figures, four to a row, in a border of their own.
-- list: { label, value, ink | "money" }.
local function Panel(pen, list)
    local p = G.panel
    pen:Sheet(p)
    for i, e in ipairs(list) do
        local x, y = p[1] + 8 + 97.5 * ((i - 1) % 4 + 0.5), p[2] + 17 + math.floor((i - 1) / 4) * 37
        if e.tip then pen:Row(x - 46, y - 12, x + 46, y + 23, e.tip) end
        pen:Cap(e[1], x, y, "m")
        if e[3] == "money" and (e[2] or 0) > 0 then pen:Money(e[2], x, y + 18, 17, "m")
        else pen:Text("garb", 17, e[2] and e[3] ~= "money" and e[3] or FADED, e[3] == "money" and "none" or e[2] or "none", x, y + 18, "m") end
    end
    for i = 1, 3 do pen:Upright(p[1] + 8 + 97.5 * i, p[2] + 10, p[4] - 9) end
end
-- Bands under every other row of a short table.
local function Bands(pen, n, y, h, x0, x1) for i = 1, n, 2 do pen:Band(x0, y + (i - 1) * h, x1, y + i * h) end end
-- Tables sort by their heads (Joe, 2026-12-22). A column { head, x, align } that
-- can be sorted by has `by`, its value for an item, nil where there is none
-- (those stay last); up = true starts from the least, as names do; main = true is the
-- column the page's own order goes by. What was picked lasts until the reload.
state.sort = {}
local function Head(pen, id, c, y)
    local s, right = state.sort[id], (c[3] or "r") == "r"
    local on = c.by and (s and s.col == c[1] or not s and c.main)
    local up = s and s.up or not s and c.up or false
    local w = pen:Cap(c[1], c[2], y - 1, c[3] or "r", nil, on and RUBRIC or nil)
    if not c.by then return end
    local xa = right and c[2] - w - 7 or c[2] + w + 7       -- the arrow's middle
    if on then
        for i = 0, 3 do
            local q = up and i or 3 - i
            pen:Fill(RUBRIC, 1, xa - q - 0.5, y - 7 + i, xa + q + 0.5, y - 6 + i, "ARTWORK", 2)
        end
    end
    pen:Row(math.min(xa - 4, right and xa or c[2] - 4), y - 13, right and c[2] + 4 or xa + 5, y + 5, function()
        LG.Tip("Sort by " .. (c.what or c[1]:lower()))
        if on then LG.Tip(up and "The least first." or "The most first.", 0.8, 0.8, 0.8) end
        return true
    end, function()
        -- its first way, the other way, then the page's own order again
        local first = c.up or false
        if not on then state.sort[id] = { col = c[1], up = first }
        elseif up == first then state.sort[id] = { col = c[1], up = not first }
        else state.sort[id] = nil end
        Book.Sound("view")
        Chron.Render()
    end)
end
-- A table's column heads and the rule under them. id: the table, when it sorts.
local function Heads(pen, y, x0, x1, cols, id)
    for _, c in ipairs(cols) do
        if id then Head(pen, id, c, y) else pen:Cap(c[1], c[2], y - 1, c[3] or "r") end
    end
    pen:Line(x0, x1, y + 8)
end
-- The list as its heads have it (a copy), and the head's name; the list
-- itself and nil while it's in the page's own order.
local function Sorted(list, cols, id)
    local s, by = state.sort[id], nil
    for _, c in ipairs(cols) do if s and s.col == c[1] then by = c.by end end
    if not by then return list end
    local out, val, at = {}, {}, {}
    for i, e in ipairs(list) do out[i], val[e], at[e] = e, by(e), i end
    table.sort(out, function(a, b)
        local x, y = val[a], val[b]
        if x == y then return at[a] < at[b] end
        if x == nil or y == nil then return y == nil end
        if s.up then return x < y end
        return x > y
    end)
    return out, s.col
end
-- What a list was sorted by, for its scroll to start again from the top.
local function SortSig(id) local s = state.sort[id] return s and ("|" .. s.col .. (s.up and "+" or "-")) or "" end
local function Bad(n) return n and n > 0 and RUBRIC or INK end
local function Num(pen, v, x, y, col) return pen:Text("friz", 13, col or INK, v, x, y, "r") end
local function Emblem(pen, o, x, y, s)
    local E = DG.TILE[o.art or ""] or DG.TILE.forever
    return pen:Cell(o.entered and E.run or E.unrun, x, y, x + s, y + s)
end
-- Your own records, not a circle's.
local function Mine() local who = DG.state.who return who == "me" or who == "all" end
-- "You haven't run Scholomance on this character yet."
local function NotYet(verb, name)
    if not Mine() then return "Nobody here has " .. verb .. " " .. name .. " yet." end
    return "You haven't " .. verb .. " " .. name .. (DG.state.who == "me" and " on this character yet." or " yet.")
end
-- One quiet line in the middle of an empty table.
local function Nothing(pen, x, y, ...)
    for i, text in ipairs({ ... }) do pen:Text("gari", 15, FADED, text, x, y + (i - 1) * 20, "m") end
end
-- What you've done with each companion, from the runs and nights still kept:
-- [whole or first name] = { nights, runs, t (the last), place, often = { { place,
-- runs } } the most first, won = the best piece they took home }.
local function Together(rec)
    if rec.together then return rec.together end
    local by = {}
    rec.together = by
    local function See(name, run, o, raid)
        local e = by[name] or { nights = 0, runs = 0, t = 0, often = {} }
        by[name] = e
        if raid then e.nights = e.nights + 1
        else
            local at
            for _, x in ipairs(e.often) do if x[1] == Name(o) then at = x end end
            if not at then at = { Name(o), 0 } e.often[#e.often + 1] = at end
            at[2], e.runs = at[2] + 1, e.runs + 1
        end
        if run.t > e.t then e.t, e.place = run.t, Name(o) end
        for _, d in ipairs(run.drops or {}) do
            local q = d.q or 0
            if q >= 3 and not d.me and d.winner and DG.WholeName(rec, { name = d.winner }) == name and (not e.won or q > e.won.q or q == e.won.q and run.t > e.won.t) then
                e.won = { item = d.item, q = q, t = run.t }
            end
        end
    end
    for _, o in ipairs(rec.rows or {}) do
        for _, run in ipairs(o.log or {}) do
            if o.raid then for name in pairs(ns.Deeds.Roster(run.roster)) do See(name, run, o, true) end
            else for _, p in ipairs(run.party or {}) do See(DG.WholeName(rec, p), run, o) end end
        end
        for _, run in ipairs(o.older or {}) do
            for _, name in ipairs(run.party) do See(DG.WholeName(rec, { name = name }), run, o) end
        end
    end
    for _, e in pairs(by) do table.sort(e.often, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end) end
    return by
end
local function NameHover(m)
    if not m.class or m.class == "" then return nil end
    local rec = DG.rec
    -- the whole name where the record has it: the page shows the first
    local key = rec and DG.WholeName(rec, m) or m.name
    local who = Book.WhoIs(key:match("^[^%-]+"), m.class, { key = key:gsub(" ", "-", 1), guild = m.guild, with = true })
    if rec and not who.me then
        local first, e = (m.first or m.name):match("^%S+"), Together(rec)[key]
        -- the totals know first names only: two who share one are counted by their runs
        local all = rec.mates[first]
        local runs = m.all or rec.namesakes[first] and rec.whole[key] or all and all.n or e and e.runs
        if e and e.runs > (runs or 0) then runs = e.runs end
        if runs and runs > 0 then
            who.runs = runs
            -- runs nobody wrote the place of (another character's older ones)
            if e and runs > e.runs and not rec.namesakes[first] then who.unplaced = runs - e.runs end
            -- of all your runs: another player's record doesn't say who came
            if state.who == "me" or state.who == "all" then who.share = rec.runs end
        end
        if e then
            who.lastRun, who.place = e.t, e.place
            if who.unplaced and all and (all.last or 0) > e.t + 60 then who.lastRun, who.place = all.last, nil end
            -- where: only once a place comes back
            if e.often[1] and e.often[1][2] > 1 then who.often = e.often end
            if e.won then who.won = { ItemName(e.won.item), DG.QualityColor(e.won.q) } end
            if e.nights > 0 then who.lines = { { "Raid nights together", e.nights, not who.runs and Book.Tip.HEAD or nil } } end
        end
    end
    return who
end

-- A list by month, each month a bar with its sums that folds on a click.
-- items: { t = } newest first.
local function ByMonth(items, key)
    local flat, at = {}, nil
    for _, e in ipairs(items) do
        local id = date("%Y-%m", e.t)
        if not at or at.id ~= id then
            local year = date("%Y", e.t)
            -- another year's month is short: "September 2026" ran into the sums
            at = { id = id, fold = key .. id, name = year == date("%Y") and date("%B", e.t) or date("%b ", e.t) .. year, list = {} }
            flat[#flat + 1] = { month = at }
        end
        at.list[#at.list + 1] = e
        if not state.folded[at.fold] then flat[#flat + 1] = { e = e, k = #at.list } end
    end
    return flat
end
local function MonthBar(pen, m, what, x, x0, x1, h, sums)
    local shut = state.folded[m.fold]
    pen:Bar(x0, 0, x1, h - 1)
    pen:Row(x0, 0, x1, h - 1, function()
        Book.Tip.Title(m.name)
        Book.Tip.Hint(shut and "Click to show its " .. what .. "s" or "Click to fold it away")
        return true
    end, function()
        state.folded[m.fold] = not shut or nil
        Book.Sound("view")
        Chron.Render()
    end)
    pen:Chevron(not shut, x, h - 4, CREAM)
    local w = pen:Text("friz", 13, CREAM, m.name, x + 13, h - 5)
    pen:Text("gari", 14, CREAM, Plural(#m.list, what), x + 13 + w + 8, h - 5)
    for _, s in ipairs(sums) do Num(pen, s[1], s[2], h - 5, CREAM) end
end

---------------------------------------------------------------- tooltips

-- A place's emblem: its card's engraving.
function DG.PlaceEmblem(o)
    local c = DG.CARD[o.art or "forever"] or DG.CARD.forever
    return { "dungeon-cards", c.x, c.y, c.x + c.w, c.y + c.h, c.sw, c.sh }
end

-- "Fastest, full clear   1h 14m", a line for each kind (each wing, or the
-- Emperor run). A shared record sends one time and not its kind.
local function FastTip(o)
    local T, keys = Book.Tip, {}
    for k in pairs(o.fast or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for i, k in ipairs(keys) do
        local f = o.fast[k]
        if i > 3 then T.Note("and " .. (#keys - 3) .. " more times") break end
        T.Fig("Fastest, " .. ns.DungeonLore.FullName(o.id, k), (f.old and "about " or "") .. Dur(f.len))
    end
    if #keys == 0 and o.best then T.Fig("Fastest", (o.bestOld and "about " or "") .. Dur(o.best)) end
end
-- The average of the same runs, from the second on (one is the best again);
-- with no full clear there is none: a short visit would make it nonsense
-- (Joe, 2026-12-28).
local function AvgTip(o)
    local T, n, only = Book.Tip, 0, nil
    for k in pairs(o.full or {}) do n, only = n + 1, k end
    if (o.fn or 0) > 1 then T.Fig("Average, " .. (n == 1 and ns.DungeonLore.FullName(o.id, only) or "full clears"), Dur(o.fsecs / o.fn)) end
end
DG.AvgTip = AvgTip
DG.FastTip = FastTip

-- A dungeon or a raid. hint: what a click does (none: nothing). bosses: a
-- raid page's own list ({ name, n }).
local function DungeonTip(o, hint, bosses)
    local T, DL = Book.Tip, ns.DungeonLore
    local info = o.raid and DL.Raid(o.id) or not o.raid and (DL.BY[o.id] or DL.Adopt(nil, o.name)) or nil
    T.Emblem(DG.PlaceEmblem(o))
    T.Title(o.name or "?")
    if info and info.place and info.place ~= "" then T.What((info.place:gsub("^t", "T"))) end
    if info and info.levels then T.Note("Levels " .. info.levels:gsub("%-", " to ")) end
    if not o.entered then
        T.State(state.who ~= "me" and "Not yet entered on any character" or "Not yet entered on this character", T.GREY)
        if hint then T.Hint(hint) end
        return true
    end
    T.Rule()
    T.Fig(o.raid and "Nights" or "Runs", o.runs, T.HEAD)
    if o.secs > 0 then T.Fig("Time inside", Guess(o) .. Dur(o.secs)) end
    if not o.raid then
        FastTip(o)
        AvgTip(o)
    end
    local last = o.log and o.log[1] and o.log[1].t or o.last
    if last then T.Fig(o.raid and "Last night" or "Last run", T.Day(last)) end
    -- its bosses: how many are done, who still stands, the one slain most
    local n, most = {}, nil
    local function Is(b) if o.raid then return DL.RaidBoss(o.id, b) end return DL.CanonicalBoss(o.id, o.name, b) end
    for b, k in pairs(o.bosses or {}) do b = Is(b) n[b] = (n[b] or 0) + k end
    for b, k in pairs(n) do if k > 0 and (not most or k > n[most] or k == n[most] and b < most) then most = b end end
    local all, left = info and info.bosses or {}, {}
    for _, b in ipairs(all) do if (n[b] or 0) == 0 then left[#left + 1] = b end end
    if #all > 0 or most and n[most] > 1 then T.Rule() end
    if #all > 0 then
        T.Bar("Bosses", (#all - #left) / #all, (#all - #left) .. " of " .. #all)
        if #left > 0 and #left < #all then T.Fig("Still standing", #left <= 2 and table.concat(left, ", ") or left[1] .. " and " .. (#left - 1) .. " more") end
    end
    if most and n[most] > 1 then T.Fig("Most slain", most .. ", " .. Times(n[most])) end
    if o.guess then T.Note("~: your older runs weren't kept as Lower or Upper, so their time and spoils are shared out.", true) end
    if hint then T.Hint(hint) end
    return true
end
DG.DungeonTip = DungeonTip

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

-- A piece you kept: its drop as the run wrote it (everyone's rolls), or as
-- the kept list did (yours and the rolls it beat). The one loot tooltip.
local function KeptTip(k, rec)
    local o, drop = rec.dg[k.dg], nil
    local id = tostring(k.item):match("item:(%d+)")
    for _, run in ipairs(o and o.log or {}) do
        for _, d in ipairs(run.drops or {}) do
            if d.me and id and tostring(d.item):match("item:(%d+)") == id and math.abs((d.t or run.t) - k.t) < 86400 then drop = d end
        end
    end
    if not drop then
        local me, all = ns.myFull or ns.myName or "You", {}
        if k.roll then all[1] = ("%s;%s;%s;%s"):format(me, select(2, UnitClass("player")) or "", k.roll, k.kind or "") end
        for _, r in ipairs(k.rivals or {}) do all[#all + 1] = ("%s;%s;%s;%s"):format(r.name or "?", r.class or "", r.roll or "", r.kind or "") end
        drop = { item = k.item, boss = k.boss, me = true, winner = me, all = all }
    end
    DG.RollTip(drop, { NameOf(rec, k.dg), Day(k.t) }, SLOT[k.slot] and { "Kept on as", "your " .. SLOT[k.slot] } or nil)
    return true
end
DG.KeptTip = KeptTip

-- For the Campaigns tab: this character's run of a dungeon (or night of a
-- raid) that was going at t, as DG.RunTip takes it; nil when it isn't kept.
local function MyRecord()
    local who = state.who
    state.who = "me"
    local ok, rec = pcall(Gather)
    state.who = who
    return ok and rec or nil
end
function DG.Find(id, t)
    local best
    for _, o in ipairs((MyRecord() or { rows = {} }).rows) do
        if math.floor(o.id) == math.floor(id) then
            for _, e in ipairs(Runs(o)) do
                local over = (e.run and e.run.stop or e.t + (e.len or 0)) + 600
                local d = math.abs(e.t - t)
                if (d <= 600 or t >= e.t and t <= over) and (not best or d < best.d) then best = { d = d, e = e } end
            end
        end
    end
    return best and best.e
end
-- This character's own record of a dungeon by the game's ID; nil when it
-- isn't one place here (Blackrock Spire's two halves).
function DG.MyPlace(id)
    local got
    for _, o in ipairs((MyRecord() or { rows = {} }).rows) do
        if o.entered and math.floor(o.id) == id then
            if got then return nil end
            got = o
        end
    end
    return got
end
-- The same for a piece you won and kept on: shows its tooltip, true if it's kept.
function DG.FindKept(link, t)
    local id, rec = tostring(link):match("item:(%d+)"), MyRecord()
    for _, k in ipairs(rec and rec.kept or {}) do
        if id and tostring(k.item):match("item:(%d+)") == id and math.abs(k.t - t) < 86400 then return KeptTip(k, rec) end
    end
end

---------------------------------------------------------------- whose the totals are

-- Each player's share of the dungeons' totals (raid: the raids'), over the
-- places they've been: o.by's figures added up. A figure nobody shares (a
-- guildmate's gold or wipes) stays nil.
function DG.Shares(rec, raid)
    local by, list = {}, {}
    for _, o in ipairs(rec.rows) do
        for _, e in ipairs((o.raid or false) == raid and o.by or {}) do
            local s = by[e.part]
            if not s then
                s = { part = e.part, rolls = e.part.rolls, won = e.part.won }
                by[e.part], list[#list + 1] = s, s
            end
            for _, k in ipairs({ "runs", "secs", "bosses", "kills", "deaths", "gold", "wipes", "farmN", "farmSecs" }) do if e[k] then s[k] = (s[k] or 0) + e[k] end end
        end
    end
    return list
end

-- A total's tooltip: who it's made of, the most first, with each one's share
-- (Joe, 2026-12-22). The one place its layout lives. by: DG.Shares' list or a
-- place's o.by; key: the figure. nil for one character's own record.
local WHO = {   -- the figure to sort by and how it reads; sum: it adds up, so a share is shown; up: least first
    runs = { sum = true, main = true }, bosses = { sum = true }, deaths = { sum = true }, kills = { sum = true },
    wipes = { sum = true, lacks = "Wipes" }, gold = { sum = true, fmt = Gold, lacks = "Gold" }, secs = { sum = true, fmt = function(v) return Dur(v) end },
    avg = { fmt = function(v) return Dur(v) end, of = function(e) if (e.cn or 0) > 0 then return e.csecs / e.cn end
        local n, secs = (e.runs or 0) - (e.farmN or 0), e.secs - (e.farmSecs or 0)
        return n > 0 and secs > 0 and secs / n or nil end },
    full = { lacks = "Averages", fmt = function(v, e) return Dur(v) .. (e and " over " .. e.fn or "") end, of = function(e) return (e.fn or 0) > 1 and e.fsecs / e.fn or nil end },
    best = { up = true, fmt = function(v) return Dur(v) end },
    rolls = { of = function(e) return (e.rolls or 0) > 0 and e.won / e.rolls or nil end,
        fmt = function(v, e) return math.floor(v * 100 + 0.5) .. "% of " .. e.rolls end },
}
function DG.WhoTip(title, by, key)
    if state.who == "me" or not by or #by == 0 then return nil end
    return function()
        local T, F, list, sum, lack = Book.Tip, WHO[key], {}, 0, 0
        for _, e in ipairs(by) do
            local v
            if F.of then v = F.of(e) else v = e[key] end
            if v then list[#list + 1] = { e = e, v = v } sum = sum + v elseif F.lacks and (key ~= "full" or e.best and (e.fn or 0) == 0) then lack = lack + 1 end
        end
        table.sort(list, function(a, b)
            if a.v ~= b.v then if F.up then return a.v < b.v end return a.v > b.v end
            return a.e.part.name < b.e.part.name
        end)
        T.Title(title)
        T.Rule()
        if F.sum and #list > 1 then T.Fig("In all", F.fmt and F.fmt(sum) or tostring(sum), T.HEAD) end
        for i, x in ipairs(list) do
            if i > 8 then T.Note("and " .. (#list - 8) .. " more") break end
            local text = (F.sum and key ~= "runs" and key ~= "bosses" and x.e.guess and "~" or "") .. (F.fmt and F.fmt(x.v, x.e) or tostring(x.v))
            local name = ClassHex(x.e.part.class) .. x.e.part.name .. "|r"
            if F.sum and sum > 0 and #list > 1 then
                local pct = x.v / sum * 100
                T.Bar(name, x.v / sum, text .. ", " .. (pct > 0 and pct < 1 and "under 1%" or math.floor(pct + 0.5) .. "%"), nil, T.WHAT)
            else T.Fig(name, text, nil, T.WHAT) end
        end
        if #list == 0 then T.Note("Nothing yet.") end
        if lack > 0 then T.Note(F.lacks .. (F.lacks == "Gold" and " isn't shared: only your own is counted." or " aren't shared: only your own are counted.")) end
        return true
    end
end

---------------------------------------------------------------- the Record

local P

-- Need and Greed won, month by month (Joe, 2026-12-30: all-time extremes and
-- averages all end up the same). Two columns, a bar each, as long as that
-- column's best month. The records it had are in every row's tooltip.
local function MonthName(id, whole)
    local y, m = id:match("^(%d+)-(%d+)$")
    if not y then return "Earlier" end
    local t = time({ year = tonumber(y), month = tonumber(m), day = 2, hour = 12 })
    if whole then return date("%B %Y", t) end
    return y == date("%Y") and date("%B", t) or date("%b ", t) .. y
end

local function RollTip(rec, m)
    local T = Book.Tip
    T.Title("Loot rolls, " .. (m.id == "earlier" and "earlier" or MonthName(m.id, true)))
    T.Rule()
    for i, k in ipairs({ "need", "greed" }) do
        local b = m[k]
        T.Bar(i == 1 and "Need won" or "Greed won", b.n > 0 and b.won / b.n or 0, b.n > 0 and (b.won .. " of " .. b.n) or "none", T.HEAD)
    end
    if m.id == "earlier" then T.Note("Before Warpath kept them by month.") end
    if #m.by > 1 then
        T.Rule()
        table.sort(m.by, function(a, b) if a.won ~= b.won then return a.won > b.won end return a.name < b.name end)
        T.List(m.by, 6, function(e) T.Fig(ClassHex(e.class) .. e.name .. "|r", e.won .. " of " .. e.n, nil, T.WHAT) end)
    end
    T.Rule()
    T.Head("All-time records")
    if rec.hot >= 2 then T.Fig("Best streak", "won " .. rec.hot .. " in a row") end
    if rec.dry >= 2 then T.Fig("Worst streak", "lost " .. rec.dry .. " in a row") end
    if rec.cruel then T.Fig("Cruellest loss", (rec.cruel.roll or 0) .. " lost to " .. (rec.cruel.beat or 0)) end
    if rec.robbery then T.Fig("Luckiest win", (rec.robbery.roll or 0) .. " beat " .. (rec.robbery.beat or 0)) end
    T.Fig("Rolled 100", rec.hundreds > 0 and Times(rec.hundreds) or "never")
    T.Fig("Rolled 1", rec.ones > 0 and Times(rec.ones) or "never")
    return true
end

local function RollMonths(pen, rec)
    local list, top = {}, { need = 1, greed = 1 }
    for _, m in pairs(rec.months) do
        list[#list + 1] = m
        -- ("earlier" is many months in one: no bar, and it doesn't set their length)
        if m.id ~= "earlier" then for k, v in pairs(top) do top[k] = math.max(v, m[k].won) end end
    end
    if #list == 0 then
        pen:Sub("Loot rolls", 106, 408, 492)
        pen:Text("gari", 14, FADED, "Your need and greed rolls are counted here.", 110, 428)
        return
    end
    -- newest first; "earlier" (no date) last
    table.sort(list, function(a, b)
        if (a.id == "earlier") ~= (b.id == "earlier") then return b.id == "earlier" end
        return a.id > b.id
    end)
    pen:Sub("Loot rolls", 106, 408, 0)
    pen:Cap("Need won", 296, 407, "r") pen:Cap("Greed won", 480, 407, "r")
    pen:List("rolls", state.who, { 102, 415, 496, 489 }, #list, 18.5, function(p, i, xr)
        local m = list[i]
        if i % 2 == 1 then p:Band(102, 0, xr, 18.5) end
        p:Row(102, 0, xr, 18.5, function() return RollTip(rec, m) end)
        p:Text("friz", 13, INK, MonthName(m.id), 110, 14)
        for k, c in pairs({ need = { 186, 222, 296 }, greed = { 314, 390, 480 } }) do
            local b = m[k]
            if m.id ~= "earlier" then p:Gauge(c[1], c[2], 4, 9, b.won / top[k]) end
            if b.n > 0 then p:Text("friz", 13, INK, b.won .. " of " .. b.n, c[3], 14, "r")
            else p:Text("gari", 14, FADED, "none", c[3], 14, "r") end
        end
    end)
end

local function Glance(pen, rec)
    local x0, x1 = 106, 492
    -- where the hours went: the four longest, and the rest as one
    pen:Sub("Where the hours went", x0, 288, 270)
    pen:Cap("Runs", 330, 287, "r") pen:Cap("Time", 488, 287, "r")
    local by, rows = {}, {}
    for _, o in ipairs(rec.rows) do if o.entered and not o.raid then by[#by + 1] = o end end
    table.sort(by, function(a, b) if a.secs ~= b.secs then return a.secs > b.secs end return a.id < b.id end)
    for i, o in ipairs(by) do
        if i <= 4 or #by == 5 then rows[i] = { name = Name(o), o = o, runs = o.runs, secs = o.secs }
        else
            local e = rows[5] or { runs = 0, secs = 0, list = {} }
            rows[5] = e
            e.list[#e.list + 1] = o
            e.runs, e.secs, e.name = e.runs + o.runs, e.secs + o.secs, #e.list .. " others"
        end
    end
    Bands(pen, #rows, 296, 18, 102, 496)
    for i, e in ipairs(rows) do
        local y = 296 + i * 18 - 5
        pen:Row(102, y - 13, 496, y + 5, function()
            if e.o then return DungeonTip(e.o) end
            local T = Book.Tip
            T.Title((e.name:gsub("others", "other dungeons")))
            T.Rule()
            T.List(e.list, 8, function(o) T.Bar(o.name or "?", e.secs > 0 and o.secs / e.secs or 0, Plural(o.runs, "run") .. ", " .. Dur(o.secs)) end)
            return true
        end)
        local runs = Book.Measure("friz", 13, tostring(e.runs))
        local w = pen:Text("friz", 13, INK, e.name, 110, y, "l", { room = 330 - runs - 10 - 110 })
        -- its best time, where there's room between the name and the runs
        local best = e.o and e.o.best and ("best " .. (e.o.bestOld and "~" or "") .. Dur(e.o.best))
        local bx = math.max(216, 110 + w + 8)
        if best and bx + Book.Measure("gari", 14, best) + 8 <= 330 - runs then pen:Text("gari", 14, FADED, best, bx, y) end
        Num(pen, e.runs, 330, y)
        pen:Gauge(344, 420, y - 9, 9, rows[1].secs > 0 and e.secs / rows[1].secs or 0)
        Num(pen, (e.o and Guess(e.o) or "") .. Dur(e.secs), 488, y)
    end
    RollMonths(pen, rec)
    -- companions and kept gear, each in its own scrolling window
    pen:Sub("Companions", x0, 512, 262)
    local mates = rec.mateList
    if #mates == 0 then
        pen:Text("gari", 14, FADED, "Anyone you clear a", 110, 533)
        pen:Text("gari", 14, FADED, "boss with twice.", 110, 551)
    end
    pen:List("mates", state.who, { 102, 518, 268, 632 }, #mates, 19, function(p, i, xr)
        local m = mates[i]
        if i % 2 == 1 then p:Band(102, 0, xr, 19) end
        local who = NameHover(m)
        if who then p:Row(102, 0, xr, 19, function() Book.Tip.Person(who) return true end) end
        local ink, n = Book.ClassInk(m.class) or INK, tostring(m.n)
        local room = xr - 4 - Book.Measure("friz", 13, n) - 10 - 110
        local w = p:Text("friz", 13, ink, Short(m.name), 110, 14, "l", { room = room })
        local class = m.class and m.class:lower() or ""
        if w + 7 + Book.Measure("gari", 14, class) <= room then p:Text("gari", 14, ink, class, 117 + w, 14) end
        Num(p, n, xr - 4, 14)
    end)
    pen:Sub("Kept from the dungeons", 282, 512, 492)
    local kept = rec.kept
    if #kept == 0 then
        pen:Text("gari", 14, FADED, "Gear you win and wear for", 282, 533)
        pen:Text("gari", 14, FADED, "half an hour is written here.", 282, 551)
    end
    pen:List("kept", state.who, { 278, 518, 496, 632 }, #kept, 19, function(p, i, xr)
        local k = kept[i]
        if i % 2 == 1 then p:Band(278, 0, xr, 19) end
        p:Row(278, 0, xr, 19, function() return KeptTip(k, rec) end)
        Emblem(p, rec.dg[k.dg] or { entered = true }, 282, 1, 17)
        p:Text("friz", 13, DG.QUALITY[k.q] or INK, ItemName(k.item), 304, 14, "l", { room = xr - 4 - 304 })
    end)
end

-- Every run, newest first, a bar for each month.
local function G0(c) return math.floor(c / 10000) .. "g" end
local function History(pen, rec)
    local all, runs = {}, 0
    for _, o in ipairs(rec.rows) do
        if not o.raid then
            runs = runs + o.runs
            for _, e in ipairs(Runs(o)) do all[#all + 1] = e end
        end
    end
    table.sort(all, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.o.id < b.o.id end)
    local x0, x1 = 104, 482
    local cols = { { "Date", 112, "l", by = function(e) return e.t end, main = true },
        { "Dungeon", 162, "l", by = function(e) return Name(e.o) end, up = true },
        { "Bosses", 298, by = function(e) return e.n end }, { "Deaths", 352, by = function(e) return e.deaths end },
        { "Gold", 394, by = function(e) return e.gold end }, { "Time", 460, by = function(e) return (Time(e.o, e.run or e.line)) end } }
    Heads(pen, 283, x0, x1, cols, "history")
    if #all == 0 then
        if state.who == "me" or state.who == "all" then Nothing(pen, CX, 440, "Your runs are written here, one line each.")
        else Nothing(pen, CX, 440, "Totals are shared, single runs aren't.") end
        return
    end
    -- by month, unless it's sorted by something else than its date
    local list, by = Sorted(all, cols, "history")
    local flat = (not by or by == "Date") and ByMonth(list, "run") or {}
    if by and by ~= "Date" then for k, e in ipairs(list) do flat[k] = { e = e, k = k } end end
    local gone, h = runs - #all, 20
    pen:List("history", state.who .. SortSig("history"), { x0, 292, x1, 632 }, #flat + (gone > 0 and 1 or 0), h, function(p, i)
        local f = flat[i]
        if not f then
            p:Text("gari", 14, FADED, "and " .. Plural(gone, "earlier run") .. ", kept only in the totals", 112, 15)
            return
        end
        if f.month then
            local b, dd, g, s = 0, 0, 0, 0
            for _, e in ipairs(f.month.list) do b, dd, g, s = b + e.n, dd + (e.deaths or 0), g + (e.gold or 0), s + e.len end
            MonthBar(p, f.month, "run", 112, x0, x1, h, { { b, 298 }, { dd, 352 }, { G0(g), 394 }, { Dur(s), 460 } })
            return
        end
        local e = f.e
        if f.k % 2 == 1 then p:Band(x0, 0, x1, h) end
        p:Row(x0, 0, x1, h, function() return DG.RunTip(e, "Click to open the run") end, function() DG.Open(e.o.id, e.t, true) end)
        local len, mark = Time(e.o, e.run or e.line)
        p:Text("friz", 13, INK, Day(e.t), 112, 15)
        p:Text("friz", 13, RUBRIC, Name(e.o), 162, 15, "l", { room = 112 })
        Num(p, e.n, 298, 15)
        if e.deaths then Num(p, e.deaths, 352, 15, Bad(e.deaths)) end
        if e.gold then Num(p, G0(e.gold), 394, 15) end
        Num(p, mark .. Dur(len), 460, 15)
        p:Go(477, 15)
    end, 491)
end

local function Record(pen, rec)
    pen:Title("The Record", rec.runs > 0 and "since " .. Day(rec.since or time()) or Mine() and "begins with your first dungeon" or nil, CX, true)
    if rec.runs == 0 and rec.need.n + rec.greed.n == 0 then
        if state.who == "me" or state.who == "all" then
            Nothing(pen, CX, 200, "The first dungeon you enter begins this record:", "your totals, loot rolls and the friends at your side.")
        else
            Nothing(pen, CX, 200, "Nothing shared yet. Their dungeon records", "arrive when they're online with Warpath.")
        end
        return
    end
    local n = rec.need.n + rec.greed.n
    local rate = n > 0 and (rec.need.won + rec.greed.won) / n
    local by = DG.Shares(rec, false)
    local function W(label, key) return DG.WhoTip(label, by, key) end
    local own, inside = rec.runs - (rec.farmN or 0), rec.secs - (rec.farmSecs or 0)      -- farming's runs aren't in the average
    Panel(pen, { { "Runs", rec.runs, INK, tip = W("Runs", "runs") }, { "Time inside", rec.secs > 0 and Dur(rec.secs), TIME, tip = W("Time inside", "secs") },
        { "Average run", own > 0 and Dur(inside / own), TIME, tip = W("Average run", "avg") }, { "Gold looted", rec.gold, "money", tip = W("Gold looted", "gold") },
        { "Bosses slain", rec.bosses, BG.GOOD, tip = W("Bosses slain", "bosses") }, { "Mobs slain", rec.kills, BG.GOOD, tip = W("Mobs slain", "kills") },
        { state.who == "me" and "Your deaths" or "Deaths", rec.deaths, Bad(rec.deaths), tip = W("Deaths", "deaths") },
        { "Rolls won", rate and math.floor(rate * 100 + 0.5) .. "%", rate and (rate >= 0.2 and BG.GOOD or RUBRIC) or INK, tip = W("Rolls won", "rolls") } })
    pen:Sheet(G.sheet)
    if state.tab == "history" then History(pen, rec) else Glance(pen, rec) end
    pen:Tabs("record", { "At a glance", "Run history" }, state.tab == "history" and 2 or 1, G.sheet, P.foot, function(i)
        state.tab = i == 2 and "history" or "glance"
        Book.Sound("view")
        Chron.Render()
    end)
end

---------------------------------------------------------------- the cards

local function HallTabs(pen)
    pen:Line(596, 992, G.right[4])
    pen:Tabs("hall", { "Dungeons", "Raids" }, state.hall == "raids" and 2 or 1, G.right, P.foot, function(i)
        state.hall = i == 2 and "raids" or "dungeons"
        Book.Sound("view")
        Chron.Render()
    end)
end

local function Lore(o)
    local DL = ns.DungeonLore
    return DL and (DL.BY[o.id] or DL.Adopt(nil, o.name))
end
-- Every dungeon as a card, under headings by level, the highest first (Joe,
-- 2026-12-22: "you'll spend more time at max level"), two to a row in a list
-- that scrolls; the ones not yet entered print faded. A dungeon stands under
-- the level it starts at; one whose levels nobody knows yet comes last.
local function Shelves(rec)
    local shelf = {}
    for _, o in ipairs(rec.rows) do
        if not o.raid then
            local info = Lore(o)
            local lo, hi = ns.DungeonLore.Levels(info)
            local s = lo and math.max(1, math.min(5, math.floor(lo / 10))) or 0
            shelf[s] = shelf[s] or {}
            table.insert(shelf[s], { o = o, lo = lo or 0, hi = hi or 0, name = info and info.card or Name(o),
                under = (info and info.half and info.half .. (lo and D or "") or "") .. (lo and lo .. " to " .. hi or "") })
        end
    end
    local rows = {}
    for s = 5, 0, -1 do
        local list = shelf[s]
        if list then
            table.sort(list, function(a, b)
                if a.lo ~= b.lo then return a.lo > b.lo end
                if a.hi ~= b.hi then return a.hi > b.hi end
                return a.name < b.name
            end)
            rows[#rows + 1] = { head = s == 0 and "Others" or s == 5 and "Levels 50 to 60" or ("Levels %d0 to %d9"):format(s, s) }
            for i = 1, #list, 2 do rows[#rows + 1] = { list[i], list[i + 1] } end
        end
    end
    return rows
end
local function Cards(pen, rec)
    pen:Title("The Dungeons", rec.entered .. " of " .. rec.halls .. " entered", RCX)
    local C, rows = G.cards, Shelves(rec)
    local tops, y, n = {}, 0, 0
    for i, r in ipairs(rows) do
        tops[i] = y
        y = y + (r.head and C.head + (i > 1 and C.air or 0) or C.h + C.gap)
        for k = 1, 2 do if r[k] then n = n + 1 r[k].n = n end end
    end
    tops[#rows + 1] = y
    local _, sheet = pen:List("cards", state.who, C.win, #rows, tops, function(p, i, _, y0)
        local r = rows[i]
        y0 = y0 + C.pad      -- a hovered card grows into it
        if r.head then p:Sub(r.head, 596, y0 + 13 + (i > 1 and C.air or 0), C.x[2] + C.w) return true end
        for k = 1, 2 do
            local e = r[k]
            if e then
                local o, x0 = e.o, C.x[k]
                local x1, on = x0 + C.w, o.entered or false
                local hot = p:Card(x0, y0, x1, y0 + C.h, function() return DungeonTip(o, "Click to open its page") end, function() DG.Open(o.id) end)
                for j, t in pairs(P.tiles) do if t.hot == hot then P.tiles[j] = nil end end
                P.tiles[e.n] = { o = o, hot = hot }
                Emblem(p, o, x0 + 3, y0 + 2, C.art)
                local tx = x0 + C.art + 9
                p:Text("friz", 13, on and RUBRIC or FADED, e.name, tx, y0 + 19, "l", { room = x1 - 8 - tx, a = on and 1 or 0.75 })
                p:Text("gari", 14, FADED, e.under, tx, y0 + 35)
                p:Go(x1 - 11, y0 + 35, on)
            end
        end
    end, C.bar)
    -- the page's etching stops at the list: cards and headings pass over its window
    if Book.EtchMark then Book.EtchMark(sheet, "raised", { 590, C.win[2], C.win[3], C.win[4] }, sheet.frame) end
    HallTabs(pen)
end

---------------------------------------------------------------- build and draw

local function Build(book)
    local L = CreateFrame("Frame", nil, book) L:SetAllPoints(book)
    local R = CreateFrame("Frame", nil, book) R:SetAllPoints(book)
    P = { L = L, R = R, lp = Book.Pen(L), rp = Book.Pen(R), tiles = {} }
    book.dg = P
    local ft = Book.Footer(L)
    P.foot = ft
    local function Say(title, text)
        return function(self)
            Book.Tip.Control(self, "ANCHOR_TOP", title, text)
        end
    end
    P.toggle = ft:Switch(function(i)
        Chron.who = i
        local who = DG.WHO[i]
        if state.who == who then return end
        state.who, state.run = who, nil
        Book.Sound("view")
        Chron.Render()
    end, { nil, Say(LG.MINE_LABEL, "Every character's dungeon runs, raid nights and loot rolls added together."),
        Say("Guild", "Your dungeon records and those your guildmates with Warpath have shared, added together."),
        Say("Allies", "Your dungeon records and those your allies have shared, added together."),
        Say(LG.CIRCLE_LABELS[3], "Your characters, your guild and your allies together, each player once.") }, 5)
end

local function Find(rec, id)
    for _, o in ipairs(rec.rows) do if o.id == id then return o end end
    -- a raid not yet entered has a page too
    local r = ns.DungeonLore and ns.DungeonLore.Raid(id)
    return r and DG.RaidRow(rec, r) or nil
end

-- What a place's page goes back to: the cards, or the run history it was opened from.
local function BackTo(o) return o.raid and "The Raids" or state.via and "Run history" or "The Dungeons" end

local function Render()
    local book = Chron.book
    book.left.number:SetText("") book.right.number:SetText("")
    local rec = Gather()
    DG.rec = rec
    P.rec = rec
    local o = state.open and Find(rec, state.open)
    if not o then state.open, state.run = nil, nil end
    local lp, rp = P.lp, P.rp
    lp:Start() rp:Start()
    P.tiles = {}
    if o and o.raid then DG.RaidPage(lp, rp, rec, o)
    elseif o then DG.DungeonPage(lp, rp, rec, o)
    elseif state.hall == "raids" then DG.RaidRecord(lp, rec) DG.RaidCards(rp, rec) HallTabs(rp)
    else Record(lp, rec) Cards(rp, rec) end
    if o then
        -- the ways back, at the top left of each page, whatever the page shows
        -- (Joe, 2026-12-22): from the place, and from a raid night to its list
        lp:Back(BackTo(o), 96, 156, function() DG.Open(nil) end)
        if o.raid and state.run then
            rp:Back("All nights", 590, 112, function() DG.Topic("runs") DG.Night(nil) end)
        end
    end
    lp:Done() rp:Done()
    local chosen = 1
    for i, w in ipairs(DG.WHO) do if w == state.who then chosen = i end end
    P.toggle:Set({ BG.Me(), LG.MINE_LABEL, LG.CIRCLE_LABELS[1], LG.CIRCLE_LABELS[2], LG.CIRCLE_LABELS[3] }, chosen, nil, { [2] = true })
    P.foot:Lay()
end

-- Open a place's own page (nil: back to the cards), at a run or night of it.
-- via: opened from the Record's run history.
function DG.Open(id, t, via)
    if id ~= state.open or t then DG.Topic(nil) end
    if id then state.hall = ns.DungeonLore and ns.DungeonLore.Raid(id) and "raids" or "dungeons" end
    state.open, state.run, state.via = id, id and t or nil, id and via or nil
    Book.Sound(id and "card" or "back")
    Chron.Render()
end
-- One run on the open dungeon's page, or one night on a raid's (nil: the list).
function DG.Night(t)
    state.run = t
    Book.Sound(t and "card" or "back")
    Chron.Render()
end

local function Reset() state.open, state.run, state.hall, state.tab = nil, nil, "dungeons", "glance" end
Chron.pages.dungeons = { Build = Build, Render = Render,
    Home = function() if state.open or state.hall ~= "dungeons" or state.tab ~= "glance" then Reset() Chron.Render() end end,
    -- the top bookmark from another chapter: the contents
    First = Reset,
    -- the shared footer choice (Chron.who)
    Who = function(i)
        local who = DG.WHO[i] or "me"
        if state.who ~= who then state.who, state.run = who, nil end
    end }

function DG.Frames() return P end

-- for ChronDungeonPage.lua and ChronRaids.lua
local function Clock(s) s = math.floor(s + 0.5) return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
DG.U = { Dur = Dur, Day = Day, Plural = Plural, Gold = Gold, ItemName = ItemName, ClassHex = ClassHex, Times = Times,
    Clock = Clock, Short = Short, Name = Name, Time = Time, Seen = Seen, Runs = Runs, Panel = Panel, Bands = Bands, Heads = Heads, Head = Head, Sorted = Sorted, SortSig = SortSig,
    Bad = Bad, Num = Num, Emblem = Emblem, Nothing = Nothing, NameHover = NameHover, Guess = Guess, Untold = Untold, ByMonth = ByMonth, MonthBar = MonthBar,
    TIME = TIME, EPIC = EPIC, CREAM = CREAM, Mine = Mine, NotYet = NotYet }
