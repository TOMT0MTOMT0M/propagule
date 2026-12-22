extends Node
## Le son de la Trame : écran de composition et construction du corps. Synthétisé au démarrage dans
## un fil de travail ; tout appel avant la fin du rendu est sans effet.
## Charger par `preload("res://audio/trame/trame_sound.gd")` puis `add_child(...new())`.

## La demi-seconde de silence est passée : l'appelant joue la première inspiration.
signal breath_wanted

const Mix := preload("res://audio/trame/trame_mix.gd")
const Voices := preload("res://audio/trame/trame_voices.gd")
const Buses := preload("res://audio/sound_buses.gd")

const SKIN_BUS := &"TrameSkin"
const POOL := 12
const SILENT := 0.001
const BUILD_PREFIXES: Array[String] = ["bone_", "part_"]

var _mix := Mix.new()
var _bank := {}
var _task := -1
var _ready_to_play := false
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _layers := {}
var _filter: AudioEffectLowPassFilter


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Buses.ensure()
	_ensure_skin_bus()
	for i in POOL:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool.append(player)
	for layer in Voices.LAYERS:
		var player := AudioStreamPlayer.new()
		player.bus = SKIN_BUS if layer == &"skin" else Buses.SFX
		add_child(player)
		_layers[layer] = player
	_task = WorkerThreadPool.add_task(Voices.render_all.bind(_bank), false, "trame sounds")


func _exit_tree() -> void:
	_join()


func _process(delta: float) -> void:
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		_join()
		for layer in Voices.LAYERS:
			_layers[layer].stream = _bank["loop_%s" % layer]
		_mix.cues.clear()
		_ready_to_play = true
	if _mix.update(delta):
		breath_wanted.emit()
	if not _ready_to_play:
		return
	_filter.cutoff_hz = _mix.skin_hz
	for layer in Voices.LAYERS:
		_drive(layer, _mix.gains[layer])


func is_ready() -> bool:
	return _ready_to_play


func stage_started(stage_name: StringName) -> void:
	_mix.stage_started(stage_name)


func stage(stage_name: StringName, progress: float) -> void:
	_mix.stage(stage_name, progress)


func stage_finished(stage_name: StringName) -> void:
	_mix.stage_finished(stage_name)


func bone_set(length_m: float, position: Vector3) -> void:
	_mix.bone_set(length_m, position)
	_flush()


func part_set(kind: StringName) -> void:
	_mix.part_set(kind)
	_flush()


func gesture(kind: StringName, cost: float) -> void:
	_mix.gesture(kind, cost)
	_flush()


func refuse() -> void:
	_mix.refuse()
	_flush()


func open() -> void:
	_mix.open()
	_flush()


func close() -> void:
	_mix.close()
	_flush()


func _join() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## La construction va sur le bus des événements, l'écran sur celui de l'interface.
func _flush() -> void:
	if _ready_to_play:
		for cue: Array in _mix.cues:
			var player := _pool[_next]
			_next = (_next + 1) % POOL
			player.stream = _bank[cue[0]]
			player.volume_db = cue[1]
			player.pitch_scale = cue[2]
			player.bus = Buses.UI
			for prefix in BUILD_PREFIXES:
				if String(cue[0]).begins_with(prefix):
					player.bus = Buses.SFX
			player.play()
	_mix.cues.clear()


func _drive(layer: StringName, gain: float) -> void:
	var player: AudioStreamPlayer = _layers[layer]
	if gain < SILENT:
		if player.playing:
			player.stop()
		return
	player.volume_db = Mix.LAYER_DB[layer] + linear_to_db(gain)
	if not player.playing:
		player.play(randf() * player.stream.get_length())


func _ensure_skin_bus() -> void:
	var index := AudioServer.get_bus_index(SKIN_BUS)
	if index == -1:
		index = AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, SKIN_BUS)
		AudioServer.set_bus_send(index, Buses.SFX)
		var effect := AudioEffectLowPassFilter.new()
		effect.cutoff_hz = Mix.SKIN_OPEN_HZ
		effect.resonance = 0.4
		AudioServer.add_bus_effect(index, effect)
	_filter = AudioServer.get_bus_effect(index, 0)
