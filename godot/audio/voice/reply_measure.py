"""Mesure des réponses d'une bête (voir `reply_proof.gd` et docs/son/voix-des-troupeaux.md).

    python reply_measure.py <dossier des WAV> [<extrait.mp3>]

numpy, scipy et ffmpeg requis. L'extrait est au niveau du jeu, à 6 m de la bête.
"""

import collections
import glob
import os
import subprocess
import sys

import numpy as np
from scipy.ndimage import uniform_filter1d

from herd_measure import attack_ms, count_hits, db, lufs, read, spectrum

MOODS = ["craintive", "calme", "vive", "rude"]
KINDS = ["hurt", "reopened", "struggle", "huff", "death", "charge", "yield", "waver"]
# Les instants de `SCENE` (`reply_proof.gd`).
SCENE = [
    (1.5, "mordue (rude)"), (3.0, "se débat"), (4.5, "plaie rouverte"), (6.5, "meurt"),
    (8.6, "trop forte, un souffle"), (10.0, "hésite"), (12.0, "cède (calme)"), (13.6, "annonce sa charge (rude)"),
    (16.6, "mordue (craintive)"), (18.0, "mordue (calme)"), (19.4, "mordue (vive)"),
    (20.8, "cède (craintive)"), (22.2, "cède (vive)"),
    (23.8, "mordue, puis gronde (rude)"), (26.4, "trop forte, puis gronde (vive)"),
]


