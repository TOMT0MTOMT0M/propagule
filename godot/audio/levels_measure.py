"""Mesure les prises de `levels_proof.gd` (ou n'importe quel WAV) avec ffmpeg `ebur128`.

  python godot/audio/levels_measure.py <dossier ou .wav> [<dossier « après »>] [--marks]
  python godot/audio/levels_measure.py --gap <dossier> [<dossier « après »>]

Par prise : LUFS intégrés, médiane et maximum sur 400 ms, crête vraie. `--marks` ajoute une ligne par
nom de repère du .json voisin, mesuré jusqu'au repère suivant. Avec deux dossiers : avant -> après.
`--gap` : musique moins eau (LUFS intégrés, silences exclus) des prises `musique-*`.
"""
import json
import math
import re
import statistics
import subprocess
import sys
from pathlib import Path

LINE = re.compile(r"t:\s*([\d.]+).*?M:\s*(-?[\d.]+|-?inf|nan)")


def measure(wav, start=0.0, end=None):
    cut = f"atrim={start}:{end}," if end is not None else ""
    log = subprocess.run(
        ["ffmpeg", "-hide_banner", "-nostats", "-i", str(wav), "-af",
         f"{cut}ebur128=peak=true:framelog=info", "-f", "null", "-"],
        capture_output=True, text=True, errors="replace").stderr
    body, _, tail = log.rpartition("Summary:")
    # Les trois premiers dixièmes ne remplissent pas encore la fenêtre de 400 ms.
    loud = [(float(t), float(m)) for t, m in LINE.findall(body)][3:]
    return {
        "I": float(re.search(r"I:\s*(-?[\d.]+)", tail)[1]),
        "peak": float(re.search(r"Peak:\s*(-?[\d.]+|-inf)", tail)[1]),
        "loud": loud,
        "median": statistics.median(m for _, m in loud),
        "max": max(m for _, m in loud),
    }


def rows(wav, with_marks):
    all_ = measure(wav)
    found = [(wav.stem, all_["I"], all_["median"], all_["max"], all_["peak"])]
    marks = wav.with_suffix(".json")
    if not (with_marks and marks.exists()):
        return found
    points = json.loads(marks.read_text())
    spans = {}
    for (at, name), (until, _) in zip(points, points[1:]):
        spans.setdefault(name, []).append((at, until))
    for name, places in spans.items():
        part = [m for t, m in all_["loud"] if any(a < t <= max(b, a + 0.4) for a, b in places)]
        long = [measure(wav, a, b)["I"] for a, b in places if b - a >= 0.6]
        # Plusieurs passages de même nom : moyenne des énergies.
        mean = 10 * math.log10(sum(10 ** (x / 10) for x in long) / len(long)) if long else math.nan
        if part:
            found.append((f"  {name} x{len(places)}", mean, statistics.median(part), max(part), math.nan))
    return found


def gap(places):
    print(f"{'prise':26s} " + " ".join(f"{'musique':>8s} {'eau':>7s} {'écart':>7s}" for _ in places))
    for path in sorted(places[0].glob("*.musique.wav")):
        cells = []
        for place in places:
            music = measure(place / path.name)["I"]
            water = measure(place / path.name.replace(".musique", ".eau"))["I"]
            cells.append(f"{music:8.1f} {water:7.1f} {music - water:+7.1f}")
        print(f"{path.name[:-12]:26s} " + " ".join(cells))


def main():
    places = [Path(a) for a in sys.argv[1:] if not a.startswith("--")]
    if "--gap" in sys.argv:
        return gap(places)
    with_marks = "--marks" in sys.argv
    wavs = [places[0]] if places[0].is_file() else sorted(places[0].glob("*.wav"))
    print(f"{'prise':32s} {'intégré':>15s} {'médiane':>15s} {'maximum':>15s} {'crête':>15s}")
    for wav in wavs:
        before = rows(wav, with_marks)
        twin = places[1] / wav.name if len(places) > 1 else None
        after = rows(twin, with_marks) if twin and twin.exists() else [None] * len(before)
        for a, b in zip(before, after):
            cells = [f"{x:6.1f}" + (f" -> {b[k]:5.1f}" if b else "") for k, x in enumerate(a[1:], 1)]
            print(f"{a[0]:32s} " + " ".join(f"{c:>15s}" for c in cells))


main()
