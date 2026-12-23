extends RefCounted
## La pastille des boutons de la Trame.

const Membrane := preload("res://ui/membrane.gd")


## Une pastille : remplie quand elle est choisie, cerclée d'encre quand elle a le focus.
static func make(words: String, toggle: bool) -> Button:
	var button := Button.new()
	button.text = words
	button.toggle_mode = toggle
	button.custom_minimum_size.y = 52.0
	var plain := Membrane.chip(Color(0.05, 0.20, 0.22, 0.13), 22.0)
	var over := Membrane.chip(Color(0.05, 0.20, 0.22, 0.22), 22.0)
	var chosen := Membrane.chip(Color(1.0, 1.0, 0.98, 0.95), 22.0)
	chosen.set_border_width_all(2)
	chosen.border_color = Color(0.05, 0.33, 0.36)
	var ring := Membrane.chip(Color(1.0, 1.0, 1.0, 0.0), 22.0)
	ring.draw_center = false
	ring.set_border_width_all(4)
	ring.border_color = Membrane.INK
	ring.set_expand_margin_all(4.0)
	for box: StyleBoxFlat in [plain, over, chosen]:
		box.content_margin_left = 16.0
		box.content_margin_right = 16.0
	button.add_theme_stylebox_override("normal", plain)
	button.add_theme_stylebox_override("hover", over)
	button.add_theme_stylebox_override("pressed", chosen)
	button.add_theme_stylebox_override("hover_pressed", chosen)
	button.add_theme_stylebox_override("focus", ring)
	for state: String in ["font", "font_hover", "font_pressed", "font_hover_pressed", "font_focus"]:
		button.add_theme_color_override(state + "_color", Membrane.INK)
	return button


## Un choix refusé : la pastille rougit pendant `shown` secondes.
static func refuse(button: Button, shown: float) -> void:
	# L'encre des cartes ignore `modulate` : le refus se lit sur un bord rouge-orangé.
	var box: StyleBoxFlat = button.get_theme_stylebox("normal")
	if box.border_color == Membrane.DANGER:
		return
	var hover: StyleBox = button.get_theme_stylebox("hover")
	var red := box.duplicate() as StyleBoxFlat
	red.set_border_width_all(4)
	red.border_color = Membrane.DANGER
	button.add_theme_stylebox_override("normal", red)
	button.add_theme_stylebox_override("hover", red)
	# Attaché au bouton : rien ne reste à rappeler si l'écran se ferme avant.
	var back := button.create_tween()
	back.tween_interval(shown)
	back.tween_callback(
		func() -> void:
			button.add_theme_stylebox_override("normal", box)
			button.add_theme_stylebox_override("hover", hover)
	)
