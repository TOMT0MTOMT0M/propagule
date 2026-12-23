"""Computes the reindeer lichen textures (no photo, nothing downloaded).

    python godot/props/tools/lichen_textures.py

Writes into godot/props/textures/:
  lichen_mat.webp         tileable branchlets seen from above (about 6 cm a side), dark hollows
  lichen_mat_normal.webp  their relief, as a tangent-space normal map
  lichen_sprigs.webp      atlas of 2 x 2 branched sprigs rooted at the bottom middle, alpha cut-out
Needs numpy and Pillow. Fixed seed: the same files every time.
"""

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 512
OUT = Path(__file__).resolve().parent.parent / "textures"

HOLLOW = np.array([28, 29, 23], float)
BASE = np.array([88, 82, 66], float)  # grey-brown foot
MID = np.array([148, 155, 128], float)  # silver to water green
TOP = np.array([186, 191, 166], float)  # never white
BLUSH = np.array([154, 120, 102], float)  # pinkish brown ends


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


class Canvas:
    """Height buffer: every stamp is a half ball, the highest one wins."""

    def __init__(self, w, h, wrap):
        self.w, self.h, self.wrap = w, h, wrap
        self.z = np.full((h, w), -1e9)
        self.rgb = np.zeros((h, w, 3))
        self.cover = np.zeros((h, w), bool)

    def stamp(self, x, y, r, z, color):
        ri = int(math.ceil(r)) + 1
        xs = np.arange(int(x) - ri, int(x) + ri + 1)
        ys = np.arange(int(y) - ri, int(y) + ri + 1)
        if not self.wrap:
            xs = xs[(xs >= 0) & (xs < self.w)]
            ys = ys[(ys >= 0) & (ys < self.h)]
        if not len(xs) or not len(ys):
            return
        dx = xs + 0.5 - x
        dy = ys + 0.5 - y
        d2 = dx[None, :] ** 2 + dy[:, None] ** 2
        inside = d2 < r * r
        ball = z + np.sqrt(np.maximum(r * r - d2, 0.0))
        ix = np.ix_(ys % self.h, xs % self.w)
        won = inside & (ball > self.z[ix])
        sub = self.z[ix]
        sub[won] = ball[won]
        self.z[ix] = sub
        # Rounded flank: a little darker than the ridge.
        lit = 0.68 + 0.32 * np.sqrt(np.clip(1.0 - d2 / (r * r), 0.0, 1.0))
        rgb = self.rgb[ix]
        rgb[won] = color * lit[won][:, None]
        self.rgb[ix] = rgb
        cov = self.cover[ix]
        cov[won] = True
        self.cover[ix] = cov

    def branch(self, x, y, angle, length, r0, r1, z0, z1, c0, c1, bend):
        steps = max(int(length / max(r1 * 0.45, 0.8)), 3)
        for i in range(steps + 1):
            t = i / steps
            self.stamp(x, y, r0 + (r1 - r0) * t, z0 + (z1 - z0) * t, c0 + (c1 - c0) * t)
            if i < steps:
                angle += bend / steps
                x += math.cos(angle) * length / steps
                y += math.sin(angle) * length / steps
        return x, y, angle


def star(c, rng, x, y, angle, r, z, color, long):
    """The end of a branchlet: 2 to 4 short curved points."""
    n = rng.randint(2, 4)
    end = BLUSH if rng.random() < 0.3 else TOP
    for k in range(n):
        a = angle + (k - (n - 1) / 2) * rng.uniform(0.55, 0.95)
        c.branch(x, y, a, long * rng.uniform(0.6, 1.2), r, r * 0.5, z, z + long * 0.35,
                 color, end * rng.uniform(0.9, 1.04), rng.uniform(-0.8, 0.8))


