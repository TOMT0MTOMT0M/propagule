extends Node3D
## Doublure de créature (une capsule) et caméra à la troisième personne.
## ZQSD ou flèches (touches physiques) et souris ; manette : sticks gauche et droit, gâchette pour courir.

## La créature vient d'entrer dans l'eau : point de la surface, force de 0 à 1.
signal entered_water(at: Vector3, force: float)

const RADIUS := 0.17
const LENGTH := 0.72
const WALK := 1.7
const RUN := 4.2

var camera: Camera3D
var ground: Node3D
var blockers: Array[Vector3] = []
var driven := true
var yaw := 0.0
var pitch := -0.10
var distance := 1.75

## Rapport de taille à la doublure de 72 cm, et carte de déformation à marquer.
var ratio := 1.0
var trail: Node

var _body: Node3D
var _walked := 0.0
var _side := 1.0
var _heading := 0.0
var _speed := Vector2.ZERO
var _bob := 0.0
var _wet := false


func setup(terrain: Node3D, obstacles: Array[Vector3], skin: Material) -> void:
	ground = terrain
	blockers = obstacles
	_body = Node3D.new()
	add_child(_body)
	var shape := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = RADIUS
	capsule.height = LENGTH
	capsule.radial_segments = 48
	capsule.rings = 16
	shape.mesh = capsule
	shape.material_override = skin
	shape.rotation.x = PI * 0.5
	shape.position.y = RADIUS + 0.05
	shape.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	_body.add_child(shape)
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.05
	camera.far = 6000.0
	add_child(camera)
	camera.top_level = true


## Laisse la place à une vraie créature : la caméra et la position restent, menées d'ailleurs.
func stand_aside() -> void:
	driven = false
	_body.hide()
	set_process(false)
	set_process_unhandled_input(false)


func set_ratio(value: float) -> void:
	ratio = value
	_body.scale = Vector3.ONE * ratio
	camera.near = clampf(0.05 * ratio, 0.012, 0.2)
	_pose(1.0)


## Pose les pas : deux pattes en diagonale à chaque demi-foulée, plus le corps qui couche l'herbe.
func mark(moved: float) -> void:
	if trail == null:
		return
	var at := Vector2(global_position.x, global_position.z)
	var forward := Vector2(-sin(_heading), -cos(_heading))
	var right := Vector2(-forward.y, forward.x)
	var deep: float = ground.water_y(at.y) - ground.height(at.x, at.y)
	var wet := deep > 0.02
	if wet and not _wet:
		var surface := Vector3(at.x, ground.water_y(at.y), at.y)
		entered_water.emit(surface, clampf(0.3 + _speed.length() * 0.15, 0.0, 1.0))
	_wet = wet
	if deep < 0.02:
		trail.body(at, _heading, 0.30 * ratio, 0.85)
	_walked += moved
	if _walked < 0.20 * ratio:
		return
	_walked = 0.0
	_side = -_side
	for end: float in [1.0, -1.0]:
		var foot := at + forward * 0.22 * end * ratio + right * 0.13 * _side * end * ratio
		if ground.water_y(foot.y) - ground.height(foot.x, foot.y) > 0.015:
			trail.ripple(foot, maxf(0.07 * ratio, 0.05), -0.55)
		else:
			trail.step(foot, _heading, 0.19 * ratio)


func place(x: float, z: float, facing: float) -> void:
	global_position = Vector3(x, ground.height(x, z), z)
	yaw = facing
	_heading = facing
	_pose(1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0026
		pitch = clampf(pitch - event.relative.y * 0.0022, -1.1, 0.45)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(distance * 0.9, 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(distance * 1.1, 6.0)
		elif driven:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if not driven:
		return
	var move := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	move.x += float(_held(KEY_D, KEY_RIGHT)) - float(_held(KEY_A, KEY_LEFT))
	move.y += float(_held(KEY_S, KEY_DOWN)) - float(_held(KEY_W, KEY_UP))
	move = move.limit_length(1.0)
	var look := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	yaw -= look.x * absf(look.x) * 2.8 * delta
	pitch = clampf(pitch - look.y * absf(look.y) * 1.8 * delta, -1.1, 0.45)
	var fast := Input.is_physical_key_pressed(KEY_SHIFT) or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	var wish := move.rotated(-yaw) * (RUN if fast else WALK) * pow(ratio, 0.6)
	_speed = _speed.lerp(wish, 1.0 - exp(-8.0 * delta))
	var at := Vector2(global_position.x, global_position.z)
	var next := at + _speed * delta
	for block in blockers:
		var away := next - Vector2(block.x, block.y)
		var need := block.z + RADIUS * ratio
		if away.length_squared() < need * need and away.length() > 0.001:
			next = Vector2(block.x, block.y) + away.normalized() * need
	var limit: float = ground.NEAR_SIZE * 0.5 - 30.0
	next = next.clamp(-Vector2.ONE * limit, Vector2.ONE * limit)
	# L'eau profonde arrête la marche.
	if ground.height(next.x, next.y) < ground.water_y(next.y) - 0.28 * ratio:
		next = at
		_speed *= 0.5
	if _speed.length() > 0.1:
		_heading = lerp_angle(_heading, atan2(-_speed.x, -_speed.y), 1.0 - exp(-9.0 * delta))
	_bob += _speed.length() * delta * 7.0
	global_position = Vector3(next.x, ground.height(next.x, next.y), next.y)
	mark(next.distance_to(at))
	_pose(1.0 - exp(-12.0 * delta))


func _pose(blend: float) -> void:
	var up: Vector3 = ground.normal(global_position.x, global_position.z)
	var forward := Vector3(-sin(_heading), 0.0, -cos(_heading))
	forward = (forward - up * forward.dot(up)).normalized()
	_body.basis = Basis(_body.basis.orthonormalized().get_rotation_quaternion().slerp(Basis.looking_at(forward, up).get_rotation_quaternion(), blend)).scaled(Vector3.ONE * ratio)
	_body.position.y = absf(sin(_bob)) * 0.02 * ratio
	var target := global_position + Vector3.UP * 0.42 * ratio
	var direction := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var eye := target + direction * Vector3(0.22, 0.10, distance) * ratio
	eye.y = maxf(eye.y, ground.height(eye.x, eye.z) + 0.24 * ratio)
	eye.y = maxf(eye.y, ground.water_y(eye.z) + 0.15 * ratio)
	camera.global_position = camera.global_position.lerp(eye, blend)
	camera.global_basis = direction


func _stick(axis_x: int, axis_y: int) -> Vector2:
	var value := Vector2(Input.get_joy_axis(0, axis_x), Input.get_joy_axis(0, axis_y))
	return value if value.length() > 0.18 else Vector2.ZERO


func _held(key: Key, other: Key) -> bool:
	return Input.is_physical_key_pressed(key) or Input.is_physical_key_pressed(other)
