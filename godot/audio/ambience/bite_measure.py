"""Mesure de la morsure (docs/son/morsure.md) : python bite_measure.py <dossier de bite_proof.gd>.

Vérifie d'abord que `OUTCOMES` (`bite_sound.gd`) suit l'ordre d'`Outcome` (`hunt.rs`), et s'arrête
en échec sinon (`bite_measure.py ordre` ne fait que cela). Remonte ensuite chaque cas de `parts.json`
avec les WAV (hauteur, niveau, retard, filtres des bus), et compare les issues sur les 200 premières
millisecondes, puis au-dessus des fonds et sur une petite enceinte. Échoue si la chair redevient un
tambour (`TIMBRE`), si une autre issue rattrape la prise (`ORDRE DES FORCES`), si le frottement
redevient de l'air (`FROTTEMENT`), si être mordu s'entend moins que mordre (`ÊTRE MORDU`) si deux corps
de 60 et 230 kg tombent pareil (`MASSE DES CHUTES`) ou si, reçus, tué et blessé se confondent (`TUÉ
REÇU`). `carcasse.json` (spec 054) a ses propres cibles, `CARCASSE …`. `bite_measure.py carcasse
<dossier>` ne mesure qu'elle. Demande numpy.
"""

import functools
import json
import re
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 32000
OUTCOMES = ["missed", "too_strong", "struggling", "wounded", "killed"]
VOICE = (120.0, 800.0)
INSIDE_HZ, MOVE_TOP_HZ = 1300.0, 4500.0
# De la chair ou un corps qui tombe, mesurés sur des enregistrements réels : 80 % de l'énergie sur 2 à
# 3 octaves, 11 à 30 % dans le tiers d'octave le plus fort. Un seul sinus amorti passe 70 %.
FLESH = ["morsure-prise", "morsure-poids", "morsure-choc", "morsure-chute"]
WIDE_OCTAVES, THIRD_SHARE, ALIKE = 1.5, 40.0, 0.7
# Écart (dB) sous lequel une issue rattrape la précédente. 2 dB partout serait mieux : entre `wounded`
# et les autres, il faudrait monter `prise` ou baisser `struggling` (morsure.md, « Limites »).
KILLED_OVER, WOUNDED_OVER = 2.0, 1.0
# Entre 60 et 230 kg, sur le même sol : plus fort (dB) et plus grave (rapport des centres).
FALL_LOUDER, FALL_LOWER = 1.5, 0.9
# Reçu par un corps de 18 kg : ce que la fin de `killed` garde de plus que celle de `wounded` (dB).
KILLED_LASTS = 10.0

# La carcasse qu'on mange (spec 054), cibles fixées avant la première mesure, toutes au pire des cas
# (quatre masses de mangeur et de carcasse, peau nue et cuirassée, toutes les variantes).
# Deux matières : rapport des centres du spectre ; nue contre cuirassée, à masses égales.
MATTER_RATIO, THICK_RATIO = 1.5, 1.2
# D'un à-coup au suivant (dB) ; le centre ne redescend pas de plus de 3 %. L'os, lui, reste égal.
TIGHTER, TIGHTER_CENTRE, BONE_EVEN = 1.5, 0.97, 1.0
# La déchirure passe le dernier à-coup (dB), et n'a pas son départ (ms) : une traction ne dit jamais
# « cédé ». Elle reste sous une prise sur le vivant (`wounded`) : sobre.
TEAR_OVER, TEAR_ATTACK, TUG_ATTACK = 3.0, 30.0, 80.0
# Un à-coup dure 0,9 s ; le hasard de hauteur peut ralentir de 3 %.
TUG_S, SLOWEST = 0.9, 0.97
# Ce qui dépasse du vent pour 18 kg (dB) : prise, dernier à-coup et déchirure ; puis le reste.
HEARD, HEARD_LEAST = 6.0, 3.0
# Aucune note : le tiers d'octave le plus fort, en %.
NOTE_SHARE = 50.0


HERE = Path(__file__).resolve()
# La règle du projet ; tant qu'elle n'y est pas, celle qui s'écrit chez `dir-jeu`.
RULES = ["crates/core_sim/src/hunt.rs", "out/essaim/dir-jeu/lot1/tree/crates/core_sim/src/hunt.rs"]
SAYS = {
    "Missed": "missed",
    "Slipped": "too_strong",
    "Wounded": "wounded",
    "Killed": "killed",
    "Struggled": "struggling",
}


def check_order():
    """Une inversion ferait dire au son le contraire de la règle, sans erreur visible."""
    node = (HERE.parent / "bite_sound.gd").read_text(encoding="utf-8")
    names = dict(re.findall(r'^const (\w+) := &"(\w+)"', node, re.M))
    listed = re.search(r"^const OUTCOMES[^=]*= \[(.*?)\]", node, re.M | re.S).group(1)
    ours = [names[word] for word in re.findall(r"\w+", listed)]
    found = [p / rule for rule in RULES for p in HERE.parents if (p / rule).is_file()][:1]
    if not found:
        sys.exit("ORDRE: ECHEC, aucun hunt.rs trouvé")
    for path in found:
        body = re.search(r"enum Outcome \{(.*?)\n\}", path.read_text(encoding="utf-8"), re.S).group(1)
        rule = {int(n): SAYS.get(w, w) for w, n in re.findall(r"(\w+) = (\d+)", body)}
        if rule != dict(enumerate(ours)):
            sys.exit(f"ORDRE: ECHEC, {path}\n  règle {rule}\n  son   {dict(enumerate(ours))}")
        print(f"ORDRE: PASS, {' '.join(ours)} ({path})")


