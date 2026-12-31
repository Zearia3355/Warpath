-- Warpath: HudRolls (3.10.3)
-- Live loot roll tracker ("Who Rolled What" folded natively into Warpath).
-- Tracks in-progress and finished Need/Greed/Pass rolls in dungeons and raids,
-- and the /rolls for an item the leader or master looter calls,
-- docks below the active instance HUD via HudBoxes.lua, supports independent
-- horizontal & vertical resizing, mouse-wheel scrolling, raid Pass-row folding,
-- auto-collapse of old items, optional combat dimming, and table-formatted
-- hover popovers for active rolls and run roll summaries.
-- Style guide 6b: dark tooltip face (0.05, 0.03, 0.02, 0.88), thin gold edge
-- (1, 0.82, 0, 0.90), Blizzard game fonts, class colors, ASCII glyphs only.
local ADDON, ns = ...
local Secret = ns.Secret

local HR = {}
ns.HudRolls = HR

local DEF_W, DEF_H = 187, 156   -- 3.10.4: Joe's own size (was 220 x 148)
local MIN_W, MAX_W = 186, 400
local MIN_H, MAX_H = 82, 540
local HEAD_H, ITEM_H, ROW_H = 24, 20, 15
local MAX_SESSIONS = 25
local KEEP_EXPANDED = 3

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local ICON_NEED = "Interface\\Buttons\\UI-GroupLoot-Dice-Up"
local ICON_GREED = "Interface\\Buttons\\UI-GroupLoot-Coin-Up"
local ICON_PASS = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"

local Q_COL = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
}

local NEED_STATE = { [0] = "need", [1] = "need", [3] = "greed", [5] = "pass" }
local CHOICE_ORDER = { need = 1, greed = 2, pending = 3, pass = 4 }

local frame, scrollChild, emptyText, titleText, activeText, clearBtn, closeBtn, headRule
local scrollTrack, scrollThumb
local sessions = {}          -- newest first
local seq = 0
local scrollOff, maxScrollOff = 0, 0
-- Open or closed, by place ("party", "raid", "world"). true: you opened it.
-- "auto": a roll or a new run did, on Auto. Either stays open until you close it
-- (saved, so a /reload keeps it). false: you closed it. nil: it goes by the mode.
local pins = {}
local newRunPin = false      -- a new run's own choice holds through OnZoneCheck
local muted = {}             -- by place: it was kept shut (Quiet), and waits for a run or a roll
local shownFor = nil         -- the place it's up for
local settleAt = math.huge   -- until then your group may not be known yet (a login)
local lastContext, lastInstanceID, lastRunT = nil, nil, nil
local seenLootHistory = false
local itemPool, rowPool = {}, {}
local groupClasses = {}
local call = nil             -- the item called for /rolls right now: { id, link, by, at, s }
local tip = {}               -- custom table hover popover state & pooled widgets

local function Str(v)
    return type(v) == "string" and not (Secret and Secret(v)) and v or nil
end

local function InstanceKind()
    if ns.Deeds and ns.Deeds.ActiveRunKind then
        local rk = ns.Deeds.ActiveRunKind()
        if rk == "party" or rk == "raid" then
            local id
            if ns.Deeds.IsSpiritRun and ns.Deeds.IsSpiritRun() then
                local live = ns.Deeds.Live and ns.Deeds.Live()
                id = live and live.id or nil
            else
                local ok, _, _, _, _, _, _, _, instID = pcall(GetInstanceInfo or function() end)
                id = (ok and type(instID) == "number" and instID > 0) and instID or nil
                if not id then
                    local live = ns.Deeds.Live and ns.Deeds.Live()
                    id = live and live.id or nil
                end
            end
            return rk, id
        end
    end
    if not IsInInstance then return "world", nil end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or inside ~= true then return "world", nil end
    if kind == "party" or kind == "raid" then
        local ok2, _, _, _, _, _, _, _, id = pcall(GetInstanceInfo or function() end)
        return kind, (ok2 and type(id) == "number") and id or nil
    end
    return nil, nil
end

local function ModeFor(kind)
    local c = ns.cfg
    if not c then return "auto" end
    if kind == "party" then return c.dgRolls or "on" end
    if kind == "raid" then return c.raidRolls or "on" end
    if kind == "world" then return c.worldRolls or "auto" end
    return "off"
end

local function RefreshHUDs()
    if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
    if ns.UpdateHUD then ns.UpdateHUD() end
end

-- Display names on WoW Forever arrive as "First-Last" (UnitFullName/FullName),
-- "First Last" (C_LootHistory/CHAT_MSG_LOOT), or "First" (UnitName). Normalize
-- every display name to "First Last" and key by the first name before space/hyphen.
local function CleanName(name)
    name = Str(name)
    if not name or name == "" then return nil end
    if ns.DisplayName then
        local d = ns.DisplayName(name)
        if type(d) == "string" and d ~= "" then return d end
    end
    name = name:match("^%s*(.-)%s*$")
    local first, rest = name:match("^%s*([^%-]-)%s*%-(.*)$")
    if first and first ~= "" then
        if first:find(" ", 1, true) then return first end
        local last = rest:match("^%s*([^%-]-)%s*$")
        if last and last ~= "" then return first .. " " .. last end
        return first
    end
    return name
end

local function NormKey(name)
    if type(name) ~= "string" then return "" end
    local first = name:match("^%s*([^%s%-]+)") or name
    return first:lower()
end

local function ClassRGB(cls)
    if cls and ns.ClassColor then return ns.ClassColor(cls) end
    return 0.90, 0.86, 0.78
end

local function LookupGroupClass(key)
    if not key or key == "" then return nil end
    if groupClasses[key] then return groupClasses[key] end
    local function Check(u)
        if not (UnitExists and UnitExists(u)) then return end
        local full = CleanName((ns.FullName and ns.FullName(u)) or (UnitName and UnitName(u)))
        if not full then return end
        local k = NormKey(full)
        if k ~= "" and UnitClass then
            local _, cls = UnitClass(u)
            cls = Str(cls)
            if cls then groupClasses[k] = cls end
        end
    end
    Check("player")
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do Check("raid" .. i) end
    else
        for i = 1, 4 do Check("party" .. i) end
    end
    return groupClasses[key]
end

