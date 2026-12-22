-- Warpath: ReplayPlaces
-- The insides of dungeons, for the replay (docs/visual-language.md, 10b):
-- which of the game's own floor maps a dungeon has, which room each boss
-- stands in, and the ways between the rooms. The client gives addons no
-- position inside a dungeon, so these are drawn by hand over the floor maps;
-- the replay walks them in the order you killed the bosses.
--
-- A map is 1002 x 668, as the world map's are. A way is { floor, x, y, x, y,
-- ... }; a boss's name before a point says that's their room. Ways of one
-- floor that share a point are joined there. The first point of a part that
-- joins nothing before it is where you come into it (its stairs or its door).
local ADDON, ns = ...

local P = {}
ns.ReplayPlaces = P

-- art: the folder of Interface\WorldMap that holds the floors' pictures
-- lead: the way in from the door, walked first
-- glow, fx: the place's own light, and what a boss's death sets loose there
-- scene: the painting the door opens on, a part (l, t, r, b, in pixels) of the
-- client's 512 x 512 Interface\EncounterJournal\UI-EJ-LOREBG-<art>, and the
-- lights that flicker in it (x, y, how wide, on the same picture)
-- faceless: bosses the client has no portrait of
P.BY = {
    [289] = { -- Scholomance
        art = "ScholomanceOLD", glow = { 0.49, 0.91, 0.47 }, fx = "soul",
        scene = { art = "Scholomance", l = 22, t = 34, r = 356, b = 240, light = { 1, 0.59, 0.24 }, flicker = 1,
            fires = { 101, 102, 34, 112, 120, 34, 158, 116, 34, 82, 120, 34, 187, 206, 62, 275, 175, 62, 92, 172, 26, 207, 186, 26 } },
        lead = { 1, 389, 432, 392, 368, 450, 367, 600, 365, 730, 360 },
        ways = {
            -- up the stairs: the hall, the Herald's balcony, the Viewing Room
            { 2, 612, 176, 480, 170, 495, 120, "Kirtonos the Herald", 495, 68 },
            { 2, 480, 170, 393, 172, 360, 190, 360, 310, 440, 312, 510, 312, 543, 370, 543, 430,
                "Vectus", 530, 505, "Marduk Blackpool", 468, 528 },
            -- Jandice's crypt, the Great Ossuary, the Headmaster's Study and its three halls
            { 3, 297, 189, 500, 189, 509, 98, "Jandice Barov", 541, 95 },
            { 3, 355, 545, 355, 590, 283, 590, 283, 520, "Rattlegore", 316, 430, "Death Knight Darkreaver", 316, 380 },
            { 3, 614, 420, 617, 312, 663, 312, 663, 250, 722, 248, 782, 250, 784, 304, 784, 368, 726, 370, 663, 368, 663, 312 },
            { 3, 663, 312, "Darkmaster Gandling", 722, 306 },
            { 3, 722, 248, "Lorekeeper Polkelt", 722, 147 },
            { 3, 784, 304, "Doctor Theolen Krastinov", 887, 304 },
            { 3, 726, 370, "Instructor Malicia", 726, 468 },
            -- the laboratory, and the vaults
            { 4, 480, 390, 404, 400, "Ras Frostwhisper", 404, 541, "Kormok", 404, 606 },
            { 4, 640, 200, 672, 200, 725, 197, "Lord Alexei Barov", 791, 198 },
            { 4, 672, 200, "Lady Illucia Barov", 671, 100 },
            { 4, 672, 200, "The Ravenian", 673, 322 },
        },
        faceless = { ["Death Knight Darkreaver"] = true },
    },
    [189] = { -- Scarlet Monastery: a floor for each wing
        art = "ScarletMonastery", glow = { 1, 0.41, 0.28 }, fx = "bell",
        scene = { art = "ScarletMonastery", l = 22, t = 66, r = 362, b = 275, light = { 0.47, 0.78, 1 }, flicker = 0.4,
            fires = { 244, 192, 30, 265, 192, 30, 254, 217, 30 } },
        ways = {
            -- the Graveyard; its three rares walk the cloister, so their spots are near enough
            { 1, 842, 552, 830, 528, 760, 528, 760, 437, 735, 437, "Interrogator Vishas", 722, 398, 668, 405, 648, 400,
                648, 375, 565, 375, 440, 375, 340, 375, "Bloodmage Thalnos", 243, 374 },
            { 1, 440, 375, "Fallen Champion", 420, 435 },
            { 1, 340, 375, "Ironspine", 330, 440 },
            { 1, 340, 375, "Azshir the Sleepless", 340, 318 },
            -- the Library
            { 2, 131, 166, 147, 166, 147, 118, 207, 118, 207, 332, 255, 332, 255, 466, 308, 466, 308, 515,
                "Houndmaster Loksey", 295, 562 },
            { 2, 308, 466, 388, 466, 388, 415, 452, 414, 452, 270, 528, 270, 528, 132, 836, 125, "Arcanist Doan", 836, 497 },
            -- the Armory
            { 3, 609, 635, 632, 622, 632, 595, 672, 545, 676, 420, 748, 420, 748, 335, 783, 335, 783, 250, 748, 250,
                748, 178, 675, 178, 675, 135, 786, 135, "Herod", 786, 72 },
            -- the Cathedral
            { 4, 620, 612, 606, 582, 490, 582, 490, 340, 490, 215, "Scarlet Commander Mograine", 490, 183, 490, 145,
                "High Inquisitor Whitemane", 492, 108 },
            { 4, 490, 215, 565, 203, 572, 172, "High Inquisitor Fairbanks", 555, 167 },
        },
        faceless = { ["Azshir the Sleepless"] = true, ["Fallen Champion"] = true, ["Ironspine"] = true },
    },
}

