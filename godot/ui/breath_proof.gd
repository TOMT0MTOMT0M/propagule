extends Node
## Vrai essoufflement, sans rien imiter : un pilote colle à la même proie sans la croquer,
## jusqu'à « Le souffle faiblit » puis « À bout de souffle » ; finit par le voile de mort posé
## sur cette eau. N'enregistre aucune partie.
## `godot --path godot --windowed --resolution 1920x1080 res://ui/breath_proof.tscn --
## --out=<dossier>`

const GameUi := preload("res://game/game_ui.gd")
const World := preload("res://game/game_world.gd")
const Autopilot := preload("res://game/autopilot.gd")
const WATER := "res://scenes/game_world.tscn"
const LIMIT := 5400


## Suit la même proie, et ralentit une fois sur elle : la poursuite dure.
class Hound:
	extends Autopilot

	var _prey := 0

	func steer(source: Object, me: Dictionary, delta: float) -> Vector2:
		var found := {}
		var nearest := INF
		for cell: Dictionary in source.call("cells"):
			if cell["threat"] or cell["id"] == me["id"] or cell["radius"] > me["radius"] * 0.8:
				continue
			var gap: float = me["pos"].distance_to(cell["pos"])
			if cell["id"] == _prey:
				gap *= 0.3
			if gap < nearest:
				nearest = gap
				found = cell
		source.call("send_burst", false)
		if found.is_empty():
			return super(source, me, delta)
		_prey = found["id"]
		var way: Vector2 = found["pos"] - me["pos"]
		var room: float = way.length() - me["radius"] - found["radius"]
		var pace := clampf((room - me["radius"]) / (me["radius"] * 3.0), 0.1, 1.0)
		return way.normalized() * pace


var _out := ""
var _world: World
var _ui := GameUi.new()


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	World.launch = {"demo": true, "site": 7}
	_world = load(WATER).instantiate()
	add_child(_world)
	add_child(_ui)
	_ui.open(&"hud")
	_run()


func _process(delta: float) -> void:
	if _world.me.is_empty():
		return
	_ui.show_player(_world.me)
	_ui.cell_notes().watch(_world, delta)


func _run() -> void:
	await _wait(120)
	_world._pilot = Hound.new()
	_world.force_tier(4)
	var warned := false
	for i in LIMIT:
		await get_tree().process_frame
		var chase: float = _world.me.get("chase", 0.0)
		var winded: float = _world.me.get("winded", 0.0)
		if i % 300 == 0:
			print("BREATH_PROOF: frame %d chase %.2f winded %.2f" % [i, chase, winded])
		if not warned and chase >= 0.72:
			warned = true
			print("BREATH_PROOF: chase %.2f" % chase)
			await _save("souffle-faiblit")
		if winded > 0.0 and winded < 0.85:
			print("BREATH_PROOF: winded %.2f" % winded)
			await _save("a-bout-de-souffle")
			break
	await _wait(60)
	_ui.veil().fall("Par une chasseuse, plus large que toi", "2 paliers non transmis")
	await _wait(90)
	await _save("mort-cellule")
	get_tree().quit()


func _save(title: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(title + ".png"))
	print("BREATH_PROOF: ", title)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
