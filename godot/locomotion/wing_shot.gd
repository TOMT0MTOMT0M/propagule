extends "res://locomotion/veil_film.gd"
## Banc de la voilure : l'éventail au repos (aile repliée) puis en plané (ouverte), figé, et les
## robes posées l'une après l'autre sur la toile seule. Lancer avec `--fixed-fps 60`.
## Options : `--shots=dossier`, `--tint=1..6` (teinte de la robe, 1 : Sable), `--cost` (temps GPU), `--against=res://…gdshader`
## (un autre shader d'aile, mesuré dans la même fenêtre).

const Robe := preload("res://editor/trame_robe.gd")
const NAMES := ["herite", "uni", "taches", "rayures", "marbrures", "mouchetures"]
const FOLDED := [["dos-3m", [PI - 0.55, -0.7, 2.6]], ["dos-15m", [PI - 0.55, -0.7, 15.0]],
		["profil-3m", [PI * 0.5, -0.18, 3.0]]]
const OPEN := [["dos-4m", [PI, -0.75, 4.5]], ["dos-15m", [PI, -0.75, 15.0]],
		["jour-4m", [PI * 0.5 + 0.3, 0.45, 4.2, -1.0]]]

var _tint := 1
var _cost := false
var _against := ""
var _part := 0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--tint="):
			_tint = int(argument.get_slice("=", 1))
		elif argument.begins_with("--against="):
			_against = argument.get_slice("=", 1)
		elif argument == "--cost":
			_cost = true
	await super._ready()
	DirAccess.make_dir_recursive_absolute(_folder)
	_label.visible = false
	# La peau prend la même teinte que la toile : le raccord se juge sur elle.
	var look := Looks.walker(_body)
	Robe.apply(look, Robe.clean({"tint": _tint}), 1.0)
	var skin: Node = _creatures[_body]._skin
	for key: String in ["color_base", "color_mark", "color_edge", "color_belly", "mask_color"]:
		skin._material.set_shader_parameter(key, look["skin"][key])


func _look_for_moment() -> void:
	if _part == 0 and _time >= 1.8:
		_shoot("repliee", FOLDED)
	elif _part == 1 and _time >= 14.0:
		_shoot("ouverte", OPEN)


## Toute la peau garde la teinte et un corps uni ; seul le motif de la toile change.
func _wear(creature: Creature, motif: int) -> void:
	var look := Looks.walker(_body)
	Robe.apply(look, Robe.clean({"tint": _tint, "pattern": motif}), 1.0)
	var sheet: Node = creature._sheet
	sheet._color(sheet._paint, look)
	sheet._paint.set_shader_parameter("motif", motif)


func _shoot(state: String, views: Array) -> void:
	_busy = true
	_part += 1
	var creature := _creatures[_body]
	var sheet: Node = creature._sheet
	var damp: float = maxf(creature.soak, creature._veils.soak)
	for motif in NAMES.size():
		_wear(creature, motif)
		for view: Array in views:
			_frame(view[1])
			for k in 24:
				await RenderingServer.frame_post_draw
			_snap("%s-%s-%s" % [state, motif, NAMES[motif]] + "-" + view[0])
		if _cost and motif in [0, 2, 4]:
			_frame(views[0][1])
			await _measure("%s %s" % [state, NAMES[motif]])
	_wear(creature, 2)
	sheet._paint.set_shader_parameter("wet", 1.0)
	_frame(views[0][1])
	for k in 24:
		await RenderingServer.frame_post_draw
	_snap("%s-mouillee-%s" % [state, views[0][0]])
	sheet._paint.set_shader_parameter("wet", damp)
	_wear(creature, 0)
	_busy = false
	if _part == 2:
		print("WING done")
		get_tree().quit()


func _snap(title: String) -> void:
	get_viewport().get_texture().get_image().save_jpg(_folder.path_join("%s.jpg" % title), 0.95)


## Médiane du temps GPU de l'image, toile de `--against=` puis toile d'aujourd'hui, en alternance.
func _measure(label: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var paint: ShaderMaterial = _creatures[_body]._sheet._paint
	var mine := paint.shader
	var other: Shader = load(_against) if not _against.is_empty() else mine
	var sums := [0.0, 0.0, 0.0]
	for round in 6:
		for which in 3:
			_creatures[_body]._sheet._wing.visible = which < 2
			paint.shader = other if which == 0 else mine
			var times := PackedFloat32Array()
			for k in 90:
				await RenderingServer.frame_post_draw
				if k >= 30:
					times.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			times.sort()
			sums[which] += times[times.size() / 2] / 6.0
	_creatures[_body]._sheet._wing.visible = true
	paint.shader = mine
	print(
		"WING cost %s: before %.3f ms, after %.3f ms, no wing %.3f ms"
		% [label, sums[0], sums[1], sums[2]]
	)
