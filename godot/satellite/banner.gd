extends PanelContainer
## Bandeau du satellite : où l'on est, et la commande qui refait la vue. Style des écrans du jeu, sobre.

const Fonts := preload("res://ui/fonts.gd")

var _place := Label.new()
var _command := Label.new()
var _help := Label.new()


func _init() -> void:
	theme = Fonts.THEME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(0.05, 0.075, 0.085, 0.58)
	skin.set_corner_radius_all(22)
	skin.corner_detail = 12
	skin.content_margin_left = 26.0
	skin.content_margin_right = 26.0
	skin.content_margin_top = 13.0
	skin.content_margin_bottom = 14.0
	add_theme_stylebox_override("panel", skin)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 3)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lines)
	_place.theme_type_variation = &"Value"
	_command.theme_type_variation = &"Small"
	_help.theme_type_variation = &"Small"
	for label: Label in [_place, _command, _help]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(label)
	_place.add_theme_font_size_override("font_size", 19)
	_command.add_theme_font_size_override("font_size", 14)
	_help.add_theme_font_size_override("font_size", 14)
	_place.add_theme_color_override("font_color", Color(0.96, 0.98, 0.97))
	_command.add_theme_color_override("font_color", Color(0.80, 0.87, 0.87))
	_help.add_theme_color_override("font_color", Color(0.80, 0.87, 0.87, 0.62))
	_help.text = (
		"Glisser : avancer   Bouton droit : cap et inclinaison   Molette : altitude   "
		+ "O / P : heure   N : nuages   Début : nord   C : copier   H : cacher"
	)


func tell(place: String, command: String) -> void:
	_place.text = place
	_command.text = command
