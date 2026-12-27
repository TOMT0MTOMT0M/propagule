"""Mesures de la nuit dehors et de la pluie sur les pas (`night_rain_proof.gd`).

  python night_rain_measure.py pluie <dossier bits> <dossier fonds>   émergence et portée des pas
  python night_rain_measure.py nuit <nuit_x.wav> [...]                 une nuit : souffle, bruits, aube
  python night_rain_measure.py sourdine <dossier>                     le fond, éveillé puis endormi
  python night_rain_measure.py bits <dossier bits>                     les recettes nues

Émergence : meilleur écart, par tiers d'octave de 100 Hz à 6,3 kHz, entre les 125 ms les plus fortes
d'un son et le niveau moyen du fond dans la même bande (comme `docs/son/mixage-et-bus.md`).
"""

import glob
import json
import os
import sys
import wave

import numpy as np
from scipy import signal

BANDS = [100 * 2 ** (k / 3) for k in range(19)]
WINDOW_S = 0.125
MOVE_TOP_HZ = 4500.0
FAR_HZ = 1200.0
EFFORT_TOP = 0.84  # `SOFT_TOP` à l'allure 0,6 de la preuve
# Seuils d'émergence (dB) où un pas compte pour entendu : ressortir, puis juste se deviner (dans une
# bande critique, l'oreille perçoit un son jusqu'à 4 dB environ sous le bruit).
HEARD_DB = (0.0, -4.0)


def load(path):
    with wave.open(path) as w:
        data = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(float) / 32768
        return data.reshape(-1, w.getnchannels()), w.getframerate()


def db(power):
    return 10 * np.log10(np.maximum(power, 1e-14))


def bands(x, rate):
    """Puissance par tiers d'octave d'un extrait mono."""
    spectrum = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    spectrum *= 2 / (len(x) * np.sum(np.hanning(len(x)) ** 2))
    hz = np.fft.rfftfreq(len(x), 1 / rate)
    return np.array(
        [spectrum[(hz >= f / 2 ** (1 / 6)) & (hz < f * 2 ** (1 / 6))].sum() for f in BANDS]
    )


def mean_bands(x, rate):
    n = int(WINDOW_S * rate)
    return np.mean([bands(x[i : i + n], rate) for i in range(0, len(x) - n, n)], axis=0)


def loudest(x, rate):
    n = int(WINDOW_S * rate)
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    total = np.concatenate([[0], np.cumsum(x**2)])
    energy = total[n:] - total[:-n]
    at = int(np.argmax(energy))
    return x[at : at + n]


def emergence(x, floor, rate):
    gap = db(bands(loudest(x, rate), rate)) - db(floor)
    return float(gap.max()), BANDS[int(gap.argmax())]


def low_pass(x, hz, rate):
    """Le passe-bas de Godot, 12 dB par octave, résonance 0,5."""
    w = 2 * np.pi * min(hz, 0.45 * rate) / rate
    alpha = np.sin(w)  # Q = 0,5
    c = np.cos(w)
    b = np.array([(1 - c) / 2, 1 - c, (1 - c) / 2]) / (1 + alpha)
    return signal.lfilter(b, [1, -2 * c / (1 + alpha), (1 - alpha) / (1 + alpha)], x, axis=0)


def pitched(x, pitch, rate_in, rate):
    n = int(len(x) / pitch * rate / rate_in)
    return np.interp(np.arange(n) * pitch * rate_in / rate, np.arange(len(x)), x)


