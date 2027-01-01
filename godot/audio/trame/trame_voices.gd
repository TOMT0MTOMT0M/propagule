extends RefCounted
## Recettes de la Trame : chocs de bois mouillé, succions, frottements de fibres, membrane. Tout est
## calculé sur la toile commune, son par son ; `trame_sound.gd` les demande et les garde.

const Canvas := preload("res://audio/sound_canvas.gd")

const RATE := 32000
const LOOP_RATE := 22050
## Ré, mi, la, si sur deux octaves (notes du motif), en demi-tons depuis le ré 4.
const BONE_STEPS: Array[int] = [0, 2, 7, 9, 12, 14, 19, 21]
const BONE_PANS: Array[float] = [-0.5, -0.25, 0.0, 0.25, 0.5]
const BONE_TAKES := 2
const TAKES := 3
const GESTURES: Array[StringName] = [&"diet", &"mouth", &"eyes", &"frame"]
## Trois paliers de prix : ré, puis si et la au-dessous.
const COST_STEPS: Array[int] = [0, -3, -5]
## Écart de hauteur tiré d'une prise à l'autre. Avec le jeu de `trame_mix.gd` (±10 cents), une
## prise reste à moins de 20 cents de la note.
const PITCH_SPREAD := 0.003
const LAYERS: Array[StringName] = [&"grain", &"muscles", &"skin"]
## Succion : passe-bas résonant qui se referme avec le mouvement.
const SUCK_CUT_FROM_HZ := 1700.0
const SUCK_CUT_TO_HZ := 650.0
const SUCK_CUT_Q := 0.9


## Toute la banque, les boucles d'abord : plus longues à calculer, elles partent en premier.
static func names() -> Array[String]:
	var all: Array[String] = []
	for layer in LAYERS:
		all.append("loop_%s" % layer)
	for take in TAKES:
		for one: String in ["part_mouth", "part_eye", "refuse", "open", "close"]:
			all.append("%s_%d" % [one, take])
		for kind in GESTURES:
			for tier in COST_STEPS.size():
				all.append("gesture_%s_%d_%d" % [kind, tier, take])
	for note in BONE_STEPS.size():
		for pan in BONE_PANS.size():
			for take in BONE_TAKES:
				all.append("bone_%d_%d_%d" % [note, pan, take])
	return all


## Un son de `names()`. Chacun a sa graine : l'ordre et le fil de calcul n'y changent rien.
static func render(name: String) -> AudioStreamWAV:
	var part := name.split("_")
	var take := part[-1].to_int()
	var stream: AudioStreamWAV
	match part[0]:
		"bone":
			var note := part[1].to_int()
			# Même graine d'un panoramique à l'autre : seule la place change.
			var voiced := hash("bone%d_%d" % [note, take])
			stream = _bone(note, BONE_PANS[part[2].to_int()], take, voiced)
		"part":
			var voiced := hash("%s%d" % [part[1], take])
			stream = _suck(voiced) if part[1] == "mouth" else _eye(voiced)
		"refuse":
			stream = _refuse(hash("refuse%d" % take))
		"open":
			stream = _water(1.1, 900.0, 240.0, 11, hash("open%d" % take))
		"close":
			stream = _water(0.6, 520.0, 130.0, 4, hash("close%d" % take), 45.0)
		"gesture":
			stream = _gesture(StringName(part[1]), part[2].to_int(), take, hash(name))
		"loop":
			stream = _loop(part[1])
	return stream


static func _loop(layer: String) -> AudioStreamWAV:
	match layer:
		"grain":
			return _grain_loop(hash("grain"))
		"muscles":
			return _muscle_loop(hash("muscles"))
		_:
			return _skin_loop(hash("skin"))


static func _d(semitones: float, octave := 0) -> float:
	return 293.66 * pow(2.0, octave + semitones / 12.0)


static func _pluck(attack: float, decay: float, level: float) -> Callable:
	return func(t: float) -> float: return level * minf(1.0, t / attack) * exp(-t / decay)


static func _arc(length: float, level: float) -> Callable:
	return func(t: float) -> float: return level * pow(sin(PI * clampf(t / length, 0.0, 1.0)), 2.0)


static func _sweep(length: float, from: float, to: float) -> Callable:
	return func(t: float) -> float: return from * pow(to / from, clampf(t / length, 0.0, 1.0))


## Écart d'une prise à l'autre : un facteur tiré autour de 1.
static func _vary(c: Canvas, amount: float) -> float:
	return 1.0 + c.rng.randf_range(-amount, amount)


