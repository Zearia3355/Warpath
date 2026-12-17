"""Line-engraving engine for the dungeon hero plates (stylist, 2026-12-17).
A scene is painted as regions: each sets, per pixel, a tone (0 paper .. 1 black),
a burin angle and a line spacing. engrave() turns that field into swelling
parallel lines (crossed where the tone is deep), like a copperplate. Contours,
detail strokes and hand-tint washes go on top. Drawn by us (MIT)."""
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

INK = (52, 30, 12)
WASH = {"rubric": (150, 40, 28), "verdigris": (92, 133, 112), "ochre": (184, 140, 64),
        "slate": (92, 102, 122), "ember": (199, 102, 46), "gilt": (196, 150, 62)}


class Plate:
    """Scene box in units (u). Drawn at k px per unit."""
    def __init__(self, w, h, k=3.0, seed=1, spmul=1.45):
        self.w, self.h, self.k, self.spmul = w, h, k, spmul
        self.W, self.H = int(w * k), int(h * k)
        self.tone = np.zeros((self.H, self.W), np.float32)
        self.ang = np.zeros((self.H, self.W), np.float32)
        self.sp = np.full((self.H, self.W), 7.0 * k, np.float32)
        self.wav = np.ones((self.H, self.W), np.float32)
        self.cross = np.ones((self.H, self.W), np.float32)
        self.lines = Image.new("L", (self.W, self.H), 0)        # contour / detail strokes
        self.ld = ImageDraw.Draw(self.lines)
        self.washes = []
        self.rng = np.random.default_rng(seed)
        yy, xx = np.mgrid[0:self.H, 0:self.W].astype(np.float32)
        self.X, self.Y = xx / k, yy / k                          # unit coords
        self.noise = self._noise(seed)

    def _noise(self, seed):
        r = np.random.default_rng(seed)
        out = np.zeros((self.H, self.W), np.float32)
        for scale, amp in ((40, 1.0), (14, 0.5), (5, 0.25)):
            g = r.random((int(self.h / scale) + 3, int(self.w / scale) + 3)).astype(np.float32)
            im = Image.fromarray((g * 255).astype(np.uint8)).resize((self.W + int(3 * scale * self.k), self.H + int(3 * scale * self.k)), Image.BICUBIC)
            out += np.asarray(im, np.float32)[:self.H, :self.W] / 255 * amp
        return (out - out.mean()) / (out.std() + 1e-6)

    # ---- masks
    def P(self, pts):
        return [(x * self.k, y * self.k) for x, y in pts]

    def mask(self, draw):
        m = Image.new("L", (self.W, self.H), 0)
        draw(ImageDraw.Draw(m), self.k)
        return np.asarray(m, np.float32) / 255

    def poly(self, pts):
        return self.mask(lambda d, k: d.polygon(self.P(pts), fill=255))

    def ellipse(self, x0, y0, x1, y1):
        return self.mask(lambda d, k: d.ellipse([x0 * k, y0 * k, x1 * k, y1 * k], fill=255))

    def rect(self, x0, y0, x1, y1):
        return self.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])

    # ---- paint a region
    def region(self, m, tone, ang=0, sp=7, wav=1.0, cross=1.0, occlude=True):
        m = m > 0.5 if m.dtype != bool else m
        if occlude:   # painter's order: what is in front hides earlier strokes and washes
            cur = np.asarray(self.lines, np.uint8).copy(); cur[m] = 0
            self.lines = Image.fromarray(cur); self.ld = ImageDraw.Draw(self.lines)
            self.washes = [(w * (~m), c, a) for w, c, a in self.washes]
        t = tone(self) if callable(tone) else np.full(m.shape, tone, np.float32)
        self.tone[m] = np.asarray(t, np.float32)[m] if np.ndim(t) else t
        a = ang(self) if callable(ang) else ang
        self.ang[m] = (np.asarray(a, np.float32)[m] if np.ndim(a) else a) * math.pi / 180
        self.sp[m] = sp * self.k * self.spmul
        self.wav[m] = wav
        self.cross[m] = cross

    def stroke(self, pts, w=1.2, fill=255):
        self.ld.line(self.P(pts), fill=fill, width=max(1, int(w * self.k)), joint="curve")

    def outline(self, m, w=1.4):
        mi = Image.fromarray((m > 0.5).astype(np.uint8) * 255)
        n = max(3, int(w * self.k) | 1)
        edge = np.asarray(mi, np.float32) - np.asarray(mi.filter(ImageFilter.MinFilter(n)), np.float32)
        cur = np.asarray(self.lines, np.float32)
        self.lines = Image.fromarray(np.maximum(cur, edge).astype(np.uint8))
        self.ld = ImageDraw.Draw(self.lines)

    def wash(self, m, col, a=0.5):
        self.washes.append((np.clip(m, 0, 1).astype(np.float32), col, a))

    # ---- the burin
    def fade(self, f):
        """Vignette: lines thin out and washes thin toward the edge (f 1 inside .. 0 out)."""
        self.fadef = np.clip(f, 0, 1).astype(np.float32)

    def engrave(self):
        k = self.k
        t = np.clip(self.tone, 0, 1)
        fd = getattr(self, 'fadef', None)
        if fd is not None:
            t = t * fd
            self.lines = Image.fromarray((np.asarray(self.lines, np.float32) * np.clip(fd * 1.6, 0, 1)).astype(np.uint8))
        a, sp = self.ang, self.sp
        along = self.X * np.cos(a) + self.Y * np.sin(a)
        u = (-self.X * np.sin(a) + self.Y * np.cos(a)) * k
        u = u + self.wav * (0.35 * k * np.sin(along * 0.07) + 0.18 * k * self.noise)
        def lines(u, width):
            d = np.abs((u % sp) - sp / 2)
            return np.clip(width / 2 - d + 0.5, 0, 1) * np.clip(width / 1.2, 0, 1)
        w1 = np.where(t > 0.03, (0.07 + 0.72 * t) * sp, 0)
        ink = lines(u, w1)
        a2 = a + math.pi / 3
        u2 = (-self.X * np.sin(a2) + self.Y * np.cos(a2)) * k + self.wav * 0.15 * k * self.noise
        w2 = np.where(t > 0.5, (t - 0.5) / 0.5 * 0.75 * sp, 0) * self.cross
        ink = np.maximum(ink, lines(u2, w2))
        ink = np.maximum(ink, np.asarray(self.lines, np.float32) / 255)
        return ink

    def render(self, clip=None, out=None, ink_a=1.0):
        ink = self.engrave()
        img = np.zeros((self.H, self.W, 4), np.float32)
        fd = getattr(self, 'fadef', None)
        for m, col, a in self.washes:
            if fd is not None: m = m * fd
            c = np.array(WASH.get(col, col), np.float32) / 255
            al = m * a
            img[..., :3] = img[..., :3] * (1 - al[..., None]) + c * al[..., None]
            img[..., 3] = img[..., 3] + al * (1 - img[..., 3])
        ic = np.array(INK, np.float32) / 255
        al = ink * ink_a
        if clip is not None:
            al = al * clip
            img[..., 3] *= clip
        img[..., :3] = (img[..., :3] * img[..., 3:4] * (1 - al[..., None]) + ic * al[..., None])
        A = al + img[..., 3] * (1 - al)
        img[..., :3] = np.where(A[..., None] > 0, img[..., :3] / np.maximum(A[..., None], 1e-6), 0)
        img[..., 3] = A
        im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA")
        if out:
            im = im.resize(out, Image.LANCZOS)
        return im


