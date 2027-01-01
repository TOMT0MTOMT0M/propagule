# gdlint: disable=max-file-lines
extends RefCounted
## Recettes de l'ouverture et du monde extérieur : bruit filtré, matières, souffles. Aucune note
## tenue : les corps vibrants sont excités par du bruit et leur hauteur dérive sans cesse.
## Les animaux de l'an 6200 sont inventés.

const Canvas := preload("res://audio/sound_canvas.gd")
const Cell := preload("res://audio/sound_voices.gd")
const VoiceBody := preload("res://audio/voice/voice_body.gd")
const VoiceSynth := preload("res://audio/voice/voice_synth.gd")

## Coupure (Hz) posée sur chaque appel au rendu : sans elle les petits corps crépitent.
const AIR_HZ := {
	"echassier": 5000.0,
	"sac": 3000.0,
	"siffleur": 4600.0,
	"stridulant": 5200.0,
	"nocturne": 3500.0,
	"troupeau": 3500.0,
}
## Corps types de la faune d'ambiance : [geste, mesures lues par `VoiceBody.from_body`].
## « troupeau » n'appelle que pendant le passage d'un troupeau.
const FAUNA := {
	"echassier":
	[
		"call",
		{"mass_kg": 3.0, "neck_m": 0.34, "head_m": 0.11, "diet": 0.65, "plan": "biped"},
	],
	"sac":
	[
		"call",
		{
			"mass_kg": 200.0,
			"neck_m": 0.5,
			"head_m": 0.55,
			"diet": "herbivore",
			"plan": "quadruped",
			"sac_litres": 22.0,
			"mouth_open": 0.45,
		},
	],
	"siffleur":
	[
		"courtship",
		{"mass_kg": 0.2, "neck_m": 0.02, "head_m": 0.035, "diet": 0.3, "plan": "flyer"},
	],
	"stridulant": ["call", {"mass_kg": 1.0, "diet": 0.4, "plan": "hexapod"}],
	"nocturne":
	[
		"call",
		{
			"mass_kg": 8.0,
			"neck_m": 0.08,
			"head_m": 0.16,
			"diet": 0.8,
			"plan": "quadruped",
			"sac_litres": 0.9,
			"mouth_open": 0.3,
		},
	],
	"troupeau":
	[
		"call",
		{"mass_kg": 90.0, "neck_m": 0.6, "head_m": 0.35, "diet": "herbivore", "plan": "quadruped"},
	],
}

## Niveau du souffle des étoiles filantes, face à leur note.
const METEOR_AIR := 0.95
## Surfaces de pas reconnues.
## Familles dont la recette est dans un fichier à côté (chargé au rendu : il hérite de celui-ci).
const MOTION_RECIPES := "res://audio/ambience/motion_voices.gd"
const MOTION_FAMILIES: Array[String] = [
	"dig_earth", "unearth", "scurry", "scrape_pierre", "scrape_bois", "scrape_metal", "bump"
]
## Recettes du monde ouvert, dans un fichier à côté ; leurs noms commencent par `ouvert-`.
const OPEN_RECIPES := "res://audio/ambience/open_voices.gd"
## Recettes de la morsure ; leurs noms commencent par `morsure-`.
const BITE_RECIPES := "res://audio/ambience/bite_voices.gd"
const SURFACES: Array[String] = [
	"herbe", "boue", "neige", "pierre", "eau", "sable", "mousse", "cendre", "vase", "galets"
]


static func render(name: String) -> AudioStreamWAV:
	if name.begins_with("faune-"):
		return _fauna_call(name)
	if name.begins_with("ouvert-"):
		return load(OPEN_RECIPES).new().render_open(name.trim_prefix("ouvert-"), hash(name))
	if name.begins_with("morsure-"):
		return load(BITE_RECIPES).render_bite(name.trim_prefix("morsure-"), hash(name))
	var parts := name.rsplit("_", true, 1)
	var family := name
	var variant := 0
	if parts.size() == 2 and parts[1].is_valid_int():
		family = parts[0]
		variant = parts[1].to_int()
	var recipes: Object = load(MOTION_RECIPES).new() if family in MOTION_FAMILIES else new()
	return recipes.call("_" + family, variant, hash(name))


static func _arc(length: float, level: float) -> Callable:
	return Cell._arc(length, level)


static func _pluck(attack: float, decay: float, level: float) -> Callable:
	return Cell._pluck(attack, decay, level)


## Poussière de petits chocs de bruit : feuilles, gouttes sur une feuille, cristaux.
static func _grains(
	c: Canvas, length: float, count: int, low: float, high: float, decay: float, amp: float
) -> void:
	for i in count:
		var at := c.rng.randf() * (length - 0.1)
		var level := amp * pow(c.rng.randf(), 3.0)
		var fade := _pluck(0.0003, decay * c.rng.randf_range(0.5, 2.0), level)
		var pan := c.rng.randf_range(-0.9, 0.9)
		c.noise(at, decay * 5.0, c.rng.randf_range(low, high), fade, 0.4, true, pan)


## Deux bruits indépendants à gauche et à droite : une masse d'air large, qui ondule.
static func _air(
	c: Canvas, length: float, step: float, cutoff: Vector2, level: Vector2, res: float, band: bool
) -> void:
	for side: float in [-0.8, 0.8]:
		c.noise(
			0.0,
			length,
			c.wander(length, step, cutoff.x, cutoff.y),
			c.wander(length, step * 1.3, level.x, level.y),
			res,
			band,
			side
		)


# --- Ouverture ---


