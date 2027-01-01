extends "res://ui/colony.gd"
## Confort de lecture et de jeu : texte, contraste, secousses, éclairs.

signal closed

const Settings := preload("res://ui/settings.gd")
const VesicleSlider := preload("res://ui/vesicle_slider.gd")
const VesicleSwitch := preload("res://ui/vesicle_switch.gd")

var _value := Label.new()


func _init() -> void:
	super(760.0)
	add_theme_constant_override("separation", 18)
	add_title("Confort")
	var slider := VesicleSlider.new()
	slider.custom_minimum_size.x = 300.0
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = 0.9
	slider.max_value = 1.35
	slider.step = 0.05
	slider.value = Settings.value("text")
	var line := _row("Taille du texte")
	line.add_child(slider)
	_value.custom_minimum_size.x = 90.0
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_value)
	slider.join(inlay)
	slider.value_changed.connect(_on_text)
	_show_text(slider.value)
	_switch("Contraste renforcé", "contrast")
	_switch("Réduire les secousses de l’écran", "calm_shake")
	_switch("Réduire les éclairs", "calm_flash")
	_switch("Vue sous l’eau : aux yeux", "dive_eyes")
	var back := add_button(VesicleButton.new("Retour", &"back"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.custom_minimum_size.x = 220.0
	back.pressed.connect(func() -> void: closed.emit())
	focus_first(slider)


func _ready() -> void:
	super()
	steady()


func _switch(words: String, key: String) -> void:
	var switch := VesicleSwitch.new()
	switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	switch.button_pressed = Settings.value(key)
	_row(words).add_child(switch)
	switch.join(inlay)
	switch.toggled.connect(func(on: bool) -> void: Settings.put(key, on))


func _on_text(value: float) -> void:
	Settings.put("text", value)
	_show_text(value)


func _show_text(value: float) -> void:
	_value.text = "%d %%" % roundi(value * 100.0)


func _row(words: String) -> HBoxContainer:
	var pebble := MarginContainer.new()
	pebble.custom_minimum_size.y = 84.0
	pebble.add_theme_constant_override("margin_left", 32)
	pebble.add_theme_constant_override("margin_right", 24)
	add_vesicle(pebble)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	pebble.add_child(line)
	var label := Label.new()
	label.text = words
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	return line
