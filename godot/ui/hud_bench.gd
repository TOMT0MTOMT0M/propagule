extends SceneTree
## Coût de l'interface : alterne interface masquée et écrans, une seconde chacun, dans la
## même exécution, pour que la scène derrière reste comparable. Écrit des lignes « HUDBENCH: ».

const SCREENS: Array[StringName] = [
	&"none", &"hud", &"none", &"pause", &"none", &"options", &"none", &"editor"
]
const SIZE := Vector2i(1920, 1080)
const WARMUP_USEC := 3_000_000
const SLICE_USEC := 1_000_000
## Début de tranche ignoré : ouverture animée et mesures en retard de quelques images.
const SETTLE_USEC := 350_000
const ROUNDS := 10

var _proof: Node
var _start := 0
var _last := 0
var _slice := -1
var _sums := {}


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.borderless = true
	root.size = SIZE
	root.position = DisplayServer.screen_get_position()
	_proof = load("res://scenes/hud_proof.tscn").instantiate()
	root.add_child(_proof)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_start = Time.get_ticks_usec() + WARMUP_USEC


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	var spent := now - _last
	_last = now
	if root.size != SIZE:
		root.size = SIZE
	if now < _start:
		return false
	var slice := (now - _start) / SLICE_USEC
	if slice >= SCREENS.size() * ROUNDS:
		_report()
		return true
	var screen := SCREENS[slice % SCREENS.size()]
	if slice != _slice:
		_slice = slice
		_proof.ui.open(screen)
	_proof.ui._hud._idle = 0.0
	if (now - _start) % SLICE_USEC < SETTLE_USEC:
		return false
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	var sum: Vector3 = _sums.get(screen, Vector3.ZERO)
	_sums[screen] = sum + Vector3(spent / 1000.0, gpu, 1.0)
	return false


func _report() -> void:
	print("HUDBENCH: window %s" % root.size)
	assert(root.size == SIZE)
	var base: Vector3 = _sums[&"none"] / _sums[&"none"].z
	for screen: StringName in _sums:
		var mean: Vector3 = _sums[screen] / _sums[screen].z
		print(
			(
				"HUDBENCH: %-8s frame %.3f ms (+%.3f), gpu %.3f ms (+%.3f), %d frames"
				% [screen, mean.x, mean.x - base.x, mean.y, mean.y - base.y, _sums[screen].z]
			)
		)
