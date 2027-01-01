extends RefCounted
## Recettes de la morsure (`bite_sound.gd`, `docs/son/morsure.md`), calculées par la banque dans un
## fil de travail. À part du nœud : régler un niveau ne recalcule rien. La carcasse qu'on mange
## (spec 054) est à la fin : `croc` la prise, `tend` la traction, `cede` la chair qui part.

const Canvas := preload("res://audio/sound_canvas.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")

## Dans la banque : `morsure-<nom>_<variante>`, et le nombre de variantes.
const PREFIX := "morsure-"
const FAMILIES := {
	"elan": 3,
	"claque": 4,
	"bute": 4,
	"derobe": 4,
	"prise": 4,
	"poids": 3,
	"lache": 3,
	"choc": 3,
	"chute": 3,
	"traine-souple": 2,
	"traine-grain": 2,
	"traine-dur": 2,
	"croc-peau": 3,
	"croc-chair": 3,
	"croc-os": 3,
	"tend-peau-0": 3,
	"tend-peau-1": 3,
	"tend-peau-2": 3,
	"tend-cuir-0": 3,
	"tend-cuir-1": 3,
	"tend-cuir-2": 3,
	"tend-chair": 3,
	"tend-os": 4,
	"cede-peau": 3,
	"cede-chair": 3,
	"cede-cuir": 3,
	"gorge": 3,
}
## Tirage de ces familles : un bruit si court peut tomber sur une note. Ceux-ci n'en ont pas, dehors
## comme dedans (`bite_measure.py`, `TIMBRE`) ; à reprendre si leur recette change.
const DRAWS := {"prise": 32, "choc": 91}


## Les noms à donner à la banque avant de jouer.
static func names() -> Array[String]:
	var all: Array[String] = []
	for family: String in FAMILIES:
		for i: int in FAMILIES[family]:
			all.append("%s%s_%d" % [PREFIX, family, i])
	return all


## `name` sans son préfixe : `claque_2`.
static func render_bite(name: String, random_seed: int) -> AudioStreamWAV:
	var parts := name.rsplit("_", true, 1)
	var recipes := {
		"elan": _lunge_air,
		"claque": _clack,
		"bute": _knock,
		"derobe": _slither,
		"prise": _hold,
		"poids": _weight,
		"lache": _let_go,
		"choc": _jolt,
		"chute": _drop_dead,
		"croc-peau": _pierce_hide,
		"croc-chair": _sink_in_flesh,
		"croc-os": _hit_bone,
		"tend-peau-0": _stretch.bind(0, false),
		"tend-peau-1": _stretch.bind(1, false),
		"tend-peau-2": _stretch.bind(2, false),
		"tend-cuir-0": _stretch.bind(0, true),
		"tend-cuir-1": _stretch.bind(1, true),
		"tend-cuir-2": _stretch.bind(2, true),
		"tend-chair": _draw_flesh,
		"tend-os": _scrape,
		"cede-peau": _rip_hide.bind(false),
		"cede-chair": _part_flesh,
		"cede-cuir": _rip_hide.bind(true),
		"gorge": _gulp,
	}
	var recipe: Callable = recipes.get(parts[0], _slide.bind(parts[0]))
	return recipe.call(parts[1].to_int(), random_seed + int(DRAWS.get(parts[0], 0)))


static func _lunge_air(variant: int, random_seed: int) -> AudioStreamWAV:
	# Le cou part : un peu d'air et de peau, sans voix.
	var length: float = [0.075, 0.068, 0.08][variant]
	var c := Canvas.new(0.09, 32000, random_seed)
	var tone := func(t: float) -> float: return 850.0 + 900.0 * t / length
	c.noise(0.002, length, tone, Voices._arc(length, 0.6), 0.35, true)
	Voices._soften(c, 2400.0)
	Voices._lift(c, 500.0)
	return c.to_stream(false, 0.5, 1.1, 0.0)


