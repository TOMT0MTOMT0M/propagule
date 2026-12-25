"""Computes the fern layer of the leaf arrays (no photo, no third-party data).

Run: python fern_texture.py   -> writes ../textures/leaf_fern_{c,d}.webp
Same layout as the other sprigs (tree_textures.py), cut in four upright strips of 256 x 1024, one
frond each, foot at the bottom: a broad shield fern, a fine lady fern, a three-sided oak fern on a
bare stalk, and a dead brown frond of last year. understory_forms.gd bends them along its own strips.
"""
import numpy as np

from tree_textures import S, Sprig, along, curve

STRIP = S // 4


def outline(kind, t):
    """Reach of the pinnae along the stalk, 0 to 1."""
    if kind == "shield":  # short at the foot, widest at mid height, long drawn tip
        return (0.30 + 0.70 * np.sin(np.pi * min(t / 0.9, 1.0) ** 0.8)) * (1 - t ** 5) if t < 0.45 else (1 - ((t - 0.45) / 0.55) ** 1.5) * 0.97 + 0.03
    if kind == "lady":
        return np.sin(np.pi * t ** 0.75) ** 0.8 * 0.97 + 0.03
    return 1 - t  # oak fern: a triangle


def pinna(s, at, angle, length, wide, count, green, stalk, curl=0.0):
    """One pinna: a thin rib and its rounded lobes, shorter towards the tip."""
    rng = s.rng
    tip = at + np.array([np.sin(angle), -np.cos(angle)]) * length
    path = curve(at, tip, curl, 10)
    n = max(int(count * length / 235), 4)
    for i in range(n):
        t = (i + 0.6) / n
        spot, a = along(path, t)
        for side in (-1, 1):
            ln = wide * (1 - 0.86 * t ** 1.3) * rng.uniform(0.86, 1.1)
            tone = np.asarray(green) * rng.uniform(0.86, 1.14) * (0.90 + 0.18 * t)
            s.leaf(spot, a + side * rng.uniform(1.0, 1.25), ln, max(length / n * 0.60, 3.2), tone, point=0.2, vein=False)
    s.leaf(along(path, 0.93)[0], angle, length * 0.09 + 6, 5, np.asarray(green), point=0.8, vein=False)
    s.stem(path, 4, stalk)


def frond(s, column, kind, green, stalk, pairs, wide, count, bare=0.0, lean=(0.95, 1.2)):
    rng = s.rng
    x = STRIP * (column + 0.5)
    spine = curve((x, S - 4), (x + rng.uniform(-14, 14), 34), rng.uniform(-0.012, 0.012), 40)
    room = STRIP * 0.5 - 26
    for k in range(pairs):
        u = k / pairs
        t = bare + (0.985 - bare) * (1 - (1 - u) ** 1.12)
        for side in (-1, 1):
            at, a = along(spine, t + (0.006 if side > 0 else 0))
            reach = room * outline(kind, u) * rng.uniform(0.92, 1.05)
            if reach < 8:
                continue
            tilt = a + side * rng.uniform(*lean) * (1 - 0.35 * u)
            reach = min(reach / max(abs(np.sin(tilt)), 0.45), room * 1.12)
            tone = np.asarray(green) * rng.uniform(0.84, 1.16)
            pinna(s, at, tilt, reach, wide * (0.45 + 0.55 * reach / room), count, tone, stalk, side * rng.uniform(-0.05, 0.02))
    s.stem(spine, 13, stalk)


def main():
    s = Sprig(411)
    frond(s, 0, "shield", (84, 124, 40), (96, 104, 50), 31, 29, 17)
    frond(s, 1, "lady", (98, 138, 48), (112, 104, 58), 27, 36, 15)
    frond(s, 2, "oak", (104, 146, 54), (70, 78, 40), 15, 54, 14, bare=0.36, lean=(0.85, 1.25))
    frond(s, 3, "shield", (124, 86, 48), (92, 62, 40), 26, 21, 15, lean=(0.5, 1.7))
    s.save("fern")


if __name__ == "__main__":
    main()
