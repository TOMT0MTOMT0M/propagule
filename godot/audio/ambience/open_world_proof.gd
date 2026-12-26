extends SceneTree
## Preuves du son du monde ouvert (spec 024). Puis `open_world_measure.py`.
##   godot --headless --path godot -s res://audio/ambience/open_world_proof.gd -- \
##     --mode=export --out=<dossier>                  les recettes nues, une par WAV
##   godot --path godot --resolution 160x90 --write-movie <x.avi> --fixed-fps 60 \
##     -s res://audio/ambience/open_world_proof.gd -- --mode=<tour|long> --marks=<x.json>
##                                                    le mélange complet, en mode film
##   … -- --mode=cri [--noduck] --marks=<x.json>      la musique sous les cris d'un troupeau, avec
##                                                    la courbe des bus dans le JSON
## `--places=<x.json>` : de vraies places (`{"nom": {…heard, "trees": [a, l, d]}}`) à la place des
## dictionnaires écrits ici.
## `--mode=long --game` : la liste de sons du jeu, sans météo ni rivières, avec des repas. Le mode
## long finit par « MISSED » : les sons demandés sans être prêts ; hors de toute liste, un défaut.
## `world_ambience` borne les pas en temps réel : chacun est précédé d'une attente réelle.

const Buses := preload("res://audio/sound_buses.gd")
const OpenSound := preload("res://audio/ambience/open_world_sound.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const HerdVoices := preload("res://audio/voice/herd_voices.gd")
const MixProof := preload("res://audio/mix_proof.gd")
## Les cris joués : [instant (s), appel, distance (m)].
const CRIES := [
	[6.0, "contact", 8.0],
	[10.0, "alert", 110.0],
	[14.0, "alert", 10.0],
	[14.7, "flight", 11.0],
	[15.1, "flight", 12.0],
	[15.6, "flight", 9.0],
	[24.0, "flight", 38.0],
]

const FPS := 60
const WIND := 0.45
const SURFACES: Array[String] = [
	"herbe",
	"litiere",
	"cailloutis",
	"boue",
	"neige",
	"pierre",
	"galets",
	"sable",
	"mousse",
	"cendre",
	"vase",
	"eau",
]
## nom : [parts {rang du biome: part}, arbres (aiguilles, larges, dures), le reste de `heard`]
const PLACES := {
	"foret_temperee": [{3: 0.9, 5: 0.1}, Vector3(0.05, 0.9, 0.0), {}],
	"taiga": [{2: 0.9, 1: 0.1}, Vector3(0.9, 0.1, 0.0), {}],
	"maquis": [{6: 0.9, 10: 0.1}, Vector3(0.1, 0.0, 0.85), {}],
	"prairie": [{5: 1.0}, Vector3(0.0, 0.04, 0.0), {}],
	"desert": [{8: 1.0}, Vector3(0.01, 0.0, 0.0), {}],
	"cote": [{10: 0.8, 5: 0.2}, Vector3.ZERO, {"sea": 25.0, "sea_way": Vector2(0.0, 1.0)}],
	"montagne": [{1: 0.7, 0: 0.3}, Vector3.ZERO, {"altitude": 2100.0, "ridge": 0.9}],
}

var _options := {"mode": "tour", "marks": "user://marks.json", "out": "user://ouvert"}
var _sound: Node
var _marks: Array = []
var _places := {}
var _body := {
	"speed": 0.0,
	"sliding": false,
	"slide_speed": 0.0,
	"matter": &"herbe",
	"mass": 20.0,
	"night": 0.0
}
var _peak_players := 0
var _walked := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	seed(int(_options.get("seed", "24")))
	if _options["mode"] == "export":
		_export()
		quit()
		return
	Buses.ensure()
	_load_places()
	await _fresh()
	if _options["mode"] == "cri":
		await _cry()
	elif _options["mode"] == "long":
		await _long(float(_options.get("minutes", "20")))
	else:
		await _tour()
	var file := FileAccess.open(_options["marks"], FileAccess.WRITE)
	file.store_string(JSON.stringify(_marks, " "))
	file.close()
	print(
		(
			"OPENSOUND: %d marks, %d players at most -> %s"
			% [_marks.size(), _peak_players, _options["marks"]]
		)
	)
	_sound.queue_free()
	await process_frame
	quit()


func _export() -> void:
	DirAccess.make_dir_recursive_absolute(_options["out"])
	var names: Array[String] = []
	for layer: String in OpenSound.GAIN:
		names.append("ouvert-" + layer.replace("_", "-"))
	for pair: Array in [
		["vague", OpenSound.WAVES],
		["ressac", OpenSound.SURFS],
		["caillou", 4],
		["litiere", 4],
		["cailloutis", 4]
	]:
		for i in pair[1]:
			names.append("ouvert-%s_%d" % [pair[0], i])
	for name in names:
		var from := Time.get_ticks_msec()
		var stream := Voices.render(name)
		stream.save_to_wav("%s/%s.wav" % [_options["out"], name])
		print(
			"RENDER %s %.2f s en %d ms" % [name, stream.get_length(), Time.get_ticks_msec() - from]
		)
	print("OPENSOUND: %d recipes" % names.size())


func _load_places() -> void:
	for name: String in PLACES:
		var spec: Array = PLACES[name]
		var shares := PackedFloat32Array()
		shares.resize(12)
		for biome: int in spec[0]:
			shares[biome] = spec[0][biome]
		var around := {
			"biomes": shares,
			"sea": INF,
			"sea_way": Vector2.ZERO,
			"river": INF,
			"river_way": Vector2.ZERO,
			"river_flow": 0.0,
			"altitude": 100.0,
			"ridge": 0.3,
		}
		around.merge(spec[2], true)
		_places[name] = {"heard": around, "trees": spec[1]}
	if not _options.has("places"):
		return
	var found: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_options["places"]))
	for name: String in found:
		if not _places.has(name):
			continue
		var real: Dictionary = found[name]
		var around: Dictionary = _places[name].heard
		for key: String in real:
			match key:
				"biomes":
					around[key] = PackedFloat32Array(real[key])
				"sea", "river":
					around[key] = INF if real[key] == null else float(real[key])
				"sea_way", "river_way":
					around[key] = Vector2(real[key][0], real[key][1])
				"trees":
					_places[name].trees = Vector3(real[key][0], real[key][1], real[key][2])
				_:
					around[key] = real[key]


