extends RefCounted
## Les effets réglables du paysage, lus sur sa propre liste (`OPTIONS` et `PROFILES` de
## `landscape/landscape_proof.gd`), sans construire le paysage.
##
## Les valeurs sont rangées par `VideoSettings` (`bake/video.gd`) : une clé que le joueur n'a
## pas réglée vaut ce que dit le préréglage.

const Landscape := preload("res://landscape/landscape_proof.gd")
const Video := preload("res://bake/video.gd")
## Une page du menu tient tant de lignes ; les titres des pages, dans l'ordre.
const PAGE_ROWS := 7
const PAGE_NAMES: Array[String] = ["Lumière", "Paysage", "Finitions"]


static func options() -> Array:
	return Landscape.OPTIONS


## Valeur de la clé dans le préréglage (0 : bas, 3 : ultra).
static func preset_value(key: String, preset: int) -> Variant:
	return Landscape.PROFILES[preset][key]


## Valeur en cours : le réglage séparé du joueur, sinon le préréglage.
static func current(key: String) -> Variant:
	var fallback: Variant = preset_value(key, Video.preset_index())
	return type_convert(Video.value(key, fallback), typeof(fallback))


## Revenir à la valeur du préréglage efface le réglage séparé.
static func keep(key: String, wanted: Variant) -> void:
	var fallback: Variant = preset_value(key, Video.preset_index())
	var back := false
	if fallback is float:
		back = is_equal_approx(fallback, wanted)
	else:
		back = fallback == wanted
	if back:
		Video.forget(key)
	else:
		Video.put(key, wanted)


## Vrai si au moins un effet s'écarte du préréglage.
static func is_custom() -> bool:
	return options().any(func(option: Dictionary) -> bool: return Video.has(option["key"]))
