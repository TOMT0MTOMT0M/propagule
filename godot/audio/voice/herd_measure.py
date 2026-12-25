"""Mesure des appels des troupeaux (voir `herd_proof.gd` et docs/son/voix-des-troupeaux.md).

    python herd_measure.py <dossier des WAV> [<dossier des MP3 et spectrogrammes>]

numpy, scipy et ffmpeg requis.
"""

import glob
import itertools
import json
import os
import subprocess
import sys
import wave

import numpy as np
from scipy.signal import lfilter, resample_poly

KINDS = ["contact", "alert", "flight", "threat"]
SHOWN = ["petite", "moyenne", "grosse"]
BANDS = [50.0 * 2 ** (i / 3.0) for i in range(20)]


def read(path):
    with wave.open(path) as w:
        data = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
        return data.reshape(-1, w.getnchannels()).mean(1) / 32768.0, w.getframerate()


def db(x):
    return 20 * np.log10(max(x, 1e-9))


def fundamental(x, rate):
    """Médiane des périodes (autocorrélation, 30 à 1 500 Hz) des tranches de 46 ms qui en ont une."""
    size, found = 1470, []
    low, high = rate // 1500, rate // 30
    for start in range(0, len(x) - size, size // 4):
        part = x[start : start + size]
        if np.sqrt((part**2).mean()) < 0.1 * np.sqrt((x**2).mean()):
            continue
        part = part - part.mean()
        spec = np.fft.rfft(part, 4096)
        corr = np.fft.irfft(np.abs(spec) ** 2)[: high + 1]
        corr /= corr[0] + 1e-12
        corr[low:] *= size / (size - np.arange(low, high + 1))
        below = np.flatnonzero(corr < 0.3)
        begin = max(low, below[0] if len(below) else low)
        lag = begin + int(np.argmax(corr[begin:high]))
        top = corr[lag]
        # La plus courte période presque aussi nette : pas d'octave en dessous.
        for i in range(begin + 1, lag):
            if corr[i] > 0.85 * top and corr[i] >= corr[i - 1] and corr[i] >= corr[i + 1]:
                lag = i
                break
        if top > 0.35:
            found.append(rate / lag)
    return float(np.median(found)) if found else 0.0


def lufs(x, rate):
    """Volume BS.1770 sans porte, sur les blocs de 400 ms les plus forts (appels brefs)."""
    y = resample_poly(x, 48000, rate)
    y = lfilter([1.53512485958697, -2.69169618940638, 1.19839281085285], [1, -1.69065929318241, 0.73248077421585], y)
    y = lfilter([1, -2, 1], [1, -1.99004745483398, 0.99007225036621], y)
    y = np.pad(y, (0, max(0, 19200 - len(y))))
    blocks = [(y[i : i + 19200] ** 2).mean() for i in range(0, len(y) - 19199, 4800)]
    return -0.691 + 10 * np.log10(max(blocks) + 1e-12)


def attack_ms(x, rate):
    """Du début (1 % de la crête) à la moitié du sommet d'enveloppe des 150 premières ms."""
    start = int(np.argmax(np.abs(x) > 0.01 * np.abs(x).max()))
    win = rate // 500
    env = np.sqrt(np.convolve(x[start : start + rate * 15 // 100] ** 2, np.ones(win) / win, "same"))
    return 1000.0 * int(np.argmax(env > 0.5 * env.max())) / rate


def spectrum(x, rate):
    size = 4096
    x = np.pad(x, (0, max(0, size - len(x))))
    window = np.hanning(size)
    power = np.zeros(size // 2 + 1)
    for start in range(0, len(x) - size + 1, size // 4):
        power += np.abs(np.fft.rfft(x[start : start + size] * window)) ** 2
    return power, np.fft.rfftfreq(size, 1.0 / rate)


def measure(path):
    x, rate = read(path)
    power, freqs = spectrum(x, rate)
    total = power.sum() + 1e-20
    bands = np.array([power[(freqs >= c / 2 ** (1 / 6)) & (freqs < c * 2 ** (1 / 6))].sum() for c in BANDS])
    inner = power[(freqs > 60) & (freqs < 4000)] + 1e-20
    # Part de l'énergie à 3 % près de la raie la plus forte : 1 pour un bip pur.
    peak = freqs[np.argmax(power)]
    return {
        "f0": fundamental(x, rate),
        "hits": count_hits(x, rate),
        "body": 100 * power[(freqs >= 120) & (freqs <= 800)].sum() / total,
        "hi": 100 * power[freqs > 4000].sum() / total,
        "crest": db(np.abs(x).max()),
        "lufs": lufs(x, rate),
        "dur": len(x) / rate,
        "attack": attack_ms(x, rate),
        "centroid": float((power * freqs).sum() / total),
        # Platitude spectrale sous 4 kHz : 1 pour un bruit blanc.
        "flat": float(np.exp(np.log(inner).mean()) / inner.mean()),
        "line": float(power[np.abs(freqs - peak) <= max(0.03 * peak, 12)].sum() / total),
        "shape": 10 * np.log10(bands / total + 1e-4),
    }


def forms(species, found):
    """Pour l'alerte : part des paires d'espèces qui diffèrent d'un trait de forme ou de 9 demi-tons."""
    print("\n| espèce | masse kg | coups (mesurés) | rythme | contour | timbre | formants | fondamentale Hz | 120-800 Hz % |")
    print("|---|---|---|---|---|---|---|---|---|")
    hits = {"long": 1, "deux": 2, "trois": 3, "coup-tenue": 2, "tenue-coup": 2}
    rows = {}
    for name, s in sorted(species.items()):
        m, f = found[(name, "alert", 0)], s["form"]
        rows[name] = (hits[f["rhythm"]], f["contour"], (s["source"], f["timbre"]), m["f0"])
        print(
            f"| {name} | {s['mass_kg']:.0f} | {hits[f['rhythm']]} ({m['hits']}) | {f['rhythm']} | {f['contour']} |"
            f" {f['timbre']} | {['lâche', 'moyens', 'serrés'][int(f['place'])]} | {m['f0']:.0f} | {m['body']:.0f} |"
        )
    pairs = list(itertools.combinations(rows.values(), 2))
    apart = [a[:3] != b[:3] or (a[3] and b[3] and abs(12 * np.log2(a[3] / b[3])) >= 9) for a, b in pairs]
    share = 100.0 * sum(apart) / len(pairs)
    by_count = 100.0 * sum(a[0] != b[0] for a, b in pairs) / len(pairs)
    by_contour = 100.0 * sum(a[1] != b[1] for a, b in pairs) / len(pairs)
    print(f"\nPaires distinctes par la forme ou 9 demi-tons : {share:.0f} % (au moins 80) ; "
          f"par le nombre de coups seul {by_count:.0f} %, par le contour seul {by_contour:.0f} %.")
    return share >= 80


def count_hits(x, rate):
    """Coups séparés : l'enveloppe (10 ms) repasse au-dessus du quart de sa crête après un creux."""
    win = rate // 100
    env = np.sqrt(np.convolve(x**2, np.ones(win) / win, "same"))
    on, count = False, 0
    for v in env:
        if not on and v > 0.25 * env.max():
            on, count = True, count + 1
        elif on and v < 0.1 * env.max():
            on = False
    return count


def main():
    folder = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else None
    with open(os.path.join(folder, "especes.json")) as f:
        species = json.load(f)
    found = {}
    for path in sorted(glob.glob(os.path.join(folder, "*.wav"))):
        name, kind, index = os.path.basename(path)[:-4].rsplit("_", 2)
        found[(name, kind, int(index))] = measure(path)

    print("| espèce (masse) | appel | fondamentale Hz | > 4 kHz % | crête dBFS | LUFS | durée s | montée ms |")
    print("|---|---|---|---|---|---|---|---|")
    for name in SHOWN:
        for kind in KINDS:
            m = found[(name, kind, 0)]
            print(
                f"| {name} ({species[name]['mass_kg']:.0f} kg) | {kind} | {m['f0']:.0f} | {m['hi']:.2f} |"
                f" {m['crest']:.1f} | {m['lufs']:.1f} | {m['dur']:.2f} | {m['attack']:.0f} |"
            )

    all_ = list(found.values())
    alerts = [m for (n, k, i), m in found.items() if k == "alert"]
    print(f"\n{len(all_)} rendus, {len(species)} espèces. Pire de chaque :")
    print(f"  > 4 kHz {max(m['hi'] for m in all_):.2f} %  (plafond 5)")
    print(f"  crête {max(m['crest'] for m in all_):.1f} dBFS  (plafond -6)")
    print(f"  montée la plus courte {min(m['attack'] for m in all_):.1f} ms  (au moins 8)")
    print(f"  fondamentale d'alerte {max(m['f0'] for m in alerts):.0f} Hz  (plafond 1400)")
    print(f"  raie la plus forte {100 * max(m['line'] for m in all_):.0f} % de l'énergie (bip pur : 100)")
    print(f"  platitude spectrale {max(m['flat'] for m in all_):.3f} (bruit blanc : 1)")
    verdict = (
        max(m["hi"] for m in all_) < 5
        and max(m["crest"] for m in all_) < -6
        and min(m["attack"] for m in all_) >= 8
        and max(m["f0"] for m in alerts) <= 1400
        and min(m["body"] for m in all_) >= 35
    )
    print(f"  part entre 120 et 800 Hz la plus faible {min(m['body'] for m in all_):.0f} %  (au moins 35)")
    loud = {k: [m["lufs"] for (n, kind, i), m in found.items() if kind == k] for k in KINDS}
    print("  LUFS par appel, toutes espèces : " + ", ".join(f"{k} {min(v):.1f} à {max(v):.1f}" for k, v in loud.items()))
    verdict = forms(species, found) and verdict

    def gap(a, b):
        return float(np.abs(a["shape"] - b["shape"]).mean())

    print("\nÉcarts de couleur (tiers d'octave, volume retiré, dB) et de hauteur :")
    for a, b in itertools.combinations(SHOWN, 2):
        gaps = [gap(found[(a, k, 0)], found[(b, k, 0)]) for k in KINDS]
        tones = [abs(12 * np.log2(found[(a, k, 0)]["f0"] / found[(b, k, 0)]["f0"])) for k in KINDS
                 if found[(a, k, 0)]["f0"] and found[(b, k, 0)]["f0"]]
        print(f"  {a} / {b} : couleur {min(gaps):.1f} à {max(gaps):.1f}, hauteur {np.median(tones):.0f} demi-tons")
    for name in SHOWN:
        gaps = {(a, b): gap(found[(name, a, 0)], found[(name, b, 0)]) for a, b in itertools.combinations(KINDS, 2)}
        low = min(gaps, key=gaps.get)
        print(f"  {name}, entre ses appels : couleur {gaps[low]:.1f} ({low[0]}/{low[1]}) à {max(gaps.values()):.1f}")
        vary = [gap(found[(name, k, i)], found[(name, k, 0)]) for (n, k, i) in found if n == name and i]
        print(f"  {name}, entre variantes d'un même appel : {min(vary):.1f} à {max(vary):.1f}")
    print(f"\nHERD-MEASURE: {'PASS' if verdict else 'FAIL'}")

    if out:
        os.makedirs(out, exist_ok=True)
        order = sorted(species, key=lambda n: species[n]["mass_kg"])
        inputs = [a for n in order for a in ("-i", os.path.join(folder, f"{n}_alert_0.wav"))]
        chains = ";".join(f"[{i}]apad=pad_dur=0.7[a{i}]" for i in range(len(order)))
        chains += ";" + "".join(f"[a{i}]" for i in range(len(order))) + f"concat=n={len(order)}:v=0:a=1"
        target = os.path.join(out, "appels_treize_especes")
        run = ["ffmpeg", "-v", "error", "-y"]
        subprocess.run(run + inputs + ["-filter_complex", chains, "-q:a", "3", target + ".mp3"], check=True)
        subprocess.run(
            run + ["-i", target + ".mp3", "-lavfi", "showspectrumpic=s=1600x500:fscale=log:drange=80", target + ".png"],
            check=True,
        )
        print("Ordre de l'extrait (par masse) : " + ", ".join(order))
        for name in SHOWN:
            inputs, chains = [], []
            for i, kind in enumerate(KINDS):
                inputs += ["-i", os.path.join(folder, f"{name}_{kind}_0.wav")]
                chains.append(f"[{i}]apad=pad_dur=0.6[a{i}]")
            joined = ";".join(chains) + ";" + "".join(f"[a{i}]" for i in range(4)) + "concat=n=4:v=0:a=1"
            target = os.path.join(out, f"appels_{name}")
            run = ["ffmpeg", "-v", "error", "-y"]
            subprocess.run(run + inputs + ["-filter_complex", joined, "-q:a", "3", target + ".mp3"], check=True)
            subprocess.run(
                run + ["-i", target + ".mp3", "-lavfi", "showspectrumpic=s=1200x500:fscale=log:drange=80", target + ".png"],
                check=True,
            )


if __name__ == "__main__":
    main()
