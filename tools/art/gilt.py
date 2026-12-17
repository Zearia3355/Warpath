"""Gold-leaf titles (3.9.0, style guide 6k): the illuminated initial's art.

Writes Art/book/gilt.tga (512 x 128), four cells:
  x   0-128  square ground  (title initial; grey, tinted in Lua by vertex colour)
  x 128-256  square frame   (gilt fillet + inner hairline, full colour)
  x 256-320  tall ground    (the Campaigns prose initial, 1:2)
  x 320-384  tall frame
The ground is grey 0.70 with a faint grain, so a vertex colour of ink/0.70
gives the ink exactly.
Drawn by us (Pillow + numpy), MIT.  Usage: python3 tools/art/gilt.py [out.tga]
"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

BASE = 0.70
RAMP = [(0.0, (90, 54, 10)), (0.35, (140, 96, 28)), (0.55, (190, 140, 50)),
        (0.80, (222, 176, 80)), (1.0, (240, 204, 112))]


def ramp(v):
    v = np.clip(v, 0, 1)
    out = np.zeros(v.shape + (3,), np.float32)
    for (a, ca), (b, cb) in zip(RAMP, RAMP[1:]):
        m = (v >= a) & (v <= b)
        t = ((v - a) / (b - a))[m][:, None]
        out[m] = np.array(ca) * (1 - t) + np.array(cb) * t
    return out


def ground(w, h, seed):
    rng = np.random.default_rng(seed)
    g = np.full((h, w), BASE, np.float32)
    noise = Image.fromarray((rng.random((h // 8 + 1, w // 8 + 1)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    g += (np.asarray(noise).astype(np.float32) / 255 - 0.5) * 0.06
    return finish(g)   # (penwork cut, art director 2026-12-17: invisible at game size)


def finish(g):
    out = np.zeros(g.shape + (4,), np.uint8)
    out[..., :3] = (np.clip(g, 0, 1) * 255)[..., None]
    out[..., 3] = 255
    return out


def frame(w, h, fillet=7, gap=4, hair=2):
    """A gilt fillet round the cell and a dark hairline inside it."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dist = np.minimum.reduce([xx + 0.5, yy + 0.5, w - xx - 0.5, h - yy - 0.5])
    ring = np.clip(fillet - dist + 0.5, 0, 1) * np.clip(dist + 0.5, 0, 1)
    # lit from the top left: across the fillet, outer half lighter on top/left
    t = np.clip(dist / fillet, 0, 1)
    side_tl = ((xx < yy * w / h) & (xx + yy * w / h < w)) | (yy < xx * h / w) & (yy + xx * h / w < h)
    top_left = (yy < h - xx * h / w)
    v = np.where(top_left, 0.85 - 0.45 * t, 0.35 + 0.35 * t)
    v += 0.10 * np.sin((xx + yy) / 9.0)
    rgb = ramp(v)
    hairm = ((dist >= fillet + gap) & (dist < fillet + gap + hair)).astype(np.float32)
    out = np.zeros((h, w, 4), np.float32)
    out[..., :3] = rgb
    out[..., 3] = ring * 255
    hl = hairm > 0
    out[hl, :3] = (176, 128, 52)
    out[hl, 3] = 200
    # the die's dark edge on the outside of the fillet
    edge = (dist < 1.6) & (ring > 0)
    out[edge, :3] = (70, 40, 8)
    return out.clip(0, 255).astype(np.uint8)


def main(path):
    atlas = np.zeros((128, 512, 4), np.uint8)
    atlas[:, 0:128] = ground(128, 128, 4)
    atlas[:, 128:256] = frame(128, 128)
    atlas[:, 256:320] = ground(64, 128, 11)
    atlas[:, 320:384] = frame(64, 128, fillet=6, gap=3)
    Image.fromarray(atlas, "RGBA").save(path, compression="tga_rle")   # RLE, as faction.tga (art budget)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "Art/book/gilt.tga")
