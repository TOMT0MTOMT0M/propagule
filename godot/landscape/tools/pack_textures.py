"""Prépare les textures de `godot/landscape/textures/` à partir de scans CC0 (Poly Haven, ambientCG).

Usage : python pack_textures.py <dossier des sources> <dossier de sortie>
Sol et matières : `mat_<couche>_c.webp` (couleur + hauteur) et `mat_<couche>_d.webp` (normale xy, rugosité, occlusion).
Plantes : rameaux composés feuille par feuille, `leaf_<couche>_c.webp` (couleur + découpe) et `leaf_<couche>_d.webp`
(normale xy, rugosité, épaisseur : 1 = limbe mince qui laisse passer la lumière).
"""
import math
import sys

import numpy as np
from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
RES = 1024
rng = np.random.default_rng(2200)


def load(name, mode="RGB", size=None):
    image = Image.open(f"{SRC}/{name}.jpg")
    if image.mode.startswith("I"):
        image = image.point(lambda v: v / 256).convert("L")
    image = image.convert(mode)
    return image.resize((size, size), Image.LANCZOS) if size else image


def save(array, name, quality=88):
    image = Image.fromarray(np.clip(array, 0, 255).astype(np.uint8), "RGBA")
    image.save(f"{OUT}/{name}.webp", quality=quality, method=6, exact=True)


# --- Matières -------------------------------------------------------------------------------------
# couche: (scan, gain de couleur, saturation, teinte)
MATERIALS = {
    0: ("forest_leaves_03", 0.95, 0.85, (1.0, 0.97, 0.92)),
    2: ("mossy_rock", 0.95, 0.55, (1.0, 0.98, 0.95)),
    3: ("ganges_river_pebbles", 0.72, 0.8, (1.0, 0.97, 0.92)),
    4: ("brown_mud", 1.15, 1.0, (1.06, 1.0, 0.90)),
    5: ("gravel_embedded_concrete", 0.88, 0.7, (1.0, 0.98, 0.93)),
    7: ("japanese_zelkova_bark", 0.62, 0.55, (1.0, 0.98, 0.94)),
}


def material(layer, scan, gain, saturation, tint):
    color = np.asarray(load(f"{scan}__Diffuse"), np.float32)
    grey = color.mean(axis=2, keepdims=True)
    color = (grey + (color - grey) * saturation) * gain * np.array(tint, np.float32)
    height = np.asarray(load(f"{scan}__Displacement", "L"), np.float32)
    low, high = np.percentile(height, [1, 99])
    height = (height - low) / max(high - low, 1.0) * 255
    normal = np.asarray(load(f"{scan}__nor_gl"), np.float32)
    rough = np.asarray(load(f"{scan}__Rough", "L"), np.float32)
    ao = np.asarray(load(f"{scan}__AO", "L"), np.float32)
    save(np.dstack([color, height]), f"mat_{layer}_c", 90)
    # Le vert est retourné : le moteur lit la carte en v descendant.
    save(np.dstack([normal[..., 0], 255 - normal[..., 1], rough, ao]), f"mat_{layer}_d", 90)


# --- Feuilles -------------------------------------------------------------------------------------
def cut(color, alpha, normal, box, turn=0.0):
    """Découpe une feuille (box en fractions x0, y0, x1, y1), pétiole en bas."""
    w, h = color.size
    area = tuple(int(v) for v in (box[0] * w, box[1] * h, box[2] * w, box[3] * h))
    alpha = alpha.resize(color.size)
    normal = normal.resize(color.size)
    c = np.dstack([np.asarray(color.crop(area)), np.asarray(alpha.crop(area))])
    n = np.asarray(normal.crop(area))
    if turn:
        c = np.asarray(Image.fromarray(c, "RGBA").rotate(turn, Image.BICUBIC, expand=True))
        n = np.asarray(Image.fromarray(n, "RGB").rotate(turn, Image.BICUBIC, expand=True))
    return c, n


