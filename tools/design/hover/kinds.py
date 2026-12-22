"""Every mouse target in the book, by its kind of mouse-over (Book.Hover), page by page; what has none is listed.

    python tools/design/hover/kinds.py --char Name-Realm      (WARPATH_WTF set)
"""
import argparse
from collections import Counter
from trace import boot, step

PAGES = [("ledger p%d" % p, f"ns.Chron.Go('ledger') ns.ChronLedger.Turn({p})") for p in range(0, 9)] + [
    ("bgs", "ns.Chron.Go('battlegrounds')"), ("bg AB", "ns.ChronBattle.Open('AB')"), ("bg ABT", "ns.ChronBattle.Open('ABT')"),
    ("bg ABL", "ns.ChronBattle.Open('ABL')"), ("dungeons", "ns.Chron.Go('dungeons')"),
    ("dungeon page", "local t = ns.Chron.book.dg.tiles[1] t.hot:GetScript('OnClick')(t.hot)"),
    ("campaigns", "ns.Chron.Go('campaigns')"), ("grudges", "ns.Chron.Go('grudges')"), ("warpath", "ns.Chron.Go('warpath')"),
    ("settings", "ns.ShowSetup()")]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--char", required=True)
    w, _ = boot(ap.parse_args().char)
    w.run("ns.Chronicle.Open(false, 'ledger')")
    for label, lua in PAGES:
        try:
            w.run(lua)
        except Exception as e:
            print(label, "-", str(e)[:150]); continue
        step(w, 12)
        n = w.eval("""(function() __T = {} for _, f in ipairs(__H.frames) do
            if f:IsVisible() and f:GetScript('OnEnter') then
                local p = f while p and p ~= WarpathChronicle do p = p:GetParent() end
                if p then __T[#__T + 1] = f end end end return #__T end)()""")
        kinds, bare = Counter(), []
        for i in range(1, n + 1):
            k = w.eval(f"ns.Book.Hover.Kind(__T[{i}])")
            kinds[k] += 1
            if not k:
                bare.append(w.eval(f"""(function() local f, B = __T[{i}], WarpathChronicle
                    local l, t = (f:GetLeft() or 0) - (B:GetLeft() or 0), (B:GetTop() or 0) - (f:GetTop() or 0)
                    return ('%d,%d %dx%d %s'):format(l * 1.2, t * 1.2, f:GetWidth() * 1.2, f:GetHeight() * 1.2,
                        f.text2 and f.text2:GetText() or f.GetText and f:GetText() or '') end)()"""))
        print(label, dict(kinds))
        for b in bare: print("     ", b)


if __name__ == "__main__":
    main()
