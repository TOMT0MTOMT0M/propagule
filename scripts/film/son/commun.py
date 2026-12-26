"""Outils du contrôle du son : ffmpeg, la lecture, la sonie."""
import ctypes
import json
import os
import subprocess
import sys
from pathlib import Path

for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ.setdefault(_v, "1")
import numpy as np  # noqa: E402
from scipy import signal

sys.path.insert(0, str(Path(__file__).absolute().parents[1]))
from projet import RACINE  # noqa: E402

SR = 48000


def sobre():
    """Priorité la plus basse, héritée par les ffmpeg : le jeu et le tournage passent avant."""
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if (RACINE / "out/studio/TOM-JOUE").exists():
        sys.exit("SON: FAIL Tom joue, rien ne tourne")
    if os.name == "nt":
        k = ctypes.windll.kernel32
        k.GetCurrentProcess.restype = ctypes.c_void_p
        k.SetPriorityClass(ctypes.c_void_p(k.GetCurrentProcess()), 0x40)


def ffmpeg(*args):
    fait = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-v", "error", *map(str, args)], stdin=subprocess.DEVNULL, capture_output=True)
    if fait.returncode:
        raise RuntimeError(fait.stderr.decode("utf-8", "replace").strip()[-600:])
    return fait.stdout


def sonde(chemin, *args):
    fait = subprocess.run(["ffprobe", "-v", "error", "-of", "json", *args, str(chemin)], capture_output=True)
    if fait.returncode:
        raise RuntimeError(fait.stderr.decode("utf-8", "replace").strip()[-300:])
    return json.loads(fait.stdout)


def lire(chemin):
    """Le son en flottants (n, 2), sans écrêtage, à 48 kHz."""
    brut = ffmpeg("-threads", 1, "-i", chemin, "-map", "0:a:0", "-f", "f32le", "-ac", 2, "-ar", SR, "-")
    return np.frombuffer(brut, np.float32).reshape(-1, 2)


def db(v):
    return 20 * np.log10(np.maximum(v, 1e-9))


# --- Sonie, ITU-R BS.1770-4 à 48 kHz ---
_A = ([1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585])
_B = ([1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621])


def ponderer(x):
    return signal.lfilter(*_B, signal.lfilter(*_A, x.astype(np.float64), axis=0), axis=0)


def _blocs(k, secondes, pas):
    cumul = np.concatenate([[0.0], np.cumsum((k ** 2).sum(axis=1))])
    n, p = round(secondes * SR), round(pas * SR)
    debuts = np.arange(0, max(1, len(k) - n + 1), p)
    fins = np.minimum(debuts + n, len(k))
    return (cumul[fins] - cumul[debuts]) / np.maximum(1, fins - debuts)


def _sonie(p):
    return -0.691 + 10 * np.log10(np.maximum(p, 1e-12))


def lufs(k):
    p = _blocs(k, 0.4, 0.1)
    p = p[_sonie(p) > -70]
    if not len(p):
        return -99.0
    p = p[_sonie(p) > _sonie(p.mean()) - 10]
    return float(_sonie(p.mean()))


def plage(k):
    """LRA, EBU Tech 3342."""
    p = _blocs(k, 3.0, 0.1)
    p = p[_sonie(p) > -70]
    if len(p) < 2:
        return 0.0
    n = _sonie(p[_sonie(p) > _sonie(p.mean()) - 20])
    return float(np.percentile(n, 95) - np.percentile(n, 10))


def crete_vraie(x):
    """dBTP, suréchantillonné quatre fois, et l'instant de la crête."""
    haut, ou, bloc = 0.0, 0.0, 10 * SR
    for d in range(0, len(x), bloc):
        a = max(0, d - 200)
        y = np.abs(signal.resample_poly(x[a:d + bloc + 200].astype(np.float64), 4, 1, axis=0)).max(axis=1)
        i = int(y.argmax())
        if y[i] > haut:
            haut, ou = float(y[i]), (a + i / 4) / SR
    return float(db(haut)), ou
