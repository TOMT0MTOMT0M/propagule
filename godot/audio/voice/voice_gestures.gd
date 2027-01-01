extends RefCounted
## Une émotion est un geste : contours de hauteur (multiplicateur de la fondamentale), d'ouverture
## et d'intensité, découpage en syllabes, rugosité ajoutée. Les contours sont des points répartis
## régulièrement sur la durée d'une syllabe, déformés au hasard à chaque cri.

const NAMES: Array[String] = [
	"call", "alert", "fear", "pain", "content", "courtship", "brood", "chosen"
]

## Forme d'attaque d'une note de partition : arche, coup sec, montée, tenue.
const ATTACKS := [
	[0.0, 0.8, 1.0, 0.85, 0.0],
	[0.9, 1.0, 0.55, 0.2, 0.0],
	[0.05, 0.2, 0.45, 0.75, 1.0, 0.9, 0.0],
	[0.0, 0.95, 1.0, 0.95, 0.9, 0.85, 0.8, 0.0],
]

const Reply := preload("res://audio/voice/gestures_reply.gd")

const TABLE := {
	"call":
	{
		"syllables": [1, 2],
		"length": 0.75,
		"gap": 0.18,
		"level": 0.75,
		"pitch": [0.85, 1.12, 1.2, 1.05, 0.8],
		"open": [0.2, 0.85, 1.0, 0.7, 0.25],
		"amp": [0.0, 0.8, 1.0, 0.85, 0.0],
		"rough": 0.0,
		"breath": 0.0,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.0,
	},
	"alert":
	{
		"syllables": [3, 4],
		"length": 0.14,
		"gap": 0.11,
		"level": 0.9,
		"pitch": [1.25, 1.6, 1.45, 1.1],
		"open": [0.4, 1.0, 0.9, 0.3],
		"amp": [0.2, 1.0, 0.8, 0.0],
		"rough": 0.2,
		"breath": 0.0,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.03,
	},
	"fear":
	{
		"syllables": [1, 2],
		"length": 0.8,
		"gap": 0.09,
		"level": 0.92,
		"pitch": [1.35, 2.0, 1.75, 2.1, 1.7, 1.15],
		"open": [0.7, 1.0, 1.0, 0.9, 1.0, 0.5],
		"amp": [0.3, 1.0, 0.8, 1.0, 0.7, 0.0],
		"rough": 0.55,
		"breath": 0.15,
		"pulse_hz": 70.0,
		"pulse": 0.55,
		"step": 0.94,
	},
	"pain":
	{
		"syllables": [1, 1],
		"length": 0.38,
		"gap": 0.1,
		"level": 0.95,
		"pitch": [2.1, 1.8, 1.25, 0.8],
		"open": [1.0, 0.9, 0.6, 0.2],
		"amp": [0.9, 1.0, 0.45, 0.0],
		"rough": 0.45,
		"breath": 0.2,
		"pulse_hz": 95.0,
		"pulse": 0.35,
		"step": 1.0,
	},
	"content":
	{
		"syllables": [2, 3],
		"length": 0.6,
		"gap": 0.2,
		"level": 0.45,
		"pitch": [0.68, 0.76, 0.72, 0.64],
		"open": [0.05, 0.2, 0.15, 0.05],
		"amp": [0.0, 0.8, 0.7, 0.0],
		"rough": 0.05,
		"breath": 0.25,
		"pulse_hz": 24.0,
		"pulse": 0.6,
		"step": 0.97,
	},
	# Un petit de la portée : bref, répété.
	"brood":
	{
		"syllables": [2, 4],
		"length": 0.11,
		"gap": 0.09,
		"level": 0.55,
		"pitch": [0.95, 1.2, 1.3, 1.0],
		"open": [0.3, 0.8, 0.7, 0.2],
		"amp": [0.0, 1.0, 0.7, 0.0],
		"rough": 0.0,
		"breath": 0.08,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.02,
	},
	# Le petit qu'on choisit répond : un seul appel doux qui monte.
	"chosen":
	{
		"syllables": [1, 1],
		"length": 0.7,
		"gap": 0.1,
		"level": 0.5,
		"pitch": [0.82, 0.86, 0.98, 1.18, 1.36, 1.42],
		"open": [0.1, 0.35, 0.55, 0.6, 0.45, 0.2],
		"amp": [0.0, 0.55, 0.85, 1.0, 0.7, 0.0],
		"rough": 0.0,
		"breath": 0.12,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.0,
	},
	# Au calme : une note brève et douce, bouche presque fermée.
	"herd_contact":
	{
		"syllables": [1, 2],
		"length": 0.3,
		"gap": 0.16,
		"level": 0.45,
		"pitch": [0.66, 0.73, 0.76, 0.71, 0.66],
		"open": [0.2, 0.55, 0.7, 0.45, 0.2],
		"amp": [0.0, 0.6, 1.0, 0.6, 0.0],
		"rough": 0.12,
		"breath": 0.35,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 0.97,
	},
	# L'alerte : deux ou trois coups de gorge qui montent, l'urgence dans la rugosité.
	"herd_alert":
	{
		"syllables": [2, 3],
		"length": 0.17,
		"gap": 0.1,
		"level": 0.85,
		"pitch": [0.95, 1.3, 1.35, 1.12, 0.95],
		"open": [0.25, 0.9, 1.0, 0.6, 0.2],
		"amp": [0.0, 0.9, 1.0, 0.6, 0.0],
		"rough": 0.28,
		"breath": 0.05,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.02,
	},
	# La fuite : des cris brefs et hachés, soufflés par la course.
	"herd_flight":
	{
		"syllables": [4, 5],
		"length": 0.085,
		"gap": 0.075,
		"level": 0.75,
		"pitch": [1.2, 1.25, 1.1, 0.95],
		"open": [0.4, 0.85, 0.6, 0.3],
		"amp": [0.0, 1.0, 0.7, 0.3, 0.0],
		"rough": 0.35,
		"breath": 0.4,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 0.97,
	},
	# La menace : un grondement tenu et battu pendant toute l'annonce.
	"herd_threat":
	{
		"syllables": [1, 1],
		"length": 1.45,
		"gap": 0.1,
		"level": 0.95,
		"pitch": [0.66, 0.6, 0.63, 0.69, 0.66],
		"open": [0.15, 0.4, 0.55, 0.6, 0.3],
		"amp": [0.0, 0.6, 0.75, 0.9, 1.0, 0.0],
		"rough": 0.55,
		"breath": 0.2,
		"pulse_hz": 23.0,
		"pulse": 0.6,
		"step": 1.0,
	},
	# Le motif du jeu (audio/music/motif.gd) : quatre notes justes, [demi-tons, secondes].
	"motif":
	{
		"notes": [[0, 0.9], [2, 0.3], [9, 1.2], [7, 1.8]],
		"level": 0.7,
		"open": [0.3, 0.8, 0.6, 0.3],
		"amp": [0.0, 1.0, 0.85, 0.0],
		"rough": 0.0,
		"breath": 0.1,
		"pulse_hz": 0.0,
		"pulse": 0.0,
	},
	"courtship":
	{
		"syllables": [5, 7],
		"length": 0.22,
		"gap": 0.08,
		"level": 0.72,
		"pitch": [0.95, 1.3, 1.1, 1.45],
		"open": [0.3, 0.8, 0.5, 0.9],
		"amp": [0.0, 1.0, 0.75, 0.0],
		"rough": 0.0,
		"breath": 0.05,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.06,
	},
}


