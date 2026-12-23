extends SceneTree
## Le sillage seul sur le maître : 9 s d'approche, le contact avec la terre, 3 s de queue ; puis
## chaque son en WAV. Sans affichage :
##   godot --headless --path godot -s res://audio/ambience/wake_proof.gd -- --out=<dossier>

const Buses := preload("res://audio/sound_buses.gd")
const Wake := preload("res://audio/ambience/wake_sound.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")

const APPROACH := 9.0
const TAIL := 3.0

var _recorder := AudioEffectRecord.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := "user://wake"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			folder = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(folder)
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	var wake: Node = Wake.new()
	root.add_child(wake)
	while not wake.is_ready():
		await process_frame
	var names: Array[String] = ["wake_loop"]
	for i in Wake.EDDIES:
		names.append("wake_eddy_%d" % i)
	for i in Wake.LANDS:
		names.append("wake_land_%d" % i)
	for name in names:
		Voices.render(name).save_to_wav(folder.path_join(name + ".wav"))
	# Que le rendu ci-dessus ne compte pas dans la première image.
	await create_timer(0.5).timeout
	seed(5)
	_recorder.set_recording_active(true)
	wake.start()
	var began := Time.get_ticks_msec()
	var spent := 0.0
	while spent < APPROACH:
		await process_frame
		spent = (Time.get_ticks_msec() - began) / 1000.0
		wake.set_progress(spent / APPROACH)
	wake.landfall()
	await create_timer(TAIL).timeout
	_recorder.set_recording_active(false)
	var saved := _recorder.get_recording().save_to_wav(folder.path_join("scene_sillage.wav"))
	print("WAKE: scene -> %s" % error_string(saved))
	wake.queue_free()
	await process_frame
	quit()
