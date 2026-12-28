-- Warpath: ReplayDraw
-- The replay's map (docs/design/replay-build.md, The window): the game's own
-- map art moved by the planned camera, the trail, blood and pins, you, and
-- the impact effects. The words and panels over it are ReplayHud.lua; the
-- window, the bar and the sound are Replay.lua.
--
-- Everything is laid out in stage units: 1002 across the map picture, as in
-- the mock (tools/design/replay/paint.js), whatever the window's size. The
-- camera gives the middle and the width in yards; k = 1002 / width turns
-- yards into stage units.
local ADDON, ns = ...
local C = ns.C
local Plan = ns.ReplayPlan

local cfg
ns.OnBind(function() cfg = ns.cfg end)

local D = { W = 1002, ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\replay\\" }
ns.ReplayDraw = D
local W, ART = D.W, D.ART
local floor, ceil, sin, cos, exp, abs = math.floor, math.ceil, math.sin, math.cos, math.exp, math.abs
local min, max, sqrt, atan2 = math.min, math.max, math.sqrt, math.atan2
local Clamp, Ease, Mix = Plan.Clamp, Plan.Ease, Plan.Mix

local function C01(v) return v < 0 and 0 or v > 1 and 1 or v end
-- A colour as the world is when the colour has drained out of it (a death):
-- towards its own grey by V.drain.
local V
local function Tone(r, g, b)
    local d = V.drain or 0
    if d <= 0 then return r, g, b end
    local l = 0.3 * r + 0.59 * g + 0.11 * b
    return r + (l - r) * d, g + (l - g) * d, b + (l - b) * d
end
local function Rnd(i) local x = sin(i * 127.1 + 11.7) * 43758.5453 return x - floor(x) end
local function Hex(s) return tonumber(s:sub(2, 3), 16) / 255, tonumber(s:sub(4, 5), 16) / 255, tonumber(s:sub(6, 7), 16) / 255 end
D.C01, D.Rnd, D.Hex = C01, Rnd, Hex

local UNIT = 8           -- yards in one unit of the old trail's frame
local FRESH = 3.2        -- replay seconds a piece of trail stays bright
local DASH, GAP = 50, 40 -- yards: flights and rides
D.FRESH = FRESH

-- Everything this file keeps: the frames, the pools, the plan being shown.
V = { sheets = {}, free = {}, me = {}, emberPt = {} }
D.V = V

---------------------------------------------------------------------------
-- Pools: textures, lines and words made once and reused each tick
---------------------------------------------------------------------------

local function Pool(frame, kind, layer, sub, blend)
    return { f = frame, kind = kind, layer = layer or "ARTWORK", sub = sub or 0, blend = blend, n = 0, last = 0, list = {} }
end
D.Pool = Pool

local function Take(p)
    local n = p.n + 1
    p.n = n
    local o = p.list[n]
    if not o then
        if p.kind == "line" then
            o = p.f:CreateLine(nil, p.layer, nil, p.sub)
        elseif p.make then
            o = p.make(p.f)
        else
            o = p.f:CreateTexture(nil, p.layer, nil, p.sub)
        end
        if p.blend then o:SetBlendMode(p.blend) end
        p.list[n] = o
    end
    if n > p.last then o:Show() end
    return o
end
D.Take = Take

local function Done(p)
    for i = p.n + 1, p.last do p.list[i]:Hide() end
    p.last, p.n = p.n, 0
end
D.Done = Done

-- A region centred on (x, y), w by h, in its frame's units, y down.
local function Box(t, f, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("CENTER", f, "TOPLEFT", x, -y)
    t:SetSize(max(0.01, w), max(0.01, h))
end
D.Box = Box

local function Seg(l, f, x1, y1, x2, y2, thick, r, g, b)
    l:SetStartPoint("TOPLEFT", f, x1, -y1)
    l:SetEndPoint("TOPLEFT", f, x2, -y2)
    l:SetThickness(thick)
    l:SetColorTexture(r, g, b, 1)
end
-- the same, in the world's colours of the moment
local function Ink(l, f, x1, y1, x2, y2, thick, r, g, b)
    r, g, b = Tone(r, g, b)
    Seg(l, f, x1, y1, x2, y2, thick, r, g, b)
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

-- root: the frame over the map picture; L: its frame level. Order, bottom
-- to top: maps, old trail, blood, new trail, pins, you, effects. The
-- screen layers (ReplayHud) sit above, from L + 20.
function D.Build(root, L)
    local stage = CreateFrame("Frame", nil, root)
    stage:SetPoint("TOPLEFT", root, "TOPLEFT")
    stage:SetFrameLevel(L + 1)
    local world = CreateFrame("Frame", nil, stage)
    world:SetFrameLevel(L + 2)
    V.root, V.stage, V.world, V.L, V.SH = root, stage, world, L, 668
    local function Layer(lv)
        local f = CreateFrame("Frame", nil, world)
        f:SetAllPoints(world)
        f:SetFrameLevel(L + lv)
        return f
    end
    V.plane = CreateFrame("Frame", nil, world)
    V.plane:SetSize(1, 1)
    V.plane:SetFrameLevel(L + 12)
    V.blood = Pool(Layer(13), "tex")
    local fresh = Layer(14)
    V.case = Pool(fresh, "line", "ARTWORK", 0)
    V.ink = Pool(fresh, "line", "ARTWORK", 1)
    V.cross = Pool(fresh, "line", "OVERLAY", 0)
    V.crossInk = Pool(fresh, "line", "OVERLAY", 1)
    V.pins = Pool(Layer(15), "tex")
    local you = Layer(16)
    V.you = you
    V.glow = you:CreateTexture(nil, "BACKGROUND")
    V.glow:SetTexture(C.TEX_DOT)
    V.glow:SetBlendMode("ADD")
    V.arrow = you:CreateTexture(nil, "ARTWORK")
    V.arrow:SetTexture(ART .. "arrow")
    V.ride = you:CreateTexture(nil, "ARTWORK", nil, 1)
    V.wings = you:CreateTexture(nil, "ARTWORK", nil, 2)
    V.wings:SetTexture(ART .. "wings")
    local fx = Layer(17)
    V.fx = Pool(fx, "tex", "ARTWORK", 0)
    V.add = Pool(fx, "tex", "OVERLAY", 0, "ADD")
end

function D.Layout()
    local rw, rh = V.root:GetSize()
    if not rw or rw < 10 or not rh or rh < 10 then return false end
    V.SH = W * rh / rw
    V.stage:SetScale(rw / W)
    V.stage:SetSize(W, V.SH)
    V.world:SetSize(W, V.SH)
    return true
end

---------------------------------------------------------------------------
-- The maps: one frame a map, its tiles at fixed places; the camera sets the
-- frame's scale and one anchor
---------------------------------------------------------------------------

-- Map art is magnified up to ten times up close. The client's pixel and
-- texel snapping draw that as blocks with a line at tile edges; Blizzard's
-- MapCanvas turns both off on its tiles, and so do we.
local function NoSnap(t)
    if t.SetSnapToPixelGrid then
        t:SetSnapToPixelGrid(false)
        t:SetTexelSnappingBias(0)
    end
    return t
end
D.NoSnap = NoSnap

-- One tile of a map's art at column c, row r: the last of a row or column is
-- cut. Its texture coordinates stop half a texel short of each edge, so a
-- magnified tile never filters in what lies past its edge (a seam).
local function Tile(f, file, c, r, tw, th, LW, LH, sub)
    local w, h = min(tw, LW - c * tw), min(th, LH - r * th)
    if w <= 0 or h <= 0 then return end
    local t = NoSnap(f:CreateTexture(nil, "BACKGROUND", nil, sub or 0))
    t:SetTexture(file, nil, nil, "TRILINEAR")
    t:SetTexCoord(0.5 / tw, (w - 0.5) / tw, 0.5 / th, (h - 0.5) / th)
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", f, "TOPLEFT", c * tw, -r * th)
    return t
end

D.Tile = Tile

-- The game's explored areas, laid out as Blizzard's MapExplorationDataProvider
-- does: a row's last tile is cut, its file the next power of two from 16.
local function Explored(f, mapID, tw, th, mask, out)
    if not (C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures) then return end
    local ok, list = pcall(C_MapExplorationInfo.GetExploredMapTextures, mapID)
    if not ok or type(list) ~= "table" then return end
    local function Part(size, tile, last)
        if not last then return tile, tile end
        local px = size % tile
        if px == 0 then px = tile end
        local file = 16
        while file < px do file = file * 2 end
        return px, file
    end
    for _, e in ipairs(list) do
        if not e.isShownByMouseOver and e.fileDataIDs then
            local wide, tall = ceil(e.textureWidth / tw), ceil(e.textureHeight / th)
            for j = 1, tall do
                local ph, fh = Part(e.textureHeight, th, j == tall)
                for i = 1, wide do
                    local pw, fw = Part(e.textureWidth, tw, i == wide)
                    local file = e.fileDataIDs[(j - 1) * wide + i]
                    if file then
                        local t = NoSnap(f:CreateTexture(nil, "ARTWORK", nil, e.isDrawOnTopLayer and 1 or 0))
                        t:SetSize(pw, ph)
                        t:SetTexCoord(0, pw / fw, 0, ph / fh)
                        t:SetPoint("TOPLEFT", f, "TOPLEFT", e.offsetX + tw * (i - 1), -(e.offsetY + th * (j - 1)))
                        t:SetTexture(file, nil, nil, "TRILINEAR")
                        t:AddMaskTexture(mask)
                        out[#out + 1] = t
                    end
                end
            end
        end
    end
end

local SOFT = { [1414] = "soft-west", [1415] = "soft-east" }
-- Zones with their own outline (Art/replay/zone/<id>, tools/art/zone_masks.py):
-- the zone's land, feathered, so a zone melts into its continent along its
-- real border instead of showing as a box. The rest (cities) keep "soft".
local OUTLINE = { [1411] = true, [1412] = true, [1413] = true, [1416] = true, [1417] = true, [1418] = true,
    [1419] = true, [1420] = true, [1421] = true, [1422] = true, [1423] = true, [1424] = true, [1425] = true,
    [1426] = true, [1427] = true, [1428] = true, [1429] = true, [1430] = true, [1431] = true, [1432] = true,
    [1433] = true, [1434] = true, [1435] = true, [1436] = true, [1437] = true, [1438] = true, [1439] = true,
    [1440] = true, [1441] = true, [1442] = true, [1443] = true, [1444] = true, [1445] = true, [1446] = true,
    [1447] = true, [1448] = true, [1449] = true, [1450] = true, [1451] = true, [1452] = true, [2482] = true,
    [2548] = true, [2652] = true }
D.OUTLINE = OUTLINE
local function MaskArt(z)
    return SOFT[z] and ART .. SOFT[z] or OUTLINE[z] and ART .. "zone\\" .. z or ART .. "soft"
end
D.MaskArt = MaskArt

local function Sheet(z)
    local s = V.sheets[z]
    if s ~= nil then return s or nil end
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(z, 1)
    local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(z)
    local L1 = layers and layers[1]
    if not (files and L1 and #files > 0) then
        V.sheets[z] = false
        return nil
    end
    local LW, LH = L1.layerWidth or 1002, L1.layerHeight or 668
    local tw, th = L1.tileWidth or 256, L1.tileHeight or 256
    local f = CreateFrame("Frame", nil, V.world)
    f:SetSize(LW, LH)
    -- a soft edge: hides the map's torn border and lets a zone melt into
    -- its continent; the continents' maps overlap in open sea
    local mask = NoSnap(f:CreateMaskTexture())
    mask:SetTexture(MaskArt(z), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(f)
    local tiles, cols = {}, ceil(LW / tw)
    for k, file in ipairs(files) do
        local t = Tile(f, file, (k - 1) % cols, floor((k - 1) / cols), tw, th, LW, LH)
        if t then
            t:AddMaskTexture(mask)
            tiles[#tiles + 1] = t
        end
    end
    Explored(f, z, tw, th, mask, tiles)
    s = { f = f, z = z, tiles = tiles, r = Plan.Rect(z), LW = LW, grey = 0, files = files, tw = tw, th = th, LH = LH, mask = mask }
    f:Hide()
    s.shown = false
    V.sheets[z] = s
    return s
end
D.Sheet = Sheet

-- The map as the game's window shows it, torn border and all: the same
-- tiles with no soft edge, over the soft ones. Only for the seam: the map
-- you started on, and the one the real map is set to as it ends.
local function Bare(s, a)
    if a <= 0.01 and not s.bareOn then return end
    if not s.bare then
        s.bare = {}
        local cols = ceil(s.LW / s.tw)
        for k, file in ipairs(s.files) do
            local t = Tile(s.f, file, (k - 1) % cols, floor((k - 1) / cols), s.tw, s.th, s.LW, s.LH, 1)
            if t then
                s.bare[#s.bare + 1] = t
                s.tiles[#s.tiles + 1] = t -- greys with the rest
            end
        end
    end
    for _, t in ipairs(s.bare) do
        t:SetAlpha(a)
        t:SetShown(a > 0.01)
    end
    s.bareOn = a > 0.01
end

-- While you're dead the world is grey and a little blue, as a ghost sees it.
local function Grey(s, v)
    if abs(s.grey - v) < 0.02 and not (v == 0 and s.grey ~= 0) then return end
    s.grey = v
    for _, t in ipairs(s.tiles) do
        if t.SetDesaturation then t:SetDesaturation(v) else t:SetDesaturated(v > 0.5) end
        t:SetVertexColor(1 - 0.36 * v, 1 - 0.20 * v, 1)
    end
end

-- Colour coming back in a circle that runs out from where you rose: the same
-- map again, in colour, over the grey one and cut to the circle. at: its
-- middle and half its width in stage units, or nil for none.
local function Bloom(s, at, x0, y0, sc)
    local b = s.bloom
    if not at then
        if b and b.on then
            for _, t in ipairs(b.tiles) do t:Hide() end
            b.on = false
        end
        return
    end
    if not b then
        b = { tiles = {}, round = NoSnap(s.f:CreateMaskTexture()) }
        b.round:SetTexture(ART .. "bloom", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        local cols = ceil(s.LW / s.tw)
        for k, file in ipairs(s.files) do
            local t = Tile(s.f, file, (k - 1) % cols, floor((k - 1) / cols), s.tw, s.th, s.LW, s.LH)
            if t then
                t:SetDrawLayer("OVERLAY", -2)
                t:AddMaskTexture(s.mask)
                b.tiles[#b.tiles + 1] = t
            end
        end
        local n = #b.tiles
        Explored(s.f, s.z, s.tw, s.th, s.mask, b.tiles)
        for i = n + 1, #b.tiles do
            local _, sub = b.tiles[i]:GetDrawLayer()
            b.tiles[i]:SetDrawLayer("OVERLAY", sub or 0)
        end
        for _, t in ipairs(b.tiles) do t:AddMaskTexture(b.round) end
        s.bloom, b.on = b, true
    end
    if not b.on then
        for _, t in ipairs(b.tiles) do t:Show() end
        b.on = true
    end
    b.round:ClearAllPoints()
    b.round:SetPoint("CENTER", s.f, "TOPLEFT", (at.x - x0) / sc, -(at.y - y0) / sc)
    b.round:SetSize(2.2 * at.r / sc, 2.2 * at.r / sc)
end

-- The zones with an outline on a continent, found once.
local onCont = {}
local function ZonesOn(on)
    local list = onCont[on]
    if list then return list end
    list = {}
    for z in pairs(OUTLINE) do
        local r = Plan.Rect(z)
        if r.on == on and r.on ~= z and not r.alone then list[#list + 1] = { z = z, r = r } end
    end
    table.sort(list, function(a, b) return a.z < b.z end)
    onCont[on] = list
    return list
end
D.ZonesOn = ZonesOn
local both
local function Everywhere() -- both continents' zones: your film looks across the sea
    if not both then
        both = {}
        for _, on in ipairs({ 1414, 1415 }) do for _, n in ipairs(ZonesOn(on)) do both[#both + 1] = n end end
    end
    return both
end

-- Which maps show, and how strongly, bottom first: both continents (or a
-- stay's one); up close, every zone in view on your continent, so all the
-- land you see is a zone's art and not the continent's, magnified; a city's
-- zone; the zone you were in; the zone you're in, on top. Each entry is
-- { map, alpha, bare (the seam), slot }: entries of one slot share a frame
-- level (neighbours only meet at their feathered edges).
local NEAR = 3
local near, order = {}, {}
local function Maps(S, u, cam, out, extra)
    for i = #out, 1, -1 do out[i] = nil end
    local m, prev = S.film, nil -- your film says which land it's in (Film.lua)
    if not m then m, prev = Plan.MapAt(S, u) end
    local cw = cam.w
    if S.stay then
        local on = Plan.Rect(S.stay).on
        if on ~= S.stay then out[#out + 1] = { on, 1, nil, 1 } end
    else
        out[#out + 1] = { 1414, 1, nil, 1 }
        out[#out + 1] = { 1415, 1, nil, 2 }
    end
    local close = S.stay and 1 or Ease((21000 - cw) / 9000)
    local came = prev and Ease((u - m.u) / 0.7) or 1
    for z in pairs(near) do near[z] = nil end
    for i = #order, 1, -1 do order[i] = nil end
    if close > 0.01 then
        local hw, hh = cw / 2, cw * V.SH / W / 2
        for _, n in ipairs(S.film and Everywhere() or ZonesOn(Plan.Rect(m.z).on)) do
            local r = n.r
            if r.x < cam.x + hw and r.x + r.w > cam.x - hw and r.y < cam.y + hh and r.y + r.h > cam.y - hh then
                near[n.z] = true
                order[#order + 1] = n.z
            end
        end
    end
    local slot = NEAR
    local function Add(z, a, bare)
        if a <= 0.01 then return end
        if Plan.CITY[z] and not near[Plan.CITY[z]] then
            slot = slot + 1
            out[#out + 1] = { Plan.CITY[z], a, nil, slot }
        end
        slot = slot + 1
        out[#out + 1] = { z, a, bare, slot }
    end
    for _, z in ipairs(order) do
        if z ~= m.z and not (prev and came < 1 and z == prev.z) then out[#out + 1] = { z, close, nil, NEAR } end
    end
    if prev and came < 1 then Add(prev.z, close) end
    -- a zone already showing as a neighbour is there: no fading in again
    Add(m.z, close * (near[m.z] and 1 or came))
    -- the seam: the map the replay began on (or hands over to) as the
    -- game's window shows it, while the camera leaves it (or arrives)
    if extra and extra.a > 0.01 then
        -- on top of the rest, as the game's window shows it alone
        for i = #out, 1, -1 do
            local w = out[i]
            if w[1] == extra.z then
                table.remove(out, i)
                out[#out + 1] = { w[1], w[2], extra.a, slot + 1 }
                return m
            end
        end
        Add(extra.z, extra.a, 1)
    end
    return m
end
-- One land's art cut out along its border, in a frame of its own (parent, at
-- level lv): your film lifts it off the map. mask: the outline.
function D.Land(parent, lv, z, mask)
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(z, 1)
    local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(z)
    local L1 = layers and layers[1]
    if not (files and L1 and #files > 0) then return end
    local LW, LH = L1.layerWidth or 1002, L1.layerHeight or 668
    local tw, th = L1.tileWidth or 256, L1.tileHeight or 256
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(LW, LH)
    f:SetFrameLevel(lv)
    local cut = NoSnap(f:CreateMaskTexture())
    cut:SetTexture(mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    cut:SetAllPoints(f)
    local tiles, cols = {}, ceil(LW / tw)
    for k, file in ipairs(files) do
        local t = Tile(f, file, (k - 1) % cols, floor((k - 1) / cols), tw, th, LW, LH)
        if t then
            t:AddMaskTexture(cut)
            tiles[#tiles + 1] = t
        end
    end
    Explored(f, z, tw, th, cut, tiles)
    return { f = f, z = z, tiles = tiles, LW = LW, LH = LH }
end

local wanted = {}

local function DrawMaps(S, u, cam, k, X0, Y0, grey)
    local m = Maps(S, u, cam, wanted, cam.extra)
    local seen = {}
    for i, w in ipairs(wanted) do
        local s = Sheet(w[1])
        if s then
            local r = s.r
            local x0, y0, ww, hh = X0 + r.x * k, Y0 + r.y * k, r.w * k, r.h * k
            if x0 < W and y0 < V.SH and x0 + ww > 0 and y0 + hh > 0 and ww > 12 then
                local sc = ww / s.LW
                s.f:SetScale(sc)
                s.f:ClearAllPoints()
                s.f:SetPoint("TOPLEFT", V.world, "TOPLEFT", x0 / sc, -y0 / sc)
                -- slots 1 to 9: under the old trail's frame (L + 12)
                local lv = min(w[4] or i, 9)
                if s.level ~= lv then s.f:SetFrameLevel(V.L + 2 + lv) s.level = lv end
                s.f:SetAlpha(w[2])
                if not s.shown then s.f:Show() s.shown = true end
                Bare(s, w[3] or 0)
                Grey(s, grey)
                Bloom(s, V.rise, x0, y0, sc)
                seen[s] = true
            end
        end
    end
    for _, s in pairs(V.sheets) do
        if s and s.shown and not seen[s] then s.f:Hide() s.shown = false end
    end
    return m
end

---------------------------------------------------------------------------
-- The trail
---------------------------------------------------------------------------

-- Each piece of the way, in the order it's walked: its ends (yards), when
-- its end is reached (u), and how it's drawn (w on foot, g a ghost, f a
-- flight, d on deck). Flights and rides are cut into dashes by distance.
local function Cut(S)
    local walk, dash = {}, {}
    for _, s in ipairs(S.st) do
        local p, k0 = s.p, s.k == "f" and "f" or s.k == "g" and "g" or "w"
        local run = 0
        for i = 2, #p do
            local A, B = p[i - 1], p[i]
            local kind = (k0 == "w" and Plan.Aboard(s, i)) and "d" or k0
            local seg = { A = A, B = B, s = s, kind = kind, u = Plan.When(S, B[3]) }
            local len = sqrt((B[1] - A[1]) ^ 2 + (B[2] - A[2]) ^ 2)
            if kind == "f" or kind == "d" then
                seg.run = run
                local bits, d = {}, 0
                while d < len do
                    local at = (run + d) % (DASH + GAP)
                    local stop = at < DASH and min(len, d + DASH - at) or nil
                    if stop then
                        bits[#bits + 1] = { d / len, stop / len }
                        d = stop + 0.01
                    else
                        d = d + (DASH + GAP - at)
                    end
                end
                seg.bits = bits
                run = run + len
                dash[#dash + 1] = seg
            else
                walk[#walk + 1] = seg
            end
        end
    end
    for _, list in ipairs({ walk, dash }) do
        for i, seg in ipairs(list) do seg.n = i end
        table.sort(list, function(a, b) if a.u ~= b.u then return a.u < b.u end return a.n < b.n end)
    end
    return walk, dash
end

local OLD = { w = { 0.37, 0.11, 0.06 }, g = { 0.50, 0.58, 0.60 } }
local BLUE, GOLD, CASE = { Hex("#4a78e0") }, { Hex("#e0b04a") }, { Hex("#2c1a0c") }

local function Width(cw) return Clamp(2.6 + 1440 / cw, 2.6, 5.2) end

local function Line()
    local l = table.remove(V.free)
    if not l then l = V.plane:CreateLine(nil, "ARTWORK") end
    l:Show()
    return l
end

-- An old piece: thin and quiet, in the trail's own frame (UNIT yards a unit)
local function ShowOld(seg)
    local A, B, ps = seg.A, seg.B, V.ps
    if seg.kind == "w" or seg.kind == "g" then
        local l = Line()
        l:SetDrawLayer("ARTWORK", 2)
        local c = OLD[seg.kind]
        Ink(l, V.plane, A[1] / UNIT, A[2] / UNIT, B[1] / UNIT, B[2] / UNIT, 2.6 / ps, c[1], c[2], c[3])
        seg.lines = { l }
    else
        local lw, c = V.lw * 0.8, seg.kind == "f" and BLUE or GOLD
        local lines = {}
        for _, b in ipairs(seg.bits) do
            local x1, y1 = Mix(A[1], B[1], b[1]) / UNIT, Mix(A[2], B[2], b[1]) / UNIT
            local x2, y2 = Mix(A[1], B[1], b[2]) / UNIT, Mix(A[2], B[2], b[2]) / UNIT
            local cl, il = Line(), Line()
            cl:SetDrawLayer("ARTWORK", 0)
            il:SetDrawLayer("ARTWORK", 1)
            Ink(cl, V.plane, x1, y1, x2, y2, (lw + 3) / ps, CASE[1], CASE[2], CASE[3])
            Ink(il, V.plane, x1, y1, x2, y2, lw / ps, c[1], c[2], c[3])
            lines[#lines + 1] = cl
            lines[#lines + 1] = il
        end
        seg.lines = lines
    end
end

local function HideOld(seg)
    for _, l in ipairs(seg.lines or {}) do
        l:Hide()
        V.free[#V.free + 1] = l
    end
    seg.lines = nil
end

-- Line thickness is in the frame's units: set again when the zoom has moved.
local function Rethick()
    local ps, lw = V.ps, V.lw * 0.8
    for _, list in ipairs({ V.walk, V.dash }) do
        local n = list == V.walk and V.wp or V.dp
        for i = 1, n do
            local seg = list[i]
            local lines = seg.lines
            if lines then
                if seg.kind == "w" or seg.kind == "g" then
                    lines[1]:SetThickness(2.6 / ps)
                else
                    for j = 1, #lines, 2 do
                        lines[j]:SetThickness((lw + 3) / ps)
                        lines[j + 1]:SetThickness(lw / ps)
                    end
                end
            end
        end
    end
    V.psSet = ps
end

-- The old trail greys with the world (a death), in steps.
local function Retone()
    for _, list in ipairs({ V.walk, V.dash }) do
        local n = list == V.walk and V.wp or V.dp
        for i = 1, n do
            local seg = list[i]
            local lines = seg.lines
            if lines then
                if seg.kind == "w" or seg.kind == "g" then
                    local c = OLD[seg.kind]
                    lines[1]:SetColorTexture(Tone(c[1], c[2], c[3]))
                else
                    local c = seg.kind == "f" and BLUE or GOLD
                    for j = 1, #lines, 2 do
                        lines[j]:SetColorTexture(Tone(CASE[1], CASE[2], CASE[3]))
                        lines[j + 1]:SetColorTexture(Tone(c[1], c[2], c[3]))
                    end
                end
            end
        end
    end
    V.toneSet = V.drain
end

-- Old pieces show once they're FRESH seconds old (flights and rides at
-- once: they're dashed, not bright); seeking back hides them again.
local function Pass(list, key, delay, u)
    local n = V[key]
    while list[n + 1] and list[n + 1].u + delay <= u do
        n = n + 1
        ShowOld(list[n])
    end
    while n > 0 and list[n].u + delay > u do
        HideOld(list[n])
        n = n - 1
    end
    V[key] = n
end

-- Escalating trail palette: crimson (0-1) -> hot crimson (2) -> ember-orange (3-4) -> molten gold (5+)
local TRAIL_BASE = { { 122, 30, 20 }, { 142, 36, 18 }, { 168, 58, 16 }, { 196, 94, 18 } }
local TRAIL_HOT  = { { 236, 64, 26 }, { 252, 92, 22 }, { 255, 138, 24 }, { 255, 212, 56 } }

-- The newest trail, redrawn each tick: a dark casing and a bright line
-- that cools as it ages, the last piece reaching you.
local function DrawFresh(u, t, me, k, X0, Y0, heat)
    local lw = V.lw
    local walk = V.walk
    local drawn = 0
    local hTier = heat >= 5 and 4 or heat >= 3 and 3 or heat >= 2 and 2 or 1
    local tb, th = TRAIL_BASE[hTier], TRAIL_HOT[hTier]
    for j = V.wp + 1, #walk do
        local seg = walk[j]
        local A, B = seg.A, seg.B
        if A[3] > t or drawn > 260 then break end
        local bx, by
        if B[3] <= t then
            bx, by = B[1], B[2]
        elseif me.s == seg.s and not me.h then
            bx, by = me.x, me.y
        else
            local f = C01((t - A[3]) / max(0.01, B[3] - A[3]))
            bx, by = Mix(A[1], B[1], f), Mix(A[2], B[2], f)
        end
        local fr = seg.u > u and 1 or Ease(1 - (u - seg.u) / FRESH)
        local x1, y1, x2, y2 = X0 + A[1] * k, Y0 + A[2] * k, X0 + bx * k, Y0 + by * k
        if not ((x1 < -20 and x2 < -20) or (x1 > W + 20 and x2 > W + 20) or (y1 < -20 and y2 < -20)
            or (y1 > V.SH + 20 and y2 > V.SH + 20)) then
            local w = Mix(1.7, lw + 2 + (heat >= 3 and fr * 1.1 or 0), fr)
            local cr, cg, cb, r, g, b
            if seg.kind == "g" then
                cr, cg, cb = 0.275, 0.33, 0.353
                if fr > 0.05 then r, g, b = 0.847, 0.925, 0.96 else r, g, b = 0.624, 0.694, 0.702 end
            else
                cr, cg, cb = (70 - fr * 30) / 255, (40 - fr * 22) / 255, (20 - fr * 10) / 255
                r, g, b = Mix(tb[1], th[1], fr) / 255, Mix(tb[2], th[2], fr) / 255, Mix(tb[3], th[3], fr) / 255
            end
            Ink(Take(V.case), V.world, x1, y1, x2, y2, w + Mix(1.8, 3.2, fr), cr, cg, cb)
            Ink(Take(V.ink), V.world, x1, y1, x2, y2, w, r, g, b)
            drawn = drawn + 1
        end
    end
    -- a flight or ride under way: its dashes up to you
    local seg = V.dash[V.dp + 1]
    if seg and seg.A[3] <= t and seg.B[3] > t and not me.h then
        local A, B = seg.A, seg.B
        local f = C01((t - A[3]) / max(0.01, B[3] - A[3]))
        local c = seg.kind == "f" and BLUE or GOLD
        for _, b in ipairs(seg.bits) do
            if b[1] < f then
                local e = min(b[2], f)
                local x1, y1 = X0 + Mix(A[1], B[1], b[1]) * k, Y0 + Mix(A[2], B[2], b[1]) * k
                local x2, y2 = X0 + Mix(A[1], B[1], e) * k, Y0 + Mix(A[2], B[2], e) * k
                Ink(Take(V.case), V.world, x1, y1, x2, y2, lw * 0.8 + 3, CASE[1], CASE[2], CASE[3])
                Ink(Take(V.ink), V.world, x1, y1, x2, y2, lw * 0.8, c[1], c[2], c[3])
            end
        end
    end
end

-- Crossings stay on the map as a dashed gold line.
local function DrawCrossings(S, u, k, X0, Y0)
    for _, h in ipairs(S.hops) do
        if (h.kind == "zeppelin" or h.kind == "boat") and u >= h.u0 then
            local f = Ease((u - h.u0) / max(0.01, h.u1 - h.u0))
            local ax, ay = X0 + h.A[1] * k, Y0 + h.A[2] * k
            local bx, by = X0 + Mix(h.A[1], h.B[1], f) * k, Y0 + Mix(h.A[2], h.B[2], f) * k
            local len = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
            local n = floor(len / 17)
            for i = 0, min(n, 160) do
                local a, b = i * 17 / max(len, 1), min(1, (i * 17 + 9) / max(len, 1))
                local x1, y1, x2, y2 = Mix(ax, bx, a), Mix(ay, by, a), Mix(ax, bx, b), Mix(ay, by, b)
                if not ((x1 < 0 and x2 < 0) or (x1 > W and x2 > W) or (y1 < 0 and y2 < 0) or (y1 > V.SH and y2 > V.SH)) then
                    Ink(Take(V.cross), V.world, x1, y1, x2, y2, 6, CASE[1], CASE[2], CASE[3])
                    Ink(Take(V.crossInk), V.world, x1, y1, x2, y2, 3, GOLD[1], GOLD[2], GOLD[3])
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Pins, blood and you
---------------------------------------------------------------------------

local SPLAT = { "splat1", "splat2", "splat3" }

-- a pin drops in: big, then settles with a small bounce
local function Drop(a, from, fx)
    if not fx then return 1 end
    if a < 0.1 then return Mix(from, 1, (a / 0.1) ^ 2) end
    return 1 + 0.35 * exp(-(a - 0.1) * 7) * sin((a - 0.1) * 26)
end

local function DrawMarks(S, u, k, X0, Y0, e0, fx)
    for i = 1, V.evN do
        local e = S.ev[i]
        local x, y, a = X0 + e.px * k, Y0 + e.py * k, u - e.u
        if x > -60 and x < W + 60 and y > -60 and y < V.SH + 60 then
            if fx and e.kind ~= "fall" then
                local t = Take(V.blood)
                t:SetTexture(ART .. SPLAT[floor(e.t) % 3 + 1])
                local s = (e.kind == "kill" and 70 or 96) * C01(a / 0.07)
                Box(t, V.blood.f, x, y, s, s)
                t:SetRotation((e.t % 997) / 997 * 6.283)
                local r, g, b = Tone(Hex(e.kind == "kill" and "#7c0f0a" or "#3c0806"))
                t:SetVertexColor(r, g, b, Mix(0.8, 0.42, Ease(a / 3)))
            end
            local t = Take(V.pins)
            local s = (e == e0 and a < 2 and 15 or 11) * 1.75 * Drop(a, 5, fx)
            if e.kind == "kill" then
                t:SetTexture(C.TEX_BLADES)
                t:SetTexCoord(0, 1, 0, 1)
                t:SetVertexColor(1, 1, 1, fx and C01(a / 0.05) or 1)
            elseif e.kind == "death" then
                t:SetTexture(C.TEX_SKULL)
                t:SetTexCoord(0, 1, 0, 1)
                t:SetVertexColor(1, 1, 1, fx and C01(a / 0.05) or 1)
            else
                t:SetTexture(C.TEX_RAID)
                t:SetTexCoord(0.5, 0.75, 0.25, 0.5)
                t:SetVertexColor(0.72, 0.72, 0.72, fx and C01(a / 0.05) or 1)
                s = s * 0.75
            end
            Box(t, V.pins.f, x, y, s, s)
        end
    end
end

-- Deeds (3.9.0): a gold-rimmed medallion where it happened, its glyph
-- from Art/replay/deeds (a strip of 8 cells: run, bg, lvl, gear, roll,
-- quest, boss, spare): tinted engravings on a gilt rim (style guide 6e).
-- A quest is quiet: a small red wax seal, no rim, no drop, so a night of
-- quests reads as a trail of seals.
local CELL = { run = 0, bg = 1, lvl = 2, gear = 3, roll = 4, quest = 5, boss = 6 }
D.CELL = CELL
-- Declutter (art director, S6 "art never on other art"): deeds whose marks
-- would touch (closer than their size) fan out along the trail with 4 px
-- between them; more than 4 on one spot collapse into the newest, with a
-- count ("+3") and the list on hover (ReplayHud). Seals follow the same rule.
local GAP, PILE = 4, 4
D.piles = {}
local function DrawDeeds(S, u, k, X0, Y0, fx)
    -- the marks showing at u, each at its anchor: a medallion stands 26 px
    -- above its spot (so you, back at the door, don't cover it), a seal 14 px
    local marks = {}
    for _, e in ipairs(S.deeds or {}) do
        if e.u > u then break end
        if e.kind ~= "spree" then -- a spree has no mark of its own: its quests' seals are its mark
        local a = u - e.u
        local s
        if e.quiet then s = 18
        else s = (u <= (e.u1 or e.u) + 0.4) and 40 or 26 end
        marks[#marks + 1] = { e = e, a = a, s = s, x = X0 + e.px * k, y = Y0 + e.py * k - (e.quiet and 14 or 26) }
        end
    end
    -- group marks whose anchors are closer than their size
    local groups = {}
    for _, m in ipairs(marks) do
        local hit
        for _, g in ipairs(groups) do
            if g.quiet == (m.e.quiet or false) and abs(g.x - m.x) < max(g.s, m.s) and abs(g.y - m.y) < max(g.s, m.s) then hit = g break end
        end
        if hit then
            hit.list[#hit.list + 1] = m
            hit.s = max(hit.s, m.s)
        else
            groups[#groups + 1] = { x = m.x, y = m.y, s = m.s, quiet = m.e.quiet or false, list = { m } }
        end
    end
    local piles, np = D.piles, 0
    local done = {}
    for _, g in ipairs(groups) do
        local list = g.list
        local first = list[1].e
        if #list > PILE then
            -- one medallion, the newest, and the rest behind a count
            local m = list[#list]
            m.x, m.y = g.x, g.y
            done[#done + 1] = m
            np = np + 1
            local pile = piles[np] or {}
            piles[np] = pile
            pile.x, pile.y, pile.s, pile.n, pile.list = m.x, m.y, m.s, #list - 1, list
        else
            -- fan out along the trail, centred on the spot
            local step = g.s + GAP
            for i, m in ipairs(list) do
                local off = (i - (#list + 1) / 2) * step
                m.x, m.y = g.x + first.dx * off, g.y + first.dy * off
                done[#done + 1] = m
            end
        end
    end
    for i = np + 1, #piles do piles[i] = nil end
    -- groups next to each other: medallions first, then seals; a mark that
    -- would touch one already placed takes the nearest clear place along the
    -- trail, either way
    table.sort(done, function(p, q)
        if (p.e.quiet or false) ~= (q.e.quiet or false) then return not p.e.quiet end
        return p.e.u < q.e.u
    end)
    local function Clash(m, x, y, upto)
        for j = 1, upto do
            local q = done[j]
            local need = (m.s + q.s) / 2 + GAP
            if abs(q.x - x) < need and abs(q.y - y) < need then return true end
        end
    end
    for i, m in ipairs(done) do
        local dx, dy = m.e.dx or 1, m.e.dy or 0
        local step = m.s / 2 + GAP
        local x0, y0 = m.x, m.y
        for n = 0, 16 do
            local off = (n % 2 == 1 and 1 or -1) * math.ceil(n / 2) * step
            local x, y = x0 + dx * off, y0 + dy * off
            if not Clash(m, x, y, i - 1) then m.x, m.y = x, y break end
        end
    end
    D.marks = done
    for _, m in ipairs(done) do
        local e, x, y, a = m.e, m.x, m.y, m.a
        if x > -40 and x < W + 40 and y > -40 and y < V.SH + 40 then
            local t = Take(V.pins)
            local c = CELL[e.kind] or 7
            t:SetTexture(ART .. "deeds")
            t:SetTexCoord(c / 8, (c + 1) / 8, 0, 1)
            local s = m.s
            if e.quiet then
                -- a quest: a small red wax seal, quieter than the medallions
                t:SetVertexColor(1, 1, 1, 0.7 * (fx and C01(a / 0.3) or 1))
            else
                s = s * Drop(a, 2.2, fx)
                t:SetVertexColor(1, 1, 1, fx and C01(a / 0.06) or 1)
            end
            Box(t, V.pins.f, x, y, s, s)
        end
    end
end
D._DrawDeeds = DrawDeeds -- tests

-- World-space streak trail embers shedding directly off the hot marching path
-- (and snuffing to cooling grey ash right along the path if a 3+ streak breaks).
local function DrawTrailEmbers(S, u, me, k, X0, Y0, e0, age, heat)
    local onFoot = not me.h and not me.deck and (not me.s or (me.s.k ~= "f" and me.s.k ~= "g"))
    local snuff = e0 and e0.kind == "death" and (e0.ended or 0) >= 3 and age < 1.35
    if not ((onFoot and heat >= 2) or snuff) then return end
    local count = snuff and 18 or (heat >= 5 and 26 or heat >= 3 and 17 or 10)
    local span, pt = 1.45, V.emberPt
    for i = 1, count do
        local cyc = 0.65 + Rnd(i + 7) * 0.75
        local ph = snuff and C01(age / 1.35) or ((u / cyc + Rnd(i + 19)) % 1)
        local emitU = snuff and max(0, e0.u - Rnd(i + 3) * span) or max(0, u - ph * span)
        Plan.You(S, emitU, pt)
        if not pt.h and not pt.deck and (not pt.s or (pt.s.k ~= "f" and pt.s.k ~= "g")) then
            local ex = X0 + pt.x * k + (Rnd(i + 31) - 0.5) * 28 * ph
            local ey = Y0 + pt.y * k - (9 + Rnd(i + 43) * 24) * ph
            if ex > -20 and ex < W + 20 and ey > -20 and ey < V.SH + 20 then
                local al = sin(ph * 3.1416) * (snuff and (1 - ph) * 0.9 or (heat >= 5 and 0.96 or heat >= 3 and 0.88 or 0.72))
                if al > 0.02 then
                    local sz = (4.2 + Rnd(i + 53) * 4.4) * (1 - ph * 0.42)
                    local rim = Take(V.fx)
                    rim:SetTexture(C.TEX_STEP)
                    rim:SetRotation(0)
                    rim:SetVertexColor(0.08, 0.04, 0.02, al * 0.78)
                    Box(rim, V.fx.f, ex, ey, sz + 2.2, sz + 2.2)
                    local dot = Take(V.fx)
                    dot:SetTexture(C.TEX_STEP)
                    dot:SetRotation(0)
                    local cr, cg, cb
                    if snuff then
                        if ph < 0.32 then cr, cg, cb = 0.77, 0.48, 0.29 else cr, cg, cb = 0.72, 0.75, 0.77 end
                    elseif heat >= 5 then
                        if ph < 0.45 then cr, cg, cb = 1, 0.94, 0.63 else cr, cg, cb = 1, 0.60, 0.14 end
                    elseif heat >= 3 then
                        if ph < 0.42 then cr, cg, cb = 1, 0.88, 0.47 else cr, cg, cb = 1, 0.44, 0.10 end
                    else
                        cr, cg, cb = 1, 0.61, 0.22
                    end
                    cr, cg, cb = Tone(cr, cg, cb)
                    dot:SetVertexColor(cr, cg, cb, al)
                    Box(dot, V.fx.f, ex, ey, sz, sz)
                end
            end
        end
    end
end

local function DrawYou(u, me, k, X0, Y0, e0, age, heat)
    local x, y = X0 + me.x * k, Y0 + me.y * k
    local h, up = me.h, me.fly and me.fly > 0 and me.fly < 1 -- up: in the light, on the way
    local arrow, ride, wings, glow = V.arrow, V.ride, V.wings, V.glow
    arrow:Hide() ride:Hide() wings:Hide() glow:Hide()
    arrow:SetVertexColor(1, 1, 1)
    arrow:SetDesaturated(false)
    if (h and (h.kind == "zeppelin" or h.kind == "boat")) or me.deck then
        local s = me.deck and 0.75 or 1.15
        -- the ride under way, or the one whose deck you stand on (each its own:
        -- a campaign with a boat and a zeppelin used to draw every deck as a boat)
        local kind = h and h.kind or (me.s and me.s.deck and me.s.deck[3])
        ride:SetTexture(ART .. (kind == "boat" and "boat" or "zeppelin"))
        if cos(me.a) < 0 then ride:SetTexCoord(1, 0, 0, 1) else ride:SetTexCoord(0, 1, 0, 1) end
        Box(ride, V.you, x, y - 20 + sin(u * 3) * 3, 84 * s, 84 * s)
        ride:Show()
    elseif me.s and me.s.k == "f" then
        Box(wings, V.you, x, y, 48, 48 * (0.75 + 0.25 * sin(u * 14)))
        wings:SetRotation(-me.a)
        wings:Show()
    elseif (h and h.kind == "spirit") or (me.s and me.s.k == "g") then
        -- dead: a light on its way to the graveyard, then a pale arrow in one
        local soul = h and u - h.u0 < Plan.SPIRIT.soul
        glow:SetVertexColor(0.62, 0.86, 1, soul and 1 or 0.55)
        Box(glow, V.you, x, y, soul and 70 or 58, soul and 70 or 58)
        glow:Show()
        if not soul then
            Box(arrow, V.you, x, y, 30, 30)
            arrow:SetRotation(-me.a)
            arrow:SetDesaturated(true)
            arrow:SetVertexColor(0.72, 0.92, 1)
            arrow:SetAlpha(0.85)
            arrow:Show()
        end
    elseif not (e0 and e0.kind ~= "kill" and age < 0.9) and not up then
        Box(arrow, V.you, x, y, 30, 30)
        arrow:SetRotation(-me.a)
        arrow:SetAlpha(1)
        arrow:Show()
        if heat >= 3 then
            local r = 12 * (1.8 + min(3, heat - 2) * 0.25) * 2.1
            glow:SetVertexColor(1, 0.76, 0.22, 0.24 + min(3, heat - 2) * 0.06)
            Box(glow, V.you, x, y, r, r)
            glow:Show()
        end
    end
end

---------------------------------------------------------------------------
-- Impact: a: seconds since it landed
---------------------------------------------------------------------------

-- Compact, tight, escalating kill slashes (geometry + warm saturated color
-- scale with streak; never cover half the map) and crimson death fracture.
local function Slash(x, y, a, s, ang, col, thickMul)
    if a < 0 or a > 0.42 then return end
    local f = C01(a / 0.085)
    local mid = -s + s * f
    local t = Take(V.add)
    t:SetTexture(ART .. "slash")
    Box(t, V.add.f, x + cos(ang) * mid, y + sin(ang) * mid, max(1, 2 * s * f), s * (thickMul or 0.16))
    t:SetRotation(-ang)
    local cr, cg, cb = Hex(col or "#ffe585")
    t:SetVertexColor(cr, cg, cb, 1 - C01((a - 0.10) / 0.32))
end

local function Ring(x, y, a, reach, color, dur)
    dur = dur or 0.58
    if a < 0 or a > dur then return end
    local t = Take(V.fx)
    t:SetTexture(ART .. "ring")
    local r = 5 + reach * (1 - exp(-a * 7))
    Box(t, V.fx.f, x, y, r * 2.05, r * 2.05)
    t:SetRotation(0)
    local cr, cg, cb = Tone(Hex(color))
    t:SetVertexColor(cr, cg, cb, 1 - a / dur)
end

local function Sparks(x, y, a, n, color, seed, reach, rise)
    if a < 0 or a > 0.68 then return end
    local cr, cg, cb = Tone(Hex(color))
    for i = 0, n - 1 do
        local q = Rnd(seed + i) * 6.283
        local v = reach * (0.35 + Rnd(seed + i + 9))
        local r = v * (1 - exp(-a * 7))
        local l = v * 0.20 * (1 - a / 0.68)
        local dy = rise and (-a * 32) or (a * a * 44)
        local t = Take(V.add)
        t:SetTexture(ART .. "spark")
        local mx, my = x + cos(q) * (r + l / 2), y + sin(q) * (r + l / 2) + dy
        Box(t, V.add.f, mx, my, max(2, l * 1.5), 2.5 + Rnd(i) * 3.5)
        t:SetRotation(-q)
        t:SetVertexColor(cr, cg, cb, 1 - a / 0.68)
    end
end

local function DeathFracture(x, y, a, reach, seed, big)
    if a < 0 or a > 0.68 then return end
    local fade, f = 1 - C01((a - 0.14) / 0.54), Ease(a / 0.13)
    local rays = big and 7 or 5
    local cr, cg, cb = Tone(Hex("#d91e14"))
    for i = 0, rays - 1 do
        local ang = (i / rays) * 6.283 + (Rnd(seed + i) - 0.5) * 0.45
        local len = reach * (0.55 + Rnd(seed + i + 13) * 0.45) * f
        if len > 2 then
            local t = Take(V.add)
            t:SetTexture(ART .. "spark")
            Box(t, V.add.f, x + cos(ang) * (len * 0.5), y + sin(ang) * (len * 0.5), len, (big and 5.2 or 3.8) * fade + 1)
            t:SetRotation(-ang)
            t:SetVertexColor(cr, cg, cb, fade * 0.92)
        end
    end
end

-- A level gained: the game's "ding". A column of gold light goes up from
-- you, rings run out at your feet and motes rise through it (Joe, round 2).
local DING = 1.7
-- put(texture, x, y, w, h, r, g, b, a, turn) and ring(x, y, a, reach, colour)
-- draw; a run on a dungeon's own map (ReplayInside.lua) brings its own.
function D.Ding(put, ring, x, y, a, fx)
    if a < 0 or a >= DING then return end
    local al = fx and C01(a / 0.12) * C01((DING - a) / 0.5) or 1
    local pulse = fx and (1 + 0.12 * sin(a * 12)) or 1
    local H = 240 * (fx and Ease(a / 0.25) or 1)
    -- the column, its core brighter (beam.tga: soft sides, fading up); it
    -- rises from above you, so your arrow stays clear (art director)
    put(ART .. "beam", x, y - 44 - H / 2, 90 * pulse, H, 1, 0.72, 0.25, 0.6 * al, 0)
    put(ART .. "beam", x, y - 44 - H * 0.45, 24 * pulse, H * 0.9, 1, 0.86, 0.5, 0.5 * al, 0)
    -- the glow at your feet
    put(C.TEX_DOT, x, y, 100 * pulse, 100 * pulse, 0.9, 0.6, 0.18, 0.3 * al, 0)
    if fx then
        ring(x, y, a, 120, "#ffd100", 0.9)
        ring(x, y, a - 0.3, 90, "#fff1b0", 0.9)
    end
    -- motes rising through the light
    for i = 0, 15 do
        local ph = (a * (0.7 + Rnd(i + 3) * 0.6) + Rnd(i)) % 1
        put(ART .. "spark", x + (Rnd(i + 17) - 0.5) * 46, y - ph * H, 12, 4, 1, 0.9, 0.55, al * sin(ph * 3.1416), 1.5708)
    end
end
local function Lit(tex, x, y, w, h, r, g, b, a, turn)
    local t = Take(V.add)
    t:SetTexture(tex)
    t:SetRotation(turn)
    t:SetVertexColor(r, g, b, a)
    Box(t, V.add.f, x, y, w, h)
end
local function DrawDing(S, u, me, k, X0, Y0, fx)
    for _, e in ipairs(S.deeds or {}) do
        if e.u > u then break end
        if e.kind == "lvl" then D.Ding(Lit, Ring, X0 + me.x * k, Y0 + me.y * k, u - e.u, fx) end
    end
end
D._DrawDing = DrawDing

-- The Spirit Healer, at the graveyard your soul went to (Joe, 2026-12-22):
-- the trip she's there for and how plainly she shows. ReplayHud.lua gives her
-- her name and her word.
local HEAL_W, HEAL_H = 168, 84
function D.Healer(S, u)
    for _, h in ipairs(S.hops or {}) do
        if h.kind == "spirit" and h.u0 and u > h.u0 + 0.4 and u < h.u1 + 1.4 then
            return h, Ease((u - h.u0 - 0.4) / 0.3) * Ease((h.u1 + 1.4 - u) / 0.5)
        end
    end
end
-- Where she stands on the stage: to the right of the graveyard, or to its left
-- where the names would cover her, and low enough for her word to fit. Settled
-- once a trip, from where the camera has it halfway; after that she's part of
-- the ground, and goes with it.
local NAMES = 236 -- the names' corner
function D.HealerAt(S, h, k, X0, Y0)
    if not h.dx then
        local cx, cy, cw = Plan.Shot(S, (h.u0 + h.u1) / 2 + 0.3)
        local z = W / cw
        local gx, gy = W / 2 + (h.B[1] - cx) * z, V.SH / 2 + (h.B[2] - cy) * z
        local x = gx + 84 + HEAL_W / 2 > W - NAMES and gx - 84 or gx + 84
        h.dx = Clamp(x, HEAL_W / 2 + 6, W - HEAL_W / 2 - 6) - gx
        h.dy = Clamp(gy - 24, 154, V.SH - 100) - gy
    end
    return X0 + h.B[1] * k + h.dx, Y0 + h.B[2] * k + h.dy
end
local RISE, WAVE = 0.9, 0.95
local function DrawSpirit(S, u, k, X0, Y0, fx)
    local h, al = D.Healer(S, u)
    if h then
        local x, y = D.HealerAt(S, h, k, X0, Y0)
        local t = Take(V.fx)
        t:SetTexture(ART .. "healer")
        t:SetRotation(0)
        t:SetVertexColor(1, 1, 1, al)
        Box(t, V.fx.f, x, y + sin(u * 3) * 3, HEAL_W, HEAL_H)
    end
    if not fx then return end
    -- back on your feet: light comes down on you
    for _, z in ipairs(S.rez or {}) do
        local a = u - z.u
        if a >= 0 and a < RISE then
            local x, y, l = X0 + z.x * k, Y0 + z.y * k, C01(a / 0.08) * C01((RISE - a) / 0.5)
            Lit(ART .. "beam", x, y - 110, 100, 230, 1, 0.93, 0.7, 0.75 * l, 0)
            Lit(C.TEX_DOT, x, y, 130, 130, 1, 0.9, 0.6, 0.6 * l, 0)
            local r = V.rise and V.rise.r
            if r then Lit(ART .. "ring", V.rise.x, V.rise.y, r * 2, r * 2, 1, 0.9, 0.6, 0.55 * (1 - a / RISE), 0) end
        end
    end
end

local function DrawImpact(e0, age, k, X0, Y0)
    local x, y, q = X0 + e0.px * k, Y0 + e0.py * k, floor(e0.t) % 91
    if e0.kind == "fall" then
        Ring(x, y, age, 46, "#c7bca3", 0.50)
        Sparks(x, y, age, 6, "#a89b80", q, 44)
        return
    end
    if e0.kind == "death" then
        local big = (e0.ended or 0) >= 3 or e0.camped
        DeathFracture(x, y, age, big and 82 or 60, q, big)
        Ring(x, y, age, big and 128 or 94, "#c81c14", 0.75)
        Ring(x, y, age - 0.09, big and 86 or 64, "#590906", 0.70)
        Sparks(x, y, age, big and 18 or 11, "#b81a12", q, big and 98 or 74)
        return
    end
    local run, mk = e0.run or 1, e0.mk or 1
    local isGrudge = e0.tag == "grudge" or e0.ft == "grudge" or e0.tag == "avenged"
    local tier = (run >= 5 or mk >= 4) and 4 or (run >= 3 or mk >= 3) and 3 or (run >= 2 or mk >= 2) and 2 or 1
    local baseAng = -0.78 + Rnd(q) * 0.65
    if isGrudge and tier <= 2 then
        Slash(x, y, age, 54, 1.32, "#ffe099", 0.16)
        Slash(x, y, age - 0.055, 46, -0.56, "#ffb648", 0.14)
        Ring(x, y, age, 68, "#ff881a", 0.58)
        Ring(x, y, age - 0.08, 48, "#d92414", 0.52)
        Sparks(x, y, age, 14, "#ff9a2e", q, 80, true)
    elseif tier == 1 then
        Slash(x, y, age, 38, baseAng, "#f5dfa0", 0.16)
        Ring(x, y, age, 44, "#e6be58", 0.44)
        Sparks(x, y, age, 7, "#f0cc6e", q, 56)
    elseif tier == 2 then
        Slash(x, y, age, 48, baseAng, "#ffe585", 0.16)
        Slash(x, y, age - 0.06, 46, baseAng + 1.38, "#ffd147", 0.15)
        Ring(x, y, age, 60, "#ffd100", 0.52)
        Sparks(x, y, age, 11, "#ffb833", q, 74)
    elseif tier == 3 then
        Slash(x, y, age, 58, baseAng - 0.55, "#ffd875", 0.15)
        Slash(x, y, age - 0.05, 58, baseAng + 0.55, "#ffb03a", 0.15)
        Slash(x, y, age - 0.10, 60, baseAng + 1.55, "#ff8f24", 0.16)
        Ring(x, y, age, 76, "#ff8c1a", 0.58)
        Ring(x, y, age - 0.08, 54, "#ffd147", 0.50)
        Sparks(x, y, age, 16, "#ff8e24", q, 92, true)
    else
        Slash(x, y, age, 70, -0.68, "#ffe280", 0.15)
        Slash(x, y, age - 0.045, 70, 0.68, "#ff9824", 0.15)
        Slash(x, y, age - 0.09, 60, 0.00, "#ff6418", 0.13)
        Slash(x, y, age - 0.09, 60, 1.57, "#ff6418", 0.13)
        Ring(x, y, age, 96, "#ff5214", 0.66)
        Ring(x, y, age - 0.07, 70, "#ffd100", 0.58)
        Sparks(x, y, age, 22, "#ff771c", q, 112, true)
    end
end

-- the screen jolts, then settles
local function Shake(a, s, f)
    if a < 0 or a > 1.2 then return 0, 0 end
    local o = s * exp(-a * 6.5)
    return sin(a * f * 1.3 + 1) * o, cos(a * f) * o
end

---------------------------------------------------------------------------
-- A plan, and a tick
---------------------------------------------------------------------------

-- Show plan S from the start: the trail's pieces are worked out once.
function D.Load(S)
    for _, list in ipairs({ V.walk or {}, V.dash or {} }) do
        for _, seg in ipairs(list) do if seg.lines then HideOld(seg) end end
    end
    V.S, V.wp, V.dp, V.evN = S, 0, 0, 0
    V.walk, V.dash = Cut(S)
    V.psSet = nil
    for _, s in pairs(V.sheets) do if s and s.shown then s.f:Hide() s.shown = false end end
end

-- The latest event at u (its index), found from the last one.
local function EventsTo(S, u)
    local n, ev = V.evN, S.ev
    while ev[n + 1] and ev[n + 1].u <= u do n = n + 1 end
    while n > 0 and ev[n].u > u do n = n - 1 end
    V.evN = n
    return ev[n]
end
D.EventsTo = EventsTo

-- How grey the world is: from a death until you're back on your feet. When
-- your ghost's run was seen, it's grey for all of it, and the second value is
-- how far the colour has run back out from where you rose, with that place.
local GHOST = 14 -- a run longer than this into the replay is too long to stay grey for
function D.Drain(S, u, e0, age)
    if not e0 or e0.kind == "kill" then return 0 end
    for _, z in ipairs(S.rez or {}) do
        if z.u > e0.u then
            if z.u - e0.u > GHOST then break end
            if u < z.u then return Ease(age / 0.18) end
            if u - z.u >= WAVE then return 0 end
            return 1, (u - z.u) / WAVE, z
        end
    end
    local untilU = e0.u + 2.6
    for _, s in ipairs(S.st) do
        if s.k ~= "g" and s.p[1][3] > e0.t + 3 then
            untilU = min(Plan.When(S, s.p[1][3]), e0.u + 5.5)
            break
        end
    end
    return Ease(age / 0.18) * Ease((untilU - u) / 0.5 + 0.02) * (e0.kind == "fall" and 0.75 or 1)
end

-- Draw the map at u through camera cam { x, y, w } (yards). Returns what
-- the screen layers need: you, the latest event and its age, the zone.
function D.Frame(u, cam)
    local S = V.S
    local fx = cfg.replay.fx ~= false
    local me = Plan.You(S, u, V.me)
    local t = me.t
    local e0 = EventsTo(S, u)
    local age = e0 and u - e0.u or 99
    local push = 1
    if e0 and age < 1.6 and fx then
        if e0.kind == "kill" then
            local amp = e0.beat == "streak" and 0.11 or (e0.tier == 1 and 0.055 or 0.08)
            local snap = age < 0.07 and Ease(age / 0.07) or exp(-(age - 0.07) * 2.5)
            push = 1 + amp * snap
        elseif e0.kind == "death" then
            local amp = e0.beat == "streakEnd" and 0.07 or 0.045
            local dip = age < 0.11 and Ease(age / 0.11) or exp(-(age - 0.11) * 2.0)
            push = 1 - amp * dip
        end
    end
    local k = W / cam.w * push
    local X0, Y0 = W / 2 - cam.x * k, V.SH / 2 - cam.y * k
    local sx, sy = 0, 0
    if fx and e0 then
        local run = e0.run or 0
        local mag = e0.kind == "kill" and (e0.beat == "streak" and 13 + min(4, run) * 1.6 or (e0.tier == 1 and 7 or 10))
            or e0.kind == "death" and (e0.beat == "streakEnd" and 25 or 17) or 4
        sx, sy = Shake(age, mag, e0.kind == "death" and 19 or 38)
    end
    V.world:ClearAllPoints()
    V.world:SetPoint("TOPLEFT", V.stage, "TOPLEFT", sx, -sy)
    local drain, wave, rose = 0, nil, nil
    if fx then drain, wave, rose = D.Drain(S, u, e0, age) end
    -- (the trail's colours come back all at once with it, V.drain; the map's by the circle)
    V.drain, V.rise = wave and 1 - Ease(wave) or drain, nil
    if wave then
        V.rise = V.ring or {}
        V.ring = V.rise
        V.rise.x, V.rise.y, V.rise.r = X0 + rose.x * k, Y0 + rose.y * k, 20 + 1250 * wave ^ 1.5
    end
    local m = DrawMaps(S, u, cam, k, X0, Y0, drain)
    -- the old trail's frame: UNIT yards a unit, its origin the plane's
    local ps = k * UNIT
    V.ps, V.lw = ps, Width(cam.w)
    V.plane:SetScale(ps)
    V.plane:ClearAllPoints()
    V.plane:SetPoint("TOPLEFT", V.world, "TOPLEFT", X0 / ps, -Y0 / ps)
    Pass(V.walk, "wp", FRESH, u)
    Pass(V.dash, "dp", 0, u)
    if not V.psSet or abs(ps / V.psSet - 1) > 0.03 then Rethick() end
    if abs(V.drain - (V.toneSet or 0)) > 0.08 or (V.drain == 0 and (V.toneSet or 0) ~= 0) then Retone() end
    local heat = (fx and e0) and min(6, e0.run or 0) or 0
    DrawFresh(u, t, me, k, X0, Y0, heat)
    DrawCrossings(S, u, k, X0, Y0)
    Done(V.case) Done(V.ink) Done(V.cross) Done(V.crossInk)
    DrawMarks(S, u, k, X0, Y0, e0, fx)
    DrawDeeds(S, u, k, X0, Y0, fx)
    Done(V.blood) Done(V.pins)
    -- inside a dungeon or a match: you're behind the door, its medallion shows instead
    local inside = false
    for _, e in ipairs(S.deeds or {}) do
        if e.u > u then break end
        if (e.kind == "run" or e.kind == "bg") and u < e.u1 then inside = true end
    end
    if inside then V.arrow:Hide() V.ride:Hide() V.wings:Hide() V.glow:Hide()
    else
        if fx then DrawTrailEmbers(S, u, me, k, X0, Y0, e0, age, heat) end
        DrawYou(u, me, k, X0, Y0, e0, age, heat)
    end
    if fx and e0 and age < 1.05 then DrawImpact(e0, age, k, X0, Y0) end
    if not inside then DrawDing(S, u, me, k, X0, Y0, fx) end
    DrawSpirit(S, u, k, X0, Y0, fx)
    Done(V.fx) Done(V.add)
    local creepVig = 0
    if fx then
        for _, cr in ipairs(S.creeps or {}) do
            if u >= cr.u0 and u < cr.u1 then
                local prog = C01((u - cr.u0) / max(0.01, cr.u1 - cr.u0))
                creepVig = Ease(prog) * (cr.highStakes and 0.34 or 0.20)
                break
            end
        end
    end
    local o = V.out or {}
    V.out = o
    -- (the screen's dark lifts as the colour comes back, and a little before it)
    if wave then drain = 0.6 * (1 - Ease(wave)) elseif drain > 0 then drain = drain * (1 - 0.4 * Ease(age - 1.2)) end
    o.me, o.e0, o.age, o.map, o.drain, o.heat, o.k, o.X0, o.Y0, o.fx, o.creepVig = me, e0, age, m, drain, heat, k, X0, Y0, fx, creepVig
    return o
end

-- Only the map, for your film: S.film { z } is the land it's in. Returns where
-- yards fall on the stage: x0, y0 and stage units a yard.
function D.Map(S, u, cam)
    local k = W / cam.w
    local X0, Y0 = W / 2 - cam.x * k, V.SH / 2 - cam.y * k
    V.world:ClearAllPoints()
    V.world:SetPoint("TOPLEFT", V.stage, "TOPLEFT", 0, 0)
    V.drain, V.rise = 0, nil
    DrawMaps(S, u, cam, k, X0, Y0, 0)
    V.arrow:Hide() V.ride:Hide() V.wings:Hide() V.glow:Hide()
    return X0, Y0, k
end

-- Forget the drawing (the replay ended): hide what was shown.
function D.Clear()
    for _, list in ipairs({ V.walk or {}, V.dash or {} }) do
        for _, seg in ipairs(list) do if seg.lines then HideOld(seg) end end
    end
    V.wp, V.dp = 0, 0
    for _, p in ipairs({ V.case, V.ink, V.cross, V.crossInk, V.blood, V.pins, V.fx, V.add }) do
        if p then p.n = 0 Done(p) end
    end
    for _, s in pairs(V.sheets) do if s and s.shown then s.f:Hide() s.shown = false end end
end
