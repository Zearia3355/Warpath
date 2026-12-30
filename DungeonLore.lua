-- Warpath: DungeonLore (3.9.0)
-- What each dungeon holds and the feats it's known for, for the Dungeons
-- tab's dungeon pages and the recorder (Deeds.lua). Joe, 2026-12-16: each
-- dungeon should have "interesting things related to just" it, from the
-- community's own runs (Strat 45, the tribute run, the Emperor run...).
-- Only what the client lets us see counts: bosses killed (ENCOUNTER_END),
-- when, how long the run took, your deaths, wipes. So a feat is a test on
-- one run (stored when the run ends) or on everything you've done (career,
-- worked out on the page).
-- Boss names are ENCOUNTER_END's; any boss the list doesn't know still
-- shows on the page from what was recorded.
local ADDON, ns = ...

local DL = {}
ns.DungeonLore = DL

-- Known boss name spelling variants sent by WoW Forever ENCOUNTER_END.
local BOSS_ALIAS = {
    ["ras frostwhisperer"] = "ras frostwhisper",
    -- from Joe's own kills (Nov 2026): the lists' names, as the client says them
    ["geilhast"] = "gelihast",                 -- Blackfathom Deeps
    ["the butcher"] = "the baron",             -- Ruins of Lordaeron
    ["ravasaur hunters"] = "izha'rel and tor'rel", -- Shaper's Terrace
    ["arcanic enigma"] = "mana elemental",    -- City of Dalaran, as the Dungeon Journal has it
    ["torment of the sayaad"] = "ravus and darlissa", -- The Barrow Deeps, from the Dungeon Journal's own table, not seen yet
}

-- Normalize and match boss names when ENCOUNTER_END sends a shortened title
-- (e.g. Forever sends "Kirtonos" for "Kirtonos the Herald") or variant spelling.
local function NormBoss(s)
    if type(s) ~= "string" then return "" end
    local n = s:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    return BOSS_ALIAS[n] or n
end

