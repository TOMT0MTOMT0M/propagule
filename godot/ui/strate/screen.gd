extends Control
## L'écran « Strate » : la carotte à gauche, les dépôts au milieu, sa cellule et sa lignée à
## droite. Clavier, souris et manette ; valider un dépôt obtenu porte ou retire sa parure.

signal closed
signal worn_changed

const Catalog := preload("res://game/progress/catalog.gd")
const Tracker := preload("res://game/progress/tracker.gd")
const Membrane := preload("res://ui/membrane.gd")
const Colony := preload("res://ui/colony.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const CoreSample := preload("res://ui/strate/core_sample.gd")
const Medal := preload("res://ui/strate/medal.gd")
const Finds := preload("res://game/progress/finds.gd")
const PARURES := 3
const SHADE := Color(0.03, 0.07, 0.08, 0.94)
const PALE := Color(0.95, 0.97, 0.94)
const TOP := 150.0

var _tracker: Tracker
var _core := CoreSample.new()
var _list := Colony.new(640.0)
var _side := Colony.new(420.0)
var _buttons := {}
var _states := {}
var _medals := {}
var _percent: Label
var _mine := Medal.new()
var _title := Label.new()
var _title_button: VesicleButton
var _stats := Label.new()
var _detail: Label
var _layer := PARURES
var _tabs: Array[VesicleButton] = []
var _rows: Array = []
var _names: Array = []
var _focus: String = Catalog.DEPOSITS[0]["id"]


func _init(tracker: Tracker) -> void:
	_tracker = tracker
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = SHADE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var heading := _pale("Strate", &"ScreenTitle", Vector2(90.0, 34.0))
	add_child(heading)
	_percent = _pale("", &"Lead", Vector2(320.0, 66.0))
	add_child(_percent)
	add_child(_core)
	_core.position = Vector2(90.0, TOP)
	_core.size = Vector2(430.0, 860.0)
	add_child(_list)
	_list.position = Vector2(590.0, TOP)
	_build_list()
	add_child(_side)
	_side.position = Vector2(1410.0, TOP)
	_build_side()
	var keys := _pale("LB et RB, ou Page haut et bas : changer de couche", &"Small", Vector2(90.0, 1030.0))
	add_child(keys)
	var upcoming := PackedStringArray()
	for next in Catalog.NEXT.slice(0, 3):
		upcoming.append("%s : %s" % [next["name"], next["hint"]])
	_detail = _pale("Bientôt\n" + "\n".join(upcoming), &"Detail", Vector2(610.0, 916.0))
	add_child(_detail)
	hide()


func _ready() -> void:
	# Plein cadre : le fond s'assombrit et arrête les clics.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Les médaillons gardent leurs couleurs : l'encre adaptative du verre blanchissait les parures.
	for medal: Medal in _medals.values() + [_mine]:
		medal.material = null


func open() -> void:
	show()
	_side.show()
	_list.show()
	_refresh()
	_buttons[_focus if _layer == PARURES else Catalog.DEPOSITS[0]["id"]].grab_focus()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, Membrane.seconds(0.25))


## Feuillette les couches à la manette et au clavier.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var turn := 0
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			turn = -1
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			turn = 1
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_PAGEUP:
			turn = -1
		elif event.keycode == KEY_PAGEDOWN:
			turn = 1
	if turn != 0:
		_show_layer(posmod(_layer + turn, Catalog.LAYERS.size()))
		_rows[0].grab_focus()
		get_viewport().set_input_as_handled()


func _show_layer(layer: int) -> void:
	_layer = layer
	_refresh()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _pale(words: String, role: StringName, at: Vector2) -> Label:
	var label := Label.new()
	label.text = words
	label.theme_type_variation = role
	label.add_theme_color_override("font_color", PALE)
	label.position = at
	return label


func _build_list() -> void:
	_list.add_theme_constant_override("separation", 9)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	_list.add_child(tabs)
	for layer in Catalog.LAYERS.size():
		var tab := VesicleButton.new(Catalog.LAYERS[layer], &"", 54.0)
		tab.custom_minimum_size.x = 120.0
		tab.pressed.connect(_show_layer.bind(layer))
		_tabs.append(_list.add_button(tab, tabs))
	for deposit in Catalog.DEPOSITS:
		var id: String = deposit["id"]
		var button := VesicleButton.new("", &"", 68.0)
		_list.add_button(button)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 14)
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 22.0
		row.offset_right = -26.0
		var medal := Medal.new()
		medal.custom_minimum_size = Vector2(62.0, 62.0)
		medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(medal)
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.add_theme_constant_override("separation", -4)
		row.add_child(lines)
		var title := Label.new()
		title.text = deposit["name"]
		title.theme_type_variation = &"Value"
		lines.add_child(title)
		var how := Label.new()
		how.theme_type_variation = &"Small"
		lines.add_child(how)
		var state := Label.new()
		state.theme_type_variation = &"Detail"
		state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(state)
		_buttons[id] = button
		_rows.append(button)
		_names.append(title)
		_states[id] = [how, state]
		_medals[id] = medal
		button.focus_entered.connect(_on_focus.bind(id))
		button.pressed.connect(_wear.bind(id))


