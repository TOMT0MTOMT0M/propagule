extends Node
## De quoi est faite chaque image du ruban (`--ribbon-passes`) : temps des scripts, de la physique,
## du rendu, et temps de carte de chaque passe du moteur. Les repères par passe exigent un débogueur
## branché : `--remote-debug tcp://127.0.0.1:6017` et `scripts/debug-sink.py`.
##
## La carte rend ses temps quelques images plus tard, avec le numéro de l'image mesurée : chaque
## lecture est rangée dans la ligne de cette image-là, pas dans celle de l'image courante.

## Une ligne par image : numéro -> {nom : ms}.
var rows := {}

var _device := RenderingServer.get_rendering_device()
var _frame := 0
var _entered := 0
var _physics_at := 0
var _process_at := 0
var _draw_at := 0
var _last_read := -1


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if EngineDebugger.has_profiler("visual"):
		EngineDebugger.profiler_enable("visual", true)
	else:
		push_warning("RUBAN: no debugger, engine passes are not timed")
	get_tree().physics_frame.connect(_on_physics)
	get_tree().process_frame.connect(_on_process)
	RenderingServer.frame_pre_draw.connect(_on_draw)
	RenderingServer.frame_post_draw.connect(_on_drawn)


func row(frame: int) -> Dictionary:
	if not rows.has(frame):
		rows[frame] = {}
	return rows[frame]


func _on_physics() -> void:
	if _physics_at == 0:
		_physics_at = Time.get_ticks_usec()


func _on_process() -> void:
	var now := Time.get_ticks_usec()
	_frame = Engine.get_frames_drawn()
	var mine := row(_frame)
	mine["ticks"] = Engine.get_physics_frames()
	if _physics_at > 0:
		mine["cpu.physics"] = (now - _physics_at) / 1000.0
	if _entered > 0:
		row(_frame - 1)["frame"] = (now - _entered) / 1000.0
	_physics_at = 0
	_entered = now
	_process_at = now


func _on_draw() -> void:
	_draw_at = Time.get_ticks_usec()
	row(_frame)["cpu.scripts"] = (_draw_at - _process_at) / 1000.0


func _on_drawn() -> void:
	var now := Time.get_ticks_usec()
	var mine := row(_frame)
	mine["cpu.render"] = (now - _draw_at) / 1000.0
	mine["cpu.setup"] = RenderingServer.get_frame_setup_time_cpu()
	var view := get_viewport().get_viewport_rid()
	mine["cpu.view"] = RenderingServer.viewport_get_measured_render_time_cpu(view)
	_read(mine)


func _read(mine: Dictionary) -> void:
	var count := _device.get_captured_timestamps_count()
	var frame := _device.get_captured_timestamps_frame()
	if count < 2 or frame == _last_read:
		return
	_last_read = frame
	mine["lag"] = _frame - frame
	var theirs := row(frame)
	var before := _device.get_captured_timestamp_gpu_time(0)
	var first := before
	var before_cpu := _device.get_captured_timestamp_cpu_time(0)
	for i in range(1, count):
		var title := "gpu." + _device.get_captured_timestamp_name(i - 1).strip_edges()
		var now := _device.get_captured_timestamp_gpu_time(i)
		theirs[title] = theirs.get(title, 0.0) + (now - before) / 1000000.0
		var now_cpu := _device.get_captured_timestamp_cpu_time(i)
		var spent := (now_cpu - before_cpu) / 1000.0
		if spent > 0.3:
			var name_cpu := title.replace("gpu.", "draw.")
			theirs[name_cpu] = theirs.get(name_cpu, 0.0) + spent
		before = now
		before_cpu = now_cpu
	theirs["gpu"] = (before - first) / 1000000.0


## Ce que le pilote sait de l'image courante.
func note(facts: Dictionary) -> void:
	row(Engine.get_frames_drawn()).merge(facts)


func write(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	var frames := rows.keys()
	frames.sort()
	for frame: int in frames:
		rows[frame]["n"] = frame
		file.store_line(JSON.stringify(rows[frame]))
