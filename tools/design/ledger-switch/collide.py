#!/usr/bin/env python3
"""Does a raised switch row (option C) collide with any Ledger spread?

    WARPATH_WTF=... python tools/design/ledger-switch/collide.py [lift] [scale]

For every character on the account and the sample book, every Ledger spread,
this character and All characters: everything the spread draws on its pages
(text by its ink, textures by their rect, scroll windows by what they show,
as BookSafe measures it), at the game's font widths, checked against the
raised row's rect plus a 4 px clearance. lift: how far the row is raised
(default 32, as rendered); scale: the switch's scale (default 1).
Read only. Prints every collision.
"""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mock as M  # noqa: E402

B = M.B
LIFT = float(sys.argv[1]) if len(sys.argv) > 1 else 32
K = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
CLEAR = 4


def rect_of(wow, name):
    """The raised row's rect for this name, as the patched switch lays it."""
    wow.run('local P = ns.Chron.book.ledger P.toggle.k = %s P.toggle.dy = -%s P.toggle:Set({ %s, "All characters" }, nil)'
            % (K, LIFT, B.lua_str(name)))
    return tuple(wow.eval("ns.Chron.book.ledger.toggle.span[%d]" % i) for i in range(1, 5))


def boxes(wow, painter):
    """[(what, box)] of every page piece the Ledger's pages draw."""
    book = wow.lua.globals()["WarpathChronicle"]
    h = book["ledger"]
    holders = {h[s]["__seq"] for s in ("L", "R")}
    out = []
    for r in painter.records:
        if r["kind"] not in ("text", "texture"):
            continue
        o = w = r["obj"]
        where = None
        while w is not None:
            if w["bfoot"]:
                break
            if w["__seq"] in holders:
                where = "page"
                break
            w = w["__parent"]
        if where is None:
            continue
        c = o["__color"]
        if c is not None and o["__texture"] == "color" and (c[4] if c[4] is not None else 1) < 0.01:
            continue
        if painter.tree.alpha(o) < 0.02:
            continue
        box = r.get("ink") if r["kind"] == "text" else r["box"]
        if box is None:
            continue
        vis = B.VISIBLE.get(B._short(r.get("path") or "").lower())
        if vis:
            bw, bh = box[2] - box[0], box[3] - box[1]
            box = (box[0] + vis[0] * bw, box[1] + vis[1] * bh, box[0] + vis[2] * bw, box[1] + vis[3] * bh)
        if r.get("clip"):
            cl = r["clip"]
            box = (max(box[0], cl[0]), max(box[1], cl[1]), min(box[2], cl[2]), min(box[3], cl[3]))
        if box[2] - box[0] < 0.5 or box[3] - box[1] < 0.5:
            continue
        out.append((r.get("text") or r.get("path"), box))
    return out


def check(label, wow, typ, name):
    hits, lowest = [], {}
    n = wow.eval("#ns.ChronLedger.NAMES")
    for account in (False, True):
        for p in range(1, n + 1):
            wow.run("ns.ChronLedger.state.account = %s ns.ChronLedger.state.page = %d ns.ChronLedger.Invalidate() ns.Chron.Render()"
                    % ("true" if account else "false", p))
            x0, x1, y0, y1 = rect_of(wow, name)
            _, painter = B.render_book(wow, typ, "shot")
            view = "%s p%d %s" % (label, p, "all" if account else "char")
            for what, b in boxes(wow, painter):
                if b[0] < 546:   # left page: the lowest thing drawn under the switch's span
                    if b[2] > x0 - CLEAR and b[0] < x1 + CLEAR:
                        lowest[view] = max(lowest.get(view, 0), b[3])
                    if b[2] > x0 - CLEAR and b[0] < x1 + CLEAR and b[3] > y0 - CLEAR and b[1] < y1:
                        hits.append((view, str(what)[:40], tuple(round(v) for v in b)))
    return hits, lowest, (x0, x1, y0, y1)


def main():
    addon = M.patch()
    wtf = Path(os.environ["WARPATH_WTF"])
    runs = [("samples", None)]
    for sv in sorted(wtf.glob("*/*/SavedVariables/Warpath.lua")):
        runs.append((sv.parent.parent.name, sv))
    all_hits, all_low = [], {}
    for label, sv in runs:
        if sv is None:
            wow, typ = B.boot(fonts="game", addon_dir=addon)
            B.open_book(wow, "ledger", preview=True)
            name = "Tester"
        else:
            name = label.split("-")[0]
            wow, typ = B.boot(sv, M.GL, name, sv.stat().st_mtime, "game", addon)
            B.open_book(wow, "ledger")
        hits, low, rect = check(label, wow, typ, name)
        all_hits += hits
        all_low.update(low)
        print("%-22s row x %d-%d y %d-%d: %d collisions" % (label, rect[0], rect[1], rect[2], rect[3], len(hits)), flush=True)
    print("\nlift %s scale %s: %d collisions" % (LIFT, K, len(all_hits)))
    for h in all_hits:
        print("  ", h)
    print("\nlowest left-page ink under the switch's span, per spread (the row's top must clear it):")
    by_page = {}
    for v, y in all_low.items():
        pg = v.split()[1]
        by_page[pg] = max(by_page.get(pg, 0), y)
    for pg in sorted(by_page):
        print("  ", pg, round(by_page[pg]))


if __name__ == "__main__":
    main()
