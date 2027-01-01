extends Node
## Le son de la Trame : écran de composition et construction du corps. Les sons sont calculés une
## fois, dans des fils de travail, puis gardés sur disque et en mémoire d'une ouverture à l'autre.
## Tout appel avant que la banque soit prête est sans effet.
## Charger par `preload("res://audio/trame/trame_sound.gd")` puis `add_child(...new())`.

## La demi-seconde de silence est passée : l'appelant joue la première inspiration.
signal breath_wanted

const Mix := preload("res://audio/trame/trame_mix.gd")
const Voices := preload("res://audio/trame/trame_voices.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Bank := preload("res://audio/sound_bank.gd")

## Dossier à part : chaque banque efface du sien ce qu'elle ne reconnaît pas.
const CACHE_DIR := "user://audio_cache_trame"
## À augmenter quand une recette change (dans un export, les sources ne sont pas lisibles).
const VERSION := 1
const SOURCES: Array[String] = ["res://audio/trame/trame_voices.gd", "res://audio/sound_canvas.gd"]

const SKIN_BUS := &"TrameSkin"
const POOL := 12
const SILENT := 0.001
const BUILD_PREFIXES: Array[String] = ["bone_", "part_"]

static var _names: Array[String] = []
static var _streams := {}
static var _mutex := Mutex.new()
static var _groups: Array[int] = []
## Numéro du rendu en cours : le changer fait abandonner les sons pas encore commencés.
static var _run := 0
## Écrans ouverts : le dernier qui se ferme abandonne le rendu.
static var _users := 0
static var _key := ""

var _mix := Mix.new()
var _ready_to_play := false
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _layers := {}
var _filter: AudioEffectLowPassFilter


func _enter_tree() -> void:
	_users += 1
	_prepare(get_tree().root)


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


## Ne bloque pas : un son déjà commencé finit dans son fil et servira à la prochaine ouverture.
func _exit_tree() -> void:
	_users -= 1
	if _users == 0:
		_run += 1
	_join_done()


func _process(delta: float) -> void:
	if not _ready_to_play and _is_complete():
		for layer in Voices.LAYERS:
			_layers[layer].stream = _streams["loop_%s" % layer]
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


## Demande les sons qui manquent, en basse priorité : disque d'abord, calcul sinon.
static func _prepare(root: Window) -> void:
	if not root.tree_exiting.is_connected(_shutdown):
		root.tree_exiting.connect(_shutdown)
	if _key == "":
		_names = Voices.names()
		_key = "v%d" % VERSION
		var prints := ""
		for source in SOURCES:
			if FileAccess.file_exists(source):
				prints += FileAccess.get_md5(source)
		if prints != "":
			_key += "_" + prints.md5_text().left(8)
		DirAccess.make_dir_recursive_absolute(CACHE_DIR)
		Bank.drop_stale_files(CACHE_DIR, _key)
	_mutex.lock()
	var missing := _names.filter(func(name: String) -> bool: return not _streams.has(name))
	_mutex.unlock()
	# Un second écran ouvert en même temps profite du rendu du premier.
	if missing.is_empty() or _users > 1:
		return
	_groups.append(
		WorkerThreadPool.add_group_task(
			_make.bind(_run, missing), missing.size(), -1, false, "trame sounds"
		)
	)


static func _is_complete() -> bool:
	_mutex.lock()
	var done := _streams.size() == _names.size()
	_mutex.unlock()
	if done:
		_join_done()
	return done


static func _join_done() -> void:
	for i in range(_groups.size() - 1, -1, -1):
		if WorkerThreadPool.is_group_task_completed(_groups[i]):
			WorkerThreadPool.wait_for_group_task_completion(_groups[i])
			_groups.remove_at(i)


## En quittant le jeu : attend au plus les sons déjà commencés, puis rend la mémoire.
static func _shutdown() -> void:
	_run += 1
	for group in _groups:
		WorkerThreadPool.wait_for_group_task_completion(group)
	_groups.clear()
	_streams.clear()
	_key = ""


static func _make(index: int, run: int, names: Array) -> void:
	if run != _run:
		return
	var name: String = names[index]
	var path := "%s/%s.%s.res" % [CACHE_DIR, name, _key]
	var stream: AudioStreamWAV
	if FileAccess.file_exists(path):
		stream = ResourceLoader.load(path, "AudioStreamWAV", ResourceLoader.CACHE_MODE_IGNORE)
	if not is_instance_valid(stream):
		stream = Voices.render(name)
		_keep(stream, name, path)
	_mutex.lock()
	# Un rendu abandonné peut finir après le suivant : le premier arrivé reste.
	if not _streams.has(name):
		_streams[name] = stream
	_mutex.unlock()


## Écriture puis renommage, avec un brouillon par processus et par fil. Si le disque refuse, rien
## n'est signalé : le son reste en mémoire et sera refait au prochain lancement.
static func _keep(stream: AudioStreamWAV, name: String, path: String) -> void:
	var draft := (
		"%s/%s.%d.%d.tmp.res" % [CACHE_DIR, name, OS.get_process_id(), OS.get_thread_caller_id()]
	)
	var probe := FileAccess.open(draft, FileAccess.WRITE)
	if not is_instance_valid(probe):
		return
	probe.close()
	if ResourceSaver.save(stream, draft) != OK or DirAccess.rename_absolute(draft, path) != OK:
		DirAccess.remove_absolute(draft)


## La construction va sur le bus des événements, l'écran sur celui de l'interface.
func _flush() -> void:
	if _ready_to_play:
		for cue: Array in _mix.cues:
			var player := _pool[_next]
			_next = (_next + 1) % POOL
			player.stream = _streams[cue[0]]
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
