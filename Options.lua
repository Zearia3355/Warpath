-- Warpath: Options
-- What's new in each release (NEW_IN), and the settings: from 3.8.3 a tab
-- of the chronicle (/warpath setup, the minimap button's right-click), not a
-- window of their own. After each install or update the chronicle opens on
-- its Warpath tab: a welcome and what's new.
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Print, VERSION, UpdateHUD, UISound = ns.Print, ns.VERSION, ns.UpdateHUD, ns.UISound

local db, gdb, cfg, faction
ns.OnBind(function() db, gdb, cfg, faction = ns.db, ns.gdb, ns.cfg, ns.faction end)

local ShowSetup, MaybeShowSetup, setup
do
-- Every release gets an entry (Joe, 2026-11-24), newest last. The
-- chronicle's Warpath tab shows them all, newest first, and opens by itself
-- after each update, marking the releases this account hasn't seen. One
-- plain line per change, for players: short, one line on the page where it
-- can be (Joe's layout C, 2026-11-26: the mock's lines were short, which is
-- what made it fit), under "## Topic" lines.
local NEW_MAX = 8
local NEW_IN = {
  { "3.8.0", title = "Roads, trails and flights", {
    "Roads turn from silver to gold as they become habits.",
    "Your most-worn roads carry your faction's colour.",
    "Where you linger, the trail becomes an outlined area.",
    "Between areas, dashes and arrows show your way.",
    "Flights taken on two or more days show as blue dashes.",
    "Map settings reset: every layer on, trail kept 12 hours.",
  } },
  { "3.8.1", {
    "You're told once when a guildmate runs a newer Warpath.",
    "/warpath trail clear clears today's trail.",
    "This page opens after every update.",
  } },
  { "3.8.2", {
    "Inside your current area, only a short tail of trail shows.",
  } },
  { "3.8.3", title = "Scores and a clearer trail", {
    "## On the map",
    "Scores everywhere: blue ahead, yellow close, red behind.",
    "Crowded pins combine into one sword or skull; hover for the count.",
    "Flight paths on continents are thinner and smoother.",
    "In a battleground, your other maps still draw.",
    "## Your trail",
    "Older trail is crimson dashes, easy to follow.",
    "Along roads it fades after 10 minutes.",
    "Lingering areas fit the land; touching ones merge.",
    "The tail behind you fades like a comet.",
    "## This book",
    "Settings live here now, on the Settings tab.",
    "\"Announce on screen\" replaces quiet mode and big text.",
    "Guildmates' chat lines can be switched off.",
    "Recent flights get their own length on the map.",
    "## Fixes",
    "Ground warnings cover hunting and contested ground too.",
    "Warnings stay up longer; a shared kill is pinned once.",
    "/killshot is gone: use /warpath shot.",
    "The book's close button works in combat.",
  } },
  { "3.8.4", {
    "Spirit healers show on their own zone's map, with the corpse runs.",
    "A Horde or Alliance badge marks one-faction graveyards.",
    "Warpath learns each graveyard your characters release to.",
    "A kill several of you share names everyone in chat.",
  } },
  { "3.8.5", {
    "## The chronicle",
    "The chronicle is a new book: crimson leather, gold and worn pages.",
    "Bookmark tabs, printed frames round lists, darker and larger text.",
    "Each campaign is written up by a chronicler, with a route map.",
    "Deeds fold by zone and scroll inside the page.",
    "Quiet nights (patrols, no fighting) can be hidden.",
    "A new Ledger tab: your whole war in figures, over seven spreads.",
    "Grudges keep one log of every encounter, newest first.",
    "This page scrolls, with a key to the map's marks.",
    "Settings read more easily, with a live preview of kill captions.",
    "## The map",
    "Corpse runs, flights and spirit healers are separate layers.",
    "Guildmates' pins and sightings each have a switch, under yours.",
    "With guild sharing off, guildmates' marks are hidden, not deleted.",
    "Fixed a rare hang while drawing dashed lines.",
    "## The Ledger",
    "Warpath now counts flights, corpse runs and what kills you.",
  } },
  { "3.8.6", title = "The guild's war log", {
    "## Guild sharing",
    "Guildmates' kills and deaths now catch up when you log in.",
    "Guildmates pass on each other's, so you miss fewer.",
    "Caught-up pins appear on the map with no chat lines.",
    "The Ledger's guild pages are the same on all your characters.",
    "/warpath share forget <name> hides one guildmate's.",
    "Guildmates need this version too.",
    "## Ground warnings",
    "Ground warnings count the guild's fighting with yours.",
    "They stay on screen longer.",
  } },
  { "3.9.0", title = "Battlegrounds, Dungeons and Allies", {
    "## Battlegrounds",
    "The chronicle has a Battlegrounds tab.",
    "Each match you fight is written in when it ends.",
    "Arathi Basin has its own page; the others come later.",
    "In Arathi Basin, a battle panel: forecast, bases, cap timers.",
    "## Dungeons",
    "A Dungeons tab: your runs, loot rolls, companions and kept gear.",
    "Every dungeon is listed, Dalaran and Forever's own included.",
    "Each dungeon has its own pages: bosses, loot, party and feats.",
    "## Allies",
    "Allies share your war, whatever guild they're in.",
    "Target a player and type /warpath ally to ask them.",
    "Their kills, deaths and sightings show on your map.",
    "Switch any page to your guild, your allies or all.",
    "Your finished matches and dungeon totals are shared with them.",
    "Both of you need this version.",
    "## Replays",
    "A Replay button on the map plays your latest campaign.",
    "Pause, skip fights, change speed, set the volume.",
    "/warpath replay plays it too; add hours for the last few.",
    "Up close, each zone shows its own map.",
    "Replays show your dungeons, matches, level-ups, loot and quests.",
    "A kill in a replay shows who it was: level, race, class and guild.",
    "## The map",
    "The map starts with fewer layers on; switch them in Settings.",
    "The silver and gold roads are gone; a new travel map comes later.",
    "The map's Replay button stays; hide it as a layer.",
    "## Sharing a campaign",
    "Share now posts a link: friends with Warpath click it to get it.",
    "The whole campaign comes, its replay included.",
    "Campaigns, Shared: what friends sent you, and what you shared.",
    "Every campaign has a Replay button.",
    "Campaign pages list your deeds: runs, levels, gear and matches.",
    "## Grudges",
    "Warnings for grudges on your own side too.",
    "Anyone who kills you is offered, on the war table.",
    "Warpath fills in why; your own note replaces it.",
    "Your grudge settings were reset: warnings and sounds are on.",
    "## The chronicle",
    "Lists and tables sit on raised cards.",
    "Choices are the game's buttons: the chosen one red.",
    "Pages are etched, with gold-leaf titles.",
    "Horde and Alliance each get their own dress and voice.",
    "Names show in their class colours.",
    "The book has its own sounds.",
    "Hover a player's name for who they are.",
    "Laurels you've earned turn gold.",
    "A red button on deep pages takes you back to the index.",
    "## The Ledger",
    "A contents page opens the Ledger: pick any chapter.",
    "\"Contents\" at the foot of every page brings you back.",
    "The Wilds for everyone, and the deadliest spot.",
    "The Guild page lists your former guilds.",
    "My Travels: the time you spent in each land, and its deeds.",
  } },
  { "3.9.1", {
    "The Arathi Basin panel keeps working when you open the scoreboard.",
    "Inc, Help and Share timers post without an error.",
    "Its blocks drag, snap together and fade as they should.",
    "A match is won or lost by its final score, even after a /reload.",
    "Stats in the panel fill in live as the match goes.",
    "Drag the panel as one; double-click a block to move it alone.",
  } },
  { "3.10.0", title = "A finer book", {
    "The Chronicle has a cover that opens, and a Welcome Back page.",
    "The Warpath page shows what's new since you updated.",
    "Ribbon bookmarks, boxed initials and one tooltip style.",
    "The book fades open, and its cards lift under the mouse.",
    "Kills, deaths and sightings sit on seals on the world map.",
    "The Atlas is back: your roads and lands, inked on the map.",
    "Grudges: the scales of blood weigh each feud.",
    "Foes of Note: your prey and your bane, on cards.",
    "Battleground charts switch between bars and a line.",
    "Arathi's summary shows the match on a framed map.",
    "Replay your Arathi Basin matches, base by base.",
    "The Record shows your average queue wait and the game's estimate.",
    "Arathi's reputation climbs in four steps, with matches to each.",
    "Ledger records no longer forget your old campaigns.",
    "The Tally shows this month beside all time.",
    "Records split into Fights and Nights, with new records.",
    "A ride with no fight gets a quiet Reckoning.",
    "My Lands and My Travels are one spread, on a map of your lands.",
    "Dungeon run times start at the first fight and end at the last boss.",
    "Replays open from the page, with quest sprees and loot.",
    "The war table shows this campaign beside all time.",
    "The war table warns of a grudge in sight and enemies nearby.",
    "A kill banner stamps a blade for each kill.",
    "Ally requests pop up with Accept and Decline.",
    "Raise a mug to your group, guild or allies at good moments.",
    "Settings options sit on plaques.",
    "New tabs greet you before they have anything to show.",
    "The book quietly keeps a record of your time, for features to come.",
  } },  { "3.10.1", title = "Raise a mug", {
    "Enemies nearby: who's in view right now, added and dropped live.",
    "Click a name under the war table to target that player.",
    "Many new moments to raise a mug for, some of them funny.",
    "When a mug lands, why it came is the big line; the mug is bigger.",
    "Big moments reach your guild, group and allies anywhere.",
    "Only an ordinary level-up stays with those close by.",
    "A mug at 100, 500 and 1,000 enemy players slain, and a Slayer laurel.",
    "Your guild and allies can raise a welcome mug when you update.",
    "Skill, reputation, duel and gear mugs now work on Forever.",
    "The map's Replay button plays the right night again.",
  } },
  { "3.10.2", title = "The war table", {
    "Drag each war table box on its own; they snap together.",
    "Ctrl + mouse wheel over a box makes it bigger or smaller.",
    "A short tour shows new players around the war table.",
    "A line in the middle of the screen when a box comes up.",
    "Enemies nearby spots players from further away.",
    "Kill streak mugs at 5, 10, 15 and 20 kills.",
    "\"Cheers!\" when someone raises a mug back.",
    "Raise a mug works on Forever, with /toast or /drink.",
    "Mug messages wrap instead of being cut off.",
    "Text fits its card everywhere in the book.",
    "Replays draw a zeppelin ride as a zeppelin, not a boat.",
  } },
  { "3.10.3", title = "Overhauled HUD & mugs", {
    "Live Dungeon and Raid overlays track time, bosses, wipes and loot.",
    "Built-in Loot Roll Tracker shows who rolled Need, Greed or Pass.",
    "Collapse or hide any overlay on hover; right-click for its menu.",
    "Shift-click or middle-click the minimap button to toggle the HUD.",
    "Drag a box corner to resize; lock layout in Settings or the menu.",
    "Enemies nearby keeps foes for 25 s and scans your group's targets.",
    "Click the grudge skull to add or forgive; re-clicking restores it.",
    "Tighter mug clinks on every overlay, plus bursts on one card.",
    "Mugs arrive instantly, work in instances and queue during combat.",
    "Account-wide received mug count; click the mug pip to toast.",
    "Fixes for Forever loot links, boss names and loot value tracking.",
  } },
  { "3.10.4", title = "Tour, mug cheers & polish", {
    "Interactive 14-step War Table tour with Back and checklists.",
    "Try sample buttons and mug animations safely with Replay.",
    "Bigger, slower mug clinks with louder Raise back cheers.",
    "Silent twin-mug clink on Cheers! replies; clean send launch.",
    "Mug offer and arrival cards wait 30 seconds before closing.",
    "Compact default War Table and Who Rolled What sizes on reset.",
    "Bigger Rolls hover area, tighter resize grip and cursor fix.",
    "Grudge-in-sight avoids overlapping Who Rolled What.",
    "Replays hide low-quality Greed rolls while keeping Need and Rare+.",
  } },
  { "3.10.5", title = "Mugs, dungeons and Arathi", {
    "## Mugs to raise",
    "Finish a dungeon together: one button raises a mug to everyone.",
    "Several moments at once: a list, the biggest on top.",
    "Moments during a fight or a dungeon wait until it's calm.",
    "Your biggest moments wait until a friend is online.",
    "New: a raid's first full clear, and miles walked as a ghost.",
    "Bigger mugs for 40, 60, a fast mount and a first epic.",
    "## Mug fixes",
    "Every mug raised to you now counts, even one you were too busy to see.",
    "You both raise a mug for the same moment: it counts once.",
    "Mugs no longer get stuck after a fight, a cutscene or Alt-Z.",
    "No mug flies in while you're fighting.",
    "Mugs still arrive from a groupmate after the group breaks up.",
    "Offers you should have seen: level-ups, reunions, late resurrects.",
    "## Dungeon runs",
    "A run is never lost if something goes wrong while saving it.",
    "Runs back to back are counted apart when someone else resets.",
    "Die on the last boss and run back: the loot stays with the run.",
    "Companions are who you ran with, not your next group.",
    "Guildmates' dungeon records reach you more often.",
    "A partial run shows at once, not half an hour after you leave.",
    "A raid is one entry a night, apart from your dungeon totals.",
    "Fastest is your fastest full clear, wing by wing.",
    "Older runs come in from the Forever Dungeon Journal addon.",
    "## Dungeons and raids journal",
    "Raids have a tab, a record and a page each, night by night.",
    "The Record is in columns, with a run history that keeps every run.",
    "A dungeon's runs as a chart: drag the strip to look closer.",
    "Click a column's head to sort a table by it.",
    "Hover a boss or an item: who won what, and everyone's rolls.",
    "A red bar beside a list: there's more, turn the wheel over it.",
    "Who Rolled What no longer jumps back while you drag it.",
    "## Arathi Basin overlay",
    "Click a base to call Inc. Right-click it to call for Help.",
    "One Stats box: the match on top, you below.",
    "Collapse it to a strip: who holds each base, and the time left.",
    "The match clock starts at the gates, not two minutes before.",
    "Join late and it already knows who holds each base.",
    "## Replays",
    "Replays play at 2x from now on. Your next change to it sticks.",
    "Dungeons and raids play on their own maps, boss by boss.",
    "Kill times, wipes, loot and levels show where they happened.",
    "The same dungeon again and again goes quicker each run.",
    "Raid bosses get longer pauses, and their accolades.",
    "Arathi Basin replays: banners, every flag and who took it.",
    "In a campaign, battlegrounds play short, quicker each in a row.",
    "Fights build up without giving away who wins.",
    "A streak heats your trail from crimson to gold.",
    "They comment on your trips now, and your standing around.",
    "Teleports streak across the map and land on the city's crest.",
    "## Favorite campaigns",
    "Click the ribbon at the top of a campaign to make it a favorite.",
    "Or save it from the end of its replay.",
    "Favorites have their own tab, and are kept for good.",
    "## This book",
    "The mouse-over is quicker, smoother and the same on every page.",
    "A red bar beside a line means you can click it.",
  } },
  { "3.11.0", title = "Friends & Foes", {
    "## Friends & Foes",
    "The Grudges tab is now your friends and your fights.",
    "Friends: allies and guild, who's online and where.",
    "Foes: each fight, who was in it and what happened.",
    "Enemies nearby shows levels, and names your killer for an hour.",
    "## Dungeons journal",
    "Dungeons go by level, highest first, with bigger pictures.",
    "Lower and Upper Blackrock Spire each have their own page.",
    "Guild and Allies count you and your characters too.",
    "Hover a total to see who it's made of.",
    "A dungeon's average counts full clears only, like its fastest.",
    "## Tooltips",
    "One look for every tooltip in the book.",
    "Bases, matches, charts, medals and map marks have them now.",
    "An item shows everyone's rolls under the game's own text.",
    "A grey tab says why it's grey.",
    "## Replays",
    "Battleground replays: a calmer camera, with every base in view.",
    "A campaign's replay hands you back to the page you left.",
    "Die, and the Spirit Healer has a word with you.",
    "Rare drops you rolled Need on against others: dice for all.",
    "Words stay up long enough to read, at any speed.",
    "## World map",
    "Smaller marks: swords and skulls with a coloured edge.",
    "Kills close together share one sword. Zoom in to split it.",
    "Every death keeps its skull where it happened.",
    "Continents show the battle haze alone until you zoom in.",
    "A lighter battle haze, so busy zones stay readable.",
    "## Campaigns",
    "Days with a dungeon, raid, match, level or quest stay in view.",
    "They're named for what you did, and their totals lead with it.",
    "## On screen",
    "Everything, Keep it small or Nothing: Settings, Zones & panels.",
    "Keep it small leaves a mug counter. Click it to raise a mug.",
    "With nothing on screen, a mug brings the counter, then it goes.",
    "PvE realms: the war table counts quests and creatures.",
    "Who Rolled What follows /rolls for an item your leader links.",
    "One round of mugs a moment: no raising back twice.",
    "## Your life as a film",
    "Type /warpath film: your whole life in a few minutes.",
    "Fights, dungeons and levels, each where it happened.",
    "A new character has a short film, or none yet.",
    "## Fixes",
    "A boss that resets no longer counts as a wipe.",
    "Who Rolled What stays where you drop it, open until you close it.",
    "Replays play over another addon's dungeon map, not under it.",
  } },
  { "3.12.0", title = "Farming, rares and loot", {
    "## Farming",
    "Farming mode: right-click the dungeon overlay or the war table.",
    "It shows this run, the whole farm and the gold an hour.",
    "And how many of your five dungeons this hour you've used.",
    "A dungeon you've farmed gets a Farming tab, with its own records.",
    "Who Rolled What stays shut while you farm, or when you're alone.",
    "## Dungeons and raids",
    "Rares: a silver star on the nameplate, and a silver overlay.",
    "Bosses, wipes, deaths and mobs in one row that's easier to read.",
    "A solo run lists what you looted from its bosses.",
    "Loot rolls won on Need and Greed, month by month.",
    "Raid nights keep all their loot, not the last 40 drops.",
    "A raid's Loot tab and epics fill on master loot too.",
    "Items rolled for with /roll are kept with their boss and night.",
    "A new group in the same dungeon is a new run.",
    "A group that dies between bosses counts as a wipe.",
    "## Mugs",
    "One of you raises for the group, the rest answer.",
    "A raid's first clear is a round for all, with a big clink.",
    "## Who killed you",
    "Your killer comes from the game's death recap, not a guess.",
    "## The Ledger",
    "Hover a land to see each player's kills and deaths there.",
    "## Replays",
    "Your film keeps an even pace. Type /warpath film.",
    "Dungeon replays: a repeat run is quicker from the second on.",
    "## Fixes",
    "Loot counts again after a mailbox, vendor, bank or trade.",
    "Run gold: gear swaps and disenchants no longer add to it.",
    "Tooltips that wouldn't open, in the book and on the war table.",
    "Run history: a folded month's words and numbers don't overlap.",
  } },
}

local Older = ns.VersionOlder

-- The entries this account hasn't seen: { version, line } pairs, oldest
-- first, the newest NEW_MAX of them.
local function Unseen(seen)
    local out = {}
    for _, rel in ipairs(NEW_IN) do
        if not seen or Older(seen, rel[1]) then
            for _, line in ipairs(rel[2]) do
                if line:sub(1, 3) ~= "## " then out[#out + 1] = { rel[1], line } end -- "## ": a topic
            end
        end
    end
    while #out > NEW_MAX do table.remove(out, 1) end
    return out
end
ns.NewIn = { Older = Older, Unseen = Unseen, List = NEW_IN } -- List: for the chronicle
local HOURS = { { 1, "1h" }, { 6, "6h" }, { 24, "24h" }, { 48, "48h" } }
local TRAIL = {}
for i, m in ipairs(C.TRAIL_MIN_CHOICES) do TRAIL[i] = { m, m < 60 and (m .. "m") or ((m / 60) .. "h") } end

---------------------------------------------------------------------------
-- Settings (3.8.3): a tab of the chronicle, replacing the options window.
-- Left page: the sections. Right page: the open section's controls, built
-- from SPEC below. Every change applies at once; "Restore defaults" resets
-- the open section only (after a confirm).
---------------------------------------------------------------------------

local SECTIONS = {
    -- 3.9.0 (Joe, 2026-12-16): What's New is a card of its own above Alerts;
    -- it turns to the Warpath page (welcome, the map's key, the notes)
    { "news",    "What's New",     "Release notes, and your chronicle's title page", go = "warpath" },
    { "alerts",  "Alerts",         "When you kill, die, or walk where you've fought" },
    { "map",     "Map",            "What the world map shows, and for how long" },
    { "guild",   "Sharing",        "Your war shared with your guild and your allies" },
    { "shots",   "Screenshots",    "Kill screenshots and their captions" },
    { "zones",   "Zones & panels", "Zone stats, the war table, the minimap button" },
    { "grudges", "Grudges",        "Who killed you, and the names you've marked" },
}
local OLD_TABS = { "alerts", "map", "shots", "zones", "grudges" } -- the options window's tab numbers

local function Path(t, path)
    for k in path:gmatch("[^.]+") do
        if type(t) ~= "table" then return nil end
        t = t[k]
    end
    return t
end

local function Put(t, path, v)
    local keys = {}
    for k in path:gmatch("[^.]+") do keys[#keys + 1] = k end
    for i = 1, #keys - 1 do
        t[keys[i]] = t[keys[i]] or {}
        t = t[keys[i]]
    end
    t[keys[#keys]] = v
end

local function Defaults()
    local d = { layers = {}, shot = {}, grudge = {} }
    for _, name in ipairs(C.LAYERS) do d.layers[name] = not (C.LAYER_OFF and C.LAYER_OFF[name]) end
    for k, v in pairs(C.SHOT_DEFAULTS) do d.shot[k] = v end
    for k, v in pairs(C.CFG_DEFAULTS) do d[k] = v end
    for k, v in pairs(C.GRUDGE_DEFAULTS) do d.grudge[k] = v end
    return d
end

local function GroundChanged()
    cfg.fieldAlert = cfg.groundScreen or cfg.groundChat
    if ns.Ground then ns.Ground.Forget() end
end

-- Off hides guildmates' marks and stops their deaths counting toward
-- dangerous ground (3.8.5); their saved data is kept for when it's back on.
local function ShareChanged()
    if ns.Log and ns.Log.SwitchChanged then pcall(ns.Log.SwitchChanged) end
    if ns.Ground then ns.Ground.Forget() end
    if cfg.share then return end
    for i = #ns.shared, 1, -1 do ns.shared[i] = nil end
    for i = #ns.outQ, 1, -1 do ns.outQ[i] = nil end
end

local function On(path) return function() return Path(cfg, path) and true or false end end

-- 3.9.0: sharing with allies, its characters and rows: the pages and the
-- map redraw; your events start a new session when a switch they go by
-- changes (Log.SwitchChanged), so no circle has a gap.
local function AlliesChanged()
    if ns.Log and ns.Log.SwitchChanged then pcall(ns.Log.SwitchChanged) end
    if cfg.allyShare == false and ns.Wire then
        for _, tag in ipairs({ "AJ", "AB", "AL", "AS" }) do ns.Wire.DropTag(tag, "allies off") end
    end
    if ns.Allies then ns.Allies.Changed() end
    if ns.Ground then ns.Ground.Forget() end
    S.dirty = true
end
local Allied = On("allyShare")

-- Kinds: topic, note, check, pair (two checks on a row), radios, layer (a
-- compact check with an inline hint), icons; for Screenshots, stacked (one
-- choice a line), captions (with the preview) and ledger. when: the row is
-- greyed out unless it's true. after: runs on a change. indent: a
-- sub-setting (smaller, indented). gap: px above a topic (default 6).
local function Both(a, b) return function() return a() and b() end end
local Shared = On("share")
-- 3.9.0: guildmates' and allies' rows light while either sharing is on
local function SharedOrAllied() return Shared() or Allied() end
local SPEC = {
    alerts = {
        { "topic", "Your kills and deaths" },
        { "check", "announce", "Announce on screen", "Banners at the top of the screen for kills and grudge sightings; big text for multi-kills, streaks and ground warnings." },
        { "radios", "overlaySize", "Big text size", { { "small", "Small" }, { "medium", "Medium" }, { "large", "Large" } }, indent = 24, when = On("announce") },
        { "check", "selfChat", "Kills and deaths in chat", "One line each, worded as your guild sees it. With this and Announce on screen both off, a kill still gets a short line." },
        { "topic", "Sound" },
        { "check", "sound", "Play sounds", "For kills, dangerous or contested ground, grudge sightings, and this book's pages." },
        { "topic", "Ground fought over" },
        { "note", "When you walk where you or guildmates have fought, Warpath says what that ground has been: hunting, contested, or dangerous. On screen needs Announce on screen; without it, the warning goes to chat." },
        { "pair", { "groundScreen", "On screen" }, { "groundChat", "In chat" }, after = GroundChanged },
        { "radios", "groundAfter", "Warn after", { { 1, "1 fight" }, { 2, "2 fights" }, { 3, "3 fights" } }, indent = 24,
            after = GroundChanged, when = function() return cfg.groundScreen or cfg.groundChat end },
    },
    -- 3.8.5: corpse runs, flights and spirit healers are layers of their
    -- own; each length sits under its layer; guildmates' rows sit under the
    -- layer they belong to and grey while sharing (or that layer) is off.
    map = {
        { "check", "shown", "Show Warpath on the world map", "Same as the crossed swords on the map. Warpath records either way." },
        { "topic", "Layers" },
        { "layer", "layers.battle", nil, "where fighting happened" },
        { "layer", "guildHaze", "with guildmates' and allies' fighting", indent = 24,
            when = Both(SharedOrAllied, On("layers.battle")) },
        { "layer", "layers.atlas", nil, "roads and days per land" }, -- 3.10: back (hidden in 3.9); AD 19:06Z: describes r7
        { "layer", "layers.recent" },
        { "radios", "trailMin", "kept for", TRAIL, indent = 24, when = On("layers.recent") },
        { "layer", "layers.runs" },
        { "radios", "runHours", "kept for", HOURS, indent = 24, when = On("layers.runs") },
        { "layer", "layers.flights", nil, "the legs you fly most" },
        { "radios", "flightHours", "kept for", HOURS, indent = 24, when = On("layers.flights") },
        { "layer", "layers.spirits", nil, "on their own zone's map" },
        { "layer", "layers.marks" },
        { "layer", "layers.guildMarks", "with guildmates' and allies' kills and deaths", indent = 24,
            when = Both(SharedOrAllied, On("layers.marks")) },
        { "layer", "layers.sightings", nil, "the last 15 minutes" },
        { "layer", "layers.guildSights", "with guildmates' and allies' sightings", indent = 24,
            when = Both(SharedOrAllied, On("layers.sightings")) },
        { "icons" },
    },
    -- 3.9.0: Guild became Sharing (docs/design/allies.md, the approved
    -- mock 6_sharing): your guild, your allies, and what comes from both
    guild = {
        { "topic", "Your guild" },
        { "check", "share", "Share with my guild", "Kills, deaths and enemy sightings, both ways. Your trail only in a campaign you share. Off: theirs are hidden, not deleted.", after = ShareChanged },
        { "check", "shareHistory", "Share my battle haze", nil, indent = 24, when = Shared },
        { "topic", "Allies" },
        { "check", "allyShare", "Share with allies", "Players you've added, in any guild or none. Kills, deaths and enemy sightings, both ways, once you've both agreed. Your trail only in a campaign you share.", after = AlliesChanged },
        { "check", "allyAlts", "Include my other characters", nil, indent = 24, when = Allied, after = AlliesChanged },
        { "check", "allyOne", "One row for each player", "Off: every character has its own row.", indent = 24, after = AlliesChanged },
        { "check", "allyAsk", "Let other players ask", nil, indent = 24, when = Allied },
        { "topic", "From both" },
        { "check", "guildChat", "Their kills and deaths in chat" },
        -- 3.10: the gesture (Mugs.lua): the war table offers a mug to raise
        -- at good moments with your group, guild or allies
        { "check", "mugOn", "Offer to raise a mug" },
        { "button", "Open my allies", function() if ns.Allies then ns.Allies.Open() end end },
    },
    -- Screenshots has its own layout (Joe: S2, then "One large preview"):
    -- stacked choices, the caption names over a preview of the caption, and
    -- the pictures taken.
    shots = {
        { "check", "shot.on", "Screenshot my kills", "Saved to the game's Screenshots folder, one picture per burst of kills. /warpath shot test takes a test picture." },
        { "topic", "Which kills" },
        { "stacked", "shot.mode", { { "all", "Every kill" }, { "notable", "Notable only", "Notable: a first kill of a player, grudges, avenged deaths, multi-kills and feats, streaks of 3, 5 and every 10, and anyone you've killed 5 or more times." } }, when = On("shot.on") },
        { "topic", "Caption", gap = 2 },
        { "captions", "shot.card", { { "text", "Floating text" }, { "strip", "Caption strip" }, { "none", "None" } }, when = On("shot.on") },
        { "ledger", "Pictures taken" },
    },
    zones = {
        { "topic", "Entering a zone" },
        { "check", "zoneChat", "A line in chat with my history there", "Kills, deaths, miles, sightings, streak and rank." },
        { "check", "zoneText", "A line under the zone's name" },
        { "topic", "Panels and buttons" },
        -- 3.10.6: the setup card's three choices (Screen.lua); each sets the switches under it
        { "radios", "screen", nil, { { "all", "Everything" }, { "small", "Keep it small" }, { "none", "Nothing" } } },
        { "pair", { "hudShown", "War table" }, { "bgHud", "BG HUD" }, after = function() if ns.HudBattle and ns.HudBattle.Relayout then ns.HudBattle.Relayout() end end },
        { "layer", "plateReach", "Longer nameplate range", "spots enemies sooner", indent = 24, after = function() if ns.PlateReach then ns.PlateReach() end end },
        { "pair", { "dgHud", "Dungeon overlay" }, { "raidHud", "Raid overlay" }, after = function() if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end end },
        { "pair", { "hudLocked", "Lock HUD positions" }, { "minimap", "Minimap button" }, after = function() if ns.Boxes and ns.Boxes.Relayout then ns.Boxes.Relayout() end end },
        { "check", "layers.replay", "Replay button on the map", "Beside the crossed swords; right-click them to hide it.", after = function() if ns.Redraw then ns.Redraw() end end },
        { "topic", "This book" },
        { "note", "At login, after two hours or more away:" },
        { "pair", { "chronLogin", "Headline in chat" }, { "chronOpen", "Open this book" } },
        { "check", "animate", "Animate the book", "The cover opens after an update; cards lift." },
    },
    grudges = {
        { "topic", "When I see a grudge" },
        { "check", "grudge.alert", "Announce it, with a sound", "A banner and a sound for either side, and when one joins your group. Follows Announce on screen and Play sounds on the Alerts tab." },
        { "radios", "grudge.again", "Again after", { { 1, "1 min" }, { 5, "5 min" }, { 15, "15 min" } }, indent = 24, when = On("grudge.alert") },
        { "check", "grudge.map", "Show where on the map", "Enemies only: their crest and name, for 15 minutes." },
        { "check", "grudge.plates", "Skull on their nameplate", "And on their portrait when you target them." },
        { "topic", "When someone kills me" },
        { "note", "Enemies nearby names whoever killed me:", ink = true },
        { "radios", "grudge.auto", nil, { { "off", "Never" }, { "offer", "For an hour" }, { "add", "And hold a grudge" } } },
        -- test13 K1: "2 deaths" x4 didn't fit beside "after" and the end caps
        -- cut the labels; the count alone in the button, the word after it
        { "radios", "grudge.after", "after", { { 1, "1" }, { 2, "2" }, { 3, "3" }, { 5, "5" } }, tail = "deaths", min = 44,
            when = function() return cfg.grudge.auto == "add" end },
        { "note", "The hour starts again with each kill or death. A grudge lasts until you forgive it, on the Friends & Foes tab." },
    },
}

-- The minimap button keeps its own saved shape.
local SPECIAL = {
    screen = { get = function() return ns.Screen.Mode() end, set = function(v) ns.Screen.Set(v) end, def = "all" },
    minimap = { get = function() return ns.Minimap.Shown() end, set = function(v) ns.Minimap.SetShown(v) end, def = true },
}

local function Getter(path)
    if SPECIAL[path] then return SPECIAL[path].get end
    return function() return Path(cfg, path) end
end
local function Setter(path)
    if SPECIAL[path] then return SPECIAL[path].set end
    return function(v) Put(cfg, path, v) end
end
local function Default(path)
    if SPECIAL[path] then return SPECIAL[path].def end
    return Path(Defaults(), path)
end

---------------------------------------------------------------------------
-- The page (3.8.5), as docs/design/chronicle-settings.md sets it: the
-- sections on the left page (wash, chevron, bar and diamond, rule), the
-- open section's controls on an inset sheet on the right, Screenshots with
-- its own layout and a caption preview drawn by the screenshots' own code.
--
-- Every position is the spec's, in render px (Book.X/Y convert; y are
-- baselines), and the spec's tables are G below, which a test checks the
-- built page against. Rows are laid out at each render, from what the
-- client measures, so wrapping follows the real faces.
---------------------------------------------------------------------------

local Book = ns.Book
local Str, Put, Set, Wpx = Book.Str, Book.Put, Book.Set, Book.Wpx
local INK, FADED, RUBRIC, SHADOW = Book.INK, Book.FADED, Book.RUBRIC, Book.SHADOW
local GREY, HOVER = { 133, 115, 87 }, { 150, 90, 30 }

local G = {
    -- 3.8.5-test7: the left page's marks end inside Book.SAFE.L (81-502);
    -- the right page's controls sit 16 px inside the printed frame, which
    -- Book.FRAME.R holds to x 590-1003 (the mock's 576-1009 crossed the
    -- leaf's fraying), so the column is x 606-985 (the mock's 594-989)
    L0 = 96, LR = 502, CX = 299, R0 = 586, RR = 1017, RCX = 793,
    -- the page-top rule (Book.TOP, test13 A1): titles on 134, the right page's sheet from 158
    head = { y = Book.TOP.title, px = 25, orn = Book.TOP.title + 13, half = 110 },
    subline = { y = 178, px = 17 },
    -- desc 26 (was 22), 3.8.5-test7 in game (Joe's shot 210830): the game
    -- sets EB Garamond Italic ~4 px higher than Book.ASC.gari places it, so
    -- the description's ascenders touched the open section's underline;
    -- this puts them ~5 px under it in game (Claude's call)
    rows = { y = 228, step = 70, x = 112, px = 21, desc = 26, descPx = 16 },
    -- 3.9.0 (Joe, 2026-12-16: cardstock and the current look on Settings):
    -- the sections as raised cards, as the Ledger's contents, one line of
    -- description each (two were shortened to fit it: Claude's proposal)
    -- x 96-502: centred on the etched axis, 299 (style guide 6i, A1)
    cards = { x0 = 96, x1 = 502, top = 194, bottom = 650, gap = 14,   -- clear of a hovered neighbour (Book.Hover grows it 4 a side)
        well = { inset = 10, w = 48, pad = 3 }, text = 12, go = 18, room = 12,
        namePx = 16, titleShadow = { 160, 120, 70 }, descPx = 14, lh = 16, one = { -5, 13 }, two = { 21, 39 },
        pick = 0.12 },
    -- each card's printed art (Book.ARTS.emblem, or a continent's uiMapID)
    art = { news = "st_whatsnew", alerts = "st_alerts", map = "st_map", guild = "st_sharing", shots = "st_screenshots", zones = "st_zones", grudges = "st_grudges" },
    open = { x0 = 96, x1 = 502, top = 28, bottom = 32, a = 0.12, fade = 60 },
    hover = { top = 26, bottom = 32, a = 0.08 },
    chevron = { x = 100, dy = -7, w = 8, h = 12 },
    bar = { dy = 4, h = 3, a = 0.9, past = 6, diamond = 12, ddy = 5, r = 4 },
    rule = { dy = 34, a = 0.85 },
    -- 3.8.5-test7, after Joe's shot of Alerts in game (EB Garamond Italic
    -- draws ~10% wider there, so hints took more lines and Alerts ran past
    -- the frame): the frame 6 px higher, rows from 172, topics 27 and check
    -- rows 27 apart, notes 24 after (were 152, 180, 30, 29, 26). Text sizes
    -- unchanged.
    sheet = { 590, Book.TOP.body, 995, 653 },
    x0 = 606, x1 = 979, first = 180,   -- page-top rule: 22 under the sheet's top (was 26), so Alerts still fits in game faces
    topic = { px = 15, gap = 6, pad = 6, after = 25 },   -- 25 (was 27): page-top rule, the sheet 12 px lower
    check = { box = 24, label = 32, px = 17, hint = 19, hintPx = 15, lead = 16, after = 27 },
    layer = { box = 22, label = 30, px = 17, hintPx = 15, hintGap = 8, after = 25 },
    sub = { indent = 26, lift = 2, box = 18, label = 24, px = 15, hint = 17, hintPx = 15, lead = 16, after = 25, layerAfter = 23 },
    radios = { r = 8, dy = -6 },
    -- choices as plaques printed into the paper (review 2, sett.py): one
    -- width a row (the widest label + 14, at least 38), 4 apart; a label
    -- before them takes at least `col` px
    -- choices as the game's buttons (Joe, test11): one width a row (the
    -- widest label + pad), 8 apart; rise: the button's top above the
    -- label's baseline; a label before them takes at least `col` px
    plaque = { px = 13, h = 22, rise = 15, pad = 28, min = 60, gap = 8, labelPx = 15, col = 98, labelGap = 10, after = 30, clear = 3, stack = 4 },
    subPlaque = { px = 12, h = 20, rise = 14, pad = 26, min = 56, gap = 8, labelPx = 15, col = 72, labelGap = 10, after = 23 },
    pair = { second = 190 },
    slider = { pad = 6, t0 = 140, t1 = 330, dy = -7, h = 20, value = 14, valuePx = 19, after = 30 },
    note = { px = 16, lead = 17, after = 24, inkPx = 17, inkAfter = 28 },
    shots = {
        choice = 22, choicePx = 17, hint = 18, hintPx = 15, lead = 16, after = 26, plain = 30,
        preview = { gap = 15, dx = 2, w = 375, h = 114 },   -- 3.9.0: 8 px under the buttons
        ledger = { y = 628, px = 17 },
    },
}

-- The caption preview: a strip of a loading screen (client art, loaded at
-- run time; the probe found both Arathi Basin and Warsong Gulch), with the
-- real caption over it at the size it has on a screenshot. The window shows
-- what the design's crops showed: box (1000,180)-(1560,350) of a 2560x1440
-- screenshot, as shares of the screen. Claude's call: Arathi Basin, and
-- this strip of it; Joe picks in game.
local PREVIEW = {
    art = "Interface\\Glues\\LoadingScreens\\LoadScreenArathiBasin",
    coords = { 0.1, 0.9, 0.36, 0.68 },
    crop = { 1000 / 2560, 1560 / 2560, 180 / 1440, 350 / 1440 },
}

local function Caps(parent, px, col, shadow)
    return Book.Caps(parent, "morph", px, col, { ratio = 0.78, track = 0.028 * px, shadow = shadow })
end

-- A 1 px rule's texture, placed again at each layout.
local function Line(t, x0, x1, y)
    x0, x1, y = math.floor(x0), math.floor(x1), math.floor(y)
    Book.Box(t, x0, y, math.max(x0 + 0.01, x1), y + 1)
end

-- Greedy word wrap to `width` px, measured in the face.
local function Wrap(face, px, text, width)
    local lines, line = {}, nil
    for word in text:gmatch("%S+") do
        local cand = line and (line .. " " .. word) or word
        if not line or Book.Measure(face, px, cand) <= width then
            line = cand
        else
            lines[#lines + 1] = line
            line = word
        end
    end
    if line then lines[#lines + 1] = line end
    return lines
end

-- Wrapped text, one string a line: :Lay(x, y, width, lead) returns the
-- last line's baseline.
local Lines = {}
Lines.__index = Lines
local function NewLines(parent, face, px, col, text)
    return setmetatable({ parent = parent, face = face, px = px, col = col, text = text, fs = {}, n = 0 }, Lines)
end
function Lines:Lay(x, y, width, lead)
    local out = Wrap(self.face, self.px, self.text, width)
    for i, s in ipairs(out) do
        local fs = self.fs[i]
        if not fs then
            fs = Str(self.parent, self.face, self.px, self.col)
            self.fs[i] = fs
        end
        Set(fs, s)
        Put(fs, x, y + (i - 1) * lead, "l")
        fs:Show()
    end
    for i = #out + 1, #self.fs do self.fs[i]:Hide() end
    self.n = #out
    return y + (#out - 1) * lead
end
function Lines:Color(col)
    self.col = col
    for _, fs in ipairs(self.fs) do Book.Color(fs, col) end
end

-- A wash: a tinted band fading in and out over `fade` px at each end.
local Wash = {}
Wash.__index = Wash
local function NewWash(parent, col, a, fade)
    local w = setmetatable({ col = col, a = a, fade = fade, t = {} }, Wash)
    for i = 1, 3 do
        w.t[i] = parent:CreateTexture(nil, "BACKGROUND")
        w.t[i]:SetColorTexture(1, 1, 1, 1)
    end
    return w
end
function Wash:Set(x0, x1, y0, y1)
    local r, g, b = Book.RGB(self.col)
    local f = math.min(self.fade, (x1 - x0) / 2)
    self.t[1]:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, self.a))
    Book.Box(self.t[1], x0, y0, x0 + f, y1)
    self.t[2]:SetColorTexture(r, g, b, self.a)
    Book.Box(self.t[2], x0 + f, y0, x1 - f, y1)
    self.t[3]:SetGradient("HORIZONTAL", CreateColor(r, g, b, self.a), CreateColor(r, g, b, 0))
    Book.Box(self.t[3], x1 - f, y0, x1, y1)
    self.box = { x0, x1, y0, y1 }
end
function Wash:SetShown(on) for _, t in ipairs(self.t) do t:SetShown(on) end self.shown = on end

local P = { section = "alerts", panels = {}, items = {} }

local function Apply()
    if ns.Grudge then ns.Grudge.RefreshMarks() end
    if S.hud then S.hud:SetShown(cfg.hudShown and not (ns.HideWarTable and ns.HideWarTable() or S.inInstance)) end
    UpdateHUD()
    S.dirty = true
    ns.Redraw()
end

---------------------------------------------------------------------------
-- Controls: the game's templates at the spec's sizes, labels in the book's
-- faces, the whole label clickable (SetHitRectInsets; Claude's call)
---------------------------------------------------------------------------

-- size: G.check, G.layer or G.sub (with layer: the compact row)
local function NewCheck(panel, g, label, hint, inline)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetSize(g.box / 1.2, g.box / 1.2)
    cb.g = g
    cb.label = Str(panel, "friz", g.px, INK)
    Set(cb.label, label)
    if hint then cb.hint = NewLines(panel, "gari", g.hintPx, FADED, hint) end
    if inline then
        cb.inline = Str(panel, "gari", g.hintPx, FADED)
        Set(cb.inline, inline)
    end
    return cb
end

-- The box with its label's baseline at y: the box from y-size+5 to y+5.
local function PlaceCheck(cb, x, y)
    local g = cb.g
    local top = y - g.box + 5
    Book.Box(cb, x, top, x + g.box, top + g.box)
    Put(cb.label, x + g.label, y, "l", cb, x, top)
    cb:SetHitRectInsets(0, -math.max(0, g.label + Wpx(cb.label) - g.box) / 1.2, 0, 0)
    return x + g.label + Wpx(cb.label)
end

local function NewRadio(panel, g, value, text)
    local rb = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
    rb:SetSize(2 * g.r / 1.2, 2 * g.r / 1.2)
    rb.value, rb.g = value, g
    rb.text2 = Book.Bold(Str(panel, "friz", g.px, INK))
    Set(rb.text2, text)
    return rb
end

-- The dot centred 6 px above the baseline y; the label `text` px after the
-- button's left edge. Returns the label's right end.
local function PlaceRadio(rb, x, y, text)
    local r = rb.g.r
    local top = y + G.radios.dy - r
    Book.Box(rb, x, top, x + 2 * r, top + 2 * r)
    Put(rb.text2, x + text, y, "l", rb, x, top)
    rb:SetHitRectInsets(0, -math.max(0, text + Wpx(rb.text2) - 2 * r) / 1.2, 0, 0)
    return x + text + Wpx(rb.text2)
end

-- A choice: the game's red button, one per option (3.9.0, Joe, test11:
-- "tabs don't free float. That's what a button's for"; a tab only hangs from
-- the book's edge or from the edge of the table it switches, style guide
-- 6c). The chosen one is the plain red button with its gold label; the
-- others wear the game's own disabled art and grey label (Joe: "doesn't WoW
-- literally have a greyed out button design already?", like the LFG
-- window's Back) while staying enabled: hover puts the red art back, and a
-- click chooses. A disabled row is truly disabled (the template's own look).
-- A CheckButton on UIPanelButtonTemplate, so Bind drives it like a radio.
-- ns.Plaque keeps its name: the Arathi lens and My Lands' continents use it.
local CHOICE = { label = { 255, 209, 0 }, off = { 128, 128, 128 },
    up = "Interface\\Buttons\\UI-Panel-Button-Up", grey = "Interface\\Buttons\\UI-Panel-Button-Disabled" }
local function Paint(b)
    if not b.box then return end
    local on, chosen = b:IsEnabled(), b:GetChecked() and true or false
    local lit = on and (chosen or b.hovered)
    Book.Color(b.text2, lit and CHOICE.label or CHOICE.off)
    -- the template's three pieces (Left, Middle, Right): an unchosen choice
    -- wears the disabled art though it's live; a disabled one the template
    -- sets itself
    b.lookOff = on and not lit
    local L, M, R = rawget(b, "Left"), rawget(b, "Middle"), rawget(b, "Right")
    if on and type(L) == "table" and type(M) == "table" and type(R) == "table" and L.SetTexture then
        local file = lit and CHOICE.up or CHOICE.grey
        L:SetTexture(file) M:SetTexture(file) R:SetTexture(file)
    end
end

local function NewPlaque(panel, g, value, text)
    local b = CreateFrame("CheckButton", nil, panel, Book.ARTS.button.template)
    b.value, b.g, b.plaque = value, g, true
    -- the label over the button's art
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints(b)
    over:SetFrameLevel(b:GetFrameLevel() + 2)
    b.text2 = Book.Bold(Str(over, "friz", g.px, CHOICE.label, "OVERLAY"))
    Book.Shadow(b.text2)
    Set(b.text2, text)
    b.Paint = Paint
    b:SetScript("OnEnter", function(self) self.hovered = true Paint(self) if self.onEnter then self.onEnter() end end)
    b:SetScript("OnLeave", function(self) self.hovered = false Paint(self) if self.onLeave then self.onLeave() end end)
    -- the template puts its Up art back on mouse up and enable: paint again
    b:HookScript("OnMouseUp", Paint)
    b:HookScript("OnEnable", Paint)
    return b
end

-- A button w wide whose label sits on the row's baseline y (beside the
-- row's own label).
local function PlacePlaque(b, x, y, w, h)
    local top = y - b.g.rise
    Book.Box(b, x, top, x + w, top + h)
    b.at, b.box = { x + w / 2, y }, { x, top, x + w, top + h }
    Put(b.text2, x + w / 2, y, "m", b:GetParent())
    Paint(b)
    return x + w
end

-- A row of buttons from x to x1, all one width (the widest label + pad, at
-- least min; narrower only if they'd pass x1). Returns the last one's right.
local function LayPlaques(buttons, g, x, x1, y)
    local w = g.min
    for _, b in ipairs(buttons) do w = math.max(w, math.ceil(Wpx(b.text2) + g.pad)) end
    local n = #buttons
    if w * n + g.gap * (n - 1) > x1 - x then w = math.floor((x1 - x - g.gap * (n - 1)) / n) end
    for _, b in ipairs(buttons) do x = PlacePlaque(b, x, y, w, g.h) + g.gap end
    return x - g.gap
end

-- One control, bound to a saved path.
local function Bind(item, widget, path, after)
    local get, set = Getter(path), Setter(path)
    item.refresh = item.refresh or {}
    item.paths = item.paths or {}
    table.insert(item.paths, path)
    if widget.buttons then
        for _, rb in ipairs(widget.buttons) do
            rb:SetScript("OnClick", function()
                set(rb.value)
                if after then after() end
                Apply()
                P.Refresh()
            end)
        end
        table.insert(item.refresh, function(on)
            local v = get()
            for _, rb in ipairs(widget.buttons) do
                local chosen = rb.value == v
                rb:SetChecked(chosen)
                if on then rb:Enable() else rb:Disable() end
                Book.Color(rb.text2, (not on and GREY) or (chosen and RUBRIC) or INK)
                if rb.Paint then rb:Paint() end
            end
            if widget.label then Book.Color(widget.label, on and FADED or GREY) end
            if widget.tail then Book.Color(widget.tail, on and FADED or GREY) end
            if widget.hints then for _, h in pairs(widget.hints) do h:Color(on and FADED or GREY) end end
            if widget.chosen then widget.chosen(v) end
        end)
        return
    end
    widget:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        set(v)
        UISound(v and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF", 856)
        if after then after() end
        Apply()
        P.Refresh()
    end)
    table.insert(item.refresh, function(on)
        widget:SetChecked(get() and true or false)
        if on then widget:Enable() else widget:Disable() end
        Book.Color(widget.label, on and INK or GREY)
        if widget.hint then widget.hint:Color(on and FADED or GREY) end
        if widget.inline then Book.Color(widget.inline, on and FADED or GREY) end
    end)
end

---------------------------------------------------------------------------
-- Rows. Each builds its widgets once and lays them out with lay(y, first),
-- y the baseline where the row starts, returning where the next starts.
---------------------------------------------------------------------------

local x0, x1 = G.x0, G.x1

local function TopicRow(panel, item, spec)
    local g = G.topic
    -- the kit's sub-heading (Book.SubHead): Morpheus small caps 15 in
    -- rubric with its shadow, a faded hairline after it to x1
    local sub = Book.SubHead(panel, g.px)
    item.caps, item.rule = sub.caps, sub.rule
    function item.lay(y, first)
        if not first then y = y + (spec.gap or g.gap) end
        y = y + g.pad
        sub:Set(spec[2], x0, y, x1)
        item.y = y
        return y + g.after
    end
end

local function NoteRow(panel, item, spec)
    local g = G.note
    if spec.ink then
        local fs = Str(panel, "friz", g.inkPx, INK)
        Set(fs, spec[2])
        item.fs = fs
        function item.lay(y) Put(fs, x0, y, "l") item.y = y return y + g.inkAfter end
        return
    end
    local lines = NewLines(panel, "gari", g.px, FADED, spec[2])
    item.lines = lines
    function item.lay(y)
        item.y = y
        return lines:Lay(x0, y, x1 - x0, g.lead) + g.after
    end
end

local function CheckRow(panel, item, spec)
    local sub = spec.indent
    local cb = NewCheck(panel, sub and G.sub or G.check, spec[3], spec[4])
    Bind(item, cb, spec[2], spec.after)
    item.cb = cb
    function item.lay(y)
        local g, x = cb.g, x0
        if sub then x, y = x0 + G.sub.indent, y - G.sub.lift end
        PlaceCheck(cb, x, y)
        item.y = y
        if cb.hint then
            y = cb.hint:Lay(x + g.label, y + g.hint, x1 - x - g.label, g.lead)
        end
        return y + g.after
    end
end

local function LayerRow(panel, item, spec)
    local sub = spec.indent
    local key = spec[2]:match("^layers%.(.+)$")
    local label = spec[3] or C.LAYER_LABELS[key or ""] or spec[2]
    local cb = NewCheck(panel, sub and G.sub or G.layer, label, nil, spec[4])
    Bind(item, cb, spec[2], spec.after)
    item.cb = cb
    function item.lay(y)
        local x = x0
        if sub then x, y = x0 + G.sub.indent, y - G.sub.lift end
        local right = PlaceCheck(cb, x, y)
        if cb.inline then Put(cb.inline, right + G.layer.hintGap, y, "l") end
        item.y = y
        return y + (sub and G.sub.layerAfter or G.layer.after)
    end
end

local function PairRow(panel, item, spec)
    local a = NewCheck(panel, G.check, spec[2][2])
    local b = NewCheck(panel, G.check, spec[3][2])
    Bind(item, a, spec[2][1], spec.after)
    Bind(item, b, spec[3][1], spec.after)
    item.cbs = { a, b }
    function item.lay(y)
        PlaceCheck(a, x0, y)
        PlaceCheck(b, x0 + G.pair.second, y)
        item.y = y
        return y + G.check.after
    end
end

local function RadiosRow(panel, item, spec)
    local sub = spec.indent
    local g = sub and G.subPlaque or G.plaque
    local grp = { buttons = {} }
    if spec[3] then grp.label = Str(panel, "gari", g.labelPx, FADED) Set(grp.label, spec[3]) end
    for i, opt in ipairs(spec[4]) do grp.buttons[i] = NewPlaque(panel, g, opt[1], opt[2]) end
    -- tail: a word after the buttons ("deaths"), in the row label's face
    if spec.tail then grp.tail = Str(panel, "gari", g.labelPx, FADED) Set(grp.tail, spec.tail) end
    Bind(item, grp, spec[2], spec.after)
    item.grp = grp
    function item.lay(y)
        local x = sub and x0 + G.sub.indent or x0
        if grp.label then
            Put(grp.label, x, y, "l")
            -- a row that reads as one phrase ("after [1] [2] [3] [5] deaths")
            -- keeps the buttons close to its words, not on the column
            x = x + (grp.tail and Wpx(grp.label) + g.labelGap or math.max(g.col, Wpx(grp.label) + g.labelGap))
        end
        local right = x1
        if grp.tail then right = x1 - Wpx(grp.tail) - g.labelGap end
        local r = LayPlaques(grp.buttons, spec.min and setmetatable({ min = spec.min }, { __index = g }) or g, x, right, y)
        if grp.tail then Put(grp.tail, r + g.labelGap, y, "l") end
        item.y = y
        return y + g.after
    end
end

-- "Map icon size": a slider (25%-200%, steps of 5), or -/+ buttons where
-- the client has no slider template. Changes show at once on an open map.
local function IconsRow(panel, item)
    local g = G.slider
    local label = Str(panel, "friz", 17, INK)
    Set(label, "Map icon size")
    local value = Book.Bold(Str(panel, "garb", g.valuePx, RUBRIC))
    item.label, item.value = label, value
    local function Show(v, fromUser)
        v = math.max(25, math.min(200, math.floor(v / 5 + 0.5) * 5))
        Set(value, ("%d%%"):format(v))
        if fromUser then
            cfg.iconScale = v
            if ns.RescalePins then ns.RescalePins() end
        end
    end
    local ok, sl = pcall(CreateFrame, "Slider", "WarpathIconSize", panel, "OptionsSliderTemplate")
    -- a client without the template still makes a bare, invisible slider: check for its thumb
    if ok and sl and not (sl.GetThumbTexture and sl:GetThumbTexture()) then sl:Hide() sl = nil end
    local set, minus, plus
    if ok and sl then
        sl:SetMinMaxValues(25, 200)
        sl:SetValueStep(5)
        if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
        for _, part in ipairs({ "Low", "High", "Text" }) do
            local fs = _G["WarpathIconSize" .. part] or sl[part]
            if fs then fs:SetText("") end
        end
        local loading
        sl:SetScript("OnValueChanged", function(_, v) Show(v, not loading) end)
        function set(v) loading = true sl:SetValue(v) Show(v) loading = false end
        item.slider = sl
    else
        minus = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        minus:SetText("-")
        plus = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        plus:SetText("+")
        minus:SetScript("OnClick", function() Show((cfg.iconScale or 100) - 10, true) end)
        plus:SetScript("OnClick", function() Show((cfg.iconScale or 100) + 10, true) end)
        function set(v) Show(v) end
    end
    item.refresh = { function() set(cfg.iconScale or 100) end }
    item.paths = { "iconScale" }
    function item.lay(y)
        y = y + g.pad
        Put(label, x0, y, "l")
        local t0, t1, mid = x0 + g.t0, x0 + g.t1, y + g.dy
        if sl then
            Book.Box(sl, t0, mid - g.h / 2, t1, mid + g.h / 2)
        else
            Book.Box(minus, t0, mid - 12, t0 + 31, mid + 12)
            Book.Box(plus, t0 + 36, mid - 12, t0 + 67, mid + 12)
            t1 = t0 + 67
        end
        Put(value, t1 + g.value, y, "l")
        item.y = y
        return y + g.after
    end
end

---------------------------------------------------------------------------
-- Screenshots: stacked choices, the caption names over one large preview,
-- and the pictures-taken line
---------------------------------------------------------------------------

local function StackedRow(panel, item, spec)
    -- 3.9.0 (test13): the game's radio art read backwards in game (the
    -- chosen one a gold ring, the other a dark dot), so these are the page's
    -- choice buttons, as every other choice in Settings, with the notable
    -- kinds spelled out under them
    local g = G.shots
    local grp = { buttons = {}, hints = {} }
    for i, opt in ipairs(spec[3]) do
        grp.buttons[i] = NewPlaque(panel, G.plaque, opt[1], opt[2])
        if opt[3] then grp.hints[i] = NewLines(panel, "gari", g.hintPx, FADED, opt[3]) end
    end
    Bind(item, grp, spec[2], spec.after)
    item.grp = grp
    function item.lay(y)
        item.y = y
        LayPlaques(grp.buttons, G.plaque, x0, x1, y)
        y = y + g.hint + 6
        for i in ipairs(grp.buttons) do
            local h = grp.hints[i]
            if h then y = h:Lay(x0, y, x1 - x0, g.lead) + g.after - 6 end
        end
        return y
    end
end

-- The kill the preview shows: what /warpath shot test pictures.
local function SampleKill()
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local zone = mapID and not ns.Secret(mapID) and ns.MapName(mapID) or ""
    return { name = ns.myName or UnitName("player"), class = select(2, UnitClass("player")), zone = zone,
        times = 4, streak = 3, when = time() }
end

local function CaptionsRow(panel, item, spec)
    local g = G.shots
    -- the names as plaques (review 2); hovering one shows its caption
    local grp = { buttons = {} }
    for i, opt in ipairs(spec[3]) do grp.buttons[i] = NewPlaque(panel, G.plaque, opt[1], opt[2]) end
    -- the preview: client art, and the caption the screenshots draw
    local pv = CreateFrame("Frame", nil, panel)
    if pv.SetClipsChildren then pv:SetClipsChildren(true) end
    pv.art = pv:CreateTexture(nil, "BACKGROUND")
    pv.art:SetAllPoints()
    pv.art:SetTexture(PREVIEW.art)
    pv.art:SetTexCoord(unpack(PREVIEW.coords))
    pv.edge = {}
    for i = 1, 4 do pv.edge[i] = Book.Solid(panel, "ARTWORK", INK, 1) end
    pv.holder = CreateFrame("Frame", nil, pv)
    pv.holder:SetSize(1, 1)
    item.preview, item.grp = pv, grp
    local chosen, hovered
    local function Show(kind)
        pv.kind = kind
        local cards = pv.holder.warpathCards or {}
        for _, f in pairs(cards) do f:Hide() end
        if kind ~= "text" and kind ~= "strip" then return end
        local W, H = UIParent:GetWidth(), UIParent:GetHeight()
        local crop = PREVIEW.crop
        local scale = (g.preview.w / 1.2) / ((crop[2] - crop[1]) * W)
        local down = (-ns.CardTop() - crop[3] * H) * scale
        pv.holder:ClearAllPoints()
        pv.holder:SetPoint("TOP", pv, "TOP", 0, -down)
        local k = SampleKill()
        pv.card = (kind == "text" and ns.KillCard.Text or ns.KillCard.Strip)(k, pv.holder, scale)
    end
    P.ShowPreview = Show
    for _, rb in ipairs(grp.buttons) do
        function rb.onEnter()
            hovered = rb.value
            Show(rb.value)
        end
        function rb.onLeave()
            hovered = nil
            Show(chosen)
        end
    end
    function grp.chosen(v)
        chosen = v
        if not hovered then Show(v) end
    end
    Bind(item, grp, spec[2], spec.after)
    function item.lay(y)
        item.y = y
        LayPlaques(grp.buttons, G.plaque, x0, x1, y)
        local p = g.preview
        local top, left = y + p.gap, x0 + p.dx
        Book.Box(pv, left, top, left + p.w, top + p.h)
        -- a 1 px ink edge just outside the picture
        Book.Box(pv.edge[1], left - 1, top - 1, left + p.w + 1, top)
        Book.Box(pv.edge[2], left - 1, top + p.h, left + p.w + 1, top + p.h + 1)
        Book.Box(pv.edge[3], left - 1, top - 1, left, top + p.h + 1)
        Book.Box(pv.edge[4], left + p.w, top - 1, left + p.w + 1, top + p.h + 1)
        Show(hovered or chosen)
        return top + p.h
    end
end

local function LedgerRow(panel, item, spec)
    local r = Book.Reckon(panel, G.shots.ledger.px)
    item.reckon = r
    function item.lay(y)
        r:Set(spec[2], tostring(gdb and gdb.shotCount or 0), x0, x1, G.shots.ledger.y)
        return y
    end
end

-- A push button under the section ("Open my allies"), the game's red
-- button at spec.y (default near the frame's foot); it doesn't move what's above.
local function ButtonRow(panel, item, spec)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetScript("OnClick", function() if spec[3] then spec[3]() end end)
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints(b)
    over:SetFrameLevel(b:GetFrameLevel() + 2)
    local label = Str(over, "friz", 15, { 255, 209, 0 })
    Book.Shadow(label)
    Set(label, spec[2])
    item.button = b
    function item.lay(y)
        local w, h, top, cx = 170, 26, spec.y or 612, 793
        Book.Box(b, cx - w / 2, top, cx + w / 2, top + h)
        Put(label, cx, top + h / 2 + 5, "m", panel)
        item.y = top
        return y
    end
end

local ROWS = { button = ButtonRow, topic = TopicRow, note = NoteRow, check = CheckRow, layer = LayerRow, pair = PairRow,
    radios = RadiosRow, icons = IconsRow, stacked = StackedRow, captions = CaptionsRow, ledger = LedgerRow }

local function BuildSection(R, key)
    local panel = CreateFrame("Frame", nil, R)
    panel:SetAllPoints(R)
    local items = {}
    for i, spec in ipairs(SPEC[key]) do
        local item = { spec = spec }
        ROWS[spec[1]](panel, item, spec)
        items[i] = item
    end
    P.panels[key], P.items[key] = panel, items
end

-- Lay a section out; returns where its content ends (the next row's y).
local function Lay(key)
    local y = G.first
    local items = P.items[key] or {}
    for i, item in ipairs(items) do
        y = item.lay(y, i == 1)
        -- a row of plaques before a main check row: 3 px more, so the 24 px
        -- box clears the plaques' foot (Claude's call; sett.py's 23 was set
        -- before layer rows, whose box is 22)
        local nxt = items[i + 1]
        if item.spec[1] == "radios" and nxt and (nxt.spec[1] == "check" or nxt.spec[1] == "pair") then
            y = y + G.plaque.clear
        end
        -- two rows of buttons: 12 px between them, not 8 (test13 K1: "Offer
        -- a grudge" nearly met the row under it)
        if item.spec[1] == "radios" and nxt and nxt.spec[1] == "radios" then y = y + G.plaque.stack end
    end
    P.panels[key].bottom = y
    return y
end

function P.Refresh()
    for _, item in ipairs(P.items[P.section] or {}) do
        local when = item.spec.when
        local on = not when or (when() and true or false)
        for _, fn in ipairs(item.refresh or {}) do fn(on) end
    end
end

local function Restore()
    for _, item in ipairs(P.items[P.section] or {}) do
        for _, path in ipairs(item.paths or {}) do
            local d = Default(path)
            if d ~= nil then Setter(path)(d) end
        end
        if item.spec.after then item.spec.after() end
    end
    if ns.RescalePins then ns.RescalePins() end
    Apply()
    P.Refresh()
end
P.Restore = Restore

local function SectionName(key)
    for _, s in ipairs(SECTIONS) do if s[1] == key then return s[2] end end
end

---------------------------------------------------------------------------
-- The left page: the sections
---------------------------------------------------------------------------

-- The open section's chevron: a rubric triangle pointing right, 8 x 12,
-- from 1 px rows.
local function Chevron(parent)
    local c = { rows = {} }
    local g = G.chevron
    for j = 1, g.h do c.rows[j] = Book.Solid(parent, "ARTWORK", RUBRIC, 1) end
    function c.Place(cx, cy)
        for j = 0, g.h - 1 do
            local dy = (j + 0.5) - g.h / 2
            local w = g.w * (1 - math.abs(dy) / (g.h / 2))
            Book.Box(c.rows[j + 1], cx - 3, cy - g.h / 2 + j, cx - 3 + w, cy - g.h / 2 + j + 1)
        end
    end
    function c.SetShown(on) for _, t in ipairs(c.rows) do t:SetShown(on) end end
    return c
end

-- A section's card (3.9.0): the Ledger contents' card, smaller. Under it
-- the raised stock and the printed double rule; a well with the section's
-- printed art; the name in bold Friz, the description in italic (one line,
-- or two); a rubric ">" where it opens. The open section's card carries a
-- rubric wash and its name in rubric; a hovered card is Book.Hover.Card. Too
-- short for the printed double rule (Book.Frame needs 80 px).
local LayRow
local function Fit(aw, ah, x0, y0, x1, y1)
    local k = math.min((x1 - x0) / aw, (y1 - y0) / ah)
    local w, h = aw * k, ah * k
    local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2
end

local function SectionRow(L, i, sec)
    local g = G.cards
    local under = CreateFrame("Frame", nil, L)
    under:SetAllPoints(L)
    under:SetFrameLevel(math.max(0, L:GetFrameLevel() - 1))
    local art = CreateFrame("Frame", nil, L)
    art:SetAllPoints(L)
    local row = { key = sec[1], go = sec.go, i = i, card = Book.Raised(under, "card"), art = art,
        well = Book.Solid(L, "BORDER", FADED, 0.1), mod = Book.Tex(art, "ARTWORK", 1), add = Book.Tex(art, "ARTWORK", 2), gilt = Book.Tex(art, "ARTWORK", 3),
        maps = {},
        name = Book.Bold(Str(L, "friz", g.namePx, INK)),
        desc = NewLines(L, "gari", g.descPx, FADED, sec[3]), arrow = Book.Bold(Str(L, "friz", 16, RUBRIC)),
        open = Book.Solid(L, "BORDER", RUBRIC, g.pick) }
    -- the title's weight from the client's own font shadow: one string, so it can't double
    -- (Joe 00:20Z Dec 18, after the faux bold went)
    Book.Shadow(row.name, g.titleShadow)
    Set(row.name, sec[2]) Set(row.arrow, ">")
    row.button = CreateFrame("Button", nil, L)
    row.button:SetScript("OnClick", function()
        if row.go then
            if ns.Chron and ns.Chron.Go then ns.Chron.Go(row.go) end
        elseif P.section ~= row.key then
            P.section = row.key
            Book.Sound("pick")
            P.Render()
        end
    end)
    -- the open section doesn't answer: its name stays red, its keyline lit
    Book.Hover.Card(row.button, row, { rim = L, name = row.name, on = function() return row.key ~= P.section end,
        ink = function() return row.key == P.section and RUBRIC or INK end,
        also = function(k)
            local a = row.key == P.section and 1 or k
            row.gilt:SetShown(row.plaque and a > 0 or false)
            row.gilt:SetAlpha(a)
        end })
    return row
end

-- The card's art in its well: a printed emblem, or a printed continent.
-- 3.9.0: Settings' own print emblems (stylist), 96 px in a 128 px file
-- each, page x MOD + ADD, like the Dungeons tab's
for _, key in ipairs({ "whatsnew", "alerts", "map", "sharing", "screenshots", "zones", "grudges" }) do
    local f = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\st-" .. key .. "-"
    local function P(k) return { file = f .. k, sw = 128, sh = 128, x = 0, y = 0, w = 96, h = 96 } end
    Book.ARTS.emblem["st_" .. key] = { mod = P("mod"), add = P("add"), plaque = true }
end
-- 3.10 (concept A): the plaque's thin gilt keyline, lit on the open and the hovered card
local GILT = { file = "Interface\\AddOns\\" .. ADDON .. "\\Art\\book\\st-gilt", sw = 128, sh = 128, x = 0, y = 0, w = 96, h = 96 }

local function CardArt(row, x0, y0, x1, y1)
    local a = G.art[row.key]
    row.mod:Hide() row.add:Hide() row.gilt:Hide()
    row.well:Show()
    for _, t in ipairs(row.maps) do t:Hide() end
    if type(a) == "string" then
        local E = Book.ARTS.emblem[a]
        -- a plaque is its own well: no inset, no square behind it
        local k = E.plaque and 0 or 2
        local a0, b0, a1, b1 = Fit(E.mod.w, E.mod.h, x0 + k, y0 + k, x1 - k, y1 - k)
        for key, t in pairs({ mod = row.mod, add = row.add }) do
            Book.Sub(t, E[key])
            t:SetBlendMode(key == "mod" and "MOD" or "ADD")
            Book.Box(t, a0, b0, a1, b1)
            t:Show()
        end
        if E.plaque then
            row.well:Hide()
            row.plaque = true
            Book.Sub(row.gilt, GILT)
            row.gilt:SetBlendMode("BLEND")
            Book.Box(row.gilt, a0, b0, a1, b1)
        end
    elseif a then
        local function Get(i, blend)
            local t = row.maps[i]
            if not t then t = row.art:CreateTexture(nil, "ARTWORK", nil, 1) row.maps[i] = t end
            t:SetBlendMode(blend)
            t:SetDesaturated(false)
            t:SetVertexColor(1, 1, 1, 1)
            t:SetAlpha(1)
            t:Show()
            return t
        end
        local crop = { 0.12, 0.05, 0.88, 0.95 }
        local a0, b0, a1, b1 = Fit((crop[3] - crop[1]) * 1002, (crop[4] - crop[2]) * 668, x0 + 2, y0 + 2, x1 - 2, y1 - 2)
        Book.WorldPrint(Get, 1, crop, a0, b0, a1 - a0, b1 - b0, row.art, { map = a, frac = true })
    end
end

function LayRow(row)
    local g = G.cards
    local h = math.floor((g.bottom - g.top - g.gap * (#SECTIONS - 1)) / #SECTIONS)
    local x0, y0 = g.x0, g.top + (row.i - 1) * (h + g.gap)
    local x1, y1 = g.x1, y0 + h
    local on = row.key == P.section
    row.rect = { x0, y0, x1, y1 }
    Book.Box(row.open, x0 + 4, y0 + 4, x1 - 4, y1 - 4)
    row.open:SetShown(on)
    local w = g.well
    local wx0, wy0, wx1, wy1 = x0 + w.inset, y0 + w.pad, x0 + w.inset + w.w, y1 - w.pad
    Book.Box(row.well, wx0, wy0, wx1, wy1)
    CardArt(row, wx0, wy0, wx1, wy1)
    local tx = wx1 + g.text
    local room = x1 - g.go - g.room - tx
    local lines = #Wrap("gari", g.descPx, row.desc.text, room)
    local at = lines > 1 and { y0 + g.two[1], y0 + g.two[2] } or { (y0 + y1) / 2 + g.one[1], (y0 + y1) / 2 + g.one[2] }
    Put(row.name, tx, at[1], "l")
    row.desc:Lay(tx, at[2], room, g.lh)
    local opens = true   -- the chosen card keeps its ">" too, so the column holds (art director)
    Put(row.arrow, x1 - g.go, (y0 + y1) / 2 + 6, "r")
    row.arrow:SetShown(opens)
    Book.Box(row.button, x0, y0, x1, y1)
    Book.Hover.Refresh(row.button)
end

-- Restore defaults: the footer row's button on the left page (Book.Footer),
-- the game's red button, asking first.
local function RestoreButton(foot)
    return foot:Button("Restore defaults", function()
        if StaticPopupDialogs and not StaticPopupDialogs.WARPATH_RESTORE then
            StaticPopupDialogs.WARPATH_RESTORE = {
                text = "Put the %s settings back to their defaults?",
                button1 = OKAY or "Okay", button2 = CANCEL or "Cancel",
                OnAccept = function() P.Restore() end,
                timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
            }
        end
        StaticPopup_Show("WARPATH_RESTORE", SectionName(P.section))
    end, "left")
end

-- Called by the chronicle when it builds its pages. L, R: the settings'
-- frames for the left and right pages, each covering the whole book (its
-- top-left is the book's, as Book.X/Y expect).
local function Build(L, R)
    P.L, P.R = L, R
    P.title = Book.GiltTitle(L, G.head.px, 0.78, 0.028 * G.head.px)    -- the tab's opener: gold leaf (6k)
    Book.Ornament(L, G.CX, G.head.orn, G.head.half)
    P.subline = Str(L, "gari", G.subline.px, FADED)
    Set(P.subline, "Shared by all your characters. Changes apply at once.")
    P.rows = {}
    for i, sec in ipairs(SECTIONS) do P.rows[i] = SectionRow(L, i, sec) end
    -- the footer row: Restore defaults on the left, the help note on the right
    P.foot = Book.Footer(L)
    P.restore = RestoreButton(P.foot)
    P.help = P.foot:Count("/warpath help lists every command")

    P.head = Caps(R, G.head.px, RUBRIC, SHADOW)
    Book.Ornament(R, G.RCX, G.head.orn, G.head.half)
    local s = G.sheet
    P.sheet = Book.Sheet(R, s, { s[1] + 2, s[2] + 2, s[3] - 1, s[4] - 1 }, { s[3] - 8, s[2] + 10, s[4] - 10 })
    P.sheet:SetContent(0)   -- nothing scrolls here: no bar
    for _, sec in ipairs(SECTIONS) do if not sec.go then BuildSection(R, sec[1]) end end
end

function P.Render()
    if not P.rows then return end
    P.title:Set("Settings", G.CX, G.head.y)
    Put(P.subline, G.CX, G.subline.y, "m")
    for _, row in ipairs(P.rows) do LayRow(row) end
    P.head:Set(SectionName(P.section) or "", G.RCX, G.head.y, "m")
    for key, panel in pairs(P.panels) do panel:SetShown(key == P.section) end
    P.Refresh()
    Lay(P.section)
    P.foot:Count("/warpath help lists every command")
    P.foot:Lay()
end

-- The settings, open on a section ("alerts", "map", ..., or an old tab number).
function ShowSetup(_, section)
    if type(section) == "number" then section = OLD_TABS[section] end
    if section and SPEC[section] then P.section = section end
    ns.Chronicle.Open(false, "settings")
end

-- The plaques, for other pages' choice rows (the Battlegrounds tab's lens,
-- 3.9.0): New(panel, g, value, text), Place(b, x, y, w, h), Lay(buttons, g,
-- x, x1, y); b:SetChecked(on) then b:Paint(b) to redraw.
ns.Plaque = { New = NewPlaque, Place = PlacePlaque, Lay = LayPlaques, G = G.plaque }

ns.Settings = { Build = Build, Render = function() P.Render() end, Refresh = function() P.Refresh() end,
    Restore = function() P.Restore() end, Sections = SECTIONS, GEOMETRY = G, PREVIEW = PREVIEW,
    Open = function(key) if SPEC[key] then P.section = key end end,
    -- the Settings bookmark: the first section with its own page (What's
    -- New turns to the Warpath page instead)
    First = function()
        for _, s in ipairs(SECTIONS) do
            if SPEC[s[1]] and not s.go then P.section = s[1] return end
        end
    end,
    -- where a section's content ends (render px; the sheet's foot is 650)
    Bottom = function(key) return P.items[key] and Lay(key) end,
    Frames = function() return P end,
    -- for tests: whether the open section's row bound to path is live (not greyed)
    Enabled = function(path)
        for _, item in ipairs(P.items[P.section] or {}) do
            for _, p in ipairs(item.paths or {}) do
                if p == path then return not item.spec.when or (item.spec.when() and true or false) end
            end
        end
    end }

-- Once per account per release (every release since 3.8.1; before, only
-- feature releases): Welcome Back on the Warpath tab, shown behind the closed
-- cover on the reader's own next open (3.10; until then it opened itself at
-- login). Closing the book marks the release seen. Not for going back to an
-- older one.
function MaybeShowSetup()
    if gdb.seenVersion == VERSION then return end
    if gdb.seenVersion and not Older(gdb.seenVersion, VERSION) then return end
    S.setupWaiting = false
    -- 3.10 (Joe, 2026-12-17): nothing opens by itself at login any more. The
    -- reader's own next open shows the closed cover, then Welcome Back
    -- (Chronicle.Open); closing the book marks the release seen.
    if not gdb.newsWaiting then gdb.newsWaiting = { since = gdb.seenVersion } end
end

end

-- The options window is gone (3.8.3): the settings are a page of the book.
function ns.HideSetup() end
function ns.SetupShown() return ns.Chronicle.Shown() == "settings" end

ns.MaybeShowSetup = MaybeShowSetup
ns.ShowSetup = ShowSetup
