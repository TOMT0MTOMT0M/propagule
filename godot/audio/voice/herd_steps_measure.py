"""Mélange hors ligne et mesure des pas des troupeaux (voir `herd_steps_proof.gd`, spec 024, lot 3).

    python herd_steps_measure.py check <dossier du relevé> [--only=a,b]   PASS ou FAIL par règle
    python herd_steps_measure.py extract <dossier du relevé> <sortie.mp3>  l'extrait et son spectre
    python herd_steps_measure.py engine <dossier du relevé>   le mélange d'ici contre celui du moteur

Le relevé dit ce que joue chaque lecteur et ce que règle chaque bus, image par image. Ce fichier
refait la chaîne du moteur : lecture interpolée, volume, passe-bas, côté, limiteur, envois.
numpy, scipy et ffmpeg requis.
"""

import json
import os
import subprocess
import sys
import wave

import numpy as np
from scipy.signal import lfilter

RATE = 48000
THIRDS = 1000.0 * 2.0 ** (np.arange(-14, 10) / 3.0)


def db(x):
    return 20 * np.log10(np.maximum(x, 1e-9))


def read(path):
    with wave.open(path) as w:
        data = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
        return data.reshape(-1, w.getnchannels()).astype(float) / 32768.0, w.getframerate()


# --- Le moteur, refait ---


def low_pass(cutoff, q, high=False):
    """`AudioFilterSW::prepare_coefficients`, un étage."""
    omega = 2 * np.pi * min(max(cutoff, 1.0), RATE / 2 + 512) / RATE
    cos, alpha = np.cos(omega), np.sin(omega) / (2 * max(q, 1e-4))
    side = (1 + cos) / 2 if high else (1 - cos) / 2
    b = np.array([side, -(1 + cos) if high else 1 - cos, side])
    return b / (1 + alpha), np.array([1.0, -2 * cos / (1 + alpha), (1 - alpha) / (1 + alpha)])


def limit(x, ceiling_db, release):
    """Limiteur : gain tenu 2 ms avant la crête, relâché en `release` s. Rend aussi le retrait le plus
    fort (dB) et la part du temps (%) où il passe 1 dB."""
    ceiling = 10 ** (ceiling_db / 20)
    peak = np.abs(x).max(axis=1)
    if peak.max() <= ceiling:
        return x, 0.0, 0.0
    ahead = int(0.002 * RATE)
    padded = np.concatenate([peak, np.zeros(ahead)])
    need = np.lib.stride_tricks.sliding_window_view(padded, ahead + 1).max(axis=1)
    need = np.minimum(1.0, ceiling / np.maximum(need, 1e-12))
    gain, now, step = np.empty(len(need)), 1.0, 1.0 / (release * RATE)
    for i, goal in enumerate(need):
        now = min(goal, now + step * (1.0 - now + 0.05))
        gain[i] = now
    return x * gain[:, None], float(-db(gain.min())), 100 * float((gain < 0.891).mean())


