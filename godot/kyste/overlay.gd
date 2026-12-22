extends Node2D
## Repères posés sur la cellule pendant l'édition : poignées, sélection, poussée, équilibre.

const CellForm := preload("res://kyste/cell_form.gd")
const Membrane := preload("res://ui/membrane.gd")
const Pictogram := preload("res://ui/pictogram.gd")
const HANDLES := 16
const PALE := Color(1.0, 0.995, 0.97)
## Écart entre un organite et sa poignée de réglage, en rayons de cellule.
const KNOB_GAP := 0.09

var form: CellForm
var center := Vector2.ZERO
var heading := 0.0
var scale_px := 285.0
var unit := 1.0
var selected := -1
var hovered := -1
## Direction visée sur le contour, ou NAN.
var aimed := NAN
var symmetric := true
var mass_center := Vector2.ZERO
var ghost := Pictogram.new(&"beater", 72.0)


func _init() -> void:
	ghost.size = Vector2(72.0, 72.0)
	ghost.hide()
	add_child(ghost)


func to_screen(at: Vector2) -> Vector2:
	return center + at.rotated(heading) * scale_px


func to_cell(at: Vector2) -> Vector2:
	return ((at - center) / scale_px).rotated(-heading)


## Milieu visible d'un organite : ceux de la membrane dépassent vers l'extérieur.
func middle_of(item: Dictionary) -> Vector2:
	var at := form.position_of(item)
	var lean := Vector2.from_angle(CellForm.angle_of(item)) * float(item["size"])
	match item["kind"]:
		&"beater":
			return at + lean * 0.6
		&"taster":
			return at + lean * 0.55
		&"fringe":
			return at + lean * 0.25
		&"creel":
			return at - lean * 0.45
	return at


func reach_of(item: Dictionary) -> float:
	var part := {&"beater": 0.75, &"taster": 0.9, &"fringe": 0.95, &"creel": 0.8}
	return item["size"] * part.get(item["kind"], 1.0)


func knob_of(item: Dictionary) -> Vector2:
	var out := Vector2.from_angle(CellForm.angle_of(item))
	return middle_of(item) + out * (reach_of(item) + KNOB_GAP)


func _draw() -> void:
	if form == null or not visible:
		return
	if symmetric:
		_draw_axis()
	_draw_handles()
	_draw_push()
	if hovered >= 0 and hovered != selected and hovered < form.organelles.size():
		_ring(form.organelles[hovered], 0.45)
	if selected >= 0 and selected < form.organelles.size():
		_draw_selection(form.organelles[selected])


func _draw_axis() -> void:
	for i in 34:
		var x := -1.36 + i * 0.082
		if absf(x) > form.radius_at(0.0 if x > 0.0 else PI) + 0.05:
			var from := to_screen(Vector2(x, 0.0))
			var to := to_screen(Vector2(x + 0.035, 0.0))
			draw_line(from, to, Color(Membrane.INK, 0.45), 2.0 * unit, true)


func _draw_handles() -> void:
	for i in HANDLES:
		var angle := TAU * i / HANDLES
		_bead(Vector2.from_angle(angle) * form.radius_at(angle), 5.0)
	if is_nan(aimed):
		return
	for side: float in [1.0, -1.0] if symmetric else [1.0]:
		var out := Vector2.from_angle(aimed * side)
		var at := out * form.radius_at(aimed * side)
		_bead(at, 10.0)
		for way: float in [-1.0, 1.0]:
			var tip := to_screen(at) + out.rotated(heading) * way * 27.0 * unit
			var back := out.rotated(heading) * way * 9.0 * unit
			var wing := out.rotated(heading).orthogonal() * 7.0 * unit
			var points := PackedVector2Array([tip - back + wing, tip, tip - back - wing])
			draw_polyline(points, Membrane.INK, 3.0 * unit, true)


## Poussée de chaque Battant, et centre de masse : le bras de levier se voit.
func _draw_push() -> void:
	for item in form.organelles:
		if item["kind"] != &"beater":
			continue
		var push := -Vector2.from_angle(CellForm.angle_of(item))
		var from := form.position_of(item) + push * 0.05
		var length: float = 0.12 + 2.4 * item["size"] * item["size"]
		_arrow(to_screen(from), to_screen(from + push * length))
	var middle := to_screen(mass_center)
	draw_circle(middle, 9.0 * unit, Color(PALE, 0.85), true, -1.0, true)
	draw_circle(middle, 9.0 * unit, Membrane.INK, false, 2.2 * unit, true)
	draw_circle(middle, 3.0 * unit, Membrane.INK, true, -1.0, true)


func _draw_selection(item: Dictionary) -> void:
	_ring(item, 1.0)
	var out := Vector2.from_angle(CellForm.angle_of(item))
	var foot := to_screen(middle_of(item) + out * reach_of(item))
	var knob := to_screen(knob_of(item))
	draw_line(foot, knob, Membrane.INK, 2.5 * unit, true)
	draw_circle(knob, 11.0 * unit, Membrane.AMBER, true, -1.0, true)
	draw_circle(knob, 11.0 * unit, Membrane.INK, false, 2.5 * unit, true)


func _ring(item: Dictionary, alpha: float) -> void:
	var at := to_screen(middle_of(item))
	var radius := reach_of(item) * scale_px
	draw_circle(at, radius, Color(PALE, 0.9 * alpha), false, 5.0 * unit, true)
	draw_circle(at, radius, Color(Membrane.INK, alpha), false, 2.0 * unit, true)


func _bead(at: Vector2, radius: float) -> void:
	draw_circle(to_screen(at), radius * unit, PALE, true, -1.0, true)
	draw_circle(to_screen(at), radius * unit, Membrane.INK, false, 2.0 * unit, true)


func _arrow(from: Vector2, to: Vector2) -> void:
	var along := (to - from).normalized() * 11.0 * unit
	var side := along.orthogonal() * 0.65
	var head := PackedVector2Array([to - along + side, to, to - along - side])
	for layer: Array in [[Color(PALE, 0.8), 6.0], [Membrane.INK, 3.0]]:
		draw_line(from, to, layer[0], layer[1] * unit, true)
		draw_polyline(head, layer[0], layer[1] * unit, true)
