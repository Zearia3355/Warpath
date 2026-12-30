-- Warpath: ReplayRead
-- Time to read. The clock runs at whatever speed you chose, but words don't
-- read any faster at 2x (Joe, 2026-12-28, of the dice: they "did NOT pause
-- long enough for me to understand it"). So every moment with something to
-- read gets its seconds by the wall clock: Load finds the span of the replay
-- where its words stand, and how slowly the clock may go through it.
-- Plan.EffectiveRate keeps to that at every speed. The way between the
-- moments isn't touched.
local ADDON, ns = ...
local Plan = ns.ReplayPlan
local max, min = math.max, math.min

local Read = {}
ns.ReplayRead = Read

-- (the dot between two things is no word)
local function Words(t)
    t = t or ""
    return select(2, t:gsub("%S+", "")) - select(2, t:gsub("%s\194\183%s", ""))
end
Read.Words = Words

-- Real seconds it takes to read this many words; small ones (a level, a place, a name
-- you know) are skimmed.
-- LEAST: anything. NAME: a boss with nothing to say but who it was, LONG more for each
-- word of a name beyond two. FIRST: whose drop it is, before the dice. PASS: a word said
-- on the way. AGAIN: of the time a run's end gets, on the second. SUMMED: gear and a level, also when something louder follows. The most a
-- fight and a boss get, however much there is to say: there are many a night,
-- and a replay mustn't turn into a slide show.
local LEAST, NAME, LONG, FIRST, PASS, AGAIN, SUMMED, FIGHT, BOSS = 1.35, 0.75, 0.2, 1.2, 0.95, 0.7, 1.5, 2.1, 2.8
function Read.Need(full, small, least) return max(least or LEAST, 0.6 + 0.23 * (full + 0.45 * (small or 0))) end

-- S.holds: { from, to, the most the clock may run at, a stop at a death? }, in order.
function Read.Load(S)
    local out, seen = {}, {}
    local function Hold(a, b, need, death, top)
        if b - a > 0.02 then out[#out + 1] = { a, b, min(top or 1, (b - a) / need), death } end
    end
    -- a line that has been up twice already is known at a glance
    local function Count(t)
        if not t or t == "" then return 0 end
        seen[t] = (seen[t] or 0) + 1
        return Words(t) * (seen[t] > 2 and 0.45 or 1)
    end
    local H = ns.ReplayHud

    for i, e in ipairs(S.ev) do
        local l = H.Lines(e)
        local n = Count(l.title) + Count(l.sub)
        for j = 1, min(2, #l.crits) do n = n + Count(l.crits[j].t) end
        if l.streak then n = n + Count(l.streak.t) end
        local nx = S.ev[i + 1]
        Hold(e.u + 0.3, min(e.u + l.dur - 0.25, nx and nx.u - 0.1 or 1e9), min(FIGHT, Read.Need(n, Words(l.who)) - 0.3), e.kind ~= "kill")
    end

    for _, e in ipairs(S.deeds) do
        if e.dice then Hold(e.u, e.u + e.dice.L, e.dice.L) end
        for i, k in ipairs(e.trip and e.trip.kills or {}) do
            local at = e.u + k.a
            if k.dice then
                Hold(at + 0.1, at + k.diceAt - 0.1, FIRST)
                Hold(at + k.diceAt, at + k.diceAt + k.dice.L, k.dice.L)
            end
            -- (a place you've seen already goes by quickly, but for what's worth stopping for)
            if not k.plain and (not k.brief or k.tag) then
                local n, small, best = 0, Words(k.name) + Words(k.when), k.loot[1]
                if k.says then for _, s in ipairs(k.says) do n = n + Count(s[1]) end else n = Count(k.tag) end
                if best and not (k.dice and k.dice.id == best.id) then
                    n, small = n + Words(best.n), small + Words(best.who) + (best.roll and 2 or 0)
                end
                Hold(at + (k.late or 0) + 0.3, at + k.hold - 0.18, (n > 0 and min(BOSS, Read.Need(n, small)) or NAME + LONG * max(0, Words(k.name) - 2)) - (k.trim or 0))
            end
        end
        for _, q in ipairs(e.trip and e.trip.pops or {}) do
            if q.wipe then Hold(e.u + q.a + 0.1, e.u + q.a + q.hold - 0.2, 1.1 + 0.25 * (q.wipe - 1))
            elseif not q.ding then Hold(e.u + q.a + 0.1, e.u + q.a + q.hold - 0.2, PASS) end
        end
        -- how a run ended, as long as it stands at 1x if there's that much to read
        local p = e.trip
        if p then
            local a, b = e.u + p.done + ns.ReplayInside.BACK, e.u + p.L - p.way.intro / ns.ReplayInside.OUT
            -- (the second look at a place moves on sooner)
            local again = p.run == 2 and AGAIN or 1
            Hold(a, b, min(b - a, Read.Need(Words(p.stop) + Words(p.sum))) * again, nil, 1 / again)
        end
        for _, q in ipairs(e.film and e.film.told or {}) do Hold(e.u + q[1], e.u + q[2], q[3]) end
        if (e.kind == "gear" or e.kind == "lvl") and not e.quiet then
            local to = e.u1
            for _, d in ipairs(S.deeds) do if d ~= e and not d.quiet and d.u > e.u then to = min(to, d.u) end end
            Hold(e.u + 0.1, to - 0.05, SUMMED)
        end
        if e.kind == "spree" then
            local P = Plan.SPREE
            Hold(e.u + P.lead + P.step * min(#e.quests, P.max) + P.slam - 0.1, e.u1 - 0.25, Read.Need(4))
        end
    end

    -- a quest's name, also when something louder cuts it short
    for _, c in ipairs(H._Chains(S)) do
        local q = c[#c]
        Hold(q.su + 0.15, c.lim - 0.1, Read.Need(Words(q.e.n), 2))
    end

    -- what the Spirit Healer says, while you stand before her
    for _, h in ipairs(S.hops) do
        local line = h.kind == "spirit" and H.HEALS[h.nth or 1]
        if line then Hold(h.u0 + Plan.SPIRIT.soul + 0.12, h.u1, Read.Need(Words(line), 0, 1.6) - 0.6, true) end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    S.holds = out
end
