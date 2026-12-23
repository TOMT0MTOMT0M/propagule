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


## Le bouton A de la manette appuie sur la pastille qui a le focus, même si l'écran s'ouvre
## sans être passé par la cellule (elle le règle aussi).
static func accept_with_pad() -> void:
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.device = -1
	if not InputMap.action_has_event("ui_accept", button):
		InputMap.action_add_event("ui_accept", button)


## Des marges plus fines de chaque côté du mot, pour quatre pastilles de front.
static func tighten(button: Button, margin: float) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box: StyleBox = button.get_theme_stylebox(state).duplicate()
		box.content_margin_left = margin
		box.content_margin_right = margin
		button.add_theme_stylebox_override(state, box)


## Hors de portée : le mot reste sombre et lisible, `price` s'écrit en orange dessous (à la place
## de la seconde ligne du bouton) ; la pastille garde le focus, qui dit pourquoi. "" : abordable.
static func refused_price(button: Button, price: String) -> void:
	var note := button.get_node_or_null(^"Price") as Label
	if note == null:
		if price == "":
			return
		note = Label.new()
		note.name = "Price"
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		note.grow_vertical = Control.GROW_DIRECTION_BEGIN
		note.offset_bottom = -6.0
		note.add_theme_color_override("font_color", Color(0.62, 0.20, 0.0))
		note.add_theme_font_size_override("font_size", button.get_theme_font_size("font_size"))
		note.add_theme_font_override("font", button.get_theme_font("font"))
		button.add_child(note)
	note.visible = price != ""
	note.text = price


## Range des lignes de pastilles pour les flèches et le stick : ils restent dans les lignes, et
## `under` est à une pression de la dernière.
static func weave(lines: Array, under: Control) -> void:
	for y in lines.size():
		var line: Array = lines[y]
		for x in line.size():
			var chip: Button = line[x]
			chip.focus_neighbor_left = chip.get_path_to(line[maxi(x - 1, 0)])
			chip.focus_neighbor_right = chip.get_path_to(line[mini(x + 1, line.size() - 1)])
			var above: Array = lines[maxi(y - 1, 0)]
			chip.focus_neighbor_top = chip.get_path_to(above[mini(x, above.size() - 1)])
			var next := under
			if y + 1 < lines.size():
				next = lines[y + 1][mini(x, lines[y + 1].size() - 1)]
			chip.focus_neighbor_bottom = chip.get_path_to(next)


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
