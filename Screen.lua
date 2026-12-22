-- Warpath: Screen
-- 3.10.6 (Joe, 2026-12-22: "a first time setup indicating if they want HUD at
-- all"; "not basically just ditch mugs for those players"; "Build it all."):
-- how much Warpath keeps on screen, and what kind of realm this is.
--
--  * Ruleset(): "pvp" or "pve", from the game's own rules (Normal, RP and
--    Hardcore realms are "pve"); nil when the client doesn't say.
--  * PveTable(): the war table counts quests and creatures instead of kills
--    and deaths. By the realm, unless its right-click menu was used
--    (db.tableKind, per character).
--  * Three choices, each a set of the switches Settings already has:
--      all    the war table, and the panels in dungeons, raids and battlegrounds
--      small  a mug counter in the open world (cfg.mugStay), and the panels
--      none   nothing stays up; a mug still pops up, then goes
--  * The card that asks: once, on a new install (gdb.setup == "due"), before
--    the war table tour. /warpath screen shows it again.
local ADDON, ns = ...
local S = ns.S

local Sc = {}
ns.Screen = Sc

local db, gdb, cfg
ns.OnBind(function() db, gdb, cfg = ns.db, ns.gdb, ns.cfg end)

---------------------------------------------------------------------------
-- The realm
---------------------------------------------------------------------------
function Sc.Ruleset()
    local rules, E = C_GameRules, Enum and Enum.GameRule
    if not (rules and rules.IsGameRuleActive and E and E.PvPRuleset) then return nil end
    local ok, pvp = pcall(rules.IsGameRuleActive, E.PvPRuleset)
    if not ok or type(pvp) ~= "boolean" then return nil end
    return pvp and "pvp" or "pve"
end

function Sc.PveTable()
    local kind = db and db.tableKind or Sc.Ruleset()
    return kind == "pve"
end

-- kind: "pvp" or "pve"; the realm's own kind is saved as nothing.
function Sc.SetTable(kind)
    if not db then return end
    db.tableKind = kind ~= (Sc.Ruleset() or "pvp") and kind or nil
    if ns.UpdateHUD then ns.UpdateHUD() end
    if ns.Boxes then ns.Boxes.Relayout() end
end

---------------------------------------------------------------------------
-- The three choices
---------------------------------------------------------------------------
local PANELS = { "dgHud", "raidHud", "bgHud" }
-- "none" turns these off too, and remembers what they were (cfg.screenWas)
local QUIET = { announce = false, zoneText = false, dgRolls = "off", raidRolls = "off", worldRolls = "off", askBox = false }

-- Which choice the switches make now; nil: a mix of your own.
function Sc.Mode()
    if not cfg then return nil end
    local on, off = true, true
    for _, k in ipairs(PANELS) do
        if cfg[k] == false then on = false else off = false end
    end
    if cfg.hudShown then return on and "all" or nil end
    if cfg.mugStay then return on and "small" or nil end
    return off and cfg.announce == false and cfg.askBox == false and "none" or nil
end

function Sc.Set(mode)
    if not cfg or not (mode == "all" or mode == "small" or mode == "none") then return false end
    cfg.hudShown = mode == "all"
    cfg.mugStay = mode == "small"
    for _, k in ipairs(PANELS) do cfg[k] = mode ~= "none" end
    if mode == "none" then
        if type(cfg.screenWas) ~= "table" then
            local was = {}
            for k in pairs(QUIET) do was[k] = cfg[k] end
            cfg.screenWas = was
        end
        for k, v in pairs(QUIET) do cfg[k] = v end
    elseif type(cfg.screenWas) == "table" then
        for k in pairs(QUIET) do cfg[k] = cfg.screenWas[k] end
        cfg.screenWas = nil
    end
    Sc.Apply()
    return true
end

function Sc.Apply()
    if S.hud then S.hud:SetShown(cfg.hudShown and not (ns.HideWarTable and ns.HideWarTable() or S.inInstance) or false) end
    if ns.HudBattle and ns.HudBattle.Relayout then ns.HudBattle.Relayout() end
    if ns.UpdateHUD then ns.UpdateHUD() end
    if ns.Boxes then ns.Boxes.Relayout() end
