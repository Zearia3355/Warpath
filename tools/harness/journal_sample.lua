-- The spacing check's dungeon and raid journal (test_spacing.FULL): invented
-- people, the longest names and widest figures the pages can meet.
return function(ns)
    local me, now = ns.myFull or ns.myName, time()
    local day = 86400
    local function L(q, id, n) return "|cnIQ" .. q .. ":|Hitem:" .. id .. "::|h[" .. n .. "]|h|r" end
    local PARTY = { { name = "Wilhelmina Thunderhoof", class = "WARRIOR", guild = "Dryads" }, { name = "Maximilian Moonwhisper", class = "WARLOCK", guild = "Dryads" },
        { name = "Bartholomew Stormhammer", class = "PALADIN", guild = "Dryads" }, { name = "Iheal More", class = "PRIEST", guild = "Dryads" } }
    local function Rolls(mine, kind)
        local out = {}
        for i, m in ipairs(PARTY) do out[i] = { name = m.name, class = m.class, kind = i == 4 and "pass" or kind, roll = i < 4 and 20 * i or nil } end
        return out
    end
    local function Drop(q, id, n, boss, won, roll, theirs, kind)
        return { item = L(q, id, n), q = q, boss = boss, me = won or nil, winner = won and me or theirs and "Wilhelmina Thunderhoof" or nil,
            wclass = won and "DRUID" or "WARRIOR", wroll = won and roll or theirs, wkind = kind, roll = roll, kind = kind, rivals = Rolls(won, kind) }
    end
    local S = { "Kirtonos the Herald", "Jandice Barov", "Rattlegore", "Ras Frostwhisper", "Lady Illucia Barov", "Lord Alexei Barov", "The Ravenian",
        "Lorekeeper Polkelt", "Doctor Theolen Krastinov", "Instructor Malicia", "Darkmaster Gandling" }
    local dg = { name = "Scholomance", runs = 63, secs = 63 * 5400, best = 4321, bestAt = now - 40 * day, kills = 9999, deaths = 88, wipes = 27, first = now - 90 * day, last = now - day,
        cleared = true, gold = 99999999, bosses = {}, bwipes = {}, bdeaths = {}, bfast = {}, log = {}, hist = {},
        feats = { sweep = { n = 888, first = now - 95 * day, last = now }, barov = { n = 12, first = now - 90 * day, last = now } } }
    for i, b in ipairs(S) do dg.bosses[b], dg.bwipes[b], dg.bdeaths[b], dg.bfast[b] = 60 + i, 10 + i, 10 + i, 300 + i end
    for i = 1, 53 do dg.hist[i] = ("%d,%d,2,11,%d,%d"):format(now - (95 - i) * day, 4400 + (i * 777) % 3000, i % 13, 880000 + i * 7777) end
    for i = 1, 10 do
        local drops = {}
        for k = 1, 9 do
            drops[k] = Drop(k % 3 + 2, 14000 + k, "Corruptor's Breastplate of the Bandit " .. k, S[k], k % 2 == 0, 90 + k, 100, k % 3 == 0 and "need" or "greed")
        end
        drops[10] = { item = L(3, 14020, "Bonechill Hammer"), q = 3, boss = S[9], rivals = {} }      -- nobody took it
        dg.log[i] = { t = now - (11 - i) * day, len = 5000 + i * 200, clk = 2, clear = true, bosses = S, kills = 288, deaths = i % 3 * 6, wipes = 12,
            gold = 888888, coin = 444444, goods = 444444, party = PARTY, drops = drops }
        dg.hist[53 + i] = ("%d,%d,2,11,%d,888888,888"):format(dg.log[i].t, dg.log[i].len, i % 3 * 6)
    end
    -- a run an early test kept only in part, and a place with one run and nobody's rolls
    local early = { name = "Stratholme", runs = 1, secs = 3000, best = 3000, bestAt = now - 60 * day, kills = 200, deaths = 0, first = now - 60 * day, last = now - 60 * day, bosses = {}, log = {} }
    -- raids: a night per row, many of them, and one with a boss still standing
    local H = { { 3337, "Bandalar, Summit Guardian" }, { 3338, "Old Gloomlurker" }, { 3344, "Ancient of Decay" }, { 3341, "Priestess of the Eclipse" }, { 3342, "The Restoration of Ala'ro" },
        { 3343, "Tracker Stillwind" }, { 3339, "Time-Lost Battalion" }, { 3340, "Sylvestris and Stormwraith" }, { 3345, "Gharalis the Abyssal" }, { 3346, "Kathris the Haunted" } }
    local roster = {}
    for i, c in ipairs({ "DRUID", "WARRIOR", "PALADIN", "PRIEST", "WARLOCK", "SHAMAN", "ROGUE", "HUNTER", "MAGE" }) do
        for j = 1, 4 do roster[#roster + 1] = ("Maximilian%s Moonwhisper;%s"):format(string.char(96 + (i - 1) * 2 + (j > 2 and 2 or 1)) .. string.char(96 + j), c) end
    end
    local function Raid(name, list, nights, stop)
        local r = { name = name, nights = nights, first = now - nights * 7 * day, last = now - 7 * day, secs = nights * 15000, kills = 142 * nights, deaths = 12 * nights,
            wipes = 11 * nights, gold = 99999, bosses = {}, log = {} }
        for n = 1, nights do
            local t = now - (nights + 1 - n) * 7 * day
            local x = { t = t, stop = t + 15000, len = 12000, secs = 15000, deaths = 12, wipes = 11, kills = 142, gold = 99999, coin = 99999, bosses = {}, party = PARTY,
                roster = table.concat(roster, ","), drops = {}, bdeaths = {} }
            local pulls = {}
            for i, b in ipairs(list) do
                local bt = t + i * 1200
                local fell = i <= stop
                for k = 1, i % 3 do pulls[#pulls + 1] = ("%d,%d,0,%d,%s"):format(bt - k * 300, 200, b[1], b[2]) end
                if i <= stop + 1 then pulls[#pulls + 1] = ("%d,%d,%d,%d,%s"):format(bt - 290, 288, fell and 1 or 0, b[1], b[2]) end
                if fell then
                    x.bosses[#x.bosses + 1] = { t = bt, name = b[2], enc = b[1] }
                    x.drops[#x.drops + 1] = Drop(4, 270000 + i, "Starshaper Vestments of the Eclipse", b[2], i % 4 == 0, 45 + i, 99, "need")
                    x.drops[#x.drops + 1] = Drop(4, 270100 + i, "Eternal Bindings of the Restoration", b[2], false, nil, 98, "need")
                    x.drops[#x.drops + 1] = Drop(3, 270200 + i, "Unsullied Owl Statuette", b[2], false, 12, 77, "greed")
                end
                r.bosses[b[1]] = { name = b[2], n = fell and nights or 0, wipes = 12 + i, deaths = 10 + i, best = fell and 588 + i or nil, first = bt, last = bt }
                x.bdeaths[b[1]] = 3
            end
            x.pulls = table.concat(pulls, ";")
            r.log[n] = x
        end
        return r
    end
    local kept = {}
    for i = 1, 6 do
        kept[i] = { item = L(4, 14100 + i, "Corruptor's Scourgestone of the Eclipse " .. i), q = 4, slot = 5, t = now - i * day, dg = i % 2 == 0 and 289 or 2981,
            boss = i % 2 == 0 and S[i] or H[4][2], kind = "need", roll = 45, rivals = Rolls(true, "need") }
    end
    kept[7] = { item = L(4, 14109, "Corruptor's Scourgestone of the Eclipse"), q = 4, slot = 5, t = now - day, dg = 3052, boss = "Elder Tangleclaw", kind = "need", roll = 45 }
    local mates = {}
    for i = 1, 14 do mates["Maximilian" .. string.char(96 + i) .. " Moonwhisper"] = { n = 40 - i, class = i % 2 == 0 and "WARLOCK" or "PALADIN", guild = "Dryads", last = now - i * day } end
    ns.gdb.dgChars = ns.gdb.dgChars or {}
    ns.gdb.dgChars[me] = { class = "DRUID", dg = { [289] = dg, [329] = early },
        raids = { [2981] = Raid("Hyjal Summit", H, 4, 9), [3052] = Raid("The Barrow Deeps", { { 3400, "Elder Tangleclaw" } }, 1, 1) },
        rolls = { need = { n = 188, sum = 9999, won = 100 }, greed = { n = 1144, sum = 73820, won = 832 }, streak = 0, wstreak = 12, dry = 111,
            robbery = { item = L(4, 14514, "Pattern: Robe of the Void"), beat = 98, kind = "need", t = now - day, roll = 99 } },
        mates = mates, kept = kept, notes = {} }
end
