"""Farming as built: made-up runs played through the real recorder, drawn by the real code.
    python tools/design/farming/built.py <out folder> [game|worst] [page|overlay|check]"""
import sys
from pathlib import Path
HERE = Path(__file__).resolve()
sys.path.insert(0, str(HERE.parents[2] / "harness"))
import book_render as B
from PIL import Image, ImageDraw, ImageFont

# the renderer widens strings that are all capitals; "12:47 PM" is mostly figures
_caps = B.Type.caps_k
B.Type.caps_k = lambda self, path, s: 1.0 if B.re.fullmatch(r"\d+:\d\d [AP]M", s or "") else _caps(self, path, s)

OUT = Path(sys.argv[1])
FONTS = sys.argv[2] if len(sys.argv) > 2 else "game"
WHAT = sys.argv[3] if len(sys.argv) > 3 else "all"
NOW = 1798664400
def m(a, b): return a * 60 + b
S, L = 7, 10
TODAY = [(S, m(10,52), 1412, 110), (S, m(11,24), 1385, 95), (L, m(22,16), 1930, 215), (S, m(11,8), 1440, 100),
         (L, m(21,47), 1874, 190), (S, m(10,41), 1402, 100)]
EARLIER = [
    (6, 23400, [(S, m(12,44), 1340, 140), (S, m(12,2), 1366, 120), (S, m(11,50), 1383, 200)]),
    (4, 28800, [(L, m(23,40), 1850, 325), (L, m(22,55), 1894, 150)]),
    (3, 19800, [(S, m(12,10), 1371, 110), (L, m(22,45), 1868, 200), (S, m(11,38), 1409, 85), (L, m(22,8), 1912, 150), (S, m(11,15), 1398, 120)]),
    (2, 25200, [(L, m(23,4), 1885, 150), (L, m(21,52), 1921, 240), (L, m(22,30), 1902, 130), (L, m(21,40), 1936, 170)]),
    (1, 7200, [(S, m(11,20), 1390, 90), (S, m(10,55), 1435, 75), (S, m(11,31), 1378, 260), (S, m(10,48), 1402, 80), (S, m(11,5), 1416, 95), (S, m(11,12), 1387, 240)]),
]
NORMAL = [(9, 0, m(41, 10), 1602), (8, 4000, m(38, 24), 1455), (7, 9000, m(36, 2), 1710), (5, 0, m(39, 47), 1533)]
SHORT = ["Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah", "Hydromancer Velratha", "Gahz'rilla", "Ruuzlu", "Chief Ukorz Sandscalp"]
LONG = SHORT[:3] + ["Nekrum Gutchewer", "Shadowpriest Sezz'ziz", "Sergeant Bly"] + SHORT[3:]

STUB = """
HK = __H
IN, MONEY = false, 100
GetInstanceInfo = function() if IN then return "Zul'Farrak", "party", 1, "Normal", 5, 0, false, 209 end return "Kalimdor", "none", 0, "", 0, 0, false, 1 end
IsInInstance = function() if IN then return true, "party" end return false, "none" end
GetMoney = function() return MONEY end
INSTANCE_RESET_SUCCESS = "%s has been reset."
"""

