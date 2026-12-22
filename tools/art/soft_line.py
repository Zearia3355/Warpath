# soft-line.tga: a line's cross-section for the dungeon chart (Joe, 2026-12-22:
# "chart line quality is also jagged"). A turned strip of plain colour has hard
# stepped edges in the client; this one is white, full in the middle and fading
# to clear at its long edges, so its slope is smoothed. 8 x 8, drawn a little
# wider than the line it makes (BookPen.lua, Pen:Stroke), tinted there.
import sys
from PIL import Image
ROWS = (0, 90, 215, 255, 255, 215, 90, 0)
im = Image.new("RGBA", (8, 8))
for y, a in enumerate(ROWS):
    for x in range(8):
        im.putpixel((x, y), (255, 255, 255, a))
im.save(sys.argv[1])
