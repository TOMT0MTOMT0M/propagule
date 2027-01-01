extends RefCounted
## Gestes de voix : ce que la bête répond, mordue comprise. Même forme que `voice_gestures.gd`, qui
## lit cette table. `figure` pose sur chaque geste la forme de l'espèce (`herd_form.gd`) et la
## manière de son tempérament (`docs/son/voix-des-troupeaux.md`).

const Form := preload("res://audio/voice/herd_form.gd")

const HURT := "hurt"
const REOPENED := "reopened"
const STRUGGLE := "struggle"
const HUFF := "huff"
const DEATH := "death"
const CHARGE := "charge"
const YIELD := "yield"
const WAVER := "waver"

## Les voix de la morsure, calculées pour les seules espèces dont une bête est assez près
## (`herd_voices.gd`, `PREPARE_M`). Les trois autres attendent `prepare_answers`.
const BITE_KINDS: Array[String] = [HURT, STRUGGLE, HUFF, DEATH, REOPENED]
## Toutes, dans l'ordre du calcul.
const KINDS: Array[String] = [HURT, STRUGGLE, HUFF, DEATH, REOPENED, CHARGE, YIELD, WAVER]
const VARIANTS := {
	HURT: 4,
	REOPENED: 3,
	STRUGGLE: 4,
	HUFF: 3,
	DEATH: 3,
	CHARGE: 3,
	YIELD: 3,
	WAVER: 3,
}
## Longueurs et silences d'une prise à l'autre : une bête ne crie jamais deux fois pareil. La charge
## garde sa durée.
const LENGTHS: Array[float] = [1.0, 0.82, 1.18, 0.93]
## Harmoniques tirées de la voix elle-même : sans elles, un formant tombé sur la note n'en laisse
## qu'une sinusoïde. Part paire (l'onde redressée) et part impaire (l'onde écrasée).
const EDGE := Vector2(2.6, 0.5)
const EDGE_S := 0.008
## Un cri de douleur est clair : une cloche de 1 à 3 kHz (centre, largeur) l'amène vers cette part
## d'énergie au-dessus de 1 kHz, en montant de tant de dB au plus. Les petites y sont déjà.
const BRIGHT_HZ := 1800.0
const BRIGHT_Q := 0.8
const BRIGHT_SHARE := 0.5
const BRIGHT_MOST_DB := 6.0
## Ce que l'onde redressée laisse de grave sous la voix (Hz).
const FLOOR_HZ := 80.0
## Entre deux bêtes : la charge et la morsure passent devant tout (`herd_voices.gd`, `PRIORITY`).
const PRIORITY := {
	HUFF: 1,
	YIELD: 1,
	STRUGGLE: 2,
	WAVER: 2,
	CHARGE: 5,
	HURT: 6,
	REOPENED: 6,
	DEATH: 7,
}
## Dans la gorge d'une même bête : ce qui pèse plus coupe le reste, et l'efface s'il attendait.
## L'effort passe entre la fuite (2) et la menace (3), pour ne pas effacer un grondement qui attend.
const THROAT := {
	HUFF: 1.0,
	STRUGGLE: 2.5,
	WAVER: 4.0,
	YIELD: 5.0,
	CHARGE: 6.0,
	HURT: 7.0,
	REOPENED: 7.0,
	DEATH: 8.0,
}
const LUFS := {
	HUFF: -28.0,
	STRUGGLE: -24.0,
	YIELD: -25.0,
	WAVER: -23.0,
	CHARGE: -17.0,
	HURT: -19.5,
	REOPENED: -20.0,
	DEATH: -24.0,
}
const CEILING_HZ := {
	STRUGGLE: 560.0,
	YIELD: 640.0,
	WAVER: 480.0,
	CHARGE: 620.0,
	HURT: 1300.0,
	REOPENED: 820.0,
	DEATH: 520.0,
}
const TOP_HZ := {
	HUFF: 1800.0,
	STRUGGLE: 2400.0,
	YIELD: 2200.0,
	WAVER: 2600.0,
	CHARGE: 3000.0,
	HURT: 5000.0,
	REOPENED: 3000.0,
	DEATH: 3500.0,
}
const LIFT := 0.8
## Volume (dB) d'une réponse au joueur qui se montre : par cran de force, et quand il a trop servi.
## La charge n'est jamais adoucie.
const GAP_DB := 1.0
const WEAR_DB := -5.0
## Fondu d'entrée (s) d'un cri de douleur : plus sec que les autres.
const HURT_RISE_S := 0.016
## L'annonce de la règle dure 1,6 s : la voix culmine à 1,4 s et se tait à 1,54 s, avant le départ.
const CHARGE_PEAK_S := 1.4
const CHARGE_END_S := 1.54
## Elle part de tant de dB sous son sommet, et son battement presse de x à y coups par seconde.
const CHARGE_CLIMB_DB := 12.0
const CHARGE_EVEN_S := 0.08
const CHARGE_BEAT_HZ := Vector2(5.0, 19.0)
const CHARGE_BEAT_DEPTH := 0.62
## Souffle : longueur (s) et bande (Hz) à 40 kg.
const BREATH_S := 0.38
const BREATH_HZ := Vector2(170.0, 620.0)

