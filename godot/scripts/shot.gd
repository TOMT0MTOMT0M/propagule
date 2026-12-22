extends SceneTree
## Photographe de `scripts/shot.sh` : charge une scène, attend N images, enregistre, quitte.
## Arguments après `--` : `--scene=res://...`, `--out=chemin.png`, `--frames=N`.

const SIZE := Vector2i(1920, 1080)

var _out := ""
var _frames := 120
var _done := false


func _initialize() -> void:
	var scene_path := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			scene_path = argument.trim_prefix("--scene=")
		elif argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--frames="):
			_frames = int(argument.trim_prefix("--frames="))
	var packed: PackedScene = load(scene_path)
	if packed == null or _out.is_empty():
		push_error("SHOT: scene or output missing")
		quit(1)
		return
	# Sans bordure : sinon la barre des tâches rogne la fenêtre et la taille n'est plus fixe.
	root.borderless = true
	root.size = SIZE
	root.position = DisplayServer.screen_get_position()
	root.add_child(packed.instantiate())
	RenderingServer.frame_post_draw.connect(_on_frame_drawn)


func _on_frame_drawn() -> void:
	if root.size != SIZE:
		root.size = SIZE
	_frames -= 1
	if _frames > 0 or _done:
		return
	_done = true
	var image := root.get_texture().get_image()
	if image.get_size() != SIZE:
		push_error("SHOT: wrong size %s" % image.get_size())
	elif image.save_png(_out) != OK:
		push_error("SHOT: cannot write %s" % _out)
	else:
		print("SHOT: saved")
	quit(0)
