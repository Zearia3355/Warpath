"""The Farming tab from a real save (read only), and the Dungeons page beside it, drawn by the real code.
    python tools/design/farming/times.py <Warpath.lua> <account Warpath.lua> <out.png> [now, as a time]"""
import sys
from pathlib import Path
HERE = Path(__file__).resolve()
sys.path.insert(0, str(HERE.parents[2] / "harness"))
import book_render as B
from PIL import Image, ImageDraw, ImageFont

_caps = B.Type.caps_k
B.Type.caps_k = lambda self, path, s: 1.0 if B.re.fullmatch(r"\d+:\d\d [AP]M", s or "") else _caps(self, path, s)
_wow = B.Wow
B.Wow = lambda **kw: _wow(**{**kw, "player": {**kw["player"], "realm": "Starunner"}})
w, typ = B.boot(Path(sys.argv[1]), Path(sys.argv[2]), "Lethality", int(sys.argv[4]) if len(sys.argv) > 4 else 1798679435, "game", faction="Horde")
B.open_book(w, "dungeons")
F = lambda px, b=True: ImageFont.truetype("C:/Windows/Fonts/" + ("segoeuib.ttf" if b else "segoeui.ttf"), px)

def shot(lua):
    w.run(lua + " ns.Chron.Render()")
    p = B.render_book(w, typ)[1]
    t = [r for r in p.records if r["kind"] == "text" and (r.get("text") or "").strip()]
    for i, a in enumerate(t):
        for b in t[i + 1:]:
            A, C = a["box"], b["box"]
            if A[0] < C[2] - .5 and C[0] < A[2] - .5 and A[1] < C[3] - 3 and C[1] < A[3] - 3 and a["text"] != b["text"] and not a["clip"] and not b["clip"] and len(a["text"]) + len(b["text"]) > 7:
                print("OVERLAP", a["text"], "|", b["text"])
    return p.im.convert("RGB")
main = shot("ns.ChronDungeons.Open(209) ns.ChronDungeons.Topic('farm')")
SMALL = [("Gold a run", "gold"), ("Outside", "outside"), ("Mobs a run", "mobs")]
parts = [(n, shot(f"ns.ChronDungeons.state.farm.metric = '{k}'")) for n, k in SMALL]
over = shot("ns.ChronDungeons.Open(nil)")
W, H = main.size
box = (int(W * .06), int(H * .55), int(W * .485), int(H * .765))
sheet = Image.new("RGB", (W * 2 + 60, H + 70 + box[3] - box[1] + 90), (24, 22, 18))
d = ImageDraw.Draw(sheet)
for x, im, s in ((0, main, "The Farming tab, from your own save (3.11.1-test31)"), (W + 60, over, "The Dungeons page, whose colours it now has")):
    d.text((x + W / 2, 36), s, font=F(30), fill=(255, 196, 60), anchor="mm")
    sheet.paste(im, (x, 70))
for i, (n, im) in enumerate(parts):
    x = 60 + i * (box[2] - box[0] + 50)
    d.text((x, H + 70 + 28), f'Click "{n}"', font=F(26), fill=(240, 232, 214), anchor="lm")
    sheet.paste(im.crop(box), (x, H + 70 + 55))
sheet.save(sys.argv[3])
print(sheet.size)
e = w.H.errors
for i in range(1, len(e or []) + 1): print("LUA ERROR", e[i])
