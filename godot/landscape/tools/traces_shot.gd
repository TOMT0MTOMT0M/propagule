extends Node3D
## Planche des traces : le joueur et la chasseuse marchent sur un sol choisi, puis deux vues fixes.
## `godot --path godot --fixed-fps 60 res://landscape/tools/traces_shot.tscn -- --site=<id>
## --out=<dossier> --grounds=boue,sable,mousse,herbe,neige,passage,galets,cendre [--wait=<secondes>] [--feet]`

const Land := preload("res://shore/landscape_stage.gd")
const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Snow := preload("res://snow/snow.gd")
const Trail := preload("res://landscape/trail.gd")
const LENGTH := 5.0
## Départ et sens de la marche, pour que deux planches soient comparables ; ailleurs, on cherche.
const SPOTS := {
	"low_streets boue": [Vector2(9.46, 15.28), Vector2(-0.1987, 0.9801)],
	"low_streets herbe": [Vector2(21.917, 1.0), Vector2(0.9801, 0.1987)],
	"low_streets neige": [Vector2(21.917, 1.0), Vector2(0.9801, 0.1987)],
	"low_streets passage": [Vector2(7.033, 2.762), Vector2(-0.8335, 0.5525)],
	"white_lagoon sable": [Vector2(-5.417, -10.25), Vector2(-0.1915, -0.9815)],
	"white_lagoon mousse": [Vector2(21.684, -1.898), Vector2(0.9801, 0.1987)],
	"white_lagoon galets": [Vector2(23.651, 1.913), Vector2(-0.5525, -0.8335)],
}

# Ce que `snow.gd` lit de la rive.
var options := {}
var land: Node3D
var player := Creature.new()
var hunter := Creature.new()
var den := {"place": Vector2(1000.0, 1000.0)}

var _way := Vector2.ZERO


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	options.erase("snow")
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	player.grow(CreatureBody.sample(3), Looks.walker(3))
	hunter.grow(CreatureBody.hunter(), Looks.walker(5))
	land = Land.new()
	add_child(land)
	while not (land.is_built() and player.is_grown() and hunter.is_grown()):
		await get_tree().process_frame
	var leg: float = player.body.capabilities()["leg_length"]
	land.settle(leg, leg * 2.1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for body: Creature in [player, hunter]:
		add_child(body)
		body.setup(Vector2(land._start, 1.0), 0.0)
		body.rig.footfall.connect(_on_step.bind(body))
	print("TRACES: ratio %.2f, masses %.1f %.1f, hips %.2f %.2f" % [land.layers.ratio, player.motor.mass, hunter.motor.mass, player.plan.hip_height, hunter.plan.hip_height])
	add_child(Snow.new(self))
	DirAccess.make_dir_recursive_absolute(options["out"])
	for kind: String in (options.get("grounds", "boue") as String).split(","):
		await _show(kind)
	get_tree().quit()


func _show(kind: String) -> void:
	land.weather.apply("neige" if kind == "neige" else "sec")
	if kind == "neige":
		land.weather.sky.director.state.snow_depth = 0.22
	land.ground.near_material.set_shader_parameter("site_ash", 1.0 if kind == "cendre" else 0.0)
	var line := _find("mousse" if kind == "cendre" else kind)
	if line.is_empty():
		print("TRACES: no %s here" % kind)
		return
	var from: Vector2 = line[0]
	_way = line[1]
	var side := _way.orthogonal()
	var heading := atan2(_way.x, _way.y)
	player.move_to(from, heading)
	hunter.move_to(from + side * 1.1 - _way * 0.4, heading)
	var middle := from + _way * _length(kind) * 0.5 + side * 0.5
	var eye := middle - side * 1.9 - _way * 1.7
	var camera: Camera3D = land.walker.camera
	camera.make_current()
	camera.fov = 52.0
	camera.global_position = _over(eye, 1.35)
	camera.look_at(_over(middle + _way * 0.4, 0.0))
	while (player.motor.position - from).dot(_way) < _length(kind):
		await get_tree().process_frame
	_way = Vector2.ZERO
	for i in 60 + int(60.0 * float(options.get("wait", "0"))):
		await get_tree().process_frame
	await _save(kind + "-vue")
	var near := from + _way + (player.motor.position - from) * 0.55
	camera.global_position = _over(near - side * 0.55 - line[1] * 0.45, 0.62)
	camera.look_at(_over(near + line[1] * 0.12, 0.0))
	for i in 40:
		await get_tree().process_frame
	await _save(kind + "-pres")


func _save(title: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [options["out"], title])
	print("TRACES: saved %s" % title)


## Un segment de cette matière, dégagé et presque plat, le plus près du départ : [point, sens].
func _find(kind: String) -> Array:
	var known := "%s %s" % [options.get("site", "low_streets"), kind]
	if SPOTS.has(known):
		return SPOTS[known]
	var home := Vector2(land._start, 1.0)
	for ring in range(1, 60):
		for spoke in 48:
			var from := home + Vector2.from_angle(TAU * spoke / 48.0) * ring * 1.5
			for turn in 16:
				var way := Vector2.from_angle(TAU * turn / 16.0 + 0.2)
				if _suits(kind, from, way):
					print("TRACES: %s at %s toward %s" % [kind, from, way])
					return [from, way]
	return []


func _suits(kind: String, from: Vector2, way: Vector2) -> bool:
	# Le sable sec n'est qu'une bande étroite au-dessus de l'eau : un seul corps doit y tenir.
	var spare := 2 if kind == "sable" else 0
	for i in 7:
		var part := i / 6.0
		for shift: float in ([0.0] if kind == "sable" else [0.0, 1.1]):
			var at := from + way * _length(kind) * part + way.orthogonal() * shift
			var wanted := [kind]
			if kind == "neige":
				wanted = ["herbe"]
			elif kind == "galets":
				wanted = ["pierre"]
			elif kind == "passage":
				wanted = ["boue", "vase"] if part < 0.4 else (["herbe", "mousse"] if part > 0.8 else [])
			if land.clear_of(at, 0.5) != at or absf(land.ground.sample_extra(at.x, at.y).x) > 0.35:
				return false
			if not wanted.is_empty() and not String(Trail.matter_on(land.ground, at)) in wanted:
				spare -= 1
				if spare < 0:
					return false
	return true


func _length(kind: String) -> float:
	return LENGTH * (1.5 if kind == "passage" else 1.0)


func _over(at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, maxf(land.ground.height(at.x, at.y), land.water_level(at.y)) + up, at.y)


## Les mêmes appels que `shore_stage.gd`.
func _on_step(at: Vector3, _normal: Vector3, yaw: float, radius: float, _body: Creature) -> void:
	if options.has("feet"):
		print("TRACES: foot %.3f at %s" % [radius, at])
	var flat := Vector2(at.x, at.z)
	if land.depth_at(flat) > 0.015:
		land.trail.ripple(flat, maxf(radius * 1.6, 0.05), -0.55)
	else:
		land.trail.step(flat, yaw + PI, radius * 3.2)


func _process(delta: float) -> void:
	if player.motor == null or not player.is_inside_tree() or not hunter.is_inside_tree():
		return
	for body: Creature in [player, hunter]:
		var at := body.motor.position
		body.wish = _way
		body.wish_speed = body.motor.walk_speed if _way != Vector2.ZERO else 0.0
		body.water_level = land.water_level(at.y)
		body.bed_level = land.ground.height(at.x, at.y)
		body.advance(delta)
	var here := player.motor.position
	land.walker.global_position = Vector3(here.x, land.ground.height(here.x, here.y), here.y)
