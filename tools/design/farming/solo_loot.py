"""A solo run's boss loot on the Runs page: a made-up Zul'Farrak run played through the real recorder, drawn by the real code.
    python tools/design/farming/solo_loot.py <out.png> [real|worst|none|old|rolls] [tip: the boss or "run"]"""
import sys
from pathlib import Path
HERE = Path(__file__).resolve()
sys.path.insert(0, str(HERE.parents[2] / "harness"))
import book_render as B
import test_boss_loot as T
import test_farm

OUT, WHAT = Path(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else "real"
NAMES = {9640: "Vice Grips of Holy Wrath", 274641: "Theka's Last Breath", 274642: "Blood Ritual Ring", 4338: "Mageweave Cloth", 9479: "Embrace of the Lycan",
         9476: "Big Bad Pauldrons", 274651: "Zealot Plate", 9469: "Gahz'rilla Scale Armor"}
T.ITEMS.update({k: (T.ITEMS[k][0], v) for k, v in NAMES.items()})
EXTRA = []
if WHAT == "worst":
    for i, (boss, items) in enumerate(T.SOLO):
        for k in range(3):
            T.ITEMS[40000 + i * 10 + k] = (1 + k, f"Bloodied Sandfury Ceremonial {('Vambraces', 'Spaulders', 'Breastplate')[k]}")
            items.append((40000 + i * 10 + k, 5))


class Play(T.Base):
    def boot(self):
        self.w, self.typ = B.boot(None, None, "Tester", 1798656000, "game", faction="Horde")
        self.w.lua.execute(test_farm.STUBS, self.w.H)
        self.H = self.w.H
        self.stub()
        self.w.fire("PLAYER_ENTERING_WORLD", False, True)
    def runTest(self): pass


p = Play()
p.boot()
if WHAT in ("none", "rolls"):
    p.enter(); p.fight(); p.boss("Antu'sul")
    if WHAT == "rolls":
        T.Rolls.drop(p, 1, T.VICE); p.loot("Antu'sul", T.CLOTH)
    p.leave(); p.w.advance(60); p.reset()
else: p.solo()
if WHAT == "old": p.w.run(f"{p.last()}.looted = nil")
B.open_book(p.w, "dungeons")
p.w.run("ns.ChronDungeons.Open(209) ns.ChronDungeons.Topic('runs') ns.Chron.Render()")
img, painter = B.render_book(p.w, p.typ)
OUT.parent.mkdir(parents=True, exist_ok=True)
painter.im.convert("RGB").save(OUT)
print(OUT, painter.im.size)
print([r.get("text") for r in painter.records if r["kind"] == "text" and r["box"][1] > 540 and r["box"][0] > 600])
e = p.H.errors
for i in range(1, len(e or []) + 1): print("LUA ERROR", e[i])