def grid(scan, columns, lines, turn=0.0):
    color = load(f"{scan}_1K-JPG_Color")
    alpha = load(f"{scan}_1K-JPG_Opacity", "L")
    normal = load(f"{scan}_1K-JPG_NormalGL")
    out = []
    a = np.asarray(alpha)
    for j in range(lines):
        for i in range(columns):
            box = [i / columns, j / lines, (i + 1) / columns, (j + 1) / lines]
            tile = a[int(box[1] * a.shape[0]) : int(box[3] * a.shape[0]), int(box[0] * a.shape[1]) : int(box[2] * a.shape[1])] > 90
            if tile.sum() < 400:
                continue
            # On ne garde que le bloc central : pas de rognure de la feuille voisine.
            rows = tile.any(axis=1)
            top = bottom = len(rows) // 2
            while top > 0 and rows[top - 1]:
                top -= 1
            while bottom < len(rows) - 1 and rows[bottom + 1]:
                bottom += 1
            tile[:top] = False
            tile[bottom + 1 :] = False
            ys, xs = np.where(tile)
            sx, sy = a.shape[1], a.shape[0]
            tight = [box[0] + xs.min() / sx, box[1] + ys.min() / sy, box[0] + (xs.max() + 1) / sx, box[1] + (ys.max() + 1) / sy]
            out.append(cut(color, alpha, normal, tight, turn))
    return out


