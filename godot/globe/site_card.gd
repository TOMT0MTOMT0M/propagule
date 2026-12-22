extends "res://ui/colony.gd"
## Fiche courte d'un site de départ, en verre « Membrane ».

signal chosen

var _title: Label
var _place: Label
var _rows := {}
var _button: VesicleButton


func _init() -> void:
	super(430.0)
	var sheet := MarginContainer.new()
	for side: String in ["left", "right"]:
		sheet.add_theme_constant_override("margin_" + side, 34)
	for side: String in ["top", "bottom"]:
		sheet.add_theme_constant_override("margin_" + side, 26)
	add_vesicle(sheet)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 12)
	sheet.add_child(lines)
	_title = _word(lines, 32)
	_place = _word(lines, 19)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6.0
	lines.add_child(gap)
	for entry: Array in [
		[&"temperature", "Température", 0],
		[&"salt", "Salinité", 5],
		[&"light", "Lumière", 5],
		[&"hard", "Difficulté", 0],
	]:
		var row := HBoxContainer.new()
		lines.add_child(row)
		_word(row, 21).text = entry[1]
		row.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if entry[2] > 0:
			var grains := Grains.new()
			row.add_child(grains)
			_rows[entry[0]] = grains
		else:
			_rows[entry[0]] = _word(row, 21)
	_button = add_button(VesicleButton.new("Naître ici"))
	_button.pressed.connect(func() -> void: chosen.emit())


func fill(site: Dictionary) -> void:
	_title.text = site["name"]
	_place.text = site["place"]
	_rows[&"temperature"].text = site["temperature"]
	_rows[&"salt"].show_level(site["salt"])
	_rows[&"light"].show_level(site["light"])
	_rows[&"hard"].text = site["level"]


## Affiche la fiche sans voler le focus ; `take_focus` quand le site est choisi.
func present(take_focus: bool) -> void:
	if not visible:
		show()
		_fade(0.0, 1.0)
	elif modulate.a < 1.0:
		_fade(modulate.a, 1.0)
	if take_focus:
		_button.grab_focus()


func _word(within: Container, font_size: int) -> Label:
	var made := Label.new()
	made.add_theme_font_size_override("font_size", font_size)
	within.add_child(made)
	return made


## Niveau de 0 à 5, en grains pleins ou creux.
class Grains:
	extends Control

	var _level := 0

	func _init() -> void:
		custom_minimum_size = Vector2(5 * 22.0, 24.0)

	func show_level(level: int) -> void:
		_level = level
		queue_redraw()

	func _draw() -> void:
		for i in 5:
			var at := Vector2(size.x - 8.0 - (4 - i) * 22.0, size.y * 0.5)
			if i < _level:
				draw_circle(at, 7.0, Membrane.INK, true, -1.0, true)
			else:
				draw_circle(at, 6.0, Color(Membrane.INK, 0.55), false, 1.6, true)
