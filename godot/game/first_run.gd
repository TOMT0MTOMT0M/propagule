extends RefCounted
## Première ouverture (décision 49), film déjà vu et dernière lignée choisie, dans `memory.cfg`.

const Prefs := preload("res://ui/prefs.gd")
const PATH := Prefs.MEMORY


## Vrai s'il n'y a ni lignée choisie ni partie. `slots` : les fichiers de partie possibles.
static func is_first(slots: Array) -> bool:
	if Prefs.read(PATH).has_section("lineage"):
		return false
	for path: String in slots:
		if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
			return false
	return true


static func remember(id: String) -> void:
	Prefs.put(PATH, "lineage", "last", id)


## La dernière lignée jouée ; vide si on ne sait pas.
static func last() -> String:
	return Prefs.value(PATH, "lineage", "last", "")


static func knows_opening() -> bool:
	return Prefs.value(PATH, "opening", "seen", false)


static func remember_opening() -> void:
	Prefs.put(PATH, "opening", "seen", true)


## Pose `state["welcome"]` (la Donne d'accueil) à la première arrivée d'une lignée sur la rive.
## Une reprise relit ce que la sauvegarde a tiré. Les parties d'essai ne retiennent rien.
static func welcome(id: String, state: Dictionary, options: Dictionary) -> void:
	if state.get("age", "") == "shore":
		state["welcome"] = bool(state.get("deal", {}).get("welcome", false))
		return
	state["welcome"] = not Prefs.read(PATH).has_section_key("shore", "seen." + id)
	if options.has("save") or options.has("autoplay") or options.has("start"):
		return
	Prefs.put(PATH, "shore", "seen." + id, true)
