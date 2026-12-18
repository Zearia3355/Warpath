-- Warpath: the Atlas on the world map (3.9.0)
-- A map mode you open (the "Atlas" layer, off by default), replacing the
-- gilt roads. Joe, 2026-12-16: "my actual travel, sort of like etched into
-- the map", a cool feature to look at, not always on; which lands you travel
-- through and which dungeons you run. While it's open the trail, haze, pins
-- and the rest step aside (Map.lua). Approved look (Joe, 08:51Z; the
-- stylist's treatment C, the art director's specs, visual-language 10a):
--   * roads in fine sepia ink, darker and wider with use, never metal; the
--     lesser ones (strength under Atlas.LESSER) dotted; no cities
--   * on a continent, a sepia wash over the six lands you travel most
--   * each dungeon you ran: a portcullis on a paper roundel, its name, and
--     "14 runs" in italic; hover for its record
--   * a title cartouche (top right): book card stock, double rule, rubric
--     corner lozenges, a gilt lip, the compass; "THE TRAVELS OF", the name in
--     rubric, an ornament, "N miles in <land>"
--   * a key card (bottom left): ridden often / once or twice / a dungeon
-- Everything is sized for a 1002 px wide map and scaled with the canvas.
local ADDON, ns = ...

local AM = {}
ns.AtlasMap = AM

local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\"
local FONT = {
    friz = "Fonts\\FRIZQT__.TTF",
    morph = "Fonts\\MORPHEUS.TTF",
    gari = ART:gsub("Art\\$", "") .. "Fonts\\EBGaramond-Italic.ttf",
    garb = ART:gsub("Art\\$", "") .. "Fonts\\EBGaramond-Bold.ttf",
}
local function C255(t) return t[1] / 255, t[2] / 255, t[3] / 255 end
local INK = { 58, 32, 10 }
local SEPIA = { 60, 40, 18 }
local RUBRIC = { 150, 34, 16 }
local FADED = { 110, 84, 52 }
local PAPER = { 238, 222, 186 }     -- the book's card stock
local GILT = { 214, 170, 74 }
local WASH = { 84, 52, 20 }      -- darker sepia (art director: read at a glance)
local WASH_MAX, WASH_MIN, WASH_LANDS = 0.6, 0.5, 6

AM.G = {
    -- the cartouche: right edge and top, 1002 px map
    title = { w = 214, h = 118, right = 12, top = 12, rule = { 4, 7 }, compass = 40 },
    key = { w = 238, h = 82, left = 12, bottom = 12, row = 20, sample = 34 },
    door = { r = 9, label = 13, runs = 12, gap = 6 },
    dash = { 3, 2.5 }, dotMin = 1.4,
}

local overlay
local tex, texN = {}, 0      -- solid and art textures, pooled
local fs, fsN = {}, 0        -- font strings
local hots, hotN = {}, 0     -- hover frames over doors
local K = 1                  -- canvas px per design px

local function Tex(layer, sub)
    texN = texN + 1
    local t = tex[texN]
    if not t then
        t = overlay:CreateTexture(nil, "ARTWORK")
        tex[texN] = t
    end
    t:SetDrawLayer(layer or "ARTWORK", sub or 4)
    t:SetTexture(nil)
    t:SetTexCoord(0, 1, 0, 1)
    t:SetBlendMode("BLEND")
    t:SetVertexColor(1, 1, 1, 1)
    t:SetAlpha(1)
    t:ClearAllPoints()
    if t.mask then t:RemoveMaskTexture(t.mask) t.mask = nil end
    t:Show()
    return t
end

local function Solid(col, a, x0, y0, x1, y1, sub)
    local t = Tex("ARTWORK", sub or 5)
    t:SetColorTexture(col[1] / 255, col[2] / 255, col[3] / 255, a or 1)
    t:SetPoint("TOPLEFT", overlay, "TOPLEFT", x0, -y0)
    t:SetSize(math.max(0.01, x1 - x0), math.max(0.01, y1 - y0))
    return t
end

