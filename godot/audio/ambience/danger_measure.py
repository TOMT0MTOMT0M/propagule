"""Mesure les prises de `danger_proof.gd`.

  python godot/audio/ambience/danger_measure.py danger <dossier> [<dossier « après »>]
  python godot/audio/ambience/danger_measure.py taille <dossier>

`danger` : le fond par moment, ses temps de descente et de retour, ce qui dépasse de lui.
Émergence : meilleur écart, par tiers d'octave de 40 Hz à 6,3 kHz, entre les 125 ms les plus fortes
d'un geste et le fond moyen du même moment (`docs/son/mixage-et-bus.md`).
`taille` : chaque bruit fin selon la masse, niveau et centre du spectre, gardé à part du fond.
"""
import json
import sys
from pathlib import Path

import numpy as np
from scipy.io import wavfile

BANDS = [100 * 2 ** (k / 3) for k in range(-4, 19)]
DETAILS = [("pépiement", 1.5), ("bourdon", 3.5), ("feuilles", 5.5), ("goutte", 7.5),
           ("grattement", 9.5), ("frôlement", 11.5)]


def read(path):
    rate, x = wavfile.read(path)
    x = x.astype(np.float64)
    if x.ndim == 1:
        x = x[:, None]
    return rate, x / 32768.0


def db(power):
    return 10 * np.log10(np.maximum(power, 1e-12))


def thirds(x, rate, hop=0.0625):
    """Puissance par tiers d'octave, fenêtres de 125 ms : [temps, bande]."""
    n = int(0.125 * rate)
    step = int(hop * rate)
    window = np.hanning(n)
    freqs = np.fft.rfftfreq(n, 1 / rate)
    masks = [(freqs >= f / 2 ** (1 / 6)) & (freqs < f * 2 ** (1 / 6)) for f in BANDS]
    # Les bandes graves sont plus étroites qu'une raie : on y prend la plus proche.
    for mask, f in zip(masks, BANDS):
        if not mask.any():
            mask[np.argmin(abs(freqs - f))] = True
    out = []
    for at in range(0, len(x) - n + 1, step):
        spec = np.abs(np.fft.rfft(x[at:at + n] * window[:, None], axis=0)) ** 2
        spec = spec.mean(axis=1) * 2 / (window ** 2).sum() / n
        out.append([spec[m].sum() for m in masks])
    return np.arange(len(out)) * step / rate, np.array(out)


def spans(folder, stem):
    marks = json.loads((folder / f"{stem}.json").read_text())
    return {name: (at, marks[i + 1][0]) for i, (at, name) in enumerate(marks[:-1])}


def danger(folder):
    for path in sorted(folder.glob("danger-*.fond.wav")):
        stem = path.name[:-9]
        when = spans(folder, stem)
        rate, bed = read(folder / f"{stem}.fond.wav")
        t, floor = thirds(bed, rate)
        whole = floor.sum(axis=1)
        high = floor[:, [f > 1500 for f in BANDS]].sum(axis=1)
        print(f"== {folder.name} / {stem}")
        for name, (a, b) in when.items():
            part = (t >= a) & (t < b)
            print(f"  fond, {name:8s} {db(whole[part].mean()):6.1f} dBFS, au-dessus de 1,5 kHz "
                  f"{db(high[part].mean()):6.1f}")
        curve = json.loads((folder / f"{stem}.courbe.json").read_text())
        curve = np.array(curve, dtype=float)
        start, back = when["annonce"][0], when["retour"][0]
        for k, label in enumerate(["vent (bus)", "mer (bus)", "appels", "vie proche", "insectes",
                                   "vent (tension)"], 1):
            at, level = curve[:, 0], np.maximum(curve[:, k], -60)
            base, low = level[at < start].max(), level[(at > start) & (at < back)].min()
            if base - low < 1:
                continue
            down = at[(at >= start) & (level <= base - 0.9 * (base - low))][0] - start
            home = at[(at > back) & (level >= base - 1)]
            first = at[(at > back) & (level >= low + min(6, 0.5 * (base - low)))]
            print(f"  {label:15s} {low - base:+6.1f} dB, 90 % en {down:.1f} s ; remonte à "
                  f"{first[0] - back if len(first) else np.nan:.1f} s, à 1 dB près à "
                  f"{home[0] - back if len(home) else np.nan:.1f} s")
        solo(folder, stem, when, t, floor)
        for name in ["cris", "betes", "nous", "musique"]:
            _, own = read(folder / f"{stem}.{name}.wav")
            t2, bands = thirds(own, rate)
            words = []
            for moment, (a, b) in when.items():
                part = (t2 >= a) & (t2 < b)
                if not part.any() or bands[part].sum(axis=1).max() < 1e-9:
                    continue
                loud = np.argsort(bands[part].sum(axis=1))[-1]
                gap = db(bands[part][loud]) - db(floor[(t >= a) & (t < b)].mean(axis=0))
                best = int(np.argmax(gap))
                words.append(f"{moment} {gap[best]:+.1f} dB à {BANDS[best]:.0f} Hz "
                             f"({db(bands[part][loud].sum()):.0f} dBFS)")
            print(f"  émergence {name:8s} " + " ; ".join(words))
        _, mix = read(folder / f"{stem}.wav")
        print(f"  crête du mélange {20 * np.log10(abs(mix).max()):.1f} dBFS")


