extends Node
## Captures de contrôle : une image par moment attendu de la partie. `--shots=<dossier>`.

var _folder := ""
var _taken := {}
var _saving: Array[int] = []


func _init(folder: String) -> void:
	_folder = folder
	DirAccess.make_dir_recursive_absolute(folder)


## Une seule image par nom, `wait` secondes après l'instant demandé.
func take(title: String, wait: float) -> void:
	if _taken.has(title):
		return
	_taken[title] = true
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var path := _folder.path_join(title + ".png")
	# L'image est lue ici ; sa compression en PNG (0,5 à 0,8 s) part dans un fil, pour que la
	# capture ne fige pas le jeu ni ne fausse les mesures de pics prises pendant un parcours.
	var image := get_viewport().get_texture().get_image()
	_saving.append(WorkerThreadPool.add_task(_save.bind(image, path, title)))


func _save(image: Image, path: String, title: String) -> void:
	print("GAME: shot %s %s" % [title, error_string(image.save_png(path))])


## À la fermeture, les images encore en cours d'écriture sont attendues.
func _exit_tree() -> void:
	for task: int in _saving:
		WorkerThreadPool.wait_for_task_completion(task)
	_saving.clear()