## Un nœud neuf, sa banque prête : aucune couche du milieu précédent ne traîne.
func _fresh(wind := WIND) -> void:
	if _sound != null:
		_sound.queue_free()
		await process_frame
	_sound = OpenSound.new()
	root.add_child(_sound)
	# Les preuves règlent la pluie à la main et ouvrent les rivières : leurs sons sont à demander.
	_sound.weather_heard = not _options.has("game")
	_sound.rivers_shown = not _options.has("game")
	_sound.setup(null, 1)
	_sound.set_process(false)
	_sound.ambience().set_process(false)
	while not _sound.is_ready():
		OS.delay_msec(20)
		await process_frame
	_sound.ambience().set_wind_level(wind)


func _start() -> void:
	_sound.set_process(true)
	_sound.ambience().set_process(true)


func _at(name: String) -> void:
	_sound.hear(_places[name].heard)
	var trees: Vector3 = _places[name].trees
	_sound.trees(trees.x, trees.y, trees.z)


func _frames(seconds: float) -> void:
	for i in roundi(seconds * FPS):
		_sound.follow(1.0 / FPS, 0.0, _body)
		await process_frame
		_count()


func _count() -> void:
	var players := 0
	for node: Node in _sound.get_children() + _sound.ambience().get_children():
		players += int(node is AudioStreamPlayer)
	_peak_players = maxi(_peak_players, players)


func _mark(name: String, from: int, extra := {}) -> void:
	var mark := {
		"name": name, "from": from / float(FPS), "to": Engine.get_process_frames() / float(FPS)
	}
	mark.merge(extra)
	_marks.append(mark)
	print("TAKE %s %.1f..%.1f s" % [name, mark.from, mark.to])


func _tread(matter: StringName, mass: float, leg: int) -> void:
	OS.delay_msec(175)
	_walked += 0.4
	_sound.step(matter, mass, 1.0, leg, Vector3(_walked, 0.0, 0.0))


func _tour() -> void:
	for name: String in PLACES:
		await _fresh()
		_at(name)
		_start()
		var from := Engine.get_process_frames()
		await _frames(60.0 if name == "cote" else 25.0)
		_mark("milieu_" + name, from, {"goals": _sound.goals()})
	await _walk()
	await _steps()
	await _slides()
	await _rivers()


