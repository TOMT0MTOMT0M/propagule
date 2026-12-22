extends Node
## Mesure : 1920×1080, synchro verticale coupée, un même trajet de 10 s à la troisième personne.
## `--bench=1,2` mesure les profils nommés l'un après l'autre et écrit une ligne `BENCH` par profil.
## `--cuts` (avec `--bench=2`) rejoue ensuite le trajet en coupant une famille à la fois, pour
## attribuer les coûts : une ligne `CUT` par famille. Outil de mesure seulement, jamais un réglage.

const SECONDS := 10.0
const WARM := 3.0

var proof: Node3D
var profiles: PackedStringArray

var _clock := 0.0
var _index := -1
var _frames := PackedFloat32Array()
var _gpu := 0.0
var _prims := 0
var _draws := 0
var _last := 0
var _cpu := 0.0
var _script := 0.0
var _physics := 0.0
var _objects := 0
var _cuts: Array = []
var _cut := -1
var _undo := Callable()


func _ready() -> void:
	process_priority = -10
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	proof.walker.driven = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if "--cuts" in OS.get_cmdline_user_args():
		_cuts = _cases()
	_next()


func _hide(names: Array) -> Callable:
	return func() -> Callable:
		var hidden: Array = []
		for key: String in names:
			var node: Variant = proof.get(key)
			if node is Node3D and node.visible:
				node.visible = false
				hidden.append(node)
		return func() -> void:
			for node: Node3D in hidden:
				node.visible = true


func _flip(holder: String, key: String, off: Variant = false) -> Callable:
	return func() -> Callable:
		var target: Object = proof.get(holder)
		var before: Variant = target.get(key)
		target.set(key, off)
		return func() -> void: target.set(key, before)


func _cases() -> Array:
	return [
		["reference", func() -> Callable: return func() -> void: pass],
		["sol", _hide(["ground"])],
		["herbe", _hide(["_cover"])],
		["sous-bois", _hide(["undergrowth"])],
		["reliefs-et-restes", _hide(["_features", "_remains"])],
		["riviere", _hide(["river", "_splash"])],
		["creature", _hide(["walker"])],
		["ombres-soleil", _flip("_sun", "shadow_enabled")],
		["sdfgi", _flip("_environment", "sdfgi_enabled")],
		["ssao", _flip("_environment", "ssao_enabled")],
		["ssil", _flip("_environment", "ssil_enabled")],
		["brume-volumetrique", _flip("_environment", "volumetric_fog_enabled")],
		["lueur", _flip("_environment", "glow_enabled")],
		["ciel", _flip("_environment", "background_mode", Environment.BG_COLOR)],
		["profondeur-de-champ", _flip("_lens", "dof_blur_far_enabled")],
	]


func _next() -> void:
	if _undo.is_valid():
		_undo.call()
		_undo = Callable()
	_index += 1
	if _index >= profiles.size():
		_cut += 1
		if _cut >= _cuts.size():
			get_tree().quit()
			return
		_undo = _cuts[_cut][1].call()
	else:
		proof.set_quality(int(profiles[_index]))
	_clock = -WARM
	_frames.clear()
	_gpu = 0.0
	_prims = 0
	_draws = 0
	_cpu = 0.0
	_script = 0.0
	_physics = 0.0
	_objects = 0


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	_clock += delta
	var t := maxf(_clock, 0.0)
	var z := 6.0 - t * 1.9
	var ground: Node3D = proof.ground
	proof.walker.place(ground.river_x(z) + ground.river_half(z) + 2.4 + 1.5 * sin(t * 0.5), z, 0.12 + 1.1 * sin(t * 0.55))
	if _clock > 0.0:
		_frames.append((now - _last) / 1000.0)
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		_prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
		_script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_objects += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	_last = now
	if _clock >= SECONDS:
		_report()
		_next()


func _report() -> void:
	var count := _frames.size()
	var sorted := _frames.duplicate()
	sorted.sort()
	var sum := 0.0
	for value in _frames:
		sum += value
	var late := 0
	for value in _frames:
		if value > 33.3:
			late += 1
	var label := "BENCH profile %s" % profiles[_index] if _index < profiles.size() else "CUT %s" % _cuts[_cut][0]
	print("%s+: render cpu %.2f ms, process %.2f ms, physics %.2f ms, %d objects, max %.1f ms, %d frames over 33.3 ms" % [
		label, _cpu / count, _script / count, _physics / count, _objects / count, sorted[count - 1], late,
	])
	if _index >= profiles.size():
		print("CUT %s: mean %.2f ms, median %.2f, p99 %.2f, gpu %.2f ms, %.2f M tris, %d draws" % [
			_cuts[_cut][0], sum / count, sorted[count / 2], sorted[int(count * 0.99)], _gpu / count, _prims / 1e6 / count, _draws / count,
		])
		return
	print("BENCH profile %s: mean %.2f ms, median %.2f, p99 %.2f, gpu %.2f ms, %.2f M tris, %d draws, vram %d MB, %d frames" % [
		profiles[_index], sum / count, sorted[count / 2], sorted[int(count * 0.99)], _gpu / count, _prims / 1e6 / count, _draws / count,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) >> 20, count,
	])