def db(value):
    return 20.0 * np.log10(max(value, 1e-9))


def load(path):
    with wave.open(str(path)) as f:
        rate, channels = f.getframerate(), f.getnchannels()
        a = np.frombuffer(f.readframes(f.getnframes()), np.int16) / 32768.0
    return a.reshape(-1, channels), rate


def low_pass(x, hz):
    """Passe-bas du second ordre, comme `AudioEffectLowPassFilter` à résonance 0,5."""
    spectrum = np.fft.rfft(x, 2 * len(x))
    f = np.fft.rfftfreq(2 * len(x), 1.0 / RATE) / hz
    return np.fft.irfft(spectrum / (1.0 - f**2 + 2j * f), 2 * len(x))[: len(x)]


def build(case, sounds, variant):
    out = np.zeros(RATE)
    for name, level, pitch, late in case["parts"]:
        a = sounds[name][variant % len(sounds[name])]
        at = np.arange(0, len(a) - 1, pitch)
        a = np.interp(at, np.arange(len(a)), a) * 10 ** (level / 20.0)
        first = int(late * RATE)
        a = a[: max(len(out) - first, 0)]
        out[first : first + len(a)] += a
    if case.get("inside"):
        out = low_pass(out, INSIDE_HZ)
    return low_pass(out, MOVE_TOP_HZ)


def envelope(x, ms=4):
    n = int(RATE * ms / 1000)
    total = np.concatenate([[0.0], np.cumsum(x**2)])
    at = np.arange(len(x))
    ends = np.minimum(at + n - n // 2, len(x)), np.maximum(at - n // 2, 0)
    return np.sqrt(np.maximum(total[ends[0]] - total[ends[1]], 0.0) / n)


def band(x, low, high):
    spectrum = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / RATE)
    spectrum[(f < low) | (f > high)] = 0
    return np.fft.irfft(spectrum, len(x))


def timbre(x):
    """Largeur (octaves) qui porte 80 % de l'énergie, et part (%) du tiers d'octave le plus fort, sur
    les 200 ms qui suivent l'attaque, de 40 Hz à 12 kHz."""
    env = envelope(x)
    start = int(np.argmax(env > 0.1 * env.max()))
    head = x[max(start - 64, 0) : start + int(0.2 * RATE)]
    power = np.abs(np.fft.rfft(head, 65536)) ** 2
    f = np.fft.rfftfreq(65536, 1.0 / RATE)
    keep = (f > 40.0) & (f < 12000.0)
    octave = np.log2(f[keep])
    total = np.concatenate([[0.0], np.cumsum(power[keep])]) / power[keep].sum()
    low, high = np.searchsorted(total[1:], [0.1, 0.9])
    centres = np.arange(np.log2(45.0), np.log2(11000.0), 1 / 24)
    edges = [np.searchsorted(octave, centres + side) for side in (-1 / 6, 1 / 6)]
    return octave[high] - octave[low], 100.0 * (total[edges[1]] - total[edges[0]]).max()


def alike(a, b):
    """Ressemblance de deux variantes, à la hauteur où elles se ressemblent le plus."""
    a, best = a[: int(0.2 * RATE)], 0.0
    for pitch in np.linspace(0.85, 1.18, 34):
        c = np.interp(np.arange(0, min(len(b) - 1, len(a) * pitch), pitch), np.arange(len(b)), b)
        n = 2 * max(len(a), len(c))
        cross = np.fft.irfft(np.fft.rfft(a, n) * np.conj(np.fft.rfft(c, n)), n)
        best = max(best, np.abs(cross).max() / np.sqrt((a**2).sum() * (c**2).sum()))
    return best


def loudness(x):
    """Niveau pondéré K (LUFS) des 125 ms les plus fortes."""
    x = np.pad(x, WINDOW)
    z = np.exp(-2j * np.pi * np.fft.rfftfreq(len(x), 1.0 / RATE) / RATE)
    gain = 1.0
    for hz, q, top in ((1681.97, 0.70717, 10 ** (3.99984 / 20)), (38.1355, 0.50033, None)):
        k = np.tan(np.pi * hz / RATE)
        b = (1.0, -2.0, 1.0)
        a = (1.0 + k / q + k * k, 2.0 * (k * k - 1.0), 1.0 - k / q + k * k)
        if top:
            v = top**0.49966
            b = (top + v * k / q + k * k, 2.0 * (k * k - top), top - v * k / q + k * k)
        else:
            b = tuple(a[0] * value for value in b)
        gain = gain * (b[0] + b[1] * z + b[2] * z**2) / (a[0] + a[1] * z + a[2] * z**2)
    heard = np.fft.irfft(np.fft.rfft(x) * gain, len(x))
    # Les deux oreilles : +3 dB.
    return db(envelope(heard, 125).max()) + 3.01 - 0.691


