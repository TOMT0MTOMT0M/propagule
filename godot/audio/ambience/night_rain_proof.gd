extends SceneTree
## Preuves de la nuit dehors et de la pluie sur les pas (`docs/son/nuit-dehors-et-pluie.md`), puis
## `night_rain_measure.py` :
##   godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/night_rain_proof.gd --
##     --mode=<bits|fonds|mesures|sourdine|souffle|bruits|fins|pluie|nuit> --out=<dossier>
##     [--only=a,b] [--seed=1] [--lull=1]   (`--lull=1` : accalmies entières, comme avant)
## `bits` : les recettes nues ; `fonds` : le monde sans pas, au sec, sous la bruine et sous
## l'averse ; `mesures` : la loi des pas en nombres, le corps qui se couche, le fond de nuit éveillé
## puis endormi (`sourdine` : lui seul), nos pas et ceux d'une bête sous la pluie (`pluie` : eux
## seuls) ; `souffle` : le souffle seul à quatre masses, trois sursauts ; `bruits` : la place de
## centaines de bruits proches dans le souffle, en temps simulé, écrite dans `bruits.txt` ;
## `fins` : toutes les façons de cesser de dormir, écrites dans `fins.txt` ;
## `nuit` : la sourdine, puis les nuits de `NIGHTS` (avec `--only`, elles seules).
## Les lignes de branchement ne sont pas encore dans le jeu : `_wire` les pose en mémoire, dans
## les scripts chargés, sans toucher aux fichiers.

const Buses := preload("res://audio/sound_buses.gd")
const Cover := preload("res://audio/ambience/rain_cover.gd")
## Chargés après `_wire` : ils entraînent avec eux les scripts à brancher.
const NIGHT := "res://audio/ambience/night_out.gd"
const VOICES := "res://audio/ambience/ambience_voices.gd"
const WORLD := "res://audio/ambience/world_ambience.gd"
const HERD := "res://audio/voice/herd_steps.gd"
const OPEN := "res://audio/ambience/open_world_sound.gd"