def pitch(x, rate):
    """Fondamentale (Hz) : la note dont les harmoniques portent le plus et les demi-harmoniques le
    moins, médiane des tranches fortes. Juste deux fois sur trois seulement : elle sert à distinguer
    des tempéraments, elle ne se lit pas."""
    size, found = int(0.06 * rate), []
    notes = 2 ** np.arange(np.log2(55), np.log2(1300), 1 / 36)
    ranks, step = np.arange(8), rate / 16384
    for start in range(0, max(len(x) - size, 1), size // 4):
        part = x[start : start + size]
        if np.sqrt((part**2).mean()) < 0.4 * np.sqrt((x**2).mean()):
            continue
        seen = np.sqrt(np.abs(np.fft.rfft(part * np.hanning(len(part)), 16384)))
        seen = np.maximum(seen - uniform_filter1d(seen, 121), 0)
        at = lambda shift: np.interp(notes[:, None] * (ranks + shift) / step, np.arange(len(seen)), seen)
        found.append(notes[np.argmax(((at(1) - 0.6 * at(0.5)) * 0.86**ranks).sum(1))])
    return float(np.median(found)) if found else 0.0


def periodic(x, rate):
    """Part périodique, tranche par tranche de 40 ms : la mesure du juge (0 : souffle, 1 : note)."""
    size, found = int(0.04 * rate), []
    win = np.hanning(size)
    own = np.fft.irfft(np.abs(np.fft.rfft(win, 2 * size)) ** 2)[:size]
    for start in range(0, len(x) - size, int(0.005 * rate)):
        part = x[start : start + size]
        corr = np.fft.irfft(np.abs(np.fft.rfft((part - part.mean()) * win, 2 * size)) ** 2)[:size]
        corr = corr / (corr[0] + 1e-12) / (own / own[0] + 1e-3)
        found.append(corr[int(rate / 1300) : size // 2 + 145].max())
    return np.array(found)


def harmonics(x, rate):
    """2e harmonique moins fondamentale (dB), médiane des tranches qui ont une note ; sinon None."""
    size, out = 2048, []
    freqs = np.fft.rfftfreq(16384, 1.0 / rate)
    for start in range(0, len(x) - size, size // 4):
        part = x[start : start + size] - x[start : start + size].mean()
        if np.sqrt((part**2).mean()) < 0.4 * np.sqrt((x**2).mean()):
            continue
        corr = np.fft.irfft(np.abs(np.fft.rfft(part, 8192)) ** 2)[: rate // 45]
        corr *= size / (size - np.arange(len(corr))) / corr[0]
        below = np.flatnonzero(corr < 0.3)
        low = max(below[0] if len(below) else len(corr), rate // 1300)
        if low >= len(corr) - 2 or corr[low:].max() < 0.45:
            continue
        near = 0.88 * corr[low:].max()
        mid = corr[low + 1 : -1]
        tops = low + 1 + np.flatnonzero((mid > near) & (mid >= corr[low:-2]) & (mid >= corr[low + 2 :]))
        note = rate / (tops[0] if len(tops) else low + int(np.argmax(corr[low:])))
        power = np.abs(np.fft.rfft(part * np.hanning(size), 16384)) ** 2
        first, second = [power[(freqs > k * note * 0.93) & (freqs < k * note * 1.07)].max() for k in (1, 2)]
        out.append(db(np.sqrt(second / first)))
    return float(np.median(out)) if out else None


def span(power, freqs):
    """Largeur (octaves) de la bande la plus étroite qui tient 80 % de l'énergie."""
    keep = freqs > 40
    share, freqs = np.cumsum(power[keep]) / power[keep].sum(), freqs[keep]
    ends = np.searchsorted(share, np.r_[0, share[:-1]] + 0.8)
    good = ends < len(freqs)
    return float(np.log2(freqs[ends[good]] / freqs[good]).min())


def onsets(x, rate):
    """Débuts (s) des coups séparés."""
    env = envelope(x, rate, 0.01)
    top = env.max()
    on, found = False, []
    for n, v in zip(range(0, len(env), 32), env[::32]):
        if not on and v > 0.25 * top:
            on = True
            found.append(n / rate)
        elif on and v < 0.1 * top:
            on = False
    return found


def tonality(x, rate):
    """Part périodique du son (0 : souffle, 1 : note pure), médiane des tranches fortes."""
    size, found = 1470, []
    for start in range(0, len(x) - size, size // 4):
        part = x[start : start + size] - x[start : start + size].mean()
        if np.sqrt((part**2).mean()) < 0.3 * np.sqrt((x**2).mean()):
            continue
        corr = np.fft.irfft(np.abs(np.fft.rfft(part, 4096)) ** 2)
        corr = corr[: rate // 40] / (corr[0] + 1e-12)
        corr *= size / (size - np.arange(len(corr)))
        found.append(corr[rate // 1500 :][np.argmax(corr[rate // 1500 :] < 0.3) :].max())
    return float(np.median(found)) if found else 0.0


def flatness(power, freqs):
    """Platitude de 150 à 1 500 Hz : près de 1 pour de l'air, près de 0 pour une voix."""
    inner = power[(freqs > 150) & (freqs < 1500)] + 1e-20
    return float(np.exp(np.log(inner).mean()) / inner.mean())


def envelope(x, rate, seconds):
    win = int(rate * seconds)
    return np.sqrt(np.maximum(uniform_filter1d(x**2, win, mode="constant"), 0) + 1e-12)


def beating(x, rate):
    """Force (0 à 1) du battement de l'enveloppe entre 15 et 80 Hz."""
    env = envelope(x, rate, 0.004)
    slow = envelope(x, rate, 0.08)
    core = slow > 0.4 * slow.max()
    return float(np.std((env / slow)[core]))


def measure(path):
    x, rate = read(path)
    power, freqs = spectrum(x, rate)
    total = power.sum() + 1e-20
    env = envelope(x, rate, 0.01)
    # Durée utile : au-dessus du dixième de la crête d'enveloppe.
    loud = np.flatnonzero(env > 0.1 * env.max())
    steps = np.abs(np.diff(x, prepend=0.0, append=0.0))
    voice = periodic(x[loud[0] : loud[-1]], rate)
    heard = power[(freqs > 70) & (freqs < 9000)].sum() + 1e-20
    return {
        "f0": pitch(x, rate),
        "hits": count_hits(x, rate),
        "flat": flatness(power, freqs),
        "tone": tonality(x, rate),
        "second": harmonics(x, rate),
        "span": span(power, freqs),
        "onsets": onsets(x, rate),
        "beat": beating(x, rate),
        "dur": (loud[-1] - loud[0]) / rate,
        "len": len(x) / rate,
        "lufs": lufs(x, rate),
        "crest": db(np.abs(x).max()),
        "centroid": float((power * freqs).sum() / total),
        "body": 100 * power[(freqs >= 120) & (freqs <= 800)].sum() / total,
        "above1k": 100 * power[(freqs >= 1000) & (freqs < 9000)].sum() / heard,
        "voice": float(np.median(voice)),
        "voice_end": float(np.median(voice[len(voice) // 2 :])),
        "hi": 100 * power[freqs > 4000].sum() / total,
        "attack": attack_ms(x, rate),
        # Un clic : un saut d'un échantillon à l'autre au début ou à la fin.
        "edge": max(steps[0], steps[-1], abs(x[0]), abs(x[-1])),
    }


def table(found, title, keys):
    print(f"\n{title}\n")
    print("| | " + " | ".join(keys) + " |")
    print("|---" * (len(keys) + 1) + "|")


def main():
    folder = sys.argv[1]
    found = {}
    for path in sorted(glob.glob(os.path.join(folder, "*_*.wav"))):
        mass, own, mood, kind, i = os.path.basename(path)[:-4].split("_")
        found[(int(mass), int(own), mood, kind, int(i))] = measure(path)
    main_ = {k: m for k, m in found.items() if k[1] == k[0] and k[2] in MOODS}

    def mean(key, **want):
        names = ["mass", "own", "mood", "kind", "i"]
        rows = [m[key] for k, m in main_.items() if all(k[names.index(n)] == v for n, v in want.items())]
        return float(np.mean(rows)) if rows else float("nan")

    keys = ["lufs", "crest", "dur", "hits", "flat", "tone", "beat", "centroid", "body", "above1k", "hi", "attack"]
    table(found, "Par réponse (moyenne, quatre masses, tous tempéraments)", keys)
    for kind in KINDS:
        print(f"| {kind} | " + " | ".join(f"{mean(k, kind=kind):.2f}" for k in keys) + " |")
    table(found, "Par tempérament (moyenne des quatre masses)", keys)
    for kind in ["hurt", "reopened", "struggle", "death", "yield", "waver"]:
        for mood in MOODS:
            if not np.isnan(mean("lufs", kind=kind, mood=mood)):
                print(f"| {kind} {mood} | " + " | ".join(f"{mean(k, kind=kind, mood=mood):.2f}" for k in keys) + " |")
    table(found, "Par masse : cri de douleur, souffle", ["centre hurt", "120-800 hurt", "centre huff", "120-800 huff"])
    for mass in [4, 18, 60, 230]:
        row = [mean(k, mass=mass, kind=n) for n, k in [("hurt", "centroid"), ("hurt", "body"), ("huff", "centroid"), ("huff", "body")]]
        print(f"| {mass} kg | " + " | ".join(f"{v:.0f}" for v in row) + " |")

    print("\nLes trois issues qui ne doivent pas se confondre (pire cas, même masse et même tempérament) :")
    ok = True
    for low, high in [("huff", "struggle"), ("struggle", "hurt"), ("huff", "hurt"), ("reopened", "hurt")]:
        gaps = collections.defaultdict(list)
        for mass in [4, 18, 60, 230]:
            for mood in MOODS:
                a, b = [{k: mean(k, mass=mass, mood=mood, kind=n) for k in keys} for n in (low, high)]
                if np.isnan(a["lufs"]):
                    continue
                gaps["volume dB"].append(b["lufs"] - a["lufs"])
                gaps["coups"].append(b["hits"] - a["hits"])
                gaps["platitude (rapport)"].append(b["flat"] / a["flat"])
                gaps["centre (rapport)"].append(b["centroid"] / a["centroid"])
                gaps["durée s"].append(b["dur"] - a["dur"])
        print(f"  {low} -> {high} : " + ", ".join(f"{k} {min(v):.2f} à {max(v):.2f}" for k, v in gaps.items()))

    # La charge : quand elle culmine, quand elle se tait.
    peaks, ends, climbs, early = [], [], [], []
    for (mass, own, mood, kind, i) in main_:
        if kind != "charge":
            continue
        x, rate = read(os.path.join(folder, f"{mass}_{own}_{mood}_{kind}_{i}.wav"))
        env = envelope(x, rate, 0.1)
        peaks.append(np.argmax(env) / rate)
        ends.append(np.flatnonzero(np.abs(x) > 0.03 * np.abs(x).max())[-1] / rate)
        early.append(db(np.sqrt((x[: rate // 2] ** 2).mean())) - db(env.max()))
        climbs.append(db(env.max()) - db(env[int(0.2 * rate)]))
    print(f"\nCharge : sommet {min(peaks):.2f} à {max(peaks):.2f} s, silence à {min(ends):.2f}-{max(ends):.2f} s,"
          f" montée de {min(climbs):.0f} à {max(climbs):.0f} dB depuis 0,2 s,"
          f" première demi-seconde {np.mean(early):.0f} dB sous le sommet")
    ok = ok and min(peaks) > 1.2 and max(ends) < 1.6

    # Une voix n'est pas une sinusoïde, et deux cris ne se ressemblent pas.
    print("\nHarmoniques (toutes les prises), et écart type des longueurs d'une prise à l'autre :")
    for kind in KINDS:
        rows = [m for k, m in found.items() if k[2] in MOODS and k[3] == kind]
        second = [m["second"] for m in rows if m["second"] is not None]
        spans = [m["span"] for m in rows]
        takes = collections.defaultdict(list)
        for k, m in main_.items():
            if k[3] == kind:
                takes[k[:3]].append(m)
        vary = [100 * np.std([m["dur"] for m in v], ddof=1) / np.mean([m["dur"] for m in v]) for v in takes.values()]
        line = f"  {kind} : 80 % de l'énergie sur {np.median(spans):.2f} octave (pire {min(spans):.2f})"
        if kind != "huff":
            line += f", 2e harmonique {np.median(second):.1f} dB (pire {min(second):.1f}, {sum(v < -10 for v in second)} sous -10 sur {len(second)})"
            # La mort en est dispensée (le juge) : tenue et harmonique, c'est un gémissement d'homme.
            ok = ok and (kind == "death" or np.mean([v < -10 for v in second]) < 0.02)
        line += f", durée {min(vary):.0f} à {max(vary):.0f} % (médiane {np.median(vary):.0f})"
        if kind == "struggle":
            gaps = [[np.mean(np.diff(m["onsets"])) for m in v if len(m["onsets"]) > 1] for v in takes.values()]
            line += f", intervalles {np.median([100 * np.std(g, ddof=1) / np.mean(g) for g in gaps]):.0f} %"
        print(line)
        ok = ok and min(spans) >= 0.8

    # La mort : l'air finit sans la voix. La douleur : claire. L'hésitation monte, la retraite non.
    last = [m for k, m in main_.items() if k[3] == "death"]
    print(f"\nMeurt : part périodique {np.median([m['voice'] for m in last]):.2f} (pire {max(m['voice'] for m in last):.2f}),"
          f" seconde moitié {np.median([m['voice_end'] for m in last]):.2f} (pire {max(m['voice_end'] for m in last):.2f})")
    # De l'air seul, dans cette bande, donne déjà 0,25 à 0,32 à cette mesure : 0,2 ne s'atteint pas.
    ok = ok and np.median([m["voice"] for m in last]) <= 0.35 and np.median([m["voice_end"] for m in last]) <= 0.33
    hurt = [m["above1k"] for k, m in main_.items() if k[3] == "hurt"]
    print(f"Blessée : {np.median(hurt):.0f} % de l'énergie au-dessus de 1 kHz ({min(hurt):.0f} à {max(hurt):.0f})")
    ok = ok and np.median(hurt) >= 40

    # D'autres espèces : retrouve-t-on le tempérament sans connaître l'espèce ?
    for kind in ["hurt", "yield"]:
        rows = [(k[1], k[2], m) for k, m in found.items() if k[1] >= 900 and k[3] == kind]
        feats = np.array([[np.log2(max(m["f0"], 30)), m["tone"], m["beat"], np.log2(m["dur"]), np.log2(m["centroid"])] for _, _, m in rows])
        feats = (feats - feats.mean(0)) / feats.std(0)
        owns, moods = np.array([r[0] for r in rows]), np.array([r[1] for r in rows])
        right = collections.Counter()
        for i in range(len(rows)):
            others = owns != owns[i]
            near = min(MOODS, key=lambda s: np.linalg.norm(feats[i] - feats[others & (moods == s)].mean(0)))
            right[moods[i]] += near == moods[i]
        share = 100 * sum(right.values()) / len(rows)
        print(f"Tempérament retrouvé sur une espèce jamais vue ({kind}, hasard 25 %) : {share:.0f} %  {dict(right)} sur 8")

    every = list(main_.values())
    print(f"\n{len(every)} réponses. Pire : crête {max(m['crest'] for m in every):.1f} dBFS, > 4 kHz {max(m['hi'] for m in every):.2f} %,"
          f" 120-800 Hz {min(m['body'] for m in every):.0f} %, bord {max(m['edge'] for m in every):.4f},"
          f" montée {min(m['attack'] for m in every):.1f} ms")
    ok = ok and max(m["crest"] for m in every) < -6 and max(m["edge"] for m in every) < 0.002
    ok = ok and max(m["hi"] for m in every) < 5 and all(
        # La douleur est claire et la mort est de l'air : moins de corps que les autres.
        m["body"] >= (25 if k[3] in ("hurt", "death") else 35) for k, m in main_.items()
    )
    print(f"\nREPLY-MEASURE: {'PASS' if ok else 'FAIL'}")

    if len(sys.argv) > 2:
        extract(folder, sys.argv[2])


def extract(folder, target):
    """La scène enregistrée au maître (`--only=scene`) : les réponses dans le son d'une prairie."""
    raw = os.path.join(folder, "scene.wav")
    run = ["ffmpeg", "-v", "error", "-y", "-i", raw]
    subprocess.run(run + ["-q:a", "3", target], check=True)
    subprocess.run(run + ["-lavfi", "showspectrumpic=s=1800x500:fscale=log:drange=80", target[:-4] + ".png"], check=True)
    x, rate = read(raw)
    calm = lufs(x[int(0.2 * rate) : int(1.3 * rate)], rate)
    print(f"\nExtrait : fond {calm:.1f} LUFS, crête {db(np.abs(x).max()):.1f} dBFS")
    for at, what in SCENE:
        print(f"  {at:4.1f} s  {what} : {lufs(x[int(at * rate) : int((at + 1.4) * rate)], rate) - calm:+.1f} dB sur le fond")


if __name__ == "__main__":
    main()