local function SameBoss(a, b)
    local na, nb = NormBoss(a), NormBoss(b)
    if na == "" or nb == "" then return false end
    if na == nb then return true end
    local short, long = na, nb
    if #na > #nb then short, long = nb, na end
    if #short < 4 then return false end
    local sep = long:sub(#short + 1, #short + 1)
    return long:sub(1, #short) == short and (sep == " " or sep == "," or sep == ":")
end
DL.SameBoss = SameBoss

-- run: { t, len, bosses = { { name, t, dur } }, deaths, wipes }
local function Has(run, name)
    for _, b in ipairs(run.bosses or {}) do
        local bn = type(b) == "table" and b.name or b
        if SameBoss(bn, name) then return type(b) == "table" and b or { name = bn } end
    end
end
local function All(run, list)
    for _, n in ipairs(list) do if not Has(run, n) then return false end end
    return true
end
local function None(run, list)
    for _, n in ipairs(list) do if Has(run, n) then return false end end
    return true
end
local function Within(run, name, secs)
    local b = Has(run, name)
    return b and b.t and run.t and b.t - run.t <= secs
end
-- career: rec.dg[id].bosses over every character in view
local function Ever(rec, id, list)
    local d = rec.dg[id]
    if not d then return false end
    for _, n in ipairs(list) do
        local found = (d.bosses[n] and d.bosses[n] > 0)
        if not found then
            for b, cnt in pairs(d.bosses or {}) do
                if cnt > 0 and SameBoss(b, n) then found = true break end
            end
        end
        if not found then return false end
    end
    return true
end
local function Kill(name) return function(run) return Has(run, name) ~= nil end end

DL.BY = {
    [389] = { name = "Ragefire Chasm", place = "Orgrimmar",
        bosses = { "Oggleflint", "Taragaman the Hungerer", "Jergosh the Invoker", "Bazzalan" },
        feats = { { key = "taragaman", name = "Hunger sated", how = "Kill Taragaman the Hungerer.", test = Kill("Taragaman the Hungerer") } } },
    [43] = { name = "Wailing Caverns", place = "the Barrens",
        bosses = { "Lady Anacondra", "Lord Cobrahn", "Kresh", "Lord Pythas", "Skum", "Lord Serpentis", "Verdan the Everliving", "Mutanus the Devourer" },
        feats = { { key = "naralex", name = "The Dreamer wakes", about = "Mutanus falls and Naralex wakes from his nightmare.",
            how = "Kill Mutanus the Devourer.", test = Kill("Mutanus the Devourer") },
            { key = "fanglords", name = "Fanglords undone", about = "All four Druids of the Fang in one run.",
              how = "Kill Anacondra, Cobrahn, Pythas and Serpentis in one run.",
              test = function(r) return All(r, { "Lady Anacondra", "Lord Cobrahn", "Lord Pythas", "Lord Serpentis" }) end } } },
    [36] = { name = "The Deadmines", place = "Westfall",
        bosses = { "Rhahk'Zor", "Sneed's Shredder", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef", "Cookie" },
        feats = { { key = "vancleef", name = "Brotherhood broken", how = "Kill Edwin VanCleef.", test = Kill("Edwin VanCleef") },
            { key = "cookie", name = "Kitchen closed", about = "The Defias cook, the one everyone forgets.", how = "Kill Cookie.", test = Kill("Cookie") } } },
    [33] = { name = "Shadowfang Keep", place = "Silverpine Forest",
        bosses = { "Rethilgore", "Razorclaw the Butcher", "Baron Silverlaine", "Commander Springvale", "Odo the Blindwatcher",
            "Fenrus the Devourer", "Wolf Master Nandos", "Archmage Arugal" },
        feats = { { key = "arugal", name = "The worgen's master", how = "Kill Archmage Arugal.", test = Kill("Archmage Arugal") } } },
    [48] = { name = "Blackfathom Deeps", place = "Ashenvale",
        bosses = { "Ghamoo-ra", "Lady Sarevess", "Gelihast", "Lorgus Jett", "Baron Aquanis", "Twilight Lord Kelris", "Old Serra'kis", "Aku'mai" },
        feats = { { key = "akumai", name = "From the depths", how = "Kill Aku'mai.", test = Kill("Aku'mai") } } },
    [34] = { name = "The Stockade", place = "Stormwind",
        bosses = { "Targorr the Dread", "Kam Deepfury", "Hamhock", "Bazil Thredd", "Dextren Ward" },
        feats = { { key = "riot", name = "Riot put down", how = "Kill Bazil Thredd.", test = Kill("Bazil Thredd") } } },
    [90] = { name = "Gnomeregan", place = "Dun Morogh",
        bosses = { "Grubbis", "Viscous Fallout", "Electrocutioner 6000", "Crowd Pummeler 9-60", "Mekgineer Thermaplugg" },
        feats = { { key = "thermaplugg", name = "Gnomeregan reclaimed", how = "Kill Mekgineer Thermaplugg.", test = Kill("Mekgineer Thermaplugg") } } },
    [47] = { name = "Razorfen Kraul", place = "the Barrens",
        bosses = { "Roogug", "Aggem Thorncurse", "Death Speaker Jargba", "Overlord Ramtusk", "Agathelos the Raging", "Charlga Razorflank" },
        feats = { { key = "charlga", name = "The crone's end", how = "Kill Charlga Razorflank.", test = Kill("Charlga Razorflank") } } },
    [189] = { name = "Scarlet Monastery", place = "Tirisfal Glades",
        bosses = { "Interrogator Vishas", "Bloodmage Thalnos", "Houndmaster Loksey", "Arcanist Doan", "Herod",
            "High Inquisitor Fairbanks", "Scarlet Commander Mograine", "High Inquisitor Whitemane" },
        feats = { { key = "whitemane", name = "Her last prayer", about = "Whitemane raises Mograine; you put them both down.",
            how = "Kill Mograine and Whitemane in one run.",
            test = function(r) return All(r, { "Scarlet Commander Mograine", "High Inquisitor Whitemane" }) end },
            { key = "herod", name = "The Scarlet Champion", how = "Kill Herod in the Armory.", test = Kill("Herod") },
            { key = "wings", name = "Every wing", about = "The Graveyard, Library, Armory and Cathedral.",
              how = "Kill Thalnos, Doan, Herod and Whitemane, over any runs.",
              career = function(rec) return Ever(rec, 189, { "Bloodmage Thalnos", "Arcanist Doan", "Herod", "High Inquisitor Whitemane" }) end } } },
    [129] = { name = "Razorfen Downs", place = "the Barrens",
        bosses = { "Tuten'kash", "Mordresh Fire Eye", "Glutton", "Amnennar the Coldbringer" },
        feats = { { key = "amnennar", name = "The Coldbringer", how = "Kill Amnennar the Coldbringer.", test = Kill("Amnennar the Coldbringer") } } },
    [70] = { name = "Uldaman", place = "the Badlands",
        bosses = { "Revelosh", "The Lost Dwarves", "Ironaya", "Obsidian Sentinel", "Ancient Stone Keeper", "Galgann Firehammer", "Grimlok", "Archaedas" },
        feats = { { key = "archaedas", name = "The Titans' keeper", how = "Kill Archaedas.", test = Kill("Archaedas") } } },
    [209] = { name = "Zul'Farrak", place = "Tanaris",
        bosses = { "Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah", "Nekrum Gutchewer", "Shadowpriest Sezz'ziz",
            "Sergeant Bly", "Hydromancer Velratha", "Gahz'rilla", "Ruuzlu", "Chief Ukorz Sandscalp" },
        feats = { { key = "stairs", name = "The pyramid stairs", about = "The troll waves on the stairs, then Bly's crew turns on you.",
            how = "Kill Sergeant Bly.", test = Kill("Sergeant Bly") },
            { key = "gong", name = "Ring the gong", about = "Gahz'rilla only comes when the gong is struck with the Mallet of Zul'Farrak.",
              how = "Kill Gahz'rilla.", test = Kill("Gahz'rilla") } } },
    [349] = { name = "Maraudon", place = "Desolace",
        bosses = { "Noxxion", "Razorlash", "Lord Vyletongue", "Celebras the Cursed", "Landslide", "Tinkerer Gizlock", "Rotgrip", "Princess Theradras" },
        feats = { { key = "theradras", name = "Earth Mother's daughter", how = "Kill Princess Theradras.", test = Kill("Princess Theradras") },
            { key = "celebras", name = "Celebras redeemed", how = "Kill Celebras the Cursed.", test = Kill("Celebras the Cursed") } } },
    [109] = { name = "Sunken Temple", place = "the Swamp of Sorrows",
        bosses = { "Atal'alarion", "Dreamscythe", "Weaver", "Jammal'an the Prophet", "Ogom the Wretched", "Morphaz", "Hazzas",
            "Shade of Eranikus", "Avatar of Hakkar" },
        feats = { { key = "hakkar", name = "The avatar slain", how = "Kill the Avatar of Hakkar.", test = Kill("Avatar of Hakkar") },
            { key = "statues", name = "The statue puzzle", about = "Atal'alarion rises only when the six statues are lit in order.",
              how = "Kill Atal'alarion.", test = Kill("Atal'alarion") } } },
    [230] = { name = "Blackrock Depths", place = "Blackrock Mountain", group = "mountain",
        bosses = { "High Interrogator Gerstahn", "Lord Roccor", "Houndmaster Grebmar", "Ring of Law", "Pyromancer Loregrain",
            "Lord Incendius", "Warder Stilgiss", "Fineous Darkvire", "Bael'Gar", "General Angerforge", "Golem Lord Argelmach",
            "Hurley Blackbreath", "Phalanx", "Ribbly Screwspigot", "Plugger Spazzring", "Ambassador Flamelash", "The Seven",
            "Magmus", "Emperor Dagran Thaurissan" },
        feats = { { key = "emperor", name = "The Emperor's fall", about = "The Emperor run: the long road to Thaurissan's throne.",
            how = "Kill Emperor Dagran Thaurissan.", test = Kill("Emperor Dagran Thaurissan") },
            { key = "emperor60", name = "Within the hour", how = "Kill the Emperor within an hour of entering.",
              test = function(r) return Within(r, "Emperor Dagran Thaurissan", 3600) end },
            { key = "ring", name = "Justice in the Ring", how = "Win the Ring of Law.", test = Kill("Ring of Law") },
            { key = "seven", name = "The Seven at rest", how = "Defeat the Seven.", test = Kill("The Seven") },
            { key = "bar", name = "Last call", about = "Closing time at the Grim Guzzler.",
              how = "Kill Hurley, Ribbly and Plugger in one run.",
              test = function(r) return All(r, { "Hurley Blackbreath", "Ribbly Screwspigot", "Plugger Spazzring" }) end } } },
    [229] = { name = "Blackrock Spire", place = "Blackrock Mountain", group = "mountain",
        bosses = { "Highlord Omokk", "Shadow Hunter Vosh'gajin", "War Master Voone", "Mother Smolderweb", "Urok Doomhowl",
            "Quartermaster Zigris", "Halycon", "Gizrul the Slavener", "Overlord Wyrmthalak", "Pyroguard Emberseer",
            "Solakar Flamewreath", "Goraluk Anvilcrack", "Warchief Rend Blackhand", "The Beast", "General Drakkisath" },
        feats = { { key = "wyrmthalak", name = "Lower Spire", how = "Kill Overlord Wyrmthalak.", test = Kill("Overlord Wyrmthalak") },
            { key = "rend", name = "Rend's fall", about = "Gyth brings Rend down to the stadium floor.", how = "Kill Warchief Rend Blackhand.",
              test = Kill("Warchief Rend Blackhand") },
            { key = "drakkisath", name = "The General's hall", how = "Kill General Drakkisath.", test = Kill("General Drakkisath") } } },
    [429] = { name = "Dire Maul", place = "Feralas",
        bosses = { "Zevrim Thornhoof", "Hydrospawn", "Lethtendris", "Alzzin the Wildshaper", "Tendris Warpwood", "Illyanna Ravenoak",
            "Magister Kalendris", "Immol'thar", "Prince Tortheldrin", "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus",
            "Guard Slip'kik", "Captain Kromcrush", "King Gordok" },
        feats = { { key = "tribute", name = "The tribute run", about = "Gordok's guards spared, the king slain: the ogres crown you and pay tribute.",
            how = "Kill King Gordok without killing Mol'dar, Kreeg, Fengus, Slip'kik or Kromcrush.",
            test = function(r) return Has(r, "King Gordok") ~= nil and None(r, { "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus",
                "Guard Slip'kik", "Captain Kromcrush" }) end },
            { key = "immolthar", name = "Immol'thar unbound", about = "The five pylons down, the demon free.", how = "Kill Immol'thar.",
              test = Kill("Immol'thar") },
            { key = "wings", name = "East, West and North", how = "Kill Alzzin, Prince Tortheldrin and King Gordok, over any runs.",
              career = function(rec) return Ever(rec, 429, { "Alzzin the Wildshaper", "Prince Tortheldrin", "King Gordok" }) end } } },
    [289] = { name = "Scholomance", place = "Caer Darrow",
        bosses = { "Kirtonos the Herald", "Jandice Barov", "Rattlegore", "Marduk Blackpool", "Vectus", "Ras Frostwhisper",
            "Instructor Malicia", "Doctor Theolen Krastinov", "Lorekeeper Polkelt", "The Ravenian", "Lord Alexei Barov",
            "Lady Illucia Barov", "Darkmaster Gandling" },
        feats = { { key = "barov", name = "End of the Barov line", about = "Jandice, Alexei and Illucia: the family that sold Caer Darrow.",
            how = "Kill all three Barovs in one run.",
            test = function(r) return All(r, { "Jandice Barov", "Lord Alexei Barov", "Lady Illucia Barov" }) end },
            { key = "kirtonos", name = "The Herald answers", about = "Only the Blood of Innocents at the brazier calls him down.",
              how = "Kill Kirtonos the Herald.", test = Kill("Kirtonos the Herald") },
            { key = "faculty", name = "Faculty dismissed", about = "The teachers of the Viewing Room's wing.",
              how = "Kill Malicia, Krastinov, Polkelt and the Ravenian in one run.",
              test = function(r) return All(r, { "Instructor Malicia", "Doctor Theolen Krastinov", "Lorekeeper Polkelt", "The Ravenian" }) end } } },
    [329] = { name = "Stratholme", place = "the Eastern Plaguelands",
        bosses = { "The Unforgiven", "Timmy the Cruel", "Cannon Master Willey", "Archivist Galford", "Balnazzar",
            "Magistrate Barthilas", "Nerub'enkan", "Baroness Anastari", "Maleki the Pallid", "Ramstein the Gorger",
            "Baron Rivendare", "Postmaster Malown" },
        feats = { { key = "ysida", name = "Ysida saved", about = "Strat 45: the Baron dead inside 45 minutes, before Ysida is executed.",
            how = "Kill Baron Rivendare within 45 minutes of entering.",
            test = function(r) return Within(r, "Baron Rivendare", 2700) end },
            { key = "balnazzar", name = "The Crusade unmasked", about = "Grand Crusader Dathrohan was Balnazzar all along.",
              how = "Kill Balnazzar.", test = Kill("Balnazzar") },
            { key = "city", name = "Both halves of the city", how = "Kill Balnazzar and Baron Rivendare in one run.",
              test = function(r) return All(r, { "Balnazzar", "Baron Rivendare" }) end },
            { key = "postmaster", name = "Special delivery", about = "Three postboxes opened, the Postmaster comes to see why.",
              how = "Kill Postmaster Malown.", test = Kill("Postmaster Malown") } } },
    -- Forever's own (not in Classic): the city under the Violet Citadel,
    -- entered through the sewers by Lordamere Lake, levels 29 to 33. Boss
    -- names as ENCOUNTER_END gives them (Joe's run, 2026-12-17): the Forever
    -- Dungeon Journal's "Arcanic Enigma" ends as "Mana Elemental".
    [2959] = { name = "City of Dalaran", place = "the Alterac Mountains", forever = true,
        bosses = { "Atrexis the Grave Knight", "Arcane Anomaly", "Mana Elemental", "Unstable Sentinel", "Mana Devourer",
            "Fel Ancient", "Shade of the Archmage" },
        feats = { { key = "shade", name = "The Archmage at rest", about = "The last of the city's masters, still keeping its halls.",
            how = "Kill the Shade of the Archmage.", test = Kill("Shade of the Archmage") },
            { key = "graveknight", name = "The Grave Knight falls", how = "Kill Atrexis the Grave Knight.", test = Kill("Atrexis the Grave Knight") },
            { key = "loosemagic", name = "Loose magic", about = "The Anomaly, the Elemental and the Devourer: the city's magic run wild.",
              how = "Kill Arcane Anomaly, Mana Elemental and Mana Devourer in one run.",
              test = function(r) return All(r, { "Arcane Anomaly", "Mana Elemental", "Mana Devourer" }) end } } },
}


-- Forever's other dungeons, known by name until their instanceIDs are seen
-- (the Forever Dungeon Journal's lists, 2026-12-17; its order is by level).
-- Gather and the recorder adopt one under its ID the first time it's run.
-- (rares: as the Warcraft Tavern and Method guides mark them, 2026-12-22)
local function F(place, levels, bosses, rares)
    return { place = place, levels = levels, bosses = bosses, extra = rares, forever = true, feats = {} }
end
DL.BYNAME = {
    ["Hall of Thanes"] = F("Ironforge", "13-20", { "Faldrim Anvilmar", "Magmatus", "Plunder", "Durgen Dirgehammer" }),
    ["Ruins of Lordaeron"] = F("Tirisfal Glades", "15-22", { "The Baron", "Witherfang", "The Abandoned", "Bjork", "Viktor the Vile",
        "Rath'mael" }, { "Lordaeron Captain" }),
    ["Excavation Site: Wetlands"] = F("the Wetlands", "26-33", { "Saltspine", "Shadetooth", "Relic Guardian" }),
    ["Krol'dok Stronghold"] = F("the Riverglades", "40-47", { "Kroog", "Slavecrusher Grox", "Bossman Toof", "Twilight Commander Zarmok",
        "War Handler Ashka", "Nar'gurk", "Overlord Mugg" }),
    ["Alcaz Prison"] = F("Dustwallow Marsh", "48-55", { "Overseer Wrex", "Tidemistress Ca'zass", "The Questioner", "Katerina the Cleaner",
        "Blazeroar" }),
    ["Blackmaw Hold"] = F("Azshara", "55-60", { "Impaan the Imprisoner", "Withermaw", "Bonesnout the Unbroken", "Elder Shaman Bloodmane", "Blackmaw Behemoth",
        "Unbound Spirit", "Varrox Bleakhoof" }, { "Moontouched Wanderer", "Gortek the Apprentice", "Tunnelweb Matriarch" }),
    ["Shaper's Terrace"] = F("Un'Goro Crater", "58-60", { "Titanosaur", "Venomridge", "Thunderhoof", "Direhorn Matriarch", "Cinder",
        "Izha'Rel and Tor'Rel", "Bolt", "Snowtalon", "Vitrix", "Nanaya" }),
    ["The Drowned City"] = F("Stranglethorn Vale", "35-42", { "Zul'Alai", "Primeval Elemental", "Var'Taka", "Captain Dreadrise",
        "Min'loth the Serpent" }),
}
for name, e in pairs(DL.BYNAME) do e.name = name end

-- Levels as the game's own group finder gives them (2026-12-22: Warcraft
-- Tavern's list of it, and the Forever Dungeon Journal's). A dungeon of wings
-- goes from its first wing's lowest to its last one's highest.
for id, l in pairs({ [389] = "13-18", [43] = "15-24", [36] = "17-26", [33] = "20-30", [48] = "24-32", [34] = "24-32", [2959] = "28-35",
    [47] = "29-38", [90] = "29-38", [189] = "30-46", [129] = "37-46", [70] = "41-51", [209] = "44-54", [349] = "46-55", [109] = "50-60",
    [230] = "52-60", [429] = "54-60", [229] = "55-60", [289] = "58-60", [329] = "58-60" }) do DL.BY[id].levels = l end
-- The lowest and the highest of them, or nil.
function DL.Levels(info)
    local a, b = (info and info.levels or ""):match("^(%d+)%-?(%d*)$")
    return tonumber(a), tonumber(b) or tonumber(a)
end

-- A dungeon's lore by ID, or by its name for one of Forever's own not yet
-- seen under an ID (then kept under that ID).
-- (the client says "The Shaper's Terrace", the list "Shaper's Terrace")
function DL.Adopt(id, name)
    if id and DL.BY[id] then return DL.BY[id] end
    local e = type(name) == "string" and (DL.BYNAME[name] or DL.BYNAME[name:gsub("^The ", "")])
    if e and id then DL.BY[id] = e end
    return e
end

-- Names by instance ID, for the ones the contents list doesn't hold: a shared
-- record (DgShare.lua) carries only the ID. IDs from Joe's own runs and the
-- raid mods, the Hall of Thanes' from the client's own map list; Krol'dok and
-- the Drowned City aren't known yet.
local NAMES = {
    [2974] = "Blackmaw Hold", [2994] = "Alcaz Prison", [2998] = "Excavation Site: Wetlands",
    [2999] = "Ruins of Lordaeron", [3065] = "Hall of Thanes", [3001] = "The Shaper's Terrace",
    [2981] = "Hyjal Summit", [3052] = "The Barrow Deeps", [249] = "Onyxia's Lair", [409] = "Molten Core",
    [469] = "Blackwing Lair", [309] = "Zul'Gurub", [509] = "Ruins of Ahn'Qiraj", [531] = "Ahn'Qiraj Temple",
    [533] = "Naxxramas",
}
DL.RAIDS = { [2981] = true, [3052] = true, [249] = true, [409] = true, [469] = true, [309] = true, [509] = true,
    [531] = true, [533] = true }

-- The journal's raids, in the order they opened, each with its bosses in the
-- order they're met. Kept apart from DL.BY on purpose: that table also decides
-- when a run ends (DL.IsEnd). Names as the client's encounters have them where
-- Joe has met them; the Barrow Deeps' last four are from the raid's guides.
DL.RAID = {
    { id = 2981, name = "Hyjal Summit", place = "Mount Hyjal", art = "hyjal", bosses = { "Bandalar, Summit Guardian", "Old Gloomlurker",
        "Time-Lost Battalion", "Sylvestris and Stormwraith", "Priestess of the Eclipse", "The Restoration of Ala'ro", "Tracker Stillwind",
        "Ancient of Decay", "Gharalis the Abyssal", "Kathris the Haunted", "Council of Thorns", "Nythus the Dreambound", "The Wild King" } },
    { id = 3052, name = "The Barrow Deeps", place = "Winterspring", art = "barrow", bosses = { "Chillhowl", "Amethrax", "Elder Tangleclaw",
        "Khalith the Dreadspinner", "Well of Sorrow", "Ravus and Darlissa", "Del'lynar Songwood", "Sonya Darkhallow", "Umbrinoth" } },
    { id = 249, name = "Onyxia's Lair", place = "Dustwallow Marsh", art = "onyxia", bosses = { "Onyxia" } },
    { id = 409, name = "Molten Core", place = "Blackrock Mountain", art = "core", bosses = { "Lucifron", "Magmadar", "Gehennas", "Garr",
        "Baron Geddon", "Shazzrah", "Sulfuron Harbinger", "Golemagg the Incinerator", "Majordomo Executus", "Ragnaros" } },
    { id = 469, name = "Blackwing Lair", place = "Blackrock Mountain", art = "blackwing", bosses = { "Razorgore the Untamed",
        "Vaelastrasz the Corrupt", "Broodlord Lashlayer", "Firemaw", "Ebonroc", "Flamegor", "Chromaggus", "Nefarian" } },
    { id = 309, name = "Zul'Gurub", place = "Stranglethorn Vale", art = "zulgurub", bosses = { "High Priestess Jeklik", "High Priest Venoxis",
        "High Priestess Mar'li", "Bloodlord Mandokir", "Edge of Madness", "High Priest Thekal", "High Priestess Arlokk", "Gahz'ranka",
        "Jin'do the Hexxer", "Hakkar" } },
    { id = 509, name = "Ruins of Ahn'Qiraj", place = "Silithus", art = "ruins", bosses = { "Kurinnaxx", "General Rajaxx", "Moam",
        "Buru the Gorger", "Ayamiss the Hunter", "Ossirian the Unscarred" } },
    { id = 531, name = "Temple of Ahn'Qiraj", place = "Silithus", art = "temple", bosses = { "The Prophet Skeram", "Silithid Royalty",
        "Battleguard Sartura", "Fankriss the Unyielding", "Viscidus", "Princess Huhuran", "Twin Emperors", "Ouro", "C'thun" } },
    { id = 533, name = "Naxxramas", place = "Eastern Plaguelands", art = "naxxramas", bosses = { "Anub'Rekhan", "Grand Widow Faerlina", "Maexxna",
        "Noth the Plaguebringer", "Heigan the Unclean", "Loatheb", "Instructor Razuvious", "Gothik the Harvester", "The Four Horsemen",
        "Patchwerk", "Grobbulus", "Gluth", "Thaddius", "Sapphiron", "Kel'Thuzad" } },
}
function DL.Raid(id) for _, r in ipairs(DL.RAID) do if r.id == id then return r end end end
-- A raid boss by the name the raid's list has it under (a record may have
-- shortened it, or lost its comma when it was shared).
function DL.RaidBoss(id, name)
    local r = DL.Raid(id)
    for _, b in ipairs(r and r.bosses or {}) do if b == name or b:gsub("[,;:|]", "") == name then return b end end
    for _, b in ipairs(r and r.bosses or {}) do if SameBoss(b, name) then return b end end
    return name
end
function DL.NameOf(id)
    if DL.BY[id] then return DL.BY[id].name end
    if NAMES[id] then return NAMES[id] end
    local ok, name = pcall(function() return GetRealZoneText(id) end)
    return ok and type(name) == "string" and name ~= "" and name or nil
end

-- Bosses the Forever journal lists that are often rares or side fights: shown
-- on the Bosses tab, never needed for a Clean sweep.
local EXTRA = {
    [33] = { "Deathsworn Captain" }, [34] = { "Bruegal Ironknuckle" }, [36] = { "Miner Johnson", "Sneed" },
    [43] = { "Deviate Faerie Dragon" }, [47] = { "Blind Hunter", "Earthcaller Halmgar" }, [90] = { "Dark Iron Ambassador" },
    [129] = { "Ragglesnout", "Plaguemaw the Rotting" }, [189] = { "Azshir the Sleepless", "Fallen Champion", "Ironspine" },
    [209] = { "Zerillis", "Sandarr Dunereaver", "Dustwraith" },
    [109] = { "Gasher", "Loro", "Zolo", "Hukku", "Mijan", "Zul'Lor" }, [349] = { "Meshlok the Harvester" },
    [230] = { "Gorosh the Dervish", "Grizzle", "Eviscerator", "Ok'thor the Breaker", "Anub'shiah", "Hedrum the Creeper",
        "Panzor the Invincible", "Princess Moira Bronzebeard", "Theldren" },
    [229] = { "Spirestone Butcher", "Spirestone Battle Lord", "Spirestone Lord Magus", "Crystal Fang", "Bannok Grimaxe",
        "Ghok Bashguud", "Jed Runewatcher", "Gyth", "Lord Valthalak" },
    [429] = { "Pusillin", "Tsu'zee", "Lord Hel'nurath", "Cho'Rush the Observer" },
    [329] = { "Skul", "Hearthsinger Forresten", "Crimson Hammersmith", "Malor the Zealous", "Ezra Grimm", "Stonespine" },
    [289] = { "Death Knight Darkreaver", "Kormok" },
}
for id, list in pairs(EXTRA) do if DL.BY[id] then DL.BY[id].extra = list end end

-- Dungeons run a wing at a time: a Clean sweep is every boss of one wing.
local WINGS = {
    [189] = { { "Interrogator Vishas", "Bloodmage Thalnos" }, { "Houndmaster Loksey", "Arcanist Doan" }, { "Herod" },
        { "High Inquisitor Fairbanks", "Scarlet Commander Mograine", "High Inquisitor Whitemane" } },
    [429] = { { "Zevrim Thornhoof", "Hydrospawn", "Lethtendris", "Alzzin the Wildshaper" },
        { "Tendris Warpwood", "Illyanna Ravenoak", "Magister Kalendris", "Immol'thar", "Prince Tortheldrin" },
        { "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus", "Guard Slip'kik", "Captain Kromcrush", "King Gordok" } },
    [229] = { { "Highlord Omokk", "Shadow Hunter Vosh'gajin", "War Master Voone", "Mother Smolderweb", "Urok Doomhowl",
            "Quartermaster Zigris", "Halycon", "Gizrul the Slavener", "Overlord Wyrmthalak" },
        { "Pyroguard Emberseer", "Solakar Flamewreath", "Goraluk Anvilcrack", "Warchief Rend Blackhand", "The Beast", "General Drakkisath" } },
    [329] = { { "The Unforgiven", "Timmy the Cruel", "Cannon Master Willey", "Archivist Galford", "Balnazzar" },
        { "Magistrate Barthilas", "Nerub'enkan", "Baroness Anastari", "Maleki the Pallid", "Ramstein the Gorger", "Baron Rivendare" } },
}
for id, w in pairs(WINGS) do if DL.BY[id] then DL.BY[id].wings = w end end

local WING_NAMES = {
    [189] = { "Graveyard", "Library", "Armory", "Cathedral" },
    [429] = { "East", "West", "North" },
    [229] = { "Lower", "Upper" },
    [329] = { "Live", "Undead" },
}
for id, wn in pairs(WING_NAMES) do if DL.BY[id] then DL.BY[id].wingNames = wn end end

-- One instance the journal shows as two places (Joe, 2026-12-22: "break apart
-- LBRS and UBRS"). The game has one ID for both, and the record, the sharing
-- and the HUD keep to it; only the journal reads it in halves (Deeds.Split),
-- each under an ID of its own that never leaves the client.
DL.HALVES = { [229] = { 229.1, 229.2 } }
do
    local whole = DL.BY[229]
    local function Half(i, name, brief, wing, levels, feats, extra)
        local e = { name = name, brief = brief, card = whole.name, half = wing, place = whole.place, group = whole.group, levels = levels,
            bosses = whole.wings[i], extra = extra, feats = {} }
        for _, f in ipairs(whole.feats) do if feats[f.key] then e.feats[#e.feats + 1] = f end end
        DL.BY[DL.HALVES[229][i]] = e
    end
    Half(1, "Lower Blackrock Spire", "Lower Spire", "Lower", "55-60", { wyrmthalak = true },
        { "Spirestone Butcher", "Spirestone Battle Lord", "Spirestone Lord Magus", "Crystal Fang", "Bannok Grimaxe", "Ghok Bashguud" })
    Half(2, "Upper Blackrock Spire", "Upper Spire", "Upper", "59-60", { rend = true, drakkisath = true },
        { "Jed Runewatcher", "Gyth", "Lord Valthalak" })
end
-- Which half a boss is in (nil: neither), and which one a run was in: where
-- most of its bosses fell; the Lower Spire when none did.
function DL.HalfOf(id, boss)
    for i, half in ipairs(DL.HALVES[id] or {}) do
        for _, list in ipairs({ DL.BY[half].bosses, DL.BY[half].extra }) do
            for _, b in ipairs(list) do if SameBoss(b, boss) then return i end end
        end
    end
end
function DL.RunHalf(id, bosses)
    local n = { 0, 0 }
    for _, b in ipairs(bosses or {}) do
        local i = DL.HalfOf(id, b)
        if i then n[i] = n[i] + 1 end
    end
    return n[2] > n[1] and 2 or 1
end

-- Resolve a raw ENCOUNTER_START/END boss name to the dungeon's canonical boss
-- name (e.g. "Kirtonos" -> "Kirtonos the Herald"). Returns raw unchanged if no match.
function DL.CanonicalBoss(id, dgName, raw)
    if type(raw) ~= "string" or raw == "" then return raw end
    local info = DL.Adopt(id, dgName)
    if not info then return raw end
    for _, list in ipairs({ info.bosses, info.extra }) do
        if list then
            for _, b in ipairs(list) do if b == raw then return b end end
            for _, b in ipairs(list) do if SameBoss(b, raw) then return b end end
        end
    end
    return raw
end

-- A corpse's name as one of the dungeon's bosses, or nil: its own name, a
-- fight of several under one name, or one that has died this run (down) in a
-- dungeon without a list. Stricter than SameBoss: a "Cinder Elemental" isn't Cinder.
local PARTS = {
    ["gyth"] = "Warchief Rend Blackhand",
    ["baelog"] = "The Lost Dwarves", ["olaf"] = "The Lost Dwarves", ['eric "the swift"'] = "The Lost Dwarves",
    ["gorosh the dervish"] = "Ring of Law", ["grizzle"] = "Ring of Law", ["eviscerator"] = "Ring of Law",
    ["ok'thor the breaker"] = "Ring of Law", ["anub'shiah"] = "Ring of Law", ["hedrum the creeper"] = "Ring of Law",
}
function DL.CorpseBoss(id, dgName, name, down)
    if type(name) ~= "string" or name == "" then return nil end
    local n, info = NormBoss(name), DL.Adopt(id, dgName)
    local function Is(boss)
        local b = NormBoss(boss)
        if b == n or PARTS[n] == boss then return true end
        local short, long = n, b
        if #n > #b then short, long = b, n end
        local rest = long:sub(1, #short) == short and long:sub(#short + 1) or ""
        if #short >= 4 and (rest:find("^ the ") or rest:find("^,")) then return true end
        local one, two = b:match("^(.+) and (.+)$")
        return one ~= nil and (n == one or n == two)
    end
    for _, list in ipairs({ info and info.bosses or {}, info and info.extra or {}, down or {} }) do
        for _, b in ipairs(list) do
            b = type(b) == "table" and b.name or b
            if Is(b) then return b end
        end
    end
end

-- For multi-wing dungeons, identify which wing the party is actively clearing
-- once at least one boss from a single wing has died.
function DL.ActiveWing(id, dgName, bosses)
    local info = DL.Adopt(id, dgName)
    if not (info and info.wings and bosses and #bosses > 0) then return nil end
    local hit = {}
    for _, b in ipairs(bosses) do
        local bn = type(b) == "table" and b.name or b
        for wi, w in ipairs(info.wings) do
            for _, wb in ipairs(w) do
                if SameBoss(bn, wb) then hit[wi] = true break end
            end
        end
    end
    local idx, count = nil, 0
    for wi in pairs(hit) do idx, count = wi, count + 1 end
    if count == 1 and idx then
        return info.wings[idx], info.wingNames and info.wingNames[idx] or ("Wing " .. idx), idx
    end
    return nil
end

-- Where a run ends (3.10 run clock, Deeds.lua): the boss whose death makes
-- it a clear. A dungeon run a wing at a time ends at any wing's last boss.
-- ON: an end that often leads on to the rest (Stratholme's live side, then
-- the Baron's), so leaving after it keeps the run open a while.
local ENDS = {
    [389] = { "Taragaman the Hungerer" }, [43] = { "Mutanus the Devourer" }, [36] = { "Edwin VanCleef" },
    [33] = { "Archmage Arugal" }, [48] = { "Aku'mai" }, [34] = { "Bazil Thredd" },
    [90] = { "Mekgineer Thermaplugg" }, [47] = { "Charlga Razorflank" }, [129] = { "Amnennar the Coldbringer" },
    [70] = { "Archaedas" }, [209] = { "Chief Ukorz Sandscalp" }, [349] = { "Princess Theradras" },
    [109] = { "Shade of Eranikus" }, [230] = { "Emperor Dagran Thaurissan" }, [289] = { "Darkmaster Gandling" },
    [2959] = { "Shade of the Archmage" },
}
local ON = { [329] = { ["Balnazzar"] = true } }
for id, list in pairs(ENDS) do if DL.BY[id] then DL.BY[id].ends = list end end
for id, w in pairs(WINGS) do
    if DL.BY[id] then
        local list = {}
        for _, wing in ipairs(w) do list[#list + 1] = wing[#wing] end
        DL.BY[id].ends = list
    end
end
for id, set in pairs(ON) do if DL.BY[id] then DL.BY[id].on = set end end

-- Is this boss the end of a run here? (and does the run go on after it?)
-- A dungeon with no ends of its own (one of Forever's, known by name): its
-- list's last boss. One with no lore at all: any boss, as before 3.10.
function DL.IsEnd(id, name, boss)
    local info = DL.Adopt(id, name)
    if not info then return true, false end
    local ends = info.ends or (info.bosses and #info.bosses > 0 and { info.bosses[#info.bosses] }) or nil
    if not ends then return true, false end
    for _, b in ipairs(ends) do
        if SameBoss(b, boss) then return true, (info.on and info.on[b]) and true or false end
    end
    return false, false
end

-- Fastest is a full-clear record (Joe, 2026-12-22). Not needed for one: a boss
-- that only comes when called (an item, or an event you choose to start), that
-- one side can't fight, or that the game never reports. Rares are in extra.
-- Checked against the Forever guides, not one player's runs.
local OPTIONAL = {
    [48] = { "Baron Aquanis" }, [70] = { "Ironaya", "The Lost Dwarves" }, [209] = { "Gahz'rilla", "Ruuzlu" },   -- Ruuzlu: in the list since 3.11.1; clears from before don't name him
    [109] = { "Atal'alarion", "Avatar of Hakkar", "Weaver", "Hazzas" },   -- the last two die with their mates, unreported
    -- Goraluk: the game doesn't report him, and groups often walk past
    [229] = { "Urok Doomhowl", "Solakar Flamewreath", "Goraluk Anvilcrack" }, [229.1] = { "Urok Doomhowl" },
    [229.2] = { "Solakar Flamewreath", "Goraluk Anvilcrack" }, [289] = { "Kirtonos the Herald" },
    [429] = { "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus", "Guard Slip'kik", "Captain Kromcrush" },   -- spared for tribute
}
-- Too big to be cleared whole: the run to this boss is the one that's timed.
local SHORT_RUN = { [230] = { "Emperor Dagran Thaurissan", "Emperor run" }, [349] = { "Princess Theradras", "Princess run" } }

-- What a run counts as for Fastest: a key and its name ("all", "full clear";
-- "w2", "Library"; "w1w2", "Live and Undead"; "run", "Emperor run"). Or nil
-- and the bosses it was short of (nil too for a dungeon whose bosses we don't know).
function DL.Full(id, name, bosses)
    local info = DL.Adopt(id, name)
    if not (info and info.bosses and #info.bosses > 0) then return nil end
    local run = { bosses = bosses or {} }
    local function Short(list)
        local out = {}
        for _, b in ipairs(list) do
            local free = false
            for _, o in ipairs(OPTIONAL[id] or {}) do if o == b then free = true break end end
            if not free and not Has(run, b) then out[#out + 1] = b end
        end
        return out
    end
    local to = SHORT_RUN[id]
    if to then
        if Has(run, to[1]) then return "run", to[2] end
        return nil, { to[1] }
    end
    if not info.wings then
        local short = Short(info.bosses)
        if #short == 0 then return "all", "full clear" end
        return nil, short
    end
    local key, names, near = "", {}, nil
    for i, w in ipairs(info.wings) do
        local short, some = Short(w), false
        for _, b in ipairs(w) do if Has(run, b) then some = true break end end
        if some and #short == 0 then
            key = key .. "w" .. i
            names[#names + 1] = info.wingNames and info.wingNames[i] or ("Wing " .. i)
        elseif some and (not near or #short < #near) then near = short end
    end
    if key == "" then return nil, near end
    return key, table.concat(names, " and ")
end
-- The key a run still going is on its way to (nil while that isn't clear).
function DL.Aim(id, name, bosses)
    local info = DL.Adopt(id, name)
    if not info then return nil end
    if SHORT_RUN[id] then return "run" end
    if not info.wings then return "all" end
    local _, _, i = DL.ActiveWing(id, name, bosses)
    return i and ("w" .. i) or nil
end
-- A key's name, for a tooltip.
function DL.FullName(id, key)
    if key == "all" then return "full clear" end
    if key == "run" then return SHORT_RUN[id] and SHORT_RUN[id][2] or "run" end
    local info, names = DL.BY[id], {}
    for i in tostring(key):gmatch("w(%d+)") do names[#names + 1] = info and info.wingNames and info.wingNames[tonumber(i)] or ("Wing " .. i) end
    return table.concat(names, " and ")
end

-- Every dungeon's own two: all its bosses in one run; and none of your deaths.
DL.ALWAYS = {
    { key = "sweep", name = "Clean sweep", how = "Kill every boss here in one run.",
      test = function(r, info)
          if not info then return false end
          for _, w in ipairs(info.wings or {}) do if All(r, w) then return true end end
          return not info.wings and #info.bosses > 0 and All(r, info.bosses)
      end },
    { key = "untouched", name = "Untouched", how = "Kill a boss here and never die in the run.",
      test = function(r) return #r.bosses > 0 and (r.deaths or 0) == 0 end },
}

-- Blackrock Mountain as one: Depths and Spire.
DL.GROUPS = {
    mountain = { name = "Mountain master", how = "Kill the Emperor, Wyrmthalak, Rend and Drakkisath, over any runs.",
        career = function(rec) return Ever(rec, 230, { "Emperor Dagran Thaurissan" }) and
            (Ever(rec, 229, { "Overlord Wyrmthalak", "Warchief Rend Blackhand", "General Drakkisath" }) or
             Ever(rec, 229.1, { "Overlord Wyrmthalak" }) and Ever(rec, 229.2, { "Warchief Rend Blackhand", "General Drakkisath" })) end },
}

-- A dungeon's feats in order: its own, then the two every dungeon has.
-- One-line goals for the feat cards (about 24 letters); the full rule is
-- the card's tooltip. A feat with none shows its rule, cut to fit.
DL.SHORT = {
    fanglords = "All four Fanglords", tribute = "Gordok, guards alive",
    wings = "Every wing, any runs", barov = "All three Barovs",
    faculty = "The four teachers", ysida = "Baron inside 45 minutes",
    city = "Balnazzar and the Baron", emperor60 = "Emperor inside an hour",
    bar = "Hurley, Ribbly, Plugger", emperor = "Kill the Emperor",
    sweep = "Every boss, one run", untouched = "A boss, no deaths",
    whitemane = "Mograine and Whitemane", ["group-mountain"] = "All four mountain lords",
}

-- "Kill Taragaman the Hungerer." -> "Kill Taragaman": a boss's titles and
-- epithet are for the tooltip
local TITLES = { "the ", "Emperor ", "Overlord ", "Warchief ", "General ", "King ", "Princess ", "Prince ", "Archmage ",
    "Sergeant ", "Postmaster ", "Mekgineer " }
local function Short(how)
    if not how then return nil end
    local who = how:match("^Kill ([^,]+)%.$")
    if not who or #how <= 22 then return (how:gsub("%.$", "")) end
    for _, w in ipairs(TITLES) do if who:sub(1, #w) == w then who = who:sub(#w + 1) end end
    who = who:gsub(" the .*$", ""):gsub(" in .*$", "")
    return "Kill " .. who
end

function DL.Feats(id)
    local info = DL.BY[id]
    local out = {}
    for _, f in ipairs(info and info.feats or {}) do out[#out + 1] = f end
    if info and info.group and DL.GROUPS[info.group] then
        local g = DL.GROUPS[info.group]
        out[#out + 1] = { key = "group-" .. info.group, name = g.name, how = g.how, career = g.career, group = true }
    end
    for _, f in ipairs(DL.ALWAYS) do
        if f.key == "sweep" and info and info.wings then
            f = { key = f.key, name = f.name, test = f.test, how = "Kill every boss of one wing in one run.", short = "A whole wing, one run" }
        end
        out[#out + 1] = f
    end
    for _, f in ipairs(out) do f.short = f.short or DL.SHORT[f.key] or Short(f.how) end
    return out
end

-- Live feat status for the active dungeon run (for HudInstance tooltips).
-- Returns list of { key, name, state = "done"|"progress"|"timed"|"failed", text }.
local FEAT_SETS = {
    fanglords = { "Lady Anacondra", "Lord Cobrahn", "Lord Pythas", "Lord Serpentis" },
    whitemane = { "Scarlet Commander Mograine", "High Inquisitor Whitemane" },
    bar = { "Hurley Blackbreath", "Ribbly Screwspigot", "Plugger Spazzring" },
    barov = { "Jandice Barov", "Lord Alexei Barov", "Lady Illucia Barov" },
    faculty = { "Instructor Malicia", "Doctor Theolen Krastinov", "Lorekeeper Polkelt", "The Ravenian" },
    city = { "Balnazzar", "Baron Rivendare" },
    loosemagic = { "Arcane Anomaly", "Mana Elemental", "Mana Devourer" },
}
local FEAT_TIMED = {
    ysida = { secs = 2700, boss = "Baron Rivendare" },
    emperor60 = { secs = 3600, boss = "Emperor Dagran Thaurissan" },
}
local TRIBUTE_GUARDS = { "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus", "Guard Slip'kik", "Captain Kromcrush" }

function DL.FeatProgress(id, dgName, live)
    local info = DL.Adopt(id, dgName)
    if not (info and live) then return {} end
    local r = { t = live.t, len = live.elapsed or 0, deaths = live.deaths or 0, wipes = live.wipes or 0, bosses = live.bosses or {} }
    local out = {}
    for _, f in ipairs(DL.Feats(id)) do
        if f.test and not f.career then
            local ok, done = pcall(f.test, r, info)
            if ok and done then
                out[#out + 1] = { key = f.key, name = f.name, state = "done", text = "Done" }
            elseif f.key == "untouched" then
                if (r.deaths or 0) > 0 then
                    out[#out + 1] = { key = f.key, name = f.name, state = "failed", text = "Died" }
                else
                    out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = "0 deaths" }
                end
            elseif f.key == "sweep" then
                local w = DL.ActiveWing(id, dgName, r.bosses)
                local list = w or info.bosses or {}
                local got = 0
                for _, bn in ipairs(list) do if Has(r, bn) then got = got + 1 end end
                if #list > 0 then
                    out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = ("%d/%d"):format(got, #list) }
                end
            elseif f.key == "tribute" then
                local deadGuard = false
                for _, g in ipairs(TRIBUTE_GUARDS) do if Has(r, g) then deadGuard = true break end end
                out[#out + 1] = { key = f.key, name = f.name, state = deadGuard and "failed" or "progress",
                    text = deadGuard and "Guard slain" or "Guards alive" }
            elseif FEAT_TIMED[f.key] then
                local tm = FEAT_TIMED[f.key]
                local left = tm.secs - math.max(0, time() - (live.t or time()))
                if left > 0 then
                    out[#out + 1] = { key = f.key, name = f.name, state = "timed", left = left,
                        text = ("%d:%02d left"):format(math.floor(left / 60), left % 60) }
                else
                    out[#out + 1] = { key = f.key, name = f.name, state = "failed", text = "Expired" }
                end
            elseif FEAT_SETS[f.key] then
                local set = FEAT_SETS[f.key]
                local got = 0
                for _, bn in ipairs(set) do if Has(r, bn) then got = got + 1 end end
                out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = ("%d/%d"):format(got, #set) }
            else
                out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = f.short or "In progress" }
            end
        end
    end
    return out
end

-- The feats one finished run earned (keys), for Deeds.lua.
-- run.bosses here: { { name, t, dur } } or plain names.
function DL.Earned(id, run, d)
    local r = { t = run.t, len = run.len, deaths = run.deaths, wipes = run.wipes, bosses = {} }
    for _, b in ipairs(run.bosses or {}) do r.bosses[#r.bosses + 1] = type(b) == "table" and b or { name = b } end
    local info = DL.Adopt(id, d and d.name)
    local out = {}
    for _, f in ipairs(DL.Feats(id)) do
        if f.test then
            local ok, yes = pcall(f.test, r, info)
            if ok and yes then out[#out + 1] = f.key end
        end
    end
    return out
end

-- Live feat status for the active dungeon run (for HudInstance tooltips).
-- Returns list of { key, name, state = "done"|"progress"|"timed"|"failed", text }.
local FEAT_SETS = {
    fanglords = { "Lady Anacondra", "Lord Cobrahn", "Lord Pythas", "Lord Serpentis" },
    whitemane = { "Scarlet Commander Mograine", "High Inquisitor Whitemane" },
    bar = { "Hurley Blackbreath", "Ribbly Screwspigot", "Plugger Spazzring" },
    barov = { "Jandice Barov", "Lord Alexei Barov", "Lady Illucia Barov" },
    faculty = { "Instructor Malicia", "Doctor Theolen Krastinov", "Lorekeeper Polkelt", "The Ravenian" },
    city = { "Balnazzar", "Baron Rivendare" },
    loosemagic = { "Arcane Anomaly", "Mana Elemental", "Mana Devourer" },
}
local FEAT_TIMED = {
    ysida = { secs = 2700, boss = "Baron Rivendare" },
    emperor60 = { secs = 3600, boss = "Emperor Dagran Thaurissan" },
}
local TRIBUTE_GUARDS = { "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus", "Guard Slip'kik", "Captain Kromcrush" }

function DL.FeatProgress(id, dgName, live)
    local info = DL.Adopt(id, dgName)
    if not (info and live) then return {} end
    local r = { t = live.t, len = live.elapsed or 0, deaths = live.deaths or 0, wipes = live.wipes or 0, bosses = live.bosses or {} }
    local out = {}
    for _, f in ipairs(DL.Feats(id)) do
        if f.test and not f.career then
            local ok, done = pcall(f.test, r, info)
            if ok and done then
                out[#out + 1] = { key = f.key, name = f.name, state = "done", text = "Done" }
            elseif f.key == "untouched" then
                if (r.deaths or 0) > 0 then
                    out[#out + 1] = { key = f.key, name = f.name, state = "failed", text = "Died" }
                else
                    out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = "0 deaths" }
                end
            elseif f.key == "sweep" then
                local w = DL.ActiveWing(id, dgName, r.bosses)
                local list = w or info.bosses or {}
                local got = 0
                for _, bn in ipairs(list) do if Has(r, bn) then got = got + 1 end end
                if #list > 0 then
                    out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = ("%d/%d"):format(got, #list) }
                end
            elseif f.key == "tribute" then
                local deadGuard = false
                for _, g in ipairs(TRIBUTE_GUARDS) do if Has(r, g) then deadGuard = true break end end
                out[#out + 1] = { key = f.key, name = f.name, state = deadGuard and "failed" or "progress",
                    text = deadGuard and "Guard slain" or "Guards alive" }
            elseif FEAT_TIMED[f.key] then
                local tm = FEAT_TIMED[f.key]
                local left = tm.secs - math.max(0, time() - (live.t or time()))
                if left > 0 then
                    out[#out + 1] = { key = f.key, name = f.name, state = "timed", left = left,
                        text = ("%d:%02d left"):format(math.floor(left / 60), left % 60) }
                else
                    out[#out + 1] = { key = f.key, name = f.name, state = "failed", text = "Expired" }
                end
            elseif FEAT_SETS[f.key] then
                local set = FEAT_SETS[f.key]
                local got = 0
                for _, bn in ipairs(set) do if Has(r, bn) then got = got + 1 end end
                out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = ("%d/%d"):format(got, #set) }
            else
                out[#out + 1] = { key = f.key, name = f.name, state = "progress", text = f.short or "In progress" }
            end
        end
    end
    return out
end
