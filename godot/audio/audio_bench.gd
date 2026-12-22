extends SceneTree
## Temps passé sur le fil principal par chaque script audio, image par image, à 60 images/s.
## Un calcul témoin (`temoin`) sert de repère : s'il a les mêmes pics, c'est la machine, pas le son.
##   godot --headless --path godot -s res://audio/audio_bench.gd   (deux minutes, lignes `BENCH`)

const Buses := preload("res://audio/sound_buses.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const Director := preload("res://audio/sound_director.gd")
const Voice := preload("res://audio/voice/creature_voice.gd")
const VoiceBody := preload("res://audio/voice/voice_body.gd")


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


class Game:
	extends Node
	var _ui := Screen.new()
	var _passage: CanvasItem
	var _shore: Node
	var _stage: Node
	var _world: Node
	var _sound: Node
	var _progress: Node


var _stats := {}


func _initialize() -> void:
	Engine.max_fps = 60
	_run.call_deferred()


func _time(label: String, call: Callable) -> void:
	var began := Time.get_ticks_usec()
	call.call()
	var spent := Time.get_ticks_usec() - began
	if spent > 1000:
		print(
			(
				"BENCH SPIKE %s %d us at call %d, t=%d ms"
				% [label, spent, _stats.get(label, []).size(), Time.get_ticks_msec()]
			)
		)
	if not _stats.has(label):
		_stats[label] = []
	_stats[label].append(spent)


func _control() -> void:
	var total := 0.0
	var table := {}
	for i in 60:
		total += sin(i * 0.1) * exp(-i * 0.01)
		table["k%d" % (i % 8)] = total


func _print_stats(title: String) -> void:
	for label: String in _stats:
		var values: Array = _stats[label]
		values.sort()
		var total := 0
		for value: int in values:
			total += value
		var count := values.size()
		print(
			(
				"BENCH %s | %s | n=%d mean=%.1f us p50=%d p99=%d max=%d us"
				% [
					title,
					label,
					count,
					float(total) / count,
					values[count / 2],
					values[int(count * 0.99)],
					values[count - 1]
				]
			)
		)
	_stats.clear()


func _run() -> void:
	Buses.ensure()
	await _shore(false)
	await _shore(true)
	await _cell()
	Director.shutdown()
	quit()


func _shore(night: bool) -> void:
	var title := "rive nuit averse danger" if night else "rive jour calme"
	var host := Node.new()
	root.add_child(host)
	var game := Game.new()
	game._shore = Shore.new()
	game.add_child(game._shore)
	game._shore.add_child(game._shore.player)
	host.add_child(game)
	var began := Time.get_ticks_msec()
	var conductor: Node = Conductor.new(game)
	host.add_child(conductor)
	var world: Node = World.instantiate()
	host.add_child(world)
	print("BENCH %s | add nodes %d ms" % [title, Time.get_ticks_msec() - began])
	while not world.is_bank_ready():
		await process_frame
	print("BENCH %s | world bank ready %d ms" % [title, Time.get_ticks_msec() - began])
	while not conductor._bank.is_complete():
		await process_frame
	print("BENCH %s | music bank complete %d ms" % [title, Time.get_ticks_msec() - began])
	var voice: Node = Voice.new()
	host.add_child(voice)
	voice.setup(VoiceBody.make({"mass_kg": 20.0, "label": "banc"}))
	voice.bus = Buses.VOICE
	world.set_water_distance(25.0)
	if night:
		world.set_rain_level(1.0)
		world.set_wind_level(0.75)
		game._shore.now = {"mood": 3, "hour": 2.0, "sheltered": false}
	conductor.set_process(false)
	world.set_process(false)
	var delta := 1.0 / 60.0
	var matters := ["herbe", "pierre", "sable", "boue", "eau", "neige"]
	for frame in 60 * 45:
		await process_frame
		_time("temoin", _control)
		_time("conductor._process", conductor._process.bind(delta))
		# Ce que la rive appelle à chaque image.
		_time(
			"appels par image (set_*)",
			func() -> void:
				world.set_water_distance(25.0 + 5.0 * sin(frame * 0.01))
				world.set_night(1.0 if night else 0.0)
				world.set_tension(1.0 if night and frame > 900 else 0.0)
				world.set_breath(0.5, 0.5, 0.2 if night else 0.0)
				world.set_glide(0.0)
		)
		_time("world_ambience._process", world._process.bind(delta))
		if frame % 24 == 0:
			_time("footstep", world.footstep.bind(matters[(frame / 24) % matters.size()], 20.0))
		if frame % 300 == 150:
			_time("voice.cry", voice.cry.bind("alert"))
		if frame % 600 == 400:
			_time("strike", world.strike.bind(900.0))
		if frame % 600 == 500:
			_time(
				"brush+drink+land",
				func() -> void:
					world.brush(2.0)
					world.drink()
					world.land(20.0, 3.0)
			)
	print("BENCH %s | players alive %d" % [title, world.get_child_count()])
	_print_stats(title)
	host.queue_free()
	for i in 30:
		await process_frame


func _cell() -> void:
	var host := Node.new()
	root.add_child(host)
	var began := Time.get_ticks_msec()
	var director: Node = Director.new()
	host.add_child(director)
	while not director.is_bank_ready():
		await process_frame
	print("BENCH cellule | director bank ready %d ms" % (Time.get_ticks_msec() - began))
	director.set_process(false)
	var delta := 1.0 / 60.0
	for frame in 60 * 30:
		await process_frame
		_time(
			"appels par image (set_*)",
			func() -> void:
				director.set_danger(0.5 + 0.5 * sin(frame * 0.01))
				director.set_energy(0.5 + 0.4 * sin(frame * 0.003))
				director.set_depth(0.4)
		)
		_time("temoin", _control)
		_time("sound_director._process", director._process.bind(delta))
		if frame % 45 == 0:
			_time("play_bite", director.play_bite.bind(frame % 4, 1 + frame % 5))
		if frame % 200 == 100:
			_time("play_event hit", director.play_event.bind("hit"))
	_print_stats("cellule")
	host.queue_free()
	for i in 30:
		await process_frame
