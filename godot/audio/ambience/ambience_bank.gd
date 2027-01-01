extends RefCounted
## Calcule des sons dans des fils de travail et les garde sur disque d'un lancement à l'autre.
## Ce qui est prêt est partagé par toutes les instances et gardé jusqu'à `shutdown()` : un retour
## sur la rive ne relit ni ne recalcule rien.

const Voices := preload("res://audio/ambience/ambience_voices.gd")
## Dossier à part : le cache de la phase cellule efface ce qu'il ne reconnaît pas.
const CACHE_DIR := "user://audio_cache_ambience"
## À augmenter quand une recette change.
const VERSION := 3
## Fichiers dont dépendent les sons : les appels de faune passent par la voix des créatures.
const SOURCES: Array[String] = [
	"res://audio/ambience/ambience_voices.gd",
	"res://audio/ambience/motion_voices.gd",
	"res://audio/ambience/open_voices.gd",
	"res://audio/ambience/bite_voices.gd",
	"res://audio/voice/voice_synth.gd",
	"res://audio/voice/voice_body.gd",
	"res://audio/voice/voice_gestures.gd",
	"res://audio/sound_canvas.gd",
	"res://audio/sound_voices.gd",
]

## Part des places de basse priorité que la banque peut prendre : le reste va aux arbres et aux
## voix, qui passent par la même file.
const LOW_SHARE := 0.5

## Sons demandés sans être prêts, pour les preuves : nom → vrai s'il est bien dans une liste. Tenu
## en version de développement seulement.
static var missed := {}
static var _streams := {}
## Sons déjà demandés : jamais deux fois le même.
static var _queued := {}
static var _mutex := Mutex.new()
## Ce qui reste à calculer, dans l'ordre des demandes. Partagé avec les fils : sous `_mutex`.
static var _waiting: Array[String] = []
## Tâches qui vident `_waiting` en ce moment : sous `_mutex`.
static var _running := 0
static var _groups: Array[int] = []
static var _key := ""

var _names: Array[String] = []


## Demande des sons sans en attendre aucun (préchauffage dès le menu). Priorité basse, dans l'ordre
## donné, à la suite de ce qui est déjà demandé.
static func prepare(names: Array[String]) -> void:
	_open()
	_join_done()
	var batch: Array[String] = []
	for name: String in names:
		if not _queued.has(name):
			_queued[name] = true
			batch.append(name)
	if batch.is_empty():
		return
	_mutex.lock()
	_waiting.append_array(batch)
	var more := mini(workers(), _waiting.size()) - _running
	_running += maxi(more, 0)
	_mutex.unlock()
	if more > 0:
		_groups.append(WorkerThreadPool.add_group_task(_work, more, more, false, "ambience bank"))


## Fils que la banque occupe au plus : la moitié des places de basse priorité, une au moins.
static func workers() -> int:
	var threads := int(ProjectSettings.get_setting("threading/worker_pool/max_threads", -1))
	if threads < 1:
		threads = OS.get_processor_count()
	var ratio := float(
		ProjectSettings.get_setting("threading/worker_pool/low_priority_thread_ratio", 0.3)
	)
	return maxi(int(int(threads * ratio) * LOW_SHARE), 1)


## À la fermeture du jeu seulement : abandonne les sons pas commencés et rend la mémoire.
static func shutdown() -> void:
	_mutex.lock()
	_waiting.clear()
	_mutex.unlock()
	for group in _groups:
		WorkerThreadPool.wait_for_group_task_completion(group)
	_groups.clear()
	_streams.clear()
	_queued.clear()
	missed.clear()
	_key = ""


func start(names: Array[String]) -> void:
	_names = names
	prepare(names)


func is_complete() -> bool:
	_join_done()
	_mutex.lock()
	var done := _names.all(func(name: String) -> bool: return _streams.has(name))
	_mutex.unlock()
	return done


## Null tant que le son n'est pas prêt. Un son que personne n'a mis dans une liste ne viendra
## jamais : il s'annonce une fois, en version de développement.
func fetch(name: String) -> AudioStreamWAV:
	_mutex.lock()
	var stream: AudioStreamWAV = _streams.get(name)
	_mutex.unlock()
	if stream == null and OS.is_debug_build() and not missed.has(name):
		missed[name] = _queued.has(name)
		if not missed[name]:
			push_warning("AmbienceBank: '%s' is played but in no list, it stays silent" % name)
	return stream


## À appeler avant de libérer le nœud. La banque étant partagée, rien n'est abandonné.
func cancel() -> void:
	_names = []
	_join_done()


static func _open() -> void:
	if _key != "":
		return
	_key = "v%d" % VERSION
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	# Une seule empreinte pour toutes les sources : le nom de fichier reste court.
	var prints := ""
	for source in SOURCES:
		if FileAccess.file_exists(source):
			prints += FileAccess.get_md5(source)
	if prints != "":
		_key += "_" + prints.md5_text().left(8)
	_clean()


## Garde les sons de cette empreinte et de la dernière autre à avoir servi : deux copies du projet
## au code différent ne s'effacent plus l'une l'autre. Un fichier `<empreinte>.used`, réécrit à
## chaque ouverture, date l'usage ; sans lui, c'est la dernière écriture d'un son qui compte.
static func _clean() -> void:
	var mark := FileAccess.open("%s/%s.used" % [CACHE_DIR, _key], FileAccess.WRITE)
	if mark != null:
		mark.store_string(_key)
		mark.close()
	var others := {}
	for file in DirAccess.get_files_at(CACHE_DIR):
		if file.contains(".tmp."):
			continue
		var stem := file.get_basename()
		var key := stem if file.get_extension() == "used" else stem.get_extension()
		if key != _key:
			others.get_or_add(key, []).append(file)
	if others.size() < 2:
		return
	var kept := ""
	var newest := -1
	for key: String in others:
		var used := 0
		var marker := key + ".used"
		for file: String in [marker] if others[key].has(marker) else others[key]:
			used = maxi(used, FileAccess.get_modified_time(CACHE_DIR.path_join(file)))
		if used > newest:
			newest = used
			kept = key
	for key: String in others:
		if key == kept:
			continue
		for file: String in others[key]:
			DirAccess.remove_absolute(CACHE_DIR.path_join(file))


static func _join_done() -> void:
	for i in range(_groups.size() - 1, -1, -1):
		if WorkerThreadPool.is_group_task_completed(_groups[i]):
			WorkerThreadPool.wait_for_group_task_completion(_groups[i])
			_groups.remove_at(i)


## Une place : prend le premier son en attente, le fait, recommence. L'arrêt se décide sous le
## verrou, pour qu'une demande arrivée au même moment ne reste pas sans personne.
## À lancer par `add_group_task`, jamais par `add_task` : dans une tâche seule,
## `ResourceLoader.load` rend souvent `null` sans erreur (constaté avec Godot 4.8), et un cache
## plein serait recalculé.
static func _work(_place: int) -> void:
	while true:
		_mutex.lock()
		if _waiting.is_empty():
			_running -= 1
			_mutex.unlock()
			return
		var name: String = _waiting.pop_front()
		_mutex.unlock()
		_make(name)


static func _make(name: String) -> void:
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