## Le dernier souffle : l'air passe la voix de tant de dB, dans une bande (Hz, à 40 kg) dont le haut
## se referme de y à z. Une bande étroite sonnerait comme une note.
const LAST_AIR_DB := 3.5
const LAST_AIR_HZ := Vector3(200.0, 3000.0, 1800.0)

## `core_sim::fauna::Temperament` : craintive, territoriale (rude), chasseuse (vive), sociable
## (calme). `pitch` : hauteur ; `tempo` : longueur des notes ; `gap` : silence entre elles ;
## `breath`, `rough` : ajoutés au geste ; `pulse`, `pulse_hz` : battement de la gorge.
const MANNERS: Array[Dictionary] = [
	{
		"pitch": 1.32,
		"tempo": 0.72,
		"gap": 1.0,
		"breath": 0.55,
		"rough": 0.0,
		"pulse": 0.0,
		"pulse_hz": 0.0
	},
	{
		"pitch": 0.76,
		"tempo": 1.25,
		"gap": 1.0,
		"breath": 0.05,
		"rough": 0.4,
		"pulse": 0.7,
		"pulse_hz": 26.0
	},
	{
		"pitch": 1.0,
		"tempo": 0.78,
		"gap": 0.55,
		"breath": 0.0,
		"rough": 0.28,
		"pulse": 0.65,
		"pulse_hz": 46.0
	},
	{
		"pitch": 0.94,
		"tempo": 1.2,
		"gap": 1.35,
		"breath": 0.12,
		"rough": 0.0,
		"pulse": 0.0,
		"pulse_hz": 0.0
	},
]
## Tempérament inconnu : la sociable.
const PLAIN := 3

const SOFT := [0.0, 0.7, 1.0, 0.65, 0.3, 0.0]
const FADING := [0.0, 1.0, 0.62, 0.34, 0.14, 0.0]

