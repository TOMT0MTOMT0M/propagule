extends Label
## Pastille : un mot ou deux dans une petite vésicule.


func _init(words := "", font_size := 24, height := 52.0) -> void:
	text = words
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", font_size)
	custom_minimum_size.y = height
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fit(56.0)


## Largeur : le texte plus une marge fixe.
func fit(margin: float) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(tr(text), 0, -1, get_theme_font_size("font_size")).x
	custom_minimum_size.x = ceilf(wide + margin)
