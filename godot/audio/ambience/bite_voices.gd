extends RefCounted
## Recettes de la morsure (`bite_sound.gd`, `docs/son/morsure.md`), calculées par la banque dans un
## fil de travail. À part du nœud : régler un niveau ne recalcule rien.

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
