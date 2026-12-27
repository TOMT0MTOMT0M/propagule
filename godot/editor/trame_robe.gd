extends RefCounted
## La robe choisie au dernier temps de la Trame : des données pures (indices entiers, 0 : héritée),
## sans coût ni effet sur les règles. `apply` est la seule façon de la poser sur une apparence :
## l'écran et la rive passent par elle.

const Tones := preload("res://creature/scripts/coat_tones.gd")

const KEYS: Array[String] = ["tint", "pattern", "down", "iris"]

## Peau, marques, ventre : des robes d'animaux réels (lion, renard, loutre, héron, iguane, lièvre
## blanc). Rang 1 et suivants. Claires exprès : mouillée, la peau perd la moitié de sa clarté, et la
## rive est souvent à l'ombre. Le brun est à 11 % de clarté linéaire, ses marques à 2,5 %. Marques et
## fond sont toujours loin l'un de l'autre. `chip` : la pastille de l'éditeur, mesurée sur le flanc
## sec au soleil de midi ; à reprendre quand `base` change.
const TINTS: Array[Dictionary] = [
	{
		"name": "Sable",
		"base": Color(0.80, 0.64, 0.40),
		"chip": Color(0.95, 0.81, 0.62),
		"mark": Color(0.30, 0.17, 0.08),
		"belly": Color(0.94, 0.88, 0.74),
	},
	{
		"name": "Roux",
		"base": Color(0.66, 0.35, 0.18),
		"chip": Color(0.95, 0.58, 0.34),
		"mark": Color(0.19, 0.08, 0.05),
		"belly": Color(0.95, 0.84, 0.68),
	},
	{
		"name": "Brun",
		"base": Color(0.42, 0.35, 0.29),
		"chip": Color(0.71, 0.55, 0.41),
		"mark": Color(0.20, 0.165, 0.145),
		"belly": Color(0.64, 0.56, 0.48),
	},
	{
		"name": "Ardoise",
		"base": Color(0.40, 0.51, 0.65),
		"chip": Color(0.67, 0.73, 0.79),
		"mark": Color(0.09, 0.12, 0.18),
		"belly": Color(0.86, 0.89, 0.90),
	},
	{
		"name": "Olive",
		"base": Color(0.60, 0.64, 0.28),
		"chip": Color(0.84, 0.80, 0.49),
		"mark": Color(0.17, 0.20, 0.07),
		"belly": Color(0.92, 0.88, 0.60),
	},
	{
		"name": "Givre",
		"base": Color(0.88, 0.86, 0.80),
		"chip": Color(0.95, 0.91, 0.85),
		"mark": Color(0.24, 0.22, 0.23),
		"belly": Color(0.97, 0.95, 0.90),
	},
]

