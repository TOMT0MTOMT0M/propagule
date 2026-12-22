extends SceneTree
## Mesure d'images par seconde de la scène de la preuve, vsync coupée.
## Lancement : voir `docs/perf/cell-proof.md`. Écrit une ligne « BENCH: ... ».

const WARMUP_SECONDS := 3.0
const MEASURE_SECONDS := 15.0

var _scene: Node
var _elapsed := 0.0
var _last := 0
var _gpu := 0.0
var _times := PackedFloat64Array()


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	root.position = DisplayServer.screen_get_position()
	_scene = load("res://scenes/cell_proof.tscn").instantiate()
	root.add_child(_scene)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_last = Time.get_ticks_usec()


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	var spent := (now - _last) / 1e6
	_last = now
	_elapsed += spent
	if root.size != Vector2i(1920, 1080):
		root.size = Vector2i(1920, 1080)
	if _elapsed < WARMUP_SECONDS:
		return false
	_times.append(spent)
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	if _elapsed < WARMUP_SECONDS + MEASURE_SECONDS:
		return false
	_report()
	return true


func _report() -> void:
	var count := _times.size()
	var total := 0.0
	for spent in _times:
		total += spent
	var sorted := _times.duplicate()
	sorted.sort()
	sorted.reverse()
	var worst := maxi(count / 100, 1)
	var worst_total := 0.0
	for i in worst:
		worst_total += sorted[i]
	print("BENCH: %.1f fps mean, %.1f fps worst 1%%" % [count / total, worst / worst_total])
	print("BENCH: %.2f ms max, %d frames in %.1f s" % [sorted[0] * 1000.0, count, total])
	print("BENCH: gpu %.2f ms mean, window %s" % [_gpu / count, root.size])
	print("BENCH: scripts %.2f ms source, %.2f ms view" % [_time_source(), _time_view()])
	var grains: int = _scene.count_visible_grains()
	print("BENCH: %d cells and %d grains on screen" % [_scene.count_visible_cells(), grains])


func _time_source() -> float:
	var start := Time.get_ticks_usec()
	for i in 100:
		_scene._source.call("tick", 1.0 / 60.0)
	return (Time.get_ticks_usec() - start) / 100000.0


func _time_view() -> float:
	var start := Time.get_ticks_usec()
	for i in 100:
		_scene._update_view(1.0 / 60.0)
	return (Time.get_ticks_usec() - start) / 100000.0