const WIND := 0.25
const RAINS := {"sec": 0.0, "bruine": 0.3, "averse": 1.0}
const PLACES := {
	"foret": [{3: 0.9, 5: 0.1}, Vector3(0.05, 0.9, 0.0)],
	"prairie": [{5: 1.0}, Vector3(0.0, 0.04, 0.0)],
}
const MASSES: Array[float] = [4.0, 18.0, 60.0, 230.0]
const METRES: Array[float] = [
	2.5, 5.0, 7.5, 10.0, 15.0, 20.0, 25.0, 30.0, 40.0, 50.0, 60.0, 80.0, 100.0
]
const BITS := {
	"herbe": 4,
	"boue": 4,
	"pierre": 4,
	"breath_in": 3,
	"breath_out": 3,
	"lie_down": 3,
	"life_rustle": 4,
	"life_peep": 4
}
## nom : [kg, couvert, gîte, froid au bout de la nuit, durée de la nuit (s), part où l'on est frappé
## (1 : jamais, c'est l'aube)]. Sans `--only`, les trois premières.
const NIGHTS := {
	"sursaut": [18.0, 1.0, false, 0.4, 24.0, 0.45],
	"arbre": [18.0, 1.0, false, 0.9, 24.0, 1.0],
	"gite": [18.0, 1.0, true, 0.0, 10.0, 1.0],
	"nu": [60.0, 0.0, false, 0.6, 24.0, 1.0],
	"lourd": [230.0, 1.0, false, 0.3, 24.0, 1.0],
	"leger": [4.0, 1.0, false, 0.3, 24.0, 1.0],
}
const NIGHTS_FIRST: Array[String] = ["sursaut", "arbre", "gite"]
const WORLD_LINES := [
	[
		"const Voices := preload(",
		'const RainCover := preload("res://audio/ambience/rain_cover.gd")\nconst Voices := preload('
	],
	[
		"var fly_rate := 1.0",
		(
			"var fly_rate := 1.0\nvar breath_pitch := 1.0\nvar rain_on_steps := false\n"
			+ "var lull_share := 1.0"
		)
	],
	["= fit * (1.0 + 0.22 * _cold)", "= fit * breath_pitch * (1.0 + 0.22 * _cold)"],
	[
		"var _breath_inward := true",
		"""var _breath_inward := true
## Part de l'inspiration rendue à la pause d'après l'expiration (s).
var _breath_spare := 0.0
var _gasping := false"""
	],
	[
		"func _heft_pitch(mass_kg: float)",
		"""## Frappé : le cycle est coupé, une inspiration part aussitôt, déjà lancée et sans retrait.
func gasp() -> void:
	_breath_left = 0.0
	_breath_inward = true
	_gasping = true


func _heft_pitch(mass_kg: float)"""
	],
	[
		"- (3.0 if _breath_inward else 0.0)",
		"- (3.0 if _breath_inward and not _gasping else 0.0)",
	],
	[
		"""	player.play()
	_breather = player
	_breath_left = slot * randf_range(0.9, 1.12)
""",
		"""	var from := 0.12 if _gasping else 0.0
	_gasping = false
	player.play(from)
	_breather = player
	slot *= randf_range(0.9, 1.12)
	_breath_left = slot
	if _breath_inward:
		# Poumons pleins, on n'attend pas : la longue pause vient après l'expiration.
		var lasts := (stream.get_length() - from) / player.pitch_scale
		_breath_left = minf(slot, lasts + randf_range(0.1, 0.15))
		_breath_spare = slot - _breath_left
	else:
		_breath_left += _breath_spare
"""
	],
	[
		"	var law := step_law(mass_kg)\n	var pitch := law[0]",
		"""	var law := step_law(mass_kg)
	if rain_on_steps:
		soft += RainCover.cover(_rain, 0.0, 1.0, RainCover.OWN).x
	var pitch := law[0]"""
	],
	["(NIGHT_DB[layer] + _lull)", "(NIGHT_DB[layer] + _lull * lull_share)"],
	['(float(NIGHT_DB["leaves"]) + _lull)', '(float(NIGHT_DB["leaves"]) + _lull * lull_share)'],
	["MOVES, law[1] + soft, pitch)", "MOVES, minf(law[1] + soft, STEP_MAX_DB), pitch)"],
	["MOVES, law[2] + soft, pitch)", "MOVES, minf(law[2] + soft, STEP_MAX_DB), pitch)"],
	[
		"		_breath_inward = true\n		return",
		"		_breath_inward = true\n		_gasping = false\n		return"
	],
]
const HERD_LINES := [
	[
		"const Voices := preload(",
		'const RainCover := preload("res://audio/ambience/rain_cover.gd")\nconst Voices := preload('
	],
	[
		'if _weigh(step, levels(step["mass"], step["effort"], away)) >= HUSH_DB:',
		'if _weigh(step, _heard(step["mass"], step["effort"], away)) >= HUSH_DB:'
	],
	[
		"static func _log10(value: float)",
		"""## `levels`, sous la pluie du moment.
func _heard(mass_kg: float, effort: float, metres: float) -> Vector2:
	var reach := reach_of(mass_kg)
	var rain: float = _ambience._rain
	return levels(mass_kg, effort, metres) + Vector2(
		RainCover.cover(rain, metres, reach.x, RainCover.SCUFF).x,
		RainCover.cover(rain, metres, reach.y, RainCover.THUD).x
	)


static func _log10(value: float)"""
	],
	[
		'	slot["filter"].cutoff_hz = top * pow(minf(FAR_HZ / top, 1.0), far)',
		"""	var wet := RainCover.cover(_ambience._rain, away, float(slot["reach"]), RainCover.SCUFF).y
	slot["filter"].cutoff_hz = top * pow(minf(FAR_HZ / top, 1.0), far) * wet"""
	],
]
## Le corps qui se couche : 98 % de son énergie tenait sous 250 Hz (deux coups de tambour). Le même
## poids en deux temps, porté par du bruit large. L'inspiration : plus claire que l'expiration.
const VOICE_LINES := [
	[
		"""		c.noise(hit[0], 0.5, 145.0, _pluck(0.04, 0.1, 0.8 * hit[1]), 0.4)
		c.ping(hit[0], c.rng.randf_range(96.0, 116.0), 0.07, 0.25 * hit[1], 0.0, -0.15, 0.025)
		c.ping(hit[0], c.rng.randf_range(160.0, 190.0), 0.045, 0.14 * hit[1], 0.0, 0.0, 0.018)
		c.noise(hit[0], 0.2, 260.0, _pluck(0.02, 0.04, 0.2 * hit[1]), 0.2)""",
		"""		var give := c.wander(0.5, 0.03, 0.5, 1.0)
		var weight := _pluck(0.03, 0.08, 0.7 * hit[1])
		var press := func(t: float) -> float: return weight.call(t) * give.call(t)
		c.noise(hit[0], 0.5, c.rng.randf_range(300.0, 400.0), press, 0.0)
		var skin := _pluck(0.02, 0.05, 0.9 * hit[1])
		c.noise(hit[0], 0.3, c.rng.randf_range(420.0, 620.0), skin, 0.1, true)"""
	],
	[
		"""		return smoothstep(0.0, 0.45, t) * (1.0 - smoothstep(0.52, 0.73, t))
	_breathe(c, 0.75, c.rng.randf_range(430.0, 520.0), c.rng.randf_range(780.0, 920.0), envelope)
	_soften(c, 2600.0)""",
		"""		return smoothstep(0.0, 0.36, t) * (1.0 - smoothstep(0.42, 0.73, t))
	_breathe(c, 0.75, c.rng.randf_range(870.0, 1030.0), c.rng.randf_range(1380.0, 1610.0), envelope)
	_soften(c, 4800.0)"""
	],
]
const AWAKE_S := 3.0
const AFTER_S := 5.0

