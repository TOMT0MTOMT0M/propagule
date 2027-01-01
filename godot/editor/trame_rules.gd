extends RefCounted
## Règles de la Trame vues par l'écran. Chaque réponse vient du pont (`TrameSim`) dès que la DLL a
## la méthode ; sinon d'une VALEUR PROVISOIRE, copie à la main de `core_sim/src/trame.rs`, à retirer
## quand la DLL du pont P16 est chargée. L'écran ne lit que ce fichier.

## Toutes les clés que le pont attend d'un vécu (`PropaguleBridge.cell_life()`).
const LIFE := {
	"tier": 6,
	"surplus": false,
	"reserves": 0,
	"grain_matter": 0,
	"prey_matter": 0,
	"retort": false,
	"ember": false,
	"fled": 0,
	"sought": 0,
	"charged": 0,
}
## VALEURS PROVISOIRES (miroir de `core_sim/src/trame.rs`).
const BASE_BUDGET := 100
const MOST_BUDGET := 130
const GOAL_TIER := 6
const INHERITED := 60
const MOUTH := {"least": 60, "largest": 160, "cloth": 16, "hunger": 3}
const EYES := {"least": 80, "largest": 130, "cloth": 18, "hunger": 4}
const EXTRA_PAIR := 18
const EXTRA_PAIR_HUNGER := 3
const AGAINST_DIET := 16
const MOST_SPARE := 15
## Le squelette et la chair, par cran (1 à 3 ; 0, hérité, ne doit rien) : étoffe, puis faim.
const FRAME := {
	"size": [[0, 0, 18], [-4, 0, 8]],
	"legs": [[0, 0, 16], [-1, 0, 2]],
	"brawn": [[0, 0, 16], [-1, 0, 3]],
	"flesh": [[0, 0, 6], [3, 0, -3]],
	"leather": [[0, 0, 0], [0, 0, 0]],
}
const DIM_SITES: Array[String] = ["chimneys", "brine", "sunken_marsh"]
const PREY_SHARE := 25
const EMBER_NIGHT := 115
## Les têtes de chaque régime, par code : copie de `creature_core/src/head.rs` (`HeadType`, et
## `diet` pour le partage). 0, hors table, est la tête héritée. `HEIR`, la roussette, n'y est pas :
## c'est déjà la tête de la lignée, et un pas de la liste ne changerait rien.
const HEADS := {1: [1, 2, 3, 4, 5, 6, 7, 8, 9], 2: [10, 11, 12, 13, 14, 15, 17]}
const HEIR := 16
## Réponses gardées par `_once` : de quoi tenir tout un feuilletage.
const MOST_ASKED := 512

## Méthode -> vrai si le pont compte déjà le squelette et la chair : demandé une fois.
static var _framed := {}

var _life := LIFE.duplicate()
var _forced := -1
var _site := ""
## La cellule : le pont ne compte d'une bouche que ce que le corps en montre, et ne compte rien sans
## elle.
var _cell := PackedByteArray()
## Les prix et les faims déjà demandés (`_once`).
var _asked := {}


## `life` : `PropaguleBridge.cell_life()` ; les clés absentes prennent une valeur neutre, les autres
## sont ignorées. `budget` force l'étoffe (essais). `site` : clé du lieu, "" : aucun.
func _init(life: Dictionary, site: String) -> void:
	for key: String in LIFE:
		if life.has(key):
			_life[key] = life[key]
	_forced = int(life.get("budget", -1))
	_cell = life.get("cell", PackedByteArray())
	_site = site


func budget() -> int:
	if _forced >= 0:
		return _forced
	if _bridge_has("budget"):
		return ClassDB.class_call_static("TrameSim", "budget", _life)
	# PROVISOIRE.
	var tiers := maxi(int(_life["tier"]) - GOAL_TIER, 0)
	var surplus := 10 if _life["surplus"] else 0
	var reserves := mini(int(_life["reserves"]), 100) * 10 / 100
	return mini(BASE_BUDGET + tiers * 10 + surplus + reserves, MOST_BUDGET)


