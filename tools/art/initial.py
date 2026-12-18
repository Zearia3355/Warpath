"""Art/book/initial.tga (64x64): the illuminated initial's pen art, drawn at true size (1 texel = 1 render px).
Cells: curl (0,0,12,12) a gilt filigree curl for a field's top-left corner (flip for the others);
sprig (16,0,32,16) the rubric pen sprig off a title initial's top-left corner (box corner at cell x 16, y 0);
tail (54,0,64,64) the scribe's pen tail down the margin beside the drop cap (panel's left edge at cell x 16, top at y 0).
Colours are baked (no vertex tint). Drawn by us, MIT.  usage: python3 gen_initial.py OUT.tga"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image
import initial_kit as K

FIL = (214, 168, 76)
GOLD = K.LEAF["face"]
RUB = K.RUBRIC


def draw():
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    # curl: a tightening spiral round (6, 6), opening toward the field's middle, and its seed dot
    K.hairline(im, K.spiral(5.5, 5.5, 3.6, turns=1.1, a0=0.2, sense=1, n=40), FIL, 0.6, 0.85)
    K.dot(im, 5.5, 5.5, 0.7, FIL, 0.85)
    # sprig: out of the box's left edge 4 px down, a stroke curving out and down, curling at its end
    ox, oy = 32, 0
    K.hairline(im, K.bez((ox, oy + 4), (ox - 5, oy + 3), (ox - 9, oy + 7), (ox - 9, oy + 12), 24), RUB, 1.0, 0.9)
    K.hairline(im, K.spiral(ox - 6.5, oy + 12.5, 2.4, turns=1.1, a0=math.pi, sense=-1, n=30), RUB, 0.9, 0.9)
    K.dot(im, ox - 4, oy + 2.5, 0.9, GOLD, 0.95)
    # tail (cell 54..64): out of the panel's left edge 4 px down, down the margin 5 px out (the art stays
    # 10 px wide, so it ends 1 px inside the etched margin line), three gilt-tipped sprigs, a closing curl
    ox = 64
    tx = ox - 5
    K.hairline(im, K.bez((ox, 4), (tx - 1, 4), (tx, 8), (tx, 14), 20), RUB, 1.1, 0.9)
    K.hairline(im, K.bez((tx, 14), (tx - 1, 28), (tx + 1, 42), (tx, 54), 30), RUB, 1.1, 0.9)
    K.hairline(im, K.spiral(tx - 1.6, 56.2, 2.2, turns=1.2, a0=0.0, sense=1, n=40), RUB, 0.9, 0.9)
    for yy in (18, 30, 42):
        K.hairline(im, K.bez((tx, yy), (tx - 2, yy - 1), (tx - 4, yy + 1), (tx - 3, yy + 3.5), 14), RUB, 0.8, 0.85)
        K.dot(im, tx - 3, yy + 3.5, 0.9, GOLD, 0.95)
    return im


if __name__ == "__main__":
    out = sys.argv[1]
    im = draw()
    im.save(out)
    im.resize((256, 256), Image.NEAREST).save(out.replace(".tga", "-4x.png"))
    print(out)