## Le geste d'une émotion, dans la table d'ici ou dans celle d'un lot.
static func of(emotion: String) -> Dictionary:
	for table: Dictionary in [TABLE, Reply.TABLE]:
		if table.has(emotion):
			return table[emotion]
	push_error("voice: no gesture for %s" % emotion)
	return TABLE["call"]


static func sample(curve: PackedFloat32Array, x: float) -> float:
	var at := clampf(x, 0.0, 1.0) * (curve.size() - 1)
	var i := mini(int(at), curve.size() - 2)
	return lerpf(curve[i], curve[i + 1], smoothstep(0.0, 1.0, at - i))


## Le plan d'un cri : liste de syllabes avec début, durée, contours tirés au hasard.
static func plan(emotion: String, size_scale: float, rng: RandomNumberGenerator) -> Array:
	var gesture: Dictionary = of(emotion)
	if gesture.has("notes"):
		return _sung(gesture)
	var count := rng.randi_range(gesture.syllables[0], gesture.syllables[1])
	var out := []
	var at := 0.02
	var drift := 1.0
	for s in count:
		var length := float(gesture.length) * size_scale * rng.randf_range(0.75, 1.3)
		var pitch := PackedFloat32Array()
		for v: float in gesture.pitch:
			pitch.append(v * drift * rng.randf_range(0.9, 1.1))
		var open := PackedFloat32Array()
		for v: float in gesture.open:
			open.append(clampf(v * rng.randf_range(0.8, 1.15), 0.0, 1.0))
		var amp := PackedFloat32Array(gesture.amp)
		var level: float = rng.randf_range(0.7, 1.0)
		if emotion == "courtship" and s % 2 == 1:
			level *= 0.75
			length *= 0.6
		out.append(
			{"at": at, "length": length, "pitch": pitch, "open": open, "amp": amp, "level": level}
		)
		at += length + float(gesture.gap) * size_scale * rng.randf_range(0.6, 1.7)
		drift *= float(gesture.step) * rng.randf_range(0.96, 1.04)
	return out


