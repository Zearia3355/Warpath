-- Warpath: HudBattle (3.9.0 design mock, Joe 2026-12-16: "a Warpath HUD
-- Arathi Basin mode")
-- The war table's battleground mode, in the war table's own look (Hud.lua):
-- the client's tooltip backdrop, dark and mostly see-through, a thin gold
-- edge, the game's fonts. An overlay to glance at mid-fight, never a book
-- page (Joe, 2026-12-16: "this is supposed to be an overlay"). It reads only what the probes
-- proved readable mid-match (docs/design/battlegrounds-probe.md): the score
-- widget, the battleground's messages (through Battle's live record), your
-- subzone, honour lines and the scoreboard's names. Never a position, and
-- never a figure the client hides until the end.
--
-- Built like the war table's grudge offer: blocks of the same backdrop,
-- joined edge to edge (Joe, 2026-12-16: "that modular block building
-- concept"). Only what helps play the match (Joe): records and tallies are
-- the Chronicle's.
--   main     who wins at this pace and when; now and on pace for; bases to
--            hold; then a row a base: its map icon, its name and a bar: the
--            holder's colour when held, or while it's being taken a bar
--            that runs down the 60 s in the taker's colour (click a row:
--            post its timer to your team; right-click: call that base)
--   calls    Share timers (one click posts to instance chat) and Stats
--   stats    the match so far, then you: open when you want it
--   grudge   only when a grudge is in this match (as the grudge offer)
--   healer   only while you're dead: the spirit healer's next wave, a bar
--   opacity  on mouse-over, a strip on top: the panel's opacity, a slider;
--            the mouse wheel over the panel does the same
-- The grip at the main block's corner (on hover) sets the width (180 to
-- 320); the blocks follow it. Collapsed (the - on hover), it's one strip:
-- the five bases in their holders' colours, and when it ends, in the winner's. Sizes: "compact" (no pace line, no calls), "standard".
local ADDON, ns = ...
local BG = ns.ChronBattle
local Battle = ns.Battle

local H = {}
ns.HudBattle = H

H.W = 226                              -- UI units: the war table's 210, plus room for 8 px round each button label
H.MAX = 2000
-- Resources a second for 0..5 bases held (Arathi's classic table: 10 every
-- 12, 9, 6, 3 s, 30 every 1 s). Joe's probed matches ran at these rates for
-- 1 to 4 bases; no one held all five.
H.RATE = { [0] = 0, 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 }
-- the bases, north to south as players read the basin
H.ORDER = { "ST", "GM", "BS", "LM", "FA" }
H.SECTIONS = { "score", "detail", "bases", "alerts", "calls" }
H.ALPHA = 0.85                          -- the war table's face; the opacity strip moves it
H.STRIP_DELAY = 0.8                     -- seconds on the HUD before the opacity strip shows
H.MINW, H.MAXW = 180, 320               -- the resize grip's range (units); rows and bars stretch
H.SIZES = {
    compact = { score = true, bases = true, alerts = true },
    standard = { score = true, detail = true, bases = true, alerts = true, calls = true },
}

-- The war table's colours (Hud.lua)
local GREEN, RED, GOLD, ORANGE, GREY = "|cff40ff40", "|cffff4030", "|cffffd100", "|cffff9f29", "|cffa0a0a0"
local ROW = 15                         -- the war table's row step

local function Clock(s)
    s = math.max(0, math.floor(s + 0.5))
    return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end
H.Clock = Clock

local function Words(n)
    return ({ "one", "two", "three", "four", "five" })[n] or tostring(n)
end

---------------------------------------------------------------------------
-- The figures
---------------------------------------------------------------------------

H.PAD_MIN = 10   -- S7 asks 8; 2 more for the client font
-- Seconds since the gates opened (since you joined, when that was later);
-- 0 while they're shut. The client's own run time starts two minutes
-- earlier, with the countdown, and was read every 5 s.
function H.Elapsed(L, now)
    local from = L and (L.gates or (L.late and L.at))
    return from and math.max(0, now - from) or 0
end

-- The live match, or nil.
function H.Live()
    local b = Battle.Store and Battle.Store()
    local L = b and b.live
    if L and L.bg == "AB" then return L end
end

-- Bases each side holds now (contested ones count for no one).
function H.Held(L)
    local n = { Horde = 0, Alliance = 0 }
    for _, b in pairs(L and L.base or {}) do
        if b.owner and not b.cont and n[b.owner] then n[b.owner] = n[b.owner] + 1 end
    end
    return n
end

-- The forecast: who reaches 2000 first at the rates the bases held give,
-- when, and the loser's score then. nil before anyone holds a base.
function H.Forecast(mine, theirs, myRate, theirRate)
    local tm = myRate > 0 and (H.MAX - mine) / myRate or math.huge
    local tt = theirRate > 0 and (H.MAX - theirs) / theirRate or math.huge
    if tm == math.huge and tt == math.huge then return nil end
    if tm <= tt then
        return { us = true, secs = tm, loser = math.min(H.MAX, math.floor((theirs + theirRate * tm) / 10) * 10) }
    end
    return { us = false, secs = tt, loser = math.min(H.MAX, math.floor((mine + myRate * tt) / 10) * 10) }
end

-- The point of no return: from when a side wins even if it's cut down to a
-- single base and the other side holds the other four. A base takes Battle.TURN
-- (60 s) to change hands, so the scores keep running at today's rates for that
-- minute before the swing can start. Returns seconds from now (0 = already
-- past) and whose it is; nil if nobody gets there before the match ends.
function H.Locked(a, b, ra, rb)
    local f = H.Forecast(a + ra * Battle.TURN, b + rb * Battle.TURN, H.RATE[1], H.RATE[4])
    return f and f.us
end
function H.NoReturn(mine, theirs, myRate, theirRate)
    if H.Locked(mine, theirs, myRate, theirRate) then return 0, true end
    if H.Locked(theirs, mine, theirRate, myRate) then return 0, false end
    local f = H.Forecast(mine, theirs, myRate, theirRate)
    if not f then return nil end
    for t = 1, math.floor(f.secs) do
        local m, th = mine + myRate * t, theirs + theirRate * t
        if H.Locked(m, th, myRate, theirRate) then return t, true end
        if H.Locked(th, m, theirRate, myRate) then return t, false end
    end
end

-- The fewest bases that win from here, if the other side holds the rest.
function H.Need(mine, theirs)
    for n = 1, 5 do
        local f = H.Forecast(mine, theirs, H.RATE[n], H.RATE[5 - n])
        if f and f.us then return n end
    end
end

-- Honour this match, from the honour lines (readable inside, probe3).
H.honour = 0
function H.Honour(text)
    if type(text) ~= "string" or (ns.Secret and ns.Secret(text)) then return end
    H.Attach()
    local n = text:match("awarded (%d+) [Hh]onou?r")
    if n then
        H.honour = H.honour + tonumber(n)
        if H.stat then H.stat.honour = H.honour end
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_NEUTRAL" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, e, text)
    H.Track(text, e == "CHAT_MSG_BG_SYSTEM_HORDE" and "Horde" or e == "CHAT_MSG_BG_SYSTEM_ALLIANCE" and "Alliance" or nil)
end)

-- Match stats for the optional stats block. Captures come from the BG
-- messages ("The Horde has taken the ..."), lead changes from the score
-- widget; both are readable mid-match.
H.stat = { caps = {}, capTotal = 0, owner = {}, lead = 0, leads = 0, gap = 0, gapSide = nil }
-- Kept on the live match record (L.hudStat), so a /reload mid-match keeps
-- the lead chart, the captures and the honour (3.9.1).
function H.NewMatch(L)
    local S = L and type(L.hudStat) == "table" and L.hudStat
    if not S then
        S = { caps = {}, capTotal = 0, owner = {}, lead = 0, leads = 0, gap = 0, gapSide = nil, honour = 0 }
        if L then L.hudStat = S end
    end
    H.stat = S
    H.honour = S.honour or 0
    H.hiddenFor = nil
end
-- The figures belong to the match being played, whatever comes first after
-- a loading screen: a message, an honour line or the HUD's own clock.
function H.Attach()
    local L = H.Live()
    if L and L.at ~= H.match then
        H.match = L.at
        H.NewMatch(L)
    end
end
-- Assaults and defends, counted live from the battleground's own messages
-- ("X claims the farm!", "X has assaulted the ...", "X has defended the ..."),
-- which read mid-match, unlike the scoreboard's columns (3.9.1, Joe: "we
-- can't track assaults/defends in real time with chat messages?"). side: the
-- side the message names. Counts start when you joined.
function H.Count(text, side)
    local who, verb = text:match("^(.-) claims the "), "a"
    if not who then who = text:match("^(.-) has assaulted the ") end
    if not who then who, verb = text:match("^(.-) has defended the "), "d" end
    if not (who and who ~= "" and (side == "Horde" or side == "Alliance")) then return end
    local S = H.stat
    S.as = S.as or { Horde = 0, Alliance = 0 }
    S.ds = S.ds or { Horde = 0, Alliance = 0 }
    S.by = S.by or {}
    S.mine = S.mine or { a = 0, d = 0 }
    local mine = ns.IsMe and ns.IsMe(who)
    if verb == "a" then
        S.as[side] = S.as[side] + 1
        local e = S.by[who] or { a = 0, side = side }
        e.a = e.a + 1
        S.by[who] = e
        if mine then S.mine.a = S.mine.a + 1 end
    else
        S.ds[side] = S.ds[side] + 1
        if mine then S.mine.d = S.mine.d + 1 end
    end
end
function H.Track(text, side)
    if type(text) ~= "string" or (ns.Secret and ns.Secret(text)) then return end
    H.Attach()
    H.Count(text, side)
    local took = text:match("^The (%a+) has taken the ")
    if not took then return end
    local low = text:lower()
    for _, p in ipairs(Battle.PLACES.AB) do
        if low:find(p.word, 1, true) then
            local S = H.stat
            if S.owner[p.key] ~= took then
                S.owner[p.key] = took
                S.caps[p.key] = (S.caps[p.key] or 0) + 1
                S.capTotal = S.capTotal + 1
            end
            return
        end
    end
