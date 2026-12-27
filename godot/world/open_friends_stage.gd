extends "res://world/open_world.gd"
## Doublure du monde ouvert pour la preuve sans fenêtre des amis (`open_friends_proof.gd`) : sans
## carte graphique, le vrai ne se construit pas. La lecture des parties, l'écriture et le sol sous
## les pieds (`WorldGround` et ses dalles) sont ceux du monde. L'ouverture, le voyage et le
## recentrage sont récrits ici en court, dans le même ordre : à tenir à jour avec
## `open_world.gd`. Il manque le décor, la lumière, les bêtes, la vie et les sons.

const Friends := preload("res://world/open_friends.gd")
## Pas du joueur (m/s) et tour qu'il fait (rad/s), pour que sa place change.
const STROLL := 1.0
const TURN := 0.4


## Les cartes du sol se cuisent sur la carte graphique : personne ne les attend ici.
class NoMaps:
	extends "res://world/soil_maps.gd"

	func open(_world_seed: int) -> void:
		pass

	func is_waiting() -> bool:
		return false


## Faute voulue, pour voir la preuve échouer : l'invité garde son vrai livre.
var unguarded := false

var friends: Friends
## Les phrases dites au joueur, que le vrai monde montre par `open_life.gd`.
var told: Array[String] = []


func _ready() -> void:
	pass


## Comme `_ready` du monde ouvert, dans le même ordre, avec les lignes à y poser.
func begin() -> bool:
	_file = plain(_save)
	var saved := {}
	if options.has("record"):
		_open_record(options["record"])
		saved = _record
		for key: String in ["seed", "site"]:
			options[key] = _record[key]
	elif not options.has("fresh") and not options.has("join"):
		saved = kept(_save)
	var real := [_save, _file]
	if options.has("join") or options.has("host"):
		friends = Friends.new(self)
		friends.said.connect(func(words: String) -> void: told.append(words))
		friends.patience = float(options.get("patience", friends.patience))
		add_child(friends)
		if options.has("join"):
			if not await friends.join(options["join"]):
				return false
			saved = friends.visit
			if unguarded:
				_save = real[0]
				_file = real[1]
	_moved = int(saved.get("moved", 0))
	_seed = int(options.get("seed", saved.get("seed", 1)))
	if _record.is_empty():
		_know(saved)
	_site = str(options.get("site", saved.get("site", HOME)))
	_grow_player()
	if options.has("host"):
		friends.host(int(options["host"]))
	await _lay_land()
	var home: Vector2i = land.ground.source.call("home_mm", _site)
	var at := Vector2(home) / 1000.0
	if saved.has("x_mm"):
		at = Vector2(float(saved["x_mm"]), float(saved["y_mm"])) / 1000.0
	land.ground.anchor = Vector2i((at / STEP).round())
	var local := at - Vector2(land.ground.anchor) * STEP
	await _lay_under(local)
	while not player.is_grown():
		await get_tree().process_frame
	add_child(player)
	player.setup(local, float(saved.get("heading", 0.0)))
	_tread()
	is_open = true
	return true


func _lay_land() -> void:
	land = OpenLand.new()
	land.ground = OpenLand.OpenGround.new()
	land.ground.soil_maps = NoMaps.new()
	add_child(land.ground)
	land.ground.build(_seed, Texture2DArray.new(), Texture2DArray.new())
	while not land.ground.source.call("is_ready"):
		await get_tree().process_frame


func _lay_under(local: Vector2) -> void:
	land.ground.budget = LOAD_BUDGET
	var tries := 0
	while tries < 2 or land.ground.slabs_ready(local) < 9:
		land.ground.follow(local, Vector2.DOWN, 0.0)
		tries += 1
		await get_tree().process_frame
	for i in 2:
		await get_tree().physics_frame


## Les étapes de `travel`, sans la caméra, les sons ni la vie.
func travel(at: Vector2, heading: float) -> void:
	is_open = false
	var by: Vector2i = Vector2i((at / STEP).round()) - land.ground.anchor
	if by != Vector2i.ZERO:
		shift_origin(by)
	var local := at - Vector2(land.ground.anchor) * STEP
	await _lay_under(local)
	player.move_to(local, heading)
	is_open = true


func shift_origin(by: Vector2i) -> void:
	Rebase.carry(player, Vector3(by.x, 0.0, by.y) * STEP)
	land.ground.recentre(by)
	_tread()


func _water_over(at: Vector2) -> float:
	return OpenLand.OpenGround.SEA if land.ground.height(at.x, at.y) < 0.0 else -INF


func _process(delta: float) -> void:
	if not is_open:
		return
	var step := minf(delta, 1.0 / 25.0)
	_time += step
	_recentre()
	player.wish = Vector2.from_angle(_time * TURN)
	player.wish_speed = STROLL
	var level := _water_over(player.motor.position)
	player.water_level = level
	player.bed_level = land.ground.height(player.motor.position.x, player.motor.position.y)
	player.advance(step)
	land.ground.follow(player.motor.position, player.motor.forward() * player.motor.speed, step)


func _exit_tree() -> void:
	super()
	if land != null:
		land.free()
