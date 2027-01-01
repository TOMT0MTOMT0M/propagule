extends Control
## Les sens du corps : un cadran vu de dessus (ce qui est vu, ce qui ne l'est pas), puis une ligne
## par mesure, « hérité → choisi », et une barre avec le corps hérité en repère.

const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const Settings := preload("res://ui/settings.gd")
const Words := preload("res://editor/trame_words.gd")
const DIAL := 130.0
const ROW := 52.0
## Un sens inchangé tient sur une ligne grise, sans barre.
const STILL := 32.0
const FONT_PX := 22
const FILL := Color(0.05, 0.33, 0.36)
## Encre d'une valeur dont la pastille est orange (coût, danger).
const MARK_PAD := 8.0

## Ce qui se dit du corps entier : [mot, clé], dans cet ordre.
const BODY := [
	["Masse", "mass"],
	["Course", "sprint"],
	["Saut", "jump_height"],
	["Nage", "swim"],
	["Creuse", "dig_soft"],
]

## Yeux du corps montré.
var eyes := 2

## Angles en radians.
## Le cadran n'accompagne que les sens.
var _dialled := true
var _field := 0.0
var _overlap := 0.0
var _old_field := 0.0
## [mot, part de 0 à 1 (< 0 : sans barre), part héritée, écrit, a changé, ton : 0 rien, 1 coût,
## 2 perte].
var _rows: Array = []
var _strong := Fonts.face(&"Value")
var _plain := Fonts.face(&"Small")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Les sens du corps montré face à ceux du corps hérité ; `upkeep` : faim en plus, en %.
func show_body(now_senses: Dictionary, old: Dictionary, upkeep: int) -> void:
	var rows: Array = []
	for row: Array in [
		["Champ de vue", "field", TAU],
		["Vu des deux yeux", "overlap", TAU],
		["Vue de nuit", "night", 1.0],
	]:
		var now := roundi(float(now_senses[row[1]]) / row[2] * 100.0)
		var was := roundi(float(old[row[1]]) / row[2] * 100.0)
		var tone := 2 if row[1] == "night" and now - was <= -15 else 0
		rows.append(_row(row[0], "bite", was, now, now / 100.0, was / 100.0, tone))
	for row: Array in [["Portée bouche", "mouth_reach"], ["Bouchée", "bite"]]:
		var now := float(now_senses[row[1]]) / maxf(float(old[row[1]]), 0.001) * 100.0
		rows.append(_row(row[0], "bite", 100.0, now, now / 200.0, 0.5, 0))
	rows.append(_against("Hauteur d’œil", "eye_height", now_senses, old))
	rows.append(_hunger(upkeep))
	# Ce qui change d'abord ; le reste attend en gris, en dessous.
	var first := rows.filter(func(row: Array) -> bool: return row[4])
	var rest := rows.filter(func(row: Array) -> bool: return not row[4])
	show_senses(now_senses["field"], now_senses["overlap"], old["field"], first + rest)


## Ce que valent les os et la chair, face au corps hérité : l'ordre des lignes ne bouge pas.
## `now` et `old` : capacités du pont (`senses` compris).
func show_frame(now: Dictionary, old: Dictionary, upkeep: int) -> void:
	var rows: Array = []
	for row: Array in BODY:
		rows.append(_against(row[0], row[1], now, old))
	rows.append(_against("Hauteur d’œil", "eye_height", now["senses"], old["senses"]))
	var was := float(old["senses"]["bite"])
	var bite := float(now["senses"]["bite"]) / maxf(was, 0.0001) * 100.0
	rows.append(_row("Bouchée", "bite", 100.0, bite, bite / 200.0, 0.5, 0))
	rows.append(_hunger(upkeep))
	_dialled = false
	_lay(rows)


static func _row(
	word: String, key: String, was: float, now: float, share: float, mark: float, tone: int
) -> Array:
	var changed := Words.amount(key, was) != Words.amount(key, now)
	return [word, share, mark, Words.change(key, was, now), changed, tone if changed else 0]


static func _hunger(upkeep: int) -> Array:
	var tone := 1 if upkeep > 0 else 0
	return _row("Faim", "hunger", 100.0, 100.0 + upkeep, (100 + upkeep) / 200.0, 0.5, tone)


## La moitié de la barre pour l'hérité ; perdre une capacité est un danger. Oui ou non : sans barre.
static func _against(word: String, key: String, now: Dictionary, old: Dictionary) -> Array:
	var value := float(now[key])
	var was := float(old[key])
	var share := value / (was * 2.0) if was > 0.0 else (1.0 if value > 0.0 else 0.0)
	if key == "dig_soft":
		share = -1.0
	return _row(word, key, was, value, share, 0.5, 2 if was > 0.0 and value <= 0.0 else 0)


