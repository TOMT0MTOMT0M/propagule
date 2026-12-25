extends RefCounted
## Calcule des sons dans des fils de travail et les garde sur disque d'un lancement à l'autre.
## Ce qui est prêt est partagé par toutes les instances et gardé jusqu'à `shutdown()` : un retour
## sur la rive ne relit ni ne recalcule rien.

const Voices := preload("res://audio/ambience/ambience_voices.gd")
## Dossier à part : le cache de la phase cellule efface ce qu'il ne reconnaît pas.
const CACHE_DIR := "user://audio_cache_ambience"
## À augmenter quand une recette change.
const VERSION := 2
## Fichiers dont dépendent les sons : les appels de faune passent par la voix des créatures.
const SOURCES: Array[String] = [
	"res://audio/ambience/ambience_voices.gd",
	"res://audio/ambience/motion_voices.gd",
	"res://audio/ambience/open_voices.gd",
	"res://audio/voice/voice_synth.gd",
	"res://audio/voice/voice_body.gd",
	"res://audio/voice/voice_gestures.gd",
	"res://audio/sound_canvas.gd",
	"res://audio/sound_voices.gd",
]

static var _streams := {}
## Sons déjà demandés à un fil de travail : jamais deux fois le même.
static var _queued := {}
static var _mutex := Mutex.new()
static var _groups: Array[int] = []
static var _cancelled := false
static var _key := ""

var _names: Array[String] = []


## Demande des sons sans en attendre aucun (préchauffage dès le menu). Priorité basse.
static func prepare(names: Array[String]) -> void:
	_open()
	var batch: Array[String] = []
	for name: String in names:
		if not _queued.has(name):
			_queued[name] = true
			batch.append(name)
	if batch.is_empty():
		return
	_groups.append(
		WorkerThreadPool.add_group_task(_make.bind(batch), batch.size(), -1, false, "ambience bank")
	)


## À la fermeture du jeu seulement : abandonne les sons pas commencés et rend la mémoire.
static func shutdown() -> void:
	_cancelled = true
	for group in _groups:
		WorkerThreadPool.wait_for_group_task_completion(group)
	_groups.clear()
	_streams.clear()
	_queued.clear()
	_key = ""
	_cancelled = false


func start(names: Array[String]) -> void:
	_names = names
	prepare(names)


func is_complete() -> bool:
	_join_done()
	_mutex.lock()
	var done := _names.all(func(name: String) -> bool: return _streams.has(name))
	_mutex.unlock()
	return done


## Null tant que le son n'est pas prêt.
func fetch(name: String) -> AudioStreamWAV:
	_mutex.lock()
	var stream: AudioStreamWAV = _streams.get(name)
	_mutex.unlock()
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
	# Les rendus d'anciennes recettes ne serviront plus.
	for file in DirAccess.get_files_at(CACHE_DIR):
		if not file.contains(_key) and not file.contains(".tmp."):
			DirAccess.remove_absolute(CACHE_DIR.path_join(file))


static func _join_done() -> void:
	for i in range(_groups.size() - 1, -1, -1):
		if WorkerThreadPool.is_group_task_completed(_groups[i]):
			WorkerThreadPool.wait_for_group_task_completion(_groups[i])
			_groups.remove_at(i)


static func _make(index: int, batch: Array[String]) -> void:
	if _cancelled:
		return
	var name := batch[index]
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
