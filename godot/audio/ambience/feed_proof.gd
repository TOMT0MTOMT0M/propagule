extends SceneTree
## Boire puis manger geste par geste, pour un corps de 20 kg : deux séquences enregistrées sur le
## maître, puis chaque variante en WAV. Aucun fond. Sans affichage :
##   godot --headless --path godot -s res://audio/ambience/feed_proof.gd -- --out=<dossier>

const Buses := preload("res://audio/sound_buses.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const Voices := preload("res://audio/ambience/ambience_voices.gd")

const MASS := 20.0
const FAMILIES: Array[String] = [
	"lap", "swallow", "mouth_drip", "bite_tendre", "bite_dur", "bite_chair"
]
const CHEWS: Array[String] = ["chew_tendre", "chew_dur", "chew_chair"]
## [seconde, méthode, arguments]
const DRINK := [
	[0.10, "lap", []],
	[0.43, "lap", []],
	[0.77, "lap", []],
	[1.10, "lap", []],
	[1.43, "lap", []],
	[1.77, "lap", []],
	[2.30, "swallow", []],
	[3.00, "drip_from_mouth", []],
]
const EAT := [
	[0.10, "bite", [&"tendre"]],
	[0.75, "chew", [&"tendre"]],
	[1.30, "chew", [&"tendre"]],
	[1.85, "chew", [&"tendre"]],
	[2.40, "chew", [&"tendre"]],
	[2.95, "chew", [&"tendre"]],
	[3.70, "swallow", []],
]

var _recorder := AudioEffectRecord.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := "user://feed"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			folder = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(folder)
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	var world: Node = World.instantiate()
	root.add_child(world)
	world.set_process(false)
	while not world.is_bank_ready():
		await process_frame
	for family in FAMILIES + CHEWS:
		for i in world.SHOTS[family]:
			var name := "%s_%d" % [family, i]
			Voices.render(name).save_to_wav(folder.path_join(name + ".wav"))
	await _sequence(world, DRINK, folder, "scene_boire")
	await _sequence(world, EAT, folder, "scene_manger")
	world.queue_free()
	await process_frame
	quit()


func _sequence(world: Node, plan: Array, folder: String, title: String) -> void:
	seed(7)
	_recorder.set_recording_active(true)
	var began := Time.get_ticks_msec()
	for step: Array in plan:
		while Time.get_ticks_msec() - began < step[0] * 1000.0:
			await process_frame
		world.callv(step[1], step[2] + [MASS])
	await create_timer(1.2).timeout
	_recorder.set_recording_active(false)
	var saved := _recorder.get_recording().save_to_wav(folder.path_join(title + ".wav"))
	print("FEED: %s, %d gestes -> %s" % [title, plan.size(), error_string(saved)])
