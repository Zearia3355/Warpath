-- Warpath: LogPack
-- The guild war log's packed formats (docs/design/guild-sync-plan.md): the
-- numbers, events, people entries and folds, as printable strings. Pure
-- functions only: no saved data, no game API. Log.lua stores and files them.
--
-- Numbers are varints in a 64-character alphabet with no quote, backslash
-- or pipe: a digit below 32 ends the number, 32 and up carries 5 bits and
-- continues. 0-31 is one character, under 1024 two, under 32768 three.
--
-- An event (a "record"):  len ver num dt | the rest, by version
--   len  characters after this field;  ver  event format version
--   num  the number within its session;  dt  seconds from the session's
--   start (signed). len, ver, num and dt mean the same in every version, so
--   an event of a version this client doesn't know is still identified,
--   kept, passed on unchanged and left out of the pages.
-- Version 1 continues: flags (1 death, 2 shared, 4 PvP), person (the
-- originator's number, 0 unknown), map, then x and y (0-4095) as two
-- fixed digits each and level as one (0 unknown, 1 "??", else level + 1,
-- at most 62), then tier (multi-kill) and extra (kill: feat; death: the
-- streak it ended).
--
-- Version 2 (3.9.0, P.WILDS): a death to the wilds (a creature, a fall,
-- drowning, fatigue), yours alone: map, x and y as version 1, your level
-- as one digit as version 1, then how ("beast", "fall", "drown",
-- "fatigue" or "" when not recorded), the cause (the creature's name),
-- its kind (creature type) and the named place you died in (the minimap's
-- subzone), each a string ("" unknown). 3.8.6 keeps, relays and leaves it
-- out of its counts, as every version it doesn't know.
--
-- Version 3 (3.9.0, P.MATCH): a battleground match summary, yours alone
-- (BattleShare.lua): dt is the match's start. Then the battleground's key
-- (a string), flags (result 0 fought, 1 won, 2 lost, 3 left; + 4 x side,
-- 0 unknown, 1 Alliance, 2 Horde; + 16 x most on your side: 1 blows,
-- 2 healing, 4 damage), length in seconds, both scores and your killing
-- blows, honour kills, deaths, damage, healing, honour, bases assaulted
-- and defended (each + 1, 0 not read), the bases your side held (a
-- string of two-letter keys), the laurels earned (keys, comma-joined),
-- your class, then up to P.MATCH_FOES enemies (count, then each a name
-- (realm left off when it's yours), class and side). A record stays
-- within P.MATCH_MAX characters so one message carries it: enemies are
-- left off to fit. 3.8.6 keeps, relays and leaves it out of its counts.
--
-- Version 4 (3.11, P.QUEUE): a battleground queue's wait, yours alone
-- (Queue.lua, BattleShare.lua): dt is when you joined. Then the
-- battleground's key (a string), the wait in seconds (until the call came,
-- or until you left), the game's estimate when you joined + 1 (0 none),
-- how it ended (0 went in, 1 missed the call, 2 left the queue) and the
-- group's size (1 alone). 3.8.6 to 3.10 keep, relay and leave it out of
-- their counts, as every version they don't know.
--
-- A people entry: ver, name, class (0 unknown), race, guild.
-- A fold: len, fold version, then the totals (P.PackFold).
local ADDON, ns = ...

local P = {}
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local CH, VAL = {}, {}
for i = 1, 64 do CH[i - 1] = DIGITS:sub(i, i) VAL[DIGITS:byte(i)] = i - 1 end
local MAXV = 2 ^ 40
local floor, concat, byte, sub = math.floor, table.concat, string.byte, string.sub

P.EV, P.PEOPLE, P.FOLD = 1, 1, 1 -- format versions written by this release
P.WILDS = 2                        -- the wilds event's version (3.9.0)
P.MATCH = 3                        -- a battleground match summary's version (3.9.0)
P.MATCH_MAX = 140                  -- its most characters: one log message, base 64, carries it
P.MATCH_FOES = 6
P.QUEUE = 4                        -- a battleground queue's wait (3.11)
P.QUEUE_MAX = 4 * 3600             -- the longest wait (and estimate) a record carries                   -- enemies a summary names at most
P.TOP = 50                         -- exact per-enemy counts kept in a fold
P.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
P.FEATS = { "grudge", "nemesis", "payback", "guardian", "clutch", "outnum", "underdog", "comeback",
    "rezkill", "avenged", "rival", "ground", "flawless" }
local CLASS_I, FEAT_I = {}, {}
for i, c in ipairs(P.CLASSES) do CLASS_I[c] = i end
for i, f in ipairs(P.FEATS) do FEAT_I[f] = i end

---------------------------------------------------------------------------
-- Numbers and strings
---------------------------------------------------------------------------

function P.U(v)
    v = floor(tonumber(v) or 0)
    if v < 0 or v >= MAXV then error("log number out of range: " .. tostring(v)) end
    if v < 32 then return CH[v] end
    local out = {}
    while v >= 32 do out[#out + 1] = CH[32 + v % 32] v = floor(v / 32) end
    out[#out + 1] = CH[v]
    return concat(out)
end

-- The number at s[i]; returns it and the next position, or nil.
function P.RU(s, i, stop)
    local v, mul = 0, 1
    stop = stop or #s
    for k = 0, 8 do
        if i + k > stop then return nil end
        local d = VAL[byte(s, i + k)]
        if not d then return nil end
        if d < 32 then return v + d * mul, i + k + 1 end
        v, mul = v + (d - 32) * mul, mul * 32
    end
end

-- Fixed width, 6 bits a digit: F1 0-63, F2 0-4095.
function P.F1(v) return CH[v] end
function P.F2(v) return CH[floor(v / 64)] .. CH[v % 64] end
function P.RF(s, i, n, stop)
    if i + n - 1 > (stop or #s) then return nil end
    local v = 0
    for k = 0, n - 1 do
        local d = VAL[byte(s, i + k)]
        if not d then return nil end
        v = v * 64 + d
    end
    return v, i + n
end

function P.S(v) v = floor(v) return P.U(v >= 0 and v * 2 or -v * 2 - 1) end
function P.RS(s, i, stop)
    local u, j = P.RU(s, i, stop)
    if not u then return nil end
    if u % 2 == 1 then return -(u + 1) / 2, j end
    return u / 2, j
end

function P.Str(s) s = tostring(s or "") return P.U(#s) .. s end
function P.RStr(s, i, stop)
    local n, j = P.RU(s, i, stop)
    if not n or j + n - 1 > (stop or #s) then return nil end
    return sub(s, j, j + n - 1), j + n
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function Lv(lv)
    if lv == -1 then return 1 end
    if type(lv) ~= "number" or lv < 1 then return 0 end
    return math.min(floor(lv), 62) + 1
end
local function Coord(v)
    v = tonumber(v) or 0
    return math.max(0, math.min(4095, floor(v * 4096)))
end

-- e: { num, t (server time), kind "K"/"D", shared, pvp, person, map, x, y,
-- lv, tier, feat (key) or streak }. session: the session's start.
function P.Pack(e, session)
    local flags = (e.kind == "D" and 1 or 0) + (e.shared and 2 or 0) + (e.pvp and 4 or 0)
    local extra = e.kind == "D" and math.min(floor(e.streak or 0), 2 ^ 20) or (FEAT_I[e.feat or ""] or 0)
    local body = P.U(P.EV) .. P.U(e.num) .. P.S((e.t or session) - session) .. P.U(flags) .. P.U(e.person or 0)
        .. P.U(e.map or 0) .. P.F2(Coord(e.x)) .. P.F2(Coord(e.y)) .. P.F1(Lv(e.lv))
        .. P.U(math.min(floor(e.tier or 0), 255)) .. P.U(extra)
    return P.U(#body) .. body
end

-- A death to the wilds (version 2). e: { num, t, map, x, y, lv, how,
-- cause, ckind, place }.
function P.PackWilds(e, session)
    local body = P.U(P.WILDS) .. P.U(e.num) .. P.S((e.t or session) - session) .. P.U(e.map or 0)
        .. P.F2(Coord(e.x)) .. P.F2(Coord(e.y)) .. P.F1(Lv(e.lv))
        .. P.Str(e.how) .. P.Str(e.cause) .. P.Str(e.ckind) .. P.Str(e.place)
    return P.U(#body) .. body
end

local function UnpackWilds(rec, k, e)
    local map, x, y, lv
    map, k = P.RU(rec, k) if not map then return nil end
    x, k = P.RF(rec, k, 2) if not x then return nil end
    y, k = P.RF(rec, k, 2) if not y then return nil end
    lv, k = P.RF(rec, k, 1) if not lv then return nil end
    local str = {}
    for n = 1, 4 do
        str[n], k = P.RStr(rec, k)
        if not str[n] then return nil end
    end
    if k ~= #rec + 1 then return nil end
    e.kind, e.map = "W", map > 0 and map or nil
    e.x, e.y = (x + 0.5) / 4096, (y + 0.5) / 4096
    e.lv = lv == 1 and -1 or (lv > 1 and lv - 1 or nil)
    local function O(v) return v ~= "" and v or nil end
    e.how, e.cause, e.ckind, e.place = O(str[1]), O(str[2]), O(str[3]), O(str[4])
    return e
end

-- A battleground match summary (version 3). e: { num, t (the match's
-- start), bg, res ("won", "lost", "left" or nil), side ("Alliance",
-- "Horde" or nil), top { kb, heal, dmg }, len, score { mine, theirs },
-- kb, hk, d, dmg, heal, honor, a, df (nil: not read), held (base keys),
-- laurels (keys), cls (class token), foes { { n, c, side } } }. nil when
-- it can't be packed within P.MATCH_MAX even with no enemies.
local RES_I = { won = 1, lost = 2, left = 3 }
local RES_OF = { [0] = nil, "won", "lost", "left" }
local SIDE_I = { Alliance = 1, Horde = 2 }
local SIDE_OF = { "Alliance", "Horde" }
local function N1(v) v = tonumber(v) return v and v >= 0 and P.U(math.min(floor(v), MAXV - 2) + 1) or P.U(0) end
local function Keys(list, sep, pat, max)
    local out = {}
    for _, k in ipairs(type(list) == "table" and list or {}) do
        if type(k) == "string" and k:match(pat) then out[#out + 1] = k end
    end
    local s = concat(out, sep)
    return #s <= max and s or ""
end
function P.PackMatch(e, session)
    local top = e.top or {}
    local flags = (RES_I[e.res or ""] or 0) + 4 * (SIDE_I[e.side or ""] or 0)
        + 16 * ((top.kb and 1 or 0) + (top.heal and 2 or 0) + (top.dmg and 4 or 0))
    local sc = e.score or {}
    local head = P.U(P.MATCH) .. P.U(e.num) .. P.S((e.t or session) - session) .. P.Str(e.bg) .. P.U(flags)
        .. P.U(math.max(0, floor(e.len or 0))) .. N1(sc[1]) .. N1(sc[2])
        .. N1(e.kb) .. N1(e.hk) .. N1(e.d) .. N1(e.dmg) .. N1(e.heal) .. N1(e.honor) .. N1(e.a) .. N1(e.df)
        .. P.Str(Keys(e.held, "", "^%u%u$", 20)) .. P.Str(Keys(e.laurels, ",", "^%l+$", 60))
        .. P.U(CLASS_I[e.cls or ""] or 0)
    local foes = {}
    for _, f in ipairs(e.foes or {}) do
        if #foes >= P.MATCH_FOES then break end
        if type(f.n) == "string" and #f.n <= 48 and not f.n:find("[|,]") then
            local one = P.Str(f.n) .. P.U(CLASS_I[f.c or ""] or 0) .. P.U(SIDE_I[f.side or ""] or 0)
            local try = head .. P.U(#foes + 1) .. concat(foes) .. one
            if #P.U(#try) + #try > P.MATCH_MAX then break end
            foes[#foes + 1] = one
        end
    end
    local body = head .. P.U(#foes) .. concat(foes)
    if #P.U(#body) + #body > P.MATCH_MAX then return nil end
    return P.U(#body) .. body
end

local function UnpackMatch(rec, k, e)
    local bg, flags, len
    bg, k = P.RStr(rec, k) if not bg or not bg:match("^%u%u?%u?%u?$") then return nil end
    flags, k = P.RU(rec, k) if not flags or flags > 127 then return nil end
    len, k = P.RU(rec, k) if not len or len > 4 * 3600 then return nil end
    local n = {}
    for i = 1, 10 do
        n[i], k = P.RU(rec, k)
        if not n[i] then return nil end
        n[i] = n[i] > 0 and n[i] - 1 or nil
    end
    local held, laurels, cls, nf
    held, k = P.RStr(rec, k) if not held or #held > 20 or not held:match("^[%u]*$") or #held % 2 == 1 then return nil end
    laurels, k = P.RStr(rec, k) if not laurels or #laurels > 60 or not laurels:match("^[%l,]*$") then return nil end
    cls, k = P.RU(rec, k) if not cls or cls > #P.CLASSES then return nil end
    nf, k = P.RU(rec, k) if not nf or nf > P.MATCH_FOES then return nil end
    local foes = {}
    for i = 1, nf do
        local name, c, sd
        name, k = P.RStr(rec, k) if not name or name == "" or #name > 48 or name:find("[|,]") then return nil end
        c, k = P.RU(rec, k) if not c or c > #P.CLASSES then return nil end
        sd, k = P.RU(rec, k) if not sd or sd > 2 then return nil end
        foes[i] = { n = name, c = P.CLASSES[c], side = SIDE_OF[sd] }
    end
    if k ~= #rec + 1 then return nil end
    e.kind, e.bg, e.len = "B", bg, len > 0 and len or nil
    e.res, e.side = RES_OF[flags % 4], SIDE_OF[floor(flags / 4) % 4]
    local tb = floor(flags / 16)
    if tb > 0 then e.top = { kb = tb % 2 == 1 or nil, heal = floor(tb / 2) % 2 == 1 or nil, dmg = floor(tb / 4) % 2 == 1 or nil } end
    if n[1] and n[2] then e.score = { n[1], n[2] } end
    e.kb, e.hk, e.d, e.dmg, e.heal, e.honor, e.a, e.df = n[3], n[4], n[5], n[6], n[7], n[8], n[9], n[10]
    e.held = {}
    for i = 1, #held, 2 do e.held[#e.held + 1] = held:sub(i, i + 1) end
    e.laurels = {}
    for key in laurels:gmatch("[^,]+") do e.laurels[#e.laurels + 1] = key end
    e.cls, e.foes = P.CLASSES[cls], foes
    return e
end

-- A queue's wait (3.11): e = { num, t (joined), bg, w, est, out, g }.
local OUT_I = { ["in"] = 0, miss = 1, left = 2 }
local OUT_OF = { [0] = "in", "miss", "left" }
function P.PackQueue(e, session)
    if type(e.bg) ~= "string" or not e.bg:match("^%u%u?%u?%u?$") then return nil end
    local w = math.min(math.max(0, floor(tonumber(e.w) or 0)), P.QUEUE_MAX)
    local est = tonumber(e.est)
    est = est and est > 0 and math.min(floor(est), P.QUEUE_MAX) + 1 or 0
    local body = P.U(P.QUEUE) .. P.U(e.num) .. P.S((e.t or session) - session) .. P.Str(e.bg) .. P.U(w) .. P.U(est)
        .. P.U(OUT_I[e.out or "in"] or 0) .. P.U(math.min(math.max(1, floor(tonumber(e.g) or 1)), 40))
    return P.U(#body) .. body
end

local function UnpackQueue(rec, k, e)
    local bg, w, est, out, g
    bg, k = P.RStr(rec, k) if not bg or not bg:match("^%u%u?%u?%u?$") then return nil end
    w, k = P.RU(rec, k) if not w or w > P.QUEUE_MAX then return nil end
    est, k = P.RU(rec, k) if not est or est > P.QUEUE_MAX + 1 then return nil end
    out, k = P.RU(rec, k) if not out or out > 2 then return nil end
    g, k = P.RU(rec, k) if not g or g < 1 or g > 40 then return nil end
    if k ~= #rec + 1 then return nil end
    e.kind, e.bg, e.w, e.est, e.out, e.g = "Q", bg, w, est > 0 and est - 1 or nil, OUT_OF[out], g
    return e
end

-- The record starting at s[i]: its text, ver, num, dt and the next
-- position, or nil when it's cut or malformed.
function P.Head(s, i)
    i = i or 1
    local len, j = P.RU(s, i)
    if not len or len < 3 or j + len - 1 > #s then return nil end
    local stop = j + len - 1
    local ver, k = P.RU(s, j, stop)
    if not ver or ver < 1 then return nil end
    local num, k2 = P.RU(s, k, stop)
    if not num or num < 1 then return nil end
    local dt, k3 = P.RS(s, k2, stop)
    if not dt then return nil end
    return sub(s, i, stop), ver, num, dt, stop + 1, k3
end

-- A record (text) decoded, with its session; nil when malformed. A version
-- this client doesn't know decodes to { unknown = true, ver, num, t }.
function P.Unpack(rec, session)
    local text, ver, num, dt, nxt, k = P.Head(rec, 1)
    if not text or nxt ~= #rec + 1 then return nil end
    local e = { num = num, t = session + dt, ver = ver }
    if ver == P.WILDS then return UnpackWilds(rec, k, e) end
    if ver == P.MATCH then return UnpackMatch(rec, k, e) end
    if ver == P.QUEUE then return UnpackQueue(rec, k, e) end
    if ver ~= 1 then e.unknown = true return e end
    local f = {}
    for n = 1, 8 do
        if n == 4 or n == 5 then f[n], k = P.RF(rec, k, 2)
        elseif n == 6 then f[n], k = P.RF(rec, k, 1)
        else f[n], k = P.RU(rec, k) end
        if not f[n] then return nil end
    end
    if k ~= #rec + 1 then return nil end
    local flags, lv = f[1], f[6]
    if flags > 7 or f[7] > 255 then return nil end
    e.kind = flags % 2 == 1 and "D" or "K"
    e.shared = floor(flags / 2) % 2 == 1 or nil
    e.pvp = floor(flags / 4) % 2 == 1 or nil
    e.person = f[2] > 0 and f[2] or nil
    e.map = f[3] > 0 and f[3] or nil
    e.x, e.y = (f[4] + 0.5) / 4096, (f[5] + 0.5) / 4096
    e.lv = lv == 1 and -1 or (lv > 1 and lv - 1 or nil)
    e.tier = f[7] > 0 and f[7] or nil
    if e.kind == "D" then e.streak = f[8] else e.feat = P.FEATS[f[8]] end
    return e
end

-- Records run together, split; nil if any is cut or malformed (a message
-- stands alone: a damaged one is refused whole).
function P.Split(s)
    local out, i = {}, 1
    if type(s) ~= "string" then return nil end
    while i <= #s do
        local text, _, _, _, nxt = P.Head(s, i)
        if not text then return nil end
        out[#out + 1] = text
        i = nxt
    end
    return out
end

---------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------

-- p: { name, class (token), race, guild } -> an entry (text).
function P.Person(p)
    return P.U(P.PEOPLE) .. P.Str(p.name) .. P.U(CLASS_I[p.class or ""] or 0) .. P.Str(p.race) .. P.Str(p.guild)
end

function P.ReadPerson(entry)
    local ver, i = P.RU(entry, 1)
    if not ver then return nil end
    if ver ~= 1 then return { unknown = true } end
    local name, c, race, guild
    name, i = P.RStr(entry, i) if not name then return nil end
    c, i = P.RU(entry, i) if not c then return nil end
    race, i = P.RStr(entry, i) if not race then return nil end
    guild, i = P.RStr(entry, i) if not guild or i ~= #entry + 1 then return nil end
    return { name = name ~= "" and name or nil, class = P.CLASSES[c], race = race ~= "" and race or nil,
        guild = guild ~= "" and guild or nil }
end

-- { [n] = entry } <-> "n entry n entry ..."
function P.PackPeople(map)
    local keys, out = {}, {}
    for n in pairs(map) do keys[#keys + 1] = n end
    table.sort(keys)
    for _, n in ipairs(keys) do out[#out + 1] = P.U(n) .. P.Str(map[n]) end
    return concat(out)
end
function P.SplitPeople(s)
    local map, i = {}, 1
    if type(s) ~= "string" then return nil end
    while i <= #s do
        local n, j = P.RU(s, i)
        if not n or n < 1 then return nil end
        local entry, k = P.RStr(s, j)
        if not entry or not P.ReadPerson(entry) then return nil end
        map[n], i = entry, k
    end
    return map
end

---------------------------------------------------------------------------
-- Folds: one originator's totals in place of events. A fold can't be
-- rebuilt once its events are gone, so its format is fixed and versioned.
-- Everyone folding the same events gets the same bytes: every list is
-- sorted, hours are of server time (UTC), never the reader's local time.
--   covers   { { session, n } }: sessions folded whole, numbers 1 to n
--   kills, deaths, ks (kills with the shared mark), best (streak)
--   maps     [map] = { k, d, ks };  hours [0..23] = { k, ks }
--   classes  [class index, 0 unknown] = { k, ks }
--   guilds   { { name, k } } top P.TOP, grest: kills of the rest
--   foes     { { name, n, ns } } the P.TOP most killed (count, then name),
--            frest / frestShared: kills of all the others, fdistinct: how many
--   seed     the seed version a seed fold came from, else 0
---------------------------------------------------------------------------

function P.EmptyFold()
    local f = { covers = {}, kills = 0, deaths = 0, ks = 0, best = 0, maps = {}, hours = {}, classes = {},
        guilds = {}, grest = 0, foes = {}, frest = 0, frestShared = 0, fdistinct = 0, seed = 0 }
    for h = 0, 23 do f.hours[h] = { 0, 0 } end
    return f
end

local function HourOf(t) return floor((t % 86400) / 3600) end
P.HourOf = HourOf
function P.DayOf(t) return floor(t / 86400) end

-- Cut a { [name] = { n, ns } } count to the top P.TOP (by n, then name).
local function Cut(counts)
    local list = {}
    for name, c in pairs(counts) do list[#list + 1] = { name, c[1], c[2] or 0 } end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local top, rest, restS, distinct = {}, 0, 0, 0
    for i, e in ipairs(list) do
        if i <= P.TOP then top[#top + 1] = e
        else rest, restS, distinct = rest + e[2], restS + e[3], distinct + 1 end
    end
    return top, rest, restS, distinct
end
P.Cut = Cut

-- Add decoded events into a fold (a new one by default). person(n) gives
-- the event's person entry, decoded, or nil. Only version 1 events fold:
-- unknown versions, and the wilds (version 2, which a 3.8.6 fold would
-- count as deaths), are never folded; the caller leaves them in detail.
function P.FoldEvents(events, person, base)
    local f = base and P.MergeFold(base, P.EmptyFold()) or P.EmptyFold()
    local foes, guilds = {}, {}
    for _, e in ipairs(f.foes) do foes[e[1]] = { e[2], e[3] } end
    for _, e in ipairs(f.guilds) do guilds[e[1]] = { e[2] } end
    local seen = {}
    for _, e in ipairs(events) do
        if not e.unknown and (e.ver or 1) == 1 then
            local sh = e.shared and 1 or 0
            local m = e.map or 0
            local mt = f.maps[m] or { 0, 0, 0 }
            f.maps[m] = mt
            if e.kind == "K" then
                f.kills, f.ks = f.kills + 1, f.ks + sh
                mt[1], mt[3] = mt[1] + 1, mt[3] + sh
                local h = f.hours[HourOf(e.t)]
                h[1], h[2] = h[1] + 1, h[2] + sh
                local p = e.person and person and person(e.person) or nil
                local ci = p and CLASS_I[p.class or ""] or 0
                local c = f.classes[ci] or { 0, 0 }
                f.classes[ci] = c
                c[1], c[2] = c[1] + 1, c[2] + sh
                if p and p.name then
                    local fe = foes[p.name] or { 0, 0 }
                    foes[p.name] = fe
                    fe[1], fe[2] = fe[1] + 1, fe[2] + sh
                end
                if p and p.guild then
                    local ge = guilds[p.guild] or { 0 }
                    guilds[p.guild] = ge
                    ge[1] = ge[1] + 1
                end
            else
                f.deaths, mt[2] = f.deaths + 1, mt[2] + 1
                if (e.streak or 0) > f.best then f.best = e.streak end
            end
        end
        local s = e.session
        if s then seen[s] = math.max(seen[s] or 0, e.num) end
    end
    for s, n in pairs(seen) do f.covers[#f.covers + 1] = { s, n } end
    table.sort(f.covers, function(a, b) return a[1] < b[1] end)
    local frest, frestS, distinct
    f.foes, frest, frestS, distinct = Cut(foes)
    f.frest, f.frestShared, f.fdistinct = f.frest + frest, f.frestShared + frestS, f.fdistinct + distinct
    local grest
    f.guilds, grest = Cut(guilds)
    for _, g in ipairs(f.guilds) do g[3] = nil end
    f.grest = f.grest + grest
    return f
end

-- a + b, a new fold. Per-enemy lists are summed by name, then cut again.
function P.MergeFold(a, b)
    local f = P.EmptyFold()
    local foes, guilds, covers = {}, {}, {}
    for _, x in ipairs({ a, b }) do
        f.kills, f.deaths, f.ks = f.kills + x.kills, f.deaths + x.deaths, f.ks + x.ks
        f.best = math.max(f.best, x.best)
        f.seed = math.max(f.seed, x.seed or 0)
        for m, v in pairs(x.maps) do
            local t = f.maps[m] or { 0, 0, 0 }
            f.maps[m] = t
            t[1], t[2], t[3] = t[1] + v[1], t[2] + v[2], t[3] + v[3]
        end
        for h = 0, 23 do f.hours[h][1], f.hours[h][2] = f.hours[h][1] + x.hours[h][1], f.hours[h][2] + x.hours[h][2] end
        for c, v in pairs(x.classes) do
            local t = f.classes[c] or { 0, 0 }
            f.classes[c] = t
            t[1], t[2] = t[1] + v[1], t[2] + v[2]
        end
        for _, e in ipairs(x.foes) do
            local t = foes[e[1]] or { 0, 0 }
            foes[e[1]] = t
            t[1], t[2] = t[1] + e[2], t[2] + e[3]
        end
        for _, e in ipairs(x.guilds) do guilds[e[1]] = { (guilds[e[1]] and guilds[e[1]][1] or 0) + e[2] } end
        f.frest, f.frestShared, f.fdistinct = f.frest + x.frest, f.frestShared + x.frestShared, f.fdistinct + x.fdistinct
        f.grest = f.grest + x.grest
        for _, c in ipairs(x.covers) do covers[c[1]] = math.max(covers[c[1]] or 0, c[2]) end
    end
    for s, n in pairs(covers) do f.covers[#f.covers + 1] = { s, n } end
    table.sort(f.covers, function(p, q) return p[1] < q[1] end)
    local frest, frestS, distinct, grest
    f.foes, frest, frestS, distinct = Cut(foes)
    f.frest, f.frestShared, f.fdistinct = f.frest + frest, f.frestShared + frestS, f.fdistinct + distinct
    f.guilds, grest = Cut(guilds)
    for _, g in ipairs(f.guilds) do g[3] = nil end
    f.grest = f.grest + grest
    return f
end

local function SortedKeys(t)
    local k = {}
    for key in pairs(t) do k[#k + 1] = key end
    table.sort(k)
    return k
end

function P.PackFold(f)
    local U, out = P.U, { P.U(P.FOLD), P.U(#f.covers) }
    for _, c in ipairs(f.covers) do out[#out + 1] = U(c[1]) .. U(c[2]) end
    out[#out + 1] = U(f.kills) .. U(f.deaths) .. U(f.ks) .. U(f.best)
    local maps = SortedKeys(f.maps)
    out[#out + 1] = U(#maps)
    for _, m in ipairs(maps) do local v = f.maps[m] out[#out + 1] = U(m) .. U(v[1]) .. U(v[2]) .. U(v[3]) end
    for h = 0, 23 do out[#out + 1] = U(f.hours[h][1]) .. U(f.hours[h][2]) end
    local cl = SortedKeys(f.classes)
    out[#out + 1] = U(#cl)
    for _, c in ipairs(cl) do local v = f.classes[c] out[#out + 1] = U(c) .. U(v[1]) .. U(v[2]) end
    out[#out + 1] = U(#f.guilds)
    for _, g in ipairs(f.guilds) do out[#out + 1] = P.Str(g[1]) .. U(g[2]) end
    out[#out + 1] = U(f.grest) .. U(#f.foes)
    for _, e in ipairs(f.foes) do out[#out + 1] = P.Str(e[1]) .. U(e[2]) .. U(e[3]) end
    out[#out + 1] = U(f.frest) .. U(f.frestShared) .. U(f.fdistinct) .. U(f.seed or 0)
    local body = concat(out)
    return U(#body) .. body
end

-- A packed fold read back; nil when malformed, { unknown = true, ver }
-- for a fold version this client doesn't know.
function P.UnpackFold(s)
    if type(s) ~= "string" then return nil end
    local len, i = P.RU(s, 1)
    if not len or i + len - 1 ~= #s then return nil end
    local ok, f = pcall(function()
        local function N() local v v, i = P.RU(s, i) if not v then error("cut") end return v end
        local function T() local v v, i = P.RStr(s, i) if not v then error("cut") end return v end
        local ver = N()
        if ver ~= 1 then return { unknown = true, ver = ver } end
        local f = P.EmptyFold()
        for _ = 1, N() do f.covers[#f.covers + 1] = { N(), N() } end
        f.kills, f.deaths, f.ks, f.best = N(), N(), N(), N()
        for _ = 1, N() do local m = N() f.maps[m] = { N(), N(), N() } end
        for h = 0, 23 do f.hours[h] = { N(), N() } end
        for _ = 1, N() do local c = N() f.classes[c] = { N(), N() } end
        for _ = 1, N() do f.guilds[#f.guilds + 1] = { T(), N() } end
        f.grest = N()
        for _ = 1, N() do f.foes[#f.foes + 1] = { T(), N(), N() } end
        f.frest, f.frestShared, f.fdistinct, f.seed = N(), N(), N(), N()
        if i ~= #s + 1 then error("trailing") end
        return f
    end)
    if ok then return f end
end

ns.LogPack = P
