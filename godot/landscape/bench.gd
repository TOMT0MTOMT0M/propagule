extends Node
## Mesure : 1920×1080, synchro verticale coupée, un même trajet de 10 s à la troisième personne.
## `--bench=1,2` mesure les profils nommés l'un après l'autre et écrit une ligne `BENCH` par profil.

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
	_next()


func _next() -> void:
	_index += 1
	if _index >= profiles.size():
		get_tree().quit()
		return
	proof.set_quality(int(profiles[_index]))
	_clock = -WARM
	_frames.clear()
	_gpu = 0.0
	_prims = 0
	_draws = 0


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
	print("BENCH profile %s: mean %.2f ms, median %.2f, p99 %.2f, gpu %.2f ms, %.2f M tris, %d draws, vram %d MB, %d frames" % [
		profiles[_index], sum / count, sorted[count / 2], sorted[int(count * 0.99)], _gpu / count, _prims / 1e6 / count, _draws / count,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) >> 20, count,
	])