## Le rythme d'un genre posé sur le geste : les syllabes viennent de la partition `score` (voir
## `voice_body.gd`), les contours de hauteur et d'ouverture restent ceux de l'émotion.
static func scored(
	score: Array, syllables: Array, size_scale: float, rng: RandomNumberGenerator
) -> Array:
	var last: Dictionary = syllables[-1]
	var stretch := clampf(sqrt((float(last.at) + float(last.length)) / 1.2), 0.75, 1.25)
	stretch *= clampf(sqrt(size_scale), 0.85, 1.15)
	var out := []
	for i in score.size():
		var note: Array = score[i]
		var mood: Dictionary = syllables[i % syllables.size()]
		var pitch := PackedFloat32Array()
		for p in 5:
			var x := p / 4.0
			var felt := lerpf(1.0, sample(mood.pitch, x), 0.5)
			pitch.append(felt * lerpf(note[3], note[4], x) * rng.randf_range(0.95, 1.05))
		var at := float(note[0]) * stretch * rng.randf_range(0.96, 1.04)
		(
			out
			. append(
				{
					"at": 0.02 + at,
					"length": float(note[1]) * stretch * rng.randf_range(0.88, 1.14),
					"pitch": pitch,
					"open": mood.open.duplicate(),
					"amp": PackedFloat32Array(ATTACKS[note[5]]),
					"level": float(note[2]) * rng.randf_range(0.85, 1.0),
				}
			)
		)
	return out


## Une figure écrite note par note, [début s, durée s, force, hauteurs, intensités] : la forme
## d'appel d'une espèce. L'ouverture de la bouche reste celle du geste.
static func figured(notes: Array, moods: Array, rng: RandomNumberGenerator) -> Array:
	var out := []
	for i in notes.size():
		var note: Array = notes[i]
		var mood: Dictionary = moods[i % moods.size()]
		var pitch := PackedFloat32Array()
		for v: float in note[3]:
			pitch.append(v * rng.randf_range(0.97, 1.03))
		(
			out
			. append(
				{
					"at": 0.02 + float(note[0]) * rng.randf_range(0.97, 1.03),
					"length": float(note[1]) * rng.randf_range(0.93, 1.08),
					"pitch": pitch,
					"open": mood.open.duplicate(),
					"amp": PackedFloat32Array(note[4]),
					"level": float(note[2]) * rng.randf_range(0.9, 1.0),
				}
			)
		)
	return out


