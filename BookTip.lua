local ADDON, ns = ...
local Book = ns.Book

---------------------------------------------------------------------------
-- The Chronicle's tooltip (visual-language.md, section 8b; Joe, 2026-12-22,
-- on the hairline tooltip he picked 2026-12-18). The game's own GameTooltip
-- in one of seven types (person, place, outing, loot, figure, honour,
-- control), always in this order:
--   the emblem beside the name, then what it is (white, then grey)
--   a gilt hairline, then the figures: grey label left, value right, the
--     main one gold, a death red; a share has a bar
--   a gilt hairline, then the detail
--   the hint last, green: "Click to ..."
-- Any page or tab can build one:
--   Tip.Open(owner)  Tip.Emblem(Tip.CREST.Horde)  Tip.Title(name)
--   Tip.What(..)  Tip.Rule()  Tip.Fig(..)  Tip.Bar(..)  Tip.Hint(..)
--   Tip.Show()       -- places the emblem and the bars, then shows it
-- The edge and the face go back to the game's own when the tooltip hides or is taken
-- by anyone else, so the game's and other addons' tooltips are untouched.
---------------------------------------------------------------------------
local Tip = {}
Book.Tip = Tip
Tip.EDGE = { 1, 0.82, 0 }                -- the war table's gold edge
-- a face of our own over the game's: its is see-through, and the book's text
-- read through it (Joe, 2026-12-22)
Tip.FACE = { 0.045, 0.045, 0.07, 0.97 }
Tip.HAIR = { 1, 0.82, 0, 0.75 }          -- the hairline (art director: not too quiet)
Tip.WHAT = { 1, 1, 1 }
Tip.GREY = { 0.8, 0.8, 0.8 }
Tip.LABEL = { 0.63, 0.63, 0.63 }
Tip.HEAD = { 1, 0.82, 0 }
Tip.HINT = { 0.1, 1, 0.1 }
Tip.DEATH = { 1, 0.5, 0.4 }
Tip.GRUDGE = { 0.8, 0.25, 0.2 }
Tip.WON = { 0.12, 1, 0 }
Tip.ICON = 18
Tip.BAR = { w = 74, h = 7, gap = 10, rest = { 0.59, 0.55, 0.47 } }   -- rest: a bar that isn't the main one
-- a laurel's tier in the game's item-quality colours, as WoW players read them
Tip.TIER = { common = { 1, 1, 1 }, uncommon = { 0.12, 1, 0 }, rare = { 0, 0.44, 0.87 } }

local dressed, opening, hooked = false, false, false
local rules, nrules = {}, 0
local head, inHead, emblem = {}, true, nil   -- the lines before the first rule or figure ({ n, text }); the emblem beside them
local bars, nbars, pool = {}, 0, {}
local chip, face

local function Edge(r, g, b)
    local t = GameTooltip
    local ns9 = t.NineSlice
    if type(ns9) == "table" and type(ns9.SetBorderColor) == "function" then ns9:SetBorderColor(r, g, b)
    elseif type(t.SetBackdropBorderColor) == "function" then t:SetBackdropBorderColor(r, g, b) end
end
local function Undress()
    for i = 1, nrules do rules[i]:Hide() end
    for _, b in ipairs(pool) do for _, x in ipairs(b) do x:Hide() end end
    if chip then for _, x in ipairs(chip) do x:Hide() end end
    if face then face:Hide() end
    nrules, nbars, head, inHead, emblem = 0, 0, {}, true, nil
    if not dressed then return end
    dressed = false
    local c = TOOLTIP_DEFAULT_COLOR
    Edge(c and c.r or 1, c and c.g or 1, c and c.b or 1)
end
Tip.Undress = Undress

-- Inside the game's border, under every line.
local function Face()
    local t = GameTooltip
    if type(t.CreateTexture) ~= "function" then return end
    if not face then
        face = t:CreateTexture(nil, "BACKGROUND", nil, 7)
        face:SetPoint("TOPLEFT", t, "TOPLEFT", 4, -4)
        face:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -4, 4)
        face:SetColorTexture(Tip.FACE[1], Tip.FACE[2], Tip.FACE[3], Tip.FACE[4])
    end
    face:Show()
end

