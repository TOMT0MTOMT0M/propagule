extends Range
## Curseur : un capillaire rempli jusqu'à une goutte mobile. Clavier, souris et manette.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const HEIGHT := 48.0
const TRACK := 24.0

var _track := Control.new()
var _knob := Control.new()
var _body: GlassBody


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(220.0, HEIGHT)
	for part: Control in [_track, _knob]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(part)
	_knob.size = Vector2(HEIGHT, HEIGHT)
	_knob.draw.connect(_draw_nucleus)
	resized.connect(_place)
	value_changed.connect(func(_value: float) -> void: _place())
	mouse_entered.connect(grab_focus)


func join(body: GlassBody) -> void:
	_body = body
	_body.follow(_track)
	_body.follow(_knob)
	focus_entered.connect(func() -> void: _body.set_focus(_knob, true))
	focus_exited.connect(func() -> void: _body.set_focus(_knob, false))
	_place()


## Replace la goutte après un `set_value_no_signal`.
func show_state() -> void:
	_place()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		value -= step
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		value += step
		accept_event()
	elif event is InputEventMouse and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var reach := maxf(size.x - HEIGHT, 1.0)
		ratio = clampf((event.position.x - HEIGHT * 0.5) / reach, 0.0, 1.0)
		accept_event()


func _place() -> void:
	_track.position = Vector2(0.0, (size.y - TRACK) * 0.5)
	_track.size = Vector2(size.x, TRACK)
	_knob.position = Vector2(ratio * (size.x - HEIGHT), (size.y - HEIGHT) * 0.5)
	if _body != null:
		_body.set_level(_track, clampf((_knob.position.x - 2.0) / size.x, 0.0, 1.0))


## Le noyau : il distingue la goutte mobile de son capillaire.
func _draw_nucleus() -> void:
	_knob.draw_circle(_knob.size * 0.5, 6.0, Membrane.INK, true, -1.0, true)
