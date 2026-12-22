extends Node
## Essai du chargement par étapes du paysage : durée de chaque étape et image la plus longue.
## `godot --path godot res://landscape/tools/load_steps_test.tscn -- [--stay]
## [--shots=dossier] [--like-before] [--override]`
## Pas une mesure de performance : on vérifie seulement que le gel est coupé.

const Land := preload("res://shore/landscape_stage.gd")
const Proof := preload("res://landscape/landscape_proof.gd")

var _loader := BakeLoader.new()
var _last := 0
var _step := "avant"
## Étape en cours au début de l'image mesurée.
var _during := "avant"
var _worst := {}


func _ready() -> void:
	var shots := false
	for argument in OS.get_cmdline_user_args():
		shots = shots or argument.begins_with("--shots=")
	# La doublure sait capturer ; la version de la rive est celle que le jeu chargera.
	var land: Node3D = Proof.new() if shots else Land.new()
	land.deferred_build = true
	add_child(land)
	add_child(_loader)
	# Des temps gardés à part, pour ne pas toucher à ceux du jeu.
	_loader.timings_path = "user://cache/timings_load_steps_test.json"
	_loader.step_started.connect(func(id: StringName, _label: String) -> void: _step = String(id))
	_loader.finished.connect(_on_finished.bind(land, shots))
	land.build_steps(_loader)
	_last = Time.get_ticks_usec()
	_loader.run()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		_worst[_during] = maxf(_worst.get(_during, 0.0), (now - _last) / 1000.0)
	_last = now
	_during = _step


func _on_finished(timings: Dictionary, land: Node3D, shots: bool) -> void:
	# Pour comparer aux captures d'avant : l'ancienne netteté imposée par le profil « eleve ».
	if "--like-before" in OS.get_cmdline_user_args():
		get_viewport().scaling_3d_scale = 0.67
		get_viewport().fsr_sharpness = 0.5
	await get_tree().process_frame
	await get_tree().process_frame
	var longest := 0.0
	for id: String in _worst:
		longest = maxf(longest, _worst[id])
		print(
			(
				"STEPS: %-20s etape %7.0f ms, image la plus longue %7.0f ms"
				% [id, timings.get(id, 0.0), _worst[id]]
			)
		)
	print(
		(
			"STEPS: image la plus longue %.0f ms, en echec %s, construit %s"
			% [longest, _loader.failed, not land._profile.is_empty()]
		)
	)
	# Les réglages du joueur, posés en mémoire seulement (rien n'est écrit dans son fichier).
	if "--override" in OS.get_cmdline_user_args():
		VideoSettings.value("preset")
		VideoSettings._values.merge({"sdfgi": false, "shadow": 2048.0, "hex_tiling": false}, true)
		land.apply_video()
		print(
			(
				"STEPS: reglages sdfgi=%s shadow=%s hex=%s"
				% [
					land._environment.sdfgi_enabled,
					land._profile.shadow,
					land.ground.near_material.get_shader_parameter("hex_tiling")
				]
			)
		)
	if not shots and not "--stay" in OS.get_cmdline_user_args():
		get_tree().quit()