@functools.cache
def constant(name, source):
    text = (HERE.parent / source).read_text(encoding="utf-8")
    return float(re.search(rf"^const {name} := (-?[\d.]+)", text, re.M).group(1))


def ceiling(ears):
    """Le limiteur de `WorldMoves` : 2 ms d'avance, 0,1 s pour relâcher, les deux oreilles liées."""
    top = 10 ** (constant("MOVE_CEILING_DB", "world_ambience.gd") / 20.0)
    ears = ears[:, : int(0.6 * RATE)]
    ahead = int(0.002 * RATE)
    need = np.minimum(1.0, top / np.maximum(np.abs(ears).max(axis=0), 1e-9))
    need = np.concatenate([need, np.ones(ahead)])
    need = np.lib.stride_tricks.sliding_window_view(need, ahead).min(axis=1)[: ears.shape[1]]
    if need.min() >= 1.0:
        return ears
    gain, held, since = np.ones(len(need)), 1.0, RATE
    for i, wanted in enumerate(need.tolist()):
        since += 1
        gain[i] = held + (1.0 - held) * min(since / (0.1 * RATE), 1.0)
        if wanted < gain[i]:
            gain[i] = held = wanted
            since = 0
    return ears * gain


def both_ears(ears):
    return 10.0 * np.log10(sum(10 ** ((loudness(ear) - 3.01) / 10.0) for ear in ears))


def through_bus(case, sides, variant):
    """Force (LUFS sur 125 ms) devant le plafond du bus, à sa sortie, et crête (dBFS) devant lui, les
    deux oreilles à part : les mêler ôterait 1 dB à la chair, qui diffère de l'une à l'autre. Un coup
    reçu vient de droite, comme dans l'extrait ; un coup donné, de devant."""
    left, right = (build(case, side, variant) for side in sides)
    pan = 0.95 * constant("INSIDE_PAN", "bite_sound.gd") if case.get("inside") else 0.0
    ears = np.array([left * (1.0 - pan), right + left * pan])
    return both_ears(ears), both_ears(ceiling(ears)), db(np.abs(ears).max())


def rough(x):
    """Accrocs : ce que l'enveloppe (3 ms) s'écarte d'elle-même lissée (25 ms). De l'air : 0,2."""
    fine = envelope(x, 3)
    n = int(0.025 * RATE)
    smooth = np.convolve(fine, np.ones(n) / n, "same")
    keep = smooth > 0.3 * smooth.max()
    return float(np.std(fine[keep] / smooth[keep]))


def verdict(title, good, what):
    print(f"{title}: {'PASS' if good else 'ECHEC'}, {what}")
    return good


def matter(cases, sounds, sides):
    """Les cibles de matière : de la chair, pas un tambour ; la prise devant ; du frottement."""
    print()
    fine = True
    for name in FLESH:
        takes = sounds[name]
        both = np.array([timbre(a) for a in takes])
        same = max(alike(a, b) for i, a in enumerate(takes) for b in takes[:i])
        good = both[:, 0].min() >= WIDE_OCTAVES and both[:, 1].max() <= THIRD_SHARE and same < ALIKE
        what = f"{both[:, 0].min():.1f} octaves au moins, {both[:, 1].max():.0f} % au plus"
        fine &= verdict(f"TIMBRE {name}", good, f"{what} dans un tiers d'octave, variantes {same:.2f}")
    for kind, inside in [("wounded", 0), ("killed", 0), ("wounded", 1), ("killed", 1), ("fall", 0)]:
        rows = [c for c in cases if c["kind"] == kind and bool(c.get("inside")) == bool(inside)]
        both = np.array([timbre(build(c, sounds, v)) for c in rows for v in range(4)])
        good = both[:, 0].min() >= WIDE_OCTAVES and both[:, 1].max() <= THIRD_SHARE
        what = f"{np.median(both[:, 0]):.1f} octaves (au moins {both[:, 0].min():.1f})"
        what += f", {np.median(both[:, 1]):.0f} % (au plus {both[:, 1].max():.0f})"
        fine &= verdict(f"TIMBRE {'reçu ' if inside else ''}{kind}", good, what)
    heard = {}
    for c in cases:
        if c["kind"] in OUTCOMES and c["hide"] == 0.0:
            key = (c["kind"], c["kg"], c["on_kg"], bool(c["inside"]))
            heard[key] = np.array([through_bus(c, sides, v) for v in range(4)])
    fine &= order_of_force(heard)
    fine &= bitten(heard)
    fine &= falling(cases, sounds, sides)
    ends = {
        kind: [
            describe(build(c, sounds, v))["tail"]
            for c in cases
            if c["kind"] == kind and c["inside"] and c["on_kg"] == 18.0
            for v in range(4)
        ]
        for kind in ("wounded", "killed")
    }
    more = min(ends["killed"]) - max(ends["wounded"])
    what = f"de 80 à 230 ms, {more:.0f} dB de plus que blessé au pire (seuil {KILLED_LASTS:.0f})"
    fine &= verdict("TUÉ REÇU", more >= KILLED_LASTS, what)
    slip = [rough(a) for a in sounds["morsure-derobe"]]
    air = [rough(a) for a in sounds["morsure-elan"]]
    what = f"se débat {min(slip):.2f} à {max(slip):.2f}, élan {min(air):.2f} à {max(air):.2f}"
    return verdict("FROTTEMENT", min(slip) > max(air), what) and fine


