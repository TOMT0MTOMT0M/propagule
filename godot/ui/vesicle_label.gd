extends Label
## Pastille : un mot ou deux dans une petite vésicule.

const Fonts := preload("res://ui/fonts.gd")

var _role: StringName
var _tall: int


func _init(words := "", font_size := 24, height := 52.0, role := &"Body") -> void:
	text = words
	_role = role
	_tall = font_size
	if role != &"Body":
		theme_type_variation = role
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", font_size)
	custom_minimum_size.y = height
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fit(56.0)


## Largeur : le texte plus une marge fixe.
func fit(margin: float) -> void:
	var wide := Fonts.face(_role).get_string_size(tr(text), 0, -1, _tall).x
	custom_minimum_size.x = ceilf(wide + margin)
