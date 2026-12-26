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
var _groups: Array[int] = []
var _urgent := 0
var _cancelled := false
var _key := "v%d" % VERSION


## Les notes de la première mesure d'une scène.
static func opening_names(scene: StringName, tier: int) -> Array[String]:
	var names: Array[String] = []
	for note: Dictionary in Score.bar(scene, 0, 0, tier, false):
		names.append(Instruments.name_of(note.inst, note.midi, note.beats))
	return names


## Ce qu'il faut pour que le titre chante tout de suite : sa première mesure, et la goutte.
static func urgent() -> Array[String]:
	var names: Array[String] = []
	# Jamais deux fois le même nom : deux tâches ne doivent pas rendre la même note.
	for name: String in (
		opening_names(&"menu", 3) + opening_names(&"globe", 3) + opening_names(&"germ", 3)
	):
		if not names.has(name):
			names.append(name)
	return names


## Les quatre notes à la harpe d'abord (le menu s'ouvre dessus), puis l'ordre des scènes.
## `open` : seulement ce que joue le monde ouvert (ses scènes et la mort, sans signature).
static func needed(open := false) -> Array[String]:
	var asked := [] if open else Motif.phrase("harp", 0.0, 0.0)
	for scene: StringName in Score.CYCLES:
		if open != (scene in Score.OPEN) and not (open and scene == &"death"):
			continue
		for turn in 2:
			for index in maxi(Score.CYCLES[scene], 12):
				for tier in [3, 5]:
					var bar := Score.bar(scene, index, turn, tier, true)
					asked.append_array(bar)
					if scene in Score.THINNED:
						asked.append_array(Score.heavy(bar))
	for signature in [] if open else Score.SIGNATURES:
		asked.append_array(Score.signature(signature).notes)
	var names: Array[String] = []
	for note: Dictionary in asked:
		var name := Instruments.name_of(note.inst, note.midi, note.beats)
		if not names.has(name):
			names.append(name)
	for name: String in {} if open else Instruments.SIGNATURES:
		names.append(name)
	return names


## `open` : la banque du monde ouvert, rendue en basse priorité (la musique y entre après un long
## silence, le reste du monde passe devant).
func start(open := false) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	for path in SOURCES:
		if FileAccess.file_exists(path):
			_key += "_" + FileAccess.get_md5(path).left(8)
	for file in DirAccess.get_files_at(CACHE_DIR):
		if not file.contains(_key) and not file.contains(".tmp."):
			DirAccess.remove_absolute(CACHE_DIR.path_join(file))
	var first := needed(true) if open else urgent()
	var rest: Array[String] = []
	for name: String in needed(open):
		if not first.has(name):
			rest.append(name)
	_names = first + rest
	_urgent = first.size()
	# Les notes urgentes d'abord, seules : le reste ne leur dispute pas le processeur.
	_groups = [WorkerThreadPool.add_group_task(_make, _urgent, -1, not open, "music bank, title")]


## À appeler à chaque image : lance le rendu de fond une fois les notes urgentes prêtes.
func pump() -> void:
	if _groups.size() != 1 or _urgent == _names.size():
		return
	if not WorkerThreadPool.is_group_task_completed(_groups[0]):
		return
	_groups.append(
		WorkerThreadPool.add_group_task(
			func(i: int) -> void: _make(_urgent + i),
			_names.size() - _urgent,
			-1,
			false,
			"music bank"
		)
	)


func is_complete() -> bool:
	pump()
	_mutex.lock()
	var done := _streams.size() == _names.size()
	_mutex.unlock()
	return done


## Vrai quand toutes ces notes sont prêtes.
func has_all(names: Array[String]) -> bool:
	return names.all(func(name: String) -> bool: return fetch(name) != null)


## Null tant que la note n'est pas prête.
func fetch(name: String) -> AudioStreamWAV:
	_mutex.lock()
	var stream: AudioStreamWAV = _streams.get(name)
	_mutex.unlock()
	return stream


## À appeler avant de libérer le nœud.
func cancel() -> void:
	_cancelled = true
	for group in _groups:
		WorkerThreadPool.wait_for_group_task_completion(group)
	_groups.clear()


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