static func _clack(variant: int, random_seed: int) -> AudioStreamWAV:
	# Dents sur dents, rien entre elles : un choc bref, la seconde rangée juste après, puis l'air
	# pris dans la gueule vide qui s'échappe et s'éteint. Aucun rebond, aucun grave.
	var gap: float = [0.007, 0.011, 0.005, 0.009][variant]
	var puff: float = [0.023, 0.026, 0.021, 0.0245][variant]
	var c := Canvas.new(0.16, 32000, random_seed)
	var ring := c.rng.randf_range(0.93, 1.07)
	for row: Array in [[0.006, 1.0], [0.006 + gap, 0.6]]:
		Voices._tick(c, row[0], 2900.0 * ring, 0.0022, row[1], 0.0, 0.7)
		c.ping(row[0], 1650.0 * ring, 0.005, 0.5 * float(row[1]), 0.0, 0.0, 0.0002)
		c.ping(row[0], 2650.0 * ring, 0.0035, 0.4 * float(row[1]), 0.0, 0.0, 0.0002)
	var tone := func(t: float) -> float: return ring * (2500.0 - 7500.0 * t)
	c.noise(0.008, 0.13, tone, Voices._pluck(0.004, puff, 1.05), 0.4, true)
	Voices._lift(c, 800.0)
	return c.to_stream(false, 0.5, 2.4, 0.0)


static func _knock(variant: int, random_seed: int) -> AudioStreamWAV:
	# Les dents butent : un coup sec et court dans une masse qui ne bouge pas, et la mâchoire
	# rebondit une fois. Rien ne glisse, rien ne tient.
	var again: float = [0.04, 0.034, 0.045, 0.037][variant]
	var c := Canvas.new(0.15, 32000, random_seed)
	var hz: float = [560.0, 515.0, 605.0, 535.0][variant]
	for hit: Array in [[0.006, 1.0, 1.0], [0.006 + again, 0.42, 1.12]]:
		var at: float = hit[0]
		var level: float = hit[1]
		c.ping(at, hz * float(hit[2]), 0.007, 0.8 * level, 0.0, 0.0, 0.0003)
		c.ping(at, hz * 2.37 * float(hit[2]), 0.004, 0.5 * level, 0.0, 0.0, 0.0002)
		Voices._tick(c, at, 1500.0, 0.002, 0.9 * level, 0.0, 0.7)
		Voices._tick(c, at, 520.0, 0.005, 0.9 * level)
	Voices._soften(c, 4200.0)
	Voices._lift(c, 200.0)
	return c.to_stream(false, 0.5, 1.2, 0.0)


static func _slither(variant: int, random_seed: int) -> AudioStreamWAV:
	# La peau se dérobe sous les dents : aucun choc, un frottement qui enfle et monte. Elle colle,
	# lâche, colle encore, jamais au même pas : sans ces accrocs, ce serait de l'air, comme l'élan.
	var length: float = [0.18, 0.165, 0.195, 0.175][variant]
	var c := Canvas.new(0.23, 32000, random_seed)
	var from := c.rng.randf_range(750.0, 880.0)
	var swell := func(t: float) -> float:
		var x := t / length
		return smoothstep(0.0, 0.5, x) * (1.0 - smoothstep(0.62, 1.0, x))
	var climb := func(t: float) -> float: return from + 950.0 * pow(t / length, 1.5)
	var drag := func(t: float) -> float: return 0.24 * float(swell.call(t))
	c.noise(0.004, length, climb, drag, 0.55, true)
	var at := 0.008
	while at < length:
		var hold := c.rng.randf_range(0.009, 0.034)
		var level: float = float(swell.call(at)) * c.rng.randf_range(0.45, 1.0)
		var hz: float = float(climb.call(at)) * c.rng.randf_range(0.8, 1.25)
		c.noise(at, hold * 1.5, hz, Voices._pluck(0.001, hold * 0.24, 2.2 * level), 0.4, true)
		Voices._tick(c, at, hz * 1.3, 0.002, 0.7 * level)
		at += hold
	Voices._soften(c, 3800.0)
	Voices._lift(c, 900.0)
	return c.to_stream(false, [0.72, 0.65, 0.6, 0.85][variant], 1.6, 0.0)


