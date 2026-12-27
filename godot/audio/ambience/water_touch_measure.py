"""Mélange hors ligne et mesure des corps dans l'eau (voir `water_touch_proof.gd`, `docs/son/eau-touchee.md`).

    python water_touch_measure.py check <dossier du relevé>                PASS ou FAIL par règle
    python water_touch_measure.py extract <dossier du relevé> <sortie.mp3>  l'extrait, au niveau du jeu

Le mélange est celui de `voice/herd_steps_measure.py`. numpy, scipy et ffmpeg requis.
"""

import os
import subprocess
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "voice"))
import herd_steps_measure as mixer  # noqa: E402


def level(tap, name, tags, seconds=None):
    """Niveau médian (dBFS, 125 ms) des coups d'une prise, et le signal entier."""
    parts, x = mixer.events(tap, name, tags)
    return float(np.median([mixer.loudest(p) for p in parts])), x


def peak(x):
    return float(mixer.db(np.abs(x).max()))


def over(tap, name, tags, bed):
    """Émergence médiane des coups, la bande de la médiane, le signal."""
    parts, x = mixer.events(tap, name, tags)
    gaps = [mixer.emergence(p, bed) for p in parts]
    gaps.sort()
    return gaps[len(gaps) // 2] + (x,)


def check(tap):
    out = mixer.Report()
    beds = {}
    for name, tag in (("bed", "bed"), ("bed_shore", "shore")):
        if tap.has(name):
            mark = tap.mark(name)
            x = tap.mix(int(mark["from"]), int(mark["to"]), [tag])
            beds[name] = mixer.thirds(x).mean(axis=0)
            print("%s : %.1f dBFS" % (name, mixer.rms(x)))
    if tap.has("enter_20_1.0"):
        for name, low, high, judged in (
            ("enter_20_0.2", 0, 0, False), ("enter_20_0.5", 0, 0, False),
            ("enter_20_1.0", 12, 20, True), ("enter_3_0.2", 0, 0, False),
            ("enter_3_1.0", 0, 0, False), ("enter_400_0.2", 0, 0, False),
            ("enter_400_1.0", 0, 0, False), ("leave_20_0.2", 6, 12, True),
            ("leave_20_0.4", 6, 12, True), ("leave_20_0.7", 6, 12, True),
            ("stroke_20_0.10", 0, 0, False), ("stroke_20_0.35", 4, 10, True),
            ("stroke_20_0.60", 4, 10, True), ("stroke_20_1.00", 4, 10, True),
        ):
            gap, hz, x = over(tap, name, ["own"], beds["bed_shore"])
            lake = over(tap, name, ["own"], beds["bed"])[0]
            sharp = mixer.share(x, 4000)
            out.add(5, name, f"{gap:+.1f} dB à {hz} Hz ({lake:+.1f} sur le lac), crête {peak(x):.1f} dBFS, "
                    f"{sharp:.1f} % au-dessus de 4 kHz", f"{low} à {high} dB" if judged else "",
                    low <= gap <= high if judged else None)
            out.add(5, "  crête et aigus", "", "-12 dBFS, 12 %", peak(x) <= -11.95 and sharp < 12)
        hard = level(tap, "enter_20_0.5", ["own"])[0]
        soft = level(tap, "leave_20_0.4", ["own"])[0]
        out.add(1, "sortie à 0,4 contre entrée à 0,5", f"{soft - hard:+.1f} dB", "plus douce", soft < hard)
        for small, big in (("enter_20_0.2", "enter_20_0.5"), ("enter_20_0.5", "enter_20_1.0"),
                           ("enter_3_1.0", "enter_20_1.0"), ("enter_20_1.0", "enter_400_1.0")):
            a, b = level(tap, small, ["own"])[0], level(tap, big, ["own"])[0]
            out.add(1, f"{big} contre {small}", f"{b - a:+.1f} dB", "plus fort", b > a)
    if tap.has("beast_5"):
        for beast, own in (("beast_5", "own_enter"), ("beast_stroke", "own_stroke")):
            a, b = level(tap, beast, ["herd"])[0], level(tap, own, ["own"])[0]
            out.add(2, f"bête à 5 m contre joueur, {beast}", f"{a - b:+.1f} dB", "0 au plus", a <= b)
        rows = []
        for metres in (5, 15, 35):
            db, x = level(tap, f"beast_{metres}", ["herd"])
            power, freqs = mixer.spectrum(x)
            rows.append((db, float((power * freqs).sum() / power.sum())))
        out.add(2, "5, 15 et 35 m", ", ".join(f"{d:.0f} dBFS centre {c:.0f} Hz" for d, c in rows),
                "plus faible et plus sourd",
                rows[0][0] > rows[1][0] > rows[2][0] and rows[0][1] > rows[1][1] > rows[2][1])
        for side, sign in (("left", 1), ("right", -1)):
            x = level(tap, side, ["herd"])[1]
            gap = mixer.rms(x[:, :1]) - mixer.rms(x[:, 1:])
            out.add(2, side, f"gauche - droite {gap:+.1f} dB", "3 dB au moins du bon côté", sign * gap > 3)
    if tap.has("herd_with"):
        mark = tap.mark("herd_with")
        x = tap.mix(int(mark["from"]), int(mark["to"]), ["herd"])
        held, long = tap.held, tap.squeezed
        out.add(3, "vingt bêtes de 90 kg à 10 m", f"{mixer.rms(x):.1f} dBFS, crête {peak(x):.1f}, limiteur "
                f"{held:.1f} dB au pire, {long:.0f} % du temps", "-12 dBFS, 10 % du temps",
                peak(x) <= -11.95 and long < 10)
        everything = tap.mix(int(mark["from"]), int(mark["to"]))
        out.add(3, "tout ensemble, joueur compris", f"crête {peak(everything):.1f} dBFS", "-6 au plus",
                peak(everything) <= -6)
    if tap.has("dry"):
        dry, a = level(tap, "dry", ["herd"])
        wet, b = level(tap, "under", ["herd"])
        out.add(4, "tête dessous contre dehors", f"{wet - dry:+.1f} dB, au-dessus de 1 kHz "
                f"{mixer.rms(mixer.band(b, 1000, 6000)) - mixer.rms(mixer.band(a, 1000, 6000)):+.1f} dB",
                "aigus : -12 dB au moins",
                mixer.rms(mixer.band(b, 1000, 6000)) < mixer.rms(mixer.band(a, 1000, 6000)) - 12)
    for name in [m["name"] for m in tap.marks if m["name"].startswith("dive_")]:
        mark = tap.mark(name)
        start = int(mark["from"])
        under = tap.mix(start + 60, start + 150, ["loop"])
        loop, floor = mixer.thirds(under).mean(axis=0), mixer.rms(under)
        x = tap.mix(start, start + 90, ["dive"])
        gap, hz = mixer.emergence(x, loop)
        gain = mixer.loudest(x) - floor
        new = "-19" not in name
        out.add("5b", name, f"125 ms à {gain:+.1f} dB de la boucle, {gap:+.1f} dB à {hz} Hz, crête "
                f"{peak(x):.1f} dBFS", "2 dB au moins, -12 dBFS" if new else "avant",
                gain >= 2 and peak(x) <= -11.95 if new else None)
    for name in ("twice_corps puis tête", "twice_tête puis corps, même image"):
        if tap.has(name):
            start = int(tap.mark(name)["from"])
            gain = mixer.loudest(tap.mix(start, start + 90, ["own", "dive"]))
            gain -= mixer.rms(tap.mix(start + 60, start + 110, ["loop"]))
            out.add(1, name, f"125 ms à {gain:+.1f} dB de la boucle", "au-dessus", gain > 0)
    if tap.has("bond_15_0"):
        big_falls(tap, out)
    bad = sum(row[4] is False for row in out.rows)
    print(f"WATER-TOUCH: {'FAIL' if bad else 'PASS'} {sum(row[4] is True for row in out.rows)} tenues, {bad} non tenues")
    return bad


def leading(x, floor=60):
    """Part (%) du tiers d'octave le plus fort, tranche de 43 ms par tranche, pondérée par l'énergie.

    Une bulle est une note de 30 ms : la part mesurée sur tout le son ne la voit pas. De l'eau
    réelle donne 13 à 26 %. Règle de tous les sons d'eau : 30 % au plus."""
    size, hop = 2048, 512
    frames = np.lib.stride_tricks.sliding_window_view(x.mean(axis=1), size)[::hop]
    power = np.abs(np.fft.rfft(frames * np.hanning(size), axis=1)) ** 2
    freqs = np.fft.rfftfreq(size, 1 / mixer.RATE)
    power, freqs = power[:, freqs >= floor], freqs[freqs >= floor]
    total = power.sum(axis=1)
    power, total = power[total > 1e-4 * total.max()], total[total > 1e-4 * total.max()]
    centres = np.geomspace(100, 6000, 90)
    best = [max(np.interp(centres * 2 ** (1 / 6), freqs, row) - np.interp(centres * 2 ** (-1 / 6), freqs, row))
            for row in np.cumsum(power, axis=1)]
    return float(100 * np.average(np.array(best) / total, weights=total))


def weighted(x):
    """Énergie pondérée A (dB) : ce que l'oreille retient d'un grave et d'une pluie."""
    power, f = np.abs(np.fft.rfft(x, axis=0)) ** 2, np.fft.rfftfreq(len(x), 1 / mixer.RATE)
    f = np.maximum(f, 1.0)
    gain = 1.2589 * 12194**2 * f**4 / ((f**2 + 20.6**2) * (f**2 + 12194**2)
                                       * np.sqrt((f**2 + 107.7**2) * (f**2 + 737.9**2)))
    return float(10 * np.log10((power.sum(axis=1) * gain**2).sum() / len(x) / mixer.RATE))


def slam_of(play):
    return play["name"].startswith("dive_in")


def fall(tap, name):
    """Un bond ou une chute : niveaux, durée au-dessus de -52 dBFS, part par tranche, claquement seul."""
    mark = tap.mark(name)
    first, last = int(mark["from"]), int(mark["to"])
    x = tap.mix(first, last, ["own"])
    held = tap.held
    power, freqs = mixer.spectrum(x)
    heard = np.flatnonzero(mixer.windows(x, 0.05) > 10**-5.2)
    # Le claquement : les 75 premières millisecondes de `dive_in`, à sa hauteur d'origine.
    pitch = next(p for p in tap.plays if slam_of(p) and first <= p["from"] < last)["curve"][0][2]
    till = int(max(0.075 / pitch, 0.06) * mixer.RATE)
    strike = x[:till]
    low, tones = mixer.spectrum(tap.mix(first, last, ["own"], choose=slam_of)[:till])
    short = 10 * np.log10(mixer.windows(x, 0.05).max())
    return {"block": 10 * np.log10(mixer.windows(x, 0.4).max()), "peak": peak(x), "held": held,
            "short": short, "strike": 10 * np.log10(mixer.windows(strike, 0.05, 0.005).max()),
            "slam": float((low * tones).sum() / low.sum()), "slice": leading(x), "ear": weighted(x),
            "seconds": (heard[-1] - heard[0]) * 0.0125 + 0.05,
            "centre": float((power * freqs).sum() / power.sum()), "sharp": mixer.share(x, 4000)}


def tone(x):
    """Part (%) du tiers d'octave le plus fort, et la bande qui porte 80 % de l'énergie (Hz, octaves)."""
    power = (np.abs(np.fft.rfft(x, 1 << 18, axis=0)) ** 2).sum(axis=1)
    freqs = np.fft.rfftfreq(1 << 18, 1 / mixer.RATE)
    total = np.cumsum(power) / power.sum()
    centres = np.geomspace(25, 6000, 400)
    best = max(np.interp(c * 2 ** (1 / 6), freqs, total) - np.interp(c * 2 ** (-1 / 6), freqs, total)
               for c in centres)
    low, high = (freqs[np.searchsorted(total, part)] for part in (0.1, 0.9))
    return 100 * best, low, high, float(np.log2(high / low))


def layers(tap, out, mass, draw):
    """Le choc et la pluie ne sont pas des notes ; la cavité a le droit d'en être une."""
    mark = tap.mark(f"chute_{mass}_{draw}")
    first, last = int(mark["from"]), int(mark["to"])
    turn = first + round(mark["rain"] * tap.fps)
    rain = lambda play: play["name"] == "downpour"
    parts = {
        "choc": tap.mix(first, turn, ["own"], choose=lambda play: rain(play) or slam_of(play)),
        "cavité": tap.mix(first, last, ["own"], choose=lambda play: play["name"].startswith("boue")),
        "pluie": tap.mix(turn, last, ["own"], choose=rain),
    }
    for name, x in parts.items():
        best, low, high, wide = tone(x)
        free = name == "cavité"
        out.add("G", f"{name}, {mass} kg, tirage {draw}",
                f"{best:.0f} % dans un tiers d'octave ; 80 % de {low:.0f} à {high:.0f} Hz, {wide:.1f} octaves",
                "" if free else "40 % au plus, 1,5 octave au moins",
                None if free else best <= 40 and wide >= 1.5)


def foam(tap, out, mass):
    """La mousse, après la dernière goutte : faible, large, sans une bulle."""
    mark = tap.mark(f"chute_{mass}_0")
    first, last = int(mark["from"]), int(mark["to"])
    turn, end = first + round(mark["rain"] * tap.fps), first + round(mark["end"] * tap.fps)
    rain, late = tap.mix(turn, end, ["own"]), tap.mix(end, min(end + 42, last), ["own"])
    gap, best = mixer.loudest(late) - mixer.loudest(rain), leading(late)
    out.add("G", "  la mousse", f"{gap:.0f} dB contre la pluie, {best:.0f} % par tranche",
            "-15 à -21 dB, 30 %", -21 <= gap <= -15 and best <= 30)


def big_falls(tap, out):
    """Le bond d'un mètre contre les chutes de cinq et de quinze ; les trois variantes du choc."""
    every = []
    for mass in (15, 80, 230):
        rows = {}
        for name in ("bond", "chute5", "chute"):
            takes = [fall(tap, f"{name}_{mass}_{i}") for i in range(3)]
            row = rows[name] = {k: sum(t[k] for t in takes) / 3 for k in takes[0]}
            row["top"], row["worst"] = max(t["peak"] for t in takes), max(t["slice"] for t in takes)
            row["pull"] = max(t["held"] for t in takes)
            mark = tap.mark(f"{name}_{mass}_0")
            big = mark["force"] > 1.05
            out.add("G", f"{mass} kg, {name}, force {mark['force']:.2f}",
                    f"{row['block']:.1f} dBFS (400 ms), {row['short']:.1f} (50 ms), claquement {row['strike']:.1f}, "
                    f"{row['ear']:.1f} dB(A), {row['seconds']:.2f} s, centre {row['centre']:.0f} Hz, choc seul "
                    f"{row['slam']:.0f}, crête {row['top']:.1f}, limiteur {row['held']:.1f} ({row['pull']:.1f} au pire)",
                    "-12 dBFS, limiteur 3,5 au pire", row["top"] <= -11.95 and row["pull"] <= 3.5)
            out.add("G", "  tiers d'octave le plus fort, par tranche", f"{row['slice']:.0f} % ({row['worst']:.0f} au pire)",
                    "30 % au plus" if big else "", row["worst"] <= 30.5 if big else None)
            if name == "chute":
                foam(tap, out, mass)
        small, tall = rows["bond"], rows["chute"]
        every.append(small)
        gap = min(tall["short"] - small["short"], tall["block"] - small["block"])
        out.add("G", f"{mass} kg : la chute de 15 m contre le bond",
                f"50 ms {tall['short'] - small['short']:+.1f} dB, claquement {tall['strike'] - small['strike']:+.1f}, 400 ms "
                f"{tall['block'] - small['block']:+.1f}, {tall['ear'] - small['ear']:+.1f} dB(A), {tall['seconds'] - small['seconds']:+.2f} s",
                "plus longue, choc plus grave, " + ("plus fort" if mass == 15 else "+2 dB sur 50 et 400 ms"),
                gap >= (0.0 if mass == 15 else 1.95) and tall["slam"] < small["slam"] and tall["seconds"] > small["seconds"])
        for draw in range(3):
            layers(tap, out, mass, draw)
    for what, key in (("50 ms", "short"), ("400 ms", "block")):
        steps = [row[key] for row in every]
        out.add("G", f"bonds de 15, 80 et 230 kg, {what}", ", ".join(f"{step:.1f}" for step in steps),
                "du plus faible au plus fort", steps == sorted(steps))


def extract(tap, path):
    big_one = tap.has("extrait_chute")
    mark = tap.mark("extrait_chute" if big_one else "extrait")
    x = tap.mix(int(mark["from"]), int(mark["to"]))
    edge = int(0.3 * mixer.RATE)
    x[:edge] *= np.linspace(0, 1, edge)[:, None]
    x[-edge:] *= np.linspace(1, 0, edge)[:, None]
    draft = path + ".wav"
    with wave.open(draft, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(mixer.RATE)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", draft, "-b:a", "192k", path], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", draft, "-lavfi",
                    "showspectrumpic=s=1600x500:legend=1:stop=8000:scale=log", path[:-4] + ".png"], check=True)
    os.remove(draft)
    print(f"{path} : {len(x) / mixer.RATE:.1f} s, crête {peak(x):.1f} dBFS")
    names = ["petite_entree", "grosse_chute", "nage_et_sortie", "troupeau"]
    if big_one:
        names = [f"{name}_{mass}_0" for mass in (15, 80, 230) for name in ("bond", "chute5", "chute")]
    for name in names:
        part = tap.mark(name)
        a, b = int(part["from"]), int(part["to"])
        own = tap.mix(a, b, ["own", "herd"])
        print(f"  {name} : à {(a - int(mark['from'])) / tap.fps:.1f} s, eau {mixer.loudest(own):.1f} dBFS "
              f"(125 ms), tout {mixer.rms(tap.mix(a, b)):.1f} dBFS, crête {peak(tap.mix(a, b)):.1f}")


if __name__ == "__main__":
    sound = mixer.Tap(sys.argv[2])
    sys.exit(1 if sys.argv[1] == "check" and check(sound) else 0) if sys.argv[1] == "check" else extract(sound, sys.argv[3])
