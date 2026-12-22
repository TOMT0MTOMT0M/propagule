extends SceneTree
## Sans affichage : `godot --headless --path godot -s res://audio/ambience/ambience_proof.gd`
## Écrit chaque couche et les deux démonstrations en WAV dans `out/essaim/son-3/`.
## Avec `-- lot3` : seulement les sons de la rive (dans `out/studio/son/wav/`) et un tour de l'API.

const Voices := preload("res://audio/ambience/ambience_voices.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Soundtrack := preload("res://audio/ambience/opening_soundtrack.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")


class Clock:
	extends Node
	var time := 0.0

	func _process(delta: float) -> void:
		time += delta


var _recorder := AudioEffectRecord.new()
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().has("lot3"):
		await _shore_sounds()
		quit()
		return
	_folder = ProjectSettings.globalize_path("res://").path_join("../out/essaim/son-3")
	_folder = _folder.simplify_path()
	DirAccess.make_dir_recursive_absolute(_folder)
	Buses.ensure()
	AudioServer.add_bus_effect(AudioServer.get_bus_index(Buses.GAME), _recorder)
	await _opening()
	await _world()
	quit()


func _shore_sounds() -> void:
	_folder = ProjectSettings.globalize_path("res://").path_join("../out/studio/son/wav")
	_folder = _folder.simplify_path()
	DirAccess.make_dir_recursive_absolute(_folder)
	var names: Array = ["wing_glide", "underwater", "aurora", "thunder_0", "thunder_4", "thunder_5"]
	for surface: String in ["neige", "pierre"]:
		for i in 4:
			names.append("%s_%d" % [surface, i])
	var world := World.instantiate()
	for family: String in world.SHOTS:
		for i in world.SHOTS[family]:
			names.append("%s_%d" % [family, i])
	for name: String in names:
		var path := _folder.path_join(name + ".wav")
		print("AUDIO: %s %s" % [error_string(Voices.render(name).save_to_wav(path)), name])
	root.add_child(world)
	while not world.is_bank_ready():
		await process_frame
	world.set_rain_level(0.6)
	world.set_wind_level(0.9)
	world.set_snow_level(1.0)
	for surface: String in Voices.SURFACES:
		world.footstep(surface, 40.0)
	world.set_snow_wetness(1.0)
	world.footstep("neige", 40.0)
	world.snow_dig(0.5)
	world.snow_throw(1.0)
	world.wing(&"beat", 0.6)
	world.wing(&"snap", 1.0)
	world.set_glide(1.0)
	world.dive(true, 6.0)
	world.set_submerged(1.0)
	world.aurora(1.0)
	world.meteor()
	world.first_breath()
	world.first_breath()
	world.strike(100.0)
	await _wait(1.5)
	print("API: masking %.2f, submerged cutoff %.0f Hz" % [world.masking(), world._air.cutoff_hz])
	world.dive(false, 3.0)
	world.set_submerged(0.0)
	world.set_glide(0.0)
	await _wait(1.5)
	print("API: ok, loops %s" % [world._players.keys()])
	world.queue_free()
	await _wait(0.5)


func _layers(names: Array) -> void:
	for name: String in names:
		Voices.render(name).save_to_wav(_folder.path_join("couche-%s.wav" % name))


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _record(title: String) -> void:
	_recorder.set_recording_active(false)
	var path := _folder.path_join(title + ".wav")
	print("AUDIO: %s -> %s" % [error_string(_recorder.get_recording().save_to_wav(path)), path])


func _opening() -> void:
	var names: Array = Soundtrack.LAYERS.keys()
	for cue: Array in Soundtrack.CUES:
		names.append(cue[1])
	_layers(names)
	var host := Node.new()
	root.add_child(host)
	var clock := Clock.new()
	var track := Soundtrack.new()
	clock.add_child(track)
	host.add_child(clock)
	while not track._bank.is_complete():
		await process_frame
	await _wait(3.0)
	clock.time = 0.0
	_recorder.set_recording_active(true)
	await _wait(60.0)
	_record("demo-ouverture")
	host.queue_free()
	await _wait(0.5)


func _world() -> void:
	_layers(
		[
			"wind",
			"leaves",
			"river",
			"drizzle",
			"downpour",
			"snowfall",
			"thunder_0",
			"thunder_2",
			"bellwader_0",
			"sacgrunt_0",
			"raspwing_0",
			"clickmoth_0",
			"herbe_0",
			"boue_0",
			"neige_0",
			"pierre_0",
			"eau_0",
			"thud"
		]
	)
	var world := World.instantiate()
	root.add_child(world)
	while not world.is_bank_ready():
		await process_frame
	world.animals = false
	world.set_water_distance(14.0)
	await _wait(3.0)
	_recorder.set_recording_active(true)
	# 0 à 10 s : calme, faune, pas.
	_call_animal(world, "bellwader_0", -16.0)
	await _wait(2.5)
	for i in 4:
		world.footstep("herbe", 20.0)
		await _wait(0.45)
	_call_animal(world, "raspwing_0", -20.0)
	await _wait(2.0)
	for surface: String in ["boue", "pierre", "eau"]:
		world.footstep(surface, 120.0)
		await _wait(0.6)
	_call_animal(world, "clickmoth_0", -19.0)
	await _wait(1.9)
	# 10 à 20 s : pluie.
	world.set_water_distance(35.0)
	world.set_rain_level(0.55)
	world.set_wind_level(0.4)
	await _wait(10.0)
	# 20 à 30 s : orage.
	world.set_rain_level(1.0)
	world.set_wind_level(0.9)
	world.strike(400.0)
	await _wait(5.0)
	world.strike(1800.0)
	await _wait(5.0)
	# 30 à 40 s : neige.
	world.set_rain_level(0.0)
	world.set_wind_level(0.2)
	world.set_snow_level(1.0)
	world.set_water_distance(INF)
	await _wait(3.0)
	for i in 8:
		world.footstep("neige", 60.0)
		await _wait(0.65)
	await _wait(1.8)
	_record("demo-monde")
	world.queue_free()
	await _wait(0.5)


func _call_animal(world: Node, name: String, db: float) -> void:
	world.Mix.shot(world, world._bank.fetch(name), world.AIR, db)
