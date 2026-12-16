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
--   calls    Share timers, Inc, Help: one click posts to instance chat,
--            naming the base you're at (your subzone)
--   grudge   only when a grudge is in this match (as the grudge offer)
--   healer   only while you're dead: the spirit healer's next wave, a bar
--   opacity  on mouse-over, a strip on top: the panel's opacity, a slider;
--            the mouse wheel over the panel does the same
-- The grip at the main block's corner sets the width (180 to 320); the
-- blocks follow it. Sizes: "compact" (no pace line, no calls), "standard".
local ADDON, ns = ...
local BG = ns.ChronBattle
local Battle = ns.Battle

local H = {}
ns.HudBattle = H

H.W = 226                              -- UI units: the war table's 210, plus room for 8 px round each button label
H.MAX = 2000
-- Resources a second for 0..5 bases held (Arathi's classic table: 10 every
-- 12, 9, 6, 3 s, 30 every 1 s). A guess until the HUD has learned this
-- realm's own from the score it watches (Claude's call).
H.RATE = { [0] = 0, 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 }
-- the bases, north to south as players read the basin
H.ORDER = { "ST", "GM", "BS", "LM", "FA" }
H.SECTIONS = { "score", "detail", "bases", "alerts", "calls" }
H.ALPHA = 0.85                          -- the war table's face; the opacity strip moves it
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
    local n = text:match("awarded (%d+) [Hh]onou?r")
    if n then H.honour = H.honour + tonumber(n) end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_NEUTRAL" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, _, text) H.Track(text) end)

