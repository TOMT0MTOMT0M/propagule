extends Control
## Une carte de verre : une vésicule qui prend la taille de ce qu'on y range.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const DENSITY := 0.66

var body := GlassBody.new()
var lines := VBoxContainer.new()
## Rend la position de la carte d'après sa taille.
var place := Callable()

var _frame := MarginContainer.new()
var _ink: ShaderMaterial


func _init(wide: float, separation := 8) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	_frame.custom_minimum_size.x = wide
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	for side: String in ["left", "right"]:
		_frame.add_theme_constant_override("margin_" + side, 28)
	for side: String in ["top", "bottom"]:
		_frame.add_theme_constant_override("margin_" + side, 22)
	lines.add_theme_constant_override("separation", separation)
	_frame.add_child(lines)
	add_child(_frame)
	body.follow(_frame, 40.0, 5.0)
	_ink = Membrane.make_material(Membrane.INK_SHADER)
	body.share_ink(_ink)
	var density := Membrane.SOLID if Membrane.contrast else DENSITY
	body.tune({"solidity": density})
	_ink.set_shader_parameter("solidity", density)


func add(control: Control) -> Control:
	lines.add_child(control)
	control.material = _ink
	Membrane.ink(control, _ink)
	return control


## La hauteur de la carte : celle de ce qu'elle porte (`size` reste nulle).
func tall() -> float:
	return _frame.size.y


func _process(_delta: float) -> void:
	_frame.reset_size()
	if place.is_valid():
		position = place.call(_frame.size)