local function Text(face, px, col, text, x, y, anchor, shadow)
    fsN = fsN + 1
    local f = fs[fsN]
    if not f then
        -- a game font first: the addon's own .ttf only applies once loaded
        -- (its first SetFont starts the load and leaves the string as it was)
        f = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f:SetFont(FONT[face], px * K, "")
        fs[fsN] = f
    end
    f:SetFont(FONT[face], px * K, "")
    f:SetTextColor(C255(col))
    f:SetShadowOffset(0, 0)
    f:SetText(text)
    f:ClearAllPoints()
    -- y: the baseline, as in the book's kit; a font's box runs ~0.8 em above it
    local top = y - px * K * 0.82
    if anchor == "m" then f:SetPoint("TOP", overlay, "TOPLEFT", x, -top)
    elseif anchor == "r" then f:SetPoint("TOPRIGHT", overlay, "TOPLEFT", x, -top)
    else f:SetPoint("TOPLEFT", overlay, "TOPLEFT", x, -top) end
    f:Show()
    return f
end

local function Width(f) return f:GetStringWidth() or 0 end

---------------------------------------------------------------------------
-- Ink
---------------------------------------------------------------------------

local function Line(D, thick, col, a, x1, y1, x2, y2, sub)
    local r, g, b = C255(col)
    -- Map.lua's lines take overlay offsets: y up, so negated
    return D.put(sub or 5, "BLEND", thick, r, g, b, a, x1, -y1, x2, -y2)
end

