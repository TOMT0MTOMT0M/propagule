"""Mesure du son de la planète (voir `planet_proof.gd` et docs/son/planete.md).

    python planet_measure.py <dossier> <mode>...   refait le son de <mode>.json, puis le mesure ;
                                                   s'il y a <mode>.wav (mélange de Godot), mesure
                                                   aussi celui-là

Les sources sont les `source-*.wav` du dossier (`--sources` de `planet_proof.gd`).
Une ligne par repère : LUFS intégrés, vraie crête, part du temps sous -55 LUFS (sonie momentanée,
400 ms), énergie au-dessus de 4 kHz et de 400 Hz, clics, lecteurs. numpy et ffmpeg requis.
"""

import json
import os
import re
import subprocess
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from open_world_measure import clicks, db, read, spectrum  # noqa: E402

QUIET = -55.0


def loudness(path, start, length):
    text = subprocess.run(
        ["ffmpeg", "-nostats", "-hide_banner", "-ss", str(start), "-t", str(length), "-i", path,
         "-af", "ebur128=peak=true", "-f", "null", "-"],
        capture_output=True, text=True, errors="replace",
    ).stderr
    moments = [float(m) for m in re.findall(r"\bM:\s*(-?[\d.]+|-inf|nan)", text) if m not in ("nan",)]
    tail = text[text.rfind("Summary:"):]
    whole = float(re.search(r"I:\s*(-?[\d.]+)", tail).group(1))
    peak = re.search(r"Peak:\s*(-?[\d.]+|-inf)", tail)
    return whole, float(peak.group(1)) if peak else float("nan"), np.array(moments[3:])


def runs(quiet, step=0.1):
    """Durées des passages au-dessus du seuil, puis des creux (s)."""
    out = {True: [], False: []}
    if not len(quiet):
        return out
    since = 0
    for i in range(1, len(quiet) + 1):
        if i == len(quiet) or quiet[i] != quiet[since]:
            out[bool(quiet[since])].append((i - since) * step)
            since = i
    return out


RATE = 32000


def constant(name):
    """Une paire de `planet_sound.gd`."""
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "planet_sound.gd"), encoding="utf-8") as f:
        found = re.search(rf"const {name} := (?:Vector2\()?([-\d., ]+)", f.read()).group(1)
    return [float(v) for v in found.split(",")]


def biquad(x, hz, high):
    """Filtre du second ordre de Godot, Q 0,5."""
    w = 2 * np.pi * hz / RATE
    alpha, c = np.sin(w), np.cos(w)
    top = (1 + c) if high else (1 - c)
    b = np.array([top / 2, -top if high else top, top / 2]) / (1 + alpha)
    a = np.array([1, -2 * c / (1 + alpha), (1 - alpha) / (1 + alpha)])
    size = len(x) + 4 * RATE
    turn = np.exp(-2j * np.pi * np.fft.rfftfreq(size))
    answer = (b[0] + b[1] * turn + b[2] * turn**2) / (1 + a[1] * turn + a[2] * turn**2)
    return np.fft.irfft(np.fft.rfft(x, size, axis=0) * answer[:, None], size, axis=0)[: len(x)]


def rebuild(folder, take, cut):
    length = max(m["to"] for m in take["marks"])
    out = np.zeros((int((length + 1) * RATE), 2))
    sources = {}
    for gust in take["gusts"]:
        name = gust["sound"]
        if name not in sources:
            sources[name] = read(os.path.join(folder, f"source-{name}.wav"))
        data, rate = sources[name]
        start = int(gust["at"] * RATE)
        count = min(int((gust["times"][-1] - gust["at"]) * RATE), len(out) - start)
        if count < 2:
            continue
        since = np.arange(count) / RATE
        place = (gust["entry"] + since * gust["pitch"]) * rate
        whole = place.astype(int)
        part = (place - whole)[:, None]
        wave_ = data[whole % len(data)] * (1 - part) + data[(whole + 1) % len(data)] * part
        gain = np.interp(since + gust["at"], gust["times"], 10 ** (np.array(gust["db"]) / 20))
        out[start : start + count] += wave_ * gain[:, None]
    return biquad(biquad(out, cut, False), constant("LOW_CUT")[0], True)


def save(path, stereo):
    noise = np.random.default_rng(1).uniform(-0.5, 0.5, stereo.shape)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((stereo * 32767 + noise).round().clip(-32768, 32767).astype("<i2").tobytes())


def main(sound, takes):
    stereo, rate = read(sound)
    for take in takes:
        part = stereo[int(take["from"] * rate): int(take["to"] * rate)]
        mono = part.mean(axis=1)
        length = len(mono) / rate
        lufs, peak, moments = loudness(sound, take["from"], length)
        power, freqs = spectrum(mono, rate)
        total = power.sum() + 1e-20
        quiet = moments < QUIET
        blows = runs(quiet)
        loud = [f"{v:.0f}" for v in blows[False] if v > 1.0]
        print(
            f"{take['name']:16s} {length:5.0f} s {lufs:6.1f} LUFS crete {peak:6.1f} "
            f"sous {QUIET:.0f} : {100 * quiet.mean():3.0f} %  >4k {100 * power[freqs > 4000].sum() / total:5.2f} % "
            f">400 {100 * power[freqs > 400].sum() / total:3.0f} % max M {moments.max():6.1f} clics {clicks(mono, rate)} "
            f"lecteurs {take['players']}  bouffees {' '.join(loud[:14])}"
        )


if __name__ == "__main__":
    folder = sys.argv[1]
    for mode in sys.argv[2:]:
        with open(os.path.join(folder, mode + ".json"), encoding="utf-8") as handle:
            run = json.load(handle)
        # Le filtre suit la hauteur : bas pour la vue de loin, haut pour le reste.
        far, near = constant("CUT")
        made = os.path.join(folder, f"refait-{mode}.wav")
        save(made, rebuild(folder, run, far if mode.startswith("loin") else near))
        print(f"-- {mode}, refait à pas fixe")
        main(made, run["marks"])
        if os.path.exists(os.path.join(folder, mode + ".wav")):
            print(f"-- {mode}, mélange de Godot")
            main(os.path.join(folder, mode + ".wav"), run["marks"])
