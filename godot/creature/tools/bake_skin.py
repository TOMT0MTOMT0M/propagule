"""Cuisson des attributs de peau d'une créature générée (preuve de rendu).

    python godot/creature/tools/bake_skin.py [amphibian hide scaled]

Lit `meshes/*.obj` (export de `creature_mesh`), écrit `meshes/*.skin` :
- un vrai motif de réaction-diffusion (Gray-Scott) calculé SUR la surface, donc sans UV ni couture ;
- dos-ventre lissé, finesse des tissus (sphère inscrite), courbure ;
- paupières, et une pose simple. La position de repos reste dans CUSTOM0 : la matière s'y accroche.

Format : 4 octets de longueur, en-tête JSON, puis le corps compressé en zlib.
"""

import json
import struct
import sys
import zlib
from pathlib import Path

import numpy as np
from scipy import sparse
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent.parent / "meshes"

# `axis` > 1 allonge le motif en travers du corps (rayures), 1 = isotrope (taches, labyrinthe).
CREATURES = {
    "amphibian": dict(obj="amphibian_16.obj", head=(0, 0.118, 0.695), eye_dir=(1, 0.62, 0.55),
                      eye_r=0.0125, feed=0.037, kill=0.0605, diff=1.0, axis=1.0, steps=7000, seed=3,
                      opening=0.62),
    "hide": dict(obj="hide_24.obj", head=(0, 0.50, 3.05), eye_dir=(1, 0.30, 0.42),
                 eye_r=0.042, feed=0.030, kill=0.0620, diff=1.25, axis=1.0, steps=6000, seed=5,
                 opening=0.50),
    "scaled": dict(obj="scaled_10.obj", head=(0, 0.152, 0.497), eye_dir=(1, 0.36, 0.30),
                   eye_r=0.0078, feed=0.039, kill=0.0600, diff=1.0, axis=2.4, steps=7000, seed=8,
                   opening=0.60),
}


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def load(path):
    v, n, f = [], [], []
    for line in open(path):
        part = line.split()
        if line.startswith("v "):
            v.append([float(x) for x in part[1:4]])
        elif line.startswith("vn"):
            n.append([float(x) for x in part[1:4]])
        elif line.startswith("f "):
            f.append([int(x.split("/")[0]) - 1 for x in part[1:4]])
    return np.array(v), unit(np.array(n)), np.array(f)


