extends "res://ui/colony.gd"
## Options d'interface. Émet des intentions ; `cell_ui.gd` les applique.

signal quality_chosen(value: int)
signal scale_chosen(value: float)
signal reduced_chosen(on: bool)
signal closed
signal comfort_wanted
signal keys_wanted
signal controls_wanted
signal image_wanted

const VesicleSlider := preload("res://ui/vesicle_slider.gd")
const VesicleSwitch := preload("res://ui/vesicle_switch.gd")
const QUALITIES: Array[String] = ["Minimal", "Allégé", "Complet"]
const WIDE_SLIDER := 320.0
const SETTINGS := "user://settings.cfg"
const Settings := preload("res://ui/settings.gd")
const Buses := preload("res://audio/sound_buses.gd")
## Groupes de bus réglables, deux par ligne.
const VOLUMES: Array = [
	[[&"music", "Musique"], [&"world", "Monde"]],
	[[&"voices", "Voix"], [&"ui", "Interface"]],
]

var _segments: Array[VesicleButton] = []
## Verre des curseurs de groupe : un corps de verre ne porte que seize formes.
var _sounds := GlassBody.new()
## Premier bouton après les réglages : les lignes ajoutées passent avant lui.
var _tail: Control


func _init() -> void:
	super(700.0)
	add_theme_constant_override("separation", 14)
	add_child(_sounds)
	move_child(_sounds, inlay.get_index() + 1)
	_sounds.tune({"bevel": 13.0, "bend": 24.0, "milk": 0.30, "shade": 0.08, "merge": 14.0})
	_sounds.follow_probe(body)
	add_title("Options")
	var glass := _row("Qualité du verre")
	var group := ButtonGroup.new()
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 6)
	choices.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glass.add_child(choices)
	for i in QUALITIES.size():
		var segment := VesicleButton.new(QUALITIES[i], &"", 48.0)
		segment.add_theme_font_size_override("font_size", 20)
		segment.custom_minimum_size.x = 122.0
		segment.toggle_mode = true
		segment.button_group = group
		segment.toggled.connect(_on_segment.bind(i))
		add_inlay(segment, choices)
		_segments.append(segment)

	var slider := VesicleSlider.new()
	slider.custom_minimum_size.x = WIDE_SLIDER
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = 0.8
	slider.max_value = 1.3
	slider.step = 0.05
	slider.value = 1.0
	var line := _row("Taille de l’interface")
	line.add_child(slider)
	_add_value(line, slider)
	slider.join(inlay)
	slider.value_changed.connect(func(value: float) -> void: scale_chosen.emit(value))

	_add_volume()
	_add_group_volumes()

	var switch := VesicleSwitch.new()
	switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	switch.button_pressed = Membrane.reduced
	_row("Réduire la transparence et les animations").add_child(switch)
	switch.join(inlay)
	switch.toggled.connect(func(on: bool) -> void: reduced_chosen.emit(on))

	var first := _pair()
	_door(first, "Image", image_wanted)
	_door(first, "Commandes", controls_wanted)
	var second := _pair()
	_door(second, "Confort et lisibilité", comfort_wanted)
	_door(second, "Touches", keys_wanted)
	_tail = first
	var back := add_button(VesicleButton.new("Retour", &"back", 62.0))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.custom_minimum_size.x = 220.0
	back.pressed.connect(func() -> void: closed.emit())
	_segments[Membrane.quality].button_pressed = true
	focus_first(_segments[Membrane.quality])


func _ready() -> void:
	super()
	# Le même verre que ses sous-panneaux.
	steady(0.72)


func steady(density := 0.6) -> void:
	super(density)
	_sounds.tune({"solidity": Membrane.SOLID if Membrane.contrast else density})


func _pair() -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 30)
	add_child(line)
	return line


## Une entrée vers un sous-panneau, deux par ligne.
func _door(line: HBoxContainer, words: String, wanted: Signal) -> void:
	var door := VesicleButton.new(words, &"", 62.0)
	door.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	door.pressed.connect(func() -> void: wanted.emit())
	add_button(door, line)


## Une ligne ajoutée après coup se place juste avant « Retour ».
func add_row(words: String) -> HBoxContainer:
	var line := _row(words)
	var pebble := line.get_parent()
	move_child(pebble, _tail.get_index())
	return line


## Volume général, retenu d'une partie à l'autre.
func _add_volume() -> void:
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	var slider := VesicleSlider.new()
	slider.custom_minimum_size.x = WIDE_SLIDER
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = settings.get_value("sound", "volume", 1.0)
	_set_volume(slider.value)
	var line := _row("Volume général")
	line.add_child(slider)
	_add_value(line, slider)
	slider.join(inlay)
	slider.value_changed.connect(_on_volume)


## Un curseur par groupe, sous le volume général.
func _add_group_volumes() -> void:
	for pair: Array in VOLUMES:
		var pebble := MarginContainer.new()
		pebble.custom_minimum_size.y = 62.0
		pebble.add_theme_constant_override("margin_left", 32)
		pebble.add_theme_constant_override("margin_right", 24)
		add_vesicle(pebble)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 26)
		pebble.add_child(line)
		for entry: Array in pair:
			var half := HBoxContainer.new()
			half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(half)
			var label := Label.new()
			label.text = entry[1]
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			half.add_child(label)
			var slider := VesicleSlider.new()
			slider.custom_minimum_size.x = 136.0
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slider.max_value = 1.0
			slider.step = 0.05
			slider.value = Settings.volume(entry[0])
			Buses.set_volume(entry[0], slider.value)
			half.add_child(slider)
			_add_value(half, slider)
			slider.join(_sounds)
			slider.value_changed.connect(_on_group_volume.bind(entry[0]))


## La valeur en pourcentage, à droite du curseur.
func _add_value(line: HBoxContainer, slider: VesicleSlider) -> void:
	var shown := Label.new()
	shown.theme_type_variation = &"Detail"
	shown.custom_minimum_size.x = 66.0
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var write := func(value: float) -> void: shown.text = "%d %%" % roundi(value * 100.0)
	write.call(slider.value)
	slider.value_changed.connect(write)
	line.add_child(shown)


func _on_group_volume(value: float, group: StringName) -> void:
	Buses.set_volume(group, value)
	Settings.put_volume(group, value)


func _on_volume(value: float) -> void:
	_set_volume(value)
	# Relu à chaque fois : le guide écrit dans le même fichier.
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	settings.set_value("sound", "volume", value)
	settings.save(SETTINGS)


func _set_volume(value: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(value))


func _row(words: String) -> HBoxContainer:
	var pebble := MarginContainer.new()
	pebble.custom_minimum_size.y = 74.0
	pebble.add_theme_constant_override("margin_left", 32)
	pebble.add_theme_constant_override("margin_right", 24)
	add_vesicle(pebble)
	var line := HBoxContainer.new()
	pebble.add_child(line)
	var label := Label.new()
	label.text = words
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	return line


## Le choix actif se remplit de liquide : l'ambre veut dire « vivant, en service ».
func _on_segment(on: bool, index: int) -> void:
	inlay.set_level(_segments[index], 1.0 if on else -1.0)
	if on:
		quality_chosen.emit(index)