def order_of_force(heard):
    """Mêmes masses, cas par cas : tué, blessé, puis les autres."""
    masses = sorted({key[1] for key in heard})
    level = {k: heard[k][:, :2] for k in heard if not k[3]}

    def margins(kgs, stage, hit):
        first, second = [], []
        for a in kgs:
            for b in masses:
                of = {k: level[k, a, b, False][:, stage] for k in OUTCOMES}
                low, high = (np.min, np.max) if hit else (np.mean, np.mean)
                first.append(low(of["killed"]) - high(of["wounded"]))
                second.append(low(of["wounded"]) - max(high(of[k]) for k in OUTCOMES[:3]))
        return min(first), min(second)

    first, second = margins(masses, 0, False)
    what = " ".join(
        f"{k} {np.median([v[:, 0].mean() for q, v in level.items() if q[0] == k]):.1f}" for k in OUTCOMES
    )
    what += f" LUFS ; tué {first:.1f} dB au-dessus de blessé au pire (seuil {KILLED_OVER})"
    what += f", blessé {second:.1f} dB au-dessus des autres (seuil {WOUNDED_OVER})"
    good = verdict("ORDRE DES FORCES", first >= KILLED_OVER and second >= WOUNDED_OVER, what)
    for kg in masses:
        cells = [margins([kg], 1, hit) for hit in (False, True)]
        print(
            f"  gueule de {kg:3.0f} kg, à la sortie du bus : tué / blessé {cells[0][0]:4.1f} dB,"
            f" blessé / autres {cells[0][1]:4.1f} ; pires variantes {cells[1][0]:4.1f} et {cells[1][1]:4.1f}"
        )
    return good


def bitten(heard):
    """À la sortie du bus : ce qu'une bête nous fait, contre notre propre `wounded` sur elle."""
    out = {k: v[:, 1].mean() for k, v in heard.items()}
    print("devant le plafond du bus (-12 dBFS), crête la plus haute par masse de la gueule :")
    for kind, inside in (("wounded", False), ("killed", False), ("wounded", True), ("killed", True)):
        cells = []
        for kg in sorted({key[1] for key in heard}):
            tops = [v[:, 2].max() for k, v in heard.items() if (k[0], k[1], k[3]) == (kind, kg, inside)]
            cells.append(f"{kg:.0f} kg {max(tops):6.1f}")
        print(f"  {'reçu ' if inside else ''}{kind:8s} " + "  ".join(cells))
    fine = True
    for me, hard in ((18.0, True), (60.0, False), (230.0, False)):
        cells, worst = [], 99.0
        for it in sorted({key[1] for key in heard if key[1] >= me}):
            own = out["wounded", me, it, False]
            got = [out[kind, it, me, True] for kind in ("wounded", "killed")]
            worst = min(worst, min(got) - own)
            cells.append(f"par {it:.0f} kg {got[0]:.1f} et {got[1]:.1f} contre {own:.1f}")
        what = f"nous à {me:.0f} kg, blessé et tué reçus : " + ", ".join(cells) + " LUFS"
        if hard:
            fine &= verdict("ÊTRE MORDU", worst >= 0.0, what + f" ; au pire {worst:+.1f} dB")
        else:
            print(f"  hors cible, {what} ; au pire {worst:+.1f} dB")
    pairs = [key[1:3] for key in out if key[0] == "wounded" and key[3]]
    gap = min(out["wounded", a, b, True] - out["too_strong", a, b, True] for a, b in pairs)
    print(f"  reçue, une prise passe trop forte de {gap:.1f} dB au pire")
    return fine


def falling(cases, sounds, sides):
    """60 et 230 kg sur le même sol, à la sortie du bus."""
    rows, fine = [], True
    for ground in ("herbe", "sable", "pierre", "eau"):
        found = {}
        for c in cases:
            if c["kind"] == "fall" and c["ground"] == ground and c["glide"] == 0.0:
                loud = np.mean([through_bus(c, sides, v)[1] for v in range(3)])
                power = [timbre_centre(build(c, sounds, v)) for v in range(3)]
                found[c["kg"]] = loud, np.exp(np.mean(np.log(power)))
        (light, high), (heavy, low) = found[60.0], found[230.0]
        fine &= heavy - light >= FALL_LOUDER and low / high <= FALL_LOWER
        rows.append(f"{ground} {light:.1f} puis {heavy:.1f} LUFS, {high:.0f} puis {low:.0f} Hz")
    return verdict("MASSE DES CHUTES", fine, "60 puis 230 kg : " + " ; ".join(rows))


def timbre_centre(x):
    """Centre du spectre sur une échelle d'octaves, 40 Hz à 12 kHz, sur 200 ms."""
    env = envelope(x)
    start = int(np.argmax(env > 0.1 * env.max()))
    power = np.abs(np.fft.rfft(x[start : start + int(0.2 * RATE)], 65536)) ** 2
    f = np.fft.rfftfreq(65536, 1.0 / RATE)
    keep = (f > 40.0) & (f < 12000.0)
    return 2.0 ** ((power[keep] * np.log2(f[keep])).sum() / power[keep].sum())


