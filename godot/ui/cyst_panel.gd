extends "res://ui/colony.gd"
## Maquette du panneau du Kyste : étoffe, organites et leur coût, validation.
## Valeurs d'exemple, aucune logique d'édition.

signal organelle_wanted(kind: StringName)
signal accepted
signal cancelled

const VesicleGauge := preload("res://ui/vesicle_gauge.gd")
const CATALOGUE := [
	[&"beater", "Battant", "Propulsion", 2],
	[&"retort", "Cornue", "Digestion", 2],
	[&"garner", "Grenier", "Réserve", 1],
	[&"taster", "Goûteur", "Odorat", 1],
	[&"fringe", "Frange", "Manœuvre", 2],
	[&"creel", "Nasse", "Capture", 2],
]


func _init() -> void:
	super(400.0)
	add_title("Kyste")
	var stuff := VesicleGauge.new("Étoffe  64 / 100", 52.0, 22)
	add_vesicle(stuff)
	stuff.set_value(0.64)
	var last: VesicleButton
	for entry: Array in CATALOGUE:
		var row := VesicleButton.new(entry[1], entry[0])
		row.add_detail(entry[2], entry[3])
		row.pressed.connect(func() -> void: organelle_wanted.emit(entry[0]))
		last = add_button(row)
		if entry[0] == &"beater":
			focus_first(row)
	var ends := HBoxContainer.new()
	ends.add_theme_constant_override("separation", 14)
	add_child(ends)
	var accept := add_button(VesicleButton.new("Valider", &"accept"), ends)
	accept.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accept.pressed.connect(func() -> void: accepted.emit())
	# Depuis la liste, on tombe sur « Valider » et non sur « Annuler ».
	last.focus_neighbor_bottom = last.get_path_to(accept)
	var cancel := add_button(VesicleButton.new("Annuler"), ends)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func() -> void: cancelled.emit())
