extends RefCounted
## Recettes de l'ouverture et du monde extérieur : bruit filtré, matières, souffles. Aucune note
## tenue : les corps vibrants sont excités par du bruit et leur hauteur dérive sans cesse.
## Les animaux de l'an 6200 sont inventés.

const Canvas := preload("res://audio/sound_canvas.gd")
const Cell := preload("res://audio/sound_voices.gd")

## Surfaces de pas reconnues.
const SURFACES: Array[String] = ["herbe", "boue", "neige", "pierre", "eau"]


static func render(name: String) -> AudioStreamWAV:
	var parts := name.rsplit("_", true, 1)
	var family := name
	var variant := 0
	if parts.size() == 2 and parts[1].is_valid_int():
		family = parts[0]
		variant = parts[1].to_int()
	return new().call("_" + family, variant, hash(name))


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
		c.noise(hit[0], 0.3, 260.0, _pluck(0.004, 0.035, 0.4 * hit[1]), 0.3)
		c.grind(hit[0], 0.12, 70.0, 0.15 * hit[1], Cell._membrane(150.0))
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
	# 0 et 1 : proche, la déchirure puis le roulement. 2 et 3 : lointain, le roulement seul.
	var c := Canvas.new(8.0, 22050, random_seed)
	var near := variant < 2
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
	return c.to_stream(false, 0.9 if near else 0.7, 2.2 if near else 1.4)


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
	var c := Canvas.new(0.45, 32000, random_seed)
	c.noise(0.0, 0.2, 130.0, _pluck(0.004, 0.03, 0.8), 0.3)
	c.noise(0.0, 0.3, c.wander(0.3, 0.05, 1800.0, 4200.0), _arc(0.3, 0.35), 0.3, true)
	for i in 26:
		var at := c.rng.randf() * 0.25
		var tick := _pluck(0.0002, 0.003, c.rng.randf_range(0.1, 0.6))
		c.noise(at, 0.015, c.rng.randf_range(2000.0, 5000.0), tick, 0.5, true)
	return c.to_stream(false, 0.65, 1.4)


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
	return c.to_stream(false, 0.7, 1.7)


func _neige(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.55, 32000, random_seed)
	c.noise(0.0, 0.25, 160.0, _pluck(0.01, 0.05, 0.7), 0.3)
	# Le crissement : la croûte cède par accrocs serrés.
	var modes := [[1300.0, 0.002, 1.0], [2900.0, 0.0012, 0.8]]
	var pack := func(t: float) -> float: return 260.0 - 500.0 * t
	c.grind(0.01, 0.3, pack, _arc(0.3, 0.9), modes, 0.0, 0.9)
	c.noise(0.0, 0.32, 2400.0, _arc(0.32, 0.45), 0.1, true)
	return c.to_stream(false, 0.65, 1.6)


func _pierre(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.3, 32000, random_seed)
	c.noise(0.0, 0.1, c.rng.randf_range(700.0, 1100.0), _pluck(0.0005, 0.012, 1.0), 0.45, true)
	c.noise(0.0, 0.15, 180.0, _pluck(0.001, 0.02, 0.9), 0.3)
	for i in c.rng.randi_range(2, 5):
		Cell._snap(c, c.rng.randf_range(0.004, 0.11), c.rng.randf_range(0.04, 0.18), 0.0)
	return c.to_stream(false, 0.65, 1.5)


func _eau(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.8, 32000, random_seed)
	var splash := func(t: float) -> float: return 350.0 + 3200.0 * exp(-t * 10.0)
	c.noise(0.0, 0.4, splash, _pluck(0.008, 0.09, 1.0), 0.2)
	c.noise(0.02, 0.3, 140.0, _pluck(0.01, 0.06, 0.8), 0.4)
	for i in c.rng.randi_range(10, 18):
		var x := c.rng.randf()
		var pan := c.rng.randf_range(-0.4, 0.4)
		Cell._drop(c, 0.05 + 0.6 * x, c.rng.randf_range(350.0, 1700.0), 0.35 * (1.0 - x), pan)
	return c.to_stream(false, 0.7, 1.4)


func _thud(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le poids des grosses bêtes, sous le bruit de la surface.
	var c := Canvas.new(0.6, 22050, random_seed)
	c.noise(0.0, 0.5, 70.0, _pluck(0.006, 0.09, 1.0), 0.45)
	c.noise(0.0, 0.2, 220.0, _pluck(0.002, 0.025, 0.4), 0.2)
	return c.to_stream(false, 0.8, 1.8)
