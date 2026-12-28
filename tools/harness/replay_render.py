#!/usr/bin/env python3
"""See the in-game replay outside the game, beside the mock at the same moment.

    python tools/harness/replay_render.py --night <character Warpath.lua> --start "2026-11-26 18:36" --at first-blood
    python tools/harness/replay_render.py --night <...> --start <...> --moments     # all six, each beside the mock
    python tools/harness/replay_render.py --night <...> --start <...> --at 41.5 --stay 1424

Boots the real addon (harness.py) on a character's saved data (read only),
plays the campaign nearest --start through Replay.lua as the map button would,
ticks the replay's own OnUpdate up to the moment, then walks the frame tree
under the replay's root and paints it: book_render.py's anchors, scale,
levels, layers, alpha, textures, masks, rotation and text, with lines and
clipped map tiles added here. The map art is the game's own, read from
tools/out/design/replay/assets/ (assets.py; Blizzard's, so local only).
Pins and the bar's buttons are game textures, drawn as simple stand-ins.

The mock (tools/out/design/replay/replay.html, mock.py) is rendered by
headless Chrome at the same moment, picked by event rather than by second,
since its plan and the game's differ in small ways.

Moments: first-blood, sixth-kill, strikes-back, crossing, teleport, end; or a
number of seconds into the replay. Writes tools/out/design/replay/renders/.
"""

import argparse
import datetime
import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import book_render as BR  # noqa: E402
from harness import REPO, Wow  # noqa: E402

BR.SCALE = 1.0                 # one render px per unit of the map window
SIZE = (1002, 668)             # the stub's map picture
ASSETS = REPO / "tools/out/design/replay/assets"
if not ASSETS.exists() and "worktrees" in REPO.parts:   # a worktree: the main checkout's
    ASSETS = REPO.parents[2] / "tools/out/design/replay/assets"
MOCK = ASSETS.parent / "replay.html"
OUT = REPO / "tools/out/design/replay/renders"
MOMENTS = ["first-blood", "sixth-kill", "strikes-back", "crossing", "teleport", "end"]


# ---------------------------------------------------------------------------- the game
def zone_rects(w):
    """Zones the in-game capture (map_rects.lua) never covered, placed on
    their continent from the game's own data (zone_rects.lua), so a render
    shows every neighbouring zone the game would. The capture wins."""
    fx = w._exec((Path(__file__).resolve().parent / "zone_rects.lua").read_text(encoding="utf-8"), "@zone_rects.lua")
    w.call(w.lua.eval("""function(fx)
        for _, r in ipairs(fx) do
            __H.rects[r[1]] = __H.rects[r[1]] or {}
            if not __H.rects[r[1]][r[2]] then __H.rects[r[1]][r[2]] = { r[3], r[4], r[5], r[6] } end
            __H.rectsKnown[r[1]] = true
        end
    end"""), fx)


def boot(night, start):
    typ = BR.Type("game")
    w = Wow()
    # a dungeon's map opens in a frame that clips its children: window() honours it
    w.run("""local make = CreateFrame
        CreateFrame = function(...)
            local f = make(...)
            f.SetClipsChildren = function(self, on) self.__clips = on end
            return f
        end""")
    w.H.measure = lambda path, size, text: typ.width(path, size, text)
    zone_rects(w)
    w.run(Path(night).read_text(encoding="utf-8", errors="replace"))
    w.H.now = int(w.eval("(function() local t = 0 for _, z in pairs(WarpathDB.maps) do for _, s in ipairs(z.strokes or {}) "
                         "do t = math.max(t, s.e) end end return t end)()")) + 60
    from test_replay_plan import world
    world(w).login()
    w.run("WorldMapFrame.__shown = true")
    want = datetime.datetime.strptime(start, "%Y-%m-%d %H:%M").timestamp()
    w.run(f"""local best, d = nil, 1e12
        for _, c in ipairs(ns.Campaign.List()) do
            if ns.Path.Has(c) and math.abs(c.start - {want}) < d then best, d = c, math.abs(c.start - {want}) end
        end
        NIGHT = best""")
    return w, typ


BEFORE = []     # Lua run before the replay starts


