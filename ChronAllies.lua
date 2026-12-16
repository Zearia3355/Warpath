-- Warpath: the Allies page (3.8.7, docs/design/allies.md, "Where the list
-- is"): the Ledger's last spread in Allies is the allies list. Requests
-- first, with Accept and Decline on the row's second line (Book.RowButton,
-- beside the italic detail: the name has the top line to itself), then
-- everyone by kills (your own characters too), then those who haven't
-- answered; "Add an ally..." under the list. Clicking a name offers
-- Whisper, Hide from my pages and Remove ally. On All, allies' rows are
-- marked "(ally)". Drawn by ChronLedgerWilds.lua's spread 7, which calls
-- Prepare, Kicker, Rows and Foot; the right page is the circle's lands
-- and hours as on every circle view. The look: tools/design/allies/
-- mock.py (1_allies, 2_add, 3_manage, 4_all).
local ADDON, ns = ...
local Book, LG = ns.Book, ns.ChronLedger
local Set, Put, Wpx = Book.Set, Book.Put, Book.Wpx

local CA = {}
local G = { add = { w = 170, h = 26, px = 15, cx = 296, dy = 18 }, help = { dy = 66, px = 16 }, gap = 8 }
CA.G = G

local made = {}       -- every row button made, to hide them all at once
local ui              -- the Add button and the help line, once built

local function Norm(n) return ns.Roster.Key(n) end

local function Words(n)
    local w = ns.NumberWord and ns.NumberWord(n) or tostring(n)
    return w:sub(1, 1):upper() .. w:sub(2)
end

local function Ago(t)
    if not t then return nil end
    local days = math.floor((time() - t) / 86400)
    if days < 1 then return "today" end
    if days < 2 then return "yesterday" end
    if days < 14 then return Words(days):lower() .. " days ago" end
    return LG.Day(t, "short")
end