# ---- tone helpers (unit coords)
def vgrad(y0, t0, y1, t1):
    return lambda p: np.clip(t0 + (p.Y - y0) / (y1 - y0) * (t1 - t0), min(t0, t1), max(t0, t1))

def hgrad(x0, t0, x1, t1):
    return lambda p: np.clip(t0 + (p.X - x0) / (x1 - x0) * (t1 - t0), min(t0, t1), max(t0, t1))

def glow(cx, cy, r, t_in, t_out):
    return lambda p: t_out + (t_in - t_out) * np.clip(1 - np.hypot(p.X - cx, p.Y - cy) / r, 0, 1) ** 1.5

def add(*fs):
    return lambda p: sum(f(p) if callable(f) else f for f in fs)

def noisy(f, amt=0.08):
    return lambda p: (f(p) if callable(f) else f) + amt * p.noise


def paper(w, h):
    """Warm page paper for concept boards (not shipped)."""
    r = np.random.default_rng(3)
    base = np.array([226, 196, 142], np.float32)
    n = r.normal(0, 4, (h, w, 1)).astype(np.float32)
    yy, xx = np.mgrid[0:h, 0:w]
    v = 1 - 0.12 * (np.hypot((xx - w / 2) / w, (yy - h / 2) / h) * 2) ** 2
    return Image.fromarray(np.clip(base * v[..., None] + n, 0, 255).astype(np.uint8), "RGB")
