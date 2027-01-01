"""Contour serré de chaque feuille de carte -> `../leaf_outlines.gd` (docs/monde/arbres/ombre-des-arbres.md).

    python godot/landscape/trees/tools/leaf_outlines.py            # écrit le fichier et dit l'aire gardée
    python godot/landscape/trees/tools/leaf_outlines.py --check    # le relit et vérifie qu'il contient chaque feuille

À relancer dès qu'une texture `leaf_*_c.webp` ou un `mip_gain` change (sinon le jeu écrit une erreur au chargement). Le contour est convexe et contient tout ce que la découpe de
`foliage.gdshader` peut garder, filtre compris, aux niveaux de réduction 0 à LAST ; au-delà, la carte entière sert.
Dépendances : numpy, scipy, Pillow.
"""

import hashlib
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import ConvexHull

HERE = pathlib.Path(__file__).resolve().parent.parent
# Couche, texture, plus fort `mip_gain` de species.gd, quatre cases (le maillage simple lit les deux du bas).
LEAVES = [
    (6, "spruce", 0.08, False), (7, "birch", 0.16, False), (8, "holm", 0.16, False), (9, "pine", 0.08, True),
    (10, "beech", 0.08, True), (11, "oak", 0.08, True), (12, "ilex", 0.08, True), (13, "juniper", 0.08, True),
]
LAST = 6
SIDES = 8
# Seuil de la découpe : 0,42, moins l'arrondi.
CUT = 0.415


def kept(alpha, gain):
    """Tout point que la découpe peut garder, à un niveau au moins, avec la filtration entre points de la texture."""
    size = alpha.shape[0]
    out = np.zeros((size, size), bool)
    level, at = alpha, np.arange(size) + 0.5
    for i in range(LAST + 1):
        # Le gain se règle sur le plus grand côté du pixel, la lecture sur le plus petit : 1,5 niveau de marge.
        strong = 1.0 + gain * (i + 2.5)
        if i == 0:
            read = ndimage.maximum_filter(level, 3)
        else:
            spot = np.clip(at / 2**i - 0.5, 0, level.shape[0] - 1)
            low = np.floor(spot).astype(int)
            high = np.minimum(low + 1, level.shape[0] - 1)
            part = spot - low
            rows = level[low] * (1 - part)[:, None] + level[high] * part[:, None]
            read = rows[:, low] * (1 - part) + rows[:, high] * part
        out |= read * strong >= CUT
        level = (level[::2, ::2] + level[1::2, ::2] + level[::2, 1::2] + level[1::2, 1::2]) / 4
    return out


def area(shape):
    x, y = shape.T
    return abs((x * np.roll(y, -1) - y * np.roll(x, -1)).sum()) / 2


def outline(mask):
    """Enveloppe convexe ramenée à SIDES sommets en retirant les côtés qui coûtent le moins, sans sortir de la carte."""
    ys, xs = np.nonzero(mask)
    spots = np.r_[np.c_[xs, ys], np.c_[xs + 1, ys], np.c_[xs, ys + 1], np.c_[xs + 1, ys + 1]] / mask.shape[0]
    shape = spots[ConvexHull(spots).vertices]
    while len(shape) > SIDES:
        best = None
        for i in range(len(shape)):
            a, b, c, d = (shape[(i + k) % len(shape)] for k in (-1, 0, 1, 2))
            r, s = b - a, c - d
            den = r[0] * s[1] - r[1] * s[0]
            if abs(den) < 1e-12:
                continue
            t = ((d - a)[0] * s[1] - (d - a)[1] * s[0]) / den
            v = ((d - a)[0] * r[1] - (d - a)[1] * r[0]) / den
            q = a + t * r
            if t < 1 - 1e-9 or v < 1 - 1e-9 or q.min() < -1e-9 or q.max() > 1 + 1e-9:
                continue
            more = area(np.array([b, q, c]))
            if best is None or more < best[0]:
                best = (more, i, q)
        if best is None:
            break
        _, i, q = best
        shape[i] = q
        shape = np.delete(shape, (i + 1) % len(shape), 0)
    # Un cheveu de large, pour l'arrondi des coordonnées.
    middle = shape.mean(0)
    return np.clip(middle + (shape - middle) * 1.002, 0, 1)