-- Open the tooltip on owner (as GameTooltip:SetOwner) and dress it.
function Tip.Open(owner, anchor)
    local t = GameTooltip
    if not t then return end
    if not hooked then
        hooked = true
        if type(t.HookScript) == "function" then t:HookScript("OnHide", Undress) end
        if type(hooksecurefunc) == "function" then hooksecurefunc(t, "SetOwner", function() if not opening then Undress() end end) end
    end
    opening = true
    t:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    opening = false
    Undress()
    dressed = true
    Face()
    Edge(Tip.EDGE[1], Tip.EDGE[2], Tip.EDGE[3])
end

---------------------------------------------------------------- lines

local function Count()
    local t = GameTooltip
    return type(t.NumLines) == "function" and tonumber(t:NumLines() or 0) or 0
end
-- The client's font string for a line; nil where there is none.
local function Str(side, n)
    local fs = _G["GameTooltipText" .. side .. n]
    return type(fs) == "table" and fs or nil
end
local function Line(text, c, wrap)
    GameTooltip:AddLine(text, c[1], c[2], c[3], wrap)
    if inHead then head[#head + 1] = { n = Count(), text = text } end
end

-- An inline emblem from the book's art: file under Art/book, the cell's
-- pixel box in it, the file's size, and an optional tint (0-1).
function Tip.Icon(file, x0, y0, x1, y1, w, h, tint)
    local s = ("|T%s%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d"):format(Book.ART, file, Tip.ICON, Tip.ICON, w, h, x0, x1, y0, y1)
    if tint then s = s .. (":%d:%d:%d"):format(tint[1] * 255, tint[2] * 255, tint[3] * 255) end
    return s .. "|t "
end
-- A stretch of nothing in a line (the foot of faction.tga is clear).
local function Air(w)
    return ("|T%sfaction:1:%d:0:0:512:512:8:24:470:486|t"):format(Book.ART, math.floor(w + 0.5))
end

-- The emblem beside the head's lines, on a chip of the book's paper:
-- { file, x0, y0, x1, y1, w, h, tint }, a cell of the book's art.
Tip.CREST = { Alliance = { "faction", 265, 3, 374, 125, 512, 512 }, Horde = { "faction", 393, 3, 502, 125, 512, 512 } }
Tip.INK = { 0.26, 0.15, 0.05 }           -- white art printed in ink
function Tip.Cell(file, k, w, h, tint, inset)
    local across, i = w / 128, inset or 0
    local x, y = (k % across) * 128, math.floor(k / across) * 128
    return { file, x + i, y + i, x + 128 - i, y + 128 - i, w, h, tint }
end
function Tip.Emblem(e) emblem = e end
-- a class's own icon from the game, for someone whose side isn't known
function Tip.Class(class)
    if not class or class == "" or class:lower() == "unknown" then return nil end
    return { "Interface\\Icons\\ClassIcon_" .. class, 5, 5, 59, 59, 64, 64 }
end

function Tip.Title(text, c, icon) Line((icon or "") .. text, c or Tip.WHAT) end
function Tip.What(text, c) Line(text, c or Tip.WHAT) end
function Tip.Note(text, wrap) Line(text, Tip.GREY, wrap) end
function Tip.Head(text) Line(text, Tip.HEAD) end
function Tip.State(text, c) Line(text, c or Tip.WHAT) end
function Tip.Fig(label, value, c, lc)
    c, lc = c or Tip.WHAT, lc or Tip.LABEL
    inHead = false
    GameTooltip:AddDoubleLine(label, tostring(value), lc[1], lc[2], lc[3], c[1], c[2], c[3])
end
-- A figure with its share (0-1) as a bar between the two. fill: the bar's colour (gold).
function Tip.Bar(label, share, value, c, lc, fill)
    Tip.Fig(label, value, c, lc)
    nbars = nbars + 1
    bars[nbars] = { n = Count(), share = math.max(0, math.min(1, share or 0)), value = tostring(value), fill = fill or Tip.HEAD }
end
-- the gilt hairline: a spacer line with a gold rule across its middle
function Tip.Rule()
    local t = GameTooltip
    inHead = false
    t:AddLine(" ")
    local fs = Str("Left", Count())
    if not fs or type(t.CreateTexture) ~= "function" then return end
    nrules = nrules + 1
    local r = rules[nrules]
    if not r then r = t:CreateTexture(nil, "ARTWORK") rules[nrules] = r end
    r:SetColorTexture(Tip.HAIR[1], Tip.HAIR[2], Tip.HAIR[3], Tip.HAIR[4])
    r:ClearAllPoints()
    -- 6 px down the spacer line (12 px): its middle
    r:SetPoint("TOPLEFT", fs, "TOPLEFT", 0, -6)
    r:SetPoint("RIGHT", t, "RIGHT", -10, 0)
    r:SetHeight(1)
    r:Show()
end
function Tip.Hint(text)
    inHead = false
    GameTooltip:AddLine(" ")
    Line(text, Tip.HINT)
end

---------------------------------------------------------------- showing it

local function Paint(x, c, k) x:SetColorTexture(c[1] * (k or 1), c[2] * (k or 1), c[3] * (k or 1), c[4] or 1) end

-- The head's lines are set in from the left by the chip's width.
local function LayEmblem(lines)
    local t, e = GameTooltip, emblem
    local first = lines[1] and Str("Left", lines[1].n)
    if not (first and type(t.CreateTexture) == "function") then return end
    local side = #lines >= 3 and 36 or #lines == 2 and 27 or 16
    for _, l in ipairs(lines) do
        local fs = Str("Left", l.n)
        if fs then fs:SetText(Air(side + 8) .. l.text) end      -- our own words, never read back (see Width)
    end
    chip = chip or { t:CreateTexture(nil, "ARTWORK", nil, 1), t:CreateTexture(nil, "ARTWORK", nil, 2), t:CreateTexture(nil, "ARTWORK", nil, 3) }
    Paint(chip[1], { 0.91, 0.75, 0.29 })
    Paint(chip[2], { 0.87, 0.73, 0.49 })
    chip[3]:SetTexture(e[1]:find("^Interface") and e[1] or Book.ART .. e[1])
    chip[3]:SetTexCoord(e[2] / e[6], e[4] / e[6], e[3] / e[7], e[5] / e[7])
    local tint = e[8] or Tip.WHAT
    chip[3]:SetVertexColor(tint[1], tint[2], tint[3], 1)
    for i, x in ipairs(chip) do
        local pad = i == 1 and 0 or i == 2 and 1 or 2
        x:ClearAllPoints()
        x:SetPoint("TOPLEFT", first, "TOPLEFT", pad, -pad)
        x:SetSize(side - 2 * pad, side - 2 * pad)
        x:Show()
    end
end

-- A line's width. The lines are the game's own, and one that has held a value
-- the client hides (a mob's name, in the game's tooltip) keeps its width and
-- text hidden for good, whatever it holds now: then the text is measured in a
-- font string of ours, in the same font.
local ruler
local function Width(fs, text)
    local w = fs:GetStringWidth()
    if not ns.Secret(w) then return w or 0 end
    ruler = ruler or CreateFrame("Frame", nil, UIParent):CreateFontString(nil, "ARTWORK", "GameTooltipText")
    ruler:SetText(text)
    return ruler:GetStringWidth() or 0
end

-- Every bar in one column, clear of the widest value beside it.
local function LayBars()
    local B, t, wide = Tip.BAR, GameTooltip, 0
    if type(t.CreateTexture) ~= "function" then return end
    for i = 1, nbars do
        local fs = Str("Right", bars[i].n)
        if not fs then return end
        bars[i].w = Width(fs, bars[i].value)
        wide = math.max(wide, bars[i].w)
    end
    for i = 1, nbars do
        local e, b = bars[i], pool[i]
        local fs = Str("Right", e.n)
        fs:SetText(Air(B.w + 2 * B.gap + wide - e.w) .. e.value)      -- the line keeps the bar's room
        if not b then
            b = {}
            for k = 1, 4 do b[k] = t:CreateTexture(nil, "ARTWORK", nil, k) end   -- edge, well, fill, its lit top
            pool[i] = b
        end
        Paint(b[1], { 0.43, 0.36, 0.2 })
        Paint(b[2], { 0.05, 0.05, 0.08 })
        Paint(b[3], e.fill, 0.82)
        Paint(b[4], e.fill)
        local full = (B.w - 2) * e.share
        for k, x in ipairs(b) do
            local pad = k == 1 and 0 or 1
            x:ClearAllPoints()
            x:SetPoint("TOPLEFT", fs, "RIGHT", -(wide + B.gap + B.w) + pad, B.h / 2 - pad)
            x:SetSize(k == 1 and B.w or k == 2 and B.w - 2 or math.max(1, full), k == 1 and B.h or k == 4 and 1.5 or B.h - 2)
            x:SetShown(k < 3 or full > 0)
        end
    end
end

function Tip.Show()
    if emblem then LayEmblem(head) end
    if nbars > 0 then LayBars() end
    emblem, nbars = nil, 0                -- laid once, however often it's shown
    GameTooltip:Show()
end

---------------------------------------------------------------- words

function Tip.Times(n) return n == 1 and "once" or n == 2 and "twice" or (n .. " times") end
-- "Dec 20", and "Dec 20, 5:04 PM"
function Tip.Day(t)
    local d = date("*t", t)
    return ns.MonthName(d.month):sub(1, 3) .. " " .. d.day
end
function Tip.When(t)
    local d = date("*t", t)
    return ("%s, %d:%02d %s"):format(Tip.Day(t), d.hour % 12 == 0 and 12 or d.hour % 12, d.min, d.hour < 12 and "AM" or "PM")
end
-- The first max of a list, then "and N more".
function Tip.List(list, max, draw)
    for i = 1, math.min(max, #list) do draw(list[i], i) end
    if #list > max then Tip.Note("and " .. (#list - max) .. " more") end
end
-- A control: its name, one line on what it does; why: the reason it's grey.
function Tip.Control(owner, anchor, name, text, why)
    if not GameTooltip then return end
    Tip.Open(owner, anchor or "ANCHOR_TOP")
    Tip.Title(name, why and Tip.LABEL or nil)
    if text then Tip.Note(text, true) end
    if why then GameTooltip:AddLine(why, Tip.DEATH[1], Tip.DEATH[2], Tip.DEATH[3], true) end
    Tip.Show()
end

---------------------------------------------------------------- a person

-- When and where a foe last crossed swords with you, or was last seen: the
-- campaigns kept, and a grudge's sightings.
local function LastMet(key, t, z)
    local db = ns.db
    local function See(t2, z2) if type(t2) == "number" and (not t or t2 > t or (t2 == t and not z)) then t, z = t2, z2 end end
    local function Read(c)
        for _, list in ipairs({ c and c.kl or {}, c and c.dl or {} }) do
            for _, e in ipairs(list) do if e.f == key then See(e.t, e.z) end end
        end
    end
    for _, c in ipairs(db and db.campaigns or {}) do Read(c) end
    Read(db and db.campaign)
    local g = ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(key)
    if g and type(g.seen) == "table" then See(g.seen.t, g.seen.z) end
    return t, z
end

-- Everyone's tooltip, the same wherever the name is: who they are, then
-- what is between you. who: Book.WhoIs's table, or
--   name, key ("First-Last"), class, level, race, guild, side, me, mine
--   slain, slew: in the campaign on the page; last, lastz: when and where you met
--   runs, lastRun, place: dungeons done together; share: of how many of the page's runs
--   often: { { place, n } }, unplaced: runs whose place isn't known, won: { item, q, t }; lines: more figures ({ label, value, colour })
--   with: they play on your side; rank, quote, shot, tag, hint
-- me: whose campaign it is, when it isn't yours.
function Tip.Person(who, me)
    local name = who.name or ns.DisplayName(who.key) or who.text or "Unknown"
    local c = { 0.9, 0.9, 0.9 }
    if who.class and who.class ~= "unknown" and ns.ClassColor then c = { ns.ClassColor(who.class) } end
    local yours = not me or me == "You" or me == ns.myName
    -- the side's crest where the book knows it: yours, or a foe's (the other side)
    local ok, mine = pcall(UnitFactionGroup, "player")
    if not ok or type(mine) ~= "string" then mine = nil end
    local key, self = who.key, who.me or who.mine
    local db, gdb = ns.db, ns.gdb
    -- a groupmate is no foe: a killer the game hid can be blamed on whoever was targeted last
    local ours = self or who.with
    local slain = not ours and yours and key and db and db.victims and db.victims[key] or 0
    local slew = not ours and yours and key and gdb and gdb.killers and gdb.killers[key] or 0
    slain, slew = math.max(slain, who.slain or 0), math.max(slew, who.slew or 0)
    local grudge = not self and key and ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(key)
    local foe = slain > 0 or slew > 0 or grudge or who.foe
    local side = who.side or ((self or who.with) and mine) or (foe and mine and (mine == "Horde" and "Alliance" or "Horde")) or nil
    Tip.Emblem(Tip.CREST[side] or Tip.Class(who.class))
    Tip.Title(name, c)
    local level = type(who.level) == "number" and who.level > 0 and who.level or nil
    local desc = ns.Foes and ns.Foes.Describe and ns.Foes.Describe(level, who.race, who.class ~= "unknown" and who.class or nil) or ""
    if desc ~= "" then Tip.What((level and "Level " or "") .. desc) end
    if who.guild then Tip.Note("<" .. who.guild .. ">") end
    if who.rank then Tip.Note(who.rank) end
    if who.me then Tip.Note("You") elseif who.mine then Tip.Note("One of your characters") end

    local figs = {}
    local function Add(...) figs[#figs + 1] = { ... } end
    if slain > 0 then Add((yours and "You" or me) .. " slew them", Tip.Times(slain), Tip.HEAD) end
    if slew > 0 then Add("They slew " .. (yours and "you" or me), Tip.Times(slew), Tip.DEATH) end
    if yours and (who.slain or who.slew) and ((who.slain or 0) ~= slain or (who.slew or 0) ~= slew) then
        local bits = {}
        if (who.slain or 0) > 0 then bits[#bits + 1] = "slain " .. Tip.Times(who.slain) end
        if (who.slew or 0) > 0 then bits[#bits + 1] = "slew you " .. Tip.Times(who.slew) end
        if #bits > 0 then Add("This campaign", table.concat(bits, ", ")) end
    end
    if who.runs then
        if (who.share or 0) >= who.runs then figs[#figs + 1] = { "Runs together", ("%d of %d"):format(who.runs, who.share), Tip.HEAD, who.runs / who.share }
        else Add("Runs together", who.runs, Tip.HEAD) end
    end
    for _, l in ipairs(who.lines or {}) do Add(l[1], l[2], l[3]) end
    if who.lastRun then Add("Last together", Tip.Day(who.lastRun) .. (who.place and ", " .. who.place or "")) end
    if foe and yours and key then
        local t, z = LastMet(key, who.last, who.lastz)
        if t then Add("Last met", Tip.Day(t) .. (z and ns.MapName(z) and ", " .. ns.MapName(z) or "")) end
    end
    if who.shot then Add("Screenshot", "#" .. who.shot) end
    if #figs > 0 or grudge or who.tag or who.quote then Tip.Rule() end
    for _, f in ipairs(figs) do if f[4] then Tip.Bar(f[1], f[4], f[2], f[3]) else Tip.Fig(f[1], f[2], f[3]) end end
    local often = who.often or {}
    if who.won then Tip.Fig("Their best win", who.won[1], who.won[2]) end
    if #often > 0 then
        Tip.Rule()
        Tip.Head("Most often in")
        for i = 1, math.min(3, #often) do Tip.Bar(often[i][1], often[i][2] / often[1][2], often[i][2], nil, Tip.WHAT, Tip.BAR.rest) end
        -- the rest in runs too, so the list adds up to the total
        local more = 0
        for i = 4, #often do more = more + often[i][2] end
        if more > 0 then Tip.Note(("and %d more in %s"):format(more, #often == 4 and often[4][1] or (#often - 3) .. " other places")) end
        if who.unplaced then Tip.Note(who.unplaced == 1 and "One older run: its place wasn't kept." or who.unplaced .. " older runs: their places weren't kept.") end
    end
    if grudge then Tip.State("Grudge held", Tip.GRUDGE) end
    if who.tag then Tip.State(who.tag, Tip.HEAD) end
    if who.quote then Tip.Note(who.quote, true) end
    if who.hint then Tip.Hint(who.hint) elseif who.waypoint then Tip.Hint("Click to set a waypoint here") end
end

-- The same, opened on owner: prose and rows alike.
function Book.FoeTooltip(owner, who, me)
    if not who or not GameTooltip then return end
    Tip.Open(owner, "ANCHOR_RIGHT")
    Tip.Person(who, me)
    Tip.Show()
end
