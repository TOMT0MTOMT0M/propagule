extends RefCounted
## Rend les notes de la partition dans des fils de travail, morceau par morceau, à la demande, et
## les garde sur disque. La liste d'un morceau vient de la partition elle-même : on la parcourt et
## l'on note ce qu'elle demande.

const Instruments := preload("res://audio/music/instruments.gd")
const Motif := preload("res://audio/music/motif.gd")
const Score := preload("res://audio/music/score.gd")
const SoundBank := preload("res://audio/sound_bank.gd")

const CACHE_DIR := "user://audio_cache_music"
## Nœud sous la racine qui rend la mémoire à la fermeture.
const KEEPER := "MusicKeeper"
## À augmenter quand un instrument change (dans un export, les sources ne sont pas lisibles).
const VERSION := 2
const SOURCES: Array[String] = ["res://audio/music/instruments.gd", "res://audio/music/motif.gd"]

## Un morceau est une scène de `Score.CYCLES` ou une signature. Ce que jouent le menu et la cellule,
## jusqu'à la première inspiration, est demandé au départ ; la rive et le monde ouvert, à l'arrivée.
const START: Array[StringName] = [
	&"menu",
	&"globe",
	&"germ",
	&"emergence",
	&"danger",
	&"death",
	&"first_breath",
	&"sig_organelle",
	&"sig_division",
	&"sig_deposit",
]
const SHORE: Array[StringName] = [
	&"day",
	&"dusk",
	&"night",
	&"den",
	&"charge",
	&"flight",
	&"under",
	&"dawn",
	&"brood",
	&"chosen",
	&"sig_night",
]
const OPEN: Array[StringName] = [
	&"open_day", &"open_dusk", &"open_night", &"open_den", &"open_alarm", &"death"
]

## Tout est partagé et gardé jusqu'à `shutdown()` : aller du menu au monde ouvert et en revenir ne
## relit ni ne reparcourt rien.
static var _streams := {}
## Notes déjà demandées à un fil de travail : jamais deux fois la même.
static var _queued := {}
## Morceau -> ses notes, dans l'ordre de la partition.
static var _lists := {}
static var _mutex := Mutex.new()
static var _groups: Array[int] = []
## Le groupe des notes urgentes, et les lots qui attendent sa fin.
static var _title := -1
static var _waiting: Array[Array] = []
static var _cancelled := false
static var _key := ""


## Les notes de la première mesure d'une scène.
static func opening_names(scene: StringName, tier: int) -> Array[String]:
	return _names(Score.bar(scene, 0, 0, tier, false))


## Ce qu'il faut pour que le titre chante tout de suite : sa première mesure, et la goutte.
static func urgent() -> Array[String]:
	return _once(opening_names(&"menu", 3) + opening_names(&"globe", 3) + opening_names(&"germ", 3))


## Toutes les notes d'un morceau : deux tours, douze mesures au moins, avec et sans forte pluie.
static func names_of(piece: StringName) -> Array[String]:
	if _lists.has(piece):
		return _lists[piece]
	var names: Array[String] = []
	if Score.CYCLES.has(piece):
		var asked := []
		for turn in 2:
			for index in maxi(Score.CYCLES[piece], 12):
				for tier in [3, 5]:
					var bar := Score.bar(piece, index, turn, tier, true)
					asked.append_array(bar)
					if piece in Score.THINNED:
						asked.append_array(Score.heavy(bar))
		names = _once(_names(asked))
		if piece in Score.RETURNING:
			for name in names.duplicate():
				if name in Instruments.SECOND_STROKES:
					names.append(Instruments.second_stroke(name))
	elif piece in Score.SIGNATURES:
		names = _once(_names(Score.signature(piece).notes))
	elif Instruments.SIGNATURES.has(String(piece)):
		names = [String(piece)]
	_lists[piece] = names
	return names


static func _names(notes: Array) -> Array[String]:
	var names: Array[String] = []
	for note: Dictionary in notes:
		names.append(Instruments.name_of(note.inst, note.midi, note.beats))
	return names


