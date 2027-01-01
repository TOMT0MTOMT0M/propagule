extends RefCounted
## Le pré de la scène du festin (`open_herd_feast_shots.gd`) : un sol plat, d'herbe rase s'il y en
## a, sans arbre ni arbuste, d'où un chemin libre mène dans un autre carré de bêtes. Le journal dit
## combien de places chaque cause écarte.

## L'herbe est rase si son pays la fait au plus si haute (1 : le pré de la rive ; la prairie, 1,75),
## ou si rare. Troisième carte de `soil_maps.gd`.
const SHORT := 0.6
const SPARSE := 0.15
const LAWN := 2
## Ce qu'il faut de libre autour de la morte (m) ; à défaut, le second. Anneaux fouillés, de 20 m en
## 20 m.
const ROOMS: Array[float] = [12.0, 8.0]
const RINGS := 30
## Un groupe de bêtes par carré de tant (m).
const SQUARE := 128.0
## Les mangeuses, puis le joueur, à tant de la morte (m). Plus loin que 21 m du joueur, la carte des
## traces oublie l'herbe couchée sous elle.
const COMES_FROM := 60.0
const ASIDE := 20.0

## La place de la morte, celle des mangeuses (m, dans le monde), et la direction du joueur.
var meat := Vector2.ZERO
var from := Vector2.ZERO
var away := Vector2.ZERO

var _world: Node3D
var _room := ROOMS[0]


func _init(world: Node3D) -> void:
	_world = world


## Cherche le pré, y va, et le relit une fois ses bois arrivés ; cinq essais.
func settle() -> bool:
	for turn in 5:
		await _pause(1.5)
		if not _find():
			return false
		await _world.travel(meat + away * ASIDE, _heading(-away))
		await _pause(1.5)
		var spoiled := _spoils(meat)
		if spoiled.is_empty():
			var lawn := _lawn(meat)
			print("HERD FEAST: grass %.2f tall, on %.2f of the ground" % [lawn.y, lawn.x])
			return true
		print("HERD FEAST: not this meadow, once there: %s" % spoiled)
	return false


## Le plus proche pré plat et ras, d'où un chemin libre mène dans un autre carré ; à défaut, un pré
## ras plus étroit, puis un pré plat, quelle que soit son herbe.
func _find() -> bool:
	for short: bool in [true, false]:
		for room in ROOMS:
			_room = room
			if _seek(short):
				return true
	return false


func _seek(short: bool) -> bool:
	var here := _place()
	var causes := {}
	var found := false
	for ring in RINGS:
		var count := maxi(ring * 6, 1)
		for k in count:
			var at := here + Vector2.from_angle(TAU * k / count) * ring * 20.0
			var why := "tall grass" if short and not _is_short(at) else _spoils(at)
			if why.is_empty():
				why = _bars_ways(at)
			if why.is_empty():
				found = true
				break
			causes[why] = int(causes.get(why, 0)) + 1
		if found:
			break
	var told: Array[String] = []
	for why: String in causes:
		told.append("%s %d" % [why, causes[why]])
	print(
		(
			"HERD FEAST: %s grass, %.0f m clear, %s; refused: %s"
			% ["short" if short else "any", _room, "found" if found else "none", ", ".join(told)]
		)
	)
	if found:
		print("HERD FEAST: meadow at %s, the eaters at %s" % [meat, from])
	return found


## L'herbe du pays : part du sol qu'elle couvre, puis sa taille.
func _lawn(at: Vector2) -> Vector4:
	return _world.land.ground.soil_maps.read_one(at, LAWN)


func _is_short(at: Vector2) -> bool:
	var lawn := _lawn(at)
	return lawn.x <= SPARSE or lawn.y <= SHORT


## Un arbre ou un arbuste à moins de tant : `woods.obstacles` ne dit pas les arbustes.
func _has_plants(at: Vector2, radius: float) -> bool:
	var pool: Node3D = _world.land.woods.pool
	var shift := Vector2(pool.position.x, pool.position.z)
	for key: Vector2i in pool.around(at - shift, radius):
		var data: PackedFloat32Array = pool.buckets[key]
		var corner: Vector2 = pool.corner(key) + shift - at
		for i in range(0, data.size(), pool.STRIDE):
			if (corner + Vector2(data[i], data[i + 2])).length() < radius:
				return true
	return false


## Ce qui gâte cette place, `_room` mètres à la ronde ; vide si rien.
func _spoils(at: Vector2) -> String:
	var high := _high(at)
	for k in 8:
		for far: float in [_room * 0.4, _room]:
			var by := at + Vector2.from_angle(TAU * k / 8.0) * far
			if _depth(by) > -0.1:
				return "water"
			if absf(_high(by) - high) > 0.15 + 0.06 * far:
				return "slope"
	var woods: Node3D = _world.land.woods
	if woods == null:
		return ""
	if _has_plants(_local(at), _room):
		return "tree or shrub"
	var low: Node = woods.understory
	if low != null and not low.obstacles(_local(at), _room * 0.5).is_empty():
		return "fallen wood"
	return ""


## Garde le premier chemin des mangeuses et la place du joueur, et rend vide ; sinon, ce qui barre
## le plus de chemins.
func _bars_ways(at: Vector2) -> String:
	var bars := {}
	for k in 24:
		var way := Vector2.from_angle(TAU * k / 24.0)
		var start := at + way * COMES_FROM
		if _square(start) == _square(at):
			continue
		var bar := _bars(at, way)
		if not bar.is_empty():
			bars[bar] = int(bars.get(bar, 0)) + 1
			continue
		for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
			var back := (-way).rotated(turn)
			var stand := at + back * ASIDE
			if _depth(stand) < -0.1 and absf(_high(stand) - _high(at)) < 3.0:
				meat = at
				from = start
				away = back
				return ""
		bars["no place for the player"] = int(bars.get("no place for the player", 0)) + 1
	var worst := "no other square near"
	for bar: String in bars:
		if int(bars[bar]) > int(bars.get(worst, 0)):
			worst = bar
	return worst


## L'eau ou le talus sur le chemin des mangeuses ; vide sans eux.
func _bars(at: Vector2, way: Vector2) -> String:
	var before := _high(at)
	for step in range(2, int(COMES_FROM) + 6, 2):
		var by := at + way * step
		var now := _high(by)
		if _depth(by) > -0.1:
			return "path, water"
		if absf(now - before) > 0.6:
			return "path, bank"
		before = now
	return ""


func _pause(seconds: float) -> void:
	await _world.get_tree().create_timer(seconds).timeout


func _square(at: Vector2) -> Vector2i:
	return Vector2i((at / SQUARE).floor())


func _place() -> Vector2:
	return Vector2(_world.place_mm()) / 1000.0


func _local(place: Vector2) -> Vector2:
	return place - Vector2(_world.land.ground.anchor) * _world.STEP


func _high(place: Vector2) -> float:
	var at := Vector2i((place * 1000.0).round())
	return _world.land.ground.source.call("height_mm", at.x, at.y) / 1000.0


## Ce qu'il y a d'eau là ; négatif au sec.
func _depth(place: Vector2) -> float:
	var at := _local(place)
	return maxf(_world.land.water_level(at.y), _world._lakes.level_at(at)) - _high(place)


func _heading(way: Vector2) -> float:
	return atan2(way.x, way.y)
