-- Warpath: the Atlas on the world map (3.9.0)
-- A map mode you open (the "Atlas" layer, off by default), replacing the
-- gilt roads. Joe, 2026-12-16: "my actual travel, sort of like etched into
-- the map", a cool feature to look at, not always on; which lands you travel
-- through and which dungeons you run. 3.10: the marks (pins, trail, haze,
-- runs, spirit healers) stay on top of it (Map.lua). Approved look (Joe, 08:51Z; the
-- stylist's treatment C, the art director's specs, visual-language 10a):
--   * roads in fine sepia ink, darker and wider with use, never metal; the
--     lesser ones (strength under Atlas.LESSER) dotted; no cities
--   * on a continent, a political map (3.10, Joe picked it 2026-12-18 after
--     calling the 3.9 sepia wash "completely cursed"): every land you
--     travelled printed in one of the book's inks, crisp to its own border
--     (Art/atlas/<id>, tools/art/atlas_lands.py), stronger with more days,
--     its name and "N days" on it; the rest keep the game's print, every
--     border re-inked lightly; never a paper or white haze (10a)
--   * each dungeon you ran: a portcullis on a paper roundel, its name, and
--     "14 runs" in italic; hover for its record
--   * a title cartouche (top right): book card stock, double rule, rubric
--     corner lozenges, a gilt lip, the compass; "THE TRAVELS OF", the name in
--     rubric, an ornament, "N miles in <land>"
--   * a key card (bottom left): a land you travelled / ridden often / once
--     or twice / a dungeon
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
local OXBLOOD = { 112, 22, 18 }     -- the Atlas's roads in "oxblood" (3.10)
local FADED = { 110, 84, 52 }
local PAPER = { 238, 222, 186 }     -- the doors' paper roundels
local GILT = { 214, 170, 74 }

AM.G = {
    roadWeight = 1.6,
    -- the roads' ink: "ink" (near-black) or "oxblood" (Joe 2026-12-18 picked
    -- oxblood, width only: "D")
    roadStyle = "oxblood",
    -- a ridden-often road's width, px: least ridden, most ridden
    road = { 2.5, 8 },
    -- where on the book's left page the cards' paper is cut (book px)
    stock = { 150, 170 },
    -- the cartouche: right edge and top, 1002 px map
    title = { w = 214, h = 118, right = 12, top = 12, rule = { 4, 7 }, compass = 40, pad = 14 },
    key = { w = 238, h = 82, left = 12, bottom = 12, row = 20, sample = 34 },
    door = { r = 9, label = 13, runs = 12, gap = 6 },
    dash = { 3, 2.5 }, dotMin = 1.4,
    -- the lands: print strength min + span * (days / most) ^ curve; borders
    land = { name = 15, days = 12, lead = 16, small = 13, smallDays = 11, smallLead = 14, names = 40 },
}

