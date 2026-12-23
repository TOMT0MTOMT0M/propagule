extends SceneTree
## Gestes de la rive dans le mélange complet, en mode film (le son est mixé au pas fixe, la charge
## de la machine ne compte pas). Chaîne du jeu entière : bus, filtres, limiteurs, niveaux.
##   godot --path godot --resolution 160x90 --write-movie <x.avi> --fixed-fps 60 \
##     -s res://audio/ambience/moves_mix_proof.gd -- --marks=<x.json> --mode=<measure|extract>
## Puis `moves_mix_measure.py` (voir `docs/son/mixage-et-bus.md`).
## `world_ambience.gd` borne les répétitions en temps réel : chaque geste est précédé d'une
## attente réelle (`OS.delay_msec`), qui n'ajoute rien au film.

const Buses := preload("res://audio/sound_buses.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const Voice := preload("res://audio/voice/creature_voice.gd")
const VoiceBody := preload("res://audio/voice/voice_body.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const Mix := preload("res://audio/mix_proof.gd")

const FPS := 60
const MASSES: Array[float] = [5.0, 20.0, 60.0]
const TRIGGERS := 6
## nom : [vent, pluie, nuit]
const BEDS := {
	"calme": [0.1, 0.0, 0.0],
	"vent_fort": [0.75, 0.0, 0.0],
	"averse": [0.75, 1.0, 0.0],
	"nuit": [0.1, 0.0, 1.0],
}

var _marks: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var options := {"mode": "measure", "marks": "user://marks.json"}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	Buses.ensure()
	seed(36)
	if options["mode"] == "extract":
		await _extract()
	else:
		await _measure()
	var file := FileAccess.open(options["marks"], FileAccess.WRITE)
	file.store_string(JSON.stringify(_marks, " "))
	file.close()
	print("MOVESMIX: %d marks -> %s" % [_marks.size(), options["marks"]])
	quit()


func _measure() -> void:
	# Fond muet : ni boucles ni vie, les gestes seuls. Coupé avant le calcul de la banque, sinon
	# le vent démarre pendant l'attente.
	var world: Node = World.instantiate()
	root.add_child(world)
	world.set_process(false)
	while not world.is_bank_ready():
		await process_frame
	for mass in MASSES:
		for surface: String in ["herbe", "boue", "pierre", "galets"]:
			await _gesture(world, "step_%s" % surface, mass, "footstep", [surface, mass])
		for force: float in [0.4, 1.0]:
			await _gesture(world, "dig_%.1f" % force, mass, "dig", [force, mass])
		await _gesture(world, "unearth", mass, "unearth", [mass])
		for speed: float in [1.0, 2.0, 4.0]:
			await _gesture(world, "bump_%.0f" % speed, mass, "bump", [speed, &"pierre", mass])
		for speed: float in [0.5, 2.5]:
			await _scrape(world, speed, mass)
	for distance: float in [2.0, 5.0, 10.0]:
		for size: float in [0.5, 0.25]:
			var name := "scurry_%.0fm_%d" % [distance, roundi(size * 100.0)]
			await _gesture(world, name, 0.0, "scurry", [distance, 0.0, size])
	world.queue_free()
	await _frames(1.0)
	var voice := await _voice()
	for i in TRIGGERS:
		var from := Engine.get_process_frames()
		voice.play()
		await _frames(2.5)
		_mark("cry", 0.0, "cry", from)
	voice.queue_free()
	for bed: String in BEDS:
		var spec: Array = BEDS[bed]
		var ground := await _world()
		seed(hash(bed))
		ground.set_water_distance(25.0)
		ground.set_wind_level(spec[0])
		ground.set_rain_level(spec[1])
		ground.set_night(spec[2])
		# Ni faune, ni vie proche, ni détails, ni accalmie tirée au sort.
		ground.animals = false
		for held: String in ["_next_life", "_next_fly", "_next_ice", "_lull_due", "_lull_left"]:
			ground.set(held, 1.0e9)
		ground.set("_lull", 0.0)
		await _frames(12.0)
		var from := Engine.get_process_frames()
		await _frames(40.0)
		_mark(bed, 0.0, "bed", from)
		ground.queue_free()
		await _frames(1.0)


func _extract() -> void:
	var game := Mix.Game.new()
	game._shore = Mix.Shore.new()
	game.add_child(game._shore)
	game._shore.add_child(game._shore.player)
	root.add_child(game)
	var conductor := Conductor.new(game)
	root.add_child(conductor)
	var world := await _world()
	world.set_water_distance(25.0)
	world.set_wind_level(0.1)
	while not conductor._bank.is_complete():
		await process_frame
	await _frames(8.0)
	var mass := 18.4
	var plan := []
	for i in 12:
		plan.append([0.5 + i * 0.42, "footstep", ["herbe", mass]])
	for i in 10:
		plan.append([6.0 + i * 0.42, "footstep", ["galets", mass]])
	plan.append([10.8, "scurry", [2.5, -0.6, 0.5]])
	plan.append([12.4, "scurry", [4.0, 0.5, 0.25]])
	for i in 6:
		plan.append([14.0 + i * 0.35, "dig", [0.4 + 0.12 * i, mass]])
	plan.append([16.4, "unearth", [mass]])
	for i in 5:
		plan.append([17.8 + i * 0.55, "chew", [&"tendre", mass]])
	plan.append([21.8, "bump", [2.5, &"pierre", mass]])
	for i in 18:
		plan.append([22.1 + i * 0.15, "scrape", [1.0, &"pierre", mass]])
	for i in 6:
		plan.append([25.2 + i * 0.42, "footstep", ["pierre", mass]])
	var from := Engine.get_process_frames()
	for step: Array in plan:
		while Engine.get_process_frames() - from < int(step[0] * FPS):
			await process_frame
		OS.delay_msec(210 if step[1] == "scurry" else 175)
		if step[1] == "scurry":
			OS.delay_msec(150)
		world.callv(step[1], step[2])
	while Engine.get_process_frames() - from < 28 * FPS:
		await process_frame
	_mark("extract", mass, "extract", from)


func _world() -> Node:
	var world: Node = World.instantiate()
	root.add_child(world)
	while not world.is_bank_ready():
		await process_frame
	return world


func _voice() -> Node:
	var voice: Node = Voice.new()
	root.add_child(voice)
	voice.setup(VoiceBody.make({"mass_kg": 20.0, "label": "preuve"}))
	voice.volume_db = -6.0
	voice.bus = Buses.VOICE
	voice.cry("alert")
	while voice.stream == null:
		await process_frame
	voice.stop()
	await _frames(1.0)
	return voice


func _gesture(world: Node, name: String, mass: float, method: String, args: Array) -> void:
	# Mêmes tirages d'une passe à l'autre : variantes, niveau et hauteur de chaque coup.
	seed(hash("%s %d" % [name, mass]))
	for i in TRIGGERS:
		OS.delay_msec(360)
		var from := Engine.get_process_frames()
		world.callv(method, args)
		await _frames(1.2)
		_mark(name, mass, "gesture", from)


## Glisse d'une seconde, un grain à la cadence que le jeu obtiendrait en appelant à chaque image.
func _scrape(world: Node, speed: float, mass: float) -> void:
	var x := clampf(inverse_lerp(world.SCRAPE_MIN, world.SCRAPE_FULL, speed), 0.0, 1.0)
	var every: float = lerpf(world.SCRAPE_EVERY.x, world.SCRAPE_EVERY.y, x)
	seed(hash("scrape %.1f %d" % [speed, mass]))
	for i in TRIGGERS:
		var from := Engine.get_process_frames()
		for grain in int(1.0 / every):
			OS.delay_msec(int(every * 1000.0) + 5)
			world.scrape(speed, &"pierre", mass)
			await _frames(every)
		await _frames(0.6)
		_mark("scrape_%.1f" % speed, mass, "gesture", from)


func _mark(name: String, mass: float, kind: String, from: int) -> void:
	_marks.append(
		{"name": name, "mass": mass, "kind": kind, "from": from, "to": Engine.get_process_frames()}
	)


func _frames(seconds: float) -> void:
	for i in roundi(seconds * FPS):
		await process_frame
