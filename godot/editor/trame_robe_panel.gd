extends VBoxContainer
## Les quatre lignes de la robe, au dernier temps de la Trame : des pastilles, « Héritée » en tête.

const Chip := preload("res://editor/trame_chip.gd")
const Robe := preload("res://editor/trame_robe.gd")
const Membrane := preload("res://ui/membrane.gd")
const Stage := preload("res://editor/trame_stage.gd")
const Sound := preload("res://audio/trame/trame_sound.gd")
## [clé, titre, colonnes de la grille].
const ROWS := [
	["tint", "Teinte", 7], ["pattern", "Motif", 3], ["down", "Duvet", 4], ["iris", "Regard", 5]
]

## La robe choisie (`trame_robe.gd`) : tout hérité au départ.
var robe := Robe.clean(null)

var _stage: Stage
var _sound: Sound
## Les boutons du bas de l'écran, sous le panneau.
var _below: Array = []
var _chips := {}
var _titles := {}
## Les ronds de couleur : ils gardent leur couleur, sans l'encre de la carte.
var _dots: Array[Control] = []


func _init() -> void:
	add_theme_constant_override("separation", 6)
	for row: Array in ROWS:
		_build_row(row[0], row[1], row[2])


## À appeler une fois le panneau posé sur la carte (qui pose son encre sur tout ce qu'il
## contient) et les boutons du bas créés. Les flèches et le stick restent dans les lignes, et
## `below` reste à une pression de la dernière.
func wire(stage: Stage, sound: Sound, below: Array) -> void:
	_stage = stage
	_sound = sound
	_below = below
	for dot in _dots:
		dot.material = null
	var lines: Array = []
	for row: Array in ROWS:
		var chips: Array = _chips[row[0]]
		for start in range(0, chips.size(), row[2]):
			lines.append(chips.slice(start, start + row[2]))
	for y in lines.size():
		var line: Array = lines[y]
		for x in line.size():
			var chip: Button = line[x]
			chip.focus_neighbor_left = chip.get_path_to(line[maxi(x - 1, 0)])
			chip.focus_neighbor_right = chip.get_path_to(line[mini(x + 1, line.size() - 1)])
			var above: Array = lines[maxi(y - 1, 0)]
			chip.focus_neighbor_top = chip.get_path_to(above[mini(x, above.size() - 1)])
			var under: Control = below[-1]
			if y + 1 < lines.size():
				under = lines[y + 1][mini(x, lines[y + 1].size() - 1)]
			chip.focus_neighbor_bottom = chip.get_path_to(under)


## Montre ou cache le panneau avec son temps ; « haut » depuis le bas de l'écran y remonte.
func turn(on: bool) -> void:
	visible = on
	var chip: Button = _chips[ROWS[-1][0]][0]
	for button: Button in _below:
		button.focus_neighbor_top = button.get_path_to(chip) if on else NodePath()
	_show_robe()


## Change la robe : des pastilles seules, sans coût. Une valeur hors bornes redevient héritée.
func try_robe(wanted: Dictionary) -> void:
	var next := robe.duplicate()
	next.merge(wanted, true)
	next = Robe.clean(next)
	var changed := next != robe
	robe = next
	_show_robe()
	if changed:
		_stage.dress(robe)
		_sound.gesture(&"diet", 0.0)


func _show_robe() -> void:
	for row: Array in ROWS:
		var key: String = row[0]
		var chips: Array = _chips[key]
		for i in chips.size():
			chips[i].set_pressed_no_signal(i == robe[key])
		_titles[key].text = "%s · %s" % [row[1], _word(key, robe[key]).to_lower()]


func _word(key: String, value: int) -> String:
	if value == 0:
		return "Héritée" if key == "tint" else "Hérité"
	match key:
		"tint":
			return Robe.TINTS[value - 1]["name"]
		"pattern":
			return Robe.PATTERNS[value - 1]["name"]
		"down":
			return Robe.DOWNS[value - 1]
	return Robe.IRISES[value - 1]["name"]


func _build_row(key: String, title: String, columns: int) -> void:
	var label := Label.new()
	label.text = title
	label.theme_type_variation = &"Small"
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Membrane.INK)
	add_child(label)
	_titles[key] = label
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	var chips: Array[Button] = []
	for value in Robe.count(key) + 1:
		var swatch := value > 0 and key in ["tint", "iris"]
		var chip := Chip.make("" if swatch else _word(key, value), true)
		chip.custom_minimum_size = Vector2(42.0, 48.0)
		if swatch:
			chip.tooltip_text = _word(key, value)
			chip.add_child(_dot(key, value))
		if key != "tint" or value > 0:
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.pressed.connect(func() -> void: try_robe({key: value}))
		grid.add_child(chip)
		chips.append(chip)
	_chips[key] = chips
	add_child(grid)


func _dot(key: String, value: int) -> Control:
	var dot := Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.set_anchors_preset(Control.PRESET_FULL_RECT)
	var color: Color = (
		Robe.TINTS[value - 1]["base"] if key == "tint" else Robe.IRISES[value - 1]["inner"]
	)
	# La lumière de la scène éclaircit la peau : la pastille aussi, sinon les teintes sombres
	# se confondent.
	if key == "tint":
		color = Color(pow(color.r, 0.62), pow(color.g, 0.62), pow(color.b, 0.62))
	dot.draw.connect(
		func() -> void:
			var at := dot.size * 0.5
			dot.draw_circle(at, 14.0, color, true, -1.0, true)
			dot.draw_arc(at, 14.0, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.8), 1.5, true)
	)
	_dots.append(dot)
	return dot
