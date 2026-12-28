#!/usr/bin/env python3
"""Your film's own sounds, made from noise and sine waves: nothing sampled, so they can ship.

    python tools/art/film_sounds.py            # writes Art/film/{zoom1-3,pan1-4,ring1-5}{a,b,c}.ogg (needs numpy and ffmpeg)

zoom: a swell into the picture, loudest when the camera lands (0.62 s in). pan: air rushing past, from one
side to the other (0.24 s). ring: the beat of a gold ring, a little higher each time towards the dive.
AIR in FilmSound.lua has those times. The client plays a file at one volume, so each comes in three, for
the replay volume: a (100), b (60) and c (30). LEVEL is how loud, against the game's hits (0.12 at 60).
The rush1-3 and quiet files were made the same way, by hand.
"""
import subprocess
from pathlib import Path
import numpy as np

OUT = Path(__file__).resolve().parents[2] / "Art" / "film"
R = 44100
LEVEL = {"zoom": 0.20, "pan": 0.145, "ring": 0.115}
AIR = {  # seconds, loudest at, sweep from / to / after (Hz), sharpness, rise, tail, side, low end
    "zoom1": (1.15, .62, 170, 1500, 300, 1.6, 2.6, .13, 0, 1.0), "zoom2": (1.05, .62, 240, 2100, 380, 2.0, 3.0, .11, 0, .8),
    "zoom3": (1.25, .62, 130, 1150, 240, 1.4, 2.3, .16, 0, 1.2),
    "pan1": (.62, .24, 380, 2300, 500, 1.5, 2.0, .085, 1, .35), "pan2": (.66, .24, 300, 1750, 420, 1.8, 1.8, .095, -1, .45),
    "pan3": (.58, .24, 520, 2900, 700, 1.5, 2.2, .075, 1, .25), "pan4": (.7, .24, 260, 1450, 360, 1.3, 1.8, .105, -1, .5)}
RINGS = [0, 2, 3, 5, 7]  # semitones up from the first


def band(x, f, q):
    """A band of the noise, its middle moving with f."""
    low = mid = 0.0
    out, g = np.empty(len(x)), 2 * np.sin(np.pi * np.minimum(f, R / 7) / R)
    for i in range(len(x)):
        low += g[i] * mid
        mid += g[i] * (x[i] - low - mid / q)
        out[i] = mid
    return out / q


def loudest(y, w=int(.06 * R)):
    return max(np.sqrt((y[i:i + w] ** 2).mean()) for i in range(0, len(y) - w, w // 3))


def finish(y, fade):
    k, m = int(.003 * R), int(fade * R)
    y[:k] *= np.linspace(0, 1, k)[:, None]
    y[-m:] *= np.linspace(1, 0, m)[:, None]
    y = np.tanh(y / loudest(y.mean(1)) * .5)
    return y / loudest(y.mean(1))


def air(r, length, top, f0, f1, f2, q, rise, tail, side, body):
    n = int(length * R)
    t, base, ch = np.arange(n) / R, r.normal(size=n), []
    f = np.where(t < top, f0 * (f1 / f0) ** ((t / top) ** 1.6), f1 * (f2 / f1) ** np.clip((t - top) / (length - top), 0, 1))
    e = np.where(t < top, (t / top) ** rise, np.exp(-(t - top) / tail))
    for c in (0, 1):
        x = .8 * base + .6 * r.normal(size=n)  # the two sides differ a little: air, not a hiss from one spot
        y = band(x, f, q) + .55 * band(x, f * 2.3, q * 1.3) + body * 1.5 * band(x, np.full(n, 95.), 1.2)
        s = np.clip(.5 + side * 1.25 * (t / top - 1), .08, .92)
        ch.append(y * e * np.sqrt(2 * (s if c else 1 - s) if side else np.ones(n)))
    return finish(np.stack(ch, 1), .06)


def ring(r, up):
    n = int(.62 * R)
    t, k = np.arange(n) / R, 2 ** (up / 12)
    beat = np.sin(2 * np.pi * (62 * k * t + 2.2 * (1 - np.exp(-t * 26)))) * np.exp(-t * 11)  # a soft skin
    warm = sum(a * np.sin(2 * np.pi * 185 * k * m * t) * np.exp(-t * d) for m, a, d in ((1, .5, 9), (2, .16, 12), (3.01, .07, 15)))
    breath = band(r.normal(size=n), np.full(n, 700. * k), 1.2) * (t / .05) * np.exp(1 - t / .05) * .5  # the ring going out
    y = (beat + warm + breath) * (1 - np.exp(-t / .004))
    return finish(np.stack([y, y], 1), .1)


def main():
    r = np.random.default_rng(11)
    made = {n: air(r, *a) for n, a in AIR.items()}
    made.update({f"ring{i + 1}": ring(r, up) for i, up in enumerate(RINGS)})
    for n, y in made.items():
        for size, k in (("a", 1 / .6), ("b", 1), ("c", .5)):
            v = y * LEVEL[n[:-1]] * k
            peak = abs(v).max()
            if peak > .97:
                v = np.tanh(v)
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(R), "-ac", "2", "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", "3",
                            str(OUT / f"{n}{size}.ogg")], input=v.astype("<f4").tobytes(), check=True)
            if size == "a":
                print(n, "peak %.2f" % peak)


if __name__ == "__main__":
    main()