-- Each land's coarse shape (GRID x GRID cells over its rect, row by row, hex;
-- tools/art/atlas_lands.py): a label must sit on its own land.
AM.GRID = 32
AM.SHAPE = {
    [1411] = "007ff80000fff80000fff80000fff800000fe000000fe000000ff000001ff000001fe000001fe000001ff000001ff000001ff000003ff000003ff000003ff000003ff000001ff000001ff000000ff000000ff000000ff600000ffe00000ffe000007fe000003fe000003fe000001be0000003e0000003c000000180000001800",
    [1412] = "0078000000fe000000ff000000ffc00001ffe00001ffe00001ffe00001fff00000fff80000fff80000fff80000fff80000fff800007ff000007ff000007ff000007ff800007ffc00003ffe00007ffe00007ffe00007ffe00007ffe00007ffe00007ffe00007ffe00007ffe00003ffe00001ffc00000ff0000007e00000000000",
    [1413] = "0003f8000003f800000ff800001ff800001ff800001ff800001ff800003ff800003ff800003ff800001ff800001ff800000ff800001ff800001ff800000ff800000ff800000ff800000ff800000ff000000f8000000f8000000fc000000fc000001fc000001f8000001f8000001f8000001f8000001f8000000f800000038000",
    [1416] = "00600000007f0000007f8000007f8000003fe000001ff000001ff3e0001ffbf8003ffff8003ffff8007ffff8047ffff03ffffff07ffffffc7ffffffefffffffefffffffcfffffffcfffffffcfffffffcfffffffcfffffffcfffffffcfffffffefffffffefffffffefffffffcfffffbfcfffff878fffff000ffffc000ffffc000",
    [1417] = "0000000000000000000000000040000001c0000003f0000007f00d0007f81fc00ffc3fe00ffeffe00fffffe01fffffe01fffffe01fffffe01fffffc00fffff8007ffff0007ffff0007ffff000fffff000fffff000fffff000fffff000fffff0003ffff0003fff00003fff00003ffe00001ff800000e700000000000000000000",
    [1418] = "00000000000380000007c0000007fe000007fe000007ff000007fff00007fff81c07fff83c1ffffc7e7ffffc7efffffcfffffffcfffffffcfffffffcfffffffcfffffffc7ffffffc7ffffffe7ffffffe7ffffffe7ffffffe3ffffffe3ffffffe7ffffffc7ffffff87ffffe007ffffe007feffc003c07e0000001c00000000000",
    [1419] = "000000000003f000000ffe00000ffe00000ffe00000ffe00000ffe00000ffe00001ffe00007ffe0000fffe0000fffe0001fffe0001fffe0001fffe0001fffe0001fffe0000fffc0000fffc0000fffc0000fffc0000fff80001ffe00001ffe00000ffe00000ffe00000ffc000007f0000003e0000000800000000000000000000",
    [1420] = "000000000000000000000000000000000000000000000000000000e0000607f0000ffff8000ffffc1fcffffc3fdffffc7ffffffc7ffffffc7ffffffe7ffffffe7ffffffefffffffe7ffffffc7ffffff07ffffff07ffffff07ffffff07ffdfff07fe1fff07fc1ffe03fc07c001f8010000f000000000000000000000000000000",
    [1421] = "0000000000003c000000fc000038fc00003ffc00003fff80003fff80001fffc0001fffc0001fffc0000fffc0000fff80000fff00000ffc000007fc000007fe000007fe000007fc000003fc000007fc00000ffc00000ffc000007f8000007fc000007fc000007fe000007fc000007800000070000000700000006000000000000",
    [1422] = "0000000000030000000f8000001fc000003fc000003ffc00003ffc00001ffe00000fff000007ff000007ff800007ff800007ff800007ff800007ff8003efff8007ffff8007ffffc007ffffc007ffffe007ffffe003ffffe0007fffe0007ffff0007ffff0003fffe0001fffe0000fffe0000fff80000ff000000ff0000007f000",
    [1423] = "7ffffff87ffffffc7ffffffe7ffffffe7fffffff7fffffff7ffffffffffffffffffffffffffffffffffffffefffffffefffffffefffffffefffffffffffffffffffffffffffffffefffffffefffffffeffffffffffffffffffffffff7fffffff7fffffff3fffffff1ffffffe0ffffffe07fffffe07f0fffc038003fc000001f8",
    [1424] = "000000000000060000004e0000004e0000007f0000007f8000007f8000007fc000407fc001f1fff831fbfffc73fffffe7ffffffe7ffffffe7ffffffe7ffffffe7ffffffc1ffffffc0ffffff803fffff003ffffe001ffffc001ffffc001f1ffc006001fc00e000f800c000f0000000f0000000700000007000000020000000000",
    [1425] = "000000000000000000001f0000003f8000007f8000007f8000007f8000007f000100ff000383ff0003c3ff0003f7ff001fffff003fffff003fffffe03fffffe07fffffe07fffffe07fffffe07fffffe067ffffc003ffffc001ffffc001ffffc000ffffc000787fc000307fc000007fc000003980000000000000000000000000",
    [1426] = "00000000000000000000000000000000000000000000000000000000000000000005f800003ffc3001fffc7003fff07003fff07003fff07003fffdf801fffff801fffff800fffff800ffffe0007fffc001ff9f8003ff000003fe000003f0000003e0000003e0000001c000000000000000000000000000000000000000000000",
    [1427] = "000000000001ffc0007bffe003ffffe007fffff00ffffff00ffffff00fffffe00fffffe00fffffe00fffffe01fffffe01fffffe01fffffc01fffffc01fffffc01fffff800fffff800fffff800fffff800fffff800fffffc01fffffe01fffffe01fffffc01fffffc00fffffc007ffff8000ffff00007fe600003fe000001fc000",
    [1428] = "0000000000000000000000000000001e0000003e00403c7e0fe5ffff1fffffff3fffffff3fffffff3fffffff7fffffff3fffffff3fffffff3fffffff3fffffff3fffffff3fffffff3fffffff1fffffff1fffffff1fffffff1fffffff0fffffff07fe7ffe01fe3ffc007c01f80000004000000000000000000000000000000000",
    [1429] = "0300000007fc00000ffe00000ffe00001ffe00003ffe00003ffc00007ffe00007fffc0007fffc0003fffe7803fffffe03fffffe01ffffff01ffffff00ffffff00ffffff00ffffff007fffff807fffffc0ffffffc0ffffffe0ffffffe0ffffffe0fffffff0fffffff07fffffe07fffffe07fffffe07fffffc07ffe7f007fe0000",
    [1430] = "00000000000000000000000000000000000f0000001f8000003f8000003f8000003fc000007fc000007fe000007fe000007ff000007ff000007ff000007ff000007ff000007ff80000fff80000fffc00007ffc00007ffc00007ff800003ff800003ff800003ff000001fe0000000000000000000000000000000000000000000",
    [1431] = "00000000000000000000c0040001f00e0003fffe001ffffe0e7ffffe1ffffffc3ffffff87ffffff87ffffffc7ffffffc7ffffffc3ffffffc3ffffffc3ffffffc3ffffff83ffffff83ffffff83ffffff03ffffff01ffffff01ffffff00ffffff00ffffff007fffff003ffff00010fde0000070000000600000000000000000000",
    [1432] = "000000000004400001ffe00003fff80007ffff8007ffffc007ffffc003ffffe003ffffe003ffffe003ffffe003ffffc001ffffc001ffffc000ffffe000ffffe001ffffe001ffffe001fffff007fffff807fffff807fffff807fffff00fffffc00fffffc00f7fff000f7ffc000e3fc000063fc000000fe0000007c00000038000",
    [1433] = "07ffff000fffff800fffff801fffff801fffffc01ffffff01ffffff83ffffff83ffffff83ffffffc7ffffffcfffffffcfffffffefffffffefffffffeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffdeffff7f80efe03f000000000000000000",
    [1434] = "007e000001ff000003ff800007ff800007ff800003ff800007ffc00007ffc00007ffc00003ffc00001ff800000ffc00000ffc00000ffc00001ff800001ff000001fe000001fc000001fc000001fc000001f8000001f0000001f0000001f0000001f8000001fc000000fc000000f8000000580000000000000000000000000000",
    [1435] = "000003f800000ffc00000ffe00001ffe00003fff00007ffe0003fffe303ffffc7ffffffc7ffffffc7ffffffc7ffffffc7ffffffe3ffffffe7ffffffe7ffffffe7ffffffe7ffffffefffffffefffffffefffffffe7ffffffe3e7e3ffc1c7c3ff800381ff800301ffe00000fff000007ff000003f3000001f0000000f000000060",
    [1436] = "00000000000270000007f000000ff000001ff000001ff000003ff800007ff800007ff80000fff80000fff80000fff80000fff80000fff80000fff80000fffc0001fffc0001fffc0001fffc0001fffc0001fffe0001fffe0000ffff0000ffff0000ffff8000ffdf8000ff878001fe038001fe000001fe00000080000000000000",
    [1437] = "00000000000000000001c0000033e000007be00003ffe00007fff0000ffff8000ffffc000ffffe000fffff000fffff800fffffe01ffffff01ffffff81ffffff83ffffffc7fb9fffc7f00fffc7800fffc3800fffc0000fffc0000fffc0001fffc0000fff800007ff000000fc00000000000000000000000000000000000000000",
    [1438] = "00000000000000000000000000000000000000000006000000070000001f8000003ff000007ff800007ffc00007ffc0000fffc0001fffc0003fffc0003fffe0007fffe0007fffe0007ffff0003fffe0007fffe000ffffe000ffffc0000cff800000ff800000ff0000007e0000000e0000000e000000060000000000000000000",
    [1439] = "0000040000001c0000001c0000007800000078000000f8000007f8000007f8000007f800000ff000001fe000001fe000001fc000001f8000001f8000001f0000001f0000001f0000001f0000001f0000001f0000001e0000001e0000003e0000003f0000003e0000003e0000007e000000ff000000fe000000fe0000003e0000",
    [1440] = "00000000000000003c0000007fe000007ff000007ff000003ff800003ff820003ff870073ffcf8073ffdf80f3ffff8ff1ffffdff07ffffff0fffffff0ffffffe0ffffffe0ffffffe0ffffffe07fffffe07fffffe03fffffc01fffffc007ffffc000ffffe0003fffc0001fffc0000fff800001f00000006000000000000000000",
    [1441] = "30000000380000007c0000007c000000fe3000007ff000007ff800007ff800003ffc00003ffc00003fff00007fff80003fffc0003ffffc003ffffe001fffffe001fffff000fffff8007ffff8003ffff8000f3ff800000ff8000007f8000007f8000007f800000ff800000ff800000ff800000ff000000ff0000007c000000000",
    [1442] = "003e0000007e000000fe000000ff000000ff0000007f0000007f0000003f000000078000000380000003cf800007ffc0001fffe0003fffe0003fffe0003fffe0007ffff000ffffe000ffffe001ffffe001ffffc001fffc0001fcf80000f8f80000f8f80000f0f9f000e03ff000003ff000001ff000001ff000001ff800001ff8",
    [1443] = "0003fe0000c3fff000e3fff800c3fffc000ffffc000ffffc001ffffc001ffffc001ffffc003ffffc003ffffc007ffffc007ffffc00fffff800fffff000ffffe001ffffc001ffffc001ffff8001ffff8003ffff8003ffff8003ffffe003fffff003fffff003fffff003fffff003ffffe001ffffe0003fffc0001ff600001e0000",
    [1444] = "001fc000001fe000003fe000003fe000003fe000003fe000001fe000001fe080001fe3c0001fe7e0001ffff8000ffffc00effffc01f7fffe01f7fffe01f7fffe01f7fffc01e7fff001e7ffe001e3ffe001f3ffe001f3ffe001f3ffe001f7ffc001f7fc0001fff80001fbb00001f8000001f8000000f8000000f0000000600000",
    [1445] = "00301000007ff800007ff9c0007ff9c000fffbe000fffbe000fffbe000fffbe000fffbc000fff980007ff800007ff800007ffc00007ffe0000ffff0000ffff0000ffff00007fff00007fff00007ff600007ff000007ff000007ff000007ff000003ff800003ff000000ff0000007e0000001c000000000000000000000000000",
    [1446] = "00780000007c0000007c0000007c0000007c0e00003fde00003ffe00003ffe00003ffe00003ffe00003ffe00007ffe00007fff00007fff0000ffff8001ffff8001ffff0001ffff0001fffe0001fffc0001fff80000fff80000fff80000fff80000fff000003ff000003ff0000019f0000001f0000001f0000001e0000000e000",
    [1447] = "0000000000003fc00001fff00003fff80007fff8000ffff8000ffff8001ffff8001ffff8001ffffc003ffffc003ffff807ffffe00fffffc01fffffc01fffffc01ffffe001ffffe001ffffe001ffffe001ffffe003ffffe003ffffe003fffff003fffff003fffff801fffff800fffff8001ffff800007ff000007ff0000000000",
    [1448] = "00007c000000fc000007fe00000ffc00001ffc00001ffc00001ffc00001ffc00001ffc00001ffc00003ff800003fe000003f8000001f8000003f0000003f0000003f8000003f0000007f0000007f0000007f8000003f8000003f8000003fc000003fc000001fe000001ff000001ff000000ff0000007f0000003f0000001e000",
    [1449] = "00000000000ff800007ffc0000fffe0001ffff8003ffffc003ffffc003ffffe003ffffe007ffffe007ffffe007ffffe007ffffe007ffffe00fffffe00fffffe00fffffe007ffffe007ffffe007ffffe007ffffe007ffffe003ffffe007ffffe003ffffc003ffffc003ffff8001ffff0001fffc00007ffc00003ff8000000f000",
    [1450] = "000000000000000000000000000000000000000000000c00000e0c00001ff800001ff800007ff000007ff000007ff800007ff800007ff800007ffc00007ffe00007ffe00007fff0000ffff0000ffff8000ffff80007fff80007fff80007fff000027fc000003f8000007f0000007e00000000000000000000000000000000000",
    [1451] = "00000000000000000781f00007fffe0007fffe6007ffffe00fffffe00fffffe00fffffe00fffffc00fffffc00fffffc00fffff8007ffff0007fffe0007fffe0007fffe000ffffe000ffffe000ffffe000ffffe000ffffe0007fffe0007fffe000ffffe000ffffe000ffffc000ffffc000ffffc000ffffc0007fff80003f1f800",
    [1452] = "000000000003e0000007fc00000ffc00000ffe000007fe000007fe000003fe000003ff00007fff0000ffff0000ffff0000ffff0000fffe0000fffe0000fffe00007ffe000000fe000000ff0000007f0000007f0000007e0000007e0000007e000000fc000001fc000001fc000001f8000001f0000001e0000000000000000000",
    [2482] = "00000000000000000000000000000000000017e00003fff0001ffffc007ffffe00fffffe01fffffe1dffffff3fffffff7ffffffe7ffffffefffffffefffffffefffffffefffffffefffffffcfffffffcfffffffcfffffffe7ffffffe7ffffffe7ffffffe3ffffffe3ffffffc1ffffffc0ffffffc03fffff801fffff800ffc000",
    [2548] = "0003fe000007ff00000fff00001fffc0001fffe0007ffff000fffff801fffffc01fffffc03fffffc03fffffc07fffffc07fffffc07fffffc07fffffc0ffffff80ffffff01ffffff03ffffff03fffffe07fffffe07fffffe07fffffe07fffffe03fffffe03fffffc01fffff801fffff80007fff80003fff00003fff00003fff00",
    [2652] = "03ff47c00fffffe00ffffff01ffffff01ffffff01ffffff81ffffff81ffffff81ffffff81ffffff81ffffff81ffffff00ffffff00ffffff007fffff007fffff007ffffe007ffffe007fffff007fffff003fffff003fffff003fffff003fffff003fffff007ffffe007ffffe00fffffe00fffffe007ffffe007ffffc001eff000",
}

