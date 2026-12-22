extends Control
## Repères des sites, dessinés par-dessus le globe. Un site derrière l'horizon disparaît.

const REACH := 34.0
const LIGHT := Color(1.0, 0.97, 0.90)
const AMBER := Color(1.0, 0.72, 0.30)

var active := -1

var _spots := PackedVector2Array()
var _facing := PackedFloat32Array()
var _swell := PackedFloat32Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## `facing` : 0 à l'horizon ou derrière, 1 bien en vue.
func place(spots: PackedVector2Array, facing: PackedFloat32Array, delta: float) -> void:
	_spots = spots
	_facing = facing
	_swell.resize(spots.size())
	for i in spots.size():
		var wanted := 1.0 if i == active else 0.0
		_swell[i] = lerpf(_swell[i], wanted, 1.0 - exp(-delta * 14.0))
	queue_redraw()


func under(point: Vector2) -> int:
	var best := -1
	var nearest := REACH
	for i in _spots.size():
		var away := _spots[i].distance_to(point)
		if _facing[i] > 0.3 and away < nearest:
			nearest = away
			best = i
	return best


func spot(index: int) -> Vector2:
	return _spots[index]


func _draw() -> void:
	for i in _spots.size():
		var seen := _facing[i]
		if seen <= 0.0:
			continue
		var grown := _swell[i]
		var tint := LIGHT.lerp(AMBER, grown)
		var at := _spots[i]
		# Fond sombre léger : le repère se lit aussi sur la glace et les nuages.
		draw_circle(at, 15.0 + 8.0 * grown, Color(0.02, 0.04, 0.06, 0.30 * seen), true, -1.0, true)
		draw_circle(at, 4.5 + 1.5 * grown, Color(tint, seen), true, -1.0, true)
		draw_arc(at, 11.0 + 7.0 * grown, 0.0, TAU, 40, Color(tint, 0.85 * seen), 2.0, true)
