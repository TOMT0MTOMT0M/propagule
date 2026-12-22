extends Control
## Le passage d'un âge à l'autre : on monte du fond vers la surface, deux phrases, puis la
## surface s'ouvre sur la rive. Pendant que la rive se construit, l'image reste sur la lumière.

const Fonts := preload("res://ui/fonts.gd")
const WATER := preload("res://game/passage.gdshader")
const RISE_SECONDS := 3.6
const OPEN_SECONDS := 1.8

var _water := ColorRect.new()
var _lines := VBoxContainer.new()
var _skin := ShaderMaterial.new()
var _clock := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_skin.shader = WATER
	_water.material = _skin
	_water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_water.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_water)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.alignment = BoxContainer.ALIGNMENT_CENTER
	_lines.add_theme_constant_override("separation", 10)
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.anchor_top = 0.50
	_lines.anchor_bottom = 0.90
	add_child(_lines)
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	# Un à-coup de chargement ne doit pas faire sauter l'eau.
	_clock += minf(delta, 1.0 / 20.0)
	_skin.set_shader_parameter("clock", _clock)


## Monte vers la surface en disant `words`, une ligne après l'autre.
func climb(words: PackedStringArray, seconds := RISE_SECONDS, from := 0.0) -> void:
	for old in _lines.get_children():
		old.queue_free()
	_skin.set_shader_parameter("rise", from)
	_skin.set_shader_parameter("opening", 0.0)
	_lines.modulate.a = 1.0
	modulate.a = 0.0
	show()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.8)
	var rise := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rise.tween_method(_set_rise, from, 1.0, seconds)
	for i in words.size():
		var label := _line(words[i])
		_lines.add_child(label)
		var shown := create_tween()
		shown.tween_interval(0.6 + i * seconds * 0.36)
		shown.tween_property(label, "modulate:a", 1.0, 0.7)
	await rise.finished


## La surface s'ouvre : la rive est prête derrière.
func surface() -> void:
	var tween := create_tween()
	tween.tween_property(_lines, "modulate:a", 0.0, 0.5)
	await tween.finished
	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_method(_set_opening, 0.0, 1.0, OPEN_SECONDS)
	await tween.finished
	hide()


func _set_rise(value: float) -> void:
	_skin.set_shader_parameter("rise", value)


func _set_opening(value: float) -> void:
	_skin.set_shader_parameter("opening", value)


func _line(words: String) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", Fonts.face(&"CardTitle"))
	label.add_theme_font_size_override("font_size", 38)
	label.add_theme_color_override("font_color", Color(0.93, 0.97, 0.93))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.05, 0.06, 0.7))
	label.add_theme_constant_override("shadow_outline_size", 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.modulate.a = 0.0
	return label