func _build_side() -> void:
	var portrait := VBoxContainer.new()
	portrait.custom_minimum_size.y = 330.0
	portrait.alignment = BoxContainer.ALIGNMENT_CENTER
	_side.add_vesicle(portrait, null, 60.0)
	_mine.custom_minimum_size = Vector2(240.0, 240.0)
	_mine.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.add_child(_mine)
	_title.theme_type_variation = &"Value"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait.add_child(_title)
	_title_button = _side.add_button(VesicleButton.new("Changer de titre", &"", 60.0))
	_title_button.pressed.connect(_next_title)
	var card := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		card.add_theme_constant_override("margin_" + side, 28)
	_side.add_vesicle(card)
	_stats.theme_type_variation = &"Detail"
	card.add_child(_stats)
	var back := _side.add_button(VesicleButton.new("Retour", &"back"))
	back.pressed.connect(close)


func _refresh() -> void:
	var profile := _tracker.profile
	var all := []
	for layer in Catalog.LAYERS.size():
		all.append(Finds.of(layer, profile))
	var finds: Array = all[_layer]
	for i in Catalog.DEPOSITS.size():
		var deposit: Dictionary = Catalog.DEPOSITS[i]
		var id: String = deposit["id"]
		var button: VesicleButton = _rows[i]
		button.visible = i < finds.size()
		if not button.visible:
			continue
		var medal: Medal = _medals[id]
		var how: Label = _states[id][0]
		var state: Label = _states[id][1]
		var title: Label = _names[i]
		var won: bool = finds[i]["won"]
		if _layer != PARURES:
			medal.show_find(finds[i]["tone"], won)
			title.text = finds[i]["name"] if won or _layer == 4 else "???"
			how.text = finds[i]["how"]
			state.text = "Trouvé" if won else "À deviner"
			continue
		title.text = deposit["name"]
		medal.show_deposit(id, won)
		if won:
			how.text = deposit["reward"]
			state.text = "Portée" if profile.prefs.get(deposit["slot"], "") == id else "Obtenue"
		else:
			how.text = deposit["how"]
			var need := _tracker.need(deposit)
			state.text = "%d / %d" % [mini(_tracker.best(deposit), need), need]
	for layer in _tabs.size():
		_tabs[layer].modulate = Color.WHITE if layer == _layer else Color(1, 1, 1, 0.55)
	_detail.visible = _layer == PARURES
	_percent.text = "%d %% de la Strate mise au jour" % Finds.percent(profile)
	_core.show_state(profile.unlocked, _focus if _layer == PARURES else "", all, _layer)
	_mine.wear(
		profile.prefs.get("sheen", ""),
		profile.prefs.get("motif", ""),
		profile.prefs.get("glow", "")
	)
	_title.text = title_of(profile.prefs)
	_title_button.disabled = _titles().is_empty()
	_stats.text = _life_stats()


static func title_of(prefs: Dictionary) -> String:
	return Catalog.find(prefs.get("title", "")).get("title", "Lignée sans nom")


func _titles() -> Array:
	var found := []
	for deposit in Catalog.DEPOSITS:
		if deposit.has("title") and _tracker.profile.unlocked.has(deposit["id"]):
			found.append(deposit["id"])
	return found


func _life_stats() -> String:
	var p := _tracker.profile
	var minutes := p.count("seconds") / 60
	return (
		"\n"
		. join(
			[
				"Toutes les vies",
				"Parties : %d      Temps : %d min" % [p.count("games"), minutes],
				"Meilleur palier : %d" % p.count("best.tier"),
				"Miettes %d   Fibres %d" % [p.count("ate.crumb"), p.count("ate.fiber")],
				"Gouttes %d   Perles %d" % [p.count("ate.drop"), p.count("ate.pearl")],
				"Proies %d   Divisions %d" % [p.count("ate.prey"), p.count("divided")],
				"Frôlements %d" % p.count("grazed"),
				"Morts : %d par chasseuse," % p.count("deaths.hunter"),
				"%d par lignée rivale" % p.count("deaths.rival"),
			]
		)
	)


func _on_focus(id: String) -> void:
	if _layer != PARURES:
		return
	_focus = id
	_refresh()


func _wear(id: String) -> void:
	var profile := _tracker.profile
	if _layer != PARURES or not profile.unlocked.has(id):
		return
	var slot: String = Catalog.find(id)["slot"]
	# Une chaîne « none » retient le choix de ne rien porter.
	profile.prefs[slot] = "none" if profile.prefs.get(slot, "") == id else id
	profile.save()
	_refresh()
	worn_changed.emit()


func _next_title() -> void:
	var titles := _titles()
	if titles.is_empty():
		return
	var at := titles.find(_tracker.profile.prefs.get("title", ""))
	_tracker.profile.prefs["title"] = titles[(at + 1) % titles.size()]
	_tracker.profile.save()
	_refresh()