## De la chair qui encaisse : un bruit large, éteint en 10 à 15 ms, et la masse derrière, à peine
## plus longue. Aucune note : un seul sinus amorti suffit à faire un tambour.
static func _flesh(c: Canvas, at: float, hz: float, die: float, level: float) -> void:
	c.noise(at, die * 7.0, hz, Voices._pluck(0.003, die, 1.6 * level))
	c.noise(at, die * 5.0, hz * 2.4, Voices._pluck(0.002, die * 0.6, 0.45 * level))
	c.noise(at, die * 8.0, hz * 0.45, Voices._pluck(0.004, die * 1.2, 1.0 * level))


static func _hold(variant: int, random_seed: int) -> AudioStreamWAV:
	# La gueule se ferme sur de la chair : un coup mat, amorti aussitôt, puis la peau tendue, à peine
	# audible, qui tient jusqu'à ce que les dents lâchent (`RELEASE_S`).
	var c := Canvas.new(0.34, 32000, random_seed)
	var hz: float = [420.0, 370.0, 480.0, 445.0][variant]
	_flesh(c, 0.004, hz, [0.0085, 0.011, 0.008, 0.01][variant], 2.6)
	var taut := func(t: float) -> float:
		return 0.01 * smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.25, 0.3, t))
	c.noise(0.03, 0.3, c.wander(0.3, 0.03, 900.0, 1500.0), taut, 0.4, true)
	var at := 0.05
	while at < 0.24:
		var level := 0.015 * c.rng.randf_range(0.3, 1.0)
		var die := c.rng.randf_range(0.0015, 0.004)
		Voices._tick(c, at, c.rng.randf_range(650.0, 2300.0), die, level)
		at += 0.007 + 0.05 * pow(c.rng.randf(), 1.6)
	Voices._soften(c, 3000.0)
	Voices._lift(c, 85.0)
	return c.to_stream(false, [0.727, 0.6, 0.673, 0.591][variant], 4.5, 0.0)


static func _weight(variant: int, random_seed: int) -> AudioStreamWAV:
	# La même prise, plus profonde ; puis le corps cède et pèse, en deux couches qui s'éteignent
	# ensemble : le grave, et la chair (200 à 350 Hz) qu'une petite enceinte rend encore.
	var hz: float = [390.0, 350.0, 430.0][variant]
	var give: float = [0.1, 0.115, 0.09][variant]
	var c := Canvas.new(0.42, 32000, random_seed)
	_flesh(c, 0.004, hz, [0.01, 0.0115, 0.009][variant], 7.0)
	var sink := func(t: float) -> float: return 105.0 - 90.0 * t
	c.noise(give, 0.3, sink, Voices._pluck(0.025, 0.06, 1.6), 0.5)
	var flesh := func(t: float) -> float: return 330.0 - 420.0 * t
	c.noise(give, 0.28, flesh, Voices._pluck(0.022, 0.055, 1.6), 0.5, true)
	Voices._soften(c, 1800.0)
	Voices._lift(c, 75.0)
	return c.to_stream(false, [0.82, 0.88, 0.84][variant], 6.0, 0.0)


static func _let_go(variant: int, random_seed: int) -> AudioStreamWAV:
	# Les dents ressortent : la peau file entre elles et se referme. Elle ne se déchire pas.
	var length: float = [0.07, 0.085, 0.06][variant]
	var c := Canvas.new(0.12, 32000, random_seed)
	var tone := func(t: float) -> float: return 1500.0 - 500.0 * t / length
	c.noise(0.004, length, tone, Voices._arc(length, 0.5), 0.5, true)
	Voices._tick(c, 0.004 + length * 0.8, 1300.0, 0.0025, 0.35)
	Voices._soften(c, 3000.0)
	Voices._lift(c, 700.0)
	return c.to_stream(false, 0.5, 1.1, 0.0)


