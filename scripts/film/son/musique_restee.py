"""La musique du jeu est-elle restée dans un plan ? Rend un soupçon et ses raisons, jamais une certitude.

La musique du jeu est accordée (la = 440) et tourne autour de ré mi la si, à 72 à la noire. Une bête,
le vent ou l'eau n'ont aucune raison de tomber juste. On cherche les sons tenus, on compte combien de
hauteurs différentes tombent sur la gamme, et on compare au hasard.
"""
import math

import numpy as np
from scipy import signal
from scipy.ndimage import median_filter

TEMPS = 60 / 72  # une noire, dans la musique du jeu
SR = 16000
N, PAS = 4096, 640
MOTIF = (2, 4, 9, 11)


def _tenues(x):
    """Hauteurs tenues au moins 0,28 s : liste de (midi, niveau, pas de temps)."""
    f, _, z = signal.stft(x, SR, "hann", N, N - PAS, boundary=None, padded=False)
    s = 20 * np.log10(np.abs(z) + 1e-9)
    bas, haut = int(130 / (SR / N)), int(2200 / (SR / N))
    fond = median_filter(s, size=(41, 1))
    pistes, finies = [], []
    for t in range(s.shape[1]):
        c, m = s[:, t], s[:, t].max()
        i = np.arange(bas, haut)
        i = i[(c[i] > c[i - 1]) & (c[i] >= c[i + 1]) & (c[i] - fond[i, t] > 14) & (c[i] > max(m - 45, -85))]
        a, b, g = c[i - 1], c[i], c[i + 1]
        hz = (i + 0.5 * (a - g) / (a - 2 * b + g)) * SR / N
        notes = 69 + 12 * np.log2(hz / 440)
        libres = set(range(len(notes)))
        suite = []
        for p in pistes:
            proche = min(libres, key=lambda j: abs(notes[j] - p[-1][0]), default=None)
            if proche is not None and abs(notes[proche] - p[-1][0]) < 0.12:
                libres.discard(proche)
                p.append((notes[proche], b[proche], t))
                suite.append(p)
            else:
                finies.append(p)
        pistes = suite + [[(notes[j], b[j], t)] for j in libres]
    return [(float(np.median([q[0] for q in p])), max(q[1] for q in p), len(p)) for p in finies + pistes
            if len(p) >= 7 and np.ptp([q[0] for q in p]) < 0.35]


def _hasard(n, k, p):
    """-log10 de la chance d'en avoir au moins k sur n par hasard."""
    if n == 0:
        return 0.0
    q = sum(math.comb(n, i) * p ** i * (1 - p) ** (n - i) for i in range(k, n + 1))
    return -math.log10(max(q, 1e-30))


def _pouls(x):
    """Force de la répétition à 72 à la noire, contre les tempos voisins."""
    f, _, z = signal.stft(x, SR, "hann", 512, 512 - 160, boundary=None, padded=False)
    flux = np.maximum(0, np.diff(np.log(np.abs(z) + 1e-4), axis=1)).mean(axis=0)
    flux = flux - flux.mean()
    if len(flux) < 3.2 * TEMPS * 100 or not flux.any():
        return 0.0
    r = signal.correlate(flux, flux, "full", "fft")[len(flux) - 1:]
    r = r / r[0] * len(flux) / np.arange(len(flux), 0, -1)
    def a(s):
        i = round(s * 100)
        return r[i - 2:i + 3].max()
    vrai = min(a(TEMPS), a(2 * TEMPS))
    faux = [min(a(TEMPS * k), a(2 * TEMPS * k)) for k in (0.72, 0.8, 0.87, 1.13, 1.2, 1.28)]
    return float(vrai - max(faux))


def soupcon(x, sr):
    """(note, raisons). x : (n, 2). Le plan est suspect à partir de SEUIL."""
    mono = signal.resample_poly(x.mean(axis=1).astype(np.float64), SR, sr)
    if len(mono) < SR or np.abs(mono).max() < 1e-4:
        return 0.0, "muet ou trop court"
    distinctes = []
    for note, niveau, n in sorted(_tenues(mono), key=lambda p: -p[2]):
        if all(abs(note - d) > 0.25 for d in distinctes):
            distinctes.append(note)
    ecart = [abs(n - round(n)) for n in distinctes]
    juste = sum(e < 0.12 for e in ecart)
    motif = sum(e < 0.15 and round(n) % 12 in MOTIF for n, e in zip(distinctes, ecart))
    a, b, p = _hasard(len(distinctes), juste, 0.24), _hasard(len(distinctes), motif, 0.10), _pouls(mono)
    total = max(a, b) + 0.5 * min(a, b) + (5 * p if p > 0.08 else 0)
    return total, f"{len(distinctes)} hauteurs tenues, {juste} justes, {motif} sur ré mi la si, pouls {p:+.2f}"


# Étalonné sur les extraits de out/studio/son : ambiances, bêtes, pas 0 à 1,6 ; musique du jeu 3 à 15.
SEUIL = 3.0
