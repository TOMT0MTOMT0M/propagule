extends SceneTree
## Le second jeu de `save_lock_proof.gd` : un vrai moteur qui tient ces parties jusqu'à ce qu'on le
## tue. Il ne charge que `save_file.gd`, pour démarrer vite même à côté de six autres moteurs.
##
##   godot --headless --path godot --script res://game/save_lock_holder.gd -- --hold=<a>,<b>

const SaveFile := preload("res://game/save_file.gd")
## Écrit une fois que tout est tenu.
const HELD := "user://tenue"
## Tenue par la preuve : libre, la preuve n'est plus là, et il se ferme.
const ALIVE := "user://panne/partie-preuve.sav"
## Code de sortie : un verrou est refusé.
const REFUSED := 3
const LONGEST_MS := 300000


func _initialize() -> void:
	var files: Array[SaveFile] = []
	for argument in OS.get_cmdline_user_args():
		for path in argument.trim_prefix("--hold=").split(","):
			files.append(SaveFile.new(path))
			if not files.back().hold():
				quit(REFUSED)
				return
	FileAccess.open(HELD, FileAccess.WRITE).close()
	while SaveFile.new(ALIVE).is_busy() and Time.get_ticks_msec() < LONGEST_MS:
		OS.delay_msec(100)
	quit()