## Les scripts branchés : personne d'autre ne les garde.
static var _held: Array[GDScript] = []

var _options := {"mode": "nuit", "out": "user://dehors", "seed": "1", "only": ""}
var _tape: Tape
var _sound: Node
var _sleeper: Node
var _breather := 0
var _bodies := {"night": 1.0}


## L'enregistreur de `levels_proof.gd`, qu'on ne peut charger sans la DLL : le jeu
## attend, à chaque image, que le son en soit au même point.
class Tape:
	extends RefCounted

	var marks: Array = []
	## Secondes de retard rattrapées en décalant l'horloge (chargements) ; 0 pour une prise saine.
	var slipped := 0.0
	var _record := AudioEffectRecord.new()
	var _clock := AudioEffectCapture.new()
	var _rate := AudioServer.get_mix_rate()
	var _heard := 0
	var _due := 0.0
	var _began := 0.0

	func _init() -> void:
		_clock.buffer_length = 4.0
		AudioServer.add_bus_effect(0, _record)
		AudioServer.add_bus_effect(0, _clock)

	## À appeler une fois par image.
	func pace() -> void:
		_due += _rate / 60.0
		while _clock.get_pushed_frames() < _due:
			OS.delay_usec(400)
		_heard = _clock.get_pushed_frames()
		_clock.clear_buffer()
		var late := (_heard - _due) / _rate
		if late > 0.25:
			slipped += late
			_due = _heard

	func start() -> void:
		marks = []
		slipped = 0.0
		_began = _due
		_record.set_recording_active(true)

	func mark(what: String) -> void:
		marks.append([snappedf((_due - _began) / _rate, 0.001), what])

	func stop(path: String) -> void:
		mark("end")
		_record.set_recording_active(false)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var error := _record.get_recording().save_to_wav(path + ".wav")
		var file := FileAccess.open(path + ".json", FileAccess.WRITE)
		file.store_string(JSON.stringify(marks))
		print(
			(
				"TAPE: %s %s, décalage %.2f s, à %.0f s"
				% [error_string(error), path.get_file(), slipped, Time.get_ticks_msec() / 1000.0]
			)
		)


func _initialize() -> void:
	_run.call_deferred()


func _process(delta: float) -> bool:
	if _sound != null:
		_sound.follow(delta, 0.0, _bodies)
		var now: Variant = _sound.ambience()._breather
		if _tape != null and is_instance_valid(now) and now.get_instance_id() != _breather:
			_breather = now.get_instance_id()
			_tape.mark("souffle")
	if _tape != null:
		_tape.pace()
	return false


func _run() -> void:
	for argument in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(_options["out"])
	Buses.ensure()
	var wired := _wire()
	match _options["mode"]:
		"bits":
			_bits()
		"fonds":
			await _floors()
		"sourdine":
			await _open(true)
			await _muffled()
		"souffle":
			await _open(true)
			await _breaths()
		"bruits":
			await _open(true)
			_stirs()
		"fins":
			await _open(true)
			await _ends()
		"pluie":
			_law()
			await _open()
			await _rain()
		"mesures":
			_law()
			await _open(true)
			await _muffled()
			await _rain()
		_:
			await _open(true)
			if _options["only"] == "":
				await _muffled()
			await _nights()
	print("NIGHT-RAIN: %s, branchement %s" % [_options["mode"], "posé" if wired else "ABSENT"])
	if _sleeper != null:
		_sleeper.free()
	if _sound != null:
		_sound.queue_free()
		_sound = null
		await process_frame
	quit()


