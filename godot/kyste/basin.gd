extends Node2D
## Petit bassin d'essai : la cellule y nage avec le calcul provisoire de `swim_model.gd`.
## Longueurs en rayons de la cellule. Dessine aussi le sillage.

const SwimModel := preload("res://kyste/swim_model.gd")
const CellForm := preload("res://kyste/cell_form.gd")
const CellView := preload("res://kyste/cell_view.gd")
const FOOD_SHADER := preload("res://shaders/food.gdshader")
const RADIUS := 7.4
const GRAINS := 16
const GRAIN_RADIUS := 0.12
const TRAIL := 260

var eaten := 0
var pos := Vector2.ZERO
var heading := 0.0
var effort := 0.0
var speed := 0.0

var _form: CellForm
var _body: SwimModel
var _from := [Vector2.ZERO, 0.0]
var _late := 0.0
var _food := PackedVector2Array()
var _grains := MultiMeshInstance2D.new()
var _trail := PackedVector2Array()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 5
	_grains.multimesh = CellView.quads(1.6, GRAINS)
	var made := ShaderMaterial.new()
	made.shader = FOOD_SHADER
	_grains.material = made
	add_child(_grains)


func start(form: CellForm, start_heading: float) -> void:
	_form = form
	_body = SwimModel.new(form)
	_body.heading = start_heading
	_from = [Vector2.ZERO, start_heading]
	_late = 0.0
	eaten = 0
	_trail.clear()
	_food.clear()
	for i in GRAINS:
		_food.append(_free_spot())
	_show_state(0.0)


func advance(wish: Vector2, delta: float) -> void:
	_late += minf(delta, 0.1)
	while _late >= SwimModel.TICK:
		_late -= SwimModel.TICK
		_from = [_body.pos, _body.heading]
		_body.step(wish)
		_stay_inside()
		_eat()
		_trail.append(_body.pos / SwimModel.RADIUS_UM)
		if _trail.size() > TRAIL:
			_trail.remove_at(0)
	effort = lerpf(effort, _body.effort, 1.0 - exp(-6.0 * delta))
	speed = _body.vel.length() / SwimModel.TICK
	_show_state(_late / SwimModel.TICK)


## Pour les captures : va vers le grain le plus proche.
func nearest_grain() -> Vector2:
	var best := Vector2.RIGHT
	var gap := INF
	for grain in _food:
		if grain.distance_to(pos) < gap:
			gap = grain.distance_to(pos)
			best = grain - pos
	return best.normalized()


func _show_state(part: float) -> void:
	pos = _from[0].lerp(_body.pos, part) / SwimModel.RADIUS_UM
	heading = lerp_angle(_from[1], _body.heading, part)
	for i in GRAINS:
		var place := Transform2D(_food[i].x * 3.0, Vector2.ONE * GRAIN_RADIUS, 0.0, _food[i])
		_grains.multimesh.set_instance_transform_2d(i, place)
	queue_redraw()


func _draw() -> void:
	var count := _trail.size()
	for i in range(1, count):
		var strength := float(i) / count
		var color := Color(0.10, 0.14, 0.14, 0.30 * strength)
		draw_line(_trail[i - 1], _trail[i], color, 0.035 + 0.05 * strength)


func _stay_inside() -> void:
	var limit := (RADIUS - 1.0) * SwimModel.RADIUS_UM
	if _body.pos.length() > limit:
		var out := _body.pos.normalized()
		_body.pos = out * limit
		_body.vel -= out * maxf(_body.vel.dot(out), 0.0)


func _eat() -> void:
	var at := _body.pos / SwimModel.RADIUS_UM
	for i in GRAINS:
		var gap := (_food[i] - at).rotated(-_body.heading)
		if gap.length() < _form.radius_at(gap.angle()) + GRAIN_RADIUS * 0.5:
			eaten += 1
			_food[i] = _free_spot()


func _free_spot() -> Vector2:
	var at := Vector2.ZERO
	for attempt in 20:
		at = Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * (RADIUS - 0.6)
		if at.distance_to(_body.pos / SwimModel.RADIUS_UM) > 2.2:
			break
	return at