def solo(folder, stem, when, t, floor):
    """Les insectes contre le reste du fond, la chute à l'annonce, les vagues, le coup de peau."""
    if (folder / f"{stem}.insectes.wav").exists():
        rate, own = read(folder / f"{stem}.insectes.wav")
        # Les prises se ferment l'une après l'autre : celle-ci est un peu plus longue.
        bugs = thirds(own, rate)[1][:len(t)]
        sing = [f > 2800 and f < 5200 for f in BANDS]
        a, b = when["calme"]
        part = (t >= a) & (t < b)
        there = bugs[part][:, sing].sum(axis=1)
        rest = np.maximum(floor[part][:, sing].sum(axis=1) - there, 1e-12)
        gap = db(there) - db(rest)
        print(f"  insectes au calme, 3 à 5 kHz : {db(there.mean()):.1f} dBFS, {db(there.max()):.1f} au "
              f"plus ; reste du fond {db(rest.mean()):.1f} ; devant lui de 3 dB {100 * (gap > 3).mean():.0f} "
              f"% du temps, écart le plus grand {gap.max():+.1f} dB")
    whole = floor.sum(axis=1)
    start, back = when["annonce"][0], when["retour"][0]
    steps = " | ".join(f"{k:+.2f} s {db(whole[(t >= start + k) & (t < start + k + 0.25)].mean()):.1f}"
                       for k in [-4, -3.25, -2.5, -1, -0.5, -0.25, 0, 0.125, 0.25, 0.375, 0.5, 0.75, 1, 1.25])
    print(f"  fond autour de l'annonce (dBFS) : {steps}")
    half = np.convolve(whole, np.ones(8) / 8, "same")
    rest = half[(t < when.get("repere", (start, 0))[0])]
    waves = [f"{k}-{k + 4} s {db(half[(t >= back + k) & (t < back + k + 4)].max()):.1f}"
             for k in range(0, 24, 4)]
    print(f"  vagues (0,5 s la plus forte, dBFS) : calme {db(rest.max()):.1f} ; retour " + " | ".join(waves))
    rate, skin = read(folder / f"{stem}.musique.wav")
    _, feet = read(folder / f"{stem}.betes.wav")
    skin, feet = thirds(skin, rate)[1].sum(axis=1), thirds(feet, rate)[1].sum(axis=1)
    count = min(len(skin), len(feet))
    t, skin, feet = np.arange(count) * 0.0625, skin[:count], feet[:count]
    a, b = when["charge"]
    part = np.where((t >= a) & (t < b))[0]
    if db(skin[part].max()) > -60:
        hit = part[np.argmax(skin[part])]
        near = (t >= t[hit] - 0.25) & (t < t[hit] + 0.25)
        first = part[skin[part] > 0.25 * skin[part].max()][0]
        print(f"  coup de peau, dès 40 Hz : {db(skin[hit]):.1f} dBFS, premier à {t[first] - a:.2f} s du départ ; "
              f"pas de la bête au même moment {db(feet[near].max()):.1f}, au plus fort {db(feet[part].max()):.1f}")


def pair(before, after):
    """Ce que le danger retire au fond, à graine égale : après moins avant, par demi-seconde."""
    for path in sorted(before.glob("danger-*.fond.wav")):
        when = spans(before, path.name[:-9])
        curves = []
        for folder in (before, after):
            rate, x = read(folder / path.name)
            t, bands = thirds(x, rate)
            curves.append(bands.sum(axis=1))
        start = when["annonce"][0]
        words = [f"{k:+.1f} s {db(curves[1][p].mean()) - db(curves[0][p].mean()):+.1f}"
                 for k in [-8, -6, -4, -2, 0, 0.5, 1, 1.6, 2.6, 3.6, 4.6, 5.6, 7.6, 9.6, 11.6, 13.6,
                           15.6, 18, 22, 26]
                 for p in [(t >= start + k) & (t < start + k + 0.5)]]
        print(f"== {path.name[:-9]}, après moins avant (dB) : " + " | ".join(words))


def taille(folder):
    for path in sorted(folder.glob("taille-*.fins.wav")):
        rate, x = read(path)
        t, bands = thirds(x, rate)
        print("== " + path.name[:-9] + " : niveau des 125 ms les plus fortes (dBFS, 40 Hz à 6,3 kHz), "
              "centre du spectre (Hz)")
        keep = np.array([f > 90 for f in BANDS])
        for name, (start, _) in spans(folder, path.name[:-9]).items():
            if name == "lieu":
                continue
            words = []
            for label, at in DETAILS:
                part = bands[(t >= start + at - 0.125) & (t < start + at + 0.8)][:, keep]
                only = part[np.argmax(part.sum(axis=1))]
                centre = (only * np.array(BANDS)[keep]).sum() / max(only.sum(), 1e-15)
                words.append(f"{label} {db(only.sum()):6.1f} {centre:5.0f}")
            print(f"  {name:>6s} kg | " + " | ".join(words))


folders = [Path(a) for a in sys.argv[2:]]
for each in folders:
    {"danger": danger, "taille": taille}[sys.argv[1]](each)
if sys.argv[1] == "danger" and len(folders) == 2:
    pair(*folders)
