extends VBoxContainer
## Les commandes du geste en cours, pour le dernier périphérique utilisé seulement : capuchons
## Membrane puis ce qu'ils font.

const Keycap := preload("res://ui/keycap.gd")
const Membrane := preload("res://ui/membrane.gd")
const Bindings := preload("res://ui/bindings.gd")

var _shown := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)


func show_for(pad: bool, placing: bool) -> void:
	var key := "%s %s" % [pad, placing]
	if key == _shown:
		return
	_shown = key
	for row in get_children():
		row.free()
	for row: Array in _rows(pad, placing):
		_add(row[0], row[1])


## [[[sorte, mot, bras], ...], ce que cela fait].
func _rows(pad: bool, placing: bool) -> Array:
	var rows: Array = []
	if pad:
		rows.append([[["pad", "LB"], ["pad", "RB"]], "changer de geste"])
		if placing:
			rows.append([[["pad", "Stick G"]], "placer"])
			rows.append([[["dpad", "", 0], ["dpad", "", 2]], "taille"])
		rows.append([[["pad", "Stick D"]], "tourner"])
		rows.append([[["pad", "X"]], "bref : hérité · tenu : inspirer"])
		return rows
	rows.append([[["key", _letter(KEY_Q)], ["key", _letter(KEY_E)]], "changer de geste"])
	if placing:
		rows.append([[["key", "Glisser"]], "placer"])
		rows.append([[["key", "Molette"]], "taille"])
	rows.append([[["key", "Clic droit"]], "tourner"])
	rows.append([[["key", "R"]], "corps hérité"])
	rows.append([[["key", Bindings.key_name("creature_act")]], "tenu : inspirer"])
	return rows


## La lettre que porte cette touche sur le clavier du joueur (A sur la touche Q d'un AZERTY).
func _letter(physical: Key) -> String:
	var code := DisplayServer.keyboard_get_keycode_from_physical(physical)
	return OS.get_keycode_string(code if code != KEY_NONE else physical)


func _add(caps: Array, words: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for said: Array in caps:
		var cap := Keycap.new(said[0], said[1], said[2] if said.size() > 2 else 0)
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.custom_minimum_size = Vector2(cap.width, Keycap.HIGH)
		holder.add_child(cap)
		row.add_child(holder)
	var label := Label.new()
	label.text = words
	label.theme_type_variation = &"Small"
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Membrane.INK)
	label.material = material
	row.add_child(label)
	add_child(row)
