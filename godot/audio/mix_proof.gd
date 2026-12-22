extends SceneTree
## Enregistre le maître avec les vrais sons du jeu (musique, ambiance de rive, voix, cellule), pour
## mesurer le mixage. Sans affichage :
##   godot --headless --path godot -s res://audio/mix_proof.gd -- --out=<dossier> [--only=a,b]
## Situations : voir `TAKES`. Une autre situation que la sienne n'est jamais chargée.

const Buses := preload("res://audio/sound_buses.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const Director := preload("res://audio/sound_director.gd")
const Voice := preload("res://audio/voice/creature_voice.gd")
const VoiceBody := preload("res://audio/voice/voice_body.gd")

## nom : secondes enregistrées
const TAKES := {
	"musique_menu": 24.0,
	"musique_globe": 40.0,
	"musique_jour": 30.0,
	"ambiance_calme": 20.0,
	"ambiance_averse": 20.0,
	"voix": 10.0,
	"cellule": 20.0,
	"mix_jour": 20.0,
	"mix_nuit_danger": 24.0,
}


class Screen:
	extends RefCounted
	var screen := &"play"


class Motor:
	extends RefCounted
	var under := false
	var flying := false
	var speed := 0.5
	var cruise_speed := 3.0


class Player:
	extends Node
	var motor := Motor.new()

	func cry(_emotion: String) -> void:
		pass


class Shore:
	extends Node
	var now := {"mood": 0, "hour": 0.0, "sheltered": false}
	var player := Player.new()
	var _finished := false
	var _won := false


class Globe:
	extends Node
	signal site_chosen


class Game:
	extends Node
	var _ui := Screen.new()
	var _passage: CanvasItem
	var _shore: Node
	var _stage: Node
	var _world: Node
	var _sound: Node
	var _progress: Node


var _recorder := AudioEffectRecord.new()
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_folder = options.get("out", "user://mix")
	DirAccess.make_dir_recursive_absolute(_folder)
	var only: PackedStringArray = str(options.get("only", "")).split(",", false)
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	for take: String in TAKES:
		if only.is_empty() or take in only:
			await _take(take, TAKES[take])
	Director.shutdown()
	quit()


func _take(take: String, seconds: float) -> void:
	var host := Node.new()
	root.add_child(host)
	var night := take == "mix_nuit_danger"
	var mixed := take.begins_with("mix_")
	var game: Game
	var conductor: Node
	var world: Node
	var director: Node
	var voice: Node
	if take.begins_with("musique_") or mixed or take == "cellule":
		game = Game.new()
		if take == "musique_menu":
			game._ui.screen = &"home"
		elif take == "musique_globe":
			game._stage = Globe.new()
			host.add_child(game._stage)
		elif take == "cellule":
			game._ui.screen = &"play"
			game._ui.screen = &"home"
		else:
			game._shore = Shore.new()
			game.add_child(game._shore)
			game._shore.add_child(game._shore.player)
		host.add_child(game)
		if take != "cellule":
			conductor = Conductor.new(game)
			host.add_child(conductor)
	if take.begins_with("ambiance_") or mixed:
		world = World.instantiate()
		host.add_child(world)
		while not world.is_bank_ready():
			await process_frame
		world.set_water_distance(25.0)
		if take == "ambiance_averse" or night:
			world.set_rain_level(1.0)
			world.set_wind_level(0.75)
		if night:
			game._shore.now = {"mood": 3, "hour": 2.0, "sheltered": false}
			# Sans accalmie tirée au sort : le fond ne bouge que par le danger.
			seed(15)
			world._lull = 0.0
			world._lull_due = 1000.0
			world._lull_left = 1000.0
	if take == "cellule":
		director = Director.new()
		host.add_child(director)
		while not director.is_bank_ready():
			await process_frame
	if take == "voix" or mixed:
		voice = Voice.new()
		host.add_child(voice)
		voice.setup(VoiceBody.make({"mass_kg": 20.0, "label": "preuve"}))
		voice.volume_db = -6.0
		# En jeu, le chef d'orchestre fait ce rangement ; seule, la voix n'en a pas.
		voice.bus = Buses.VOICE
		# Le premier cri se calcule : il est préparé avant l'enregistrement.
		voice.cry("alert")
		while voice.stream == null:
			await process_frame
		voice.stop()
	if conductor != null:
		while not conductor._bank.is_complete():
			await process_frame
	await _wait(4.0)
	_recorder.set_recording_active(true)
	var began := Time.get_ticks_msec()
	if take == "voix":
		for i in 4:
			voice.play()
			await _wait(2.5)
	elif night:
		# 0-9 s : la nuit sous l'averse ; 9 s : le danger ; puis le cri et l'orage.
		await _wait(4.0)
		for i in 2:
			world.footstep("boue", 20.0)
			await _wait(0.6)
		await _wait(3.8)
		_report_bed(world, "before")
		world.set_tension(1.0)
		await _wait(6.0)
		_report_bed(world, "tense")
		voice.play()
		await _wait(0.5)
		_report()
		await _wait(1.5)
		world.strike(900.0)
	elif mixed:
		await _wait(4.0)
		for i in 2:
			world.footstep("herbe", 20.0)
			await _wait(0.6)
		await _wait(3.0)
		voice.play()
		await _wait(0.5)
		_report()
	elif take == "cellule":
		for i in 8:
			director.play_bite(i % 4, i)
			await _wait(1.5)
		director.play_event("hit")
	await _wait(seconds - (Time.get_ticks_msec() - began) / 1000.0)
	_recorder.set_recording_active(false)
	var path := _folder.path_join(take + ".wav")
	print("MIX: %s -> %s" % [error_string(_recorder.get_recording().save_to_wav(path)), path])
	host.queue_free()
	await _wait(1.0)


## Volume des couches du fond, pour vérifier le retrait sous le danger.
func _report_bed(world: Node, moment: String) -> void:
	var words := "MIX: bed %s" % moment
	for layer: String in ["wind", "leaves", "downpour", "drizzle"]:
		if world._players.has(layer):
			words += " %s %.1f" % [layer, world._players[layer].volume_db]
	print(words)


## Niveaux des bus qui s'effacent, pour vérifier l'effacement sous un cri.
func _report() -> void:
	var words := "MIX: under the cry"
	for bus: StringName in [&"Score", &"World", &"Ambience", Buses.VOICE]:
		var index := AudioServer.get_bus_index(bus)
		if index != -1:
			words += " %s %.1f" % [bus, AudioServer.get_bus_volume_db(index)]
	print(words)


func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await create_timer(seconds).timeout
