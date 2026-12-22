extends "res://ui/colony.gd"
## Bilan d'un âge : un titre, une phrase, des chiffres, et ce qu'on peut faire ensuite.

signal chosen(id: StringName)


## `rows` : paires [libellé, valeur]. `choices` : triplets [identifiant, mots, pictogramme].
func _init(title: String, lead: String, rows: Array, choices: Array) -> void:
	super(680.0)
	add_vesicle(VesicleLabel.new(title, 40, 74.0, &"CardTitle"), null, 40.0)
	var card := MarginContainer.new()
	card.add_theme_constant_override("margin_left", 36)
	card.add_theme_constant_override("margin_right", 36)
	card.add_theme_constant_override("margin_top", 26)
	card.add_theme_constant_override("margin_bottom", 28)
	add_vesicle(card)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 16)
	card.add_child(lines)
	var phrase := Label.new()
	phrase.text = lead
	phrase.theme_type_variation = &"Lead"
	phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phrase.custom_minimum_size.x = 600.0
	lines.add_child(phrase)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 6)
	lines.add_child(grid)
	for row: Array in rows:
		for i in 2:
			var label := Label.new()
			label.text = row[i]
			label.theme_type_variation = &"Detail" if i == 0 else &"Value"
			if i == 1:
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(label)
	var first: VesicleButton
	for choice: Array in choices:
		var button := add_button(VesicleButton.new(choice[1], choice[2]))
		button.pressed.connect(func() -> void: chosen.emit(choice[0]))
		if first == null:
			first = button
	focus_first(first)
	# Le verre plus laiteux : on lit ces chiffres sur n'importe quel fond.
	body.tune({"milk": 0.55})
