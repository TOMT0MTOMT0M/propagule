extends Control
## Par-dessus le corps : les lignes de trame du geste en cours (leur côté visible seulement) et le
## point qu'on y fait glisser.

const Membrane := preload("res://ui/membrane.gd")

## Polylignes à l'écran, et le point (ou la paire) posé.
var lines: Array[PackedVector2Array] = []
var points := PackedVector2Array()
var radius := 25.0

var _clock := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	if not Membrane.reduced:
		_clock += delta
	queue_redraw()


## Lignes discrètes ; le point posé est une poignée large, avec ses quatre départs.
func _draw() -> void:
	for line in lines:
		if line.size() < 2:
			continue
		draw_polyline(line, Color(Membrane.SHADE, 0.3), 4.0, true)
		draw_polyline(line, Color(Membrane.PALE, 0.45), 1.6, true)
	var breath := 1.0 + 0.06 * sin(_clock * 3.0)
	for point in points:
		var reach := radius * breath
		draw_circle(point, reach, Color(Membrane.SHADE, 0.22), true, -1.0, true)
		draw_circle(point, reach + 2.5, Color(Membrane.SHADE, 0.55), false, 7.0, true)
		draw_circle(point, reach, Membrane.GOAL, false, 4.0, true)
		draw_circle(point, 5.0, Membrane.GOAL, true, -1.0, true)
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var tip := point + way * (reach + 17.0)
			var base := point + way * (reach + 7.0)
			var side := way.orthogonal() * 8.0
			var arrow := PackedVector2Array([tip, base + side, base - side])
			draw_colored_polygon(arrow, Membrane.GOAL)