## Le monde ouvert n'a pas encore de musique : on lui prête le chef de la rive, de jour, pour
## montrer ce que l'effacement fera. Les voix sont celles des troupeaux, appelées à la main.
func _cry() -> void:
	_at("prairie")
	_sound.ambience().animals = false
	var game := MixProof.Game.new()
	game._shore = MixProof.Shore.new()
	game.add_child(game._shore)
	root.add_child(game)
	var conductor := Conductor.new(game)
	root.add_child(conductor)
	var herd := HerdVoices.new()
	root.add_child(herd)
	herd.setup(5)
	herd.species(1, {"seed": 11, "mass_g": 60000, "legs": 4, "habitat": "land"})
	while not (conductor._bank.is_complete() and herd.is_ready()):
		OS.delay_msec(20)
		await process_frame
	var orders: Array[Dictionary] = []
	var bodies := {}
	for i in CRIES.size():
		orders.append({"id": i, "group": i, "species": 1, "seed": i, "posture": 0})
		bodies[i] = Vector3(0.0, 0.0, -float(CRIES[i][2]))
	_start()
	var from := Engine.get_process_frames()
	var score := AudioServer.get_bus_index(&"Score")
	var world := AudioServer.get_bus_index(&"World")
	var curve: Array = []
	var next := 0
	for frame in 34 * FPS:
		var now := frame / float(FPS)
		if next < CRIES.size() and now >= CRIES[next][0]:
			herd._call(0.0, CRIES[next][1], next)
			next += 1
		# Sans les contacts tirés au sort : seuls les cris écrits sonnent.
		for group: Dictionary in herd._groups.values():
			group["contact_at"] = INF
		herd.follow(1.0 / FPS, orders, bodies, Transform3D.IDENTITY, 0.0)
		if _options.has("noduck"):
			Conductor.forget_calls()
		await _frames(1.0 / FPS)
		if frame % 6 == 0:
			curve.append(
				[
					snappedf(now, 0.1),
					snappedf(AudioServer.get_bus_volume_db(score), 0.01),
					snappedf(AudioServer.get_bus_volume_db(world), 0.01)
				]
			)
	_mark("musique_cri", from, {"curve": curve})
	herd.queue_free()
	conductor.queue_free()
	game.queue_free()


## Quarante secondes de marche : de la prairie au bois.
func _walk() -> void:
	await _fresh()
	_at("prairie")
	_start()
	var from := Engine.get_process_frames()
	var open: Vector3 = _places.prairie.trees
	var wood: Vector3 = _places.foret_temperee.trees
	for i in 100:
		var t := i * 0.4
		var into := smoothstep(12.0, 28.0, t)
		if i % 2 == 0:
			var trees := open.lerp(wood, into)
			_sound.trees(trees.x, trees.y, trees.z)
			_sound.hear(_places["foret_temperee" if into > 0.5 else "prairie"].heard)
		_tread(&"herbe", 20.0, i % 4)
		await _frames(0.4)
	_mark("marche_lisiere", from)


func _steps() -> void:
	await _fresh(0.05)
	_at("prairie")
	_sound.trees(0.0, 0.0, 0.0)
	_sound.ambience().animals = false
	_start()
	await _frames(1.0)
	for surface in SURFACES:
		var from := Engine.get_process_frames()
		for i in 6:
			_tread(StringName(surface), 20.0, i % 4)
			await _frames(0.45)
		await _frames(0.4)
		_mark("pas_" + surface, from)


func _slides() -> void:
	await _fresh(0.05)
	_at("prairie")
	_sound.trees(0.0, 0.0, 0.0)
	_sound.ambience().animals = false
	_start()
	await _frames(1.0)
	for matter: StringName in [&"boue", &"herbe", &"pierre", &"neige"]:
		var from := Engine.get_process_frames()
		for i in 240:
			_body.matter = matter
			_body.sliding = true
			_body.slide_speed = 6.0 * sin(PI * (i + 8) / 260.0)
			await _frames(1.0 / FPS)
		_body.sliding = false
		_body.slide_speed = 0.0
		var stopped := Engine.get_process_frames()
		await _frames(1.5)
		_mark("glisse_" + matter, from, {"stop": stopped / float(FPS)})