class Sheet:
    def __init__(self, size=RES * 2):
        self.n = size
        self.color = np.zeros((size, size, 3), np.float32)
        self.alpha = np.zeros((size, size), np.float32)
        self.tilt = np.zeros((size, size, 2), np.float32)
        self.thin = np.ones((size, size), np.float32)

    def paste(self, leaf, base, angle, length, gain=1.0, tint=(1, 1, 1), bend=0.0, thin=1.0, shade=0.0):
        """Pose une feuille : `base` (x, y en fractions, y vers le bas), angle 0 = vers le haut."""
        color, normal = leaf
        h, w = color.shape[:2]
        size = max(int(length * self.n), 4)
        width = max(int(size * w / h), 3)
        c = Image.fromarray(color, "RGBA").resize((width, size), Image.LANCZOS)
        m = Image.fromarray(normal, "RGB").resize((width, size), Image.LANCZOS)
        pad = Image.new("RGBA", (2 * size + width, 2 * size), (0, 0, 0, 0))
        pad.paste(c, (size, 0))
        deg = -math.degrees(angle)
        pad = pad.rotate(deg, Image.BICUBIC)
        nad = Image.new("RGB", pad.size, (128, 128, 255))
        nad.paste(m, (size, 0))
        nad = nad.rotate(deg, Image.BICUBIC, fillcolor=(128, 128, 255))
        px = np.asarray(pad, np.float32)
        nm = np.asarray(nad, np.float32)[..., :2] / 127.5 - 1.0
        # La normale tourne avec la feuille ; un pli général donne à chacune sa propre lumière.
        ca, sa = math.cos(angle), math.sin(angle)
        nx = nm[..., 0] * ca + nm[..., 1] * sa
        ny = -nm[..., 0] * sa + nm[..., 1] * ca
        nx = nx + bend * ca
        ny = ny - bend * sa
        cx, cy = int(base[0] * self.n), int(base[1] * self.n)
        x0, y0 = cx - pad.size[0] // 2, cy - size
        ax0, ay0 = max(x0, 0), max(y0, 0)
        ax1, ay1 = min(x0 + pad.size[0], self.n), min(y0 + pad.size[1], self.n)
        if ax0 >= ax1 or ay0 >= ay1:
            return
        s = (slice(ay0 - y0, ay1 - y0), slice(ax0 - x0, ax1 - x0))
        d = (slice(ay0, ay1), slice(ax0, ax1))
        a = px[s][..., 3] / 255.0
        k = a[..., None]
        # Ombre portée sur ce qui est dessous : les couches se lisent.
        if shade > 0:
            self.color[d] *= 1.0 - shade * np.roll(k, (size // 26, size // 40), (0, 1))
        self.color[d] = self.color[d] * (1 - k) + px[s][..., :3] * gain * np.array(tint, np.float32) * k
        self.tilt[d] = self.tilt[d] * (1 - k) + np.dstack([nx, ny])[s] * k
        self.thin[d] = self.thin[d] * (1 - a) + thin * a
        self.alpha[d] = np.maximum(self.alpha[d], a)

    def twig(self, points, w0, w1, color=(78, 62, 44)):
        from PIL import ImageDraw

        mask = Image.new("L", (self.n, self.n))
        draw = ImageDraw.Draw(mask)
        for i in range(len(points) - 1):
            t = i / max(len(points) - 2, 1)
            a, b = points[i], points[i + 1]
            draw.line([a[0] * self.n, a[1] * self.n, b[0] * self.n, b[1] * self.n], fill=255, width=max(int((w0 + (w1 - w0) * t) * self.n), 2))
        k = np.asarray(mask, np.float32)[..., None] / 255
        self.color = self.color * (1 - k) + np.array(color, np.float32) * k
        self.thin = self.thin * (1 - k[..., 0])
        self.alpha = np.maximum(self.alpha, k[..., 0])

    def write(self, name, rough=0.55):
        small = lambda a: np.asarray(a.reshape(RES, self.n // RES, RES, self.n // RES, -1).mean(axis=(1, 3)))
        alpha = small(self.alpha[..., None])[..., 0]
        color = small(self.color * self.alpha[..., None]) / np.maximum(alpha, 1e-3)[..., None]
        # Dilatation : les mipmaps ne doivent pas ramener de noir au bord des feuilles.
        fill, weight = color * (alpha > 0.3)[..., None], (alpha > 0.3).astype(np.float32)
        total, mass = fill.copy(), weight.copy()
        for step in (2, 4, 8, 16, 32, 64, 128, 256):
            low = np.asarray(Image.fromarray(np.uint8(np.clip(fill, 0, 255))).resize((RES // step,) * 2, Image.BOX).resize((RES,) * 2, Image.BILINEAR), np.float32)
            lw = np.asarray(Image.fromarray(np.uint8(weight * 255)).resize((RES // step,) * 2, Image.BOX).resize((RES,) * 2, Image.BILINEAR), np.float32) / 255
            grow = (mass < 0.5) & (lw > 0.02)
            total[grow] = (low / np.maximum(lw, 0.02)[..., None])[grow]
            mass[grow] = 1.0
        color = np.where((alpha > 0.3)[..., None], color, total)
        tilt = small(self.tilt)
        thin = small(self.thin[..., None])[..., 0]
        save(np.dstack([color, alpha * 255]), f"{name}_c", 88)
        save(np.dstack([(tilt[..., 0] * 0.5 + 0.5) * 255, (-tilt[..., 1] * 0.5 + 0.5) * 255, np.full_like(alpha, rough * 255), thin * 255]), f"{name}_d", 85)
        print(name, "coverage %.2f" % (alpha > 0.5).mean())


def curve(start, angle, length, bend, steps=14):
    points, x, y = [start], start[0], start[1]
    for i in range(steps):
        angle += bend / steps + rng.normal(0, 0.05)
        x += math.sin(angle) * length / steps
        y -= math.cos(angle) * length / steps
        points.append((x, y))
    return points


def broadleaf(name, leaves, size, per_twig, gain, tint):
    """Rameau alterne : un axe, des ramilles, des feuilles à plat vers la lumière."""
    sheet = Sheet()
    axis = curve((0.5, 0.99), rng.normal(0, 0.05), 0.72, 0.25)
    twigs = [(axis, 0.0)]
    for i in range(3, 14, 1):
        side = 1 if i % 2 else -1
        reach = 0.47 * (1.0 - 0.045 * i) * rng.uniform(0.7, 1.12)
        twigs.append((curve(axis[i], side * rng.uniform(0.75, 1.15), reach, -side * 0.5), side))
    order = []
    for points, side in twigs:
        sheet.twig(points, 0.0052 if side == 0 else 0.0032, 0.0016)
        for k in range(per_twig):
            t = (k + rng.uniform(0.2, 0.8)) / per_twig
            i = min(int(t * 14), 13)
            p, q = points[i], points[i + 1]
            way = math.atan2(q[0] - p[0], -(q[1] - p[1]))
            order.append((p, way + (1 if k % 2 else -1) * rng.uniform(0.35, 1.05) * (1.15 - t * 0.9), size * rng.uniform(0.6, 1.12)))
        order.append((points[-1], way, size))
    rng.shuffle(order)
    for index, (p, angle, length) in enumerate(order):
        depth = index / len(order)
        warm = rng.uniform(-1, 1)
        tone = gain * (0.62 + 0.45 * depth) * rng.uniform(0.85, 1.15)
        color = (tint[0] * (1 + 0.14 * warm), tint[1], tint[2] * (1 - 0.18 * warm))
        if rng.random() < 0.025:
            color = (1.5, 0.95, 0.5)
        sheet.paste(leaves[rng.integers(len(leaves))], p, angle, length, tone, color, rng.uniform(-0.55, 0.55), 1.0, 0.32)
    sheet.write(name)


def main():
    for layer, args in ({} if "--plants" in sys.argv else MATERIALS).items():
        material(layer, *args)

    # 0 : frondes de fougère, étirée à toute la carte.
    color, alpha, normal = load("fern_02__Diffuse"), load("fern_02__Alpha", "L"), load("fern_02__nor_gl")
    frond = cut(color, alpha, normal, (0.305, 0.02, 0.465, 0.77))
    sheet = Sheet()
    c, n = frond
    c = np.asarray(Image.fromarray(c, "RGBA").resize((int(sheet.n * 0.98), sheet.n), Image.LANCZOS))
    n = np.asarray(Image.fromarray(n, "RGB").resize((int(sheet.n * 0.98), sheet.n), Image.LANCZOS))
    sheet.paste((c, n), (0.5, 0.999), 0.0, 0.998, 1.0)
    sheet.write("leaf_0", 0.6)

    hornbeam = grid("LeafSet014", 3, 2)
    beech = grid("LeafSet024", 3, 3)
    oak = grid("LeafSet016", 3, 2)
    broadleaf("leaf_1", hornbeam + beech, 0.105, 10, 0.62, (0.80, 0.98, 0.75))
    broadleaf("leaf_4", oak, 0.125, 8, 0.60, (0.86, 0.98, 0.72))

    # 2 : lierre, six feuilles isolées dans une grille 3 × 2 (une par carte).
    ivy = grid("LeafSet017", 2, 3)
    sheet = Sheet()
    for i, leaf in enumerate(ivy[:6]):
        h, w = leaf[0].shape[:2]
        length = min(0.46, 0.31 * h / w)
        x, y = (i % 3 + 0.5) / 3, (i // 3 + 1) / 2 - 0.015
        sheet.paste(leaf, (x, y), 0.0, length, 0.62, (0.86, 1.0, 0.78), 0.0)
    sheet.write("leaf_2", 0.42)

    # 3 : rameau de pin, aiguilles scannées.
    color, alpha, normal = load("pine_tree_01__twig_diff"), load("pine_tree_01__twig_alpha", "L"), load("pine_tree_01__twig_nor_gl")
    twig = cut(color, alpha, normal, (0.03, 0.04, 0.215, 0.43))
    # Le scan garde des chutes de matière autour de la tige : on les efface.
    h, w = twig[0].shape[:2]
    y, x = np.mgrid[0:h, 0:w]
    twig[0][..., 3][(y > h * 0.70) & (np.abs(x - w * 0.46) > w * 0.07)] = 0
    sheet = Sheet()
    axis = curve((0.5, 0.99), 0.0, 0.66, 0.1)
    sheet.twig(axis, 0.008, 0.003, (70, 52, 38))
    for i in range(1, 15):
        for side in (-1, 1):
            points = curve(axis[i], side * rng.uniform(0.7, 1.1), 0.36 * (1 - i * 0.045), -side * 0.35)
            sheet.twig(points, 0.004, 0.002, (70, 52, 38))
            for k in (3, 7, 11):
                p, q = points[k], points[k + 1]
                way = math.atan2(q[0] - p[0], -(q[1] - p[1]))
                sheet.paste(twig, p, way + rng.normal(0, 0.2), 0.24 * rng.uniform(0.8, 1.15), 0.95 * rng.uniform(0.75, 1.15), (0.82, 1.0, 0.8), rng.uniform(-0.3, 0.3), 0.35, 0.25)
    sheet.write("leaf_3", 0.6)

    # 5 : tapis bas, feuilles de ficaire en rosette.
    color, alpha, normal = load("celandine_01__Diffuse"), load("celandine_01__Alpha", "L"), load("celandine_01__nor_gl")
    small = [cut(color, alpha, normal, b, t) for b, t in (((0.02, 0.01, 0.22, 0.235), 0), ((0.43, 0.04, 0.6, 0.235), 0), ((0.745, 0.125, 0.96, 0.35), 0), ((0.555, 0.275, 0.715, 0.445), 180))]
    sheet = Sheet()
    for i in range(46):
        turn, far = rng.uniform(0, 2 * math.pi), 0.33 * math.sqrt(rng.uniform(0, 1))
        sheet.paste(small[i % 4], (0.5 + far * math.sin(turn), 0.5 - far * math.cos(turn)), turn + rng.normal(0, 0.5), rng.uniform(0.09, 0.17), (0.6 + 0.55 * i / 46), (1, 1, 0.9), rng.uniform(-0.5, 0.5), 1.0, 0.35)
    sheet.write("leaf_5", 0.5)


main()
