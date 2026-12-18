-- Queue times sample (mocks and BattleQueue tests): the circle sample's 26 Arathi matches,
-- plus 38 timed queues of yours across two weeks (Arathi mostly, a few
-- Warsong), and some for each guildmate who shares. Waits follow the hour:
-- short at night, long in the evening; the game guesses 15-19 minutes.
return function(ns)
    -- (call after the circle sample: tools/harness/bg_share_sample.lua)
    local seed = 11
    local function R(lo, hi) seed = (seed * 1103515245 + 12345) % 2147483648 return lo + math.floor(seed / 65536) % (hi - lo + 1) end
    local BAND = { { 14, 30 }, { 24, 44 }, { 34, 58 }, { 44, 72 } }
    local function Waits(n, t0)
        local out = {}
        for i = 1, n do
            local day = t0 + (i - 1) * 9 * 3600 + R(0, 3600)
            local h = tonumber(date("%H", day))
            local b = BAND[math.floor(h / 6) + 1]
            local q = { bg = (i % 9 == 0) and "WSG" or "AB", at = day, w = R(b[1], b[2]) * 60 + R(0, 59),
                est = R(15, 19) * 60, out = "in", g = (i % 5 == 0) and 2 or 1 }
            if i % 11 == 4 then q.out, q.w = "left", R(8, 20) * 60 end
            if i == 17 then q.out = "miss" end
            out[#out + 1] = q
        end
        return out
    end
    local t0 = 1797451109 - 14 * 86400
    ns.gdb.bgChars[ns.Battle.MyKey()].queue = Waits(38, t0)
    local k = 0
    for _, p in pairs(ns.gdb.bgShared or {}) do
        k = k + 1
        p.queue = Waits(14 + k * 3, t0 + k * 5000)
    end
end
