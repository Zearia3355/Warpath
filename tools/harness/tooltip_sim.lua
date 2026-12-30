-- The client's GameTooltip with real lines, for the Chronicle's tooltips (BookTip.lua): the stub has no font strings on
-- it, so the emblem and the bars never laid. __TT() returns the shown tooltip: its lines, and its textures by the line
-- they hang from. Load it after login; the stub's own GameTooltip keeps its Show, Hide and hooks.
local G = GameTooltip
local lines, texs = {}, {}
local FACE = "Fonts/FRIZQT__.TTF"
local function Plain(t) return (t:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|r", "")) end
local function Air(t) local w = 0 for x in t:gmatch("|T[^:]+:%d+:(%d+)") do w = w + tonumber(x) end return w end
-- the client's lines are the same font strings every time: one that has held a hidden value (a mob's name, by the
-- game's own tooltip) keeps its width and text hidden for good (wow_stub.lua, H.HideValues)
local held = { Left = {}, Right = {} }
local function Str(side, n)
    local fs = { side = side, n = n, size = n == 1 and side == "Left" and 14 or 12 }
    function fs:SetText(t)
        if __H.Hidden(t) then held[side][n] = true t = "(hidden)" end
        self.text = tostring(t or "")
    end
    function fs:GetText() if held[side][n] then return __H.HIDDEN end return self.text end
    function fs:GetStringWidth() if held[side][n] then return __H.HIDDEN_NUMBER end local t = self.text or "" return (__H.measure and __H.measure(FACE, self.size, Plain(t)) or #Plain(t) * 6) + Air(t) end
    _G["GameTooltipText" .. side .. n] = fs
    return fs
end
local function Clear() for i = 1, #lines do _G["GameTooltipTextLeft" .. i], _G["GameTooltipTextRight" .. i] = nil, nil end lines = {} end
local function Add(t, r, g, b)
    local n = #lines + 1
    local l = { left = Str("Left", n), c = { r or 1, g or 0.82, b or 0 } }
    l.left:SetText(t)
    lines[n] = l
    return l, n
end
local own = G.SetOwner
function G:SetOwner(o, a, ...) Clear() self.simOwner, self.simAnchor = o, a self:Hide() return own and own(self, o, a, ...) end
function G:GetOwner() return self.simOwner end
function G:IsOwned(o) return self.simOwner == o end
function G:ClearLines() Clear() end
function G:NumLines() return #lines end
function G:SetText(t, r, g, b) Clear() Add(t, r, g, b) end
function G:AddLine(t, r, g, b, wrap) Add(t, r, g, b).wrap = wrap and true or false end
function G:AddDoubleLine(a, b, r, g, bl, r2, g2, b2)
    local l, n = Add(a, r, g, bl)
    l.right, l.c2 = Str("Right", n), { r2 or 1, g2 or 0.82, b2 or 0 }
    l.right:SetText(b)
end
function G:SetHyperlink(h) self.simLink = h Add("[item: " .. tostring(h):match("|h%[(.-)%]") .. "]", 1, 1, 1) end
function G:CreateTexture(_, layer)
    local t = { shown = true, layer = layer }
    function t:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function t:SetTexture(f) self.file = f end
    function t:SetTexCoord(...) self.coord = { ... } end
    function t:SetVertexColor(r, g, b) self.tint = { r, g, b } end
    function t:ClearAllPoints() self.points = {} end
    function t:SetPoint(...) self.points = self.points or {} self.points[#self.points + 1] = { ... } end
    function t:SetSize(w, h) self.w, self.h = w, h end
    function t:SetHeight(h) self.h = h end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    function t:SetShown(s) self.shown = s and true or false end
    texs[#texs + 1] = t
    return t
end

-- the book's own face over the game's see-through one: its alpha, or nil while it's off
function __FACE()
    for _, t in ipairs(texs) do
        if t.shown and t.layer == "BACKGROUND" and t.points and t.points[1] and t.points[1][2] == G then return t.color[4] end
    end
end

local function Esc(s) return (tostring(s):gsub('[%z\1-\31"\\]', function(c) return ("\\u%04x"):format(c:byte()) end)) end
local function Col(c) return ("[%.3f,%.3f,%.3f,%.3f]"):format(c[1], c[2], c[3], c[4] or 1) end
function __TT()
    if not G:IsShown() or #lines == 0 then return nil end
    local L, X = {}, {}
    for _, l in ipairs(lines) do
        L[#L + 1] = ('{"l":"%s","c":%s,"w":%s,"r":%s,"c2":%s}'):format(Esc(l.left.text), Col(l.c), tostring(l.wrap or false),
            l.right and ('"' .. Esc(l.right.text) .. '"') or "null", l.c2 and Col(l.c2) or "null")
    end
    for _, t in ipairs(texs) do
        if t.shown and t.points and t.points[1] and t.points[1][2].n then     -- (the face hangs from the frame, not a line)
            local p = t.points[1]
            local fs = p[2]
            X[#X + 1] = ('{"n":%d,"side":"%s","rel":"%s","x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"span":%s,"color":%s,"file":%s,"coord":%s,"tint":%s}'):format(
                fs.n, fs.side, p[3], p[4], p[5], t.w or 0, t.h or 0, tostring(#t.points > 1), t.color and Col(t.color) or "null",
                t.file and ('"' .. Esc(t.file) .. '"') or "null", t.coord and ("[%f,%f,%f,%f]"):format(unpack(t.coord)) or "null", t.tint and Col(t.tint) or "null")
        end
    end
    return '{"lines":[' .. table.concat(L, ",") .. '],"tex":[' .. table.concat(X, ",") .. "]}"
end
-- The nth target in the book whose tooltip has a line matching pat (its text as __TIPTEXT gives it).
function __FIND(pat, nth)
    for _, f in ipairs(__H.frames) do
        local p = f
        while p and p ~= WarpathChronicle do p = p:GetParent() end
        if p and f:IsVisible() and f:GetScript("OnEnter") then
            G:Hide()
            f:GetScript("OnEnter")(f)
            local hit = __TIPTEXT():find(pat)
            local off = f:GetScript("OnLeave")
            if off then off(f) end
            if hit then
                nth = (nth or 1) - 1
                if nth <= 0 then return f end
            end
        end
    end
end
function __TIPTEXT()
    local out = {}
    if G:IsShown() then for _, l in ipairs(lines) do out[#out + 1] = Plain(l.left.text) .. (l.right and "=" .. Plain(l.right.text) or "") end end
    return table.concat(out, "\n")
end