end

-- An ally request waits on the Allies page while nothing is meant to show.
function Sc.HoldsAsks()
    return cfg and cfg.askBox == false and not (ns.ActiveHUD and ns.ActiveHUD()) or false
end

---------------------------------------------------------------------------
-- The card
---------------------------------------------------------------------------
Sc.CHOICES = {
    { "all", "Everything", "The war table out in the world. Panels", "in dungeons, raids and battlegrounds." },
    { "small", "Keep it small", "Just a mug counter out in the world. Panels", "in dungeons, raids and battlegrounds." },
    { "none", "Nothing", "Only mugs pop up, then go away again.", "The rest is in the book and on the map." },
}
local LINE = {
    all = "The war table is up.",
    small = "Your mug counter is up.",
    none = "Your screen stays clear.",
}

local card
local PAD, GAP, BTN_W, ROW = 16, 14, 136, 50

local function Create()
    card = CreateFrame("Frame", "WarpathScreenCard", UIParent, "BackdropTemplate")
    card:SetFrameStrata("DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    card:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    card:SetBackdropColor(0.05, 0.03, 0.02, 0.94)
    card:SetBackdropBorderColor(1, 0.82, 0, 1)
    card.texts, card.btn = {}, {}
    local function Text(font, x, y, s, grey)
        local t = card:CreateFontString(nil, "ARTWORK", font)
        t:SetPoint("TOPLEFT", x, y)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        t:SetText(s)
        if grey then t:SetTextColor(0.63, 0.63, 0.63) end
        card.texts[#card.texts + 1] = { t, x }
        return t
    end
    Text("GameFontNormalLarge", PAD, -16, "How much do you want on screen?")
    Text("GameFontHighlight", PAD, -40, "Warpath records your play either way.")
    for i, c in ipairs(Sc.CHOICES) do
        local y = -70 - (i - 1) * ROW
        local b = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
        b:SetSize(BTN_W, 24)
        b:SetPoint("TOPLEFT", PAD, y)
        b:SetText(c[2])
        b:SetScript("OnClick", function() Sc.Choose(c[1]) end)
        card.btn[c[1]] = b
        Text("GameFontHighlightSmall", PAD + BTN_W + GAP, y + 1, c[3])
        Text("GameFontHighlightSmall", PAD + BTN_W + GAP, y - 13, c[4])
    end
    Text("GameFontHighlightSmall", PAD, -70 - #Sc.CHOICES * ROW + 6, "You can change this any time in Settings.", true)
    card:SetHeight(70 + #Sc.CHOICES * ROW + 18)
    card:Hide()
end

-- As wide as its words measure: the game's fonts run wider than a mock's.
local function Fit()
    local w = 0
    for _, t in ipairs(card.texts) do w = math.max(w, t[2] + (t[1]:GetStringWidth() or 0)) end
    card:SetWidth(math.ceil(w) + PAD + 12)
end

function Sc.Due() return type(gdb) == "table" and gdb.setup == "due" and (not ns.Tour or ns.Tour.AUTO) end
function Sc.Shown() return card ~= nil and card:IsShown() end

function Sc.Show()
    if not card then Create() end
    Fit()
    card:Show()
end

-- A fight, a dungeon or a death: put away. It's still due, so it comes back.
function Sc.Hide() if card then card:Hide() end end

function Sc.Choose(mode)
    if not Sc.Set(mode) then return end
    Sc.Hide()
    local first = gdb and gdb.setup == "due"
    if gdb then gdb.setup = { at = time(), seen = ns.VERSION, how = mode } end
    if mode ~= "all" and gdb and gdb.tour == nil then
        -- the tour walks round the war table: nothing to show them (/warpath tour still plays it)
        gdb.tour = { seen = ns.VERSION, at = time(), how = "screen" }
    end
    ns.Print(LINE[mode] .. (first and " Warpath's button on the minimap opens your book." or "")
        .. " Change it any time with |cffffd100/warpath screen|r.")
    if ns.Tour then ns.Tour.Maybe() end
end
