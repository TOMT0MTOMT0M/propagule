extends RefCounted
## Recettes de tous les sons de la phase cellule. Chaque recette rend un AudioStreamWAV.
## Tout est original et calculé : aucun échantillon enregistré, aucune mélodie écrite.
## Les sons accordés sont rendus sur ré (ROOT_HZ) ; le directeur les transpose.

const Canvas := preload("res://audio/sound_canvas.gd")

const ROOT_HZ := 73.416
## Instant, dans `tier_up`, où la tension cède et où l'accord s'ouvre.
const TIER_RELEASE := 2.4

const NAMES: Array[String] = [
	"ui_hover",
	"ui_confirm",
	"eat_0",
	"eat_1",
	"eat_2",
	"hit_0",
	"hit_1",
	"place_organelle",
	"bubble_0",
	"bubble_1",
	"bubble_2",
	"bubble_3",
	"bubble_4",
	"bubble_5",
	"crackle_0",
	"crackle_1",
	"crackle_2",
	"crackle_3",
	"pulse",
	"mote",
	"glass",
	"far_0",
	"far_1",
	"water_loop",
	"root_loop",
	"dread_loop",
	"pad_low",
	"pad_mid",
	"death",
	"tier_up",
]


static func render(name: String) -> AudioStreamWAV:
	var parts := name.rsplit("_", true, 1)
	var family := name
	var variant := 0
	if parts.size() == 2 and parts[1].is_valid_int():
		family = parts[0]
		variant = parts[1].to_int()
	return new().call("_" + family, variant, hash(name))


static func _pluck(attack: float, decay: float, level: float) -> Callable:
	return func(t: float) -> float: return level * (1.0 - exp(-t / attack)) * exp(-t / decay)


# --- Fond sous-marin ---


func _water_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(17.0, 22050, random_seed)
	var swell := func(t: float) -> float: return 0.75 + 0.25 * sin(t * 0.74)
	var flow := func(t: float) -> float: return 0.12 + 0.08 * sin(t * 1.13 + 1.0)
	c.noise(0.0, 17.0, func(t: float) -> float: return 210.0 + 90.0 * sin(t * 0.52), swell)
	c.noise(0.0, 17.0, 60.0, 1.3, 0.3)
	c.noise(
		0.0, 17.0, func(t: float) -> float: return 820.0 + 300.0 * sin(t * 0.9), flow, 0.6, true
	)
	c.fold_loop(3.0)
	return c.to_stream(true)


