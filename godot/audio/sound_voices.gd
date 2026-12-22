extends RefCounted
## Recettes de tous les sons de la phase cellule. Chaque recette rend un AudioStreamWAV.
## Tout est original et calculé : aucun échantillon enregistré, aucune mélodie écrite.
## Intention : une prise d'hydrophone, organique et un peu sale. Trois gestes propres au jeu :
## la voix d'eau (chapelet de bulles), le craquement de membrane, le claquement de coque.
## Les sons accordés sont rendus sur ré (ROOT_HZ) ; le directeur les transpose.

const Canvas := preload("res://audio/sound_canvas.gd")

const ROOT_HZ := 73.416
## Instant, dans `tier_up`, où la tension cède et où l'accord s'ouvre.
const TIER_RELEASE := 1.7

const NAMES: Array[String] = [
	"ui_hover",
	"ui_confirm",
	"eat_0",
	"eat_1",
	"eat_2",
	"eat_3",
	"eat_4",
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
	"crackle_4",
	"crackle_5",
	"voice_0",
	"voice_1",
	"voice_2",
	"voice_3",
	"voice_4",
	"creak_0",
	"creak_1",
	"creak_2",
	"creak_3",
	"pulse",
	"mote",
	"glass",
	"far_0",
	"far_1",
	"water_loop",
	"swell_loop",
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


static func _arc(length: float, level: float) -> Callable:
	return func(t: float) -> float: return level * pow(maxf(sin(PI * t / length), 0.0), 1.5)


# --- Gestes propres au jeu ---


## Bulle : plus elle est grosse, plus elle est grave et longue (Minnaert).
static func _drop(c: Canvas, at: float, hz: float, amp: float, pan: float) -> void:
	var decay := 7.0 / hz + 0.004
	c.ping(at, hz, decay, amp, pan, c.rng.randf_range(0.15, 0.7))


## La voix d'eau : des bulles en syllabes dont la hauteur dessine une inflexion.
static func _utter(
	c: Canvas, at: float, hz: float, syllables: int, amp: float, pan: float
) -> void:
	var t := at
	for s in syllables:
		var bend := c.rng.randf_range(-0.45, 0.6)
		var count := c.rng.randi_range(5, 14)
		var base := hz * c.rng.randf_range(0.75, 1.35)
		for i in count:
			var x := float(i) / count
			var f := base * (1.0 + bend * x) * c.rng.randf_range(0.92, 1.09)
			_drop(c, t, f, amp * (0.25 + sin(PI * x)) * c.rng.randf_range(0.4, 1.0), pan)
			t += c.rng.randf_range(0.011, 0.042)
		t += c.rng.randf_range(0.07, 0.24)


## Claquement de coque : un clic très sec suivi de deux modes brefs.
static func _snap(c: Canvas, at: float, amp: float, pan: float) -> void:
	var hz := c.rng.randf_range(1900.0, 5200.0)
	c.noise(at, 0.012, hz * 1.3, _pluck(0.0001, 0.0012, amp * 1.6), 0.2, true, pan)
	c.ping(at, hz, 0.0016, amp * 0.7, pan, 0.0, 0.0001)
	c.ping(at + 0.0004, hz * 1.71, 0.0009, amp * 0.4, pan, 0.0, 0.0001)


static func _membrane(hz: float) -> Array:
	return [[hz, 0.014, 1.0], [hz * 1.83, 0.009, 0.7], [hz * 3.17, 0.005, 0.5]]


# --- Fond sous-marin ---


func _water_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le micro dans l'eau : grondement, ressac irrégulier, grésil lointain.
	var c := Canvas.new(26.0, 22050, random_seed)
	c.noise(0.0, 26.0, c.wander(26.0, 1.9, 80.0, 240.0), c.wander(26.0, 2.3, 0.35, 1.0))
	c.noise(0.0, 26.0, 55.0, c.wander(26.0, 3.1, 0.4, 1.3), 0.3)
	c.noise(
		0.0, 26.0, c.wander(26.0, 1.3, 500.0, 1500.0), c.wander(26.0, 0.7, 0.0, 0.07), 0.3, true
	)
	for i in 420:
		_snap(c, c.rng.randf() * 25.9, pow(c.rng.randf(), 4.0) * 0.16, c.rng.randf_range(-0.9, 0.9))
	c.fold_loop(3.0)
	return c.to_stream(true, 0.8, 1.6, 0.0022)


func _swell_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Seconde couche, d'une autre longueur : les deux ne retombent jamais ensemble.
	var c := Canvas.new(37.0, 22050, random_seed)
	for i in 34:
		var at := c.rng.randf() * 33.0
		var length := c.rng.randf_range(0.8, 3.2)
		c.noise(
			at,
			length,
			c.wander(length, 0.4, 180.0, 900.0),
			_arc(length, c.rng.randf_range(0.1, 0.5)),
			0.55,
			true,
			c.rng.randf_range(-0.6, 0.6)
		)
	for i in 160:
		var f := c.rng.randf_range(350.0, 2200.0)
		var far := pow(c.rng.randf(), 2.0) * 0.07
		_drop(c, c.rng.randf() * 35.0, f, far, c.rng.randf_range(-0.9, 0.9))
	c.fold_loop(3.0)
	return c.to_stream(true, 0.7, 1.4, 0.001)


func _bubble(variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(1.6, 32000, random_seed)
	var pan := -0.75 + 0.3 * variant
	var t := 0.0
	var f := c.rng.randf_range(280.0, 900.0)
	for i in 2 + variant % 4 + c.rng.randi_range(0, 3):
		_drop(c, t, f * c.rng.randf_range(0.7, 1.6), c.rng.randf_range(0.2, 1.0), pan)
		t += pow(c.rng.randf(), 2.0) * 0.28 + 0.012
	return c.to_stream(false, 0.7)


func _crackle(variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(1.8, 32000, random_seed)
	var pan := c.rng.randf_range(-0.8, 0.8)
	var t := 0.0
	for i in 3 + variant * 4:
		_snap(c, t, c.rng.randf_range(0.1, 1.0), pan + c.rng.randf_range(-0.15, 0.15))
		t += pow(c.rng.randf(), 3.0) * 0.22 + 0.004
	return c.to_stream(false, 0.7)


func _voice(variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(3.2, 32000, random_seed)
	var hz: float = [310.0, 470.0, 620.0, 240.0, 820.0][variant]
	_utter(c, 0.0, hz, 2 + variant % 3, 0.8, c.rng.randf_range(-0.6, 0.6))
	return c.to_stream(false, 0.7)


func _creak(variant: int, random_seed: int) -> AudioStreamWAV:
	# La membrane travaille : accroches qui accélèrent ou ralentissent.
	var length := 0.6 + 0.35 * variant
	var c := Canvas.new(length + 0.2, 32000, random_seed)
	var speed := c.wander(length, 0.18, 14.0, 110.0)
	var hz: float = [430.0, 290.0, 610.0, 210.0][variant]
	c.grind(0.0, length, speed, _arc(length, 1.0), _membrane(hz), c.rng.randf_range(-0.5, 0.5))
	return c.to_stream(false, 0.7, 2.2)


func _far(variant: int, random_seed: int) -> AudioStreamWAV:
	# Quelque chose d'immense, très loin : une coque qui grince à travers l'eau.
	var c := Canvas.new(7.0, 22050, random_seed)
	var base := 74.0 if variant == 0 else 113.0
	var hz := c.wander(6.5, 1.1, base * 0.82, base * 1.2)
	c.resonate(0.0, 6.5, hz, 0.12, _arc(6.5, 1.0))
	c.resonate(
		0.4, 6.0, func(t: float) -> float: return hz.call(t) * 2.71, 0.06, _arc(6.0, 0.4), 0.4
	)
	c.grind(
		1.0, 5.0, c.wander(5.0, 0.7, 5.0, 38.0), _arc(5.0, 0.3), _membrane(base * 2.3), -0.4
	)
	return c.to_stream(false, 0.7, 1.8)


# --- Matière accordée ---


func _root_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le fond : un grondement qui penche vers la tonique sans jamais tenir une note.
	var c := Canvas.new(31.0, 22050, random_seed)
	for p: Array in [[0.5, 1.0], [0.8, 0.5], [1.19, 0.3]]:
		var f: float = ROOT_HZ * p[0]
		c.resonate(
			0.0,
			31.0,
			c.wander(31.0, 2.0, f * 0.95, f * 1.05),
			0.09,
			c.wander(31.0, 2.6, 0.0, p[1])
		)
	c.noise(0.0, 31.0, 70.0, c.wander(31.0, 3.0, 0.1, 0.5), 0.4)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.75, 1.8)


func _pad_low(_variant: int, random_seed: int) -> AudioStreamWAV:
	return _hum(ROOT_HZ, random_seed)


func _pad_mid(_variant: int, random_seed: int) -> AudioStreamWAV:
	return _hum(ROOT_HZ * 2.0, random_seed)


func _hum(f: float, random_seed: int) -> AudioStreamWAV:
	# Un corps creux excité par le courant : modes inharmoniques qui vont et viennent.
	var c := Canvas.new(9.0, 22050, random_seed)
	for p: Array in [[1.0, 1.0, 0.11], [2.32, 0.6, 0.06], [3.87, 0.35, 0.04]]:
		var hz: float = f * p[0]
		var swell := c.wander(9.0, 0.8, 0.0, p[1])
		var shape := _arc(9.0, 1.0)
		c.resonate(
			0.0,
			9.0,
			c.wander(9.0, 1.4, hz * 0.985, hz * 1.015),
			p[2],
			func(t: float) -> float: return shape.call(t) * swell.call(t),
			c.rng.randf_range(-0.35, 0.35)
		)
	c.noise(0.0, 9.0, f * 5.0, _arc(9.0, 0.025), 0.3, true)
	return c.to_stream(false, 0.8, 1.5)


func _mote(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Goutte accordée à ré4 : un choc, une petite cavité, rien qui traîne.
	var c := Canvas.new(1.4, 32000, random_seed)
	var f := ROOT_HZ * 4.0
	_snap(c, 0.0, 0.18, -0.2)
	c.ping(0.004, f, 0.11, 1.0, -0.1, 0.09, 0.003)
	c.ping(0.006, f * 2.41, 0.04, 0.3, 0.3, 0.05)
	_drop(c, c.rng.randf_range(0.08, 0.16), f * 3.3, 0.25, 0.35)
	c.resonate(0.0, 1.2, f, 0.07, _pluck(0.01, 0.25, 0.5))
	return c.to_stream(false, 0.8)


func _glass(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une coque de silice qu'on effleure.
	var c := Canvas.new(2.0, 32000, random_seed)
	var f := ROOT_HZ * 8.0
	for i in 5:
		var at := i * c.rng.randf_range(0.015, 0.06)
		var pan := c.rng.randf_range(-0.7, 0.7)
		for p: Array in [[1.0, 1.0, 0.16], [2.76, 0.45, 0.08], [5.4, 0.2, 0.035]]:
			var level: float = p[1] * c.rng.randf_range(0.2, 0.8)
			c.ping(at, f * p[0] * c.rng.randf_range(0.985, 1.015), p[2], level, pan)
		_snap(c, at, 0.12, pan)
	return c.to_stream(false, 0.7)


func _dread_loop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une masse qui frotte tout près : deux modes graves voisins et des grincements.
	var c := Canvas.new(23.0, 22050, random_seed)
	for ratio: float in [1.0, 1.09, 2.13]:
		var f := ROOT_HZ * ratio
		c.resonate(
			0.0,
			23.0,
			c.wander(23.0, 1.1, f * 0.97, f * 1.03),
			0.14,
			c.wander(23.0, 1.3, 0.05, 0.9 / ratio),
			c.rng.randf_range(-0.6, 0.6)
		)
	for i in 9:
		var length := c.rng.randf_range(0.7, 2.4)
		c.grind(
			c.rng.randf() * 20.0,
			length,
			c.wander(length, 0.3, 9.0, 55.0),
			_arc(length, c.rng.randf_range(0.08, 0.3)),
			_membrane(c.rng.randf_range(120.0, 260.0)),
			c.rng.randf_range(-0.8, 0.8)
		)
	c.fold_loop(3.0)
	return c.to_stream(true, 0.8, 2.6)


func _pulse(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Double battement sourd d'une poche molle.
	var c := Canvas.new(0.9, 22050, random_seed)
	for hit: Array in [[0.0, 1.0], [0.19, 0.55]]:
		c.ping(hit[0], 58.0, 0.075, hit[1], 0.0, -0.3, 0.004)
		c.noise(hit[0], 0.3, 230.0, _pluck(0.004, 0.04, 0.9 * hit[1]), 0.4)
		c.grind(hit[0], 0.1, 90.0, 0.12 * hit[1], _membrane(160.0))
	return c.to_stream(false, 0.85, 2.2)


# --- Événements ---


func _eat(variant: int, random_seed: int) -> AudioStreamWAV:
	# La membrane aspire, claque mouillée, puis digère en bulles.
	var c := Canvas.new(0.9, 32000, random_seed)
	var f := ROOT_HZ * 4.0
	var gulp := 0.045 + 0.016 * variant
	c.noise(
		0.0,
		gulp + 0.02,
		func(t: float) -> float: return 300.0 + t * c.rng.randf_range(9000.0, 17000.0),
		func(t: float) -> float:
			return 0.6 * smoothstep(0.0, gulp, t) * (1.0 - smoothstep(gulp, gulp + 0.02, t)),
		0.65,
		true
	)
	c.noise(gulp, 0.06, 1500.0, _pluck(0.0005, 0.009, 1.2), 0.2, true)
	c.ping(gulp, f * 0.5, 0.05, 0.8, 0.0, 0.25, 0.002)
	c.ping(gulp + 0.004, f, 0.075, 0.6, -0.15, 0.12)
	c.ping(gulp + 0.004, f * 2.31, 0.022, 0.2, 0.25)
	var t := gulp + 0.05
	for i in 2 + variant % 3:
		_drop(c, t, c.rng.randf_range(420.0, 1100.0), 0.3 / (1.0 + i), c.rng.randf_range(-0.4, 0.4))
		t += c.rng.randf_range(0.03, 0.11)
	return c.to_stream(false, 0.85, 2.0)


func _hit(variant: int, random_seed: int) -> AudioStreamWAV:
	# Choc sec, coup sourd, puis la membrane qui grince et se retend.
	var c := Canvas.new(1.1, 32000, random_seed)
	var side := -0.35 if variant == 0 else 0.35
	_snap(c, 0.0, 1.0, side)
	c.ping(0.0, 62.0, 0.09, 1.2, 0.0, -0.35, 0.002)
	c.noise(
		0.0,
		0.4,
		func(t: float) -> float: return 250.0 + 2900.0 * exp(-t * 26.0),
		_pluck(0.0007, 0.05, 1.3)
	)
	c.grind(
		0.04,
		0.55,
		func(t: float) -> float: return 120.0 - 180.0 * t,
		_pluck(0.01, 0.2, 0.5),
		_membrane(300.0 + 90.0 * variant),
		side
	)
	_utter(c, 0.14, 380.0, 1, 0.3, -side)
	return c.to_stream(false, 0.9, 2.4)


func _death(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La membrane se tend, cède, le contenu se disperse en un dernier murmure.
	var c := Canvas.new(6.0, 32000, random_seed)
	c.grind(
		0.0,
		0.55,
		func(t: float) -> float: return 25.0 + 260.0 * t,
		func(t: float) -> float: return 0.2 + t,
		_membrane(260.0)
	)
	_snap(c, 0.56, 1.0, 0.0)
	c.ping(0.56, 52.0, 0.28, 1.3, 0.0, -0.45, 0.003)
	c.noise(
		0.56,
		3.5,
		func(t: float) -> float: return 120.0 + 2400.0 * exp(-t * 2.4),
		_pluck(0.003, 0.6, 0.9)
	)
	for i in 70:
		var x := pow(c.rng.randf(), 1.7)
		var f := c.rng.randf_range(240.0, 1500.0) * (1.0 - x * 0.5)
		_drop(c, 0.6 + 3.8 * x, f, 0.5 * exp(-x * 2.0), c.rng.randf_range(-0.9, 0.9))
	_utter(c, 2.6, 190.0, 3, 0.25, 0.0)
	return c.to_stream(false, 0.9, 2.0)


func _place_organelle(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Un corps s'enfonce dans le gel, frotte, puis se cale avec un claquement.
	var c := Canvas.new(1.3, 32000, random_seed)
	var f := ROOT_HZ * 4.0
	c.noise(
		0.0,
		0.3,
		func(t: float) -> float: return 1500.0 * exp(-t * 11.0) + 180.0,
		_pluck(0.02, 0.08, 0.8),
		0.5
	)
	c.grind(0.03, 0.28, 70.0, _arc(0.28, 0.4), _membrane(350.0))
	_snap(c, 0.33, 0.6, 0.1)
	c.ping(0.33, 90.0, 0.06, 1.0, 0.0, -0.2, 0.002)
	c.ping(0.335, f, 0.13, 0.55, -0.3, 0.05)
	c.ping(0.345, f * 1.49, 0.1, 0.4, 0.3, 0.05)
	_utter(c, 0.45, 640.0, 1, 0.2, 0.2)
	return c.to_stream(false, 0.85)


func _ui_hover(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.12, 44100, random_seed)
	_drop(c, 0.0, ROOT_HZ * 13.0, 1.0, 0.0)
	_snap(c, 0.0, 0.15, 0.0)
	return c.to_stream(false, 0.6, 1.3)


func _ui_confirm(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.5, 44100, random_seed)
	var f := ROOT_HZ * 8.0
	_snap(c, 0.0, 0.5, -0.2)
	_drop(c, 0.005, f, 0.9, -0.2)
	_drop(c, 0.085, f * 1.5, 0.8, 0.2)
	c.ping(0.0, 110.0, 0.03, 0.6, 0.0, -0.2, 0.001)
	return c.to_stream(false, 0.7)


func _tier_up(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une division, entendue de près : la membrane force et crisse, un blanc, elle rompt net,
	# deux corps se séparent à gauche et à droite et chacun prend sa voix.
	var c := Canvas.new(6.0, 32000, random_seed)
	var hold := TIER_RELEASE - 0.14
	for side: float in [-1.0, 1.0]:
		c.grind(
			0.0,
			hold,
			func(t: float) -> float: return 16.0 + 210.0 * pow(t / hold, 2.5),
			func(t: float) -> float: return 0.12 + 0.6 * pow(t / hold, 2.0),
			_membrane(250.0 if side < 0.0 else 317.0),
			side * 0.6,
			0.4
		)
	c.noise(
		0.0,
		hold,
		func(t: float) -> float: return 150.0 + 1900.0 * pow(t / hold, 3.0),
		func(t: float) -> float: return 0.35 * pow(t / hold, 2.0),
		0.6,
		true
	)
	var at := TIER_RELEASE
	for i in 4:
		_snap(c, at + i * i * 0.006, 1.2 / (1.0 + i), 0.0)
	c.ping(at, 49.0, 0.35, 1.6, 0.0, -0.3, 0.002)
	c.noise(
		at,
		1.4,
		func(t: float) -> float: return 200.0 + 3800.0 * exp(-t * 9.0),
		_pluck(0.001, 0.16, 1.4)
	)
	for side: float in [-1.0, 1.0]:
		var f := ROOT_HZ * (2.0 if side < 0.0 else 3.0)
		c.ping(at + 0.05, f, 0.5, 0.6, side * 0.8, 0.04, 0.004)
		c.ping(at + 0.05, f * 2.32, 0.24, 0.25, side * 0.8, 0.03)
		c.resonate(at, 3.6, f * 2.0, 0.08, _pluck(0.05, 0.9, 0.5), side * 0.7)
		_utter(c, at + 0.55 + 0.3 * (side + 1.0), f * 2.6, 3, 0.45, side * 0.75)
	for i in 60:
		var x := pow(c.rng.randf(), 2.0)
		var f := c.rng.randf_range(500.0, 2600.0)
		_drop(c, at + 0.03 + 3.0 * x, f, 0.4 * exp(-x * 3.0), c.rng.randf_range(-0.95, 0.95))
	return c.to_stream(false, 0.95, 2.2)