def describe(x):
    """Attaque (10 à 90 %), centre du spectre, instant moyen, durée à -20 dB, grave, voix, fin."""
    env = envelope(x)
    start = int(np.argmax(env > 0.1 * env.max()))
    head = x[start : start + int(0.2 * RATE)]
    e = env[start : start + int(0.2 * RATE)]
    power = np.abs(np.fft.rfft(head * 1.0, 16384)) ** 2
    f = np.fft.rfftfreq(16384, 1.0 / RATE)
    voice = envelope(band(x, *VOICE), 20)
    after = voice[start + int(0.08 * RATE) : start + int(0.23 * RATE)]
    over = np.nonzero(env > 0.1 * env.max())[0]
    whole = np.nonzero(env > env.max() * 10 ** (-1.5))[0]
    wide, third = timbre(x)
    return {
        "wide": wide,
        "third": third,
        "attack": 1000.0 * (np.argmax(e > 0.9 * e.max()) - np.argmax(e > 0.1 * e.max())) / RATE,
        "centre": (f * power).sum() / power.sum(),
        "middle": 1000.0 * (np.arange(len(e)) * e**2).sum() / (e**2).sum() / RATE,
        "last": 1000.0 * (over[-1] - over[0]) / RATE,
        "end": 1000.0 * whole[-1] / RATE,
        "low": 100.0 * power[f < 500.0].sum() / power.sum(),
        "voice": db(after.max()) - db(envelope(x, 20).max()),
        "tail": db(np.sqrt((x[start + int(0.08 * RATE) : start + int(0.23 * RATE)] ** 2).mean()))
        - db(envelope(x, 20).max()),
        "loud": db(envelope(x, 125).max()),
        "peak": db(np.abs(x).max()),
    }


def high_pass(x, hz):
    """Pente raide (24 dB par octave) : ce qu'une petite enceinte laisse."""
    f = np.fft.rfftfreq(2 * len(x), 1.0 / RATE)
    gain = 1.0 / np.sqrt(1.0 + (hz / np.maximum(f, 1e-6)) ** 8)
    return np.fft.irfft(np.fft.rfft(x, 2 * len(x)) * gain, 2 * len(x))[: len(x)]


THIRDS = 1000.0 * 2.0 ** (np.arange(-10, 9) / 3.0)
WINDOW = RATE // 8