const TABLE := {
	# Mordue : un cri court, qui part haut et retombe.
	"herd_hurt":
	{
		"syllables": [1, 1],
		"length": 0.34,
		"gap": 0.1,
		"level": 0.95,
		"pitch": [1.6, 1.9, 1.65, 1.3, 1.0],
		"open": [0.8, 1.0, 0.9, 0.6, 0.25],
		"amp": [0.0, 1.0, 0.9, 0.5, 0.0],
		"rough": 0.4,
		"breath": 0.1,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.0,
	},
	# La plaie rouverte : plus bas, plus long, cassé en deux, l'air manque.
	"herd_reopened":
	{
		"syllables": [2, 2],
		"length": 0.4,
		"gap": 0.08,
		"level": 0.8,
		"pitch": [1.1, 1.2, 1.0, 0.8, 0.64],
		"open": [0.6, 0.8, 0.6, 0.4, 0.2],
		"amp": [0.0, 1.0, 0.7, 0.4, 0.0],
		"rough": 0.55,
		"breath": 0.55,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 0.9,
	},
	# Elle se débat : des coups d'effort, gorge serrée.
	"herd_struggle":
	{
		"syllables": [3, 3],
		"length": 0.1,
		"gap": 0.1,
		"level": 0.6,
		"pitch": [0.7, 0.74, 0.66, 0.56],
		"open": [0.15, 0.35, 0.25, 0.1],
		"amp": [0.0, 1.0, 0.6, 0.0],
		"rough": 0.4,
		"breath": 0.5,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 0.97,
	},
	# La mort : une voix qui lâche à mi-chemin ; l'air seul finit (`expire`).
	"herd_death":
	{
		"syllables": [1, 1],
		"length": 0.95,
		"gap": 0.1,
		"level": 0.5,
		"pitch": [0.9, 0.86, 0.76, 0.62, 0.5],
		"open": [0.3, 0.5, 0.4, 0.25, 0.1],
		"amp": [0.0, 1.0, 0.72, 0.36, 0.08, 0.0, 0.0, 0.0, 0.0],
		"rough": 0.1,
		"breath": 0.9,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.0,
	},
	# La charge : tout monte, la bouche s'ouvre. La durée exacte est posée par `herd_voices.gd`.
	"herd_charge":
	{
		"syllables": [1, 1],
		"length": 1.75,
		"gap": 0.1,
		"level": 0.95,
		"pitch": [0.55, 0.6, 0.72, 0.95, 1.35],
		"open": [0.1, 0.25, 0.45, 0.75, 1.0],
		"amp": [0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0],
		"rough": 0.3,
		"breath": 0.12,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.0,
	},
	# Céder : bas, bref, qui s'éteint.
	"herd_yield":
	{
		"syllables": [1, 1],
		"length": 0.5,
		"gap": 0.1,
		"level": 0.4,
		"pitch": [0.86, 0.82, 0.74, 0.64, 0.56],
		"open": [0.3, 0.4, 0.25, 0.15, 0.05],
		"amp": [0.0, 1.0, 0.62, 0.34, 0.14, 0.0],
		"rough": 0.0,
		"breath": 0.25,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 0.95,
	},
	# Hésiter : une menace qui monte de cinq demi-tons et se coupe net, puis l'air retenu.
	"herd_waver":
	{
		"syllables": [2, 2],
		"length": 0.32,
		"gap": 0.2,
		"level": 0.7,
		"pitch": [0.6, 0.63, 0.7, 0.79, 0.86],
		"open": [0.1, 0.25, 0.4, 0.5],
		"amp": [0.0, 0.55, 0.75, 0.85, 0.9, 0.95, 1.0, 1.0, 1.0, 1.0, 0.0],
		"rough": 0.35,
		"breath": 0.4,
		"pulse_hz": 0.0,
		"pulse": 0.0,
		"step": 1.0,
	},
}


static func manner(temperament: int) -> Dictionary:
	var known := temperament >= 0 and temperament < MANNERS.size()
	return MANNERS[temperament if known else PLAIN]


