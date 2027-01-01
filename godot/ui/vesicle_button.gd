extends Button
## Bouton-vésicule : gonfle au focus, s'enfonce au toucher. Le verre est dessiné par le corps.

const Pictogram := preload("res://ui/pictogram.gd")
const Membrane := preload("res://ui/membrane.gd")
const PICTOGRAM_SIDE := 40.0
const INSET := 26.0
const MAX_COST := 3
## Pour que les lignes de l'explication se suivent au pas du titre à la première.
const DETAIL_SPACING := -2
## Ce que les grains du coût prennent à droite, et l'air gardé au-dessus et au-dessous des lignes.
const COST_WIDE := 62.0
const AIR := 7.0

var _cost := 0
## La hauteur demandée : une explication plus longue l'agrandit, jamais l'inverse.
var _height := 0.0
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
## en grains (1 à 3) à droite. Une explication trop longue passe à la ligne et la vésicule grandit :
## aucun texte ne sort du verre.
func add_detail(detail: String, cost := 0) -> void:
	_cost = cost
	_height = custom_minimum_size.y
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", -3)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = INSET + PICTOGRAM_SIDE + 20.0
	lines.offset_right = -INSET - (COST_WIDE if cost > 0 else 0.0)
	var title := Label.new()
	title.text = text
	title.theme_type_variation = &"Value"
	lines.add_child(title)
	var small := Label.new()
	small.text = detail
	small.theme_type_variation = &"Small"
	small.add_theme_constant_override("line_spacing", DETAIL_SPACING)
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(small)
	text = ""
	lines.minimum_size_changed.connect(_make_room.bind(lines))


func _make_room(lines: VBoxContainer) -> void:
	# Avant d'être rangé, le bouton n'a pas de largeur : chaque mot prendrait sa ligne.
	if size.x + lines.offset_right - lines.offset_left < 1.0:
		return
	var tall := maxf(_height, lines.get_combined_minimum_size().y + 2.0 * AIR)
	custom_minimum_size.y = tall
	if _pictogram != null:
		_pictogram.position.y = (tall - PICTOGRAM_SIDE) * 0.5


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
