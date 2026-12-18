# relief-pointer.tga (3.10 charts): the best figure's pointer, a small downward
# wedge with engraver's hatch lines, white on clear, tinted in code.
# python tools/art/relief_art.py Art/book
import sys
from PIL import Image, ImageDraw
out = sys.argv[1]
S = 4
def save(im, name, size):
    im = im.resize(size, Image.LANCZOS)
    im.save(f"{out}/{name}.tga", compression="tga_rle")
# pointer 16x16: a wedge pointing down, hatched
im = Image.new("RGBA", (64, 64), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.polygon([(4, 6), (60, 6), (32, 60)], fill=(255, 255, 255, 110), outline=(255, 255, 255, 255))
d.line([(4, 6), (60, 6), (32, 60), (4, 6)], fill=(255, 255, 255, 255), width=5)
for y in range(14, 56, 8):
    d.line([(0, y), (64, y)], fill=(0, 0, 0, 0), width=1)
for y in range(12, 52, 8):
    half = (60 - y) * 28 / 54
    d.line([(32 - half, y), (32 + half, y)], fill=(255, 255, 255, 255), width=3)
save(im, "relief-pointer", (16, 16))
