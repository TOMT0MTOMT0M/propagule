extends SceneTree
## Le côté Godot de scripts/verif-fils.py : fait analyser des copies à sondes, sans jamais les exécuter, et range ce que
## l'analyseur en dit. Chaque copie porte une faute voulue : l'analyse s'arrête avant de compiler.
##   godot --headless --path godot --script T:/propagule/scripts/sonde/verif-fils.gd -- <jobs.json> <said.json>


class Ear:
	extends Logger
	var said: Array = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		said.append([file, line, code + " " + rationale])


func _initialize() -> void:
	ProjectSettings.set_setting("debug/gdscript/warnings/enable", true)
	ProjectSettings.set_setting("debug/gdscript/warnings/unsafe_cast", 2) # 2 : traité en erreur
	await process_frame
	await process_frame
	var args := OS.get_cmdline_user_args()
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var ear := Ear.new()
	OS.add_logger(ear)
	var out := {}
	for job: Dictionary in jobs:
		var path: String = job.path
		var script := GDScript.new()
		script.source_code = FileAccess.get_file_as_string(job.copy)
		script.take_over_path(path) # les adresses relatives et le nom de classe s'entendent depuis là
		ear.said.clear()
		script.reload()
		var mine: Array = []
		for one: Array in ear.said:
			if one[0] == path:
				mine.append([one[1], one[2]])
		out[path] = mine
		script.resource_path = ""
	OS.remove_logger(ear)
	FileAccess.open(args[1], FileAccess.WRITE).store_string(JSON.stringify(out))
	print("VERIF-FILS: fini (%d copies)" % jobs.size())
	quit()
