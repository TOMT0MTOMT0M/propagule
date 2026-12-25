extends "res://audio/ambience/ambience_voices.gd"
## Recettes du monde ouvert (spec 024) : le vent dans ce qui pousse, la mer, l'eau douce, la
## glissade, et deux sols de pas. Chargé par `ambience_voices.gd` (`render`) pour les noms
## `ouvert-<famille>[_<variante>]`. Tout est plafonné dans le haut : peu ou rien au-dessus de 8 kHz.

const VERSION_MARK := 1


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
	# Maquis : des feuilles petites, coriaces et sèches qui se cognent. Un crépitement bas, en
	# paquets, presque sans souffle.
	var c := Canvas.new(21.0, 32000, random_seed)
	_air(c, 21.0, 1.1, Vector2(500.0, 1100.0), Vector2(0.0, 0.05), 0.3, true)
	for i in 120:
		var at := c.rng.randf() * 17.6
		var pan := c.rng.randf_range(-0.85, 0.85)
		var strength := pow(c.rng.randf(), 1.5)
		for k in c.rng.randi_range(5, 24):
			var when := at + absf(c.rng.randfn(0.0, 0.14))
			var hz := c.rng.randf_range(850.0, 2100.0)
			var level := strength * c.rng.randf_range(0.2, 1.0)
			var side := pan + c.rng.randf_range(-0.12, 0.12)
			_tick(c, when, hz, c.rng.randf_range(0.0007, 0.0022), 0.5 * level, side, 0.35)
			if c.rng.randf() < 0.12:
				c.ping(when, hz * 0.55, 0.004, 0.1 * level, side, 0.0, 0.0008)
	return _loop(c, 500.0, 3000.0, 3.0)


func _open_herbe(_variant: int, random_seed: int) -> AudioStreamWAV:
	# L'herbe rase sous le vent : des passées soyeuses qui traversent d'un côté à l'autre.
	var c := Canvas.new(25.0, 32000, random_seed)
	_air(c, 25.0, 1.7, Vector2(700.0, 1300.0), Vector2(0.02, 0.2), 0.15, true)
	for i in 26:
		var length := c.rng.randf_range(1.2, 4.0)
		var at := c.rng.randf() * (22.0 - length)
		var pan := c.rng.randf_range(-0.9, 0.9)
		var tone := c.wander(length, 0.4, 1100.0, 2300.0)
		var strength := c.rng.randf_range(0.15, 0.75)
		c.noise(at, length, tone, _arc(length, strength * 0.5), 0.25, true, pan)
		c.noise(at + 0.15, length * 0.8, 550.0, _arc(length * 0.8, strength * 0.2), 0.3, true, -pan)
	return _loop(c, 380.0, 3200.0, 3.0)