static func _jolt(variant: int, random_seed: int) -> AudioStreamWAV:
	# Notre propre tronc encaisse : le même coup de chair, bien plus bas, sans résonance.
	var c := Canvas.new(0.28, 32000, random_seed)
	_flesh(c, 0.014, [430.0, 380.0, 480.0][variant], [0.017, 0.018, 0.016][variant], 1.0)
	Voices._soften(c, 1200.0)
	Voices._lift(c, 50.0)
	return c.to_stream(false, 0.9, 7.0, 0.0)


static func _drop_dead(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un corps mou se pose : l'épaule, le tronc, puis la tête et les pattes, sans rebond.
	var trunk: float = [0.085, 0.1, 0.075][variant]
	var limbs: float = [0.27, 0.31, 0.24][variant]
	var c := Canvas.new(0.62, 32000, random_seed)
	for hit: Array in [[0.005, 0.55, 420.0], [trunk, 1.0, 300.0], [limbs, 0.3, 480.0]]:
		var at: float = hit[0]
		var level: float = hit[1]
		_flesh(c, at, float(hit[2]) * c.rng.randf_range(0.9, 1.1), 0.018, level)
	c.noise(limbs + 0.07, 0.15, 300.0, Voices._pluck(0.006, 0.02, 0.22), 0.3)
	Voices._soften(c, 2200.0)
	Voices._lift(c, 55.0)
	return c.to_stream(false, 0.8, 4.0, 0.0)


static func _slide(variant: int, random_seed: int, kind: String) -> AudioStreamWAV:
	# Le flanc freine sur le sol et s'arrête : herbe couchée, grains poussés ou pierre raclée.
	var length: float = [0.5, 0.58][variant]
	var c := Canvas.new(0.62, 32000, random_seed)
	var rough := c.wander(length, 0.03, 0.5, 1.0)
	var brake := func(t: float) -> float:
		return (
			float(rough.call(t)) * smoothstep(0.0, 0.05, t) * pow(maxf(1.0 - t / length, 0.0), 1.6)
		)
	var tone := Vector2(380.0, 800.0)
	var grit := Vector2(900.0, 2400.0)
	var count := 40
	if kind == "traine-grain":
		tone = Vector2(900.0, 1700.0)
		grit = Vector2(1500.0, 3200.0)
		count = 110
	elif kind == "traine-dur":
		tone = Vector2(260.0, 560.0)
		grit = Vector2(700.0, 2000.0)
		count = 18
		var modes := [[240.0, 0.0025, 0.8], [650.0, 0.0016, 0.6], [1300.0, 0.001, 0.25]]
		c.grind(0.004, length, c.wander(length, 0.05, 160.0, 320.0), brake, modes, 0.0, 0.9)
	c.noise(0.004, length, c.wander(length, 0.05, tone.x, tone.y), brake, 0.35, true)
	for i in count:
		var x := pow(c.rng.randf(), 1.5)
		var level := 0.3 * (1.0 - x) * c.rng.randf()
		var side := c.rng.randf_range(-0.3, 0.3)
		Voices._tick(c, 0.02 + x * length, c.rng.randf_range(grit.x, grit.y), 0.0016, level, side)
	Voices._soften(c, 3200.0)
	Voices._lift(c, 120.0)
	return c.to_stream(false, 0.5, 1.2, 0.0)


# --- La carcasse qu'on mange ---


## Une crête fixe ferait varier la force d'une variante à l'autre : on fixe les 125 ms les plus
## fortes (`loud`, amplitude efficace), et la crête suit.
static func _even(c: Canvas, drive: float, loud: float) -> AudioStreamWAV:
	var top := 0.0001
	for i in c.frames:
		top = maxf(top, maxf(absf(c.left[i]), absf(c.right[i])))
	var shape := drive / top
	var step := c.rate / 200
	var sums := PackedFloat32Array([0.0])
	var total := 0.0
	var most := 0.0
	for i in c.frames:
		var v := tanh(c.left[i] * shape)
		var w := tanh(c.right[i] * shape)
		total += 0.5 * (v * v + w * w)
		if (i + 1) % step == 0:
			sums.append(total)
			most = maxf(most, total - sums[maxi(sums.size() - 26, 0)])
	var heard := sqrt(maxf(most, 1e-9) / (25.0 * step)) / tanh(drive)
	return c.to_stream(false, minf(loud / heard, 0.95), drive, 0.0)


## Une traction : elle enfle en tremblant, puis s'éteint avant l'à-coup suivant. Sans attaque :
## un départ sec dirait « cédé ».
static func _pull(c: Canvas, length: float, level: float) -> Callable:
	var shiver := c.wander(length, 0.06, 0.85, 1.0)
	return func(t: float) -> float:
		# Le sommet tombe au même instant dans toutes : la peau et ses plaques s'ajoutent toujours
		# de la même façon, et un à-coup ne passe pas le suivant par hasard.
		var bell := smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.42, length, t))
		return level * bell * float(shiver.call(t))


