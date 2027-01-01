extends VBoxContainer
## Les commandes du temps en cours, pour le dernier périphérique utilisé seulement : capuchons
## Membrane puis ce qu'ils font.

const Keycap := preload("res://ui/keycap.gd")
const Membrane := preload("res://ui/membrane.gd")
const Bindings := preload("res://ui/bindings.gd")
const Steps := preload("res://editor/trame_steps.gd")

var _shown := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)


## `placing` : un point glisse sur la peau ; `stepped` : ce qui se règle par pas, "" : rien ;
## `tabs` : les onglets du visage.
func show_for(pad: bool, step: int, placing: bool, stepped: String, tabs: String) -> void:
	var key := "%s %d %s %s %s" % [pad, step, placing, stepped, tabs]
	if key == _shown:
		return
	_shown = key
	for row in get_children():
		row.free()
	for row: Array in _rows(pad, step, placing, stepped, tabs):
		_add(row[0], row[1])


## [[[sorte, mot, bras], ...], ce que cela fait].
func _rows(pad: bool, step: int, placing: bool, stepped: String, tabs: String) -> Array:
	var rows: Array = []
	var face := step == Steps.FACE
	var last := step == Steps.COAT
	if pad:
		var turns := "temps précédent" if last else "temps précédent, suivant"
		var shoulders := [["pad", "LB"]] if last else [["pad", "LB"], ["pad", "RB"]]
		rows.append([shoulders, turns])
		if step != Steps.SKELETON:
			rows.append([[["pad", "B"]], "retour"])
		if face:
			rows.append([[["pad", "Y"]], tabs])
		if placing:
			rows.append([[["pad", "Stick G"]], "placer"])
		if stepped != "":
			rows.append([[["dpad", "", 0], ["dpad", "", 2]], stepped])
		if step <= Steps.FLESH:
			rows.append([[["dpad", "", 0], ["dpad", "", 2]], "lignes et valeurs"])
			rows.append([[["pad", "A"]], "choisir"])
		rows.append([[["pad", "Stick D"]], "tourner"])
		if step <= Steps.FLESH:
			rows.append(
				[[["pad", "X"]], "os hérités" if step == Steps.SKELETON else "chair héritée"]
			)
		if face:
			rows.append([[["pad", "X"]], "visage hérité"])
		if last:
			rows.append([[["pad", "X"]], "bref : robe héritée ; tenu : inspirer"])
		return rows
	var back := ["key", _letter(KEY_Q)]
	var on := ["key", _letter(KEY_E)]
	rows.append([[back] if last else [back, on], "temps précédent" + ("" if last else ", suivant")])
	if step != Steps.SKELETON:
		rows.append([[["key", "Échap"]], "retour"])
	if face:
		rows.append([[["key", "Tab"]], tabs])
	if placing:
		rows.append([[["key", "Glisser"]], "placer"])
	if stepped != "":
		rows.append([[["key", "Molette"]], stepped])
	if step <= Steps.FLESH:
		var ways: Array = []
		for code: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
			ways.append(["key", _letter(code)])
		rows.append([ways, "lignes et valeurs"])
		rows.append([[["key", "Entrée"], ["key", "Clic"]], "choisir"])
	rows.append([[["key", "Clic droit"]], "tourner"])
	if step <= Steps.FLESH:
		var mine := "os hérités" if step == Steps.SKELETON else "chair héritée"
		rows.append([[["key", "R"]], mine])
	if last:
		rows.append([[["key", "R"]], "robe héritée"])
	if face:
		rows.append([[["key", "R"]], "visage hérité"])
	if last:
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
