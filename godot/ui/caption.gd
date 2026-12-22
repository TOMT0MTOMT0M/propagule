extends Control
## Légende de verre : une vésicule centrée qui porte quelques lignes (mort, Étiage, passage).
## `position` est le milieu de son bord haut ; elle prend la taille de ce qu'on y écrit.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const MARGINS := {"left": 60, "right": 60, "top": 22, "bottom": 26}
const DENSITY := 0.6

var _body := GlassBody.new()
var _card := MarginContainer.new()
var _lines := VBoxContainer.new()
var _ink: ShaderMaterial


func _init() -> void:
	theme = THEME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in MARGINS:
		_card.add_theme_constant_override("margin_" + side, MARGINS[side])
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_theme_constant_override("separation", 6)
	_card.add_child(_lines)
	add_child(_card)
	_body.follow(_card, 52.0, 7.0)
	_ink = Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(_ink)
	set_density(DENSITY)


## Verre plus ou moins dense (devant un fond noir, un verre léger évite la plaque grise).
func set_density(value: float) -> void:
	var density := Membrane.SOLID if Membrane.contrast else value
	_body.tune({"solidity": density})
	_ink.set_shader_parameter("solidity", density)


## Verre sombre, teinté et bombé, à l'encre claire, quel que soit le fond. Devant un fond
## presque noir, le verre y passe de lui-même : inutile de l'appeler.
func set_dark(on: bool) -> void:
	var forced := 1.0 if on else 0.0
	_body.tune({"dark": forced})
	_ink.set_shader_parameter("dark", forced)


## Une ligne de plus, centrée, à l'encre du verre.
func add_line(label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.material = _ink
	_lines.add_child(label)


func clear() -> void:
	for old in _lines.get_children():
		_lines.remove_child(old)
		old.queue_free()


func _process(_delta: float) -> void:
	_card.reset_size()
	_card.position = Vector2(-_card.size.x * 0.5, 0.0).round()
