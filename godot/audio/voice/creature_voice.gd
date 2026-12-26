extends AudioStreamPlayer
## Voix d'un individu. `cry(emotion)` synthétise dans un fil de travail puis joue. Quelques
## variantes par émotion sont gardées en cache ; on ne rejoue jamais la même deux fois de suite.

const Body := preload("res://audio/voice/voice_body.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")

const VARIANTS := 4
const CACHE_LIMIT := 48
const STATES: Array[String] = ["hunger", "cold", "fear", "fatigue"]

var body: Body

var _cache := {}
var _last := {}
var _pending := {}
## Change à chaque `setup` : un cri préparé pour un ancien corps n'est pas joué.
var _generation := 0


## Prend un corps déjà fabriqué (préréglage ou `VoiceBody.from_body`).
func setup(new_body: Body) -> void:
	body = new_body
	_generation += 1
	_cache.clear()
	_last.clear()


## Voix déduite des mesures du corps (clés : voir `voice_body.gd`) et des graines.
func setup_from_body(measures: Dictionary, species_seed: int, individual_seed: int = 0) -> void:
	setup(Body.from_body(measures, species_seed, individual_seed))


## Genre de chasseur (voir `voice_body.gd`), "" pour aucun. Sans effet avant `setup`.
func set_genre(genre: StringName) -> void:
	if body == null or body.genre == genre:
		return
	# Une copie, comme pour l'état ; le cache, lui, ne vaut plus pour ce genre.
	var next: Body = body.copy()
	next.genre = genre
	setup(next)


## État du moment : {hunger, cold, fear, fatigue} en 0..1, appliqué par paliers de 0,25.
func set_state(values: Dictionary) -> void:
	if body == null:
		return
	var next: Body = null
	for state in STATES:
		if not values.has(state):
			continue
		var level := snappedf(clampf(float(values[state]), 0.0, 1.0), 0.25)
		if level == body.get(state):
			continue
		# Une copie : un fil de travail peut encore lire l'ancien corps.
		if next == null:
			next = body.copy()
		next.set(state, level)
	if next != null:
		body = next


func cry(emotion: String) -> void:
	if body == null:
		return
	var index := randi() % VARIANTS
	if index == _last.get(emotion, -1):
		index = (index + 1) % VARIANTS
	_last[emotion] = index
	var state := [body.hunger, body.cold, body.fear, body.fatigue]
	var key := "%d|%s|%s#%d" % [_generation, state, emotion, index]
	if _cache.has(key):
		stream = _cache[key]
		play()
	elif not _pending.has(key):
		# Haute priorité : un cri qu'on attend passe devant les tâches de fond.
		_pending[key] = WorkerThreadPool.add_task(
			_build.bind(body, _generation, emotion, index, key), true, "creature cry"
		)


func _build(who: Body, generation: int, emotion: String, index: int, key: String) -> void:
	_store.call_deferred(generation, key, Synth.to_wav(Synth.render(who, emotion, index)))


func _store(generation: int, key: String, wav: AudioStreamWAV) -> void:
	if _pending.has(key):
		WorkerThreadPool.wait_for_task_completion(_pending[key])
		_pending.erase(key)
	if generation != _generation:
		return
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	_cache[key] = wav
	stream = wav
	play()


func _exit_tree() -> void:
	for task: int in _pending.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_pending.clear()