func show_senses(field: float, overlap: float, old_field: float, rows: Array) -> void:
	_field = field
	_overlap = overlap
	_old_field = old_field
	_dialled = true
	_lay(rows)


func _lay(rows: Array) -> void:
	_rows = rows
	var tall := 0.0
	for row: Array in rows:
		tall += _height(row)
	var factor := float(Settings.value("text"))
	custom_minimum_size.y = tall * factor + 8.0
	if _dialled:
		custom_minimum_size.y += DIAL + FONT_PX * factor + 8.0
	queue_redraw()


static func _height(row: Array) -> float:
	return ROW if row[4] and row[1] >= 0.0 else STILL


func _draw() -> void:
	var factor := float(Settings.value("text"))
	var px := roundi(FONT_PX * factor)
	var top := 4.0
	if _dialled:
		_dial(Vector2(size.x * 0.5, DIAL * 0.5), DIAL * 0.5 - 8.0, px)
		top = DIAL + px + 12.0
	for row: Array in _rows:
		var base := Vector2(0.0, top + px)
		if not row[4]:
			var grey := Color(Membrane.INK, 0.74)
			draw_string(_plain, base, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px - 2, grey)
			draw_string(
				_plain, base, row[3], HORIZONTAL_ALIGNMENT_RIGHT, size.x - MARK_PAD, px - 2, grey
			)
			top += _height(row) * factor
			continue
		draw_string(_strong, base, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Membrane.INK)
		# Ambre : un coût (la faim qui monte) ; rouge-orangé : une perte. Sinon le corps change.
		if row[5] > 0:
			var wide := _strong.get_string_size(row[3], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var color := Membrane.DANGER if row[5] == 2 else Membrane.AMBER
			var box := Rect2(size.x - wide - MARK_PAD * 2.0, top + px * 0.04, wide, px * 1.22)
			draw_style_box(Membrane.chip(color, 11.0), box.grow_individual(0, 0, MARK_PAD * 2.0, 0))
		draw_string(
			_strong, base, row[3], HORIZONTAL_ALIGNMENT_RIGHT, size.x - MARK_PAD, px, Membrane.INK
		)
		if row[1] >= 0.0:
			var from := Vector2(4.0, top + px + 11.0)
			var wide := size.x - 8.0
			draw_line(from, from + Vector2(wide, 0.0), Color(Membrane.INK, 0.16), 7.0, true)
			var fill := Membrane.DANGER if row[5] == 2 else FILL
			var full := from + Vector2(wide * clampf(row[1], 0.02, 1.0), 0.0)
			draw_line(from, full, fill, 7.0, true)
			var mark := from + Vector2(wide * clampf(row[2], 0.0, 1.0), 0.0)
			draw_line(mark - Vector2(0, 7), mark + Vector2(0, 7), Membrane.INK, 2.5, true)
		top += _height(row) * factor


## Vu de dessus, l'avant en haut. Les deux traits clairs : le champ du corps hérité.
func _dial(at: Vector2, radius: float, px: int) -> void:
	draw_circle(at, radius, Color(0.05, 0.13, 0.15, 0.9), true, -1.0, true)
	_wedge(at, radius - 5.0, _field, Color(0.20, 0.52, 0.55))
	_wedge(at, radius - 5.0, _overlap, Color(0.55, 0.90, 0.88))
	for way: float in [-1.0, 1.0]:
		var old := Vector2.UP.rotated(way * _old_field * 0.5)
		draw_line(at + old * (radius - 16.0), at + old * radius, Membrane.PALE, 2.5, true)
	draw_circle(at, 17.0, Color(0.92, 0.95, 0.92), true, -1.0, true)
	var apart := minf(14.0, 28.0 / maxf(eyes - 1.0, 1.0))
	for i in eyes:
		var side := (i - (eyes - 1) * 0.5) * apart
		draw_circle(at + Vector2(side, -12), minf(4.5, apart * 0.4), Membrane.INK, true, -1.0, true)
	var seen := "vu : %d°" % roundi(rad_to_deg(_field))
	var under := at + Vector2(-radius * 2.0, radius + px + 2.0)
	draw_string(
		_strong, under, seen, HORIZONTAL_ALIGNMENT_CENTER, radius * 4.0, px - 2, Membrane.INK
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