func _wants(name: String) -> bool:
	return _options["only"] == "" or name in _options["only"].split(",")


## Les lignes de `BRANCHEMENT.md`, posées en mémoire. Faux si une ligne d'accroche a changé.
func _wire() -> bool:
	return _patch(VOICES, VOICE_LINES) and _patch(WORLD, WORLD_LINES) and _patch(HERD, HERD_LINES)


static func _patch(path: String, lines: Array) -> bool:
	var source := FileAccess.get_file_as_string(path)
	for pair: Array in lines:
		if source.count(pair[0]) != 1:
			print("NIGHT-RAIN: accroche introuvable dans %s : %s" % [path, pair[0]])
			return false
		source = source.replace(pair[0], pair[1])
	var script := GDScript.new()
	script.source_code = source
	script.take_over_path(path)
	_held.append(script)
	return script.reload() == OK


func _bits() -> void:
	for family: String in BITS:
		for i: int in BITS[family]:
			var name := "%s_%d" % [family, i]
			load(VOICES).render(name).save_to_wav("%s/%s.wav" % [_options["out"], name])
	load(VOICES).render("thud").save_to_wav("%s/thud.wav" % _options["out"])


func _law() -> void:
	for i in 3:
		var stream: AudioStreamWAV = load(VOICES).render("lie_down_%d" % i)
		stream.save_to_wav("%s/coucher_%d.wav" % [_options["out"], i])
	var world: GDScript = load(WORLD)
	var herd: GDScript = load(HERD)
	var law := {"half": Cover.HALF, "own": {}, "beast": {}, "breath": {}}
	for mass in MASSES:
		var own: PackedFloat64Array = world.step_law(mass)
		law["breath"][mass] = 60.0 * load(NIGHT).rest_rate(mass)
		law["own"][mass] = {"law": [own[0], own[1], own[2] if is_finite(own[2]) else -200.0]}
		for rain: String in RAINS:
			var c := Cover.cover(RAINS[rain], 0.0, 1.0, Cover.OWN)
			law["own"][mass][rain] = [c.x, c.y]
		var reach: Vector2 = herd.reach_of(mass)
		var rows := []
		for metres in METRES:
			var loud: Vector2 = herd.levels(mass, 0.6, metres)
			var same := Cover.fall_db(metres, reach.x, herd.SCUFF_FALL_DB)
			if not is_equal_approx(same, herd.fall_db(metres, reach.x, herd.SCUFF_FALL_DB)):
				print("NIGHT-RAIN: FAIL la loi de distance a changé dans herd_steps.gd")
			var row := {"m": metres, "scuff": loud.x, "thud": maxf(loud.y, -200.0)}
			for rain: String in RAINS:
				var a := Cover.cover(RAINS[rain], metres, reach.x, Cover.SCUFF)
				var b := Cover.cover(RAINS[rain], metres, reach.y, Cover.THUD)
				row[rain] = [a.x, a.y, b.x, b.y]
			rows.append(row)
		law["beast"][mass] = {"reach": [reach.x, reach.y], "rows": rows}
	var file := FileAccess.open("%s/loi.json" % _options["out"], FileAccess.WRITE)
	file.store_string(JSON.stringify(law, " "))


func _open(asleep := false) -> void:
	seed(int(_options["seed"]))
	_sound = load(OPEN).new()
	_sound.weather_heard = true
	root.add_child(_sound)
	_sound.setup(null, 1)
	_sound.ambience().rain_on_steps = true
	# Les morsures se placent depuis la caméra.
	root.add_child(Camera3D.new())
	if asleep:
		_sleeper = load(NIGHT).new()
		root.add_child(_sleeper)
		_sleeper.setup(_sound.ambience(), int(_options["seed"]))
	_place("foret")
	var from := Time.get_ticks_msec()
	while not (_sound.is_ready() and (_sleeper == null or _sleeper.is_ready())):
		if Time.get_ticks_msec() - from > 80000:
			print("NIGHT-RAIN: banque incomplète, relancer")
			quit(1)
			return
		OS.delay_msec(20)
		await process_frame
	print("NIGHT-RAIN: banque prête en %d ms" % (Time.get_ticks_msec() - from))
	_sound.ambience().set_wind_level(WIND)
	_tape = Tape.new()


