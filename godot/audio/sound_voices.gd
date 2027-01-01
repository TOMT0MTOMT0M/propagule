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
	"ui_hover_0",
	"ui_hover_1",
	"ui_hover_2",
	"ui_accept_0",
	"ui_accept_1",
	"ui_accept_2",
	"ui_back_0",
	"ui_back_1",
	"ui_back_2",
	"shell_clap_0",
	"shell_clap_1",
	"shell_clap_2",
	"shell_clap_3",
	"pulse_0",
	"pulse_1",
	"pulse_2",
	"pulse_3",
	"draft_offer",
	"sigh",
	"brush_0",
	"brush_1",
	"brush_2",
	"eat_crumb_0",
	"eat_crumb_1",
	"eat_crumb_2",
	"eat_crumb_3",
	"eat_fiber_0",
	"eat_fiber_1",
	"eat_fiber_2",
	"eat_fiber_3",
	"eat_drop_0",
	"eat_drop_1",
	"eat_drop_2",
	"eat_drop_3",
	"eat_pearl_0",
	"eat_pearl_1",
	"eat_pearl_2",
	"eat_pearl_3",
	"eat_prey_0",
	"eat_prey_1",
	"eat_prey_2",
	"grain_0",
	"grain_1",
	"grain_2",
	"grain_3",
	"grain_4",
	"grain_5",
	"chain_0",
	"chain_1",
	"chain_2",
	"chain_3",
	"chain_4",
	"chain_5",
	"divide_0",
	"divide_1",
	"graze_0",
	"graze_1",
	"graze_2",
	"effort_0",
	"effort_1",
	"effort_2",
	"pant_0",
	"pant_1",
	"pant_2",
	"pant_3",
	"draft_hover_0",
	"draft_hover_1",
	"draft_hover_2",
	"draft_pick",
	"rebirth",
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
	"far_0",
	"far_1",
	"water_loop",
	"swell_loop",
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
static func _utter(c: Canvas, at: float, hz: float, syllables: int, amp: float, pan: float) -> void:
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
	c.noise(0.0, 26.0, 70.0, c.wander(26.0, 3.1, 0.25, 0.8), 0.3)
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
		0.4,
		6.0,
		func(t: float) -> float: return float(hz.call(t)) * 2.71,
		0.06,
		_arc(6.0, 0.4),
		0.4
	)
	c.grind(1.0, 5.0, c.wander(5.0, 0.7, 5.0, 38.0), _arc(5.0, 0.3), _membrane(base * 2.3), -0.4)
	return c.to_stream(false, 0.7, 1.8)


# --- Bouche ---


static func _gulp(c: Canvas, at: float, gulp: float, amp: float) -> void:
	var sweep := c.rng.randf_range(8000.0, 16000.0)
	c.noise(
		at,
		gulp + 0.02,
		func(t: float) -> float: return 280.0 + t * sweep,
		func(t: float) -> float:
			return amp * smoothstep(0.0, gulp, t) * (1.0 - smoothstep(gulp, gulp + 0.02, t)),
		0.65,
		true
	)
	c.noise(at + gulp, 0.06, 1400.0, _pluck(0.0005, 0.009, amp * 1.8), 0.2, true)
	c.ping(at + gulp, c.rng.randf_range(120.0, 170.0), 0.035, amp, 0.0, 0.25, 0.002)


