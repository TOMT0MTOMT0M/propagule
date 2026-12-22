extends Control
## Le passage d'un âge à l'autre : on monte du fond vers la surface, deux phrases, puis la
## surface s'ouvre sur la rive. Pendant que la rive se construit, l'image reste sur la lumière.

const Membrane := preload("res://ui/membrane.gd")
const Caption := preload("res://ui/caption.gd")
const WATER := preload("res://game/passage.gdshader")
const RISE_SECONDS := 3.6
const OPEN_SECONDS := 1.8

var _water := ColorRect.new()
var _caption := Caption.new()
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
	add_child(_caption)
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_caption.position = Vector2(size.x * 0.5, size.y * 0.64)
	# Un à-coup de chargement ne doit pas faire sauter l'eau.
	_clock += minf(delta, 1.0 / 20.0)
	_skin.set_shader_parameter("clock", _clock)


## Monte vers la surface en disant `words`, une ligne après l'autre.
func climb(words: PackedStringArray, seconds := RISE_SECONDS, from := 0.0) -> void:
	_caption.clear()
	_skin.set_shader_parameter("rise", from)
	_skin.set_shader_parameter("opening", 0.0)
	_caption.modulate.a = 0.0
	modulate.a = 0.0
	show()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.8)
	var rise := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rise.tween_method(_set_rise, from, 1.0, seconds)
	for i in words.size():
		var label := _line(words[i])
		_caption.add_line(label)
		var shown := create_tween()
		shown.tween_interval(0.6 + i * seconds * 0.36)
		shown.tween_property(label, "modulate:a", 1.0, 0.7)
	var card := create_tween()
	card.tween_interval(0.5)
	card.tween_property(_caption, "modulate:a", 1.0, Membrane.seconds(0.25))
	await rise.finished


## La surface s'ouvre : la rive est prête derrière.
func surface() -> void:
	var tween := create_tween()
	tween.tween_property(_caption, "modulate:a", 0.0, 0.25)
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
	label.theme_type_variation = &"CardTitle"
	label.add_theme_font_size_override("font_size", 36)
	label.modulate.a = 0.0
	return label