func _bubble(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une bulle sonne comme un ressort d'air : note brève qui monte quand elle s'arrache.
	var c := Canvas.new(1.3, 32000, random_seed)
	var pan := -0.75 + 0.3 * variant
	var t := 0.0
	for i in 1 + variant % 4 + c.rng.randi_range(0, 2):
		var f := c.rng.randf_range(380.0, 1150.0)
		var decay := 22.0 / f
		var rise := c.rng.randf_range(1.5, 5.0)
		c.tone(
			t,
			0.3,
			func(x: float) -> float: return f * (1.0 + x * rise),
			_pluck(0.003, decay, c.rng.randf_range(0.3, 1.0)),
			pan + c.rng.randf_range(-0.2, 0.2)
		)
		t += c.rng.randf_range(0.05, 0.22)
	return c.to_stream(false, 0.7)


func _crackle(variant: int, random_seed: int) -> AudioStreamWAV:
	# Crépitement des petits animaux à coque : grappes de clics très courts, lointains.
	var c := Canvas.new(1.6, 32000, random_seed)
	for i in 7 + variant * 4:
		var t := c.rng.randf() * c.rng.randf() * 1.4
		c.noise(
			t,
			0.03,
			c.rng.randf_range(1600.0, 4300.0),
			_pluck(0.0004, 0.004, c.rng.randf_range(0.1, 1.0)),
			0.8,
			true,
			c.rng.randf_range(-0.9, 0.9)
		)
	return c.to_stream(false, 0.7)


func _far(variant: int, random_seed: int) -> AudioStreamWAV:
	# Quelque chose d'immense, très loin. On ne doit jamais savoir quoi.
	var c := Canvas.new(6.0, 22050, random_seed)
	var base := 92.0 if variant == 0 else 128.0
	var bend := -0.28 if variant == 0 else 0.2
	var glide := func(t: float) -> float: return base * (1.0 + bend * smoothstep(1.0, 5.0, t))
	var body := func(t: float) -> float: return pow(sin(PI * t / 6.0), 2.0)
	c.noise(0.0, 6.0, glide, body, 0.97, true)
	for h: int in [1, 2, 3]:
		c.tone(
			0.0,
			6.0,
			func(t: float) -> float: return glide.call(t) * h * (1.0 + 0.006 * sin(t * 21.0)),
			func(t: float) -> float: return body.call(t) * 0.12 / h,
			0.0,
			0.002
		)
	return c.to_stream(false, 0.7)


# --- Nappe générative ---


func _root_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Pédale de tonique. Fréquences et ondulations tombent justes sur 16 s : boucle parfaite.
	var c := Canvas.new(16.0, 22050, random_seed)
	var partials := [[0.5, 1.0, 1], [1.0, 0.55, 2], [1.5, 0.22, 3], [2.0, 0.12, 5]]
	for p: Array in partials:
		var f := roundf(ROOT_HZ * p[0] * 16.0) / 16.0
		var level: float = p[1]
		var turns: int = p[2]
		c.tone(
			0.0,
			16.0,
			f,
			func(t: float) -> float: return level * (0.65 + 0.35 * sin(TAU * turns * t / 16.0 + f))
		)
	return c.to_stream(true)


func _pad_low(_variant: int, random_seed: int) -> AudioStreamWAV:
	return _pad(ROOT_HZ, 7, 1.25, random_seed)


func _pad_mid(_variant: int, random_seed: int) -> AudioStreamWAV:
	return _pad(ROOT_HZ * 2.0, 6, 1.6, random_seed)


func _pad(f: float, count: int, slope: float, random_seed: int) -> AudioStreamWAV:
	# Chaque harmonique respire à son rythme : le timbre bouge comme une membrane.
	var c := Canvas.new(13.0, 22050, random_seed)
	for h in range(1, count + 1):
		var level := pow(h, -slope)
		var speed := c.rng.randf_range(0.5, 1.7)
		var offset := c.rng.randf() * TAU
		var delay := 0.35 * (h - 1)
		var env := func(t: float) -> float:
			var rise := smoothstep(delay, 3.4 + delay, t)
			var fall := 1.0 - smoothstep(7.0 - delay * 0.5, 13.0, t)
			return level * rise * fall * fall * (0.7 + 0.3 * sin(t * speed + offset))
		c.tone(
			0.0,
			13.0,
			func(t: float) -> float: return f * h * (1.0 + 0.0012 * sin(t * 2.3 + h)),
			env,
			c.rng.randf_range(-0.25, 0.25),
			0.0014
		)
	c.noise(
		0.0,
		13.0,
		f * 4.0,
		func(t: float) -> float: return 0.05 * pow(sin(PI * t / 13.0), 2.0),
		0.9,
		true
	)
	return c.to_stream(false)


func _mote(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Goutte accordée, douce, à ré4.
	var c := Canvas.new(3.5, 32000, random_seed)
	var f := ROOT_HZ * 4.0
	c.tone(0.0, 3.5, f, _pluck(0.012, 0.8, 1.0), -0.1, 0.0008)
	c.tone(0.0, 3.5, f * 2.0, _pluck(0.008, 0.4, 0.3), 0.3, 0.001)
	c.tone(0.0, 1.0, f * 3.01, _pluck(0.004, 0.12, 0.22), -0.3)
	c.tone(0.0, 0.3, func(t: float) -> float: return f * (0.6 + 2.0 * t), _pluck(0.003, 0.03, 0.4))
	return c.to_stream(false)


func _glass(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Lueur : partiels de coque mince, sans attaque marquée, à ré5.
	var c := Canvas.new(5.0, 32000, random_seed)
	var f := ROOT_HZ * 8.0
	for p: Array in [[1.0, 1.0, 1.6], [2.0, 0.35, 1.1], [2.76, 0.22, 0.8], [5.4, 0.1, 0.45]]:
		c.tone(0.0, 5.0, f * p[0], _pluck(0.09, p[2], p[1]), c.rng.randf_range(-0.7, 0.7), 0.0012)
	return c.to_stream(false)


func _dread_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Secondes mineures graves : les battements font le malaise, pas le volume.
	var c := Canvas.new(16.0, 22050, random_seed)
	for p: Array in [
		[1.0, 1.0, 0.0],
		[1.0595, 0.8, 0.3],
		[1.498, 0.5, -0.5],
		[2.12, 0.45, 0.5],
		[2.98, 0.34, -0.7],
		[4.24, 0.22, 0.7]
	]:
		var f := roundf(ROOT_HZ * p[0] * 16.0) / 16.0
		var level: float = p[1]
		var turns := c.rng.randi_range(1, 4)
		c.tone(
			0.0,
			16.0,
			f,
			func(t: float) -> float: return level * (0.6 + 0.4 * sin(TAU * turns * t / 16.0 + f)),
			p[2]
		)
	return c.to_stream(true)


func _pulse(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Double battement sourd, plus proche d'une pompe que d'un tambour.
	var c := Canvas.new(0.9, 22050, random_seed)
	for hit: Array in [[0.0, 1.0], [0.21, 0.6]]:
		c.tone(
			hit[0],
			0.6,
			func(t: float) -> float: return 56.0 + 90.0 * exp(-t * 22.0),
			_pluck(0.008, 0.12, hit[1])
		)
		c.noise(hit[0], 0.3, 260.0, _pluck(0.006, 0.05, 0.5 * hit[1]))
	return c.to_stream(false)


# --- Événements ---


func _eat(variant: int, random_seed: int) -> AudioStreamWAV:
	# La membrane s'ouvre (aspiration), se referme (goutte accordée à ré4).
	var c := Canvas.new(0.8, 32000, random_seed)
	var f := ROOT_HZ * 4.0
	var gulp := 0.07 + 0.015 * variant
	c.noise(
		0.0,
		gulp + 0.03,
		func(t: float) -> float: return 350.0 + t * 14000.0,
		func(t: float) -> float:
			return 0.5 * smoothstep(0.0, gulp, t) * (1.0 - smoothstep(gulp, gulp + 0.03, t)),
		0.6,
		true
	)
	c.tone(
		gulp,
		0.7,
		func(t: float) -> float: return f * (1.0 - 0.45 * exp(-t * 55.0)),
		_pluck(0.004, 0.13, 1.0)
	)
	c.tone(gulp + 0.02, 0.5, f * 2.0, _pluck(0.004, 0.07, 0.3), 0.3)
	c.tone(
		gulp,
		0.3,
		func(t: float) -> float: return 70.0 + 90.0 * exp(-t * 30.0),
		_pluck(0.004, 0.06, 0.7)
	)
	return c.to_stream(false)


func _hit(variant: int, random_seed: int) -> AudioStreamWAV:
	# Choc mou, puis la membrane qui grince et se retend.
	var c := Canvas.new(1.1, 32000, random_seed)
	var side := -0.35 if variant == 0 else 0.35
	c.tone(
		0.0,
		0.6,
		func(t: float) -> float: return 52.0 + 130.0 * exp(-t * 32.0),
		_pluck(0.002, 0.13, 1.0)
	)
	c.noise(
		0.0,
		0.4,
		func(t: float) -> float: return 300.0 + 2600.0 * exp(-t * 24.0),
		_pluck(0.001, 0.06, 1.1)
	)
	for ratio: float in [1.0, 1.414, 2.09]:
		c.tone(
			0.02,
			0.9,
			func(t: float) -> float:
				return 233.0 * ratio * (1.0 - 0.22 * t + 0.05 * sin(t * 95.0) * exp(-t * 6.0)),
			_pluck(0.006, 0.16, 0.26 / ratio),
			side
		)
	return c.to_stream(false)


func _death(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La membrane cède, le contenu se disperse, une dernière note s'éteint sans se résoudre.
	var c := Canvas.new(6.5, 32000, random_seed)
	c.tone(
		0.0,
		1.5,
		func(t: float) -> float: return 34.0 + 100.0 * exp(-t * 9.0),
		_pluck(0.003, 0.4, 0.9)
	)
	c.noise(
		0.0,
		4.0,
		func(t: float) -> float: return 120.0 + 2600.0 * exp(-t * 2.2),
		_pluck(0.004, 0.7, 0.8)
	)
	for p: Array in [[2.0, 0.4, -0.4], [2.378, 0.32, 0.4], [2.997, 0.25, 0.0], [4.49, 0.1, 0.6]]:
		var f: float = ROOT_HZ * p[0]
		c.tone(
			0.1,
			6.4,
			func(t: float) -> float: return f * (1.0 - 0.16 * smoothstep(0.3, 6.0, t)),
			_pluck(0.15, 1.7, p[1]),
			p[2],
			0.002
		)
	for i in 22:
		var t := 0.15 + 3.6 * pow(c.rng.randf(), 1.6)
		var f := c.rng.randf_range(260.0, 1300.0) * (1.0 - t * 0.12)
		c.tone(
			t,
			0.25,
			func(x: float) -> float: return f * (1.0 + 2.5 * x),
			_pluck(0.003, 0.03, 0.24 * exp(-t * 0.5)),
			c.rng.randf_range(-0.9, 0.9)
		)
	return c.to_stream(false)


func _place_organelle(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Un corps s'enfonce dans le gel, puis s'accorde au reste : quinte qui se cale.
	var c := Canvas.new(1.8, 32000, random_seed)
	var f := ROOT_HZ * 4.0
	c.tone(
		0.0,
		0.4,
		func(t: float) -> float: return 80.0 + 110.0 * exp(-t * 35.0),
		_pluck(0.003, 0.08, 0.9)
	)
	c.noise(
		0.0,
		0.25,
		func(t: float) -> float: return 1400.0 * exp(-t * 12.0) + 200.0,
		_pluck(0.003, 0.05, 0.5),
		0.5
	)
	c.tone(
		0.09,
		1.6,
		func(t: float) -> float: return f * (1.0 - 0.06 * exp(-t * 16.0)),
		_pluck(0.01, 0.35, 0.6),
		-0.3
	)
	c.tone(
		0.17,
		1.6,
		func(t: float) -> float: return f * 1.5 * (1.0 + 0.05 * exp(-t * 14.0)),
		_pluck(0.01, 0.42, 0.5),
		0.3
	)
	c.tone(0.17, 1.2, f * 3.0, _pluck(0.008, 0.2, 0.12), 0.0, 0.001)
	return c.to_stream(false)


func _ui_hover(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.16, 44100, random_seed)
	var f := ROOT_HZ * 12.0
	c.tone(
		0.0, 0.16, func(t: float) -> float: return f * (0.9 + 1.2 * t), _pluck(0.004, 0.022, 1.0)
	)
	c.noise(0.0, 0.05, 2400.0, _pluck(0.001, 0.006, 0.3), 0.5, true)
	return c.to_stream(false, 0.6)


func _ui_confirm(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.8, 44100, random_seed)
	var f := ROOT_HZ * 8.0
	c.tone(
		0.0,
		0.5,
		func(t: float) -> float: return f * (1.0 - 0.3 * exp(-t * 90.0)),
		_pluck(0.003, 0.07, 0.8),
		-0.25
	)
	c.tone(0.075, 0.7, f * 1.5, _pluck(0.004, 0.14, 0.7), 0.25)
	c.tone(0.075, 0.5, f * 3.0, _pluck(0.003, 0.06, 0.15), 0.25)
	c.tone(
		0.0,
		0.2,
		func(t: float) -> float: return 90.0 + 90.0 * exp(-t * 50.0),
		_pluck(0.002, 0.03, 0.6)
	)
	return c.to_stream(false, 0.7)


func _tier_up(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une division, racontée par le son : une note s'étrangle et se scinde en deux (gauche et
	# droite), l'eau retient son souffle, puis tout s'ouvre du grave vers l'aigu.
	var c := Canvas.new(12.0, 32000, random_seed)
	_tier_strain(c)
	_tier_bloom(c)
	return c.to_stream(false, 0.92)


func _tier_strain(c: Canvas) -> void:
	var hold := TIER_RELEASE - 0.16
	var strain := func(t: float) -> float:
		var x := t / hold
		var throb := 0.62 + 0.38 * sin(TAU * (2.0 * t + 9.0 * t * x * x / 3.0))
		return pow(x, 1.7) * throb * (1.0 - smoothstep(hold - 0.05, hold, t))
	for side: float in [-1.0, 1.0]:
		# La dominante se fend : une moitié descend d'un ton, l'autre monte d'un ton.
		var split := func(t: float) -> float: return 1.0 + side * 0.1225 * pow(t / hold, 3.0)
		for h: int in [1, 2, 3, 4]:
			c.tone(
				0.0,
				hold,
				func(t: float) -> float: return ROOT_HZ * 1.498 * h * split.call(t),
				func(t: float) -> float: return strain.call(t) * 0.3 / h,
				side * 0.85
			)
	c.noise(
		0.0,
		hold,
		func(t: float) -> float: return 180.0 + 3200.0 * pow(t / hold, 3.0),
		func(t: float) -> float:
			return 0.4 * pow(t / hold, 3.0) * (1.0 - smoothstep(hold - 0.05, hold, t)),
		0.6,
		true
	)


func _tier_bloom(c: Canvas) -> void:
	var at := TIER_RELEASE
	c.tone(
		at,
		6.0,
		func(t: float) -> float: return ROOT_HZ * 0.5 + 60.0 * exp(-t * 11.0),
		_pluck(0.004, 1.3, 0.85)
	)
	c.noise(
		at,
		5.0,
		func(t: float) -> float: return 180.0 + 2600.0 * exp(-t * 1.7),
		_pluck(0.01, 0.8, 0.55)
	)
	# Ré, la, ré, fa#, la, mi, la, do#, fa# : les voix entrent par paires, une par sœur.
	var steps: Array[int] = [0, 7, 12, 16, 19, 26, 31, 35, 40]
	for i in steps.size():
		var f := ROOT_HZ * pow(2.0, steps[i] / 12.0)
		var delay := 0.02 + 0.026 * i * i
		var level := 0.46 / (1.0 + 0.15 * i)
		var pan := (0.15 + 0.08 * i) * (1.0 if i % 2 == 0 else -1.0)
		for h: int in [1, 2, 3]:
			c.tone(
				at + delay,
				9.4 - delay,
				func(t: float) -> float:
					return f * h * (1.0 + 0.0022 * sin(t * 29.0) * smoothstep(0.4, 1.8, t)),
				_pluck(0.05 + 0.05 * i, 2.5, level / pow(h, 1.5)),
				pan,
				0.0012
			)
	# Deuxième vague : la basse glisse sur le quatrième degré sous l'accord tenu.
	for p: Array in [[0.6674, 0.75], [1.3348, 0.4], [2.6697, 0.2]]:
		var swell: float = p[1]
		c.tone(
			at + 2.1,
			7.3,
			ROOT_HZ * p[0],
			func(t: float) -> float: return swell * smoothstep(0.0, 0.8, t) * exp(-t / 1.9),
			0.0,
			0.0008
		)
	# Poussière lumineuse qui retombe.
	var sparks: Array[int] = [48, 52, 55, 59, 62, 64, 67]
	for i in 30:
		var t := at + 0.5 + 5.2 * pow(c.rng.randf(), 1.3)
		var f := ROOT_HZ * pow(2.0, sparks[c.rng.randi() % sparks.size()] / 12.0)
		c.tone(
			t,
			minf(2.0, 12.0 - t),
			f,
			_pluck(0.012, 0.35, 0.1 * exp(-(t - at) * 0.25)),
			c.rng.randf_range(-0.95, 0.95)
		)
