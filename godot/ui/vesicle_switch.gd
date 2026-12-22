extends BaseButton
## Interrupteur : une goutte passe d'un bout à l'autre d'un capillaire, qui se remplit.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const SIDE := 48.0
const TRACK := 30.0

var _track := Control.new()
var _knob := Control.new()
var _body: GlassBody
var _travel := 0.0


func _init() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(104.0, SIDE)
	size_flags_horizontal = Control.SIZE_SHRINK_END
	for part: Control in [_track, _knob]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(part)
	_knob.size = Vector2(SIDE, SIDE)
	_knob.draw.connect(_draw_nucleus)
	_track.position.y = (SIDE - TRACK) * 0.5
	_track.size = Vector2(custom_minimum_size.x, TRACK)
	mouse_entered.connect(grab_focus)
	toggled.connect(_on_toggled)


func join(body: GlassBody) -> void:
	_body = body
	_body.follow(_track)
	_body.follow(_knob)
	focus_entered.connect(func() -> void: _body.set_focus(_knob, true))
	focus_exited.connect(func() -> void: _body.set_focus(_knob, false))
	_slide(1.0 if button_pressed else 0.0)


## Replace la goutte après un `set_pressed_no_signal`.
func show_state() -> void:
	if _body != null:
		_slide(1.0 if button_pressed else 0.0)


func _on_toggled(on: bool) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(_slide, _travel, 1.0 if on else 0.0, Membrane.seconds(0.22))


func _slide(travel: float) -> void:
	_travel = travel
	_knob.position.x = travel * (custom_minimum_size.x - SIDE)
	_body.set_level(_track, clampf(travel, 0.0, 1.0))


## Le noyau : il distingue la goutte mobile de son capillaire.
func _draw_nucleus() -> void:
	_knob.draw_circle(_knob.size * 0.5, 6.0, Membrane.INK, true, -1.0, true)
