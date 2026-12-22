extends RefCounted
## Rend toutes les notes de la partition dans des fils de travail et les garde sur disque. La
## liste vient de la partition elle-même : on la parcourt et l'on note ce qu'elle demande.

const Instruments := preload("res://audio/music/instruments.gd")
const Motif := preload("res://audio/music/motif.gd")
const Score := preload("res://audio/music/score.gd")

const CACHE_DIR := "user://audio_cache_music"
## À augmenter quand un instrument change (dans un export, les sources ne sont pas lisibles).
const VERSION := 1
const SOURCES: Array[String] = ["res://audio/music/instruments.gd", "res://audio/music/motif.gd"]

var _names: Array[String] = []
var _streams := {}
var _mutex := Mutex.new()
var _group := -1
var _cancelled := false
var _key := "v%d" % VERSION


## Les quatre notes à la harpe d'abord (le menu s'ouvre dessus), puis l'ordre des scènes.
static func needed() -> Array[String]:
	var asked := Motif.phrase("harp", 0.0, 0.0)
	for scene: StringName in Score.CYCLES:
		for turn in 2:
			for index in maxi(Score.CYCLES[scene], 12):
				for tier in [3, 5]:
					asked.append_array(Score.bar(scene, index, turn, tier, true))
	var names: Array[String] = []
	for note: Dictionary in asked:
		var name := Instruments.name_of(note.inst, note.midi, note.beats)
		if not names.has(name):
			names.append(name)
	for name: String in Instruments.SIGNATURES:
		names.append(name)
	return names


func start() -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	for path in SOURCES:
		if FileAccess.file_exists(path):
			_key += "_" + FileAccess.get_md5(path).left(8)
	for file in DirAccess.get_files_at(CACHE_DIR):
		if not file.contains(_key) and not file.contains(".tmp."):
			DirAccess.remove_absolute(CACHE_DIR.path_join(file))
	_names = needed()
	_group = WorkerThreadPool.add_group_task(_make, _names.size(), -1, false, "music bank")


func is_complete() -> bool:
	_mutex.lock()
	var done := _streams.size() == _names.size()
	_mutex.unlock()
	return done


## Null tant que la note n'est pas prête.
func fetch(name: String) -> AudioStreamWAV:
	_mutex.lock()
	var stream: AudioStreamWAV = _streams.get(name)
	_mutex.unlock()
	return stream


## À appeler avant de libérer le nœud.
func cancel() -> void:
	_cancelled = true
	if _group != -1:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1


func _make(index: int) -> void:
	if _cancelled:
		return
	var name := _names[index]
	var path := "%s/%s.%s.res" % [CACHE_DIR, name, _key]
	var stream: AudioStreamWAV
	if FileAccess.file_exists(path):
		stream = ResourceLoader.load(path, "AudioStreamWAV", ResourceLoader.CACHE_MODE_IGNORE)
	if stream == null:
		stream = Instruments.render(name)
		var draft := "%s/%s.%d.tmp.res" % [CACHE_DIR, name, OS.get_process_id()]
		if ResourceSaver.save(stream, draft) == OK:
			DirAccess.rename_absolute(draft, path)
	_mutex.lock()
	_streams[name] = stream
	_mutex.unlock()
