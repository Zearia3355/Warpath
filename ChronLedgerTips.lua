local ADDON, ns = ...
local Book, LG = ns.Book, ns.ChronLedger

---------------------------------------------------------------------------
-- The Ledger's shared tooltips (visual-language.md 8b): a count with its
-- share, a class, a land. What only one page has stays in that page's file.
---------------------------------------------------------------------------
local T = Book.Tip

function LG.Percent(share)
    local p = share * 100
    return p > 0 and p < 1 and "under 1%" or math.floor(p + 0.5) .. "%"
end

-- A bar or a figure that counts something: its name, a note (or nil), the
-- count in gold, and what share of the whole it is.
function LG.CountTip(title, note, label, n, total, share, c)
    T.Title(title)
    if note then T.Note(note, true) end
    T.Rule()
    T.Fig(label, LG.Comma(n or 0), c or T.HEAD)
    if (total or 0) > 0 and (n or 0) > 0 then T.Bar(share, n / total, LG.Percent(n / total)) end
end

-- A class, the same in both tables of the Classes page.
function LG.ClassTip(title, class, s, ctx)
    local slain, slew, ks, ds = s.slain or {}, s.slew or {}, 0, 0
    for _, n in pairs(slain) do ks = ks + n end
    for _, n in pairs(slew) do ds = ds + n end
    local k, d = slain[class] or 0, slew[class] or 0
    local one = not (ctx.account or ctx.circle)
    T.Title(title, class ~= "unknown" and ns.ClassColor and { ns.ClassColor(class) } or nil)
    if class == "unknown" then T.Note("The game hid their class.") end
    T.Rule()
    T.Fig(one and "You slew them" or "Slain", T.Times(k), T.HEAD)
    if k > 0 then T.Bar(one and "Share of your kills" or "Share of the kills", k / ks, LG.Percent(k / ks)) end
    T.Fig(one and "They slew you" or "Fell to them", d > 0 and T.Times(d) or "never", d > 0 and T.DEATH or nil)
    if d > 0 then T.Bar(one and "Share of your deaths" or "Share of the deaths", d / ds, LG.Percent(d / ds), nil, nil, T.DEATH) end
end

-- A land. l: Ledger's land; o.s: the page's stats; o.travel: your roads
-- first (My Travels); o.own: this character's own page, so the atlas knows
-- it; o.hint.
function LG.LandTip(id, l, o)
    local Atlas = ns.Atlas
    T.Title(ns.MapName(id) or "?")
    if not l then T.Note("Not visited yet.") return end
    T.Rule()
    local function War()
        local k, d = l.kills or 0, l.deaths or 0
        if k + d == 0 then T.Note("No blood spilled here.") return end
        local all = 0
        for _, e in pairs(o.s and o.s.lands or {}) do all = all + (e.kills or 0) end
        T.Fig("Slain", LG.Comma(k), not o.travel and T.HEAD or nil)
        if k > 0 and all > k then T.Bar("Share of the kills", k / all, LG.Percent(k / all)) end
        T.Fig(o.own and "You fell" or "Fallen", d > 0 and T.Times(d) or "never", d > 0 and T.DEATH or nil)
        if (l.best or 0) > 1 then T.Fig("Best streak", l.best) end
    end
    local function Road()
        local miles, spent, days, runs = Atlas.Miles(id), Atlas.Time(Atlas.Secs(id)), Atlas.Days(id), Atlas.Runs(id)
        T.Fig("Miles travelled", LG.Comma(miles), o.travel and T.HEAD or nil)
        -- miles from before the time was kept: say from when it counts
        local from = Atlas.From()
        T.Fig(from and "Time since " .. LG.Since(from) or "Time here", spent or "none yet")
        if days > 0 then T.Fig("Days visited", days) end
        if runs > 0 then T.Fig("Dungeon runs from here", runs) end
        if from and o.travel then T.Note("The miles go back further: time in each land wasn't kept before then.", true) end
    end
    if o.travel then
        Road()
        T.Rule()
        War()
    else
        War()
        if o.own and Atlas then T.Rule() Road() end
    end
    if o.hint then T.Hint(o.hint) end
end

-- A list of rows like the Tally's: its name, what it counts, then figures
-- the page has no room for ({ { label, value, colour } }).
function LG.RowTip(title, def, figs, hint)
    T.Title(title)
    if def then T.Note(def, true) end
    if figs and #figs > 0 then
        T.Rule()
        for _, f in ipairs(figs) do T.Fig(f[1], f[2], f[3]) end
    end
    if hint then T.Hint(hint) end
end
