extends "res://editor/trame_card.gd"
## La frise des quatre temps de la Trame, en haut de l'écran : où j'en suis, ce qui vient. Un temps
## déjà vu se rouvre d'un clic ; ceux d'après attendent « Continuer ».

signal picked(step: int)

const Chip := preload("res://editor/trame_chip.gd")
const SKELETON := 0
const FLESH := 1
const FACE := 2
const COAT := 3
const NAMES := ["Squelette", "Chair et peau", "Yeux et bouche", "Robe"]

var _chips: Array[Button] = []


func _init() -> void:
	super(820.0, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for i in NAMES.size():
		var chip := Chip.make("%d · %s" % [i + 1, NAMES[i]], true)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# La manette passe d'un temps à l'autre par LB et RB : la frise ne prend pas le focus.
		chip.focus_mode = Control.FOCUS_NONE
		var later := Membrane.chip(Color(0.05, 0.20, 0.22, 0.04), 22.0)
		later.content_margin_left = 16.0
		later.content_margin_right = 16.0
		chip.add_theme_stylebox_override("disabled", later)
		chip.add_theme_color_override("font_disabled_color", Color(Membrane.INK, 0.5))
		chip.pressed.connect(func() -> void: picked.emit(i))
		row.add_child(chip)
		_chips.append(chip)
	add(row)


## `seen` : le temps le plus avancé déjà ouvert.
func show_step(step: int, seen: int) -> void:
	for i in _chips.size():
		_chips[i].set_pressed_no_signal(i == step)
		_chips[i].disabled = i > seen


## Un appui franc, qui abrège la construction et agit quand même. Revenir en arrière la rembobine
## d'où elle est, et tourner la créature ne l'interrompt pas.
static func abridges(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key != null and key.physical_keycode in [KEY_Q, KEY_ESCAPE]:
		return false
	var button := event as InputEventJoypadButton
	if button != null and button.button_index in [JOY_BUTTON_B, JOY_BUTTON_LEFT_SHOULDER]:
		return false
	var click := event as InputEventMouseButton
	if click != null:
		return click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventJoypadMotion:
		return event.axis < JOY_AXIS_RIGHT_X and absf(event.axis_value) > 0.4
	return event.is_pressed() and not event.is_echo()


## Le remplissage du bouton « Inspirer » tenu ; `share` : 0 à 1.
static func draw_fill(fill: Control, button: Button, share: float) -> void:
	var box := Membrane.chip(Color(Membrane.AMBER, 1.0), 22.0)
	var wide := maxf(fill.size.x * clampf(share, 0.0, 1.0), 44.0)
	fill.draw_style_box(box, Rect2(0.0, 0.0, wide, fill.size.y))
	var font := button.get_theme_font("font")
	var px := button.get_theme_font_size("font_size")
	var base := Vector2(0.0, fill.size.y * 0.5 + px * 0.36)
	fill.draw_string(
		font, base, "Inspire…", HORIZONTAL_ALIGNMENT_CENTER, fill.size.x, px, Membrane.INK
	)
