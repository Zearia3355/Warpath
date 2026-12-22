"""Every mouse target on every page of the Chronicle, and what its tooltip says, from a real character's saved data.

    python inventory.py Lethality-Starunner out_dir [--png]

Fires each visible target's own OnEnter and writes down what reached GameTooltip.
"""
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve()
sys.path.insert(0, str(HERE.parents[2] / "harness"))
import book_render as B  # noqa: E402

CAPTURE = r"""
__TIP = nil
local G = GameTooltip
local open = ns.Book.Tip.Open
function ns.Book.Tip.Open(...) open(...) if __TIP then __TIP.gold = true end end
local function Now() __TIP = __TIP or { lines = {} } return __TIP end
function G:SetOwner(o, a) self.__own = o __TIP = { owner = o, anchor = a, lines = {} } end
function G:GetOwner() return self.__own end
function G:IsOwned(o) return self.__own == o end
function G:ClearLines() Now().lines = {} end
function G:NumLines() return #Now().lines end
function G:SetText(t, r, g, b) Now().lines = { { t, r or 1, g or .82, b or 0 } } end
function G:AddLine(t, r, g, b, w) local l = Now().lines l[#l + 1] = { t, r or 1, g or .82, b or 0, wrap = w and true or false } end
function G:AddDoubleLine(a, b, r, g, bl, r2, g2, b2) local l = Now().lines l[#l + 1] = { a, r or 1, g or .82, bl or 0, right = b, r2 = r2 or 1, g2 = g2 or .82, b2 = b2 or 0 } end
function G:SetHyperlink(h) local l = Now().lines l[#l + 1] = { "[the game's own item tooltip: " .. tostring(h) .. "]", 1, 1, 1 } end
"""

SCAN = r"""
(function()
  local out = {}
  local function Esc(s) return (tostring(s):gsub('[%z\1-\31"\\]', function(c) return ('\\u%04x'):format(c:byte()) end)) end
  local function Text(f)
    local got = {}
    for _, r in ipairs({ f:GetRegions() }) do
      if type(r) == 'table' and r.GetText and r:IsShown() then local t = r:GetText() if type(t) == 'string' and t ~= '' then got[#got + 1] = t end end
    end
    if f.GetText then local t = f:GetText() if type(t) == 'string' then got[#got + 1] = t end end
    return table.concat(got, ' | ')
  end
  for _, f in ipairs(__H.frames) do
    if f:IsVisible() and (f:GetScript('OnEnter') or f:GetScript('OnClick')) then
      local p = f while p and p ~= WarpathChronicle do p = p:GetParent() end
      if p then
        __TIP = nil GameTooltip:Hide()
        local ok, err = true, nil
        local on = f:GetScript('OnEnter')
        if on then ok, err = pcall(on, f) end
        local shown = GameTooltip:IsShown() and __TIP
        local L = {}
        for _, l in ipairs(shown and __TIP.lines or {}) do
          L[#L + 1] = ('{"l":"%s","r":%s,"c":[%.2f,%.2f,%.2f],"w":%s,"c2":[%.2f,%.2f,%.2f]}'):format(Esc(l[1]), l.right and '"' .. Esc(l.right) .. '"' or 'null',
            l[2], l[3], l[4], l.wrap and 'true' or 'false', l.r2 or 0, l.g2 or 0, l.b2 or 0)
        end
        out[#out + 1] = ('{"x":%d,"y":%d,"w":%d,"h":%d,"kind":"%s","tpl":"%s","text":"%s","anchor":"%s","click":%s,"err":"%s","gold":%s,"why":%s,"tip":[%s]}'):format(
          f:GetLeft() or 0, f:GetTop() or 0, f:GetWidth() or 0, f:GetHeight() or 0, ns.Book.Hover.Kind(f) or '', Esc(f.__template or (f.art and 'art') or ''),
          Esc(Text(f)), shown and __TIP.anchor or '', (f.click or (f.GetScript and f:GetScript('OnClick') and not f.tip)) and 'true' or 'false', ok and '' or Esc(err), shown and __TIP.gold and 'true' or 'false', (f.how == 'dead') and 'true' or 'false', table.concat(L, ','))
        local off = f:GetScript('OnLeave') if off then pcall(off, f) end
        GameTooltip:Hide()
      end
    end
  end
  return '[' .. table.concat(out, ',') .. ']'
end)()
"""