func _eat_crumb(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Miette : quelques éclats secs qui cèdent, une petite gorgée.
	var c := Canvas.new(0.45, 32000, random_seed)
	var t := 0.0
	for i in c.rng.randi_range(4, 8):
		var hz := c.rng.randf_range(1400.0, 4200.0)
		var tick := _pluck(0.0002, c.rng.randf_range(0.002, 0.006), c.rng.randf_range(0.3, 0.9))
		c.noise(t, 0.03, hz, tick, 0.5, true, c.rng.randf_range(-0.4, 0.4))
		t += c.rng.randf_range(0.006, 0.026)
	_gulp(c, 0.05, c.rng.randf_range(0.03, 0.05), 0.55)
	return c.to_stream(false, 0.75, 1.8)


func _eat_fiber(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Fibre : des brins qu'on tire et qui lâchent un à un.
	var c := Canvas.new(0.65, 32000, random_seed)
	var length := c.rng.randf_range(0.2, 0.3)
	var from := c.rng.randf_range(45.0, 75.0)
	c.grind(
		0.0,
		length,
		func(t: float) -> float: return from + 500.0 * t,
		_arc(length, 0.9),
		_membrane(c.rng.randf_range(520.0, 880.0)),
		c.rng.randf_range(-0.3, 0.3),
		0.8
	)
	c.noise(0.0, length, c.wander(length, 0.04, 700.0, 2400.0), _arc(length, 0.4), 0.6, true)
	_gulp(c, length, 0.045, 0.7)
	return c.to_stream(false, 0.8, 1.9)


func _eat_drop(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Goutte : un plouf rond, la bulle avalée qui remonte.
	var c := Canvas.new(0.6, 32000, random_seed)
	var hz := c.rng.randf_range(260.0, 420.0)
	_gulp(c, 0.0, c.rng.randf_range(0.06, 0.09), 0.8)
	_drop(c, 0.08, hz, 1.0, -0.1)
	_drop(c, c.rng.randf_range(0.12, 0.17), hz * 1.7, 0.5, 0.2)
	c.noise(0.08, 0.25, 600.0, _pluck(0.004, 0.05, 0.5), 0.3)
	for i in c.rng.randi_range(2, 5):
		var at := c.rng.randf_range(0.18, 0.38)
		_drop(c, at, c.rng.randf_range(700.0, 1600.0), 0.18, c.rng.randf_range(-0.5, 0.5))
	return c.to_stream(false, 0.8, 1.6)


func _eat_pearl(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Perle : une coque dure qu'on brise, puis la nacre qui roule.
	var c := Canvas.new(0.9, 32000, random_seed)
	_snap(c, 0.0, 1.0, -0.15)
	_snap(c, c.rng.randf_range(0.018, 0.035), 0.7, 0.2)
	var shell := c.rng.randf_range(900.0, 1400.0)
	for ratio: float in [1.0, 1.63, 2.89]:
		c.resonate(0.01, 0.5, shell * ratio, 0.025, _pluck(0.001, 0.09, 1.1 / ratio))
	var t := 0.06
	for i in 14:
		_snap(c, t, 0.35 * exp(-i * 0.2), c.rng.randf_range(-0.7, 0.7))
		t += c.rng.randf_range(0.012, 0.04)
	_gulp(c, 0.04, 0.05, 0.6)
	_utter(c, 0.3, c.rng.randf_range(800.0, 1100.0), 1, 0.2, 0.1)
	return c.to_stream(false, 0.85, 1.8)


func _eat_prey(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une cellule entière : longue aspiration, gorgée lourde, puis digère en bulles.
	var c := Canvas.new(1.1, 32000, random_seed)
	var gulp := 0.12 + 0.02 * variant
	_gulp(c, 0.0, gulp, 0.9)
	c.ping(gulp, 68.0, 0.08, 1.1, 0.0, -0.2, 0.003)
	c.grind(gulp + 0.02, 0.25, 70.0, _arc(0.25, 0.5), _membrane(280.0))
	var t := gulp + 0.12
	for i in 7:
		_drop(c, t, c.rng.randf_range(300.0, 900.0), 0.4 / (1.0 + i * 0.4), c.rng.randf() - 0.5)
		t += c.rng.randf_range(0.03, 0.1)
	return c.to_stream(false, 0.9, 2.0)


func _grain(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Poussière de bouchée, superposée au hasard : deux prises ne sonnent jamais pareil.
	var c := Canvas.new(0.25, 32000, random_seed)
	var t := 0.0
	for i in c.rng.randi_range(2, 6):
		if c.rng.randf() < 0.5:
			_snap(c, t, c.rng.randf_range(0.2, 0.8), c.rng.randf_range(-0.6, 0.6))
		else:
			_drop(c, t, c.rng.randf_range(900.0, 2800.0), 0.5, c.rng.randf_range(-0.6, 0.6))
		t += c.rng.randf_range(0.008, 0.035)
	return c.to_stream(false, 0.6)


func _chain(variant: int, random_seed: int) -> AudioStreamWAV:
	# La série : trois épaisseurs de la même matière (bulles, puis membrane, puis corps plein).
	var level := variant / 2
	var length := 0.35 + 0.2 * level
	var c := Canvas.new(length + 0.35, 32000, random_seed)
	for i in 6 + 12 * level:
		var x := c.rng.randf()
		var f := c.rng.randf_range(600.0, 1900.0) * (1.0 + 0.3 * x)
		_drop(c, x * length, f, c.rng.randf_range(0.1, 0.45), c.rng.randf_range(-0.8, 0.8))
	if level >= 1:
		var skin := _membrane(c.rng.randf_range(430.0, 560.0))
		c.grind(0.0, length, 45.0 + 30.0 * level, _arc(length, 0.35), skin, -0.3)
	if level >= 2:
		for hz: float in [210.0, 487.0]:
			c.resonate(0.0, length + 0.2, hz, 0.05, _arc(length + 0.2, 0.7), c.rng.randf() - 0.5)
		for i in 14:
			_snap(c, c.rng.randf() * length, c.rng.randf_range(0.05, 0.3), c.rng.randf() - 0.5)
	return c.to_stream(false, 0.75, 1.7)


func _divide(variant: int, random_seed: int) -> AudioStreamWAV:
	# La membrane s'étire, l'étranglement file en petites ruptures, puis les deux se quittent.
	var c := Canvas.new(2.2, 32000, random_seed)
	var cut := 0.85
	c.grind(
		0.0,
		cut,
		func(t: float) -> float: return 18.0 + 150.0 * t * t,
		func(t: float) -> float: return 0.2 + 0.7 * t,
		_membrane(230.0 + 40.0 * variant),
		0.0,
		0.5
	)
	c.noise(
		0.0,
		cut,
		func(t: float) -> float: return 220.0 + 1300.0 * t * t,
		func(t: float) -> float: return 0.5 * t * t,
		0.7,
		true
	)
	var t := 0.45
	while t < cut:
		_snap(c, t, c.rng.randf_range(0.1, 0.35), c.rng.randf_range(-0.3, 0.3))
		t += (cut - t) * 0.2 + 0.008
	_snap(c, cut, 0.9, 0.0)
	c.ping(cut, 74.0, 0.09, 1.2, 0.0, -0.3, 0.002)
	c.noise(cut, 0.5, 900.0, _pluck(0.001, 0.09, 1.0), 0.3)
	for side: float in [-1.0, 1.0]:
		var hz := 340.0 if side < 0.0 else 470.0
		_drop(c, cut + 0.05, hz, 0.8, side * 0.7)
		_utter(c, cut + 0.2 + 0.1 * (side + 1.0), hz * 1.6, 2, 0.35, side * 0.8)
	return c.to_stream(false, 0.9, 2.0)


func _graze(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une masse file tout près : l'eau enfle d'un côté, passe, fuit de l'autre.
	var c := Canvas.new(1.0, 32000, random_seed)
	var way := -1.0 if variant % 2 == 0 else 1.0
	var top := c.rng.randf_range(1500.0, 2300.0)
	for p: Array in [[0.0, -0.85, 0.7], [0.12, 0.0, 1.0], [0.26, 0.85, 0.6]]:
		var at: float = p[0]
		c.noise(
			at,
			0.42,
			func(t: float) -> float: return 260.0 + top * maxf(sin(PI * (t + at) / 0.68), 0.0),
			_arc(0.42, p[2]),
			0.45,
			true,
			way * float(p[1])
		)
	c.noise(0.05, 0.6, 130.0, _arc(0.6, 1.2), 0.3)
	for i in 14:
		var x := c.rng.randf()
		var side := way * (2.0 * x - 1.0)
		_drop(c, 0.25 + 0.6 * x, c.rng.randf_range(600.0, 1800.0), 0.2 * (1.0 - x), side)
	return c.to_stream(false, 0.85, 1.4)


func _effort(variant: int, random_seed: int) -> AudioStreamWAV:
	# La cellule se contracte d'un bloc : coup sourd, puis l'eau chassée derrière.
	var c := Canvas.new(1.0, 32000, random_seed)
	c.grind(0.0, 0.09, 110.0, _arc(0.09, 0.6), _membrane(170.0 + 30.0 * variant))
	c.ping(0.07, 56.0, 0.07, 1.3, 0.0, -0.35, 0.004)
	c.noise(0.07, 0.3, 190.0, _pluck(0.006, 0.07, 1.8), 0.4)
	c.noise(
		0.09,
		0.75,
		func(t: float) -> float: return 180.0 + 1200.0 * exp(-t * 5.0),
		_pluck(0.02, 0.18, 0.8),
		0.35,
		true
	)
	for i in 9:
		var x := c.rng.randf()
		_drop(c, 0.14 + 0.5 * x, c.rng.randf_range(300.0, 800.0), 0.25 * (1.0 - x), x - 0.5)
	return c.to_stream(false, 0.85, 2.0)


func _pant(variant: int, random_seed: int) -> AudioStreamWAV:
	# Essoufflement : la poche se gonfle puis se vide, molle, avec deux bulles.
	var c := Canvas.new(0.6, 32000, random_seed)
	var f := c.rng.randf_range(330.0, 430.0) + 25.0 * variant
	c.noise(0.0, 0.18, func(t: float) -> float: return f + 1800.0 * t, _arc(0.18, 0.6), 0.55, true)
	c.noise(
		0.2, 0.28, func(t: float) -> float: return f * 1.6 - 900.0 * t, _arc(0.28, 0.9), 0.5, true
	)
	c.grind(0.02, 0.14, 40.0, _arc(0.14, 0.15), _membrane(f * 0.7))
	for i in 2:
		_drop(c, c.rng.randf_range(0.22, 0.45), c.rng.randf_range(350.0, 700.0), 0.25, i - 0.5)
	return c.to_stream(false, 0.7)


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


func _draft_hover(variant: int, random_seed: int) -> AudioStreamWAV:
	# Le doigt effleure une ébauche : un pli de membrane et une bulle.
	var c := Canvas.new(0.22, 44100, random_seed)
	var skin := _membrane(c.rng.randf_range(600.0, 800.0))
	c.grind(0.0, 0.07, 130.0, _arc(0.07, 0.5), skin, variant * 0.3 - 0.3)
	_drop(c, 0.05, c.rng.randf_range(850.0, 1300.0), 0.7, 0.0)
	return c.to_stream(false, 0.65, 1.4)


func _draft_pick(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La forme choisie est absorbée : succion, déclic, le gel qui se referme.
	var c := Canvas.new(1.3, 44100, random_seed)
	_gulp(c, 0.0, 0.14, 0.9)
	_snap(c, 0.16, 0.8, 0.0)
	c.noise(
		0.17,
		0.4,
		func(t: float) -> float: return 1300.0 * exp(-t * 9.0) + 160.0,
		_pluck(0.02, 0.09, 0.8),
		0.5
	)
	c.grind(0.2, 0.35, 80.0, _arc(0.35, 0.4), _membrane(360.0))
	_utter(c, 0.45, 560.0, 2, 0.35, 0.0)
	return c.to_stream(false, 0.85, 1.8)


func _rebirth(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Du calme remontent des bulles, la matière se rassemble, un premier battement.
	var c := Canvas.new(4.2, 32000, random_seed)
	for i in 110:
		var x := pow(c.rng.randf(), 0.6)
		var f := (220.0 + 1100.0 * x) * c.rng.randf_range(0.8, 1.25)
		var spread := (1.0 - x) * (c.rng.randf() * 2.0 - 1.0)
		_drop(c, x * 2.3, f, 0.08 + 0.35 * x, spread)
	c.noise(0.0, 2.5, c.wander(2.5, 0.3, 250.0, 900.0), _arc(2.5, 0.45), 0.55, true)
	c.grind(1.2, 1.2, 35.0, _arc(1.2, 0.3), _membrane(300.0))
	for hit: Array in [[2.4, 1.0], [2.62, 0.6]]:
		c.ping(hit[0], 66.0, 0.08, hit[1], 0.0, -0.2, 0.004)
		c.noise(hit[0], 0.25, 240.0, _pluck(0.004, 0.04, hit[1]), 0.4)
	_snap(c, 2.4, 0.5, 0.0)
	_utter(c, 2.9, 520.0, 3, 0.5, 0.0)
	return c.to_stream(false, 0.85, 1.6)


## Toucher de verre mouillé : trois modes inharmoniques très amortis et un contact humide.
static func _glass(c: Canvas, at: float, hz: float, decay: float, amp: float, pan: float) -> void:
	for mode: Array in [[1.0, 1.0, 1.0], [2.32, 0.3, 0.45], [4.25, 0.1, 0.2]]:
		c.ping(
			at, hz * float(mode[0]), decay * float(mode[2]), amp * float(mode[1]), pan, 0.0, 0.0015
		)
	c.noise(at, 0.012, 3200.0, _pluck(0.0002, 0.0015, amp * 0.35), 0.2, true, pan)


## Toucher de menu : un choc bruité de quelques millisecondes, puis une petite matière (verre
## mouillé ou bois) dont les modes, faux entre eux, s'éteignent en battant.
static func _tap(c: Canvas, at: float, hz: float, decay: float, amp: float, pan: float) -> void:
	var rng := c.rng
	var knock := _pluck(0.0002, rng.randf_range(0.0014, 0.0028), amp * 1.5)
	c.noise(
		at, rng.randf_range(0.004, 0.008), rng.randf_range(1900.0, 4200.0), knock, 0.2, true, pan
	)
	var tuned := hz * rng.randf_range(0.996, 1.004)
	var long := decay * rng.randf_range(0.75, 1.3)
	c.ping(at, tuned, long, amp * 0.5, pan, 0.0, 0.0008)
	# Le même mode, à peine à côté : la décroissance bat au lieu d'être lisse.
	var beside := tuned * (1.0 + rng.randf_range(0.025, 0.06))
	c.ping(at + rng.randf_range(0.0, 0.003), beside, long * 0.6, amp * 0.3, pan, 0.0, 0.0008)
	var second := tuned * 2.32 * rng.randf_range(0.98, 1.02)
	c.ping(at, second, long * 0.55, amp * rng.randf_range(0.26, 0.42), pan, 0.0, 0.0005)
	c.ping(at, tuned * 4.25 * rng.randf_range(0.97, 1.03), long * 0.25, amp * 0.16, pan)
	# Le grain de la matière mouillée autour de la note.
	c.noise(at, long * 5.0, tuned * 1.1, _pluck(0.001, long * 1.3, amp * 0.9), 0.82, true, pan)


func _ui_hover(variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.11, 44100, random_seed)
	_tap(c, 0.0, ROOT_HZ * 16.0, [0.011, 0.009, 0.013][variant], 1.0, 0.0)
	return c.to_stream(false, 0.76, 1.2, 0.0004)


func _ui_accept(variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.36, 44100, random_seed)
	var gap: float = [0.045, 0.052, 0.04][variant]
	_tap(c, 0.0, ROOT_HZ * 16.0, 0.026, 0.9, -0.15)
	_tap(c, gap, ROOT_HZ * 24.0, 0.038, 0.7, 0.15)
	_drop(c, 0.004, ROOT_HZ * 4.0, 0.35, 0.0)
	var peak: float = [0.97, 0.93, 0.77][variant]
	return c.to_stream(false, peak, 1.8, 0.0004)


func _ui_back(variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.4, 44100, random_seed)
	var gap: float = [0.05, 0.062, 0.044][variant]
	_tap(c, 0.0, ROOT_HZ * 12.0, 0.025, 0.8, 0.15)
	_tap(c, gap, ROOT_HZ * 8.0, 0.044, 0.9, -0.15)
	return c.to_stream(false, 0.92, 1.3, 0.0004)


# --- Petites réponses ---


func _shell_clap(variant: int, random_seed: int) -> AudioStreamWAV:
	# Deux valves dures, jamais tout à fait ensemble : deux contacts secs, une coque qui sonne
	# faux et bref, un coup sourd et l'eau chassée.
	var c := Canvas.new(0.5, 44100, random_seed)
	var base: float = [640.0, 780.0, 560.0, 890.0][variant]
	var pan := c.rng.randf_range(-0.25, 0.25)
	var gap := c.rng.randf_range(0.007, 0.015)
	for hit: Array in [[0.0, 0.55, -0.15], [gap, 1.0, 0.15]]:
		var at: float = hit[0]
		var amp: float = hit[1]
		var side := pan + float(hit[2])
		var click := _pluck(0.0001, 0.0012, amp * 2.2)
		c.noise(at, 0.008, c.rng.randf_range(3200.0, 5600.0), click, 0.1, true, side)
		var rank := 0
		for ratio: float in [1.0, 1.47, 2.09, 2.83]:
			var hz := base * ratio * c.rng.randf_range(0.97, 1.03)
			var decay := 0.024 / (1.0 + rank * 0.6)
			c.ping(at, hz, decay, amp * 0.6 / (1.0 + rank * 0.45), side, 0.0, 0.0002)
			rank += 1
	c.ping(gap, c.rng.randf_range(120.0, 145.0), 0.022, 0.8, pan, -0.25, 0.001)
	c.noise(gap + 0.004, 0.22, 520.0, _pluck(0.004, 0.035, 0.4), 0.3)
	for i in 2:
		var at := c.rng.randf_range(0.07, 0.2)
		_drop(c, at, c.rng.randf_range(600.0, 1400.0), 0.09, c.rng.randf_range(-0.6, 0.6))
	return c.to_stream(false, 0.85, 2.0, 0.001)


func _pulse(variant: int, random_seed: int) -> AudioStreamWAV:
	# Le pouls en deux temps. 0 et 1 : plein et rond ; 2 et 3 : mince et court. Un partiel à
	# la quinte haute le garde audible sur de petits haut-parleurs.
	var c := Canvas.new(0.7, 32000, random_seed)
	var full := variant < 2
	var decay := 0.065 if full else 0.03
	var second := 0.19 if full else 0.13
	for beat: Array in [[0.0, 1.0, 1.0], [second, 0.55 if full else 0.4, 0.944]]:
		var at: float = beat[0]
		var amp: float = beat[1]
		var hz: float = ROOT_HZ * float(beat[2])
		c.ping(at, hz, decay, amp, 0.0, -0.06, 0.012)
		c.ping(at, hz * 2.0, decay * 0.7, amp * 0.35, 0.0, -0.06, 0.01)
		c.ping(at, hz * 3.0, decay * 0.5, amp * (0.45 if full else 0.55), 0.0, -0.08, 0.008)
		var thud := _pluck(0.008, decay * 0.45, amp * 0.4)
		c.noise(at, 0.14, 210.0 if full else 320.0, thud, 0.4, true)
	if full:
		c.grind(0.0, 0.09, 60.0, _arc(0.09, 0.1), _membrane(c.rng.randf_range(180.0, 210.0)))
	return c.to_stream(false, 0.8, 1.2, 0.0003)


func _draft_offer(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une ébauche se déplie : le gel enfle doucement, trois bulles montent et attendent.
	var c := Canvas.new(1.2, 44100, random_seed)
	var swell := func(t: float) -> float: return 240.0 + 1100.0 * t
	c.noise(0.0, 0.55, swell, _arc(0.55, 0.35), 0.45)
	c.grind(0.05, 0.35, 48.0, _arc(0.35, 0.2), _membrane(420.0))
	for drop: Array in [[0.3, 6.0, 0.6, -0.5], [0.43, 8.0, 0.75, 0.5], [0.6, 12.0, 0.55, 0.0]]:
		_drop(c, drop[0], ROOT_HZ * float(drop[1]), drop[2], drop[3])
	return c.to_stream(false, 0.7, 1.3, 0.0005)


func _sigh(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La poche se vide lentement après l'effort, une dernière bulle s'échappe.
	var c := Canvas.new(1.2, 32000, random_seed)
	var length := 0.95
	var breath := func(t: float) -> float: return pow(maxf(sin(PI * pow(t / 0.95, 0.6)), 0.0), 2.0)
	var fall := func(t: float) -> float: return 950.0 - 620.0 * t
	c.noise(0.0, length, fall, breath, 0.3)
	c.noise(0.0, length, 240.0, func(t: float) -> float: return 0.5 * float(breath.call(t)), 0.2)
	_drop(c, c.rng.randf_range(0.6, 0.75), c.rng.randf_range(380.0, 480.0), 0.12, 0.2)
	return c.to_stream(false, 0.7, 1.2, 0.0004)


func _brush(variant: int, random_seed: int) -> AudioStreamWAV:
	# La membrane glisse contre un grain ou une paroi : un pli qui accroche, à peine.
	var c := Canvas.new(0.22, 44100, random_seed)
	var pan := 0.35 * (variant - 1)
	var skin := _membrane(c.rng.randf_range(360.0, 620.0))
	c.grind(0.0, 0.08, 150.0, _arc(0.08, 0.5), skin, pan)
	c.noise(0.0, 0.11, 850.0, _arc(0.11, 0.3), 0.3, false, pan)
	_drop(c, 0.055, c.rng.randf_range(420.0, 700.0), 0.2, pan)
	return c.to_stream(false, 0.65, 1.3, 0.0005)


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