def thirds(x):
    """Puissance par tiers d'octave de 100 Hz à 6,3 kHz, par fenêtre de 125 ms (mixage-et-bus.md)."""
    window = np.hanning(WINDOW)
    f = np.fft.rfftfreq(WINDOW, 1.0 / RATE)
    rows = []
    for start in range(0, len(x) - WINDOW + 1, WINDOW // 4):
        power = np.abs(np.fft.rfft(x[start : start + WINDOW] * window)) ** 2
        rows.append([power[(f >= c * 2 ** (-1 / 6)) & (f < c * 2 ** (1 / 6))].sum() for c in THIRDS])
    return np.array(rows)


def over_beds(folder, cases, sounds):
    """De combien chaque issue dépasse un fond, dans sa meilleure bande."""
    path = folder / "fonds.json"
    if not path.is_file():
        print("\nfonds : pas de fonds.json, relancer la preuve avec --beds")
        return
    print("\némergence (dB) : joueur de 18 kg contre 4, 18, 60 et 230 kg, médiane [pire]")
    for scene, layers in json.loads(path.read_text(encoding="utf-8")).items():
        bed = sum(np.resize(sounds["fond-" + n][0], 12 * RATE) * g for n, g in layers.items())
        under = thirds(bed).mean(axis=0)
        cells = []
        for outcome in OUTCOMES:
            rises = []
            for c in cases:
                if c["kind"] != outcome or c["kg"] != 18.0 or c["inside"]:
                    continue
                for v in range(4):
                    x = np.concatenate([np.zeros(WINDOW // 2), build(c, sounds, v)])
                    rises.append(10.0 * np.log10((thirds(x) / under).max()))
            cells.append(f"{outcome} {np.median(rises):5.1f} [{min(rises):5.1f}]")
        print(f"  {scene:16s} {db(np.sqrt((bed**2).mean())):6.1f} dBFS  " + "  ".join(cells))


def small_speaker(cases, sounds):
    """Blessé et tué sans rien sous 150 Hz : le début, puis la fin (80 à 230 ms)."""
    print("\npetite enceinte (rien sous 150 Hz) : perte, crête, et ce qui reste de 80 à 230 ms (dB)")
    for outcome in ("wounded", "killed"):
        rows = []
        for c in cases:
            if c["kind"] != outcome or c["inside"]:
                continue
            for v in range(4):
                whole = build(c, sounds, v)
                x = high_pass(whole, 150.0)
                env = envelope(x, 20)
                start = int(np.argmax(env > 0.1 * env.max()))
                tail = x[start + int(0.08 * RATE) : start + int(0.23 * RATE)]
                rows.append(
                    [
                        10.0 * np.log10((x**2).sum() / (whole**2).sum()),
                        db(np.abs(x).max()),
                        db(np.sqrt((tail**2).mean())) - db(env.max()),
                    ]
                )
        rows = np.array(rows)
        cells = [f"{np.median(q):6.1f} [{q.min():6.1f} {q.max():6.1f}]" for q in rows.T]
        print(f"  {outcome:10s} " + "  ".join(cells))


def swell(x):
    """Montée (ms, 10 à 90 %) de l'enveloppe sur 20 ms : un choc ou une traction."""
    e = envelope(x, 20)
    first = int(np.argmax(e > 0.1 * e.max()))
    return 1000.0 * (int(np.argmax(e > 0.9 * e.max())) - first) / RATE


def mean_centre(x):
    """Centre du spectre (Hz) de tout le son : une traction ne se juge pas sur 200 ms."""
    power = np.abs(np.fft.rfft(x, 65536)) ** 2
    f = np.fft.rfftfreq(65536, 1.0 / RATE)
    keep = (f > 40.0) & (f < 12000.0)
    return 2.0 ** ((power[keep] * np.log2(f[keep])).sum() / power[keep].sum())


def carcass(folder, sounds, sides, parts):
    """Les cibles de la carcasse. `parts` : les cas de la morsure, pour la sobriété."""
    path = folder / "carcasse.json"
    if not path.is_file():
        print("\ncarcasse : pas de carcasse.json")
        return False
    print("\ncarcasse (spec 054) : [pire, médiane, pire]")
    rows, known = [], {}
    for c in json.loads(path.read_text(encoding="utf-8")):
        for v in range(3):
            row = {k: c.get(k) for k in ("kind", "matter", "hide", "kg", "on_kg", "index", "tugs", "near")}
            row["what"] = c["matter"] + (" cuirasse" if c["hide"] else "")
            # La masse de la carcasse ne change pas une traction : chaque son n'est mesuré qu'une fois.
            key = (json.dumps(c["parts"]), v)
            if key not in known:
                x = build(c, sounds, v)
                whole = np.nonzero(envelope(x) > envelope(x).max() * 10 ** (-1.5))[0]
                known[key] = {"x": x, "centre": mean_centre(x), "swell": swell(x)}
                # Les deux oreilles à part, devant le plafond du bus, comme les issues.
                known[key]["loud"] = both_ears([build(c, side, v) for side in sides])
                known[key] |= {"end": whole[-1] / RATE / SLOWEST, "note": timbre(x)[1]}
            rows.append(row | known[key])

    def some(**want):
        return [q for q in rows if all(q[k] == w for k, w in want.items())]

    for kind in ("grip", "tug", "gave", "let_go", "gulp"):
        for what in sorted({q["what"] for q in some(kind=kind)}):
            cells = []
            for key in ("centre", "loud", "swell", "end", "note"):
                v = [q[key] for q in some(kind=kind, what=what)]
                d = 2 if key == "end" else 0 if key in ("centre", "swell", "note") else 1
                cells.append(f"{key} {min(v):.{d}f} {np.median(v):.{d}f} {max(v):.{d}f}")
            print(f"  {kind:7s} {what:14s} " + " | ".join(cells))

    fine = True
    for kind in ("grip", "tug", "gave"):
        order = ["flesh", "hide", "bone"][: 2 if kind == "gave" else 3]
        cells, worst = [], 99.0
        for low, high in zip(order, order[1:]):
            top = max(q["centre"] for q in some(kind=kind, matter=low))
            ratio = min(q["centre"] for q in some(kind=kind, matter=high)) / top
            worst = min(worst, ratio)
            cells.append(f"{low} / {high} {ratio:.2f}")
        what = ", ".join(cells) + f" (seuil {MATTER_RATIO})"
        fine &= verdict(f"CARCASSE MATIÈRES {kind}", worst >= MATTER_RATIO, what)
    thick = []
    for kind in ("tug", "gave"):
        both = [[q["centre"] for q in some(kind=kind, matter="hide", hide=h)] for h in (0.0, 1.0)]
        size = len(both[0]) // 3
        each = [np.array(b).reshape(size, 3) for b in both]
        thick.append((each[1].min(axis=1) / each[0].max(axis=1)).min())
    what = f"cuirasse / nue, à-coup {thick[0]:.2f}, déchirure {thick[1]:.2f} (seuil {THICK_RATIO})"
    fine &= verdict("CARCASSE PEAUX", min(thick) >= THICK_RATIO, what)

    steps, climbs, bone, over, sober = [], [], [], [], []
    # Une prise à peau nue, à masses égales.
    alive = {
        (c["kg"], c["on_kg"]): c
        for c in parts
        if c["kind"] == "wounded" and not c["inside"] and not c["hide"]
    }
    alive = {k: np.mean([both_ears([build(c, side, v) for side in sides]) for v in range(4)]) for k, c in alive.items()}
    tugs = {}
    for q in some(kind="tug"):
        tugs.setdefault((q["what"], q["kg"], q["on_kg"], q["tugs"]), {}).setdefault(q["index"], []).append(q)
    for (what, kg, on_kg, _), by in tugs.items():
        for i in range(1, len(by)):
            quiet, loud = ([q["loud"] for q in by[k]] for k in (i - 1, i))
            if what == "bone":
                bone.append(max(loud + quiet) - min(loud + quiet))
                continue
            steps.append((min(loud) - max(quiet), what, kg, i, len(by)))
            climbs.append(np.mean([q["centre"] for q in by[i]]) / np.mean([q["centre"] for q in by[i - 1]]))
        tear = [q["loud"] for q in some(kind="gave", what=what, kg=kg, on_kg=on_kg)]
        if tear:
            over.append((min(tear) - max(q["loud"] for q in by[len(by) - 1]), what, kg, on_kg))
            sober.append((alive[kg, on_kg] - np.mean(tear), what, kg, on_kg))
    what = f"{min(steps)[0]:.1f} dB de plus à chaque à-coup au pire (seuil {TIGHTER}), centre"
    what += f" x{min(climbs):.2f} au pire (seuil {TIGHTER_CENTRE}) ; os égal à {max(bone):.1f} dB près"
    good = min(steps)[0] >= TIGHTER and min(climbs) >= TIGHTER_CENTRE and max(bone) <= BONE_EVEN
    fine &= verdict("CARCASSE TENSION", good, what)
    what = f"{min(over)[0]:.1f} dB au-dessus du dernier à-coup au pire (seuil {TEAR_OVER})"
    fine &= verdict("CARCASSE DÉCHIRURE", min(over)[0] >= TEAR_OVER, what)
    what = f"{min(sober)[0]:.1f} dB sous une prise sur le vivant au pire (seuil 0)"
    fine &= verdict("CARCASSE SOBRE", min(sober)[0] >= 0.0, what)
    print(f"  au pire : à-coup {min(steps)[1:]}, déchirure {min(over)[1:]}, sobre {min(sober)[1:]}")
    slow = min(q["swell"] for q in some(kind="tug") if q["matter"] != "bone")
    quick = max(q["swell"] for q in some(kind="gave"))
    what = f"une traction monte en {slow:.0f} ms au moins (seuil {TUG_ATTACK:.0f}),"
    what += f" une déchirure en {quick:.0f} au plus (seuil {TEAR_ATTACK:.0f})"
    good = slow >= TUG_ATTACK and quick <= TEAR_ATTACK
    fine &= verdict("CARCASSE FAUSSE ANNONCE", good, what)
    ends = {k: max(q["end"] for q in some(kind=k)) for k in ("grip", "tug", "gave", "let_go", "gulp")}
    what = ", ".join(f"{k} {v:.2f}" for k, v in ends.items()) + f" s au plus (seuil {TUG_S})"
    fine &= verdict("CARCASSE DÉBORDEMENT", max(ends.values()) < TUG_S, what)
    note = max((q["note"], q["kind"], q["what"]) for q in rows)
    what = f"{note[0]:.0f} % dans un tiers d'octave au plus, {note[1]} {note[2]} (seuil {NOTE_SHARE:.0f})"
    fine &= verdict("CARCASSE SANS NOTE", note[0] <= NOTE_SHARE, what)
    same = []
    for name, takes in sounds.items():
        if name.removeprefix("morsure-").split("-")[0] in ("croc", "tend", "cede", "gorge"):
            same.append((max(alike(a, b) for i, a in enumerate(takes) for b in takes[:i]), name))
    what = f"{max(same)[0]:.2f} au plus, {max(same)[1]} (seuil {ALIKE})"
    fine &= verdict("CARCASSE VARIANTES", max(same)[0] < ALIKE, what)
    return carcass_in_wind(folder, sounds, some) and fine


def carcass_in_wind(folder, sounds, some):
    path = folder / "fonds.json"
    if not path.is_file():
        return verdict("CARCASSE DANS LE VENT", False, "pas de fonds.json, relancer avec --beds")
    fine = True
    for scene, layers in json.loads(path.read_text(encoding="utf-8")).items():
        bed = sum(np.resize(sounds["fond-" + n][0], 12 * RATE) * g for n, g in layers.items())
        under = thirds(bed).mean(axis=0)
        good, cells = True, []
        for kind in ("grip", "tug", "gave", "let_go", "gulp"):
            for what in sorted({q["what"] for q in some(kind=kind)}):
                found = some(kind=kind, what=what, kg=18.0)
                for near in sorted({q["near"] for q in found}) if kind == "tug" else [None]:
                    if near not in (None, 0.25, 0.5, 1.0) or (what == "bone" and near != 1.0):
                        continue
                    rises = [
                        10.0 * np.log10((thirds(np.concatenate([np.zeros(WINDOW // 2), q["x"]])) / under).max())
                        for q in found
                        if near is None or q["near"] == near
                    ]
                    least = HEARD if kind in ("grip", "gave") or near == 1.0 else HEARD_LEAST
                    good &= min(rises) >= least
                    mark = "" if min(rises) >= least else " !"
                    at = f" {near}" if near else ""
                    cells.append(f"{kind} {what}{at} {np.median(rises):.0f} ({min(rises):.0f}){mark}")
        title = f"CARCASSE DANS LE FOND {scene}"
        # L'averse n'est pas une cible : elle est dite, c'est tout.
        if scene.startswith("vent"):
            fine &= verdict(title, good, "; ".join(cells))
        else:
            print(f"{title} (hors cible) : " + "; ".join(cells))
    return fine


KEYS = ["third", "attack", "centre", "middle", "last", "end", "low", "voice", "tail", "loud", "peak"]


def spread(rows, title):
    cells = []
    for key in KEYS:
        v = [r[key] for r in rows]
        cells.append(f"{np.median(v):6.0f} [{min(v):5.0f} {max(v):5.0f}]")
    print(f"{title:22s} " + " ".join(cells))


def gaps(one, two):
    """Écarts de chaque son d'une issue à chaque son d'une autre, en octaves : centre du spectre,
    attaque, instant moyen (décalés de 2 et 5 ms : en dessous, l'oreille ne compte plus), part du
    tiers d'octave le plus fort (une note ou un coup mat) ; puis ce qui reste de 80 à 230 ms, en
    doublements d'amplitude (-30 dB et moins : plus rien)."""
    out = []
    for key, floor in (("centre", 0.0), ("attack", 2.0), ("middle", 5.0), ("third", 0.0)):
        a, b = (np.log2(np.array([r[key] for r in rows]) + floor) for rows in (one, two))
        out.append(np.abs(a[:, None] - b[None, :]))
    a, b = (np.maximum([r["tail"] for r in rows], -30.0) / 6.02 for rows in (one, two))
    out.append(np.abs(a[:, None] - b[None, :]))
    return np.array(out)


def main():
    check_order()
    if sys.argv[1] == "ordre":
        return
    alone = sys.argv[1] == "carcasse"
    folder = Path(sys.argv[-1])
    cases = json.loads((folder / "parts.json").read_text(encoding="utf-8"))
    sounds, sides = {}, ({}, {})
    for path in sorted((folder / "wav").glob("*.wav")):
        a, rate = load(path)
        assert rate == RATE or not path.name.startswith("morsure-"), path
        mono = a.mean(axis=1)
        if rate != RATE:
            at = np.arange(0, len(mono) - 1, rate / RATE)
            mono = np.interp(at, np.arange(len(mono)), mono)
        name = path.stem.rsplit("_", 1)[0]
        sounds.setdefault(name, []).append(mono)
        for ear, side in enumerate(sides):
            x = a[:, ear % a.shape[1]]
            if rate != RATE and not name.startswith("fond-"):
                x = np.interp(np.arange(0, len(x) - 1, rate / RATE), np.arange(len(x)), x)
            side.setdefault(name, []).append(x)

    if alone:
        good = carcass(folder, sounds, sides, cases)
        print(f"\nCARCASSE: {'PASS' if good else 'ECHEC'}")
        sys.exit(0 if good else 1)
    print("variantes : corrélation la plus haute, bord, composante continue, niveau sur 125 ms (dB)")
    for name, takes in sounds.items():
        if not name.startswith("morsure-"):
            continue
        top = 0.0
        for i, a in enumerate(takes):
            for b in takes[:i]:
                n = min(len(a), len(b))
                c = np.fft.irfft(np.fft.rfft(a[:n], 2 * n) * np.conj(np.fft.rfft(b[:n], 2 * n)))
                top = max(top, np.abs(c).max() / np.sqrt((a**2).sum() * (b**2).sum()))
        edge = max(max(abs(a[0]), abs(a[-1])) for a in takes)
        drift = max(abs(a.mean()) for a in takes)
        loud = " ".join(f"{db(envelope(np.pad(a, 4000), 125).max()):6.1f}" for a in takes)
        print(f"  {name:22s} {len(takes)}  {top:.2f}  {edge:.4f}  {drift:.4f}  {loud}")

    print(f"\n{'':22s} " + " ".join(f"{k:>20s}" for k in KEYS))
    for inside in (False, True):
        # Une morsure dans le vide ne mord personne : elle ne s'entend pas de dedans.
        kinds = OUTCOMES[1:] if inside else OUTCOMES
        table = {}
        for outcome in kinds:
            table[outcome] = [
                {**describe(build(c, sounds, v)), "kg": c["kg"], "on": c["on_kg"], "hide": c["hide"]}
                for c in cases
                if c["kind"] == outcome and c.get("inside") == inside
                for v in range(4)
            ]
            spread(table[outcome], ("dedans " if inside else "") + outcome)
        print("  le plus petit écart d'une paire, toutes masses, peaux et variantes (octaves) :")
        for i, a in enumerate(kinds):
            for b in kinds[:i]:
                each = gaps(table[a], table[b])
                print(
                    f"    {b:>10s} / {a:10s} meilleur indice {each.max(axis=0).min():.2f}"
                    f"   centre {each[0].min():.2f} attaque {each[1].min():.2f}"
                    f" instant {each[2].min():.2f} note {each[3].min():.2f} fin {each[4].min():.2f}"
                )
    small_speaker(cases, sounds)
    over_beds(folder, cases, sounds)
    print("\nautres")
    for c in cases:
        if c["kind"] in OUTCOMES:
            continue
        title = f"{c['kind']} {c['kg']:.0f} {c.get('ground', '')} {c.get('glide', '')}"
        spread([describe(build(c, sounds, v)) for v in range(3)], title)
    fine = matter(cases, sounds, sides)
    step = {"parts": [["herbe", -14.0 + 5.0 * np.log10(18.0 / 30.0), (18.0 / 30.0) ** -0.16, 0]]}
    spread([describe(build(step, sounds, v)) for v in range(4)], "repère : pas, 18 kg")
    fine &= carcass(folder, sounds, sides, cases)
    print(f"\nMORSURE: {'PASS' if fine else 'ECHEC'}")
    sys.exit(0 if fine else 1)


main()
