extends SceneTree
## Writes every footstep recipe to WAV, offline, for measuring (see steps_measure.py):
##   godot --headless --path godot -s res://audio/ambience/steps_export.gd -- --out=<folder>

const Voices := preload("res://audio/ambience/ambience_voices.gd")
const World := preload("res://audio/ambience/world_ambience.gd")


func _initialize() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var folder: String = options.get("out", "")
	if folder.is_empty():
		printerr("steps_export: missing --out=<folder> (after `--`)")
		_finish(false, 0)
		return
	var made := DirAccess.make_dir_recursive_absolute(folder)
	if made != OK:
		printerr("steps_export: cannot create %s (%s)" % [folder, error_string(made)])
		_finish(false, 0)
		return

	# Surface -> variant count. Wet snow is a footstep too, but it sits with the one-shots.
	var surfaces := {}
	for surface: String in Voices.SURFACES:
		surfaces[surface] = World.STEP_VARIANTS
	surfaces["neige_mouillee"] = World.SHOTS["neige_mouillee"]

	var written := 0
	var failed := 0
	for surface: String in surfaces:
		for i: int in surfaces[surface]:
			var sound := "%s_%d" % [surface, i]
			var path := folder.path_join(sound + ".wav")
			var stream: AudioStreamWAV = Voices.render(sound)
			var saved := FAILED if stream == null else stream.save_to_wav(path)
			if saved == OK:
				written += 1
			else:
				failed += 1
				printerr("steps_export: %s not written (%s)" % [path, error_string(saved)])
	_finish(failed == 0 and written > 0, written)


func _finish(passed: bool, written: int) -> void:
	print("STEPS-EXPORT: %s %d files" % ["PASS" if passed else "FAIL", written])
	quit(0 if passed else 1)