func _open_roche(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Vent nu sur la pierre : il bouscule l'oreille en coups sourds, sans jamais chanter.
	var c := Canvas.new(25.0, 22050, random_seed)
	for side: float in [-0.75, 0.75]:
		var gust := c.wander(25.0, 1.9, 0.15, 1.0)
		var flap := c.wander(25.0, 0.09, 0.45, 1.0)
		var amp := func(t: float) -> float: return gust.call(t) * flap.call(t)
		c.noise(0.0, 25.0, c.wander(25.0, 0.7, 90.0, 290.0), amp, 0.15, false, side)
		var thin := func(t: float) -> float: return 0.16 * pow(gust.call(t), 2.0)
		c.noise(0.0, 25.0, c.wander(25.0, 1.1, 350.0, 700.0), thin, 0.1, true, side)
	return _loop(c, 55.0, 850.0, 3.0)


func _open_sable(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Le désert : de loin en loin, un voile de sable qui file au ras du sol. Entre deux, rien.
	var c := Canvas.new(29.0, 32000, random_seed)
	for i in 9:
		var length := c.rng.randf_range(1.5, 4.0)
		var at := c.rng.randf() * (25.0 - length)
		var pan := c.rng.randf_range(-0.9, 0.9)
		var strength := c.rng.randf_range(0.3, 1.0)
		var tone := c.wander(length, 0.3, 1700.0, 2700.0)
		c.noise(at, length, tone, _arc(length, strength * 0.25), 0.3, true, pan)
		for k in int(length * 260.0):
			var when := at + c.rng.randf() * length
			var shape := pow(sin(PI * (when - at) / length), 2.0)
			var level := 0.12 * strength * shape * c.rng.randf()
			var side := pan + c.rng.randf_range(-0.3, 0.3)
			_tick(c, when, c.rng.randf_range(1600.0, 3000.0), 0.0006, level, side, 0.6)
	return _loop(c, 800.0, 3000.0, 3.0, 0.6)


# --- La mer ---


func _open_houle(_variant: int, random_seed: int) -> AudioStreamWAV:
	# La mer au loin : un grondement grave qui monte et retombe lentement, sans vague lisible.
	var c := Canvas.new(31.0, 22050, random_seed)
	_air(c, 31.0, 3.7, Vector2(90.0, 240.0), Vector2(0.15, 1.0), 0.15, false)
	_air(c, 31.0, 2.3, Vector2(250.0, 520.0), Vector2(0.0, 0.25), 0.2, true)
	return _loop(c, 45.0, 700.0, 4.0)


func _open_vague(variant: int, random_seed: int) -> AudioStreamWAV:
	# Une vague seule : elle se lève, casse, s'étale, puis se retire en roulant les grains.
	var rise: float = [2.4, 1.6, 2.9, 1.2, 2.1, 3.2][variant % 6]
	var size: float = [1.0, 0.7, 0.9, 0.55, 0.85, 0.75][variant % 6]
	var wash: float = [2.6, 2.0, 3.2, 1.7, 2.9, 2.3][variant % 6]
	var length := rise + wash + 2.6
	var c := Canvas.new(length, 32000, random_seed)
	var lean := c.rng.randf_range(-0.35, 0.35)
	var swell := func(t: float) -> float: return 160.0 + 700.0 * pow(t / rise, 2.0)
	var grow := func(t: float) -> float: return size * 0.55 * pow(t / rise, 2.4)
	c.noise(0.0, rise, swell, grow, 0.1, false, lean)
	# La lame tombe : un choc sourd, puis l'écume qui s'étale et perd ses aigus.
	c.noise(rise - 0.05, 1.0, 120.0, _pluck(0.03, 0.22, size), 0.35, false, lean)
	var foam := func(t: float) -> float: return 500.0 + 2800.0 * exp(-t * 1.4)
	for side: float in [-0.65, 0.65]:
		var late := c.rng.randf_range(0.0, 0.25)
		c.noise(
			rise - 0.08 + late,
			wash,
			foam,
			_pluck(0.09, wash * 0.22, size * 0.6),
			0.1,
			false,
			lean + side
		)
	# Le retrait : une eau mince qui redescend, des grains qui roulent les uns sur les autres.
	var back := rise + wash * 0.55
	var drain := func(t: float) -> float: return 1500.0 - 260.0 * t
	c.noise(back, 2.8, drain, _arc(2.8, size * 0.13), 0.2, true, lean)
	for i in int(150.0 * size):
		var x := pow(c.rng.randf(), 1.2)
		var level := 0.3 * size * (1.0 - x) * c.rng.randf()
		var side := lean + c.rng.randf_range(-0.6, 0.6)
		_tick(c, back + 2.7 * x, c.rng.randf_range(1200.0, 3400.0), 0.0012, level, side, 0.6)
	_lift(c, 60.0)
	_soften(c, 4200.0)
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
	var drag := func(t: float) -> float: return 0.45 * rough.call(t)
	c.noise(0.0, 5.0, c.wander(5.0, 0.09, 350.0, 800.0), drag, 0.25)
	return _loop(c, 90.0, 2400.0, 1.0, 0.6)


func _open_glisse_herbe(_variant: int, random_seed: int) -> AudioStreamWAV:
	# Herbe et mousse : un frottement doux, humide, quelques tiges qui cassent.
	var c := Canvas.new(5.0, 32000, random_seed)
	var rough := c.wander(5.0, 0.11, 0.4, 1.0)
	for side: float in [-0.3, 0.3]:
		var soft := func(t: float) -> float: return 0.5 * rough.call(t)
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
	var hush := func(t: float) -> float: return 0.55 * rough.call(t)
	c.noise(0.0, 5.0, c.wander(5.0, 0.2, 700.0, 1400.0), hush, 0.1)
	var modes := [[480.0, 0.0016, 0.7], [1100.0, 0.001, 0.35]]
	var squeak := func(t: float) -> float: return 0.4 * rough.call(t)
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
