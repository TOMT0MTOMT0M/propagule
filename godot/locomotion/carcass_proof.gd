extends SceneTree
## Preuve du corps mort branché dans le jeu (spec 034, `docs/systemes/creatures-mort.md`).
##
##   godot --headless --path godot --script res://locomotion/carcass_proof.gd
##   godot --path godot --script res://locomotion/carcass_proof.gd -- --shots=<dossier>
##
## `--only=0,3` : ces corps seulement.
##
## Chaque corps marche, meurt, tombe, se couche ; un jumeau retrouvé mort doit avoir la même
## pose ; mordu et tiré, il bouge et revient ; un recentrage du monde ne le déplace pas ; réemployé, il revit et marche,
## sauf s'il est entamé.
## Rend `CARCASS: PASS`.

const FRAME := 1.0 / 60.0
const BODIES := 7
## Une graine au-dessus de 2^63 arrive négative.
const SEED := -5_123_456_789
const STEP := 1536.0
## La chute dure de 0,8 à 2 s : encore en l'air à `FALLING`, couché à `FALLEN`.
const FALLING := 0.3
const FALLEN := 3.0
## Le jumeau retrouvé mort, au pire (m) ; un os sous le sol, au pire, en part de la hanche.
const ALIKE := 0.002
const SUNK := 0.25
## Ce qu'une gueule de 9 cm fait bouger un os, au pire (m).
const WHIP := 0.12

