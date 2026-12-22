extends Node
## Essai des mots posés près de la cellule (refus de la bouche, souffle) sur la vraie eau.
## Le pilote nage, les paliers sont forcés pour provoquer des refus ; ce qui ne vient pas
## tout seul est imité. N'enregistre aucune partie.
## `godot --path godot --windowed --resolution 1920x1080 res://ui/notes_proof.tscn --
## --out=<dossier> [--night]`

const GameUi := preload("res://game/game_ui.gd")
const World := preload("res://game/game_world.gd")
const WATER := "res://scenes/game_world.tscn"
const NIGHT := Color(0.17, 0.20, 0.24)

var _out := ""
var _night := false
var _world: World
var _ui := GameUi.new()
var _staged := {}
var _seen := {}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		_night = _night or argument == "--night"
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	World.launch = {"demo": true, "site": 7}
	_world = load(WATER).instantiate()
	add_child(_world)
	if _night:
		_fall_night()
	add_child(_ui)
	_ui.open(&"hud")
	_run()


func _process(delta: float) -> void:
	if _world.me.is_empty():
		return
	var me := _world.me.duplicate()
	me.merge(_staged.get("me", {}), true)
	_ui.show_player(me)
	var found: Dictionary = _world.blocked
	if not found.is_empty() and not _seen.has(found["refusal"]):
		_seen[found["refusal"]] = true
		print("NOTES_PROOF: contact refused ", found)
	var real_me := _world.me
	var real_blocked := _world.blocked
	_world.me = me
	_world.blocked = _staged.get("blocked", real_blocked)
	_ui.cell_notes().watch(_world, delta)
	_world.me = real_me
	_world.blocked = real_blocked


func _run() -> void:
	await _wait(200)
	for tier in [1, 6]:
		_world.force_tier(tier)
		for i in 900:
			await get_tree().process_frame
			if not _world.blocked.is_empty():
				break
		if not _world.blocked.is_empty():
			await _wait(20)
			await _save("refus-reel-%d" % tier)
		await _wait(200)
	_world.force_tier(3)
	await _wait(240)
	_staged = {"blocked": {"id": 9001, "refusal": 2, "threat": false}}
	await _wait(30)
	await _save("refus-trop-petite")
	await _wait(600)
	_staged = {"blocked": {"id": 9002, "refusal": 1, "threat": true}}
	await _wait(30)
	await _save("refus-danger")
	await _wait(300)
	_staged = {"me": {"winded": 0.65, "chase": 0.0}}
	await _wait(30)
	await _save("essoufflement")
	_staged = {"me": {"winded": 0.0, "chase": 0.8}}
	await _wait(30)
	await _save("souffle-faiblit")
	get_tree().quit()


func _save(title: String) -> void:
	await RenderingServer.frame_post_draw
	var file := "%s%s.png" % [title, "-nuit" if _night else ""]
	get_viewport().get_texture().get_image().save_png(_out.path_join(file))
	print("NOTES_PROOF: ", file)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


## La même eau, éclairée comme le soir, sous l'interface.
func _fall_night() -> void:
	var dusk := CanvasLayer.new()
	dusk.layer = 10
	var shade := ColorRect.new()
	shade.color = NIGHT
	shade.material = CanvasItemMaterial.new()
	shade.material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dusk.add_child(shade)
	add_child(dusk)
