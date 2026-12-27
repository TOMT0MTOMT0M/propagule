extends SceneTree
## Ce que la mer dit au shader pendant que le sol arrive, sans fenêtre ni pont : loin des côtes, un morceau
## demandé mais pas posé reste de la terre peinte, jamais de l'eau, et n'enlève pas la variante qui ne relit
## pas l'image ; près d'une côte, il ne passe au vrai sol qu'une fois habillé en entier. Le sol est un faux,
## qui n'a que ce que la mer lui demande.
##
## `godot --headless --path godot --script res://world/open_sea_proof.gd` ; rend `OPEN SEA: PASS` ou `OPEN SEA: FAIL`.

const OpenGround := preload("res://world/open_ground.gd")
const OpenSea := preload("res://world/open_sea.gd")
const SoilMaps := preload("res://world/soil_maps.gd")
const SKY := preload("res://landscape/shaders/sky.gdshader")
const WIDE := OpenGround.WIDE
## La mer de la carte commence à cette case : dans le treizième morceau, à l'est.
const SEA_FROM := 200

var _failed := 0


class Floor:
	extends Node3D
	var anchor := Vector2i.ZERO
	var chunks: Array[Dictionary] = [{}, {}]
	var soil_maps := SoilMaps.new()
	var _middle: Array[Vector2i] = [Vector2i.MAX, Vector2i(9, 9)]
	var _stale: Array[Vector2i] = []
	var _choice_stale := false

	func _shown(ring: int, index: Vector2i) -> bool:
		return chunks[ring].has(index) and chunks[ring][index]["shown"]

	func world_at(at: Vector2) -> Vector2:
		return at

	## Le joueur passe dans un autre morceau : la fenêtre avance, ce qui en sort est rendu.
	func step_to(middle: Vector2i) -> void:
		_middle[WIDE] = middle
		for index: Vector2i in chunks[WIDE].keys():
			var away := (index - middle).abs()
			if maxi(away.x, away.y) > 1:
				chunks[WIDE].erase(index)


class Land:
	extends Node3D
	var _environment := Environment.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var land := Land.new()
	root.add_child(land)
	var ground := Floor.new()
	land.add_child(ground)
	var matter := ShaderMaterial.new()
	var dome := ShaderMaterial.new()
	dome.shader = SKY
	var sea := OpenSea.new()
	sea.wear(matter, dome)
	sea.reach(ground)
	land.add_child(sea)
	sea.follow(Vector2.ZERO)
	_expect(matter.get_shader_parameter("sea_reach") == null, "sans carte, la mer reste un carré")

	var map := Image.create_empty(SoilMaps.CELLS.x, SoilMaps.CELLS.y, false, Image.FORMAT_RGBAH)
	map.fill_rect(Rect2i(SEA_FROM, 0, 100, SoilMaps.CELLS.y), Color(0.0, 0.0, 0.0, 1.0))
	ground.soil_maps._images = [map] as Array[Image]
	ground.soil_maps.coast = ImageTexture.create_from_image(map)
	for y in range(8, 11):
		for x in range(8, 11):
			ground.chunks[WIDE][Vector2i(x, y)] = {"low": 20.0, "high": 90.0, "shown": true}
	sea.follow(Vector2.ZERO)
	_expect(matter.get_shader_parameter("sea_reach") == 1.0, "avec la carte, elle va jusqu'à l'horizon")
	_expect(dome.get_shader_parameter("sky_rim") == 1.0, "et le ciel garde sa couleur sous l'horizon")
	_expect(_told(matter) == [0, 0, 0, 0, 0, 0, 0, 0, 0], "au sec, la carte décide partout")
	_expect(sea._is_dry(), "au sec, rien à relire")

	ground.step_to(Vector2i(8, 9))
	sea.follow(Vector2.ZERO)
	_expect(_told(matter) == [0, 0, 0, 0, 0, 0, 0, 0, 0], "une rangée demandée, pas posée : de la terre")
	_expect(sea._is_dry(), "et toujours rien à relire")

	# Vers la côte : la colonne de l'est arrive, d'abord inconnue, puis montrée, puis habillée.
	ground.step_to(Vector2i(11, 9))
	sea.follow(Vector2.ZERO)
	_expect(not sea._is_dry(), "la carte annonce la mer avant le morceau")
	for y in range(8, 11):
		ground.chunks[WIDE][Vector2i(12, y)] = {"low": -6.0, "high": 40.0, "shown": false}
	sea.follow(Vector2.ZERO)
	_expect(_told(matter) == [0, 0, 0, 0, 0, 0, 0, 0, 0], "lu mais pas montré : la carte décide")
	ground.chunks[WIDE][Vector2i(12, 9)]["shown"] = true
	ground._stale = [Vector2i(48, 36)] as Array[Vector2i]
	sea.follow(Vector2.ZERO)
	_expect(_told(matter) == [0, 0, 0, 0, 0, 0, 0, 0, 0], "montré, à moitié habillé : la carte décide")
	ground._stale.clear()
	sea.follow(Vector2.ZERO)
	_expect(_told(matter) == [0, 0, 0, 0, 0, 1, 0, 0, 0], "habillé : son sol dit où est l'eau")
	ground._stale = [Vector2i(40, 36)] as Array[Vector2i]
	sea.follow(Vector2.ZERO)
	_expect(_told(matter) == [0, 0, 0, 0, 0, 1, 0, 0, 0], "et le reste quand un voisin s'habille")
	ground.step_to(Vector2i(9, 9))
	sea.follow(Vector2.ZERO)
	_expect(_told(matter) == [0, 0, 0, 0, 0, 0, 0, 0, 0], "sorti de la fenêtre, il est oublié")

	print("OPEN SEA: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	land.free()
	quit(0 if _failed == 0 else 1)


func _told(matter: ShaderMaterial) -> Array:
	return Array(matter.get_shader_parameter("sea_floor_at"))


func _expect(good: bool, what: String) -> void:
	print("  %s : %s" % ["ok" if good else "RATÉ", what])
	if not good:
		_failed += 1
