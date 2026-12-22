extends RefCounted
## La Donne vue de la rive (spec 012) : ce que `DealSim` tire pour la partie et pour le jour, et
## les places du paysage qu'il faut lui donner. Aucun tirage ici : la règle choisit, on traduit.
## Sans `DealSim` dans le pont (ou site inconnu), la rive reste celle d'avant.

const Climate := preload("res://weather/climate.gd")
## Codes d'événement de `DealSim.day` qui ont une annonce sonore (`world_ambience.gd`).
const SOUNDS := {
	6: &"brume",
	9: &"crue",
	11: &"floraison",
	12: &"troupeau",
	13: &"carcasse",
	16: &"eboulis",
}
const KINDS := 3

## Vide tant que rien n'est tiré.
var info := {}
var today := {}

var _book: RefCounted
var _temper := 1
var _welcome := false


func open(game_seed: int, site: String, temper: int, welcome: bool) -> bool:
	_temper = temper
	_welcome = welcome
	if not ClassDB.class_exists("DealSim"):
		print("SHORE: no DealSim in the bridge, same shore as before")
		return false
	_book = ClassDB.instantiate("DealSim")
	if not _book.draw(game_seed, site, temper, welcome):
		print("SHORE: DealSim refused site %s" % site)
		_book = null
		return false
	info = _book.describe()
	print("SHORE: deal year %d, hunters %s" % [info["year"], info["hunters"]])
	return true


func is_drawn() -> bool:
	return _book != null


## Graine du corps d'un chasseur (0 Coureuse, 1 Affût, 2 Aplomb) ; `fallback` s'il n'en est pas.
func body_seed(kind: int, fallback: int) -> int:
	for hunter: Dictionary in info.get("hunters", []):
		if hunter["kind"] == kind:
			return hunter["body_seed"]
	return fallback


func has_hunter(kind: int) -> bool:
	for hunter: Dictionary in info.get("hunters", []):
		if hunter["kind"] == kind:
			return true
	return false


## Tire la journée et rend les plantes retenues parmi `edibles` ([position, sorte]), dans l'ordre
## du paysage. Toutes si la Donne n'est pas là.
func pick_day(day: int, edibles: Array, start: Vector2, den: Vector2, pace: float) -> Array:
	today = {}
	if _book == null:
		return edibles
	var lists: Array[PackedInt32Array] = []
	var ranks: Array[PackedInt32Array] = []
	for kind in KINDS:
		lists.append(PackedInt32Array())
		ranks.append(PackedInt32Array())
	for i in edibles.size():
		var kind: int = edibles[i][1]
		var at: Vector3 = edibles[i][0]
		lists[kind].append_array([roundi(at.x * 10.0), roundi(at.z * 10.0), 1])
		ranks[kind].append(i)
	(
		_book
		. set_places(
			{
				"start": Vector2i((start * 10.0).round()),
				"pace": roundi(pace * 10.0),
				"plants0": lists[0],
				"plants1": lists[1],
				"plants2": lists[2],
				"dens": PackedInt32Array([roundi(den.x * 10.0), roundi(den.y * 10.0), 1]),
			}
		)
	)
	today = _book.day(day)
	var kept := PackedInt32Array()
	for kind in KINDS:
		for rank: int in today["plants%d" % kind]:
			kept.append(ranks[kind][rank])
	kept.sort()
	var chosen := []
	for i in kept:
		chosen.append(edibles[i])
	print(
		(
			"SHORE: deal day %d, event %d (tomorrow %d), %d of %d plants, print %d"
			% [
				day,
				today["event"],
				today["tomorrow"],
				chosen.size(),
				edibles.size(),
				_book.day_fingerprint(day)
			]
		)
	)
	return chosen


## Le temps du matin : les poids du climat du site, biaisés par la Donne.
func pick_weather(director: Node) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = today["weather"]["seed"]
	var weights: Array = Climate.SITES[director.site].weights[director.season()]
	var bias: PackedInt32Array = today["weather"]["weights"]
	var shaped: Array[int] = []
	var total := 0
	for i in weights.size():
		shaped.append(int(weights[i]) * maxi(bias[i], 0))
		total += shaped[i]
	if total <= 0:
		return Climate.pick(director.site, director.season(), director._rng)
	var roll := rng.randi_range(1, total)
	for i in shaped.size():
		roll -= shaped[i]
		if roll <= 0:
			return Climate.KINDS[i]
	return Climate.KINDS[0]


## Degrés à ajouter au climat.
func warmth() -> float:
	return today["weather"]["warmth"] / 10.0 if not today.is_empty() else 0.0


## Le dictionnaire de `ShoreSim.set_cast` : toutes les clés sont obligatoires.
func cast(grounds: Array, drawn_ambush: bool, drawn_sky: bool) -> Dictionary:
	return {
		"hunters": info["hunters"],
		"drawn_ambush": drawn_ambush,
		"drawn_sky": drawn_sky,
		"ground_bank": grounds[0],
		"ground_thicket": grounds[1],
		"ground_open": grounds[2],
		"ground_height": grounds[3],
		"gentle": _welcome or _temper == 0,
		"event": today.get("event", -1),
	}


func tomorrow_sound() -> StringName:
	return SOUNDS.get(today.get("tomorrow", -1), &"")


## Ce que la sauvegarde garde : la graine et le site y sont déjà.
func stamp() -> Dictionary:
	return {
		"version": info["version"],
		"temper": _temper,
		"welcome": _welcome,
		"fingerprint": str(_book.fingerprint()),
	}


## Places au bord de l'eau, des deux rives : les cachettes de l'Affût.
static func pools(land: Node3D) -> PackedVector2Array:
	var list := PackedVector2Array()
	var ground: Node3D = land.ground
	for i in 24:
		var z := -66.0 + i * 6.0
		for side: float in [-1.0, 1.0]:
			var x: float = ground.river_x(z) + side * (ground.river_half(z) + 0.7)
			list.append(land.clear_of(Vector2(x, z), 0.9))
	return list


## Les quatre terrains de `set_cast` : berge, fourré, découvert, hauteur.
static func grounds(land: Node3D) -> Array:
	var thicket := PackedVector2Array()
	var open_land := PackedVector2Array()
	var high: Array = []
	var ground: Node3D = land.ground
	for i in 17:
		for j in 17:
			var at := Vector2(-64.0 + i * 8.0, -64.0 + j * 8.0)
			if land.depth_at(at) > 0.0 or land.shore_gap(at) < 2.0:
				continue
			var gap: float = land.tree_gap(at)
			if gap < 4.0:
				thicket.append(at)
			elif gap > 9.0:
				open_land.append(at)
			high.append([ground.height(at.x, at.y), at])
	high.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var summits := PackedVector2Array()
	for entry: Array in high.slice(0, 24):
		summits.append(entry[1])
	return [pools(land), thicket, open_land, summits]
