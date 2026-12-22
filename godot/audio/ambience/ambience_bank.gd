extends RefCounted
## Calcule des sons dans des fils de travail et les garde sur disque d'un lancement à l'autre.

const Voices := preload("res://audio/ambience/ambience_voices.gd")
## Dossier à part : le cache de la phase cellule efface ce qu'il ne reconnaît pas.
const CACHE_DIR := "user://audio_cache_ambience"
## À augmenter quand une recette change.
const VERSION := 1

var _names: Array[String] = []
var _streams := {}
var _mutex := Mutex.new()
var _group := -1
var _cancelled := false
var _key := "v%d" % VERSION


func start(names: Array[String]) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var source := "res://audio/ambience/ambience_voices.gd"
	if FileAccess.file_exists(source):
		_key += "_" + FileAccess.get_md5(source).left(8)
	_names = names
	# Les rendus d'anciennes recettes ne serviront plus.
	for file in DirAccess.get_files_at(CACHE_DIR):
		if not file.contains(_key):
			DirAccess.remove_absolute(CACHE_DIR.path_join(file))
	_group = WorkerThreadPool.add_group_task(_make, names.size(), -1, false, "ambience bank")


func is_complete() -> bool:
	return _streams.size() == _names.size()


## Null tant que le son n'est pas prêt.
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
		stream = Voices.render(name)
		ResourceSaver.save(stream, path)
	_mutex.lock()
	_streams[name] = stream
	_mutex.unlock()
