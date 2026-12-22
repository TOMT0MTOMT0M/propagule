extends Node3D
## Scène de fumée : prouve que le projet démarre, que le pont Rust est chargé et qu'une partie
## locale tourne derrière l'interface de la spec 001.
## `scripts/smoke.sh` exige la ligne « SMOKE: PASS » et aucun message d'erreur.

const SEED := 2026
const FRAMES := 300

var _failures := PackedStringArray()


func _ready() -> void:
	if ClassDB.class_exists("PropaguleBridge"):
		_check(ClassDB.instantiate("PropaguleBridge"))
	else:
		_failures.append("bridge class missing")
	if _failures.is_empty():
		print("SMOKE: PASS")
	else:
		print("SMOKE: FAIL ", ", ".join(_failures))
	get_tree().quit(0 if _failures.is_empty() else 1)


func _expect(condition: bool, failure: String) -> void:
	if not condition:
		_failures.append(failure)


func _check(bridge: Object) -> void:
	var version: String = bridge.call("bridge_version")
	print("SMOKE: bridge ", version)
	_expect(not version.is_empty(), "empty bridge version")
	_expect(bridge.call("player").is_empty(), "player before start")

	bridge.call("start_solo", SEED)
	var born: Dictionary = bridge.call("player")
	_expect(born.has_all(["id", "pos", "heading", "radius", "tier", "energy"]), "player fields")
	_expect(born["id"] != 0, "no player cell at start")
	var state_hash := _play(bridge)
	var player: Dictionary = bridge.call("player")
	_expect(player["pos"].distance_to(born["pos"]) > 1.0, "the player does not move")
	_check_view(bridge, player["id"])

	bridge.call("start_solo", SEED)
	_expect(_play(bridge) == state_hash, "same seed, different state")
	bridge.call("start_solo_with_bot", SEED)
	_expect(_play(bridge) != state_hash, "the bot changes nothing")


func _play(bridge: Object) -> int:
	bridge.call("send_move", Vector2(0.6, -0.8))
	for frame in FRAMES:
		bridge.call("tick", 1.0 / 60.0)
	return bridge.call("debug_state_hash")


func _check_view(bridge: Object, player_id: int) -> void:
	var cells: Array[Dictionary] = bridge.call("cells")
	var food: PackedVector2Array = bridge.call("food")
	print("SMOKE: %d cells and %d food in sight" % [cells.size(), food.size()])
	_expect(not food.is_empty(), "no food in sight")
	var found := player_id == 0
	for cell in cells:
		found = found or cell["id"] == player_id
		_expect(cell["radius"] > 0.0, "cell without radius")
		_check_recipe(bridge, cell["recipe"])
	_expect(found, "the player's cell is not listed")
	var junk := PackedByteArray([1, 2, 3])
	_expect(bridge.call("cell_outline", junk, 64).is_empty(), "outline of an invalid recipe")


func _check_recipe(bridge: Object, recipe: PackedByteArray) -> void:
	var outline: PackedVector2Array = bridge.call("cell_outline", recipe, 64)
	_expect(outline.size() == 64, "outline size")
	for point in outline:
		_expect(point.length() <= 1.0, "outline outside the unit circle")
	var kinds := {}
	var organelles: Array[Dictionary] = bridge.call("cell_organelles", recipe)
	for organelle in organelles:
		_expect(organelle.has_all(["kind", "pos", "size", "angle"]), "organelle fields")
		kinds[organelle["kind"]] = true
	_expect(kinds.has_all([0, 1, 3]), "missing organelles")
