extends Button
## Bouton-vésicule : gonfle au focus, s'enfonce au toucher. Le verre est dessiné par le corps.

const Pictogram := preload("res://ui/pictogram.gd")
const Membrane := preload("res://ui/membrane.gd")
const PICTOGRAM_SIDE := 40.0
const INSET := 26.0
const MAX_COST := 3
## Pour que les lignes de l'explication se suivent au pas du titre à la première.
const DETAIL_SPACING := -2

var _cost := 0
var _pictogram: Pictogram


func _init(label := "", pictogram: StringName = &"", height := 72.0) -> void:
	text = label
	custom_minimum_size.y = height
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not pictogram.is_empty():
		_pictogram = Pictogram.new(pictogram, PICTOGRAM_SIDE)
		_pictogram.size = Vector2(PICTOGRAM_SIDE, PICTOGRAM_SIDE)
		_pictogram.position = Vector2(INSET, (height - PICTOGRAM_SIDE) * 0.5)
		add_child(_pictogram)
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		var roomy := StyleBoxEmpty.new()
		roomy.content_margin_left = INSET + PICTOGRAM_SIDE + 20.0
		roomy.content_margin_right = INSET
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(state, roomy)
	mouse_entered.connect(_on_mouse_entered)


## Titre plus fort, explication plus petite dessous (une ligne ou plusieurs, au même pas), et coût
## en grains (1 à 3) à droite.
func add_detail(detail: String, cost := 0) -> void:
	_cost = cost
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", -3)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = INSET + PICTOGRAM_SIDE + 20.0
	var title := Label.new()
	title.text = text
	title.theme_type_variation = &"Value"
	lines.add_child(title)
	var small := Label.new()
	small.text = detail
	small.theme_type_variation = &"Small"
	small.add_theme_constant_override("line_spacing", DETAIL_SPACING)
	lines.add_child(small)
	text = ""


func _draw() -> void:
	for i in MAX_COST if _cost > 0 else 0:
		var at := Vector2(size.x - INSET - 8.0 - (MAX_COST - 1 - i) * 21.0, size.y * 0.5)
		if i < _cost:
			draw_circle(at, 7.0, Membrane.INK, true, -1.0, true)
		else:
			draw_circle(at, 6.0, Color(Membrane.INK, 0.55), false, 1.6, true)


func _on_mouse_entered() -> void:
	if focus_mode != Control.FOCUS_NONE and not disabled:
		grab_focus()
