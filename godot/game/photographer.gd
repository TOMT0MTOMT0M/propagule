extends Node
## Captures de contrôle : une image par moment attendu de la partie. `--shots=<dossier>`.

var _folder := ""
var _taken := {}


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
	var code := get_viewport().get_texture().get_image().save_png(path)
	print("GAME: shot %s %s" % [title, error_string(code)])
