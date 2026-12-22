-- Warpath: Allies
-- Your allies (3.9.0, docs/design/allies.md, "Allies"): players you've
-- added, in any guild or none, who share their war with you by whisper
-- and you yours with them. This file is the list and the handshake:
-- asking, accepting, declining (silent), removing, the pair key, a
-- character proving itself with the key, greeting once per login, and
-- hiding the game's "No player named" line for Warpath's own whispers.
-- What is exchanged once paired is AlliesSync.lua's.
--
-- Saved: WarpathGlobal.allies = { v = 1, [faction] = { list = { {
--   st = "ok" (accepted both ways) | "asked" (you asked, no answer yet) |
--        "req" (they asked you),
--   key = the pair key (st "ok"), main = the name key first added,
--   at = when asked or accepted, hide = true (hidden from your pages),
--   inst = { [install id] = true } (theirs, from greetings; at most 4),
--   chars = { [name key] = { n = "First Last", k = class, l = level,
--             at = last heard } } (at most 12) } },
--   declined = { [name key] = when } (at most 100) } }. Account-wide, per
-- faction; additive: nothing else in WarpathGlobal changes.
--
-- Messages (proto 1, whispers only, never relayed):
--   1|J|R|version|class|level                    a request (the one thing
--                                                 sent to someone not accepted)
--   1|J|A|key|version|class|level                accepted: the pair key (or a
--                                                 new one, re-pairing)
--   1|J|G|proof|version|class|level|fp|install   greeting (g: the reply)
--   1|W|proof|...                                AlliesSync.lua's envelope
-- proof: a short hash of the pair key, so the key itself never travels
-- after the swap. Everything received is length- and pattern-checked;
-- nothing from a stranger but a request is kept, and every table a
-- stranger can fill is bounded.
local ADDON, ns = ...
local C, S = ns.C, ns.S

local A = {
    VERSION = 1,     -- WarpathGlobal.allies' own version
    MAX = 30,        -- allies, asked included
    WAITING = 10,    -- requests waiting for your answer
    CHARS = 12,      -- characters kept per ally
    NAME_MAX = 40,
    GREET_AFTER = 8, -- seconds after your own log is open
    ASK_FOR = 14 * 86400, -- an unanswered request goes out again at login for two weeks
    FRESH = 5,       -- "No player named" within this long of our whisper is ours
}
local stats = { sent = 0, got = 0, dropped = 0, refused = 0, code = nil, hidden = 0, greeted = 0,
    requests = 0, strangers = 0, lastSync = nil }
A.stats = stats

local Secret = function(v) return ns.Secret and ns.Secret(v) end
local function Key(n) return ns.Roster.Key(n) end
local function Print(msg) ns.Print(msg) end
local function On() return ns.cfg ~= nil and ns.cfg.allyShare ~= false end
A.On = On

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function Faction() return (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral" end

local function Root()
    if type(WarpathGlobal) ~= "table" then return nil end
    local g = WarpathGlobal
    if type(g.allies) ~= "table" then g.allies = { v = A.VERSION } end
    if (tonumber(g.allies.v) or 1) > A.VERSION then return nil end -- a newer release's: left alone
    local f = Faction()
    local t = g.allies[f]
    if type(t) ~= "table" then t = {} g.allies[f] = t end
    if type(t.list) ~= "table" then t.list = {} end
    return t
end
A.Root = Root

local function List() local r = Root() return r and r.list or {} end

-- The entry holding a character of that name, and the name's key.
local function Find(name)
    local k = Key(name)
    if k == "" then return nil, k end
    for _, p in ipairs(List()) do
        if type(p) == "table" and type(p.chars) == "table" and p.chars[k] then return p, k end
    end
    return nil, k
end
A.Find = Find

local function Count(st)
    local n = 0
    for _, p in ipairs(List()) do if p.st == st or (not st and p.st ~= "req") then n = n + 1 end end
    return n
end

local function Remove(p)
    local list = List()
    for i = #list, 1, -1 do if list[i] == p then table.remove(list, i) end end
end

local function Changed()
    if ns.ChronLedger and ns.ChronLedger.Invalidate then pcall(ns.ChronLedger.Invalidate) end
    if ns.LedgerCircle then ns.LedgerCircle.Invalidate() end
    if ns.LogView then ns.LogView.Reset() end
    if ns.AllyAskRefresh then ns.AllyAskRefresh() end -- the HUD's ally request panel (3.10)
    if ns.Chron and ns.Chron.Render and ns.Chron.book and ns.Chron.book:IsShown() then pcall(ns.Chron.Render) end
end
A.Changed = Changed

-- A name as typed or as the game gives it: "First Last" (one word too),
-- letters only, or nil.
local function Clean(s)
    if type(s) ~= "string" or Secret(s) then return nil end
    s = s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    if #s < 2 or #s > A.NAME_MAX or s:find("[%c%d%p]") then return nil end
    local _, words = s:gsub("%S+", "")
    if words > 2 then return nil end
    return s
end
A.Clean = Clean

local CLASSES = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, SHAMAN = true,
    MAGE = true, WARLOCK = true, DRUID = true }

