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
-- maps: a floor whose pictures are another folder's
-- lead: the way in from the door, walked first
-- glow, fx: the place's own light, and what a boss's death sets loose there
-- (one or more of ReplayInside.lua's FX)
-- scene: the painting the door opens on, a part (l, t, r, b, in pixels) of the
-- client's 512 x 512 Interface\EncounterJournal\UI-EJ-LOREBG-<art>, and the
-- lights that flicker in it (x, y, how wide, on the same picture); or of
-- another picture of the client's, by file ID or path, and its size (file, w, h)
-- own: a dungeon the client has no floor map of. It has top-down pictures of
-- the place, so the floor is those, toned to a clean parchment: art, the name
-- of its shape and its wall in Art\replay (tools/design/replay/floors.py);
-- size, a picture's side on the map; tiles, each one's file ID and top left
-- free: no map of the place at all, so the run plays on its painting: the way
-- through the picture, the bosses spread along it in the order they fell
-- ends: a raid's last boss, whose fall clears it
-- faces: bosses the client has no portrait of, by the look (creature display
-- ID) the game can draw one from; a name: their portrait goes by that; false:
-- nobody to draw, so a skull
local PAGE = { [1] = "Uldaman\\Uldaman2_" } -- a parchment with its corners clear, under a floor of our own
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
        faces = { ["Death Knight Darkreaver"] = 14591 },
    },
    [189] = { -- Scarlet Monastery: a floor for each wing
        art = "ScarletMonastery", glow = { 1, 0.41, 0.28 }, fx = "bell",
        scene = { art = "ScarletMonastery", l = 22, t = 66, r = 362, b = 275, light = { 0.47, 0.78, 1 }, flicker = 0.4,
            fires = { 244, 192, 30, 265, 192, 30, 254, 217, 30 } },
        ways = {
            -- the Graveyard, its three rares out on the grass
            { 1, 842, 552, 830, 528, 760, 528, 760, 437, 735, 437, "Interrogator Vishas", 722, 398, 668, 405, 648, 400,
                648, 375, 565, 375, 440, 375, 340, 375, "Bloodmage Thalnos", 243, 374 },
            { 1, 440, 375, "Fallen Champion", 394, 320 },
            { 1, 340, 375, "Ironspine", 319, 452 },
            { 1, 340, 375, "Azshir the Sleepless", 282, 316 },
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
        faces = { ["Azshir the Sleepless"] = 5534, ["Fallen Champion"] = 5230, ["Ironspine"] = 5231 },
    },
    [389] = { -- Ragefire Chasm
        art = "Ragefire", glow = { 1, 0.5, 0.16 }, fx = "ember",
        scene = { art = "RagefireChasm", l = 26, t = 70, r = 356, b = 273, light = { 1, 0.6, 0.2 }, flicker = 1,
            fires = { 180, 133, 30, 210, 150, 20, 62, 192, 36, 92, 200, 22, 288, 214, 32, 326, 184, 26 } },
        ways = {
            { 1, 612, 48, 680, 62, 700, 95, 664, 145, 657, 260, 652, 370, 655, 435, 620, 462, 583, 435, 575, 330,
                "Oggleflint", 565, 258 },
            { 1, 583, 435, 608, 420, 606, 300, 603, 225, 575, 190, 535, 205, 520, 265, 532, 325, 515, 375, 480, 408,
                "Taragaman the Hungerer", 409, 386, 412, 452, 345, 470, 322, 500, "Jergosh the Invoker", 344, 546 },
            -- the upper level, over Jergosh's head
            { 1, 409, 386, 362, 378, 325, 388, 290, 415, 270, 480, 262, 560, 300, 598, 375, 602, "Bazzalan", 425, 575 },
        },
    },
    [43] = { -- Wailing Caverns
        art = "WailingCaverns", glow = { 0.35, 1, 0.72 }, fx = "spore",
        scene = { art = "WailingCaverns", l = 26, t = 46, r = 356, b = 249, light = { 0.3, 1, 0.85 }, flicker = 0.3,
            fires = { 285, 212, 44, 285, 150, 26, 212, 112, 34 } },
        ways = {
            { 1, 462, 396, 476, 352, 430, 326, 385, 315, 380, 270, "Kresh", 387, 236, 310, 248, 285, 268, 262, 296, 210, 306,
                150, 306, 122, 312, 126, 345, "Lord Cobrahn", 160, 380 },
            { 1, 310, 248, "Lady Anacondra", 308, 289 },
            { 1, 150, 306, 95, 262, 62, 196, 100, 160, 150, 158, 176, 195, "Lord Pythas", 191, 267 },
            { 1, 387, 236, 470, 262, 512, 300, 528, 370, 505, 415, 528, 475, 545, 520, 595, 535, "Skum", 621, 495 },
            { 1, 621, 495, 598, 445, "Deviate Faerie Dragon", 580, 405 },
            { 1, 595, 535, 660, 556, 718, 525, 742, 450, 705, 390, 650, 372,
                "Lord Serpentis", 617, 359, "Verdan the Everliving", 553, 312 },
            { 1, 387, 236, 396, 195, 384, 150, 368, 125, "Mutanus the Devourer", 345, 93 },
        },
        faces = { ["Deviate Faerie Dragon"] = 1267 },
    },
    [36] = { -- The Deadmines
        art = "TheDeadmines", glow = { 1, 0.8, 0.36 }, fx = { "ember", "dust" },
        scene = { art = "Deadmines", l = 26, t = 82, r = 356, b = 285, light = { 1, 0.8, 0.35 }, flicker = 1,
            fires = { 237, 206, 26, 56, 166, 26, 66, 238, 44, 104, 262, 34 } },
        ways = {
            { 1, 299, 88, 250, 92, 248, 170, 255, 240, 295, 285, 290, 350, 330, 385, "Rhahk'Zor", 365, 411, 430, 402, 478, 405,
                495, 445, 445, 485, 440, 535, 460, 580, "Sneed's Shredder", 495, 582, "Sneed", 522, 556, 560, 580, 625, 604,
                660, 595, 650, 560, 612, 535, 612, 485, 570, 470, 555, 425 },
            { 1, 478, 405, 484, 358, "Miner Johnson", 528, 335 },
            -- down the foundry's ramp, along the docks, and up the ship
            { 2, 125, 590, "Gilnid", 124, 507, 124, 430, 135, 395, 225, 380, 270, 325, 335, 305, 410, 312, 425, 270, 424, 210,
                445, 145, 480, 125, "Mr. Smite", 517, 118, 540, 140, 556, 180, 540, 230, 536, 290, 558, 330, 590, 350,
                607, 325, "Edwin VanCleef", 607, 300, "Captain Greenskin", 580, 240 },
            { 2, 590, 350, 640, 345, "Cookie", 667, 288 },
        },
        faces = { ["Rhahk'Zor"] = 14403, ["Sneed's Shredder"] = 1269, ["Mr. Smite"] = 2026, ["Captain Greenskin"] = 7113,
            ["Edwin VanCleef"] = 2029, ["Miner Johnson"] = 556 },
    },
    [33] = { -- Shadowfang Keep
        art = "ShadowfangKeep", glow = { 0.56, 0.78, 1 }, fx = "soul",
        scene = { art = "ShadowfangKeep", l = 26, t = 50, r = 356, b = 253, light = { 0.75, 1, 0.8 }, flicker = 0.4,
            fires = { 226, 215, 40, 183, 134, 16, 250, 134, 16, 312, 134, 16, 315, 71, 18 } },
        ways = {
            { 1, 705, 405, 696, 384, 640, 380, 612, 384, 600, 432, 632, 438, "Rethilgore", 667, 483 },
            -- the courtyard, the way round, and the Commander's hall
            { 1, 600, 432, 565, 443, 530, 400, 440, 340, 405, 270, 370, 205, 330, 205, 290, 255, 262, 312, 200, 292, 170, 350,
                146, 400, 115, 480, 88, 565, 200, 612, 240, 500, 268, 470, 290, 450, "Commander Springvale", 280, 402 },
            -- the kitchen and the dining hall
            { 2, 600, 80, 555, 95, "Razorclaw the Butcher", 480, 165, 448, 235, 400, 300, 345, 420, "Baron Silverlaine", 304, 514 },
            -- the ramparts
            { 7, 465, 110, 512, 135, 480, 210, 455, 268, 436, 295, 475, 312, 560, 338, "Deathsworn Captain", 635, 362, 700, 392, 722, 425,
                700, 495, 684, 545, "Odo the Blindwatcher", 599, 553 },
            -- Arugal's tower
            { 4, 535, 605, 535, 545, 497, 505, 505, 465, "Fenrus the Devourer", 545, 359 },
            { 5, 490, 530, 500, 465, 535, 410, "Wolf Master Nandos", 580, 357 },
            { 6, 410, 555, 455, 595, 505, 590, 525, 530, 560, 420, 598, 325, 615, 290, 672, 215, "Archmage Arugal", 632, 140 },
        },
        faces = { ["Rethilgore"] = 524, ["Razorclaw the Butcher"] = 524, ["Odo the Blindwatcher"] = 522,
            ["Fenrus the Devourer"] = 2352, ["Wolf Master Nandos"] = 11179, ["Archmage Arugal"] = 2353,
            ["Deathsworn Captain"] = 3224 },
    },
    [48] = { -- Blackfathom Deeps
        art = "BlackFathomDeeps", glow = { 0.3, 0.9, 1 }, fx = "bubble",
        scene = { art = "BlackFathomDeeps", l = 26, t = 60, r = 356, b = 263, light = { 0.35, 0.95, 1 }, flicker = 0.4,
            fires = { 221, 190, 44, 216, 160, 24, 235, 88, 18, 256, 104, 14 } },
        ways = {
            { 1, 456, 74, 500, 90, 525, 150, 530, 195, 470, 225, 425, 262, 408, 318, 375, 350, "Ghamoo-ra", 330, 404, 270, 335,
                222, 282, 180, 282, "Lady Sarevess", 114, 266 },
            { 1, 330, 404, 322, 500, 308, 585, 360, 595, 420, 620, 500, 600, 555, 555, 580, 490, 570, 430, "Gelihast", 545, 381 },
            -- Moonshrine: Aquanis comes to the stone under its water
            { 2, 390, 130, 393, 200, 383, 300, 350, 360, 306, 420, "Lorgus Jett", 332, 455, 380, 440, 410, 480, 415, 550, 465, 548,
                "Twilight Lord Kelris", 529, 548, 610, 540, 640, 572, 700, 570, 780, 575, "Aku'mai", 860, 578 },
            { 2, 410, 480, "Baron Aquanis", 445, 497 },
            { 3, 400, 420, 500, 415, 590, 375, 655, 320, 650, 250, "Old Serra'kis", 590, 204 },
        },
        faces = { ["Old Serra'kis"] = 1816, ["Aku'mai"] = 2837 },
    },
    [34] = { -- The Stockade
        art = "TheStockade", glow = { 0.62, 0.74, 1 }, fx = "dust",
        scene = { art = "TheStockade", l = 26, t = 58, r = 356, b = 261, light = { 1, 0.68, 0.3 }, flicker = 1,
            fires = { 185, 154, 34, 185, 154, 12 } },
        ways = {
            { 1, 501, 543, 501, 420, 501, 360, 501, 240, 400, 238, 320, 215, 262, 195, "Dextren Ward", 218, 177 },
            { 1, 501, 360, "Targorr the Dread", 450, 360 },
            { 1, 320, 215, "Bruegal Ironknuckle", 294, 288 },
            { 1, 501, 240, 600, 238, 680, 254, 742, 282, "Hamhock", 785, 306, "Bazil Thredd", 862, 348 },
            { 1, 680, 254, "Kam Deepfury", 700, 200 },
        },
        faces = { ["Targorr the Dread"] = 517, ["Kam Deepfury"] = 825, ["Hamhock"] = 3250, ["Bazil Thredd"] = 1621,
            ["Dextren Ward"] = 2149, ["Bruegal Ironknuckle"] = 2142 },
    },
    [90] = { -- Gnomeregan
        art = "Gnomeregan", glow = { 0.55, 1, 0.8 }, fx = "bolt",
        scene = { art = "Gnomeregan", l = 26, t = 58, r = 356, b = 261, light = { 0.75, 1, 0.75 }, flicker = 1,
            fires = { 200, 108, 26, 187, 250, 30, 322, 82, 30, 62, 165, 28 } },
        ways = {
            { 1, 644, 185, 625, 225, 575, 270, 586, 310, 584, 385, 625, 445, 690, 470, "Grubbis", 776, 446 },
            { 2, 780, 500, 760, 425, "Viscous Fallout", 760, 311, 655, 306, 580, 312, 545, 345, 540, 410, 500, 445, 390, 450, 350, 430,
                330, 370, 245, 338, 165, 370, 130, 430, 165, 445, "Electrocutioner 6000", 243, 455 },
            { 3, 275, 262, 335, 270, 385, 318, 340, 368, 378, 425, 368, 500, 362, 575, "Crowd Pummeler 9-60", 433, 588 },
            { 4, 675, 550, 612, 595, 560, 525, 512, 548, 440, 475, 300, 440, "Dark Iron Ambassador", 262, 400, 288, 305,
                "Mekgineer Thermaplugg", 314, 198 },
        },
        faces = { ["Dark Iron Ambassador"] = 6669 },
    },
    [47] = { -- Razorfen Kraul
        art = "RazorfenKraul", glow = { 0.85, 0.8, 0.4 }, fx = "thorn",
        scene = { art = "RazorfenKraul", l = 26, t = 66, r = 356, b = 269, light = { 0.5, 1, 0.8 }, flicker = 0.3,
            fires = { 178, 106, 40, 208, 194, 40, 200, 250, 30 } },
        ways = {
            { 1, 716, 560, 660, 542, 625, 515, 626, 475, 700, 475, 780, 440, 845, 390, 868, 325, "Death Speaker Jargba", 876, 278,
                830, 232, 750, 205, 690, 215, 640, 222, "Overlord Ramtusk", 575, 207, 592, 255, 580, 292, 540, 298, "Earthcaller Halmgar", 500, 313, 460, 328,
                "Roogug", 435, 380, 395, 345, 315, 322, 232, 320, 205, 370, 130, 378, 68, 400, "Agathelos the Raging", 80, 456 },
            { 1, 845, 390, "Aggem Thorncurse", 808, 346 },
            { 1, 130, 378, "Blind Hunter", 88, 324, 92, 262, 160, 258, 195, 235, "Charlga Razorflank", 219, 207 },
        },
        faces = { ["Blind Hunter"] = 4735, ["Earthcaller Halmgar"] = 6102 },
    },
    [129] = { -- Razorfen Downs
        art = "RazorfenDowns", glow = { 0.42, 0.7, 1 }, fx = { "thorn", "soul" },
        scene = { art = "RazorfenDowns", l = 26, t = 86, r = 356, b = 289, light = { 0.35, 0.75, 1 }, flicker = 0.6,
            fires = { 190, 208, 36, 222, 110, 26, 214, 138, 26, 75, 140, 26, 125, 122, 22, 236, 214, 24 } },
        ways = {
            { 1, 236, 126, 330, 130, 375, 185, 410, 135, 470, 125, "Plaguemaw the Rotting", 472, 158, 435, 185, 455, 228, 505, 228, 540, 200,
                "Tuten'kash", 593, 228, 645, 280, 720, 265, 780, 255, "Mordresh Fire Eye", 860, 313 },
            { 1, 720, 265, 735, 305, "Ragglesnout", 665, 340, 590, 320, 530, 290, 440, 278, 365, 318, 335, 380,
                "Glutton", 347, 446, 430, 508, 520, 440, 520, 360, 455, 310, 392, 345, 390, 415, "Amnennar the Coldbringer", 445, 404 },
        },
        faces = { ["Tuten'kash"] = 7845, ["Ragglesnout"] = 11382, ["Plaguemaw the Rotting"] = 6124 },
    },
    [70] = { -- Uldaman
        art = "Uldaman", glow = { 0.72, 1, 0.5 }, fx = { "rune", "dust" },
        scene = { art = "Uldaman", l = 26, t = 62, r = 356, b = 265, light = { 0.6, 1, 0.45 }, flicker = 0.2,
            fires = { 102, 180, 40, 262, 125, 44, 300, 90, 40 } },
        ways = {
            { 1, 681, 485, 650, 485, 590, 485, "Revelosh", 534, 485, 490, 485, 440, 492, 405, 500, "Ironaya", 371, 494 },
            { 1, 534, 485, 545, 540, 570, 545, 580, 580, "The Lost Dwarves", 587, 616 },
            { 1, 440, 492, 440, 440, 380, 432, 365, 405, 430, 382, 450, 355, 488, 350, "Ancient Stone Keeper", 476, 296, 430, 283, 405, 250,
                345, 268, 330, 228, "Galgann Firehammer", 267, 218 },
            { 1, 345, 268, 342, 200, 315, 170, 283, 142, 252, 172, "Grimlok", 221, 174 },
            { 1, 345, 268, 310, 290, 330, 350, "Obsidian Sentinel", 290, 402 },
            { 2, 650, 275, 672, 330, 697, 385, 640, 420, 590, 440, 582, 405, "Archaedas", 554, 339 },
        },
    },
    [209] = { -- Zul'Farrak: one map, no floors
        art = "ZulFarrak", glow = { 1, 0.78, 0.3 }, fx = "dust",
        scene = { art = "ZulFarrak", l = 26, t = 50, r = 356, b = 253, light = { 1, 0.65, 0.2 }, flicker = 1,
            fires = { 55, 222, 40, 218, 216, 40, 138, 170, 26, 282, 170, 26 } },
        ways = {
            { 0, 567, 603, 578, 540, 588, 460, 590, 400, 560, 345, 540, 292, 535, 262, 600, 262, 660, 250, "Antu'sul", 645, 185 },
            { 0, 600, 262, 575, 208, "Theka the Martyr", 529, 177, 490, 158, "Witch Doctor Zum'rah", 443, 118, 385, 115, 345, 100,
                "Shadowpriest Sezz'ziz", 318, 136, "Nekrum Gutchewer", 295, 100 },
            { 0, 318, 136, "Sergeant Bly", 262, 128 },
            { 0, 385, 115, 385, 170, "Ruuzlu", 408, 208, "Chief Ukorz Sandscalp", 438, 230 },
            { 0, 535, 262, 480, 300, 455, 350, 400, 335, 345, 298, "Gahz'rilla", 312, 277, "Hydromancer Velratha", 288, 248,
                "Dustwraith", 252, 268 },
            { 0, 345, 298, 340, 235, 345, 165, 385, 115 },
            { 0, 535, 262, "Zerillis", 566, 285 },
            { 0, 535, 262, "Sandarr Dunereaver", 522, 298 },
        },
        faces = { ["Antu'sul"] = 7353, ["Witch Doctor Zum'rah"] = 6434, ["Shadowpriest Sezz'ziz"] = 6441,
            ["Sergeant Bly"] = 6433, ["Gahz'rilla"] = 7271, ["Zerillis"] = 9293, ["Sandarr Dunereaver"] = 9291,
            ["Dustwraith"] = 9292 },
    },
    [349] = { -- Maraudon
        art = "Maraudon", glow = { 0.75, 1, 0.42 }, fx = "spore",
        scene = { art = "Maraudon", l = 26, t = 46, r = 356, b = 249, light = { 1, 0.92, 0.35 }, flicker = 0.4,
            fires = { 72, 68, 44, 150, 62, 30, 175, 72, 36 } },
        ways = {
            -- the orange way in
            { 1, 623, 187, 622, 130, 570, 140, 515, 165, 480, 205, 440, 175, 395, 170, 378, 120, "Noxxion", 360, 68 },
            { 1, 395, 170, 375, 235, 325, 258, 235, 232, "Razorlash", 164, 228, 150, 290, 175, 362, 235, 345, 278, 385, 256, 450,
                250, 525, "Meshlok the Harvester", 247, 584 },
            -- the purple
            { 1, 769, 439, 758, 392, 700, 380, 648, 450, 640, 400, 600, 345, 560, 312, "Tinkerer Gizlock", 506, 350 },
            { 1, 560, 312, 555, 385, 512, 440, 508, 510, 480, 575, 420, 580, 410, 525, "Lord Vyletongue", 379, 475 },
            { 2, 290, 40, "Celebras the Cursed", 246, 93, 262, 150, 285, 200, 282, 256, 290, 320, 340, 372,
                380, 370, "Landslide", 413, 328, 450, 372, 415, 420, 425, 470, "Rotgrip", 414, 546, 340, 535,
                "Princess Theradras", 260, 526 },
        },
        faces = { ["Meshlok the Harvester"] = 9014 },
    },
    [109] = { -- Sunken Temple: the trolls stand on the balconies round the pit
        art = "TheTempleOfAtalHakkar", glow = { 0.45, 1, 0.45 }, fx = "soul",
        scene = { art = "SunkenTemple", l = 26, t = 74, r = 356, b = 277, light = { 1, 0.85, 0.3 }, flicker = 0.7,
            fires = { 110, 143, 36, 292, 143, 36, 113, 178, 20, 294, 178, 20 } },
        ways = {
            { 1, 499, 71, 501, 150, 501, 205, "Gasher", 545, 222, "Loro", 590, 262, "Zul'Lor", 590, 345, "Hukku", 545, 388,
                "Zolo", 457, 388, "Mijan", 412, 345, 412, 262, 457, 222, 501, 205 },
            { 1, 501, 205, 501, 255, "Atal'alarion", 501, 303 },
            { 1, 501, 255, "Dreamscythe", 460, 285 },
            { 1, 501, 255, "Weaver", 542, 285 },
            { 1, 412, 262, 372, 210, 300, 170, 238, 175, 240, 240, "Avatar of Hakkar", 242, 305 },
            { 1, 590, 345, 650, 400, 710, 435, 765, 425, 764, 350, "Jammal'an the Prophet", 762, 305, "Ogom the Wretched", 762, 262 },
            { 1, 545, 388, 503, 420, 501, 540, "Morphaz", 478, 582, "Hazzas", 535, 582, 590, 585, "Shade of Eranikus", 667, 586 },
        },
        faces = { ["Atal'alarion"] = 7873, ["Weaver"] = 6375, ["Jammal'an the Prophet"] = 6708, ["Ogom the Wretched"] = 6709,
            ["Morphaz"] = 7975, ["Hazzas"] = 9584, ["Gasher"] = 6698, ["Loro"] = 6700, ["Zolo"] = 6699, ["Hukku"] = 6702,
            ["Mijan"] = 6707, ["Zul'Lor"] = 6701 },
    },
    [230] = { -- Blackrock Depths
        art = "BlackrockDepths", glow = { 1, 0.4, 0.14 }, fx = "ember",
        scene = { art = "BlackrockDepths", l = 26, t = 48, r = 356, b = 251, light = { 1, 0.8, 0.3 }, flicker = 0.5,
            fires = { 212, 75, 44, 210, 120, 40, 206, 165, 40, 204, 215, 44 } },
        ways = {
            { 1, 333, 530, 366, 548, 372, 515, 405, 505, 445, 525, 460, 560, 470, 590, "High Interrogator Gerstahn", 477, 617 },
            { 1, 405, 505, 470, 492, 520, 482, "Lord Roccor", 562, 448, 572, 410, "Houndmaster Grebmar", 536, 383 },
            { 1, 372, 515, 362, 440, 358, 405, 300, 385, "Bael'Gar", 257, 354 },
            { 1, 358, 405, 400, 350, 480, 280, "Lord Incendius", 567, 208, 600, 175, "Fineous Darkvire", 636, 140 },
            -- the Ring of the Law, whoever comes out of the gate
            { 2, 552, 599, 540, 599, "Ring of Law", 505, 599, 465, 599, 432, 597, 446, 560, 468, 522, 440, 482, 400, 490, 388, 518, 366, 520,
                "General Angerforge", 367, 554 },
            { 2, 505, 599, "Gorosh the Dervish", 505, 574 },
            { 2, 505, 599, "Grizzle", 527, 587 },
            { 2, 505, 599, "Eviscerator", 527, 612 },
            { 2, 505, 599, "Ok'thor the Breaker", 505, 624 },
            { 2, 505, 599, "Anub'shiah", 483, 612 },
            { 2, 505, 599, "Hedrum the Creeper", 483, 587 },
            { 2, 505, 599, "Theldren", 530, 599 },
            { 2, 552, 599, 566, 602, "Pyromancer Loregrain", 552, 636 },
            { 2, 566, 602, 568, 505, 560, 460, "Warder Stilgiss", 597, 440 },
            { 2, 366, 520, 366, 472, "Golem Lord Argelmach", 365, 434 },
            -- the Grim Guzzler, and the road to the throne
            { 2, 366, 472, 412, 452, 465, 428, "Hurley Blackbreath", 468, 402, "Ribbly Screwspigot", 486, 382,
                "Plugger Spazzring", 502, 408, "Phalanx", 526, 424 },
            { 2, 486, 382, 508, 362, "Ambassador Flamelash", 541, 325, 508, 285, 484, 262,
                "Panzor the Invincible", 496, 230, 508, 192, "The Seven", 537, 165, 580, 142, 610, 122, 660, 80, 745, 78,
                "Magmus", 804, 78, 870, 78, "Emperor Dagran Thaurissan", 898, 79,
                "Princess Moira Bronzebeard", 928, 79 },
        },
        faces = { ["Ring of Law"] = false, ["Bael'Gar"] = 12162, ["The Seven"] = 8687, ["Emperor Dagran Thaurissan"] = 8807,
            ["Ok'thor the Breaker"] = 11538, ["Anub'shiah"] = 3004, ["Panzor the Invincible"] = 8270, ["Theldren"] = 15981 },
    },
    [229] = { -- Blackrock Spire: floor 8 is the Upper Spire's own map of the Rookery
        art = "BlackrockSpire", glow = { 1, 0.3, 0.12 }, fx = { "ember", "dust" },
        maps = { [8] = "UpperBlackrockSpire\\UpperBlackrockSpire2_" },
        scene = { art = "BlackrockSpire", l = 26, t = 48, r = 356, b = 251, light = { 1, 0.25, 0.12 }, flicker = 0.5,
            fires = { 69, 100, 16, 104, 104, 14 } },
        ways = {
            { 3, 455, 305, 498, 305, 540, 262, 600, 285, 658, 305, 655, 345, 600, 375, 560, 386, "Spirestone Butcher", 502, 387, 425, 385,
                "Highlord Omokk", 387, 394, "Spirestone Battle Lord", 356, 382 },
            { 3, 387, 394, "Spirestone Lord Magus", 379, 424 },
            { 2, 545, 345, 545, 395, 556, 425, "Shadow Hunter Vosh'gajin", 556, 465, 575, 498, "Mother Smolderweb", 620, 496,
                "Crystal Fang", 655, 472 },
            { 2, 575, 498, "Bannok Grimaxe", 532, 500 },
            { 1, 655, 318, 640, 390, 560, 408, 525, 408, "War Master Voone", 525, 367 },
            { 4, 465, 440, 455, 410, "Urok Doomhowl", 455, 370 },
            { 5, 430, 498, 430, 532, 525, 535, "Quartermaster Zigris", 542, 566 },
            { 5, 430, 532, 402, 532, 378, 532, "Halycon", 381, 566 },
            { 5, 402, 532, "Gizrul the Slavener", 410, 548 },
            { 6, 340, 402, "Ghok Bashguud", 365, 402, 440, 402, 530, 403, "Overlord Wyrmthalak", 577, 406 },
            -- the Upper Spire
            { 8, 305, 120, "Pyroguard Emberseer", 303, 181, 304, 228, 340, 256, "Solakar Flamewreath", 382, 256 },
            { 7, 290, 265, 283, 226, 330, 225, 330, 180, "Goraluk Anvilcrack", 340, 160, "Jed Runewatcher", 385, 165, 425, 168, 426, 236,
                488, 238, "Warchief Rend Blackhand", 488, 171, "Gyth", 488, 126 },
            { 7, 488, 238, 548, 238, 550, 312, 600, 310, "Lord Valthalak", 622, 272, "The Beast", 645, 210 },
            { 7, 550, 312, 463, 306, 402, 312, "General Drakkisath", 350, 334 },
        },
        faces = { ["Shadow Hunter Vosh'gajin"] = 9732, ["Solakar Flamewreath"] = 9581, ["Goraluk Anvilcrack"] = 10222,
            ["Spirestone Butcher"] = 11574, ["Spirestone Battle Lord"] = 11576, ["Spirestone Lord Magus"] = 11578,
            ["Crystal Fang"] = 9755, ["Bannok Grimaxe"] = 9668, ["Ghok Bashguud"] = 11809, ["Jed Runewatcher"] = 9686,
            ["Lord Valthalak"] = 14308 },
    },
    [429] = { -- Dire Maul: a floor or more for each wing
        art = "DireMaul", glow = { 0.78, 0.55, 1 }, fx = "rune",
        scene = { art = "DireMaul", l = 26, t = 48, r = 356, b = 251, light = { 0.8, 0.65, 1 }, flicker = 0.2,
            fires = { 150, 70, 60, 262, 126, 34, 262, 196, 34 } },
        ways = {
            -- North, Gordok Commons
            { 1, 720, 618, 698, 588, "Guard Mol'dar", 696, 506, 640, 495, "Stomper Kreeg", 620, 440, 584, 498, "Guard Fengus", 497, 522,
                410, 522, 300, 522, 268, 482, 252, 442, "Guard Slip'kik", 265, 383 },
            { 1, 252, 442, 300, 434, 318, 400, "Captain Kromcrush", 320, 334, 320, 275, "Cho'Rush the Observer", 320, 222,
                "King Gordok", 319, 168 },
            -- West, the Capital Gardens
            { 2, 938, 341, 930, 295, 860, 300, 820, 360, 805, 555, 560, 555, 500, 540, "Illyanna Ravenoak", 209, 523 },
            { 2, 820, 360, 805, 160, 580, 160, 535, 230, 500, 352, 440, 354, "Tendris Warpwood", 334, 357 },
            { 3, 445, 85, "Tsu'zee", 338, 90, 340, 190, "Magister Kalendris", 339, 299 },
            { 4, 765, 250, 712, 262, 690, 340, 625, 385, 480, 385, "Immol'thar", 350, 384 },
            { 4, 480, 385, 585, 240, 602, 205, "Prince Tortheldrin", 623, 156 },
            { 4, 350, 384, "Lord Hel'nurath", 350, 430 },
            -- East, the Warpwood Quarter
            { 5, 70, 262, 118, 262, 118, 175, 165, 140, 320, 140, 440, 162, 440, 200, "Lethtendris", 440, 319 },
            { 5, 440, 162, 530, 168, 572, 218, 615, 248, "Pusillin", 740, 240 },
            { 6, 282, 370, 285, 308, 345, 285, 395, 190, 460, 185, "Alzzin the Wildshaper", 566, 192 },
            { 6, 395, 190, 404, 330, 392, 420, 405, 505, 480, 595, 530, 600, 548, 560, "Hydrospawn", 538, 477 },
            { 6, 548, 560, "Zevrim Thornhoof", 578, 495 },
        },
        faces = { ["Immol'thar"] = 14173, ["Guard Mol'dar"] = 11561, ["Guard Slip'kik"] = 11561, ["Pusillin"] = 7552,
            ["Tsu'zee"] = 11250, ["Lord Hel'nurath"] = 14556, ["Cho'Rush the Observer"] = 11537 },
    },
    [329] = { -- Stratholme: the live side, then the dead
        art = "Stratholme", glow = { 1, 0.48, 0.22 }, fx = { "ember", "soul" },
        scene = { art = "Stratholme", l = 26, t = 60, r = 356, b = 263, light = { 1, 0.5, 0.16 }, flicker = 1,
            fires = { 130, 118, 36, 44, 98, 26, 180, 175, 40, 185, 225, 36, 172, 95, 26 } },
        ways = {
            { 1, 690, 587, 667, 560, 667, 420, 650, 372, 605, 340, 603, 270, "Hearthsinger Forresten", 605, 218, 585, 178, 525, 150,
                "Timmy the Cruel", 495, 122, 430, 150, 365, 170, 330, 212, "Malor the Zealous", 299, 273, 250, 300, 205, 330, "Crimson Hammersmith", 130, 338, 90, 330,
                "Cannon Master Willey", 42, 341 },
            { 1, 205, 330, 212, 380, 252, 432, 222, 470, 248, 500, "Archivist Galford", 273, 501 },
            { 1, 248, 500, "Balnazzar", 205, 548 },
            { 1, 605, 218, 655, 170, "The Unforgiven", 737, 136, 800, 115, 832, 170, "Skul", 850, 222, 820, 300,
                "Postmaster Malown", 735, 352, 650, 372 },
            { 1, 605, 340, 578, 395, "Ezra Grimm", 562, 440 },
            { 2, 660, 605, 690, 568, 640, 510, 638, 450, 612, 385, 680, 345, "Baroness Anastari", 747, 310, 705, 245, 678, 185,
                "Maleki the Pallid", 678, 145 },
            { 2, 680, 345, "Stonespine", 645, 328, "Nerub'enkan", 573, 309, 588, 250, 588, 185, 555, 145, "Magistrate Barthilas", 569, 105 },
            { 2, 678, 185, 588, 185 },
            { 2, 555, 145, 510, 130, "Ramstein the Gorger", 453, 134, "Baron Rivendare", 392, 137 },
        },
        faces = { ["Cannon Master Willey"] = 10674, ["Archivist Galford"] = 10544, ["Nerub'enkan"] = 9793,
            ["Baron Rivendare"] = 10729, ["Postmaster Malown"] = 10669, ["Skul"] = 2606, ["Crimson Hammersmith"] = 10637,
            ["Malor the Zealous"] = 10458, ["Ezra Grimm"] = 10475, ["Stonespine"] = 7856 },
    },
    [2959] = { -- City of Dalaran: Forever's own, on the client's maps of the city and its sewers
        art = "Dalaran", glow = { 0.8, 0.52, 1 }, fx = { "rune", "bolt" },
        -- its own loading screen
        scene = { file = 7963775, w = 2992, h = 1684, l = 980, t = 270, r = 2840, b = 1414, light = { 1, 0.75, 1 }, flicker = 0.8,
            fires = { 2304, 1060, 90, 2600, 1070, 90, 2434, 530, 90, 1816, 1315, 80, 1280, 1055, 70, 2050, 430, 220 } },
        ways = {
            { 2, 335, 395, 395, 340, 440, 345, "Atrexis the Grave Knight", 492, 298 },
            { 1, 615, 357, 640, 405, "Mana Devourer", 655, 462 },
            { 1, 615, 357, 660, 330, "Arcane Anomaly", 729, 305 },
            { 1, 615, 357, 575, 340, "Fel Ancient", 500, 330 },
            { 1, 575, 340, 560, 255, 505, 215, "Mana Elemental", 500, 165, 455, 190, "Unstable Sentinel", 402, 228, 395, 290, 370, 330,
                "Shade of the Archmage", 240, 308 },
        },
        faces = { ["Atrexis the Grave Knight"] = 145787, ["Arcane Anomaly"] = 129891, ["Mana Elemental"] = 129900,
            ["Unstable Sentinel"] = 129954, ["Fel Ancient"] = 129894, ["Shade of the Archmage"] = 130061 },
    },
    [3065] = { -- Hall of Thanes
        glow = { 1, 0.66, 0.3 }, fx = { "rune", "ember" }, maps = PAGE,
        own = { art = "thanes", size = 430.1, tiles = { 7726086, 44.3, -305, 7726092, 474.4, -305, 7726140, 44.3, 125.1,
            7726146, 474.4, 125.1, 7726194, 44.3, 555.2, 7726200, 474.4, 555.2 } },
        scene = { file = 7963781, w = 2992, h = 1684, l = 570, t = 270, r = 2430, b = 1414, light = { 1, 0.72, 0.3 }, flicker = 0.9,
            fires = { 1500, 780, 260, 560, 1170, 110, 2430, 1170, 110 } },
        ways = {
            { 1, 473, 636, 473, 585, "Faldrim Anvilmar", 473, 510, 540, 510, 598, 510, 610, 470, 612, 445, "Magmatus", 628, 408,
                560, 425, 510, 432, "Plunder", 473, 440, 473, 330, "Durgen Dirgehammer", 473, 271 },
        },
        faces = { ["Faldrim Anvilmar"] = 142826, ["Magmatus"] = false, ["Plunder"] = 142840, ["Durgen Dirgehammer"] = 142837 },
    },
    [2999] = { -- Ruins of Lordaeron
        glow = { 0.5, 1, 0.72 }, fx = { "soul", "spore" }, maps = PAGE,
        own = { art = "lordaeron", size = 553, tiles = { 7255736, 185.8, -219.4, 7255742, 738.7, -219.4, 7255754, 185.8, 333.5,
            7255760, 738.7, 333.5 } },
        scene = { file = 7963782, w = 2992, h = 1684, l = 900, t = 270, r = 2760, b = 1414, light = { 0.7, 1, 0.85 }, flicker = 0.5,
            fires = { 1780, 1100, 240, 1230, 900, 200, 2560, 1050, 140 } },
        ways = {
            { 1, 575, 116, 600, 150, 640, 166, "Witherfang", 665, 221, 640, 260, 640, 312, 600, 350, 575, 400, "The Baron", 559, 454,
                500, 470, 440, 480, 380, 460, "Viktor the Vile", 335, 422, 300, 412, 335, 385, 385, 385, "Rath'mael", 420, 392 },
            { 1, 385, 385, 335, 350, 335, 312, "The Abandoned", 378, 327 },
            { 1, 335, 312, 335, 165, "Bjork", 303, 120 },
            { 1, 575, 116, 520, 122, 488, 130, "Lordaeron Captain", 461, 175 },
        },
        faces = { ["Witherfang"] = 144189, ["The Baron"] = 144188, ["Viktor the Vile"] = 139455, ["Rath'mael"] = 144175,
            ["The Abandoned"] = 138667, ["Bjork"] = 144170, ["Lordaeron Captain"] = false },
    },
    [2998] = { -- Excavation Site: Wetlands
        glow = { 0.6, 1, 0.5 }, fx = { "bubble", "dust" }, maps = PAGE,
        own = { art = "excavation", size = 440.3, tiles = { 7287260, -327.5, -221.6, 7287262, 112.8, -221.6, 7287264, 553.2, -221.6,
            7287266, -327.5, 218.8, 7287268, 112.8, 218.8, 7287270, 553.2, 218.8 } },
        scene = { file = 7963777, w = 2992, h = 1684, l = 1130, t = 270, r = 2990, b = 1414, light = { 1, 0.7, 0.3 }, flicker = 0.8,
            fires = { 2250, 1290, 130 } },
        ways = {
            { 1, 796, 207, 758, 190, 698, 181, 622, 212, "Saltspine", 520, 262, 433, 327, 375, 338, "Shadetooth", 316, 336, 295, 300,
                259, 346, 200, 330, 150, 328, 144, 391, 180, 435, 237, 463, 328, 463, "Relic Guardian", 364, 439 },
        },
        faces = { ["Saltspine"] = 144209, ["Shadetooth"] = 144210, ["Relic Guardian"] = 144224 },
    },
    [2981] = { -- Hyjal Summit
        raid = true,
        glow = { 0.85, 1, 0.45 }, fx = { "spore", "soul" },
        scene = { file = 7963778, w = 2992, h = 1684, l = 950, t = 270, r = 2666, b = 1414, light = { 1, 0.95, 0.5 }, flicker = 0.3,
            fires = { 1918, 560, 300 } },
        free = { 500, 640, 300, 565, 110, 430, 230, 345, 420, 480, 640, 520, 850, 420, 720, 330, 565, 235 },
        faces = setmetatable({}, { __index = function() return false end }),
    },
    [3052] = { -- The Barrow Deeps
        raid = true,
        glow = { 0.72, 0.6, 1 }, fx = { "soul", "dust" },
        scene = { file = 7963774, w = 2992, h = 1684, l = 880, t = 270, r = 2596, b = 1414, light = { 0.8, 0.75, 1 }, flicker = 0.5,
            fires = { 1106, 900, 160, 1724, 1100, 120 } },
        free = { 960, 640, 846, 568, 700, 600, 560, 560, 430, 520, 280, 470, 146, 420 },
        faces = setmetatable({}, { __index = function() return false end }),
    },
    -- The raids. Bosses go by the names the client's encounters have.
    [249] = { -- Onyxia's Lair
        ends = "Onyxia",
        art = "OnyxiasLair", glow = { 1, 0.5, 0.22 }, fx = { "ember", "bell" },
        scene = { file = "Interface\\EncounterJournal\\UI-EJ-BACKGROUND-OnyxiasLair", l = 24, t = 32, r = 372, b = 246,
            light = { 0.62, 1, 0.5 }, flicker = 0.4, fires = { 335, 80, 70, 215, 195, 50 } },
        ways = {
            { 1, 340, 137, 372, 170, 392, 215, 428, 240, 430, 330, 470, 420, 530, 500, 582, 552, 640, 560, 677, 520, 677, 400,
                "Onyxia", 672, 215 },
        },
    },
    [409] = { -- Molten Core
        ends = "Ragnaros",
        art = "MoltenCore", glow = { 1, 0.42, 0.16 }, fx = "ember",
        scene = { art = "MoltenCore", l = 26, t = 42, r = 360, b = 246, light = { 1, 0.5, 0.15 }, flicker = 1,
            fires = { 125, 205, 80, 243, 208, 26, 290, 205, 70, 90, 100, 40 } },
        ways = {
            { 1, 262, 150, 270, 184, 300, 178, 332, 130, 352, 100, 400, 72, 448, 88, 482, 130, 488, 180, 462, 215 },
            -- over the bridges to Magmadar's cavern
            { 1, 462, 215, 505, 212, 548, 198, 592, 212, 606, 262, 636, 284, "Lucifron", 657, 246, "Magmadar", 688, 158 },
            -- down the west side, and round the south
            { 1, 462, 215, 410, 240, 362, 282, "Gehennas", 333, 325 },
            { 1, 362, 282, 372, 330, 336, 385, "Garr", 308, 466, 370, 470, 412, 484, 456, 466, 492, 482, "Baron Geddon", 523, 517,
                "Shazzrah", 551, 564 },
            { 1, 523, 517, 570, 478, 622, 446, 690, 436, "Golemagg the Incinerator", 684, 389 },
            { 1, 690, 436, 728, 446, 742, 484, 772, 520, "Sulfuron Harbinger", 826, 552 },
            { 1, 684, 389, 690, 330, 742, 312, 788, 348, 800, 400, "Majordomo Executus", 838, 439 },
            { 1, 622, 446, 632, 400, 604, 372, "Ragnaros", 558, 360 },
        },
    },
    [469] = { -- Blackwing Lair
        ends = "Nefarian",
        art = "BlackwingLair", glow = { 1, 0.55, 0.2 }, fx = { "ember", "rune" },
        scene = { art = "BlackwingLair", l = 26, t = 42, r = 360, b = 246, light = { 1, 0.66, 0.2 }, flicker = 0.8,
            fires = { 165, 126, 50, 165, 178, 50, 210, 128, 34, 210, 180, 34, 120, 76, 30 } },
        ways = {
            { 1, 526, 556, 490, 500, "Razorgore the Untamed", 417, 402, 345, 305, "Vaelastrasz the Corrupt", 330, 185 },
            { 3, 560, 530, 540, 470, "Broodlord Lashlayer", 501, 411, 492, 352, "Firemaw", 461, 285, 385, 236, 318, 284, 262, 246, 300, 180,
                "Ebonroc", 347, 140 },
            { 4, 170, 390, 250, 345, 308, 312, "Flamegor", 353, 247, 408, 330, 446, 400, "Chromaggus", 394, 479 },
            { 4, 446, 400, 500, 400, 552, 390, 602, 430, "Nefarian", 702, 481 },
        },
    },
    [309] = { -- Zul'Gurub
        ends = "Hakkar",
        art = "ZulGurub", glow = { 0.62, 1, 0.42 }, fx = { "soul", "spore" },
        scene = { art = "ZulGurub", l = 26, t = 42, r = 360, b = 246, light = { 0.5, 1, 0.6 }, flicker = 0.4,
            fires = { 217, 80, 40, 120, 215, 60, 270, 225, 60 } },
        ways = {
            { 0, 293, 324, 345, 318, 400, 330, 428, 342 },
            { 0, 428, 342, 412, 385, 410, 440, "High Priestess Jeklik", 390, 500 },
            { 0, 428, 342, 462, 340, "High Priest Venoxis", 508, 360, 540, 385, 504, 415, 500, 470, "High Priestess Mar'li", 485, 515 },
            { 0, 540, 385, 566, 410, 570, 480, "Bloodlord Mandokir", 602, 532 },
            { 0, 540, 385, 542, 335, 572, 312, "Jin'do the Hexxer", 597, 307 },
            { 0, 572, 312, 586, 250, "Edge of Madness", 615, 245 },
            { 0, 586, 250, 576, 200, 520, 184, 476, 184, "High Priestess Arlokk", 476, 137 },
            { 0, 520, 184, "Gahz'ranka", 537, 216 },
            { 0, 476, 184, 420, 188, 362, 180, "High Priest Thekal", 315, 163 },
            { 0, 420, 188, 424, 236, 446, 264, "Hakkar", 498, 265 },
        },
        faces = { ["High Priestess Jeklik"] = 15219, ["High Priestess Mar'li"] = 15220, ["High Priest Thekal"] = 15216,
            ["High Priestess Arlokk"] = 15218, ["Gahz'ranka"] = 15288, ["Jin'do the Hexxer"] = 11311, ["Hakkar"] = 15295,
            ["Edge of Madness"] = false }, -- one of four, and the client doesn't say which
    },
    [509] = { -- Ruins of Ahn'Qiraj
        ends = "Ossirian the Unscarred",
        art = "RuinsofAhnQiraj", glow = { 1, 0.78, 0.34 }, fx = { "dust", "thorn" },
        scene = { art = "RuinsofAhnQiraj", l = 26, t = 42, r = 360, b = 246, light = { 1, 0.8, 0.4 }, flicker = 0.3,
            fires = { 128, 150, 40, 325, 118, 34 } },
        ways = {
            { 0, 612, 76, 612, 130, 576, 162, 572, 200, "Kurinnaxx", 560, 238, 586, 285, "General Rajaxx", 584, 328 },
            { 0, 584, 328, 540, 285, 500, 240, 440, 216, 380, 222, "Moam", 329, 243 },
            { 0, 584, 328, 640, 368, "Buru the Gorger", 698, 415, 690, 480, 640, 530, "Ayamiss the Hunter", 616, 600 },
            { 0, 640, 530, 566, 548, 512, 500, "Ossirian the Unscarred", 432, 460 },
        },
    },
    [531] = { -- Temple of Ahn'Qiraj
        ends = "C'thun",
        art = "AhnQiraj", glow = { 0.82, 0.46, 1 }, fx = { "rune", "dust" },
        scene = { art = "TempleofAhnQiraj", l = 26, t = 42, r = 360, b = 246, light = { 1, 0.6, 1 }, flicker = 0.5,
            fires = { 110, 118, 26, 305, 145, 40, 225, 115, 50 } },
        ways = {
            { 2, 524, 180, 470, 150, 410, 160, 400, 220, "The Prophet Skeram", 458, 345 },
            { 1, 376, 480, 380, 440, 330, 380, 332, 335, "Silithid Royalty", 284, 330 },
            { 1, 332, 335, 312, 264, 380, 244, "Battleguard Sartura", 443, 222, 466, 150, 510, 98, 560, 96,
                "Fankriss the Unyielding", 620, 150, 668, 118, "Viscidus", 720, 118 },
            { 1, 620, 150, 575, 215, 568, 275, 535, 335, "Princess Huhuran", 433, 332, 470, 395, 535, 450, "Twin Emperors", 606, 465 },
            { 1, 606, 465, 545, 520, 485, 555, 412, 526, 376, 480, "Ouro", 299, 542 },
            { 3, 400, 430, 432, 500, 500, 560, 560, 600, 622, 575, 604, 510, "C'thun", 568, 416 },
        },
        faces = { ["C'thun"] = "CThun" },
    },
    [533] = { -- Naxxramas
        ends = "Kel'Thuzad",
        art = "Naxxramas", glow = { 0.45, 0.85, 1 }, fx = { "soul", "bell" },
        scene = { art = "Naxxramas", l = 26, t = 42, r = 360, b = 246, light = { 0.7, 1, 0.75 }, flicker = 0.5,
            fires = { 328, 222, 40, 113, 172, 26, 60, 70, 60 } },
        ways = {
            -- the Arachnid Quarter
            { 2, 322, 512, 362, 465, 318, 420, 304, 370, "Anub'Rekhan", 305, 312 },
            { 2, 362, 465, 430, 392, 502, 338, 530, 270, 505, 222, "Grand Widow Faerlina", 440, 240 },
            { 2, 502, 338, 552, 335, 592, 372, 594, 460, 648, 470, 680, 445, 678, 350, 675, 280, 640, 215, 622, 188, 656, 150,
                "Maexxna", 685, 102 },
            -- the Plague Quarter
            { 4, 336, 156, 350, 212, 337, 272, "Noth the Plaguebringer", 347, 375, 430, 376, 430, 250, 446, 200, 515, 200, 500, 252,
                "Heigan the Unclean", 497, 304, 565, 305, 572, 240, 575, 192, 660, 189, "Loatheb", 757, 189 },
            -- the Military Quarter
            { 3, 650, 162, 600, 215, 530, 214, 500, 260, 445, 236, "Instructor Razuvious", 427, 304, 430, 355, 510, 372, 566, 292, 640, 288,
                666, 300, "Gothik the Harvester", 674, 392, 625, 420, 620, 478, 520, 480, 450, 480, 385, 430, 350, 460,
                "The Four Horsemen", 302, 512 },
            -- the Construct Quarter
            { 1, 668, 500, 612, 442, 525, 440, 455, 445, 480, 370, 532, 325, "Patchwerk", 539, 278 },
            { 1, 539, 278, 572, 270, "Grobbulus", 616, 340, 606, 392, 574, 404, 508, 336, "Gluth", 459, 294, 422, 252, 378, 208,
                342, 178, "Thaddius", 265, 98 },
            { 1, 612, 442, 606, 392 },
            -- Frostwyrm Lair
            { 6, 740, 486, 680, 475, "Sapphiron", 565, 450, 470, 425, 400, 415, 345, 350, 338, 290, "Kel'Thuzad", 366, 152 },
        },
        faces = { ["Anub'Rekhan"] = 15931, ["The Four Horsemen"] = 10729, ["Kel'Thuzad"] = 15945 },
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

-- A place with no map, for one run: its bosses along the way through the
-- painting, evenly, the last at its end.
function P.Open(place, bosses)
    local w, far = place.free, { 0 }
    for i = 3, #w, 2 do
        far[#far + 1] = far[#far] + math.sqrt((w[i] - w[i - 2]) ^ 2 + (w[i + 1] - w[i - 1]) ^ 2)
    end
    local way, k = { 1, w[1], w[2] }, 1
    for i = 2, #far do
        while k <= #bosses and far[#far] * k / #bosses <= far[i] + 1e-6 do
            local q = (far[#far] * k / #bosses - far[i - 1]) / (far[i] - far[i - 1])
            way[#way + 1] = bosses[k].n or "?"
            way[#way + 1] = w[i * 2 - 3] + (w[i * 2 - 1] - w[i * 2 - 3]) * q
            way[#way + 1] = w[i * 2 - 2] + (w[i * 2] - w[i * 2 - 2]) * q
            k = k + 1
        end
        if i < #far then
            way[#way + 1] = w[i * 2 - 1]
            way[#way + 1] = w[i * 2]
        end
    end
    return setmetatable({ ways = { way } }, { __index = place })
end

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

-- The twelve pictures of a floor, four to a row. A place that's all one map
-- (floor 0) has no floor in their names.
function P.Tile(place, floor, i)
    local own = place.maps and place.maps[floor]
    return "Interface\\WorldMap\\" .. (own or place.art .. "\\" .. place.art .. (floor > 0 and floor .. "_" or "")) .. i
end

function P.Painting(place) return place.scene.file or "Interface\\EncounterJournal\\UI-EJ-LOREBG-" .. place.scene.art end

-- A boss's portrait in the client, or nil.
function P.Face(place, boss)
    local look = place.faces and place.faces[boss]
    if look ~= nil and type(look) ~= "string" then return look end
    return "Interface\\EncounterJournal\\UI-EJ-BOSS-" .. (look or boss)
end