## Second contact de la même matière, propre à chaque prise : un rebond qui ne tombe jamais au
## même endroit. La première prise n'en a pas.
static func _rebound(
	c: Canvas, take: int, hz: float, decay: float, amp: float, pan := 0.0, gap := 1.0
) -> void:
	if take == 0:
		return
	var at: float = float([0.0, 0.0085, 0.019][take]) * gap * _vary(c, 0.2)
	# Loin du premier choc, le second repart en phase : sinon les deux creusent la note et
	# l'oreille en entend une autre.
	if gap > 1.0:
		at = roundf(at * hz) / hz
	c.ping(at, hz * _vary(c, PITCH_SPREAD), decay * 0.8, amp * c.rng.randf_range(0.5, 0.75), pan)
	var knock := _pluck(0.0003, 0.002, amp * 0.9)
	c.noise(at, 0.012, hz * c.rng.randf_range(3.0, 7.0), knock, 0.35, true, pan)


## Micro-chocs de la matière qui cède : placés, forts et teintés autrement à chaque prise.
static func _contacts(c: Canvas, cutoff: float, level: float, span: float, pan := 0.0) -> void:
	for i in c.rng.randi_range(2, 4):
		var at := c.rng.randf_range(0.001, span)
		var hit := level * c.rng.randf_range(0.35, 1.0)
		var tone := cutoff * _vary(c, 0.4)
		c.noise(at, 0.012, tone, _pluck(0.0003, 0.0018 * _vary(c, 0.4), hit), 0.3, true, pan)


## Lame de bois mouillée : moins de 60 ms, un fondamental accordé, un partiel faux, un choc mat.
static func _bone(note: int, pan: float, take: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.058, RATE, random_seed)
	var hz := _d(BONE_STEPS[note]) * _vary(c, PITCH_SPREAD)
	var decay: float = lerpf(0.012, 0.0075, note / 7.0) * float([0.78, 1.25][take]) * _vary(c, 0.12)
	c.ping(0.0, hz, decay, 0.8 * _vary(c, 0.2), pan, 0.0, c.rng.randf_range(0.0004, 0.002))
	var late := c.rng.randf_range(0.0, 0.004)
	var ratio := c.rng.randf_range(2.5, 2.9)
	c.ping(late, hz * ratio, 0.0035 * _vary(c, 0.3), c.rng.randf_range(0.12, 0.34), pan)
	var knock := _pluck(0.0004, 0.003 * _vary(c, 0.3), c.rng.randf_range(0.6, 1.3))
	c.noise(0.0, 0.02, c.rng.randf_range(800.0, 2100.0), knock, 0.25, false, pan)
	_contacts(c, 1900.0, 2.0, 0.022, pan)
	_rebound(c, take, hz, decay, 0.8, pan)
	return c.to_stream(false, 0.7 * _vary(c, 0.08), 1.3, 0.0)


## Petite succion humide : une bande de bruit qui descend, puis deux bulles.
static func _suck(random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.17, RATE, random_seed)
	var high := c.rng.randf_range(600.0, 850.0)
	c.noise(0.0, 0.11, _sweep(0.11, high, 220.0), _arc(0.11, 0.9), 0.6, true)
	for i in 2:
		var at := c.rng.randf_range(0.075, 0.11) + i * 0.018
		c.ping(at, c.rng.randf_range(230.0, 430.0), 0.007, 0.5 - i * 0.2, 0.0, 0.6, 0.001)
	# Sans cette coupe, les flancs du passe-bande laissent une traînée jusque dans l'aigu.
	_darken(c.left, c.rate, SUCK_CUT_FROM_HZ, SUCK_CUT_TO_HZ, 0.11)
	_darken(c.right, c.rate, SUCK_CUT_FROM_HZ, SUCK_CUT_TO_HZ, 0.11)
	return c.to_stream(false, 0.6, 1.2, 0.0)


## Passe-bas résonant (24 dB par octave) dont la coupure glisse de `from` à `to` en `length` s.
static func _darken(
	buffer: PackedFloat32Array, rate: int, from: float, to: float, length: float
) -> void:
	var low: Array[float] = [0.0, 0.0]
	var mid: Array[float] = [0.0, 0.0]
	for i in buffer.size():
		var cutoff := from * pow(to / from, clampf(i / (length * rate), 0.0, 1.0))
		var f := 2.0 * sin(PI * cutoff / rate)
		var x := buffer[i]
		for stage in 2:
			low[stage] += f * mid[stage]
			mid[stage] += f * (x - low[stage] - mid[stage] / SUCK_CUT_Q)
			x = low[stage]
		buffer[i] = x


