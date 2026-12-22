extends SceneTree
## Sans affichage : `godot --headless --path godot -s res://audio/ambience/ambience_proof.gd`
## Écrit chaque couche et les deux démonstrations en WAV dans `out/essaim/son-3/`.
## Avec `-- lot3` : seulement les sons de la rive (dans `out/studio/son/wav/`) et un tour de l'API.
## Avec `-- lot8` : pas, gestes, souffle et détails.
## Avec `-- lot6 [graine=N] [sans-scenes]` : faune à voix de corps, annonces, deux scènes situées.

const Voices := preload("res://audio/ambience/ambience_voices.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Soundtrack := preload("res://audio/ambience/opening_soundtrack.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const Bank := preload("res://audio/ambience/ambience_bank.gd")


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
	if OS.get_cmdline_user_args().has("lot6"):
		await _fauna_and_events()
		Bank.shutdown()
		quit()
		return
	if OS.get_cmdline_user_args().has("lot3"):
		await _shore_sounds()
		Bank.shutdown()
		quit()
		return
	if OS.get_cmdline_user_args().has("lot8"):
		await _body_sounds()
		Bank.shutdown()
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


## `-- lot8` : les gestes, le souffle et les détails, puis un tour de la nouvelle API.
func _body_sounds() -> void:
	_folder = ProjectSettings.globalize_path("res://").path_join("../out/studio/son/wav")
	_folder = _folder.simplify_path()
	DirAccess.make_dir_recursive_absolute(_folder)
	var world := World.instantiate()
	var names: Array = []
	for surface: String in ["herbe", "sable", "mousse", "cendre", "vase"]:
		for i in world.STEP_VARIANTS:
			names.append("%s_%d" % [surface, i])
	var shots: Array = world.SHOTS.keys()
	for family: String in shots.slice(shots.find("drink")):
		for i in world.SHOTS[family]:
			names.append("%s_%d" % [family, i])
	for name: String in names:
		var path := _folder.path_join(name + ".wav")
		print("AUDIO: %s %s" % [error_string(Voices.render(name).save_to_wav(path)), name])
	root.add_child(world)
	while not world.is_bank_ready():
		await process_frame
	for surface: String in Voices.SURFACES:
		world.footstep(surface, 40.0)
	world.footstep("inconnue", 40.0)
	world.drink()
	for kind: StringName in [&"tendre", &"dur", &"chair", &"autre"]:
		world.chew(kind)
	world.lie_down(45.0)
	world.shake(45.0)
	world.land(45.0, 4.0)
	world.brush(2.0)
	await _wait(1.5)
	await _breath_demo(world)
	await _details_tour(world)
	world.queue_free()
	await _wait(0.5)


## Repos de nuit, effort, puis froid : enregistré tel que le jeu le jouera.
func _breath_demo(world: Node) -> void:
	Buses.ensure()
	AudioServer.add_bus_effect(AudioServer.get_bus_index(Buses.GAME), _recorder)
	world.animals = false
	world.set_wind_level(0.0)
	world.set_night(1.0)
	await _wait(6.0)
	_recorder.set_recording_active(true)
	for phase: Array in [[0.25, 0.15, 0.0, 9.0], [1.1, 0.85, 0.0, 8.0], [0.6, 0.45, 1.0, 8.0]]:
		world.set_breath(phase[0], phase[1], phase[2])
		await _wait(phase[3])
	world.set_breath(0.25, 0.0, 0.0)
	await _wait(1.5)
	_record("demo-souffle")


## Force les trois détails automatiques et la nuit, et dit ce qui a joué.
func _details_tour(world: Node) -> void:
	world.animals = true
	world.set_night(0.0)
	await _wait(6.0)
	world.set_rain_level(0.8)
	await _wait(2.0)
	world.set_rain_level(0.0)
	await _wait(5.0)
	world._temperature = -12.0
	world.set_water_distance(8.0)
	world._next_ice = 0.0
	await _wait(0.5)
	world._temperature = 18.0
	world._next_fly = 0.0
	await _wait(0.5)
	print("API: details %s, soaked %.2f" % [world._last.keys(), world._soaked])
	world.set_night(1.0)
	await _wait(6.0)
	var wind: AudioStreamPlayer = world._players["wind"]
	print("API: night %.2f, wind pitch %.2f" % [world._night, wind.pitch_scale])
	world.set_night(0.0)
	world.set_tension(1.0)
	await _wait(3.0)
	print("API: tension %.2f, fond %.0f Hz" % [world._tension, world._bed.cutoff_hz])
	world.set_tension(0.0)


## `-- lot6` : chaque appel et chaque annonce en WAV, puis 30 s de soir et 30 s de nuit jouées
## par la vraie logique de placement.
func _fauna_and_events() -> void:
	_folder = ProjectSettings.globalize_path("res://").path_join("../out/studio/son/wav")
	_folder = _folder.simplify_path()
	DirAccess.make_dir_recursive_absolute(_folder)
	var game := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("graine="):
			game = argument.trim_prefix("graine=").to_int()
	var world := World.instantiate()
	world.set_fauna_seed(game)
	for kind: String in world.CALLERS:
		var species: int = world._species(kind)
		for i in world.CALL_VARIANTS:
			var name := Voices.fauna_name(kind, species, i)
			_export(Voices.render(name), "faune_%s_%d" % [kind, i])
		print("ESPECE: graine %d %s -> %d" % [game, kind, species])
	for event: StringName in world.EVENT_LOOPS:
		var name: String = world.EVENTS[event][0]
		_export(Voices.render(name), name)
	for i in world.ROCK_VARIANTS:
		_export(Voices.render("annonce_eboulis_%d" % i), "annonce_eboulis_%d" % i)
	if OS.get_cmdline_user_args().has("sans-scenes"):
		world.free()
		return
	seed(6200)
	root.add_child(world)
	await process_frame
	while not world.is_bank_ready() or not _extras_ready(world):
		await process_frame
	Buses.ensure()
	AudioServer.add_bus_effect(AudioServer.get_bus_index(Buses.GAME), _recorder)
	world._trace = true
	world.set_water_distance(20.0)
	world.set_wind_level(0.2)
	# Chaque espèce une fois, à des instants inégaux : plus dense qu'en jeu, pour les entendre.
	var dusk := [[1.0, "echassier"], [8.5, "siffleur"], [7.0, "sac"], [8.0, "stridulant"]]
	var night := [[1.5, "nocturne"], [9.0, "stridulant"], [11.5, "nocturne"]]
	await _scene(world, 0.25, dusk, "scene_soir_rive")
	await _scene(world, 1.0, night, "scene_nuit_rive")
	await _events_tour(world)
	world.queue_free()
	await _wait(0.5)


func _scene(world: Node, night: float, plan: Array, title: String) -> void:
	world.set_night(night)
	world._calls.clear()
	world._next_animal = 1000.0
	await _wait(6.0)
	print("SCENE: %s" % title)
	_recorder.set_recording_active(true)
	var spent := 0.0
	for step: Array in plan:
		await _wait(step[0])
		spent += step[0]
		var kinds: Array[String] = [step[1]]
		world._queue_call(kinds)
	await _wait(30.0 - spent)
	_record(title)


## Chaque annonce par l'API : elle monte, se lit dans le masquage, puis s'éteint.
func _events_tour(world: Node) -> void:
	world.set_night(0.0)
	world.announce(&"inconnu", 1.0)
	var clear: float = world.masking()
	for event: StringName in world.EVENTS:
		world.announce(event, 1.0)
	await _wait(5.0)
	print(
		(
			"API: masking %.2f -> %.2f, loops %s"
			% [clear, world.masking(), world._event_players.keys()]
		)
	)
	print("API: cutoff air %.0f Hz, crue %.0f Hz" % [world._air.cutoff_hz, world._flood.cutoff_hz])
	for event: StringName in world.EVENTS:
		world.announce(event, 0.0)
	await _wait(8.0)
	print("API: eteint, masking %.2f, loops %s" % [world.masking(), world._event_players.keys()])


func _extras_ready(world: Node) -> bool:
	var names: Array = world._fauna_names()
	for event: StringName in world.EVENT_LOOPS:
		names.append(world.EVENTS[event][0])
	for i in world.ROCK_VARIANTS:
		names.append("annonce_eboulis_%d" % i)
	return names.all(func(name: String) -> bool: return world._bank.fetch(name) != null)


func _export(stream: AudioStreamWAV, title: String) -> void:
	var path := _folder.path_join(title + ".wav")
	print("AUDIO: %s %s" % [error_string(stream.save_to_wav(path)), title])
