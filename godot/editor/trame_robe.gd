extends RefCounted
## La robe choisie au dernier temps de la Trame : des données pures (indices entiers, 0 : héritée),
## sans coût ni effet sur les règles. `apply` est la seule façon de la poser sur une apparence :
## l'écran et la rive passent par elle.

const KEYS: Array[String] = ["tint", "pattern", "down", "iris"]

## Peau, marques, ventre : des robes d'animaux réels. Rang 1 et suivants.
const TINTS: Array[Dictionary] = [
	{
		"name": "Sable",
		"base": Color(0.36, 0.26, 0.14),
		"mark": Color(0.15, 0.095, 0.050),
		"belly": Color(0.68, 0.57, 0.39),
	},
	{
		"name": "Roux",
		"base": Color(0.34, 0.125, 0.045),
		"mark": Color(0.085, 0.038, 0.022),
		"belly": Color(0.70, 0.56, 0.40),
	},
	{
		"name": "Brun",
		"base": Color(0.145, 0.082, 0.045),
		"mark": Color(0.046, 0.028, 0.018),
		"belly": Color(0.44, 0.31, 0.19),
	},
	{
		"name": "Ardoise",
		"base": Color(0.150, 0.178, 0.200),
		"mark": Color(0.048, 0.058, 0.072),
		"belly": Color(0.54, 0.54, 0.50),
	},
	{
		"name": "Olive",
		"base": Color(0.135, 0.155, 0.058),
		"mark": Color(0.046, 0.052, 0.022),
		"belly": Color(0.57, 0.51, 0.26),
	},
	{
		"name": "Charbon",
		"base": Color(0.038, 0.035, 0.037),
		"mark": Color(0.010, 0.010, 0.012),
		"belly": Color(0.19, 0.165, 0.150),
	},
]

## `skin` : réglages de la peau ; `pattern` (absent : celui de la lignée) : motif à recalculer.
const PATTERNS: Array[Dictionary] = [
	{"name": "Uni", "skin": {"mark_amount": 0.0, "edge_amount": 0.0, "freckles": 0.0}},
	{
		"name": "Taches",
		"skin": {"mark_level": 0.55, "mark_amount": 1.0, "edge_amount": 0.6, "freckles": 0.0},
		"pattern": {"feed": 0.035, "kill": 0.0630, "axis": 1.1, "steps": 3000, "seed": 31},
	},
	{
		"name": "Rayures",
		"skin": {"mark_level": 0.55, "mark_amount": 1.0, "edge_amount": 0.4, "freckles": 0.0},
		"pattern": {"feed": 0.036, "kill": 0.0610, "axis": 2.5, "steps": 3000, "seed": 32},
	},
	{
		"name": "Marbrures",
		"skin": {"mark_level": 0.52, "mark_amount": 0.9, "edge_amount": 0.3, "freckles": 0.0},
		"pattern": {"feed": 0.033, "kill": 0.0595, "axis": 1.1, "steps": 3000, "seed": 33},
	},
	{
		"name": "Mouchetures",
		"skin": {"mark_amount": 0.15, "edge_amount": 0.0, "freckles": 0.9},
	},
]

const DOWNS: Array[String] = ["Aucun", "Ras", "Long"]

const IRISES: Array[Dictionary] = [
	{"name": "Ambre", "inner": Color(0.74, 0.44, 0.08), "outer": Color(0.27, 0.10, 0.02)},
	{"name": "Noisette", "inner": Color(0.30, 0.17, 0.06), "outer": Color(0.07, 0.035, 0.015)},
	{"name": "Vert", "inner": Color(0.42, 0.54, 0.22), "outer": Color(0.09, 0.15, 0.07)},
	{"name": "Gris-bleu", "inner": Color(0.44, 0.58, 0.68), "outer": Color(0.11, 0.17, 0.24)},
]