-- Your characters (the log's) by name key.
local function MyChars()
    local out = {}
    local st = ns.Log and ns.Log.Root and ns.Log.Root()
    for k in pairs(st and st.chars or {}) do out[k] = true end
    return out
end

local function Menu(owner, e)
    local A, p = ns.Allies, e.player
    if not (A and p) then return end
    local items = {}
    if p.st == "ok" then
        items[#items + 1] = { text = "Whisper", func = function() A.WhisperTo(e.name) end }
        items[#items + 1] = { text = p.hide and "Show on my pages" or "Hide from my pages",
            func = function() A.Hide(p, not p.hide) end }
        items[#items + 1] = { text = "Remove ally...", func = function() A.AskRemove(p) end }
    else
        items[#items + 1] = { text = "Whisper", func = function() A.WhisperTo(e.name) end }
        items[#items + 1] = { text = "Take back the request", func = function() A.Remove(p) end }
    end
    if ns.Menu then ns.Menu(owner, LG.Name(e.name) or e.name, items) end
end

---------------------------------------------------------------------------
-- The rows
---------------------------------------------------------------------------

local function CharDetail(p, k, c, mine)
    local A = ns.Allies
    if p.hide then return "hidden from your pages" end
    local parts = {}
    if A.Online(c.n) then parts[#parts + 1] = "online now"
    elseif c.at then parts[#parts + 1] = "last heard from " .. Ago(c.at) end
    if k ~= p.main and p.chars[p.main] then
        local first = tostring(p.chars[p.main].n):match("^(%S+)") or p.chars[p.main].n
        parts = { first .. "'s other character" }
    end
    if ns.Roster and ns.Roster.Known(c.n) then parts[#parts + 1] = "in your guild too" end
    if #parts == 0 then parts[1] = "no word yet" end
    return table.concat(parts, " \194\183 ")
end

-- One row per character (or per player, "One row for each player"),
-- requests first, then by kills, then those asked who haven't answered.
local function AlliesRows(guild)
    local A = ns.Allies
    local one = ns.cfg and ns.cfg.allyOne
    local mineSet, me = MyChars(), Norm(ns.Log and ns.Log.MyName and ns.Log.MyName() or ns.myName)
    local byNorm = {}
    for _, m in ipairs(guild.mates or {}) do byNorm[Norm(m.name)] = m end
    local asks, rows, waits, used = {}, {}, {}, {}
    local function Row(name, m, extra)
        local e = { name = name, kills = m and m.kills or 0, deaths = m and m.deaths or 0,
            class = m and m.class, level = m and m.level, victims = m and m.victims or {}, log = true }
        for k, v in pairs(extra or {}) do e[k] = v end
        return e
    end
    for _, p in ipairs(A.List()) do
        local name = A.NameOf(p)
        local c = p.chars[p.main] or {}
        local click = function(self) Menu(self, self.e) end
        if p.st == "req" then
            asks[#asks + 1] = Row(name, nil, { class = c.k, level = c.l, ask = true, player = p,
                detail = "asks to be your ally" })
        elseif p.st == "asked" then
            waits[#waits + 1] = Row(name, nil, { class = c.k, wait = true, player = p, click = click,
                detail = "asked " .. LG.Day(p.at or time(), "short") .. ", no answer yet" })
        else
            local group
            for k, ch in pairs(p.chars) do
                used[k] = true
                local m = byNorm[k]
                local e = Row(ch.n, m, { class = (m and m.class) or ch.k, level = (m and m.level) or ch.l,
                    player = p, click = click, detail = CharDetail(p, k, ch), hidden = p.hide })
                if p.hide then e.kills, e.deaths, e.wait = 0, 0, true end
                if one then
                    if not group then group = Row(name, nil, { player = p, click = click, n = 0,
                        class = c.k, level = c.l, detail = CharDetail(p, p.main, c), wait = p.hide or nil }) rows[#rows + 1] = group end
                    group.kills, group.deaths, group.n = group.kills + e.kills, group.deaths + e.deaths, group.n + 1
                else
                    rows[#rows + 1] = e
                end
            end
            if group and group.n > 1 then
                group.detail = group.detail .. " \194\183 " .. Words(group.n - 1):lower()
                    .. (group.n == 2 and " other character" or " other characters")
            end
        end
    end
    -- your own characters, with everything they've done in any guild
    local mine
    for k, m in pairs(byNorm) do
        if not used[k] and mineSet[k] then
            local e = Row(m.name, m, { me = k == me or nil, detail = k ~= me and "your other character" or nil })
            if one then
                if not mine then mine = Row(ns.Log.MyName(), byNorm[me], { me = true, n = 0, kills = 0, deaths = 0 }) rows[#rows + 1] = mine end
                mine.kills, mine.deaths, mine.n = mine.kills + e.kills, mine.deaths + e.deaths, mine.n + 1
            else
                rows[#rows + 1] = e
            end
        end
    end
    if mine and mine.n > 1 then
        mine.detail = "and your " .. Words(mine.n - 1):lower() .. (mine.n == 2 and " other character" or " other characters")
    end
    table.sort(rows, function(a, b)
        if (a.wait or false) ~= (b.wait or false) then return not a.wait end
        if a.kills ~= b.kills then return a.kills > b.kills end
        if a.deaths ~= b.deaths then return a.deaths < b.deaths end
        return tostring(a.name) < tostring(b.name)
    end)
    local out = {}
    for _, list in ipairs({ asks, rows, waits }) do for _, e in ipairs(list) do out[#out + 1] = e end end
    return out
end

function CA.Rows(ctx, guild)
    if ctx.circle == "allies" then return AlliesRows(guild) end
    if ctx.circle == "all" and ns.Allies then
        for _, e in ipairs(guild.mates or {}) do
            local k = Norm(e.name)
            local p = not e.me and ns.Allies.Player(k)
            if p and not (ns.Roster and ns.Roster.Known(e.name)) then
                local c = p.chars[k]
                e.tag, e.detail = "ally", CharDetail(p, k, c)
                e.class, e.level = e.class or c.k, e.level or c.l
            end
        end
    end
    return nil
end

function CA.Kicker(ctx, guild)
    if ctx.circle ~= "allies" then return nil end
    local A = ns.Allies
    local n, asking = 0, 0
    for _, p in ipairs(A.List()) do
        if p.st == "ok" then n = n + 1 elseif p.st == "req" then asking = asking + 1 end
    end
    local k = n == 0 and "No allies yet" or (Words(n) .. (n == 1 and " ally" or " allies"))
    if asking > 0 then k = k .. " \194\183 " .. Words(asking):lower() .. " asking" end
    return k
end

---------------------------------------------------------------------------
-- Accept and Decline on a request's second line
---------------------------------------------------------------------------

local function Buttons(sheet, i, win)
    sheet.allyBtns = sheet.allyBtns or {}
    local b = sheet.allyBtns[i]
    if b then return b end
    local ch, ox, oy = sheet.child, win[1], win[2]
    b = {
        acc = Book.RowButton(ch, function(self) if self.p then ns.Allies.Accept(self.p) end end, ch, ox, oy),
        dec = Book.RowButton(ch, function(self) if self.p then ns.Allies.Decline(self.p) end end, ch, ox, oy),
    }
    made[#made + 1] = b.acc
    made[#made + 1] = b.dec
    sheet.allyBtns[i] = b
    return b
end

local function RowHook(r, e, y, sheet, win, i)
    if not r then
        for j = i, #(sheet.allyBtns or {}) do sheet.allyBtns[j].acc:Hide() sheet.allyBtns[j].dec:Hide() end
        return
    end
    local b = sheet.allyBtns and sheet.allyBtns[i]
    if not e.ask then
        if b then b.acc:Hide() b.dec:Hide() end
        return
    end
    b = Buttons(sheet, i, win)
    local g = LG.WILDS.guild
    local function SetAt(btn, label, x1)
        btn.p = e.player
        local lv = r.frame:GetFrameLevel() + 3
        btn:SetFrameLevel(lv)
        btn.label:GetParent():SetFrameLevel(lv + 2) -- its label stays above it
        return btn:Set(label, x1, y + 17)
    end
    local x = SetAt(b.dec, "Decline", g.fallen)
    x = SetAt(b.acc, "Accept", x - 4)
    -- the detail ends before the buttons
    local text = e.detail or ""
    while #text > 4 and Wpx(r.detail) > x - G.gap - g.name do
        text = LG.Shorten(text)
        Set(r.detail, text)
    end
end

---------------------------------------------------------------------------
-- Under the list: Add an ally..., and how to manage the rest
---------------------------------------------------------------------------

local function Build(P7)
    local L = P7.inner[1]
    ui = { L = L }
    local b = CreateFrame("Button", nil, L, "UIPanelButtonTemplate")
    b:SetScript("OnClick", function() ns.Allies.AskName() end)
    ui.add = b
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints(b)
    over:SetFrameLevel(b:GetFrameLevel() + 2)
    ui.addText = Book.Str(over, "friz", G.add.px, { 255, 209, 0 })
    Book.Shadow(ui.addText)
    Set(ui.addText, "Add an ally...")
    ui.help = Book.Str(L, "gari", G.help.px, Book.FADED2)
    Set(ui.help, "Click a name to whisper, hide or remove them.")
end

function CA.Hide(P7)
    for _, b in ipairs(made) do b:Hide() end
    if ui then ui.add:Hide() ui.addText:Hide() ui.help:Hide() end
end

function CA.Prepare(P7, ctx)
    if ctx.circle == "allies" then P7.rowHook = RowHook end
end

-- Lay the foot under the list's frame; true when it took the room (so
-- no emblem).
function CA.Foot(P7, ctx, foot)
    if ctx.circle ~= "allies" then return false end
    if not ui then Build(P7) end
    local a = G.add
    local x0, y0 = a.cx - a.w / 2, foot + a.dy
    Book.Box(ui.add, x0, y0, x0 + a.w, y0 + a.h)
    Put(ui.addText, a.cx, y0 + a.h / 2 + 5, "m", ui.L)
    local any = false
    for _, p in ipairs(ns.Allies.List()) do any = true break end
    Set(ui.help, any and "Click a name to whisper, hide or remove them." or "Both of you need Warpath 3.8.7 or later.")
    Put(ui.help, a.cx, foot + G.help.dy, "m")
    ui.add:Show() ui.addText:Show() ui.help:Show()
    return true
end

ns.ChronAllies = CA