static func _pierce_hide(variant: int, random_seed: int) -> AudioStreamWAV:
	# Les crocs entrent : la peau porte d'abord, puis perce en deux points, presque ensemble.
	var hz: float = [640.0, 580.0, 690.0][variant]
	var gap: float = [0.011, 0.015, 0.009][variant]
	var c := Canvas.new(0.16, 32000, random_seed)
	_flesh(c, 0.004, hz, 0.0075, 1.6)
	for hit: Array in [[0.014, 1.0], [0.014 + gap, 0.7]]:
		var pop := Voices._pluck(0.0008, 0.0035, 1.5 * float(hit[1]))
		c.noise(hit[0], 0.03, hz * c.rng.randf_range(1.35, 1.6), pop, 0.3, true)
	Voices._soften(c, 3200.0)
	Voices._lift(c, 220.0)
	return _even(c, 2.5, 0.12)


static func _sink_in_flesh(variant: int, random_seed: int) -> AudioStreamWAV:
	# Plus de peau : les dents s'enfoncent dans une masse molle. Sourd, sans rien qui perce.
	var c := Canvas.new(0.18, 32000, random_seed)
	_flesh(c, 0.004, [265.0, 235.0, 290.0][variant], [0.014, 0.016, 0.013][variant], 1.5)
	Voices._soften(c, 900.0)
	Voices._lift(c, 90.0)
	return _even(c, 2.5, 0.13)


static func _hit_bone(variant: int, random_seed: int) -> AudioStreamWAV:
	# Les dents rencontrent l'os : deux coups durs et secs, et rien ne s'enfonce.
	var gap: float = [0.019, 0.026, 0.015][variant]
	var c := Canvas.new(0.14, 32000, random_seed)
	for hit: Array in [[0.004, 1.0], [0.004 + gap, 0.55]]:
		for mode: Array in [[1500.0, 0.003, 1.0], [2300.0, 0.0022, 1.0], [3400.0, 0.0015, 0.5]]:
			var hz: float = float(mode[0]) * c.rng.randf_range(0.93, 1.07)
			var ring := Voices._pluck(0.0004, mode[1], float(mode[2]) * float(hit[1]))
			c.noise(hit[0], float(mode[1]) * 7.0, hz, ring, 0.7, true)
	Voices._lift(c, 900.0)
	return _even(c, 2.5, 0.08)