class Play:
    def __init__(self, at=NOW, hud=False):
        self.w, self.typ = B.boot(None, None, "Tester", NOW - 10 * 86400, FONTS, faction="Horde")
        self.w.run(STUB)
        self.w.fire("PLAYER_ENTERING_WORLD", False, True)
    def at(self, t): self.w.H.now = t
    def door(self, inside):
        self.w.run("IN = %s ns.S.inInstance = IN" % ("true" if inside else "false"))
        self.w.fire("ZONE_CHANGED_NEW_AREA")
    def run(self, t, names, length, copper, upto=None, stop=True):
        """In at t; the clock runs `length` from the first fight; out right after the last boss."""
        w = self.w
        self.at(t); self.door(True)
        w.fire("PLAYER_REGEN_DISABLED")
        for i, b in enumerate(names):
            end = t + length * (i + 1) // len(names)
            if upto and end > upto: break
            self.at(end - 25 - i); w.fire("ENCOUNTER_START", 1, b, 1, 5)
            self.at(end); w.fire("ENCOUNTER_END", 1, b, 1, 5, 1)
            for _ in range(12): w.fire("PARTY_KILL", "a", "b")
            w.run("MONEY = MONEY + %d" % (copper // len(names))); w.fire("PLAYER_MONEY")
        if stop:
            self.at(t + length); self.door(False)
            self.at(t + length + 30); w.fire("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.")
    def farm(self, t0, runs, upto=None):
        self.at(t0); self.w.run("ns.Farm.Start()")
        t = t0 + 40
        for i, (n, length, silver, gap) in enumerate(runs):
            last = upto is not None and i == len(runs) - 1
            self.run(t, LONG if n == L else SHORT, length, silver * 100, t + upto if last else None, not last)
            if last: self.at(t + upto); return
            t += length + gap
        self.at(t)
    def history(self):
        for d, off, length, silver in NORMAL: self.run(NOW - d * 86400 + off, LONG, length, silver * 100)
        for d, off, runs in EARLIER:
            self.farm(NOW - d * 86400 + off, runs)
            self.w.run("ns.Farm.Stop()")
    def errors(self):
        e = self.w.H.errors
        for i in range(1, len(e or []) + 1): print("LUA ERROR", e[i])
T0 = NOW - 40 - sum(r[1] + r[3] for r in TODAY)

def clash(p, x0, x1):
    t = [r for r in p.records if r["kind"] == "text" and r["box"][0] >= x0 and r["box"][2] <= x1 + 60]
    print("texts checked", len(t))
    for i, a in enumerate(t):
        if a["box"][2] > x1: print("PAST THE EDGE", a.get("text"), a["box"])
        for b in t[i + 1:]:
            A, C = a["box"], b["box"]
            if A[0] < C[2] - .5 and C[0] < A[2] - .5 and A[1] < C[3] - 2 and C[1] < A[3] - 2 and a.get("text") != b.get("text"):
                print("OVERLAP", a.get("text"), "|", b.get("text"), A, C)

if WHAT in ("all", "page"):
    p = Play(); p.history(); p.farm(T0, TODAY)
    B.open_book(p.w, "dungeons")
    for topic in ("farm", "runs"):
        p.w.run("ns.ChronDungeons.Open(209) ns.ChronDungeons.Topic('%s') ns.Chron.Render()" % topic)
        img, painter = B.render_book(p.w, p.typ)
        clash(painter, 590, 992)
        name = "farming-built-page.png" if topic == "farm" else "farming-built-runs.png"
        painter.im.convert("RGB").save(OUT / (name if FONTS == "game" else FONTS + "-" + name))
    p.errors()

def edge(self, f, r):          # the game's tooltip backdrop: dark face, thin gold edge (visual language 6b)
    x0, y0, x1, y1 = self.px_box(r)
    w, h = int(round(x1 - x0)), int(round(y1 - y0))
    tile = self.tile(w, h); k = self.ss
    ImageDraw.Draw(tile).rounded_rectangle([2*k, 2*k, w-1-2*k, h-1-2*k], 5*k, fill=(13, 8, 5, 217), outline=(255, 209, 0, 230), width=max(1, k))
    self.composite(tile, x0, y0)
SS = 3
U = B.SCALE * SS
def shot(p, name):
    B.Painter.backdrop = edge
    tree = B.Tree(p.w, p.w.lua.globals()[name], p.typ)
    q = B.Painter(tree, (0, 0), SS)
    r = tree.rect(tree.root)
    q.paint(); p.errors()
    print("--", name, [round(v) for v in r[2:4]])
    clash(q, 0, (r[2] - 8) * B.SCALE)
    return q.im.convert("RGB").crop((0, 0, int(round(r[2] * U)), int(round(r[3] * U))))

if WHAT in ("all", "overlay", "totals"):
    BIG = "if HK.big then ns.db.farm.gold = 12849900 local r = ns.db.run if r then r.gold = 1284500 r.goods = 0 else local l = ns.Deeds.Rec().dg[209].log l[#l].gold = 1284500 end end if HK.big and ns.db.run then ns.db.run.kills = 248 ns.db.run.go = time() - 6120 end if HK.name and ns.db.run then ns.db.run.name = HK.name end"
    GROUP = "if HK.many then IsInGroup = function() return true end end"
    def dungeon(on, width=None, big=False, many=False, name=None):
        p = Play()
        p.w.H.big, p.w.H.many, p.w.H.name = big, many, name
        if name: p.w.run("ns.Mugs.Total = function() return 128 end if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end")
        if on: p.farm(T0, TODAY, 425)
        else: p.run(NOW, SHORT, m(11, 0), 14000, NOW + 425, False); p.at(NOW + 425)
        p.w.run(BIG + " " + GROUP + " ns.HudInstance.Refresh()")
        if width: p.w.run("for _, k in ipairs({\"rule\", \"row2\", \"row3\"}) do if WarpathDungeonHUD[k] then WarpathDungeonHUD[k]:SetWidth(%d) end end WarpathDungeonHUD.curW = %d WarpathDungeonHUD:SetWidth(%d) ns.HudInstance.Refresh()" % (width - 24, width, width))
        return shot(p, "WarpathDungeonHUD")
    def table(on, width=None, first=False, big=False, many=False):
        p = Play()
        p.w.H.big, p.w.H.many = big, many
        if first: p.at(NOW - 95); p.w.run("ns.Farm.Start()"); p.at(NOW)
        elif on: p.farm(T0, TODAY)
        p.at(NOW)
        p.w.run(BIG + " " + GROUP)
        p.w.H.player.mapID = 1446
        p.w.run("""ns.session.kills, ns.session.deaths, ns.session.streak, ns.session.yards = 3, 1, 2, 4.6 * 1760
ns.db.maps[1446] = ns.db.maps[1446] or { yards = 0, kills = 0, pdeaths = 0 }
ns.db.maps[1446].kills, ns.db.maps[1446].pdeaths = 12, 7
ns.db.bestStreak, ns.db.yards = 14, 412 * 1760
%s WarpathHUD:Show() ns.UpdateHUD()""" % ("ns.S.hud.curW = %d" % width if width else ""))
        return shot(p, "WarpathHUD")
    cols = [("Dungeon overlay", "Farming off", dungeon(False)), ("Dungeon overlay", "Farming", dungeon(True)), ("Dungeon overlay", "Farming, narrowest", dungeon(True, 176)),
            ("War table", "Farming off", table(False)), ("War table", "Farming, between runs", table(True)), ("War table", "Farming, narrowest", table(True, 200)), ("War table", "Just started, outside", table(True, None, True))]
    if WHAT == "totals":
        cols = [("Dungeon overlay", "Farming", dungeon(True)), ("Dungeon overlay", "In a group", dungeon(True, None, False, True)), ("Dungeon overlay", "Large sums", dungeon(True, None, True)),
                ("Dungeon overlay", "Large, narrowest", dungeon(True, 176, True, False, "Temple of Ahn'Qiraj")), ("War table", "Between runs", table(True)), ("War table", "In a group", table(True, None, False, False, True)),
                ("War table", "Large, narrowest", table(True, 200, False, True)), ("War table", "Before the first run", table(True, None, True))]
    BG, GAP = (24, 22, 18), 60
    f = lambda px, b=True: ImageFont.truetype("C:/Windows/Fonts/" + ("segoeuib.ttf" if b else "segoeui.ttf"), px)
    sheet = Image.new("RGB", (GAP + sum(i.width + GAP for *_, i in cols), 230 + max(i.height for *_, i in cols) + 50), BG)
    d, x = ImageDraw.Draw(sheet), GAP
    d.text((sheet.width / 2, 45), "EXAMPLE NUMBERS, DRAWN BY THE REAL CODE", font=f(50), fill=(255, 196, 60), anchor="mm")
    for t, sub, im in cols:
        d.text((x, 125), t, font=f(42), fill=(240, 232, 214), anchor="lm")
        d.text((x, 180), sub, font=f(32, False), fill=(190, 182, 166), anchor="lm")
        sheet.paste(im, (x, 225)); x += im.width + GAP
    name = "farm-totals.png" if WHAT == "totals" else "farming-built-overlay.png"
    sheet.save(OUT / (name if FONTS == "game" else FONTS + "-" + name))
