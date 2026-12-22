extends RefCounted
## Fabrique tous les sons une fois, dans des fils de travail, et les garde en cache sur disque
## (`user://audio_cache`). Les lancements suivants les relisent.

const Voices := preload("res://audio/sound_voices.gd")
const CACHE_DIR := "user://audio_cache"
## À augmenter quand une recette change (dans un export, les sources ne sont pas lisibles).
const VERSION := 3
const SOURCES: Array[String] = ["res://audio/sound_voices.gd", "res://audio/sound_canvas.gd"]

var _streams := {}
var _mutex := Mutex.new()
var _group := -1
var _cancelled := false
var _key := ""


func start() -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	_key = "v%d" % VERSION
	for path in SOURCES:
		if FileAccess.file_exists(path):
			_key += "_" + FileAccess.get_md5(path).left(8)
	_drop_stale_files()
	_group = WorkerThreadPool.add_group_task(_make, Voices.NAMES.size(), -1, false, "sound bank")


func is_complete() -> bool:
	if _group == -1:
		return _streams.size() == Voices.NAMES.size()
	if not WorkerThreadPool.is_group_task_completed(_group):
		return false
	_join()
	return true


## Null tant que le son n'est pas prêt.
func fetch(name: String) -> AudioStreamWAV:
	_mutex.lock()
	var stream: AudioStreamWAV = _streams.get(name)
	_mutex.unlock()
	return stream


## À appeler avant de quitter : les sons pas encore commencés sont abandonnés.
func cancel() -> void:
	_cancelled = true
	if _group != -1:
		_join()


func _join() -> void:
	WorkerThreadPool.wait_for_group_task_completion(_group)
	_group = -1


func _make(index: int) -> void:
	if _cancelled:
		return
	var name := Voices.NAMES[index]
	var path := "%s/%s.%s.res" % [CACHE_DIR, name, _key]
	var stream: AudioStreamWAV
	if FileAccess.file_exists(path):
		stream = ResourceLoader.load(path, "AudioStreamWAV", ResourceLoader.CACHE_MODE_IGNORE)
	if stream == null:
		stream = Voices.render(name)
		_keep(stream, name, path)
	_mutex.lock()
	_streams[name] = stream
	_mutex.unlock()


func _drop_stale_files() -> void:
	for file in DirAccess.get_files_at(CACHE_DIR):
		if not file.contains(_key) and not file.contains(".tmp."):
			DirAccess.remove_absolute(CACHE_DIR.path_join(file))


## Écriture puis renommage, avec un brouillon par processus et par fil. Si le disque refuse, rien
## n'est signalé : le son reste en mémoire et sera refait au prochain lancement.
static func _keep(stream: AudioStreamWAV, name: String, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var draft := (
		"%s/%s.%d.%d.tmp.res" % [CACHE_DIR, name, OS.get_process_id(), OS.get_thread_caller_id()]
	)
	var probe := FileAccess.open(draft, FileAccess.WRITE)
	if probe == null:
		return
	probe.close()
	if ResourceSaver.save(stream, draft) != OK or DirAccess.rename_absolute(draft, path) != OK:
		DirAccess.remove_absolute(draft)