---------------------------------------------------------------------------
-- Rooms and routes
---------------------------------------------------------------------------

-- The ways of a place as points joined to their neighbours, once.
local function Net(place)
    if place.net then return place.net end
    local net = { room = {}, pts = {} }
    local at = {}
    for _, way in ipairs(place.ways) do
        local f, last, name, i = way[1], nil, nil, 2
        while i <= #way do
            if type(way[i]) == "string" then
                name = way[i]
                i = i + 1
            end
            local x, y = way[i], way[i + 1]
            i = i + 2
            local key = f .. ":" .. x .. ":" .. y
            local n = at[key]
            if not n then
                n = { f = f, x = x, y = y, to = {} }
                at[key] = n
                net.pts[#net.pts + 1] = n
            end
            if name then net.room[name], name = n, nil end
            if last then last.to[#last.to + 1], n.to[#n.to + 1] = n, last end
            last = n
        end
    end
    -- each point's way in: the first point of the part it belongs to
    for _, n in ipairs(net.pts) do
        if not n.door then
            local todo = { n }
            n.door = n
            while #todo > 0 do
                local a = table.remove(todo)
                for _, b in ipairs(a.to) do
                    if not b.door then
                        b.door = n
                        todo[#todo + 1] = b
                    end
                end
            end
        end
    end
    place.net = net
    return net
end
P.Net = Net

function P.Room(place, boss) return Net(place).room[boss] end

-- The shortest way from room a (or, with none or no way there, from the
-- door of b's part) to room b: its points { x, y }, and whether you had to
-- be set down at that door.
function P.Route(place, a, b)
    Net(place)
    local moved = a ~= nil and a.door ~= b.door
    if not a or moved then a = b.door end
    local far, from, open = { [a] = 0 }, {}, { a }
    while #open > 0 do
        local bi = 1
        for i = 2, #open do if far[open[i]] < far[open[bi]] then bi = i end end
        local n = table.remove(open, bi)
        if n == b then break end
        for _, m in ipairs(n.to) do
            local d = far[n] + math.sqrt((m.x - n.x) ^ 2 + (m.y - n.y) ^ 2)
            if not far[m] then open[#open + 1] = m end
            if not far[m] or d < far[m] then far[m], from[m] = d, n end
        end
    end
    local out, n = {}, b
    while n do
        table.insert(out, 1, { n.x, n.y })
        n = from[n]
    end
    return out, moved
end

-- The twelve pictures of a floor, four to a row.
function P.Tile(place, floor, i)
    return "Interface\\WorldMap\\" .. place.art .. "\\" .. place.art .. floor .. "_" .. i
end

function P.Painting(place) return "Interface\\EncounterJournal\\UI-EJ-LOREBG-" .. place.scene.art end

-- A boss's portrait in the client, or nil.
function P.Face(place, boss)
    if place.faceless and place.faceless[boss] then return nil end
    return "Interface\\EncounterJournal\\UI-EJ-BOSS-" .. boss
end