func _place(place: String) -> void:
	var spec: Array = PLACES[place]
	var shares := PackedFloat32Array()
	shares.resize(12)
	for biome: int in spec[0]:
		shares[biome] = spec[0][biome]
	_sound.hear({"biomes": shares, "sea": INF, "river": INF, "altitude": 100.0, "ridge": 0.3})
	_sound.trees(spec[1].x, spec[1].y, spec[1].z)


func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await process_frame


func _floors() -> void:
	_bodies = {"night": 0.0}
	await _open()
	_sound.ambience().animals = false
	for place: String in PLACES:
		_place(place)
		for rain: String in RAINS:
			_sound.ambience().set_rain_level(RAINS[rain])
			await _wait(5.0)
			_tape.start()
			await _wait(8.0)
			_tape.stop("%s/fond_%s_%s" % [_options["out"], place, rain])


## Un bruit blanc connu, sur le bus du monde.
func _white() -> AudioStreamPlayer:
	var data := PackedByteArray()
	data.resize(2 * 44100)
	for i in 44100:
		data.encode_s16(2 * i, randi_range(-32000, 32000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 44100
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = 44100
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"World"
	player.volume_db = -18.0
	root.add_child(player)
	return player


## Ce que le sommeil retire : un bruit blanc connu, posé sur le bus du monde, éveillé puis endormi.
## Le fond lui-même ne se compare pas : d'une prise à l'autre, il bouge de 12 dB.
func _muffled() -> void:
	var world: Node = _sound.ambience()
	world.animals = false
	var player := _white()
	await _wait(2.0)
	for state: Array in [["eveille", 0.0], ["nu", 0.0], ["arbre", 1.0], ["gite", 2.0]]:
		if state[0] != "eveille":
			var kept: Vector3 = _sleeper.muffle(0.3, minf(state[1], 1.0), state[1] > 1.0)
			_sleeper._apply_muffle(kept, 1.0, _sleeper.CALLS_DB)
		player.play()
		await _wait(0.5)
		_tape.start()
		await _wait(2.0)
		_tape.stop("%s/fond_%s" % [_options["out"], state[0]])
		player.stop()
		if state[0] in ["eveille", "arbre"]:
			# Le même appel lointain, au plus près et au plus fort.
			var kind: String = world.night_callers[0]
			_tape.start()
			world._sound_call(kind, 0, 0.0, world.CALLERS[kind][1])
			await _wait(2.0)
			_tape.stop("%s/appel_%s" % [_options["out"], state[0]])
	player.queue_free()
	_sleeper._clear_effects()
	world.animals = true


## Le souffle seul, monde muet : endormi à quatre masses, puis trois sursauts.
func _breaths() -> void:
	var world: Node = _sound.ambience()
	_sleeper.set_process(false)
	for bus: String in ["World", "WorldRiver"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), true)
	for mass in MASSES:
		var rate: float = _sleeper.rest_rate(mass) * _sleeper.ASLEEP
		world.set_breath(rate, 0.0, 0.0)
		world.breath_pitch = world._heft_pitch(mass)
		await _wait(1.0)
		_tape.start()
		world.set_breath(rate, _sleeper.DEPTH_OUT, 0.0)
		await _wait(2.6 / rate)
		_tape.stop("%s/souffle_%d" % [_options["out"], int(mass)])
	_sleeper.set_process(true)
	for i in 3:
		_sleeper.lie_down(18.0)
		_sleeper._time = 12.0
		for k in int(60.0 * (1.0 + 0.7 * i)):
			_sleeper.set_night(0.5, 0.0)
			await process_frame
		_tape.start()
		_sleeper.set_night(0.5, 0.0)
		await _wait(0.5)
		_tape.mark("sursaut")
		_sleeper.wake(true)
		await _wait(1.0)
		_tape.stop("%s/sursaut_%d" % [_options["out"], i])
		_sleeper.quiet()
	for bus: String in ["World", "WorldRiver"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), false)


