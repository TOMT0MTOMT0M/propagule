## Ce qu'une partie du monde ouvert écrit et relit (`open_world.gd`) : le monde d'un côté, les vies
## de l'autre, une par joueur (spec 038, règle 5) ; et le pays où l'on vit. Partout ailleurs, la
## partie est à plat : le monde et la première vie ensemble.
extends RefCounted

## Ce qui, dans une partie, est au monde ; ce qui est au fichier. Tout le reste est à une vie.
const OF_WORLD: Array[String] = ["planet", "seed", "site", "born", "species", "country", "day"]
const OF_FILE: Array[String] = ["age", "version", "id"]
## La place d'une vie, et ce qui s'oublie d'une partie d'une autre version.
const PLACE: Array[String] = ["x_mm", "y_mm", "heading"]
const LIVED: Array[String] = ["x_mm", "y_mm", "heading", "life", "day", "country", "others"]
## Largeur est-ouest et profondeur nord-sud du monde (mm) : `WIDTH_MM` et `DEPTH_MM` de `core_sim`.
const TURN_MM := 64_512_000
const DEPTH_MM := 32_256_000
## Aucun mur n'arrête le corps au pôle, et le sol du bord s'y prolonge : un pas de plus.
const PAST_POLE_MM := 1_536_000
## x croît sans fin vers l'est, sur 32 bits (`place_mm`) : encore un tour avant de déborder.
const FAR_EAST_MM := 0x7FFFFFFF - TURN_MM

## Le pays de cette partie (`CountrySim`) : l'heure, le jour, les plantes mangées. Les bêtes et la
## vie le lisent de Rust à Rust ; nul sans pont.
var country: RefCounted
## Le jour où en était la partie.
var day := 1
## Les espèces que la partie gardait : sans troupeaux, on les récrit telles quelles.
var species := ""
## Le pays tel que la partie le gardait : sans vie ouverte, on le récrit tel quel.
var _old := ""
## Les vies des autres joueurs de ce monde : ce jeu ne les joue pas, il les récrit.
var _others := []


## Ce qui s'écrit : `told`, à plat, rangé en un monde et des vies.
static func parted(told: Dictionary) -> Dictionary:
	var file := {}
	var around := {}
	var life := {}
	for key: String in told:
		var part := around if key in OF_WORLD else life
		if key in OF_FILE:
			part = file
		part[key] = told[key]
	var others: Array = life.get("others", [])
	life.erase("others")
	file["world"] = around
	file["lives"] = [life] + others
	return file


## L'inverse : le monde et la première vie, à plat, les autres sous `others`. Une partie d'une autre
## forme reste telle quelle.
static func joined(found: Dictionary) -> Dictionary:
	var around: Variant = found.get("world")
	var lives: Variant = found.get("lives")
	if not around is Dictionary or not lives is Array:
		return found
	if lives.is_empty() or not lives[0] is Dictionary:
		return found
	var flat: Dictionary = lives[0].merged(around, true)
	if lives.size() > 1:
		flat["others"] = lives.slice(1)
	for key in OF_FILE:
		if found.has(key):
			flat[key] = found[key]
	return flat


## Une partie d'une autre version ne garde que sa naissance.
static func reborn(found: Dictionary) -> void:
	for key in LIVED:
		found.erase(key)


## La planète a changé : chaque vie oublie sa place, et `moved` dit de laquelle elle vient.
static func moved(found: Dictionary, from: int) -> Dictionary:
	for life: Dictionary in [found] + found.get("others", []):
		for key in PLACE:
			life.erase(key)
		life["moved"] = maxi(from, 1)
	return found


## Cette place est-elle dans le monde ? Trois nombres finis ; x tient sur 32 bits, y va d'un pôle à
## l'autre, le cap est un angle.
static func is_somewhere(life: Dictionary) -> bool:
	for key in PLACE:
		var told: Variant = life.get(key)
		if not (told is float or told is int) or not is_finite(told):
			return false
	var south := float(life["y_mm"])
	if south < -PAST_POLE_MM or south > DEPTH_MM + PAST_POLE_MM:
		return false
	return absf(float(life["x_mm"])) <= FAR_EAST_MM and absf(float(life["heading"])) <= TAU


## Ouvre le pays de `saved` (vide : un monde neuf), avant ses bêtes et ses vies. Faux si le pays
## gardé ne se lit plus : il recommence alors à l'aube du même jour, et la vie reste entière.
func open(saved: Dictionary, world_seed: int, has_moved: bool) -> bool:
	species = str(saved.get("species", ""))
	_old = str(saved.get("country", ""))
	day = int(saved.get("day", 1))
	_others = saved.get("others", [])
	if not ClassDB.class_exists("CountrySim"):
		push_warning("OPEN WORLD: CountrySim is missing from the bridge, no day here")
		return true
	# `base64_to_raw` écrirait une erreur du moteur pour un texte abîmé.
	var bytes := preload("res://world/open_herds.gd").bytes_of(_old)
	country = ClassDB.instantiate("CountrySim")
	var sound: bool = country.call("open", world_seed, bytes, day, has_moved)
	return sound and bytes.is_empty() == _old.is_empty()


## Ajoute à ce qu'on écrit le pays, son jour, les autres vies et les espèces, `beasts`. Sans vie
## ouverte (`lived` faux), c'est le pays d'avant ; sans troupeaux (`beasts` vide), ses espèces.
func told(life: Dictionary, lived: bool, beasts: String) -> Dictionary:
	life["country"] = _old
	life["day"] = day
	if lived and country != null:
		life["country"] = Marshalls.raw_to_base64(country.call("save"))
		life["day"] = country.call("day")
	if not _others.is_empty():
		life["others"] = _others
	var known := species if beasts.is_empty() else beasts
	if not known.is_empty():
		life["species"] = known
	return life
