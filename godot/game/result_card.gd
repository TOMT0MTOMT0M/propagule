extends "res://ui/colony.gd"
## Bilan d'un âge : un titre, une phrase, les grands chiffres, le détail, le classement des
## lignées, et ce qu'on peut faire ensuite. Une réussite fait lever des spores.

signal chosen(id: StringName)

const Spores := preload("res://game/spores.gd")


## `rows` : paires [libellé, valeur]. `choices` : triplets [identifiant, mots, pictogramme].
## `figures` : paires [nombre, ce qu'il compte], montrées en grand.
## `ranking` : lignes {name, points, color, mine}, dans l'ordre.
func _init(
	title: String,
	lead: String,
	rows: Array,
	choices: Array,
	figures: Array = [],
	ranking: Array = [],
	success := false
) -> void:
	super(680.0)
	add_vesicle(VesicleLabel.new(title, 40, 74.0, &"CardTitle"), null, 40.0)
	var card := MarginContainer.new()
	card.add_theme_constant_override("margin_left", 36)
	card.add_theme_constant_override("margin_right", 36)
	card.add_theme_constant_override("margin_top", 24)
	card.add_theme_constant_override("margin_bottom", 26)
	add_vesicle(card)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 16)
	card.add_child(lines)
	var phrase := _label(lead, &"Lead")
	phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phrase.custom_minimum_size.x = 600.0
	lines.add_child(phrase)
	if not figures.is_empty():
		var band := HBoxContainer.new()
		band.add_theme_constant_override("separation", 12)
		lines.add_child(band)
		for figure: Array in figures:
			var tile := VBoxContainer.new()
			tile.add_theme_constant_override("separation", -4)
			tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var number := _label(figure[0], &"Value")
			number.add_theme_font_size_override("font_size", 46)
			var what := _label(figure[1], &"Detail")
			for label: Label in [number, what]:
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				tile.add_child(label)
			band.add_child(tile)
		lines.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 4)
	lines.add_child(grid)
	for row: Array in rows:
		for i in 2:
			var label := _label(row[i], &"Detail" if i == 0 else &"Value")
			label.add_theme_font_size_override("font_size", 20)
			if i == 1:
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(label)
	if not ranking.is_empty():
		lines.add_child(HSeparator.new())
		lines.add_child(_ranking(ranking))
	var first: VesicleButton
	for choice: Array in choices:
		var button := add_button(VesicleButton.new(choice[1], choice[2]))
		button.pressed.connect(func() -> void: chosen.emit(choice[0]))
		if first == null:
			first = button
	focus_first(first)
	# Le verre plus laiteux : on lit ces chiffres sur n'importe quel fond.
	body.tune({"milk": 0.78, "blur": 3.5})
	if success:
		add_child(Spores.new())


func _ready() -> void:
	super()
	steady(0.72)
	# Les pastilles gardent leur couleur quand l'encre bascule.
	for dot: Control in find_children("Dot*", "Panel", true, false):
		dot.material = null


func _label(words: String, role: StringName) -> Label:
	var label := Label.new()
	label.text = words
	label.theme_type_variation = role
	return label


## Une ligne par lignée : rang, pastille, nom, points. La tienne est mise en avant.
func _ranking(entries: Array) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var line := PanelContainer.new()
		var back := StyleBoxFlat.new()
		back.bg_color = Color(entry["color"], 0.26 if entry["mine"] else 0.0)
		back.set_corner_radius_all(14)
		back.content_margin_left = 14.0
		back.content_margin_right = 14.0
		back.content_margin_top = 1.0
		back.content_margin_bottom = 1.0
		line.add_theme_stylebox_override("panel", back)
		var cells := HBoxContainer.new()
		cells.add_theme_constant_override("separation", 14)
		line.add_child(cells)
		var rank := _label(str(i + 1), &"Detail")
		rank.custom_minimum_size.x = 18.0
		cells.add_child(rank)
		var dot := Panel.new()
		dot.name = "Dot%d" % i
		dot.custom_minimum_size = Vector2(18.0, 18.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var round := StyleBoxFlat.new()
		round.bg_color = entry["color"]
		round.set_corner_radius_all(9)
		round.set_border_width_all(2)
		round.border_color = Color(0.1, 0.12, 0.11, 0.7)
		dot.add_theme_stylebox_override("panel", round)
		cells.add_child(dot)
		var title := _label(entry["name"], &"Value" if entry["mine"] else &"Detail")
		title.add_theme_font_size_override("font_size", 22)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cells.add_child(title)
		var points := _label(str(entry["points"]), &"Value")
		points.add_theme_font_size_override("font_size", 22)
		cells.add_child(points)
		list.add_child(line)
	return list