local function ItemIDFrom(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

local function ItemNameFrom(link)
    if type(link) ~= "string" then return "Item" end
    return link:match("%[(.-)%]") or "Item"
end

local function QualityFrom(link, id)
    if type(link) == "string" then
        local q = tonumber(link:match("|cnIQ(%d)"))
        if q then return q end
    end
    if id and C_Item and C_Item.GetItemQualityByID then
        local ok, q = pcall(C_Item.GetItemQualityByID, id)
        if ok and type(q) == "number" then return q end
    end
    local gii = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if gii and (link or id) then
        local ok, _, _, q = pcall(gii, link or id)
        if ok and type(q) == "number" then return q end
    end
    return 1
end

local function IconFrom(link, id)
    if id and C_Item and C_Item.GetItemIconByID then
        local ok, tex = pcall(C_Item.GetItemIconByID, id)
        if ok and tex then return tex end
    end
    local gii = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if gii and (link or id) then
        local ok, _, _, _, _, _, _, _, _, _, tex = pcall(gii, link or id)
        if ok and tex then return tex end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function SeedGroupPlayers(s)
    local function AddUnit(u)
        if not (UnitExists and UnitExists(u)) then return end
        local raw = (ns.FullName and ns.FullName(u)) or (UnitName and UnitName(u))
        local full = CleanName(raw)
        if not full or full == "" or full == UNKNOWNOBJECT then return end
        local cls
        if UnitClass then _, cls = UnitClass(u) end
        cls = Str(cls)
        local key = NormKey(full)
        if key ~= "" then
            if cls then groupClasses[key] = cls end
            if not s.players[key] then
                s.players[key] = { name = full, class = cls, choice = nil, roll = nil, isWinner = false }
            else
                if #full > #(s.players[key].name or "") then s.players[key].name = full end
                if cls and not s.players[key].class then s.players[key].class = cls end
            end
        end
    end
    AddUnit("player")
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do AddUnit("raid" .. i) end
    else
        for i = 1, 4 do AddUnit("party" .. i) end
    end
end

local function UpdateAutoCollapse()
    local auto = not ns.cfg or ns.cfg.rollsAutoCollapse ~= false
    if not auto then return end
    local doneSeen = 0
    for _, s in ipairs(sessions) do
        if s.done then
            doneSeen = doneSeen + 1
            if s.collapsed == nil then
                s.autoCollapsed = (doneSeen > KEEP_EXPANDED)
            end
        else
            s.autoCollapsed = false
        end
    end
end

-- A player's saved row. top, res and tied belong to /rolls (see Called items).
local function CopyPlayer(p)
    return {
        name = p.name, class = p.class, choice = p.choice, roll = p.roll,
        isWinner = p.isWinner and true or false,
        top = p.top, res = p.res, tied = p.tied,
    }
end

local function SaveSessions()
    local db = ns.db
    if not db then return end
    local out = {}
    for i, s in ipairs(sessions) do
        if i > MAX_SESSIONS then break end
        local ps = {}
        for k, p in pairs(s.players or {}) do
            ps[k] = CopyPlayer(p)
        end
        out[i] = {
            id = s.id, encKey = s.encKey, link = s.link, itemID = s.itemID,
            name = s.name, quality = s.quality, icon = s.icon,
            wallAt = s.wallAt or (time and time() or 0),
            done = s.done and true or false,
            allPassed = s.allPassed and true or false,
            winner = s.winner, wclass = s.wclass,
            collapsed = s.collapsed, autoCollapsed = s.autoCollapsed,
            called = s.called, tie = s.tie, ml = s.ml, by = s.by,
            players = ps,
        }
    end
    db.rollSessions = out
    local open = {}
    for kind, v in pairs(pins) do if v then open[kind] = v end end
    db.rollMeta = { lastInstanceID = lastInstanceID, lastRunT = lastRunT, open = open }
end

local function HydrateFromRunDrops(run)
    if not (run and type(run.drops) == "table" and #run.drops > 0) then return false end
    local now = GetTime and GetTime() or 0
    local restored = {}
    for i = #run.drops, 1, -1 do
        if #restored >= MAX_SESSIONS then break end
        local d = run.drops[i]
        if type(d) == "table" and (d.item or d.winner or d.all) then
            seq = seq + 1
            local link = Str(d.item)
            local id = ItemIDFrom(link)
            local s = {
                id = seq,
                link = link,
                itemID = id,
                name = ItemNameFrom(link),
                quality = type(d.q) == "number" and d.q or QualityFrom(link, id),
                icon = IconFrom(link, id),
                started = now,
                wallAt = run.t or (time and time() or 0),
                done = true,
                allPassed = (not d.winner) and true or false,
                finishedAt = now,
                winner = d.winner and CleanName(d.winner) or nil,
                wclass = Str(d.wclass),
                players = {},
            }
            local wkey = s.winner and NormKey(s.winner) or nil
            for _, entry in ipairs(d.all or {}) do
                if type(entry) == "string" then
                    local nm, cls, rl, ch = entry:match("^([^;]*);([^;]*);([^;]*);([^;]*)$")
                    if nm and nm ~= "" then
                        local cname = CleanName(nm) or nm
                        local key = NormKey(cname)
                        local isW = (wkey and key == wkey) and true or false
                        if cls and cls ~= "" then groupClasses[key] = cls end
                        s.players[key] = {
                            name = cname,
                            class = (cls and cls ~= "") and cls or groupClasses[key],
                            choice = (ch and ch ~= "") and ch or nil,
                            roll = tonumber(rl),
                            isWinner = isW,
                        }
                        if isW then
                            s.winner = cname
                            s.wclass = s.players[key].class or s.wclass
                        end
                    end
                end
            end
            if wkey and not s.players[wkey] then
                s.players[wkey] = {
                    name = s.winner, class = s.wclass,
                    choice = d.wkind, roll = type(d.wroll) == "number" and d.wroll or nil,
                    isWinner = true,
                }
            end
            restored[#restored + 1] = s
        end
    end
    if #restored > 0 then
        sessions = restored
        UpdateAutoCollapse()
        return true
    end
    return false
end

local function RestoreSessions()
    local db = ns.db
    if not db then return end
    local meta = type(db.rollMeta) == "table" and db.rollMeta or nil
    if meta then
        lastInstanceID = meta.lastInstanceID or lastInstanceID
        lastRunT = meta.lastRunT or lastRunT
        for kind, v in pairs(type(meta.open) == "table" and meta.open or {}) do
            if (v == true or v == "auto") and pins[kind] == nil then pins[kind] = v end
        end
    end
    local saved = type(db.rollSessions) == "table" and db.rollSessions or nil
    local run = db.run
    local runChanged = run and run.t and lastRunT and lastRunT ~= run.t
    if saved and #saved > 0 and not runChanged then
        local restored = {}
        local nowT = time and time() or 0
        for i = 1, math.min(#saved, MAX_SESSIONS) do
            local s = saved[i]
            if type(s) == "table" then
                seq = math.max(seq, tonumber(s.id) or 0)
                local ps = {}
                for k, p in pairs(type(s.players) == "table" and s.players or {}) do
                    if type(p) == "table" then
                        ps[k] = CopyPlayer(p)
                        if p.class and p.class ~= "" then groupClasses[k] = p.class end
                    end
                end
                local staleActive = (not s.done) and s.wallAt and (nowT - s.wallAt > (s.called and 120 or 300))
                restored[#restored + 1] = {
                    id = s.id or (seq + 1), encKey = s.encKey, link = s.link, itemID = s.itemID,
                    name = s.name or ItemNameFrom(s.link),
                    quality = s.quality or QualityFrom(s.link, s.itemID),
                    icon = s.icon or IconFrom(s.link, s.itemID),
                    started = GetTime and GetTime() or 0,
                    wallAt = s.wallAt,
                    done = (s.done or staleActive) and true or false,
                    allPassed = s.allPassed and true or false,
                    winner = s.winner, wclass = s.wclass,
                    collapsed = s.collapsed, autoCollapsed = s.autoCollapsed,
                    called = s.called, tie = s.tie, ml = s.ml, by = s.by,
                    players = ps,
                }
            end
        end
        if #restored > 0 then
            sessions = restored
            local top = sessions[1]
            if top.called and not top.done and top.itemID then   -- a /reload mid-roll
                call = { id = top.itemID, link = top.link, by = top.by, at = top.started, s = top }
            end
            if run and run.t then lastRunT = run.t end
            UpdateAutoCollapse()
            -- If a drop finished into db.run.drops that wasn't in db.rollSessions, rebuild
            -- (/rolls are never in run.drops: they're not counted, and kept)
            local calls = {}
            for _, s in ipairs(sessions) do if s.called then calls[#calls + 1] = s end end
            if run and type(run.drops) == "table" and #run.drops > #sessions - #calls then
                HydrateFromRunDrops(run)
                for i = #calls, 1, -1 do table.insert(sessions, 1, calls[i]) end
                while #sessions > MAX_SESSIONS do table.remove(sessions) end
                UpdateAutoCollapse()
                SaveSessions()
            end
            return
        end
    end
    -- Fallback/upgrade recovery: rebuild from db.run.drops so reloads never wipe Who Rolled What
    if run and HydrateFromRunDrops(run) then
        lastInstanceID = run.id or lastInstanceID
        lastRunT = run.t or lastRunT
        SaveSessions()
    end
end
ns.OnBind(RestoreSessions)

local function IsCollapsed(s)
    if s.collapsed ~= nil then return s.collapsed end
    return s.autoCollapsed and true or false
end

local function NewSession(opts)
    seq = seq + 1
    local link = opts.link
    local id = opts.itemID or ItemIDFrom(link)
    local name = opts.name or ItemNameFrom(link)
    local s = {
        id = seq,
        rollID = opts.rollID,
        encKey = opts.encKey,
        link = link,
        itemID = id,
        name = name,
        quality = opts.quality or QualityFrom(link, id),
        icon = opts.icon or IconFrom(link, id),
        started = GetTime and GetTime() or 0,
        wallAt = time and time() or 0,
        endsAt = opts.endsAt,
        done = opts.done and true or false,
        allPassed = opts.allPassed and true or false,
        finishedAt = opts.finishedAt,
        winner = opts.winner and CleanName(opts.winner) or nil,
        wclass = opts.wclass,
        called = opts.called, ml = opts.ml, by = opts.by,
        players = {},
    }
    if not s.done and not s.called then SeedGroupPlayers(s) end
    table.insert(sessions, 1, s)
    while #sessions > MAX_SESSIONS do table.remove(sessions) end
    UpdateAutoCollapse()
    SaveSessions()
    return s
end

-- Items called for /rolls keep to themselves: the game's own rolls never land on one.
local function SameItem(s, id, link)
    if s.called then return false end
    return (id and s.itemID == id) or (link and s.link == link)
end

-- Match a START_LOOT_ROLL event: never collide with a session that already owns
-- a different rollID (e.g. two identical Scourgestones rolling simultaneously).
local function FindSessionForStartRoll(rollID, id, link)
    if rollID then
        for _, s in ipairs(sessions) do if s.rollID == rollID then return s end end
    end
    if id or link then
        for i = #sessions, 1, -1 do
            local s = sessions[i]
            if SameItem(s, id, link) and not s.done and not s.rollID then
                return s
            end
        end
    end
    return nil
end

-- Match a C_LootHistory drop: exact encKey first, else oldest unmatched session
-- for that item (FIFO order so concurrent identical items bind cleanly).
local function FindSessionForDrop(encKey, id, link, done)
    if encKey then
        for _, s in ipairs(sessions) do if s.encKey == encKey then return s end end
    end
    if id or link then
        for i = #sessions, 1, -1 do
            local s = sessions[i]
            if SameItem(s, id, link) and not s.encKey and not s.done then
                return s
            end
        end
        if done then
            for i = #sessions, 1, -1 do
                local s = sessions[i]
                if SameItem(s, id, link) and not s.encKey then
                    return s
                end
            end
        end
    end
    return nil
end

-- Match a CHAT_MSG_LOOT roll line without letting delayed post-combat chat
-- overwrite a newer drop of the same item.
local function FindSessionForChat(id, link, whoKey, choice, roll, won, allPass)
    local now = GetTime and GetTime() or 0
    -- 1. If this exact (player, roll) or winner already exists on a recent session
    --    for the same item, it's a delayed chat echo of an already-ingested drop.
    if whoKey and roll then
        for _, s in ipairs(sessions) do
            if SameItem(s, id, link) and (now - (s.finishedAt or s.started or 0)) <= 180 then
                local p = s.players[whoKey]
                if p and p.roll == roll then return s, true end
            end
        end
    end
    if won and whoKey then
        for _, s in ipairs(sessions) do
            if SameItem(s, id, link) and s.done and s.winner and NormKey(s.winner) == whoKey
                and (now - (s.finishedAt or s.started or 0)) <= 180 then
                return s, true
            end
        end
    end
    if allPass then
        for _, s in ipairs(sessions) do
            if SameItem(s, id, link) and s.done and s.allPassed
                and (now - (s.finishedAt or s.started or 0)) <= 180 then
                return s, true
            end
        end
    end
    -- 2. Otherwise match oldest active session for this item whose player slot
    --    doesn't conflict with this event.
    if won and whoKey then
        for i = #sessions, 1, -1 do
            local s = sessions[i]
            if SameItem(s, id, link) and not s.done then
                local p = s.players[whoKey]
                if p and (p.roll or p.choice) then return s, false end
            end
        end
    end
    for i = #sessions, 1, -1 do
        local s = sessions[i]
        if SameItem(s, id, link) and not s.done then
            local p = whoKey and s.players[whoKey] or nil
            if roll then
                if not p or not p.roll or p.roll == roll then return s, false end
            elseif choice then
                if not p or not p.choice then return s, false end
            else
                return s, false
            end
        end
    end
    -- 3. If C_LootHistory is active and a recently finished drop of this item
    --    exists with an encKey, treat late chat lines as echoes rather than
    --    spawning phantom sessions.
    if seenLootHistory then
        for _, s in ipairs(sessions) do
            if SameItem(s, id, link) and s.done and s.encKey
                and (now - (s.finishedAt or s.started or 0)) <= 180 then
                return s, true
            end
        end
    end
    return nil, false
end

local function PutPlayer(s, name, class, choice, roll, isWinner)
    name = CleanName(name)
    if not name or name == "" then return end
    local key = NormKey(name)
    if key == "" then return end
    local cls = Str(class) or LookupGroupClass(key)
    if cls then groupClasses[key] = cls end
    local p = s.players[key]
    if not p then
        p = { name = name, class = cls }
        s.players[key] = p
    else
        -- Prefer full clean name ("First Last") over short first name
        if #name > #(p.name or "") then p.name = name end
        if cls then p.class = cls end
    end
    if choice then p.choice = choice end
    if type(roll) == "number" then p.roll = roll end
    if isWinner then
        p.isWinner = true
        s.winner = p.name
        s.wclass = p.class or s.wclass
    end
end

local function PendingCount(s)
    local n = 0
    for _, p in pairs(s.players) do
        if not p.choice then n = n + 1 end
    end
    return n
end

function HR.ActiveCount()
    local n = 0
    for _, s in ipairs(sessions) do if not s.done then n = n + 1 end end
    return n
end

function HR.Sessions()
    return sessions
end

function HR.Clear()
    sessions = {}
    scrollOff, maxScrollOff = 0, 0
    SaveSessions()
    HR.Render()
    RefreshHUDs()
end

-- Why it doesn't open by itself here (3.12.0): you're farming, inside or between
-- runs, or you're alone in a dungeon and nobody else can roll. Never in a raid.
local function Quiet(kind)
    if kind ~= "party" and kind ~= "world" then return nil end
    if ns.Farm and ns.Farm.On() then return "farm" end
    if kind == "party" and IsInGroup then
        local ok, grouped = pcall(IsInGroup)
        if ok and not (Secret and Secret(grouped)) and not grouped then return "alone" end
    end
end

-- Kept shut, unless you opened it. When the reason is over it waits for the
-- next run, roll or door, so it never pops up at that moment. A group that
-- leaves you doesn't take away the rolls you're looking at; a farm does.
local function Hushed(kind)
    local why = Quiet(kind)
    if not why then return muted[kind] end
    if why == "alone" and shownFor == kind then return false end
    if why == "farm" or (GetTime and GetTime() or 0) >= settleAt then
        muted[kind] = true
        if pins[kind] == "auto" then
            pins[kind] = nil
            SaveSessions()
        end
    end
    return true
end

-- Opened or closed by hand. A farm is one place, inside and between its runs.
local function PinByHand(kind, open)
    pins[kind] = open
    if Quiet(kind) == "farm" then
        local other = kind == "party" and "world" or "party"
        if open then pins[other] = true elseif pins[other] then pins[other] = nil end
    end
end

-- Called when Deeds opens a brand-new dungeon run (never on spirit-run resume).
function HR.OnNewRun(kind)
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
    sessions = {}
    scrollOff, maxScrollOff = 0, 0
    seenLootHistory = false
    groupClasses = {}
    lastRunT = live and live.t or nil
    lastInstanceID = live and live.id or lastInstanceID
    kind = kind or "party"
    newRunPin = ModeFor(kind) == "auto"
    muted[kind] = nil
    if Quiet(kind) then shownFor = nil end
    if not (pins[kind] == true and Quiet(kind)) then pins[kind] = newRunPin and "auto" or nil end
    SaveSessions()
    HR.Relayout()
end

local function ShouldShow()
    local kind = InstanceKind()
    if not kind then return false end
    if pins[kind] ~= true and Hushed(kind) then return false end
    local mode, pin = ModeFor(kind), pins[kind]
    if pin == "auto" and mode ~= "auto" then pin = nil end   -- turned off since
    if pin ~= nil then return pin and true end
    if mode == "off" then return false end
    if mode == "on" then return true end
    -- "auto": a roll opens it (HR.Relayout then keeps it open)
    for _, s in ipairs(sessions) do
        if not s.done then return true end
    end
    return false
end

function HR.IsShown()
    return frame and frame:IsShown() and true or false
end

local function WakeForAutoRoll(kind)
    kind = kind or InstanceKind()
    if not kind or Quiet(kind) then return end
    muted[kind] = nil
    if ModeFor(kind) == "auto" and pins[kind] == false then pins[kind] = nil end
end

function HR.Toggle()
    local kind = InstanceKind()
    if not kind then return end
    PinByHand(kind, not HR.IsShown())
    SaveSessions()
    HR.Relayout()
    RefreshHUDs()
end

function HR.TourSet(open)
    local kind = InstanceKind()
    if kind then
        if open then
            pins[kind] = true
        elseif pins[kind] then
            pins[kind], shownFor = nil, nil
        end
    end
    HR.Relayout()
    RefreshHUDs()
end

function HR.SetMode(kind, mode)
    if not ns.cfg then return end
    if kind == "party" then ns.cfg.dgRolls = mode
    elseif kind == "raid" then ns.cfg.raidRolls = mode
    else ns.cfg.worldRolls = mode end
    -- picking Auto while it's up doesn't close it
    local here = kind == InstanceKind()
    muted[kind] = nil
    if here and mode ~= "off" and Quiet(kind) and (mode == "on" or HR.IsShown()) then PinByHand(kind, true)
    else pins[kind] = mode == "auto" and here and HR.IsShown() and "auto" or nil end
    SaveSessions()
    HR.Relayout()
    RefreshHUDs()
end

---------------------------------------------------------------------------
-- Events: START_LOOT_ROLL, C_LootHistory, CHAT_MSG_LOOT
---------------------------------------------------------------------------

local function OnStartRoll(rollID, rollTime)
    local kind = InstanceKind()
    if not kind or (Secret and Secret(rollID)) or type(rollID) ~= "number" then return end
    local link
    if GetLootRollItemLink then
        local okL, rawL = pcall(GetLootRollItemLink, rollID)
        if okL then link = Str(rawL) end
    end
    local tex, name, quality
    if GetLootRollItemInfo then
        local ok, t, n, _, q = pcall(GetLootRollItemInfo, rollID)
        if ok then tex, name, quality = t, Str(n), type(q) == "number" and q or nil end
    end
    local secs = (type(rollTime) == "number" and rollTime > 0) and (rollTime / 1000) or 60
    local endsAt = (GetTime and GetTime() or 0) + secs
    local id = ItemIDFrom(link)
    local s = FindSessionForStartRoll(rollID, id, link)
    if not s then
        s = NewSession({ rollID = rollID, link = link, itemID = id, name = name, quality = quality, icon = tex, endsAt = endsAt })
        WakeForAutoRoll(kind)
    else
        s.rollID = rollID
        s.endsAt = endsAt
        if link then s.link = link end
        if name then s.name = name end
        if quality then s.quality = quality end
        if tex then s.icon = tex end
        SaveSessions()
    end
    HR.Relayout()
    RefreshHUDs()
end

local function IngestDrop(encounterID, dropID, drop)
    if type(drop) ~= "table" or (Secret and Secret(drop)) then return end
    seenLootHistory = true
    local encKey = encounterID .. ":" .. dropID
    local link = Str(drop.itemHyperlink)
    local id = ItemIDFrom(link)
    local isDone = (drop.winner ~= nil or drop.allPassed == true)
    local s = FindSessionForDrop(encKey, id, link, isDone)
    if not s then
        s = NewSession({
            encKey = encKey, link = link, itemID = id, done = isDone,
            allPassed = drop.allPassed and true or false,
            finishedAt = isDone and (GetTime and GetTime() or 0) or nil,
            endsAt = not isDone and ((GetTime and GetTime() or 0) + 60) or nil,
        })
        if not isDone then WakeForAutoRoll(InstanceKind()) end
    else
        s.encKey = encKey
        if link and not s.link then
            s.link = link
            s.itemID = s.itemID or id
            s.name = ItemNameFrom(link)
            s.quality = QualityFrom(link, s.itemID)
            s.icon = IconFrom(link, s.itemID)
        end
    end
    for _, r in ipairs(drop.rollInfos or {}) do
        if type(r) == "table" and not (Secret and Secret(r.playerName)) then
            local pname = Str(r.playerName)
            if not pname and r.isSelf then
                pname = ns.myFull or ns.myName or (UnitName and UnitName("player"))
            end
            local cls = Str(r.playerClass)
            if not cls and r.isSelf and UnitClass then _, cls = UnitClass("player") end
            local ch = NEED_STATE[r.state]
            local rl = type(r.roll) == "number" and r.roll or nil
            PutPlayer(s, pname, cls, ch, rl, r.isWinner and true or false)
        end
    end
    if type(drop.winner) == "table" and not (Secret and Secret(drop.winner.playerName)) then
        local w = drop.winner
        local wname = Str(w.playerName) or (w.isSelf and (ns.myFull or ns.myName))
        PutPlayer(s, wname, Str(w.playerClass), NEED_STATE[w.state], type(w.roll) == "number" and w.roll or nil, true)
    end
    if isDone then
        if not s.done then
            s.done = true
            s.allPassed = drop.allPassed and true or false
            s.finishedAt = GetTime and GetTime() or 0
            UpdateAutoCollapse()
        end
    end
    SaveSessions()
end

local function OnLootHistoryDrop(encounterID, dropID)
    if not InstanceKind() then return end
    local H = C_LootHistory
    if not (H and H.GetSortedInfoForDrop) then return end
    if (Secret and (Secret(encounterID) or Secret(dropID))) then return end
    if type(encounterID) ~= "number" or type(dropID) ~= "number" then return end
    local ok, drop = pcall(H.GetSortedInfoForDrop, encounterID, dropID)
    if not ok or type(drop) ~= "table" then return end
    IngestDrop(encounterID, dropID, drop)
    HR.Relayout()
    RefreshHUDs()
end

local function PatternFromGlobal(fmt)
    if type(fmt) ~= "string" then return nil end
    local p = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. p:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
end

local PATS
local function EnsurePatterns()
    if PATS then return PATS end
    PATS = {
        needSel = PatternFromGlobal(LOOT_ROLL_NEED or "%s has selected Need for: %s"),
        greedSel = PatternFromGlobal(LOOT_ROLL_GREED or "%s has selected Greed for: %s"),
        passSel = PatternFromGlobal(LOOT_ROLL_PASSED or "%s passed on: %s"),
        passAuto = PatternFromGlobal(LOOT_ROLL_PASSED_AUTO or "%s automatically passed on: %s because he cannot loot that item."),
        needSelf = PatternFromGlobal(LOOT_ROLL_NEED_SELF or "You have selected Need for: %s"),
        greedSelf = PatternFromGlobal(LOOT_ROLL_GREED_SELF or "You have selected Greed for: %s"),
        passSelf = PatternFromGlobal(LOOT_ROLL_PASSED_SELF or "You passed on: %s"),
        needRoll = PatternFromGlobal(LOOT_ROLL_ROLLED_NEED or "Need Roll - %d for %s by %s"),
        greedRoll = PatternFromGlobal(LOOT_ROLL_ROLLED_GREED or "Greed Roll - %d for %s by %s"),
        won = PatternFromGlobal(LOOT_ROLL_WON or "%s won: %s"),
        wonSelf = PatternFromGlobal(LOOT_ROLL_WON_YOU or "You won: %s"),
        allPass = PatternFromGlobal(LOOT_ROLL_ALL_PASSED or "Everyone passed on: %s"),
    }
    return PATS
end

local function TouchChatRoll(link, who, choice, roll, won, allPass)
    local id = ItemIDFrom(link)
    if not id then return end
    local whoKey = who and NormKey(who) or nil
    local s, isEcho = FindSessionForChat(id, link, whoKey, choice, roll, won, allPass)
    if isEcho then return end
    if not s then
        s = NewSession({ link = link, itemID = id, done = (won or allPass) and true or false,
            allPassed = allPass and true or false,
            finishedAt = (won or allPass) and (GetTime and GetTime() or 0) or nil,
            endsAt = not (won or allPass) and ((GetTime and GetTime() or 0) + 60) or nil })
        if not (won or allPass) then WakeForAutoRoll(InstanceKind()) end
    end
    if who then
        local me = ns.myFull or ns.myName or (UnitName and UnitName("player"))
        local cls
        if NormKey(who) == NormKey(me or "") and UnitClass then _, cls = UnitClass("player") end
        PutPlayer(s, who, cls, choice, roll, won)
    end
    if won or allPass then
        s.done = true
        if allPass then s.allPassed = true end
        s.finishedAt = s.finishedAt or (GetTime and GetTime() or 0)
        UpdateAutoCollapse()
    end
    SaveSessions()
    HR.Relayout()
    RefreshHUDs()
end

local function OnChatLoot(text)
    if not InstanceKind() then return end
    text = Str(text)
    if not text or not text:find("|Hitem:", 1, true) then return end
    local P = EnsurePatterns()
    local me = ns.myFull or ns.myName or (UnitName and UnitName("player")) or "You"
    local a, b, c
    if P.needRoll then
        a, b, c = text:match(P.needRoll)
        if a and b and c then TouchChatRoll(b, c, "need", tonumber(a), false, false) return end
    end
    if P.greedRoll then
        a, b, c = text:match(P.greedRoll)
        if a and b and c then TouchChatRoll(b, c, "greed", tonumber(a), false, false) return end
    end
    if P.wonSelf then
        a = text:match(P.wonSelf)
        if a then TouchChatRoll(a, me, nil, nil, true, false) return end
    end
    if P.won then
        a, b = text:match(P.won)
        if a and b then TouchChatRoll(b, a, nil, nil, true, false) return end
    end
    if P.allPass then
        a = text:match(P.allPass)
        if a then TouchChatRoll(a, nil, nil, nil, false, true) return end
    end
    if P.needSelf then a = text:match(P.needSelf) if a then TouchChatRoll(a, me, "need", nil, false, false) return end end
    if P.greedSelf then a = text:match(P.greedSelf) if a then TouchChatRoll(a, me, "greed", nil, false, false) return end end
    if P.passSelf then a = text:match(P.passSelf) if a then TouchChatRoll(a, me, "pass", nil, false, false) return end end
    if P.needSel then a, b = text:match(P.needSel) if a and b then TouchChatRoll(b, a, "need", nil, false, false) return end end
    if P.greedSel then a, b = text:match(P.greedSel) if a and b then TouchChatRoll(b, a, "greed", nil, false, false) return end end
    if P.passAuto then a, b = text:match(P.passAuto) if a and b then TouchChatRoll(b, a, "pass", nil, false, false) return end end
    if P.passSel then a, b = text:match(P.passSel) if a and b then TouchChatRoll(b, a, "pass", nil, false, false) return end end
end

---------------------------------------------------------------------------
-- Called items (3.10.6): /rolls for an item someone hands out. The leader, an
-- assistant or the master looter links one item in group chat; nothing shows
-- until someone in the group rolls, so a passing link or a casual /roll does
-- nothing. It's over when the item is handed out, another item is linked, or
-- nobody rolls for CALL_QUIET. The first roll counts; a tie's next rolls break
-- it. Only the game's own loot line names a winner, never the numbers.
-- The client hides all of these chat lines during chat lockdown (boss fights,
-- battlegrounds): then nothing is heard, and nothing happens.
---------------------------------------------------------------------------
local CALL_QUIET, AWARD_WAIT = 60, 600

local function Yes(fn, ...)
    if not fn then return false end
    local ok, v = pcall(fn, ...)
    return ok and not (Secret and Secret(v)) and v and true or false
end

-- The group member behind a chat name: unit, "First Last", class. A first name
-- on its own counts only when a single member has it.
local function Member(name)
    name = CleanName(name)
    if not name or not Yes(IsInGroup) then return nil end
    local want, first = name:lower(), NormKey(name)
    local hit, hits = nil, 0
    local raid = Yes(IsInRaid)
    for i = raid and 1 or 0, raid and 40 or 4 do
        local u = raid and ("raid" .. i) or (i == 0 and "player" or "party" .. i)
        if Yes(UnitExists, u) then
            local full = CleanName((ns.FullName and ns.FullName(u)) or (UnitName and UnitName(u)))
            if full then
                if full:lower() == want then hit, hits = { u, full }, 1 break end
                if NormKey(full) == first and not (full:find(" ", 1, true) and name:find(" ", 1, true)) then
                    hit, hits = { u, #full > #name and full or name }, hits + 1
                end
            end
        end
    end
    if hits ~= 1 then return nil end
    local cls
    if UnitClass then _, cls = UnitClass(hit[1]) end
    return hit[1], hit[2], Str(cls)
end

-- The master looter's unit, or nil when the group isn't on master loot.
local function MasterLooter()
    local f = C_PartyInfo and C_PartyInfo.GetLootMethod
    if not f then return nil end
    local ok, method, party, raid = pcall(f)
    if not ok or (Secret and (Secret(method) or Secret(party) or Secret(raid))) then return nil end
    if method ~= ((Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2) then return nil end
    if type(raid) == "number" and raid > 0 then return "raid" .. raid end
    if type(party) == "number" then return party == 0 and "player" or "party" .. party end
    return nil
end

local function IsMasterLooter(unit)
    local ml = MasterLooter()
    return ml ~= nil and (ml == unit or Yes(UnitIsUnit, ml, unit))
end

local function EndCall()
    local s = call and call.s
    call = nil
    if s and not s.done then
        s.done = true
        s.finishedAt = GetTime and GetTime() or 0
        UpdateAutoCollapse()
        SaveSessions()
        return true
    end
end

local function ExpireCall()
    if call and (GetTime and GetTime() or 0) - call.at > CALL_QUIET then return EndCall() end
end

-- Who leads, and whether it's a tie: s.tie is the tied number while someone has
-- still to roll again, p.tied marks everyone in it. Returns the one who leads.
local function Settle(s)
    local lead, best = {}, nil
    local function Rank(p) return p.top == 100 and 1000 or p.top end
    for _, p in pairs(s.players) do
        p.tied = nil
        if p.top and p.roll then
            local v = Rank(p) * 1000 + p.roll
            if not best or v > best then lead, best = { p }, v
            elseif v == best then lead[#lead + 1] = p end
        end
    end
    s.tie = nil
    local depth = 1
    while #lead > 1 do
        local nxt, high = {}, nil
        for _, p in ipairs(lead) do
            local r = p.res and p.res[depth]
            if not r then
                s.tie = p.roll
                for _, q in ipairs(lead) do q.tied = true end
                return nil
            end
            if not high or r > high then nxt, high = { p }, r
            elseif r == high then nxt[#nxt + 1] = p end
        end
        lead, depth = nxt, depth + 1
    end
    return lead[1], depth
end

-- Into the run's record (Deeds.OnCall): everyone's roll, the leading one first.
local CalledBefore
local function Record(s)
    if not (ns.Deeds and ns.Deeds.OnCall) then return end
    local list, e = {}, { t = s.wallAt, item = s.link, q = s.quality, winner = s.winner, wclass = s.wclass, all = {} }
    for _, p in pairs(s.players) do list[#list + 1] = p end
    table.sort(list, CalledBefore)
    for i, p in ipairs(list) do
        e.all[i] = table.concat({ p.name, p.class or "", p.roll or "", p.top or "", table.concat(p.res or {}, ",") }, ";")
        if ns.IsMe(p.name) then
            e.roll = p.roll
            e.me = p.isWinner or nil
        end
    end
    e.n = #list
    pcall(ns.Deeds.OnCall, e)
end

local GROUP_CHAT = {
    CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true, CHAT_MSG_RAID = true, CHAT_MSG_RAID_LEADER = true,
    CHAT_MSG_RAID_WARNING = true, CHAT_MSG_INSTANCE_CHAT = true, CHAT_MSG_INSTANCE_CHAT_LEADER = true,
}

local function OnGroupChat(text, sender)
    text = Str(text)
    if not text or not text:find("|Hitem:", 1, true) or not InstanceKind() then return end
    local id
    for one in text:gmatch("|Hitem:(%d+)") do
        if id and id ~= one then return end      -- a list of the loot, not a call
        id = one
    end
    id = tonumber(id)
    if not id then return end
    local unit, name = Member(sender)
    if not unit or not (Yes(UnitIsGroupLeader, unit) or Yes(UnitIsGroupAssistant, unit) or IsMasterLooter(unit)) then return end
    ExpireCall()
    local now = GetTime and GetTime() or 0
    if call and call.id == id then               -- "last call for [it]"
        call.at = now
        return
    end
    local ended = EndCall()
    call = { id = id, at = now, by = name,
        link = text:match("|c[^|]*|Hitem:[^|]*|h%[[^%]]*%]|h|r") or text:match("|Hitem:[^|]*|h%[[^%]]*%]|h") }
    if ended then
        HR.Relayout()
        RefreshHUDs()
    end
end

local ROLL_LINE, GOT_LINES
local function OnSystemRoll(text)
    if not call then return end
    text = Str(text)
    if not text or not InstanceKind() then return end
    ROLL_LINE = ROLL_LINE or PatternFromGlobal(RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)")
    local who, roll, low, top = text:match(ROLL_LINE)
    roll, low, top = tonumber(roll), tonumber(low), tonumber(top)
    if not who or not roll or low ~= 1 or not top or top < 2 or top > 999 then return end
    if ExpireCall() then
        HR.Relayout()
        RefreshHUDs()
    end
    if not call then return end
    local unit, name, cls = Member(who)
    if not unit then return end
    local now = GetTime and GetTime() or 0
    local s = call.s
    if s then                                     -- cleared since: start over
        local kept
        for _, x in ipairs(sessions) do if x == s then kept = true break end end
        if not kept then s = nil end
    end
    if not s then
        s = NewSession({ link = call.link, itemID = call.id, called = true, by = call.by,
            ml = MasterLooter() and true or nil })
        call.s = s
        WakeForAutoRoll(InstanceKind())
    end
    local key = name:lower()
    local p = s.players[key]
    if not p then
        s.players[key] = { name = name, class = cls, top = top, roll = roll, isWinner = false }
    elseif p.tied and top == p.top then
        -- whoever is waited for: not someone who has already rolled this tie off
        local least
        for _, q in pairs(s.players) do
            if q.tied then least = math.min(least or 99, q.res and #q.res or 0) end
        end
        if (p.res and #p.res or 0) > least then return end
        p.res = p.res or {}
        p.res[#p.res + 1] = roll
    else
        return                                    -- a second roll doesn't count
    end
    call.at = now
    Settle(s)
    Record(s)
    SaveSessions()
    HR.Relayout()
    RefreshHUDs()
end

-- "X receives loot: [item]." On master loot that's the item being handed out.
-- On other loot it's another copy from a corpse (a called item changes hands by
-- trade, which the game doesn't announce), so it says nothing about the rolls.
-- One nobody rolled for goes to the run's record only.
local function Given(id, who, now)
    local ml = MasterLooter()
    if not ml or not (ns.Deeds and ns.Deeds.OnCall) then return end
    local unit, name, cls = Member(who.name)
    local q = QualityFrom(who.link, id)
    local least = GetLootThreshold and tonumber((GetLootThreshold())) or 2
    if not unit or not q or q < least then return end
    local keeps = not IsMasterLooter(unit)
    pcall(ns.Deeds.OnCall, { t = time and time() or 0, item = who.link, q = q, n = 0, all = {},
        winner = keeps and name or nil, wclass = keeps and cls or nil, me = keeps and ns.IsMe(name) or nil })
end

local function OnAward(text)
    text = Str(text)
    local id = text and ItemIDFrom(text)
    if not id then return end
    local now, s = GetTime and GetTime() or 0, nil
    for _, x in ipairs(sessions) do
        if x.called and x.ml and x.itemID == id and not x.winner
            and now - (x.finishedAt or x.started or 0) <= AWARD_WAIT then s = x break end
    end
    GOT_LINES = GOT_LINES or {
        PatternFromGlobal(LOOT_ITEM or "%s receives loot: %s."),
        PatternFromGlobal(LOOT_ITEM_WHILE_PLAYER_INELIGIBLE),
    }
    local who
    for i = 1, 2 do
        if not who and GOT_LINES[i] then who = text:match(GOT_LINES[i]) end
    end
    if not who and text:match(PatternFromGlobal(LOOT_ITEM_SELF or "You receive loot: %s")) then
        who = (ns.FullName and ns.FullName("player")) or (UnitName and UnitName("player"))
    end
    if not s then
        local link = text:match("|c[^|]*|Hitem:[^|]*|h%[[^%]]*%]|h|r") or text:match("|Hitem:[^|]*|h%[[^%]]*%]|h")
        if who and link then Given(id, { name = who, link = link }, now) end
        return
    end
    local unit, name = Member(who)
    local p = unit and s.players[name:lower()]
    if not p then return end
    -- the master looter may take it first and trade it on: theirs only if they lead
    if IsMasterLooter(unit) and Settle(s) ~= p then return end
    p.isWinner = true
    s.winner, s.wclass, s.tie = p.name, p.class, nil
    for _, q in pairs(s.players) do q.tied = nil end
    if call and call.s == s then call = nil end
    s.done = true
    s.finishedAt = now
    Record(s)
    UpdateAutoCollapse()
    SaveSessions()
    HR.Relayout()
    RefreshHUDs()
end

local function OnZoneCheck()
    local kind, id = InstanceKind()
    local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
    local sameRun = (live and live.t and lastRunT and live.t == lastRunT) or false
    if (kind == "party" or kind == "raid") and id and lastInstanceID and id ~= lastInstanceID and not sameRun then
        sessions = {}
        scrollOff, maxScrollOff = 0, 0
        if not newRunPin and not (pins[kind] == true and Quiet(kind)) then pins[kind] = nil end
        seenLootHistory = false
        groupClasses = {}
        lastRunT = live and live.t or nil
        SaveSessions()
    end
    if lastContext and kind ~= lastContext then
        -- open is kept for when you're back; closed was for that visit
        if pins[lastContext] == false then pins[lastContext] = nil end
        muted = {}
        HR.HideTip()
    end
    if kind == "party" or kind == "raid" then
        newRunPin = false
        if live and live.t then lastRunT = live.t end
    end
    lastContext = kind or lastContext
    if (kind == "party" or kind == "raid") and id then lastInstanceID = id end
    if not kind then HR.HideTip() end
    HR.Relayout()
    -- and once the overlays have changed over
    if C_Timer and C_Timer.After then C_Timer.After(0, HR.Relayout) end
end

---------------------------------------------------------------------------
-- UI Frame & Rendering (Who Rolled What)
---------------------------------------------------------------------------

-- Rolls on 1-100 first, then the other ranges, highest first.
function CalledBefore(a, b)
    if a.isWinner ~= b.isWinner then return a.isWinner end
    local ta, tb = a.top == 100 and 1000 or a.top or 0, b.top == 100 and 1000 or b.top or 0
    if ta ~= tb then return ta > tb end
    if a.roll ~= b.roll then return (a.roll or -1) > (b.roll or -1) end
    for i = 1, math.max(a.res and #a.res or 0, b.res and #b.res or 0) do
        local ra, rb = a.res and a.res[i] or -1, b.res and b.res[i] or -1
        if ra ~= rb then return ra > rb end
    end
    return (a.name or "") < (b.name or "")
end

-- What a called item says beside its name while nobody is known to have it.
local function CalledStatus(s)
    if s.tie then return "Tied at " .. s.tie end
    local n = 0
    for _ in pairs(s.players) do n = n + 1 end
    return n .. (n == 1 and " roll" or " rolls")
end

local function SortedPlayers(s)
    local out = {}
    for _, p in pairs(s.players) do out[#out + 1] = p end
    if s.called then
        table.sort(out, CalledBefore)
        return out
    end
    table.sort(out, function(a, b)
        if a.isWinner ~= b.isWinner then return a.isWinner end
        local oa = CHOICE_ORDER[a.choice or "pending"] or 5
        local ob = CHOICE_ORDER[b.choice or "pending"] or 5
        if oa ~= ob then return oa < ob end
        local ra, rb = a.roll or -1, b.roll or -1
        if ra ~= rb then return ra > rb end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

local function ApplyCombatFade()
    if not frame or not frame:IsShown() then return end
    local fade = (not ns.cfg or ns.cfg.rollsCombatFade ~= false)
    local inC = InCombatLockdown and InCombatLockdown()
    local want = (fade and inC and not frame.hovering and not frame.sizing and not (frame.IsMouseOver and frame:IsMouseOver())) and 0.55 or 1
    if math.abs((frame:GetAlpha() or 1) - want) > 0.02 then frame:SetAlpha(want) end
end

local function CloseByHand()
    local kind = InstanceKind()
    if kind then PinByHand(kind, false) end
    SaveSessions()
    if frame then frame:Hide() end
    shownFor = nil
    RefreshHUDs()
end

local function OpenRollsMenu(owner)
    if not ns.Menu then return end
    local kind = InstanceKind() or "world"
    local where = kind == "raid" and "raids" or (kind == "party" and "dungeons" or "open world")
    ns.Menu(owner, "Who Rolled What", {
        { text = "Auto-show on rolls", checked = function() return ModeFor(kind) == "auto" end,
            func = function() HR.SetMode(kind, "auto") end },
        { text = "Always show in " .. where,
            checked = function() return ModeFor(kind) == "on" end,
            func = function() HR.SetMode(kind, "on") end },
        { text = "Off (click Rolls to open)", checked = function() return ModeFor(kind) == "off" end,
            func = function() HR.SetMode(kind, "off") end },
        { sep = true },
        { text = "Fold Pass rows in raids", checked = function() return not ns.cfg or ns.cfg.rollsFoldPass ~= false end,
            func = function() if ns.cfg then ns.cfg.rollsFoldPass = (ns.cfg.rollsFoldPass == false) HR.Render() end end },
        { text = "Auto-collapse older rolls", checked = function() return not ns.cfg or ns.cfg.rollsAutoCollapse ~= false end,
            func = function() if ns.cfg then ns.cfg.rollsAutoCollapse = (ns.cfg.rollsAutoCollapse == false) UpdateAutoCollapse() HR.Render() end end },
        { text = "Dim during combat", checked = function() return not ns.cfg or ns.cfg.rollsCombatFade ~= false end,
            func = function() if ns.cfg then ns.cfg.rollsCombatFade = (ns.cfg.rollsCombatFade == false) ApplyCombatFade() end end },
        { sep = true },
        { text = "Clear roll history", func = function() HR.Clear() end },
        { text = "Hide Who Rolled What", func = function()
            CloseByHand()
        end },
    })
end

local function OnRollsWheel(_, delta)
    if not frame then return end
    if IsControlKeyDown and IsControlKeyDown() and ns.Boxes and ns.Boxes.Wheel then
        ns.Boxes.Wheel(frame, delta)
        return
    end
    scrollOff = math.max(0, math.min(maxScrollOff, scrollOff - delta * 24))
    HR.Render()
end

local function WireScrollChild(child, clickable)
    child:EnableMouse(true)
    if child.EnableMouseWheel then child:EnableMouseWheel(true) end
    child:SetScript("OnMouseWheel", OnRollsWheel)
    if not clickable then
        child:RegisterForDrag("LeftButton")
        child:SetScript("OnDragStart", function()
            if frame and ns.Boxes and ns.Boxes.DragStart then ns.Boxes.DragStart(frame) end
        end)
        child:SetScript("OnDragStop", function()
            if frame and ns.Boxes and ns.Boxes.DragStop then ns.Boxes.DragStop(frame) end
        end)
        child:SetScript("OnMouseUp", function(_, button)
            if not frame or frame.dragging or (ns.Boxes and ns.Boxes.JustDropped and ns.Boxes.JustDropped(frame)) then return end
            if button == "RightButton" then OpenRollsMenu(frame) end
        end)
    end
end

local function AcquireItem(idx)
    local b = itemPool[idx]
    if b then return b end
    b = CreateFrame("Button", nil, scrollChild)
    b:SetHeight(ITEM_H)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.14, 0.10, 0.06, 0.65)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 4, 0)
    b.name = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.status = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.status:SetJustifyH("RIGHT")
    b.status:SetWordWrap(false)
    b.tog = b:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    b.tog:SetPoint("RIGHT", -4, 0)
    b.tog:SetWidth(12)
    b.tog:SetJustifyH("RIGHT")
    b.tog:SetTextColor(0.63, 0.63, 0.63)
    b.status:SetPoint("RIGHT", b.tog, "LEFT", -3, 0)
    WireScrollChild(b, true)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            OpenRollsMenu(frame or self)
            return
        end
        local s = self.sess
        if not s then return end
        if IsShiftKeyDown and IsShiftKeyDown() and s.link and ChatEdit_InsertLink then
            pcall(ChatEdit_InsertLink, s.link)
            return
        end
        s.collapsed = not IsCollapsed(s)
        SaveSessions()
        HR.Render()
    end)
    b:SetScript("OnEnter", function(self)
        if frame then frame.hovering = true ApplyCombatFade() end
        local s = self.sess
        if not s then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if s.link and GameTooltip.SetHyperlink then
            local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, s.link)
            if not ok then GameTooltip:AddLine("[" .. (s.name or "Item") .. "]", 1, 0.82, 0) end
        else
            GameTooltip:AddLine("[" .. (s.name or "Item") .. "]", 1, 0.82, 0)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click: expand/collapse · Shift-click: link", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        if frame then frame.hovering = false ApplyCombatFade() end
        GameTooltip_Hide()
    end)
    itemPool[idx] = b
    return b
end

local function AcquireRow(idx)
    local r = rowPool[idx]
    if r then return r end
    r = CreateFrame("Frame", nil, scrollChild)
    r:SetHeight(ROW_H)
    r.winBg = r:CreateTexture(nil, "BACKGROUND")
    r.winBg:SetAllPoints()
    r.winBg:SetColorTexture(1.00, 0.82, 0.00, 0.16)
    r.winBg:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(12, 12)
    r.icon:SetPoint("LEFT", 8, 0)
    r.choice = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.choice:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.choice:SetWidth(38)
    r.choice:SetJustifyH("LEFT")
    r.choice:SetWordWrap(false)
    r.roll = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.roll:SetPoint("RIGHT", -6, 0)
    r.roll:SetWidth(28)
    r.roll:SetJustifyH("RIGHT")
    r.roll:SetWordWrap(false)
    r.who = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.who:SetPoint("LEFT", r.choice, "RIGHT", 4, 0)
    r.who:SetPoint("RIGHT", r.roll, "LEFT", -4, 0)
    r.who:SetJustifyH("LEFT")
    r.who:SetWordWrap(false)
    WireScrollChild(r, false)
    r:SetScript("OnEnter", function(self)
        if frame then frame.hovering = true ApplyCombatFade() end
        if self.passList and #self.passList > 0 then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(("Passed (%d)"):format(#self.passList), 1, 0.82, 0)
            for _, p in ipairs(self.passList) do
                local cr, cg, cb = ClassRGB(p.class)
                GameTooltip:AddLine(p.name, cr, cg, cb)
            end
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function()
        if frame then frame.hovering = false ApplyCombatFade() end
        GameTooltip_Hide()
    end)
    rowPool[idx] = r
    return r
end

local function StylePlayerRow(r, p, isDone)
    r.winBg:SetShown(p.isWinner and true or false)
    if p.top then                                 -- a /roll: its range, or the tie it's breaking
        local again = p.res and p.res[#p.res]
        r.icon:SetTexture(ICON_NEED) r.icon:Show()
        r.choice:SetText(again and (p.roll .. " tie") or ("1-" .. p.top))
        if p.top == 100 and not again then r.choice:SetTextColor(0.95, 0.95, 0.95)
        else r.choice:SetTextColor(0.63, 0.63, 0.63) end
        r.who:SetText(p.name or "?")
        r.who:SetTextColor(ClassRGB(p.class))
        r.roll:SetText(tostring(again or p.roll))
        if p.isWinner then r.roll:SetTextColor(1, 0.82, 0)
        elseif p.tied then r.roll:SetTextColor(0.40, 0.80, 1.00)
        else r.roll:SetTextColor(0.95, 0.95, 0.95) end
        return
    end
    if p.choice == "need" then
        r.icon:SetTexture(ICON_NEED) r.icon:Show()
        r.choice:SetText("Need") r.choice:SetTextColor(0.35, 1.00, 0.35)
    elseif p.choice == "greed" then
        r.icon:SetTexture(ICON_GREED) r.icon:Show()
        r.choice:SetText("Greed") r.choice:SetTextColor(1.00, 0.82, 0.00)
    elseif p.choice == "pass" then
        r.icon:SetTexture(ICON_PASS) r.icon:Show()
        r.choice:SetText("Pass") r.choice:SetTextColor(0.63, 0.63, 0.63)
    else
        r.icon:Hide()
        r.choice:SetText(isDone and "-" or "...") r.choice:SetTextColor(0.63, 0.63, 0.63)
    end
    local cr, cg, cb = ClassRGB(p.class)
    r.who:SetText(p.name or "?")
    r.who:SetTextColor(cr, cg, cb)
    if type(p.roll) == "number" then
        r.roll:SetText(tostring(p.roll))
        if p.isWinner then r.roll:SetTextColor(1, 0.82, 0) else r.roll:SetTextColor(0.95, 0.95, 0.95) end
    elseif p.choice == "pass" then
        r.roll:SetText("")
    else
        r.roll:SetText("-")
        r.roll:SetTextColor(0.63, 0.63, 0.63)
    end
end

local function CreateFrameUI()
    if frame then return frame end
    local f = CreateFrame("Frame", "WarpathRollsHUD", UIParent, "BackdropTemplate")
    local sw, sh
    if ns.Boxes and ns.Boxes.Dims then sw, sh = ns.Boxes.Dims(f) end
    f:SetSize(sw or DEF_W, sh or DEF_H)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.88)
    f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    f.DefaultBorder = function(self) self:SetBackdropBorderColor(1, 0.82, 0, 0.9) end
    f.ResetDims = function(self)
        self:SetSize(DEF_W, DEF_H)
        HR.Render()
    end

    titleText = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    titleText:SetPoint("TOPLEFT", 10, -7)
    titleText:SetText("Who Rolled What")
    titleText:SetTextColor(1, 0.82, 0)

    activeText = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    activeText:SetPoint("LEFT", titleText, "RIGHT", 6, 0)
    activeText:SetTextColor(0.40, 0.80, 1.00)
    activeText:Hide()

    closeBtn = CreateFrame("Button", nil, f)
    closeBtn:SetSize(14, 14)
    closeBtn:SetPoint("TOPRIGHT", -7, -6)
    closeBtn.tx = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeBtn.tx:SetPoint("CENTER")
    closeBtn.tx:SetText("x")
    closeBtn.tx:SetTextColor(0.85, 0.72, 0.35)
    closeBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    closeBtn:SetScript("OnClick", CloseByHand)
    closeBtn:SetScript("OnEnter", function(self)
        f.hovering = true
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Hide Who Rolled What", 1, 1, 1)
        GameTooltip:Show()
    end)
    closeBtn:SetScript("OnLeave", function() f.hovering = false GameTooltip_Hide() end)

    clearBtn = CreateFrame("Button", nil, f)
    clearBtn:SetSize(34, 14)
    clearBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    clearBtn.tx = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    clearBtn.tx:SetPoint("CENTER")
    clearBtn.tx:SetText("Clear")
    clearBtn.tx:SetTextColor(0.63, 0.63, 0.63)
    clearBtn:SetScript("OnClick", function() HR.Clear() end)
    clearBtn:SetScript("OnEnter", function(self)
        f.hovering = true
        self.tx:SetTextColor(1, 0.82, 0)
    end)
    clearBtn:SetScript("OnLeave", function(self)
        f.hovering = false
        self.tx:SetTextColor(0.63, 0.63, 0.63)
    end)

    headRule = f:CreateTexture(nil, "ARTWORK")
    headRule:SetColorTexture(1, 0.82, 0, 0.25)
    headRule:SetPoint("TOPLEFT", 8, -HEAD_H)
    headRule:SetPoint("TOPRIGHT", -8, -HEAD_H)
    headRule:SetHeight(1)
    if ns.Boxes and ns.Boxes.CrispLine then ns.Boxes.CrispLine(headRule) end

    scrollChild = CreateFrame("Frame", nil, f)
    scrollChild:SetPoint("TOPLEFT", 6, -(HEAD_H + 3))
    scrollChild:SetPoint("BOTTOMRIGHT", -6, 8)
    if scrollChild.SetClipsChildren then scrollChild:SetClipsChildren(true) end
    WireScrollChild(scrollChild, false)

    scrollTrack = scrollChild:CreateTexture(nil, "OVERLAY")
    scrollTrack:SetColorTexture(1, 0.82, 0, 0.12)
    scrollTrack:SetPoint("TOPRIGHT", 0, 0)
    scrollTrack:SetPoint("BOTTOMRIGHT", 0, 0)
    scrollTrack:SetWidth(3)
    scrollTrack:Hide()

    scrollThumb = scrollChild:CreateTexture(nil, "OVERLAY")
    scrollThumb:SetColorTexture(1, 0.82, 0, 0.65)
    scrollThumb:SetWidth(3)
    scrollThumb:Hide()

    emptyText = scrollChild:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", 0, 0)
    emptyText:SetText("No loot rolls yet this run.")
    emptyText:SetTextColor(0.63, 0.63, 0.63)

    f:EnableMouse(true)
    if f.EnableMouseWheel then f:EnableMouseWheel(true) end
    f:SetScript("OnMouseWheel", OnRollsWheel)
    f:SetScript("OnEnter", function(self)
        self.hovering = true
        ApplyCombatFade()
    end)
    f:SetScript("OnLeave", function(self)
        self.hovering = false
        ApplyCombatFade()
    end)
    f:SetScript("OnMouseUp", function(self, button)
        if self.dragging or (ns.Boxes and ns.Boxes.JustDropped and ns.Boxes.JustDropped(self)) then return end
        if button == "RightButton" then OpenRollsMenu(self) end
    end)

    if ns.Boxes then
        ns.Boxes.Register(f, { keepWheel = true, own = true, place = function() return (InstanceKind()) end })
        if ns.Boxes.AttachResizeGrip then
            f.resizeGrip = ns.Boxes.AttachResizeGrip(f, {
                alwaysShow = true,
                resize = { minW = MIN_W, maxW = MAX_W, minH = MIN_H, maxH = MAX_H, onResize = function() HR.Render() end },
            })
        end
    end
    f:Hide()
    frame = f
    return f
end

function HR.Render()
    -- Drawing the list hides its rows for a moment, and one of them may be what
    -- you're dragging the window by. Letting go draws it again.
    if not frame or frame.dragging then return end
    local fullW = (frame:GetWidth() or DEF_W) - 12
    local viewH = math.max(30, (frame:GetHeight() or DEF_H) - HEAD_H - 11)
    local kind = InstanceKind()
    local foldPass = (kind == "raid") and (not ns.cfg or ns.cfg.rollsFoldPass ~= false)
    local now = GetTime and GetTime() or 0
    local act = HR.ActiveCount()
    if act > 0 then
        local fw = frame:GetWidth() or DEF_W
        if fw >= 272 then
            activeText:SetText(("(%d active)"):format(act))
            activeText:Show()
        elseif fw >= 216 then
            activeText:SetText(("(%d)"):format(act))
            activeText:Show()
        else
            activeText:Hide()
        end
    else
        activeText:Hide()
    end

    for _, b in ipairs(itemPool) do b:Hide() end
    for _, r in ipairs(rowPool) do r:Hide() end
    local display = sessions
    if #display == 0 and ns.Tour and ns.Tour.SampleRolls then
        local sample = ns.Tour.SampleRolls()
        if type(sample) == "table" and #sample > 0 then display = sample end
    end
    if #display == 0 then
        maxScrollOff, scrollOff = 0, 0
        if scrollTrack then scrollTrack:Hide() end
        if scrollThumb then scrollThumb:Hide() end
        emptyText:Show()
        return
    end
    emptyText:Hide()

    -- First compute total content height to clamp scrollOff cleanly
    local totalH = 0
    local plan = {}
    for _, s in ipairs(display) do
        local col = IsCollapsed(s)
        local plist = not col and SortedPlayers(s) or nil
        local shown, passed = {}, {}
        if plist then
            for _, p in ipairs(plist) do
                if foldPass and p.choice == "pass" and not p.isWinner then
                    passed[#passed + 1] = p
                else
                    shown[#shown + 1] = p
                end
            end
            if #passed < 3 then
                for _, p in ipairs(passed) do shown[#shown + 1] = p end
                passed = {}
            end
        end
        plan[#plan + 1] = { s = s, col = col, shown = shown, passed = passed }
        totalH = totalH + ITEM_H + 2
        if not col then
            totalH = totalH + (#shown + (#passed > 0 and 1 or 0)) * ROW_H + 3
        end
    end
    maxScrollOff = math.max(0, totalH - viewH)
    if scrollOff > maxScrollOff then scrollOff = maxScrollOff end
    if scrollOff < 0 then scrollOff = 0 end

    local needBar = maxScrollOff > 0
    local w = needBar and (fullW - 6) or fullW
    if scrollTrack and scrollThumb then
        if needBar then
            scrollTrack:Show()
            local thumbH = math.max(18, math.floor(viewH * (viewH / totalH) + 0.5))
            local thumbY = math.floor((viewH - thumbH) * (scrollOff / maxScrollOff) + 0.5)
            scrollThumb:ClearAllPoints()
            scrollThumb:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -thumbY)
            scrollThumb:SetHeight(thumbH)
            scrollThumb:Show()
        else
            scrollTrack:Hide()
            scrollThumb:Hide()
        end
    end

    local y = -scrollOff
    local ii, ri = 0, 0
    for _, entry in ipairs(plan) do
        local s = entry.s
        if y + ITEM_H >= 0 and y <= viewH then
            ii = ii + 1
            local b = AcquireItem(ii)
            b.sess = s
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
            b:SetWidth(w)
            b.icon:SetTexture(s.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local qc = Q_COL[s.quality or 1] or Q_COL[1]
            b.name:SetText("[" .. (s.name or "Item") .. "]")
            b.name:SetTextColor(qc[1], qc[2], qc[3])
            b.tog:SetText(entry.col and "+" or "-")
            if s.called and not s.winner then
                b.status:SetText(CalledStatus(s))
                if s.done then b.status:SetTextColor(0.63, 0.63, 0.63)
                else b.status:SetTextColor(0.40, 0.80, 1.00) end
            elseif not s.done then
                local left = s.endsAt and math.max(0, math.ceil(s.endsAt - now)) or nil
                local pend = PendingCount(s)
                local pstr = pend > 0 and (" (" .. pend .. " left)") or ""
                b.status:SetText("|cff66ccff" .. (left and (left .. "s") or "Rolling") .. "|r" .. pstr)
                b.status:SetTextColor(0.85, 0.85, 0.85)
            elseif s.allPassed or not s.winner then
                b.status:SetText("All passed")
                b.status:SetTextColor(0.63, 0.63, 0.63)
            else
                b.status:SetText(s.winner)
                local cr, cg, cb = ClassRGB(s.wclass)
                b.status:SetTextColor(cr, cg, cb)
            end
            local sw = math.min(w * 0.48, (b.status.GetStringWidth and b.status:GetStringWidth()) or 70)
            b.status:SetWidth(math.max(36, sw + 4))
            b.name:SetWidth(math.max(40, w - 24 - (sw + 4) - 22))
            b:Show()
        end
        y = y + ITEM_H + 2
        if not entry.col then
            for _, p in ipairs(entry.shown) do
                if y + ROW_H >= 0 and y <= viewH then
                    ri = ri + 1
                    local r = AcquireRow(ri)
                    r.passList = nil
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
                    r:SetWidth(w)
                    StylePlayerRow(r, p, s.done)
                    r:Show()
                end
                y = y + ROW_H
            end
            if #entry.passed > 0 then
                if y + ROW_H >= 0 and y <= viewH then
                    ri = ri + 1
                    local r = AcquireRow(ri)
                    r.passList = entry.passed
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
                    r:SetWidth(w)
                    r.winBg:Hide()
                    r.icon:SetTexture(ICON_PASS) r.icon:Show()
                    r.choice:SetText("Pass") r.choice:SetTextColor(0.63, 0.63, 0.63)
                    r.who:SetText(("%d passed (hover for names)"):format(#entry.passed))
                    r.who:SetTextColor(0.63, 0.63, 0.63)
                    r.roll:SetText("")
                    r:Show()
                end
                y = y + ROW_H
            end
            y = y + 3
        end
    end
end

-- Hiding it mid-drag lets go of it first, so it never stays marked as held.
local function HideWindow()
    shownFor = nil
    if not frame then return end
    if frame.dragging and ns.Boxes and ns.Boxes.DragStop then ns.Boxes.DragStop(frame) end
    frame:Hide()
end

function HR.Relayout()
    local want = ShouldShow()
    if not want then
        HideWindow()
        return
    end
    -- opened by a roll, it stays up when the roll is over
    local kind = InstanceKind()
    if pins[kind] == nil and ModeFor(kind) == "auto" then
        pins[kind] = "auto"
        SaveSessions()
    end
    local f = CreateFrameUI()
    local sw, sh
    if ns.Boxes and ns.Boxes.Dims then sw, sh = ns.Boxes.Dims(f) end
    -- The instance overlay calls this every second: while you drag or resize the
    -- window, its place and size are yours.
    local held = f.dragging or f.sizing
    local placed = not held and ns.Boxes and ns.Boxes.Place and ns.Boxes.Place(f)
    if held then
        -- left where it is
    elseif placed then
        if sw and sh then f:SetSize(sw, sh)
        elseif sw then f:SetWidth(sw)
        elseif sh then f:SetHeight(sh) end
    else
        local anchor = ns.Boxes and ns.Boxes.HomeHUD and ns.Boxes.HomeHUD(kind)
        f:ClearAllPoints()
        local w = sw or DEF_W
        local h = sh or DEF_H
        if anchor and anchor:IsShown() then
            local ak = (ns.Boxes and ns.Boxes.K and ns.Boxes.K(anchor)) or 1
            local fk = (ns.Boxes and ns.Boxes.K and ns.Boxes.K(f)) or 1
            local gap = (ns.Boxes and ns.Boxes.GAP) or 3
            local anchorCollapsed = false
            if ns.Boxes and ns.Boxes.Collapsed then
                if anchor == _G.WarpathDungeonHUD then anchorCollapsed = ns.Boxes.Collapsed("party")
                elseif anchor == _G.WarpathRaidHUD then anchorCollapsed = ns.Boxes.Collapsed("raid")
                elseif anchor == _G.WarpathHUD then anchorCollapsed = ns.Boxes.Collapsed("world") end
            end
            local flip = false
            if anchor.GetRight and UIParent and UIParent.GetWidth then
                local ra, wa = anchor:GetRight(), UIParent:GetWidth()
                if type(ra) == "number" and type(wa) == "number" then
                    local r = ra * ak
                    local uw = wa * ((ns.Boxes and ns.Boxes.K and ns.Boxes.K(UIParent)) or 1)
                    if r + w * fk + gap + 6 > uw then flip = true end
                end
            end
            if flip then
                f:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -gap / fk, 0)
            else
                f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", gap / fk, 0)
            end
        else
            f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -300)
        end
        f:SetSize(w, h)
    end
    f:Show()
    shownFor = kind
    HR.Render()
    ApplyCombatFade()
    -- a mug card that's up gives way to it
    if not held and ns.Gesture and ns.Gesture.Redock then ns.Gesture.Redock() end
    if ns.Tour and ns.Tour.OnRollsShown then ns.Tour.OnRollsShown() end
end

---------------------------------------------------------------------------
-- Custom Table Hover Popover (WarpathRollsTip)
-- 1) Active roll hover: mirrors Who Rolled What layout for the active item(s).
-- 2) Summary hover: Need/Greed/Total table + Recent rolls table (no Cruellest loss).
---------------------------------------------------------------------------

local function RollStatsFrom(live)
    local need = { n = 0, won = 0, sum = 0 }
    local greed = { n = 0, won = 0, sum = 0 }
    local total = { n = 0, won = 0, sum = 0 }
    local r = live and live.rolls
    if r and (r.need or r.greed) then
        if r.need then need.n, need.won, need.sum = r.need.n or 0, r.need.won or 0, r.need.sum or 0 end
        if r.greed then greed.n, greed.won, greed.sum = r.greed.n or 0, r.greed.won or 0, r.greed.sum or 0 end
        total.n = r.n or (need.n + greed.n)
        total.won = r.won or (need.won + greed.won)
        total.sum = r.sum or (need.sum + greed.sum)
        return need, greed, total
    end
    -- Fallback for runs started before Need/Greed counters existed: derive from live.drops
    for _, d in ipairs(live and live.drops or {}) do
        if type(d.roll) == "number" and (d.kind == "need" or d.kind == "greed") then
            local b = d.kind == "need" and need or greed
            b.n = b.n + 1
            b.sum = b.sum + d.roll
            if d.me then b.won = b.won + 1 end
        end
    end
    total.n = (r and r.n) or (need.n + greed.n)
    total.won = (r and r.won) or (need.won + greed.won)
    total.sum = (r and r.sum) or (need.sum + greed.sum)
    return need, greed, total
end

local function EnsureTip()
    if tip.f then return tip.f end
    local f = CreateFrame("Frame", "WarpathRollsTip", UIParent, "BackdropTemplate")
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.94)
    f:SetBackdropBorderColor(1, 0.82, 0, 0.90)
    f:Hide()
    tip.f = f
    tip.items, tip.rows, tip.recents, tip.lines, tip.rules = {}, {}, {}, {}, {}
    return f
end

local function TipResetPools()
    for _, t in ipairs({ tip.items, tip.rows, tip.recents, tip.lines, tip.rules }) do
        for _, w in ipairs(t) do w:Hide() end
    end
    tip.ii, tip.ri, tip.di, tip.li, tip.ui = 0, 0, 0, 0, 0
end

local function TipLine(font)
    tip.li = tip.li + 1
    local fs = tip.lines[tip.li]
    if not fs then
        fs = tip.f:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
        fs:SetWordWrap(false)
        tip.lines[tip.li] = fs
    end
    if fs.SetFontObject and font then fs:SetFontObject(font) end
    fs:ClearAllPoints()
    fs:SetWidth(0)
    fs:SetJustifyH("LEFT")
    fs:Show()
    return fs
end

local function TipRule(y, w)
    tip.ui = tip.ui + 1
    local tx = tip.rules[tip.ui]
    if not tx then
        tx = tip.f:CreateTexture(nil, "ARTWORK")
        tx:SetColorTexture(1, 0.82, 0, 0.25)
        if ns.Boxes and ns.Boxes.CrispLine then ns.Boxes.CrispLine(tx) end
        tip.rules[tip.ui] = tx
    end
    tx:ClearAllPoints()
    tx:SetPoint("TOPLEFT", 10, -y)
    tx:SetSize(w - 20, 1)
    tx:Show()
end

local function TipItemHeader()
    tip.ii = tip.ii + 1
    local b = tip.items[tip.ii]
    if not b then
        b = CreateFrame("Frame", nil, tip.f)
        b:SetHeight(ITEM_H)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(0.14, 0.10, 0.06, 0.75)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 4, 0)
        b.name = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        b.name:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
        b.name:SetJustifyH("LEFT")
        b.name:SetWordWrap(false)
        b.status = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        b.status:SetPoint("RIGHT", -5, 0)
        b.status:SetJustifyH("RIGHT")
        b.status:SetWordWrap(false)
        tip.items[tip.ii] = b
    end
    b:Show()
    return b
end

local function TipPlayerRow()
    tip.ri = tip.ri + 1
    local r = tip.rows[tip.ri]
    if not r then
        r = CreateFrame("Frame", nil, tip.f)
        r:SetHeight(ROW_H)
        r.winBg = r:CreateTexture(nil, "BACKGROUND")
        r.winBg:SetAllPoints()
        r.winBg:SetColorTexture(1.00, 0.82, 0.00, 0.16)
        r.winBg:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(12, 12)
        r.icon:SetPoint("LEFT", 6, 0)
        r.choice = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.choice:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.choice:SetWidth(38)
        r.choice:SetJustifyH("LEFT")
        r.choice:SetWordWrap(false)
        r.roll = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.roll:SetPoint("RIGHT", -6, 0)
        r.roll:SetWidth(28)
        r.roll:SetJustifyH("RIGHT")
        r.roll:SetWordWrap(false)
        r.who = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.who:SetPoint("LEFT", r.choice, "RIGHT", 4, 0)
        r.who:SetPoint("RIGHT", r.roll, "LEFT", -4, 0)
        r.who:SetJustifyH("LEFT")
        r.who:SetWordWrap(false)
        tip.rows[tip.ri] = r
    end
    r.roll:ClearAllPoints()
    r.roll:SetPoint("RIGHT", -6, 0)
    r.roll:SetWidth(28)
    r.roll:SetJustifyH("RIGHT")
    r.who:ClearAllPoints()
    r.who:SetPoint("LEFT", r.choice, "RIGHT", 4, 0)
    r.who:SetPoint("RIGHT", r.roll, "LEFT", -4, 0)
    r.who:SetJustifyH("LEFT")
    r:Show()
    return r
end

local function TipRecentRow()
    tip.di = tip.di + 1
    local r = tip.recents[tip.di]
    if not r then
        r = CreateFrame("Frame", nil, tip.f)
        r:SetHeight(16)
        r.winBg = r:CreateTexture(nil, "BACKGROUND")
        r.winBg:SetAllPoints()
        r.winBg:SetColorTexture(1.00, 0.82, 0.00, 0.14)
        r.winBg:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(14, 14)
        r.icon:SetPoint("LEFT", 2, 0)
        r.item = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.item:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.item:SetWidth(124)
        r.item:SetJustifyH("LEFT")
        r.item:SetWordWrap(false)
        r.kicon = r:CreateTexture(nil, "ARTWORK")
        r.kicon:SetSize(12, 12)
        r.kicon:SetPoint("LEFT", r.item, "RIGHT", 6, 0)
        r.roll = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.roll:SetPoint("RIGHT", -4, 0)
        r.roll:SetWidth(26)
        r.roll:SetJustifyH("RIGHT")
        r.roll:SetWordWrap(false)
        r.who = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.who:SetPoint("LEFT", r.kicon, "RIGHT", 4, 0)
        r.who:SetPoint("RIGHT", r.roll, "LEFT", -4, 0)
        r.who:SetJustifyH("LEFT")
        r.who:SetWordWrap(false)
        tip.recents[tip.di] = r
    end
    r:Show()
    return r
end

local function AnchorTip(f, owner, w, h)
    f:SetSize(w, h)
    f:ClearAllPoints()
    local flip = false
    if owner and owner.GetRight and UIParent and UIParent.GetWidth then
        local r = owner:GetRight()
        local uw = UIParent:GetWidth()
        if r and uw and (r + w + 12 > uw) then flip = true end
    end
    if owner then
        if flip then
            f:SetPoint("TOPRIGHT", owner, "TOPLEFT", -6, 4)
        else
            f:SetPoint("TOPLEFT", owner, "TOPRIGHT", 6, 4)
        end
    else
        f:SetPoint("CENTER")
    end
    f:Show()
end

local function FooterHintText()
    return HR.IsShown() and "Left-click: hide Who Rolled What" or "Left-click: open Who Rolled What"
end

function HR.HideTip()
    tip.mode, tip.owner, tip.live = nil, nil, nil
    if tip.f then tip.f:Hide() end
end

-- Hover popover for the active "Rolling (N)" indicator: mirrors Who Rolled What
-- for just the currently rolling item(s).
function HR.ShowActiveTip(owner)
    local active = {}
    for _, s in ipairs(sessions) do if not s.done then active[#active + 1] = s end end
    if #active == 0 then
        local live = ns.Deeds and ns.Deeds.Live and ns.Deeds.Live()
        HR.ShowSummaryTip(owner, live)
        return
    end
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    local f = EnsureTip()
    TipResetPools()
    tip.mode, tip.owner = "active", owner

    local W = 248
    local innerW = W - 16
    local y = 9
    local now = GetTime and GetTime() or 0
    local kind = InstanceKind()
    local foldPass = (kind == "raid") and (not ns.cfg or ns.cfg.rollsFoldPass ~= false)
    local maxShow = math.min(#active, 3)

    for idx = 1, maxShow do
        local s = active[idx]
        local b = TipItemHeader()
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 8, -y)
        b:SetWidth(innerW)
        b.icon:SetTexture(s.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local qc = Q_COL[s.quality or 1] or Q_COL[1]
        b.name:SetText("[" .. (s.name or "Item") .. "]")
        b.name:SetTextColor(qc[1], qc[2], qc[3])
        local left = s.endsAt and math.max(0, math.ceil(s.endsAt - now)) or nil
        local pend = PendingCount(s)
        local pstr = pend > 0 and (" (" .. pend .. " left)") or ""
        b.status:SetText("|cff66ccff" .. (s.called and CalledStatus(s) or left and (left .. "s") or "Rolling") .. "|r"
            .. (s.called and "" or pstr))
        b.status:SetTextColor(0.85, 0.85, 0.85)
        local sw = math.min(innerW * 0.48, (b.status.GetStringWidth and b.status:GetStringWidth()) or 76)
        b.status:SetWidth(math.max(40, sw + 4))
        b.name:SetWidth(math.max(40, innerW - 24 - (sw + 4) - 8))
        y = y + ITEM_H + 2

        local plist = SortedPlayers(s)
        local shown, passed = {}, {}
        for _, p in ipairs(plist) do
            if foldPass and p.choice == "pass" and not p.isWinner then
                passed[#passed + 1] = p
            else
                shown[#shown + 1] = p
            end
        end
        if #passed < 3 then
            for _, p in ipairs(passed) do shown[#shown + 1] = p end
            passed = {}
        end
        for _, p in ipairs(shown) do
            local r = TipPlayerRow()
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 8, -y)
            r:SetWidth(innerW)
            StylePlayerRow(r, p, false)
            y = y + ROW_H
        end
        if #passed > 0 then
            local r = TipPlayerRow()
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 8, -y)
            r:SetWidth(innerW)
            r.winBg:Hide()
            r.icon:SetTexture(ICON_PASS) r.icon:Show()
            r.choice:SetText("Pass") r.choice:SetTextColor(0.63, 0.63, 0.63)
            r.who:SetText(("%d passed"):format(#passed)) r.who:SetTextColor(0.63, 0.63, 0.63)
            r.roll:SetText("")
            y = y + ROW_H
        end
        y = y + 4
    end

    if #active > maxShow then
        local more = TipLine("GameFontHighlightSmall")
        more:SetPoint("TOPLEFT", 10, -y)
        more:SetText(("+%d more active rolls"):format(#active - maxShow))
        more:SetTextColor(0.40, 0.80, 1.00)
        y = y + 15
    end

    TipRule(y, W)
    y = y + 5
    local hint = TipLine("GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 10, -y)
    hint:SetText(FooterHintText())
    hint:SetTextColor(0.63, 0.63, 0.63)
    y = y + 20

    AnchorTip(f, owner, W, y)
end

-- Hover popover for the "Rolls X/Y won" summary: Need/Greed/Total table +
-- Recent rolls table matching Who Rolled What's visual layout (no Cruellest loss).
function HR.ShowSummaryTip(owner, live, titleOverride)
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    local f = EnsureTip()
    TipResetPools()
    tip.mode, tip.owner, tip.live = "summary", owner, live

    local drops = live and live.drops or {}
    local hasDrops = #drops > 0
    local W = hasDrops and 276 or 212
    local y = 10

    local head = TipLine("GameFontNormal")
    head:SetPoint("TOPLEFT", 10, -y)
    head:SetText(titleOverride or "Loot rolls")
    head:SetTextColor(1, 0.82, 0)
    y = y + 18

    -- Need / Greed / Total stats table
    local need, greed, total = RollStatsFrom(live)
    local hType = TipLine("GameFontHighlightSmall")
    hType:SetPoint("TOPLEFT", 10, -y)
    hType:SetText("Type")
    hType:SetTextColor(0.63, 0.63, 0.63)

    local hWon = TipLine("GameFontHighlightSmall")
    hWon:SetPoint("TOPRIGHT", -58, -y)
    hWon:SetWidth(48)
    hWon:SetJustifyH("RIGHT")
    hWon:SetText("Won")
    hWon:SetTextColor(0.63, 0.63, 0.63)

    local hAvg = TipLine("GameFontHighlightSmall")
    hAvg:SetPoint("TOPRIGHT", -10, -y)
    hAvg:SetWidth(42)
    hAvg:SetJustifyH("RIGHT")
    hAvg:SetText("Avg")
    hAvg:SetTextColor(0.63, 0.63, 0.63)
    y = y + 14

    local statRows = {
        { label = "Need", icon = ICON_NEED, b = need, cr = 0.35, cg = 1.00, cb = 0.35 },
        { label = "Greed", icon = ICON_GREED, b = greed, cr = 1.00, cg = 0.82, cb = 0.00 },
        { label = "Total", icon = nil, b = total, cr = 0.90, cg = 0.86, cb = 0.78, sep = true },
    }
    for _, sr in ipairs(statRows) do
        if sr.sep then
            TipRule(y + 1, W)
            y = y + 5
        end
        local row = TipPlayerRow()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, -y)
        row:SetWidth(W - 16)
        row.winBg:Hide()
        if sr.icon then
            row.icon:SetTexture(sr.icon)
            row.icon:Show()
        else
            row.icon:Hide()
        end
        row.choice:SetText(sr.label)
        row.choice:SetTextColor(sr.cr, sr.cg, sr.cb)
        row.who:SetText(("%d / %d"):format(sr.b.won or 0, sr.b.n or 0))
        row.who:SetJustifyH("RIGHT")
        -- Position won count cleanly under "Won" header
        row.who:ClearAllPoints()
        row.who:SetPoint("RIGHT", row, "RIGHT", -50, 0)
        row.who:SetWidth(48)
        row.who:SetTextColor(sr.b.n > 0 and 1 or 0.55, sr.b.n > 0 and 1 or 0.55, sr.b.n > 0 and 1 or 0.55)
        if (sr.b.n or 0) > 0 then
            row.roll:SetText(("%.1f"):format((sr.b.sum or 0) / sr.b.n))
            row.roll:SetTextColor(1, 0.82, 0)
        else
            row.roll:SetText("-")
            row.roll:SetTextColor(0.55, 0.55, 0.55)
        end
        row.roll:ClearAllPoints()
        row.roll:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.roll:SetWidth(42)
        y = y + 15
    end
    -- Restore standard TipPlayerRow anchor geometry on next active render by resetting anchors cleanly when used in ShowActiveTip

    y = y + 4
    TipRule(y, W)
    y = y + 7

    -- Recent rolls table (mirrors Who Rolled What columns)
    if hasDrops then
        local rHead = TipLine("GameFontNormalSmall")
        rHead:SetPoint("TOPLEFT", 10, -y)
        rHead:SetText("Recent rolls")
        rHead:SetTextColor(1, 0.82, 0)
        y = y + 14

        local cItem = TipLine("GameFontHighlightSmall")
        cItem:SetPoint("TOPLEFT", 10, -y)
        cItem:SetText("Item")
        cItem:SetTextColor(0.63, 0.63, 0.63)

        local cWin = TipLine("GameFontHighlightSmall")
        cWin:SetPoint("TOPLEFT", 156, -y)
        cWin:SetText("Winner")
        cWin:SetTextColor(0.63, 0.63, 0.63)

        local cRoll = TipLine("GameFontHighlightSmall")
        cRoll:SetPoint("TOPRIGHT", -10, -y)
        cRoll:SetWidth(30)
        cRoll:SetJustifyH("RIGHT")
        cRoll:SetText("Roll")
        cRoll:SetTextColor(0.63, 0.63, 0.63)
        y = y + 14

        for i = #drops, math.max(1, #drops - 5), -1 do
            local d = drops[i]
            local rr = TipRecentRow()
            rr:ClearAllPoints()
            rr:SetPoint("TOPLEFT", 8, -y)
            rr:SetWidth(W - 16)
            rr.winBg:SetShown(d.me and true or false)
            local itemLink = d.item
            local itemId = ItemIDFrom(itemLink)
            local q = d.q or QualityFrom(itemLink, itemId)
            local qc = Q_COL[q] or Q_COL[1]
            rr.icon:SetTexture(IconFrom(itemLink, itemId))
            rr.item:SetText("[" .. ItemNameFrom(itemLink) .. "]")
            rr.item:SetTextColor(qc[1], qc[2], qc[3])
            local wk = d.wkind or d.kind
            if d.winner then
                if wk == "need" then rr.kicon:SetTexture(ICON_NEED) rr.kicon:Show()
                elseif wk == "greed" then rr.kicon:SetTexture(ICON_GREED) rr.kicon:Show()
                else rr.kicon:Hide() end
            else
                rr.kicon:SetTexture(ICON_PASS) rr.kicon:Show()
            end
            if d.me then
                rr.who:SetText("You")
                rr.who:SetTextColor(1, 0.82, 0)
            elseif d.winner then
                rr.who:SetText(CleanName(d.winner) or d.winner)
                local cr, cg, cb = ClassRGB(d.wclass)
                rr.who:SetTextColor(cr, cg, cb)
            else
                rr.who:SetText("All passed")
                rr.who:SetTextColor(0.63, 0.63, 0.63)
            end
            if type(d.wroll) == "number" then
                rr.roll:SetText(tostring(d.wroll))
                if d.me then rr.roll:SetTextColor(1, 0.82, 0) else rr.roll:SetTextColor(0.95, 0.95, 0.95) end
            else
                rr.roll:SetText("-")
                rr.roll:SetTextColor(0.63, 0.63, 0.63)
            end
            y = y + 17
        end
    else
        local none = TipLine("GameFontHighlightSmall")
        none:SetPoint("TOPLEFT", 10, -y)
        none:SetText((live and live.world) and "No rolls yet this session." or "No rolls yet this run.")
        none:SetTextColor(0.63, 0.63, 0.63)
        y = y + 16
    end

    y = y + 4
    TipRule(y, W)
    y = y + 5
    local hint = TipLine("GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 10, -y)
    hint:SetText(FooterHintText())
    hint:SetTextColor(0.63, 0.63, 0.63)
    y = y + 20

    AnchorTip(f, owner, W, y)
end

---------------------------------------------------------------------------
-- Driver events & 0.5 s countdown ticker
---------------------------------------------------------------------------

local ev = CreateFrame("Frame")
for _, e in ipairs({
    "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "LOOT_HISTORY_UPDATE_DROP",
    "CHAT_MSG_LOOT", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_SYSTEM", "GROUP_ROSTER_UPDATE",
}) do pcall(ev.RegisterEvent, ev, e) end
for e in pairs(GROUP_CHAT) do pcall(ev.RegisterEvent, ev, e) end

ev:SetScript("OnEvent", function(_, event, ...)
    if event == "START_LOOT_ROLL" then
        pcall(OnStartRoll, ...)
    elseif event == "LOOT_HISTORY_UPDATE_DROP" then
        pcall(OnLootHistoryDrop, ...)
    elseif event == "CHAT_MSG_LOOT" then
        pcall(OnChatLoot, ...)
        pcall(OnAward, ...)
    elseif event == "CHAT_MSG_SYSTEM" then
        pcall(OnSystemRoll, ...)
    elseif GROUP_CHAT[event] then
        pcall(OnGroupChat, ...)
    elseif event == "CANCEL_LOOT_ROLL" then
        local rid = ...
        for _, s in ipairs(sessions) do
            if s.rollID == rid and not s.done then
                s.rollID = nil
                if s.endsAt and (GetTime and GetTime() or 0) >= s.endsAt then
                    s.done = true
                    s.finishedAt = GetTime and GetTime() or 0
                end
            end
        end
        HR.Render()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA"
        or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if event == "PLAYER_ENTERING_WORLD" then settleAt = (GetTime and GetTime() or 0) + 5 end
        pcall(OnZoneCheck)
    elseif event == "GROUP_ROSTER_UPDATE" then
        pcall(HR.Relayout)
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        ApplyCombatFade()
    end
end)

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(0.5, function()
        if ExpireCall() then
            HR.Render()
            RefreshHUDs()
        end
        local kind = InstanceKind()
        if not kind then return end
        if pins[kind] ~= true then Hushed(kind) end   -- (the overlays don't always ask)
        local act = HR.ActiveCount()
        if act > 0 then
            if frame and frame:IsShown() then HR.Render() end
            if tip.f and tip.f:IsShown() and tip.mode == "active" and tip.owner then
                HR.ShowActiveTip(tip.owner)
            end
        end
    end)
end

-- Test hooks
HR._IngestDrop = IngestDrop
HR._OnStartRoll = OnStartRoll
HR._OnChatLoot = OnChatLoot
HR._RollStats = RollStatsFrom
HR._ScrollOff = function() return scrollOff, maxScrollOff end
HR._Reset = function()
    sessions, seq, scrollOff, maxScrollOff, pins, newRunPin, lastContext, lastInstanceID, lastRunT, seenLootHistory, groupClasses = {}, 0, 0, 0, {}, false, nil, nil, nil, false, {}
    call, muted, shownFor, settleAt = nil, {}, nil, 0
    if ns.db then ns.db.rollSessions = nil ns.db.rollMeta = nil end
    HR.HideTip()
end