-- Match stats for the optional stats block. Captures come from the BG
-- messages ("The Horde has taken the ..."), lead changes from the score
-- widget; both are readable mid-match.
H.stat = { caps = {}, capTotal = 0, owner = {}, lead = 0, leads = 0, gap = 0, gapSide = nil }
function H.NewMatch() H.stat = { caps = {}, capTotal = 0, owner = {}, lead = 0, leads = 0, gap = 0, gapSide = nil } H.honour = 0 H.hiddenFor = nil end
function H.Track(text)
    if type(text) ~= "string" or (ns.Secret and ns.Secret(text)) then return end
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
function H.Score(mine, theirs, mySide)
    local S, d = H.stat, (mine or 0) - (theirs or 0)
    S.hist = S.hist or {}
    if S.last == (mine or 0) * 10000 + (theirs or 0) then return end
    S.last = (mine or 0) * 10000 + (theirs or 0)
    -- kept as Horde minus Alliance, so the chart reads the same for both sides
    S.hist[#S.hist + 1] = (mySide or "Horde") == "Horde" and d or -d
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

-- Scoreboard columns per side (assaulted, defended), and the top assaulter.
function H.Board(L)
    local out = { [0] = { a = 0, d = 0 }, [1] = { a = 0, d = 0 } }
    if not (C_PvP and C_PvP.GetScoreInfo) then return out end
    for i = 1, 80 do
        local ok, r = pcall(C_PvP.GetScoreInfo, i)
        if not ok or type(r) ~= "table" then break end
        local a, d = 0, 0
        if type(r.stats) == "table" and not (ns.Secret and ns.Secret(r.stats)) then
            for _, c in ipairs(r.stats) do
                if type(c) == "table" and c.pvpStatID == Battle.ASSAULTED then a = tonumber(c.pvpStatValue) or 0 end
                if type(c) == "table" and c.pvpStatID == Battle.DEFENDED then d = tonumber(c.pvpStatValue) or 0 end
            end
        end
        local side = out[r.faction] or out[0]
        side.a, side.d = side.a + a, side.d + d
        if type(r.name) == "string" and a > 0 and (not out.top or a > out.top.a) then
            out.top = { name = r.name, a = a, fac = r.faction }
        end
        if type(r.name) == "string" and r.name:find(ns.myName or "Lethality", 1, true) == 1 then out.me = { a = a, d = d } end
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
        local name, fac, class = r.name, r.faction, r.classToken
        if type(name) == "string" and not (ns.Secret and ns.Secret(name)) then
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

-- A call to your team: battleground chat, else your group.
function H.Send(text)
    local ch = (IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and "INSTANCE_CHAT"
        or (IsInRaid and IsInRaid()) and "RAID" or (IsInGroup and IsInGroup()) and "PARTY" or nil
    if ch and SendChatMessage then SendChatMessage(text, ch) elseif ns.Print then ns.Print(text) end
end

-- Every base's state as one line: "Lumber Mill Horde 0:37 · Farm Horde · ..."
function H.TimerLine(L, now)
    local out = {}
    for _, key in ipairs(H.ORDER) do
        local st = L and L.base and L.base[key]
        local p = Battle.PlaceBy("AB", "key", key)
        if st and st.cont and st.contAt then
            out[#out + 1] = p.name .. ": " .. st.cont .. " in " .. Clock(math.max(0, Battle.TURN - (now - st.contAt)))
        elseif st and st.owner then
            out[#out + 1] = p.name .. ": " .. st.owner
        end
    end
    return #out > 0 and table.concat(out, " · ") or nil
end

local RING = "Interface\\AddOns\\" .. ADDON .. "\\Art\\hud\\ring"
local F   -- the container: the blocks hang in it, edge to edge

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

-- Each block keeps its own opacity and, once dragged, its own place
-- (offset from the main block's corner). Reset puts them all back.
H.alpha, H.pos = {}, {}
function H.AlphaOf(name) return H.alpha[name] or H.ALPHA end
function H.SetAlpha(name, a)
    H.alpha[name] = math.max(0.1, math.min(1, a))
    local b = F and F.blocks[name]
    if b then b:SetBackdropColor(0.05, 0.03, 0.02, H.alpha[name]) end
    H.Relayout()
    if H.Save then H.Save() end
end
function H.Reset()
    H.alpha, H.pos = {}, {}
    H.Relayout()
    if H.Save then H.Save() end
end
local function Draggable(name, b)
    F.blocks[name] = b
    b.hudName = name
    b:EnableMouse(true)
    b:RegisterForDrag("LeftButton")
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, d) H.SetAlpha(name, H.AlphaOf(name) + d * 0.05) end)
    b:SetScript("OnEnter", function(self)
        H.hover = name
        H.Relayout()
        if name == "main" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Drag to move. Mouse wheel: opacity. Right-click to hide for this match.", 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if name == "main" then
        b:SetScript("OnDragStart", function() F:StartMoving() end)
        b:SetScript("OnDragStop", function() F:StopMovingOrSizing() if H.Save then H.Save() end end)
    else
        b:SetMovable(true)
        b:SetScript("OnDragStart", function() b:StartMoving() end)
        b:SetScript("OnDragStop", function()
            b:StopMovingOrSizing()
            H.pos[name] = { b:GetLeft() - F:GetLeft(), b:GetTop() - F:GetTop() }
            if H.Save then H.Save() end
            H.Relayout()
        end)
    end
end

local function Build()
    F = CreateFrame("Frame", "WarpathBattleHUD", UIParent)
    F:SetSize(H.W, 100)
    F:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -330)
    F:SetMovable(true)
    F:SetResizable(true)
    F:SetClampedToScreen(true)
    if F.SetResizeBounds then F:SetResizeBounds(H.MINW, 60, H.MAXW, 800) end

    -- the main block
    local M = Block()
    F.main = M
    F.blocks = {}
    Draggable("main", M)
    M:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            H.hiddenFor = H.match or true
            F:Hide()
            if ns.Print then ns.Print("Battleground HUD hidden for this match. /warpath bg on brings it back.") end
        end
    end)
    M.crest = M:CreateTexture(nil, "ARTWORK")
    M.crest:SetTexCoord(0, 0.62, 0, 0.62)
    M.crest:SetSize(30, 30)
    M.crest:SetPoint("TOPRIGHT", -8, -8)
    M.title = Str(M, "GameFontNormal")
    M.title:SetPoint("TOPLEFT", 12, -10)
    M.lead = Str(M, "GameFontHighlight")
    M.when = Str(M, "GameFontNormalLarge")
    M.ends = Str(M)
    M.need = Str(M)
    M.lock = Str(M)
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
        -- hover a row: call that base
        b.calls = {}
        for i, label in ipairs({ "Inc", "Help" }) do
            local bt = CreateFrame("Button", nil, M, "UIPanelButtonTemplate")
            SmallFont(bt)
            bt:SetText(label)
            bt:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText((i == 1 and "Call enemies incoming at " or "Call for help at ") .. p.name, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            bt:SetScript("OnLeave", function() GameTooltip:Hide() end)
            bt:SetScript("OnClick", function()
                H.Send(i == 1 and ("Inc " .. p.name .. "!") or ("Help at " .. p.name .. "!"))
            end)
            bt:Hide()
            b.calls[i] = bt
        end
        M.bases[p.key] = b
    end
    M.grip = CreateFrame("Button", nil, M)
    M.grip:SetSize(16, 16)
    M.grip:SetPoint("BOTTOMRIGHT", -3, 3)
    M.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    M.grip:SetScript("OnMouseDown", function() F:StartSizing("RIGHT") end)
    M.grip:SetScript("OnMouseUp", function() F:StopMovingOrSizing() H.Relayout() if H.Save then H.Save() end end)

    -- calls
    local C = Block()
    F.callBlock = C
    Draggable("calls", C)
    C.calls = {}
    for i, label in ipairs({ "Share timers", "Stats", "Places" }) do
        local bt = CreateFrame("Button", nil, C, "UIPanelButtonTemplate")
        SmallFont(bt)
        bt:SetText(label)
        bt:SetScript("OnEnter", function(self)
            local tip = ({ "Post every base's timer to your team. To call a base, hover its row.",
                "Show or hide this match's stats", "Show or hide where you've spent this match" })[i]
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        bt:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if i == 1 then bt:SetScript("OnClick", function()
            local line = H.TimerLine(H.Live(), GetServerTime and GetServerTime() or time())
            if line then H.Send(line) end
        end) end
        if i == 2 then bt:SetScript("OnClick", function() H.statsOpen = not H.statsOpen H.Relayout() if H.Save then H.Save() end end) end
        if i == 3 then bt:SetScript("OnClick", function() H.placesOpen = not H.placesOpen H.Relayout() if H.Save then H.Save() end end) end
        C.calls[i] = bt
    end
    C.at = Str(C)
    -- the Stats button's chosen look while the block is open: gilt ring
    -- Stats and Places are toggles, drawn as the style guide's choice buttons
    -- (6c): on = the plain red button with its gold label; off = the game's
    -- own disabled art with a grey label, still clickable; hover puts the red back
    for i = 2, 3 do
        local bt = C.calls[i]
        bt:HookScript("OnEnter", function() bt.hovered = true H.Relayout() end)
        bt:HookScript("OnLeave", function() bt.hovered = nil H.Relayout() end)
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
    for i = 1, 4 do T.rows[i] = { k = Str(T), v = Str(T, "GameFontHighlightSmall", "RIGHT") } end

    -- where you've spent this match: each base (its own subzone) and the roads
    local Pl = Block()
    F.places = Pl
    Draggable("places", Pl)
    Pl.title = Str(Pl, "GameFontNormal")
    -- the deaths column's head: the skull, in the title row (no extra height)
    Pl.skull = Pl:CreateTexture(nil, "ARTWORK")
    Pl.skull:SetTexture(ns.C and ns.C.TEX_SKULL or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
    Pl.skull:SetSize(12, 12)
    Pl.title:SetPoint("TOPLEFT", 12, -10)
    -- the donut: one Cooldown swipe per slice over a shipped anti-aliased
    -- ring (Art/hud/ring), each showing its running total from the top,
    -- stacked so the smaller totals sit on top; static (paused)
    Pl.ring = Pl:CreateTexture(nil, "ARTWORK")
    Pl.ring:SetTexture(RING)
    Pl.slices = {}
    Pl.rows = {}
    for i = 1, 6 do
        local r = { sw = Pl:CreateTexture(nil, "ARTWORK"), name = Str(Pl),
            time = Str(Pl, "GameFontHighlightSmall", "RIGHT"), pct = Str(Pl, "GameFontHighlightSmall", "RIGHT"),
            dead = Str(Pl, "GameFontHighlightSmall", "RIGHT") }
        Pl.rows[i] = r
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
    O:SetScript("OnMouseWheel", function(_, d) if H.hover then H.SetAlpha(H.hover, H.AlphaOf(H.hover) + d * 0.05) end end)
    -- dragging along the strip sets the hovered block's opacity
    local function Follow()
        if not (H.hover and GetCursorPosition) then return end
        local x = GetCursorPosition() / (O:GetEffectiveScale() or 1) - (O:GetLeft() or 0)
        local f = (x - (O.x0 or 0)) / math.max(1, (O.x1 or 1) - (O.x0 or 0))
        H.SetAlpha(H.hover, 0.1 + 0.9 * math.max(0, math.min(1, f)))
    end
    O:SetScript("OnMouseDown", function() Follow() O:SetScript("OnUpdate", Follow) end)
    O:SetScript("OnMouseUp", function() O:SetScript("OnUpdate", nil) end)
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

local last
function H.Relayout() if last then H.Lay(last) end end

-- s: { size, hide = {section = true}, live = L, now, subzone, field, wave,
-- hover, width }
function H.Lay(s)
    if not F then Build() end
    -- off in Options (/warpath bg off), or hidden for this match by right-clicking it
    local cfg = ns.cfg
    if (cfg and cfg.bgHud == false) or (H.hiddenFor and H.hiddenFor == (s.match or H.hiddenFor)) then
        F:Hide()
        return F, 0
    end
    last = s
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
    M.title:SetText("Arathi Basin")
    local y = 10 + ROW + 4
    local sc = L.score or { 0, 0 }
    local mine, theirs = sc[1] or 0, sc[2] or 0
    local held = H.Held(L)
    for _, k in ipairs({ "lead", "when", "ends", "need", "lock" }) do M[k]:Hide() end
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
        local need = on.detail and H.Need(mine, theirs)
        if need then
            y = y + ROW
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
        if secs then
            y = y + ROW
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
        for _, t in ipairs({ b.mark, b.name, b.state, b.timer, b.rim, b.track, b.fill, b.calls[1], b.calls[2] }) do t:Hide() end
    end
    if on.bases then
        -- a table: icon | base | owner, or a bar while it's being taken | time
        y = y + 6
        local cx, tx = 100, W - 12          -- owner/bar column, time column's right edge
        local bx1 = W - 48                  -- bar's end; the time sits right of it
        for _, key in ipairs(H.ORDER) do
            local b = M.bases[key]
            local st = L.base and L.base[key]
            b.mark:SetTexCoord(BG.POICoords(Icon(key, st)))
            b.mark:ClearAllPoints()
            b.mark:SetPoint("TOPLEFT", M, "TOPLEFT", 11, -y)
            b.mark:Show()
            b.name:SetText(b.p.name)
            At(M, b.name, y + 1, 30)
            b.y = y
            if s.hoverRow == key then
                -- the row under the mouse offers its calls in place of its state
                local bw = (tx - cx - 4) / 2
                for i, bt in ipairs(b.calls) do
                    bt:SetSize(bw, 18)
                    bt:ClearAllPoints()
                    bt:SetPoint("TOPLEFT", M, "TOPLEFT", cx + (i - 1) * (bw + 4), -(y - 2))
                    bt:Show()
                end
            elseif st and st.cont and st.contAt then
                local left = math.max(0, Battle.TURN - (now - st.contAt))
                b.rim:ClearAllPoints()
                b.rim:SetPoint("TOPLEFT", M, "TOPLEFT", cx - 1, -(y - 1))
                b.rim:SetSize(bx1 - cx + 2, 16)
                b.rim:Show()
                Bar(M, b.track, b.fill, cx, bx1, y, 14, left / Battle.TURN, SIDE[st.cont], 1)
                b.state:SetText(st.cont)
                At(M, b.state, y + 1, cx + 4)
                b.timer:SetText(Clock(left))
                b.timer:ClearAllPoints()
                b.timer:SetPoint("TOPRIGHT", M, "TOPRIGHT", -(W - tx), -(y + 1))
                b.timer:Show()
            elseif st and st.owner then
                b.state:SetText((st.owner == "Alliance" and "|cff4a9eff" or RED) .. st.owner .. "|r")
                At(M, b.state, y + 1, cx)
            else
                b.state:SetText(GREY .. "unclaimed|r")
                At(M, b.state, y + 1, cx)
            end
            y = y + 19
        end
    end
    y = y + 14     -- the grip's corner
    M:SetSize(W, y)
    top = top + y
    Reach(W, top)
    if on.score then H.Score(mine, theirs, mySide) end

    -- the blocks under it, edge to edge, only when they apply
    -- docked blocks stack under the main one; a dragged one stays where it was put
    local function Under(b, h)
        b:ClearAllPoints()
        b:SetSize(W, h)
        b:SetBackdropColor(0.05, 0.03, 0.02, H.AlphaOf(b.hudName))
        local p = H.pos[b.hudName]
        if p then
            b:SetPoint("TOPLEFT", F, "TOPLEFT", p[1], p[2])
            Reach(p[1] + W, -p[2] + h)
        else
            b:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -top)
            top = top + h
            Reach(W, top)
        end
        b:Show()
    end
    if s.statsOpen ~= nil then H.statsOpen = s.statsOpen end
    if s.placesOpen ~= nil then H.placesOpen = s.placesOpen end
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
        local pad = (W - 24 - gap * (#C.calls - 1) - sum) / (2 * #C.calls)
        -- too narrow for 8 px of face round every label (style guide S7): the
        -- share button says just "Share" (its tooltip says what)
        if pad < 7 and C.calls[1]:GetText() ~= "Share" then
            C.calls[1]:SetText("Share")
            return H.Lay(s)
        elseif pad >= 7 + 15 and C.calls[1]:GetText() == "Share" then
            C.calls[1]:SetText("Share timers")
            return H.Lay(s)
        end
        for i, bt in ipairs(C.calls) do
            bt:SetSize(math.floor(tw[i] + 2 * pad + 0.5), 22)
            bt:ClearAllPoints()
            if i == 1 then bt:SetPoint("TOPLEFT", C, "TOPLEFT", 12, -10)
            else bt:SetPoint("LEFT", C.calls[i - 1], "RIGHT", gap, 0) end
            bt:Show()
        end
        for i, open in pairs({ [2] = H.statsOpen, [3] = H.placesOpen }) do
            local bt = C.calls[i]
            local lit = open or bt.hovered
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
        local here = s.subzone and Battle.PlaceBy("AB", "name", s.subzone)
        C.here = here and here.name or nil
        C.at:Hide()
        Under(C, 42)
    else
        C:Hide()
    end
    local G = F.grudge
    local fd = on.alerts and (s.field or H.Field(L)) or { grudges = {} }
    if #fd.grudges > 0 then
        -- one row per grudge: the name in its faction's colour, and which team
        -- they're on, so a grudge on your own side reads as clearly as a foe
        local n = #fd.grudges
        G.title:SetText(n == 1 and "A grudge is in this match" or (n .. " grudges in this match"))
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
    local T = F.stats
    if H.statsOpen then
        local St, Bd = H.stat, s.board or H.Board(L)
        local BLUE = "|cff4a9eff"
        local function Fac(f) return f == 1 and BLUE or RED end
        local function SideC(n) return n == "Alliance" and BLUE or RED end
        T.title:SetText("This match")
        T.clock:SetText(Clock(s.runtime or L.runtime or 0))
        T.clock:ClearAllPoints()
        T.clock:SetPoint("TOPRIGHT", T, "TOPRIGHT", -12, -10)
        T.clock:Show()
        local ty = 32
        -- the lead chart, captioned above it
        T.caption:SetText(GREY .. "Lead|r  " .. St.leads .. " " .. (St.leads == 1 and "change" or "changes")
            .. (St.gapSide and (GREY .. " · widest |r" .. SideC(St.gapSide) .. St.gapSide .. " +" .. St.gap .. "|r") or ""))
        At(T, T.caption, ty)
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
        local hist = St.hist or {}
        local n = math.max(1, math.floor((x1 - x0) / 4))
        local peak = 1
        for _, d in ipairs(hist) do peak = math.max(peak, math.abs(d)) end
        for i = 1, n do
            local c = T.cols[i]
            if not c then c = T:CreateTexture(nil, "ARTWORK", nil, 2) T.cols[i] = c end
            local d = #hist > 0 and hist[math.max(1, math.ceil(i / n * #hist))] or 0
            local hgt = math.floor(math.abs(d) / peak * (ch / 2 - 4) + 0.5)
            if #hist > 0 and i <= n and hgt > 0 then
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
        -- assaults and defends, Horde | Alliance
        local hA, aA = Bd[0], Bd[1]
        for i, sp in ipairs(T.splits) do
            local label, hv, av = i == 1 and "Assaults" or "Defends", i == 1 and hA.a or hA.d, i == 1 and aA.a or aA.d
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
            ty = ty + 19
        end
        ty = ty + 6
        -- the rest, as a two-column table
        local most, mostN = nil, 0
        for k, c in pairs(St.caps) do if c > mostN then most, mostN = k, c end end
        local where, whereS = nil, 0
        for k, P in pairs(L.place or {}) do if (P.secs or 0) > whereS then where, whereS = k, P.secs end end
        local me = Bd.me or { a = 0, d = 0 }
        local rows = {
            { "Captures", St.capTotal .. (most and (GREY .. " · most: |r" .. Battle.PlaceBy("AB", "key", most).name) or "") },
            { "Top assaulter", Bd.top and (Fac(Bd.top.fac) .. Bd.top.name .. "|r " .. Bd.top.a) or (GREY .. "none yet|r") },
            { "You", ("%d assaulted · %d defended · %d %s"):format(me.a, me.d, L.deaths or 0, (L.deaths or 0) == 1 and "death" or "deaths") },
            { "Honour", GOLD .. "+" .. (s.honour or H.honour) .. "|r" },
        }
        for i, r in ipairs(T.rows) do
            local d = rows[i]
            r.k:SetText(GREY .. d[1] .. "|r")
            At(T, r.k, ty)
            r.v:SetText(d[2])
            r.v:ClearAllPoints()
            r.v:SetPoint("TOPRIGHT", T, "TOPRIGHT", -12, -ty)
            r.v:Show()
            ty = ty + ROW
        end
        Under(T, ty + 8)
    else
        T:Hide()
    end
    local Pl = F.places
    if H.placesOpen then
        Pl.title:SetText("Where you've been")
        local secs, total = {}, 0
        for _, key in ipairs(H.ORDER) do
            local P = L.place and L.place[key]
            secs[key] = P and P.secs or 0
            total = total + secs[key]
        end
        -- the roads: match time not spent in a base's subzone
        -- the recorder counts them (live.road, 3.9.0); older builds: what's left
        local run = s.runtime or L.runtime or 0
        local road = L.road and L.road.secs or math.max(0, run - total)
        local list = {}
        for _, key in ipairs(H.ORDER) do
            local P = L.place and L.place[key]
            list[#list + 1] = { key = key, secs = secs[key], f = P and P.f or 0 }
        end
        local fb = 0
        for _, e in ipairs(list) do fb = fb + e.f end
        list[#list + 1] = { secs = road, f = L.road and L.road.f or math.max(0, (L.deaths or 0) - fb) }
        local sum = 0
        for _, e in ipairs(list) do sum = sum + e.secs end
        -- muted, apart from the sides' red and blue; the road in grey
        local HUE = { { 1, 0.82, 0 }, { 0.80, 0.58, 0.36 }, { 0.30, 0.72, 0.66 }, { 0.66, 0.52, 0.86 },
            { 0.48, 0.76, 0.36 }, { 0.55, 0.55, 0.55 } }
        local nz = 0
        for _, e in ipairs(list) do if e.secs > 0 then nz = nz + 1 end end
        -- the donut's centre (level with the legend's middle) and outer radius
        local cx0, R = 32, 22
        local cy0 = 32 + math.max(nz * 15, 2 * R + 4) / 2
        Pl.ring:ClearAllPoints()
        Pl.ring:SetPoint("CENTER", Pl, "TOPLEFT", cx0, -cy0)
        Pl.ring:SetSize(2 * R, 2 * R)
        Pl.ring:SetVertexColor(1, 1, 1, 0.12)    -- the empty ring, before any time is counted
        Pl.ring:Show()
        local cum, shown = 0, {}
        for i, e in ipairs(list) do
            if sum > 0 and e.secs > 0 then
                cum = cum + e.secs / sum
                shown[#shown + 1] = { i = i, cum = math.min(1, cum) }
            end
        end
        for k = 1, math.max(#shown, #Pl.slices) do
            local sl = Pl.slices[k]
            local e = shown[k]
            if e and not sl then
                sl = CreateFrame("Cooldown", nil, Pl)
                sl:SetSwipeTexture(RING)
                if sl.SetDrawEdge then sl:SetDrawEdge(false) end
                if sl.SetDrawBling then sl:SetDrawBling(false) end
                if sl.SetHideCountdownNumbers then sl:SetHideCountdownNumbers(true) end
                sl:SetReverse(true)
                Pl.slices[k] = sl
            end
            if e then
                sl:ClearAllPoints()
                sl:SetPoint("CENTER", Pl, "TOPLEFT", cx0, -cy0)
                sl:SetSize(2 * R, 2 * R)
                sl:SetFrameLevel(Pl:GetFrameLevel() + 1 + (#shown - k))   -- smaller totals on top
                local c = HUE[e.i]
                sl:SetSwipeColor(c[1], c[2], c[3], 0.9)
                local D = 1e6
                sl:SetCooldown(GetTime() - e.cum * D, D)
                if sl.Pause then sl:Pause() end
                sl:Show()
            elseif sl then
                sl:Hide()
            end
        end
        -- the legend: swatch | place | time | share
        local ty, lx = 32, 60
        local li = 0
        for i, r in ipairs(Pl.rows) do r.sw:Hide() r.name:Hide() r.time:Hide() r.pct:Hide() r.dead:Hide() end
        Pl.skull:ClearAllPoints()
        -- centred over the deaths column (its figures sit right-aligned at -12)
        Pl.skull:SetPoint("CENTER", Pl, "TOPRIGHT", -15.5, -17)
        Pl.skull:Show()
        for i, e in ipairs(list) do
          if e.secs > 0 then
            li = li + 1
            local r = Pl.rows[li]
            local p = e.key and Battle.PlaceBy("AB", "key", e.key)
            r.sw:SetColorTexture(HUE[i][1], HUE[i][2], HUE[i][3], 0.9)
            r.sw:SetSize(8, 8)
            r.sw:ClearAllPoints()
            r.sw:SetPoint("TOPLEFT", Pl, "TOPLEFT", lx, -(ty + 3))
            r.sw:Show()
            r.name:SetText(p and p.name or "Roads")
            At(Pl, r.name, ty + 1, lx + 13)
            r.time:SetText(Clock(e.secs))
            r.time:ClearAllPoints()
            r.time:SetPoint("TOPRIGHT", Pl, "TOPRIGHT", -54, -(ty + 1))
            r.time:Show()
            r.pct:SetText(GREY .. (sum > 0 and math.floor(e.secs / sum * 100 + 0.5) or 0) .. "%|r")
            r.pct:ClearAllPoints()
            r.pct:SetPoint("TOPRIGHT", Pl, "TOPRIGHT", -27, -(ty + 1))
            r.pct:Show()
            r.dead:SetText(e.f > 0 and (RED .. e.f .. "|r") or (GREY .. "–|r"))
            r.dead:ClearAllPoints()
            r.dead:SetPoint("TOPRIGHT", Pl, "TOPRIGHT", -12, -(ty + 1))
            r.dead:Show()
            ty = ty + 15
          end
        end
        ty = math.max(ty, cy0 + R + 4) + 2
        Under(Pl, ty + 6)
    else
        Pl:Hide()
    end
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
    -- the opacity strip: only while the mouse is over a block, on top of that block
    local O = F.opacity
    local hov = s.hover == true and "main" or s.hover or H.hover
    local hb = hov and F.blocks[hov]
    if hb and hb:IsShown() then
        O:ClearAllPoints()
        O:SetPoint("BOTTOMLEFT", hb, "TOPLEFT", 0, 0)
        O:SetSize(W, 30)
        O:SetBackdropColor(0.05, 0.03, 0.02, H.AlphaOf(hov))
        At(O, O.label, 10)
        local a = H.AlphaOf(hov)
        local x0, x1 = 64, W - 104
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
    F:SetHeight(top)
    F:Show()
    return F, top * 1.2
end

---------------------------------------------------------------------------
-- In game: shown in Arathi Basin while the match runs, laid out once a
-- second (and at once after a click), with what you set kept between
-- sessions: where it sits, its width, each block's opacity and place, and
-- which of Stats and Places are open.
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
        H.statsOpen, H.placesOpen = v.stats, v.places
    end
end) end
local function Save()
    local v = Saved()
    if not (v and F) then return end
    v.alpha, v.pos, v.stats, v.places = H.alpha, H.pos, H.statsOpen, H.placesOpen
    local l, t = F:GetLeft(), F:GetTop()
    if l and t then v.at = { l, t } end
    v.w = F:GetWidth()
end
H.Save = Save

-- on Warpath's own ticker (C_Timer), 5 a second: hover changes at once,
-- the figures once a second
local seen, acc = nil, 0
local function Tick()
    acc = acc + 0.2
    local O = F and F.opacity
    local full = acc >= 1
    if full then acc = 0 end
    local L = H.Live()
    if not L or L.ended then
        if F then F:Hide() end
        return
    end
    if L.at ~= seen then
        seen = L.at
        H.NewMatch()
        H.match = L.at
    end
    if not F then
        Build()
        local v = Saved()
        if v and v.at then
            F:ClearAllPoints()
            F:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", v.at[1], v.at[2])
        end
        if v and v.w then F:SetWidth(v.w) end
    end
    -- the block under the mouse (the opacity strip keeps the one it's for)
    local over
    if not (O and O:IsShown() and O:IsMouseOver()) then
        for name, b in pairs(F.blocks) do if b:IsShown() and b:IsMouseOver() then over = name break end end
    else
        over = H.hover
    end
    local row
    if over == "main" and GetCursorPosition then
        local y = (F.main:GetTop() or 0) - select(2, GetCursorPosition()) / (F.main:GetEffectiveScale() or 1)
        for key, b in pairs(F.main.bases) do
            if b.y and b.name:IsShown() and y >= b.y - 3 and y < b.y + 16 then row = key end
        end
    end
    if not full and over == H.hover and row == H.row then return end
    H.hover, H.row = over, row
    H.Lay({ size = H.size or "standard", live = L, match = L.at, hoverRow = row })
end

if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.2, Tick) end
local driver = CreateFrame("Frame")
driver:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN")
driver:RegisterEvent("PLAYER_LOGOUT")
driver:SetScript("OnEvent", function(_, e, text)
    if e == "CHAT_MSG_COMBAT_HONOR_GAIN" then if H.Live() then H.Honour(text) end
    else Save() end
end)