## `diet` (1 brouteur, 2 mêle-tout), `easy_mouth`, `night` (%), `gift` (0 aucun, 1 ouïe, 2 flair,
## 3 yeux en avant).
func leanings() -> Dictionary:
	if _bridge_has("leanings"):
		return ClassDB.class_call_static("TrameSim", "leanings", _life)
	# PROVISOIRE.
	var prey := int(_life["prey_matter"])
	var eaten := prey + int(_life["grain_matter"])
	var gift := 0
	var most := 0
	var deeds := ["fled", "sought", "charged"]
	for i in deeds.size():
		if int(_life[deeds[i]]) > most:
			most = int(_life[deeds[i]])
			gift = i + 1
	return {
		"diet": 2 if eaten > 0 and prey * 100 >= eaten * PREY_SHARE else 1,
		"easy_mouth": bool(_life["retort"]),
		"night": EMBER_NIGHT if _life["ember"] else 100,
		"gift": gift,
	}


## `choices` : la forme de `TrameSim.choices()`, clé absente = hérité.
func price(choices: Dictionary) -> int:
	return _once("price", choices, _price)


## Faim en plus, en pour cent.
func upkeep(choices: Dictionary) -> int:
	return _once("upkeep", choices, _upkeep)


## Une réponse du pont, demandée une fois par choix : il relit la cellule à chaque appel, et un pas
## en demande une quarantaine.
func _once(method: String, choices: Dictionary, ask: Callable) -> int:
	var key := method + str(choices)
	if not _asked.has(key):
		if _asked.size() >= MOST_ASKED:
			_asked.clear()
		_asked[key] = ask.call(choices)
	return _asked[key]


func _price(choices: Dictionary) -> int:
	if _bridge_has("price"):
		var shown := _with_cell(choices)
		var asked: int = ClassDB.class_call_static("TrameSim", "price", leanings(), _site, shown)
		return asked + (0 if asked < 0 or _counts_frame("price") else _frame_sum(choices, 0))
	# PROVISOIRE.
	var eyes := _part(choices.get("eyes_size", 100), EYES, "cloth")
	if _site in DIM_SITES:
		eyes = (eyes + 1) / 2
	var diet: int = choices.get("diet", 0)
	var against := AGAINST_DIET if diet != 0 and diet != leanings()["diet"] else 0
	var pairs: int = int(choices.get("eye_pairs", 1)) - 1
	return (
		INHERITED
		+ _part(choices.get("mouth_size", 100), MOUTH, "cloth")
		+ eyes
		+ pairs * EXTRA_PAIR
		+ against
		+ _frame_sum(choices, 0)
	)


func _upkeep(choices: Dictionary) -> int:
	if _bridge_has("upkeep"):
		var shown := _with_cell(choices)
		var more: int = ClassDB.class_call_static("TrameSim", "upkeep", leanings(), shown)
		if more < 0 or _counts_frame("upkeep"):
			return more
		return maxi(more + _frame_sum(choices, 1), 0)
	# PROVISOIRE.
	var mouth := _part(choices.get("mouth_size", 100), MOUTH, "hunger")
	if leanings()["easy_mouth"]:
		mouth = 0
	var pairs: int = int(choices.get("eye_pairs", 1)) - 1
	var eyes := _part(choices.get("eyes_size", 100), EYES, "hunger")
	return maxi(mouth + eyes + pairs * EXTRA_PAIR_HUNGER + _frame_sum(choices, 1), 0)


func accepts(asked: int) -> bool:
	if _bridge_has("accept"):
		return ClassDB.class_call_static("TrameSim", "accept", budget(), asked)
	# PROVISOIRE.
	return asked >= 0 and asked <= budget()


## Étoffe non dépensée qui part en réserves au départ, en pour cent (0 à 15).
func spare(asked: int) -> int:
	if _bridge_has("spare"):
		return ClassDB.class_call_static("TrameSim", "spare", budget(), asked)
	# PROVISOIRE.
	return clampi(budget() - asked, 0, MOST_SPARE)


## Les sens mesurés (`capabilities.senses`) avec ce que la cellule leur ajoute.
func sharpen(senses: Dictionary) -> Dictionary:
	if _bridge_has("sharpen"):
		return ClassDB.class_call_static("TrameSim", "sharpen", leanings(), senses)
	# PROVISOIRE.
	var out := senses.duplicate()
	out["night"] = minf(float(senses["night"]) * leanings()["night"] / 100.0, 1.0)
	return out


func _with_cell(choices: Dictionary) -> Dictionary:
	return choices.merged({"cell": _cell})