static func _stretch(variant: int, random_seed: int, tight: int, plated: bool) -> AudioStreamWAV:
	# La peau se tend entre les dents et ce qui la retient : elle colle et glisse, de plus en plus
	# serré et un peu plus haut à mesure qu'elle raidit. Aucune fibre ne claque : ce serait céder.
	# `plated` : des écailles ou des plaques frottent par-dessus, plus lentes et plus dures. Dans le
	# même son : en deux couches, le hasard de leur rencontre effaçait un à-coup sur quatre.
	var c := Canvas.new(0.68, 32000, random_seed)
	var length: float = [0.64, 0.61, 0.66][variant]
	var pitch: float = [590.0, 650.0, 725.0][tight]
	var hz := pitch * c.rng.randf_range(0.97, 1.03)
	var pace: float = [42.0, 66.0, 100.0][tight]
	var speed := func(t: float) -> float: return pace * (0.75 + 0.6 * t / length)
	var modes := [[hz, 0.0019, 1.0], [hz * 1.62, 0.0013, 0.8], [hz * 2.3, 0.0009, 0.4]]
	c.grind(0.004, length, speed, _pull(c, length, 1.0), modes, 0.0, 0.85)
	var tone := func(t: float) -> float: return hz * (0.95 + 0.2 * t / length)
	c.noise(0.004, length, tone, _pull(c, length, 0.07), 0.45, true)
	if plated:
		var plates := [[1340.0, 0.0015, 1.0], [1910.0, 0.0012, 1.0], [2580.0, 0.0009, 0.5]]
		var slow := c.wander(length, 0.1, 0.7 * pace, 0.95 * pace)
		c.grind(0.004, length, slow, _pull(c, length, 1.75), plates, 0.0, 0.6)
	Voices._soften(c, 3200.0)
	Voices._lift(c, 320.0)
	return _even(c, 2.0, 0.11 if plated else 0.1)