## Un chant accordé : rien n'est tiré au hasard, les hauteurs sont des rapports exacts.
static func _sung(gesture: Dictionary) -> Array:
	var out := []
	var at := 0.02
	for note: Array in gesture.notes:
		var ratio := pow(2.0, float(note[0]) / 12.0)
		var length := float(note[1]) * 0.92
		(
			out
			. append(
				{
					"at": at,
					"length": length,
					"pitch": PackedFloat32Array([ratio, ratio]),
					"open": PackedFloat32Array(gesture.open),
					"amp": PackedFloat32Array(gesture.amp),
					"level": 1.0,
				}
			)
		)
		at += float(note[1])
	return out


## Le geste teinté par l'état (faim, froid, peur, fatigue) : souffle, rugosité, niveau.
static func colored(emotion: String, body: RefCounted) -> Dictionary:
	var gesture: Dictionary = of(emotion).duplicate()
	var hunger: float = body.hunger
	var cold: float = body.cold
	var fear: float = body.fear
	var fatigue: float = body.fatigue
	gesture.breath = float(gesture.breath) + 0.3 * cold + 0.1 * fear + 0.14 * fatigue
	gesture.rough = float(gesture.rough) + 0.45 * fear
	gesture.level = float(gesture.level) * (1.0 - 0.32 * fatigue) * (1.0 - 0.1 * hunger)
	if fear > 0.0 and float(gesture.pulse) == 0.0 and not gesture.has("notes"):
		gesture.pulse_hz = 70.0
		gesture.pulse = 0.4 * fear
	return gesture


## Applique au plan l'accent de l'espèce puis l'état. Le chant accordé (motif) n'est pas touché.
static func shape(syllables: Array, emotion: String, body: RefCounted) -> Array:
	if of(emotion).has("notes"):
		return syllables
	var tempo: float = body.tempo
	var accent: PackedFloat32Array = body.accent
	var hunger: float = body.hunger
	var cold: float = body.cold
	var fear: float = body.fear
	var fatigue: float = body.fatigue
	var stretch := (
		tempo
		* (1.0 - 0.38 * cold)
		* (1.0 - 0.15 * fear)
		* (1.0 + 0.45 * fatigue)
		* (1.0 + 0.2 * hunger)
	)
	var pause := tempo * (1.0 + 0.3 * cold) * (1.0 - 0.45 * fear) * (1.0 + 0.8 * fatigue)
	var out := []
	var at := 0.02
	var before := 0.0
	for i in syllables.size():
		var syllable: Dictionary = syllables[i]
		var from: float = syllable.at
		var length: float = syllable.length
		if i > 0:
			at += maxf(from - before, 0.02) * pause
		before = from + length
		var pitch: PackedFloat32Array = syllable.pitch.duplicate()
		for p in pitch.size():
			var x := float(p) / maxi(pitch.size() - 1, 1)
			if accent.size() > 1 and emotion != "chosen":
				pitch[p] *= sample(accent, x)
			pitch[p] *= (1.0 + 0.3 * fear) * (1.0 - 0.2 * fatigue)
			pitch[p] *= 1.0 - 0.14 * fatigue * x
			pitch[p] *= 1.0 + hunger * (0.1 - 0.26 * x)
		var open: PackedFloat32Array = syllable.open.duplicate()
		for p in open.size():
			open[p] *= 1.0 - 0.35 * fatigue
		var shaped := syllable.duplicate()
		shaped.at = at
		shaped.length = length * stretch
		shaped.pitch = pitch
		shaped.open = open
		out.append(shaped)
		at += length * stretch
	return out
