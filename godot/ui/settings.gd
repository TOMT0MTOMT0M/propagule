extends RefCounted
## Réglages de confort, enregistrés avec les autres options (`user://settings.cfg`) :
## taille du texte, contraste renforcé, secousses et éclairs réduits.

const Membrane := preload("res://ui/membrane.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const PATH := "user://settings.cfg"
const SECTION := "comfort"
const DEFAULTS := {"text": 1.0, "contrast": false, "calm_shake": false, "calm_flash": false}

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
	apply()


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
			THEME.set_font_size(key[1], key[0], size)
		elif _base_sizes[key] > 0:
			var theme: Theme = THEME
			theme.default_font_size = size