## Œil : un tout petit clic mouillé.
static func _eye(random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.035, RATE, random_seed)
	c.ping(0.001, c.rng.randf_range(1000.0, 1350.0), 0.0035, 0.7, 0.0, 0.45, 0.0005)
	c.noise(0.0, 0.01, 2600.0, _pluck(0.0003, 0.0015, 0.4), 0.3, true)
	return c.to_stream(false, 0.55, 1.1, 0.0)


## Un toucher de matière par geste, sur le ré ; plus cher : plus grave et plus plein.
static func _gesture(kind: StringName, tier: int, take: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.32, RATE, random_seed)
	var step := float(COST_STEPS[tier])
	# Les trois prises se partagent la plage au lieu de la tirer au sort : jamais deux jumelles.
	var long: float = (1.0 + 0.3 * tier) * float([0.5, 1.8, 1.0][take]) * _vary(c, 0.08)
	var tune := _vary(c, PITCH_SPREAD)
	# Le second mode n'attaque pas tout à fait avec le premier, et son rapport bouge un peu.
	var late := c.rng.randf_range(0.0, 0.005)
	var loud: float = float([1.9, 0.6, 1.1][take]) * _vary(c, 0.1)
	var bright: float = float([1.0, 1.3, 0.72][take]) * _vary(c, 0.1)
	# Les prises gardent la note : elles diffèrent par la durée, l'éclat et l'instant des contacts.
	var spread: float = [0.6, 1.9, 1.0][take]
	var hz := 0.0
	match kind:
		&"diet":  # peau
			hz = _d(step, -1) * tune
			var sag := -0.03 * _vary(c, 0.2)
			c.ping(0.0, hz, 0.026 * long, 0.8, 0.0, sag, 0.002 * _vary(c, 0.5))
			c.ping(
				late,
				hz * 1.59 * _vary(c, PITCH_SPREAD),
				0.012 * long,
				0.25 * _vary(c, 0.5),
				0.0,
				0.0,
				0.002
			)
			c.noise(0.0, 0.05, 650.0 * bright, _pluck(0.002, 0.009 * long, loud), 0.15)
			_contacts(c, 900.0 * bright, 3.6, 0.04 * spread)
		&"mouth":  # eau
			hz = _d(step) * tune
			var rise := 0.008 * _vary(c, 0.15)
			c.ping(0.004 + late, hz, 0.026 * long, 0.8, 0.0, rise, 0.002)
			var sweep := _sweep(0.03, 1500.0 * bright, 600.0 * bright)
			c.noise(0.0, 0.03, sweep, _arc(0.03, 0.45 * loud), 0.6, true)
			_contacts(c, 1400.0 * bright, 2.4, 0.035 * spread)
		&"eyes":  # verre mouillé
			hz = _d(step, 1) * tune
			c.ping(0.0, hz, 0.028 * long, 0.55, 0.0, 0.0, 0.0025 * _vary(c, 0.5))
			var glint := hz * 2.32 * _vary(c, PITCH_SPREAD)
			c.ping(late, glint, 0.009 * long, 0.2 * _vary(c, 0.5), 0.0, 0.0, 0.0015)
			c.noise(0.0, 0.015, 2200.0 * bright, _pluck(0.0005, 0.003, 0.45 * loud), 0.3, true)
			_contacts(c, 3200.0 * bright, 0.9, 0.04 * spread)
		_:  # bois
			hz = _d(step) * tune
			c.ping(0.0, hz, 0.022 * long, 0.8, 0.0, 0.0, 0.001 * _vary(c, 0.6))
			var knot: float = float([2.76, 2.18, 3.4][take]) * _vary(c, 0.05)
			c.ping(late, hz * knot, 0.006 * long, 0.3 * _vary(c, 0.5))
			c.noise(0.0, 0.02, 1300.0 * bright, _pluck(0.0004, 0.003 * long, 0.7 * loud), 0.25)
			_contacts(c, 1700.0 * bright, 2.8, 0.03 * spread)
	_rebound(c, take, hz, 0.02 * long, 1.2, 0.0, 3.8)
	if tier > 0:
		c.ping(late, hz * 0.5, 0.022 * long, 0.22 * tier * _vary(c, 0.3), 0.0, 0.0, 0.003)
	return c.to_stream(false, (0.55 + 0.06 * tier) * _vary(c, 0.08), 1.2, 0.0)


