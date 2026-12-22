extends CanvasLayer
## Panneaux du Kyste, faits des composants « Membrane » de `res://ui/`. Aucune règle ici :
## l'interface montre des valeurs et émet des intentions.

signal organelle_grabbed(kind: StringName)
signal organelle_wanted(kind: StringName)
signal undo_wanted
signal redo_wanted
signal symmetry_wanted
signal remove_wanted
signal trial_wanted
signal editor_wanted

const Membrane := preload("res://ui/membrane.gd")
const Colony := preload("res://ui/colony.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const StatRow := preload("res://kyste/stat_row.gd")
const WaterLine := preload("res://kyste/water_line.gd")
const TraitStrip := preload("res://kyste/trait_strip.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const MARGIN := 44.0
const DESIGN_HEIGHT := 1080.0
## Nom, rôle et coût (1 à 3) des six premiers organites du catalogue.
const CATALOGUE := [
	[&"beater", "Battant", "Propulsion", 2],
	[&"retort", "Cornue", "Digestion", 2],
	[&"garner", "Grenier", "Réserve", 1],
	[&"taster", "Goûteur", "Odorat", 1],
	[&"fringe", "Frange", "Manœuvre", 2],
	[&"creel", "Nasse", "Capture", 2],
]
const TOP_SPEED := 110.0
const TOP_TURN := 320.0

var _root := Control.new()
var _catalogue := Colony.new(380.0)
var _measures := Colony.new(400.0)
var _tools := Colony.new(0.0)
var _trial := Colony.new(340.0)
var _entries := {}
var _undo: VesicleButton
var _redo: VesicleButton
var _symmetry: VesicleButton
var _remove: VesicleButton
var _speed := StatRow.new("Vitesse")
var _turn := StatRow.new("Virage")
var _cost := StatRow.new("Énergie engagée")
var _line := WaterLine.new()
var _traits := TraitStrip.new()
var _hint := _paragraph(116.0)
var _notice := VesicleLabel.new("", 22, 52.0)
var _notice_body := Colony.new(0.0)
var _notice_time := 0.0
var _trial_speed := StatRow.new("Vitesse")
var _trial_count := VesicleLabel.new("Sucs absorbés  0", 22, 56.0)


func _init() -> void:
	layer = 20
	_root.theme = THEME
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_catalogue()
	_build_measures()
	_build_tools()
	_build_trial()
	_notice_body.add_vesicle(_notice)
	for part: Control in [_catalogue, _measures, _tools, _trial, _notice_body]:
		_root.add_child(part)


func _ready() -> void:
	# Godot ne lie aucun bouton de manette à « valider » par défaut.
	var button := InputEventJoypadButton.new()
	button.device = -1
	button.button_index = JOY_BUTTON_A
	if not InputMap.action_has_event("ui_accept", button):
		InputMap.action_add_event("ui_accept", button)


func _process(delta: float) -> void:
	_notice_time -= delta
	if _notice_time < 0.0:
		_notice_body.close()
	_layout()


func show_editor() -> void:
	_trial.close()
	# Rien à choisir dans les mesures : ce panneau apparaît sans prendre le focus.
	_measures.show()
	_measures._fade(0.0, 1.0)
	_tools.open()
	_catalogue.open()


func show_trial() -> void:
	for part: Colony in [_measures, _tools, _catalogue]:
		part.close()
	_trial.open()


func notify(words: String) -> void:
	_notice.text = words
	_notice.fit(64.0)
	_notice_body.reset_size()
	if _notice_time < 0.0:
		_notice_body.show()
		_notice_body.modulate.a = 1.0
	_notice_time = 2.4


func show_hint(words: String) -> void:
	_hint.text = words


func show_history(can_undo: bool, can_redo: bool) -> void:
	_enable(_undo, can_undo)
	_enable(_redo, can_redo)


func show_symmetry(on: bool) -> void:
	_symmetry.text = "Symétrie : oui" if on else "Symétrie : non"


func show_removable(can_remove: bool) -> void:
	_enable(_remove, can_remove)


## `affordable` : genres que l'énergie restante permet d'ajouter.
func show_forecast(forecast: Dictionary, budget: float, affordable: Dictionary) -> void:
	_speed.show_value("%d µm/s" % roundi(forecast["speed"]), forecast["speed"] / TOP_SPEED)
	_turn.show_value("%d °/s" % roundi(forecast["turn"]), forecast["turn"] / TOP_TURN)
	var words := "%d / %d" % [roundi(forecast["cost"]), roundi(budget)]
	_cost.show_value(words, forecast["cost"] / budget)
	_line.show_forecast(forecast, _verdict(forecast))
	_traits.show_levels(forecast["traits"])
	for kind: StringName in _entries:
		_enable(_entries[kind], affordable[kind])


func settle_forecast() -> void:
	for row: StatRow in [_speed, _turn, _cost]:
		row.settle()


func show_swim(speed: float, eaten: int) -> void:
	_trial_speed.show_value("%d µm/s" % roundi(speed), speed / TOP_SPEED)
	_trial_speed.settle()
	_trial_count.text = "Sucs absorbés  %d" % eaten


func _verdict(forecast: Dictionary) -> String:
	if forecast["spinning"]:
		return "Tourne sur elle-même"
	if forecast["speed"] < 8.0:
		return "N'avance presque pas"
	var drift: float = forecast["drift"]
	if absf(drift) > 0.07:
		return "Dérive à droite" if drift > 0.0 else "Dérive à gauche"
	var left: float = forecast["turn_left"]
	var right: float = forecast["turn_right"]
	if absf(left - right) > 0.2 * maxf(left, right):
		return "Vire mieux à gauche" if left > right else "Vire mieux à droite"
	return "Nage droit"


func _build_catalogue() -> void:
	_catalogue.add_title("Kyste")
	for entry: Array in CATALOGUE:
		var kind: StringName = entry[0]
		var row := VesicleButton.new(entry[1], kind)
		row.add_detail(entry[2], entry[3])
		row.button_down.connect(func() -> void: organelle_grabbed.emit(kind))
		row.pressed.connect(func() -> void: organelle_wanted.emit(kind))
		_entries[kind] = _catalogue.add_button(row)
	_catalogue.focus_first(_entries[&"beater"])
	_catalogue.add_vesicle(_hint)


func _build_measures() -> void:
	_measures.add_title("Ce que fait la forme")
	for part: Control in [_speed, _turn, _cost, _line, _traits]:
		_measures.add_vesicle(part)


func _build_tools() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_tools.add_child(row)
	_undo = _tool("Annuler", 150.0, undo_wanted, row)
	_redo = _tool("Rétablir", 150.0, redo_wanted, row)
	_symmetry = _tool("Symétrie : oui", 210.0, symmetry_wanted, row)
	_remove = _tool("Retirer", 150.0, remove_wanted, row)
	var trial := _tool("Essayer", 180.0, trial_wanted, row)
	_tools.focus_first(trial)


func _build_trial() -> void:
	_trial.add_title("Essai")
	_trial.add_vesicle(_trial_speed)
	_trial.add_vesicle(_trial_count)
	var back := _trial.add_button(VesicleButton.new("Retour à l'éditeur", &"back"))
	back.pressed.connect(func() -> void: editor_wanted.emit())
	_trial.focus_first(back)
	var words := _paragraph(96.0)
	words.text = "ZQSD ou stick gauche : nager\nÉchap ou Start : revenir"
	_trial.add_vesicle(words)


func _tool(words: String, width: float, wanted: Signal, row: Container) -> VesicleButton:
	var button := VesicleButton.new(words, &"", 62.0)
	button.custom_minimum_size.x = width
	button.pressed.connect(func() -> void: wanted.emit())
	return _tools.add_button(button, row)


func _enable(button: VesicleButton, on: bool) -> void:
	button.disabled = not on
	button.modulate.a = 1.0 if on else 0.42


func _paragraph(height: float) -> Label:
	var label := Label.new()
	label.custom_minimum_size.y = height
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	return label


func _layout() -> void:
	var window := get_viewport().get_visible_rect().size
	var zoom := window.y / DESIGN_HEIGHT
	_root.scale = Vector2.ONE * zoom
	var room := window / zoom
	_root.size = room
	_catalogue.position = Vector2(MARGIN, (room.y - _catalogue.size.y) * 0.5)
	_measures.position = room - _measures.size - Vector2(MARGIN, 0.0)
	_measures.position.y = (room.y - _measures.size.y) * 0.5
	_tools.position = Vector2((room.x - _tools.size.x) * 0.5, room.y - _tools.size.y - 26.0)
	_trial.position = Vector2(MARGIN, (room.y - _trial.size.y) * 0.5)
	_notice_body.position = Vector2((room.x - _notice_body.size.x) * 0.5, 24.0)
