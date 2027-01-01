extends "res://audio/ambience/ambience_voices.gd"
## Recettes du monde ouvert (spec 024) : le vent dans ce qui pousse, la mer, l'eau douce, la
## glissade, et deux sols de pas. Chargé par `ambience_voices.gd` (`render`) pour les noms
## `ouvert-<famille>[_<variante>]`. Tout est plafonné dans le haut : peu ou rien au-dessus de 8 kHz.

const VERSION_MARK := 2


func render_open(name: String, random_seed: int) -> AudioStreamWAV:
	var parts := name.rsplit("_", true, 1)
	var family := name
	var variant := 0
	if parts.size() == 2 and parts[1].is_valid_int():
		family = parts[0]
		variant = parts[1].to_int()
	return call("_open_" + family.replace("-", "_"), variant, random_seed)


## Boucle close : grave retiré, haut adouci, puis repliée sans couture.
static func _loop(c: Canvas, low: float, high: float, fold: float, peak := 0.7) -> AudioStreamWAV:
	_lift(c, low)
	_soften(c, high)
	_soften(c, high * 1.25)
	c.fold_loop(fold)
	return c.to_stream(true, peak, 1.3, 0.0)


# --- Le vent dans ce qui pousse ---


func _open_aiguilles(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Mille aiguilles fines : un souffle lisse et sourd qui enfle par longues poussées, sans grain.
	var c := Canvas.new(27.0, 32000, random_seed)
	_air(c, 27.0, 2.4, Vector2(380.0, 720.0), Vector2(0.15, 1.0), 0.45, true)
	_air(c, 27.0, 1.3, Vector2(800.0, 1350.0), Vector2(0.03, 0.34), 0.35, true)
	_air(c, 27.0, 3.1, Vector2(150.0, 320.0), Vector2(0.05, 0.3), 0.2, false)
	return _loop(c, 110.0, 1700.0, 3.0)


func _open_feuilles(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Feuillage large : des poignées de feuilles qui se frappent, par vagues, et des blancs.
	var c := Canvas.new(23.0, 32000, random_seed)
	_air(c, 23.0, 1.4, Vector2(500.0, 900.0), Vector2(0.0, 0.07), 0.2, true)
	for i in 34:
		var length := c.rng.randf_range(0.7, 2.6)
		var at := c.rng.randf() * (20.0 - length)
		var pan := c.rng.randf_range(-0.85, 0.85)
		var strength := c.rng.randf_range(0.15, 0.8)
		var tone := c.wander(length, 0.18, 1400.0, 3000.0)
		c.noise(at, length, tone, _arc(length, strength * 0.12), 0.1, true, pan)
		for k in int(length * 75.0):
			var when := at + c.rng.randf() * length
			var shape := pow(sin(PI * (when - at) / length), 2.0)
			var level := strength * shape * c.rng.randf_range(0.2, 1.0)
			var side := pan + c.rng.randf_range(-0.25, 0.25)
			_tick(
				c,
				when,
				c.rng.randf_range(1100.0, 3400.0),
				c.rng.randf_range(0.0015, 0.006),
				0.55 * level,
				side,
				0.8
			)
	return _loop(c, 420.0, 3800.0, 3.0)


func _open_dures(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Maquis : un vent chaud pousse des feuilles coriaces (chêne vert, ciste, arbousier). Des
	# bouffées, des blancs ; des froissements qui durent, pas d'impacts (la pluie) ni de
	# claquements secs (le feu). De rares brindilles.
	var c := Canvas.new(37.0, 32000, random_seed)
	_air(c, 37.0, 2.2, Vector2(280.0, 620.0), Vector2(0.0, 0.07), 0.15, true)
	var at := 0.4
	while at < 31.0:
		var length := c.rng.randf_range(1.6, 4.2)
		var strength := c.rng.randf_range(0.35, 1.0)
		var pan := c.rng.randf_range(-0.7, 0.7)
		# Le froissement : deux nappes de feuillage, chacune avec son grain lent et irrégulier.
		for side: float in [-0.25, 0.25]:
			var rough := c.wander(length, 0.055, 0.0, 1.0)
			var swell := _arc(length, strength * 0.5)
			var amp := func(t: float) -> float:
				return float(swell.call(t)) * pow(rough.call(t), 2.0)
			var tone := c.wander(length, 0.25, 800.0, 1900.0)
			c.noise(at + c.rng.randf() * 0.2, length, tone, amp, 0.2, true, pan + side)
		# Des feuilles qui glissent l'une sur l'autre : des grains longs, à l'attaque molle.
		for k in int(length * 9.0):
			var x := c.rng.randf()
			var span := c.rng.randf_range(0.03, 0.11)
			var level := strength * pow(sin(PI * x), 2.0) * c.rng.randf_range(0.05, 0.3)
			var hz := c.rng.randf_range(650.0, 1800.0)
			var side := pan + c.rng.randf_range(-0.3, 0.3)
			c.noise(at + x * length, span, hz, _arc(span, level), 0.35, true, side)
		at += length + c.rng.randf_range(0.5, 3.5)
	for i in 3:
		var when := c.rng.randf_range(2.0, 32.0)
		var wood := c.rng.randf_range(520.0, 800.0)
		var side := c.rng.randf_range(-0.6, 0.6)
		c.ping(when, wood, 0.006, 0.05, side, 0.0, 0.002)
		c.ping(when + 0.02, wood * 1.9, 0.003, 0.025, side, 0.0, 0.002)
	return _loop(c, 320.0, 3000.0, 3.0)


func _open_herbe(_variant: int, random_seed: int) -> AudioStreamWAV:
	# L'herbe haute sous le vent : des ondes qui arrivent d'un côté, passent et s'éloignent de
	# l'autre, à intervalles inégaux.
	var c := Canvas.new(33.0, 32000, random_seed)
	_air(c, 33.0, 1.7, Vector2(600.0, 1100.0), Vector2(0.01, 0.07), 0.15, true)
	var at := 0.3
	while at < 27.0:
		var length := c.rng.randf_range(2.0, 3.8)
		var from := -0.9 if c.rng.randf() < 0.5 else 0.9
		var strength := c.rng.randf_range(0.45, 1.0)
		for step in 4:
			var span := length * 0.55
			var when := at + length * 0.15 * step
			var rough := c.wander(span, 0.09, 0.4, 1.0)
			var swell := _arc(span, strength * 0.45)
			var amp := func(t: float) -> float: return float(swell.call(t)) * float(rough.call(t))
			var tone := c.wander(span, 0.3, 900.0, 2100.0)
			c.noise(when, span, tone, amp, 0.2, true, lerpf(from, -from, step / 3.0))
		at += length + c.rng.randf_range(0.4, 2.8)
	return _loop(c, 420.0, 3200.0, 3.0)


func _open_roche(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Vent nu sur la pierre : il bouscule l'oreille en coups sourds, sans jamais chanter.
	var c := Canvas.new(25.0, 22050, random_seed)
	for side: float in [-0.75, 0.75]:
		var gust := c.wander(25.0, 1.9, 0.15, 1.0)
		var flap := c.wander(25.0, 0.09, 0.45, 1.0)
		var amp := func(t: float) -> float: return float(gust.call(t)) * float(flap.call(t))
		c.noise(0.0, 25.0, c.wander(25.0, 0.7, 90.0, 290.0), amp, 0.15, false, side)
		var thin := func(t: float) -> float: return 0.16 * pow(gust.call(t), 2.0)
		c.noise(0.0, 25.0, c.wander(25.0, 1.1, 350.0, 700.0), thin, 0.1, true, side)
	return _loop(c, 55.0, 850.0, 3.0)


func _open_sable(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le désert : de loin en loin, un vent sec et bas se lève au ras du sol et pousse des grains.
	# Entre deux, de longs silences.
	var c := Canvas.new(43.0, 32000, random_seed)
	var at := 0.5
	while at < 36.0:
		var length := c.rng.randf_range(2.5, 5.0)
		var pan := c.rng.randf_range(-0.8, 0.8)
		var strength := c.rng.randf_range(0.4, 1.0)
		var rough := c.wander(length, 0.6, 0.5, 1.0)
		var swell := _arc(length, strength)
		var low := func(t: float) -> float: return 0.8 * float(swell.call(t)) * float(rough.call(t))
		c.noise(at, length, c.wander(length, 0.8, 130.0, 330.0), low, 0.3, true, pan)
		var grit := _arc(length * 0.6, strength * 0.07)
		c.noise(at + length * 0.2, length * 0.6, 1400.0, grit, 0.1, true, -pan * 0.5)
		for k in int(length * 120.0):
			var x := c.rng.randf_range(0.15, 0.85)
			var level := 0.16 * strength * pow(sin(PI * x), 3.0) * c.rng.randf()
			var side := pan + c.rng.randf_range(-0.4, 0.4)
			_tick(c, at + x * length, c.rng.randf_range(1100.0, 2600.0), 0.0005, level, side, 0.7)
		at += length + c.rng.randf_range(3.5, 9.0)
	return _loop(c, 90.0, 2800.0, 3.0, 0.6)


# --- Les insectes ---


func _open_cigales(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Des cigales par temps chaud : un grésillement pulsé qui monte, tient et s'arrête, à
	# plusieurs, sans jamais percer (rien de tenu au-dessus de 4 kHz).
	var c := Canvas.new(31.0, 32000, random_seed)
	for i in 9:
		var length := c.rng.randf_range(4.0, 9.0)
		var at := c.rng.randf() * (28.0 - length)
		var hz := c.rng.randf_range(2500.0, 3300.0)
		var pulse := c.rng.randf_range(130.0, 210.0)
		var level := c.rng.randf_range(0.25, 1.0)
		var amp := func(t: float) -> float:
			return level * smoothstep(0.0, 1.2, t) * (1.0 - smoothstep(length - 0.8, length, t))
		var modes := [[hz, 0.0016, 1.0], [hz * 1.22, 0.001, 0.35]]
		c.grind(at, length, pulse, amp, modes, c.rng.randf_range(-0.9, 0.9), 0.12)
	return _loop(c, 1500.0, 3700.0, 3.0, 0.6)


func _open_sauterelles(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La prairie : des nappes d'insectes frotteurs. À un endroit, quelques-uns se répondent par
	# trilles courtes quelques secondes, puis se taisent ; une autre nappe prend ailleurs.
	var c := Canvas.new(29.0, 32000, random_seed)
	for patch in 10:
		var from := c.rng.randf() * 20.0
		var span := c.rng.randf_range(3.0, 6.0)
		var pan := c.rng.randf_range(-0.9, 0.9)
		for singer in c.rng.randi_range(2, 4):
			var hz := c.rng.randf_range(3200.0, 4400.0)
			var rate := c.rng.randf_range(38.0, 70.0)
			var level := c.rng.randf_range(0.2, 0.8)
			var side := pan + c.rng.randf_range(-0.2, 0.2)
			var trill := c.rng.randf_range(0.18, 0.6)
			var at := from + c.rng.randf() * 0.8
			while at < from + span:
				var modes := [[hz, 0.0022, 1.0], [hz * 0.71, 0.0012, 0.4]]
				var x := (at - from) / span
				var peak := level * (0.25 + 0.75 * sin(PI * clampf(x, 0.0, 1.0)))
				c.grind(at, trill, rate, _arc(trill, peak), modes, side, 0.1)
				at += trill + c.rng.randf_range(0.12, 0.7)
	return _loop(c, 1800.0, 4600.0, 3.0, 0.6)


# --- La mer ---


func _open_houle(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La mer au loin : un souffle large qui monte et retombe lentement, sans vague lisible. Rien de
	# sourd : un fond sous 400 Hz seul se prend pour une oreille sous l'eau (partie de Tom, 26/12).
	var c := Canvas.new(31.0, 22050, random_seed)
	_air(c, 31.0, 3.7, Vector2(420.0, 900.0), Vector2(0.15, 1.0), 0.1, true)
	_air(c, 31.0, 2.3, Vector2(1100.0, 2100.0), Vector2(0.05, 0.4), 0.1, true)
	_air(c, 31.0, 5.1, Vector2(160.0, 300.0), Vector2(0.05, 0.25), 0.1, true)
	return _loop(c, 180.0, 2600.0, 4.0)


func _open_vague(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une vague : la houle qui monte, la lame qui casse en courant le long du bord, l'écume qui
	# s'étale en crevant ses bulles, puis le retrait qui roule le sable et les galets.
	var rise: float = [2.6, 1.7, 3.1, 1.3, 2.2, 3.4, 1.9, 2.8][variant % 8]
	var wash: float = [3.0, 2.2, 3.6, 1.8, 3.2, 2.6, 2.4, 3.4][variant % 8]
	var back: float = [3.4, 2.6, 4.2, 2.2, 3.8, 3.0, 4.0, 2.8][variant % 8]
	var lean: float = [-0.4, 0.35, -0.1, 0.5, -0.5, 0.2, 0.05, -0.25][variant % 8]
	var crash := rise + 0.4
	var drain_at := crash + wash * 0.6
	var length := drain_at + back + 0.6
	var c := Canvas.new(length, 32000, random_seed)
	# La montée : un grondement qui enfle, puis la crête qui commence à chuinter.
	var swell := func(t: float) -> float: return 90.0 + 420.0 * pow(t / rise, 2.0)
	var grow := func(t: float) -> float:
		return 0.55 * pow(t / rise, 2.0) * (1.0 - smoothstep(rise, rise + 0.6, t))
	c.noise(0.0, rise + 0.6, swell, grow, 0.15, false, lean)
	var lip_rough := c.wander(1.0, 0.05, 0.2, 1.0)
	var lip := func(t: float) -> float: return 0.14 * pow(t, 2.0) * float(lip_rough.call(t))
	c.noise(rise - 0.7, 0.9, 900.0, lip, 0.2, true, lean - 0.3)
	# La rupture : plusieurs paquets d'eau tombent l'un après l'autre, d'un bout à l'autre.
	var way := -1.0 if c.rng.randf() < 0.5 else 1.0
	var when := rise
	for k in 4:
		var side := lean + way * (-0.5 + 0.33 * k)
		var weight := c.rng.randf_range(0.5, 1.0)
		c.noise(
			when,
			1.2,
			c.rng.randf_range(90.0, 170.0),
			_pluck(0.02, 0.28, 0.9 * weight),
			0.4,
			false,
			side
		)
		var bright := func(t: float) -> float: return 700.0 + 3000.0 * exp(-t * 3.0)
		var burst := c.wander(1.4, 0.035, 0.3, 1.0)
		var shape := _pluck(0.025, 0.32, 0.55 * weight)
		var spray := func(t: float) -> float: return float(shape.call(t)) * float(burst.call(t))
		c.noise(when + 0.02, 1.4, bright, spray, 0.0, false, side)
		when += c.rng.randf_range(0.09, 0.28)
	# L'étalement : une nappe d'écume remuée, qui s'assombrit.
	var foam := func(t: float) -> float: return 650.0 + 1900.0 * exp(-t * 0.9)
	for side: float in [-0.7, 0.0, 0.7]:
		var boil := c.wander(wash + 1.0, 0.09, 0.35, 1.0)
		var spread := func(t: float) -> float:
			return 0.3 * smoothstep(0.0, 0.5, t) * exp(-t * 2.2 / wash) * float(boil.call(t))
		c.noise(rise + 0.15, wash + 1.0, foam, spread, 0.0, false, lean + side)
	# L'écume crépite en bulles minuscules. Plus grosses, ce sont les bulles graves de la cellule.
	for i in int(wash * 190.0):
		var x := pow(c.rng.randf(), 1.6)
		var level := 0.09 * (1.0 - x) * c.rng.randf()
		var hz := c.rng.randf_range(1800.0, 4200.0)
		Cell._drop(c, crash + wash * x, hz, level, lean + c.rng.randf_range(-0.8, 0.8))
	# Le retrait : l'eau mince redescend en tirant le fond, les galets se cognent puis se calent.
	var drain := func(t: float) -> float: return 1500.0 * exp(-t / back) + 250.0
	for side: float in [-0.5, 0.5]:
		var pull := c.wander(back, 0.13, 0.25, 1.0)
		var bell := _arc(back, 0.17)
		var water := func(t: float) -> float: return float(bell.call(t)) * float(pull.call(t))
		c.noise(drain_at, back, drain, water, 0.15, true, lean + side)
	for i in int(back * 85.0):
		var x := c.rng.randf()
		var level := 0.22 * pow(sin(PI * x), 2.0) * pow(c.rng.randf(), 1.5)
		var side := lean + c.rng.randf_range(-0.7, 0.7)
		var at := drain_at + (back - 0.1) * x
		_tick(c, at, c.rng.randf_range(900.0, 2600.0), 0.0016, level, side, 0.6)
		if c.rng.randf() < 0.07:
			_stone(c, at, 1.2 * level, side)
	_lift(c, 55.0)
	_soften(c, 3600.0)
	return c.to_stream(false, 0.75, 1.3, 0.0)


func _open_ressac(variant: int, random_seed: int) -> AudioStreamWAV:
	# Le détail de tout près : l'eau qui suce les pierres et les petits cailloux qu'elle retourne.
	var length: float = [3.0, 2.4, 3.5, 2.7][variant % 4]
	var c := Canvas.new(length, 32000, random_seed)
	for i in c.rng.randi_range(14, 24):
		var x := c.rng.randf()
		var at := 0.1 + (length - 0.6) * x
		_stone(c, at, 0.35 * (1.0 - x) * c.rng.randf_range(0.3, 1.0), c.rng.randf_range(-0.8, 0.8))
	for i in c.rng.randi_range(8, 14):
		var at := c.rng.randf_range(0.05, length - 0.5)
		var hz := c.rng.randf_range(260.0, 900.0)
		Cell._drop(c, at, hz, c.rng.randf_range(0.08, 0.25), c.rng.randf_range(-0.7, 0.7))
	var suck := c.wander(length, 0.2, 350.0, 900.0)
	c.noise(0.0, length, suck, _arc(length, 0.18), 0.45, true)
	_lift(c, 100.0)
	_soften(c, 4200.0)
	return c.to_stream(false, 0.55, 1.2, 0.0)


# --- L'eau douce ---


static func _bubbles(c: Canvas, length: float, count: int, hz: Vector2, level: float) -> void:
	for i in count:
		var at := c.rng.randf() * (length - 0.3)
		var amp := level * pow(c.rng.randf(), 2.5)
		Cell._drop(c, at, c.rng.randf_range(hz.x, hz.y), amp, c.rng.randf_range(-0.7, 0.7))


func _open_filet(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Un filet d'eau : des gouttes qu'on compte presque, un ruissellement mince.
	var c := Canvas.new(19.0, 32000, random_seed)
	_air(c, 19.0, 0.25, Vector2(1100.0, 2000.0), Vector2(0.0, 0.06), 0.55, true)
	_bubbles(c, 19.0, 260, Vector2(700.0, 2000.0), 0.55)
	return _loop(c, 300.0, 3600.0, 3.0, 0.65)


func _open_ruisseau(_variant: int, random_seed: int) -> AudioStreamWAV:
	var c := Canvas.new(23.0, 32000, random_seed)
	_air(c, 23.0, 0.3, Vector2(600.0, 1400.0), Vector2(0.04, 0.22), 0.45, true)
	_bubbles(c, 23.0, 1100, Vector2(380.0, 1900.0), 0.35)
	return _loop(c, 200.0, 3600.0, 3.0)


func _open_riviere(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Une masse d'eau : un grondement plein, des remous lourds, moins de gouttes lisibles.
	var c := Canvas.new(25.0, 32000, random_seed)
	_air(c, 25.0, 1.3, Vector2(110.0, 300.0), Vector2(0.35, 0.9), 0.15, false)
	_air(c, 25.0, 0.35, Vector2(350.0, 950.0), Vector2(0.15, 0.55), 0.3, true)
	_bubbles(c, 25.0, 1300, Vector2(220.0, 1300.0), 0.22)
	return _loop(c, 60.0, 3000.0, 3.0)


# --- Glissade ---


func _open_glisse_terre(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La terre qui file sous le ventre : un raclement grenu et sourd.
	var c := Canvas.new(5.0, 32000, random_seed)
	var rough := c.wander(5.0, 0.07, 0.35, 1.0)
	var modes := [[230.0, 0.0025, 0.7], [640.0, 0.0012, 0.5], [1300.0, 0.0008, 0.2]]
	c.grind(0.0, 5.0, c.wander(5.0, 0.12, 180.0, 360.0), rough, modes, 0.0, 0.9)
	var drag := func(t: float) -> float: return 0.45 * float(rough.call(t))
	c.noise(0.0, 5.0, c.wander(5.0, 0.09, 350.0, 800.0), drag, 0.25)
	return _loop(c, 90.0, 2400.0, 1.0, 0.6)


func _open_glisse_herbe(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Herbe et mousse : un frottement doux, humide, quelques tiges qui cassent.
	var c := Canvas.new(5.0, 32000, random_seed)
	var rough := c.wander(5.0, 0.11, 0.4, 1.0)
	for side: float in [-0.3, 0.3]:
		var soft := func(t: float) -> float: return 0.5 * float(rough.call(t))
		c.noise(0.0, 5.0, c.wander(5.0, 0.15, 800.0, 1800.0), soft, 0.25, true, side)
	c.noise(0.0, 5.0, 220.0, rough, 0.3)
	for i in 70:
		_tick(
			c,
			c.rng.randf() * 4.9,
			c.rng.randf_range(900.0, 2400.0),
			0.002,
			0.22 * c.rng.randf(),
			c.rng.randf_range(-0.4, 0.4)
		)
	return _loop(c, 130.0, 3000.0, 1.0, 0.6)


func _open_glisse_pierre(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Pierre et galets : le raclement sec, haché de petits chocs.
	var c := Canvas.new(5.0, 32000, random_seed)
	var rough := c.wander(5.0, 0.05, 0.25, 1.0)
	var modes := [[310.0, 0.002, 0.7], [840.0, 0.0015, 0.6], [1750.0, 0.0008, 0.3]]
	c.grind(0.0, 5.0, c.wander(5.0, 0.08, 140.0, 300.0), rough, modes, 0.0, 0.95)
	for i in 90:
		var at := c.rng.randf() * 4.8
		_stone(c, at, 0.35 * pow(c.rng.randf(), 2.0), c.rng.randf_range(-0.4, 0.4))
	return _loop(c, 120.0, 3600.0, 1.0, 0.6)


func _open_glisse_neige(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Neige : un chuintement tassé et le crissement grave des grains écrasés.
	var c := Canvas.new(5.0, 32000, random_seed)
	var rough := c.wander(5.0, 0.16, 0.5, 1.0)
	var hush := func(t: float) -> float: return 0.55 * float(rough.call(t))
	c.noise(0.0, 5.0, c.wander(5.0, 0.2, 700.0, 1400.0), hush, 0.1)
	var modes := [[480.0, 0.0016, 0.7], [1100.0, 0.001, 0.35]]
	var squeak := func(t: float) -> float: return 0.4 * float(rough.call(t))
	c.grind(0.0, 5.0, c.wander(5.0, 0.2, 120.0, 240.0), squeak, modes, 0.0, 0.85)
	return _loop(c, 100.0, 2500.0, 1.0, 0.6)


func _open_caillou(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une pierre part et roule : des chocs qui s'espacent et faiblissent.
	var c := Canvas.new(0.9, 32000, random_seed)
	var at := 0.005
	var gap := c.rng.randf_range(0.04, 0.09)
	var level := 1.0
	var pan := c.rng.randf_range(-0.5, 0.5)
	for i in 3 + variant % 3:
		_stone(c, at, level, pan + c.rng.randf_range(-0.15, 0.15))
		at += gap
		gap *= c.rng.randf_range(1.15, 1.5)
		level *= c.rng.randf_range(0.55, 0.8)
		if at > 0.8:
			break
	_soften(c, 4200.0)
	_lift(c, 110.0)
	return c.to_stream(false, 0.55, 1.2, 0.0)


# --- Pas ---


func _open_litiere(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Litière des bois : un tapis de feuilles mortes qui cède, une brindille qui casse parfois.
	var c := Canvas.new(0.4, 32000, random_seed)
	c.noise(0.0, 0.2, 130.0, _pluck(0.01, 0.035, 0.55), 0.35)
	for i in c.rng.randi_range(22, 40):
		var x := pow(c.rng.randf(), 1.3)
		var hz := c.rng.randf_range(900.0, 2800.0)
		var level := 0.3 * (1.0 - 0.7 * x) * c.rng.randf()
		_tick(c, 0.006 + 0.22 * x, hz, c.rng.randf_range(0.0008, 0.0035), level, 0.0, 0.7)
	if c.rng.randf() < 0.7:
		var at := c.rng.randf_range(0.03, 0.12)
		var wood := c.rng.randf_range(520.0, 850.0)
		c.ping(at, wood, 0.006, 0.3, 0.0, 0.0, 0.0006)
		c.ping(at, wood * 2.37, 0.0035, 0.16, 0.0, 0.0, 0.0006)
	_soften(c, 3900.0)
	return c.to_stream(false, 0.46, 1.2, 0.0004)


func _open_cailloutis(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Cailloutis sec sur terre dure : un grattement court et de tout petits cailloux.
	var c := Canvas.new(0.34, 32000, random_seed)
	c.noise(0.0, 0.12, 190.0, _pluck(0.003, 0.018, 0.8), 0.3)
	var modes := [[c.rng.randf_range(700.0, 950.0), 0.0012, 0.8], [1900.0, 0.0007, 0.4]]
	c.grind(0.004, 0.14, 260.0, _pluck(0.004, 0.04, 0.55), modes, 0.0, 0.95)
	for i in c.rng.randi_range(6, 11):
		var at := c.rng.randf_range(0.004, 0.2)
		var level := 0.28 * c.rng.randf() * (1.0 - at * 3.0)
		_tick(c, at, c.rng.randf_range(1500.0, 3300.0), 0.0008, level, 0.0, 0.5)
	_soften(c, 4300.0)
	_lift(c, 100.0)
	return c.to_stream(false, 0.46, 1.2, 0.0004)