## Des bruits proches par centaines, sans son ni attente : vraies règles, temps simulé. Combien
## tombent hors de la pause, combien font inspirer ou expirer deux fois de suite ?
func _stirs() -> void:
	var world: Node = _sound.ambience()
	for node: Node in [world, _sleeper]:
		node.set_process(false)
	var file := FileAccess.open("%s/bruits.txt" % _options["out"], FileAccess.WRITE)
	var count := [0, 0]
	var on_stir := func(_pan: float) -> void:
		count[0] += 1
		if is_instance_valid(world._breather) or not world._breath_inward:
			count[1] += 1
	_sleeper.stirred.connect(on_stir)
	for mass in MASSES:
		for cold: float in [0.0, 1.0]:
			count[0] = 0
			count[1] = 0
			var twice := 0
			var breaths := 0
			var last := &""
			var ends := 0.0
			_sleeper.lie_down(mass)
			_sleeper.set_night(0.5, cold)
			var now := 0.0
			while count[0] < 30 and now < 3000.0:
				now += 1.0 / 60.0
				_sleeper.set_night(0.5, cold)
				_sleeper._process(1.0 / 60.0)
				var before: Variant = world._breather
				var inward: bool = world._breath_inward
				world._update_breath(1.0 / 60.0)
				var after: Variant = world._breather
				if is_instance_valid(after) and not is_same(after, before):
					if is_instance_valid(before):
						before.free()
					var side := &"in" if inward else &"out"
					twice += int(side == last)
					last = side
					breaths += 1
					ends = now + after.stream.get_length() / after.pitch_scale
				elif is_instance_valid(after) and now >= ends:
					after.free()
				for child in _sleeper.get_children():
					child.free()
			var row := [int(mass), int(cold), count[0], count[1], breaths, twice]
			var line := "%d kg, froid %d : %d bruits, %d hors de la pause, %d souffles, %d doublés"
			file.store_line(line % row)
			_sleeper.quiet()
	_sleeper.stirred.disconnect(on_stir)


## Cesser de dormir : la touche relâchée, la mort, un appelant qui se tait, une morsure pendant un
## réveil calme (premier souffle compté après elle), un voyage ; puis le silence sous tension.
func _ends() -> void:
	var world: Node = _sound.ambience()
	var file := FileAccess.open("%s/fins.txt" % _options["out"], FileAccess.WRITE)
	for end: String in ["touche", "perdu", "morsure", "mort", "gite", "voyage"]:
		var hushed := end in ["mort", "gite", "voyage"]
		_sleeper.lie_down(18.0, 1.0, end == "gite")
		_sleeper._time = 12.0
		_sleeper._next_near = 999.0
		_sleeper._apply_muffle(_sleeper.muffle(0.5, 1.0, end == "gite"), 1.0, _sleeper.CALLS_DB)
		for i in 90:
			_sleeper.set_night(0.5, 0.0)
			await process_frame
		var white: AudioStreamPlayer = _white() if hushed and end != "mort" else null
		if white != null:
			white.play()
		_tape.start()
		for i in 60:
			_sleeper.set_night(0.5, 0.0)
			await process_frame
		_tape.mark(end)
		if hushed:
			_sleeper.quiet()
		elif end != "perdu":
			_sleeper.wake()
		var since := 0.0
		var awake := -1.0
		var over := -1.0
		var breaths := 0
		var last: int = _breather
		var first := -1.0
		while since < (5.0 if hushed else 8.0):
			if end == "morsure" and is_equal_approx(snappedf(since, 0.001), 1.0):
				_tape.mark("morsure")
				_sleeper.wake(true)
				if first < 1.0:
					first = -1.0
			await process_frame
			since += 1.0 / 60.0
			if awake < 0.0 and _sleeper._state != _sleeper.State.ASLEEP:
				awake = since
			if _breather != last:
				last = _breather
				breaths += 1
				if first < 0.0:
					first = since
			if over < 0.0 and _sleeper._state == _sleeper.State.OFF:
				over = since
		_tape.stop("%s/fin_%s" % [_options["out"], end])
		if white != null:
			white.queue_free()
		var left := 0
		for bus: StringName in [_sleeper.AIR, _sleeper.RIVER]:
			left += _sleeper._effects(AudioServer.get_bus_index(bus), false).size()
		for index: int in _sleeper._call_buses():
			left += _sleeper._effects(index, false).size()
		var row := [end, awake, breaths, first, over, left, world.breath_pitch, world.lull_share]
		var line := "%s : sort du sommeil à %.2f s, %d souffles, le premier à %.2f s, "
		line += "éteint à %.2f s, %d effets restants, hauteur %.2f, accalmies %.1f"
		file.store_line(line % row)
	for tension: float in [0.0, 0.2, 0.5, 1.0]:
		world.set_tension(tension)
		var row := [tension, _sleeper._alive("life_rustle"), world.LIFE_TENSE]
		file.store_line("tension %.1f : bruits proches permis %s (seuil %.1f)" % row)
	world.set_tension(0.0)


