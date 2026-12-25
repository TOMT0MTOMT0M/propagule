"""Computes the bark and sprig textures of the trees (no photo, no third-party data).

Run: python tree_textures.py [bark] [leaf]   -> writes ../textures/*.webp
Bark: 512x1024, tiling, one tile = 0.8 m around by 1.6 m high. _c: colour + height, _n: normal xy,
roughness. Leaf sprigs: 1024x1024, stem at the bottom middle. _c: colour + cut-out, _d: normal xy,
roughness, light through (same layout as landscape/textures/leaf_*).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "textures"
W, H = 512, 1024
MM_X, MM_Y = 800 / W, 1600 / H  # millimetres per texel


def noise(seed, cx, cy, octaves=4, w=W, h=H):
    """Tiling value noise in 0..1, cx x cy cells at the first octave."""
    rng = np.random.default_rng(seed)
    out, amp, total = np.zeros((h, w)), 1.0, 0.0
    for o in range(octaves):
        nx, ny = max(int(cx * 2 ** o), 1), max(int(cy * 2 ** o), 1)
        g = rng.random((ny, nx))
        x = np.arange(w) * nx / w
        y = np.arange(h) * ny / h
        xi, yi = x.astype(int), y.astype(int)
        fx, fy = x - xi, y - yi
        fx, fy = fx * fx * (3 - 2 * fx), (fy * fy * (3 - 2 * fy))[:, None]
        a = g[np.ix_(yi % ny, xi % nx)]
        b = g[np.ix_(yi % ny, (xi + 1) % nx)]
        c = g[np.ix_((yi + 1) % ny, xi % nx)]
        d = g[np.ix_((yi + 1) % ny, (xi + 1) % nx)]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        total += amp
        amp *= 0.55
    return out / total


def cells(seed, nx, ny, warp=0.0):
    """Tiling Worley cells (nx x ny): distance to the border (0 at it), a draw per cell, offsets."""
    rng = np.random.default_rng(seed)
    jx, jy = rng.random((ny, nx)), rng.random((ny, nx))
    draw = rng.random((ny, nx))
    x, y = np.meshgrid(np.arange(W) * nx / W, np.arange(H) * ny / H)
    if warp:
        x = x + (noise(seed + 1, nx, ny) - 0.5) * warp
        y = y + (noise(seed + 2, nx, ny) - 0.5) * warp
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    d1 = np.full(x.shape, 9.0)
    d2 = np.full(x.shape, 9.0)
    pick = np.zeros(x.shape)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx, cy = (xi + ox) % nx, (yi + oy) % ny
            d = np.hypot(xi + ox + jx[cy, cx] - x, yi + oy + jy[cy, cx] - y)
            near = d < d1
            d2 = np.where(near, d1, np.minimum(d2, d))
            pick = np.where(near, draw[cy, cx], pick)
            d1 = np.minimum(d1, d)
    return d2 - d1, pick


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def flat(rgb):
    return np.ones((H, W, 3)) * (np.asarray(rgb) / 255.0)


def col(*rgb):
    return np.asarray(rgb) / 255.0


def save_bark(name, color, height, rough, depth_mm):
    """height 0..1, depth_mm: relief between 0 and 1."""
    h = height * depth_mm
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * MM_X)
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * MM_Y)
    # Tangent = +u, binormal = up the trunk = towards decreasing image rows.
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    normal = np.stack([n[..., 0] * 0.5 + 0.5, n[..., 1] * 0.5 + 0.5, np.broadcast_to(rough, h.shape)], -1)
    to8 = lambda a: (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(to8(np.dstack([color, height]))).save(OUT / f"bark_{name}_c.webp", quality=92, method=6)
    Image.fromarray(to8(normal)).save(OUT / f"bark_{name}_n.webp", quality=92, method=6)


def lichen(color, height, seed, rgb, amount, cx=5, cy=10, soft=0.04, cover=0.85):
    spot = smooth(1 - amount, 1 - amount + soft, noise(seed, cx, cy, 5))
    grain = noise(seed + 7, 90, 180, 2)
    color = mix(color, col(*rgb) * (0.75 + 0.5 * grain)[..., None], spot * cover)
    return color, height + spot * 0.03


def plates(seed, nx, ny, warp=1.6, jag=0.35, merge=0.35, width=0.2):
    """Broken bark plates: warped, jagged Worley cells, some borders healed, cracks from nothing to
    wide. Returns (crack 0..1, a draw per plate, height in the plate 0 top..1 bottom, edge distance)."""
    rng = np.random.default_rng(seed)
    jx, jy = rng.random((ny, nx)), rng.random((ny, nx))
    draw = rng.random((ny, nx))
    x, y = np.meshgrid(np.arange(W) * nx / W, np.arange(H) * ny / H)
    x = x + (noise(seed + 1, nx // 2 + 1, ny // 2 + 1, 3) - 0.5) * warp + (noise(seed + 3, nx * 3, ny * 3, 3) - 0.5) * jag
    y = y + (noise(seed + 2, nx // 2 + 1, ny // 2 + 1, 3) - 0.5) * warp + (noise(seed + 4, nx * 3, ny * 3, 3) - 0.5) * jag
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    d1, d2 = np.full(x.shape, 9.0), np.full(x.shape, 9.0)
    i1, i2 = np.zeros(x.shape, int), np.zeros(x.shape, int)
    low = np.zeros(x.shape)
    for oy in (-2, -1, 0, 1, 2):
        for ox in (-1, 0, 1):
            cx, cy = (xi + ox) % nx, (yi + oy) % ny
            dy = y - (yi + oy + jy[cy, cx])
            d = np.hypot(xi + ox + jx[cy, cx] - x, dy)
            me = cy * nx + cx
            near = d < d1
            second = ~near & (d < d2)
            d2 = np.where(near, d1, np.where(second, d, d2))
            i2 = np.where(near, i1, np.where(second, me, i2))
            d1 = np.where(near, d, d1)
            i1 = np.where(near, me, i1)
            low = np.where(near, dy, low)
    pair = (np.minimum(i1, i2) * 7919 + np.maximum(i1, i2) * 104729) % 1009 / 1009.0
    open_ = np.maximum(noise(seed + 5, nx, ny, 3) - 0.3, 0) * 2.6  # 0: the crack closes
    wide = width * open_ * np.where(pair < merge, 0.0, 1.0)
    edge = d2 - d1
    crack = np.where(wide > 0.004, 1 - smooth(wide * 0.35, wide + 0.015, edge), 0.0)
    return crack, draw.ravel()[i1], np.clip(low + 0.5, 0, 1), edge


def bark_spruce():
    """Overlapping scales: each one lifts at its lower edge over the one below."""
    rng = np.random.default_rng(11)
    base = noise(12, 20, 60, 4)
    fine = noise(13, 128, 192, 3)
    h = 0.15 + 0.2 * base
    c = mix(col(78, 64, 54), col(122, 104, 90), base)
    wob = noise(14, 40, 90, 3) - 0.5
    spots = [(rng.random() * W, y) for y in np.linspace(H, 0, 72) for _ in range(13)]
    for x, y in spots:
        y += rng.normal(0, 9)
        rx, ry = rng.uniform(11, 30), rng.uniform(14, 40)
        xs = (np.arange(int(x - rx * 1.6), int(x + rx * 1.6))) % W
        ys = (np.arange(int(y - ry * 1.5), int(y + ry * 1.8))) % H
        u = (np.arange(int(x - rx * 1.6), int(x + rx * 1.6)) - x) / rx
        v = (np.arange(int(y - ry * 1.5), int(y + ry * 1.8)) - y) / ry
        U, V = np.meshgrid(u, v)
        at = np.ix_(ys, xs)
        r = np.hypot(U * (1 + 0.35 * np.minimum(-V, 0.8)), V) + wob[at] * 1.1
        inside = 1 - smooth(0.9, 1.02, r)
        shadow = (1 - smooth(1.0, 1.55, np.hypot(U, V - 0.45) + wob[at] * 0.9)) * (1 - inside) * (V > 0)
        c[at] = c[at] * (1 - 0.34 * shadow)[..., None]
        h[at] = h[at] * (1 - 0.4 * shadow)
        tone = mix(col(122, 102, 88), col(178, 162, 146), np.full(U.shape, rng.random()))
        if rng.random() < 0.14:
            tone = mix(tone, col(150, 98, 68), np.full(U.shape, 0.75))
        tone = tone * (0.76 + 0.26 * np.clip(V * 0.5 + 0.55, 0, 1.15))[..., None]
        tone = tone * (0.78 + 0.44 * fine[at])[..., None]
        lift = 0.38 + 0.42 * np.clip(V * 0.55 + 0.5, 0, 1) + (fine[at] - 0.5) * 0.2
        c[at] = c[at] * (1 - inside)[..., None] + tone * inside[..., None]
        h[at] = h[at] * (1 - inside) + lift * inside
    crack, _, _, _ = plates(15, 5, 4, 2.0, 0.6, 0.55, 0.07)
    c = mix(c, col(40, 28, 22), crack * 0.8)
    h = h - 0.25 * crack
    c, h = lichen(c, h, 16, (168, 172, 150), 0.28)
    save_bark("spruce", c, np.clip(h, 0, 1), 0.9, 13)


def bark_scots_low():
    crack, pick, low, edge = plates(21, 6, 5, 1.8, 0.4, 0.3, 0.42)
    crack2, pick2, _, _ = plates(24, 14, 15, 1.4, 0.45, 0.55, 0.14)
    fine = noise(22, 40, 160, 4)
    layer = noise(23, 14, 90, 4)
    steps = np.floor(layer * 6) / 6
    c = mix(col(102, 90, 82), col(150, 136, 124), pick * 0.6 + pick2 * 0.4)
    c = mix(c, col(130, 92, 68), smooth(0.5, 0.75, noise(25, 8, 30, 4)))
    c = c * (0.55 + 0.5 * low + 0.25 * steps)[..., None] * (0.7 + 0.6 * fine)[..., None]
    h = smooth(0.0, 0.5, edge + (fine - 0.5) * 0.2) * 0.35 + 0.35 + 0.25 * low + 0.3 * (steps - 0.4) + (fine - 0.5) * 0.2
    h = h * (1 - 0.85 * crack) - 0.2 * crack2
    c = mix(c, c * 0.45, crack2)
    c = mix(c, col(58, 36, 26) * (0.5 + 1.0 * fine)[..., None], crack)
    save_bark("scots_low", c, np.clip(h, 0, 1), 0.92, 30)


def bark_scots_high():
    """Matte coppery pink, thin papery lamellae, no drawn outline."""
    broad = noise(31, 4, 8, 4)
    fine = noise(32, 48, 128, 3)
    c = mix(col(164, 124, 104), col(188, 150, 124), broad)
    c = mix(c, col(150, 104, 84), smooth(0.5, 0.75, noise(33, 5, 14, 4)))
    h = 0.45 + (fine - 0.5) * 0.12
    for seed, nx, ny, amp in ((34, 5, 34, 0.3), (35, 7, 56, 0.2), (36, 3, 18, 0.25)):
        sheet = noise(seed, nx, ny, 3) + (noise(seed + 10, 40, 110, 2) - 0.5) * 0.12
        on = smooth(0.54, 0.575, sheet)
        under = smooth(0.54, 0.575, np.roll(sheet, 6, 0)) * (1 - on)  # shade under a lifted edge
        c = mix(c, col(202, 170, 142) * (0.8 + 0.4 * noise(seed + 20, 6, 40))[..., None], on * 0.55)
        c = c * (1 - 0.28 * under)[..., None]
        h = h + amp * on - 0.1 * under
    c = c * (0.88 + 0.24 * fine)[..., None]
    save_bark("scots_high", c, np.clip(h, 0, 1), 0.82, 5)


def strokes(seed, count, length, thick, taper=True):
    """Horizontal dark dashes (lenticels), tiling; returns coverage 0..1."""
    rng = np.random.default_rng(seed)
    img = Image.new("L", (W * 3, H * 3), 0)
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = rng.random() * W, rng.random() * H
        ln = rng.uniform(*length)
        th = rng.uniform(*thick)
        pts = [(x + ln * t, y + rng.normal(0, th * 0.25)) for t in np.linspace(0, 1, 7)]
        for i in range(6):
            wide = th * (np.sin(np.pi * (i + 0.5) / 6) if taper else 1.0)
            for ox in (0, W, 2 * W):
                for oy in (0, H, 2 * H):
                    d.line([pts[i][0] + ox, pts[i][1] + oy, pts[i + 1][0] + ox, pts[i + 1][1] + oy], fill=255, width=max(int(wide), 1))
    img = img.crop((W, H, 2 * W, 2 * H))
    return np.asarray(img.filter(ImageFilter.GaussianBlur(0.7)), float) / 255


def bark_birch():
    fine = noise(41, 48, 96, 4)
    band = noise(42, 2, 40, 3)
    c = mix(col(232, 228, 216), col(196, 188, 172), smooth(0.45, 0.75, band))
    c = mix(c, col(222, 196, 170), smooth(0.68, 0.82, noise(43, 4, 14)))
    c = c * (0.9 + 0.2 * fine)[..., None]
    dash = strokes(44, 420, (8, 46), (2, 5))
    wide = strokes(45, 26, (60, 190), (5, 13))
    # Dark scars where limbs fell: few, unequal, ragged.
    x, y = np.meshgrid(np.arange(W, dtype=float), np.arange(H, dtype=float))
    x = x + (noise(46, 24, 48, 4) - 0.5) * 60
    y = y + (noise(47, 16, 90, 4) - 0.5) * 44
    knot = np.zeros((H, W))
    for cx, cy, size in ((140, 190, 46), (400, 610, 24), (60, 850, 13)):
        dx = (x - cx + W / 2) % W - W / 2
        dy = (y - cy + H / 2) % H - H / 2
        roof = dy + np.abs(dx) * 0.38  # a low inverted V
        body = np.hypot(dx / (size * 2.1), roof / (size * 0.62))
        knot = np.maximum(knot, 1 - smooth(0.6, 1.15, body + (noise(48, 20, 200, 4) - 0.5) * 2.6))
    dark = np.clip(dash * 0.8 + wide * 0.95 + knot * (0.45 + 0.75 * noise(49, 30, 220, 3)), 0, 1)
    c = mix(c, col(34, 30, 28) * (0.6 + 0.8 * fine)[..., None], dark)
    peel = smooth(0.6, 0.66, noise(48, 3, 22))
    h = 0.6 + 0.08 * peel + (fine - 0.5) * 0.1 - 0.25 * dash - 0.3 * wide + 0.25 * knot * fine
    save_bark("birch", c, np.clip(h, 0, 1), 0.55 + 0.35 * dark, 7)


def ridges(seed, nx, ny, warp, width):
    edge, pick = cells(seed, nx, ny, warp)
    return smooth(0.02, width, edge), pick


def bark_birch_dark():
    crack, pick, low, _ = plates(51, 8, 6, 1.8, 0.5, 0.25, 0.5)
    fine = noise(52, 64, 96, 4)
    h = np.clip(0.55 + 0.25 * low + (fine - 0.5) * 0.4 - 0.55 * crack, 0, 1)
    c = mix(col(84, 76, 68), col(132, 122, 110), pick * 0.5 + low * 0.5)
    c = mix(c, col(206, 200, 186), smooth(0.66, 0.8, noise(53, 10, 18)) * (1 - crack))
    c = mix(c * (0.7 + 0.6 * fine)[..., None], col(44, 37, 32), crack)
    save_bark("birch_dark", c, h, 0.92, 22)


def bark_beech():
    broad = noise(61, 3, 6, 4)
    fine = noise(62, 80, 160, 3)
    c = mix(col(92, 90, 83), col(126, 123, 113), broad)
    c = c * (0.93 + 0.14 * fine)[..., None]
    wrinkle = strokes(63, 260, (14, 70), (2, 3))
    fold = smooth(0.55, 0.7, noise(64, 3, 34, 2))
    c = mix(c, col(80, 77, 70), wrinkle * 0.45)
    c, h = lichen(c, 0.5 + (fine - 0.5) * 0.12 + (broad - 0.5) * 0.3, 65, (150, 154, 140), 0.42, 4, 8, 0.22, 0.5)
    c, h = lichen(c, h, 66, (78, 84, 66), 0.34, 7, 11, 0.18, 0.45)
    h = h - 0.12 * wrinkle + 0.08 * fold
    save_bark("beech", c, np.clip(h, 0, 1), 0.68, 5)


def bark_oak():
    top, pick = ridges(71, 13, 4, 1.1, 0.42)
    cross, _ = ridges(72, 12, 22, 0.8, 0.12)
    fine = noise(73, 64, 128, 4)
    h = top * (0.55 + 0.45 * (0.6 + 0.4 * cross)) + (fine - 0.5) * 0.3
    c = mix(col(106, 96, 84), col(140, 130, 116), pick)
    c = c * (0.65 + 0.7 * fine)[..., None]
    c = mix(col(34, 26, 19), c, smooth(0.05, 0.8, h))
    c, h = lichen(c, h, 74, (148, 156, 122), 0.26)
    save_bark("oak", c, np.clip(h, 0, 1), 0.93, 30)


def bark_holm():
    crack, pick, low, _ = plates(81, 16, 17, 1.9, 0.6, 0.45, 0.3)
    deep, _, _, _ = plates(84, 5, 3, 2.2, 0.5, 0.4, 0.14)
    fine = noise(82, 64, 128, 3)
    c = mix(col(110, 104, 94), col(150, 144, 132), pick * 0.5 + noise(85, 5, 9) * 0.5)
    c = c * (0.62 + 0.45 * low)[..., None] * (0.75 + 0.5 * fine)[..., None]
    c = mix(c, col(62, 54, 46), np.maximum(crack, deep))
    c, h = lichen(c, 0.5 + 0.2 * low + (fine - 0.5) * 0.3 - 0.4 * crack - 0.5 * deep, 83, (178, 180, 160), 0.3)
    save_bark("holm", c, np.clip(h, 0, 1), 0.9, 12)


def bark_aleppo():
    crack, pick, low, edge = plates(91, 7, 6, 1.9, 0.45, 0.3, 0.5)
    crack2, pick2, _, _ = plates(94, 16, 18, 1.5, 0.5, 0.6, 0.12)
    fine = noise(92, 48, 128, 4)
    layer = np.floor(noise(93, 12, 70, 4) * 5) / 5
    c = mix(col(130, 124, 118), col(172, 166, 156), pick * 0.6 + pick2 * 0.4)
    c = mix(c, col(122, 88, 74), smooth(0.6, 0.8, noise(95, 8, 24, 4)))
    c = c * (0.6 + 0.45 * low + 0.2 * layer)[..., None] * (0.76 + 0.48 * fine)[..., None]
    h = smooth(0.0, 0.45, edge) * 0.3 + 0.35 + 0.25 * low + 0.25 * (layer - 0.4) + (fine - 0.5) * 0.2
    c = mix(c, c * 0.55, crack2)
    c = mix(c, col(80, 48, 38) * (0.6 + 0.8 * fine)[..., None], crack)
    save_bark("aleppo", c, np.clip(h * (1 - 0.8 * crack) - 0.15 * crack2, 0, 1), 0.9, 22)


def bark_dead():
    grain = noise(101, 90, 5, 4)
    split, _ = ridges(102, 9, 2, 0.6, 0.05)
    broad = noise(103, 3, 5, 3)
    c = mix(col(88, 82, 73), col(140, 134, 124), grain)
    c = mix(c, col(96, 74, 52), smooth(0.58, 0.72, broad))
    c = mix(col(30, 24, 18), c, split)
    h = np.clip(0.3 + 0.4 * split + 0.3 * grain - 0.2 * smooth(0.58, 0.62, broad), 0, 1)
    save_bark("dead", c, h, 0.8, 10)


# ---------------------------------------------------------------- sprigs

S = 2048  # drawn at twice the size, then reduced


class Sprig:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.c = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        self.d = Image.new("RGBA", (S, S), (128, 128, 200, 128))
        self.dc = ImageDraw.Draw(self.c)
        self.dd = ImageDraw.Draw(self.d)

    def stem(self, pts, wide, rgb=(74, 56, 38)):
        for i in range(len(pts) - 1):
            w = max(int(wide * (1 - 0.7 * i / len(pts))), 2)
            self.dc.line([tuple(pts[i]), tuple(pts[i + 1])], fill=rgb + (255,), width=w)
            self.dd.line([tuple(pts[i]), tuple(pts[i + 1])], fill=(128, 128, 220, 0), width=w)

    def shape(self, pts, rgb, nx, ny, rough, through):
        pts = [tuple(p) for p in pts]
        self.dc.polygon(pts, fill=tuple(int(np.clip(v, 0, 255)) for v in rgb) + (255,))
        self.dd.polygon(pts, fill=(int(128 + 127 * nx), int(128 + 127 * ny), int(rough * 255), int(through * 255)))

    def needle(self, at, angle, length, wide, rgb):
        d = np.array([np.sin(angle), -np.cos(angle)])
        s = np.array([-d[1], d[0]])
        tip = at + d * length
        mid = at + d * length * 0.55
        for side in (-1, 1):
            tone = np.array(rgb) * (1.0 + 0.1 * side)
            self.shape([at + s * side * wide * 0.3, mid + s * side * wide, tip, mid, at], tone,
                       s[0] * side * 0.5, -s[1] * side * 0.5, 0.45, 0.35)

    def leaf(self, at, angle, length, wide, rgb, point=0.5, vein=True):
        d = np.array([np.sin(angle), -np.cos(angle)])
        s = np.array([-d[1], d[0]])
        t = np.linspace(0, 1, 11)
        half = wide * np.sin(np.pi * t ** (0.6 + point * 0.3)) ** 0.8 * (1 - 0.15 * t)
        spine = at[None] + d[None] * (length * t)[:, None]
        for side in (-1, 1):
            edge = spine + s[None] * (side * half)[:, None]
            tone = np.array(rgb) * (1.0 + 0.09 * side)
            self.shape(list(edge) + list(spine[::-1]), tone, s[0] * side * 0.35, -s[1] * side * 0.35, 0.4, 0.75)
        if vein:
            self.dc.line([tuple(at), tuple(at + d * length * 0.85)], fill=tuple(int(min(v * 1.35, 255)) for v in rgb) + (255,), width=4)

    def save(self, name):
        c = np.asarray(self.c.resize((1024, 1024), Image.LANCZOS), float)
        d = np.asarray(self.d.resize((1024, 1024), Image.LANCZOS), float)
        # Colour under the cut-out: the mean leaf colour, so that mip maps do not darken the edges.
        a = c[..., 3:] / 255
        mean = (c[..., :3] * a).sum((0, 1)) / a.sum()
        solid = np.maximum(a, 1e-3)
        blur = np.asarray(self.c.resize((1024, 1024), Image.LANCZOS).filter(ImageFilter.GaussianBlur(6)), float)
        near = np.where(blur[..., 3:] > 12, blur[..., :3] * 255 / np.maximum(blur[..., 3:], 1), mean)
        c[..., :3] = np.where(a > 0.04, c[..., :3] / np.where(a > 0.97, 1.0, np.maximum(solid, 0.6)) , near)
        # Same for the detail map: its blank ground let more light through than the leaves, which drew
        # a bright outline around every card.
        d_mean = (d * a).sum((0, 1)) / a.sum()
        soft = Image.fromarray((a[..., 0] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6))
        soft = np.asarray(soft, float)[..., None] / 255
        spread = [np.asarray(Image.fromarray((d[..., k] * a[..., 0]).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6)), float) for k in range(4)]
        d_near = np.where(soft > 0.05, np.stack(spread, -1) / np.maximum(soft, 0.05), d_mean)
        d = np.where(a > 0.9, d, d_near)
        to8 = lambda x: (np.clip(x, 0, 255) + 0.5).astype(np.uint8)
        Image.fromarray(to8(c)).save(OUT / f"leaf_{name}_c.webp", quality=92, method=6, exact=True)
        Image.fromarray(to8(d)).save(OUT / f"leaf_{name}_d.webp", lossless=True, method=4, exact=True)


def curve(a, b, bend, n=14):
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    s = np.array([-d[1], d[0]])
    return [a + d * t + s * bend * np.sin(np.pi * t) for t in np.linspace(0, 1, n)]


def along(path, t):
    x = min(max(t, 0), 0.999) * (len(path) - 1)
    i = int(x)
    d = path[i + 1] - path[i]
    return path[i] + d * (x - i), np.arctan2(d[0], -d[1])


def brushed(s, path, length, wide, green, gap, spread=(0.55, 1.05), start=0.0, fade=True):
    """A twig covered with thin needles on both sides, shorter towards the tip."""
    rng = s.rng
    count = max(int(np.linalg.norm(path[-1] - path[0]) * (1 - start) / gap), 3)
    for i in range(count):
        t = start + (1 - start) * (i + rng.random()) / count
        at, a = along(path, t)
        side = 1 if i % 2 else -1
        ln = length * rng.uniform(0.75, 1.1) * ((1 - 0.35 * t) if fade else 1.0)
        lean = rng.uniform(*spread) if rng.random() < 0.8 else rng.uniform(0.0, 0.5)
        s.needle(at, a + side * lean, ln, wide, np.asarray(green) * rng.uniform(0.72, 1.28))
    for k in range(5):
        s.needle(path[-1], along(path, 1)[1] + (k - 2) * 0.28, length * 0.7, wide, np.asarray(green) * rng.uniform(0.9, 1.3))


def leaf_spruce():
    """A lance-shaped bough about 0.9 m long: thin twigs in a flat comb, needles of 2 cm."""
    s = Sprig(201)
    rng = s.rng
    bark = (84, 60, 40)
    old, new = np.array((46, 64, 34)), np.array((68, 88, 42))
    main = curve((1024, 2040), (1024 + rng.uniform(-30, 30), 70), 0.015, 30)
    twigs = []
    for k in range(21):
        t = 0.03 + 0.9 * k / 21 + rng.uniform(-0.012, 0.012)
        for side in (-1, 1):
            at, a = along(main, t + (0.02 if side > 0 else 0.0))
            ln = (760 * min(1.0, 0.55 + 2.2 * t) * (1 - t) ** 0.8 + 90) * rng.uniform(0.62, 1.12)
            ang = a + side * rng.uniform(0.72, 1.0)
            end = np.clip(at + np.array([np.sin(ang), -np.cos(ang)]) * ln, 60, S - 60)
            twig = curve(at, end, -side * rng.uniform(0.04, 0.12), 12)
            twigs.append((twig, ln))
            for m in range(int(ln / 150)):
                u = 0.25 + 0.6 * (m + rng.random() * 0.5) / max(int(ln / 150), 1)
                spot, b = along(twig, u)
                hand = 1 if m % 2 else -1
                small = ln * rng.uniform(0.22, 0.36) * (1.15 - u)
                turn = b + hand * rng.uniform(0.6, 0.95)
                tip = np.clip(spot + np.array([np.sin(turn), -np.cos(turn)]) * small, 50, S - 50)
                twigs.append((curve(spot, tip, 0.05 * hand, 8), small))
    rng.shuffle(twigs)
    for path, ln in twigs:
        s.stem(path, 9, bark)
        brushed(s, path, 50, 3.4, old * rng.uniform(0.75, 1.2), 5.0)
        if rng.random() < 0.45:
            brushed(s, path, 44, 3.4, new * rng.uniform(0.85, 1.1), 6.0, start=0.72)
    s.stem(main, 22, bark)
    brushed(s, main, 54, 3.6, old * 1.1, 5.0)
    s.save("spruce")


def leaf_pine():
    """A pine branchlet about 0.8 m long: many short shoots, each a small brush of thin needles."""
    s = Sprig(204)
    rng = s.rng
    bark = (96, 70, 48)
    main = curve((1024, 2040), (1030, 330), 0.04, 24)
    s.stem(main, 26, bark)
    shoots = [(np.array((1030.0, 330.0)), 0.0)]
    for k in range(13):
        t = 0.2 + 0.76 * k / 13 + rng.uniform(-0.02, 0.02)
        at, a = along(main, t)
        side = 1 if k % 2 else -1
        ang = a + side * rng.uniform(0.55, 1.15)
        ln = rng.uniform(480, 800) * (1.08 - 0.75 * t)
        end = np.clip(at + np.array([np.sin(ang), -np.cos(ang)]) * ln, 190, S - 190)
        branch = curve(at, end, -side * 0.08, 14)
        s.stem(branch, 13, bark)
        shoots.append((end, along(branch, 1)[1]))
        for m in range(3):
            spot, b = along(branch, rng.uniform(0.35, 0.95))
            turn = b + (1 if m % 2 else -1) * rng.uniform(0.5, 1.0)
            tip = np.clip(spot + np.array([np.sin(turn), -np.cos(turn)]) * rng.uniform(120, 260), 170, S - 170)
            s.stem([spot, tip], 9, bark)
            shoots.append((tip, turn))
    rng.shuffle(shoots)
    for at, a in shoots:
        d = np.array([np.sin(a), -np.cos(a)])
        tone = rng.uniform(0.75, 1.2)
        reach = rng.uniform(170, 250)
        for i in range(105):
            back = rng.random()
            green = np.array((58, 78, 42)) * tone * rng.uniform(0.72, 1.3)
            if back > 0.85 and rng.random() < 0.10:
                green = np.array((122, 100, 54))
            lean = rng.normal(0, 0.62) + (1 if i % 2 else -1) * (0.25 + 0.4 * back)
            s.needle(at - d * back * reach, a + lean, rng.uniform(100, 150), 3.6, green)
    s.save("pine")


def leaf_birch():
    s = Sprig(202)
    rng = s.rng
    main = curve((1024, 2040), (1080, 150), -0.06, 24)
    strings = [main]
    for k in range(9):
        t = 0.08 + 0.8 * k / 9
        at, a = along(main, t)
        side = 1 if k % 2 else -1
        ang = a + side * rng.uniform(0.45, 0.95)
        ln = rng.uniform(520, 900) * (1 - 0.45 * t)
        end = np.clip(at + np.array([np.sin(ang), -np.cos(ang)]) * ln, 130, S - 130)
        strings.append(curve(at, end, side * rng.uniform(0.04, 0.14)))
    for path in strings:
        s.stem(path, 16 if path is main else 8, (66, 46, 40))
        ln = np.linalg.norm(path[-1] - path[0])
        n = int(ln / 40)
        for i in range(n):
            at, a = along(path, 0.12 + 0.88 * (i + rng.random() * 0.6) / n)
            side = 1 if i % 2 else -1
            ang = a + side * rng.uniform(0.6, 1.5)
            stalk = at + np.array([np.sin(ang), -np.cos(ang)]) * rng.uniform(20, 45)
            s.stem([at, stalk], 4, (90, 84, 46))
            green = np.array((88, 118, 42)) * rng.uniform(0.75, 1.2)
            if rng.random() < 0.05:
                green = np.array((176, 160, 52))
            ln_ = rng.uniform(84, 122)
            s.leaf(stalk, ang + rng.uniform(-0.3, 0.3), ln_, ln_ * 0.40, green, point=1.0)
    s.save("birch")


def leaf_holm():
    s = Sprig(203)
    rng = s.rng
    main = curve((1024, 2040), (1010, 420), 0.04, 20)
    paths = [main]
    for k in range(11):
        t = 0.1 + 0.85 * k / 11
        at, a = along(main, t)
        side = 1 if k % 2 else -1
        ang = a + side * rng.uniform(0.5, 1.2)
        end = np.clip(at + np.array([np.sin(ang), -np.cos(ang)]) * rng.uniform(380, 720) * (1.1 - 0.5 * t), 170, S - 170)
        paths.append(curve(at, end, -side * 0.07))
    order = []
    for path in paths:
        s.stem(path, 20 if path is main else 11, (74, 62, 50))
        ln = np.linalg.norm(path[-1] - path[0])
        n = int(ln / 24) + 5
        for i in range(n):
            order.append((path, min((i + rng.random()) / n * 0.95 + 0.1, 1.0), 1 if i % 2 else -1))
    rng.shuffle(order)
    for i, (path, t, side) in enumerate(order):
        at, a = along(path, t)
        ang = a + side * rng.uniform(0.3, 1.4)
        deep = i / len(order)
        green = np.array((58, 80, 46)) * (0.65 + 0.6 * deep) * rng.uniform(0.85, 1.15)
        if rng.random() < 0.14:
            green = np.array((126, 138, 112)) * rng.uniform(0.85, 1.1)  # pale underside
        ln_ = rng.uniform(100, 148)
        s.leaf(at, ang, ln_, ln_ * 0.30, green, point=0.6)
    s.save("holm")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    what = sys.argv[1:] or ["bark", "leaf"]
    for key, value in list(globals().items()):
        if (key.split("_")[0] in what or key in what) and callable(value):
            value()
            print(key)
