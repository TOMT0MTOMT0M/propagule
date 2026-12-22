"""Prépare les cartes du globe à partir des données publiques (voir THIRD_PARTY.md).

Usage : python -P bake_globe.py <etopo1.nc> <blue_marble_topo.jpg> <dossier de travail>
Écrit des images brutes que `pack_globe.gd` range ensuite dans `godot/globe/data/`.
Le trait de côte n'est PAS décidé ici : le shader le calcule à partir de l'altitude.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.io import netcdf_file

WIDE, TALL = 5400, 2700
MASK_WIDE, MASK_TALL = 2048, 1024
SEA = 9.0  # montée de la mer, en mètres (docs/propositions/monde.md)

# Deltas effondrés : longitude, latitude, rayon en degrés, enfoncement en mètres.
DELTAS = [
    (-90.5, 29.8, 2.5, 10), (89.5, 23.0, 2.5, 10), (105.8, 10.0, 1.6, 8), (100.5, 14.0, 1.2, 8),
    (106.3, 20.5, 1.0, 7), (113.4, 22.8, 0.8, 7), (120.3, 32.3, 3.0, 10), (118.0, 37.8, 2.2, 9),
    (31.0, 31.0, 1.5, 9), (12.3, 45.2, 1.2, 8), (5.0, 52.3, 2.0, 8), (9.0, 53.7, 1.5, 6),
    (68.0, 24.3, 1.5, 8), (6.0, 5.0, 1.5, 8), (95.3, 16.3, 1.5, 8), (-50.5, -0.5, 2.5, 8),
    (-61.0, 9.0, 1.5, 7), (48.3, 30.6, 2.0, 9), (29.3, 45.1, 1.0, 6),
]
# Terres qui se soulèvent : golfe de Botnie, baie d'Hudson.
REBOUNDS = [(20.5, 63.5, 3.5, 25), (-82.0, 58.5, 7.0, 28)]
# Glace revenue, seulement autour de l'Atlantique nord : longitude, latitude, rayon, force.
ICE = [
    (8.0, 61.3, 3.0, 1.0), (13.5, 65.0, 2.6, 0.95), (18.5, 68.0, 2.8, 1.0),
    (-4.8, 57.2, 1.5, 0.95), (-18.5, 64.6, 2.2, 0.9),
]


def grid(wide, tall):
    lon = (np.arange(wide) + 0.5) / wide * 360.0 - 180.0
    lat = 90.0 - (np.arange(tall) + 0.5) / tall * 180.0
    return np.meshgrid(lon.astype(np.float32), lat.astype(np.float32))


def sphere(lon, lat):
    a, b = np.radians(lon), np.radians(lat)
    return np.stack([np.cos(b) * np.cos(a), np.sin(b), np.cos(b) * np.sin(a)])


def blob(lon, lat, spot):
    here = sphere(np.array(spot[0]), np.array(spot[1]))
    near = np.clip(np.tensordot(here, sphere(lon, lat), 1), -1, 1)
    return spot[3] * np.exp(-((np.degrees(np.arccos(near)) / spot[2]) ** 2))


def save_u8(path, data):
    np.clip(data * 255.0 + 0.5, 0, 255).astype(np.uint8).tofile(path)


def bake_height(source, out):
    raw = netcdf_file(source, mmap=False).variables["altitude"][:].astype(np.float32)[::-1]
    raw = nd.gaussian_filter(raw, 0.55, mode="nearest")
    rows = (np.arange(TALL) + 0.5) / TALL * (raw.shape[0] - 1)
    cols = (np.arange(WIDE) + 0.5) / WIDE * (raw.shape[1] - 1)
    height = nd.map_coordinates(raw, np.meshgrid(rows, cols, indexing="ij"), order=1)
    # Pas plus fin près de la côte, plus grossier au large et en altitude : le fichier maigrit.
    far = np.abs(height)
    step = np.select([far < 60, far < 600, height > 0], [1.0, 8.0, 20.0], 64.0)
    (np.round(height / step) * step).astype(np.float16).tofile(out / "height.rh")
    return height


def bake_masks(height, out):
    lon, lat = grid(MASK_WIDE, MASK_TALL)
    shift = -np.max([blob(lon, lat, d) for d in DELTAS], axis=0)
    shift += np.sum([blob(lon, lat, r) for r in REBOUNDS], axis=0)
    ice = np.max([blob(lon, lat, i) for i in ICE], axis=0)
    west = np.clip((lat + 90) / 4, 0, 1) * np.clip((-lat - 65) / 4, 0, 1)
    west *= np.clip((lon + 172) / 14, 0, 1) * np.clip((-58 - lon) / 12, 0, 1)
    # Cuvettes sous le niveau de la mer mais sans passage vers elle : elles restent à sec.
    big = nd.zoom(shift, (TALL / MASK_TALL, WIDE / MASK_WIDE), order=1)
    low = height + big < SEA
    names, _ = nd.label(np.concatenate([low, low], axis=1))
    half = names[:, WIDE:]
    ocean = np.isin(half, np.unique(names[TALL // 2, [WIDE // 2, WIDE + WIDE // 2, WIDE + 5]]))
    ocean &= low
    where = nd.distance_transform_edt(~low, return_distances=False, return_indices=True)
    dry = (~ocean)[tuple(where)].astype(np.float32)
    dry = np.asarray(Image.fromarray(dry).resize((MASK_WIDE, MASK_TALL), Image.BOX))
    save_u8(out / "masks.rgba", np.stack([shift / 64 + 0.5, ice, west, dry], axis=-1))
    print("ocean share", ocean.mean(), "dry share", (low & ~ocean).mean())


def bake_color(source, height, out):
    Image.MAX_IMAGE_PIXELS = None
    rgb = np.asarray(Image.open(source).convert("RGB").resize((WIDE, TALL)), np.float32) / 255
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    water = (b > r * 1.25 + 0.008) & (b > g * 1.02) & (r < 0.25)
    sea = water | (height < -2)
    solid = ~nd.binary_dilation(sea, iterations=2)
    # Couleur de terre prolongée sous l'eau : le shader déplace la côte sans trou.
    where = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    filled = rgb[tuple(where)]
    soft = np.stack([nd.gaussian_filter(filled[..., i], 5) for i in range(3)], axis=-1)
    filled = np.where(solid[..., None], filled, soft)
    # Lacs intérieurs seulement : ni l'ancienne mer, ni la Caspienne, gérées par l'altitude.
    names, _ = nd.label(np.concatenate([sea, sea], axis=1))
    old_sea = names[:, WIDE:] == names[TALL // 2, WIDE + 5]
    lon, lat = grid(WIDE, TALL)
    old_sea |= (lon > 46) & (lon < 55.5) & (lat > 36) & (lat < 48)
    lake = water & (height > -400) & ~nd.binary_dilation(old_sea, iterations=4)
    lake = nd.gaussian_filter(lake.astype(np.float32), 0.6)
    # Alpha entre 0,5 et 1 : à zéro, WebP efface la couleur.
    save_u8(out / "color.rgba", np.concatenate([filled, 1 - lake[..., None] * 0.5], axis=-1))


class Noise:
    def __init__(self, seed):
        cube = np.random.default_rng(seed).normal(size=(96, 96, 96)).astype(np.float32)
        cube = nd.gaussian_filter(cube, 0.8, mode="wrap")
        self.cube = cube / cube.std()

    def at(self, p, scale, shift=0.0):
        return nd.map_coordinates(self.cube, p * scale + 48 + shift, order=1, mode="grid-wrap")

    def fbm(self, p, scale, octaves, gain=0.55):
        total, amp, norm = 0.0, 1.0, 0.0
        for i in range(octaves):
            total = total + amp * self.at(p, scale * 2.03**i, 17.3 * i)
            norm += amp * amp
            amp *= gain
        return total / np.sqrt(norm)


def bake_clouds(out, seed=2200):
    """Nuages : un bruit transporté par des vents, des dépressions et quelques cyclones."""
    rng = np.random.default_rng(seed)
    noise = Noise(seed)
    # Vent sur une grille grossière.
    lon, lat = grid(1024, 512)
    p = sphere(lon, lat).astype(np.float32)
    psi = 0.030 * noise.fbm(p, 3.2, 3, 0.5)
    for _ in range(26):
        south = rng.random() < 0.5
        at = (rng.uniform(-180, 180), rng.uniform(38, 63) * (-1 if south else 1))
        turn = 0.075 if south else -0.075
        psi += blob(lon, lat, (*at, rng.uniform(5, 10), turn * rng.uniform(0.6, 1.2)))
    storms = [(-58, 21), (133, 19), (72, -17), (-112, 16)]
    for at in storms:
        psi += blob(lon, lat, (*at, 2.6, -0.034 if at[1] > 0 else 0.034))
    dlat, dlon = np.radians(180 / 512), np.radians(360 / 1024)
    cosine = np.maximum(np.cos(np.radians(lat)), 0.08)
    east = np.gradient(psi, axis=0) / dlat
    north = (np.roll(psi, -1, 1) - np.roll(psi, 1, 1)) / (2 * dlon) / cosine
    east = east + 0.16 * np.sin(np.radians(lat) * 3.0) ** 2 - 0.05
    a, b = np.radians(lon), np.radians(lat)
    to_east = np.stack([-np.sin(a), 0 * a, np.cos(a)])
    to_north = np.stack([-np.sin(b) * np.cos(a), np.cos(b), -np.sin(b) * np.sin(a)])
    wind = (to_east * east + to_north * north).astype(np.float32)
    wind = np.stack([nd.gaussian_filter(w, 2.5, mode=("nearest", "wrap")) for w in wind])
    # Remontée du temps : d'où vient l'air de chaque pixel.
    lon, lat = grid(4096, 2048)
    start = sphere(lon, lat).astype(np.float32)
    p = start.copy()
    steps = 26
    for _ in range(steps):
        row = (0.5 - np.arcsin(np.clip(p[1], -1, 1)) / np.pi) * 512 - 0.5
        col = (np.arctan2(p[2], p[0]) / (2 * np.pi) + 0.5) * 1024 - 0.5
        at = np.stack([np.clip(row, 0, 511), col])
        move = np.stack([nd.map_coordinates(w, at, order=1, mode="grid-wrap") for w in wind])
        p = p - move * (1.05 / steps)
        p /= np.linalg.norm(p, axis=0)
    # L'air trop étiré donne de longs traits droits et crantés : on les efface.
    pull = np.linalg.norm(np.roll(p, -1, 2) - np.roll(p, 1, 2), axis=0)
    pull /= 2 * np.radians(360 / 4096) * np.maximum(np.cos(np.radians(lat)), 0.05)
    pull = np.maximum(pull, np.linalg.norm(np.gradient(p, axis=1), axis=0) / np.radians(180 / 2048))
    calm = nd.gaussian_filter(1.0 - np.clip((pull - 5.0) / 9.0, 0, 1), 3, mode=("nearest", "wrap"))
    # Couverture par latitude : équateur, ceintures sèches, routes des dépressions.
    cover = 0.30 * np.exp(-(((lat - 5) / 8) ** 2)) - 0.42 * np.exp(-(((np.abs(lat) - 23) / 9) ** 2))
    cover += 0.42 * np.exp(-(((np.abs(lat) - 54) / 13) ** 2)) - 0.25 * (np.abs(lat) > 76)
    cover = nd.gaussian_filter(cover, 30, mode="nearest")
    large = noise.fbm(p, 3.0, 3)
    veil = noise.fbm(p, 9.0, 7, 0.62)
    fine = noise.fbm(0.35 * p + 0.65 * start, 60.0, 4, 0.65)
    shape = 0.62 * large + 0.62 * veil + 0.20 * fine + 1.35 * cover - 0.27
    thick = 1.0 - np.exp(-np.maximum(shape, 0) * 1.15)
    # Petits cumulus épars des mers chaudes.
    puffs = np.maximum(noise.fbm(start, 130.0, 3) - 1.0, 0) * 0.35
    puffs *= np.clip(noise.at(start, 7.0, 5.0) * 0.6 + 0.3, 0, 1) * (np.abs(lat) < 45)
    clouds = np.maximum(thick * calm, puffs)
    for at in storms:
        near = blob(lon, lat, (*at, 3.0, 1.0))
        arms = np.clip(0.75 + 0.35 * veil, 0, 1)
        clouds = np.maximum(clouds, near**0.8 * arms)
        clouds *= 1.0 - 0.9 * blob(lon, lat, (*at, 0.32, 1.0))
    save_u8(out / "clouds.r8", nd.gaussian_filter(np.clip(clouds, 0, 1), 0.7))


if __name__ == "__main__":
    work = Path(sys.argv[3])
    work.mkdir(parents=True, exist_ok=True)
    relief = bake_height(sys.argv[1], work)
    bake_masks(relief, work)
    bake_color(sys.argv[2], relief, work)
    bake_clouds(work)