class Tap:
    def __init__(self, folder):
        self.folder = folder
        with open(os.path.join(folder, "releve.json"), encoding="utf-8") as handle:
            data = json.load(handle)
        self.fps = int(data["fps"])
        self.block = RATE // self.fps
        self.plays, self.marks, self.heard = data["plays"], data["marks"], data["heard"]
        self.names = {int(s["number"]): s["name"] for s in data["streams"]}
        self.streams = {int(s["number"]): s for s in data["streams"]}
        self.changes = {}
        for frame, bus, state in data["changes"]:
            self.changes.setdefault(bus, []).append((int(frame), state))
        self.sounds = {}
        for play in self.plays:
            play["name"] = self.names.get(int(play["stream"]), "")
            play["from"], play["to"] = int(play["from"]), int(play["to"])
        self.held = 0.0
        self.squeezed = 0.0

    def mark(self, name):
        found = [m for m in self.marks if m["name"] == name]
        if not found:
            raise KeyError(name)
        return found[0]

    def has(self, name):
        return any(m["name"] == name for m in self.marks)

    def sound(self, number):
        if number not in self.sounds:
            data, rate = read(os.path.join(self.folder, "%d.wav" % number))
            stream = self.streams[number]
            loop = None
            if stream["loop"]:
                end = int(stream["end"]) or len(data)
                loop = (int(stream["begin"]), min(end, len(data)))
            self.sounds[number] = (data, rate, loop)
        return self.sounds[number]

    def curve(self, play, first, frames, column):
        """Valeur d'un lecteur à chaque image ; la première vaut depuis le départ."""
        rows = play["curve"]
        at = np.array([r[0] for r in rows])
        return np.array([r[column] for r in rows], float)[
            np.maximum(np.searchsorted(at, np.arange(first, first + frames), "right") - 1, 0)
        ]

    def render_play(self, play, start, stop):
        """Un lecteur entre deux images, avant son bus."""
        data, rate, loop = self.sound(int(play["stream"]))
        end = play["to"] if play["to"] >= 0 else stop
        first, last = play["from"], min(end, stop)
        frames = last - first
        if frames <= 0:
            return None
        gains = 10 ** (self.curve(play, first, frames + 1, 1) / 20)
        pitch = np.repeat(self.curve(play, first, frames, 2), self.block)
        spot = np.concatenate([[0.0], np.cumsum(pitch)[:-1]]) * rate / RATE
        spot += play.get("at", 0.0) * rate
        ramp = np.interp(np.arange(frames * self.block) / self.block, np.arange(frames + 1), gains)
        if loop and loop[1] > loop[0]:
            over = spot >= loop[1]
            spot[over] = loop[0] + np.mod(spot[over] - loop[0], loop[1] - loop[0])
        elif spot[-1] >= len(data) - 1:
            keep = int(np.searchsorted(spot, len(data) - 1))
            spot, ramp = spot[:keep], ramp[:keep]
        low = spot.astype(int)
        part = (spot - low)[:, None]
        out = data[low] * (1 - part) + data[np.minimum(low + 1, len(data) - 1)] * part
        if out.shape[1] == 1:
            out = np.repeat(out, 2, axis=1)
        out = out * ramp[:, None]
        # Coupé avant sa fin : le moteur l'éteint sur un tampon.
        if len(out) == frames * self.block and play["to"] >= 0:
            fade = min(256, len(out))
            out[-fade:] *= np.linspace(1, 0, fade)[:, None]
        begin = (first - start) * self.block
        if begin < 0:
            out, begin = out[-begin:], 0
        return (begin, out) if len(out) else None

    def bus_states(self, bus, start, stop):
        """[(première image, dernière, état)] sur la durée."""
        rows = self.changes[bus]
        runs, state = [], rows[0][1]
        for frame, fresh in rows:
            if frame <= start:
                state = fresh
        runs.append([start, state])
        for frame, fresh in rows:
            if start < frame < stop:
                runs.append([frame, fresh])
        return [
            (a, runs[i + 1][0] if i + 1 < len(runs) else stop, s) for i, (a, s) in enumerate(runs)
        ]

    def through(self, bus, x, start, stop, limiter):
        runs = self.bus_states(bus, start, stop)
        for number in range(len(runs[0][2]["effects"])):
            kind = runs[0][2]["effects"][number]["kind"]
            if not runs[0][2]["effects"][number]["on"]:
                continue
            if kind in ("LowPassFilter", "HighPassFilter"):
                memory = np.zeros((2, 2))
                out = np.empty_like(x)
                for a, b, state in runs:
                    effect = state["effects"][number]
                    top, bottom = low_pass(
                        effect["cutoff_hz"], effect["resonance"], kind == "HighPassFilter"
                    )
                    s = slice((a - start) * self.block, (b - start) * self.block)
                    out[s], memory = lfilter(top, bottom, x[s], axis=0, zi=memory)
                x = out
            elif kind == "Panner":
                out = np.empty_like(x)
                for a, b, state in runs:
                    pan = state["effects"][number]["pan"]
                    left, right = min(max(1 - pan, 0), 1), min(max(1 + pan, 0), 1)
                    s = slice((a - start) * self.block, (b - start) * self.block)
                    out[s, 0] = x[s, 0] * left + x[s, 1] * (1 - right)
                    out[s, 1] = x[s, 1] * right + x[s, 0] * (1 - left)
                x = out
            elif kind == "HardLimiter":
                if limiter:
                    effect = runs[0][2]["effects"][number]
                    x, held, long = limit(x, effect["ceiling_db"], effect.get("release", 0.1))
                    self.held = max(self.held, held)
                    self.squeezed = max(self.squeezed, long)
            elif kind == "Amplify":
                x = x * 10 ** (runs[0][2]["effects"][number]["volume_db"] / 20)
            elif kind != "Record" and np.abs(x).max() > 0:
                raise ValueError("%s : effet %s non refait" % (bus, kind))
        gains = [10 ** (s["db"] / 20) for _, _, s in runs]
        if len(gains) == 1:
            return x * gains[0], runs[0][2]["send"]
        at = np.concatenate([[(a - start) * self.block for a, _, _ in runs], [len(x)]])
        return (
            x * np.interp(np.arange(len(x)), at, gains + gains[-1:])[:, None],
            runs[0][2]["send"],
        )

    def mix(self, start, stop, tags=None, limiter=True, choose=None):
        """Le maître entre deux images, pour ces familles de lecteurs seulement."""
        size = (stop - start) * self.block
        self.held = self.squeezed = 0.0
        sums = {}
        for play in self.plays:
            if tags and play["tag"] not in tags or choose and not choose(play):
                continue
            if play["from"] >= stop or 0 <= play["to"] <= start:
                continue
            made = self.render_play(play, start, stop)
            if made is None:
                continue
            begin, out = made
            bus = sums.setdefault(play["bus"], np.zeros((size, 2)))
            bus[begin : begin + len(out)] += out
        # Le moteur va du dernier bus au premier : l'envoi va toujours vers un bus créé plus tôt,
        # sauf ceux qu'on a redirigés, qu'on suit ici par dépendance.
        while True:
            waiting = [b for b in sums if b != "Master"]
            if not waiting:
                break
            sends = {b: self.changes[b][0][1]["send"] for b in self.changes}

            def feeds(target):
                return any(self.reaches(b, target, sends) for b in waiting if b != target)

            bus = next(b for b in waiting if not feeds(b))
            out, _ = self.through(bus, sums.pop(bus), start, stop, limiter)
            send = self.bus_states(bus, start, stop)[-1][2]["send"]
            sums[send] = sums[send] + out if send in sums else out
        x = sums.get("Master", np.zeros((size, 2)))
        return self.through("Master", x, start, stop, limiter)[0]

    @staticmethod
    def reaches(bus, target, sends):
        while bus and bus != "Master":
            bus = sends.get(bus, "Master")
            if bus == target:
                return True
        return False