func _space(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le vide : presque rien, une pression très grave qui respire.
	var c := Canvas.new(22.0, 22050, random_seed)
	_air(c, 22.0, 3.5, Vector2(30.0, 75.0), Vector2(0.1, 1.0), 0.3, false)
	for hz: float in [41.0, 63.7]:
		var drift := c.wander(22.0, 2.5, hz * 0.93, hz * 1.07)
		c.resonate(0.0, 22.0, drift, 0.09, c.wander(22.0, 3.0, 0.0, 0.35))
	c.fold_loop(3.0)
	return c.to_stream(true, 0.7, 1.3, 0.0)


func _entry(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La traversée de l'air : un souffle épais, des paquets de turbulence qui cognent.
	var c := Canvas.new(17.0, 22050, random_seed)
	_air(c, 17.0, 0.5, Vector2(120.0, 700.0), Vector2(0.35, 1.0), 0.15, false)
	_air(c, 17.0, 0.23, Vector2(500.0, 2200.0), Vector2(0.0, 0.3), 0.35, true)
	for i in 90:
		var at := c.rng.randf() * 16.5
		var puff := _pluck(0.01, c.rng.randf_range(0.02, 0.09), c.rng.randf_range(0.2, 1.1))
		c.noise(at, 0.4, c.rng.randf_range(90.0, 260.0), puff, 0.4, false, c.rng.randf() - 0.5)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.75, 1.8, 0.001)


func _altitude(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Vent de haut : des voix d'air étroites qui glissent, sans obstacle.
	var c := Canvas.new(19.0, 22050, random_seed)
	_air(c, 19.0, 1.4, Vector2(250.0, 900.0), Vector2(0.2, 0.8), 0.45, true)
	_air(c, 19.0, 0.9, Vector2(900.0, 1900.0), Vector2(0.0, 0.25), 0.7, true)
	_air(c, 19.0, 2.1, Vector2(80.0, 200.0), Vector2(0.2, 0.9), 0.1, false)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.7, 1.4, 0.001)


func _surf(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Ressac : chaque vague enfle, casse, puis se retire en crépitant sur le sable.
	var c := Canvas.new(29.0, 32000, random_seed)
	_air(c, 29.0, 1.7, Vector2(150.0, 420.0), Vector2(0.08, 0.2), 0.1, false)
	var at := 0.3
	while at < 23.0:
		var size := c.rng.randf_range(0.45, 1.0)
		var pan := c.rng.randf_range(-0.5, 0.5)
		var rise := c.rng.randf_range(0.9, 1.7)
		var swell := func(t: float) -> float: return 180.0 + 1500.0 * pow(t / rise, 2.0)
		var grow := func(t: float) -> float: return size * 0.7 * pow(t / rise, 2.5)
		c.noise(at, rise, swell, grow, 0.1, false, pan)
		var foam := func(t: float) -> float: return 600.0 + 3600.0 * exp(-t * 1.6)
		for side: float in [-0.7, 0.7]:
			c.noise(at + rise, 3.2, foam, _pluck(0.05, 0.75, size * 0.8), 0.1, false, pan + side)
		c.noise(at + rise, 0.9, 130.0, _pluck(0.02, 0.2, size), 0.3, false, pan)
		for i in 130:
			var x := pow(c.rng.randf(), 1.4)
			var level := 0.25 * size * (1.0 - x) * c.rng.randf()
			Cell._snap(c, at + rise + 0.3 + 3.0 * x, level, pan + c.rng.randf_range(-0.5, 0.5))
		at += rise + c.rng.randf_range(1.8, 3.6)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.8, 1.5, 0.001)


func _lapping(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Au ras de l'eau : clapots, petites poches d'air, gouttes d'embruns.
	var c := Canvas.new(15.0, 32000, random_seed)
	for i in 38:
		var at := c.rng.randf() * 12.0
		var length := c.rng.randf_range(0.12, 0.45)
		var pan := c.rng.randf_range(-0.8, 0.8)
		var tone := c.wander(length, 0.07, 300.0, 1400.0)
		c.noise(at, length, tone, _arc(length, c.rng.randf_range(0.2, 0.8)), 0.55, true, pan)
		for k in c.rng.randi_range(1, 5):
			var when := at + c.rng.randf() * length
			Cell._drop(c, when, c.rng.randf_range(350.0, 1500.0), c.rng.randf_range(0.05, 0.3), pan)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.7, 1.3, 0.001)


func _under(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Sous la surface : tout est sourd et proche, quelques bulles lentes.
	var c := Canvas.new(19.0, 22050, random_seed)
	_air(c, 19.0, 2.0, Vector2(70.0, 260.0), Vector2(0.3, 1.0), 0.35, false)
	for i in 80:
		var at := c.rng.randf() * 15.5
		var level := 0.3 * pow(c.rng.randf(), 2.0)
		Cell._drop(c, at, c.rng.randf_range(180.0, 800.0), level, c.rng.randf_range(-0.9, 0.9))
	for i in 130:
		Cell._snap(c, c.rng.randf() * 15.5, 0.06 * pow(c.rng.randf(), 3.0), c.rng.randf() - 0.5)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.75, 1.5, 0.0015)


func _plunge(_variant: int, random_seed: int) -> AudioStreamWAV:
	# L'entrée dans la goutte : la peau de l'eau cède, les bulles remontent autour de l'oreille.
	var c := Canvas.new(2.8, 32000, random_seed)
	c.noise(
		0.0,
		0.5,
		func(t: float) -> float: return 2600.0 * exp(-t * 8.0) + 150.0,
		_pluck(0.03, 0.12, 1.0),
		0.3
	)
	c.noise(0.06, 0.9, 90.0, _pluck(0.02, 0.2, 1.6), 0.4)
	for i in 90:
		var x := pow(c.rng.randf(), 1.8)
		var pan := c.rng.randf_range(-0.9, 0.9)
		var hz := c.rng.randf_range(220.0, 1300.0)
		Cell._drop(c, 0.05 + 2.3 * x, hz, 0.45 * (1.0 - x) * c.rng.randf(), pan)
	return c.to_stream(false, 0.8, 1.5)


func _heart(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un des trois battements : une poche molle qui pousse deux fois l'eau.
	var c := Canvas.new(1.4, 22050, random_seed)
	for hit: Array in [[0.02, 1.0], [0.24, 0.55]]:
		c.noise(hit[0], 0.6, 95.0 + 6.0 * variant, _pluck(0.012, 0.09, hit[1]), 0.55)
		c.noise(hit[0], 0.3, 260.0, _pluck(0.004, 0.035, 0.4 * float(hit[1])), 0.3)
		c.grind(hit[0], 0.12, 70.0, 0.15 * float(hit[1]), Cell._membrane(150.0))
	return c.to_stream(false, 0.8, 1.8)


# --- Monde ---


func _wind(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(23.0, 22050, random_seed)
	_air(c, 23.0, 1.6, Vector2(110.0, 520.0), Vector2(0.15, 1.0), 0.2, false)
	_air(c, 23.0, 0.8, Vector2(350.0, 950.0), Vector2(0.0, 0.3), 0.55, true)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.7, 1.4, 0.0)


func _leaves(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Herbe et feuilles : des bouffées de froissements secs, jamais un chuintement continu.
	var c := Canvas.new(17.0, 32000, random_seed)
	for i in 42:
		var length := c.rng.randf_range(0.5, 2.2)
		var at := c.rng.randf() * (14.0 - length)
		var pan := c.rng.randf_range(-0.8, 0.8)
		var strength := c.rng.randf_range(0.1, 0.7)
		var tone := c.wander(length, 0.15, 2200.0, 4800.0)
		c.noise(at, length, tone, _arc(length, strength * 0.2), 0.2, true, pan)
		for k in int(length * 90.0):
			var when := at + c.rng.randf() * length
			var shape := sin(PI * (when - at) / length)
			var tick := _pluck(0.0002, c.rng.randf_range(0.001, 0.006), strength * shape)
			var side := pan + c.rng.randf_range(-0.2, 0.2)
			c.noise(when, 0.02, c.rng.randf_range(1500.0, 5000.0), tick, 0.5, true, side)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.7, 1.3, 0.0)


func _river(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(21.0, 32000, random_seed)
	_air(c, 21.0, 0.3, Vector2(300.0, 1100.0), Vector2(0.15, 0.6), 0.35, true)
	_air(c, 21.0, 1.1, Vector2(100.0, 250.0), Vector2(0.2, 0.7), 0.2, false)
	for i in 1500:
		var at := c.rng.randf() * 20.7
		var level := 0.22 * pow(c.rng.randf(), 2.5)
		Cell._drop(c, at, c.rng.randf_range(300.0, 2400.0), level, c.rng.randf_range(-0.8, 0.8))
	c.fold_loop(3.0)
	return c.to_stream(true, 0.75, 1.5, 0.0)


func _drizzle(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Gouttes détachées sur des feuilles larges.
	var c := Canvas.new(15.0, 32000, random_seed)
	_grains(c, 15.0, 650, 900.0, 4200.0, 0.006, 1.0)
	for i in 90:
		var at := c.rng.randf() * 14.5
		var level := 0.25 * c.rng.randf()
		Cell._drop(c, at, c.rng.randf_range(600.0, 1900.0), level, c.rng.randf_range(-0.8, 0.8))
	c.fold_loop(2.0)
	return c.to_stream(true, 0.7, 1.3, 0.0)


func _downpour(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(13.0, 32000, random_seed)
	_air(c, 13.0, 0.4, Vector2(1800.0, 3400.0), Vector2(0.35, 0.6), 0.2, false)
	_air(c, 13.0, 1.0, Vector2(250.0, 600.0), Vector2(0.2, 0.4), 0.1, false)
	_grains(c, 13.0, 2200, 700.0, 4800.0, 0.004, 2.2)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.75, 1.5, 0.0)


func _snowfall(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La neige : un air feutré et de très rares cristaux.
	var c := Canvas.new(16.0, 32000, random_seed)
	_air(c, 16.0, 2.0, Vector2(180.0, 500.0), Vector2(0.25, 0.7), 0.1, false)
	_grains(c, 16.0, 500, 3500.0, 5000.0, 0.0015, 0.9)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.55, 1.2, 0.0)


func _thunder(variant: int, random_seed: int) -> AudioStreamWAV:
	# 0, 1, 4 et 5 : proche, la déchirure puis le roulement. 2 et 3 : lointain, le roulement seul.
	var c := Canvas.new(8.0, 22050, random_seed)
	var near := variant < 2 or variant > 3
	if near:
		for i in 26:
			var at := pow(c.rng.randf(), 2.0) * 0.45
			var crack := _pluck(0.0005, c.rng.randf_range(0.01, 0.07), c.rng.randf_range(0.4, 1.4))
			c.noise(
				at, 0.4, c.rng.randf_range(900.0, 3400.0), crack, 0.2, false, c.rng.randf() - 0.5
			)
	for i in 16:
		var at := pow(c.rng.randf(), 1.5) * 4.0 + (0.05 if near else 0.0)
		var length := c.rng.randf_range(0.8, 3.0)
		var roll := _arc(length, c.rng.randf_range(0.3, 1.0) * (1.0 - at / 6.0))
		var top := 260.0 if near else 140.0
		var tone := c.wander(length, 0.2, 45.0, top)
		c.noise(at, length, tone, roll, 0.4, false, c.rng.randf_range(-0.8, 0.8))
	return c.to_stream(false, 0.88 if near else 0.7, 2.2 if near else 1.4)


# --- Animaux de l'an 6200 ---


func _bellwader(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un échassier à caisse creuse : des coups de bois mouillé qui s'emballent, puis un soupir
	# qui monte.
	var c := Canvas.new(2.8, 32000, random_seed)
	var base := 520.0 + 140.0 * variant
	var t := 0.0
	for i in 7 + variant:
		var modes := [[base, 0.03, 1.0], [base * 2.37, 0.015, 0.5]]
		c.grind(t, 0.012, 900.0, 1.0 - i * 0.07, modes, -0.3)
		t += 0.24 * pow(0.82, i) + 0.02
	var from := base * 1.3
	var glide := func(x: float) -> float: return from * (1.0 + 0.9 * x * x)
	c.resonate(t + 0.1, 0.7, glide, 0.012, _arc(0.7, 0.9), 0.2)
	c.noise(t + 0.1, 0.7, 2600.0, _arc(0.7, 0.05), 0.2, true, 0.2)
	return c.to_stream(false, 0.7, 1.4)


func _sacgrunt(variant: int, random_seed: int) -> AudioStreamWAV:
	# Deux sacs de gorge qui se répondent, loin : deux bouffées basses et râpeuses.
	var c := Canvas.new(3.6, 22050, random_seed)
	for i in 2 + variant:
		var at := i * c.rng.randf_range(0.5, 0.8)
		var hz := (150.0 if i % 2 == 0 else 112.0) * c.rng.randf_range(0.92, 1.08)
		var sag := func(x: float) -> float: return hz * (1.15 - 0.3 * x)
		c.grind(
			at, 0.55, sag, _arc(0.55, 0.8), Cell._membrane(hz * 2.6), 0.3 * (i % 2) - 0.15, 0.25
		)
		c.resonate(at, 0.55, sag, 0.03, _arc(0.55, 0.6))
	return c.to_stream(false, 0.65, 1.8)


func _raspwing(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un grand insecte à élytres en peigne : trois salves de crécelle qui ralentissent.
	var c := Canvas.new(3.0, 32000, random_seed)
	var hz := 2900.0 + 600.0 * variant
	var modes := [[hz, 0.0025, 1.0], [hz * 1.37, 0.0018, 0.6]]
	var t := 0.0
	for i in 3 + variant:
		var length := c.rng.randf_range(0.25, 0.5)
		var from := 75.0 - 9.0 * i
		var slow := func(x: float) -> float: return from - 50.0 * x
		c.grind(t, length, slow, _arc(length, 0.9), modes, 0.4, 0.2)
		t += length + c.rng.randf_range(0.08, 0.25)
	return c.to_stream(false, 0.55, 1.3)


func _clickmoth(variant: int, random_seed: int) -> AudioStreamWAV:
	# Claquements par paires, puis un froissement d'ailes.
	var c := Canvas.new(1.8, 32000, random_seed)
	var pan := c.rng.randf_range(-0.7, 0.7)
	var t := 0.0
	for i in 4 + variant * 2:
		Cell._snap(c, t, 0.9, pan)
		Cell._snap(c, t + 0.028, 0.5, pan)
		t += c.rng.randf_range(0.11, 0.2)
	for i in 30:
		var at := t + i * 0.018
		c.noise(at, 0.015, 1800.0, _arc(0.015, 0.5 * (1.0 - i / 32.0)), 0.3, true, pan)
	return c.to_stream(false, 0.55, 1.3)


# --- Pas ---


func _herbe(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Des tiges qui se couchent : un froissement qui monte lentement, et une ou deux cassures.
	var c := Canvas.new(0.45, 32000, random_seed)
	c.noise(0.0, 0.2, 140.0, _pluck(0.012, 0.035, 0.3), 0.3)
	var rise := c.rng.randf_range(0.11, 0.15)
	for side: float in [-0.35, 0.35]:
		var crumple := c.wander(0.4, 0.014, 0.1, 1.0)
		var tone := c.wander(0.4, 0.035, 1900.0, 3300.0)
		var swell := func(t: float) -> float:
			var shape := pow(smoothstep(0.0, rise, t), 2.0) * (1.0 - smoothstep(rise, 0.36, t))
			return 0.55 * shape * float(crumple.call(t))
		c.noise(0.004, 0.37, tone, swell, 0.7, true, side)
	var at := c.rng.randf_range(0.07, 0.11)
	for i in c.rng.randi_range(1, 2):
		var pan := c.rng.randf_range(-0.35, 0.35)
		var hz := c.rng.randf_range(620.0, 900.0)
		_tick(c, at, c.rng.randf_range(1700.0, 2800.0), 0.0025, c.rng.randf_range(0.3, 0.45), pan)
		c.ping(at, hz, 0.006, 0.12, pan, 0.0, 0.0012)
		c.ping(at, hz * c.rng.randf_range(1.62, 1.81), 0.004, 0.09, pan, 0.0, 0.001)
		at += c.rng.randf_range(0.09, 0.14)
	_soften(c, 4100.0)
	return c.to_stream(false, 0.54, 1.3, 0.0004)


func _boue(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.7, 32000, random_seed)
	c.noise(0.0, 0.25, 110.0, _pluck(0.008, 0.05, 1.2), 0.4)
	# Le pied s'enfonce, puis la succion le retient.
	c.noise(0.02, 0.22, c.wander(0.22, 0.04, 300.0, 900.0), _arc(0.22, 0.7), 0.5, true)
	var suck := func(t: float) -> float: return 250.0 + 4200.0 * t * t
	c.noise(0.25, 0.22, suck, _arc(0.22, 0.6), 0.75, true)
	for i in c.rng.randi_range(3, 7):
		var at := c.rng.randf_range(0.05, 0.5)
		Cell._drop(c, at, c.rng.randf_range(180.0, 650.0), c.rng.randf_range(0.15, 0.45), 0.0)
	return c.to_stream(false, 0.36, 1.7)


func _neige(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Neige profonde et sèche : le tassement sourd, puis un crissement grave sous le poids.
	var c := Canvas.new(0.62, 32000, random_seed)
	c.noise(0.0, 0.35, 140.0, _pluck(0.016, 0.075, 0.9), 0.35)
	var length := c.rng.randf_range(0.3, 0.44)
	var from := c.rng.randf_range(190.0, 290.0)
	var pack := func(t: float) -> float: return from * (1.0 - 1.4 * t)
	var low := c.rng.randf_range(430.0, 620.0)
	var modes := [[low, 0.0016, 1.0], [low * 2.31, 0.001, 0.6]]
	c.grind(0.025, length, pack, _arc(length, 1.0), modes, 0.0, 0.85)
	c.noise(0.02, length, c.wander(length, 0.08, 700.0, 1500.0), _arc(length, 0.16), 0.15)
	return c.to_stream(false, 0.6, 1.3, 0.0)


func _neige_mouillee(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Neige lourde : presque pas de crissement, une masse qui s'écrase et rend un peu d'eau.
	var c := Canvas.new(0.6, 32000, random_seed)
	c.noise(0.0, 0.4, 120.0, _pluck(0.02, 0.09, 1.0), 0.4)
	c.noise(0.03, 0.32, c.wander(0.32, 0.07, 280.0, 750.0), _arc(0.32, 0.55), 0.35, true)
	var modes := [[c.rng.randf_range(270.0, 360.0), 0.005, 1.0], [780.0, 0.003, 0.4]]
	c.grind(0.03, 0.3, 95.0, _arc(0.3, 0.5), modes, 0.0, 0.9)
	return c.to_stream(false, 0.45, 1.4, 0.0)


func _pierre(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Deux ou trois chocs nets et secs, séparés par du silence.
	var c := Canvas.new(0.3, 32000, random_seed)
	var at := 0.004
	var level := 1.0
	for i in c.rng.randi_range(2, 3):
		var hz := c.rng.randf_range(850.0, 1200.0)
		c.noise(at, 0.012, hz * 2.0, _pluck(0.0006, 0.003, 1.1 * level), 0.3, true)
		c.ping(at, hz, 0.007, 0.4 * level, 0.0, 0.0, 0.0006)
		c.ping(at, hz * c.rng.randf_range(2.25, 2.45), 0.004, 0.22 * level, 0.1, 0.0, 0.0006)
		c.ping(at, c.rng.randf_range(170.0, 230.0), 0.012, 0.45 * level, 0.0, -0.1, 0.001)
		at += c.rng.randf_range(0.055, 0.1)
		level *= c.rng.randf_range(0.4, 0.6)
	_soften(c, 6000.0)
	return c.to_stream(false, 0.55, 1.2, 0.0)


func _galets(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le pied enfonce un lit de galets : cinq à huit cailloux s'entrechoquent, puis un ou deux roulent.
	var c := Canvas.new(0.42, 32000, random_seed)
	var at := 0.004
	var level := 1.0
	for i in c.rng.randi_range(5, 8):
		_stone(c, at, level * c.rng.randf_range(0.55, 1.0), c.rng.randf_range(-0.35, 0.35))
		at += c.rng.randf_range(0.012, 0.045)
		level *= c.rng.randf_range(0.72, 0.9)
	# Les derniers roulent : plus espacés, plus faibles.
	for i in c.rng.randi_range(1, 2):
		at += c.rng.randf_range(0.05, 0.09)
		_stone(c, minf(at, 0.36), 0.22 * level, c.rng.randf_range(-0.4, 0.4))
	_soften(c, 5200.0)
	_lift(c, 110.0)
	return c.to_stream(false, 0.5, 1.2, 0.0)


func _eau(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.8, 32000, random_seed)
	var splash := func(t: float) -> float: return 350.0 + 3200.0 * exp(-t * 10.0)
	c.noise(0.0, 0.4, splash, _pluck(0.008, 0.09, 1.0), 0.2)
	c.noise(0.02, 0.3, 140.0, _pluck(0.01, 0.06, 0.8), 0.4)
	for i in c.rng.randi_range(10, 18):
		var x := c.rng.randf()
		var pan := c.rng.randf_range(-0.4, 0.4)
		Cell._drop(c, 0.05 + 0.6 * x, c.rng.randf_range(350.0, 1700.0), 0.35 * (1.0 - x), pan)
	return c.to_stream(false, 0.45, 1.4)


func _thud(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le poids des grosses bêtes, sous le bruit de la surface.
	var c := Canvas.new(0.6, 22050, random_seed)
	c.noise(0.0, 0.5, 70.0, _pluck(0.006, 0.09, 1.0), 0.45)
	c.noise(0.0, 0.2, 220.0, _pluck(0.002, 0.025, 0.4), 0.2)
	return c.to_stream(false, 0.8, 1.8)


# --- Neige remuée ---


func _snow_dig(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une brassée de neige raclée : grains serrés et mats, la patte qui bute au fond.
	var c := Canvas.new(0.5, 32000, random_seed)
	var length := c.rng.randf_range(0.24, 0.38)
	var low := c.rng.randf_range(750.0, 1050.0)
	var modes := [[low, 0.0018, 1.0], [low * 2.27, 0.001, 0.45]]
	var speed := c.wander(length, 0.05, 160.0, 420.0)
	c.grind(0.0, length, speed, _arc(length, 1.0), modes, 0.0, 0.9)
	c.noise(0.0, length, c.wander(length, 0.06, 300.0, 700.0), _arc(length, 0.45), 0.2)
	c.noise(length * 0.6, 0.2, 130.0, _pluck(0.008, 0.035, 0.55), 0.35)
	return c.to_stream(false, 0.6, 1.3, 0.0)


func _snow_throw(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La gerbe part d'un coup, puis les grains et quelques mottes retombent.
	var c := Canvas.new(1.15, 32000, random_seed)
	var from := c.rng.randf_range(1500.0, 2300.0)
	var sweep := func(t: float) -> float: return 500.0 + from * exp(-t * 9.0)
	c.noise(0.0, 0.35, sweep, _pluck(0.008, 0.07, 0.8), 0.2)
	var fall := c.rng.randf_range(0.36, 0.52)
	for i in c.rng.randi_range(90, 140):
		# Densité en cloche autour du milieu de la chute, avec une traîne.
		var at := clampf(c.rng.randfn(fall, 0.17), 0.12, 1.05)
		var level := 0.55 * pow(c.rng.randf(), 2.0) * (1.15 - at)
		var tick := _pluck(0.0004, c.rng.randf_range(0.002, 0.007), level)
		var pan := c.rng.randf_range(-0.7, 0.7)
		c.noise(at, 0.03, c.rng.randf_range(900.0, 3200.0), tick, 0.3, false, pan)
	for i in c.rng.randi_range(2, 5):
		var at := c.rng.randfn(fall + 0.1, 0.12)
		var clod := _pluck(0.004, 0.025, c.rng.randf_range(0.15, 0.4))
		c.noise(clampf(at, 0.2, 0.95), 0.15, c.rng.randf_range(160.0, 320.0), clod, 0.3)
	return c.to_stream(false, 0.6, 1.3, 0.0)


# --- Voiles ---


func _wing_beat(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Un souffle grave qui enfle, et au retournement la toile qui claque une fois.
	var c := Canvas.new(0.75, 32000, random_seed)
	var length := c.rng.randf_range(0.4, 0.6)
	var turn := length * c.rng.randf_range(0.42, 0.66)
	c.noise(0.0, length, c.wander(length, 0.12, 140.0, 360.0), _arc(length, 0.7), 0.25)
	var cloth := c.rng.randf_range(520.0, 950.0)
	c.noise(turn, 0.09, cloth, _pluck(0.0006, 0.011, 0.55), 0.35, true)
	var skin := Cell._membrane(c.rng.randf_range(150.0, 230.0))
	c.grind(turn, 0.05, 420.0, _pluck(0.001, 0.015, 0.55), skin, 0.0, 0.8)
	_lift(c, 45.0)
	return c.to_stream(false, 0.65, 1.3, 0.0)


func _wing_snap(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La toile se tend d'un coup, puis frémit une fois.
	var c := Canvas.new(0.38, 32000, random_seed)
	var cloth := c.rng.randf_range(900.0, 1600.0)
	c.noise(0.0, 0.1, cloth, _pluck(0.0002, 0.009, 1.0), 0.3, true)
	var hz := c.rng.randf_range(170.0, 260.0)
	c.grind(0.0, 0.14, 650.0, _pluck(0.0005, 0.03, 0.9), Cell._membrane(hz), 0.0, 0.8)
	var after := c.rng.randf_range(0.055, 0.11)
	c.noise(after, 0.1, cloth * 0.7, _pluck(0.002, 0.016, 0.3), 0.3, true)
	return c.to_stream(false, 0.7, 1.4, 0.0)


func _wing_glide(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Plané : un filet d'air sur la voilure, sans aucun détail qui reviendrait avec la boucle.
	var c := Canvas.new(11.0, 22050, random_seed)
	_air(c, 11.0, 1.3, Vector2(220.0, 620.0), Vector2(0.35, 0.9), 0.15, false)
	_air(c, 11.0, 0.8, Vector2(380.0, 700.0), Vector2(0.02, 0.07), 0.4, true)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.5, 1.1, 0.0)


# --- Plongée ---


func _dive_in(_variant: int, random_seed: int) -> AudioStreamWAV:
	# L'impact, puis l'air emporté qui se brise en bulles dont la hauteur monte.
	var c := Canvas.new(1.9, 32000, random_seed)
	var from := c.rng.randf_range(2000.0, 2900.0)
	var sweep := func(t: float) -> float: return 180.0 + from * exp(-t * 11.0)
	c.noise(0.0, 0.45, sweep, _pluck(0.004, 0.08, 1.0), 0.25)
	c.noise(0.02, 0.5, 140.0, _pluck(0.012, 0.12, 1.1), 0.4)
	for i in c.rng.randi_range(45, 70):
		var x := pow(c.rng.randf(), 1.6)
		var hz := c.rng.randf_range(200.0, 700.0) + 700.0 * x * c.rng.randf()
		var level := 0.4 * (1.0 - x) * c.rng.randf()
		var pan := c.rng.randf_range(-0.6, 0.6)
		Cell._drop(c, 0.09 + 1.45 * x, hz, level, pan)
	_lift(c, 45.0)
	return c.to_stream(false, 0.75, 1.4, 0.0)


func _dive_out(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La sortie : la nappe qui se déchire vers le haut, puis le corps qui ruisselle.
	var c := Canvas.new(1.7, 32000, random_seed)
	var lift := func(t: float) -> float: return 350.0 + 4200.0 * t
	c.noise(0.0, 0.32, lift, _pluck(0.02, 0.09, 0.8), 0.2)
	c.noise(0.0, 0.25, 130.0, _pluck(0.01, 0.05, 0.6), 0.4)
	for i in c.rng.randi_range(55, 85):
		var x := pow(c.rng.randf(), 1.7)
		var level := 0.3 * (1.0 - 0.85 * x) * pow(c.rng.randf(), 1.5)
		var pan := c.rng.randf_range(-0.5, 0.5)
		Cell._drop(c, 0.1 + 1.45 * x, c.rng.randf_range(600.0, 2400.0), level, pan)
	c.noise(0.08, 0.8, c.wander(0.8, 0.07, 900.0, 2400.0), _pluck(0.04, 0.22, 0.16), 0.2, true)
	return c.to_stream(false, 0.65, 1.3, 0.0)


func _underwater(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La tête sous l'eau : une pression grave et sourde, rien qui se reconnaisse.
	var c := Canvas.new(16.0, 22050, random_seed)
	_air(c, 16.0, 2.2, Vector2(110.0, 230.0), Vector2(0.3, 0.9), 0.3, false)
	c.noise(0.0, 16.0, c.wander(16.0, 3.0, 80.0, 130.0), c.wander(16.0, 2.6, 0.3, 0.9), 0.5)
	_lift(c, 48.0)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.55, 1.2, 0.0)


# --- Première inspiration ---


func _first_breath(variant: int, random_seed: int) -> AudioStreamWAV:
	# Des poches qui n'ont jamais servi : elles accrochent, se décollent, puis l'air ressort.
	var c := Canvas.new(2.9, 32000, random_seed)
	var throat := 390.0 + 45.0 * variant
	var modes := [[throat, 0.0022, 1.0], [throat * 2.6, 0.0014, 0.7], [throat * 5.4, 0.0008, 0.35]]
	# L'accroc : la gorge qui s'ouvre d'un coup.
	c.noise(0.02, 0.08, 1300.0, _pluck(0.0005, 0.012, 0.6), 0.45, true)
	# L'inspiration : rauque, en montant, coupée net.
	var pull := func(t: float) -> float:
		return smoothstep(0.0, 0.75, t) * (1.0 - smoothstep(0.98, 1.1, t))
	var rasp := c.wander(1.1, 0.09, 38.0, 95.0)
	# L'air accroche : le souffle n'est jamais lisse.
	var catch := c.wander(1.1, 0.07, 0.3, 1.0)
	var hoarse := func(t: float) -> float: return 0.85 * float(pull.call(t)) * float(catch.call(t))
	c.grind(0.06, 1.1, rasp, hoarse, modes, 0.0, 0.8)
	var open := func(t: float) -> float: return 500.0 + 800.0 * t
	var air := func(t: float) -> float: return 0.3 * float(pull.call(t)) * float(catch.call(t))
	c.noise(0.06, 1.1, open, air, 0.3)
	# L'humide : des bulles minuscules dans la gorge, au début surtout.
	for i in c.rng.randi_range(14, 22):
		var at := 0.05 + 1.0 * pow(c.rng.randf(), 1.7)
		var level := c.rng.randf_range(0.04, 0.16)
		Cell._drop(c, at, c.rng.randf_range(420.0, 1300.0), level, c.rng.randf_range(-0.2, 0.2))
	# Un temps suspendu, puis le souffle qui tombe.
	var start := 1.34 + 0.05 * variant
	var sink := func(t: float) -> float: return 1150.0 - 620.0 * t
	c.noise(start, 1.35, sink, _pluck(0.11, 0.34, 0.6), 0.3)
	c.noise(start, 1.35, 260.0, _pluck(0.09, 0.3, 0.35), 0.2)
	var sigh := func(t: float) -> float: return 62.0 - 24.0 * t
	c.grind(start + 0.06, 0.8, sigh, _pluck(0.12, 0.22, 0.22), modes, 0.0, 0.5)
	return c.to_stream(false, 0.75, 1.5, 0.0)


# --- Ciel ---


func _gust(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une rafale : la masse d'air arrive, pousse, passe.
	var c := Canvas.new(4.2, 22050, random_seed)
	var length := c.rng.randf_range(2.6, 4.0)
	var crest := c.rng.randf_range(0.3, 0.5)
	var push := func(t: float) -> float:
		return pow(sin(PI * pow(clampf(t / length, 0.0, 1.0), log(0.5) / log(crest))), 2.0)
	var body := c.wander(length, 0.4, 0.7, 1.2)
	for side: float in [-0.7, 0.7]:
		var level := func(t: float) -> float: return float(push.call(t)) * float(body.call(t))
		var tone := func(t: float) -> float: return 110.0 + 420.0 * float(push.call(t))
		c.noise(0.0, length, tone, level, 0.3, false, side)
	var whistle := c.wander(length, 0.3, 420.0, 800.0)
	var thin := func(t: float) -> float: return 0.14 * pow(push.call(t), 2.0)
	c.noise(0.0, length, whistle, thin, 0.6, true, c.rng.randf_range(-0.5, 0.5))
	return c.to_stream(false, 0.65, 1.3, 0.0)


func _aurora(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Presque rien : deux filets d'air très hauts qui vont et viennent.
	var c := Canvas.new(17.0, 32000, random_seed)
	_air(c, 17.0, 2.4, Vector2(3300.0, 5000.0), Vector2(0.0, 0.7), 0.94, true)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.4, 1.0, 0.0)


func _meteor(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une seule note de verre, loin : ré, mi ou la. Deux partiels voisins qui battent comme un bol,
	# des résonances inharmoniques faibles, et un souffle qui dure autant que la note.
	var c := Canvas.new(3.6, 32000, random_seed)
	var notes := [1174.66, 1318.51, 1760.0]
	var hz: float = notes[variant % notes.size()]
	var pan := -0.5 + 0.5 * variant
	var soft := 1.0 - 0.12 * variant
	c.noise(0.0, 0.07, 4200.0, _pluck(0.006, 0.012, 0.07), 0.55, true, pan)
	c.ping(0.015, hz, 0.55, 0.55, pan, 0.0, 0.004)
	c.ping(0.015, hz * (1.0024 + 0.0008 * variant), 0.5, 0.36 * soft, pan * 0.4, 0.0, 0.004)
	c.ping(0.015, hz * 0.593, 0.55, 0.11 * soft, -pan * 0.5, 0.0, 0.03)
	c.ping(0.015, hz * 1.483, 0.52, 0.12 * soft, pan, 0.0, 0.02)
	c.ping(0.015, hz * 2.32, 0.45, 0.08 * soft, pan, 0.0, 0.003)
	c.ping(0.015, hz * 4.25, 0.07, 0.05, -pan, 0.0, 0.002)
	c.ping(0.23 + 0.04 * variant, hz, 0.4, 0.08, -pan, 0.0, 0.02)
	for side: float in [-0.6, 0.6]:
		var air := c.wander(3.5, 0.12, 0.6, 1.0)
		var breath := func(t: float) -> float:
			return METEOR_AIR * (1.0 - exp(-t / 0.05)) * exp(-t / 0.55) * float(air.call(t))
		c.noise(0.015, 3.5, hz * (1.21 if side < 0.0 else 0.79), breath, 0.75, true, side)
	return c.to_stream(false, 0.4, 1.0, 0.0)


# --- Pas : autres matières ---


## Choc net, échantillon par échantillon : `noise` suit des courbes trop lentes pour un grain.
## `damp` : amortissement du filtre ; plus petit, le grain prend une hauteur et cesse de souffler.
static func _tick(
	c: Canvas, at: float, hz: float, decay: float, amp: float, pan := 0.0, damp := 0.9
) -> void:
	var gains := Canvas._pan_gains(pan)
	var first := int(at * c.rate)
	var count := mini(int(decay * 6.0 * c.rate), c.frames - first)
	var f := 2.0 * sin(PI * minf(hz / c.rate, 0.16))
	var low := 0.0
	var mid := 0.0
	var env := amp
	var fall := exp(-1.0 / (decay * c.rate))
	for n in count:
		low += f * mid
		mid += f * (c.rng.randf() * 2.0 - 1.0 - low - damp * mid)
		var v := mid * env * minf(n / 12.0, 1.0)
		c.left[first + n] += v * gains.x
		c.right[first + n] += v * gains.y
		env *= fall


## Passe-haut raide sur toute la toile : sous `hz`, les petites enceintes ne rendent rien et la
## marge de crête s'y perd. Avant `fold_loop` pour une boucle.
static func _lift(c: Canvas, hz: float) -> void:
	for pass_index in 2:
		c.left = _high_pass(c.left, hz, c.rate)
		c.right = _high_pass(c.right, hz, c.rate)


static func _high_pass(buffer: PackedFloat32Array, hz: float, rate: int) -> PackedFloat32Array:
	var w := TAU * hz / rate
	var alpha := sin(w) / sqrt(2.0)
	var b0 := (1.0 + cos(w)) * 0.5 / (1.0 + alpha)
	var a1 := -2.0 * cos(w) / (1.0 + alpha)
	var a2 := (1.0 - alpha) / (1.0 + alpha)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in buffer.size():
		var x := buffer[i]
		var y := b0 * (x - 2.0 * x1 + x2) - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		buffer[i] = y
	return buffer


## Passe-bas à deux pôles sur toute la toile : sans lui, les souffles sonnent comme du bruit blanc.
static func _soften(c: Canvas, hz: float) -> void:
	c.left = _low_pass(c.left, hz, c.rate)
	c.right = _low_pass(c.right, hz, c.rate)


static func _low_pass(buffer: PackedFloat32Array, hz: float, rate: int) -> PackedFloat32Array:
	var k := 1.0 - exp(-TAU * hz / rate)
	var first := 0.0
	var second := 0.0
	for i in buffer.size():
		first += (buffer[i] - first) * k
		second += (first - second) * k
		buffer[i] = second
	return buffer


func _sable(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Sable sec : des centaines de grains minuscules qui chuintent ensemble, sans choc.
	# Le chuintement reste sous 4 kHz : au-dessus, le pas devenait aigre (spec 024, règle 16).
	var c := Canvas.new(0.3, 32000, random_seed)
	var length := c.rng.randf_range(0.18, 0.23)
	for i in 420:
		var x := c.rng.randf()
		var level := 0.5 * pow(sin(PI * pow(x, 0.7)), 1.5) * c.rng.randf_range(0.2, 1.0)
		var pan := c.rng.randf_range(-0.4, 0.4)
		var hz := c.rng.randf_range(1900.0, 2600.0)
		_tick(c, 0.004 + length * x, hz, c.rng.randf_range(0.0003, 0.0007), level, pan, 0.5)
	for side: float in [-0.3, 0.3]:
		var tone := c.wander(length, 0.03, 1700.0, 2450.0)
		c.noise(0.004, length + 0.03, tone, _arc(length + 0.03, 0.22), 0.55, true, side)
	_soften(c, 2900.0)
	_soften(c, 3300.0)
	_lift(c, 900.0)
	return c.to_stream(false, 0.43, 1.2, 0.0004)


func _mousse(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Mousse : le poids s'y noie, l'éponge rend un peu d'eau.
	var c := Canvas.new(0.46, 32000, random_seed)
	c.noise(0.0, 0.35, 115.0, _pluck(0.018, 0.06, 1.0), 0.4)
	var from := c.rng.randf_range(300.0, 420.0)
	var squeeze := func(t: float) -> float: return from + 900.0 * t
	c.noise(0.025, 0.26, squeeze, _arc(0.26, 0.3), 0.35, true)
	for i in c.rng.randi_range(8, 16):
		var at := c.rng.randf_range(0.02, 0.22)
		_tick(c, at, c.rng.randf_range(600.0, 1400.0), 0.002, 0.12 * c.rng.randf())
	for i in c.rng.randi_range(1, 3):
		var at := c.rng.randf_range(0.08, 0.28)
		Cell._drop(c, at, c.rng.randf_range(260.0, 520.0), c.rng.randf_range(0.05, 0.12), 0.0)
	_soften(c, 2600.0)
	return c.to_stream(false, 0.42, 1.1, 0.0)


func _cendre(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Cendre : presque pas de choc, un petit nuage de poudre qui se soulève et retombe.
	var c := Canvas.new(0.55, 32000, random_seed)
	c.noise(0.0, 0.15, 130.0, _pluck(0.01, 0.03, 0.5), 0.3)
	var from := c.rng.randf_range(1300.0, 2000.0)
	var settle := func(t: float) -> float: return 350.0 + from * exp(-t * 7.0)
	var puff := c.wander(0.5, 0.05, 0.6, 1.0)
	var cloud := func(t: float) -> float:
		return 0.45 * float(puff.call(t)) * (1.0 - exp(-t / 0.03)) * exp(-t / 0.11)
	c.noise(0.01, 0.5, settle, cloud, 0.1)
	for i in c.rng.randi_range(20, 35):
		var at := c.rng.randf_range(0.02, 0.35)
		_tick(c, at, c.rng.randf_range(1500.0, 3000.0), 0.0008, 0.07 * c.rng.randf())
	_soften(c, 3200.0)
	return c.to_stream(false, 0.4, 1.0, 0.0)


func _vase(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Vase : la patte s'enfonce, la succion la retient longtemps, puis lâche d'un coup gras.
	var c := Canvas.new(1.0, 32000, random_seed)
	c.noise(0.0, 0.35, 80.0, _pluck(0.02, 0.07, 1.1), 0.45)
	c.noise(0.03, 0.3, c.wander(0.3, 0.06, 180.0, 450.0), _arc(0.3, 0.5), 0.55, true)
	var length := c.rng.randf_range(0.36, 0.46)
	var suck := func(t: float) -> float: return 130.0 + 650.0 * pow(t / length, 2.5)
	var pull := func(t: float) -> float:
		return 0.55 * pow(t / length, 1.5) * (1.0 - smoothstep(0.9 * length, length, t))
	c.noise(0.24, length, suck, pull, 0.8, true)
	var free := 0.24 + length
	Cell._drop(c, free, c.rng.randf_range(115.0, 175.0), 0.6, 0.0)
	_tick(c, free, 700.0, 0.006, 0.25)
	for i in c.rng.randi_range(2, 5):
		var at := c.rng.randf_range(0.08, 0.6)
		Cell._drop(c, at, c.rng.randf_range(110.0, 320.0), c.rng.randf_range(0.1, 0.3), 0.0)
	return c.to_stream(false, 0.27, 1.5, 0.0)


# --- Gestes du corps ---


func _drink(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une gorgée : la lèvre aspire, puis la gorge avale en deux temps.
	var c := Canvas.new(0.62, 32000, random_seed)
	var length := c.rng.randf_range(0.12, 0.18)
	var from := c.rng.randf_range(550.0, 750.0)
	var sip := func(t: float) -> float: return from + 1100.0 * t / length
	c.noise(0.006, length, sip, _arc(length, 0.3), 0.55, true)
	for i in c.rng.randi_range(5, 10):
		var at := 0.006 + c.rng.randf() * length
		Cell._drop(c, at, c.rng.randf_range(800.0, 2200.0), c.rng.randf_range(0.03, 0.1), 0.0)
	var gulp := length + c.rng.randf_range(0.09, 0.15)
	Cell._drop(c, gulp, c.rng.randf_range(190.0, 260.0), 0.6, 0.0)
	c.noise(gulp, 0.12, 190.0, _pluck(0.008, 0.028, 0.8), 0.45)
	var second := gulp + c.rng.randf_range(0.07, 0.1)
	Cell._drop(c, second, c.rng.randf_range(300.0, 420.0), 0.25, 0.0)
	c.noise(second, 0.1, 150.0, _pluck(0.006, 0.02, 0.35), 0.4)
	return c.to_stream(false, 0.55, 1.2, 0.0)


func _chew_tendre(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Plante tendre : l'écrasement juteux, puis la mâchoire qui revient.
	var c := Canvas.new(0.36, 32000, random_seed)
	for bite: Array in [[0.006, 1.0], [c.rng.randf_range(0.13, 0.18), 0.45]]:
		c.noise(
			bite[0],
			0.11,
			c.wander(0.11, 0.025, 500.0, 1300.0),
			_arc(0.11, 0.35 * float(bite[1])),
			0.4
		)
		for i in c.rng.randi_range(9, 16):
			var at := float(bite[0]) + c.rng.randf() * 0.08
			var level := 0.3 * pow(c.rng.randf(), 2.0) * float(bite[1])
			_tick(c, at, c.rng.randf_range(900.0, 3200.0), 0.0016, level)
		var at := float(bite[0]) + c.rng.randf_range(0.02, 0.07)
		Cell._drop(c, at, c.rng.randf_range(500.0, 1100.0), 0.1 * float(bite[1]), 0.0)
	_soften(c, 3200.0)
	_lift(c, 75.0)
	return c.to_stream(false, 0.48, 1.2, 0.0)


func _chew_dur(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Coque : un craquement sec, puis les éclats broyés.
	var c := Canvas.new(0.34, 32000, random_seed)
	var hz := c.rng.randf_range(900.0, 1500.0)
	_tick(c, 0.006, hz * 1.4, 0.004, 1.0)
	c.ping(0.006, hz, 0.006, 0.35, 0.0, 0.0, 0.0002)
	c.ping(0.007, hz * 2.43, 0.0035, 0.2, 0.0, 0.0, 0.0002)
	c.noise(0.006, 0.08, 260.0, _pluck(0.003, 0.014, 0.45), 0.4)
	for i in c.rng.randi_range(3, 6):
		var at := c.rng.randf_range(0.02, 0.07)
		_tick(c, at, c.rng.randf_range(1400.0, 3600.0), 0.0022, c.rng.randf_range(0.25, 0.6))
	for i in c.rng.randi_range(14, 24):
		var at := c.rng.randf_range(0.12, 0.25)
		_tick(c, at, c.rng.randf_range(1100.0, 3000.0), 0.001, 0.2 * c.rng.randf())
	_soften(c, 3200.0)
	return c.to_stream(false, 0.48, 1.3, 0.0)


func _chew_chair(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Chair : sourd, la fibre qui résiste puis cède, et la mâchoire qui se referme. Aucune goutte.
	var c := Canvas.new(0.46, 32000, random_seed)
	c.noise(0.006, 0.2, 340.0, _pluck(0.02, 0.05, 0.9), 0.4)
	var skin := Cell._membrane(c.rng.randf_range(160.0, 240.0))
	c.grind(0.02, 0.2, c.wander(0.2, 0.04, 45.0, 110.0), _arc(0.2, 0.55), skin, 0.0, 0.8)
	c.noise(0.05, 0.22, c.wander(0.22, 0.04, 500.0, 1100.0), _arc(0.22, 0.18), 0.35, true)
	c.noise(c.rng.randf_range(0.24, 0.29), 0.1, 520.0, _pluck(0.003, 0.013, 0.7))
	_lift(c, 75.0)
	return c.to_stream(false, 0.48, 1.4, 0.0)


func _lie_down(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le poids se pose en deux temps, le sol froisse, puis tout le souffle se relâche.
	var c := Canvas.new(2.2, 32000, random_seed)
	var second := c.rng.randf_range(0.26, 0.38)
	for hit: Array in [[0.006, 0.7], [second, 1.0]]:
		var give := c.wander(0.5, 0.03, 0.5, 1.0)
		var weight := _pluck(0.03, 0.08, 0.7 * float(hit[1]))
		var press := func(t: float) -> float: return float(weight.call(t)) * float(give.call(t))
		c.noise(hit[0], 0.5, c.rng.randf_range(300.0, 400.0), press, 0.0)
		var skin := _pluck(0.02, 0.05, 0.9 * float(hit[1]))
		c.noise(hit[0], 0.3, c.rng.randf_range(420.0, 620.0), skin, 0.1, true)
	for i in 70:
		var at := clampf(c.rng.randfn(second, 0.14), 0.01, 0.75)
		var level := 0.12 * pow(c.rng.randf(), 2.0)
		_tick(c, at, c.rng.randf_range(1200.0, 3800.0), 0.0015, level, c.rng.randf_range(-0.5, 0.5))
	var start := second + c.rng.randf_range(0.35, 0.5)
	var from := c.rng.randf_range(750.0, 950.0)
	var sink := func(t: float) -> float: return from - 520.0 * t
	c.noise(start, 1.2, sink, _pluck(0.14, 0.27, 0.24), 0.45, true)
	c.noise(start, 1.2, 230.0, _pluck(0.11, 0.25, 0.28), 0.25)
	_soften(c, 2400.0)
	_lift(c, 45.0)
	return c.to_stream(false, 0.55, 1.2, 0.0)


func _shake(_variant: int, random_seed: int) -> AudioStreamWAV:
	# S'ébrouer : la peau claque d'un côté puis de l'autre, chaque volte jette ses gouttes.
	var c := Canvas.new(1.3, 32000, random_seed)
	var t := 0.008
	var side := 1.0
	while t < 0.75:
		var push := sin(PI * clampf((t + 0.08) / 0.9, 0.0, 1.0))
		var skin := Cell._membrane(c.rng.randf_range(130.0, 230.0))
		c.grind(t, 0.05, 380.0, _pluck(0.003, 0.014, 0.5 * push), skin, 0.35 * side, 0.8)
		c.noise(t, 0.07, c.rng.randf_range(600.0, 1200.0), _pluck(0.008, 0.018, 0.4 * push), 0.3)
		for i in c.rng.randi_range(14, 24):
			var at := t + 0.01 + 0.14 * pow(c.rng.randf(), 1.5)
			var level := 0.4 * push * pow(c.rng.randf(), 2.0)
			var pan := side * c.rng.randf_range(0.1, 0.9)
			_tick(c, at, c.rng.randf_range(1800.0, 4800.0), 0.0012, level, pan)
		t += c.rng.randf_range(0.085, 0.135)
		side = -side
	for i in c.rng.randi_range(9, 15):
		var at := 0.7 + 0.5 * pow(c.rng.randf(), 1.4)
		var pan := c.rng.randf_range(-0.8, 0.8)
		var level := c.rng.randf_range(0.04, 0.14)
		Cell._drop(c, at, c.rng.randf_range(900.0, 2600.0), level, pan)
	return c.to_stream(false, 0.6, 1.3, 0.0)


func _land(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Retomber : deux appuis presque ensemble, très graves, le coffre qui encaisse, des débris.
	var c := Canvas.new(0.6, 32000, random_seed)
	var second := c.rng.randf_range(0.038, 0.065)
	c.noise(0.0, 0.45, 115.0, _pluck(0.006, 0.07, 1.0), 0.5)
	c.noise(second, 0.4, 160.0, _pluck(0.005, 0.055, 0.8), 0.45)
	var coffer := c.rng.randf_range(92.0, 118.0)
	c.ping(0.004, coffer, 0.045, 0.6, 0.0, -0.2, 0.003)
	c.ping(second, coffer * 1.62, 0.032, 0.4, 0.0, -0.15, 0.002)
	_tick(c, 0.006, 420.0, 0.008, 0.35)
	_tick(c, second, 320.0, 0.009, 0.22)
	var chest := Cell._membrane(c.rng.randf_range(90.0, 130.0))
	c.grind(second, 0.08, 260.0, _pluck(0.002, 0.025, 0.35), chest, 0.0, 0.7)
	for i in c.rng.randi_range(12, 22):
		var at := second + 0.03 + 0.25 * pow(c.rng.randf(), 1.6)
		var level := 0.1 * c.rng.randf()
		_tick(c, at, c.rng.randf_range(800.0, 2600.0), 0.0014, level, c.rng.randf_range(-0.5, 0.5))
	_lift(c, 45.0)
	return c.to_stream(false, 0.45, 1.5, 0.0)


func _brush(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Frôlement : une longue glissade de feuilles sur le flanc, sans choc, qui passe d'un bord à
	# l'autre.
	var c := Canvas.new(0.72, 32000, random_seed)
	var length := c.rng.randf_range(0.52, 0.66)
	var side := 0.6 if c.rng.randf() < 0.5 else -0.6
	var from := c.rng.randf_range(430.0, 540.0)
	for half: int in [0, 1]:
		var pan := side * (1.0 - 2.0 * half)
		var grain := c.wander(length, 0.045, 0.6, 1.0)
		var tone := func(t: float) -> float: return from + 650.0 * t / length
		var level := func(t: float) -> float:
			var x := t / length
			var share := 1.0 - x if half == 0 else x
			return 0.5 * pow(maxf(sin(PI * x), 0.0), 1.5) * float(grain.call(t)) * (0.3 + share)
		c.noise(0.006, length, tone, level, 0.6, true, pan)
	var leaf := c.rng.randf_range(1300.0, 1700.0)
	var modes := [[leaf, 0.002, 0.6], [leaf * 2.14, 0.001, 0.4]]
	c.grind(0.006, length, c.wander(length, 0.06, 120.0, 260.0), _arc(length, 0.1), modes, 0.0, 0.5)
	_soften(c, 2800.0)
	return c.to_stream(false, 0.39, 1.1, 0.0004)


# --- Manger et boire, geste par geste ---


func _lap(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un coup de langue : la langue claque l'eau, la tire, deux perles retombent.
	var c := Canvas.new(0.3, 32000, random_seed)
	var length: float = [0.07, 0.09, 0.06, 0.1][variant % 4]
	var from: float = [620.0, 480.0, 760.0, 540.0][variant % 4]
	Cell._drop(c, 0.008, from * 0.55, 0.3, 0.0)
	var pull := func(t: float) -> float: return from + 900.0 * t / length
	c.noise(0.01, length, pull, _arc(length, 0.4), 0.55, true)
	for i in 2 + variant % 3:
		var at := 0.02 + c.rng.randf() * (length + 0.05)
		Cell._drop(c, at, c.rng.randf_range(700.0, 1900.0), c.rng.randf_range(0.06, 0.2), 0.0)
	_soften(c, 3200.0)
	_lift(c, 120.0)
	return c.to_stream(false, 0.42, 1.1, 0.0)


func _swallow(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une déglutition : la gorge se ferme, descend, se relâche ; presque rien au-dessus du grave.
	var c := Canvas.new(0.38, 32000, random_seed)
	var low: float = [190.0, 160.0, 230.0, 175.0][variant % 4]
	var gap: float = [0.08, 0.11, 0.065, 0.095][variant % 4]
	c.noise(0.008, 0.1, low * 1.4, _pluck(0.012, 0.022, 0.6), 0.45)
	Cell._drop(c, 0.012, low * c.rng.randf_range(0.95, 1.08), 0.55, 0.0)
	Cell._drop(c, 0.012 + gap, low * c.rng.randf_range(1.45, 1.75), 0.3, 0.0)
	c.noise(0.012 + gap, 0.08, low, _pluck(0.008, 0.018, 0.35), 0.4)
	var throat := Cell._membrane(low * c.rng.randf_range(0.9, 1.1))
	c.grind(0.02, gap + 0.05, 55.0, _arc(gap + 0.05, 0.12), throat, 0.0, 0.7)
	_soften(c, 1600.0)
	_lift(c, 75.0)
	return c.to_stream(false, 0.45, 1.1, 0.0)


func _mouth_drip(variant: int, random_seed: int) -> AudioStreamWAV:
	# Deux ou trois gouttes du museau dans l'eau, de plus en plus petites et espacées.
	var c := Canvas.new(0.95, 32000, random_seed)
	var drops: int = [3, 2, 3, 2][variant % 4]
	var at := 0.01
	var hz: float = [850.0, 700.0, 1050.0, 950.0][variant % 4]
	for i in drops:
		var tone := hz * c.rng.randf_range(0.8, 1.3)
		_tick(c, at, tone * 1.8, 0.0012, 0.12 * pow(0.7, i))
		Cell._drop(c, at + 0.006, tone, 0.5 * pow(0.65, i), c.rng.randf_range(-0.2, 0.2))
		at += c.rng.randf_range(0.14, 0.2) * (1.0 + 0.5 * i)
	_soften(c, 3200.0)
	_lift(c, 150.0)
	return c.to_stream(false, 0.4, 1.1, 0.0)


func _bite_tendre(variant: int, random_seed: int) -> AudioStreamWAV:
	# L'arrachement d'une plante : la tige tendue, des fibres qui lâchent, puis le coup sec.
	var c := Canvas.new(0.42, 32000, random_seed)
	var length: float = [0.16, 0.21, 0.12, 0.18][variant % 4]
	var tone := c.rng.randf_range(600.0, 850.0)
	var grain := c.wander(length, 0.014, 0.1, 1.0)
	var pull := func(t: float) -> float:
		return 0.45 * float(grain.call(t)) * smoothstep(0.0, length * 0.8, t)
	var rise := func(t: float) -> float: return tone + 800.0 * t / length
	c.noise(0.008, length, rise, pull, 0.5, true)
	for i in c.rng.randi_range(10, 18):
		var at := 0.008 + length * sqrt(c.rng.randf())
		_tick(c, at, c.rng.randf_range(800.0, 2600.0), 0.0015, 0.3 * pow(c.rng.randf(), 2.0))
	var snap := 0.01 + length
	_tick(c, snap, tone * 2.0, 0.004, 0.7)
	Cell._drop(c, snap + 0.004, c.rng.randf_range(280.0, 420.0), 0.3, 0.0)
	c.noise(snap, 0.12, 320.0, _pluck(0.004, 0.025, 0.4), 0.4)
	_soften(c, 3000.0)
	_lift(c, 110.0)
	return c.to_stream(false, 0.45, 1.2, 0.0)


func _bite_dur(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une coque qui cède : un craquement, une seconde fêlure, quelques éclats.
	var c := Canvas.new(0.36, 32000, random_seed)
	var shell: float = [950.0, 720.0, 1200.0, 840.0][variant % 4]
	var again: float = [0.055, 0.09, 0.04, 0.07][variant % 4]
	for crack: Array in [[0.008, 1.0], [0.008 + again, 0.55]]:
		var at: float = crack[0]
		var level: float = crack[1]
		var hz := shell * c.rng.randf_range(0.9, 1.1)
		_tick(c, at, hz * 1.5, 0.004, 0.9 * level, 0.0, 0.6)
		var modes := [[hz, 0.008, 0.6], [hz * 2.31, 0.004, 0.3]]
		c.grind(at, 0.04, 260.0, _pluck(0.001, 0.012, 0.6 * level), modes, 0.0, 0.8)
		c.noise(at, 0.09, 300.0, _pluck(0.003, 0.016, 0.45 * level), 0.4)
	for i in c.rng.randi_range(5, 11):
		var at := c.rng.randf_range(0.1, 0.25)
		_tick(c, at, c.rng.randf_range(shell, shell * 2.5), 0.0012, 0.2 * c.rng.randf())
	_soften(c, 3400.0)
	_lift(c, 110.0)
	return c.to_stream(false, 0.48, 1.2, 0.0)


func _bite_chair(variant: int, random_seed: int) -> AudioStreamWAV:
	# La prise sourde, la fibre qui cède par à-coups, puis le morceau qui part, mat et bref. Aucune
	# goutte : ce serait du sang.
	var c := Canvas.new(0.55, 32000, random_seed)
	var length: float = [0.24, 0.3, 0.19, 0.27][variant % 4]
	c.noise(0.008, 0.14, 300.0, _pluck(0.012, 0.035, 0.8), 0.4)
	var skin := Cell._membrane(c.rng.randf_range(170.0, 260.0))
	c.grind(0.03, length, c.wander(length, 0.04, 40.0, 130.0), _arc(length, 0.55), skin, 0.0, 0.8)
	var fibre := c.wander(length, 0.02, 0.0, 0.3)
	c.noise(0.04, length, c.wander(length, 0.05, 450.0, 1200.0), fibre, 0.35, true)
	c.noise(0.05 + length, 0.11, 560.0, _pluck(0.003, 0.013, 1.1))
	_soften(c, 2600.0)
	_lift(c, 80.0)
	return c.to_stream(false, 0.45, 1.3, 0.0)


# --- Souffle ---


## L'air dans une gorge : deux résonances qui glissent, jamais un chuintement plat.
static func _breathe(c: Canvas, length: float, from: float, to: float, envelope: Callable) -> void:
	var catch := c.wander(length, 0.09, 0.65, 1.0)
	var level := func(t: float) -> float: return float(envelope.call(t)) * float(catch.call(t))
	var jig := c.wander(length, 0.14, 0.92, 1.08)
	var low := func(t: float) -> float: return lerpf(from, to, t / length) * float(jig.call(t))
	var high := func(t: float) -> float: return 2.3 * float(low.call(t))
	var soft := func(t: float) -> float: return 0.3 * float(level.call(t))
	var chest := func(t: float) -> float: return 0.45 * float(level.call(t))
	c.noise(0.0, length, low, level, 0.6, true)
	c.noise(0.0, length, high, soft, 0.65, true)
	c.noise(0.0, length, 240.0, chest, 0.25)


func _breath_in(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.75, 32000, random_seed)
	var envelope := func(t: float) -> float:
		return smoothstep(0.0, 0.36, t) * (1.0 - smoothstep(0.42, 0.73, t))
	_breathe(c, 0.75, c.rng.randf_range(870.0, 1030.0), c.rng.randf_range(1380.0, 1610.0), envelope)
	_soften(c, 4800.0)
	return c.to_stream(false, 0.45, 1.0, 0.0)


func _breath_out(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(1.05, 32000, random_seed)
	var envelope := func(t: float) -> float:
		return smoothstep(0.0, 0.12, t) * exp(-t / 0.36) * (1.0 - smoothstep(0.85, 1.04, t))
	_breathe(c, 1.05, c.rng.randf_range(620.0, 720.0), c.rng.randf_range(300.0, 370.0), envelope)
	# Au fond, la gorge accroche à peine.
	var throat := Cell._membrane(c.rng.randf_range(170.0, 230.0))
	c.grind(0.1, 0.5, 34.0, _arc(0.5, 0.06), throat, 0.0, 0.8)
	_soften(c, 2200.0)
	return c.to_stream(false, 0.5, 1.0, 0.0)


# --- Détails qui situent ---


func _drip(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une goutte tombée d'une feuille : la feuille qui tape, puis la petite bulle.
	var c := Canvas.new(0.28, 32000, random_seed)
	var pan := c.rng.randf_range(-0.8, 0.8)
	var leaf := c.rng.randf_range(380.0, 900.0)
	_tick(c, 0.006, c.rng.randf_range(1600.0, 3600.0), 0.0016, 0.5, pan)
	c.ping(0.006, leaf, 0.008, 0.22, pan, 0.0, 0.0003)
	var after := c.rng.randf_range(0.025, 0.07)
	Cell._drop(c, after, c.rng.randf_range(850.0, 2000.0), c.rng.randf_range(0.18, 0.4), pan)
	return c.to_stream(false, 0.5, 1.1, 0.0)


func _ice_crack(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La glace travaille : un coup sec, la fissure qui court par à-coups, la plaque qui résonne.
	var c := Canvas.new(1.6, 32000, random_seed)
	var pan := c.rng.randf_range(-0.7, 0.7)
	_tick(c, 0.008, 3400.0, 0.003, 1.0, pan)
	c.noise(0.008, 0.3, 160.0, _pluck(0.003, 0.05, 0.7), 0.4, false, pan)
	var slab := c.rng.randf_range(280.0, 420.0)
	var modes := [[slab, 0.06, 0.5], [slab * 2.71, 0.035, 0.4], [slab * 5.18, 0.018, 0.3]]
	c.grind(0.008, 0.25, 140.0, _pluck(0.001, 0.05, 0.6), modes, pan, 0.9)
	var t := 0.06
	var gap := c.rng.randf_range(0.02, 0.05)
	for i in c.rng.randi_range(6, 11):
		t += gap * c.rng.randf_range(0.4, 1.8)
		gap *= 1.22
		var level := 0.5 * pow(0.82, i)
		var side := pan + c.rng.randf_range(-0.3, 0.3)
		_tick(c, t, c.rng.randf_range(1500.0, 4200.0), 0.0025, level, side)
		c.ping(t, slab * c.rng.randf_range(2.5, 4.5), 0.014, 0.12 * level, side, -0.25)
	return c.to_stream(false, 0.6, 1.3, 0.0)


func _fly_by(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Un insecte frôle l'oreille : il arrive d'un côté, sa note tombe en passant, il s'éloigne.
	var c := Canvas.new(1.25, 22050, random_seed)
	var wing := c.rng.randf_range(165.0, 230.0)
	var middle := c.rng.randf_range(0.5, 0.68)
	var waver := c.wander(1.2, 0.08, 0.95, 1.05)
	var pitch := func(t: float) -> float:
		return (
			wing
			* float(waver.call(t))
			* (1.12 - 0.24 * smoothstep(middle - 0.18, middle + 0.18, t))
		)
	var swell := func(t: float) -> float:
		var away := (t - middle) / 0.2
		return smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(1.0, 1.2, t)) / (1.0 + away * away)
	var body := [[wing * 3.1, 0.004, 1.0], [wing * 5.7, 0.0025, 0.6], [wing * 9.3, 0.0015, 0.3]]
	c.grind(0.0, 1.22, pitch, swell, body, 0.0, 0.08)
	var side := 1.0 if c.rng.randf() < 0.5 else -1.0
	for i in c.frames:
		var x := side * clampf((float(i) / c.rate - middle) * 3.0, -0.9, 0.9)
		var gains := Canvas._pan_gains(x)
		c.left[i] *= gains.x
		c.right[i] *= gains.y
	return c.to_stream(false, 0.45, 1.2, 0.0)


# --- Vie de fond : de petites bêtes cachées, tout près ---


func _life_peep(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une petite bête cachée : un à trois cris brefs, voisés et un peu éraillés.
	var c := Canvas.new(0.7, 32000, random_seed)
	var base: float = [540.0, 390.0, 680.0, 460.0][variant % 4]
	var notes: int = [2, 1, 3, 2][variant % 4]
	var slide: float = [1.25, 0.72, 1.12, 0.82][variant % 4]
	var at := 0.01
	for i in notes:
		var length := c.rng.randf_range(0.05, 0.09) if notes > 1 else c.rng.randf_range(0.14, 0.18)
		var from := base * c.rng.randf_range(0.92, 1.08)
		var pitch := func(t: float) -> float: return from * lerpf(1.0, slide, t / length)
		var mouth := from * c.rng.randf_range(2.7, 3.3)
		var modes := [[mouth, 0.0035, 1.0], [mouth * 1.63, 0.002, 0.35], [from * 1.02, 0.004, 0.4]]
		c.grind(at, length, pitch, _arc(length, 0.5 * pow(0.8, i)), modes, 0.0, 0.05)
		at += length + c.rng.randf_range(0.06, 0.13)
	_soften(c, 3400.0)
	_lift(c, 180.0)
	return c.to_stream(false, 0.42, 1.0, 0.0)


func _life_buzz(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un insecte posé : les ailes grésillent par à-coups, puis il repart en s'effaçant.
	var c := Canvas.new(1.3, 22050, random_seed)
	var wing: float = [150.0, 205.0, 125.0][variant % 3]
	var bursts: int = [2, 3, 1][variant % 3]
	var body := [[wing * 3.1, 0.004, 1.0], [wing * 5.7, 0.0025, 0.5], [wing * 8.9, 0.0015, 0.2]]
	var at := 0.01
	for i in bursts:
		var length := c.rng.randf_range(0.07, 0.14)
		var waver := c.wander(length, 0.03, wing * 0.93, wing * 1.05)
		c.grind(at, length, waver, _arc(length, 0.4), body, 0.0, 0.08)
		at += length + c.rng.randf_range(0.08, 0.17)
	var leave := c.rng.randf_range(0.32, 0.45)
	var rise := func(t: float) -> float: return wing * (1.0 + 0.3 * t / leave)
	var fading := func(t: float) -> float:
		return 0.55 * smoothstep(0.0, 0.06, t) * pow(maxf(1.0 - t / leave, 0.0), 1.6)
	c.grind(at, leave, rise, fading, body, 0.0, 0.08)
	_soften(c, 2800.0)
	_lift(c, 110.0)
	return c.to_stream(false, 0.4, 1.0, 0.0)


func _life_rustle(variant: int, random_seed: int) -> AudioStreamWAV:
	# Quelque chose de petit dans les feuilles : quelques bonds, chacun sa poignée de brins.
	var c := Canvas.new(1.3, 32000, random_seed)
	var hops: int = [3, 2, 5, 4][variant % 4]
	var tone: float = [900.0, 700.0, 1250.0, 1050.0][variant % 4]
	var at := 0.01
	for i in hops:
		var length := c.rng.randf_range(0.06, 0.13)
		var weight := c.rng.randf_range(0.5, 1.0)
		var grain := c.wander(length, 0.012, 0.0, 1.0)
		var level := func(t: float) -> float:
			return 0.35 * weight * pow(maxf(sin(PI * t / length), 0.0), 1.2) * float(grain.call(t))
		c.noise(at, length, tone * c.rng.randf_range(0.8, 1.25), level, 0.5, true)
		for k in c.rng.randi_range(5, 12):
			var when := at + c.rng.randf() * length
			var hz := c.rng.randf_range(tone * 0.9, tone * 2.4)
			_tick(c, when, hz, 0.0014, 0.22 * weight * pow(c.rng.randf(), 2.0))
		at += length + c.rng.randf_range(0.02, 0.11)
	_soften(c, 3000.0)
	_lift(c, 180.0)
	return c.to_stream(false, 0.42, 1.1, 0.0)


func _life_plop(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un « ploc » au bord de l'eau : l'impact mat, la bulle qui remonte, un petit remous.
	var c := Canvas.new(0.75, 32000, random_seed)
	var low: float = [330.0, 240.0, 520.0, 410.0][variant % 4]
	var after: int = [1, 3, 0, 2][variant % 4]
	c.noise(0.008, 0.09, low * 2.2, _pluck(0.004, 0.018, 0.5), 0.3)
	Cell._drop(c, 0.02, low * c.rng.randf_range(0.93, 1.07), 0.6, 0.0)
	for i in after:
		var when := c.rng.randf_range(0.09, 0.35)
		var hz := low * c.rng.randf_range(1.5, 2.8)
		Cell._drop(c, when, hz, c.rng.randf_range(0.08, 0.2), c.rng.randf_range(-0.3, 0.3))
	var ripple := c.wander(0.5, 0.05, 0.2, 1.0)
	var wash := func(t: float) -> float: return 0.1 * float(ripple.call(t)) * exp(-t / 0.16)
	c.noise(0.04, 0.55, c.wander(0.55, 0.07, 450.0, 900.0), wash, 0.5, true)
	_soften(c, 3200.0)
	_lift(c, 90.0)
	return c.to_stream(false, 0.45, 1.1, 0.0)


# --- Le sillage qui file vers la berge ---


func _wake_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# L'eau fendue sous la surface : un froissement fin qui ondule et de petites bulles, ni vague
	# ni houle.
	var c := Canvas.new(7.0, 32000, random_seed)
	_air(c, 7.0, 0.11, Vector2(650.0, 1500.0), Vector2(0.05, 0.3), 0.45, true)
	_air(c, 7.0, 0.3, Vector2(260.0, 520.0), Vector2(0.05, 0.16), 0.3, true)
	for i in 70:
		var at := c.rng.randf() * 6.85
		var hz := c.rng.randf_range(600.0, 1900.0)
		var level := 0.02 + 0.1 * pow(c.rng.randf(), 3.0)
		Cell._drop(c, at, hz, level, c.rng.randf_range(-0.5, 0.5))
	_soften(c, 3200.0)
	_lift(c, 150.0)
	c.fold_loop(1.0)
	return c.to_stream(true, 0.45, 1.0, 0.0)


func _wake_eddy(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un remous : l'eau qui s'enroule derrière un corps, deux bulles.
	var c := Canvas.new(0.45, 32000, random_seed)
	var from: float = [520.0, 700.0, 430.0, 610.0][variant % 4]
	var length: float = [0.26, 0.2, 0.34, 0.23][variant % 4]
	var turn := func(t: float) -> float: return from * (1.0 + 0.7 * sin(PI * t / length))
	c.noise(0.008, length, turn, _arc(length, 0.35), 0.6, true)
	for i in 1 + variant % 3:
		var at := 0.03 + c.rng.randf() * length
		Cell._drop(c, at, c.rng.randf_range(450.0, 1300.0), c.rng.randf_range(0.08, 0.18), 0.0)
	_soften(c, 2800.0)
	_lift(c, 130.0)
	return c.to_stream(false, 0.45, 1.0, 0.0)


func _wake_land(variant: int, random_seed: int) -> AudioStreamWAV:
	# La terre touchée : un petit clapot sur la vase, puis quelques gouttes qui se font rares.
	var c := Canvas.new(1.5, 32000, random_seed)
	c.noise(0.008, 0.16, 420.0, _pluck(0.006, 0.03, 0.8), 0.35)
	var slap := func(t: float) -> float: return 300.0 + 1500.0 * exp(-t * 18.0)
	c.noise(0.012, 0.2, slap, _pluck(0.008, 0.04, 0.45), 0.5, true)
	Cell._drop(c, 0.03, [260.0, 320.0, 215.0][variant % 3], 0.4, 0.0)
	var at := 0.16
	for i: int in [4, 3, 5][variant % 3]:
		at += c.rng.randf_range(0.07, 0.16) * (1.0 + 0.3 * i)
		var hz := c.rng.randf_range(700.0, 1700.0)
		Cell._drop(c, at, hz, 0.25 * pow(0.7, i), c.rng.randf_range(-0.4, 0.4))
	_soften(c, 3000.0)
	_lift(c, 80.0)
	return c.to_stream(false, 0.48, 1.2, 0.0)


# --- Faune à voix de corps ---


## Nom d'un appel : `faune-<corps>-<espèce>_<variante>`.
static func fauna_name(kind: String, species: int, variant: int) -> String:
	return "faune-%s-%d_%d" % [kind, species, variant]


## Variantes 0 et 1 : un individu ; 2 et 3 : un autre, qui lui répond.
static func _fauna_call(name: String) -> AudioStreamWAV:
	var parts := name.split("-")
	var kind := parts[1]
	var tail := parts[2].split("_")
	var species := tail[0].to_int()
	var variant := tail[1].to_int()
	var spec: Array = FAUNA[kind]
	var body := VoiceBody.from_body(
		spec[1], hash("faune %s %d" % [kind, species]), 1 + (variant >> 1)
	)
	var dry := VoiceSynth.render(body, spec[0], variant)
	return VoiceSynth.to_wav(_outdoors(dry, hash(name), AIR_HZ[kind]))


## Le dehors : quelques retours inégaux et sourds (berge d'en face, sol, troncs).
static func _outdoors(
	raw: PackedFloat32Array, random_seed: int, air_hz: float
) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var rate := VoiceSynth.RATE
	var dry := raw
	for i in 2:
		dry = _low_pass(dry.duplicate(), air_hz, rate)
	var out := dry.duplicate()
	out.resize(dry.size() + int(0.8 * rate))
	var dull := _low_pass(dry.duplicate(), 2200.0, rate)
	var at := 0.0
	var gain := 0.3
	for i in 5:
		at += rng.randf_range(0.045, 0.17)
		var first := int(at * rate)
		for n in dull.size():
			out[first + n] += dull[n] * gain
		gain *= rng.randf_range(0.55, 0.8)
	var top := 0.0001
	for v in out:
		top = maxf(top, absf(v))
	var edge := int(0.004 * rate)
	var last := out.size() - 1
	for n in out.size():
		out[n] *= 0.82 / top * minf(1.0, float(mini(n, last - n)) / edge)
	return out


# --- Annonces des événements de la Donne ---


## Crue : un grondement d'eau lourde, des blocs qui cognent dessous.
func _annonce_crue(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(15.0, 16000, random_seed)
	_air(c, 15.0, 0.9, Vector2(110.0, 250.0), Vector2(0.35, 1.0), 0.35, false)
	_air(c, 15.0, 0.35, Vector2(260.0, 750.0), Vector2(0.03, 0.22), 0.3, true)
	var at := 0.0
	while at < 14.0:
		at += c.rng.randf_range(0.15, 1.4)
		var pan := c.rng.randf_range(-0.7, 0.7)
		var level := c.rng.randf_range(0.15, 0.6)
		c.ping(at, c.rng.randf_range(82.0, 165.0), c.rng.randf_range(0.05, 0.14), level, pan)
		for i in c.rng.randi_range(0, 4):
			var hz := c.rng.randf_range(160.0, 420.0)
			c.ping(at + 0.05 * i, hz, 0.02, level * 0.2, pan, 0.5, 0.003)
	_lift(c, 48.0)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.75, 1.5)


## Brume : presque rien, un air feutré, une goutte étouffée de loin en loin.
func _annonce_brume(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(17.0, 16000, random_seed)
	_air(c, 17.0, 2.2, Vector2(170.0, 420.0), Vector2(0.15, 0.8), 0.15, false)
	var at := 1.0
	while at < 15.0:
		at += c.rng.randf_range(1.5, 4.5)
		var pan := c.rng.randf_range(-0.8, 0.8)
		c.ping(at, c.rng.randf_range(380.0, 700.0), 0.025, 0.06, pan, 0.4, 0.004)
	_lift(c, 48.0)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.5, 1.2)


## Floraison : des insectes dispersés qui passent, chacun son battement d'aile.
func _annonce_floraison(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(16.0, 22050, random_seed)
	for i in 16:
		var length := c.rng.randf_range(1.5, 5.0)
		var at := c.rng.randf_range(0.0, 16.0 - length)
		var wing := c.rng.randf_range(130.0, 250.0)
		var drift := c.wander(length, 0.3, wing * 0.92, wing * 1.08)
		var swell := _arc(length, c.rng.randf_range(0.2, 0.8))
		var modes := [[wing * 2.0, 0.008, 1.0], [wing * 3.0, 0.005, 0.5], [wing * 5.0, 0.003, 0.2]]
		c.grind(at, length, drift, swell, modes, c.rng.randf_range(-0.9, 0.9), 0.04)
	_air(c, 16.0, 1.4, Vector2(2500.0, 4200.0), Vector2(0.004, 0.016), 0.3, true)
	c.fold_loop(2.0)
	return c.to_stream(true, 0.55, 1.2)


## Troupeau : des dizaines de pieds lourds, par foulées irrégulières, loin.
func _annonce_troupeau(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(16.0, 16000, random_seed)
	_air(c, 16.0, 0.8, Vector2(60.0, 150.0), Vector2(0.1, 0.5), 0.3, false)
	for beast in 14:
		var t := c.rng.randf_range(0.0, 0.8)
		var step := c.rng.randf_range(0.55, 0.9)
		var pan := c.rng.randf_range(-0.8, 0.8)
		var near := c.rng.randf_range(0.25, 1.0)
		var hz := c.rng.randf_range(48.0, 95.0)
		while t < 15.4:
			for foot: float in [0.0, 0.13]:
				var at := t + foot + c.rng.randf_range(-0.03, 0.03)
				at = maxf(at, 0.0)
				var level := near * c.rng.randf_range(0.3, 0.7)
				c.ping(at, hz * c.rng.randf_range(0.85, 1.15), 0.035, level, pan, -0.3, 0.004)
				var scuff := c.rng.randf_range(250.0, 800.0)
				c.noise(at, 0.09, scuff, _pluck(0.004, 0.022, level * 0.9), 0.2, false, pan)
			t += step * c.rng.randf_range(0.85, 1.25)
			# Il arrive que la bête s'arrête.
			if c.rng.randf() < 0.07:
				t += c.rng.randf_range(0.8, 2.5)
	c.fold_loop(1.5)
	return c.to_stream(true, 0.75, 1.5)


## Carcasse : un nuage serré de mouches qui se lèvent et se reposent.
func _annonce_mouches(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(11.0, 22050, random_seed)
	for i in 8:
		var wing := c.rng.randf_range(165.0, 275.0)
		var drift := c.wander(11.0, 0.11, wing * 0.8, wing * 1.25)
		var lift := c.wander(11.0, 0.45, -0.7, 0.8)
		var swell := func(t: float) -> float: return maxf(lift.call(t), 0.0)
		var modes := [[wing * 3.0, 0.004, 0.7], [wing * 6.0, 0.0018, 0.5]]
		modes.append([c.rng.randf_range(1700.0, 2600.0), 0.001, 0.25])
		c.grind(0.0, 11.0, drift, swell, modes, c.rng.randf_range(-0.25, 0.25), 0.05)
	c.fold_loop(1.0)
	return c.to_stream(true, 0.6, 1.3)


## Éboulis : des pierres qui se détachent une à une, puis une coulée courte.
func _annonce_eboulis(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(5.5, 22050, random_seed)
	var t := 0.05
	var gap := c.rng.randf_range(0.5, 0.75)
	var pan := c.rng.randf_range(-0.4, 0.4)
	for i in c.rng.randi_range(4, 6):
		_stone(c, t, c.rng.randf_range(0.35, 0.9), pan + c.rng.randf_range(-0.2, 0.2))
		t += gap * c.rng.randf_range(0.3, 1.7)
		gap *= c.rng.randf_range(0.55, 1.1)
	var length := minf(c.rng.randf_range(1.6, 2.3), 5.2 - t)
	for i in 90:
		var x := pow(c.rng.randf(), 1.3)
		var level := sin(PI * minf(x * 1.2 + 0.08, 1.0)) * c.rng.randf_range(0.08, 0.5)
		_stone(c, t + x * length, level, pan + c.rng.randf_range(-0.4, 0.4))
	c.noise(t, length, c.wander(length, 0.15, 300.0, 1100.0), _arc(length, 0.22), 0.2, false, pan)
	return c.to_stream(false, 0.8, 1.5)


## Un choc de pierre : claquement sourd et deux modes qui ne s'accordent pas.
static func _stone(c: Canvas, at: float, level: float, pan: float) -> void:
	var hz := c.rng.randf_range(260.0, 950.0)
	c.ping(at, hz, 0.011, level * 0.5, pan, 0.0, 0.0002)
	c.ping(at, hz * c.rng.randf_range(1.6, 2.4), 0.006, level * 0.3, pan, 0.0, 0.0002)
	c.ping(at, c.rng.randf_range(70.0, 130.0), 0.025, level * 0.4, pan, -0.3)
	c.noise(at, 0.05, 2200.0, _pluck(0.0003, 0.008, level * 0.8), 0.2, false, pan)