-- The client's own lettering on each continent map (its name and the seas),
-- as fractions of the map: our labels keep off it like any other text (S1).
AM.PRINTED = {
    [1414] = { { 0.352, 0.490, 0.640, 0.538 }, { 0.224, 0.214, 0.320, 0.320 }, { 0.731, 0.566, 0.826, 0.648 } },
    [1415] = { { 0.346, 0.546, 0.536, 0.594 }, { 0.408, 0.596, 0.652, 0.646 }, { 0.204, 0.388, 0.298, 0.494 },
               { 0.674, 0.338, 0.826, 0.440 } },
}

-- Every land with its own print: where its name sits (the land's deepest
-- point, in the zone's own 0..1, from tools/art/atlas_lands.py) and its ink.
AM.LANDS = {
    [1411] = { 0.475, 0.439 },
    [1412] = { 0.502, 0.744 },
    [1413] = { 0.482, 0.268 },
    [1416] = { 0.377, 0.678 },
    [1417] = { 0.436, 0.588 },
    [1418] = { 0.615, 0.498 },
    [1419] = { 0.467, 0.475 },
    [1420] = { 0.623, 0.518 },
    [1421] = { 0.541, 0.295 },
    [1422] = { 0.561, 0.658 },
    [1423] = { 0.514, 0.455 },
    [1424] = { 0.635, 0.502 },
    [1425] = { 0.557, 0.549 },
    [1426] = { 0.424, 0.467 },
    [1427] = { 0.447, 0.439 },
    [1428] = { 0.686, 0.498 },
    [1429] = { 0.471, 0.646 },
    [1430] = { 0.482, 0.643 },
    [1431] = { 0.514, 0.494 },
    [1432] = { 0.537, 0.541 },
    [1433] = { 0.486, 0.447 },
    [1434] = { 0.357, 0.213 },
    [1435] = { 0.666, 0.428 },
    [1436] = { 0.459, 0.561 },
    [1437] = { 0.725, 0.584 },
    [1438] = { 0.467, 0.521 },
    [1439] = { 0.498, 0.275 },
    [1440] = { 0.686, 0.646 },
    [1441] = { 0.404, 0.475 },
    [1442] = { 0.572, 0.533 },
    [1443] = { 0.494, 0.682 },
    [1444] = { 0.627, 0.541 },
    [1445] = { 0.475, 0.459 },
    [1446] = { 0.502, 0.467 },
    [1447] = { 0.424, 0.643 },
    [1448] = { 0.502, 0.221 },
    [1449] = { 0.494, 0.490 },
    [1450] = { 0.486, 0.553 },
    [1451] = { 0.436, 0.393 },
    [1452] = { 0.561, 0.385 },
    [2482] = { 0.537, 0.576 },
    [2548] = { 0.506, 0.498 },
    [2652] = { 0.518, 0.381 },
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

local function Dotted(D, thick, a, x1, y1, x2, y2, col)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then return end
    local dash, gap = AM.G.dash[1] * K, AM.G.dash[2] * K
    thick = math.max(thick, AM.G.dotMin * K)
    local d = 0
    while d < len and D.nl < D.budget do
        local e = math.min(len, d + dash)
        local ax, ay, bx, by = x1 + dx * d / len, y1 + dy * d / len, x1 + dx * e / len, y1 + dy * e / len
        D.roads[#D.roads + 1] = { Line(D, thick, col or SEPIA, a, ax, ay, bx, by), ax, ay, bx, by, w = thick }
        d = e + gap
    end
end

-- 3.10, a roads overlay (Joe 2026-12-18: "really lean into the map being a
-- roads overlay"): the roads are the picture. Each ridden-often road is cut
-- onto the print, darker and wider the more you ride it; once-or-twice
-- roads stay dotted.
local function Roads(D, scene)
    local A, w, h, g = ns.Atlas, D.w, D.h, AM.G
    local solid = {}
    for _, e in ipairs(scene.zones) do
        local id = e.p.mapID
        if not A.CITY[id] then
            local p = e.p
            local sx, sy, ox, oy = p.sx * w, p.sy * h, p.ox * w, p.oy * h
            A.Stretches(e.z, function(ax, ay, bx, by, L)
                if D.nl >= D.budget then return end
                local wd, al = A.Weight(L)
                wd = wd * g.roadWeight
                local x1, y1, x2, y2 = ox + ax * sx, oy + ay * sy, ox + bx * sx, oy + by * sy
                if L < A.LESSER then Dotted(D, wd * 1.5 * K, al, x1, y1, x2, y2, g.roadStyle == "oxblood" and OXBLOOD or SEPIA)
                else solid[#solid + 1] = { wd, al, L, x1, y1, x2, y2 } end
            end)
        end
    end
    local st = g.roadStyle
    local function Put(r, wd, col, a, sub)
        if D.nl >= D.budget then return end
        D.roads[#D.roads + 1] = { Line(D, wd * K, col, a, r[4], r[5], r[6], r[7], sub), r[4], r[5], r[6], r[7], w = wd * K }
    end
    -- 3.10 r5 (Joe: "really lean into the map being a roads overlay"): the
    -- roads come first. A ridden-often road runs 2.5 px (least) to 8 px
    -- (this character's most ridden), deepening with use: in near-black ink ("ink") or in
    -- oxblood ("oxblood"), a colour the print never uses, so a road is never
    -- taken for a border or a river
    local hue = st == "oxblood" and OXBLOOD or INK
    -- against this character's own busiest road, so anyone's map has bold roads
    local most = A.LESSER + 0.5
    for _, r in ipairs(solid) do most = math.max(most, r[3]) end
    for _, r in ipairs(solid) do
        local k = math.sqrt((r[3] - A.LESSER) / (most - A.LESSER))
        local c = { SEPIA[1] + (hue[1] - SEPIA[1]) * (0.55 + 0.45 * k), SEPIA[2] + (hue[2] - SEPIA[2]) * (0.55 + 0.45 * k),
            SEPIA[3] + (hue[3] - SEPIA[3]) * (0.55 + 0.45 * k) }
        local wd = g.road[1] + (g.road[2] - g.road[1]) * k
        Put(r, wd, c, 0.85 + 0.15 * k, 5)
    end
end

---------------------------------------------------------------------------
-- The lands: a political map of the continent
---------------------------------------------------------------------------

local function Overlaps(a, list)
    for _, b in ipairs(list) do
        if a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] then return true end
    end
    return false
end

-- Is the canvas point x, y on zone p's own land?
local function OnLand(p, x, y, D)
    local sh = AM.SHAPE[p.mapID]
    if not sh then return true end
    local u, v = (x / D.w - p.ox) / p.sx, (y / D.h - p.oy) / p.sy
    if u < 0 or u >= 1 or v < 0 or v >= 1 then return false end
    local n = AM.GRID
    local i = math.floor(v * n) * n + math.floor(u * n)
    local hex = tonumber(sh:sub(math.floor(i / 4) + 1, math.floor(i / 4) + 1), 16) or 0
    return math.floor(hex / 2 ^ (3 - i % 4)) % 2 == 1
end
AM.OnLand = OnLand

-- A label's box lies on the land: its corners (2 px in) and its middle.
local function BoxOnLand(p, b, D)
    local i = 2 * K
    for _, pt in ipairs({ { b[1] + i, b[2] + i }, { b[3] - i, b[2] + i }, { b[1] + i, b[4] - i }, { b[3] - i, b[4] - i },
        { (b[1] + b[3]) / 2, (b[2] + b[4]) / 2 } }) do
        if not OnLand(p, pt[1], pt[2], D) then return false end
    end
    return true
end

-- A land's name may lean over its border a little, as on a printed map:
-- its middle and the inner part of its line must be on the land
local function NameOnLand(p, b, D, withDays, nl)
    -- every line of the name, and "N days", wholly inside its own land, never
    -- over a border into the next (Joe 2026-12-18: names "spill across the
    -- borders and into the other zones")
    nl = nl or 1
    local rows = nl + (withDays == false and 0 or 1)
    local i, h = 2 * K, (b[4] - b[2]) / rows
    for k = 0, rows - 1 do
        local y = b[2] + (k + 0.5) * h
        for _, x in ipairs({ b[1] + i, (b[1] + b[3]) / 2, b[3] - i }) do
            if not OnLand(p, x, y, D) then return false end
        end
    end
    return BoxOnLand(p, b, D)
end

-- The continent's own lettering, as boxes on the canvas
local function Printed(D, scene, taken)
    D.printed = {}
    for _, r in ipairs(AM.PRINTED[scene.viewed] or {}) do
        local b = { r[1] * D.w, r[2] * D.h, r[3] * D.w, r[4] * D.h }
        taken[#taken + 1] = b
        D.printed[#D.printed + 1] = b
    end
end

local function Lands(D, scene, taken)
    local A, g = ns.Atlas, AM.G.land
    D.lands = {}
    if not (scene.viewed == 1414 or scene.viewed == 1415) then return end
    local list = {}
    for _, e in ipairs(scene.zones) do
        local p = e.p
        local L = AM.LANDS[p.mapID]
        if L and not A.CITY[p.mapID] and p.sx < 0.9 then
            local n = A.Days(p.mapID)
            list[#list + 1] = { p = p, L = L, n = n }
        end
    end
    -- no tint on the lands (Joe 2026-12-18 dropped it: "Is that even
    -- necessary?"): they keep the game's print; a land you travelled gets
    -- its name and days (AM.Names) and one seal (Map.lua)
    D.landList = list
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
                -- its name goes on later (AM.DoorLabels), after the lands'
                -- names: a land's name matters more than a door's
                D.doors[#D.doors + 1] = { d = d, name = d.name, runs = d.runs, x = x, y = y, r = r,
                    box = { x - r, y - r, x + r, y + r }, p = scene.proj[d.zone],
                    hot = Hot(d, x - r, y - r, x + r, y + r) }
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
    -- the face is the book's own card stock: the page's paper itself, cut
    -- from the left page (Book.Parchment), as every raised card in the
    -- Chronicle is (Joe 2026-12-18: "textured ... like the card stock
    -- from the book"; before, a flat near-white, then a flat tan)
    local face = Tex("ARTWORK", 1)
    face:SetBlendMode("BLEND")
    face:SetVertexColor(1, 1, 1, 1)
    local w, h = (x1 - x0) / K, (y1 - y0) / K
    ns.Book.Parchment(face, AM.G.stock[1], AM.G.stock[2], AM.G.stock[1] + w, AM.G.stock[2] + h)
    face:SetPoint("TOPLEFT", overlay, "TOPLEFT", x0, -y0)
    face:SetSize(x1 - x0, y1 - y0)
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
    local line = Text("gari", 13, INK, ns.ChronLedger and ns.ChronLedger.Comma and ns.ChronLedger.Comma(miles) .. " miles in " .. land
        or (miles .. " miles in " .. land), 0, 0, "m")
    -- the card grows to its widest line, 10 px clear of its right edge
    -- inside the rules (spacing S3; "Eastern Kingdoms" touched it, art
    -- director 3.10 r1): never a smaller type
    local cs = g.compass * K
    local text0 = 16 * K + cs + 4 * K
    local w = math.max(g.w * K, text0 + Width(line) + g.pad * K * 2)
    local h = g.h * K
    local x1, y0 = D.w - g.right * K, g.top * K
    local x0, y1 = x1 - w, y0 + h
    Card(D, x0, y0, x1, y1, true)
    -- the compass, in the card's left part
    local c = Tex("ARTWORK", 3)
    c:SetTexture(ART .. "book\\compass")
    c:SetVertexColor(C255(INK))
    c:SetAlpha(0.85)
    c:SetPoint("CENTER", overlay, "TOPLEFT", x0 + 16 * K + cs / 2, -(y0 + h / 2))
    c:SetSize(cs, cs)
    local tx = x0 + text0 + (w - text0) / 2 - 4 * K
    Text("friz", 9, FADED, "THE TRAVELS OF", tx, y0 + 30 * K, "m")
    local who = (ns.myName or UnitName and UnitName("player") or "?")
    Text("morph", 19, RUBRIC, who, tx, y0 + 56 * K, "m")
    Ornament(D, tx, y0 + 66 * K, 46 * K)
    line:ClearAllPoints()
    line:SetPoint("TOP", overlay, "TOPLEFT", tx, -(y0 + 92 * K - 13 * K * 0.82))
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
    local hue = AM.G.roadStyle == "oxblood" and OXBLOOD or INK
    Line(D, 2.4 * K * AM.G.roadWeight * 2.5, hue, 1, sx0, y - 4 * K, sx1, y - 4 * K, 7)
    Text("gari", 12, INK, "a road you ride often", tx, y, "l")
    y = y + g.row * K
    local d = sx0
    while d < sx1 do
        Line(D, AM.G.dotMin * K * AM.G.roadWeight * 1.5, AM.G.roadStyle == "oxblood" and OXBLOOD or SEPIA, 0.75, d, y - 4 * K, math.min(sx1, d + AM.G.dash[1] * K), y - 4 * K, 7)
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

-- A dungeon's or a land's name, or the game's own lettering, cuts through the
-- road ink: every road stroke whose line comes within 2 px of its box is
-- hidden, as My Travels does. No paper fill, no halo (style guide 10a).
local function KnockOut(D)
    local boxes = {}
    for _, d in ipairs(D.doors or {}) do boxes[#boxes + 1] = d.box end
    for _, l in ipairs(D.lands or {}) do boxes[#boxes + 1] = l.box end
    -- and the game's own lettering on the continent (KALIMDOR, the seas)
    for _, b in ipairs(D.printed or {}) do boxes[#boxes + 1] = b end
    for _, r in ipairs(D.roads) do
        if r.out then r[1]:Show() r.out = nil end   -- runs twice: Draw, then Names
        -- clear of the letters by the road's own half-width and 2 px more
        local pad = (r.w or 0) / 2 + 2 * K
        for _, b in ipairs(boxes) do
            if r[1] and Crosses(r[2], r[3], r[4], r[5], b[1] - pad, b[2] - pad, b[3] + pad, b[4] + pad) then
                r[1]:Hide()
                r.out = true
                break
            end
        end
    end
end

-- The doors' names, placed after the lands' names and the marks, so a mark
-- never covers one and a land keeps its name first (art director, 3.10 r1)
local function DoorLabels(D, taken, UnderStroke)
    local g = AM.G.door
    for _, dr in ipairs(D.doors or {}) do
        local d, x, y, r, p = dr.d, dr.x, dr.y, dr.r, dr.p
        -- the name (bold, upright) with "N runs" in italic after it,
        -- right of the door, else left, else below, else above; on
        -- the door's own land and clear of other words. If it won't
        -- fit, the name alone, also inside the land (Joe: no name
        -- spills over a border); if that won't either, no label (the door's
        -- hover still says it all). Art director, 3.10 r1.
        local name = Text("garb", g.label, INK, d.name, 0, 0, "l")
        local runs = Text("gari", g.runs, INK, d.runs .. (d.runs == 1 and " run" or " runs"), 0, 0, "l")
        local wn, wr = Width(name), Width(runs)
        local lh = g.label * K
        local at, box, withRuns
        for _, full in ipairs({ true, false }) do
            local total = full and (wn + 4 * K + wr) or wn
            local tries = {
                { x + r + g.gap * K, y + lh * 0.35 },
                { x - r - g.gap * K - total, y + lh * 0.35 },
                { x - total / 2, y + r + lh + 2 * K },
                { x - total / 2, y - r - 6 * K },
            }
            for _, tr in ipairs(tries) do
                local b = { tr[1] - 2 * K, tr[2] - lh, tr[1] + total + 2 * K, tr[2] + 4 * K }
                if b[1] >= 0 and b[3] <= D.w and not Overlaps(b, taken) and not UnderStroke(b)
                    and (not p or BoxOnLand(p, b, D)) then
                    at, box, withRuns = tr, b, full
                    break
                end
            end
            if at then break end
        end
        if at then
            taken[#taken + 1] = box
            name:ClearAllPoints()
            name:SetPoint("TOPLEFT", overlay, "TOPLEFT", at[1], -(at[2] - lh * 0.82))
            if withRuns then
                runs:ClearAllPoints()
                runs:SetPoint("TOPLEFT", overlay, "TOPLEFT", at[1] + wn + 4 * K, -(at[2] - g.runs * K * 0.82))
            else
                runs:Hide()
            end
        else
            name:Hide()
            runs:Hide()
            box = { x - r, y - r, x + r, y + r }
        end
        -- the words stand straight on the print, no paper halo
        -- (Joe, 3.9.0 test14: it read as white haze; style guide
        -- 10a): the road ink through them is knocked out (KnockOut)
        local x0, y0 = math.min(x - r, box[1]), math.min(y - r, box[2])
        dr.hot:ClearAllPoints()
        dr.hot:SetPoint("TOPLEFT", overlay, "TOPLEFT", x0, -y0)
        dr.hot:SetSize(math.max(x + r, box[3]) - x0, math.max(y + r, box[4]) - y0)
        dr.box = box
    end
end

-- 3.10: the lands' names go on last, after the marks (Map.lua calls this
-- once its pins and lines are down): a name never sits under a mark, on the
-- continent's own lettering, or off its land (art director, round 1).
local Sweep
function AM.Names(D, scene, marks)
    if not (D and D.landList and D.atlasTaken) then return Sweep() end
    local g, taken = AM.G.land, D.atlasTaken
    marks = marks or {}
    for _, b in ipairs(marks.boxes or {}) do taken[#taken + 1] = b end
    local function UnderStroke(b)
        for _, sg in ipairs(marks.segs or {}) do
            local pad = (sg[5] or 1) / 2 + 2 * K
            if Crosses(sg[1], sg[2], sg[3], sg[4], b[1] - pad, b[2] - pad, b[3] + pad, b[4] + pad) then return true end
        end
        return false
    end
    local list = D.landList
    -- names on the lands you travelled, most days first, each in its
    -- land's largest clear spot; left out only where nothing fits (the
    -- land still shows; its tip is the land's name on the game's own map)
    table.sort(list, function(a, b) return a.n > b.n end)
    for i, l in ipairs(list) do
        if l.n > 0 and i <= g.names then
            local p, L = l.p, l.L
            local cx, cy = (p.ox + L[1] * p.sx) * D.w, (p.oy + L[2] * p.sy) * D.h
            local title = ns.MapName and ns.MapName(p.mapID) or "?"
            local name = Text("gari", g.name, INK, title, 0, 0, "m")
            local days = Text("gari", g.days, INK, l.n .. (l.n == 1 and " day" or " days"), 0, 0, "m")
            local lh = g.lead * K
            -- one line, or a long name broken over two (narrower, so it
            -- fits more lands): "Eastern / Plaguelands"
            local forms = { { title, 1 } }
            local sp = title:find(" ", math.floor(#title / 2) - 3) or title:find(" ")
            if sp then forms[2] = { title:sub(1, sp - 1) .. "\n" .. title:sub(sp + 1), 2, title:sub(1, sp - 1), title:sub(sp + 1) } end
            -- where to try: the land's deepest point first, then every
            -- other spot of its own land, nearest first (AM.SHAPE)
            local tries, n, sh = { { 0, 0 } }, AM.GRID, AM.SHAPE[p.mapID]
            if sh then
                local spots = {}
                for gy = 0, n - 1 do            -- 16 across, 32 down: names are wide, not tall
                    for gx = 0, n - 1, 2 do
                        local x = (p.ox + (gx + 0.5) / n * p.sx) * D.w
                        local y = (p.oy + (gy + 0.5) / n * p.sy) * D.h
                        if OnLand(p, x, y, D) then
                            spots[#spots + 1] = { x - cx, y - cy, (x - cx) ^ 2 + (y - cy) ^ 2 }
                        end
                    end
                end
                table.sort(spots, function(a, b) return a[3] < b[3] end)
                for _, sp in ipairs(spots) do tries[#tries + 1] = sp end
            end
            -- the largest clear spot wins, not the nearest (art director,
            -- 3.10 r2): every spot is scored by its room to the nearest
            -- mark, word or lettering, with a little pull to the middle
            local function Room(box)
                local m = 40 * K
                for _, tb in ipairs(taken) do
                    if box[1] < tb[3] and tb[1] < box[3] and box[2] < tb[4] and tb[2] < box[4] then return -1 end
                    local dx = math.max(tb[1] - box[3], box[1] - tb[3], 0)
                    local dy = math.max(tb[2] - box[4], box[2] - tb[4], 0)
                    m = math.min(m, math.sqrt(dx * dx + dy * dy))
                end
                return m
            end
            -- full size with "N days", then a size smaller, then the name
            -- alone; one line or two each time; then only the hover. Never
            -- below 13 px: smaller italic reads faint on the bright print
            -- (art director, r4)
            local sizes = {
                { g.name, g.days, g.lead, true }, { g.small, g.smallDays, g.smallLead, true },
                { g.small, g.smallDays, g.smallLead, false },
            }
            local best
            for _, sz in ipairs(sizes) do
                local fn, fd, lead, withDays = sz[1], sz[2], sz[3] * K, sz[4]
                name:SetFont(FONT.gari, fn * K, "")
                days:SetFont(FONT.gari, fd * K, "")
                for _, form in ipairs(forms) do
                    local wn = 0
                    for k = form[3] and 3 or 1, form[3] and 4 or 1 do   -- the widest line
                        name:SetText(form[k])
                        wn = math.max(wn, Width(name))
                    end
                    local wd = withDays and math.max(wn, Width(days)) or wn
                    local nl = form[2]
                    local below = withDays and (nl * lead + 3 * K) or ((nl - 1) * lead + fn * K * 0.3 + 2 * K)
                    for _, tr in ipairs(tries) do
                        local x, top = cx + tr[1], cy - lead / 2 + tr[2]
                        local box = { x - wd / 2 - 2 * K, top - fn * K * 0.82, x + wd / 2 + 2 * K, top + below }
                        local room = box[1] >= 0 and box[3] <= D.w and Room(box) or -1
                        -- 4 px of air to any other word or mark (S1)
                        if room >= 4 * K and NameOnLand(p, box, D, withDays, nl) and not UnderStroke(box) then
                            -- enough air (8 px) counts the same anywhere; then the land's
                            -- heart wins (Joe: some names were "awkwardly placed")
                            local score = math.min(room, 8 * K) - math.sqrt(tr[1] ^ 2 + tr[2] ^ 2) / 4
                            if not best or score > best.score then
                                best = { score = score, x = x, top = top, box = box, form = form, sz = sz, nl = nl }
                            end
                        end
                    end
                    if best then break end
                end
                if best then break end
            end
            local placed = best ~= nil
            if best then
                local fn, fd, lead, withDays = best.sz[1], best.sz[2], best.sz[3] * K, best.sz[4]
                name:SetFont(FONT.gari, fn * K, "")
                name:SetText(best.form[1])
                if name.SetSpacing then name:SetSpacing(lead - fn * K) end
                name:ClearAllPoints()
                name:SetPoint("TOP", overlay, "TOPLEFT", best.x, -(best.top - fn * K * 0.82))
                if withDays then
                    days:SetFont(FONT.gari, fd * K, "")
                    days:ClearAllPoints()
                    days:SetPoint("TOP", overlay, "TOPLEFT", best.x, -(best.top + best.nl * lead - fd * K * 0.82))
                else
                    days:Hide()
                end
                taken[#taken + 1] = best.box
                D.lands[#D.lands + 1] = { id = p.mapID, n = l.n, box = best.box, small = best.sz[1] ~= g.name, days = withDays }
            end
            if not placed then name:Hide() days:Hide() end
        end
    end
    DoorLabels(D, taken, UnderStroke)
    KnockOut(D)
    Sweep()
end

-- Hide what this draw didn't use
function Sweep()
    for i = texN + 1, #tex do tex[i]:Hide() end
    for i = fsN + 1, #fs do fs[i]:Hide() end
    for i = hotN + 1, #hots do hots[i]:Hide() end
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
        D.atlasTaken = taken
        Roads(D, scene)
        Title(D, scene, taken)
        Key(D, taken)
        Printed(D, scene, taken)
        Doors(D, scene, taken)
        Lands(D, scene, taken)
        KnockOut(D)
        AM.last = D
        -- the lands' names and the sweep follow the marks: AM.Names
    else
        Sweep()
    end
end

-- for tests
function AM._fs() return fs end
