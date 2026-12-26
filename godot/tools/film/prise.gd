extends RefCounted
## Ce que partagent les scripts de ce dossier : lire les options sans rien laisser passer, ouvrir le
## monde sans toucher à une partie gardée, ne jamais tourner sans fin. Ne se lance pas seul.
##
##   var _take: Take                                 # const Take := preload("…/prise.gd")
##   _take = Take.new(self, {"champ": ["nombre", 5, 120], "joueur": ["drapeau"]})
##   if _take.failed: return                          # l'option fausse est dite, le script quitte
##   var world := _take.open_world()                  # avant tout `await`
##   _take.expect(images)                             # à `FILM: DEBUT` : ce qui reste à filmer
##
## Une règle par option ; toute autre option est refusée avant de charger quoi que ce soit :
##   ["drapeau"]                      sans valeur
##   ["nombre", de, à]                ["entier", de, à]
##   ["suite", combien, de, à]        des nombres séparés par des virgules
##   ["entiers", de, à]               autant qu'on veut, un au moins
##   ["choix", "a", "b"]              ["texte"]              ["cles"]  (voir `keys`)

## Options lues par le décor du monde ouvert, admises telles quelles.
const SCENERY := {
	"world": ["choix", "open"],
	"fresh": ["drapeau"],
	"no-music": ["drapeau"],
	"no-herds": ["drapeau"],
	"no-grass": ["drapeau"],
	"no-woods": ["drapeau"],
	"no-understory": ["drapeau"],
	"peaceful": ["drapeau"],
	"off": ["texte"],
	"quality": ["entier", 0, 3],
}
## Où : `site` est un lieu de naissance (`globe/sites.gd`), `at` une place du monde (m).
const PLACE := {
	"seed": ["entier", 0, 9.0e15],
	"site":
	[
		"choix",
		"low_streets",
		"meltwater_pool",
		"red_pit",
		"chimneys",
		"brine",
		"sunken_marsh",
		"white_lagoon",
		"iridescent_slick",
		"two_water_lake",
		"silent_ring"
	],
	"at": ["suite", 2, -1.0e6, 1.0e6],
}
const HOUR := ["nombre", 0, 3]
## Là où le monde écrirait sa partie : un fichier à nous, jamais relu.
const SCRATCH := "user://film-jetable.sav"
## Images de grâce après la dernière attendue.
const GRACE := 180

var options := {}
var failed := false
## Temps accordé avant `expect` (s) : charger, poser le sol, vêtir les bêtes.
var patience := 400.0

var _tree: SceneTree
var _since := Time.get_ticks_msec()
var _last := -1


func _init(tree: SceneTree, rules: Dictionary) -> void:
	_tree = tree
	for argument in OS.get_cmdline_user_args():
		var why := _read(argument, rules)
		if not why.is_empty():
			fail("%s : %s" % [argument, why])
			return
	tree.process_frame.connect(_watch)


func number(key: String, fallback: float) -> float:
	return float(options[key]) if options.has(key) else fallback


## Les nombres d'une « suite », ou `fallback`.
func numbers(key: String, fallback: PackedFloat64Array) -> PackedFloat64Array:
	return str(options[key]).split_floats(",") if options.has(key) else fallback


## Dit l'échec une seule fois et quitte, code 1. Rend faux, pour `return _take.fail(…)`.
func fail(why: String) -> bool:
	if not failed:
		print("FILM: FAIL ", why)
	failed = true
	_tree.quit(1)
	return false


## Il reste `frames` images à filmer : au-delà, le script est arrêté.
func expect(frames: int) -> void:
	_last = Engine.get_process_frames() + frames + GRACE


## Le monde ouvert, neuf : la partie gardée n'est pas lue, et rien ne s'y écrit, même si le script
## casse et que le monde continue seul.
func open_world() -> Node3D:
	load("res://world/open_world.gd").launch = {"fresh": ""}
	var world: Node3D = load("res://world/open_world.tscn").instantiate()
	_tree.root.add_child(world)
	world._save = SCRATCH
	world._file = world.plain(SCRATCH)
	return world


## Les clés d'un trajet, « instant:est,sud,haut,cap,angle,champ;… », en [instant, est, …] ; vide si
## l'une est mal écrite ou si les instants n'avancent pas.
static func keys(told: String) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for part in told.split(";"):
		var halves := part.split(":")
		if halves.size() != 2 or not halves[0].is_valid_float():
			return []
		var why := _check_list(halves[1], 6, -1.0e6, 1.0e6)
		var key := PackedFloat32Array([float(halves[0])])
		if not why.is_empty() or key[0] < (out[-1][0] + 0.01 if not out.is_empty() else 0.0):
			return []
		for value in halves[1].split_floats(","):
			key.append(value)
		if key[6] < 1.0 or key[6] > 170.0:
			return []
		out.append(key)
	return out


## Une erreur de script arrête un pilote sans quitter : ce garde-fou rend la fenêtre.
func _watch() -> void:
	if failed:
		return
	if _last >= 0:
		if Engine.get_process_frames() > _last:
			fail("trop d'images, le script s'est arrêté en route")
	elif Time.get_ticks_msec() - _since > patience * 1000.0:
		fail("rien à filmer au bout de %.0f s" % patience)


## Range l'option ; rend ce qui cloche, ou rien.
func _read(argument: String, rules: Dictionary) -> String:
	if not argument.begins_with("--"):
		return "une option commence par --"
	var parts := argument.trim_prefix("--").split("=", true, 1)
	var key := parts[0]
	if not rules.has(key):
		return "option inconnue ; admises : " + ", ".join(PackedStringArray(rules.keys()))
	if options.has(key):
		return "option donnée deux fois"
	var rule: Array = rules[key]
	if rule[0] == "drapeau":
		options[key] = ""
		return "cette option ne prend pas de valeur" if parts.size() > 1 else ""
	if parts.size() < 2 or parts[1].is_empty():
		return "il manque une valeur"
	options[key] = parts[1]
	return _check(rule, parts[1])


static func _check(rule: Array, told: String) -> String:
	var why := ""
	match rule[0]:
		"nombre":
			why = _check_list(told, 1, rule[1], rule[2])
		"suite":
			why = _check_list(told, rule[1], rule[2], rule[3])
		"entier", "entiers":
			var parts := told.split(",") if rule[0] == "entiers" else PackedStringArray([told])
			for part in parts:
				if not part.is_valid_int() or not _within(part, rule[1], rule[2]):
					why = "%s de %d à %d attendu" % [rule[0], rule[1], rule[2]]
		"choix":
			if not told in rule.slice(1):
				why = "au choix : " + ", ".join(PackedStringArray(rule.slice(1)))
		"cles":
			if keys(told).is_empty():
				why = "clés « instant:est,sud,haut,cap,angle,champ;… », instants croissants"
	return why


static func _check_list(told: String, many: int, least: float, most: float) -> String:
	var parts := told.split(",")
	var right := parts.size() == many
	for part in parts:
		right = right and part.is_valid_float() and _within(part, least, most)
	return "" if right else "%d nombre(s) de %s à %s attendu(s)" % [many, least, most]


static func _within(told: String, least: float, most: float) -> bool:
	return float(told) >= least and float(told) <= most
