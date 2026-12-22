extends "res://ui/colony.gd"
## Base des panneaux de réglages : des cartes de verre, une ligne par réglage.

signal closed

const Settings := preload("res://ui/settings.gd")
const VesicleSlider := preload("res://ui/vesicle_slider.gd")
const VesicleSwitch := preload("res://ui/vesicle_switch.gd")
const VesicleChoice := preload("res://ui/vesicle_choice.gd")
const ROW := 52.0
const INLAY := {"bevel": 13.0, "bend": 24.0, "milk": 0.30, "shade": 0.08, "merge": 14.0}

## Corps des commandes ajoutés par les pages : chacun est limité en nombre de gouttes.
var _inlays: Array[GlassBody] = []


func _ready() -> void:
	super()
	steady()
	var density := Membrane.SOLID if Membrane.contrast else 0.6
	for glass in _inlays:
		glass.follow_probe(body)
		glass.tune({"solidity": density})


## Une carte de verre ; rend la colonne où poser les lignes.
func add_card() -> VBoxContainer:
	var card := MarginContainer.new()
	for side: String in ["left", "right"]:
		card.add_theme_constant_override("margin_" + side, 34)
	for side: String in ["top", "bottom"]:
		card.add_theme_constant_override("margin_" + side, 20)
	add_vesicle(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	card.add_child(rows)
	return rows


func add_line(rows: Container, words: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	line.custom_minimum_size.y = ROW
	rows.add_child(line)
	var label := Label.new()
	label.text = words
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(label)
	return line


## Une carte de plus pour les gouttes, posée dans `page`.
func new_inlay(page: Node) -> GlassBody:
	var glass := GlassBody.new()
	page.add_child(glass)
	glass.tune(INLAY)
	_inlays.append(glass)
	return glass


## Curseur lié à un réglage, avec sa valeur en pourcentage.
func add_percent(
	line: HBoxContainer, key: String, low: float, high: float, step: float, glass: GlassBody
) -> VesicleSlider:
	var slider := VesicleSlider.new()
	slider.custom_minimum_size.x = 330.0
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = Settings.value(key)
	line.add_child(slider)
	var shown := Label.new()
	shown.custom_minimum_size.x = 90.0
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shown.text = _percent(slider.value)
	line.add_child(shown)
	slider.join(glass)
	slider.value_changed.connect(
		func(value: float) -> void:
			shown.text = _percent(value)
			Settings.put(key, snappedf(value, 0.01))
	)
	return slider


func add_switch(line: HBoxContainer, on: bool, glass: GlassBody) -> VesicleSwitch:
	var switch := VesicleSwitch.new()
	switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	switch.button_pressed = on
	line.add_child(switch)
	switch.join(glass)
	return switch


func add_back(within: Container) -> VesicleButton:
	var back := VesicleButton.new("Retour", &"back", 58.0)
	back.custom_minimum_size.x = 220.0
	back.pressed.connect(func() -> void: closed.emit())
	return add_button(back, within)


func add_foot() -> HBoxContainer:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 30)
	add_child(foot)
	return foot


func _percent(value: float) -> String:
	return "%d %%" % roundi(value * 100.0)
