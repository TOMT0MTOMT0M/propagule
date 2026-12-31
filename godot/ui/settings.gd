extends RefCounted
## Réglages du joueur, enregistrés avec les autres options (`user://settings.cfg`) :
## confort (texte, contraste, secousses, éclairs) et commandes. L'image est dans
## `bake/video.gd` (`VideoSettings`).

const Membrane := preload("res://ui/membrane.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const PATH := "user://settings.cfg"
const SECTION := "comfort"
const DEFAULTS := {
	"text": 1.0,
	"contrast": false,
	"calm_shake": false,
	"calm_flash": false,
	# Sensibilités : multiplicateurs de 0.2 à 3.0.
	"look_mouse_x": 1.0,
	"look_mouse_y": 1.0,
	"look_pad_x": 1.0,
	"look_pad_y": 1.0,
	"invert_y_mouse": false,
	"invert_y_pad": false,
	"invert_x_pad": false,
	# En vol, pousser vers l'avant fait piquer.
	"invert_y_flight": false,
	# Zones mortes des sticks : 0.05 à 0.5.
	"dead_move": 0.2,
	"dead_look": 0.2,
	"cell_cursor": 1.0,
}

static var _values := {}
static var _base_sizes := {}


static func value(key: String) -> Variant:
	_load()
	return _values[key]


static func put(key: String, wanted: Variant) -> void:
	_load()
	_values[key] = wanted
	var file := ConfigFile.new()
	file.load(PATH)
	file.set_value(SECTION, key, wanted)
	file.save(PATH)
	# Réécrire le thème prévient tous les contrôles, menus cachés compris : seulement s'il change.
	if key == "text":
		_scale_theme(wanted)
	Membrane.set_contrast(_values["contrast"])


## Volume d'un groupe de bus (`SoundBuses.GROUPS`), de 0 à 1.
static func volume(group: StringName) -> float:
	var file := ConfigFile.new()
	file.load(PATH)
	return file.get_value("sound", String(group), 1.0)


static func put_volume(group: StringName, wanted: float) -> void:
	# Relu à chaque fois : le guide écrit dans le même fichier.
	var file := ConfigFile.new()
	file.load(PATH)
	file.set_value("sound", String(group), wanted)
	file.save(PATH)


## Applique ce qui ne demande pas de scène : le thème et le verre.
static func apply() -> void:
	_load()
	_scale_theme(_values["text"])
	Membrane.set_contrast(_values["contrast"])


static func _load() -> void:
	if not _values.is_empty():
		return
	_values = DEFAULTS.duplicate()
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for key: String in DEFAULTS:
		_values[key] = file.get_value(SECTION, key, DEFAULTS[key])


static func _scale_theme(factor: float) -> void:
	if _base_sizes.is_empty():
		_base_sizes[&""] = THEME.default_font_size
		for type: String in THEME.get_font_size_type_list():
			for item: String in THEME.get_font_size_list(type):
				_base_sizes[[type, item]] = THEME.get_font_size(item, type)
	for key: Variant in _base_sizes:
		var size := roundi(_base_sizes[key] * factor)
		if key is Array:
			if THEME.get_font_size(key[1], key[0]) != size:
				THEME.set_font_size(key[1], key[0], size)
		elif _base_sizes[key] > 0 and THEME.default_font_size != size:
			var theme: Theme = THEME
			theme.default_font_size = size
