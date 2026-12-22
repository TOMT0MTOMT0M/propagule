extends Node2D
## Une cellule vivante posée dans l'interface : le shader et l'atlas de l'eau (`make_preview`),
## dont on fait avancer l'horloge, les battements et un léger balancement.

## Secondes de vie propre à chaque aperçu, pour qu'ils ne battent pas en chœur.
var phase := 0.0
var radius := 90.0
var effort := 0.35
## Sans balancement : l'éditeur vise des organites immobiles.
var still := false
## Déformation d'ensemble, pour l'élan et le souffle.
var stretch := Vector2.ONE

var _world: Node
var _cell: MultiMeshInstance2D
var _clock := 0.0


func _init(world: Node, offset := 0.0) -> void:
	_world = world
	phase = offset


func show_recipe(recipe: PackedByteArray) -> void:
	if _cell != null:
		_cell.queue_free()
	_cell = _world.make_preview(recipe, radius, Vector2.ZERO)
	add_child(_cell)


func _process(delta: float) -> void:
	if _cell == null or not is_visible_in_tree():
		return
	_clock += delta
	var now := _clock + phase
	var data := _cell.multimesh.get_instance_custom_data(0)
	data.g = effort
	data.b = fmod(now * (1.5 + 14.0 * effort), TAU)
	_cell.multimesh.set_instance_custom_data(0, data)
	_cell.material.set_shader_parameter("clock", now)
	var heading := -PI * 0.5 + 0.10 * sin(now * 0.9)
	var bob := Vector2(5.0 * sin(now * 0.6), 4.0 * sin(now * 1.1))
	var breath := 1.0 + 0.012 * sin(now * 2.1)
	if still:
		heading = -PI * 0.5
		bob = Vector2.ZERO
		breath = 1.0
	var shape := Transform2D(heading, Vector2.ONE * radius * breath, 0.0, Vector2.ZERO)
	shape = Transform2D(Vector2(stretch.x, 0.0), Vector2(0.0, stretch.y), bob) * shape
	_cell.multimesh.set_instance_transform_2d(0, shape)