def play(w, stay=None, mapid=None):
    for code in BEFORE:
        w.run(code)
    if mapid:
        w.H.mapShown = mapid
    w.run(f"""local src = ns.ReplayPlan.FromCampaign(NIGHT)
        local S = ns.ReplayPlan.Build(src, {stay or 'nil'})
        ns.Replay.Play({{ src = src, S = S, stay = {stay or 'nil'}, c = NIGHT }})""")


def moment_u(w, at):
    """Seconds into the game's replay for a named moment."""
    if isinstance(at, (int, float)):
        return float(at)
    return float(w.eval(f"""(function()
        local S, at = ns.Replay.S, {BR.lua_str(at)}
        local function Nth(test, n) local c = 0 for _, e in ipairs(S.ev) do if test(e) then c = c + 1 if c == n then return e end end end end
        local function Hop(kinds) for _, h in ipairs(S.hops) do if kinds[h.kind] then return h end end end
        if at == "first-blood" then return Nth(function(e) return e.kind == "kill" end, 1).u + 0.35 end
        if at == "sixth-kill" then return Nth(function(e) return e.kind == "kill" end, 6).u + 0.35 end
        if at == "strikes-back" then return Nth(function(e) return e.kind == "death" and (e.vk or 0) > 0 end, 1).u + 0.45 end
        if at == "crossing" then local h = Hop({{ zeppelin = true, boat = true }}) return (h.u0 + h.u1) / 2 end
        if at == "teleport" then local h = Hop({{ hearth = true, teleport = true }}) return h and h.u0 + (h.u1 - h.u0) * 0.3 or -1 end
        if at == "end" then return S.over + 2.4 end
    end)()"""))


def tick_to(w, u, lead=1.5):
    """Play up to u, so what builds up over time (swells, trail) is as it would be."""
    w.run(f"""local R = ns.Replay
        R.phase, R.a = "play", 0
        R.Seek(math.max(0, {u} - {lead}))
        R.playing, R.rate = true, 1
        local f = WarpathReplay.__scripts.OnUpdate
        while R.u < {u} - 1e-6 do
            local dt = math.min(1 / 30, {u} - R.u)
            f(WarpathReplay, dt)
        end
        R.playing = false
        f(WarpathReplay, 0)""")


# ---------------------------------------------------------------------------- painting
def client_art(path):
    """A picture of the game's own, asked for by its path (places.py keeps them)."""
    f = ASSETS / "client" / (str(path).lower().replace("/", "\\").replace("\\", "_") + ".png")
    return Image.open(f).convert("RGBA") if f.exists() else None


class Tree(BR.Tree):
    pass


def _clip(v, a, b):
    return max(a, min(b, v))


