"""Pictures of the book with some of each page's mouse-overs held on, every kind at once.

    python tools/design/hover/look.py --char Name-Realm --out <folder> [page ...]      (WARPATH_WTF set)
"""
import argparse, os, sys
from pathlib import Path
from trace import boot, step, B
from kinds import PAGES

EVERY = {"row": 4, "words": 2, "mark": 5, "card": 3}


def matches(w):
    from test_warpath import AB_STUBS, Battlegrounds
    t = Battlegrounds()
    w.run(AB_STUBS)
    for i in range(6):
        t.match(w, won=i % 2 == 0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--char", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("pages", nargs="*")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    w, typ = boot(a.char)
    if any(p.startswith("bg") for p in a.pages or [p for p, _ in PAGES]):
        matches(w)
    w.run("ns.Chronicle.Open(false, 'ledger')")
    for label, lua in PAGES:
        if a.pages and label not in a.pages:
            continue
        w.run(lua)
        step(w, 12)
        w.run("""__N = { row = 0, words = 0, mark = 0, card = 0 } __L = {} for _, f in ipairs(__H.frames) do
            local k = f:IsVisible() and ns.Book.Hover.Kind(f)
            if k then __N[k] = __N[k] + 1 if __N[k] % (%s)[k] == 1 % (%s)[k] and ns.Book.Hover.Hold(f, 1) then __L[#__L + 1] = f end end end"""
              .replace("(%s)", "({ " + ", ".join(f"{k} = {v}" for k, v in EVERY.items()) + " })"))
        im = B.render_book(w, typ)
        im = im[0] if isinstance(im, tuple) else im
        im.convert("RGB").save(out / (label.replace(" ", "-") + ".png"))
        w.run("for _, f in ipairs(__L) do ns.Book.Hover.Rest(f) end")
        print(label)


if __name__ == "__main__":
    main()
