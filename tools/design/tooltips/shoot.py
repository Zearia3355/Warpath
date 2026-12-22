"""Real tooltips, as the addon builds them: fires a target's OnEnter on a page of a real character's book and draws what
the client's GameTooltip would show, the emblem, bars and gold lines where BookTip.lua put them.

    python shoot.py Lethality-Starunner FRIZ.ttf border.png out.png "<page code, or ->" "<pattern its tooltip has>" [...pairs]
"""
import json
import os
import re
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve()
ROOT = HERE.parents[3]
S = 3
INLINE = re.compile(r"\|T([^:|]+):(\d+):(\d+):[^|]*\|t")


def pieces(text, col):
    """[(text or width, colour)]; colour codes and blank inline textures."""
    out, cur, i = [], col, 0
    for m in re.finditer(r"\|c(?:ff|FF)([0-9a-fA-F]{6})|\|r|(\|T[^|]+\|t)|\|H.*?\|h|\|h|([^|]+)", text):
        if m.group(1):
            cur = tuple(int(m.group(1)[k:k + 2], 16) for k in (0, 2, 4))
        elif m.group(2):
            out.append((int(INLINE.match(m.group(2)).group(3)), None))
        elif m.group(3):
            out.append((m.group(3), cur))
        elif m.group(0) == "|r":
            cur = col
    return out


class Drawer:
    def __init__(self, friz, border):
        self.friz, self.border, self.fonts = friz, border, {}

    def font(self, px):
        return self.fonts.setdefault(px, ImageFont.truetype(self.friz, px * S))

    def width(self, ps, px):
        return sum(p if c is None else self.font(px).getlength(p) / S for p, c in ps)

    def wrapped(self, ps, px, w):
        toks = [(x, c) for p, c in ps for x in (re.findall(r"\S+\s*|\s+", p) if c else [p])]
        lines, cur = [], []
        for t in toks:
            if cur and self.width(cur + [(t[0].rstrip(), t[1]) if t[1] else t], px) > w:
                lines.append(cur)
                cur = []
            cur.append(t)
        return lines + [cur]

    def draw(self, tip):
        rgb = lambda c: tuple(int(round(v * 255)) for v in c[:3])
        rows, w = [], 0
        for i, l in enumerate(tip["lines"]):
            px = 14 if i == 0 else 12
            a, b = pieces(l["l"], rgb(l["c"])), pieces(l["r"], rgb(l["c2"])) if l["r"] is not None else None
            rows.append([px, a, b, l["w"]])
            if not l["w"]:
                w = max(w, self.width(a, px) + (self.width(b, 12) + 18 if b else 0))
        w = max(w, min(230, max([self.width(r[1], r[0]) for r in rows if r[3]] or [0])))
        y, at = 10, []
        for r in rows:
            r.append(self.wrapped(r[1], r[0], w) if r[3] else [r[1]])
            at.append(y)
            y += len(r[4]) * r[0] + 2
        W, H = int(w + 20) + 1, int(y + 8)
        im = self.frame(W, H)
        for t in tip["tex"]:
            r = rows[t["n"] - 1]
            x = (10 if t["side"] == "Left" else W - 10 if t["rel"] == "RIGHT" else W - 10 - self.width(r[2], 12)) + t["x"]
            yy = at[t["n"] - 1] + (r[0] / 2 if t["rel"] == "RIGHT" else 0) - t["y"]
            tw = W - 10 - x if t["span"] else t["w"]
            box = [round(v * S) for v in (x, yy, x + tw, yy + t["h"])]
            if (t["file"] or "").startswith("Interface\\Icons"):   # the game's own icon, from WARPATH_ICONS, else a grey square
                icon = Path(os.environ.get("WARPATH_ICONS", "")) / (re.split(r"[\\/]", t["file"])[-1] + ".png")
                a = Image.open(icon).convert("RGB") if icon.is_file() else Image.new("RGB", (64, 64), (110, 110, 120))
                im.paste(a.resize((max(1, box[2] - box[0]), max(1, box[3] - box[1]))), box[:2])
            elif t["file"]:
                a = Image.open(ROOT / "Art/book" / (re.split(r"[\\/]", t["file"])[-1] + ".tga")).convert("RGBA")
                c = t["coord"]
                a = a.crop((round(c[0] * a.width), round(c[2] * a.height), round(c[1] * a.width), round(c[3] * a.height)))
                a = ImageChops.multiply(a, Image.new("RGBA", a.size, rgb(t["tint"]) + (255,))).resize((box[2] - box[0], box[3] - box[1]), Image.LANCZOS)
                im.alpha_composite(a, (box[0], box[1]))
            else:
                lay = Image.new("RGBA", (max(1, box[2] - box[0]), max(1, box[3] - box[1])), rgb(t["color"]) + (int(t["color"][3] * 255),))
                im.alpha_composite(lay, (box[0], box[1]))
        d = ImageDraw.Draw(im)

        def put(ps, x, yy, px):
            for p, c in ps:
                if c is None:
                    x += p
                    continue
                base = (yy + px * 0.86) * S
                d.text((x * S + S, base + S), p, font=self.font(px), fill=(0, 0, 0, 255), anchor="ls")
                d.text((x * S, base), p, font=self.font(px), fill=c + (255,), anchor="ls")
                x += self.font(px).getlength(p) / S
        for r, yy in zip(rows, at):
            for k, ln in enumerate(r[4]):
                put(ln, 10, yy + k * r[0], r[0])
            if r[2]:
                put(r[2], W - 10 - self.width(r[2], 12), yy, 12)
        return im

    def frame(self, W, H):
        im = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
        ImageDraw.Draw(im).rounded_rectangle([3 * S, 3 * S, (W - 3) * S, (H - 3) * S], 2 * S, fill=(17, 17, 33, 238))
        b = Image.open(self.border).convert("RGBA")
        b = ImageChops.multiply(b, Image.new("RGBA", b.size, (255, 209, 0, 255)))
        E, p = 16, [b.crop((i * 16, 0, i * 16 + 16, 16)) for i in range(8)]
        rs = lambda x, w, h: x.resize((max(1, int(w * S)), max(1, int(h * S))), Image.LANCZOS)
        im.alpha_composite(rs(p[0], E, max(1, H - 2 * E)), (0, E * S))
        im.alpha_composite(rs(p[1], E, max(1, H - 2 * E)), ((W - E) * S, E * S))
        im.alpha_composite(rs(p[2].rotate(-90), W - 2 * E, E), (E * S, 0))
        im.alpha_composite(rs(p[3].rotate(-90), W - 2 * E, E), (E * S, (H - E) * S))
        for q, o in zip(p[4:], ((0, 0), (W - E, 0), (0, H - E), (W - E, H - E))):
            im.alpha_composite(rs(q, E, E), (o[0] * S, o[1] * S))
        return im


