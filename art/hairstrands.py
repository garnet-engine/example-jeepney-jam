"""The shared strand texture every person's hair cards sample
(`assets/characters/hair_strands.png`).

Linear RGBA8, 512 x 1024, glTF uv convention (v = 0 is the top row). Four
card variants side by side across u, each 128 texels wide, the root at the
top and the tip at the bottom:

0. a dense straight clump;
1. a tapered clump with a few flyaway strands;
2. a wavy clump;
3. a sparse, wispy edge card (hairline and silhouette softening).

Channels:

* R  root-to-tip, 0 at the root and 1 at the tip (the shader darkens roots);
* G  per-strand brightness around 0.5;
* B  a per-strand random value (jitters the highlight);
* A  strand coverage (alpha-tested at 0.5, lower when minified).

Each strand is a tapered, anti-aliased curve; strands end at different
lengths and clumps gather toward their tips, so roots are denser than tips.
Uncovered texels keep R = v and neutral G and B so mip levels blend cleanly.

    blender -b --python art/hairstrands.py [-- out.png]
    python3 art/hairstrands.py [out.png]      (any Python with numpy)
"""
import math
import os
import struct
import sys
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "assets", "characters", "hair_strands.png"))
W, H = 512, 1024
VARIANTS = 4
CW = W // VARIANTS          # texels per variant across


def write_png(path, rgba):
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Canvas:
    """One variant's 128 x 1024 tile, strands composited over each other."""

    def __init__(self):
        self.A = np.zeros((H, CW))
        self.G = np.full((H, CW), 0.5)
        self.B = np.full((H, CW), 0.5)
        self.x = np.arange(CW)[None, :] + 0.5
        self.v = (np.arange(H)[:, None] + 0.5) / H

    def strand(self, xc, hw, start, end, alpha, bright, rnd):
        """xc, hw: per-row centre and half-width in texels (H,); covered
        between v = start and end, with a soft root and a fading tip."""
        v = self.v[:, 0]
        on = smooth(start - 0.01, start + 0.07, v) * (1 - smooth(end - 0.06 * (end - start) - 0.01, end, v))
        tip = np.clip((v - start) / max(end - start, 1e-3), 0, 1)
        # Thinner toward the tip, never thinner than a texel's worth of coverage.
        w = np.maximum(hw * (1 - 0.55 * tip ** 1.5), 0.35)
        d = np.abs(self.x - xc[:, None])
        a = np.clip(w[:, None] + 0.5 - d, 0, 1)
        # Sub-texel strands cover proportionally less (keeps mips honest).
        a *= np.minimum(1.0, 2 * w)[:, None]
        a *= (alpha * on)[:, None]
        # Brightness drifts a little along the strand.
        g = np.clip(bright + 0.05 * np.sin(v * 9 + rnd * 20) + 0.04 * (tip - 0.5), 0, 1)
        A0 = self.A
        An = a + A0 * (1 - a)
        k = np.where(An > 1e-6, a / np.maximum(An, 1e-6), 0)
        self.G = self.G * (1 - k) + g[:, None] * k
        self.B = self.B * (1 - k) + rnd * k
        self.A = An


LOCK_SHADE = {}


def clump_x(rng, n, spread=0.42, edge=6.0, locks=5):
    """Strand root positions across a card: gathered into a few locks (with
    gaps between them), dense in the middle, thinning to the edges. Each
    strand's lock brightness offset is left in LOCK_SHADE[x]."""
    centres = np.sort(rng.normal(0, spread * 0.9, locks).clip(-0.85, 0.85))
    shade = rng.normal(0, 0.11, locks)
    xs = []
    for i in range(n):
        j = rng.integers(locks)
        x = centres[j] + rng.normal(0, 0.17)
        if abs(x) > 0.97:
            x = rng.uniform(-0.9, 0.9)
        xx = CW / 2 + x * (CW / 2 - edge)
        LOCK_SHADE[round(float(xx), 6)] = float(shade[j])
        xs.append(xx)
    return np.array(xs)


def lock_shade(x0):
    return LOCK_SHADE.get(round(float(x0), 6), 0.0)


def variant_dense(rng):
    c = Canvas()
    v = c.v[:, 0]
    n = 190
    xs = clump_x(rng, n, spread=0.5)
    for x0 in xs:
        L = rng.uniform(0.7, 1.0) if rng.random() < 0.8 else rng.uniform(0.4, 0.7)
        start = abs(rng.normal(0, 0.02)) if rng.random() < 0.6 else rng.uniform(0.03, 0.35)
        drift = rng.normal(0, 3.0)
        # Gather a little toward the middle at the tip.
        xc = x0 + (CW / 2 - x0) * 0.18 * v ** 1.3 + drift * v ** 1.5 + 1.2 * np.sin(v * rng.uniform(4, 8) + rng.uniform(0, 6.3))
        c.strand(xc, np.full(H, rng.uniform(0.9, 1.6)), start, L, rng.uniform(0.7, 1.0), rng.normal(0.5, 0.08) + lock_shade(x0),
                 rng.random())
    return c