def subdivide(v, n, f):
    """Milieu des arêtes, ramené sur la surface courbe (tessellation de Phong)."""
    e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
    uniq, inv = np.unique(e, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    a, b = uniq.T
    mid = (v[a] + v[b]) / 2
    pa = mid - np.sum((mid - v[a]) * n[a], 1, keepdims=True) * n[a]
    pb = mid - np.sum((mid - v[b]) * n[b], 1, keepdims=True) * n[b]
    k, c = len(f), len(v)
    m0, m1, m2 = c + inv[:k], c + inv[k:2 * k], c + inv[2 * k:]
    faces = np.concatenate([np.stack(t, 1) for t in (
        (f[:, 0], m0, m2), (m0, f[:, 1], m1), (m2, m1, f[:, 2]), (m0, m1, m2))])
    return np.vstack([v, 0.4 * mid + 0.3 * (pa + pb)]), np.vstack([n, unit(n[a] + n[b])]), faces


def neighbours(v, f, axis):
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    e = np.unique(np.sort(e, axis=1), axis=0)
    d = v[e[:, 1]] - v[e[:, 0]]
    length = np.linalg.norm(d, axis=1)
    along = np.abs(d[:, 2]) / np.maximum(length, 1e-9)
    w = 1.0 / np.maximum(length, 0.35 * np.median(length))
    w = w * (1.0 - along**2 * (1.0 - 1.0 / axis))
    i, j = e.T
    m = sparse.csr_matrix((np.r_[w, w], (np.r_[i, j], np.r_[j, i])), shape=(len(v),) * 2)
    return sparse.diags(1.0 / np.asarray(m.sum(1)).ravel()) @ m


def smooth(m, x, times):
    for _ in range(times):
        x = 0.5 * x + 0.5 * (m @ x)
    return x


def gray_scott(m, cfg, dorsal):
    rng = np.random.default_rng(cfg["seed"])
    count = m.shape[0]
    noise = smooth(m, rng.random(count), 6)
    u, w = np.ones(count), np.zeros(count)
    seeds = noise > np.quantile(noise, 0.88)
    u[seeds], w[seeds] = 0.5, 0.3
    kill = cfg["kill"] + 0.0016 * (0.5 - dorsal)
    m32 = m.astype(np.float32)
    u, w = u.astype(np.float32), w.astype(np.float32)
    du, dw = 0.62 * cfg["diff"], 0.31 * cfg["diff"]
    for _ in range(cfg["steps"]):
        r = u * w * w
        u, w = (u + du * (m32 @ u - u) - r + cfg["feed"] * (1 - u),
                w + dw * (m32 @ w - w) + r - (cfg["feed"] + kill) * w)
    lo, hi = np.quantile(w, [0.03, 0.97])
    print(f"  gray-scott: v {w.min():.3f}..{w.max():.3f}")
    return np.clip((w - lo) / max(hi - lo, 1e-6), 0, 1)


def inscribed_radius(v, n, size):
    """Rayon de la plus grande sphère intérieure tangente : petit = tissu fin."""
    tree = cKDTree(v)
    r = np.full(len(v), size * 0.12)
    for _ in range(14):
        c = v - n * r[:, None]
        d, q = tree.query(c)
        diff = v - v[q]
        denom = 2 * np.sum(n * diff, 1)
        better = (d < r * 0.985) & (denom > 1e-9)
        r = np.where(better, np.maximum(np.sum(diff**2, 1) / np.maximum(denom, 1e-9), size * 0.002), r)
    return r


def eyelid(center, frame, r, opening, thick=1.17):
    """Capuchon ouvert en amande, en coordonnées de repos."""
    out, up, fwd = frame
    segs, rings = 72, 18
    v, n, f = [], [], []
    phi = np.arange(segs) / segs * 2 * np.pi
    # Demi-ouverture angulaire : large vers l'avant et l'arrière, étroite en haut (paupière lourde).
    half_v = np.where(np.sin(phi) > 0, 0.80, 1.0) * opening
    lid = 1 / np.sqrt((np.cos(phi) / 0.98) ** 2 + (np.sin(phi) / half_v) ** 2)
    for i in range(rings):
        t = i / (rings - 1)
        theta = lid + (1.75 - lid) * np.clip((i - 4) / (rings - 5), 0, 1) ** 1.2
        lip = np.clip(i / 4, 0, 1)
        radius = r * (0.97 + (thick - 0.97) * np.sin(lip * np.pi / 2))
        theta = theta + 0.10 * (1 - np.cos(lip * np.pi / 2)) - 0.03
        d = (np.cos(theta)[:, None] * out + (np.sin(theta) * np.sin(phi))[:, None] * up
             + (np.sin(theta) * np.cos(phi))[:, None] * fwd)
        v.append(center + d * radius)
        tilt = (1 - lip) * 0.9
        n.append(unit(d * (1 - tilt) - tilt * ((np.sin(phi))[:, None] * up + np.cos(phi)[:, None] * fwd)))
    for i in range(rings - 1):
        for j in range(segs):
            a, b = i * segs + j, i * segs + (j + 1) % segs
            f += [[a, b, a + segs], [b, b + segs, a + segs]]
    v, n, f = np.vstack(v), np.vstack(n), np.array(f)
    face = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    # Même convention que l'OBJ d'entrée : normale géométrique vers l'extérieur.
    if np.mean(np.sum(face * n[f[:, 0]], 1)) < 0:
        f = f[:, ::-1]
    return v, n, f


# --- Pose : (positions de repos) -> (positions posées), puis rotation par différences finies. ---

def bend(p, angle_of_z, z0, z1):
    """Courbe la ligne médiane dans le plan horizontal, sans l'étirer."""
    z = np.linspace(z0 - 0.2 * (z1 - z0), z1 + 0.2 * (z1 - z0), 2000)
    a = angle_of_z((z - z0) / (z1 - z0))
    step = z[1] - z[0]
    cx, cz = np.cumsum(np.sin(a)) * step, z[0] + np.cumsum(np.cos(a)) * step
    ang = np.interp(p[:, 2], z, a)
    return np.stack([np.interp(p[:, 2], z, cx) + p[:, 0] * np.cos(ang), p[:, 1],
                     np.interp(p[:, 2], z, cz) - p[:, 0] * np.sin(ang)], 1)


def make_pose(name, rest):
    z0, z1 = rest[:, 2].min(), rest[:, 2].max()
    curves = {
        "amphibian": lambda t: 0.75 * np.sin(t * 5.6 + 0.3) * (1 - 0.35 * t) + 0.45 * np.clip((t - 0.72) / 0.28, 0, 1.3),
        "hide": lambda t: 0.30 * np.clip((t - 0.62) / 0.38, 0, 1.2) ** 1.3 - 0.45 * np.clip((0.2 - t) / 0.2, 0, 1.5),
        "scaled": lambda t: 0.42 * np.clip((t - 0.70) / 0.30, 0, 1.2) - 0.9 * np.clip((0.24 - t) / 0.24, 0, 1.5) + 0.10 * np.sin(t * 7),
    }
    span = z1 - z0
    bins = np.linspace(z0, z1, 60)
    low = np.array([rest[np.abs(rest[:, 2] - b) < span / 40, 1].min() for b in bins])
    if name == "amphibian":
        # Corps sans pattes : le ventre et la queue épousent le sol.
        low[bins > 0.56] = np.interp(0.56, bins, low)
        low = np.convolve(np.pad(low, 4, mode="edge"), np.ones(9) / 9, "valid")
        drop, tilt = low - low.min(), 0.0
    else:
        feet = [(b, y) for b, y in zip(bins, low) if y < np.median(rest[:, 1]) - 0.10 * np.ptp(rest[:, 1])]
        z, y = np.array(feet).T
        front, back = z > z.mean(), z <= z.mean()
        zf, zb = z[front][np.argmin(y[front])], z[back][np.argmin(y[back])]
        tilt = np.arctan2(y[front].min() - y[back].min(), zf - zb)
        drop = 0.10 * span * np.clip((0.17 - (bins - z0) / span) / 0.17, 0, 1) ** 1.6

    def pose(p):
        q = p.copy()
        q[:, 1] -= np.interp(p[:, 2], bins, drop)
        q = bend(q, curves[name], z0, z1)
        c, s = np.cos(tilt), np.sin(tilt)
        return np.stack([q[:, 0], c * q[:, 1] - s * q[:, 2], s * q[:, 1] + c * q[:, 2]], 1)

    return pose


def rotate(pose, p, d, eps):
    return unit(pose(p + d * eps) - pose(p - d * eps))


def bake(name):
    cfg = CREATURES[name]
    print(name)
    v, n, f = load(HERE / cfg["obj"])
    size = np.ptp(v[:, 2])
    v, n, f = subdivide(v, n, f)
    iso = neighbours(v, f, 1.0)
    dorsal = np.clip(smooth(iso, n[:, 1], 60) * 0.62 + 0.5, 0, 1)
    pattern = gray_scott(neighbours(v, f, cfg["axis"]), cfg, dorsal)
    inner = inscribed_radius(v, n, size)
    thin = np.clip(1 - smooth(iso, inner, 12) / (size * 0.075), 0, 1)
    edge = np.median(np.linalg.norm(v[f[:, 0]] - v[f[:, 1]], axis=1))
    curve = np.sum((v - smooth(iso, v, 40)) * n, 1) / edge
    curve = np.clip(0.5 + 0.30 * smooth(iso, curve, 4), 0, 1)

    # Yeux : le point de la tête le plus proche d'un rayon parti du centre de la tête.
    head, direction = np.array(cfg["head"], float), unit(np.array(cfg["eye_dir"], float))
    rel = v - head
    along = rel @ direction
    off = np.linalg.norm(rel - along[:, None] * direction, axis=1)
    near = (along > 0) & (off < 0.02 * size) & (n @ direction > 0.2)
    hit = head + direction * np.median(along[near])
    normal = unit(np.mean(n[near], axis=0))
    r = cfg["eye_r"]
    tree_source = v.copy()
    attrs = np.stack([pattern, dorsal, thin, curve], 1)
    eyes, extra = [], []
    for side in (1, -1):
        mirror = np.array([side, 1, 1])
        out = unit(normal * mirror)
        center = hit * mirror - out * r * 0.35
        fwd = unit(np.array([0, -0.12, 1.0]) - out * out @ np.array([0, -0.12, 1.0]))
        up = unit(np.cross(fwd, out))
        up = up * np.sign(up[1])
        # Raccord doux entre l'orbite et le crâne (union lissée).
        k = r * 1.5
        gap = np.linalg.norm(v - center, axis=1) - r * 1.17
        push = np.maximum(k - np.abs(gap), 0) ** 2 / (4 * k)
        v = v + n * push[:, None]
        extra.append(eyelid(center, (out, up, fwd), r, cfg["opening"]))
        eyes.append((center, out, up, fwd))
    face = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    if np.mean(np.sum(face * n[f[:, 0]], 1)) < 0:
        face = -face
    geo = np.stack([np.bincount(f.ravel(), np.repeat(face[:, a], 3), len(v)) for a in range(3)], 1)
    geo = unit(smooth(iso, unit(geo), 2))
    close = np.zeros(len(v))
    for center, *_ in eyes:
        close = np.maximum(close, np.clip(2.2 - 0.6 * np.linalg.norm(v - center, axis=1) / r, 0, 1))
    n = unit(n * (1 - close[:, None]) + geo * close[:, None])
    tree = cKDTree(tree_source)
    for lv, ln, lf in extra:
        _, idx = tree.query(lv, k=6)
        f = np.vstack([f, lf + len(v)])
        v, n = np.vstack([v, lv]), np.vstack([n, ln])
        attrs = np.vstack([attrs, attrs[idx].mean(1)])

    pose = make_pose(name, tree_source)
    posed = pose(v)
    eps = size * 1e-4
    # Normales : on transporte deux tangentes, puis produit vectoriel.
    ref = np.where(np.abs(n[:, :1]) < 0.7, [[1.0, 0, 0]], [[0, 0, 1.0]])
    t1 = unit(np.cross(n, ref))
    t2 = np.cross(n, t1)
    pn = unit(np.cross(rotate(pose, v, t1, eps), rotate(pose, v, t2, eps)))
    pn *= np.sign(np.sum(pn * n, 1, keepdims=True) + 1e-9)
    floor = np.quantile(posed[:, 1], 0.0005)
    posed[:, 1] -= floor
    meta = {"name": name, "size": size, "vertices": len(v), "indices": f.size, "eye_radius": r, "eyes": []}
    for center, out, up, fwd in eyes:
        c = pose(center[None])[0]
        c[1] -= floor
        axes = [rotate(pose, center[None], a[None], eps)[0].tolist() for a in (fwd, up, out)]
        meta["eyes"].append({"center": c.tolist(), "forward": axes[0], "up": axes[1], "out": axes[2],
                             "rest": center.tolist()})
    # Godot attend les faces dans le sens horaire vu de l'extérieur.
    face = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    if np.mean(np.sum(face * n[f[:, 0]], 1)) > 0:
        f = f[:, ::-1]
    body = b"".join([posed.astype("<f4").tobytes(), pn.astype("<f4").tobytes(), v.astype("<f4").tobytes(),
                     attrs.astype("<f4").tobytes(), f.astype("<i4").tobytes()])
    meta["raw"] = len(body)
    head_json = json.dumps(meta).encode()
    path = HERE / f"{name}.skin"
    path.write_bytes(struct.pack("<I", len(head_json)) + head_json + zlib.compress(body, 6))
    print(f"  {len(v)} sommets, {f.size // 3} triangles, {path.stat().st_size / 1e6:.1f} Mo, "
          f"yeux {[np.round(e[0], 3).tolist() for e in eyes]}, posé {posed.min(0).round(2)} {posed.max(0).round(2)}")


for wanted in sys.argv[1:] or CREATURES:
    bake(wanted)