static func _draw_flesh(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un muscle qu'on tire ne fait presque rien entendre : un froissement grave et mou, sans accroc
	# net. Ni goutte ni bulle.
	var c := Canvas.new(0.68, 32000, random_seed)
	var length: float = [0.63, 0.6, 0.65][variant]
	var low: float = [250.0, 225.0, 275.0][variant]
	var tone := c.wander(length, 0.08, low * 0.85, low * 1.25)
	c.noise(0.004, length, tone, _pull(c, length, 0.7), 0.1, true)
	var modes := [[low * 0.85, 0.003, 1.0], [low * 1.5, 0.002, 0.9], [low * 2.6, 0.0014, 0.6]]
	c.grind(0.004, length, c.wander(length, 0.07, 45.0, 85.0), _pull(c, length, 0.4), modes)
	Voices._soften(c, 1100.0)
	Voices._lift(c, 110.0)
	return _even(c, 1.6, 0.1)


static func _scrape(variant: int, random_seed: int) -> AudioStreamWAV:
	# Les dents raclent l'os : des coups de râpe courts et secs, séparés, toujours pareils. Rien ne
	# se tend, donc rien ne promet de céder.
	var c := Canvas.new(0.6, 32000, random_seed)
	var at := 0.006
	var strokes: Array = [
		[0.15, 0.05, 0.13, 0.06, 0.1],
		[0.11, 0.06, 0.17, 0.05, 0.09],
		[0.17, 0.07, 0.11, 0.04, 0.12],
		[0.13, 0.05, 0.1, 0.06, 0.15],
	][variant]
	for i in strokes.size():
		var length: float = strokes[i]
		if i % 2 == 0:
			var modes := [[2100.0, 0.0006, 1.0], [2950.0, 0.0005, 1.0], [3800.0, 0.0004, 0.7]]
			var push := Voices._pluck(0.006, length * 0.45, 1.0)
			c.grind(at, length, c.wander(length, 0.03, 85.0, 170.0), push, modes, 0.0, 0.8)
			c.noise(at, length, 2600.0, Voices._pluck(0.006, length * 0.4, 0.25), 0.2, true)
		at += length
	Voices._soften(c, 6000.0)
	Voices._lift(c, 950.0)
	return _even(c, 2.5, 0.1)


## Une rafale de fibres qui lâchent : beaucoup de petites, quelques grosses, serrées au début puis
## de plus en plus rares. `tone` : x et y, hauteur au début et à la fin (Hz).
static func _burst(
	c: Canvas, at: float, length: float, count: int, tone: Vector2, die: float
) -> void:
	for i in count:
		var x := pow(c.rng.randf(), 1.7)
		var hz := lerpf(tone.x, tone.y, x) * c.rng.randf_range(0.8, 1.25)
		var level := minf(0.16 * pow(maxf(c.rng.randf(), 0.01), -0.6), 1.0) * (1.0 - 0.7 * x)
		Voices._tick(c, at + x * length, hz, die * c.rng.randf_range(0.6, 1.6), level, 0.0, 0.8)


static func _rip_hide(variant: int, random_seed: int, plated: bool) -> AudioStreamWAV:
	# La peau cède d'un coup : la première fibre, l'avalanche des autres, puis le bord qui se
	# détend, sourd. Net et court : pas de liquide, rien ne gicle. `plated` : les plaques se
	# décrochent l'une après l'autre.
	var length: float = [0.2, 0.235, 0.17][variant]
	var c := Canvas.new(0.44, 32000, random_seed)
	_flesh(c, 0.004, 680.0, 0.008, 1.1)
	_burst(c, 0.006, length, 90, Vector2(1050.0, 680.0), 0.0032)
	var tone := func(t: float) -> float: return 980.0 - 1100.0 * t
	c.noise(0.006, length * 1.2, tone, Voices._pluck(0.004, length * 0.35, 0.5), 0.35, true)
	_flesh(c, 0.03 + length, [340.0, 310.0, 370.0][variant], 0.012, 0.35)
	var at := 0.005
	for i in 9 + variant if plated else 0:
		var level := 6.5 * c.rng.randf_range(0.5, 1.0) * pow(0.86, i)
		var hz := c.rng.randf_range(1500.0, 2300.0)
		c.noise(at, 0.03, hz, Voices._pluck(0.0006, 0.004, level), 0.6, true)
		at += c.rng.randf_range(0.006, 0.024)
	Voices._soften(c, 4000.0 if plated else 3000.0)
	Voices._lift(c, 200.0)
	return _even(c, 2.2, 0.17)


static func _part_flesh(variant: int, random_seed: int) -> AudioStreamWAV:
	# La chair ouverte se sépare entre ses faisceaux : mat, grave, bref, puis le morceau qui vient.
	var length: float = [0.15, 0.18, 0.13][variant]
	var c := Canvas.new(0.38, 32000, random_seed)
	_flesh(c, 0.004, 330.0, 0.014, 1.2)
	_burst(c, 0.008, length, 34, Vector2(480.0, 300.0), 0.006)
	c.noise(0.01, length * 1.3, 360.0, Voices._pluck(0.006, length * 0.4, 0.6), 0.35, true)
	_flesh(c, 0.03 + length, [230.0, 210.0, 250.0][variant], 0.014, 0.4)
	Voices._soften(c, 1100.0)
	Voices._lift(c, 95.0)
	return _even(c, 2.2, 0.14)


static func _gulp(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un gros morceau descend : la gorge se ferme, le morceau passe, tout se relâche. Trois temps
	# mats, aucune bulle.
	var second: float = [0.1, 0.12, 0.09][variant]
	var third: float = [0.33, 0.36, 0.3][variant]
	var c := Canvas.new(0.5, 32000, random_seed)
	_flesh(c, 0.006, 360.0, 0.01, 0.5)
	var slide := func(t: float) -> float: return 330.0 - 600.0 * t
	c.noise(second, 0.2, slide, Voices._arc(0.19, 1.0), 0.45, true)
	_flesh(c, second + 0.05, 240.0, 0.02, 0.5)
	_flesh(c, third, 300.0, 0.013, 0.55)
	Voices._soften(c, 900.0)
	Voices._lift(c, 100.0)
	return _even(c, 1.6, 0.06)
