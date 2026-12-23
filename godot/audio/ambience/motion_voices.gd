extends "res://audio/ambience/ambience_voices.gd"
## Recettes des gestes de la rive : déterrer, petites bêtes qui détalent, frottements et chocs.
## Chargé par `ambience_voices.gd` (`render`) pour les familles de `MOTION_FAMILIES`.

# --- Déterrer un tubercule ---


func _dig_earth(variant: int, random_seed: int) -> AudioStreamWAV:
	# Un coup de patte dans la terre meuble : les griffes raclent, les mottes cèdent.
	var length: float = [0.26, 0.31, 0.22, 0.35][variant % 4]
	var claws: int = [3, 4, 2, 3][variant % 4]
	var clods: int = [6, 9, 4, 11][variant % 4]
	var hz: float = [380.0, 300.0, 460.0, 340.0][variant % 4]
	var c := Canvas.new(length, 32000, random_seed)
	var rake := length * 0.55
	for i in claws:
		var at := 0.004 + i * c.rng.randf_range(0.008, 0.022)
		var modes := [[hz * c.rng.randf_range(0.85, 1.2), 0.0035, 0.8], [hz * 2.4, 0.0018, 0.35]]
		var speed := c.wander(rake, 0.03, 190.0, 380.0)
		c.grind(at, rake, speed, _arc(rake, 0.5), modes, c.rng.randf_range(-0.3, 0.3), 0.9)
	c.noise(0.004, length * 0.8, c.wander(length, 0.04, 260.0, 620.0), _arc(length * 0.8, 0.7), 0.3)
	c.noise(0.012, 0.14, 130.0, _pluck(0.006, 0.03, 0.8), 0.35)
	for i in clods:
		var at := c.rng.randf_range(0.04, length - 0.05)
		var level := 0.45 * pow(c.rng.randf(), 1.5)
		_tick(c, at, c.rng.randf_range(hz, hz * 3.0), 0.004, level, c.rng.randf_range(-0.4, 0.4))
	for i in c.rng.randi_range(1, 3):
		var at := c.rng.randf_range(length * 0.4, length - 0.07)
		_stone(c, at, c.rng.randf_range(0.08, 0.18), c.rng.randf_range(-0.4, 0.4))
	_soften(c, 2800.0)
	_lift(c, 90.0)
	return c.to_stream(false, 0.45, 1.2, 0.0)


func _unearth(variant: int, random_seed: int) -> AudioStreamWAV:
	# Les radicelles lâchent une à une, le tubercule sort d'un coup, la terre retombe.
	var length: float = [0.5, 0.44, 0.58, 0.54][variant % 4]
	var roots: int = [11, 8, 17, 14][variant % 4]
	var pop: float = [190.0, 240.0, 155.0, 215.0][variant % 4]
	var c := Canvas.new(length, 32000, random_seed)
	var pull := length * 0.45
	var grain := c.wander(pull, 0.015, 0.1, 1.0)
	var strain := func(t: float) -> float:
		return 0.4 * grain.call(t) * smoothstep(0.0, pull * 0.7, t)
	c.noise(0.004, pull, c.wander(pull, 0.03, 420.0, 950.0), strain, 0.55, true)
	for i in roots:
		var at := 0.006 + pull * sqrt(c.rng.randf())
		var level := 0.15 + 0.4 * pow(c.rng.randf(), 2.0)
		_tick(c, at, c.rng.randf_range(700.0, 2100.0), 0.0016, level, c.rng.randf_range(-0.3, 0.3))
	var out := pull + 0.012
	Cell._drop(c, out, pop, 0.55, 0.0)
	c.noise(out, 0.13, 150.0, _pluck(0.003, 0.028, 1.0), 0.4)
	c.noise(out + 0.004, 0.07, pop * 3.2, _pluck(0.002, 0.014, 0.5), 0.65, true)
	var fall := length - out - 0.04
	c.noise(
		out + 0.03, fall, c.wander(fall, 0.035, 300.0, 700.0), _pluck(0.02, fall * 0.3, 0.4), 0.2
	)
	for i in c.rng.randi_range(8, 15):
		var x := c.rng.randf()
		var at := out + 0.03 + fall * x * 0.85
		var level := 0.28 * (1.0 - x) * c.rng.randf()
		_tick(c, at, c.rng.randf_range(350.0, 1300.0), 0.0035, level, c.rng.randf_range(-0.5, 0.5))
	_soften(c, 3000.0)
	_lift(c, 85.0)
	return c.to_stream(false, 0.5, 1.2, 0.0)