func _rivers() -> void:
	# Le filet est sous le plus faible débit de la graine 1 ; les deux autres sont ses vraies places.
	for spec: Array in [
		["filet", 120.0, 3.0], ["ruisseau", 308.0, 11.3], ["riviere", 12240.0, 11.3]
	]:
		await _fresh(0.1)
		var around: Dictionary = _places.prairie.heard.duplicate()
		around.merge(
			{"river": spec[2], "river_way": Vector2(1.0, 0.0), "river_flow": spec[1]}, true
		)
		_sound.hear(around)
		_sound.trees(0.0, 0.0, 0.0)
		_start()
		var from := Engine.get_process_frames()
		await _frames(12.0)
		_mark("riviere_" + spec[0], from)


## Plusieurs minutes (quatre passes de cinq font les vingt de la spec) : milieux, vent, nuit, pas,
## glissades, recentrages et voyages tirés au sort.
func _long(minutes: float) -> void:
	var game := _options.has("game")
	Bank.missed.clear()
	_start()
	var from := Engine.get_process_frames()
	var names: Array = PLACES.keys()
	var clock := 0.0
	var change := 0.0
	var shift := 60.0
	var travel := 200.0
	var slide := 0.0
	var next_slide := 15.0
	var leg := 0
	var travels := 0
	var moves := 0
	while clock < minutes * 60.0:
		if clock >= change:
			change = clock + randf_range(20.0, 60.0)
			var name: String = names[randi() % names.size()]
			var around: Dictionary = _places[name].heard.duplicate()
			if randf() < 0.3:
				around.merge(
					{
						"river": randf_range(2.0, 280.0),
						"river_way": Vector2.from_angle(randf() * TAU),
						"river_flow": randf_range(220.0, 22800.0)
					},
					true
				)
			_sound.hear(around)
			var trees: Vector3 = _places[name].trees
			_sound.trees(trees.x, trees.y, trees.z)
			if game:
				# Comme le jeu, qui n'a pas de météo : le vent ne bouge pas.
				_sound.ambience().set_wind_level(0.25)
				_meal()
			else:
				_sound.ambience().set_wind_level(randf())
				_sound.ambience().set_rain_level(randf() if randf() < 0.2 else 0.0)
				_sound.ambience().set_snow_level(1.0 if randf() < 0.1 else 0.0)
			_body.night = 1.0 if fmod(clock, 240.0) > 160.0 else 0.0
		if clock >= next_slide:
			next_slide = clock + randf_range(20.0, 50.0)
			slide = randf_range(1.0, 6.0)
			_body.matter = [&"herbe", &"boue", &"pierre", &"neige"][randi() % 4]
		slide -= 0.4
		_body.sliding = slide > 0.0
		_body.slide_speed = randf_range(1.0, 7.0) if _body.sliding else 0.0
		if clock >= shift:
			shift = clock + 60.0
			_sound.moved(Vector3(1536.0, 0.0, 0.0))
			moves += 1
		if clock >= travel:
			travel = clock + 240.0
			_sound.quiet()
			# Personne ne suit pendant le voyage.
			for i in FPS * 4:
				await process_frame
			travels += 1
			change = clock
		leg += 1
		_tread(&"herbe", randf_range(3.0, 120.0), leg % 4)
		await _frames(0.4)
		clock += 0.4
	_mark("long", from, {"travels": travels, "moves": moves})
	_sound.quiet()
	var still := Engine.get_process_frames()
	for i in FPS * 12:
		await process_frame
	_mark("fin", still)
	print(
		(
			"OPENSOUND: long run, %d travels, %d recentres, layers held at the end: %s"
			% [travels, moves, _sound._players.keys()]
		)
	)
	var strays := Bank.missed.keys().filter(
		func(sound: String) -> bool: return not Bank.missed[sound]
	)
	print("OPENSOUND: MISSED late %s, in no list %s" % [Bank.missed.keys(), strays])


## Les gestes du repas que `ShoreFeeding` appelle dans le monde ouvert.
func _meal() -> void:
	var ambience: Node = _sound.ambience()
	ambience.bite(&"tendre", 20.0)
	ambience.chew(&"tendre", 20.0)
	ambience.lap(20.0)
	ambience.swallow(20.0)
	ambience.drip_from_mouth(20.0)
	ambience.drink()
