class_name BakeCurtain
extends CanvasLayer
## Rideau de chargement sobre, au-dessus de tout : fond opaque, une ligne et une barre fine.
## `bar` et `label` sont publics pour être habillés plus tard (style « Membrane »).

@export var background_color := Color(0.012, 0.035, 0.045, 1.0):
	set(value):
		background_color = value
		if _background != null:
			_background.color = value
## Avale clavier et manette tant que le rideau est baissé (la souris est arrêtée par le fond).
@export var blocks_input := true

var bar: ProgressBar
var label: Label

var _root: Control
var _background: ColorRect


func _init() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.resized.connect(_fit)
	add_child(_root)

	_background = ColorRect.new()
	_background.color = background_color
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_background)

	var column := VBoxContainer.new()
	column.anchor_left = 0.25
	column.anchor_right = 0.75
	column.anchor_top = 0.88
	column.anchor_bottom = 0.88
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.add_theme_constant_override("separation", 14)
	_root.add_child(column)

	label = Label.new()
	label.text = "Préparation en cours…"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color(0.8, 0.9, 0.9))
	column.add_child(label)

	bar = ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 4.0
	bar.add_theme_stylebox_override("background", _flat(Color(1.0, 1.0, 1.0, 0.1)))
	bar.add_theme_stylebox_override("fill", _flat(Color(0.55, 0.85, 0.8)))
	column.add_child(bar)


func _ready() -> void:
	_fit()
	if blocks_input:
		get_viewport().gui_release_focus()


func _input(event: InputEvent) -> void:
	if blocks_input and (event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()


func bind(loader: BakeLoader) -> void:
	loader.step_started.connect(_on_step_started)
	loader.progress.connect(set_ratio)


func set_label(text: String) -> void:
	label.text = text


func set_ratio(ratio: float) -> void:
	bar.value = clampf(ratio, 0.0, 1.0)


## Fond le rideau puis le libère.
func lift(seconds := 0.6) -> void:
	blocks_input = false
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_inside_tree() and seconds > 0.0:
		var tween := create_tween()
		tween.tween_property(_root, "modulate:a", 0.0, seconds)
		await tween.finished
	queue_free()


func _on_step_started(_id: StringName, text: String) -> void:
	set_label(text)


func _fit() -> void:
	label.add_theme_font_size_override("font_size", clampi(int(_root.size.y / 48.0), 14, 44))


func _flat(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(2)
	return box
