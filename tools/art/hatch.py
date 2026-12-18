"""Copperplate hatch (3.10 concept A): Art/book/hatch.tga, 512 x 512, white on clear, tinted in code.
  0..255 x 0..255   : single diagonal engraving, 4 px period ("/")
  256..511 x 0..255 : cross-hatch: the same "/" every 4 px, crossed by "\\" every 8 px
  0..511, row 300   : the dashed rule (4 on, 3 off)
Every pattern repeats every 16 px, so a bar's texcoords start at (x mod 16, y mod 16)
and neighbouring bars' lines meet as one plate."""
import sys, random
from PIL import Image, ImageDraw
S = 4                      # drawn at 4x, then downsampled: an engraver's soft-edged line
W = H = 512
im = Image.new("L", (W * S, H * S), 0)
d = ImageDraw.Draw(im)
rnd = random.Random(310)
def diag(x0, x1, sign, per=4, wk=1.05):
    for k in range(-256, 512 + 256, per):
        # line x + y = k ("/") or x - y = k ("\"), clipped to the half; width swells slightly (burin pressure)
        w = S * (wk + 0.25 * rnd.random())
        if sign > 0: a, b = (k, 0), (k - 256, 256)
        else: a, b = (k, 0), (k + 256, 256)
        d.line([(a[0] * S, a[1] * S), (b[0] * S, b[1] * S)], fill=255, width=int(round(w)))
left = Image.new("L", (256 * S, 256 * S), 0); d = ImageDraw.Draw(left); diag(0, 256, 1)
cross = Image.new("L", (256 * S, 256 * S), 0); d = ImageDraw.Draw(cross); diag(0, 256, 1, 4, 1.05); diag(0, 256, -1, 8, 0.8)
im.paste(left, (0, 0)); im.paste(cross, (256 * S, 0))
d = ImageDraw.Draw(im)
for x in range(0, W, 7):
    d.rectangle([x * S, 300 * S, (x + 4) * S - 1, 301 * S - 1], fill=255)
a = im.resize((W, H), Image.LANCZOS)
out = Image.merge("RGBA", (Image.new("L", (W, H), 255),) * 3 + (a,))
out.save(sys.argv[1], compression="tga_rle")
