extends Control
## Des barres fines, une par mesure, avec l'ancienne valeur en repère si on compare.

const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const Settings := preload("res://ui/settings.gd")
const ROW := 30.0
const FONT_PX := 19

var _rows: Array
var _now := {}
var _before := {}
var _extra := {}
var _font := Fonts.face(&"Value")


## `rows` : [mot, clé].
func _init(rows: Array) -> void:
	_rows = rows
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	custom_minimum_size.y = rows_height()


func rows_height() -> float:
	return _rows.size() * ROW * float(Settings.value("text"))


## Parts de 0 à 1 ; `before` : repère de la forme de départ ; `words` : texte en bout de ligne.
func show_shares(now: Dictionary, before := {}, words := {}) -> void:
	_now = now
	_before = before
	_extra = words
	queue_redraw()


func _draw() -> void:
	var factor := float(Settings.value("text"))
	var px := roundi(FONT_PX * factor)
	var high := ROW * factor
	var label_wide := 122.0 * factor
	var tail := 84.0 * factor if not _extra.is_empty() else 0.0
	for i in _rows.size():
		var key: String = _rows[i][1]
		var mid := (i + 0.5) * high
		var base := Vector2(0.0, mid + px * 0.36)
		draw_string(_font, base, _rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Membrane.INK)
		var wide := size.x - label_wide - tail
		var from := Vector2(label_wide, mid)
		draw_line(from, from + Vector2(wide, 0.0), Color(Membrane.INK, 0.18), 9.0, true)
		var share := clampf(_now.get(key, 0.0), 0.0, 1.0)
		draw_line(from, from + Vector2(wide * share, 0.0), Color(0.05, 0.33, 0.36), 9.0, true)
		if _before.has(key):
			var mark := from + Vector2(wide * clampf(_before[key], 0.0, 1.0), 0.0)
			draw_line(mark - Vector2(0, 9), mark + Vector2(0, 9), Membrane.INK, 3.0, true)
		if _extra.has(key):
			var at := Vector2(size.x - tail, base.y)
			draw_string(
				_font, at, _extra[key], HORIZONTAL_ALIGNMENT_RIGHT, tail, px, Membrane.INK
			)
