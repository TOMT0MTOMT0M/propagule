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
	drop_stale_files(CACHE_DIR, _key)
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
	if not is_instance_valid(stream):
		stream = Voices.render(name)
		_keep(stream, name, path)
	_mutex.lock()
	_streams[name] = stream
	_mutex.unlock()


## Garde l'empreinte en cours et la plus récente des autres : deux versions du jeu lancées tour à
## tour ne se vident pas le cache. Sert aussi à la Trame. Fichiers : `<nom>.<empreinte>.res`.
static func drop_stale_files(folder: String, key: String) -> void:
	var others := {}
	for file in DirAccess.get_files_at(folder):
		if file.contains(".tmp.") or file.get_slice(".", 1) == key:
			continue
		var stamp := file.get_slice(".", 1) if file.get_slice_count(".") == 3 else ""
		others.get_or_add(stamp, []).append(file)
	var spared := ""
	var newest := -1
	for stamp: String in others:
		if stamp == "":
			continue
		for file: String in others[stamp]:
			var written := FileAccess.get_modified_time(folder.path_join(file))
			if written > newest:
				newest = written
				spared = stamp
	for stamp: String in others:
		if stamp == "" or stamp != spared:
			for file: String in others[stamp]:
				DirAccess.remove_absolute(folder.path_join(file))


## Écriture puis renommage, avec un brouillon par processus et par fil. Si le disque refuse, rien
## n'est signalé : le son reste en mémoire et sera refait au prochain lancement.
static func _keep(stream: AudioStreamWAV, name: String, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var draft := (
		"%s/%s.%d.%d.tmp.res" % [CACHE_DIR, name, OS.get_process_id(), OS.get_thread_caller_id()]
	)
	var probe := FileAccess.open(draft, FileAccess.WRITE)
	if not is_instance_valid(probe):
		return
	probe.close()
	if ResourceSaver.save(stream, draft) != OK or DirAccess.rename_absolute(draft, path) != OK:
		DirAccess.remove_absolute(draft)
