extends RefCounted
## Première ouverture (décision 49) et mémoire de la lignée choisie, dans `memory.cfg`.


## Vrai s'il n'y a ni lignée choisie ni partie. `slots` : les fichiers de partie possibles.
static func is_first(memory_path: String, slots: Array) -> bool:
	var memory := ConfigFile.new()
	if memory.load(memory_path) == OK and memory.has_section("lineage"):
		return false
	for path: String in slots:
		if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
			return false
	return true


static func remember(memory_path: String, id: String) -> void:
	var memory := ConfigFile.new()
	memory.load(memory_path)
	memory.set_value("lineage", "last", id)
	memory.save(memory_path)


## Pose `state["welcome"]` (la Donne d'accueil) à la première arrivée d'une lignée sur la rive.
## Une reprise relit ce que la sauvegarde a tiré. Les parties d'essai ne retiennent rien.
static func welcome(path: String, id: String, state: Dictionary, options: Dictionary) -> void:
	if state.get("age", "") == "shore":
		state["welcome"] = bool(state.get("deal", {}).get("welcome", false))
		return
	var memory := ConfigFile.new()
	memory.load(path)
	state["welcome"] = not memory.has_section_key("shore", "seen." + id)
	if options.has("save") or options.has("autoplay") or options.has("start"):
		return
	memory.set_value("shore", "seen." + id, true)
	memory.save(path)