end
-- t: seconds since the match began (the gates), so the chart can be drawn
-- on the match's own clock (3.9.1, Joe: "from the origin of match to the
-- latest moment")
function H.Score(mine, theirs, mySide, t)
    local S, d = H.stat, (mine or 0) - (theirs or 0)
    S.hist = S.hist or {}
    if S.last == (mine or 0) * 10000 + (theirs or 0) then return end
    S.last = (mine or 0) * 10000 + (theirs or 0)
    -- kept as Horde minus Alliance, so the chart reads the same for both sides
    S.hist[#S.hist + 1] = { t = math.max(0, t or 0), d = (mySide or "Horde") == "Horde" and d or -d }
    local sign = d > 0 and 1 or (d < 0 and -1 or 0)
    if sign ~= 0 then
        if S.lead ~= 0 and sign ~= S.lead then S.leads = S.leads + 1 end
        S.lead = sign
    end
    if math.abs(d) > S.gap then
        S.gap = math.abs(d)
        S.gapSide = d > 0 and (mySide or "Horde") or ((mySide or "Horde") == "Horde" and "Alliance" or "Horde")
    end
end

-- A value the client lets us read: not hidden ("secret"). Mid-match this
-- client hides the scoreboard's figures, the Bases Assaulted and Defended
-- columns included (Joe's 3.9.0 match, 2026-12-18: arithmetic on one threw
-- and froze every block drawn after Stats).
local function Open(v) return v ~= nil and not (ns.Secret and ns.Secret(v)) end
local function OpenNum(v) if Open(v) then return tonumber(v) end end
local function OpenStr(v) if Open(v) and type(v) == "string" then return v end end
H.Open = Open

-- Scoreboard columns per side (assaulted, defended), and the top assaulter.
-- out.hidden: some figure was hidden, so the totals aren't the match's.
function H.Board(L)
    local out = { [0] = { a = 0, d = 0 }, [1] = { a = 0, d = 0 } }
    if not (C_PvP and C_PvP.GetScoreInfo) then return out end
    for i = 1, 80 do
        local ok, r = pcall(C_PvP.GetScoreInfo, i)
        if not ok or type(r) ~= "table" or not Open(r) then break end
        local a, d = 0, 0
        if type(r.stats) == "table" and Open(r.stats) then
            for _, c in ipairs(r.stats) do
                if type(c) == "table" and Open(c) then
                    local id = OpenNum(c.pvpStatID)
                    if id == Battle.ASSAULTED or id == Battle.DEFENDED then
                        local v = OpenNum(c.pvpStatValue)
                        if v == nil then out.hidden = true v = 0 end
                        if id == Battle.ASSAULTED then a = v else d = v end
                    end
                end
            end
        end
        local fac = OpenNum(r.faction)
        local side = out[fac] or out[0]
        side.a, side.d = side.a + a, side.d + d
        local name = OpenStr(r.name)
        if name and a > 0 and (not out.top or a > out.top.a) then
            out.top = { name = name, a = a, fac = fac }
        end
        if name and name:find(ns.myName or "Lethality", 1, true) == 1 then out.me = { a = a, d = d } end
    end
    return out
end

-- People in this match worth knowing: grudges on either team (enemies first),
-- then guildmates and allies on yours, from the scoreboard's names (readable
-- mid-match).
function H.Field(L)
    local out = { grudges = {}, mates = {} }
    if not (C_PvP and C_PvP.GetScoreInfo) then return out end
    local mySide = L and L.side == "Alliance" and 1 or 0
    for i = 1, 80 do
        local ok, r = pcall(C_PvP.GetScoreInfo, i)
        if not ok or type(r) ~= "table" then break end
        local name, fac, class = OpenStr(r.name), OpenNum(r.faction), OpenStr(r.classToken)
        if name then
            local g = ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(name)
            if g then
                out.grudges[#out.grudges + 1] = { name = name, class = class, mine = fac == mySide, fac = fac }
            elseif fac == mySide and name ~= (ns.myFull or "") then
                local R = ns.Roster
                if R and R.Known and R.Known(name) then out.mates[#out.mates + 1] = { name = name, class = class } end
            end
        end
    end
    table.sort(out.grudges, function(a, b)
        if a.mine ~= b.mine then return not a.mine end
        return a.name < b.name
    end)
    return out
end

H.GRUDGE_ROWS = 3

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

-- A call to your team goes out as a chat command typed by the game's own
-- button (H.Calls): battleground chat, else your group; nil when alone.
function H.Prefix()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return _G.SLASH_INSTANCE_CHAT1 or "/i"
    elseif IsInRaid and IsInRaid() then return _G.SLASH_RAID1 or "/raid"
    elseif IsInGroup and IsInGroup() then return _G.SLASH_PARTY1 or "/p" end
end
function H.CallText(key, i)
    local p = Battle.PlaceBy("AB", "key", key)
    return p and (i == 1 and ("Inc " .. p.name .. "!") or ("Help at " .. p.name .. "!"))
end

-- Every base's state as one line: "Lumber Mill Horde 0:37 · Farm Horde · ..."
-- What Share posts: what your team can't read off the map, the forecast,
-- the bases you need, and each base being taken with its countdown (3.9.1,
-- Joe: posting who holds each base was "kinda useless"). nil before the
-- match has a score.
function H.TimerLine(L, now)
    if not L then return nil end
    local mySide = L.side or ns.faction or "Horde"
    local them = mySide == "Horde" and "Alliance" or "Horde"
    local sc = L.score or {}
    local mine, theirs = sc[1] or 0, sc[2] or 0
    local held = H.Held(L)
    local out = {}
    local f = H.Forecast(mine, theirs, H.RATE[held[mySide]] or 0, H.RATE[held[them]] or 0)
    if f then
        out[#out + 1] = ("%s wins in %s (%d-%d)"):format(f.us and mySide or them, Clock(f.secs), mine, theirs)
    end
    local need = H.Need(mine, theirs)
    if need then
        out[#out + 1] = held[mySide] >= need and ("holding %d is enough"):format(held[mySide])
            or ("we need %d bases, we hold %d"):format(need, held[mySide])
    end
    for _, key in ipairs(H.ORDER) do
        local st = L.base and L.base[key]
        if st and st.cont and st.contAt then
            local p = Battle.PlaceBy("AB", "key", key)
            out[#out + 1] = ("%s takes %s in %s"):format(st.cont, p.name, Clock(math.max(0, Battle.TURN - (now - st.contAt))))
        end
    end
    return #out > 0 and table.concat(out, " · ") or nil
end

local F   -- the container: the blocks hang in it, edge to edge
H.HOME = { "TOPLEFT", UIParent, "TOPLEFT", 20, -330 }

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

-- A block: the war table's own backdrop and face.
local function Block(kind)
    local b = CreateFrame(kind or "Frame", nil, F, "BackdropTemplate")
    b:SetBackdrop(BACKDROP)
    b:SetBackdropColor(0.05, 0.03, 0.02, H.ALPHA)
    b:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    return b
end

-- The HUD's buttons take the small game font, so the label keeps clear of the
-- button's border (Joe: the template's own size touched it)
local function SmallFont(bt)
    bt:SetNormalFontObject("GameFontNormalSmall")
    bt:SetHighlightFontObject("GameFontHighlightSmall")
    bt:SetDisabledFontObject("GameFontDisableSmall")
end

local function Str(parent, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- One opacity for the whole HUD (3.9.1: a strip per block had to sit on a
-- neighbour to be reached, and covered its rows). Each block, once dragged,
-- keeps its own place (offset from the main block's corner). Reset puts
-- them all back.
H.alpha, H.pos = {}, {}
local HeldInFight
function H.AlphaOf() return H.alpha.all or H.alpha.main or H.ALPHA end
function H.SetAlpha(_, a)
    H.alpha = { all = math.max(0.1, math.min(1, a)) }
    if F then for _, b in pairs(F.blocks) do b:SetBackdropColor(0.05, 0.03, 0.02, H.alpha.all) end end
    H.Relayout()
    if H.Save then H.Save() end
end
function H.Reset()
    H.alpha, H.pos = {}, {}
    H.Relayout()
    if H.Save then H.Save() end
end
-- "Reset box positions & sizes" (any HUD's menu) and /warpath table reset:
-- the blocks joined again, at the default width and place. The opacity stays.
function H.ResetPlace()
    if F and F:IsShown() and InCombatLockdown and InCombatLockdown() then
        if ns.Print then ns.Print("The battleground HUD stays put during a fight. Reset it once it ends.") end
        return
    end
    H.pos = {}
    local v = ns.gdb and ns.gdb.bgHud
    if v then v.pos, v.at, v.w, v.scale = nil, nil, nil, nil end
    if not F then return end
    F:SetScale(1)
    F:SetWidth(H.W)
    F:ClearAllPoints()
    F:SetPoint(unpack(H.HOME))
    H.Relayout()
end

-- Ctrl + wheel: 70% to 200%, from the top-left corner. Every block and
-- every kept place is in the container's own units, so they scale with it.
function H.SetScale(k)
    if not F or (ns.Boxes and ns.Boxes.IsLocked()) or HeldInFight("main") then return end
    k = math.max(0.7, math.min(2, math.floor(k * 10 + 0.5) / 10))
    local l, t, was = F:GetLeft(), F:GetTop(), F:GetScale() or 1
    F:SetScale(k)
    if l and t then
        F:ClearAllPoints()
        F:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * was / k, t * was / k)
    end
    H.Relayout()
    if H.Save then H.Save() end
end

-- Collapsed to one strip. The game's call buttons can't leave the base rows
-- in a fight, so collapsing waits for its end; expanding doesn't.
function H.Collapse()
    if ns.Boxes.Collapsed("bg") and InCombatLockdown and InCombatLockdown() then
        ns.Boxes.SetCollapsed("bg", false)
        if ns.Print then ns.Print("The HUD can be collapsed once this fight ends.") end
    end
    H.Relayout()
end

-- Hidden for this match (the × and the menu). false: a fight holds it.
function H.Hide()
    if InCombatLockdown and InCombatLockdown() then
        if ns.Print then ns.Print("The HUD can be hidden once this fight ends.") end
        return false
    end
    H.hiddenFor = H.match or true
    H.Relayout()
end
-- Shift-click on the minimap button, /wpath hud: back if it's off or hidden
-- for this match, else off.
function H.Toggle()
    local cfg = ns.cfg
    if not cfg then return end
    cfg.bgHud = cfg.bgHud == false or H.hiddenFor ~= nil
    H.hiddenFor = nil
    H.Relayout()
end

-- The main and calls blocks carry the game's own call buttons, which can't
-- follow them in a fight: they stay put until it ends (3.9.1).
function HeldInFight(name)
    if (name == "main" or name == "calls") and InCombatLockdown and InCombatLockdown() then
        if ns.Print and not H.toldHeld then
            H.toldHeld = true
            ns.Print("The HUD's main and calls blocks stay put during a fight. Move them once it ends.")
        end
        return true
    end
end

-- Dropped near the stack's foot, a block docks again; near another block's
-- edge, it snaps flush to it, and lines up with it when close (3.9.1, Joe:
-- "the windows aren't really snapping to each other").
H.SNAP = 14
local function Snap(name, b)
    local l, t, r, bo = b:GetLeft(), b:GetTop(), b:GetRight(), b:GetBottom()
    local fl, ft = F:GetLeft(), F:GetTop()
    if not (l and t and r and bo and fl and ft) then return end
    local w, h, S = r - l, t - bo, H.SNAP
    -- the stack without this block, and its foot
    H.pos[name] = { l - fl, t - ft }
    H.Relayout()
    local foot = ft - (H.dockH or 0)
    local dl, dt = fl, foot
    if name == "stats" then dl, dt = fl + (F:GetWidth() or 0), ft end   -- its home: beside the main block
    if math.abs(l - dl) <= S and math.abs(t - dt) <= S then
        H.pos[name] = nil
        return
    end
    local nl, nt, dv, dh, vb, hb = l, t, S + 1, S + 1, nil, nil
    for other, o in pairs(F.blocks) do
        if other ~= name and o:IsShown() then
            local ol, ot, orr, ob = o:GetLeft(), o:GetTop(), o:GetRight(), o:GetBottom()
            if ol and ot and orr and ob then
                if l < orr + S and r > ol - S then
                    -- under it, or over it
                    local d = math.abs(t - ob)
                    if d < dv then dv, nt, vb = d, ob, o end
                    d = math.abs(bo - ot)
                    if d < dv then dv, nt, vb = d, ot + h, o end
                end
                if bo < ot + S and t > ob - S then
                    -- right of it, or left of it
                    local d = math.abs(l - orr)
                    if d < dh then dh, nl, hb = d, orr, o end
                    d = math.abs(r - ol)
                    if d < dh then dh, nl, hb = d, ol - w, o end
                end
            end
        end
    end
    -- flush above or below: line the left edges up when they're close
    if vb and not hb and math.abs(l - vb:GetLeft()) <= S then nl = vb:GetLeft() end
    -- flush beside: line the tops up when they're close
    if hb and not vb and math.abs(t - hb:GetTop()) <= S then nt = hb:GetTop() end
    H.pos[name] = { nl - fl, nt - ft }
end
H.Snap = Snap

-- Blocks that touch edge to edge are joined, and drag together (3.9.1, Joe:
-- "when blocks are linked I expect to drag all of them together"). To pull
-- one off: double-click it (its edge turns white), then drag it. Dropped
-- against another block it snaps and joins again.
local GOLD_EDGE = { 1, 0.82, 0, 0.9 }
local function Touching(a, c)
    local al, at, ar, ab = a:GetLeft(), a:GetTop(), a:GetRight(), a:GetBottom()
    local cl, ct, cr, cb = c:GetLeft(), c:GetTop(), c:GetRight(), c:GetBottom()
    if not (al and at and ar and ab and cl and ct and cr and cb) then return false end
    local e = 1.5
    local overX, overY = al < cr - e and ar > cl + e, ab < ct - e and at > cb + e
    return (overX and (math.abs(at - cb) <= e or math.abs(ab - ct) <= e))
        or (overY and (math.abs(al - cr) <= e or math.abs(ar - cl) <= e))
end
-- every shown block joined to this one, through any chain of touching edges
function H.Group(name)
    local out, todo = { [name] = true }, { name }
    while #todo > 0 do
        local a = F.blocks[table.remove(todo)]
        for other, c in pairs(F.blocks) do
            if not out[other] and c:IsShown() and Touching(a, c) then out[other] = true todo[#todo + 1] = other end
        end
    end
    return out
end
function H.Loosen(b, on)
    b.loose = on or nil
    local c = on and { 1, 1, 1, 1 } or GOLD_EDGE
    b:SetBackdropBorderColor(c[1], c[2], c[3], c[4])
    if on and C_Timer and C_Timer.After then
        local stamp = (GetTime and GetTime() or 0)
        b.looseAt = stamp
        C_Timer.After(4, function() if b.loose and b.looseAt == stamp and not b.moving then H.Loosen(b, false) end end)
    end
end

-- Where a block sits now, kept as its offset from the container's corner.
local function Keep(name, c)
    local l, t, fl, ft = c:GetLeft(), c:GetTop(), F:GetLeft(), F:GetTop()
    if l and t and fl and ft then H.pos[name] = { l - fl, t - ft } end
end

local drag   -- the drag under way: { leader, members, pinned }
local function DragStart(name, b)
    if ns.Boxes and ns.Boxes.IsLocked and ns.Boxes.IsLocked() then return end
    if b.loose and name ~= "main" then
        if HeldInFight(name) then return end
        b.moving = true
        drag = { single = b, name = name }
        b:StartMoving()
        return
    end
    local g = H.Group(name)
    for m in pairs(g) do if HeldInFight(m) then return end end
    -- the group with the main block moves the container; the rest stay put
    local leader = (g.main or not H.pos[name]) and F or b
    drag = { leader = leader, members = {}, pinned = {} }
    for other, c in pairs(F.blocks) do
        if c:IsShown() then
            local l, t = c:GetLeft(), c:GetTop()
            if g[other] then
                drag.members[other] = c
                if leader ~= F and c ~= b and l and t then
                    local bl, bt = b:GetLeft(), b:GetTop()
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", b, "TOPLEFT", l - bl, t - bt)
                end
                c.moving = true
            elseif leader == F and l and t then
                drag.pinned[other] = c
                c.moving = true
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
            end
        end
    end
    if leader == F then F.moving = true end
    leader:StartMoving()
end
local function DragStop()
    local d = drag
    drag = nil
    if not d then return end
    if d.single then
        local b = d.single
        b:StopMovingOrSizing()
        b.moving = nil
        H.Loosen(b, false)
        Snap(d.name, b)
    else
        d.leader:StopMovingOrSizing()
        F.moving = nil
        for other, c in pairs(d.members) do
            c.moving = nil
            -- docked blocks ride the container; the others keep their offset
            if d.leader ~= F or H.pos[other] then Keep(other, c) end
        end
        for other, c in pairs(d.pinned) do
            c.moving = nil
            if H.pos[other] or other == "stats" then Keep(other, c) end
        end
    end
    if H.Save then H.Save() end
    H.Relayout()
end

-- the wheel is the opacity; with Ctrl held, the size, as on every HUD
local function Wheel(_, d)
    if IsControlKeyDown and IsControlKeyDown() then return H.SetScale((F:GetScale() or 1) + d * 0.1) end
    H.SetAlpha(nil, H.AlphaOf() + d * 0.05)
end

-- What hovering the main block says: the figures its lines leave out, and
-- all of them when it's collapsed.
local function MainTip()
    GameTooltip:AddLine("Arathi Basin", 1, 0.82, 0)
    local v = H.now
    if v then
        GameTooltip:AddDoubleLine("Score", ("%d\226\128\147%d"):format(v.mine, v.theirs), 1, 1, 1, 1, 1, 1)
        if v.f then
            GameTooltip:AddDoubleLine("On pace for", ("%d\226\128\147%d"):format(v.f.us and H.MAX or v.f.loser, v.f.us and v.f.loser or H.MAX), 1, 1, 1, 1, 1, 1)
        end
        if v.need then
            GameTooltip:AddDoubleLine("Bases to win", ("%d, you hold %d"):format(v.need, v.held), 1, 1, 1, 1, 1, 1)
        end
    end
    GameTooltip:AddLine("Click a base to call Inc, right-click it for Help", 1, 1, 1)
    GameTooltip:AddLine("Right-click anywhere else: menu", 1, 1, 1)
    GameTooltip:AddLine("Drag to move · mouse wheel: opacity", 0.63, 0.63, 0.63)
    GameTooltip:AddLine("Ctrl + mouse wheel to resize", 0.63, 0.63, 0.63)
end

local function Draggable(name, b)
    F.blocks[name] = b
    b.hudName = name
    b:EnableMouse(true)
    b:RegisterForDrag("LeftButton")
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", Wheel)
    b:SetScript("OnEnter", function(self)
        H.hover = name
        H.Relayout()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if name == "main" then MainTip() GameTooltip:Show() return end
        GameTooltip:AddLine(({ calls = "Calls", grudge = "Grudges in this match", stats = "Match stats",
            healer = "Spirit healer" })[name] or "", 1, 0.82, 0)
        -- the grudge block has room for three: the hover names them all
        for _, g in ipairs(name == "grudge" and b.all or {}) do
            local c = g.fac == 1 and { 0.29, 0.62, 1 } or { 1, 0.25, 0.19 }
            GameTooltip:AddDoubleLine(g.name, g.mine and "your team" or "enemy", c[1], c[2], c[3], 0.63, 0.63, 0.63)
        end
        GameTooltip:AddLine("Drag to move the joined blocks", 0.63, 0.63, 0.63)
        GameTooltip:AddLine("Double-click, then drag, to pull this one off", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if name ~= "main" then
        b:SetMovable(true)
        -- double-click: this block comes loose for the next drag
        b:HookScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" then return end
            local t = GetTime and GetTime() or 0
            if b.lastDown and t - b.lastDown < 0.4 then H.Loosen(b, true) b.lastDown = nil else b.lastDown = t end
        end)
    end
    b:SetScript("OnDragStart", function() DragStart(name, b) end)
    b:SetScript("OnDragStop", DragStop)
end

local function Build()
    F = CreateFrame("Frame", "WarpathBattleHUD", UIParent)
    F:SetSize(H.W, 100)
    F:SetPoint(unpack(H.HOME))
    F:SetMovable(true)
    F:SetResizable(true)
    F:SetClampedToScreen(true)
    if F.SetResizeBounds then F:SetResizeBounds(H.MINW, 60, H.MAXW, 800) end

    -- the main block
    local M = Block()
    F.main = M
    F.blocks = {}
    Draggable("main", M)
    M:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            if ns.Boxes and ns.Boxes.HUDMenu then
                ns.Boxes.HUDMenu(self, {
                    ctx = "bg", label = "Battleground HUD", chronLabel = "Open Chronicle (Battlegrounds)",
                    openChronicle = function() if ns.Chronicle then ns.Chronicle.Open(false, "bg") end end,
                    onCollapse = H.Collapse,
                    onHide = H.Hide,
                })
            end
        end
    end)
    M.crest = M:CreateTexture(nil, "ARTWORK")
    M.crest:SetTexCoord(0, 0.62, 0, 0.62)
    M.crest:SetSize(26, 26)
    M.crest:SetPoint("TOPRIGHT", -8, -8)
    M.title = Str(M, "GameFontNormal")
    M.title:SetPoint("TOPLEFT", 12, -10)
    -- the mug counter belongs to the container, the frame the rest of Warpath
    -- knows this HUD by: a mug flies to the counter of the HUD that's up, and
    -- hovering it leaves the main block's wheel (its opacity) alone
    F.title = M.title
    F.SetBackdropBorderColor = function(_, ...) M:SetBackdropBorderColor(...) end
    F.DefaultBorder = function() M:SetBackdropBorderColor(1, 0.82, 0, 0.9) end
    local pip = ns.Gesture and ns.Gesture.AttachPip and ns.Gesture.AttachPip(F, M.title, 6)
    if pip then
        pip:SetFrameLevel((M:GetFrameLevel() or 1) + 10)
        pip:SetScript("OnMouseWheel", Wheel)
    end
    if ns.Boxes and ns.Boxes.AttachChrome then
        ns.Boxes.AttachChrome(M, {
            ctx = "bg", label = "Battleground HUD", crest = M.crest, fadeCompact = true,
            resize = { minW = H.MINW, maxW = H.MAXW, held = function() return HeldInFight("main") end,
                onResize = function(w) F:SetWidth(w) H.Relayout() if H.Save then H.Save() end end },
            onCollapse = H.Collapse,
            onHide = H.Hide,
        })
    end
    M.lead = Str(M, "GameFontHighlight")
    M.when = Str(M, "GameFontNormalLarge")
    M.ends = Str(M)
    M.need = Str(M)
    M.lock = Str(M)
    -- collapsed: when it ends, in the winner's colour, and the bases held
    M.strip = Str(M, "GameFontHighlightSmall", "RIGHT")
    M.strip:SetPoint("RIGHT", -12, 0)
    M.compact = M.strip          -- steps aside for the buttons on hover, as the War Table's
    M.rule = M:CreateTexture(nil, "ARTWORK")
    M.rule:SetColorTexture(1, 0.82, 0, 0.28)
    if ns.Boxes and ns.Boxes.CrispLine then ns.Boxes.CrispLine(M.rule) end
    M.bases = {}
    for _, p in ipairs(Battle.PLACES.AB) do
        local b = { p = p }
        b.mark = M:CreateTexture(nil, "OVERLAY")
        b.mark:SetTexture("Interface\\Minimap\\POIIcons")
        b.mark:SetSize(14, 14)
        b.name = Str(M)
        -- the bar: a pale 1 px rim round a dark trough, so its end reads
        -- against any face opacity
        b.rim = M:CreateTexture(nil, "ARTWORK", nil, 0)
        b.rim:SetColorTexture(0.85, 0.8, 0.7, 0.55)
        b.track = M:CreateTexture(nil, "ARTWORK", nil, 1)
        b.track:SetColorTexture(0, 0, 0, 0.85)
        b.fill = M:CreateTexture(nil, "ARTWORK", nil, 2)
        b.state = Str(M)
        b.timer = Str(M, "GameFontHighlightSmall", "RIGHT")
        M.bases[p.key] = b
    end

    -- calls
    local C = Block()
    F.callBlock = C
    Draggable("calls", C)
    C.calls = {}
    for i, label in ipairs({ "Share timers", "Stats" }) do
        local bt = CreateFrame("Button", nil, C, "UIPanelButtonTemplate")
        SmallFont(bt)
        bt:SetText(label)
        bt:SetScript("OnEnter", function(self)
            local tip = ({ "Post the forecast, the bases you need and every capture countdown to your team. To call a base, click its row.",
                "Show or hide this match's stats and yours" })[i]
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        bt:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- out of combat the game's own button over this one posts the timers;
        -- a click that reaches this one says why it can't
        if i == 1 then bt:SetScript("OnClick", function()
            local line = H.TimerLine(H.Live(), GetServerTime and GetServerTime() or time())
            if not line then
                if ns.Print then ns.Print("No base timers to share yet.") end
            elseif InCombatLockdown and InCombatLockdown() then
                if ns.Print then ns.Print("Share timers works out of combat: the game blocks it during a fight. Inc and Help work any time.") end
            elseif not H.Prefix() then
                if ns.Print then ns.Print(line) end
            end
        end) end
        if i == 2 then bt:SetScript("OnClick", function() H.statsOpen = not H.statsOpen H.Relayout() if H.Save then H.Save() end end) end
        C.calls[i] = bt
    end
    C.at = Str(C)
    -- the Stats button's chosen look while the block is open: gilt ring
    -- Stats is a toggle, drawn as the style guide's choice buttons
    -- (6c): on = the plain red button with its gold label; off = the game's
    -- own disabled art with a grey label, still clickable; hover puts the red back
    -- hover restyles the one button and nothing else: a whole relayout under
    -- the mouse re-anchored the button being clicked (3.9.1)
    do
        local bt = C.calls[2]
        bt:HookScript("OnEnter", function() bt.hovered = true H.StyleToggles() end)
        bt:HookScript("OnLeave", function() bt.hovered = nil H.StyleToggles() end)
    end

    -- a grudge in this match, as the war table's grudge offer
    local G = Block("Button")
    F.grudge = G
    Draggable("grudge", G)
    G.skull = G:CreateTexture(nil, "ARTWORK")
    G.skull:SetTexture(ns.C and ns.C.TEX_SKULL or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
    G.skull:SetSize(22, 22)
    G.skull:SetPoint("TOPLEFT", 10, -9)
    G.title = Str(G, "GameFontNormal")
    G.title:SetPoint("TOPLEFT", 38, -9)
    G.rows = {}
    for i = 1, H.GRUDGE_ROWS do
        local r = { name = Str(G), side = Str(G, "GameFontHighlightSmall", "RIGHT") }
        r.name:SetPoint("TOPLEFT", 38, -12 - 15 * i)
        r.side:SetPoint("TOPRIGHT", -12, -12 - 15 * i)
        G.rows[i] = r
    end
    G.more = Str(G)
    G.more:SetTextColor(0.63, 0.63, 0.63)

    -- this match's stats, opened from the Stats button, closable
    local T = Block()
    F.stats = T
    T.title = Str(T, "GameFontNormal")
    T.title:SetPoint("TOPLEFT", 12, -10)
    Draggable("stats", T)
    T.clock = Str(T, "GameFontHighlight", "RIGHT")
    -- the lead over time: a column per moment, up for Horde, down for Alliance
    T.axis = T:CreateTexture(nil, "ARTWORK", nil, 3)
    T.axis:SetColorTexture(0.85, 0.8, 0.7, 0.8)
    T.well = T:CreateTexture(nil, "ARTWORK", nil, 0)
    T.well:SetColorTexture(0, 0, 0, 0.45)
    T.cols = {}
    T.hLab, T.aLab = Str(T), Str(T)
    T.caption = Str(T)
    -- assaults and defends: one split bar each, Horde from the left
    T.splits = {}
    for i = 1, 2 do
        local sp = { k = Str(T), rim = T:CreateTexture(nil, "ARTWORK", nil, 0),
            h = T:CreateTexture(nil, "ARTWORK", nil, 2), a = T:CreateTexture(nil, "ARTWORK", nil, 2),
            hn = Str(T), an = Str(T, "GameFontHighlightSmall", "RIGHT") }
        sp.rim:SetColorTexture(0.85, 0.8, 0.7, 0.55)
        sp.trough = T:CreateTexture(nil, "ARTWORK", nil, 1)
        sp.trough:SetColorTexture(0, 0, 0, 0.85)
        T.splits[i] = sp
    end
    T.rows = {}
    for i = 1, 6 do T.rows[i] = { k = Str(T), v = Str(T, "GameFontHighlightSmall", "RIGHT") } end

    -- you: your own part of it, under a rule: what you did, then each base
    -- (its own subzone) and the roads, how long and how many deaths there
    T.rule = T:CreateTexture(nil, "ARTWORK")
    T.rule:SetColorTexture(1, 0.82, 0, 0.28)
    if ns.Boxes and ns.Boxes.CrispLine then ns.Boxes.CrispLine(T.rule) end
    T.you, T.honour = Str(T, "GameFontNormal"), Str(T, "GameFontHighlightSmall", "RIGHT")
    T.did = {}
    for i = 1, 3 do T.did[i] = Str(T) end
    T.skull = T:CreateTexture(nil, "ARTWORK")
    T.skull:SetTexture(ns.C and ns.C.TEX_SKULL or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
    T.skull:SetSize(12, 12)
    T.head = Str(T)
    T.trough = T:CreateTexture(nil, "ARTWORK", nil, 0)
    T.trough:SetColorTexture(0, 0, 0, 0.45)
    T.places = {}
    for i = 1, 6 do
        T.places[i] = { bar = T:CreateTexture(nil, "ARTWORK", nil, 2), sw = T:CreateTexture(nil, "ARTWORK"), name = Str(T),
            time = Str(T, "GameFontHighlightSmall", "RIGHT"), pct = Str(T, "GameFontHighlightSmall", "RIGHT"),
            dead = Str(T, "GameFontHighlightSmall", "RIGHT") }
    end

    -- dead: the spirit healer's wave
    local S = Block()
    F.healer = S
    Draggable("healer", S)
    S.label = Str(S)
    S.rim = S:CreateTexture(nil, "ARTWORK", nil, 0)
    S.rim:SetColorTexture(0.85, 0.8, 0.7, 0.55)
    S.track = S:CreateTexture(nil, "ARTWORK", nil, 1)
    S.track:SetColorTexture(0, 0, 0, 0.85)
    S.fill = S:CreateTexture(nil, "ARTWORK", nil, 2)
    S.fill:SetColorTexture(1, 0.82, 0, 0.9)
    S.time = Str(S, "GameFontHighlightSmall", "RIGHT")

    -- opacity, on mouse-over: a strip on top
    local O = Block()
    F.opacity = O
    O.label = Str(O)
    O.label:SetText("Opacity")
    O.track = O:CreateTexture(nil, "ARTWORK", nil, 1)
    O.track:SetColorTexture(0, 0, 0, 0.6)
    O.fill = O:CreateTexture(nil, "ARTWORK", nil, 2)
    O.fill:SetColorTexture(1, 0.82, 0, 0.7)
    O.thumb = O:CreateTexture(nil, "ARTWORK", nil, 3)
    O.thumb:SetColorTexture(1, 0.9, 0.5, 1)
    O.pct = Str(O, "GameFontHighlightSmall", "RIGHT")
    O:EnableMouse(true)
    O:EnableMouseWheel(true)
    -- above every block and its buttons, so it always takes its own clicks
    if O.SetFrameLevel and F.GetFrameLevel then O:SetFrameLevel((F:GetFrameLevel() or 0) + 20) end
    O:SetScript("OnMouseWheel", function(_, d) H.SetAlpha(nil, H.AlphaOf() + d * 0.05) end)
    -- dragging along the strip sets the opacity; it stops the moment the
    -- button is up, wherever the mouse is (a missed mouse-up left it following)
    local function Stop() O.dragging = nil O:SetScript("OnUpdate", nil) end
    local function Follow()
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then return Stop() end
        if not GetCursorPosition then return end
        local x = GetCursorPosition() / (O:GetEffectiveScale() or 1) - (O:GetLeft() or 0)
        local f = (x - (O.x0 or 0)) / math.max(1, (O.x1 or 1) - (O.x0 or 0))
        H.SetAlpha(nil, 0.1 + 0.9 * math.max(0, math.min(1, f)))
    end
    O:SetScript("OnMouseDown", function() O.dragging = true Follow() if O.dragging then O:SetScript("OnUpdate", Follow) end end)
    O:SetScript("OnMouseUp", Stop)
    O:SetScript("OnHide", Stop)
    O.reset = CreateFrame("Button", nil, O, "UIPanelButtonTemplate")
    SmallFont(O.reset)
    O.reset:SetText("Reset")
    O.reset:SetScript("OnClick", function() H.Reset() end)
    O.reset:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Put every block back under the main one, at the usual opacity", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    O.reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return F
end

-- The base's icon index on POIIcons: + 0 neutral, + 1 Alliance assaulting,
-- + 2 Alliance, + 3 Horde assaulting, + 4 Horde (Battle.POI).
local function Icon(key, b)
    local i = Battle.POI.AB[key]
    if b and b.cont then return i + (b.cont == "Alliance" and 1 or 3) end
    if b and b.owner then return i + (b.owner == "Alliance" and 2 or 4) end
    return i
end

---------------------------------------------------------------------------
-- Lay out (a mock's state, or the live match's)
---------------------------------------------------------------------------

local function At(parent, fs, y, x) fs:ClearAllPoints() fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 12, -y) fs:Show() end
local function Bar(parent, track, fill, x0, x1, y, h, frac, c, a)
    track:ClearAllPoints()
    track:SetPoint("TOPLEFT", parent, "TOPLEFT", x0, -y)
    track:SetSize(x1 - x0, h)
    track:Show()
    if c and frac > 0 then
        fill:SetColorTexture(c[1], c[2], c[3], a or 1)
        fill:ClearAllPoints()
        fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
        fill:SetSize(math.max(0.01, (x1 - x0) * frac), h)
        fill:Show()
    else
        fill:Hide()
    end
end

-- Stats: lit (the red button, gold label) while open or hovered,
-- else the game's disabled art with a grey label, still clickable
function H.StyleToggles()
    local C = F and F.callBlock
    if not C then return end
    do
        local bt = C.calls[2]
        local lit = bt.hovered or H.statsOpen
        bt.lookOff = not lit
        local fs = bt:GetFontString()
        if fs then
            if lit then fs:SetTextColor(1, 209 / 255, 0) else fs:SetTextColor(128 / 255, 128 / 255, 128 / 255) end
        end
        local file = lit and "Interface\\Buttons\\UI-Panel-Button-Up" or "Interface\\Buttons\\UI-Panel-Button-Disabled"
        local Lp, Mp, Rp = rawget(bt, "Left"), rawget(bt, "Middle"), rawget(bt, "Right")
        if type(Lp) == "table" and Lp.SetTexture and type(Mp) == "table" and type(Rp) == "table" then
            Lp:SetTexture(file) Mp:SetTexture(file) Rp:SetTexture(file)
        end
    end
end

local last
function H.Relayout() if last then H.Lay(last) end end

-- s: { size, hide = {section = true}, live = L, now, subzone, field, wave,
-- hover, width }
function H.Lay(s)
    if not F then Build() end
    -- off in Options (/warpath bg off), or hidden for this match by right-clicking it
    local cfg = ns.cfg
    last = s
    if (cfg and cfg.bgHud == false) or (H.hiddenFor and H.hiddenFor == (s.match or H.hiddenFor)) then
        -- the game's call buttons can't leave during a fight, and hiding the
        -- rest would leave them behind, unseen and clickable: both wait
        if F:IsShown() and InCombatLockdown and InCombatLockdown() then
            if ns.Print and not H.toldHide then ns.Print("The battleground HUD hides once this fight ends.") end
            H.toldHide = true
        else
            H.toldHide = nil
            F:Hide()
            if H.SyncCalls then H.SyncCalls() end
            return F, 0
        end
    end
    local L = s.live or {}
    local W = s.width or F:GetWidth() or H.W
    F:SetWidth(W)
    local size = H.SIZES[s.size or "standard"]
    local on = {}
    for _, k in ipairs(H.SECTIONS) do if not (s.hide and s.hide[k]) then on[k] = size[k] end end
    local now = s.now or (GetServerTime and GetServerTime()) or time()
    local mySide = L.side or ns.faction or "Horde"
    local them = mySide == "Horde" and "Alliance" or "Horde"
    local SIDE = { Horde = { 0.85, 0.16, 0.10 }, Alliance = { 0.20, 0.42, 0.92 } }
    local M = F.main
    local slim = ns.Boxes and ns.Boxes.Collapsed("bg") or false
    if slim then on = { alerts = on.alerts } end
    local top = 0      -- where the next block starts in the container

    if s.pos then for k, v in pairs(s.pos) do H.pos[k] = v end end
    if s.alpha then for k, v in pairs(s.alpha) do H.alpha[k] = v end end
    local ext = { 0, 0 }            -- how far the blocks reach, for the caller
    local function Reach(x, y) ext[1], ext[2] = math.max(ext[1], x), math.max(ext[2], y) end

    -- the main block
    M:ClearAllPoints()
    M:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -top)
    M:SetBackdropColor(0.05, 0.03, 0.02, H.AlphaOf("main"))
    M.crest:SetTexture(mySide == "Alliance" and "Interface\\TargetingFrame\\UI-PVP-Alliance" or "Interface\\TargetingFrame\\UI-PVP-Horde")
    M.crest:SetShown(not slim)
    M.title:SetText("Arathi Basin")
    M.title:ClearAllPoints()
    if slim then M.title:SetPoint("LEFT", 12, 0) else M.title:SetPoint("TOPLEFT", 12, -10) end
    if M.UpdateChromeGlyph then M.UpdateChromeGlyph() end
    local y = 10 + ROW + 4
    local sc = L.score or { 0, 0 }
    local mine, theirs = sc[1] or 0, sc[2] or 0
    local held = H.Held(L)
    for _, k in ipairs({ "lead", "when", "ends", "need", "lock", "strip", "rule" }) do M[k]:Hide() end
    H.now = { mine = mine, theirs = theirs, held = held[mySide], need = H.Need(mine, theirs),
        f = H.Forecast(mine, theirs, H.RATE[held[mySide]], H.RATE[held[them]]) }
    if slim then
        local f = H.now.f
        local function C(side, t) return (side == "Alliance" and "|cff4a9eff" or RED) .. t .. "|r" end
        local clock = f and C(f.us and mySide or them, Clock(f.secs)) or GREY .. "--|r"
        M.strip:SetText(clock)
        local pip = ns.Gesture and ns.Gesture.pips and ns.Gesture.pips[F]
        local room = W - 12 - 12 - 5 * 13 - (M.strip:GetStringWidth() or 0) - 16
            - (pip and pip:IsShown() and 6 + (pip:GetWidth() or 28) or 0)
        for _, t in ipairs({ "Arathi", "AB", "" }) do
            if (M.title:GetStringWidth() or 0) > room then M.title:SetText(t) end
        end
        M.strip:Show()
        y = 30
    end
    if on.score then
        local f = H.Forecast(mine, theirs, H.RATE[held[mySide]], H.RATE[held[them]])
        if f then
            M.lead:SetText(("%s wins in"):format(f.us and mySide or them))
            At(M, M.lead, y + 2)
            -- the winner's own colour: Horde red, Alliance blue (Joe: red for an
            -- Alliance win read as Horde)
            M.when:SetText(((f.us and mySide or them) == "Alliance" and "|cff4a9eff" or RED) .. Clock(f.secs) .. "|r")
            M.when:ClearAllPoints()
            M.when:SetPoint("BOTTOMLEFT", M.lead, "BOTTOMRIGHT", 5, -1)
            M.when:Show()
            local fm, ft = f.us and H.MAX or f.loser, f.us and f.loser or H.MAX
            M.ends:SetText(GREY .. ("%d\226\128\147%d · on pace for %d\226\128\147%d"):format(mine, theirs, fm, ft) .. "|r")
        else
            M.lead:SetText("No base held yet")
            At(M, M.lead, y + 2)
            M.ends:SetText(GREY .. ("%d\226\128\147%d"):format(mine, theirs) .. "|r")
        end
        y = y + ROW + 6
        y = y - ROW
        -- the detail lines keep their rows even when empty, so the base rows
        -- never move under the mouse (their call buttons are the game's own,
        -- placed out of combat; 3.9.1)
        if on.detail then y = y + ROW end
        local need = on.detail and H.Need(mine, theirs)
        if need then
            local have = held[mySide]
            if have >= need then
                M.need:SetText(GREEN .. ("Holding %d: enough to win"):format(have) .. "|r")
            else
                M.need:SetText(GOLD .. ("Hold %d to win · you hold %d"):format(need, have) .. "|r")
            end
            At(M, M.need, y)
        end
        M.lock:Hide()
        local secs, ours
        if on.detail then secs, ours = H.NoReturn(mine, theirs, H.RATE[held[mySide]], H.RATE[held[them]]) end
        if on.detail then y = y + ROW end
        if secs then
            -- the point of no return, said as what it means for you: a win or a
            -- loss that can no longer be turned round, whichever comes first
            if secs == 0 then
                M.lock:SetText(ours and (GREEN .. "Win locked|r" .. GREY .. " · hold any base|r")
                    or (RED .. "Loss locked|r" .. GREY .. " · they need one base|r"))
            else
                M.lock:SetText((ours and (GREEN .. "Win locked in ") or (RED .. "Loss locked in ")) .. Clock(secs) .. "|r")
            end
            At(M, M.lock, y)
        end
        y = y + ROW
    end
    for _, b in pairs(M.bases) do
        for _, t in ipairs({ b.mark, b.name, b.state, b.timer, b.rim, b.track, b.fill }) do t:Hide() end
    end
    if slim then
        local x = W - 12 - (M.strip:GetStringWidth() or 0) - 8 - 5 * 13
        for i, key in ipairs(H.ORDER) do
            local b = M.bases[key]
            b.mark:SetTexCoord(BG.POICoords(Icon(key, L.base and L.base[key])))
            b.mark:ClearAllPoints()
            b.mark:SetPoint("LEFT", M, "LEFT", x + (i - 1) * 13, 0)
            b.mark:SetSize(12, 12)
            b.mark:Show()
        end
    end
    if on.bases then
        -- a table: icon | base | owner, or a bar while it's being taken | time
        M.rule:ClearAllPoints()
        M.rule:SetPoint("TOPLEFT", 12, -(y + 2))
        M.rule:SetSize(W - 24, 1)
        M.rule:Show()
        y = y + 9
        local cx, tx = 100, W - 12          -- owner/bar column, time column's right edge
        local bx1 = W - 48                  -- bar's end; the time sits right of it
        for _, key in ipairs(H.ORDER) do
            local b = M.bases[key]
            local st = L.base and L.base[key]
            b.mark:SetTexCoord(BG.POICoords(Icon(key, st)))
            b.mark:ClearAllPoints()
            b.mark:SetPoint("TOPLEFT", M, "TOPLEFT", 11, -y)
            b.mark:SetSize(14, 14)
            b.mark:Show()
            b.name:SetText(b.p.name)
            At(M, b.name, y + 1, 30)
            b.y = y
            if st and st.cont and st.contAt then
                local left = math.max(0, Battle.TURN - (now - st.contAt))
                b.rim:ClearAllPoints()
                b.rim:SetPoint("TOPLEFT", M, "TOPLEFT", cx - 1, -(y - 1))
                b.rim:SetSize(bx1 - cx + 2, 16)
                b.rim:Show()
                Bar(M, b.track, b.fill, cx, bx1, y, 14, left / Battle.TURN, SIDE[st.cont], 1)
                b.state:SetText(st.cont)
                At(M, b.state, y + 1, cx + 4)
                -- a narrow HUD's bar is too short for the side's name: the bar's
                -- colour says it (3.9.1, Joe: it ran over the timer)
                local sw = b.state.GetStringWidth and b.state:GetStringWidth() or 0
                if type(sw) == "number" and sw > (bx1 - cx) - 8 then b.state:Hide() end
                b.timer:SetText(Clock(left))
                b.timer:ClearAllPoints()
                b.timer:SetPoint("TOPRIGHT", M, "TOPRIGHT", -(W - tx), -(y + 1))
                b.timer:Show()
            elseif st and (st.cont or st.owner) then
                -- contested: being taken since before you came in, so when it
                -- turns isn't known; the colour is the taker's
                b.state:SetText(((st.cont or st.owner) == "Alliance" and "|cff4a9eff" or RED) .. (st.cont and "contested" or st.owner) .. "|r")
                At(M, b.state, y + 1, cx)
            else
                b.state:SetText(GREY .. "unclaimed|r")
                At(M, b.state, y + 1, cx)
            end
            y = y + 19
        end
    end
    if not slim then y = y + 11 end
    M:SetSize(W, y)
    top = top + y
    Reach(W, top)
    if on.score or slim then H.Score(mine, theirs, mySide, H.Elapsed(L, now)) end

    -- the blocks under it, edge to edge, only when they apply
    -- docked blocks stack under the main one; a dragged one stays where it was put
    local function Under(b, h)
        -- a block being dragged is left where the mouse has it (the once-a-
        -- second layout used to pull it back mid-drag); it keeps its room
        local held = b.moving
        if not held then b:ClearAllPoints() end
        b:SetSize(W, h)
        b:SetBackdropColor(0.05, 0.03, 0.02, H.AlphaOf(b.hudName))
        local p = H.pos[b.hudName]
        if p then
            if not held then b:SetPoint("TOPLEFT", F, "TOPLEFT", p[1], p[2]) end
            Reach(p[1] + W, -p[2] + h)
        else
            if not held then b:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -top) end
            top = top + h
            Reach(W, top)
        end
        b:Show()
    end
    -- Stats opens beside the main block, tops level (Joe, 3.9.1: "probably
    -- the default config I'd have"); on the left when the right is off screen.
    -- Once dragged it keeps its own place, like the others.
    local function Beside(b, h)
        if H.pos[b.hudName] then return Under(b, h) end
        local held = b.moving
        b:SetSize(W, h)
        b:SetBackdropColor(0.05, 0.03, 0.02, H.AlphaOf(b.hudName))
        local x = W
        local fr, sw, k = F:GetRight(), UIParent:GetRight(), ns.Boxes and ns.Boxes.K(F) or 1
        if type(fr) == "number" and type(sw) == "number" and (fr + W) * k > sw then x = -W end
        if not held then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", F, "TOPLEFT", x, 0)
        end
        Reach(x + W, h)
        b:Show()
    end
    if s.statsOpen ~= nil then H.statsOpen = s.statsOpen end
    local C = F.callBlock
    if on.calls then
        -- each button as wide as its label plus the same padding either side,
        -- the row filling the block
        local gap = 5
        local tw, sum = {}, 0
        for i, bt in ipairs(C.calls) do
            local fs = bt:GetFontString()
            local w = fs and fs.GetStringWidth and fs:GetStringWidth() or 0
            if not w or w <= 0 then w = #(bt:GetText() or "") * 5.2 end
            tw[i] = w
            sum = sum + w
        end
        -- too narrow for 8 px of face round every label (style guide S7), with
        -- room to spare for the client's wider glyphs: the share button says
        -- just "Share" (its tooltip says what). Decided on the long label's
        -- width, so the choice doesn't flip back and forth.
        local short = C.calls[1]:GetText() == "Share"
        if not short then C.longW = tw[1] end
        local longW = C.longW or (#"Share timers" * 5.2)
        local room = W - 24 - gap * (#C.calls - 1)
        local padLong = (room - (sum - tw[1] + longW)) / (2 * #C.calls)
        local want = padLong < H.PAD_MIN
        if want ~= short then
            C.calls[1]:SetText(want and "Share" or "Share timers")
            return H.Lay(s)
        end
        local pad = (room - sum) / (2 * #C.calls)
        -- re-anchored only when the row changes: moving a button under the
        -- mouse every tick could swallow its click
        local key = W .. "|" .. (C.calls[1]:GetText() or "")
        if C.layKey ~= key then
            C.layKey = key
            for i, bt in ipairs(C.calls) do
                bt:SetSize(math.floor(tw[i] + 2 * pad + 0.5), 22)
                bt:ClearAllPoints()
                if i == 1 then bt:SetPoint("TOPLEFT", C, "TOPLEFT", 12, -10)
                else bt:SetPoint("LEFT", C.calls[i - 1], "RIGHT", gap, 0) end
            end
        end
        for _, bt in ipairs(C.calls) do bt:Show() end
        H.StyleToggles()
        local here = s.subzone and Battle.PlaceBy("AB", "name", s.subzone)
        C.here = here and here.name or nil
        C.at:Hide()
        Under(C, 42)
    else
        C:Hide()
    end
    -- each block below lays out on its own: one that fails (the client
    -- hiding a figure mid-match) is hidden and noted, and can't freeze the rest
    local function Section(name, fn)
        local ok, err = pcall(fn)
        if not ok then
            local b = F.blocks[name]
            if b then b:Hide() end
            H.Fault(name, err)
        end
    end
    Section("grudge", function()
        local G = F.grudge
        local fd = on.alerts and (s.field or H.Field(L)) or { grudges = {} }
        if #fd.grudges > 0 then
            -- one row per grudge: the name in its faction's colour, and which team
            -- they're on, so a grudge on your own side reads as clearly as a foe
            local n = #fd.grudges
            G.all = fd.grudges
            G.title:SetText(n == 1 and "A grudge is in this match" or (n .. " grudges in this match"))
            if (G.title:GetStringWidth() or 0) > W - 50 then   -- a narrow HUD
                G.title:SetText(n == 1 and "A grudge is here" or (n .. " grudges here"))
            end
            local shown = math.min(n, H.GRUDGE_ROWS)
            if n > H.GRUDGE_ROWS then shown = H.GRUDGE_ROWS - 1 end
            for i, r in ipairs(G.rows) do
                local g = fd.grudges[i]
                if g and i <= shown then
                    local c = g.fac == 1 and "|cff4a9eff" or "|cffff4030"
                    r.name:SetText(c .. g.name .. "|r")
                    r.side:SetText(g.mine and (GREY .. "your team|r") or (GREY .. "enemy|r"))
                    r.name:Show(); r.side:Show()
                else
                    r.name:Hide(); r.side:Hide()
                end
            end
            local h = 34 + 15 * shown
            if n > shown then
                G.more:SetText("+" .. (n - shown) .. " more, hover to see all")
                G.more:ClearAllPoints()
                G.more:SetPoint("TOPLEFT", 38, -12 - 15 * (shown + 1))
                G.more:Show()
                h = h + 15
            else
                G.more:Hide()
            end
            Under(G, h)
        else
            G:Hide()
        end
    end)
    Section("stats", function()
        local T = F.stats
        if H.statsOpen and not slim then
            local St = H.stat
            local BLUE = "|cff4a9eff"
            local function Fac(f) return f == 1 and BLUE or RED end
            local function SideC(n) return n == "Alliance" and BLUE or RED end
            -- joined after the gates: the counts and the chart only cover your part
            -- of it, so the title says so (AD, 3.9.1)
            T.title:SetText(L.late and "Since you joined" or "This match")
            T.clock:SetText(Clock(s.runtime or H.Elapsed(L, now)))
            T.clock:ClearAllPoints()
            T.clock:SetPoint("TOPRIGHT", T, "TOPRIGHT", -12, -10)
            T.clock:Show()
            local ty = 32
            -- the lead chart, captioned above it
            T.caption:SetText(GREY .. "Lead|r  " .. St.leads .. " " .. (St.leads == 1 and "change" or "changes")
                .. (St.gapSide and (GREY .. " · widest |r" .. SideC(St.gapSide) .. St.gapSide .. " +" .. St.gap .. "|r") or ""))
            At(T, T.caption, ty)
            -- too long for a narrow HUD: the widest lead goes
            local cw = T.caption.GetStringWidth and T.caption:GetStringWidth() or 0
            if type(cw) == "number" and cw > W - 24 then
                T.caption:SetText(GREY .. "Lead|r  " .. St.leads .. " " .. (St.leads == 1 and "change" or "changes"))
            end
            ty = ty + ROW + 2
            local x0, x1, ch = 12, W - 12, 52
            local mid = ty + ch / 2
            T.well:ClearAllPoints()
            T.well:SetPoint("TOPLEFT", T, "TOPLEFT", x0, -ty)
            T.well:SetSize(x1 - x0, ch)
            T.well:Show()
            T.axis:ClearAllPoints()
            T.axis:SetPoint("TOPLEFT", T, "TOPLEFT", x0, -mid)
            T.axis:SetSize(x1 - x0, 1)
            T.axis:Show()
            -- on the match's own clock: the left edge is the start (the
            -- gates), the right edge is now, each column the lead at its
            -- moment; before the first reading (joined late) it stays empty
            -- (3.9.1, Joe: a chart that only scrolled wasn't useful)
            local hist = {}
            for k, e in ipairs(St.hist or {}) do
                hist[k] = type(e) == "table" and e or { t = k, d = e }   -- older readings: evenly spaced
            end
            local span = 1
            if #hist > 0 then span = math.max(1, hist[#hist].t) end
            if type(St.hist and St.hist[1]) == "table" then
                span = math.max(span, H.Elapsed(L, now))
            end
            local n = math.max(1, math.floor((x1 - x0) / 4))
            local peak = 1
            for _, e in ipairs(hist) do peak = math.max(peak, math.abs(e.d)) end
            local k = 0
            for i = 1, n do
                local c = T.cols[i]
                if not c then c = T:CreateTexture(nil, "ARTWORK", nil, 2) T.cols[i] = c end
                local tEnd = i / n * span
                while hist[k + 1] and hist[k + 1].t <= tEnd do k = k + 1 end
                local d = k > 0 and hist[k].d or 0
                local hgt = math.floor(math.abs(d) / peak * (ch / 2 - 4) + 0.5)
                if k > 0 and hgt > 0 then
                    local col = d > 0 and SIDE.Horde or SIDE.Alliance
                    c:SetColorTexture(col[1], col[2], col[3], 0.9)
                    c:ClearAllPoints()
                    c:SetSize(3, hgt)
                    if d > 0 then c:SetPoint("BOTTOMLEFT", T, "TOPLEFT", x0 + (i - 1) * 4 + 1, -mid)
                    else c:SetPoint("TOPLEFT", T, "TOPLEFT", x0 + (i - 1) * 4 + 1, -(mid + 1)) end
                    c:Show()
                else
                    c:Hide()
                end
            end
            for i = n + 1, #T.cols do T.cols[i]:Hide() end
            T.hLab:Hide() T.aLab:Hide()
            ty = ty + ch + 10
            -- assaults and defends, Horde | Alliance, counted from the
            -- battleground's messages since you joined (3.9.1)
            local As, Ds = St.as or { Horde = 0, Alliance = 0 }, St.ds or { Horde = 0, Alliance = 0 }
            do
                for i, sp in ipairs(T.splits) do
                    local label = i == 1 and "Assaults" or "Defends"
                    local hv, av = (i == 1 and As or Ds).Horde, (i == 1 and As or Ds).Alliance
                    sp.k:SetText(GREY .. label .. "|r")
                    At(T, sp.k, ty + 1)
                    local bx0, bx1 = 70, W - 12
                    sp.rim:ClearAllPoints()
                    sp.rim:SetPoint("TOPLEFT", T, "TOPLEFT", bx0 - 1, -(ty - 1))
                    sp.rim:SetSize(bx1 - bx0 + 2, 16)
                    sp.rim:Show()
                    sp.trough:ClearAllPoints()
                    sp.trough:SetPoint("TOPLEFT", T, "TOPLEFT", bx0, -ty)
                    sp.trough:SetSize(bx1 - bx0, 14)
                    sp.trough:Show()
                    local hw = (hv + av) > 0 and math.floor((bx1 - bx0) * hv / (hv + av) + 0.5) or (bx1 - bx0) / 2
                    sp.h:SetColorTexture(SIDE.Horde[1], SIDE.Horde[2], SIDE.Horde[3], 0.55)
                    sp.h:ClearAllPoints()
                    sp.h:SetPoint("TOPLEFT", T, "TOPLEFT", bx0, -ty)
                    sp.h:SetSize(math.max(0.01, hw), 14)
                    sp.h:Show()
                    sp.a:SetColorTexture(SIDE.Alliance[1], SIDE.Alliance[2], SIDE.Alliance[3], 0.55)
                    sp.a:ClearAllPoints()
                    sp.a:SetPoint("TOPLEFT", T, "TOPLEFT", bx0 + hw, -ty)
                    sp.a:SetSize(math.max(0.01, bx1 - bx0 - hw), 14)
                    sp.a:Show()
                    sp.hn:SetText(tostring(hv))
                    At(T, sp.hn, ty + 1, bx0 + 4)
                    sp.an:SetText(tostring(av))
                    sp.an:ClearAllPoints()
                    sp.an:SetPoint("TOPRIGHT", T, "TOPRIGHT", -(12 + 4), -(ty + 1))
                    sp.an:Show()
                    -- none yet: an empty track, never a split that reads as even
                    if hv + av == 0 then sp.h:Hide() sp.a:Hide() end
                    ty = ty + 19
                end
                ty = ty + 6
            end
            -- the rest, as a two-column table
            -- (a tie names no one: any one base, or player, would be a guess)
            local most, mostN = nil, 0
            for k, c in pairs(St.caps) do
                if c > mostN then most, mostN = k, c elseif c == mostN then most = nil end
            end
            -- all live: from the battleground's messages and your own record
            local top, topN, tied = nil, 0, 0
            for name, e in pairs(St.by or {}) do
                if e.a > topN then top, topN, tied = name, e.a, 1 elseif e.a == topN then tied = tied + 1 end
            end
            local mineC = St.mine or { a = 0, d = 0 }
            -- each row: key, value, and a shorter value for a narrow HUD;
            -- a row that still can't fit splits (You) or shortens its key
            local capLong = St.capTotal .. (most and (GREY .. " · most: |r" .. Battle.PlaceBy("AB", "key", most).name) or "")
            local topV = not top and (GREY .. "none yet|r")
                or tied > 1 and (tied .. (GREY .. " tied at |r") .. topN)
                or (SideC(St.by[top].side) .. top .. "|r " .. topN)
            local rows = {
                { "Captures", capLong, tostring(St.capTotal) },
                { "Top assaulter", topV, nil, "Top" },
            }
            local probe = T.rows[#T.rows]
            local function Fits(k, v)
                probe.k:SetText(GREY .. k .. "|r") probe.v:SetText(v)
                local kw = probe.k.GetStringWidth and probe.k:GetStringWidth() or 0
                local vw = probe.v.GetStringWidth and probe.v:GetStringWidth() or 0
                return type(kw) ~= "number" or type(vw) ~= "number" or kw + vw + 8 <= W - 24
            end
            local out = {}
            for _, d in ipairs(rows) do
                local k, v = d[1], d[2]
                if not Fits(k, v) then
                    if d[3] then v = d[3] end
                    if d[4] and not Fits(k, v) then k = d[4] end
                end
                out[#out + 1] = { k, v }
            end
            for i, r in ipairs(T.rows) do
                local d = out[i]
                if d then
                    r.k:SetText(GREY .. d[1] .. "|r")
                    At(T, r.k, ty)
                    r.v:SetText(d[2])
                    r.v:ClearAllPoints()
                    r.v:SetPoint("TOPRIGHT", T, "TOPRIGHT", -12, -ty)
                    r.v:Show()
                    ty = ty + ROW
                else
                    r.k:Hide() r.v:Hide()
                end
            end
            -- your part
            ty = ty + 3
            T.rule:ClearAllPoints()
            T.rule:SetPoint("TOPLEFT", T, "TOPLEFT", 12, -ty)
            T.rule:SetSize(W - 24, 1)
            ty = ty + 7
            T.you:SetText("You")
            At(T, T.you, ty)
            T.honour:SetText(GOLD .. "+" .. (s.honour or H.honour) .. "|r" .. GREY .. " honour|r")
            T.honour:ClearAllPoints()
            T.honour:SetPoint("TOPRIGHT", T, "TOPRIGHT", -12, -(ty + 1))
            ty = ty + ROW + 2
            for i, d in ipairs({ { "Assaults", mineC.a }, { "Defends", mineC.d }, { "Deaths", L.deaths or 0 } }) do
                local fs = T.did[i]
                fs:SetText(GREY .. d[1] .. "|r " .. d[2])
            end
            -- left, right, and the middle one with the same gap either side
            local a, b, c = T.did[1], T.did[2], T.did[3]
            local wa, wb, wc = a:GetStringWidth() or 0, b:GetStringWidth() or 0, c:GetStringWidth() or 0
            a:ClearAllPoints() b:ClearAllPoints() c:ClearAllPoints()
            a:SetPoint("TOPLEFT", T, "TOPLEFT", 12, -ty)
            b:SetPoint("TOPLEFT", T, "TOPLEFT", 12 + wa + (W - 24 - wa - wb - wc) / 2, -ty)
            c:SetPoint("TOPRIGHT", T, "TOPRIGHT", -12, -ty)
            ty = ty + ROW
            -- where, from the gates on
            local list = {}
            for _, key in ipairs(H.ORDER) do
                local P = L.place and L.place[key] or {}
                list[#list + 1] = { name = Battle.PlaceBy("AB", "key", key).name, secs = P.secs or 0, f = P.f or 0 }
            end
            list[#list + 1] = { name = "Roads", secs = L.road and L.road.secs or 0, f = L.road and L.road.f or 0 }
            local sum = 0
            for _, e in ipairs(list) do sum = sum + e.secs end
            sum = math.max(1, sum)
            ty = ty + 5
            T.head:SetText(GREY .. "Where you've been|r")
            At(T, T.head, ty)
            T.skull:ClearAllPoints()
            T.skull:SetPoint("CENTER", T, "TOPRIGHT", -15.5, -(ty + 6))
            ty = ty + ROW + 1
            -- muted, apart from the sides' red and blue; the road in grey
            local HUE = { { 1, 0.82, 0 }, { 0.80, 0.58, 0.36 }, { 0.30, 0.72, 0.66 }, { 0.66, 0.52, 0.86 },
                { 0.48, 0.76, 0.36 }, { 0.55, 0.55, 0.55 } }
            T.trough:ClearAllPoints()
            T.trough:SetPoint("TOPLEFT", T, "TOPLEFT", 12, -ty)
            T.trough:SetSize(W - 24, 8)
            local x, by = 12, ty
            ty = ty + 13
            for i, r in ipairs(T.places) do
                local e = list[i]
                local on = e.secs > 0 or e.f > 0   -- a death on a short visit still counts
                for _, o in pairs(r) do o:SetShown(on) end
                if on then
                    local w, c = (W - 24) * e.secs / sum, HUE[i]
                    r.bar:SetColorTexture(c[1], c[2], c[3], 0.9)
                    r.bar:ClearAllPoints()
                    r.bar:SetPoint("TOPLEFT", T, "TOPLEFT", x, -by)
                    r.bar:SetSize(math.max(0.01, w), 8)
                    x = x + w
                    r.sw:SetColorTexture(c[1], c[2], c[3], 0.9)
                    r.sw:SetSize(8, 8)
                    r.sw:ClearAllPoints()
                    r.sw:SetPoint("TOPLEFT", T, "TOPLEFT", 12, -(ty + 2))
                    r.name:SetText(e.name)
                    At(T, r.name, ty, 25)
                    local function Right(fs, text, dx)
                        fs:SetText(text)
                        fs:ClearAllPoints()
                        fs:SetPoint("TOPRIGHT", T, "TOPRIGHT", -dx, -ty)
                    end
                    Right(r.time, Clock(e.secs), 56)
                    Right(r.pct, GREY .. math.floor(e.secs / sum * 100 + 0.5) .. "%|r", 28)
                    Right(r.dead, e.f > 0 and (RED .. e.f .. "|r") or (GREY .. "–|r"), 12)
                    ty = ty + ROW
                end
            end
            Beside(T, ty + 7)
        else
            T:Hide()
        end
    end)
    Section("healer", function()
        local S = F.healer
        local wave = on.alerts and (s.wave or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") and GetAreaSpiritHealerTime and GetAreaSpiritHealerTime()))
        if type(wave) == "number" and wave > 0 then
            S.label:SetText("Spirit healer")
            At(S, S.label, 11)
            -- same columns and rimmed bar as the base table above
            S.rim:ClearAllPoints()
            S.rim:SetPoint("TOPLEFT", S, "TOPLEFT", 99, -9)
            S.rim:SetSize(W - 48 - 100 + 2, 16)
            S.rim:Show()
            Bar(S, S.track, S.fill, 100, W - 48, 10, 14, wave / 30, { 1, 0.82, 0 }, 0.9)
            S.time:SetText(Clock(wave))
            S.time:ClearAllPoints()
            S.time:SetPoint("TOPRIGHT", S, "TOPRIGHT", -12, -11)
            S.time:Show()
            Under(S, 34)
        else
            S:Hide()
        end
    end)
    -- the opacity strip: while the mouse is over the HUD, on top of its
    -- topmost block, so it never covers a row (3.9.1)
    local O = F.opacity
    local hov = s.hover == true and "main" or s.hover or H.hover
    local hb = hov and F.blocks[hov]
    -- in game, only after the mouse has rested on the HUD a moment (Joe,
    -- 3.9.1: it popped up too quickly); a mock's s.hover shows it at once
    local rested = s.hover or H.stripOn or O:IsShown()
    if (hb and hb:IsShown() and rested) or O.dragging then
        -- the main block wins a tie (Stats sits level with it)
        local tb, tt = M, M:GetTop()
        for _, b in pairs(F.blocks) do
            local t = b:IsShown() and b:GetTop()
            if type(t) == "number" and (type(tt) ~= "number" or t > tt + 0.5) then tb, tt = b, t end
        end
        O:ClearAllPoints()
        O:SetPoint("BOTTOMLEFT", tb, "TOPLEFT", 0, 0)
        O:SetSize(W, 30)
        O:SetBackdropColor(0.05, 0.03, 0.02, H.AlphaOf())
        At(O, O.label, 10)
        local a = H.AlphaOf()
        local x0, x1 = 64, W - 104
        -- narrow: the word goes, so the slider keeps a usable length
        if x1 - x0 < 40 then O.label:Hide() x0 = 12 end
        O.x0, O.x1 = x0, x1
        Bar(O, O.track, O.fill, x0, x1, 13, 4, (a - 0.1) / 0.9, { 1, 0.82, 0 }, 0.7)
        O.thumb:ClearAllPoints()
        O.thumb:SetPoint("CENTER", O, "TOPLEFT", x0 + (x1 - x0) * (a - 0.1) / 0.9, -15)
        O.thumb:SetSize(6, 12)
        O.thumb:Show()
        O.pct:SetText(math.floor(a * 100 + 0.5) .. "%")
        O.pct:ClearAllPoints()
        O.pct:SetPoint("TOPRIGHT", O, "TOPRIGHT", -66, -10)
        O.reset:SetSize(52, 20)
        O.reset:ClearAllPoints()
        O.reset:SetPoint("TOPRIGHT", O, "TOPRIGHT", -8, -5)
        O:Show()
    else
        O:Hide()
    end
    H.extent = ext
    H.dockH = top
    F:SetHeight(top)
    F:Show()
    if H.SyncCalls then H.SyncCalls() end
    return F, top * 1.2
end

---------------------------------------------------------------------------
-- Calls: the game's own buttons (3.9.1)
-- This client blocks an addon from posting in a battleground: Inc and Help
-- gave "Interface action failed because of an AddOn" (Joe, 3.9.0). A secure
-- macro button posts as if you typed it, so each call is one of those, laid
-- invisibly over the HUD's own row or button. The game only lets them be placed or
-- changed out of combat, so they're placed then (every layout, and as a fight
-- ends) and the HUD holds still in a fight: the main and calls blocks don't
-- drag or resize until it ends, and the base rows never shift.
---------------------------------------------------------------------------
local calls = { rows = {} }
H.calls = calls
local function Locked() return InCombatLockdown and InCombatLockdown() end

local function CallButton(tip, onDown, onUp)
    local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    b:SetAttribute("type", "macro")
    b:SetAttribute("useOnKeyDown", false)
    b:RegisterForClicks("LeftButtonUp")
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(60)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tip(), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("OnMouseDown", onDown)
    b:HookScript("OnMouseUp", onUp)
    b:Hide()
    return b
end

local function Pushed(get, state)
    return function() local v = get() if v and v.SetButtonState then v:SetButtonState(state) end end
end

-- A base's row is one of these: left-click posts Inc, right-click Help
-- (Joe's pick over buttons, 3.10.5). It says so on hover, lights up like a
-- list row, and still drags the HUD and turns its wheel.
local function RowButton(p)
    local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    b:SetAttribute("type1", "macro")
    b:SetAttribute("type2", "macro")
    b:SetAttribute("useOnKeyDown", false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(60)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(p.name, 1, 0.82, 0)
        GameTooltip:AddDoubleLine("Left-click", H.CallText(p.key, 1), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine("Right-click", H.CallText(p.key, 2), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddLine("Posts to your team", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() DragStart("main", F.main) end)
    b:SetScript("OnDragStop", DragStop)
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", Wheel)
    b:Hide()
    return b
end

local function BuildCalls()
    if calls.built or Locked() or not (Battle.PLACES and Battle.PLACES.AB) then return end
    calls.built = true
    for _, p in ipairs(Battle.PLACES.AB) do
        calls.rows[p.key] = RowButton(p)
    end
    local function Vis() return F and F.callBlock and F.callBlock.calls[1] end
    calls.share = CallButton(function() return "Post the forecast, the bases you need and every capture countdown to your team. To call a base, click its row." end,
        Pushed(Vis, "PUSHED"), Pushed(Vis, "NORMAL"))
end

-- A frame's rect in UIParent's units, or nil.
local function Rect(f, x0, y0, w, h)
    local l, t = f:GetLeft(), f:GetTop()
    if type(l) ~= "number" or type(t) ~= "number" then return nil end
    local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    return (l + x0) * k, (t - y0) * k, w * k, h * k
end
local function Put(b, l, t, w, h)
    if not l then b:Hide() return end
    -- moved only when its place changes, never under a click for nothing
    local key = ("%.1f %.1f %.1f %.1f"):format(l, t, w, h)
    if b.at ~= key then
        b.at = key
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
        b:SetSize(w, h)
    end
    b:Show()
end

-- Place and word every call button for the HUD as it's laid out now.
-- Out of combat only; a fight's end runs it again.
function H.SyncCalls()
    if Locked() then return end
    BuildCalls()
    if not calls.built then return end
    local M, C = F and F.main, F and F.callBlock
    local live = F and F:IsShown() and M and M:IsShown()
    local pre = H.Prefix()
    local W = M and M:GetWidth() or H.W
    for key, sb in pairs(calls.rows) do
        local b = M and M.bases[key]
        if live and pre and b and b.y and b.name:IsShown() then
            for i = 1, 2 do
                local m = pre .. " " .. H.CallText(key, i)
                if sb:GetAttribute("macrotext" .. i) ~= m then sb:SetAttribute("macrotext" .. i, m) end
            end
            Put(sb, Rect(M, 8, b.y - 2.5, W - 16, 19))
        else
            sb:Hide()
        end
    end
    local share, line = calls.share, nil
    if live and pre and C and C:IsShown() and C.calls[1]:IsShown() then
        line = H.TimerLine(H.Live(), GetServerTime and GetServerTime() or time())
    end
    if line then
        -- a macro holds 255 characters
        local m = (pre .. " " .. line):sub(1, 255)
        if share:GetAttribute("macrotext") ~= m then share:SetAttribute("macrotext", m) end
        local bt = C.calls[1]
        local l, t = bt:GetLeft(), bt:GetTop()
        local cl, ct = C:GetLeft(), C:GetTop()
        if l and t and cl and ct then Put(share, Rect(C, l - cl, ct - t, bt:GetWidth() or 0, bt:GetHeight() or 22)) else share:Hide() end
    else
        share:Hide()
    end
end

do
    local ev2 = CreateFrame("Frame")
    ev2:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev2:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev2:RegisterEvent("PLAYER_LOGIN")
    ev2:SetScript("OnEvent", function(_, e)
        -- going into a fight (still allowed here): the share button's timers
        -- would go stale, so it steps aside; Inc and Help stay
        if e == "PLAYER_REGEN_DISABLED" then
            if calls.share then calls.share:Hide() end
        else
            H.SyncCalls()
        end
    end)
end

---------------------------------------------------------------------------
-- In game: shown in Arathi Basin while the match runs, laid out once a
-- second (and at once after a click), with what you set kept between
-- sessions: where it sits, its width, each block's opacity and place, and
-- whether Stats is open.
---------------------------------------------------------------------------
local gdb
local function Saved()
    gdb = gdb or ns.gdb
    if not gdb then return nil end
    gdb.bgHud = gdb.bgHud or {}
    return gdb.bgHud
end
if ns.OnBind then ns.OnBind(function()
    gdb = ns.gdb
    local v = Saved()
    if v then
        H.alpha = v.alpha or {}
        H.pos = v.pos or {}
        H.statsOpen = v.stats
    end
end) end
-- A block that failed to lay out: kept (the newest 5) in WarpathGlobal.bgHud.faults
-- for the next fix, and said once a match in chat.
H.faulted = {}
function H.Fault(name, err)
    if H.faulted[name] == H.match then return end
    H.faulted[name] = H.match
    local v = Saved()
    if v then
        v.faults = v.faults or {}
        table.insert(v.faults, 1, (date and date("%Y-%m-%d %H:%M") or "") .. " " .. name .. ": " .. tostring(err))
        while #v.faults > 5 do table.remove(v.faults) end
    end
    if ns.Print then ns.Print("Battleground HUD: the " .. name .. " block hit an error and is hidden for now.") end
end

local function Save()
    local v = Saved()
    if not (v and F) then return end
    v.alpha, v.pos, v.stats = H.alpha, H.pos, H.statsOpen
    local l, t = F:GetLeft(), F:GetTop()
    if l and t then v.at = { l, t } end
    v.w = F:GetWidth()
    v.scale = F:GetScale()
end
H.Save = Save

-- on Warpath's own ticker (C_Timer), 5 a second: hover changes at once,
-- the figures once a second
local acc = 0
local function Tick()
    acc = acc + 0.2
    local O = F and F.opacity
    local full = acc >= 1
    if full then acc = 0 end
    local L = H.Live()
    if not L or L.ended then
        if F and F:IsShown() then F:Hide() H.SyncCalls() end
        return
    end
    H.Attach()
    -- the score each second (Battle keeps it every 5), and the lead chart
    -- while the HUD is hidden too
    if full then
        L.score = Battle.ScoreOf(L) or L.score
        if L.score then
            H.Score(L.score[1], L.score[2], L.side, H.Elapsed(L, (GetServerTime and GetServerTime()) or time()))
        end
    end
    if not F then
        Build()
        local v = Saved()
        if v and v.scale then F:SetScale(v.scale) end
        if v and v.at then
            F:ClearAllPoints()
            F:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", v.at[1], v.at[2])
        end
        if v and v.w then F:SetWidth(v.w) end
    end
    -- the block under the mouse (the opacity strip keeps the one it's for)
    local over
    if not (O and O:IsShown() and (O.dragging or O:IsMouseOver())) then
        for name, b in pairs(F.blocks) do if b:IsShown() and b:IsMouseOver() then over = name break end end
    else
        over = H.hover
    end
    -- a second's grace off the HUD, so the mouse can cross a gap to the strip
    local t = GetTime and GetTime() or 0
    if over then H.overAt = t elseif H.hover and t - (H.overAt or 0) < 1 then over = H.hover end
    if over and not H.hover then H.hoverSince = t end
    local strip = over ~= nil and t - (H.hoverSince or t) >= H.STRIP_DELAY
    if not full and over == H.hover and strip == H.stripOn then return end
    H.hover, H.stripOn = over, strip
    H.Lay({ size = H.size or "standard", live = L, match = L.at })
end

if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.2, Tick) end
local driver = CreateFrame("Frame")
driver:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN")
driver:RegisterEvent("PLAYER_LOGOUT")
driver:SetScript("OnEvent", function(_, e, text)
    if e == "CHAT_MSG_COMBAT_HONOR_GAIN" then if H.Live() then H.Honour(text) end
    else Save() end
end)