def variant_tapered(rng):
    c = Canvas()
    v = c.v[:, 0]
    n = 160
    xs = clump_x(rng, n, spread=0.48)
    for x0 in xs:
        L = rng.uniform(0.55, 1.0)
        start = abs(rng.normal(0, 0.025)) if rng.random() < 0.6 else rng.uniform(0.03, 0.35)
        g = 0.55 * smooth(0.0, 1.0, v / L) ** 1.2
        xc = x0 + (CW / 2 - x0) * g + rng.normal(0, 1.5) * v + 1.0 * np.sin(v * rng.uniform(5, 9) + rng.uniform(0, 6.3))
        c.strand(xc, np.full(H, rng.uniform(0.8, 1.5)), start, L, rng.uniform(0.7, 1.0), rng.normal(0.5, 0.08) + lock_shade(x0),
                 rng.random())
    # Flyaways: thin strands that leave the clump in its lower half.
    for i in range(7):
        x0 = CW / 2 + rng.uniform(-0.6, 0.6) * (CW / 2 - 12)
        leave = rng.uniform(0.25, 0.6)
        side = rng.choice([-1, 1])
        out = side * rng.uniform(14, 34) * smooth(leave, 1.0, v) ** 1.4
        curl = 3 * np.sin(v * rng.uniform(8, 14) + rng.uniform(0, 6.3)) * smooth(leave, 1.0, v)
        xc = np.clip(x0 + out + curl, 4, CW - 4)
        c.strand(xc, np.full(H, rng.uniform(0.45, 0.7)), rng.uniform(0.0, 0.1), rng.uniform(0.75, 1.0),
                 rng.uniform(0.6, 0.9), rng.normal(0.58, 0.1), rng.random())
    return c


def variant_wavy(rng):
    c = Canvas()
    v = c.v[:, 0]
    n = 190
    xs = clump_x(rng, n, spread=0.62, edge=12)
    waves = 3.2
    amp = 10.0
    ph = rng.uniform(0, 6.3)
    for x0 in xs:
        L = rng.uniform(0.65, 1.0)
        start = abs(rng.normal(0, 0.02)) if rng.random() < 0.6 else rng.uniform(0.03, 0.35)
        # The clump waves as one; each strand a little out of phase.
        a = amp * (0.35 + 0.65 * smooth(0.0, 0.3, v)) * rng.uniform(0.8, 1.15)
        xc = x0 + a * np.sin(2 * math.pi * waves * v + ph + rng.normal(0, 0.25)) + (CW / 2 - x0) * 0.25 * v ** 1.5
        c.strand(xc, np.full(H, rng.uniform(0.9, 1.6)), start, L, rng.uniform(0.7, 1.0), rng.normal(0.5, 0.08) + lock_shade(x0),
                 rng.random())
    return c


def variant_wispy(rng):
    c = Canvas()
    v = c.v[:, 0]
    n = 64
    xs = clump_x(rng, n, spread=0.55)
    for x0 in xs:
        L = rng.uniform(0.35, 1.0)
        start = rng.uniform(0.0, 0.15) if rng.random() < 0.6 else rng.uniform(0.1, 0.35)
        drift = rng.normal(0, 7.0)
        xc = x0 + drift * v ** 1.3 + 2.0 * np.sin(v * rng.uniform(5, 11) + rng.uniform(0, 6.3))
        c.strand(xc, np.full(H, rng.uniform(0.85, 1.35)), start, L, rng.uniform(0.85, 1.0), rng.normal(0.55, 0.12),
                 rng.random())
    return c


def build(seed=11):
    rng = np.random.default_rng(seed)
    tiles = [variant_dense(rng), variant_tapered(rng), variant_wavy(rng), variant_wispy(rng)]
    img = np.zeros((H, W, 4))
    v = (np.arange(H)[:, None] + 0.5) / H
    for i, c in enumerate(tiles):
        sl = slice(i * CW, (i + 1) * CW)
        A = c.A
        # Keep the outermost texel columns clear so mip levels don't bleed
        # one variant into the next more than they must.
        # Strands thin out toward the card's sides: no straight edge survives
        # the alpha test (and the outer texel columns stay clear for mips).
        side = np.minimum(c.x, CW - c.x) / CW
        fade = smooth(0.012, 0.16, side) * (0.75 + 0.25 * smooth(0.0, 0.3, c.v))
        A = A * fade
        img[:, sl, 0] = np.broadcast_to(v, (H, CW))
        img[:, sl, 1] = c.G
        img[:, sl, 2] = c.B
        img[:, sl, 3] = A
    return img


def main():
    out = sys.argv[-1] if sys.argv[-1].endswith(".png") else OUT
    img = build()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    write_png(out, np.clip(np.round(img * 255), 0, 255).astype(np.uint8))
    for i in range(VARIANTS):
        a = img[:, i * CW:(i + 1) * CW, 3]
        print(f"variant {i}: coverage root {a[:100].mean():.2f} mid {a[450:550].mean():.2f} tip {a[-120:].mean():.2f}, "
              f">=0.5 {np.mean(a >= 0.5):.2f}")
    print("wrote", out)


if __name__ == "__main__":
    main()