## Refus : un coup mou contre une peau, puis son rebond plus faible.
static func _refuse(random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(0.3, RATE, random_seed)
	for i in 2:
		var at := i * c.rng.randf_range(0.085, 0.11)
		var level := 1.0 - i * 0.55
		c.ping(at, _d(-5.0, -1) * (1.0 - i * 0.04), 0.03, 0.8 * level, 0.0, -0.08, 0.004)
		c.noise(at, 0.09, 260.0, _pluck(0.004, 0.02, 1.6 * level), 0.2)
	return c.to_stream(false, 0.6, 1.3, 0.0)


## L'eau qui baisse : une nappe qui s'assombrit et quelques bulles espacées au hasard.
static func _water(
	length: float, from: float, to: float, bubbles: int, random_seed: int, floor_hz := 0.0
) -> AudioStreamWAV:
	var c := Canvas.new(length, RATE, random_seed)
	for side: float in [-0.6, 0.6]:
		var level := _arc(length * c.rng.randf_range(0.85, 1.0), 0.8)
		c.noise(0.0, length, _sweep(length, from, to), level, 0.3, false, side)
	for i in bubbles:
		var at := c.rng.randf_range(0.04, length - 0.12)
		var amp := 0.05 + 0.2 * pow(c.rng.randf(), 2.0)
		var pan := c.rng.randf_range(-0.7, 0.7)
		c.ping(at, c.rng.randf_range(from * 0.5, from * 1.2), 0.009, amp, pan, 0.5, 0.0015)
	if floor_hz > 0.0:
		_thin(c.left, c.rate, floor_hz)
		_thin(c.right, c.rate, floor_hz)
	return c.to_stream(false, 0.6, 1.2, 0.0)


## Passe-haut à 24 dB par octave : retire l'infra-grave que les enceintes ne rendent pas.
static func _thin(buffer: PackedFloat32Array, rate: int, hz: float) -> void:
	var w := TAU * hz / rate
	var alpha := sin(w) / (2.0 * 0.707)
	var b0 := (1.0 + cos(w)) * 0.5 / (1.0 + alpha)
	var a1 := -2.0 * cos(w) / (1.0 + alpha)
	var a2 := (1.0 - alpha) / (1.0 + alpha)
	for stage in 2:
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


## Grain sous les os : de très petits contacts mats, irréguliers.
static func _grain_loop(random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(3.5, LOOP_RATE, random_seed)
	var at := 0.0
	while at < 3.4:
		var level := 0.2 + 0.8 * pow(c.rng.randf(), 2.0)
		var cutoff := c.rng.randf_range(230.0, 700.0)
		var pan := c.rng.randf_range(-0.5, 0.5)
		c.noise(at, 0.02, cutoff, _pluck(0.001, 0.003, level), 0.45, true, pan)
		at += c.rng.randf_range(0.008, 0.07)
	c.fold_loop(0.5)
	return c.to_stream(true, 0.6, 1.2, 0.0)


## Fibres qui s'enroulent : glisse collante et lente dans des résonances graves.
static func _muscle_loop(random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(5.0, LOOP_RATE, random_seed)
	var modes := [[128.0, 0.016, 0.8], [247.0, 0.01, 1.0], [455.0, 0.005, 0.55]]
	for side: float in [-0.4, 0.4]:
		var speed := c.wander(5.0, 0.22, 6.0, 34.0)
		c.grind(0.0, 5.0, speed, c.wander(5.0, 0.17, 0.0, 1.0), modes, side, 0.9)
	c.noise(0.0, 5.0, c.wander(5.0, 0.6, 110.0, 230.0), c.wander(5.0, 0.3, 0.0, 0.45), 0.3)
	c.fold_loop(0.8)
	return c.to_stream(true, 0.6, 1.3, 0.0)


## Membrane qui se tend : souffle et petites accroches ; le passe-bas du bus la referme.
static func _skin_loop(random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(5.0, LOOP_RATE, random_seed)
	for side: float in [-0.7, 0.7]:
		var cutoff := c.wander(5.0, 0.3, 450.0, 1600.0)
		c.noise(0.0, 5.0, cutoff, c.wander(5.0, 0.18, 0.02, 0.4), 0.25, false, side)
	var modes := [[390.0, 0.006, 1.0], [870.0, 0.004, 0.6], [1730.0, 0.002, 0.3]]
	var speed := c.wander(5.0, 0.2, 5.0, 40.0)
	c.grind(0.0, 5.0, speed, c.wander(5.0, 0.13, 0.0, 1.3), modes, 0.0, 0.9)
	c.fold_loop(0.8)
	return c.to_stream(true, 0.6, 1.2, 0.0)