func _nights() -> void:
	_sleeper.stirred.connect(func(pan: float) -> void: _tape.mark("bruit %.2f" % pan))
	for name: String in NIGHTS:
		if not (_wants(name) if _options["only"] != "" else name in NIGHTS_FIRST):
			continue
		seed(int(_options["seed"]))
		var spec: Array = NIGHTS[name]
		_bodies["night"] = 1.0
		await _wait(2.0)
		_tape.start()
		await _wait(AWAKE_S)
		_tape.mark("couche")
		_sleeper.lie_down(spec[0], spec[1], spec[2])
		var world: Node = _sound.ambience()
		if _options.has("lull"):
			world.lull_share = float(_options["lull"])
		# Une accalmie dans chaque nuit, au même moment.
		world._lull_due = 4.5
		var lulled := false
		var whole := float(spec[4]) * 60.0
		for i in int(whole * float(spec[5])):
			var night := i / whole
			_sleeper.set_night(night, spec[3] * smoothstep(0.1, 1.0, night))
			_bodies["night"] = 1.0 - smoothstep(0.75, 1.0, night)
			if lulled != (world._lull <= world.LULL_DB):
				lulled = not lulled
				_tape.mark("accalmie" if lulled else "reprise")
			await process_frame
		_tape.mark("sursaut" if spec[5] < 1.0 else "aube")
		if spec[5] < 1.0 and "bites" in _sound:
			# Le vrai coup de dents, d'une bête de 60 kg.
			var bites: Node = _sound.bites
			bites.bite(&"wounded", 7, bites.PLAYER, 60.0, spec[0], Vector3(0.4, 0.4, -0.5), 0.8)
		_sleeper.wake(spec[5] < 1.0)
		await _wait(AFTER_S)
		_tape.stop("%s/nuit_%s" % [_options["out"], name])


## Nos pas, puis ceux d'une bête à trois distances, au sec, sous la bruine et sous l'averse.
func _rain() -> void:
	_place("prairie")
	var world: Node = _sound.ambience()
	world.animals = false
	_bodies = {"night": 0.0}
	var steps: Node = load(HERD).new()
	root.add_child(steps)
	steps.setup(world, func(_at: Vector3) -> String: return "herbe")
	# Une rafale couvrirait les pas au sec.
	world._gust = 1.0
	world._gust_goal = 1.0
	world._gust_left = 9999.0
	var ear := Transform3D.IDENTITY
	for rain: String in RAINS:
		world.set_rain_level(RAINS[rain])
		await _wait(4.0)
		_tape.start()
		var place := 0
		# Au sec, la houle des feuilles couvre un passage sur deux : quatre tours, on garde le calme.
		var rounds: Array = [0.0, 5.0, 15.0, 40.0]
		if rain == "sec":
			rounds = [0.0, 5.0, 0.0, 5.0, 0.0, 5.0, 15.0, 0.0, 5.0, 40.0]
		for metres: float in rounds:
			_tape.mark("nous" if metres == 0.0 else "bete %d m" % int(metres))
			for i in 4:
				place += 1
				if metres == 0.0:
					# Le garde-fou des pas compte en temps réel, plus rapide que le jeu ici.
					world._step_at = -1000
					world._step_times.clear()
					world.footstep("herbe", 18.0, 1.5, -1, Vector3(place, 0.0, 0.0))
				else:
					steps.contact(1, Vector3(metres, 0.0, place * 0.1), 60.0, 0.6)
				for k in 24:
					steps.follow(1.0 / 60.0, ear)
					await process_frame
		_tape.stop("%s/pluie_%s" % [_options["out"], rain])
	steps.queue_free()