## La figure d'une réponse, pour `VoiceBody.figure`.
static func figure(
	form: Dictionary, kind: String, mass_kg: float, temperament: int, index: int
) -> Dictionary:
	var gesture: Dictionary = TABLE["herd_" + kind]
	var how := manner(temperament)
	var size := clampf(pow(mass_kg / 40.0, 0.08), 0.85, 1.3)
	var tempo: float = float(how["tempo"]) * LENGTHS[index % LENGTHS.size()]
	var gap: float = float(how["gap"]) * LENGTHS[index % LENGTHS.size()]
	var long := size * tempo
	var curve: Array = Form.CURVES[form["contour"]]
	var notes: Array = []
	match kind:
		HURT:
			# Le sens du cri reste celui de la douleur : l'espèce ne fait que l'incliner.
			notes = [[0.0, 0.34 * long, 1.0, _drawn(gesture, curve, 0.3), gesture["amp"]]]
		REOPENED:
			var broken := _drawn(gesture, curve, 0.2)
			var rest := broken.map(func(v: float) -> float: return v * 0.72)
			var after: float = (0.42 * tempo + 0.07 * gap) * size
			notes = [
				[0.0, 0.42 * long, 1.0, broken, gesture["amp"]],
				[after, 0.36 * long, 0.55, rest, FADING],
			]
		STRUGGLE:
			var at := 0.0
			for i in 3:
				var pitch := _drawn(gesture, curve, 0.15)
				notes.append([at, 0.1 * long, 1.0 - 0.14 * i, pitch, gesture["amp"]])
				at += (0.1 * tempo + (0.09 + 0.05 * i) * gap) * size
		CHARGE:
			# Ni la taille ni l'espèce ne changent la durée : le joueur s'y fie.
			var rise := _drawn(gesture, curve, 0.12)
			notes = [[0.0, gesture["length"], 1.0, rise, gesture["amp"]]]
		WAVER:
			var start: float = (0.3 * tempo + 0.16 * gap) * size
			var held := [0.6, 0.6, 0.58, 0.55]
			notes = [
				[0.0, 0.3 * long, 1.0, _drawn(gesture, curve, 0.05), gesture["amp"]],
				[start, 0.34 * long, 0.6, held, SOFT],
			]
		_:
			var length: float = float(gesture["length"]) * long
			notes = [[0.0, length, 1.0, _drawn(gesture, curve, 0.2), gesture["amp"]]]
	for note: Array in notes:
		note[3] = note[3].map(func(v: float) -> float: return v * float(how["pitch"]))
	return {"notes": notes, "voice": _voice(gesture, form, how, kind)}


## Les hauteurs du geste, inclinées par le contour de l'espèce (`depth` : 0 rien, 1 tout).
static func _drawn(gesture: Dictionary, curve: Array, depth: float) -> Array:
	var felt: Array = gesture["pitch"]
	var out: Array = []
	for i in felt.size():
		var x := float(i) / (felt.size() - 1) * (curve.size() - 1)
		var j := mini(int(x), curve.size() - 2)
		out.append(float(felt[i]) * (1.0 + depth * (lerpf(curve[j], curve[j + 1], x - j) - 1.0)))
	return out


## Le geste, la manière du tempérament, puis une trace du timbre de l'espèce.
static func _voice(
	gesture: Dictionary, form: Dictionary, how: Dictionary, kind: String
) -> Dictionary:
	var breath: float = float(gesture["breath"]) + float(how["breath"])
	var rough: float = float(gesture["rough"]) + float(how["rough"])
	var timbre: String = form["timbre"]
	if timbre == "soufflee":
		breath += 0.2
	elif timbre == "rapee":
		rough += 0.12
	var pulse: float = how["pulse"]
	# Une mourante ne gronde pas ; la charge a son propre battement (`climb`).
	if kind == DEATH or kind == CHARGE:
		pulse = 0.0
	return {"breath": breath, "rough": rough, "pulse": pulse, "pulse_hz": how["pulse_hz"]}


## Prise suivante : jamais une des deux dernières jouées. `heard` : clé -> les deux dernières.
static func take(count: int, heard: Dictionary, key: String, rng: RandomNumberGenerator) -> int:
	var recent: Array = heard.get(key, [])
	var free := range(count).filter(func(i: int) -> bool: return i not in recent)
	var index: int = free[rng.randi_range(0, free.size() - 1)]
	heard[key] = ([index] + recent).slice(0, 2)
	return index


## Rend à la voix ses harmoniques, au même volume à tout instant.
static func enrich(out: PackedFloat32Array, rate: int) -> void:
	var follow := 1.0 - exp(-1.0 / (EDGE_S * rate))
	var level := 0.0
	for n in out.size():
		var x := out[n]
		level += follow * (absf(x) - level)
		var size := maxf(level, 1e-6)
		out[n] = x + EDGE.x * (absf(x) - level) + EDGE.y * size * tanh(4.0 * x / size)


