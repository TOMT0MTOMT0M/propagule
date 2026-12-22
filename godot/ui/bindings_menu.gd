extends "res://ui/colony.gd"
## « Touches » : une ligne par geste, la touche du clavier et le bouton de la manette. Valider
## une case attend le prochain appui ; Échap ou Start annule.

signal closed

const Bindings := preload("res://ui/bindings.gd")
const WAIT := "Appuie…"

var _group := "water"
var _rows := VBoxContainer.new()
var _tabs := {}
var _cells := {}
## [action, "key" ou "pad", bouton] tant qu'on attend un appui.
var _waiting: Array = []


func _init() -> void:
	super(900.0)
	# Crée les actions absentes du projet avant d'en écrire les noms.
	Bindings.actions()
	add_theme_constant_override("separation", 14)
	add_title("Touches")
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 18)
	add_child(top)
	for pair: Array in [["water", "Dans l’eau"], ["shore", "Sur la rive"]]:
		var tab := VesicleButton.new(pair[1], &"", 54.0)
		tab.custom_minimum_size.x = 260.0
		tab.pressed.connect(_show_group.bind(pair[0]))
		_tabs[pair[0]] = add_button(tab, top)
	var card := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		card.add_theme_constant_override("margin_" + side, 22)
	add_vesicle(card)
	_rows.add_theme_constant_override("separation", 6)
	card.add_child(_rows)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 18)
	add_child(foot)
	var reset := VesicleButton.new("Rétablir par défaut", &"", 58.0)
	reset.custom_minimum_size.x = 320.0
	reset.pressed.connect(_restore)
	add_button(reset, foot)
	var back := VesicleButton.new("Retour", &"back", 58.0)
	back.custom_minimum_size.x = 220.0
	back.pressed.connect(func() -> void: closed.emit())
	add_button(back, foot)
	focus_first(_tabs["water"])
	_show_group("water")


func _ready() -> void:
	super()
	steady()


## Ouvre sur le groupe de l'âge en cours.
func show_group(group: String) -> void:
	_show_group(group)


func waiting() -> bool:
	return not _waiting.is_empty()


func close() -> void:
	_drop()
	super()


func _show_group(group: String) -> void:
	_drop()
	_group = group
	_cells.clear()
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for key: String in _tabs:
		_tabs[key].modulate = Color.WHITE if key == group else Color(1, 1, 1, 0.55)
	var head := _line(_rows, "Geste")
	for words: String in ["Clavier", "Manette"]:
		var label := Label.new()
		label.text = words
		label.theme_type_variation = &"Detail"
		label.custom_minimum_size.x = 210.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(label)
	for entry: Array in Bindings.GROUPS[group]:
		var line := _line(_rows, entry[1])
		for kind: String in ["key", "pad"]:
			var cell := Button.new()
			cell.custom_minimum_size = Vector2(210.0, 42.0)
			cell.add_theme_stylebox_override("normal", _chip(0.10))
			cell.add_theme_stylebox_override("hover", _chip(0.20))
			cell.add_theme_stylebox_override("pressed", _chip(0.25))
			var ring := _chip(0.20)
			ring.set_border_width_all(3)
			ring.border_color = Membrane.INK
			cell.add_theme_stylebox_override("focus", ring)
			cell.pressed.connect(_wait_for.bind(entry[0], kind, cell))
			line.add_child(cell)
			_cells[[entry[0], kind]] = cell
	_refresh()


func _chip(alpha: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Membrane.INK, alpha)
	box.set_corner_radius_all(18)
	return box


func _line(into: Container, words: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	into.add_child(line)
	var label := Label.new()
	label.text = words
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	return line


func _refresh() -> void:
	for pair: Array in _cells:
		var cell: Button = _cells[pair]
		cell.text = Bindings.key_name(pair[0]) if pair[1] == "key" else Bindings.pad_name(pair[0])


func _wait_for(action: String, kind: String, cell: Button) -> void:
	_drop()
	_waiting = [action, kind, cell]
	cell.text = WAIT


func _drop() -> void:
	if _waiting.is_empty():
		return
	_waiting = []
	_refresh()


func _restore() -> void:
	Bindings.restore()
	_refresh()


func _input(event: InputEvent) -> void:
	if _waiting.is_empty() or not is_visible_in_tree():
		return
	var action: String = _waiting[0]
	var kind: String = _waiting[1]
	var cancel: bool = (
		(event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE)
		or (
			event is InputEventJoypadButton
			and event.pressed
			and event.button_index == JOY_BUTTON_START
		)
	)
	if cancel:
		_drop()
	elif kind == "key" and event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		_waiting = []
		Bindings.rebind_key(_group, action, code)
		_refresh()
	elif (
		kind == "pad"
		and (
			(event is InputEventJoypadButton and event.pressed)
			or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.6)
		)
	):
		_waiting = []
		Bindings.rebind_pad(_group, action, event)
		_refresh()
	elif not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
