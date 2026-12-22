-- Friends & Foes for the spacing check: a big fight, an unclassed killer, a
-- foe fought twice, an ally's request and a week of a guildmate's and an ally's fights.
-- Added to the full book only (test_spacing.py).
local ns = ...
local function Mark(z, min, k, full, class)
    ns.db.maps[z] = ns.db.maps[z] or { marks = {} }
    local m = { 0.5, 0.5, time() - min * 60, k == "k" and "kill" or "death" }
    if k == "k" then m.f, m.n, m.c, m.lv = full, full:match("^%w+"), class, 40
    else m.kf, m.kn, m.kc, m.pvp, m.lv = full, full:match("^%w+"), class, true, 40 end
    table.insert(ns.db.maps[z].marks, m)
end
for i = 1, 14 do
    Mark(1423, 100 + i, i % 3 == 0 and "d" or "k", "Wreckless" .. string.char(96 + i) .. "-Marrowgrave", i % 2 == 0 and "MAGE" or "WARRIOR")
end
Mark(1424, 4000, "d", "Wrecklessa-Marrowgrave", "WARRIOR")
Mark(1424, 5000, "k", "Lonely-Wanderer", "HUNTER")
Mark(1424, 7000, "d", "Nobody-Knows", nil)
ns.Grudge.Add("Nobody-Knows")
ns.Grudge.Add("Boomshakala-Bonedaddy", "PRIEST")
local list = ns.Allies and ns.Allies.List and ns.Allies.List()
if list then
    list[#list + 1] = { st = "req", at = time() - 120, main = "w", chars = { w = { n = "Wreckless Dawnmere", k = "ROGUE", l = 60 } } }
end
-- and a week's fights from a guildmate and an ally, through the log
local P, s0 = ns.LogPack, time() - 4 * 86400
for c, who in pairs({ guild = { "Thrandor-Starunner", "WARRIOR" }, allies = { "Velishka-Dawnfire", "MAGE" } }) do
    local circle = ns.Log.Circles(c)[1]
    local o = ns.Log.Origin(circle, who[1], "foes-" .. c)
    o.cls = who[2]
    for i = 1, 12 do
        local t = s0 + i * 420 + math.floor(i / 5) * 9000
        ns.Log.Put(circle, o, s0, i, P.Pack({ num = i, t = t, kind = i % 4 == 0 and "D" or "K", map = 1434, x = 0.5, y = 0.5, lv = 40, pvp = true }, s0), t)
    end
end
