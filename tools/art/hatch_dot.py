# hatch-dot.tga: the trend line's dot in A's bar style (Joe 18:48Z): a disc of
# diagonal "/" hatching (1 px lines every 3 px, as on the bars) over a faint
# wash, inside a 1 px ink ring. White on clear, tinted by result with
# SetVertexColor; the ring is mid grey, so the tint makes it a darker shade of the dot's own
# colour, not near-black (Joe 00:57Z Dec 18). 64 px art shown at 5 px (Joe 19:11Z, 19:13Z: smaller).
import sys
from PIL import Image, ImageDraw
S, N, PX = 320, 64, 64          # 320 = 5 screen px of 64 texels
im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).ellipse((8, 8, S - 8, S - 8), fill=255)
fill = Image.new("RGBA", (S, S), (255, 255, 255, 45))
d = ImageDraw.Draw(fill)
for k in range(-S, 2 * S, 3 * PX):
    d.line((k, S, k + S, 0), fill=(255, 255, 255, 255), width=int(PX * 1.3))
im.paste(fill, (0, 0), mask)
ring = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(ring).ellipse((8, 8, S - 8, S - 8), outline=(120, 120, 120, 255), width=int(PX * 0.8))
im = Image.alpha_composite(im, ring).resize((N, N), Image.LANCZOS)
im.save(sys.argv[1], compression="tga_rle")
