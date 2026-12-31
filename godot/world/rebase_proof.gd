extends SceneTree
## Preuve que ce que `rebase.gd` ne lit plus (`LOCAL`) ne porte aucune place du monde, et qu'un
## recentrage rend donc le même corps qu'en lisant tout.
##
##   godot --headless --path godot --script res://world/rebase_proof.gd [-- --only=3]
##
## Chaque corps d'essai marche, court, saute ou vole, menace, nage, broute puis meurt, loin de zéro
## comme au moment d'un recentrage. Quatre fois par seconde, tout ce que le corps garde est lu,
## propriétés de `LOCAL` comprises : aucune de celles-là ne doit porter une place. Puis un vrai
## recentrage (`Rebase.carry`) ne doit laisser aucune place d'avant. Enfin la piste (`CARRIED`),
## avec deux corps côte à côte, dans l'ordre d'`open_world.gd` : rien d'avant n'y reste non plus.
##
## Témoins : une place posée exprès dans une propriété de `LOCAL` se voit ; chaque nom de `LOCAL`
## existe encore dans son script. Rend `REBASE: PASS`. À rejouer après toute variable neuve dans un
## script de `LOCAL`, et après tout changement de ce qu'elle garde.

const Rebase := preload("res://world/rebase.gd")
const Trail := preload("res://landscape/trail.gd")
const FRAME := 1.0 / 60.0
const STEP := 1536.0
const START := Vector2(760.0, 70.0)
const EVERY := 15
## Porté comme le joueur, comme une bête, puis avec les calculs de secours en GDScript.
const WAYS: Array[String] = ["player", "herd", "script"]
## Actes : durée (s), nom.
const ACTS := [
	[0.5, "stand"],
	[1.0, "walk"],
	[1.0, "run"],
	[2.5, "jump"],
	[1.0, "threat"],
	[1.5, "swim"],
	[2.0, "graze"],
	[2.0, "dead"],
]
## Sans nouvelle pendant ce temps (ms), une erreur a arrêté la preuve.
const SILENT := 60000

var _creature: GDScript
var _looks: GDScript
var _stance: GDScript
var _cloth: GDScript
var _bad := {}
## Script -> propriétés de `LOCAL` lues, et combien de fois.
var _read := {}
var _around := Vector3.ZERO
var _seen := {}
## Script -> ses variables ; les demander au moteur coûte plus que les lire.
var _titles := {}
var _beat := 0
var _running := false


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _running and Time.get_ticks_msec() - _beat > SILENT:
		_running = false
		print("REBASE: FAIL stopped on the way")
		quit(1)
	return false


func _check(what: String, good: bool) -> void:
	if not good and not _bad.has(what):
		_bad[what] = true
		print("REBASE: refused: ", what)


func _breathe() -> void:
	_beat = Time.get_ticks_msec()
	await process_frame


