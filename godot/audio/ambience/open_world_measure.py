"""Mesure des extraits du monde ouvert (voir `open_world_proof.gd` et docs/son/monde-ouvert.md).

    python open_world_measure.py wav <dossier>                       les recettes nues
    python open_world_measure.py film <x.avi> <x.json> [<dossier>]   découpe, mesure, MP3 et PNG

numpy et ffmpeg requis.
"""

import json
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

BANDS = [50.0 * 2 ** (i / 3.0) for i in range(25)]


def read(path):
    with wave.open(path) as w:
        data = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
        return data.reshape(-1, w.getnchannels()).astype(np.float64) / 32768.0, w.getframerate()


def db(x):
    return 20 * np.log10(max(x, 1e-9))


def spectrum(mono, rate, size=8192):
    if len(mono) < size:
        mono = np.pad(mono, (0, size - len(mono)))
    window = np.hanning(size)
    power = np.zeros(size // 2 + 1)
    for start in range(0, len(mono) - size + 1, size // 2):
        power += np.abs(np.fft.rfft(mono[start : start + size] * window)) ** 2
    return power, np.fft.rfftfreq(size, 1.0 / rate)


def shape(mono, rate):
    """Niveaux par tiers d'octave, rapportés au total (dB) : la couleur, pas le volume."""
    power, freqs = spectrum(mono, rate)
    total = power.sum() + 1e-20
    out = []
    for centre in BANDS:
        keep = (freqs >= centre / 2 ** (1 / 6)) & (freqs < centre * 2 ** (1 / 6))
        out.append(10 * np.log10(power[keep].sum() / total + 1e-9))
    return np.array(out)


def clicks(mono, rate):
    """Sauts isolés : une différence très au-dessus de ce qui l'entoure (10 ms)."""
    diff = np.abs(np.diff(mono))
    half = rate // 200
    square = np.concatenate([[0.0], np.cumsum(diff * diff)])
    index = np.flatnonzero(diff > 0.03)
    found, last = 0, -rate
    for i in index:
        low, high = max(i - half, 0), min(i + half, len(diff))
        around = (square[high] - square[low] - diff[i] ** 2) / max(high - low - 1, 1)
        if diff[i] > 14 * np.sqrt(around) and i - last > rate // 50:
            found, last = found + 1, i
    return found


def loudness(path):
    text = subprocess.run(
        ["ffmpeg", "-nostats", "-hide_banner", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
        capture_output=True, text=True, errors="replace",
    ).stderr
    tail = text[text.rfind("Summary:") :]
    lufs = peak = float("nan")
    for line in tail.splitlines():
        parts = line.split()
        if parts[:1] == ["I:"]:
            lufs = float(parts[1])
        if parts[:1] == ["Peak:"]:
            peak = float(parts[1])
    return lufs, peak


def figures(stereo, rate):
    mono = stereo.mean(axis=1)
    power, freqs = spectrum(mono, rate)
    total = power.sum() + 1e-20
    return {
        "crete": db(np.abs(stereo).max()),
        "rms": db(np.sqrt((stereo**2).mean())),
        ">4k": 100 * power[freqs > 4000].sum() / total,
        ">8k": 100 * power[freqs > 8000].sum() / total,
        "centre": float((power * freqs).sum() / total),
        "clics": clicks(mono, rate),
    }


def line(name, f, extra=""):
    print(
        f"{name:26s} crete {f['crete']:6.1f} rms {f['rms']:6.1f} >4k {f['>4k']:6.2f} % "
        f">8k {f['>8k']:6.3f} % centre {f['centre']:6.0f} Hz clics {f['clics']:3d}{extra}"
    )


def recipes(folder):
    for name in sorted(os.listdir(folder)):
        if name.endswith(".wav"):
            stereo, rate = read(os.path.join(folder, name))
            edge = max(np.abs(stereo[0]).max(), np.abs(stereo[-1]).max())
            step = np.abs(stereo[0] - stereo[-1]).max()
            line(name[:-4], figures(stereo, rate), f" bord {edge:.3f} raccord {step:.3f}")


def film(avi, marks, out):
    with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(marks))) as work:
        sound = os.path.join(work, "all.wav")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", avi, "-vn", "-c:a", "pcm_s16le", sound], check=True)
        stereo, rate = read(sound)
        colours = {}
        with open(marks, encoding="utf-8") as handle:
            takes = json.load(handle)
        for take in takes:
            name = take["name"]
            part = stereo[int(take["from"] * rate) : int(take["to"] * rate)]
            path = os.path.join(work, name + ".wav")
            with wave.open(path, "wb") as w:
                w.setnchannels(part.shape[1])
                w.setsampwidth(2)
                w.setframerate(rate)
                w.writeframes((part * 32768.0).clip(-32768, 32767).astype(np.int16).tobytes())
            lufs, peak = loudness(path)
            extra = f" | {lufs:6.1f} LUFS vraie crete {peak:5.1f}"
            if "stop" in take:
                after = stereo[int((take["stop"] + 0.4) * rate) : int((take["stop"] + 0.6) * rate)]
                before = stereo[int((take["stop"] - 2.0) * rate) : int((take["stop"] - 1.0) * rate)]
                floor = part[-rate // 2 :]
                over = db(np.sqrt((after**2).mean())) - db(np.sqrt((floor**2).mean()))
                extra += f" | tenue {db(np.sqrt((before**2).mean())):.1f} dB, 0,4 s apres l'arret {over:+.1f} dB au-dessus du fond"
            if name == "fin":
                extra += f" | dernieres secondes rms {db(np.sqrt((part[-3 * rate:] ** 2).mean())):.1f} dB"
            line(name, figures(part, rate), extra)
            if name == "long":
                minute = 60 * rate
                levels = [db(np.sqrt((part[i : i + minute] ** 2).mean())) for i in range(0, len(part) - minute + 1, minute)]
                print("rms par minute : " + " ".join(f"{v:.0f}" for v in levels))
                print(f"echantillons a -1 dBFS ou plus : {int((np.abs(part) >= 0.891).sum())}")
            if name.startswith("milieu_"):
                colours[name[7:]] = shape(part.mean(axis=1), rate)
            if out and name not in ("long", "fin") and not name.startswith(("pas_", "glisse_", "riviere_")):
                publish(path, out, name)
        if out:
            for group, title in (("pas_", "pas_par_matiere"), ("glisse_", "glissade"), ("riviere_", "rivieres")):
                mine = [t for t in takes if t["name"].startswith(group)]
                if not mine:
                    continue
                path = os.path.join(work, title + ".wav")
                part = stereo[int(mine[0]["from"] * rate) : int(mine[-1]["to"] * rate)]
                with wave.open(path, "wb") as w:
                    w.setnchannels(part.shape[1])
                    w.setsampwidth(2)
                    w.setframerate(rate)
                    w.writeframes((part * 32768.0).clip(-32768, 32767).astype(np.int16).tobytes())
                publish(path, out, title)
    names = list(colours)
    if len(names) > 1:
        print("\nEcart de couleur entre milieux (dB moyens par tiers d'octave, volume retire)")
        print(" " * 16 + "".join(f"{n[:9]:>10s}" for n in names))
        worst = None
        for a in names:
            row = ""
            for b in names:
                keep = np.maximum(colours[a], colours[b]) > -45
                gap = float(np.abs(colours[a] - colours[b])[keep].mean())
                row += f"{gap:10.1f}"
                if a != b and (worst is None or gap < worst[0]):
                    worst = (gap, a, b)
            print(f"{a:16s}{row}")
        print(f"les deux plus proches : {worst[1]} / {worst[2]} ({worst[0]:.1f} dB)")


def publish(path, out, name):
    """Ajoute seulement : un fichier deja la n'est jamais remplace."""
    os.makedirs(out, exist_ok=True)
    stem = os.path.join(out, name)
    n = 2
    while os.path.exists(stem + ".mp3") or os.path.exists(stem + ".png"):
        stem = os.path.join(out, f"{name}_{n}")
        n += 1
    subprocess.run(["ffmpeg", "-v", "error", "-n", "-i", path, "-b:a", "160k", stem + ".mp3"], check=True)
    subprocess.run(
        ["ffmpeg", "-v", "error", "-n", "-i", path, "-lavfi",
         "showspectrumpic=s=1600x600:legend=1:scale=log:drange=90", stem + ".png"],
        check=True,
    )


if __name__ == "__main__":
    if sys.argv[1] == "wav":
        recipes(sys.argv[2])
    else:
        film(sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else "")
