# Usage: python godot/audio/ambience/steps_measure.py "<folder>/*.wav"
# One line per WAV: peak, RMS, energy above 4 and 8 kHz, spectral centroid, attacks, loud samples.
import glob
import os
import sys
import wave

import numpy as np


def decibels(value):
    return 20 * np.log10(max(value, 1e-9))


def measure(path):
    with wave.open(path) as source:
        frames = source.getnframes()
        rate = source.getframerate()
        channels = source.getnchannels()
        width = source.getsampwidth()
        raw = source.readframes(frames)
    if width == 2:
        x = np.frombuffer(raw, '<i2').astype(float) / 32768
    else:
        x = np.frombuffer(raw, '<i4').astype(float) / 2**31
    x = x.reshape(-1, channels).mean(1)

    peak = decibels(np.abs(x).max())
    rms = decibels(np.sqrt((x**2).mean()))

    power = np.abs(np.fft.rfft(x))**2
    freqs = np.fft.rfftfreq(len(x), 1 / rate)
    total = power.sum() or 1
    above_4k = power[freqs > 4000].sum() / total * 100
    above_8k = power[freqs > 8000].sum() / total * 100
    centroid = (power * freqs).sum() / total

    # Attacks: 10 ms windows carrying more than 4 times the energy of the previous one.
    window = rate // 100
    whole = len(x) // window * window
    energy = (x[:whole].reshape(-1, window)**2).mean(1)
    attacks = int(((energy[1:] > 4 * energy[:-1]) & (energy[1:] > 1e-6)).sum())
    loud = int((np.abs(x) > 0.85).sum())

    print(
        f"{os.path.basename(path):22s} crete {peak:6.1f} dBFS  rms {rms:6.1f}"
        f"  >4k {above_4k:5.1f} %  >8k {above_8k:5.1f} %  centroide {centroid:6.0f} Hz"
        f"  attaques {attacks:3d}  ech>0.85 {loud}"
    )


def main():
    if len(sys.argv) != 2:
        sys.exit('usage: python steps_measure.py "<folder>/*.wav" (quote the pattern)')
    paths = sorted(glob.glob(sys.argv[1]))
    if not paths:
        sys.exit(f"steps_measure: no file matches {sys.argv[1]!r}")
    for path in paths:
        measure(path)


if __name__ == "__main__":
    main()