func _run() -> void:
	_creature = load("res://locomotion/creature.gd")
	_looks = load("res://creature/scripts/skin_presets.gd")
	_stance = load("res://world/herd_stance.gd")
	_cloth = load("res://locomotion/veil_cloth.gd")
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	var slab := StaticBody3D.new()
	slab.add_child(shape)
	root.add_child(slab)
	await physics_frame
	await physics_frame
	_beat = Time.get_ticks_msec()
	_running = true
	var done := 0
	for number in 7:
		if only.is_empty() or only == str(number):
			for way in WAYS:
				await _live(number, way)
				done += 1
	_check("some body lived", done > 0)
	if only.is_empty():
		await _track()
	for path: String in Rebase.LOCAL:
		var known := {}
		for property: Dictionary in load(path).get_script_property_list():
			known[StringName(property.name)] = true
		for title: StringName in Rebase.LOCAL[path]:
			_check("%s has %s" % [path.get_file(), title], known.has(title))
			var was_read: bool = _read.has("%s.%s" % [path.get_file(), title])
			_check("%s.%s was read" % [path.get_file(), title], was_read or not only.is_empty())
	_running = false
	print("REBASE: %d bodies, %d properties left alone" % [done, _read.size()])
	print("REBASE: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad.keys())))
	quit(0 if _bad.is_empty() else 1)


func _live(number: int, way: String) -> void:
	# D'abord : la toile choisit son calcul en naissant.
	_cloth._asked = true
	_cloth.rust = way != "script"
	var body: Node3D = _creature.new()
	body.grow(CreatureBody.sample(number), _looks.walker(number))
	while not body.is_grown():
		await _breathe()
	root.add_child(body)
	body.setup(START, PI * 0.5)
	if way == "herd":
		_stance.new(false).fit(body)
	if way == "script":
		body.rig._hiring = false
	var title := "body %d, %s" % [number, way]
	for act: Array in ACTS:
		_begin(body, act[1])
		for k in int(act[0] / FRAME):
			_order(body, act[1], k)
			body.advance(FRAME)
			if k % EVERY == 0:
				_look_at(body, "%s, %s" % [title, act[1]])
		await _breathe()
		_shift(body, "%s, %s" % [title, act[1]])
	if number == 0 and way == "player":
		_witness(body)
	body.free()
	_cloth.rust = true


## Le joueur et une bête à 6 m, inscrits à la piste, avec leurs empreintes tirées, des pieds qui
## glissent et un pas en attente ; puis le recentrage, dans l'ordre du jeu.
func _track() -> void:
	var trail: Node = Trail.new()
	var pair: Array[Node3D] = []
	for number in 2:
		var body: Node3D = _creature.new()
		body.grow(CreatureBody.sample(number), _looks.walker(number))
		while not body.is_grown():
			await _breathe()
		root.add_child(body)
		body.setup(START + Vector2(6.0 * number, 0.0), PI * 0.5)
		if number == 1:
			_stance.new(false).fit(body)
		for k in 60:
			_order(body, "walk", k)
			body.advance(FRAME)
		trail.add_body(body)
		trail._bodies[body] = body.rig
		trail._memory_of(body).feet[0] = body.motor.position
		trail.footprints.feet_of(body)
		while trail.footprints.is_drawing(body):
			await _breathe()
		_check("track: soles drawn", not trail.footprints.feet_of(body).is_empty())
		var act := {"at": body.motor.position, "last": body.motor.position}
		trail.footprints._late.append({"key": [], "traces": null, "act": act})
		pair.append(body)
	_around = Vector3(START.x, 0.0, START.y)
	_seen.clear()
	for title: StringName in Rebase.CARRIED["res://landscape/footprints.gd"]:
		var held: Dictionary = trail.footprints.get(title)
		_check("track: no place in %s" % title, _in_value(held, "track", true) == 0)
		_check("track: %s is filled" % title, not held.is_empty() or title == &"_drawing")
	_seen.clear()
	var before := _places(trail, "track", true)
	var shift := Vector3(STEP, 0.0, 0.0)
	var moved: Rebase = Rebase.carry(pair[0], shift)
	moved.apply(trail)
	Rebase.carry(pair[1], shift)
	_seen.clear()
	_check("track: nothing left behind", _places(trail, "track", true) == 0)
	_around -= shift
	_seen.clear()
	var after := _places(trail, "track", true)
	_check("track: %d places, then %d" % [before, after], before == after and before > 20)
	print("REBASE: track, %d places" % after)
	trail.free()
	for body in pair:
		body.free()


func _begin(body: Node3D, act: String) -> void:
	match act:
		"jump":
			body.jump()
		"graze":
			var ahead: Vector2 = body.motor.forward() * body.plan.hip_height * 1.5
			var at: Vector2 = body.motor.position + ahead
			body.feed(&"tendre", body.feed_spot(Vector3(at.x, 0.0, at.y)))
		"dead":
			body.stop_feeding()
			var at: Vector2 = body.motor.position
			body.die(1, Vector3(at.x, 0.0, at.y), 7)


func _order(body: Node3D, act: String, k: int) -> void:
	var motor: RefCounted = body.motor
	var pace: float = (
		{
			"walk": motor.walk_speed,
			"run": motor.top_speed,
			"jump": motor.cruise_speed,
			"swim": motor.cruise_speed
		}
		. get(act, 0.0)
	)
	body.wish = Vector2.from_angle(0.4 * sin(k * 0.03)) if pace > 0.0 else Vector2.ZERO
	body.wish_speed = pace
	body.flap = act == "jump"
	body.climb = 1.0 if act == "jump" else 0.0
	if motor.get("gather") != null:
		motor.gather = 1.0 if act == "threat" else 0.0
	var wet := act == "swim"
	body.body.set_water(2.0 * body.plan.hip_height if wet else 0.0)
	body.water_level = 2.0 * body.plan.hip_height if wet else -INF
	body.bed_level = 0.0


## Aucune propriété de `LOCAL` ne porte de place ; rend combien de places le reste en porte.
func _look_at(body: Node3D, title: String) -> int:
	_around = Vector3(body.motor.position.x, 0.0, body.motor.position.y)
	_seen.clear()
	return _places(body, title, false)


## Un vrai recentrage : plus une seule place d'avant, et autant de places autour de la nouvelle.
func _shift(body: Node3D, title: String) -> void:
	var before := _look_at(body, title)
	var from := _around
	var way := signf(body.motor.position.x) * STEP
	Rebase.carry(body, Vector3(way, 0.0, 0.0))
	var after := _look_at(body, title)
	_around = from
	_seen.clear()
	_check("%s: nothing left behind" % title, _places(body, title, true) == 0)
	_check("%s: %d places, then %d" % [title, before, after], before == after and before > 5)


## Une place dans `LOCAL` doit se voir.
func _witness(body: Node3D) -> void:
	var bad := _bad.duplicate()
	var kept: Vector4 = body._flesh.near[0]
	body._flesh.near[0] = Vector4(body.motor.position.x, 0.0, body.motor.position.y, 0.0)
	_look_at(body, "witness")
	var caught := _bad.size() > bad.size()
	body._flesh.near[0] = kept
	_bad = bad
	_check("a place planted in LOCAL is seen", caught)


func _is_place(x: float, z: float) -> bool:
	return absf(x - _around.x) < Rebase.NEAR and absf(z - _around.z) < Rebase.NEAR


## Places sous un objet, hors de `LOCAL`. `all` : `LOCAL` compris, sans refuser.
func _places(from: Object, title: String, all: bool) -> int:
	if from == null or _seen.has(from.get_instance_id()):
		return 0
	_seen[from.get_instance_id()] = true
	var script: Script = from.get_script()
	var local := Rebase.left_alone(script) if not all else []
	var out := 0
	if not _titles.has(script):
		var found: Array[StringName] = []
		for property: Dictionary in from.get_property_list():
			if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				found.append(StringName(property.name))
		_titles[script] = found
	for name: StringName in _titles[script]:
		var found := _in_value(from.get(name), title, all)
		if not name in local:
			out += found
			continue
		var where := "%s.%s" % [script.resource_path.get_file(), name]
		_read[where] = _read.get(where, 0) + 1
		_check("%s: no place in %s" % [title, where], found == 0)
	return out


func _in_value(value: Variant, title: String, all: bool) -> int:
	var out := 0
	match typeof(value):
		TYPE_VECTOR2:
			return int(_is_place(value.x, value.y))
		TYPE_VECTOR3, TYPE_VECTOR4:
			return int(_is_place(value.x, value.z))
		TYPE_TRANSFORM3D:
			return int(_is_place(value.origin.x, value.origin.z))
		TYPE_OBJECT:
			var ours: bool = value is RefCounted and not value is Resource
			return _places(value, title, all) if ours and value.get_script() != null else 0
		TYPE_DICTIONARY:
			if not value.is_read_only():
				for key: Variant in value:
					out += _in_value(value[key], title, all)
		TYPE_ARRAY:
			if not value.is_read_only():
				for one: Variant in value:
					out += _in_value(one, title, all)
		TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			for one: Variant in value:
				out += _in_value(one, title, all)
	return out