def sheet(ims, cols=4, bg=(120, 104, 80)):
    colw = [0] * cols
    rows = [ims[i:i + cols] for i in range(0, len(ims), cols)]
    for r in rows:
        for i, im in enumerate(r):
            colw[i] = max(colw[i], im.width)
    out = Image.new("RGB", (sum(colw) + 30 * (cols + 1), sum(max(i.height for i in r) + 30 for r in rows) + 30), bg)
    y = 30
    for r in rows:
        x = 30
        for i, im in enumerate(r):
            out.paste(im, (x, y), im)
            x += colw[i] + 30
        y += max(i.height for i in r) + 30
    return out


def main():
    sys.path.insert(0, str(HERE.parent))
    import inventory as I
    char, friz, border, out, rest = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5:]
    wow, _ = I.boot(char)
    wow.run((ROOT / "tools/harness/tooltip_sim.lua").read_text(encoding="utf-8"))
    dr, ims = Drawer(friz, border), []
    page = None
    for code, target in zip(rest[::2], rest[1::2]):
        if code != page and code != "-":
            wow.run(code)
            page = code
        got = wow.eval("(function() local f = __FIND([==[" + target + "]==]) GameTooltip:Hide() if f then f:GetScript('OnEnter')(f) end return __TT() end)()")
        if not got:
            print("no tooltip:", target)
            continue
        print("----\n" + wow.eval("__TIPTEXT()"))
        ims.append(dr.draw(json.loads(got)))
    sheet(ims).save(out)


if __name__ == "__main__":
    main()
