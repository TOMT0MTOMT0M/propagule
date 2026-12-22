extends SceneTree
## Enregistre le maître pendant la VRAIE construction du corps : le banc `build_proof` tourne tel
## quel, chaque signal reçu est daté. Sans affichage :
##   godot --headless --path godot -s res://audio/trame/trame_live_proof.gd -- --out=<dossier>
## `--only=a,b` (situations de `TAKES`), `--tag=x` (suffixe des fichiers), `--breath` (joue
## l'inspiration sur `breath_wanted`, que le banc ne relie pas).

const Buses := preload("res://audio/sound_buses.gd")
const BENCH := "res://creature/build/build_proof.tscn"
const BREATH_PATH := "res://audio/ambience/ambience_voices.gd"
const TITLE := "29-trame-vraie-construction"
## nom : [corps du banc, scénario]
const TAKES := {
	"heritiere": [0, "plein"],
	"chasseuse": [1, "plein"],
	"aplomb": [2, "plein"],
	"espece": [3, "plein"],
	"eventail": [4, "plein"],
	"recul": [0, "recul"],
	"coupe": [1, "coupe"],
}

var _recorder := AudioEffectRecord.new()
var _folder := ""
var _tag := ""
var _breath := false
var _began := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_folder = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--tag="):
			_tag = "-" + arg.trim_prefix("--tag=")
		elif arg == "--breath":
			_breath = true
	DirAccess.make_dir_recursive_absolute(_folder)
	Engine.max_fps = 60
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	for take: String in TAKES:
		if only.is_empty() or take in only:
			await _take(take, TAKES[take][0], TAKES[take][1])
	quit()


func _take(take: String, which: int, scenario: String) -> void:
	var bench: Node = (load(BENCH) as PackedScene).instantiate()
	bench.set("_which", which)
	root.add_child(bench)
	bench.set_process(false)
	var sound: Node = bench.get("_sound")
	var build: Node = bench.get("_build")
	while not (sound.is_ready() and build.is_ready()):
		await process_frame
	var plan: RefCounted = build.get("plan")
	print("TAKE %s bones=%d" % [take, plan.bones.size()])
	_watch(build, sound)
	var breather := AudioStreamPlayer.new()
	breather.bus = Buses.SFX
	bench.add_child(breather)
	if _breath:
		var breath: Script = load(BREATH_PATH)
		breather.stream = breath.render("first_breath_0")
		breather.volume_db = -9.0
	sound.breath_wanted.connect(
		func() -> void:
			_log("breath_wanted", "")
			if _breath:
				breather.play()
	)
	_recorder.set_recording_active(true)
	_began = Time.get_ticks_usec()
	await _wait(0.2)
	bench.set_process(true)
	match scenario:
		"recul":
			# Jusque dans les pièces, recul dans les muscles, pause, puis reprise.
			await _until(build, 0.66)
			_log("rate", "-1")
			build.set("rate", -1.0)
			await _wait(1.5)
			_log("rate", "0")
			build.set("rate", 0.0)
			await _wait(1.0)
			_log("rate", "1")
			build.set("rate", 1.0)
			await _until(build, 1.0)
		"coupe":
			await _until(build, 0.45)
			_log("freed", "")
			bench.set_process(false)
			build.queue_free()
		_:
			await _until(build, 1.0)
	await _wait(2.6 if _breath else 1.3)
	_recorder.set_recording_active(false)
	var path := _folder.path_join("%s-%s%s.wav" % [TITLE, take, _tag])
	var error := _recorder.get_recording().save_to_wav(path)
	print("REC %s %s" % [error_string(error), path])
	bench.queue_free()
	await _wait(0.5)


func _watch(build: Node, sound: Node) -> void:
	build.stage_started.connect(func(n: StringName) -> void: _log("start", n))
	build.stage_finished.connect(func(n: StringName) -> void: _log("finish", n))
	build.part_set.connect(func(k: StringName) -> void: _log("part", k))
	build.bone_set.connect(
		func(length: float, at: Vector3) -> void: _log("bone", "%.3f %.3f" % [length, at.x])
	)
	# Gains des couches tels que le son les a calculés à l'image précédente.
	build.stage.connect(
		func(n: StringName, p: float) -> void:
			var gains: Dictionary = sound.get("_mix").gains
			_log(
				"stage",
				(
					"%s %.3f %.3f %.3f %.3f"
					% [n, p, gains[&"grain"], gains[&"muscles"], gains[&"skin"]]
				)
			)
	)


func _log(kind: String, text: Variant) -> void:
	print("SIG %.3f %s %s" % [(Time.get_ticks_usec() - _began) / 1e6, kind, text])


func _until(build: Node, t: float) -> void:
	while build.t < t:
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
