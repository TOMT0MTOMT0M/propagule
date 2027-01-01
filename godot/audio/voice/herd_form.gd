extends RefCounted
## La forme des quatre appels d'une espèce, tirée de sa graine et de son corps : nombre de coups,
## rythme, sens du contour, part de souffle ou de râpe, place des formants. Le sens d'un appel ne
## change pas (contact bref et doux, alerte nette, fuite hachée, menace tenue) ; son dessin, si.

const RHYTHMS: Array[String] = ["long", "deux", "trois", "coup-tenue", "tenue-coup"]
const CONTOURS: Array[String] = ["monte", "descend", "cloche", "saut"]
const TIMBRES: Array[String] = ["claire", "soufflee", "rapee"]
const PACES: Array[String] = ["reguliere", "par-paires", "pressee"]
## Déplacement des formants : gorge lâche, telle quelle, serrée.
const PLACES: Array[float] = [0.78, 1.0, 1.28]

const CURVES := {
	"monte": [0.78, 0.9, 1.05, 1.22, 1.36],
	"descend": [1.36, 1.22, 1.05, 0.9, 0.78],
	"cloche": [0.82, 1.15, 1.36, 1.12, 0.8],
	"saut": [0.8, 0.8, 0.84, 1.36, 1.38],
}
## D'un coup au suivant, la hauteur suit le sens du contour.
const STEPS := {"monte": 1.1, "descend": 0.9, "cloche": 1.0, "saut": 1.18}
## Alerte : [début, durée, force] de chaque coup.
const ALERTS := {
	"long": [[0.0, 0.6, 1.0]],
	"deux": [[0.0, 0.17, 1.0], [0.3, 0.17, 0.95]],
	"trois": [[0.0, 0.09, 1.0], [0.15, 0.09, 0.95], [0.3, 0.1, 0.9]],
	"coup-tenue": [[0.0, 0.08, 0.85], [0.17, 0.46, 1.0]],
	"tenue-coup": [[0.0, 0.4, 0.9], [0.52, 0.1, 1.0]],
}
const HIT := [0.0, 1.0, 0.85, 0.55, 0.0]
const HELD := [0.0, 0.8, 1.0, 0.9, 0.0]
const SOFT := [0.0, 0.9, 1.0, 0.7, 0.35, 0.0]


static func draw(species_seed: int, body: RefCounted) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("herd form %d" % species_seed)
	var rhythm := RHYTHMS[rng.randi_range(0, RHYTHMS.size() - 1)]
	# Une très grosse gorge ne hache pas trois coups serrés.
	var mass_kg: float = body.mass_kg
	if rhythm == "trois" and mass_kg > 600.0:
		rhythm = "coup-tenue"
	var timbre := TIMBRES[rng.randi_range(0, TIMBRES.size() - 1)]
	# Un mangeur de chair a la voix plus volontiers râpeuse.
	var diet: float = body.diet
	if diet > 0.6 and rng.randf() < 0.5:
		timbre = "rapee"
	return {
		"rhythm": rhythm,
		"contour": CONTOURS[rng.randi_range(0, CONTOURS.size() - 1)],
		"timbre": timbre,
		"place": rng.randi_range(0, PLACES.size() - 1),
		"pace": PACES[rng.randi_range(0, PACES.size() - 1)],
		"hits": rng.randi_range(4, 6),
		"roll_hz": rng.randf_range(15.0, 31.0),
	}


## La figure d'un appel, pour `VoiceBody.figure`.
static func figure(form: Dictionary, kind: String, mass_kg: float) -> Dictionary:
	var size := clampf(pow(mass_kg / 40.0, 0.08), 0.85, 1.3)
	var curve: Array = CURVES[form["contour"]]
	var step: float = STEPS[form["contour"]]
	var voice := {}
	var timbre: String = form["timbre"]
	match timbre:
		"claire":
			voice = {"breath": 0.02, "rough": 0.0, "pulse": 0.0}
		"soufflee":
			voice = {"breath": 0.6, "rough": 0.1, "pulse": 0.0}
		"rapee":
			voice = {"breath": 0.08, "rough": 0.5, "pulse_hz": 38.0, "pulse": 0.6}
	var rhythm: String = form["rhythm"]
	var pace: String = form["pace"]
	var notes: Array = []
	match kind:
		"alert":
			var drawn: Array = ALERTS[form["rhythm"]]
			for i in drawn.size():
				var long: bool = float(drawn[i][1]) > 0.3
				var pitch := _scaled(curve, 1.0, pow(step, i))
				notes.append(_note(drawn[i], size, pitch, HELD if long else HIT))
		"contact":
			# Une attaque de gorge, basse et brève, puis la note qui porte le dessin de l'espèce.
			var soft := _scaled(curve, 0.7, 0.92)
			notes.append([0.0, 0.07, 0.75, _scaled(curve, 0.0, 0.68), HIT])
			notes.append([0.1 * size, 0.3 * size, 1.0, soft, SOFT])
			if rhythm in ["deux", "trois"]:
				notes.append([0.5 * size, 0.16 * size, 0.7, _scaled(soft, 1.0, step), SOFT])
			voice["rough"] = minf(float(voice["rough"]), 0.2)
			voice["pulse"] = 0.0
		"flight":
			var at := 0.0
			for i in int(form["hits"]):
				var pitch := _scaled(curve, 0.6, 1.15 * pow(step, 0.5 * i))
				notes.append([at * size, 0.075 * size, 1.0 - 0.06 * i, pitch, HIT])
				match pace:
					"reguliere":
						at += 0.15
					"par-paires":
						at += 0.1 if i % 2 == 0 else 0.27
					"pressee":
						at += 0.22 * pow(0.8, i) + 0.03
			voice["breath"] = float(voice["breath"]) + 0.2
		"threat":
			var low := _scaled(curve, 0.45, 0.64)
			notes.append([0.0, 1.45, 1.0, low, [0.0, 0.6, 0.75, 0.9, 1.0, 0.0]])
			voice["rough"] = maxf(float(voice["rough"]), 0.45)
			voice["pulse"] = 0.6
			voice["pulse_hz"] = form["roll_hz"]
	return {"notes": notes, "voice": voice}


static func _note(drawn: Array, size: float, pitch: Array, amp: Array) -> Array:
	return [float(drawn[0]) * size, float(drawn[1]) * size, drawn[2], pitch, amp]


## `depth` écrase (vers 1) ou garde le relief du contour ; `by` le transpose.
static func _scaled(curve: Array, depth: float, by: float) -> Array:
	return curve.map(func(v: float) -> float: return (1.0 + depth * (v - 1.0)) * by)
