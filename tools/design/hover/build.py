"""A playable preview of the book's mouse-over: today's code beside the new (Book.Hover), both drawn by the real addon.

    python tools/design/hover/build.py --char Name-Realm --out <folder>      (WARPATH_WTF set)

For each page it saves the page at rest and, for every hover target on it, the frames its hover draws: today's 60 a
second from Motion.Step, the new ones at fixed k (Book.Hover.Hold). page.html plays them under the real mouse.
"""
import argparse, json, os, shutil, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "harness"))
import book_render as B
import render as R
from PIL import Image, ImageChops, ImageFilter

L, RR = (71, 72, 546, 716), (546, 72, 1021, 716)
PAGES = {
    "contents": ("ns.ChronLedger.Turn(0)", L), "foes": ("ns.ChronLedger.Turn(2)", L),
    "grudges": ("ns.Chron.Go('grudges')", L), "calendar": ("ns.ChronLedger.Turn(4)", RR),
}
KS = [0.15, 0.35, 0.55, 0.75, 0.9, 1.0]
SS = 2
TIPS = r"""
__tip = {}
local function hex(r, g, b) return ('%02x%02x%02x'):format((r or 1) * 255, (g or 0.82) * 255, (b or 0) * 255) end
function GameTooltip:SetOwner(o) __tip = {} self.__shown = false end
function GameTooltip:ClearLines() __tip = {} end
function GameTooltip:AddLine(t, r, g, b) __tip[#__tip + 1] = hex(r, g, b) .. '\1' .. tostring(t) end
function GameTooltip:SetText(t, r, g, b) __tip = {} self:AddLine(t, r, g, b) end
function GameTooltip:AddDoubleLine(a, t, r, g, b, r2, g2, b2)
  __tip[#__tip + 1] = hex(r, g, b) .. '\1' .. tostring(a) .. '\1' .. hex(r2, g2, b2) .. '\1' .. tostring(t) end
"""


class Crop(B.Painter):
    """Paints only what touches the crop."""
    def __init__(self, tree, crop):
        super().__init__(tree, B.ORIGINS["shot"], SS)
        self.crop = crop

    def far(self, o):
        r = self.tree.rect(o)
        if r is None:
            return True
        x0, y0, x1, y1 = (v / self.ss for v in self.px_box(r))
        c = self.crop
        return x1 < c[0] - 40 or x0 > c[2] + 40 or y1 < c[1] - 40 or y0 > c[3] + 40

    def texture(self, o):
        if not self.far(o):
            super().texture(o)

    def text(self, o, *a, **k):
        if a or k or not self.far(o):
            super().text(o, *a, **k)

    def done(self):
        for f, regs in self.tree.walk():
            self.clip = self.clip_of(f)
            self.furniture(f, "under")
            for reg in regs:
                if (reg["__drawLayer"] or "ARTWORK") == "HIGHLIGHT" or not self.tree.visible(reg):
                    continue
                if reg["__kind"] == "Texture":
                    self.texture(reg)
                elif reg["__kind"] == "FontString":
                    self.text(reg)
            self.furniture(f, "over")
        return self.im.crop(tuple(int(v * SS) for v in self.crop)).convert("RGB")


def shot(wow, typ, crop):
    tree = B.Tree(wow, wow.lua.globals()["WarpathChronicle"], typ)
    return Crop(tree, crop).done()


def sprite(im, base, out, name):
    r, g, b = ImageChops.difference(im, base).split()
    mask = ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: 255 if v > 2 else 0)
    if not mask.getbbox():
        return None
    # only what changed is drawn, so two neighbours can be moving at once
    mask = mask.filter(ImageFilter.MaxFilter(3))
    box = mask.getbbox()
    im = im.convert("RGBA")
    im.putalpha(mask)
    im.crop(box).save(out / f"{name}.webp", quality=90, method=4)
    return [name, box[0] / SS, box[1] / SS, (box[2] - box[0]) / SS, (box[3] - box[1]) / SS]


