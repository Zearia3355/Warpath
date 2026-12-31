"""The run's counters on the dungeon overlay, drawn by the real code (made-up numbers).
    python tools/design/farming/counters.py <out.png> [game|worst] [width] [height]"""
import sys
from pathlib import Path
out, FONTS = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "game"
W = int(sys.argv[3]) if len(sys.argv) > 3 else 185
H = int(sys.argv[4]) if len(sys.argv) > 4 else 89
sys.argv = ["built.py", str(Path(out).parent), FONTS, "none"]
exec(open(Path(__file__).resolve().parent / "built.py", encoding="utf-8").read().replace("Path(__file__)", "Path(%r)" % __file__).split("if WHAT in (\"all\", \"overlay\", \"totals\"):")[0])
CASES = [(0, 0, 48, 4), (0, 2, 131, 7), (12, 25, 248, 10)]
EARLIER = [0, 0, 238]     # farming: bosses of the farm's finished runs, on top (made up)
ims = []
for farm in (True, False):
    for (wipes, deaths, mobs, bosses), earlier in zip(CASES, EARLIER):
        p = Play()
        if farm: p.farm(T0, TODAY[:1] + TODAY[-1:], 425)
        else: p.run(NOW, SHORT, m(11, 0), 14000, NOW + 425, False); p.at(NOW + 425)
        if farm and earlier: p.w.run("local B = ns.Farm.Bosses ns.Farm.Bosses = function() return B() + %d end" % earlier)
        p.w.run("""local r = ns.db.run WarpathDungeonHUD.rule:SetWidth(%d) r.wipes, r.deaths, r.kills = %d, %d, %d
            local L = ns.Deeds.Live() for i = 1, #L.bossList do r.bosses[i] = i <= %d and { name = L.bossList[i], t = time() } or nil end
            ns.HudInstance.Refresh() WarpathDungeonHUD.curW, WarpathDungeonHUD.curH = %d, %d WarpathDungeonHUD:SetWidth(%d) ns.HudInstance.Refresh()""" % (W - 24, wipes, deaths, mobs, bosses, W, H, W))
        ims.append(shot(p, "WarpathDungeonHUD"))
sheet = Image.new("RGB", (sum(i.width + 30 for i in ims[:3]) + 30, max(i.height for i in ims) * 2 + 90), (60, 66, 58))
x, y = 30, 30
for i, im in enumerate(ims):
    if i == 3: x, y = 30, 60 + max(i.height for i in ims)
    sheet.paste(im, (x, y)); x += im.width + 30
sheet.save(out)
