# Usage: python moves_mix_measure.py <movie.avi or .wav> <marks.json> [--json out.json]
# Emergence of each shore gesture over each background (see docs/son/mixage-et-bus.md):
# best gap, over third octaves from 100 Hz to 6.3 kHz, between the loudest 125 ms of the gesture
# (median over the triggers) and the mean level of the background in the same band.
import json
import subprocess
import sys

import numpy as np

RATE = 48000
FPS = 60
WINDOW = RATE // 8
HOP = RATE // 80
CENTRES = 1000.0 * 2.0 ** (np.arange(-10, 9) / 3.0)
NAMES = [100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000, 2500, 3150,
         4000, 5000, 6300]
# A band quieter than this in the background counts as this loud (inaudible anyway).
FLOOR_DB = -80.0


def load(path):
    raw = subprocess.run(
        ['ffmpeg', '-v', 'error', '-i', path, '-vn', '-f', 'f32le', '-ac', '2', '-ar', str(RATE),
         '-'], check=True, stdout=subprocess.PIPE).stdout
    return np.frombuffer(raw, '<f4').reshape(-1, 2).astype(float)


def db(power):
    return 10 * np.log10(np.maximum(power, 1e-20))


def windows(x):
    """Mean power per third octave and broadband, for every 125 ms window."""
    window = np.hanning(WINDOW)
    freqs = np.fft.rfftfreq(WINDOW, 1 / RATE)
    masks = [(freqs >= c * 2 ** (-1 / 6)) & (freqs < c * 2 ** (1 / 6)) for c in CENTRES]
    bands, wide = [], []
    for start in range(0, max(len(x) - WINDOW, 0) + 1, HOP):
        part = x[start:start + WINDOW]
        spectrum = np.abs(np.fft.rfft(part * window[:, None], axis=0)) ** 2
        spectrum = spectrum.mean(1) * 2 / (WINDOW * (window ** 2).sum())
        bands.append([spectrum[m].sum() for m in masks])
        wide.append((part ** 2).mean())
    return np.array(bands), np.array(wide)


def main():
    audio = load(sys.argv[1])
    with open(sys.argv[2]) as source:
        marks = json.load(source)
    beds, gestures = {}, {}
    for mark in marks:
        a = int(mark['from']) * RATE // FPS
        b = int(mark['to']) * RATE // FPS
        part = audio[a:b]
        bands, wide = windows(part)
        if mark['kind'] == 'bed':
            beds[mark['name']] = (np.maximum(bands.mean(0), 10 ** (FLOOR_DB / 10)),
                                  (part ** 2).mean())
            continue
        key = (mark['name'], int(mark['mass']))
        gestures.setdefault(key, []).append(
            (bands.max(0), wide.max(), np.abs(part).max()))
    rows = []
    for (name, mass), takes in gestures.items():
        band = np.median([t[0] for t in takes], 0)
        row = {
            'name': name, 'mass': mass,
            'loud': float(db(np.median([t[1] for t in takes]))),
            'peak': float(20 * np.log10(max(max(t[2] for t in takes), 1e-9))),
        }
        for bed, (level, _) in beds.items():
            gap = db(band) - db(level)
            best = int(np.argmax(gap))
            row[bed] = [round(float(gap[best]), 1), NAMES[best]]
        rows.append(row)
    print('backgrounds, dBFS rms: ' + ', '.join(
        '%s %.1f' % (bed, db(power)) for bed, (_, power) in beds.items()))
    print('%-16s %4s %6s %6s' % ('gesture', 'kg', 'peak', '125ms') +
          ''.join(' %14s' % bed for bed in beds))
    for row in rows:
        line = '%-16s %4d %6.1f %6.1f' % (row['name'], row['mass'], row['peak'], row['loud'])
        line += ''.join(' %6.1f @%5d ' % tuple(row[bed]) for bed in beds)
        print(line)
    if '--json' in sys.argv:
        with open(sys.argv[sys.argv.index('--json') + 1], 'w') as out:
            json.dump(rows, out, indent=1)


main()
