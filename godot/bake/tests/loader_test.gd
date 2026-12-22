extends SceneTree
## Test du chargeur par étapes et du rideau.
## --headless --path godot -s res://bake/tests/loader_test.gd

const TIMINGS := "user://cache/loader_test_timings.json"
const RESOURCE := "res://ui/membrane_theme.tres"
const MISSING := "res://bake/tests/does_not_exist.tres"

var _errors: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	DirAccess.remove_absolute(TIMINGS)
	await _first_pass()
	await _second_pass()
	await _curtain_pass()
	DirAccess.remove_absolute(TIMINGS)
	if _errors.is_empty():
		print("LOADER: PASS")
		quit(0)
	else:
		print("LOADER: FAIL ", "; ".join(_errors))
		quit(1)


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_errors.append(reason)


func _loader() -> BakeLoader:
	var loader := BakeLoader.new()
	loader.timings_path = TIMINGS
	root.add_child(loader)
	return loader


func _first_pass() -> void:
	var loader := _loader()
	var order: Array = []
	var ratios: Array[float] = []
	var result := {}
	var thread := {}
	loader.step_started.connect(func(id: StringName, _label: String): order.append(id))
	loader.progress.connect(func(ratio: float): ratios.append(ratio))
	loader.finished.connect(func(timings: Dictionary): result.merge(timings))

	loader.add_step(
		&"counted",
		"Compte",
		1.0,
		func(step: BakeStep):
			step.set_total(4)
			for i in 4:
				OS.delay_msec(25)
				step.advance()
				await process_frame
	)
	loader.add_step(&"plain", "Simple", 1.0, func(): pass)
	loader.add_task(
		&"threaded",
		"Fil",
		1.0,
		func(step: BakeStep):
			thread["off_main"] = OS.get_thread_caller_id() != OS.get_main_thread_id()
			step.set_total(2)
			OS.delay_msec(30)
			step.advance()
			OS.delay_msec(30)
			step.advance()
	)
	loader.add_resource(RESOURCE)
	loader.add_step(&"broken", "Cassée", 1.0, Callable())
	loader.add_resource(MISSING)
	loader.add_step(&"last", "Fin", 1.0, func(): thread["last"] = true)
	await loader.run()

	var expected: Array = [&"counted", &"plain", &"threaded", StringName(RESOURCE)]
	expected.append_array([&"broken", StringName(MISSING), &"last"])
	_check(order == expected, "order %s" % [order])
	for i in range(1, ratios.size()):
		_check(ratios[i] > ratios[i - 1], "progress not increasing %s" % [ratios])
	_check(not ratios.is_empty() and ratios[-1] == 1.0, "progress does not end at 1.0")
	_check(ratios.count(1.0) == 1, "1.0 emitted more than once")
	_check(ratios.has(1.0 / 28.0), "no intermediate progress inside counted step %s" % [ratios])
	_check(thread.get("off_main", false), "task did not run off the main thread")
	_check(thread.get("last", false), "failure blocked the loading")
	_check(loader.resource(RESOURCE) is Theme, "resource not loaded")
	_check(loader.failed == [&"broken", StringName(MISSING)], "failed %s" % [loader.failed])
	_check(result.has("counted") and result.has("threaded"), "finished without timings")
	_check(not result.has("broken"), "failed step has a timing")
	_check(FileAccess.file_exists(TIMINGS), "timings file missing")
	_check(not FileAccess.file_exists(TIMINGS + ".tmp"), "tmp file left")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIMINGS))
	_check(saved is Dictionary and float(saved.get("counted", 0.0)) >= 90.0, "bad saved timing")
	loader.queue_free()


## La durée relevée de l'étape lente doit maintenant dominer la barre.
func _second_pass() -> void:
	var loader := _loader()
	var ratios: Array[float] = []
	loader.progress.connect(func(ratio: float): ratios.append(ratio))
	loader.add_step(&"counted", "Compte", 1.0, func(): pass)
	loader.add_step(&"plain", "Simple", 1.0, func(): pass)
	await loader.run()
	_check(ratios.size() == 3 and ratios[1] > 0.9, "timings not reused %s" % [ratios])
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIMINGS))
	_check(saved is Dictionary and saved.has("threaded"), "other timings lost")
	loader.queue_free()


func _curtain_pass() -> void:
	var loader := _loader()
	var curtain := BakeCurtain.new()
	root.add_child(curtain)
	curtain.bind(loader)
	loader.add_step(&"shown", "Étape visible", 1.0, func(): pass)
	await loader.run()
	_check(curtain.label.text == "Étape visible", "curtain label")
	_check(curtain.bar.value == 1.0, "curtain bar")
	await curtain.lift(0.1)
	await process_frame
	_check(not is_instance_valid(curtain), "curtain not freed")
	loader.queue_free()
