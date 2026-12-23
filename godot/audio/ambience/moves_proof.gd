extends SceneTree
## Déterrer, petites bêtes, frottements : chaque variante en WAV calculée hors ligne (mesure de
## référence), puis une courte scène par son enregistrée sur le maître. Sans affichage :
##   godot --headless --path godot -s res://audio/ambience/moves_proof.gd -- --out=<dossier>

const Buses := preload("res://audio/sound_buses.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const Voices := preload("res://audio/ambience/ambience_voices.gd")

const FAMILIES: Array[String] = [
	"dig_earth", "unearth", "scurry", "scrape_pierre", "scrape_bois", "scrape_metal", "bump"
]
## titre : [[seconde, méthode, arguments]] ; les frottements sont ajoutés par `_rubbing`.
const SCENES := {
	"scene_deterrer":
	[
		[0.10, "dig", [0.4]],
		[0.45, "dig", [0.5]],
		[0.78, "dig", [0.6]],
		[1.12, "dig", [0.7]],
		[1.45, "dig", [0.8]],
		[1.80, "dig", [1.0]],
		[2.30, "unearth", []],
	],
	"scene_fuite":
	[
		[0.10, "scurry", [2.0, -0.8, 0.2]],
		[1.30, "scurry", [5.0, 0.0, 0.5]],
		[2.50, "scurry", [9.0, 0.8, 0.9]],
	],
}

var _recorder := AudioEffectRecord.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := "user://moves"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			folder = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(folder.path_join("variantes"))
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	var world: Node = World.instantiate()
	root.add_child(world)
	world.set_process(false)
	for family in FAMILIES:
		for i in world.SHOTS[family]:
			var name := "%s_%d" % [family, i]
			var error := Voices.render(name).save_to_wav(
				folder.path_join("variantes/%s.wav" % name)
			)
			print("MOVES: %s -> %s" % [name, error_string(error)])
	while not world.is_bank_ready():
		await process_frame
	for title: String in SCENES:
		await _scene(world, SCENES[title], folder, title)
	await _scene(world, _rubbing(), folder, "scene_frottement")
	world.queue_free()
	await process_frame
	quit()


## Contre chaque matière : un choc, puis 2 s de glisse à 1 m/s, appelée à chaque image ou presque.
func _rubbing() -> Array:
	var plan := []
	var at := 0.1
	for material: StringName in [&"pierre", &"bois", &"metal"]:
		plan.append([at, "bump", [2.0, material]])
		for i in 125:
			plan.append([at + 0.1 + i * 0.016, "scrape", [1.0, material]])
		at += 2.7
	return plan


func _scene(world: Node, plan: Array, folder: String, title: String) -> void:
	seed(7)
	_recorder.set_recording_active(true)
	var began := Time.get_ticks_msec()
	for step: Array in plan:
		while Time.get_ticks_msec() - began < step[0] * 1000.0:
			await process_frame
		world.callv(step[1], step[2])
	await create_timer(1.2).timeout
	_recorder.set_recording_active(false)
	var saved := _recorder.get_recording().save_to_wav(folder.path_join(title + ".wav"))
	print("MOVES: %s, %d gestes -> %s" % [title, plan.size(), error_string(saved)])
