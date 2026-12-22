class_name BakeLoader
extends Node
## Chargement par étapes avec une barre honnête : chaque étape pèse sa durée relevée au
## dernier passage sur cette machine et n'avance que sur des comptes réels.
## Le chargeur doit être dans l'arbre avant `run()`.

signal step_started(id: StringName, label: String)
signal progress(ratio: float)
signal finished(timings: Dictionary)

var timings_path := "user://cache/timings.json"
## Étapes en échec du dernier `run()`.
var failed: Array[StringName] = []

var _steps: Array[Dictionary] = []
var _resources := {}
var _weights: Array[float] = []
var _current := 0
var _done_weight := 0.0
var _total_weight := 0.0
var _ratio := 0.0
var _task := -1
var _running := false


## `run` reçoit un `BakeStep` (argument facultatif) et peut être une coroutine.
func add_step(id: StringName, label: String, weight: float, run_step: Callable) -> void:
	_steps.append({"id": id, "label": label, "weight": maxf(weight, 0.0), "run": run_step})


## Chargement en fil d'une ressource, lue ensuite par `resource(path)`. L'`id` est le chemin.
func add_resource(path: String, weight := 1.0, label := "Lecture des ressources…") -> void:
	add_step(StringName(path), label, weight, _load_resource.bind(path))


## `work` tourne dans `WorkerThreadPool` ; il peut prendre le `BakeStep` en argument.
## Il ne doit toucher ni à l'arbre de scène ni au GPU.
func add_task(id: StringName, label: String, weight: float, work: Callable) -> void:
	add_step(id, label, weight, _run_task.bind(work))


func resource(path: String) -> Resource:
	return _resources.get(path)


func run() -> void:
	if _running or not is_inside_tree():
		push_error("BakeLoader.run: already running or not in the tree")
		return
	_running = true
	failed.clear()
	_ratio = 0.0
	_done_weight = 0.0
	var known := _read_timings()
	_weigh(known)
	var timings := {}
	progress.emit(0.0)
	_current = 0
	# La taille est relue à chaque tour : une étape peut en ajouter d'autres.
	while _current < _steps.size():
		if _weights.size() != _steps.size():
			_weigh(known)
		var entry := _steps[_current]
		var id: StringName = entry.id
		step_started.emit(id, entry.label)
		# Deux images : le texte de l'étape est dessiné avant un travail bloquant.
		await get_tree().process_frame
		await get_tree().process_frame
		var step := BakeStep.new()
		step.changed.connect(_report.bind(step))
		var start := Time.get_ticks_usec()
		var run_step: Callable = entry.run
		if run_step.is_valid():
			await _invoke(run_step, step)
		else:
			step.fail("invalid callable")
		var reason := step.error()
		if reason.is_empty():
			timings[String(id)] = (Time.get_ticks_usec() - start) / 1000.0
		else:
			failed.append(id)
			push_warning("BakeLoader: step '%s' failed: %s" % [id, reason])
		if _weights.size() != _steps.size():
			_weigh(known)
		_done_weight += _weights[_current]
		_current += 1
		_emit_ratio(_done_weight / _total_weight if _total_weight > 0.0 else 0.0)
	_emit_ratio(1.0)
	known.merge(timings, true)
	_write_timings(known)
	_running = false
	finished.emit(timings)


func _exit_tree() -> void:
	# Ne jamais laisser un fil orphelin.
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _invoke(target: Callable, step: BakeStep) -> void:
	if target.get_argument_count() > 0:
		await target.call(step)
	else:
		await target.call()


func _run_task(step: BakeStep, work: Callable) -> void:
	if not work.is_valid():
		step.fail("invalid callable")
		return
	var job := work.bind(step) if work.get_argument_count() > 0 else work
	_task = WorkerThreadPool.add_task(job, false, "bake step")
	while _task != -1 and not WorkerThreadPool.is_task_completed(_task):
		_report(step)
		await get_tree().process_frame
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _load_resource(step: BakeStep, path: String) -> void:
	if not ResourceLoader.exists(path):
		step.fail("resource not found: " + path)
		return
	var err := ResourceLoader.load_threaded_request(path)
	if err != OK:
		step.fail("load request refused (%s): %s" % [error_string(err), path])
		return
	step.set_total(100)
	var shown := 0
	var parts: Array = []
	var status := ResourceLoader.load_threaded_get_status(path, parts)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var percent := int(float(parts[0]) * 100.0)
		if percent > shown:
			step.advance(percent - shown)
			shown = percent
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(path, parts)
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		step.fail("load failed: " + path)
		return
	_resources[path] = ResourceLoader.load_threaded_get(path)
	step.advance(100 - shown)


## Les durées relevées (ms) remplacent les poids par défaut. Les étapes encore inconnues sont
## converties dans la même unité, sinon un poids 1 ne pèserait rien face à des millisecondes.
func _weigh(known: Dictionary) -> void:
	var known_ms := 0.0
	var known_default := 0.0
	for entry in _steps:
		var key := String(entry.id)
		if known.has(key):
			known_ms += maxf(float(known[key]), 1.0)
			known_default += entry.weight
	var scale := known_ms / known_default if known_default > 0.0 else 1.0
	_weights.clear()
	_total_weight = 0.0
	for entry in _steps:
		var key := String(entry.id)
		var weight: float = entry.weight * scale
		if known.has(key):
			weight = maxf(float(known[key]), 1.0)
		_weights.append(weight)
		_total_weight += weight


func _report(step: BakeStep) -> void:
	if not _running or _total_weight <= 0.0 or _current >= _weights.size():
		return
	var part := _weights[_current] * step.ratio()
	# 1.0 est réservé à la fin réelle de la dernière étape.
	_emit_ratio(minf((_done_weight + part) / _total_weight, 0.999))


func _emit_ratio(value: float) -> void:
	var next := clampf(value, _ratio, 1.0)
	if next > _ratio:
		_ratio = next
		progress.emit(_ratio)


func _read_timings() -> Dictionary:
	if not FileAccess.file_exists(timings_path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(timings_path)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


func _write_timings(timings: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(timings_path.get_base_dir())
	var tmp := timings_path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("BakeLoader: cannot write " + tmp)
		return
	file.store_string(JSON.stringify(timings, "\t"))
	file.close()
	if DirAccess.rename_absolute(tmp, timings_path) != OK:
		push_warning("BakeLoader: cannot rename " + tmp)
