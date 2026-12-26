"""Contrôle du son d'un enregistrement du jeu (.mp4, .avi, .wav). Ne modifie rien.

    python scripts/film/son/controle.py <prise.mp4> [autre.wav …] [--planche=<image.png>]

Mesure le niveau, la crête, la saturation, les silences, la tenue en mono, l'écart de durée entre image et son, et dit
si la musique du jeu semble être restée (prise tournée sans --no-music). Rend une ligne par fichier :
« SON: PASS … » ou « SON: FAIL <raison> ». Personne n'écoute à la place de Tom : ceci ne juge ni le goût, ni l'équilibre.
--planche : l'onde et le niveau au fil du temps (un seul fichier à la fois).
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

import commun as C
from commun import SR, db, lire, sobre, sonde
from musique_restee import SEUIL, soupcon

PLAFOND = -1.0
SILENCE_DB = -60.0
MUET_DB = -65.0


def silences(x):
    """Plages de plus d'une seconde sous SILENCE_DB."""
    n = SR // 20
    e = db(np.sqrt((x[:len(x) // n * n].reshape(-1, n * 2) ** 2).mean(axis=1))) < SILENCE_DB
    bords = np.flatnonzero(np.diff(np.concatenate([[0], e.astype(int), [0]])))
    return [(a / 20, b / 20) for a, b in zip(bords[::2], bords[1::2]) if (b - a) / 20 > 1.0]


def mono(x):
    """Perte en mono, en dB : 0 pour un son au centre, -3 pour deux voies sans rapport, très bas en opposition."""
    tout = (x.astype(np.float64) ** 2).mean()
    return float(10 * np.log10(((x.astype(np.float64).mean(axis=1) ** 2).mean() + 1e-12) / (tout + 1e-12)))


def musique(x):
    """Le soupçon le plus fort, sur la prise entière et par morceaux de deux mesures."""
    n = round(6.67 * SR)
    return max([soupcon(x, SR)] + [soupcon(x[d:d + n], SR) for d in range(0, len(x) - n // 2, n)])


def controler(film, planche):
    fautes, avis = [], []
    flux = sonde(film, "-show_streams")["streams"]
    v, a = (next((s for s in flux if s["codec_type"] == genre), None) for genre in ("video", "audio"))
    if a is None:
        return ["pas de piste son"], avis
    x = lire(film)
    if not len(x):
        return ["piste son vide"], avis
    long_a = len(x) / SR
    print(f"  fichier   {a['codec_name']} {a['sample_rate']} Hz {a['channels']} voie(s), {long_a:.2f} s")
    if v is not None and "duration" in v and abs(float(v["duration"]) - long_a) > 0.05:
        avis.append(f"image de {float(v['duration']):.2f} s, son de {long_a:.2f} s")
    if db(np.sqrt((x ** 2).mean())) < MUET_DB:
        return [f"presque muet ({db(np.abs(x).max()):.0f} dBFS au plus)"], avis
    k = C.ponderer(x)
    crete, ou = C.crete_vraie(x)
    print(f"  niveau    {C.lufs(k):.1f} LUFS, plage {C.plage(k):.1f} LU, crête vraie {crete:+.2f} dBTP à {ou:.2f} s")
    satures = int((np.abs(x) >= 0.999).sum())
    if satures > 2:
        fautes.append(f"{satures} échantillons saturés")
    elif crete > PLAFOND:
        avis.append(f"crête vraie {crete:+.2f} dBTP à {ou:.2f} s : près de la saturation")
    perte = mono(x)
    if perte < -4:
        (fautes if perte < -6 else avis).append(f"perd {-perte:.1f} dB en mono")
    avis += [f"silence de {d:.2f} à {f:.2f} s" for d, f in silences(x)]
    note, raison = musique(x)
    if note >= SEUIL:
        avis.append(f"la musique du jeu semble être restée (soupçon {note:.1f}, seuil {SEUIL:.0f} ; {raison})")
    if planche:
        dessiner(film, x, k, planche)
    return fautes, avis


def dessiner(film, x, k, planche):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, (onde, niveau) = plt.subplots(2, 1, figsize=(18, 7), sharex=True, layout="constrained")
    n = max(1, len(x) // 6000)
    m = x[:len(x) // n * n].reshape(-1, n, 2)
    t = (np.arange(len(m)) + 0.5) * n / SR
    for voie, teinte, nom in ((0, "#1f6f78", "gauche"), (1, "#7fb8a4", "droite")):
        onde.fill_between(t, m[:, :, voie].min(axis=1), m[:, :, voie].max(axis=1), color=teinte, lw=0, alpha=1 - 0.45 * voie, label=nom)
    onde.set_ylabel("onde")
    onde.legend(loc="lower right", ncols=2, frameon=False)
    p = C._sonie(C._blocs(k, 0.4, 0.1))
    niveau.plot(np.arange(len(p)) * 0.1 + 0.2, np.maximum(p, -70), color="#1f6f78", lw=1.8)
    niveau.set_ylabel("LUFS sur 0,4 s")
    niveau.set_xlabel("secondes")
    fig.suptitle(Path(film).name)
    fig.savefig(planche, dpi=80)
    plt.close(fig)
    print(f"  planche   {planche}")


def main():
    sobre()
    films = [a for a in sys.argv[1:] if not a.startswith("--")]
    options = dict((a[2:].split("=", 1) + [""])[:2] for a in sys.argv[1:] if a.startswith("--"))
    if not films or set(options) - {"planche"} or (options and len(films) > 1):
        sys.exit("SON: FAIL usage : controle.py <prise.mp4> [autre.wav …], ou un seul fichier avec --planche=<image.png>")
    mauvais = False
    for film in films:
        try:
            fautes, avis = controler(film, options.get("planche"))
        except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as e:
            fautes, avis = [f"contrôle interrompu : {str(e).splitlines()[-1] if str(e) else e!r}"], []
        for a in avis:
            print("  avis     ", a)
        print(f"SON: FAIL {Path(film).name} : {' ; '.join(fautes)}" if fautes else f"SON: PASS {Path(film).name}, {len(avis)} avis", flush=True)
        mauvais |= bool(fautes)
    sys.exit(mauvais)


if __name__ == "__main__":
    main()
