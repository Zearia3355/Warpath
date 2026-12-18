# chart-kind.tga: the two glyphs on a chart's view chip (Joe 05:55Z Dec 18:
# "a small toggle icon" by each chart's heading). 128 x 64, two 64 px cells,
# each cell is a 12 x 12 pixel grid, each grid pixel
# 5 texels (60 px used, 2 px clear each side), shown at 12 screen px.
# Left: bars (three columns on a base rule). Right: line and dots.
# White on clear, tinted sepia (rest) or rubric (hover) with SetVertexColor.
import sys
from PIL import Image, ImageDraw
U, OFF = 5, 2              # texels a grid pixel; cell margin
im = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
W = (255, 255, 255, 255)
def px(cell, x0, y0, x1, y1, a=255):   # grid rect, inclusive, in cell
    ox = cell * 64 + OFF
    d.rectangle((ox + x0 * U, OFF + y0 * U, ox + (x1 + 1) * U - 1, OFF + (y1 + 1) * U - 1), fill=(255, 255, 255, a))
# bars: columns 3 px wide at x 1-3, 5-7, 9-11 (heights 6, 10, 8), outlined
# with a faint face (the engraved columns' wash), on a base rule at row 11
for (xa, xb, top) in ((0, 2, 6), (4, 6, 1), (8, 10, 4)):
    px(0, xa, top, xb, 10, 110)
    px(0, xa, top, xb, top)
    px(0, xa, top, xa, 10)
    px(0, xb, top, xb, 10)
px(0, 0, 11, 11, 11)
# line: a polyline through four points, a 3 px dot at each, the base rule
pts = [(1, 8), (4, 4), (7, 6), (10, 1)]
ox = 64 + OFF
c = lambda p: (ox + p[0] * U + U / 2, OFF + p[1] * U + U / 2)
d.line([c(p) for p in pts], fill=W, width=int(U * 1.1))
for p in pts:
    x, y = c(p)
    d.ellipse((x - 1.5 * U, y - 1.5 * U, x + 1.5 * U, y + 1.5 * U), fill=W)
px(1, 0, 11, 11, 11)
im.save(sys.argv[1], compression="tga_rle")