class Painter(BR.Painter):
    def __init__(self, tree, size=SIZE, ss=2):
        super().__init__(tree, (0, 0), ss)
        self.size = size
        self.im = Image.new("RGBA", (size[0] * ss, size[1] * ss), (0, 0, 0, 255))
        self._src = {}

    def X(self, u):
        return u * self.ss

    def Y(self, u):
        return u * self.ss

    # -- sources
    def source(self, o, tex):
        """The whole picture behind a texture, texcoords applied; None for game art."""
        key = (str(tex), tuple(self.coords(o)))
        if key in self._src:
            return self._src[key]
        im = None
        t = str(tex)
        if t.startswith("worldmap:"):
            _, mid, i = t.split(":")
            f = ASSETS / f"map{mid}.jpg"
            if f.exists():
                if ("map", mid) not in self._src:
                    self._src[("map", mid)] = Image.open(f).convert("RGBA")
                big = self._src[("map", mid)]
                i = int(i) - 1
                c, r = i % 4, i // 4
                im = big.crop((c * 256, r * 256, c * 256 + 256, r * 256 + 256))
                self.standins["map art: the game's own (assets.py)"] = True
            else:
                self.standins[f"map {mid}: no art in assets"] = True
        elif t != "color":
            im = client_art(t) or BR.load_addon_texture(t)
        if im is not None:
            im = self.crop_coords(o, im)
        self._src[key] = im
        return im

    def texture_tile(self, o, tex, w, h):
        ca = client_art(tex) if (o["__rotation"] or 0) else None
        if ca is not None:
            return self.crop_coords(o, ca).resize((w, h), Image.LANCZOS)
        low = BR._short(str(tex)).lower()
        if low == "attack":            # the map's kill pin: crossed blades
            im = Image.new("RGBA", (max(w, 1), max(h, 1)), (0, 0, 0, 0))
            d = ImageDraw.Draw(im)
            for col, wd in (((20, 12, 6, 255), max(2, w // 5)), ((232, 226, 210, 255), max(1, w // 9))):
                d.line([(w * .18, h * .18), (w * .82, h * .82)], fill=col, width=wd)
                d.line([(w * .82, h * .18), (w * .18, h * .82)], fill=col, width=wd)
            self.standins["pins: stand-ins for the game's"] = True
            return im
        if low == "ui-raidtargetingicons":
            im = Image.new("RGBA", (max(w, 1), max(h, 1)), (0, 0, 0, 0))
            d = ImageDraw.Draw(im)
            for col, wd in (((20, 12, 6, 255), max(2, w // 4)), ((255, 255, 255, 255), max(1, w // 7))):
                d.line([(w * .2, h * .2), (w * .8, h * .8)], fill=col, width=wd)
                d.line([(w * .8, h * .2), (w * .2, h * .8)], fill=col, width=wd)
            return im
        if low == "star4":
            im = Image.new("RGBA", (max(w, 1), max(h, 1)), (0, 0, 0, 0))
            ImageDraw.Draw(im).ellipse([w * .3, h * .3, w * .7, h * .7], fill=(255, 255, 255, 200))
            return im
        return super().texture_tile(o, tex, w, h)

    # -- textures, clipped to the picture before they're scaled
    def texture(self, o):
        tex = o["__texture"]
        if tex is None or tex == "":
            return
        if (o["__rotation"] or 0) != 0:
            return super().texture(o)
        src = None if tex == "color" else self.source(o, tex)
        if tex != "color" and src is None:
            return super().texture(o)
        r = self.tree.rect(o)
        if r is None:
            return
        x0, y0, x1, y1 = self.px_box(r)
        if x1 - x0 < 0.5 or y1 - y0 < 0.5:
            return
        W, H = self.im.size
        box = (max(x0, 0), max(y0, 0), min(x1, W), min(y1, H))
        # to the pixel its neighbour starts at, or tiles part by a hair
        w, h = round(box[2]) - round(box[0]), round(box[3]) - round(box[1])
        if w < 1 or h < 1:
            return
        if tex == "color":
            c = o["__color"]
            tile = Image.new("RGBA", (w, h), tuple(int(round(255 * _clip(v if v is not None else 1, 0, 1)))
                                                   for v in (c[1], c[2], c[3], c[4])))
        else:
            sw, sh = src.size
            fx = lambda x: (x - x0) / (x1 - x0) * sw
            fy = lambda y: (y - y0) / (y1 - y0) * sh
            tile = src.resize((w, h), Image.BILINEAR, box=(fx(box[0]), fy(box[1]), fx(box[2]), fy(box[3])))
        tile = self.shade_clip(o, tile, box)
        if tile is None:
            return
        self.composite(tile, round(box[0]), round(box[1]), o["__blend"] or "BLEND")
        self.record("texture", o, (x0, y0, x1, y1), path=str(tex))

    def shade(self, o, tile):
        amt = o["__desatAmount"]         # SetDesaturation, which the book never uses
        if amt and not o["__desat"]:
            a = tile.getchannel("A")
            tile = Image.blend(tile, tile.convert("L").convert("RGBA"), _clip(float(amt), 0, 1))
            tile.putalpha(a)
        return super().shade(o, tile)

    def shade_clip(self, o, tile, box):
        amt = o["__desatAmount"]
        amt = (1.0 if o["__desat"] else 0.0) if amt is None else float(amt)
        if amt > 0.001:
            a = tile.getchannel("A")
            grey = tile.convert("L").convert("RGBA")
            tile = Image.blend(tile, grey, _clip(amt, 0, 1))
            tile.putalpha(a)
        gr = o["__gradient"]
        if gr is not None:
            tile = ImageChops.multiply(tile, BR.gradient(gr[1], gr[2], gr[3], tile.size))
        v = o["__vertex"]
        if v is not None and gr is None:
            tile = ImageChops.multiply(tile, Image.new("RGBA", tile.size, tuple(
                int(round(255 * _clip(x if x is not None else 1, 0, 1))) for x in (v[1], v[2], v[3], v[4]))))
        a = self.tree.alpha(o)
        if a < 0.999:
            tile.putalpha(tile.getchannel("A").point(lambda x, a=a: int(x * a)))
        masks = BR.lua_list(o["__masks"])
        if masks:
            alpha = tile.getchannel("A")
            for m in masks:
                alpha = ImageChops.multiply(alpha, self.mask_alpha(m, box, tile.size))
            tile.putalpha(alpha)
        return tile

    def mask_alpha(self, m, box, size):
        out = Image.new("L", size, 0)
        mr = self.tree.rect(m)
        src = (client_art(m["__texture"]) or BR.load_addon_texture(m["__texture"])) if m["__texture"] else None
        if mr is None or src is None:
            return Image.new("L", size, 255)
        mx0, my0, mx1, my1 = self.px_box(mr)
        ix0, iy0, ix1, iy1 = max(box[0], mx0), max(box[1], my0), min(box[2], mx1), min(box[3], my1)
        if ix1 - ix0 < 1 or iy1 - iy0 < 1:
            return out
        sw, sh = src.size
        part = src.getchannel("A").resize((int(round(ix1 - ix0)), int(round(iy1 - iy0))), Image.BILINEAR, box=(
            (ix0 - mx0) / (mx1 - mx0) * sw, (iy0 - my0) / (my1 - my0) * sh,
            (ix1 - mx0) / (mx1 - mx0) * sw, (iy1 - my0) / (my1 - my0) * sh))
        out.paste(part, (int(round(ix0 - box[0])), int(round(iy0 - box[1]))))
        return out

    # -- lines: from the frame's top-left, y up, thickness in the frame's units
    def line(self, o):
        st, en = o["__start"], o["__end"]
        if st is None or en is None:
            return
        p = o["__parent"]
        pr = self.tree.rect(p)
        if pr is None:
            return
        s = self.tree.scale(p)
        x1, y1 = self.X(pr[0] + st[1] * s), self.Y(pr[1] - st[2] * s)
        x2, y2 = self.X(pr[0] + en[1] * s), self.Y(pr[1] - en[2] * s)
        W, H = self.im.size
        if max(x1, x2) < -50 or min(x1, x2) > W + 50 or max(y1, y2) < -50 or min(y1, y2) > H + 50:
            return
        t = (o["__thick"] or 1) * s * self.ss / 2
        c = o["__color"]
        if c is None:
            return
        a = self.tree.alpha(o) * (c[4] if c[4] is not None else 1)
        dx, dy = x2 - x1, y2 - y1
        L = math.hypot(dx, dy) or 1e-6
        nx, ny = -dy / L * t, dx / L * t
        quad = [(x1 + nx, y1 + ny), (x2 + nx, y2 + ny), (x2 - nx, y2 - ny), (x1 - nx, y1 - ny)]
        fill = tuple(int(round(255 * _clip(v, 0, 1))) for v in (c[1], c[2], c[3])) + (int(round(255 * a)),)
        if a >= 0.999:
            ImageDraw.Draw(self.im).polygon(quad, fill=fill)
        else:
            layer = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
            ImageDraw.Draw(layer).polygon(quad, fill=fill)
            self.im.alpha_composite(layer)
        self.record("line", o, (min(x1, x2), min(y1, y2), max(x1, x2), max(y1, y2)))

    def backdrop(self, f, r):
        """The tooltip backdrop: its dark fill and a thin gold rim."""
        x0, y0, x1, y1 = self.px_box(r)
        w, h = int(round(x1 - x0)), int(round(y1 - y0))
        if w < 2 or h < 2:
            return
        bc, ec = f["__backdropColor"], f["__backdropBorder"]
        a = self.tree.alpha(f)
        tile = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(tile)
        fill = tuple(int(255 * bc[i]) for i in (1, 2, 3)) + (int(255 * bc[4] * a),) if bc is not None else (14, 10, 6, 200)
        d.rounded_rectangle([2, 2, w - 3, h - 3], radius=5 * self.ss, fill=fill)
        rim = tuple(int(255 * ec[i]) for i in (1, 2, 3)) + (int(255 * ec[4] * a),) if ec is not None else (160, 124, 62, 230)
        d.rounded_rectangle([1, 1, w - 2, h - 2], radius=5 * self.ss, outline=rim, width=max(1, int(1.5 * self.ss)))
        self.composite(tile, x0, y0)
        self.standins["backdrop: the tooltip's, drawn plain"] = True

    def window(self, f):
        """What a frame that clips its children (a dungeon's map, opening) lets show of f."""
        w = f["__parent"]
        while w is not None:
            if w["__clips"]:
                r = self.tree.rect(w)
                return self.px_box(r) if r else None
            w = w["__parent"]

    def paint(self):
        for f, regs in self.tree.walk():
            self.clip = self.window(f)
            self.furniture(f, "under")
            for reg in regs:
                kind = reg["__kind"]
                layer = reg["__drawLayer"] or "ARTWORK"
                if layer == "HIGHLIGHT" or not self.tree.visible(reg):
                    continue
                if kind == "Texture":
                    self.texture(reg)
                elif kind == "Line":
                    self.line(reg)
                elif kind == "FontString":
                    self.text(reg)
            self.furniture(f, "over")
        return self.im.convert("RGB").resize(self.size, Image.LANCZOS)


def render(w, typ):
    root = w.lua.globals()["WarpathReplay"]
    tree = Tree(w, root, typ)
    p = Painter(tree)
    return p.paint(), p


# ---------------------------------------------------------------------------- the mock
SHOT_JS = """
<style>body.shot main>*:not(#frame){display:none!important}body.shot{overflow:hidden}
body.shot #frame{position:fixed;left:0;top:0;width:1002px;border:0;border-radius:0}body.shot #big{display:none!important}</style>
<script>
(async function(){
  await loaded; await new Promise(r=>setTimeout(r,300));
  const q=new URLSearchParams(location.hash.slice(1)),at=q.get('at');
  const S=show,nth=(f,n)=>S.ev.filter(f)[n-1],hop=k=>S.hops.find(h=>k.includes(h.kind));
  let v=parseFloat(at);
  if(at=='first-blood')v=nth(e=>e.kind=='kill',1).u+.35;
  if(at=='sixth-kill')v=nth(e=>e.kind=='kill',6).u+.35;
  if(at=='strikes-back')v=nth(e=>e.kind=='death'&&e.vs&&e.vs.k>0,1).u+.45;
  if(at=='crossing'){const h=hop(['zeppelin','boat']);v=(h.u0+h.u1)/2}
  if(at=='teleport'){const h=hop(['teleport','hearthstone']);v=h?h.u0+(h.u1-h.u0)*.3:0}
  if(at=='end')v=S.len-.1;
  for(let x=Math.max(0,v-1.5);x<v;x+=1/30){u=x;paint()}
  u=v;playing=false;paint();document.body.classList.add('shot');
})();
</script>"""


def chrome():
    for c in (os.environ.get("CHROME"), r"C:\Program Files\Google\Chrome\Application\chrome.exe",
              r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"):
        if c and Path(c).exists():
            return c


def mock_shot(at, out):
    """The mock at a moment, through headless Chrome; None if it can't."""
    exe = chrome()
    if not exe or not MOCK.exists():
        return None
    page = MOCK.with_name("moment.html")
    if not page.exists() or page.stat().st_mtime < MOCK.stat().st_mtime:
        page.write_text(MOCK.read_text(encoding="utf-8").replace("</body>", SHOT_JS + "</body>"), encoding="utf-8")
    with tempfile.TemporaryDirectory() as prof:
        subprocess.run([exe, "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--user-data-dir={prof}",
                        "--window-size=1002,668", "--virtual-time-budget=15000", f"--screenshot={out}",
                        page.as_uri() + f"#at={at}"], capture_output=True, timeout=120)
    return Image.open(out).convert("RGB").crop((0, 0, 1002, 668)) if Path(out).exists() else None


def seam(w, typ, which):
    """The replay's first frame (or its last, before it fades) beside the
    game's own map that it starts from (or hands over to)."""
    R = "ns.Replay"
    if which == "end":
        w.run(f"""local R = {R}
            R.phase, R.a = "play", 0
            R.Seek(R.S.len)
            local f = WarpathReplay.__scripts.OnUpdate
            f(WarpathReplay, 0)
            R.Close()
            local T = R.outT or 1   -- the closing move's own length (1.3 to 3 s)
            while R.a < T - 1e-6 do f(WarpathReplay, math.min(1 / 30, T - R.a)) end""")
        z = int(w.eval("ns.Replay.outZone"))
    else:
        z = int(w.eval("WorldMapFrame:GetMapID()"))
    w.run("WarpathReplay:SetAlpha(1)")
    img, p = render(w, typ)
    art = ASSETS / f"map{z}.jpg"
    real = Image.open(art).convert("RGB").resize(SIZE) if art.exists() else Image.new("RGB", SIZE, (60, 60, 60))
    return beside(caption(img, f"game, the replay's {'first' if which == 'start' else 'last'} frame (opaque)"),
                  caption(real, f"the game's own map of {z}, as the window shows it")), p


def caption(img, text):
    out = Image.new("RGB", (img.width, img.height + 26), (20, 16, 12))
    out.paste(img, (0, 26))
    try:
        f = ImageFont.truetype("arial.ttf", 15)
    except OSError:
        f = ImageFont.load_default()
    ImageDraw.Draw(out).text((8, 5), text, font=f, fill=(230, 215, 180))
    return out


def beside(a, b):
    out = Image.new("RGB", (a.width + b.width + 10, max(a.height, b.height)), (20, 16, 12))
    out.paste(a, (0, 0))
    out.paste(b, (a.width + 10, 0))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--night", required=True, help="a character's Warpath.lua (read only)")
    ap.add_argument("--start", default="2026-11-26 18:36", help="the campaign nearest this start")
    ap.add_argument("--at", help="a moment's name, or seconds into the replay")
    ap.add_argument("--moments", action="store_true", help="the six moments, each beside the mock")
    ap.add_argument("--stay", type=int, help="stay in this zone")
    ap.add_argument("--no-mock", action="store_true")
    ap.add_argument("--seam", choices=["start", "end"], help="the first or last frame beside the game's map")
    ap.add_argument("--from-map", type=int, help="the map open when it starts (default: the stay zone, or 1415)")
    ap.add_argument("--saved", action="store_true", help="the campaign is one of the favorites")
    ap.add_argument("--out")
    o = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if o.seam:
        w, typ = boot(o.night, o.start)
        play(w, o.stay, o.from_map or o.stay or 1415)
        img, p = seam(w, typ, o.seam)
        dest = Path(o.out) if o.out else OUT / f"seam-{o.seam}{'-' + str(o.stay) if o.stay else ''}.png"
        img.save(dest)
        print(dest, "| stand-ins:", ", ".join(sorted(p.standins)))
        return
    if o.saved:
        BEFORE.append("NIGHT.fav = 1")
    todo = MOMENTS if o.moments else [o.at or "first-blood"]
    for at in todo:
        try:
            at_v = float(at)
        except ValueError:
            at_v = at
        w, typ = boot(o.night, o.start)
        play(w, o.stay)
        u = moment_u(w, at_v)
        if u < 0:
            print(at, ": none in this campaign")
            continue
        tick_to(w, u)
        img, p = render(w, typ)
        label = f"game (harness render), {at} at {u:.1f} s of {float(w.eval('ns.Replay.S.len')):.0f}"
        img = caption(img, label)
        if not o.no_mock and not o.stay:
            m = mock_shot(at, OUT / f"mock-{at}.png")
            if m is not None:
                img = beside(img, caption(m, f"mock, {at}"))
        dest = Path(o.out) if o.out and len(todo) == 1 else OUT / f"replay-{at}.png"
        img.save(dest)
        print(dest, "| stand-ins:", ", ".join(sorted(p.standins)))


if __name__ == "__main__":
    main()
