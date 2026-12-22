"""What a hover does today, from the real code: the lift frame by frame (60 fps), and what every hover target answers.

    python tools/design/hover/trace.py --char Name-Realm      (WARPATH_WTF set)
"""
import argparse, os, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "harness"))
import book_render as B

TABS = ("warpath", "ledger", "battlegrounds", "campaigns", "grudges", "dungeons", "settings")


def boot(char):
    wtf = Path(os.environ["WARPATH_WTF"])
    saved = next(wtf.glob(f"*/{char}/SavedVariables/Warpath.lua"))
    account = wtf / "SavedVariables" / "Warpath.lua"
    wow, typ = B.boot(saved, account if account.exists() else None, char.split("-")[0], saved.stat().st_mtime, "game")
    B.open_book(wow, "ledger")
    wow.advance(0.05)
    wow.run("for _, t in ipairs(__H.timers) do if t.interval then t.cancelled = true end end")
    wow.run("WARPATH_STILL = nil")
    return wow, typ


def step(w, n=1):
    for _ in range(n):
        w.advance(1 / 60)
        w.run("ns.Book.Motion.Step(GetTime())")


def go(w, tab):
    w.run("ns.ShowSetup()" if tab == "settings" else f"ns.Chron.Go('{tab}')")
    step(w, 12)


STATE = """(function() local c = __c local r = c.card.rect
  return ('%.2f %.2f rim=%s@%.0f fleur=%s'):format(r[1] - c.rect[1], r[2] - c.rect[2], tostring(c.rim[1]:IsShown()),
    0, tostring(c.card.fitOn)) end)()"""

SNAP = r"""
local function num(v) return type(v) == 'number' and ('%.2f'):format(v) or type(v) == 'table' and '' or tostring(v) end
function __snap()
  local s = {}
  local function walk(f)
    if rawget(f, '__shown') == false then return end
    local k = { tostring(rawget(f, '__alpha')), tostring(rawget(f, '__texture')), tostring(rawget(f, '__text')) }
    for _, key in ipairs({ '__vertex', '__color', '__textColor', '__tex', '__coords' }) do
      local v = rawget(f, key)
      if type(v) == 'table' then for i = 1, 4 do k[#k + 1] = num(v[i]) end end
    end
    for _, q in ipairs(rawget(f, '__points') or {}) do for i = 1, 5 do k[#k + 1] = num(q[i]) end end
    s[f] = table.concat(k, ',')
    for _, c in ipairs(rawget(f, '__children') or {}) do walk(c) end
  end
  walk(WarpathChronicle)
  return s
end
function __diff(a, b) local n, l = 0, 0
  for r, v in pairs(b) do if a[r] ~= v then n = n + 1 end end
  for r in pairs(a) do if b[r] == nil then n = n + 1 end end
  return n end
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--char", required=True)
    a = ap.parse_args()
    w, typ = boot(a.char)
    ev = lambda s: w.eval(s)
    w.run("ns.ChronLedger.state.page = 0 ns.Chronicle.Open(false, 'ledger')")
    step(w, 12)
    w.run("__c = ns.ChronLedger.CONTENTS.P.cards[2]")
    enter = "__c.hot:GetScript('OnEnter')(__c.hot)"
    leave = "__c.hot:GetScript('OnLeave')(__c.hot)"
    print("enter, then leave")
    print("  rest ", ev(STATE)); w.run(enter); print("  f0   ", ev(STATE))
    for i in range(1, 8): step(w); print(f"  f{i}   ", ev(STATE))
    w.run(leave); print("  L0   ", ev(STATE))
    for i in range(1, 6): step(w); print(f"  L{i}   ", ev(STATE))
    print("enter for 2 frames, leave, 1 frame, enter")
    w.run(enter); step(w, 2); print("  before leave", ev(STATE)); w.run(leave); print("  at leave    ", ev(STATE))
    step(w); print("  1 frame on  ", ev(STATE)); w.run(enter); print("  at re-enter ", ev(STATE)); step(w, 10)
    print("onto a name on the card (card leaves, name enters)")
    print("  lifted", ev(STATE)); w.run(leave); print("  leave ", ev(STATE)); w.run(enter); print("  enter ", ev(STATE)); step(w, 10)
    t = time.perf_counter()
    for i in range(200): w.run("local c = __c.card local r = c.rect c:Draw(r[1], r[2], r[3], r[4], true, 0.5)")
    print(f"one frame of the lift: {(time.perf_counter() - t) / 200 * 1000:.2f} ms of Lua here")
    w.run(leave); step(w, 10)

    w.run(SNAP)
    for tab in TABS:
        if tab == "ledger":
            pages = [("ledger p%d" % p, f"ns.Chron.Go('ledger') ns.ChronLedger.Turn({p})") for p in range(0, 9)]
        else:
            pages = [(tab, None)]
        for label, lua in pages:
            if lua:
                try: w.run(lua)
                except Exception as e: print(label, "-", str(e)[:80]); continue
                step(w, 12)
            else: go(w, tab)
            n = ev("""(function() __T = {} for _, f in ipairs(__H.frames) do
                if f:IsVisible() and f:GetScript('OnEnter') then
                    local p = f while p and p ~= WarpathChronicle do p = p:GetParent() end
                    if p then __T[#__T + 1] = f end end end return #__T end)()""")
            rows = {}
            for i in range(1, n + 1):
                if not ev(f"__T[{i}]:IsVisible()"): continue
                w.run("GameTooltip:Hide() __a = __snap()")
                w.run(f"__T[{i}]:GetScript('OnEnter')(__T[{i}])"); step(w, 8)
                ch = ev("__diff(__a, __snap())"); tip = ev("GameTooltip:IsShown() and true or false")
                click = ev(f"(function() local f = __T[{i}] if f.under then return 'name' end return (f.click or (f:GetScript('OnClick') and f.click == nil and f.tip == nil)) and 'click' or 'read' end)()")
                size = ev(f"(function() local f = __T[{i}] return ('%dx%d'):format(f:GetWidth() or 0, f:GetHeight() or 0) end)()")
                if ev(f"__T[{i}]:GetScript('OnLeave') ~= nil"): w.run(f"__T[{i}]:GetScript('OnLeave')(__T[{i}])"); step(w, 8)
                key = (click, "page answers" if ch else "page still", "tip" if tip else "no tip")
                rows.setdefault(key, []).append(size)
            print(label)
            for k, v in sorted(rows.items()): print("   ", *k, len(v), v[:3])


if __name__ == "__main__":
    main()