local function Dotted(D, thick, a, x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then return end
    local dash, gap = AM.G.dash[1] * K, AM.G.dash[2] * K
    thick = math.max(thick, AM.G.dotMin * K)
    local d = 0
    while d < len and D.nl < D.budget do
        local e = math.min(len, d + dash)
        local ax, ay, bx, by = x1 + dx * d / len, y1 + dy * d / len, x1 + dx * e / len, y1 + dy * e / len
        D.roads[#D.roads + 1] = { Line(D, thick, SEPIA, a, ax, ay, bx, by), ax, ay, bx, by }
        d = e + gap
    end
end

local function Roads(D, scene)
    local A, w, h = ns.Atlas, D.w, D.h
    for _, e in ipairs(scene.zones) do
        local id = e.p.mapID
        if not A.CITY[id] then
            local p = e.p
            local sx, sy, ox, oy = p.sx * w, p.sy * h, p.ox * w, p.oy * h
            A.Stretches(e.z, function(ax, ay, bx, by, L)
                if D.nl >= D.budget then return end
                local wd, al = A.Weight(L)
                local x1, y1, x2, y2 = ox + ax * sx, oy + ay * sy, ox + bx * sx, oy + by * sy
                if L < A.LESSER then Dotted(D, wd * K, al, x1, y1, x2, y2)
                else D.roads[#D.roads + 1] = { Line(D, wd * K, SEPIA, al, x1, y1, x2, y2), x1, y1, x2, y2 } end
            end)
        end
    end
end

---------------------------------------------------------------------------
-- The wash: the lands you travel most, on a continent
---------------------------------------------------------------------------

local masks = {}
local function Mask(id)
    local m = masks[id]
    if not m then
        m = overlay:CreateMaskTexture()
        masks[id] = m
    end
    local RD = ns.ReplayDraw
    local art = RD and RD.MaskArt and RD.MaskArt(id) or (ART .. "replay\\soft")
    m:SetTexture(art, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    return m
end

local function Wash(D, scene)
    local A = ns.Atlas
    if not (scene.viewed == 1414 or scene.viewed == 1415) then return {} end
    local order = {}
    for _, e in ipairs(scene.zones) do
        local id = e.p.mapID
        if not A.CITY[id] and A.Miles(id) > 0 then order[#order + 1] = e end
    end
    table.sort(order, function(a, b) return A.Miles(a.p.mapID) > A.Miles(b.p.mapID) end)
    local top = {}
    local most = order[1] and A.Miles(order[1].p.mapID) or 1
    for i = 1, math.min(WASH_LANDS, #order) do
        local e = order[i]
        local p = e.p
        local x0, y0 = p.ox * D.w, p.oy * D.h
        local t = Solid(WASH, WASH_MAX * (WASH_MIN + (1 - WASH_MIN) * A.Miles(p.mapID) / most), x0, y0, x0 + p.sx * D.w, y0 + p.sy * D.h, 1)
        t:SetDrawLayer("BORDER", 1)
        local m = Mask(p.mapID)
        m:ClearAllPoints()
        m:SetAllPoints(t)
        t:AddMaskTexture(m)
        t.mask = m
        top[p.mapID] = true
    end
    return top
end

---------------------------------------------------------------------------
-- Dungeons
---------------------------------------------------------------------------

local function DoorTip(self)
    local d = self.door
    if not (d and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(d.name, 1, 1, 1)
    GameTooltip:AddLine("Dungeon, entered from " .. (ns.MapName and ns.MapName(d.zone) or "?"), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(d.runs .. (d.runs == 1 and " run" or " runs"), 1, 0.82, 0)
    GameTooltip:AddLine(d.bosses .. (d.bosses == 1 and " boss" or " bosses") .. " felled, " .. d.deaths
        .. (d.deaths == 1 and " death" or " deaths") .. " inside", 0.8, 0.8, 0.8)
    if d.last then GameTooltip:AddLine("Last run " .. ns.Atlas.When(d.last), 0.8, 0.8, 0.8) end
    if d.best then GameTooltip:AddLine("Fastest run " .. (d.bestOld and "about " or "") .. math.max(1, math.floor(d.best / 60 + 0.5)) .. " min", 0.8, 0.8, 0.8) end
    GameTooltip:Show()
end

local function Hot(d, x0, y0, x1, y1)
    hotN = hotN + 1
    local b = hots[hotN]
    if not b then
        b = CreateFrame("Frame", nil, overlay)
        b:EnableMouse(true)
        if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end
        b:SetScript("OnEnter", DoorTip)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        hots[hotN] = b
    end
    b.door = d
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", overlay, "TOPLEFT", x0, -y0)
    b:SetSize(x1 - x0, y1 - y0)
    b:Show()
    return b
end

local function Portcullis(D, x, y)
    local R, th = 5 * K, 1.4 * K
    local px, py = {}, {}
    for k = 0, 6 do
        local a = math.pi * k / 6
        px[k], py[k] = x - R * math.cos(a), y - K - R * math.sin(a)
    end
    for k = 1, 6 do Line(D, th, INK, 1, px[k - 1], py[k - 1], px[k], py[k], 6) end
    Line(D, th, INK, 1, x - R, y - K, x - R, y + R, 6)
    Line(D, th, INK, 1, x + R, y - K, x + R, y + R, 6)
    Line(D, 1.6 * K, INK, 1, x - R - K, y + R, x + R + K, y + R, 6)
    for _, bx in ipairs({ x - 2 * K, x, x + 2 * K }) do Line(D, K, INK, 0.9, bx, y - 4 * K, bx, y + R, 6) end
    Line(D, K, INK, 0.9, x - R, y + K, x + R, y + K, 6)
end

local function Overlaps(a, list)
    for _, b in ipairs(list) do
        if a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] then return true end
    end
    return false
end

local function Doors(D, scene, taken)
    local A, g = ns.Atlas, AM.G.door
    D.doors = {}
    -- every door first, so no name lands on another's roundel
    local placed = {}
    for _, d in ipairs(A.Doors()) do
        local p = scene.proj[d.zone]
        if p == nil then p = ns.MapProj and ns.MapProj(scene, d.zone) end
        if p then
            local x, y = (p.ox + d.x * p.sx) * D.w, (p.oy + d.y * p.sy) * D.h
            if x >= 0 and x <= D.w and y >= 0 and y <= D.h then
                local r = g.r * K
                placed[#placed + 1] = { d = d, x = x, y = y }
                taken[#taken + 1] = { x - r - K, y - r - K, x + r + K, y + r + K }
            end
        end
    end
    for _, pl in ipairs(placed) do
        local d, x, y = pl.d, pl.x, pl.y
        do
            do
                -- the paper roundel, edged in ink
                local r = g.r * K
                local o = Tex("ARTWORK", 3)
                o:SetTexture(ns.C.TEX_DOT)
                o:SetVertexColor(C255(INK))
                o:SetAlpha(0.55)
                o:SetPoint("CENTER", overlay, "TOPLEFT", x, -y)
                o:SetSize(2 * r + 4 * K, 2 * r + 4 * K)
                local t = Tex("ARTWORK", 4)
                t:SetTexture(ns.C.TEX_DOT)
                t:SetVertexColor(C255(PAPER))
                t:SetPoint("CENTER", overlay, "TOPLEFT", x, -y)
                t:SetSize(2 * r + 2 * K, 2 * r + 2 * K)
                Portcullis(D, x, y)
                -- the name (bold, upright) with "N runs" in italic after it,
                -- right of the door, else left, else below
                local name = Text("garb", g.label, INK, d.name, 0, 0, "l")
                local runs = Text("gari", g.runs, FADED, d.runs .. (d.runs == 1 and " run" or " runs"), 0, 0, "l")
                local wn, wr = Width(name), Width(runs)
                local total = wn + 4 * K + wr
                local lh = g.label * K
                local tries = {
                    { x + r + g.gap * K, y + lh * 0.35 },
                    { x - r - g.gap * K - total, y + lh * 0.35 },
                    { x - total / 2, y + r + lh + 2 * K },
                    { x - total / 2, y - r - 6 * K },
                }
                local at, box
                for _, tr in ipairs(tries) do
                    local b = { tr[1] - 2 * K, tr[2] - lh, tr[1] + total + 2 * K, tr[2] + 4 * K }
                    if b[1] >= 0 and b[3] <= D.w and not Overlaps(b, taken) then at, box = tr, b break end
                end
                at = at or tries[1]
                box = box or { at[1], at[2] - lh, at[1] + total, at[2] + 4 * K }
                taken[#taken + 1] = box
                name:ClearAllPoints()
                name:SetPoint("TOPLEFT", overlay, "TOPLEFT", at[1], -(at[2] - lh * 0.82))
                runs:ClearAllPoints()
                runs:SetPoint("TOPLEFT", overlay, "TOPLEFT", at[1] + wn + 4 * K, -(at[2] - g.runs * K * 0.82))
                -- the words stand straight on the print, no paper halo
                -- (Joe, 3.9.0 test14: it read as white haze; style guide
                -- 10a): the road ink through them is knocked out (KnockOut)
                Hot(d, math.min(x - r, box[1]), math.min(y - r, box[2]), math.max(x + r, box[3]), math.max(y + r, box[4]))
                D.doors[#D.doors + 1] = { name = d.name, runs = d.runs, x = x, y = y, box = box }
            end
        end
    end
end

---------------------------------------------------------------------------
-- The cards: the title cartouche and the key
---------------------------------------------------------------------------

local function Lozenge(D, x, y, s, col)
    Line(D, 1.4 * K, col, 1, x - s, y, x, y - s, 7)
    Line(D, 1.4 * K, col, 1, x, y - s, x + s, y, 7)
    Line(D, 1.4 * K, col, 1, x + s, y, x, y + s, 7)
    Line(D, 1.4 * K, col, 1, x, y + s, x - s, y, 7)
end

-- A card of the book's stock: paper, a soft shadow, the printed double rule,
-- rubric lozenges at the corners and a gilt lip along the top and left.
local function Card(D, x0, y0, x1, y1, lozenges)
    local sh = Tex("ARTWORK", 0)
    sh:SetColorTexture(0, 0, 0, 0.28)
    sh:SetPoint("TOPLEFT", overlay, "TOPLEFT", x0 + 3 * K, -(y0 + 4 * K))
    sh:SetSize(x1 - x0, y1 - y0)
    local paper = Solid(PAPER, 0.96, x0, y0, x1, y1, 1)
    paper:SetDrawLayer("ARTWORK", 1)
    local grain = Tex("ARTWORK", 2)
    grain:SetTexture(ART .. "book\\book")
    grain:SetTexCoord(0.30, 0.42, 0.30, 0.38)
    grain:SetBlendMode("MOD")
    grain:SetAlpha(0.35)
    grain:SetPoint("TOPLEFT", overlay, "TOPLEFT", x0, -y0)
    grain:SetSize(x1 - x0, y1 - y0)
    local r1, r2 = AM.G.title.rule[1] * K, AM.G.title.rule[2] * K
    for _, i in ipairs({ r1, r2 }) do
        local th = i == r1 and 1.2 * K or 0.8 * K
        Line(D, th, INK, 0.75, x0 + i, y0 + i, x1 - i, y0 + i, 7)
        Line(D, th, INK, 0.75, x1 - i, y0 + i, x1 - i, y1 - i, 7)
        Line(D, th, INK, 0.75, x1 - i, y1 - i, x0 + i, y1 - i, 7)
        Line(D, th, INK, 0.75, x0 + i, y1 - i, x0 + i, y0 + i, 7)
    end
    Line(D, 1.5 * K, GILT, 0.7, x0, y0 + 0.75 * K, x1, y0 + 0.75 * K, 7)
    Line(D, 1.5 * K, GILT, 0.7, x0 + 0.75 * K, y0, x0 + 0.75 * K, y1, 7)
    if lozenges then
        local c = r2 + 1 * K
        for _, p in ipairs({ { x0 + c, y0 + c }, { x1 - c, y0 + c }, { x1 - c, y1 - c }, { x0 + c, y1 - c } }) do
            Lozenge(D, p[1], p[2], 3 * K, RUBRIC)
        end
    end
end

local function Ornament(D, cx, y, half)
    Line(D, K, RUBRIC, 0.8, cx - half, y, cx - 6 * K, y, 7)
    Line(D, K, RUBRIC, 0.8, cx + 6 * K, y, cx + half, y, 7)
    Lozenge(D, cx, y, 3 * K, RUBRIC)
end

local function Title(D, scene, taken)
    local g = AM.G.title
    local w, h = g.w * K, g.h * K
    local x1, y0 = D.w - g.right * K, g.top * K
    local x0, y1 = x1 - w, y0 + h
    Card(D, x0, y0, x1, y1, true)
    -- the compass, in the card's left part
    local cs = g.compass * K
    local c = Tex("ARTWORK", 3)
    c:SetTexture(ART .. "book\\compass")
    c:SetVertexColor(C255(INK))
    c:SetAlpha(0.85)
    c:SetPoint("CENTER", overlay, "TOPLEFT", x0 + 16 * K + cs / 2, -(y0 + h / 2))
    c:SetSize(cs, cs)
    local tx = x0 + 16 * K + cs + (w - 16 * K - cs) / 2 - 4 * K
    Text("friz", 9, FADED, "THE TRAVELS OF", tx, y0 + 30 * K, "m")
    local who = (ns.myName or UnitName and UnitName("player") or "?")
    Text("morph", 19, RUBRIC, who, tx, y0 + 56 * K, "m")
    Ornament(D, tx, y0 + 66 * K, 46 * K)
    local A, miles = ns.Atlas, 0
    local inLand = scene.viewed
    if scene.viewed == 1414 or scene.viewed == 1415 then
        for _, e in ipairs(scene.zones) do
            local id = e.p.mapID
            if not A.CITY[id] and e.p.sx < 0.9 then miles = miles + A.Miles(id) end
        end
    else
        miles = A.Miles(scene.viewed)
    end
    local land = ns.MapName and ns.MapName(inLand) or "?"
    Text("gari", 13, INK, ns.ChronLedger and ns.ChronLedger.Comma and ns.ChronLedger.Comma(miles) .. " miles in " .. land
        or (miles .. " miles in " .. land), tx, y0 + 92 * K, "m")
    taken[#taken + 1] = { x0, y0, x1, y1 }
end

local function Key(D, taken)
    local g = AM.G.key
    local x0, y1 = g.left * K, D.h - g.bottom * K
    local x1, y0 = x0 + g.w * K, y1 - g.h * K
    Card(D, x0, y0, x1, y1, false)
    local sx0, sx1 = x0 + 16 * K, x0 + (16 + g.sample) * K
    local tx = sx1 + 10 * K
    local y = y0 + 25 * K
    Line(D, 2.4 * K, SEPIA, 0.95, sx0, y - 4 * K, sx1, y - 4 * K, 7)
    Text("gari", 12, INK, "a road you ride often", tx, y, "l")
    y = y + g.row * K
    local d = sx0
    while d < sx1 do
        Line(D, AM.G.dotMin * K, SEPIA, 0.6, d, y - 4 * K, math.min(sx1, d + AM.G.dash[1] * K), y - 4 * K, 7)
        d = d + (AM.G.dash[1] + AM.G.dash[2]) * K
    end
    Text("gari", 12, INK, "a road you've ridden once or twice", tx, y, "l")
    y = y + g.row * K
    local cx, cy = (sx0 + sx1) / 2, y - 4 * K
    local t = Tex("ARTWORK", 6)
    t:SetTexture(ns.C.TEX_DOT)
    t:SetVertexColor(C255(PAPER))
    t:SetPoint("CENTER", overlay, "TOPLEFT", cx, -cy)
    t:SetSize(20 * K, 20 * K)
    Portcullis(D, cx, cy)
    Text("gari", 12, INK, "a dungeon you ran", tx, y, "l")
    taken[#taken + 1] = { x0, y0, x1, y1 }
end

---------------------------------------------------------------------------

-- Does the stretch a-b pass through the box (Liang-Barsky clipping)?
local function Crosses(ax, ay, bx, by, x0, y0, x1, y1)
    local t0, t1, dx, dy = 0, 1, bx - ax, by - ay
    for _, e in ipairs({ { -dx, ax - x0 }, { dx, x1 - ax }, { -dy, ay - y0 }, { dy, y1 - ay } }) do
        local pp, q = e[1], e[2]
        if pp == 0 then
            if q < 0 then return false end
        else
            local r = q / pp
            if pp < 0 then if r > t1 then return false elseif r > t0 then t0 = r end
            else if r < t0 then return false elseif r < t1 then t1 = r end end
        end
    end
    return true
end
AM.Crosses = Crosses

-- A dungeon's name cuts through the road ink: every road stroke through its
-- box (2 px round it) is hidden, as My Travels does. No paper fill.
local function KnockOut(D)
    local pad = 2 * K
    for _, r in ipairs(D.roads) do
        for _, d in ipairs(D.doors or {}) do
            local b = d.box
            if r[1] and Crosses(r[2], r[3], r[4], r[5], b[1] - pad, b[2] - pad, b[3] + pad, b[4] + pad) then
                r[1]:Hide()
                r.out = true
                break
            end
        end
    end
end

-- Draw the Atlas into the map's overlay; D is Map.lua's draw state (its
-- line pool and counts). D nil: hide what the Atlas drew.
function AM.Draw(ov, D, scene)
    overlay = ov
    texN, fsN, hotN = 0, 0, 0
    if D and ns.Atlas then
        K = D.w / 1002
        D.budget = (ns.C.LINE_BUDGET or 5000) - 200
        local taken = {}
        D.roads = {}
        Wash(D, scene)
        Roads(D, scene)
        Title(D, scene, taken)
        Key(D, taken)
        Doors(D, scene, taken)
        KnockOut(D)
        AM.last = D
    end
    for i = texN + 1, #tex do tex[i]:Hide() end
    for i = fsN + 1, #fs do fs[i]:Hide() end
    for i = hotN + 1, #hots do hots[i]:Hide() end
end

-- for tests
function AM._fs() return fs end
