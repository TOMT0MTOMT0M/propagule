extends AudioStreamPlayer
## Voix d'un individu. `cry(emotion)` synthétise dans un fil de travail puis joue. Quelques
## variantes par émotion sont gardées en cache ; on ne rejoue jamais la même deux fois de suite.

const Body := preload("res://audio/voice/voice_body.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")

const VARIANTS := 4

var body: Body

var _cache := {}
var _last := {}
var _pending := {}


func setup(new_body: Body) -> void:
	body = new_body
	_cache.clear()
	_last.clear()


func cry(emotion: String) -> void:
	var index := randi() % VARIANTS
	if index == _last.get(emotion, -1):
		index = (index + 1) % VARIANTS
	_last[emotion] = index
	var key := "%s#%d" % [emotion, index]
	if _cache.has(key):
		stream = _cache[key]
		play()
	elif not _pending.has(key):
		_pending[key] = WorkerThreadPool.add_task(_build.bind(body, emotion, index, key))


func _build(who: Body, emotion: String, index: int, key: String) -> void:
	_store.call_deferred(who, key, Synth.to_wav(Synth.render(who, emotion, index)))


func _store(who: Body, key: String, wav: AudioStreamWAV) -> void:
	if _pending.has(key):
		WorkerThreadPool.wait_for_task_completion(_pending[key])
		_pending.erase(key)
	if who != body:
		return
	_cache[key] = wav
	stream = wav
	play()


func _exit_tree() -> void:
	for task: int in _pending.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_pending.clear()
