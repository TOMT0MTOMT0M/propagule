extends RefCounted
## Nage PROVISOIRE, en flottants : transcription de `core_sim::motion` et des statistiques de
## `creature_core::cell::stats`, pour prévoir ce qu'une forme donnera. Le serveur tranche.
## Ajout propre à l'éditeur : la Frange, que le noyau ne connaît pas encore.

const CellForm := preload("res://kyste/cell_form.gd")

const TICK := 1.0 / 30.0
## Rayon supposé, en micromètres, tant que l'éditeur n'est pas branché sur la partie.
const RADIUS_UM := 24.0
const UNITS_PER_UM := 1024.0
const SPEED_SCALE := 75.0
const INERTIA_SCALE := 14.0 / 1024.0
const TORQUE_GAIN := 8.0
const TURN_GAIN := 3.0
const TURN_DAMPING := 5.0
const MIN_ACTIVITY := 400.0 / 4096.0
const ORGANELLE_DENSITY := 5.0
const SAMPLES := 64
## Une Frange pousse dans les deux sens de rotation, mais peu, et n'avance pas.
const FRINGE_TORQUE := 0.12

# Ce que la forme implique, pour un rayon unité.
var mass := 0.0
var inertia := 0.0
var drag_forward := 0.0
var drag_side := 0.0
var drag_turn := 0.0
var center := Vector2.ZERO
var beaters: Array[Dictionary] = []
var fringe := 0.0

# État du corps : micromètres et secondes de simulation (pas de 1/30 s).
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var heading := 0.0
var spin := 0.0
var effort := 0.0

var _root := floorf(sqrt(RADIUS_UM * UNITS_PER_UM))
var _authority := 0.0
var _per_torque := 0.0


func _init(form: CellForm) -> void:
	var perimeter := 0.0
	var twice_area := 0.0
	var squares := 0.0
	var cubes := 0.0
	var points := PackedVector2Array()
	for i in SAMPLES:
		var angle := TAU * i / SAMPLES
		var radius := form.radius_at(angle)
		points.append(Vector2.from_angle(angle) * radius)
		squares += radius * radius / SAMPLES
		cubes += radius * radius * radius / SAMPLES
	var box := Rect2(points[0], Vector2.ZERO)
	for i in SAMPLES:
		var next := points[(i + 1) % SAMPLES]
		twice_area += points[i].cross(next)
		perimeter += points[i].distance_to(next)
		box = box.expand(points[i])
	var area := twice_area * 0.5
	var friction := perimeter / TAU / 4.0
	drag_forward = box.size.y * 0.5 * 0.75 + friction
	drag_side = box.size.x * 0.5 * 0.75 + friction
	drag_turn = cubes
	mass = area
	inertia = area * squares * 0.5
	var left := 0.0
	var right := 0.0
	for item in form.organelles:
		var at := form.position_of(item)
		var square: float = item["size"] * item["size"]
		var weight := square * ORGANELLE_DENSITY
		mass += weight
		inertia += weight * at.length_squared()
		center += at * weight
		if item["kind"] == &"beater":
			var push := -Vector2.from_angle(CellForm.angle_of(item))
			var torque := at.cross(push) * square
			beaters.append({"push": push, "strength": square, "torque": torque, "at": at})
			left += maxf(torque, 0.0)
			right += maxf(-torque, 0.0)
		elif item["kind"] == &"fringe":
			fringe += square * at.length() * FRINGE_TORQUE
	center /= mass
	_authority = minf(left, right) / maxf(maxf(left, right), 0.0001)
	var strongest := 0.0001
	for beater in beaters:
		strongest = maxf(strongest, absf(beater["torque"]))
	_per_torque = 1.0 / strongest


## Un pas de nage vers `wish` (repère du monde, longueur 0 à 1).
func step(wish: Vector2) -> void:
	var level := minf(wish.length(), 1.0)
	var thrust := Vector2.ZERO
	var torque := 0.0
	effort = 0.0
	if level > 0.0:
		var aim := wish.normalized().rotated(-heading)
		var error := aim.y
		if aim.x < 0.0:
			error = -1.0 if aim.y < 0.0 else 1.0
		var wanted := clampf(error * TURN_GAIN - spin * TURN_DAMPING, -1.0, 1.0)
		for beater in beaters:
			var forward := maxf(aim.dot(beater["push"]), 0.0)
			var steering: float = wanted * _authority * beater["torque"] * _per_torque
			var activity := clampf(forward + steering, MIN_ACTIVITY, 1.0) * level
			thrust += beater["push"] * beater["strength"] * activity
			torque += beater["torque"] * activity
			effort += activity / beaters.size()
		torque += wanted * fringe * level
	var speed := SPEED_SCALE * _root / UNITS_PER_UM
	var local := vel.rotated(-heading)
	var drag := Vector2(local.x * drag_forward, local.y * drag_side)
	vel += ((thrust * speed - drag) / _heft(mass)).rotated(heading)
	spin += (torque * TORQUE_GAIN * speed / RADIUS_UM - spin * drag_turn) / _heft(inertia)
	heading += spin
	pos += vel


## Ce que la forme donnera : nage droit devant, virage soutenu de chaque côté, et trajet
## d'un écart brusque, lancée à pleine allure.
static func forecast(form: CellForm) -> Dictionary:
	var straight := new(form)
	var path := PackedVector2Array([Vector2.ZERO])
	var halfway := Vector2.ZERO
	var turned := 0.0
	for i in 120:
		straight.step(Vector2.RIGHT)
		if i % 3 == 2:
			path.append(straight.pos / RADIUS_UM)
		if i == 59:
			halfway = straight.pos
			turned = straight.heading
	var turns := []
	var paths := []
	for side: float in [-1.0, 1.0]:
		var body := new(form)
		var from := 0.0
		for i in 90:
			body.step(Vector2.from_angle(body.heading + side * PI * 0.5))
			if i == 59:
				from = body.heading
		turns.append(maxf(rad_to_deg(body.heading - from) * side, 0.0))
		paths.append(_swerve(form, side))
	return {
		"speed": halfway.distance_to(straight.pos) / 2.0,
		"turn": minf(turns[0], turns[1]),
		"turn_left": turns[0],
		"turn_right": turns[1],
		"spinning": absf(straight.heading - turned) > PI * 0.5,
		"drift": straight.pos.angle() if straight.pos.length() > 1.0 else 0.0,
		"cost": form.cost(),
		"center": straight.center,
		"path": path,
		"turn_paths": paths,
	}


static func _swerve(form: CellForm, side: float) -> PackedVector2Array:
	var body := new(form)
	var curve := PackedVector2Array([Vector2.ZERO])
	for i in 80:
		body.step(Vector2.RIGHT if i < 30 else Vector2.from_angle(side * PI * 0.62))
		if i % 2 == 1:
			curve.append(body.pos / RADIUS_UM)
	return curve


func _heft(own: float) -> float:
	return own * INERTIA_SCALE * _root