static func _once(names: Array[String]) -> Array[String]:
	var seen := {}
	for name in names:
		seen[name] = true
	var out: Array[String] = []
	out.assign(seen.keys())
	return out


## Au départ. `open` : le monde ouvert, sans rien d'urgent (sa musique entre après un long silence,
## le reste du monde passe devant).
func start(open := false) -> void:
	if open:
		want(OPEN)
		return
	# Les notes urgentes d'abord, seules : le reste ne leur dispute pas le processeur.
	var first := _fresh(urgent())
	if not first.is_empty():
		_title = _launch(first, true)
	want(START)


## Demande des morceaux, un lot de basse priorité par morceau, dans l'ordre. Déjà demandés, ils ne
## coûtent rien.
func want(pieces: Array[StringName]) -> void:
	for piece in pieces:
		var batch := _fresh(names_of(piece))
		if batch.is_empty():
			continue
		if _title == -1:
			_launch(batch, false)
		else:
			_waiting.append(batch)


## À appeler à chaque image : lance le rendu de fond une fois les notes urgentes prêtes.
func pump() -> void:
	for i in range(_groups.size() - 1, -1, -1):
		var group := _groups[i]
		if WorkerThreadPool.is_group_task_completed(group):
			WorkerThreadPool.wait_for_group_task_completion(group)
			_groups.remove_at(i)
			if group == _title:
				_title = -1
	if _title == -1:
		for batch: Array[String] in _waiting:
			_launch(batch, false)
		_waiting.clear()


## Vrai quand tout ce qui a été demandé est prêt.
func is_complete() -> bool:
	pump()
	_mutex.lock()
	var done := _streams.size() == _queued.size()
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


## La banque se vide quand `root` se ferme, donc avec le jeu, et non à un changement de scène.
static func close_with(root: Node) -> void:
	if root.has_node(KEEPER):
		return
	var keeper := Node.new()
	keeper.name = KEEPER
	keeper.tree_exiting.connect(shutdown)
	root.add_child(keeper)


## À la fermeture du jeu : abandonne les notes pas commencées et rend la mémoire.
static func shutdown() -> void:
	_cancelled = true
	for group in _groups:
		WorkerThreadPool.wait_for_group_task_completion(group)
	_groups.clear()
	_waiting.clear()
	_streams.clear()
	_queued.clear()
	_lists.clear()
	_title = -1
	_key = ""
	_cancelled = false


## Celles que personne n'a encore demandées, marquées comme demandées.
static func _fresh(names: Array[String]) -> Array[String]:
	var batch: Array[String] = []
	for name in names:
		if not _queued.has(name):
			_queued[name] = true
			batch.append(name)
	return batch


static func _launch(batch: Array[String], first: bool) -> int:
	_open_cache()
	var group := WorkerThreadPool.add_group_task(
		_make.bind(batch), batch.size(), -1, first, "music bank"
	)
	_groups.append(group)
	return group


static func _open_cache() -> void:
	if _key != "":
		return
	_key = "v%d" % VERSION
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	for path in SOURCES:
		if FileAccess.file_exists(path):
			_key += "_" + FileAccess.get_md5(path).left(8)
	SoundBank.drop_stale_files(CACHE_DIR, _key)


static func _make(index: int, batch: Array[String]) -> void:
	if _cancelled:
		return
	var name := batch[index]
	var path := "%s/%s.%s.res" % [CACHE_DIR, name, _key]
	var stream: AudioStreamWAV
	if FileAccess.file_exists(path):
		stream = ResourceLoader.load(path, "AudioStreamWAV", ResourceLoader.CACHE_MODE_IGNORE)
	if not is_instance_valid(stream):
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
	if not is_instance_valid(probe):
		return
	probe.close()
	if ResourceSaver.save(stream, draft) != OK or DirAccess.rename_absolute(draft, path) != OK:
		DirAccess.remove_absolute(draft)
