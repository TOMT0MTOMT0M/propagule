extends SceneTree
## Photographie plusieurs instants de l'ouverture en un seul lancement.
## Arguments après `--` : `--times=2,10,20` (croissants), `--dir=dossier absolu`.

const SIZE := Vector2i(1920, 1080)
const SETTLE := 4

var _times := PackedFloat64Array()
var _dir := ""
var _scene: Node
var _index := -1
var _wait := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--times="):
			for part in argument.trim_prefix("--times=").split(","):
				_times.append(float(part))
		elif argument.begins_with("--dir="):
			_dir = argument.trim_prefix("--dir=")
	root.borderless = true
	root.size = SIZE
	root.position = DisplayServer.screen_get_position()
	_scene = load("res://scenes/opening_proof.tscn").instantiate()
	root.add_child(_scene)
	RenderingServer.frame_post_draw.connect(_on_frame_drawn)


func _on_frame_drawn() -> void:
	if root.size != SIZE:
		root.size = SIZE
		return
	_wait -= 1
	if _wait > 0 or _index >= _times.size():
		return
	if _index >= 0:
		root.get_texture().get_image().save_png("%s/t%04.1f.png" % [_dir, _times[_index]])
	_index += 1
	if _index >= _times.size():
		quit(0)
		return
	_scene.call("seek", _times[_index] - SETTLE / 60.0)
	_wait = SETTLE