## La plus petite et la plus grande taille, en % de l'héritée. `key` : `mouth_size` ou `eyes_size`.
static func range_of(key: String) -> Array:
	if _bridge_has("sizes"):
		return Array(ClassDB.class_call_static("TrameSim", "sizes")[key])
	# PROVISOIRE.
	var own := MOUTH if key == "mouth_size" else EYES
	return [own["least"], own["largest"]]


## La plus grande bouche, en %, que porte la tête de ce corps composé (`mouth_most`). Une tête à
## petite gueule passe sous 100 : la bouche héritée n'y tient pas entière.
static func mouth_most(body: Dictionary) -> int:
	return int(body.get("mouth_most", MOUTH["largest"]))


static func _bridge_has(method: String) -> bool:
	return ClassDB.class_exists("TrameSim") and ClassDB.class_has_method("TrameSim", method)


## Vrai si cette méthode du pont compte déjà le squelette et la chair (DLL d'après le 23/12/2026) :
## un grand corps y coûte plus que l'hérité. Sinon la table `FRAME` d'ici s'ajoute à sa réponse.
func _counts_frame(method: String) -> bool:
	if not _framed.has(method):
		var said: Array = []
		for choices: Dictionary in [{}, {"size": 3}]:
			var asked: Array = [leanings(), _with_cell(choices)]
			if method == "price":
				asked.insert(1, _site)
			said.append(Callable(ClassDB, "class_call_static").callv(["TrameSim", method] + asked))
		_framed[method] = said[0] != said[1]
	return _framed[method]


## PROVISOIRE : étoffe (`column` 0) ou faim (1) du squelette et de la chair.
static func _frame_sum(choices: Dictionary, column: int) -> int:
	var sum := 0
	for key: String in FRAME:
		var code: int = choices.get(key, 0)
		if code >= 1 and code <= 3:
			sum += FRAME[key][column][code - 1]
	return sum


## PROVISOIRE : part de `most` due à cette taille, arrondie vers le haut.
static func _part(size: int, growth: Dictionary, most: String) -> int:
	var over := maxi(size - 100, 0)
	var span: int = growth["largest"] - 100
	return (over * int(growth[most]) + span - 1) / span


## Les choix à l'ouverture : le corps hérité, avec le régime que la cellule offre.
func fresh_choices() -> Dictionary:
	return {
		"diet": int(leanings()["diet"]),
		"mouth": {},
		"mouth_size": 100,
		"eyes": {},
		"eyes_size": 100,
		"eye_pairs": 1,
		"head": 0,
		"size": 0,
		"legs": 0,
		"brawn": 0,
		"flesh": 0,
		"leather": 0,
	}


## Les choix tels que le pont les prend : la seule paire d'yeux d'un crâne (`skull`) est dans ses
## orbites, sans place à elle, et leur taille tient dans ses bornes. Une tête d'un autre régime, ou
## sur un corps sans crâne, redevient l'héritée : le pont refuserait le corps.
static func settled(choices: Dictionary, skull: bool) -> Dictionary:
	var out := choices.duplicate(true)
	if skull and int(out.get("eye_pairs", 1)) < 2:
		out["eyes"] = {}
	if not skull or int(out.get("head", 0)) not in HEADS.get(int(out.get("diet", 0)), []):
		out["head"] = 0
	var eyes := range_of("eyes_size")
	out["eyes_size"] = clampi(int(out.get("eyes_size", 100)), eyes[0], eyes[1])
	return out


## La tête d'un pas plus loin (`way` : -1 ou 1), l'héritée comprise ; la liste fait le tour.
static func next_head(choices: Dictionary, way: int) -> int:
	var heads: Array = [0] + HEADS.get(int(choices["diet"]), [])
	return heads[posmod(heads.find(int(choices["head"])) + way, heads.size())]


## Les choix du squelette et de la chair seuls, parmi `choices`.
static func frame_of(choices: Dictionary) -> Dictionary:
	var out := {}
	for key: String in FRAME:
		out[key] = int(choices.get(key, 0))
	return out


## Le corps composé par le pont, avec les octets des choix ; vide si refusé.
static func composed_body(cell: PackedByteArray, wanted: Dictionary) -> Dictionary:
	var bytes: PackedByteArray = ClassDB.class_call_static("TrameSim", "choice_bytes", wanted)
	if bytes.is_empty():
		return {}
	var made: Dictionary = ClassDB.class_call_static("TrameSim", "compose", cell, bytes)
	if not made.is_empty():
		made["bytes"] = bytes
	return made