def corners(shape):
    """Le coin de la carte où va chaque sommet, dans l'ordre du contour, chacun des quatre pris au moins une fois."""
    turn = np.array([[0, 0], [1, 0], [1, 1], [0, 1]])
    x, y = shape.T
    if (x * np.roll(y, -1) - y * np.roll(x, -1)).sum() < 0:
        turn = turn[::-1]
    best = None
    count = len(shape)
    for start in range(count):
        for a in range(1, count - 2):
            for b in range(a + 1, count - 1):
                for c in range(b + 1, count):
                    pick = np.searchsorted([a, b, c], (np.arange(count) - start) % count, side="right")
                    for shift in range(4):
                        way = turn[(pick + shift) % 4]
                        cost = ((way - shape) ** 2).sum()
                        if best is None or cost < best[0]:
                            best = (cost, way)
    return best[1]


def alpha_of(title):
    return np.asarray(Image.open(HERE / f"textures/leaf_{title}_c.webp").convert("RGBA"))[..., 3].astype(np.float32) / 255


def print_of(title):
    return hashlib.md5((HERE / f"textures/leaf_{title}_c.webp").read_bytes()).hexdigest()


def tiles(mask, cells):
    half = mask.shape[0] // 2
    return [mask[half:, :half], mask[half:, half:]] if cells else [mask]


def write():
    lines = [
        "extends RefCounted",
        "## Written by tools/leaf_outlines.py, never by hand: run it again when a leaf texture changes.",
        "## MADE_FROM: layer of the leaf -> name of its picture, md5 of the file, strongest `mip_gain` (checked by `Shades.check`).",
        "## FORMS: layer of the leaf -> one outline per bough of the simple mesh. Four numbers per corner: where it is in the",
        "## card (x, y down, as in the texture), then the corner of the card it goes to beyond mip level LAST.",
        "",
        f"const LAST := {LAST}",
        "const MADE_FROM := {",
        *(f'\t{layer}: ["{title}", "{print_of(title)}", {gain}],' for layer, title, gain, _ in LEAVES),
        "}",
        "const FORMS := {",
    ]
    for layer, title, gain, cells in LEAVES:
        lines.append(f"\t{layer}: [ # {title}")
        for part in tiles(kept(alpha_of(title), gain), cells):
            shape = outline(part)
            data = np.c_[shape, corners(shape)]
            lines.append("\t\t[" + ", ".join(f"{v:.4f}" if k % 4 < 2 else f"{v:.0f}.0" for k, v in enumerate(data.ravel())) + "],")
            print(f"{title:8} {area(shape):.2f} of the card kept, {len(shape)} corners, leaf {part.mean():.2f}")
        lines.append("\t],")
    lines.append("}")
    (HERE / "leaf_outlines.gd").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def check():
    text = (HERE / "leaf_outlines.gd").read_text(encoding="utf-8")
    forms = eval(text[text.index("const FORMS := ") + 15 :].replace("# ", "#"), {})  # noqa: S307 (our own file)
    bad = 0
    for _, title, gain, _ in LEAVES:
        if f'"{title}", "{print_of(title)}", {gain}]' not in text:
            print(f"OUTLINES: FAIL, {title} has changed since the outlines were made")
            return 1
    for layer, title, gain, cells in LEAVES:
        for n, part in enumerate(tiles(kept(alpha_of(title), gain), cells)):
            shape = np.array(forms[layer][n]).reshape(-1, 4)[:, :2]
            size = part.shape[0]
            ys, xs = np.nonzero(part)
            spots = (np.c_[xs, ys] + 0.5) / size
            sign = 1 if ConvexHull(shape).volume and np.cross(np.r_[shape[1] - shape[0], 0], np.r_[shape[2] - shape[1], 0])[2] > 0 else -1
            out = np.zeros(len(spots), bool)
            for i in range(len(shape)):
                a, b = shape[i], shape[(i + 1) % len(shape)]
                out |= sign * ((b - a)[0] * (spots - a)[:, 1] - (b - a)[1] * (spots - a)[:, 0]) < 0
            bad += int(out.sum())
    print("OUTLINES:", "PASS" if bad == 0 else f"FAIL, {bad} points outside")
    return bad


if __name__ == "__main__":
    if "--check" not in sys.argv:
        write()
    sys.exit(1 if check() else 0)