def job(a):
    page, side, char, out, addon = a
    out = Path(out)
    lua, crop = PAGES[page]
    wtf = Path(os.environ["WARPATH_WTF"])
    saved = next(wtf.glob(f"*/{char}/SavedVariables/Warpath.lua"))
    account = wtf / "SavedVariables" / "Warpath.lua"
    w, typ = B.boot(saved, account if account.exists() else None, char.split("-")[0], saved.stat().st_mtime, "game", addon)
    B.open_book(w, "ledger")
    w.run("for _, t in ipairs(__H.timers) do if t.interval then t.cancelled = true end end WARPATH_STILL = nil ns.cfg.sound = false")
    w.run(TIPS)

    def step(n=1):
        for _ in range(n):
            w.advance(1 / 60)
            w.run("ns.Book.Motion.Step(GetTime())")
    w.run(lua)
    step(20)
    base = shot(w, typ, crop)
    base.save(out / f"{page}-{side}.webp", quality=92, method=4)
    n = w.eval("""(function() __T = {} for _, f in ipairs(__H.frames) do
        if f:IsVisible() and f:GetScript('OnEnter') then local p = f while p and p ~= WarpathChronicle do p = p:GetParent() end
        if p then __T[#__T + 1] = f end end end return #__T end)()""")
    tree = B.Tree(w, w.lua.globals()["WarpathChronicle"], typ)
    painter = B.Painter(tree, B.ORIGINS["shot"], 1, False)
    T, hots = w.lua.globals()["__T"], []
    for i in range(1, n + 1):
        f = T[i]
        r = tree.rect(f)
        if r is None:
            continue
        x0, y0, x1, y1 = painter.px_box(r)
        clip = painter.clip_of(f)
        if clip:
            x0, y0, x1, y1 = max(x0, clip[0]), max(y0, clip[1]), min(x1, clip[2]), min(y1, clip[3])
        x0, y0, x1, y1 = max(x0, crop[0]), max(y0, crop[1]), min(x1, crop[2]), min(y1, crop[3])
        if x1 - x0 < 4 or y1 - y0 < 4:
            continue
        under = None
        if f["under"] is not None:
            under = w.eval(f"(function() for j, f in ipairs(__T) do if f == __T[{i}].under then return j end end end)()")
        h = {"id": i, "r": [x0 - crop[0], y0 - crop[1], x1 - crop[0], y1 - crop[1]], "z": tree.level(f), "under": under}
        name = f"{page}-{side}-{i}"
        enter, leave = f"__T[{i}]:GetScript('OnEnter')(__T[{i}])", f"local g = __T[{i}]:GetScript('OnLeave') if g then g(__T[{i}]) end"
        # a name's own look, without what lies under it (the page adds that)
        w.run(f"__u = __T[{i}].under __T[{i}].under = nil __tip = {{}} GameTooltip:Hide()")
        w.run(enter)
        tip = w.eval("GameTooltip:IsShown() and table.concat(__tip, '\\2') or ''")
        h["tip"] = [t.split("\1") for t in tip.split("\2")] if tip else None
        if side == "old":
            seq = []
            for q in range(6):
                seq.append(sprite(shot(w, typ, crop), base, out, f"{name}-e{q}"))
                if seq[0] is None:
                    break
                step()
            step(8)
            h["enter"] = seq if seq[0] else None
            w.run(leave)
            if h["enter"]:
                seq = []
                for q in range(5):
                    seq.append(sprite(shot(w, typ, crop), base, out, f"{name}-l{q}"))
                    step()
                h["leave"] = seq
            step(8)
        else:
            w.run(leave)
            step(20)
            h["k"] = {}
            card = w.eval(f"ns.Book.Hover.Kind and ns.Book.Hover.Kind(__T[{i}]) or ''")
            h["kind"] = card
            for grow in ((4, 2, 0) if card == "card" else (4,)):
                w.run(f"ns.Book.Hover.GROW = {grow}")
                got = []
                for q, k in enumerate(KS):
                    if not w.eval(f"ns.Book.Hover.Hold(__T[{i}], {k})"):
                        break
                    got.append(sprite(shot(w, typ, crop), base, out, f"{name}-g{grow}-{q}"))
                w.run(f"ns.Book.Hover.Hold(__T[{i}], 0) ns.Book.Hover.GROW = 4")
                if got and got[-1]:
                    h["k"][str(grow)] = got
        w.run(f"__T[{i}].under = __u")
        step(4)
        hots.append(h)
    left = sprite(shot(w, typ, crop), base, out, "leftover")
    return page, side, {"w": crop[2] - crop[0], "h": crop[3] - crop[1], "hots": hots}, bool(left)


def pack(out, page, side, d):
    """One picture of all a page's frames (a page can load only so many files); each frame gets its place in it."""
    seqs = [q for h in d["hots"] for q in [h.get("enter") or [], h.get("leave") or [], *(h.get("k") or {}).values()]]
    todo, x, y, row, W = [], 0, 0, 0, 2048
    for s in sorted((s for q in seqs for s in q if s), key=lambda s: -s[4]):
        im = Image.open(out / "img" / f"{s[0]}.webp").convert("RGBA")
        if x + im.width > W:
            x, y, row = 0, y + row + 2, 0
        todo.append((im, x, y))
        s[5:] = [x, y]
        x, row = x + im.width + 2, max(row, im.height)
    sheet = Image.new("RGBA", (W, y + row))
    for im, x, y in todo:
        sheet.paste(im, (x, y))
    sheet.save(out / f"{page}-{side}-frames.webp", quality=93, method=5)
    shutil.copy(out / "img" / f"{page}-{side}.webp", out / f"{page}-{side}.webp")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--char", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", help="build this page again and keep the rest")
    ap.add_argument("--today", default="main", help="the git ref whose hover is 'today'")
    a = ap.parse_args()
    out = Path(a.out)
    if not a.only:
        shutil.rmtree(out / "img", ignore_errors=True)
    (out / "img").mkdir(parents=True, exist_ok=True)
    today = R.addon_from_ref(a.today)
    jobs = [(p, s, a.char, str(out / "img"), str(today if s == "old" else B.REPO)) for p in ([a.only] if a.only else PAGES) for s in ("old", "new")]
    data = json.loads((out / "data.js").read_text(encoding="utf-8")[13:-2])["pages"] if a.only else {}
    with ProcessPoolExecutor(6) as ex:
        for page, side, d, left in ex.map(job, jobs):
            data.setdefault(page, {})[side] = d
            print(page, side, len(d["hots"]), "targets,", sum(1 for h in d["hots"] if h.get("enter") or h.get("k")), "answer",
                  "| NOT BACK AT REST" if left else "")
    (out / "img" / "leftover.webp").unlink(missing_ok=True)
    for page in ([a.only] if a.only else PAGES):
        for side in ("old", "new"):
            pack(out, page, side, data[page][side])
    (out / "data.js").write_text("const DATA = " + json.dumps({"ks": KS, "pages": data}, separators=(",", ":")) + ";\n", encoding="utf-8")
    if (HERE / "page.html").exists():
        shutil.copy(HERE / "page.html", out / "index.html")
    print("MB", round(sum(f.stat().st_size for f in out.iterdir() if f.is_file()) / 1e6, 1))


if __name__ == "__main__":
    main()