def loudness(x, rate):
    """LUFS de chaque bloc de 400 ms (pas de 100 ms)."""
    f, g, q = 1681.974450955533, 3.999843853973347, 0.7071752369554196
    k = np.tan(np.pi * f / rate)
    vh, vb = 10 ** (g / 20), 10 ** (g / 20) ** 0.4996667741545416
    vb = (10 ** (g / 20)) ** 0.4996667741545416
    a0 = 1 + k / q + k * k
    b1 = [(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0]
    a1 = [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
    f, q = 38.13547087602444, 0.5003270373238773
    k = np.tan(np.pi * f / rate)
    a0 = 1 + k / q + k * k
    y = signal.lfilter(b1, a1, x, axis=0)
    y = signal.lfilter([1, -2, 1], [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0], y, axis=0)
    n, hop = int(0.4 * rate), int(0.1 * rate)
    power = [(y[i : i + n] ** 2).mean(axis=0).sum() for i in range(0, len(y) - n + 1, hop)]
    return -0.691 + db(np.array(power))


def step(bits, family, variant, mass_law, levels, cutoff):
    """Un pas tel que le jeu le joue : frottement et coup sourd, masse, coupure."""
    rate = 44100
    out = np.zeros(int(0.9 * rate))
    for name, level in ((f"{family}_{variant}", levels[0]), ("thud", levels[1])):
        if level < -70:
            continue
        x, r = load(os.path.join(bits, name + ".wav"))
        y = pitched(x.mean(axis=1), mass_law, r, rate)[: len(out)]
        out[: len(y)] += y * 10 ** (level / 20)
    return low_pass(out, cutoff, rate)


def rain(bits, floors, families=("herbe", "boue", "pierre")):
    law = json.load(open(os.path.join(bits, "loi.json"), encoding="utf-8"))
    states = ["sec", "bruine", "averse"]
    for place in ("prairie", "foret"):
        floor = {}
        for state in states:
            path = os.path.join(floors, f"fond_{place}_{state}.wav")
            if not os.path.exists(path):
                break
            x, r = load(path)
            floor[state] = mean_bands(x.mean(axis=1), r)
            top = loudness(x, r)
            print(f"{place} {state}: {np.median(top):.1f} LUFS")
        if len(floor) < 3:
            continue
        for family in families:
            print(f"\n== {place}, {family} : émergence (dB)          sec  bruine  averse")
            for mass, own in law["own"].items():
                pitch, scuff, thud = own["law"]
                line = []
                for state in states:
                    gain, share = own[state]
                    got = [
                        emergence(
                            step(bits, family, v, pitch, (scuff + gain, thud + gain), MOVE_TOP_HZ * share),
                            floor[state], 44100)[0]
                        for v in range(4)
                    ]
                    line.append(np.mean(got))
                print(f"  nous {float(mass):5.0f} kg              " + " ".join(f"{v:7.1f}" for v in line))
            for mass, beast in law["beast"].items():
                pitch = law["own"][mass]["law"][0]
                curves = {s: [] for s in states}
                for row in beast["rows"]:
                    line = []
                    for state in states:
                        sg, sc, tg, tc = row[state]
                        far = min(row["m"] / beast["reach"][1], 1.0)
                        top = MOVE_TOP_HZ * EFFORT_TOP
                        cutoff = top * (FAR_HZ / top) ** far * sc
                        got = [
                            emergence(
                                step(bits, family, v, pitch, (row["scuff"] + sg, row["thud"] + tg), cutoff),
                                floor[state], 44100)[0]
                            for v in range(4)
                        ]
                        line.append(np.mean(got))
                        curves[state].append(np.mean(got))
                    if row["m"] in (5.0, 15.0, 40.0):
                        print(f"  bête {float(mass):5.0f} kg à {row['m']:3.0f} m      " + " ".join(f"{v:7.1f}" for v in line))
                ms = [row["m"] for row in beast["rows"]]
                for least in HEARD_DB:
                    heard = [reach_heard(ms, curves[s], least) for s in states]
                    ratio = [h / heard[0] if heard[0] else 0 for h in heard]
                    print(f"  bête {float(mass):5.0f} kg, seuil {least:+.0f} dB   "
                          + " ".join(f"{v:6.1f}m" for v in heard)
                          + "   rapport " + " ".join(f"{v:.2f}" for v in ratio))


def reach_heard(ms, curve, least):
    """La plus grande distance où l'émergence passe le seuil, entre deux points mesurés."""
    for i in range(len(ms) - 1, -1, -1):
        if curve[i] >= least:
            if i == len(ms) - 1:
                return ms[i]
            t = (curve[i] - least) / (curve[i] - curve[i + 1])
            return ms[i] * (ms[i + 1] / ms[i]) ** t
    return 0.0


def centre(x, rate):
    p = np.abs(np.fft.rfft(x)) ** 2
    hz = np.fft.rfftfreq(len(x), 1 / rate)
    return float((p * hz).sum() / max(p.sum(), 1e-14))


def share(x, rate, low, high):
    p = np.abs(np.fft.rfft(x)) ** 2
    hz = np.fft.rfftfreq(len(x), 1 / rate)
    return float(p[(hz >= low) & (hz < high)].sum() / max(p.sum(), 1e-14))


def shape(x, rate):
    """Largeur (octaves) de 80 % de l'énergie, part (%) et place du tiers d'octave le plus chargé."""
    p = np.abs(np.fft.rfft(x, 1 << 17)) ** 2
    hz = np.fft.rfftfreq(1 << 17, 1 / rate)
    keep = (hz > 40) & (hz < 12000)
    p, octave = p[keep], np.log2(hz[keep])
    total = np.cumsum(p) / p.sum()
    wide = octave[np.searchsorted(total, 0.9)] - octave[np.searchsorted(total, 0.1)]
    total = np.concatenate([[0], total])
    at = np.arange(np.log2(45), np.log2(11000), 1 / 24)
    part = total[np.searchsorted(octave, at + 1 / 6)] - total[np.searchsorted(octave, at - 1 / 6)]
    return wide, 100 * part.max(), 2 ** at[part.argmax()]


def alike(a, b):
    """Ressemblance la plus forte de deux variantes, hauteur recalée (0 à 1)."""
    best = 0.0
    for ratio in np.linspace(0.8, 1.25, 46):
        c = signal.resample(b, int(len(b) * ratio))
        x = signal.correlate(a, c, "full", method="fft")
        best = max(best, np.abs(x).max() / np.sqrt((a @ a) * (c @ c)))
    return best


def recipes(folder):
    """Cibles d'un bruit de matière : 1,5 octave au moins, 40 % au plus, ressemblance sous 0,7."""
    families = {}
    for path in sorted(glob.glob(os.path.join(folder, "*.wav"))):
        name = os.path.basename(path)[:-4]
        if name.startswith(("fond_", "pluie_", "nuit_")):
            continue
        x, r = load(path)
        x = x.mean(axis=1)
        families.setdefault(name.rsplit("_", 1)[0], []).append(x)
        n = int(0.01 * r)
        env = np.sqrt(np.convolve(x**2, np.ones(n) / n, "same"))
        rise = (np.argmax(env) - np.argmax(env > 0.1 * env.max())) / r
        wide, part, at = shape(x, r)
        print(f"{name:14s} {len(x)/r:4.2f} s crête {20*np.log10(abs(x).max()):6.1f} "
              f"centre {centre(x, r):5.0f} Hz  <200 Hz {100*share(x, r, 0, 200):5.1f} %  "
              f"120-800 {100*share(x, r, 120, 800):5.1f} %  montée {1000*rise:4.0f} ms  "
              f"largeur {wide:4.2f} oct  tiers {part:3.0f} % à {at:5.0f} Hz")
    for name, takes in families.items():
        if len(takes) > 1:
            pairs = [alike(takes[i], takes[j]) for i in range(len(takes)) for j in range(i)]
            print(f"{name:14s} ressemblance au plus {max(pairs):.2f}")


def night(path):
    x, r = load(path)
    mono = x.mean(axis=1)
    marks = json.load(open(path[:-4] + ".json", encoding="utf-8"))
    down = next(t for t, w in marks if w == "couche")
    up = next(t for t, w in marks if w in ("aube", "sursaut"))
    breaths = [t for t, w in marks if w == "souffle"]
    stirs = [t for t, w in marks if w.startswith("bruit")]
    clear = np.ones(len(mono), bool)
    for t in breaths:
        clear[int((t - 0.05) * r) : int((t + 1.3) * r)] = False
    for t in stirs:
        clear[int((t - 0.05) * r) : int((t + 1.6) * r)] = False
    level = loudness(x, r)
    at = lambda a, b: level[int(a * 10) : max(int(b * 10) - 4, int(a * 10) + 1)]
    floor = lambda a, b: mean_bands_masked(mono, clear, int(a * r), int(b * r), r)
    print(f"\n{os.path.basename(path)}: crête {20*np.log10(abs(x).max()):.1f} dBFS, saut {abs(np.diff(mono)).max():.3f}")
    print(f"  éveillé {np.median(at(0, down)):.1f} LUFS ; endormi {np.median(at(down+10, down+18)):.1f} ; "
          f"après {np.median(at(up+1, len(mono)/r)):.1f} ; plus fort {level.max():.1f} à {level.argmax()/10:.1f} s")
    awake, asleep = floor(0, down), floor(down + 8, min(up, down + 19))
    if awake is not None and asleep is not None:
        gap = db(asleep) - db(awake)
        print("  monde endormi - éveillé (dB) : " + " ".join(f"{f:.0f}:{g:+.0f}" for f, g in zip(BANDS[::3], gap[::3])))
        for name, times in (("souffle", breaths), ("bruit proche", stirs)):
            loud = [level[int(t * 10) : int((t + 1.3) * 10)].max() for t in times if down + 10 < t < min(up, down + 20)]
            got = [emergence(mono[int(t * r) : int((t + 1.3) * r)], asleep, r) for t in times if down + 10 < t < min(up, down + 20)]
            if got:
                print(f"  {name}: {len(got)}, émergence {np.mean([g[0] for g in got]):.1f} dB "
                      f"({min(g[0] for g in got):.1f} à {max(g[0] for g in got):.1f}), vers {np.median([g[1] for g in got]):.0f} Hz, {np.mean(loud):.1f} LUFS")
    sleeping = [t for t in breaths if down + 11 < t < min(up, down + 26)]
    if len(sleeping) > 2:
        cycles = np.diff(sleeping)[np.diff(sleeping) < 6]
        print(f"  {60/(2*cycles.mean()):.0f} souffles/min ; bruits à {', '.join(f'{t-down:.1f}' for t in stirs)} s du coucher")
    for name, lo, hi in (("grave < 500 Hz", 0, 500), ("aigu > 2 kHz", 2000, 9000)):
        sos = signal.butter(4, [max(lo, 40), hi], "band", fs=r, output="sos")
        y = signal.sosfilt(sos, mono)
        row = [db(np.mean(y[int(t * r) : int((t + 2) * r)] ** 2)) for t in np.arange(down + 10, min(len(mono) / r - 2, up + 6), 2)]
        print(f"  {name:14s} toutes les 2 s dès +10 : " + " ".join(f"{v:.0f}" for v in row))


def muffled(folder):
    """Ce que le sommeil retire au fond, par bande (dB) et en volume."""
    ref = None
    for state in ("eveille", "nu", "arbre", "gite"):
        x, r = load(os.path.join(folder, f"fond_{state}.wav"))
        now = db(mean_bands(x.mean(axis=1), r))
        ref = now if ref is None else ref
        print(f"{state:8s} {np.median(loudness(x, r)):6.1f} LUFS  "
              + " ".join(f"{f:.0f}:{g:+.0f}" for f, g in zip(BANDS[::2], (now - ref)[::2])))


def mean_bands_masked(mono, clear, a, b, rate):
    n = int(WINDOW_S * rate)
    got = [bands(mono[i : i + n], rate) for i in range(a, b - n, n // 2) if clear[i : i + n].all()]
    return np.mean(got, axis=0) if len(got) >= 4 else None


if __name__ == "__main__":
    mode, args = sys.argv[1], sys.argv[2:]
    if mode == "pluie":
        rain(*args)
    elif mode == "sourdine":
        muffled(*args)
    elif mode == "bits":
        recipes(*args)
    else:
        for item in args:
            night(item)