def mat():
    rng = random.Random(41)
    c = Canvas(SIZE, SIZE, wrap=True)
    clumps = []
    for cells, low, high, dim in ((10, -4.0, 6.0, 0.55), (10, 4.0, 30.0, 1.0)):
        layer = [((i + rng.uniform(0.05, 0.95)) * SIZE / cells, (j + rng.uniform(0.05, 0.95)) * SIZE / cells,
                  rng.uniform(low, high), dim) for i in range(cells) for j in range(cells)]
        rng.shuffle(layer)
        clumps += layer
    for x, y, lift, dim in clumps:
        shade = rng.uniform(0.84, 1.06) * dim * (0.82 + 0.18 * max(lift, 0.0) / 30.0)
        arms = rng.randint(4, 6)
        spin = rng.uniform(0, math.tau)
        for k in range(arms):
            a = spin + math.tau * k / arms + rng.uniform(-0.4, 0.4)
            x1, y1, a1 = c.branch(x, y, a, rng.uniform(14, 24), 6.2, 5.2, lift, lift + 9,
                                  BASE * shade, MID * shade * 0.9, rng.uniform(-0.9, 0.9))
            for side in (-1, 1):
                a2 = a1 + side * rng.uniform(0.35, 0.9)
                x2, y2, a3 = c.branch(x1, y1, a2, rng.uniform(9, 18), 5.0, 4.0, lift + 9, lift + 16,
                                      MID * shade * 0.9, MID * shade, rng.uniform(-1.0, 1.0))
                star(c, rng, x2, y2, a3, 3.6, lift + 16, MID * shade * 1.05, 9)
    return c


def sprig(rng, side=256):
    c = Canvas(side, side, wrap=False)

    def grow(x, y, angle, length, r, z, depth):
        t = depth / 3.0
        c0 = BASE + (MID - BASE) * smooth(0.0, 0.7, t)
        c1 = BASE + (MID - BASE) * smooth(0.0, 0.7, t + 0.33)
        x1, y1, a1 = c.branch(x, y, angle, length, r, r * 0.76, z, z + 4, c0, c1, rng.uniform(-0.8, 0.8))
        if depth >= 2:
            star(c, rng, x1, y1, a1, r * 0.72, z + 4, c1, length * 0.55)
            return
        n = rng.choice((2, 2, 3))
        for k in range(n):
            a = a1 + (k - (n - 1) / 2) * rng.uniform(0.55, 0.9) + rng.uniform(-0.2, 0.2)
            a = max(min(a, -0.15), -math.pi + 0.15)
            grow(x1, y1, a, length * rng.uniform(0.68, 0.86), r * 0.76, z + rng.uniform(1, 6), depth + 1)

    foot = (side * 0.5, side * 0.97)
    for k in range(4):
        a = -math.pi / 2 + (k - 1.5) * rng.uniform(0.45, 0.6)
        grow(foot[0], foot[1], a, side * rng.uniform(0.155, 0.19), side * 0.029, k * 2.0, 0)
    return c


def bleed(rgb, cover):
    """Spreads the colour into the empty pixels: no dark fringe on the cut-out."""
    rgb, known = rgb.copy(), cover.copy()
    for _ in range(12):
        total = np.zeros_like(rgb)
        count = np.zeros(known.shape)
        for axis in (0, 1):
            for step in (-1, 1):
                k = np.roll(known, step, axis)
                total += np.roll(rgb, step, axis) * k[..., None]
                count += k
        new = ~known & (count > 0)
        rgb[new] = total[new] / count[new][:, None]
        known |= new
    rgb[~known] = rgb[cover].mean(axis=0)
    return rgb


def blur(a, n):
    for _ in range(n):
        a = (a * 2 + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 6
    return a


def main():
    OUT.mkdir(exist_ok=True)
    c = mat()
    z = np.where(c.cover, c.z, -6.0)
    rgb = np.where(c.cover[..., None], c.rgb, HOLLOW)
    # Occlusion: what sits lower than its surroundings goes nearly black.
    around = blur(z, 60)
    occ = np.clip(1.0 + (z - around) / 16.0, 0.0, 1.0)[..., None]
    low = np.clip(z / 14.0, 0.0, 1.0)[..., None]
    rgb = HOLLOW + (rgb - HOLLOW) * (0.12 + 0.88 * occ) * (0.45 + 0.55 * low)
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").save(OUT / "lichen_mat.webp", quality=90)
    h = blur(z, 2)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    n = np.stack([-dx * 0.55, -dy * 0.55, np.ones_like(h)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(OUT / "lichen_mat_normal.webp", quality=92)

    atlas = np.zeros((SIZE, SIZE, 4), np.uint8)
    rng = random.Random(7)
    for i in range(4):
        s = sprig(rng)
        col = bleed(s.rgb, s.cover)
        alpha = s.cover.astype(float) * 255
        cell = np.dstack([np.clip(col, 0, 255), alpha]).astype(np.uint8)
        y, x = divmod(i, 2)
        atlas[y * 256:(y + 1) * 256, x * 256:(x + 1) * 256] = cell
    Image.fromarray(atlas, "RGBA").save(OUT / "lichen_sprigs.webp", quality=92, exact=True)


if __name__ == "__main__":
    main()