## `skin` : réglages de la peau ; `pattern` : motif à recalculer. Ils se distinguent à quelques
## mètres : gros ronds espacés, bandes en travers, filet sombre à mailles claires, semis de points.
const PATTERNS: Array[Dictionary] = [
	{"name": "Uni", "skin": {"mark_amount": 0.0, "edge_amount": 0.0, "freckles": 0.0}},
	{
		"name": "Taches",
		"skin": {"mark_level": 0.45, "mark_amount": 1.0, "edge_amount": 0.6, "freckles": 0.0},
		"pattern": {"feed": 0.030, "kill": 0.0630, "axis": 1.0, "steps": 3000, "seed": 31},
	},
	{
		"name": "Rayures",
		"skin": {"mark_level": 0.45, "mark_amount": 1.0, "edge_amount": 0.4, "freckles": 0.0},
		"pattern": {"feed": 0.037, "kill": 0.0600, "axis": 2.4, "steps": 3000, "seed": 4},
	},
	{
		"name": "Marbrures",
		"skin": {"mark_level": 0.38, "mark_amount": 1.0, "edge_amount": 0.2, "freckles": 0.0},
		"pattern": {"feed": 0.032, "kill": 0.0570, "axis": 1.0, "steps": 3000, "seed": 33},
	},
	{
		# Une écaille sur cinq environ prend la couleur des marques (`mosaic` tire un écart par
		# écaille, au-dessus d'un seuil bas) : des points fins et serrés.
		"name": "Mouchetures",
		"skin":
		{
			"mark_level": 0.075,
			"mark_soft": 0.012,
			"mark_amount": 1.0,
			"edge_amount": 0.0,
			"freckles": 1.0,
			"mosaic": 1.0,
		},
		"grain": 1.8,
		"pattern": {"feed": 0.035, "kill": 0.0630, "axis": 1.0, "steps": 0, "seed": 34},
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
## Tout hérité : rien n'est touché. Les organes (`heritage`) restent, et prennent leurs teintes
## dans cette peau (`coat_tones.gd`).
static func apply(look: Dictionary, robe: Dictionary, size: float) -> Dictionary:
	var kept := clean(robe)
	if kept["tint"] > 0:
		_tint(look, TINTS[kept["tint"] - 1])
	if kept["pattern"] > 0:
		var motif: Dictionary = PATTERNS[kept["pattern"] - 1]
		look["skin"].merge(motif["skin"], true)
		if motif.has("pattern"):
			look["pattern"] = motif["pattern"].duplicate()
		_veil(look, kept["pattern"])
		# Des écailles un peu plus grandes, pour que chaque point se voie.
		var skin: Dictionary = look["skin"]
		if motif.has("grain") and skin.has("plate_size"):
			skin["plate_size"] *= motif["grain"]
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


## Toute la peau prend la teinte : ni reflets ni masque hérités, qui verdissaient la tête et les
## pattes ou laissaient la face d'une autre couleur.
static func _tint(look: Dictionary, tint: Dictionary) -> void:
	var base: Color = tint["base"]
	var mark: Color = tint["mark"]
	var belly: Color = tint["belly"]
	var dark := mark if mark.get_luminance() < base.get_luminance() else base.darkened(0.7)
	var skin: Dictionary = look["skin"]
	skin["color_base"] = base
	skin["color_mark"] = mark
	skin["color_edge"] = dark
	skin["color_belly"] = belly
	# Une seule touche vive, de la teinte du fond, à la gorge et à peine au bas des flancs.
	skin["color_flush"] = Tones.accent_of(base)
	skin["flush_zone"] = 0.55
	skin["flush_for"] = base
	# Les points lumineux des flancs (Chapelet) luisent de la même teinte.
	skin["glow_color"] = Tones.of(skin)["glow"]
	skin["mask_color"] = base.lerp(belly, 0.6)
	skin["sheen"] = minf(float(skin.get("sheen", 0.0)), 0.06)
	skin["dust"] = minf(float(skin.get("dust", 0.0)), 0.05)
	if look.has("down_root"):
		look["down_root"] = base.darkened(0.25)
		look["down_tip"] = base.lerp(belly, 0.55)
	if look.has("veil"):
		# Les ocelles restent : ils sont la marque de la lignée.
		var veil: Dictionary = look["veil"]
		veil["root_color"] = base.darkened(0.2)
		veil["edge_color"] = base.lerp(belly, 0.5)
		veil["mark_color"] = dark
		veil["blood"] = belly.lerp(Color(0.85, 0.40, 0.20), 0.5)


## Le motif sur les ailes. Leur shader ne sait aujourd'hui que ses bandes : « Uni » les efface ;
## `motif` (le rang choisi) attend qu'il dessine les autres.
static func _veil(look: Dictionary, motif: int) -> void:
	var veil: Dictionary = look.get("veil", {}).duplicate()
	var skin: Dictionary = look["skin"]
	veil["motif"] = motif
	if motif == 1:
		var root: Color = veil.get("root_color", skin.get("color_base", Color(0.1, 0.09, 0.08)))
		var edge: Color = veil.get("edge_color", skin.get("color_belly", Color(0.5, 0.35, 0.3)))
		veil["mark_color"] = root.lerp(edge, 0.5)
	look["veil"] = veil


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
		look["down_root"] = base.darkened(0.25)
		look["down_tip"] = base.lightened(0.3)
