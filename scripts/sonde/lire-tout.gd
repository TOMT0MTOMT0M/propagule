extends SceneTree
## Charge chaque script du projet, un par un, sans ouvrir le jeu : Godot les compile tous, y compris ceux qu'une scène ou un
## « load » n'appelle qu'en jouant, et que `--import` ne lit pas. Appelé par scripts/lire-tout.sh, qui lit le journal.
##   godot --headless --path godot --script T:/propagule/scripts/sonde/lire-tout.gd


func _initialize() -> void:
	await process_frame
	var found: Array[String] = []
	_gather("res://", found)
	found.sort()
	var bad := 0
	for path: String in found:
		var script := ResourceLoader.load(path, "GDScript") as GDScript
		if script == null or not script.can_instantiate() and not script.is_abstract():
			bad += 1
			print("LU MAL %s" % path)
	print("LIRE-TOUT: fini (%d scripts, %d mal lus)" % [found.size(), bad])
	quit()


func _gather(folder: String, into: Array[String]) -> void:
	if FileAccess.file_exists(folder.path_join(".gdignore")):
		return
	for name: String in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"):
			into.append(folder.path_join(name))
	for name: String in DirAccess.get_directories_at(folder):
		if not name.begins_with("."):
			_gather(folder.path_join(name), into)