## Nombre de choix d'une ligne, héritée non comprise.
static func count(key: String) -> int:
	var sizes := {
		"tint": TINTS.size(),
		"pattern": PATTERNS.size(),
		"down": DOWNS.size(),
		"iris": IRISES.size(),
	}
	return sizes[key]


## Toute valeur absente, hors bornes ou d'un autre type redevient héritée. La sauvegarde (JSON)
## rend des flottants : ils reviennent en entiers.
static func clean(robe: Variant) -> Dictionary:
	var out := {}
	var given: Dictionary = robe if robe is Dictionary else {}
	for key in KEYS:
		var value: Variant = given.get(key, 0)
		var whole: bool = value is int or (value is float and value == floorf(value))
		out[key] = int(value) if whole and value >= 0 and value <= count(key) else 0
	return out


## La robe gardée dans l'état de la partie (`state["trame"]["robe"]`).
static func of(state: Dictionary) -> Dictionary:
	var trame: Variant = state.get("trame")
	return clean(trame.get("robe") if trame is Dictionary else null)


## Ce qui distingue deux robes dans un cache de corps ; vide : héritée.
static func tag(robe: Dictionary) -> PackedByteArray:
	var kept := clean(robe)
	var out := PackedByteArray()
	for key in KEYS:
		out.append(kept[key])
	return PackedByteArray() if out.count(0) == KEYS.size() else out


## Pose la robe sur `look` (une apparence à soi, pas un préréglage) ; `size` : échelle du corps.
## Tout hérité : rien n'est touché. Les organes (`heritage`) restent.
static func apply(look: Dictionary, robe: Dictionary, size: float) -> Dictionary:
	var kept := clean(robe)
	if kept["tint"] > 0:
		_tint(look, TINTS[kept["tint"] - 1])
	if kept["pattern"] > 0:
		var motif: Dictionary = PATTERNS[kept["pattern"] - 1]
		look["skin"].merge(motif["skin"], true)
		if motif.has("pattern"):
			look["pattern"] = motif["pattern"].duplicate()
	if kept["down"] > 0:
		_down(look, kept["down"], size)
	if kept["iris"] > 0:
		var iris: Dictionary = IRISES[kept["iris"] - 1]
		# Les yeux d'un préréglage sont en lecture seule.
		for key: String in ["eye", "more_eye"]:
			if look.has(key):
				var eye: Dictionary = look[key].duplicate()
				eye["iris_inner"] = iris["inner"]
				eye["iris_outer"] = iris["outer"]
				look[key] = eye
	return look


static func _tint(look: Dictionary, tint: Dictionary) -> void:
	var base: Color = tint["base"]
	var mark: Color = tint["mark"]
	var belly: Color = tint["belly"]
	var skin: Dictionary = look["skin"]
	skin["color_base"] = base
	skin["color_mark"] = mark
	skin["color_edge"] = base.darkened(0.7)
	skin["color_belly"] = belly
	if look.has("down_root"):
		look["down_root"] = base.darkened(0.5)
		look["down_tip"] = base.lerp(belly, 0.55)
	if look.has("veil"):
		# Les ocelles restent : ils sont la marque de la lignée.
		var veil: Dictionary = look["veil"]
		veil["root_color"] = base.darkened(0.6)
		veil["edge_color"] = base.lerp(belly, 0.5)
		veil["mark_color"] = base.darkened(0.8)
		veil["blood"] = belly.lerp(Color(0.85, 0.40, 0.20), 0.5)


## 1 : aucun, 2 : ras, 3 : long. La peau (`living_skin.gd`) borne la longueur à 65 mm.
static func _down(look: Dictionary, choice: int, size: float) -> void:
	if choice == 1:
		look["down"] = 0
		return
	var short := choice == 2
	look["down"] = maxi(int(look.get("down", 0)), 4000 if short else 3000)
	look["down_length"] = (0.026 if short else 0.140) * size
	if not look.has("down_root"):
		var base: Color = look["skin"]["color_base"]
		look["down_root"] = base.darkened(0.5)
		look["down_tip"] = base.lightened(0.3)