def pages():
    out = [("Ledger %d" % i, f"ns.Chron.Go('ledger') ns.ChronLedger.Turn({i})") for i in range(0, 9)]
    out += [("Ledger 0 contents", "ns.Chron.Go('ledger') ns.ChronLedger.Turn(0)")]
    out += [(t, f"ns.Chron.Go('{t}')") for t in ("battlegrounds", "campaigns", "grudges", "warpath", "dungeons")]
    out += [("bg " + k, f"ns.Chron.Go('battlegrounds') ns.ChronBattle.Open('{k}')") for k in ("AB", "ABT", "ABL")]
    out += [("dungeon page", "ns.Chron.Go('dungeons') local best for _, t in ipairs(ns.Chron.book.dg.tiles) do if t.o.entered and (not best or t.o.runs > best.o.runs) then best = t end end if best then best.hot:GetScript('OnClick')(best.hot) end")]
    out += [("dungeon " + t, f"ns.ChronDungeons.Topic('{t}') ns.Chron.Render()") for t in ("bosses", "loot", "with", "runs")]
    out += [("raids", "local s = ns.ChronDungeons.state s.hall, s.open = 'raids', nil ns.Chron.Render()"),
            ("raid page", "local s = ns.ChronDungeons.state ns.ChronDungeons.Open(2981)")]
    out += [("raid " + t, f"ns.ChronDungeons.Topic('{t}') ns.Chron.Render()") for t in ("bosses", "loot", "with", "runs")]
    out += [("dungeons history", "ns.ChronDungeons.Open(nil) local s = ns.ChronDungeons.state s.hall, s.tab = 'dungeons', 'history' ns.Chron.Render()"),
            ("settings", "ns.ShowSetup()"),
            ("raid night", "ns.Chron.Go('dungeons') local rec = ns.Chron.book.dg.rec for _, o in ipairs(rec.rows) do if o.raid and o.log and o.log[1] then ns.ChronDungeons.Open(o.id, o.log[#o.log].t) break end end"),
            ("dungeons everyone", "ns.ChronDungeons.Open(nil) local s = ns.ChronDungeons.state s.hall, s.tab, s.who = 'dungeons', 'glance', 'circles' ns.Chron.Render()"),
            ("Ledger travels", "ns.Chron.Go('ledger') ns.ChronLedger.Turn(5) ns.ChronLedger.state.lmode = 'travels' ns.Chron.Render()"),
            ("Ledger records nights", "ns.ChronLedger.state.recs = 'nights' ns.ChronLedger.Turn(1) ns.Chron.Render()"),
            ("Ledger wilds account", "ns.ChronLedger.state.account = true ns.ChronLedger.Turn(6) ns.Chron.Render()"),
            ("Allies", "ns.ChronLedger.OpenAllies()")]
    out += [("bg tally " + k, f"ns.Chron.Go('battlegrounds') ns.ChronBattle.Open('ABT') ns.ChronBattle.state.tally = '{k}' ns.Chron.Render()") for k in ("bases", "win", "times", "people")]
    out += [("campaign -%d" % k, f"ns.Chron.Go('campaigns') for _ = 1, {k} do local b = WarpathChronicle.camp.earlier if b:IsEnabled() then b:GetScript('OnClick')(b) end end") for k in (1, 2, 4)]
    return out


def boot(char, fonts="game"):
    wtf = Path(os.environ["WARPATH_WTF"])
    saved = next(wtf.glob(f"*/{char}/SavedVariables/Warpath.lua"))
    account = wtf / "SavedVariables" / "Warpath.lua"
    first, last = char.split("-")
    typ = B.Type(fonts)
    wow = B.Wow(saved=saved, saved_global=account, player={"name": first, "realm": last}, addon_dir=HERE.parents[3])
    wow.H.now = int(saved.stat().st_mtime)
    wow.H.measure = lambda path, size, text: typ.width(path, size, text)
    wow.H.lines = lambda path, size, text, width, wrap: len(typ.lines(path, size, text, width, wrap))
    wow.H.height = lambda n, size, spacing: typ.height(n, size, spacing)
    wow.login(settle=5)
    B.open_book(wow, "ledger")
    return wow, typ


def main():
    char, out = sys.argv[1], Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    wow, typ = boot(char)
    wow.run(CAPTURE)
    got = {}
    for name, code in pages():
        try:
            wow.run(code)
            got[name] = json.loads(wow.eval(SCAN))
            if "--png" in sys.argv:
                img, _ = B.render_book(wow, typ, "shot", 1)
                img.save(out / f"{char}-{name.replace(' ', '_')}.png")
        except Exception as e:  # a page this character can't show
            print("!!", name, str(e)[:300])
            continue
        hits = got[name]
        print(f"{name}: {len(hits)} targets, {sum(1 for h in hits if h['tip'])} with a tooltip")
    (out / f"{char}.json").write_text(json.dumps(got, indent=0), encoding="utf-8")


if __name__ == "__main__":
    main()