## La charge : la force monte jusqu'au sommet, le battement presse, puis tout tombe. Durée exacte.
static func climb(samples: PackedFloat32Array, rate: int) -> PackedFloat32Array:
	var out := samples.slice(0, int(CHARGE_END_S * rate))
	out.resize(int(CHARGE_END_S * rate))
	# Les bosses de la voix d'abord aplanies : le sommet tombe à l'heure dans toutes les prises.
	var loud := 0.0
	var follow := 1.0 - exp(-1.0 / (CHARGE_EVEN_S * rate))
	for v in out:
		loud = maxf(loud, absf(v))
	var level := 0.25 * loud
	for n in out.size():
		level += follow * (absf(out[n]) - level)
		out[n] /= maxf(level, 0.05 * loud)
	var beat := 0.0
	for n in out.size():
		var at := float(n) / rate
		var x := minf(at / CHARGE_PEAK_S, 1.0)
		beat += CHARGE_BEAT_HZ.x * pow(CHARGE_BEAT_HZ.y / CHARGE_BEAT_HZ.x, x) / rate
		var pulse := 1.0 - CHARGE_BEAT_DEPTH * pow(0.5 + 0.5 * cos(TAU * beat), 2.0)
		var fall := 1.0 - smoothstep(CHARGE_PEAK_S, CHARGE_END_S, at)
		out[n] *= db_to_linear(-CHARGE_CLIMB_DB * pow(1.0 - x, 0.55)) * pulse * fall
	return out


## Trop forte : un ébrouement bas et posé, de l'air sans voix. Large bande, plus sombre chez les
## grosses et les gorges lâches.
static func breath(
	form: Dictionary, mass_kg: float, temperament: int, index: int, own_seed: int, rate: int
) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = own_seed
	var length := BREATH_S * pow(mass_kg / 40.0, 0.08) * sqrt(float(manner(temperament)["tempo"]))
	length *= LENGTHS[index % LENGTHS.size()] * rng.randf_range(0.96, 1.04)
	var top := rng.randf_range(0.22, 0.36)
	var band := Vector3(BREATH_HZ.x, BREATH_HZ.y, BREATH_HZ.y) * _darkness(form, mass_kg)
	return _air(int(length * rate), band, top, rng, rate)


static func _darkness(form: Dictionary, mass_kg: float) -> float:
	return pow(mass_kg / 40.0, -0.12) * pow(float(Form.PLACES[form["place"]]), 0.5)


## De l'air, sans voix : `band` (bas, haut au début, haut à la fin, en Hz), sommet à la part `top`.
static func _air(
	frames: int, band: Vector3, top: float, rng: RandomNumberGenerator, rate: int
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(frames)
	var low := 1.0 - exp(-TAU * band.x / rate)
	var high := 1.0 - exp(-TAU * band.y / rate)
	var a := 0.0
	var b := 0.0
	var floor_a := 0.0
	var gust := 0.0
	for n in out.size():
		var x := float(n) / out.size()
		if band.z != band.y and n % 64 == 0:
			high = 1.0 - exp(-TAU * lerpf(band.y, band.z, x) / rate)
		a += high * (rng.randf_range(-1.0, 1.0) - a)
		b += high * (a - b)
		floor_a += low * (b - floor_a)
		# L'air tremble un peu, sans battre.
		gust += 0.0015 * (rng.randf_range(-1.0, 1.0) - gust)
		var swell := smoothstep(0.0, top, x) * pow(1.0 - smoothstep(top, 1.0, x), 1.3)
		out[n] = (b - floor_a) * swell * clampf(1.0 + 9.0 * gust, 0.5, 1.5)
	return out


## Meurt : l'air couvre la voix dès le début, et finit sans elle. Une voix tenue jusqu'au bout, avec
## ses harmoniques, serait un gémissement d'homme.
static func expire(
	out: PackedFloat32Array, form: Dictionary, mass_kg: float, own_seed: int, rate: int
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = own_seed
	var air := _air(out.size(), LAST_AIR_HZ * _darkness(form, mass_kg), 0.12, rng, rate)
	var voiced := 1e-12
	var blown := 1e-12
	for n in out.size() / 2:
		voiced += out[n] * out[n]
		blown += air[n] * air[n]
	var gain := sqrt(voiced / blown) * db_to_linear(LAST_AIR_DB)
	for n in out.size():
		out[n] += gain * air[n]
