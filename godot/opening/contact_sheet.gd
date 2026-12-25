extends SceneTree
## Photographie plusieurs instants de l'ouverture en un seul lancement.
## Arguments après `--` : `--times=2,10,20` (croissants), `--dir=dossier absolu`, et ceux du film
## (`--seed=`, `--site=`) ; `--size=480x270` pour un contrôle. Tant que la planète est à l'image,
## l'instant est tenu jusqu'à ce que tous les carrés du sol soient arrivés.

const PlanetStage := preload("res://opening/planet_stage.gd")
const Membrane := preload("res://ui/membrane.gd")
const SETTLE := 4

var _size := Vector2i(1920, 1080)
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
		elif argument.begins_with("--size="):
			var sides := argument.trim_prefix("--size=").split("x")
			_size = Vector2i(int(sides[0]), int(sides[1]))
	root.borderless = true
	root.size = _size
	root.position = DisplayServer.screen_get_position()
	_scene = load("res://scenes/opening_proof.tscn").instantiate()
	root.add_child(_scene)
	print(_settings())
	RenderingServer.frame_post_draw.connect(_on_frame_drawn)


## Le réglage réellement en vigueur. Ni le globe ni le film ne lisent la qualité du jeu : la même
## image, la pleine, pour tous les réglages.
func _settings() -> String:
	var planet := PlanetStage.new()
	var text := (
		"SHEET: %dx%d, %s, %s; no quality tier applies here; planet: scale %.2f, msaa %dx, screen aa %s;"
		+ " water %d%% of the image after 34.4 s, 50%% after 41.8 s; glass %s"
	) % [
		_size.x, _size.y, RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_method(), planet.scaling_3d_scale, 1 << planet.msaa_3d,
		["none", "fxaa", "smaa"][planet.screen_space_aa], 67, Membrane.Quality.keys()[Membrane.quality],
	]
	planet.free()
	return text


func _on_frame_drawn() -> void:
	if root.size != _size:
		root.size = _size
		return
	if not _scene.call("is_flying"):
		return
	_wait -= 1
	if _index >= 0 and not _scene.call("is_settled"):
		_wait = SETTLE
	if _wait > 0:
		# L'eau, la goutte et la cellule vivent en avançant ; la planète, elle, attend son sol.
		if _scene.call("shows_planet"):
			_scene.call("seek", _times[_index] - 1.0 / 60.0)
		return
	if _index >= _times.size():
		return
	if _index >= 0:
		root.get_texture().get_image().save_png("%s/t%04.1f.png" % [_dir, _times[_index]])
	_index += 1
	if _index >= _times.size():
		quit(0)
		return
	_scene.call("seek", _times[_index] - SETTLE / 60.0)
	_wait = SETTLE