# --- Mesures ---


def windows(x, seconds=0.125, hop=0.0125):
    """Puissance moyenne de chaque fenêtre, voies moyennées."""
    size, step = int(seconds * RATE), int(hop * RATE)
    power = np.concatenate([[0.0], np.cumsum((x**2).mean(axis=1))])
    starts = np.arange(0, max(len(x) - size, 0) + 1, step)
    return (power[np.minimum(starts + size, len(x))] - power[starts]) / size


def loudest(x):
    return 10 * np.log10(windows(x).max() + 1e-12)


def rms(x):
    return 10 * np.log10((x**2).mean() + 1e-12)


def spectrum(x):
    size = 8192
    if len(x) < size:
        x = np.pad(x, ((0, size - len(x)), (0, 0)))
    window = np.hanning(size)[:, None]
    power = sum(
        (np.abs(np.fft.rfft(x[i : i + size] * window, axis=0)) ** 2).mean(axis=1)
        for i in range(0, len(x) - size + 1, size // 2)
    )
    count = len(range(0, len(x) - size + 1, size // 2))
    return power * 2 / (size * (window**2).sum() * count), np.fft.rfftfreq(size, 1 / RATE)


def share(x, above):
    power, freqs = spectrum(x)
    return 100 * power[freqs > above].sum() / max(power.sum(), 1e-20)


def band(x, low, high):
    """Le signal entre deux fréquences (24 dB par octave de chaque côté)."""
    for _ in range(2):
        x = lfilter(*low_pass(low, 0.7071, True), x, axis=0)
        x = lfilter(*low_pass(high, 0.7071), x, axis=0)
    return x


def thirds(x):
    """Puissance par tiers d'octave de la fenêtre de 125 ms la plus forte de chaque bande."""
    size, step = RATE // 8, RATE // 80
    window = np.hanning(size)[:, None]
    freqs = np.fft.rfftfreq(size, 1 / RATE)
    masks = [(freqs >= c / 2 ** (1 / 6)) & (freqs < c * 2 ** (1 / 6)) for c in THIRDS]
    rows = []
    for i in range(0, max(len(x) - size, 0) + 1, step):
        power = (np.abs(np.fft.rfft(x[i : i + size] * window, axis=0)) ** 2).mean(axis=1)
        rows.append([power[m].sum() * 2 / (size * (window**2).sum()) for m in masks])
    return np.array(rows)


class Report:
    def __init__(self):
        self.rows = []

    def add(self, rule, what, value, limit, passed):
        # numpy rend des booléens à lui, qui ne sont pas `False`.
        passed = None if passed is None else bool(passed)
        self.rows.append((rule, what, value, limit, passed))
        verdict = "    " if passed is None else "PASS" if passed else "FAIL"
        print(f"{verdict} | {rule:>3} | {what} | {value} | {limit}")

    def verdict(self):
        bad = sum(1 for r in self.rows if r[4] is False)
        good = sum(1 for r in self.rows if r[4])
        print(f"HERD-STEPS: {'FAIL' if bad else 'PASS'} {good} tenues, {bad} non tenues")
        return bad


def events(tap, name, tags):
    """Chaque coup d'une prise à coups espacés : (niveau max sur 125 ms, signal)."""
    mark = tap.mark(name)
    start, count = int(mark["from"]), int(mark["count"])
    every = round(mark["every"] * tap.fps)
    x = tap.mix(start, start + every * count + 6, tags)
    size = every * tap.block
    return [x[i * size : (i + 1) * size] for i in range(count)], x


def median_level(tap, name, tags):
    return float(np.median([loudest(part) for part in events(tap, name, tags)[0]]))


def bed_thirds(tap, name):
    mark = tap.mark(name)
    return thirds(tap.mix(int(mark["from"]), int(mark["to"]), ["bed"])).mean(axis=0)


def emergence(x, bed):
    """Le tiers d'octave (100 Hz à 6,3 kHz) qui dépasse le plus le fond : dB et fréquence."""
    keep = (THIRDS > 95) & (THIRDS < 6500)
    gap = 10 * np.log10((thirds(x).max(axis=0)[keep] + 1e-14) / (np.maximum(bed[keep], 1e-9)))
    best = int(gap.argmax())
    return float(gap[best]), int(THIRDS[keep][best])


def check(tap, only):
    out = Report()
    want = lambda name: (not only or name in only) and any(  # noqa: E731
        m["name"].startswith(PREFIX[name]) for m in tap.marks
    )
    for name, test in TESTS:
        if want(name):
            test(tap, out)
    return out.verdict()


def test_pair(tap, out):
    for surface in ("herbe", "litiere"):
        for mass in (30, 150, 600):
            own = median_level(tap, f"pair_own_{surface}_{mass}", ["player"])
            for kind, metres in (("beast", "5 m"), ("beast_near", "2,5 m")):
                name = f"pair_{kind}_{surface}_{mass}"
                beast = median_level(tap, name, ["herd"])
                out.add(18, f"bête contre joueur, {surface}, {mass} kg, {metres}",
                        f"{beast:.1f} contre {own:.1f} dBFS ({beast - own:+.1f})", "0 dB au plus",
                        beast <= own)


def test_range(tap, out):
    bed = bed_thirds(tap, "bed_0.45") if tap.has("bed_0.45") else None
    calm = bed_thirds(tap, "bed_0.15") if tap.has("bed_0.15") else bed
    far = [6, 12, 25, 50, 100, 120, 150]
    for mass, reach in ((30, 50), (150, 100), (600, 120)):
        levels, over = [], []
        lows, highs = [], []
        for metres in far:
            parts, x = events(tap, f"range_{mass}_{metres}", ["herd"])
            levels.append(float(np.median([loudest(p) for p in parts])))
            over.append(emergence(x, calm)[0])
            lows.append(rms(band(x, 30, 200)))
            highs.append(rms(band(x, 1000, 6000)))
        text = ", ".join(f"{m} m {v:.0f}" for m, v in zip(far, levels))
        heard = [v for v in levels if v > -100]
        falls = all(a > b for a, b in zip(heard, heard[1:]))
        out.add(21, f"niveau de {mass} kg (dBFS, 125 ms)", text, "baisse à chaque pas", falls)
        at = far.index(reach) if reach in far else far.index(100)
        half = far.index(25 if mass == 30 else 50)
        # Couvert : 10 dB sous le vent le plus calme dans toutes les bandes.
        out.add(21, f"{mass} kg inaudible à {far[at]} m",
                f"{over[at]:+.0f} dB au mieux sur le vent ordinaire", "-10 dB au plus",
                over[at] <= -10)
        out.add(21, f"{mass} kg encore là à {far[half]} m",
                f"{over[half]:+.0f} dB sur le vent ordinaire", "au-dessus de -3 dB", over[half] > -3)
        near, away = 0, far.index(25 if mass == 30 else 50)
        drop_low, drop_high = lows[near] - lows[away], highs[near] - highs[away]
        out.add(21, f"{mass} kg, perte de 6 à {far[away]} m : grave contre aigu",
                f"{drop_low:.0f} dB sous 200 Hz, {drop_high:.0f} dB au-dessus de 1 kHz",
                "grave : 3 dB de moins" if mass > 80 else "pour mémoire : pas de coup sourd",
                drop_high - drop_low >= 3 if mass > 80 else None)


def test_effort(tap, out):
    soft, mid, hard = (median_level(tap, f"effort_{e}", ["herd"]) for e in ("0.2", "0.6", "1.0"))
    out.add(20, "pas lent, moyen, plein galop, 100 kg à 8 m",
            f"{soft:.1f}, {mid:.1f}, {hard:.1f} dBFS", "monte, 4 dB au moins en tout",
            soft < mid < hard and hard - soft >= 4)


def test_side(tap, out):
    gaps = {}
    for name in ("left", "right", "turned"):
        x = events(tap, "side_" + name, ["herd"])[1]
        gaps[name] = rms(x[:, 1:]) - rms(x[:, :1])
    out.add(21, "côté à 10 m : gauche, droite, gauche dos tourné",
            ", ".join(f"{v:+.1f}" for v in gaps.values()) + " dB (droite moins gauche)",
            "-3 au plus, +3 au moins, +3 au moins",
            gaps["left"] <= -3 and gaps["right"] >= 3 and gaps["turned"] >= 3)


def steps_of(tap, first, last, tag="herd"):
    """Départs de pas (frottement, sans le coup sourd) entre deux images."""
    return [p for p in tap.plays
            if p["tag"] == tag and first <= p["from"] < last and p["name"] != "thud"]


def test_variants(tap, out):
    for surface in ("herbe", "litiere"):
        mark = tap.mark("variants_" + surface)
        made = steps_of(tap, int(mark["from"]), int(mark["to"]))
        names = [p["name"] for p in made]
        twice = sum(a == b for a, b in zip(names, names[1:]))
        pitches = np.array([p["curve"][0][2] for p in made])
        levels = np.array([p["curve"][0][1] for p in made])
        spread = pitches.std() / pitches.mean() * 100
        out.add(23, f"soixante pas, {surface} : même variante deux fois de suite",
                f"{twice} sur {len(names) - 1} ({len(set(names))} variantes)", "0",
                twice == 0 and len(names) >= 50 and "" not in names)
        out.add(23, f"écart tiré, {surface}",
                f"hauteur {spread:.1f} %, niveau {levels.std():.1f} dB (écarts types)",
                "1 % et 0,3 dB au moins", spread >= 1 and levels.std() >= 0.3)


def test_spot(tap, out):
    mark = tap.mark("spot")
    made = len(steps_of(tap, int(mark["from"]), int(mark["to"])))
    out.add(17, "patte qui tressaute sur place, 30 contacts en 2 s", f"{made} pas joués",
            "2 au plus", made <= 2)


def test_crowd(tap, out):
    for take in ("arc", "arc_short", "arc_big"):
        x = {}
        for count in (4, 20):
            mark = tap.mark(f"crowd_{take}_{count}")
            x[count] = tap.mix(int(mark["from"]) + 30, int(mark["to"]), ["herd"])
        gap = rms(x[20]) - rms(x[4])
        out.add(22, f"vingt bêtes contre quatre, {HERDS[take]}",
                f"{rms(x[20]):.1f} contre {rms(x[4]):.1f} dBFS ({gap:+.1f} dB)", "+6 dB au plus",
                gap <= 6)
        steps = np.sort(windows(band(x[20], 300, 3000)))
        for kind, said in (("alert", "alerte"), ("flight", "fuite")):
            if not tap.has(f"cry_{take}_{kind}_0"):
                continue
            worst = []
            for i in range(3):
                mark = tap.mark(f"cry_{take}_{kind}_{i}")
                cry = band(tap.mix(int(mark["from"]), int(mark["to"]), ["voice"]), 300, 3000)
                level = windows(cry)
                sung = level[level > level.max() / 10]
                worst.append(10 * np.log10(sung.mean() / steps.mean()))
            out.add(22, f"cri ({said}) seul, sur les pas de vingt, même distance, {HERDS[take]}",
                    ", ".join(f"{v:+.1f}" for v in worst) + " dB (300 à 3 000 Hz)",
                    "pour mémoire : pas qui ne cèdent pas, voir plus bas", None)


def test_over(tap, out):
    """Les cris dans la fuite : ce que les pas cèdent compte."""
    for take in ("arc", "arc_short", "arc_big"):
        rows = []
        for n in (60, 190, 320):
            mark = tap.mark(f"over_{take}_{n}")
            a = int(mark["from"])
            cry = windows(band(tap.mix(a, a + 100, ["voice"]), 300, 3000))
            steps = windows(band(tap.mix(a - 40, a + 100, ["herd"]), 300, 3000)[40 * tap.block:])
            sung = cry > cry.max() / 10
            rows.append(10 * np.log10(cry[sung].mean() / steps[: len(cry)][sung].mean()))
        yields = min(s["db"] for _, s in tap.changes.get("WorldHerdSteps", [(0, {"db": 0.0})]))
        out.add(22, f"alerte, fuite, fuite criées pendant la fuite de vingt, {HERDS[take]}",
                ", ".join(f"{v:+.1f}" for v in rows) + f" dB (pas baissés de {-yields:.0f} dB au plus)",
                "+6 dB au moins", min(rows) >= 6)


def duck(tap, first, last):
    """Ce que les bus des pas perdent au plus entre deux images (dB), somme de la chaîne."""
    lost = 0.0
    for bus in tap.changes:
        if bus.startswith(("WorldHerdStep", "WorldHerdRoll")):
            rows = [s["db"] for _, _, s in tap.bus_states(bus, first, last)]
            lost = max(lost, tap.changes[bus][0][1]["db"] - min(rows))
    return lost


def test_yield(tap, out):
    calls = [m for m in tap.marks if m["name"].startswith("yield_call_")]
    spans = [(int(m["from"]), int(m["from"]) + 60) for m in calls]
    sung = [loudest(tap.mix(a, b, ["voice"])) for a, b in spans]
    dug = [duck(tap, a, b) for a, b in spans]
    out.add(22, f"{len(calls)} contacts au calme, à 8 m : les pas ne cèdent pas",
            f"bus baissé de {max(dug):.1f} dB au pire (appels de {min(sung):.0f} à "
            f"{max(sung):.0f} dBFS)", "1 dB au plus, appels entendus",
            max(dug) <= 1 and min(sung) > -60)
    level = {}
    for name in ("with", "without"):
        mark = tap.mark("yield_" + name)
        level[name] = rms(tap.mix(int(mark["from"]) + 30, int(mark["to"]), ["herd"]))
    out.add(22, "les mêmes pas, avec et sans contacts",
            f"{level['with']:.1f} et {level['without']:.1f} dBFS", "1 dB d'écart au plus",
            abs(level["with"] - level["without"]) <= 1)
    for take in ("arc", "arc_short", "arc_big"):
        if not tap.has(f"over_{take}_60"):
            continue
        lost = [duck(tap, a, a + 60) for a in
                (int(tap.mark(f"over_{take}_{n}")["from"]) for n in (60, 190, 320))]
        out.add(22, f"alerte, fuite, fuite à 20 m : les pas cèdent, {HERDS[take]}",
                ", ".join(f"{v:.1f}" for v in lost) + " dB", "3 dB au moins", min(lost) >= 3)


def test_pace(tap, out):
    """La règle 18 à la cadence de vrais squelettes, un appel par contact des deux côtés."""
    said = {"solo": "1 212 kg au pas", "calm": "83 kg au pas", "arc_big": "555 kg au galop",
            "arc": "83 kg au galop", "arc_short": "100 kg, pattes courtes, au galop",
            "arc_six": "67 kg, six pattes, au galop"}
    for mark in [m for m in tap.marks if m["name"].startswith("pace_own_")]:
        _, _, rest = mark["name"].split("_", 2)
        take, surface = rest.rsplit("_", 1)
        beast = tap.mark(f"pace_beast_{rest}")
        rows = {}
        for who, tag, m in (("own", "player", mark), ("beast", "herd", beast)):
            x = tap.mix(int(m["from"]) + 60, int(m["to"]), [tag])
            made = len(steps_of(tap, int(m["from"]), int(m["to"]), tag))
            free = tap.mix(int(m["from"]) + 60, int(m["to"]), [tag], limiter=False)
            rows[who] = (rms(x), 10 * np.log10(np.percentile(windows(x), 95) + 1e-12), made,
                         rms(free))
        a, b = rows["beast"], rows["own"]
        pace = mark["count"] * tap.fps / (mark["to"] - mark["from"])
        out.add(18, f"{said[take]}, {surface}, {pace:.0f} contacts/s, 5 m",
                f"bête {a[0]:.1f}, joueur {b[0]:.1f} dBFS ({a[0] - b[0]:+.1f}) ; coups forts "
                f"{a[1] - b[1]:+.1f} dB ; sans limiteurs {a[3] - b[3]:+.1f} dB ; sons {a[2]} et {b[2]}", "+0,5 dB au plus, des deux",
                a[0] - b[0] <= 0.5 and a[1] - b[1] <= 0.5)


def rhythm(times, stride):
    """Des instants (images) et une foulée : part des sons qui ont leur pareil une foulée plus tard,
    à deux images près ; et le groupement, de foulée en foulée : le plus long silence, multiplié par
    le nombre de sons, sur la durée. Un battement égal donne 1 ; un cheval, 1,6 à 1,8 (trois ou
    quatre pieds, puis presque une demi-foulée en l'air)."""
    times = np.unique(times)
    if len(times) < 8:
        return 0.0, 1.0
    inside = times[times + stride + 2 <= times[-1]]
    again = np.mean([np.abs(times - t - stride).min() <= 2 for t in inside]) if len(inside) else 0
    # Un claquement double (moins de 40 ms) s'entend comme un seul coup.
    keep = np.concatenate([[True], np.diff(times) > 2])
    times, grouped = times[keep], []
    for t in times:
        turn = times[(times >= t) & (times <= t + stride + 2)]
        if len(turn) > 2:
            gaps = np.diff(turn)
            grouped.append(gaps.max() * len(gaps) / gaps.sum())
    return float(again), float(np.median(grouped)) if grouped else 1.0


def test_gallop(tap, out):
    """Le galop s'entend comme un galop : le même groupe revient à chaque foulée, puis un vide."""
    path = os.path.join(tap.folder, "..", "contacts.json")
    with open(path, encoding="utf-8") as handle:
        scenes = json.load(handle)
    for name, take, begin in (("pace_beast_arc_herbe", "arc", 60),
                              ("pace_beast_arc_big_herbe", "arc_big", 60),
                              ("show_flight_herbe", "flight", 0),
                              ("show_flight_litiere", "flight", 0)):
        if not tap.has(name):
            continue
        mark = tap.mark(name)
        first, last = int(mark["from"]), int(mark["to"])
        show = name.startswith("show")
        herd = len(scenes[take]["places"][0])
        rows = []
        for beast in range(herd) if show else [herd // 2]:
            real = [c for c in scenes[take]["contacts"]
                    if c[1] == beast and 0 <= c[0] - begin < last - first]
            paws = {}
            for c in real:
                paws.setdefault(int(c[6]), []).append(c[0])
            turns = np.concatenate([np.diff(v) for v in paws.values()])
            stride = float(np.median(turns[turns > 5]))
            heard = np.array([h[0] - first for h in tap.heard
                              if h[1] == beast and first <= h[0] < last and not h[7]], float)
            given = rhythm(np.array([c[0] for c in real], float), stride)
            made = rhythm(heard, stride)
            rows.append(made + (made[1] / given[1],))
            half = np.unique(heard)[len(heard) // 2:][:10]
            print(f"       bête {beast:2d}, foulée {1000 * stride / tap.fps:.0f} ms : {len(real)} "
                  f"contacts (reviennent {100 * given[0]:.0f} %, groupement {given[1]:.2f}), "
                  f"{len(heard)} sons (reviennent {100 * made[0]:.0f} %, groupement {made[1]:.2f}) ; "
                  f"écarts (ms) {' '.join(f'{1000 * g / tap.fps:.0f}' for g in np.diff(half))}")
        again = float(np.median([r[0] for r in rows]))
        ratio = float(np.median([r[1] for r in rows]))
        kept = float(np.median([r[2] for r in rows]))
        out.add(20, f"galop audible, {name}, {len(rows)} bête(s)",
                f"{100 * again:.0f} % des sons reviennent une foulée après, groupement "
                f"{ratio:.2f}, soit {100 * kept:.0f} % de celui des vrais contacts", "pour mémoire : voix partagées" if show else
                "70 % ; groupement : 90 % au moins",
                None if show else again >= 0.7 and kept >= 0.9)


def test_heavy(tap, out):
    for mark in [m for m in tap.marks if m["name"].startswith("heavy_")]:
        _, mass, herd = mark["name"].split("_")
        tag = "player" if herd == "0" else "herd"
        x = tap.mix(int(mark["from"]), int(mark["to"]), [tag])
        held, long = tap.held, tap.squeezed
        free = tap.mix(int(mark["from"]), int(mark["to"]), [tag], limiter=False)
        power, freqs = spectrum(free)
        low = 100 * power[freqs < 100].sum() / power.sum()
        who = "le joueur" if herd == "0" else f"{herd} bête(s)"
        out.add(24, f"{who}, {mass} kg, galop à 8 m : limiteur",
                f"{held:.1f} dB au pire, plus de 1 dB {long:.0f} % du temps ; {low:.0f} % de "
                f"l'énergie sous 100 Hz ; {rms(x):.1f} dBFS",
                "pour mémoire" if herd == "0" else "plus de 1 dB 10 % du temps au plus",
                None if herd == "0" else long <= 10)


def test_own(tap, out):
    alone, herd = tap.mark("own_alone"), tap.mark("own_herd")
    count, level = [], []
    for mark in (alone, herd):
        made = steps_of(tap, int(mark["from"]), int(mark["to"]), "player")
        made = [p for p in made if p["name"].startswith("pierre")]
        count.append(len(made))
        level.append(float(np.mean([p["curve"][0][1] for p in made])) if made else -99.0)
    beasts = len(steps_of(tap, int(herd["from"]), int(herd["to"])))
    out.add(22, f"pas du joueur pendant la fuite de vingt ({beasts} sons de bêtes)",
            f"{count[1]} joués sur {int(herd['asked'])} (seul : {count[0]})", "aucun de sauté",
            count[1] == int(herd["asked"]) and beasts > 20)
    out.add(22, "leur niveau, seul puis dans la fuite",
            f"{level[0]:.1f} puis {level[1]:.1f} dB au lecteur", "écart sous 0,6 dB",
            abs(level[0] - level[1]) < 0.6)


def test_taste(tap, out):
    for surface in ("herbe", "litiere"):
        for mass in (30, 150, 600):
            own = events(tap, f"pair_own_{surface}_{mass}", ["player"])[1]
            beast = events(tap, f"pair_beast_{surface}_{mass}", ["herd"])[1]
            for above in (4000,):
                a, b = share(own, above), share(beast, above)
                out.add(24, f"énergie au-dessus de {above // 1000} kHz, {surface}, {mass} kg",
                        f"bête {b:.2f} %, joueur {a:.2f} %", "joueur + 0,5 point au plus",
                        b <= a + 0.5)


def test_peak(tap, out):
    for mark in tap.marks:
        if not mark["name"].startswith(("crowd_arc_20", "crowd_arc_big_20", "own_herd")):
            continue
        x = tap.mix(int(mark["from"]), int(mark["to"]), ["herd"])
        crest = float(db(np.abs(x).max()))
        what = HERDS.get(mark["name"][6:-3], "555 kg, vingt, à 8 m au plus près")
        out.add(24, f"crête, {what}",
                f"{crest:.1f} dBFS ; limiteur {tap.held:.1f} dB au pire, plus de 1 dB "
                f"{tap.squeezed:.0f} % du temps", "-6 dBFS, 10 % du temps au plus",
                crest <= -6 and tap.squeezed <= 10)


def test_walk(tap, out):
    mark = tap.mark("walk")
    steps = tap.mix(int(mark["from"]), int(mark["to"]), ["herd"])
    bed = bed_thirds(tap, "bed_0.15")
    rows = thirds(steps)
    keep = (THIRDS > 95) & (THIRDS < 6500)
    over = 10 * np.log10((rows[:, keep] + 1e-14) / bed[keep]).max(axis=1)
    middle = float(np.percentile(over, 50))
    out.add(24, "huit bêtes au pas vers 30 m, sur le vent d'un temps ordinaire",
            f"émergence {middle:+.0f} dB en médiane, {over.max():+.0f} dB au mieux",
            "médiane de -6 à +6 dB : deviné", -6 <= middle <= 6)


def test_clear(tap, out):
    mark = tap.mark("clear")
    first, cut, last = int(mark["from"]), int(mark["cut"]), int(mark["to"])
    late = len(steps_of(tap, cut + 1, last))
    before = rms(tap.mix(first + 60, cut, ["herd"]))
    after = loudest(tap.mix(cut + 12, last, ["herd"]))
    out.add(17, "après `clear`", f"{late} pas partis ; {before:.0f} dBFS avant, {after:.0f} à 0,2 s",
            "0 pas, 40 dB de moins", late == 0 and after <= before - 40)


def test_links(tap, out):
    said = {
        "settled": "posée depuis 0,8 s", "fresh": "tout juste posée", "hidden": "cachée",
        "swimming": "à la nage", "flying": "en vol", "rebuilt": "recalée (squelette neuf)",
        "forgotten": "retirée", "cleared": "après un voyage",
    }
    for case, words in said.items():
        mark = tap.mark("links_" + case)
        made = len(steps_of(tap, int(mark["from"]), int(mark["to"])))
        alone = case == "settled"
        out.add(17, f"cinq pas émis par une bête {words}", f"{made} joués",
                "4 au moins" if alone else "0", made >= 4 if alone else made == 0)


def test_moved(tap, out):
    mark = tap.mark("moved")
    cut = int(mark["cut"])
    each = [len(steps_of(tap, a, a + 30)) for a in range(cut - 150, cut, 30)]
    after = len(steps_of(tap, cut, cut + 30))
    level = lambda a, b: loudest(tap.mix(a, b, ["herd"]))  # noqa: E731
    was = max(level(a, a + 30) for a in range(cut - 150, cut, 30))
    now = level(cut, cut + 30)
    out.add(17, "demi-seconde après un recentrage de 96 m",
            f"{after} pas (avant : {min(each)} à {max(each)}), {now:.1f} dBFS "
            f"(avant : {was:.1f} au plus)",
            "ni plus de pas (+2), ni plus fort (+2 dB)",
            after <= max(each) + 2 and now <= was + 2)
    # Ce qui sonne pendant le recentrage reste où c'était : son bus ne bouge pas d'un coup.
    worst, count = 0.0, 0
    for play in tap.plays:
        if play["tag"] != "herd" or play["name"] == "thud":
            continue
        if not (play["from"] < cut - 1 and (play["to"] > cut + 1 or play["to"] < 0)):
            continue
        # Une voix reprise par un autre pas a le droit de changer de place.
        if any(p["bus"] == play["bus"] and cut - 1 <= p["from"] <= cut + 1 for p in tap.plays):
            continue
        a, b = (tap.bus_states(play["bus"], f, f + 1)[0][2]["effects"] for f in (cut - 1, cut + 1))
        worst = max(worst, abs(a[1]["pan"] - b[1]["pan"]),
                    abs(np.log2(a[0]["cutoff_hz"] / b[0]["cutoff_hz"])))
        count += 1
    out.add(17, f"{count} pas en train de sonner au recentrage",
            f"côté ou coupure : {worst:.2f} d'écart au pire", "0,15 au plus, 1 pas au moins",
            count >= 1 and worst <= 0.15)


def test_stop(tap, out):
    mark = tap.mark("stop")
    cut = int(mark["cut"])
    before = rms(tap.mix(int(mark["from"]) + 60, cut, ["herd"]))
    after = rms(tap.mix(cut + 45, int(mark["to"]), ["herd"]))
    late = len(steps_of(tap, cut + 12, int(mark["to"])))
    out.add(22, "la fuite s'arrête net : 0,75 s après", f"{after:.0f} dBFS contre {before:.0f}, "
            f"{late} pas partis après 0,2 s", "40 dB de moins, 0 pas",
            after <= before - 40 and late == 0)


HERDS = {
    "arc": "83 kg, galop",
    "arc_short": "100 kg à pattes courtes, galop",
    "arc_big": "555 kg, galop",
}
TESTS = [
    ("pair", test_pair), ("range", test_range), ("effort", test_effort), ("side", test_side),
    ("variants", test_variants), ("spot", test_spot), ("crowd", test_crowd), ("over", test_over),
    ("yield", test_yield), ("pace", test_pace), ("gallop", test_gallop),
    ("heavy", test_heavy), ("own", test_own),
    ("links", test_links),
    ("taste", test_taste), ("peak", test_peak), ("walk", test_walk), ("clear", test_clear),
    ("moved", test_moved), ("stop", test_stop),
]
PREFIX = {name: name for name, _ in TESTS} | {"gallop": ("pace_beast", "show_flight"), "taste": "pair", "peak": "crowd"}


def write(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).clip(-32768, 32767).astype("<i2").tobytes())


def extract(tap, target):
    mark = tap.mark("extract")
    start, stop = int(mark["from"]), int(mark["to"])
    x = tap.mix(start, stop)
    print(f"crête {db(np.abs(x).max()):.1f} dBFS, limiteurs {tap.held:.1f} dB au plus")
    fade = RATE // 2
    x[:fade] *= np.linspace(0, 1, fade)[:, None]
    x[-fade:] *= np.linspace(1, 0, fade)[:, None]
    stem = os.path.splitext(target)[0]
    write(stem + ".wav", x)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", stem + ".wav", "-b:a", "192k", target],
                   check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", stem + ".wav", "-lavfi",
                    "showspectrumpic=s=1600x600:legend=1:scale=log:drange=90:stop=8000",
                    stem + ".png"], check=True)
    for part in tap.marks:
        if part["name"].startswith("show_"):
            a, b = int(part["from"]), int(part["to"])
            parts = {tag: rms(tap.mix(a, b, [tag])) for tag in ("bed", "herd", "voice")}
            top = max(loudest(tap.mix(a, b, ["herd"])), -99)
            count = len(steps_of(tap, a, b))
            print(f"{(a - start) / tap.fps:5.1f} s {part['name']:22s} vent {parts['bed']:.1f}, pas "
                  f"{parts['herd']:.1f} (125 ms : {top:.1f}), cris {parts['voice']:.1f} dBFS ; "
                  f"{count} pas joués")
            names = sorted({p["name"].rsplit("_", 1)[0] for p in steps_of(tap, a, b)})
            herd, bed = tap.mix(a, b, ["herd"]), tap.mix(a, b, ["bed"])
            over, at = emergence(herd, thirds(bed).mean(axis=0))
            matter = [10 * np.log10(np.percentile(windows(band(x, 800, 6000)), 90) + 1e-12)
                      for x in (herd, bed)]
            print(f"        sol {', '.join(names)} ; {over:+.0f} dB sur le vent à {at} Hz ; matière "
                  f"(800 à 6 000 Hz) {matter[0]:.0f} contre {matter[1]:.0f} dBFS de fond")


def engine(tap):
    """Pas espacés, un par un : le niveau d'ici contre celui que le moteur a vraiment mixé."""
    real, rate = read(os.path.join(tap.folder, "moteur.wav"))
    print(f"moteur : {len(real) / rate:.1f} s à {rate} Hz")
    gaps = []
    for mark in tap.marks:
        if not mark["name"].startswith("pair_"):
            continue
        start, count, every = int(mark["from"]), int(mark["count"]), round(mark["every"] * tap.fps)
        ours = tap.mix(start, start + count * every, limiter=True)
        a, b = int(start / tap.fps * rate), int((start + count * every) / tap.fps * rate)
        theirs = real[a : b + int(0.1 * rate)]
        size = int(0.125 * rate)
        power = np.concatenate([[0.0], np.cumsum((theirs**2).mean(axis=1))])
        top = 10 * np.log10(((power[size:] - power[:-size]) / size).max() + 1e-12)
        gaps.append(loudest(ours) - top)
        print(f"{mark['name']:28s} ici {loudest(ours):6.1f}, moteur {top:6.1f} dBFS")
    print(f"écart : {np.mean(gaps):+.2f} dB en moyenne, {np.abs(gaps).max():.2f} au pire")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only = [a[7:].split(",") for a in sys.argv[1:] if a.startswith("--only=")]
    tap = Tap(args[1])
    if args[0] == "check":
        sys.exit(1 if check(tap, only[0] if only else None) else 0)
    elif args[0] == "engine":
        engine(tap)
    elif args[0] == "extract":
        extract(tap, args[2])


if __name__ == "__main__":
    main()
