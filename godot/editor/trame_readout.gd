extends Control
## Les sens du corps : un cadran vu de dessus (ce qui est vu, ce qui ne l'est pas), puis une barre
## par sens, avec le corps hérité en repère et l'écart en bout de ligne.

const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const Settings := preload("res://ui/settings.gd")
const DIAL := 170.0
const ROW := 50.0
const FONT_PX := 22
const FILL := Color(0.05, 0.33, 0.36)
const TAIL := 74.0

## Angles en radians.
var _field := 0.0
var _overlap := 0.0
var _old_field := 0.0
## [mot, part de 0 à 1, part héritée, valeur écrite, écart écrit, danger].
var _rows: Array = []
var _strong := Fonts.face(&"Value")
var _plain := Fonts.face(&"Small")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_senses(field: float, overlap: float, old_field: float, rows: Array) -> void:
	_field = field
	_overlap = overlap
	_old_field = old_field
	_rows = rows
	custom_minimum_size.y = DIAL + _rows.size() * ROW * float(Settings.value("text")) + 10.0
	queue_redraw()


func _draw() -> void:
	var factor := float(Settings.value("text"))
	var px := roundi(FONT_PX * factor)
	var tail := TAIL * factor
	_dial(Vector2(size.x * 0.5, DIAL * 0.5), DIAL * 0.5 - 8.0, px)
	for i in _rows.size():
		var row: Array = _rows[i]
		var top := DIAL + 10.0 + i * ROW * factor
		var base := Vector2(0.0, top + px)
		draw_string(_plain, base, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Membrane.INK)
		draw_string(
			_strong, base, row[3], HORIZONTAL_ALIGNMENT_RIGHT, size.x - tail - 8.0, px, Membrane.INK
		)
		var changed: bool = row[4] != "="
		if changed:
			var color := Membrane.DANGER if row[5] else Color(0.08, 0.30, 0.33)
			var chip := Membrane.chip(color, 11.0)
			draw_style_box(chip, Rect2(size.x - tail, top + px * 0.04, tail, px * 1.22))
		draw_string(
			_strong,
			Vector2(size.x - tail, base.y),
			row[4],
			HORIZONTAL_ALIGNMENT_CENTER,
			tail,
			px,
			Membrane.PALE if changed and not row[5] else Membrane.INK
		)
		var from := Vector2(4.0, top + px + 11.0)
		var wide := size.x - 8.0
		draw_line(from, from + Vector2(wide, 0.0), Color(Membrane.INK, 0.16), 7.0, true)
		var fill := Membrane.DANGER if row[5] else FILL
		draw_line(from, from + Vector2(wide * clampf(row[1], 0.02, 1.0), 0.0), fill, 7.0, true)
		var mark := from + Vector2(wide * clampf(row[2], 0.0, 1.0), 0.0)
		draw_line(mark - Vector2(0, 7), mark + Vector2(0, 7), Membrane.INK, 2.5, true)


## Vu de dessus, museau en haut. Les deux traits clairs : le champ du corps hérité.
func _dial(at: Vector2, radius: float, px: int) -> void:
	draw_circle(at, radius, Color(0.05, 0.13, 0.15, 0.9), true, -1.0, true)
	_wedge(at, radius - 5.0, _field, Color(0.20, 0.52, 0.55))
	_wedge(at, radius - 5.0, _overlap, Color(0.55, 0.90, 0.88))
	for way: float in [-1.0, 1.0]:
		var old := Vector2.UP.rotated(way * _old_field * 0.5)
		draw_line(at + old * (radius - 16.0), at + old * radius, Membrane.PALE, 2.5, true)
	draw_circle(at, 17.0, Color(0.92, 0.95, 0.92), true, -1.0, true)
	draw_circle(at + Vector2(-7, -12), 4.5, Membrane.INK, true, -1.0, true)
	draw_circle(at + Vector2(7, -12), 4.5, Membrane.INK, true, -1.0, true)
	var seen := "vu : %d°" % roundi(rad_to_deg(_field))
	draw_string_outline(
		_strong,
		at + Vector2(-radius, radius * 0.62),
		seen,
		HORIZONTAL_ALIGNMENT_CENTER,
		radius * 2.0,
		px,
		6,
		Color(0.05, 0.13, 0.15)
	)
	draw_string(
		_strong,
		at + Vector2(-radius, radius * 0.62),
		seen,
		HORIZONTAL_ALIGNMENT_CENTER,
		radius * 2.0,
		px - 2,
		Membrane.PALE
	)


func _wedge(at: Vector2, radius: float, angle: float, color: Color) -> void:
	if angle < 0.02:
		return
	var full := angle > TAU - 0.02
	var points := PackedVector2Array() if full else PackedVector2Array([at])
	var steps := maxi(ceili(angle / 0.1), 2)
	for i in steps + (0 if full else 1):
		var a := -PI * 0.5 - angle * 0.5 + angle * i / steps
		points.append(at + Vector2.from_angle(a) * radius)
	draw_colored_polygon(points, color)