local function Note(p, name, cls, lvl)
    local k = Key(name)
    local c = p.chars[k]
    if not c then
        local n = 0
        for _ in pairs(p.chars) do n = n + 1 end
        if n >= A.CHARS then return nil end
        c = { n = name }
        p.chars[k] = c
    end
    c.at = time()
    if CLASSES[cls] then c.k = cls end
    lvl = tonumber(lvl)
    if lvl and lvl >= 1 and lvl <= 100 then c.l = math.floor(lvl) end
    return c
end

---------------------------------------------------------------------------
-- Keys and proofs
---------------------------------------------------------------------------

local B62 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local function NewKey()
    local mix = math.floor((GetTime() * 1000) % 1000003) + (time() % 1000003)
    if debugprofilestop then mix = mix + math.floor(debugprofilestop() * 1000) % 1000003 end
    local out = {}
    for i = 1, 16 do
        local v = (math.random(0, 61) + mix) % 62 + 1
        out[i] = B62:sub(v, v)
        mix = math.floor(mix / 7) + i * 31
    end
    return table.concat(out)
end

-- The proof is bound to the sender's name: what one ally sends can't be
-- replayed under another name.
local proofs, proofN = {}, 0 -- cached; emptied at 500, so strangers' names can't fill it
local function Proof(key, who)
    if type(key) ~= "string" then return nil end
    local s = key .. "@" .. Key(who)
    local p = proofs[s]
    if p then return p end
    local h1, h2 = 7, 11
    for i = 1, #s do
        local b = s:byte(i)
        h1 = (h1 * 131 + b) % 1073741789
        h2 = (h2 * 137 + b * 3) % 1073741783
    end
    local out = {}
    for _, h in ipairs({ h1, h2 }) do
        for _ = 1, 5 do
            local v = h % 62 + 1
            out[#out + 1] = B62:sub(v, v)
            h = math.floor(h / 62)
        end
    end
    p = table.concat(out)
    if proofN >= 500 then proofs, proofN = {}, 0 end
    proofs[s], proofN = p, proofN + 1
    return p
end
A.Proof = Proof
-- Your own proof for a pair (what you send).
local function MyProof(p) return Proof(p.key, ns.Log and ns.Log.MyName and ns.Log.MyName() or ns.myName) end
A.MyProof = MyProof

-- The accepted ally whose key made this proof for this sender.
local function ByProof(proof, sender)
    if type(proof) ~= "string" or #proof ~= 10 then return nil end
    for _, p in ipairs(List()) do
        if p.st == "ok" and p.key and Proof(p.key, sender) == proof then return p end
    end
end
A.ByProof = ByProof

---------------------------------------------------------------------------
-- Who's online, and the "No player named" line
---------------------------------------------------------------------------

local heard = {}      -- name key -> GetTime() of anything valid from them this session
local gone = {}       -- name key -> when the game said they're offline
local whispered = {}  -- exact name -> when Warpath's own whisper to it went out
local typed = {}      -- name key -> when the player whispered that name themselves
local filterOn, hookOn = false, false

local function Heard(name) heard[Key(name)] = GetTime() gone[Key(name)] = nil end
A.Heard = Heard

local function InGroup(name)
    if UnitInParty and (UnitInParty(name) or (UnitInRaid and UnitInRaid(name))) then return true end
    return false
end

local function FriendOnline(name)
    local info, zone
    if C_FriendList and C_FriendList.GetFriendInfo then
        local ok, i = pcall(C_FriendList.GetFriendInfo, name)
        if ok and type(i) == "table" then info, zone = i.connected, i.area end
    end
    return info == true, info == true and type(zone) == "string" and zone ~= "" and zone or nil
end
-- Where someone online is, where the guild roster or the friends list says.
function A.ZoneOf(name)
    local r = ns.Roster and ns.Roster.Online(name) == true and ns.Roster.Info(name)
    if r and r.zone then return r.zone end
    local _, zone = FriendOnline(name)
    return zone
end

-- Known to be online now: heard this session and not gone since, on the
-- guild roster as online, in your group, or online on the friends list.
local function Online(name)
    local k = Key(name)
    if gone[k] then return false end
    if heard[k] then return true end
    if ns.Roster and ns.Roster.Online(name) == true then return true end
    return InGroup(name) or (FriendOnline(name))
end
A.Online = Online
A.InGroup = InGroup
function A.Gone(name) local k = Key(name) gone[k], heard[k] = GetTime(), nil end
function A.HeardAt(name) return heard[Key(name)] end

-- Wire's word on each ally whisper (Share.lua).
function A.Tried(item, r)
    if r == "sent" then
        stats.sent = stats.sent + 1
        if type(item.target) == "string" then whispered[item.target] = GetTime() end
    else
        if r ~= "retry" then stats.refused = stats.refused + 1 end
        stats.code = tostring(item.code or r)
        if r == "went offline" then A.Gone(item.target) end
    end
end

local NOT_FOUND
local function NotFoundPattern()
    local f = type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" and ERR_CHAT_PLAYER_NOT_FOUND_S
        or "No player named '%s' is currently playing."
    local i = f:find("%s", 1, true)
    if not i then return nil end
    local function Esc(x) return (x:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
    return "^" .. Esc(f:sub(1, i - 1)) .. "(.+)" .. Esc(f:sub(i + 2)) .. "$"
end

-- Hide the line only for a whisper Warpath sent to that exact name a
-- moment ago, and only when the player hasn't whispered it themselves.
local function Filter(_, _, msg, ...)
    if type(msg) ~= "string" or Secret(msg) or not NOT_FOUND then return false end
    local name = msg:match(NOT_FOUND)
    if not name then return false end
    local now, t = GetTime(), whispered[name]
    if Find(name) then A.Gone(name) end -- an ally's character: offline, whoever asked
    if not t or now - t > A.FRESH then return false end
    local u = typed[Key(name)]
    if u and now - u <= A.FRESH then return false end
    A.Gone(name)
    stats.hidden = stats.hidden + 1
    return true
end
A.Filter = Filter

local function SetUpFilter()
    NOT_FOUND = NotFoundPattern()
    if hooksecurefunc then
        local function Typed(_, chatType, _, target)
            if chatType == "WHISPER" and type(target) == "string" and not Secret(target) then typed[Key(target)] = GetTime() end
        end
        local ok = pcall(hooksecurefunc, "SendChatMessage", Typed)
        if ok and C_ChatInfo and C_ChatInfo.SendChatMessage then pcall(hooksecurefunc, C_ChatInfo, "SendChatMessage", Typed) end
        hookOn = ok
    end
    local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if add and NOT_FOUND and hookOn then
        local ok = pcall(add, "CHAT_MSG_SYSTEM", Filter)
        filterOn = ok and true or false
    end
end
function A.FilterOn() return filterOn end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local function Lockdown()
    local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not f then return false end
    local ok, v = pcall(f)
    return ok and not Secret(v) and v == true
end
A.Lockdown = Lockdown

-- Whisper one message to a name, exactly "First Last". Nothing inside an
-- instance (unless allowInside, used for ally mugs) or during chat lockdown
-- (except live ally mugs AM, which queue and retry via Wire.Pump).
local function Whisper(name, msg, bulk, tag, allowInside)
    if not On() or (S.inInstance and not allowInside) or (tag ~= "AM" and Lockdown()) then stats.dropped = stats.dropped + 1 return false end
    local W = ns.Wire
    return W.Send(msg, "WHISPER", name, W.ALLY, nil, tag or (bulk and "AB" or "AJ"))
end
A.Whisper = Whisper

local function Me()
    local _, cls = UnitClass("player")
    local lvl = UnitLevel and UnitLevel("player") or 0
    return ns.VERSION or "", type(cls) == "string" and cls or "", type(lvl) == "number" and lvl or 0
end

local function Fields(...)
    local t = { ... }
    for i = 1, select("#", ...) do t[i] = tostring(t[i] == nil and "" or t[i]) end
    return table.concat(t, "|")
end

local function Fp(p) return ns.AlliesSync and ns.AlliesSync.Fingerprint(p) or "0" end
local function Install() return ns.Log and select(2, ns.Log.Me()) or "" end

local asked = {}   -- name key -> a request went out this session
local greeted = {} -- name key -> greeted (or replied to) this session
local pending = {} -- name key -> { key, at }: a key we sent, waiting for theirs
local rekeys = {}  -- name key -> keys sent this session (re-pairing)

local function SendRequest(name)
    local k = Key(name)
    if asked[k] then return false end
    asked[k] = true
    stats.requests = stats.requests + 1
    local v, cls, lvl = Me()
    return Whisper(name, Fields(C.PROTO, "J", "R", v, cls, lvl))
end

local function SendKey(p, name, key)
    local k = Key(name)
    rekeys[k] = (rekeys[k] or 0) + 1
    if rekeys[k] > 4 then return end
    pending[k] = { key = key, at = GetTime() }
    local v, cls, lvl = Me()
    Whisper(name, Fields(C.PROTO, "J", "A", key, v, cls, lvl))
end

local function Greet(p, name, reply)
    if not (p.st == "ok" and p.key) then return end
    local k = Key(name)
    if not reply and greeted[k] then return end
    greeted[k] = GetTime()
    stats.greeted = stats.greeted + 1
    local v, cls, lvl = Me()
    Whisper(name, Fields(C.PROTO, "J", reply and "g" or "G", MyProof(p), v, cls, lvl, Fp(p), Install()))
end
A.Greet = Greet

---------------------------------------------------------------------------
-- What you do: add, accept, decline, remove, hide
---------------------------------------------------------------------------

local Accept, Declined
-- Add a name: ask them, or (they asked you) accept. Returns a line to say.
function A.Add(name)
    name = Clean(name)
    if not name then return false, "that isn't a name. Type it as the game shows it, e.g. Rowena Ashby." end
    if not Root() then return false, "your allies list is from a newer Warpath; it's left as it is." end
    if ns.IsMe(name) then return false, "you can't be your own ally." end
    local p = Find(name)
    if p and p.st == "req" then Accept(p) return true, name .. " is your ally now." end
    if p and p.st == "ok" then return false, name .. " is already your ally." end
    if p and p.st == "asked" then return false, name .. " was asked already; no answer yet." end
    if Count() >= A.MAX then return false, "you have " .. A.MAX .. " allies, the most there can be." end
    p = { st = "asked", main = Key(name), at = time(), chars = {}, inst = {} }
    Note(p, name)
    Declined(Key(name), false)
    table.insert(List(), p)
    SendRequest(name)
    Changed()
    return true, name .. " has been asked. Both of you need the newest Warpath; they'll see your request and can accept it."
end

local function NameOf(p)
    local c = p.chars[p.main]
    if c then return c.n end
    for _, x in pairs(p.chars) do return x.n end
end
A.NameOf = NameOf

function Accept(p)
    if p.st ~= "req" then return end
    p.st, p.key, p.at = "ok", NewKey(), time()
    local name = NameOf(p)
    if name then
        SendKey(p, name, p.key)
        greeted[Key(name)] = nil
        Greet(p, name)
    end
    Changed()
end
A.Accept = Accept

-- Whom you declined, kept: their Warpath asks again at each login, and you
-- aren't told again. Adding them yourself clears it.
local DECLINED_MAX = 100
function Declined(k, v)
    local r = Root()
    if not r then return nil end
    if type(r.declined) ~= "table" then r.declined = {} end
    local d = r.declined
    if v == nil then return d[k] ~= nil end
    d[k] = v or nil
    local n, oldK, oldT = 0, nil, nil
    for x, t in pairs(d) do
        n = n + 1
        if not oldT or t < oldT then oldK, oldT = x, t end
    end
    if n > DECLINED_MAX then d[oldK] = nil end
end

function A.Decline(p)
    if p.st ~= "req" then return end
    for k in pairs(p.chars) do Declined(k, time()) end
    Remove(p)
    Changed()
end

function A.Remove(p)
    Remove(p)
    for k in pairs(p.chars) do greeted[k], pending[k] = nil, nil end
    if ns.AlliesSync then ns.AlliesSync.Forget(p) end
    Changed()
end

function A.Hide(p, on)
    p.hide = on and true or nil
    Changed()
end

function A.WhisperTo(name)
    if type(name) ~= "string" then return end
    if ChatFrame_SendTell then pcall(ChatFrame_SendTell, name)
    elseif ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, "/w " .. name .. " ") end
end

-- An install that can't be ally p's: yours, or another ally's already.
-- Otherwise an ally could send events as you or as someone else.
function A.Taken(inst, p)
    if inst == Install() then return true end
    for _, q in ipairs(List()) do
        if q ~= p and type(q.inst) == "table" and q.inst[inst] then return true end
    end
    return false
end

-- For the pages and other files ------------------------------------------

-- Every entry, as saved (read only).
function A.List() return List() end
-- Is this a character of an accepted ally? (BattleStats.Mates on another
-- branch asks.)
function A.Known(name)
    local p = Find(name)
    return p ~= nil and p.st == "ok"
end
-- The entry of an accepted ally holding that name key, or nil.
function A.Player(norm)
    for _, p in ipairs(List()) do if p.st == "ok" and p.chars[norm] then return p end end
end
-- Hidden from your pages?
function A.Hidden(norm)
    for _, p in ipairs(List()) do if p.hide and p.chars[norm] then return true end end
    return false
end

---------------------------------------------------------------------------
-- What comes in
---------------------------------------------------------------------------

local lines = {}   -- request lines waiting for you to be out of combat and instances
local said = {}    -- name key -> its request line was said this session

local function LinkText()
    if EventRegistry and EventRegistry.RegisterCallback and LinkUtil then
        return "|cff71d5ff|Haddon:Warpath:allies|h[Open my allies]|h|r"
    end
    return C.GOLD .. "/warpath allies|r"
end

local function SayLines()
    if #lines == 0 then return end
    if S.inInstance or (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then return end
    for _, name in ipairs(lines) do
        Print(("%s asks to be your ally. %s to answer."):format(name, LinkText()))
    end
    lines = {}
end
A.SayLines = SayLines

local function OnRequest(sender, f)
    local p, k = Find(sender)
    if p then
        if p.st == "asked" or p.st == "ok" then -- both added each other (or they re-asked): accepted at once
            p.st, p.at = "ok", time()
            p.key = p.key or NewKey()
            Note(p, sender, f[5], f[6])
            SendKey(p, sender, p.key)
            Changed()
        end
        return
    end
    if not (ns.cfg and ns.cfg.allyAsk ~= false) or Declined(k) or said[k] then stats.dropped = stats.dropped + 1 return end
    if Count("req") >= A.WAITING or Count() >= A.MAX then stats.dropped = stats.dropped + 1 return end
    p = { st = "req", main = k, at = time(), chars = {}, inst = {} }
    Note(p, sender, f[5], f[6])
    table.insert(List(), p)
    said[k] = true
    lines[#lines + 1] = sender
    SayLines()
    Changed()
end

local function OnKey(sender, f)
    local p, k = Find(sender)
    local key = f[4]
    if not p or type(key) ~= "string" or not key:match("^%w+$") or #key < 12 or #key > 24 then
        stats.strangers = stats.strangers + 1
        return
    end
    -- a key counts only when you asked them or they're already your ally:
    -- one from someone whose request still waits is never an answer, or
    -- they could accept themselves
    if p.st ~= "asked" and p.st ~= "ok" then stats.dropped = stats.dropped + 1 return end
    local mine = pending[k]
    if mine and GetTime() - mine.at < 120 and mine.key < key then key = mine.key end -- both sent one: the smaller
    pending[k] = nil
    p.st, p.key, p.at = "ok", key, p.at or time()
    Note(p, sender, f[6], f[7])
    -- two characters of one player added apart: their Warpath answers both
    -- with the one pair key, so they're one ally
    for _, q in ipairs(List()) do
        if q ~= p and q.st == "ok" and q.key == key then
            for x, c in pairs(p.chars) do q.chars[x] = q.chars[x] or c end
            Remove(p)
            p = q
            break
        end
    end
    Heard(sender)
    Greet(p, sender)
    Changed()
end

local function OnGreeting(sender, f, reply)
    local proof, cls, lvl, fp, inst = f[4], f[6], f[7], f[8], f[9]
    local p = ByProof(proof, sender)
    if not p then
        local q, k = Find(sender)
        if q and (q.st == "ok" or q.st == "asked") then -- they list you, you list them: a lost key, re-paired
            q.st = "ok"
            q.key = NewKey()
            SendKey(q, sender, q.key)
            greeted[k] = nil
            Changed()
        else
            stats.strangers = stats.strangers + 1
        end
        return
    end
    local k = Key(sender)
    if not p.chars[k] then -- another of their characters, proven by the key
        if not Note(p, sender, cls, lvl) then return end
        Changed()
    else
        Note(p, sender, cls, lvl)
    end
    if type(inst) == "string" and inst:match("^%w+$") and #inst <= 16 and not A.Taken(inst, p) then
        p.inst = type(p.inst) == "table" and p.inst or {}
        if not p.inst[inst] then
            local n = 0
            for _ in pairs(p.inst) do n = n + 1 end
            if n >= 4 then p.inst = {} end
            p.inst[inst] = true
        end
    end
    Heard(sender)
    stats.got = stats.got + 1
    -- a reply, unless our own greeting crossed theirs a moment ago
    if not reply and not (greeted[k] and GetTime() - greeted[k] < 30) then Greet(p, sender, true) end
    greeted[k] = greeted[k] or GetTime()
    if ns.AlliesSync then ns.AlliesSync.OnGreeting(p, sender, type(fp) == "string" and #fp <= 40 and fp or "") end
end

-- Every J and W whispered to you (Share.lua's Receive).
function A.OnMessage(text, sender)
    if not On() or not Root() then return end
    if #text > 255 or #sender > A.NAME_MAX + 2 or not Clean(sender) or ns.IsMe(sender) then
        stats.dropped = stats.dropped + 1
        return
    end
    if text:sub(3, 3) == "W" then
        local proof = text:match("^%d|W|(%w+)|")
        local p = ByProof(proof, sender)
        if not p then stats.dropped = stats.dropped + 1 return end
        if not p.chars[Key(sender)] then
            -- Proven by pair key: allow live ally mugs from un-greeted alts / inside instances
            if text:match("^%d|W|%w+|M|") then
                Note(p, sender)
            else
                stats.dropped = stats.dropped + 1
                return
            end
        end
        Heard(sender)
        if ns.AlliesSync then ns.AlliesSync.OnMessage(text, sender, p) end
        return
    end
    local f = { strsplit("|", text) }
    if #f > 12 then stats.dropped = stats.dropped + 1 return end
    for _, v in ipairs(f) do if #v > 40 then stats.dropped = stats.dropped + 1 return end end
    local op = f[3]
    if op == "R" then
        if ns.Mugs and ns.Mugs.Heard then pcall(ns.Mugs.Heard, sender, f[4] or "") end
        OnRequest(sender, f)
    elseif op == "A" then
        if ns.Mugs and ns.Mugs.Heard then pcall(ns.Mugs.Heard, sender, f[5] or "") end
        OnKey(sender, f)
    elseif op == "G" or op == "g" then
        if ns.Mugs and ns.Mugs.Heard then pcall(ns.Mugs.Heard, sender, f[5] or "") end
        OnGreeting(sender, f, op == "g")
    else stats.dropped = stats.dropped + 1 end
end

---------------------------------------------------------------------------
-- Login: one greeting per ally character (and one request again per
-- name still asked), once your own log is open. With the "No player
-- named" line hidden, everyone; without, only those known to be online,
-- and one more at most.
---------------------------------------------------------------------------

local spare = 1
local function Reach(name)
    if filterOn or Online(name) then return true end
    if spare > 0 then spare = spare - 1 return true end
    return false
end

function A.GreetAll()
    if not On() or S.inInstance or not Root() then return end
    for _, p in ipairs(List()) do
        if p.st == "ok" and p.key then
            for k, c in pairs(p.chars) do
                if not greeted[k] and type(c.n) == "string" and Reach(c.n) then Greet(p, c.n) end
            end
        elseif p.st == "asked" and time() - (p.at or 0) < A.ASK_FOR then
            local name = NameOf(p)
            if name and not asked[Key(name)] and Reach(name) then SendRequest(name) end
        end
    end
end

local started
function A.Start()
    if started then return end
    started = true
    SetUpFilter()
    if EventRegistry and EventRegistry.RegisterCallback and LinkUtil then
        pcall(EventRegistry.RegisterCallback, EventRegistry, "SetItemRef", function(_, link)
            if type(link) == "string" and link == "addon:Warpath:allies" then A.Open() end
        end, A)
    end
    local waited = 0
    C_Timer.NewTicker(2, function()
        SayLines()
        if waited >= 0 and ns.Log and ns.Log.state.decided then
            waited = waited + 2
            if waited >= A.GREET_AFTER then waited = -1 pcall(A.GreetAll) end
        end
    end)
end

-- Leaving an instance: greetings that waited (each still once a session).
function A.OnLeaveInstance() if started then pcall(A.GreetAll) end end

---------------------------------------------------------------------------
-- Commands and the page's shortcuts
---------------------------------------------------------------------------

-- Your same-faction player target's full name, or nil.
function A.TargetName()
    if not (UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")) then return nil end
    if UnitIsUnit and UnitIsUnit("target", "player") then return nil end
    if UnitFactionGroup("target") ~= Faction() then return nil end
    local ok, a, b = pcall(UnitFullName or function() end, "target")
    if not ok or type(a) ~= "string" then ok, a, b = true, UnitName("target"), nil end
    if type(a) ~= "string" or Secret(a) then return nil end
    if type(b) == "string" and b ~= "" and not Secret(b) then a = a .. " " .. b end
    return Clean(a)
end

function A.Open()
    if ns.Chron and ns.Chron.OpenAllies then ns.Chron.OpenAllies() end
end

local function Popups()
    if not StaticPopupDialogs or StaticPopupDialogs.WARPATH_ALLY_NAME then return end
    local function EditBoxOf(self) return self.editBox or self.EditBox end
    local function Ask(text) local ok, msg = A.Add(text) Print(msg) end
    StaticPopupDialogs.WARPATH_ALLY_NAME = {
        text = "Who should be your ally?\nThey'll be asked, and must accept.",
        button1 = "Ask them", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = A.NAME_MAX,
        OnShow = function(self)
            local e = EditBoxOf(self)
            if e then e:SetText(A.TargetName() or "") e:HighlightText() end
        end,
        OnAccept = function(self) Ask(EditBoxOf(self):GetText()) end,
        EditBoxOnEnterPressed = function(self) Ask(self:GetText()) self:GetParent():Hide() end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.WARPATH_ALLY_REMOVE = {
        text = "Remove %s as your ally?\nNothing more is sent either way.",
        button1 = "Remove", button2 = CANCEL or "Cancel",
        OnAccept = function(_, p) if p then A.Remove(p) end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end
function A.AskName() Popups() if StaticPopup_Show then StaticPopup_Show("WARPATH_ALLY_NAME") end end
function A.AskRemove(p)
    Popups()
    if not StaticPopup_Show then return end
    local d = StaticPopup_Show("WARPATH_ALLY_REMOVE", NameOf(p) or "?")
    if type(d) == "table" then d.data = p end
end

function A.Status()
    local online, n, waiting = 0, 0, 0
    for _, p in ipairs(List()) do
        if p.st == "ok" then
            n = n + 1
            for _, c in pairs(p.chars) do if Online(c.n) then online = online + 1 break end end
        elseif p.st == "req" then waiting = waiting + 1 end
    end
    local sy = ns.AlliesSync and ns.AlliesSync.stats or {}
    Print(("allies: %d (%d online), %d asked, %d asking you. Sharing with allies %s."):format(
        n, online, Count("asked"), waiting, On() and "on" or "off"))
    Print(("whispers: %d sent, %d received, %d dropped (strangers and refused), last refusal: %s."):format(
        stats.sent, stats.got + (sy.got or 0), stats.dropped + stats.strangers + (sy.dropped or 0), stats.code or "none"))
    Print(("the offline line is %s. Last catch-up: %s."):format(
        filterOn and "hidden for Warpath's own whispers" or "not hidden (no chat filter here): only allies known to be online are greeted",
        sy.last and date("%H:%M", sy.last) or "none yet"))
end

function A.Command(arg)
    arg = arg or ""
    local verb, rest = arg:match("^(%S*)%s*(.-)%s*$")
    local lv = verb:lower()
    if lv == "remove" or lv == "accept" or lv == "decline" then
        local p = Find(rest)
        if not p then Print("no ally or request by that name.") return end
        if lv == "remove" then A.Remove(p) Print((NameOf(p) or rest) .. " is no longer your ally.")
        elseif lv == "accept" then
            if p.st ~= "req" then Print("they haven't asked.") return end
            Accept(p) Print((NameOf(p) or rest) .. " is your ally now.")
        else A.Decline(p) end
        return
    end
    local name = arg ~= "" and arg or A.TargetName()
    if not name then
        Print("usage: /warpath ally <name>, or target a player of your faction. /warpath allies opens the list.")
        return
    end
    local _, msg = A.Add(name)
    Print(msg)
end

function A.AlliesCommand(arg)
    if (arg or ""):lower() == "status" then A.Status() return end
    A.Open()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then A.Start() else SayLines() if ns.AllyAskRefresh then ns.AllyAskRefresh() end end
end)

-- For tests.
function A.Reset()
    heard, gone, whispered, typed, asked, greeted, pending, rekeys = {}, {}, {}, {}, {}, {}, {}, {}
    lines, said, spare = {}, {}, 1
    for k, v in pairs(stats) do stats[k] = type(v) == "number" and 0 or nil end
end
function A.State() return { filterOn = filterOn, hookOn = hookOn, greeted = greeted, asked = asked, lines = lines } end

ns.Allies = A
