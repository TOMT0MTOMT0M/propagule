extends Node
## Mesure : 1920×1080, synchro verticale coupée, un même trajet de 10 s à la troisième personne.
## `--bench=1,2` mesure les profils nommés l'un après l'autre et écrit une ligne `BENCH` par profil.
## `--cuts` rejoue ensuite le trajet, dans le dernier profil nommé, en coupant une famille à la fois,
## pour attribuer les coûts : une ligne `CUT` par famille. `--cuts=reference,gi-demi,reference` : celles-là
## seulement, dans cet ordre, répétitions admises. Outil de mesure seulement, jamais un réglage.
## `--passes` ajoute, par profil et par coupe, le temps de carte de chaque passe du moteur (lignes `PASS`),
## lu dans les repères du moteur (`RenderingDevice.get_captured_timestamp_*`).
## Chaque image de plus de 30 ms donne une ligne `LATE` : son instant et sa place sur le trajet.

const SECONDS := 10.0
const WARM := 3.0
const LATE := 30.0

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
var _passes := false
var _pass_time := {}
var _pass_frames := 0
var _late: PackedStringArray = []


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
	_passes = "--passes" in OS.get_cmdline_user_args()
	if _passes:
		# Les repères par passe ne sont pris que si le profileur « visual » du moteur est actif.
		print("BENCH passes: visual profiler %s" % EngineDebugger.has_profiler("visual"))
		if EngineDebugger.has_profiler("visual"):
			EngineDebugger.profiler_enable("visual", true)
	for argument in OS.get_cmdline_user_args():
		if argument == "--cuts":
			_cuts = _cases()
		elif argument.begins_with("--cuts="):
			for title in argument.trim_prefix("--cuts=").split(",", false):
				var found := _cases().filter(func(entry: Array) -> bool: return entry[0] == title)
				if found.is_empty():
					push_error("bench: unknown cut %s" % title)
				_cuts.append_array(found)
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


## La lumière rebondie en demi-définition, comme dans les profils sous « ultra ».
func _half_gi() -> Callable:
	RenderingServer.gi_set_use_half_resolution(true)
	return func() -> void: RenderingServer.gi_set_use_half_resolution(false)


## La carte d'ombre du soleil à demi-côté : ce que coûte sa définition, les objets restant les mêmes.
func _shadow_map() -> Callable:
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	return func() -> void: RenderingServer.directional_shadow_atlas_set_size(proof._profile.shadow, true)


## Un réglage géométrique du profil en cours, remplacé le temps d'une coupe.
func _geometry(key: String, value: Variant) -> Callable:
	return func() -> Callable:
		var changed: Dictionary = proof._profile.duplicate()
		changed[key] = value
		proof.apply_geometry(changed)
		return func() -> void: proof.apply_geometry(proof._profile)


## Les arbres seuls (troncs, feuillages, cartes) : cachés, ou sans leur ombre.
func _trees(shadow_only: bool) -> Callable:
	return func() -> Callable:
		var undo: Array[Callable] = []
		for lod: Dictionary in proof._cover._lods:
			for node: GeometryInstance3D in lod.fine + lod.dark + lod.rough:
				var cast := node.cast_shadow
				var shown := node.visible
				if not shadow_only or cast == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
					node.visible = false
				else:
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				undo.append(func() -> void:
					node.cast_shadow = cast
					node.visible = shown)
		return func() -> void:
			for step in undo:
				step.call()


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
		["plantes-16", _geometry("plant_shade", 16.0)],
		["sol-double", _geometry("ground_proxy", true)],
		["lointain-64", _geometry("far_cells", 64)],
		["litiere-legere", _geometry("litter_lod", true)],
		["brins-legers", _geometry("blade_lod", true)],
		["arbres", _trees(false)],
		["arbres-ombre", _trees(true)],
		["herbe-ombre-11", _geometry("grass_shade", 11.5)],
		["objets-14", _geometry("prop_shade", 14.0)],
		["restes-double", _geometry("shadow_proxy", true)],
		["ombre-4096", _shadow_map],
		["portee-moitie", func() -> Callable: return _flip("_sun", "directional_shadow_max_distance", proof._sun.directional_shadow_max_distance * 0.5).call()],
		["sdfgi", _flip("_environment", "sdfgi_enabled")],
		["gi-demi", _half_gi],
		["ssao", _flip("_environment", "ssao_enabled")],
		["ssil", _flip("_environment", "ssil_enabled")],
		["brume-volumetrique", _flip("_environment", "volumetric_fog_enabled")],
		["lueur", _flip("_environment", "glow_enabled")],
		["ciel", _flip("_environment", "background_mode", Environment.BG_COLOR)],
		["profondeur-de-champ", _flip("_focus", "enabled")],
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
	_pass_time.clear()
	_pass_frames = 0
	_late.clear()


func _read_passes() -> void:
	var device := RenderingServer.get_rendering_device()
	var count := device.get_captured_timestamps_count()
	if count < 2:
		return
	_pass_frames += 1
	for i in count - 1:
		var title := device.get_captured_timestamp_name(i)
		var cost := (device.get_captured_timestamp_gpu_time(i + 1) - device.get_captured_timestamp_gpu_time(i)) / 1000000.0
		_pass_time[title] = _pass_time.get(title, 0.0) + cost


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	_clock += delta
	var t := maxf(_clock, 0.0)
	var z := 6.0 - t * 1.9
	var ground: Node3D = proof.ground
	proof.walker.place(ground.river_x(z) + ground.river_half(z) + 2.4 + 1.5 * sin(t * 0.5), z, 0.12 + 1.1 * sin(t * 0.55))
	if _clock > 0.0:
		var spent := (now - _last) / 1000.0
		_frames.append(spent)
		if spent > LATE:
			_late.append("LATE %.1f ms at %.2f s, z %.2f" % [spent, t, z])
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		_prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
		_script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_objects += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		if _passes:
			_read_passes()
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
	if _passes and _pass_frames > 0:
		var names := _pass_time.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return _pass_time[a] > _pass_time[b])
		for title: String in names:
			if _pass_time[title] / _pass_frames >= 0.02:
				print("PASS %.2f ms  %s" % [_pass_time[title] / _pass_frames, title])
	for line in _late:
		print(line)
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
