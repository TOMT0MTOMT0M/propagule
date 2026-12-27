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


def fall(tap, name):
    """Un bond ou une chute : niveaux, durée au-dessus de -52 dBFS, centre du spectre."""
    mark = tap.mark(name)
    x = tap.mix(int(mark["from"]), int(mark["to"]), ["own"])
    power, freqs = mixer.spectrum(x)
    heard = np.flatnonzero(mixer.windows(x, 0.05) > 10**-5.2)
    held = tap.held
    low, tones = mixer.spectrum(tap.mix(int(mark["from"]), int(mark["to"]), ["own"],
                                        choose=lambda play: play["name"].startswith("dive_in")))
    return {"block": 10 * np.log10(mixer.windows(x, 0.4).max()), "peak": peak(x), "held": held,
            "slam": float((low * tones).sum() / low.sum()),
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
    rain, slam = (lambda play: play["name"] == "downpour"), (lambda play: play["name"].startswith("dive_in"))
    parts = {
        "choc": tap.mix(first, turn, ["own"], choose=lambda play: rain(play) or slam(play)),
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


def big_falls(tap, out):
    """Le bond d'un mètre contre la chute de quinze ; moyenne de deux tirages."""
    for mass in (15, 80, 230):
        for draw in (0, 1):
            layers(tap, out, mass, draw)
        pair = []
        for name in ("bond", "chute"):
            takes = [fall(tap, f"{name}_{mass}_{i}") for i in (0, 1)]
            pair.append({k: sum(t[k] for t in takes) / 2 for k in takes[0]})
            pair[-1]["top"] = max(t["peak"] for t in takes)
        small, tall = pair
        out.add("G", f"{mass} kg : bond, puis chute de 15 m",
                ", ".join(f"{t['block']:.1f} dBFS (400 ms), crête {t['top']:.1f}, {t['seconds']:.2f} s, "
                          f"centre {t['centre']:.0f} Hz, choc seul {t['slam']:.0f}, limiteur {t['held']:.1f} dB" for t in pair)
                + f" ; écart {tall['block'] - small['block']:+.1f} dB, "
                f"{tall['seconds'] - small['seconds']:+.2f} s, x{tall['centre'] / small['centre']:.2f}",
                "plus fort, plus long, choc plus grave, crête -12",
                tall["block"] > small["block"] and tall["seconds"] > small["seconds"]
                and tall["slam"] < small["slam"] and tall["top"] <= -11.95 and tall["sharp"] < 12)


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
        names = [f"{name}_{mass}_0" for mass in (15, 80, 230) for name in ("bond", "chute")]
    for name in names:
        part = tap.mark(name)
        a, b = int(part["from"]), int(part["to"])
        own = tap.mix(a, b, ["own", "herd"])
        print(f"  {name} : à {(a - int(mark['from'])) / tap.fps:.1f} s, eau {mixer.loudest(own):.1f} dBFS "
              f"(125 ms), tout {mixer.rms(tap.mix(a, b)):.1f} dBFS, crête {peak(tap.mix(a, b)):.1f}")


if __name__ == "__main__":
    sound = mixer.Tap(sys.argv[2])
    sys.exit(1 if sys.argv[1] == "check" and check(sound) else 0) if sys.argv[1] == "check" else extract(sound, sys.argv[3])