var _creature: GDScript = load("res://locomotion/creature.gd")
var _looks: GDScript = load("res://creature/scripts/skin_presets.gd")
var _rebase: GDScript = load("res://world/rebase.gd")
var _bad: Array[String] = []
var _done := 0
var _shots := ""
var _only: Array = range(BODIES)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=")
		elif argument.begins_with("--only="):
			_only = Array(argument.trim_prefix("--only=").split_floats(","))
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	slab.add_child(shape)
	root.add_child(slab)
	if not _shots.is_empty():
		_light()
	await physics_frame
	await physics_frame
	for number: int in _only:
		await _one(number)
	_check("%d bodies of %d to the end" % [_done, _only.size()], _done == _only.size())
	_check(
		"bodies asked for",
		not _only.is_empty() and _only.all(func(n: float) -> bool: return n < BODIES)
	)
	print("CARCASS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _check(what: String, good: bool) -> void:
	if not good:
		_bad.append(what)


func _raise(number: int, at: Vector2) -> Node3D:
	var body: Node3D = _creature.new()
	body.grow(CreatureBody.sample(number), _looks.walker(number))
	while not body.is_grown():
		await process_frame
	root.add_child(body)
	body.setup(at, PI * 0.5)
	return body


func _live(body: Node3D, seconds: float, pace: float) -> void:
	body.wish = Vector2(1, 0) if pace > 0.0 else Vector2.ZERO
	body.wish_speed = pace
	for k in int(seconds / FRAME):
		body.advance(FRAME)


func _one(number: int) -> void:
	var name := "body %d" % number
	var side := 1 if number % 2 == 0 else -1
	var body := await _raise(number, Vector2(8, 8))
	_live(body, 1.0, body.motor.walk_speed)
	_check("%s: alive, not settled" % name, not body.is_settled())
	_check("%s: alive, no feeding point" % name, body.feeding_point(Vector3.ZERO) == Vector3.INF)
	var rest := Vector3(body.motor.position.x, 0.0, body.motor.position.y)
	body.die(side, rest, SEED)
	_live(body, FALLING, 0.0)
	_check("%s: falls, not laid at once" % name, not body.is_settled())
	_live(body, FALLEN - FALLING, 0.0)
	_check("%s: on the ground in time" % name, body.is_settled())
	_live(body, 6.0 - FALLEN, body.motor.walk_speed)
	_check("%s: settled" % name, body.is_settled())
	body.jump()
	body.cry("alert")
	body.feed(&"chair", rest)
	var low := INF
	var high := -INF
	for place: Transform3D in body.rig.shown:
		_check("%s: finite" % name, place.is_finite())
		low = minf(low, place.origin.y)
		high = maxf(high, place.origin.y)
	var hip: float = body.plan.hip_height
	_check("%s: a bone %.3f m under ground" % [name, low], low > -SUNK * hip)
	var frame: Dictionary = body.lying_frame()
	_check("%s: lying frame" % name, frame.get("tall", 0.0) > 0.0 and frame.get("girth", 0.0) > 0.0)
	_check("%s: feeding point" % name, body.feeding_point(rest + Vector3(3, 0, 0)).is_finite())
	print("CARCASS: %s bones %.2f to %.2f m, hip %.2f, %s" % [name, low, high, hip, frame])
	# Le jumeau, retrouvé mort à la même place.
	var twin := await _raise(number, Vector2(rest.x, rest.z))
	twin.motor.heading = body.motor.heading
	twin.lie_dead(side, SEED)
	twin.advance(FRAME)
	_check("%s: the found one is settled" % name, twin.is_settled())
	var apart := 0.0
	for i: int in body.rig.shown.size():
		apart = maxf(apart, body.rig.shown[i].origin.distance_to(twin.rig.shown[i].origin))
	_check("%s: the found one lies %.4f m apart" % [name, apart], apart < ALIKE)
	var bite := _bitten(body, name)
	if not bite.is_empty():
		_eaten(twin, bite, name)
	twin.queue_free()
	if not _shots.is_empty():
		await _shoot(body, number, rest)
	# L'origine du monde bouge : la carcasse suit d'un bloc.
	var before: Vector3 = body.rig.shown[0].origin
	var meal: Vector3 = body.feeding_point(rest)
	_rebase.carry(body, Vector3(STEP, 0, 0))
	_live(body, 0.2, 0.0)
	var moved: Vector3 = before - body.rig.shown[0].origin
	_check("%s: shifted by %s" % [name, moved], moved.distance_to(Vector3(STEP, 0, 0)) < 0.01)
	var fed: Vector3 = meal - body.feeding_point(rest - Vector3(STEP, 0, 0))
	_check("%s: meal shifted by %s" % [name, fed], fed.distance_to(Vector3(STEP, 0, 0)) < 0.01)
	# Réemployé, il revit, même pincé si rien n'a cédé.
	_check("%s: its skin opens" % name, body.open_wounds(5))
	var back: bool = body.move_to(Vector2(8, 8), 0.0)
	_check("%s: lives again" % name, back and not body.is_settled())
	_live(body, 2.0, body.motor.walk_speed)
	_check("%s: walks again" % name, body.motor.position.distance_to(Vector2(8, 8)) > 0.3)
	body.queue_free()
	await process_frame
	_done += 1


## Une gueule mord ce corps, tire, lâche (spec 054) : la place va et vient, le corps bouge et revient au bit.
## Rend la bouchée, vide s'il n'y a pas de place.
func _bitten(body: Node3D, name: String) -> Dictionary:
	var dead: RefCounted = body.carcass()
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var laid: Array[Transform3D] = body.rig.shown.duplicate()
	var middle: Vector3 = laid[body.plan.trunk[0]].origin
	var frame: Dictionary = body.lying_frame()
	var beside := Vector3(0, frame["tall"] + 0.3, 0.2)
	var place: Dictionary = dead.place_under(middle + beside, Vector3(0.3, -1, 0), Vector3(1, 0, 0), space)
	_check("%s: a place under the jaws" % name, place.has("at_mm") and place["bone"] < body.plan.bones.size())
	if not place.has("at_mm"):
		return {}
	var shown: Dictionary = dead.place_shown(place)
	var off: float = shown["point"].distance_to(place["point"])
	_check("%s: the place comes back %.3f m off" % [name, off], off < 0.02)
	_check("%s: the head lies flat on the skin" % name, absf(shown["ahead"].dot(shown["normal"])) < 0.2)
	var bite := place.merged({"wide_mm": 90, "long_mm": 70, "tear_mm": 40, "deep_mm": 30, "mouth": 4, "layer": 1})
	var bites: Array[Dictionary] = [bite]
	var holes: Array[Dictionary] = dead.hollows(bites)
	_check("%s: one hollow for one bite" % name, holes.size() == 1 and is_equal_approx(holes[0]["wide"], 0.045))
	_check("%s: one turn for one hollow" % name, dead.turns(body._skeleton.global_transform).size() == holes.size())
	_check("%s: nothing pulls yet" % name, not dead.is_tugged())
	_check("%s: the grip holds" % name, dead.grip(7, place, place["normal"], 60.0, 0.09))
	dead.pull(7, 1000)
	_live(body, 1.0, 0.0)
	var strain: Dictionary = dead.strain(7, body._skeleton.global_transform)
	_check("%s: the skin comes to the jaws" % name, strain.has("turn") and strain["by"].length() > 0.001)
	var most := 0.0
	for i in laid.size():
		most = maxf(most, laid[i].origin.distance_to(body.rig.shown[i].origin))
	_check("%s: no limb whips, %.2f m" % [name, most], most < WHIP)
	dead.let_go(7)
	_live(body, 6.0, 0.0)
	_check("%s: still again" % name, not dead.is_tugged() and body.rig.shown == laid)
	print("CARCASS: %s bitten on bone %d, %.0f mm off, skin up %.0f mm, bones %.0f mm" % [
		name, place["bone"], off * 1000, strain.get("by", Vector3.ZERO).length() * 1000, most * 1000
	])
	return bite


## Une fois entamé, un corps ne resservira pas : ses plaies ne se referment pas.
func _eaten(body: Node3D, bite: Dictionary, name: String) -> void:
	var bites: Array[Dictionary] = [bite]
	body.show_bites({"id": 5, "bites": bites, "left_pm": 980})
	_check("%s: the wound is worn" % name, body.carcass().is_bitten())
	var back: bool = body.move_to(Vector2(20, 20), 0.0)
	_check("%s: a bitten body lives again" % name, not back and body.is_settled())


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color(0.62, 0.68, 0.74)
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.62, 0.68, 0.74)
	air.environment.ambient_light_energy = 0.7
	root.add_child(air)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color(0.36, 0.32, 0.26)
	clay.roughness = 0.95
	plane.material = clay
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.name = "Eye"
	camera.fov = 30.0
	root.add_child(camera)
	camera.make_current()


func _shoot(body: Node3D, number: int, rest: Vector3) -> void:
	var camera: Camera3D = root.get_node("Eye")
	var frame: Dictionary = body.lying_frame()
	var span: float = maxf(frame.get("front", 1.0) + frame.get("back", 1.0), 1.0)
	var views := {
		"dos": Vector3(0.1, 0.35, -1), "ventre": Vector3(0.1, 0.5, 1), "face": Vector3(1, 0.3, 0.5)
	}
	for title: String in views:
		var way: Vector3 = (views[title] as Vector3).normalized()
		camera.position = rest + way * span * 2.1
		camera.look_at(rest + Vector3(0, 0.1 * span, 0))
		for k in 12:
			body.advance(FRAME)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%d-%s.png" % [_shots, number, title])
