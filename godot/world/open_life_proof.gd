extends Node
## Preuve en une passe de la vie dans le monde ouvert (`--life=<dossier>`) : manger, boire, dormir
## au gîte jusqu'à l'aube, relire la sauvegarde, mourir et se relever. Images, puis `LIFE: PASS`.

const Life := preload("res://world/open_life.gd")

var _life: Life
var _into := ""
var _bad: Array[String] = []
## Jour à l'ouverture : une partie reprise ne commence pas au premier.
var _first_day := 1


func _init(life: Node3D, into: String) -> void:
	_life = life
	_into = into


func _ready() -> void:
	_play.call_deferred()


func _play() -> void:
	var world := _life._world
	while not world.is_open:
		await get_tree().process_frame
	_first_day = _life._sim.call("day")
	await _wait(2.0)
	await _eat(world)
	await _drink(world)
	await _sleep(world)
	_reread()
	await _fall(world)
	print("LIFE: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	get_tree().quit()


func _eat(world: Node3D) -> void:
	var best := -1
	var gap := INF
	for id: int in _life._plants:
		var node: Node3D = _life._plants[id]
		var far: float = world.player.position.distance_to(node.position)
		if node.visible and far < gap:
			gap = far
			best = id
	_check("a plant within 90 m", best >= 0)
	if best < 0:
		return
	print("LIFE: plant %d, kind %d, %.0f m away" % [best, _life._kinds[best], gap])
	var at := Vector2(_life._places[best]) / 1000.0
	await world.travel(at - Vector2(0.0, 0.7), 0.0)
	# De trois quarts, pour voir la bouche et la plante.
	if world.get("_camera") != null:
		world._camera.face(2.2)
	await _wait(0.5)
	_life.held = true
	await _wait(3.0)
	await _picture("manger")
	await _wait(5.0)
	_life.held = false
	_check("eating", _life.heard.has(0))


func _drink(world: Node3D) -> void:
	print("LIFE: water %.0f m away" % _life._water_gap)
	if not is_finite(_life._water_gap):
		return
	await world.travel(Vector2(_life._water) / 1000.0, 0.0)
	_life.held = true
	await _wait(5.0)
	_life.held = false
	print("LIFE: target %d, thirst %.2f" % [_life.now["target"], _life.now["thirst"]])
	_check("drinking", _life.heard.has(1))


func _sleep(world: Node3D) -> void:
	_life._sim.call("force_hour", 1.95)
	await world.travel(
		Vector2(_life._sim.call("den")) / 1000.0, PI * 0.5 - float(_life._site["mouth"])
	)
	_life.held = true
	await _wait(6.0)
	_check("resting at the den", _life.is_resting())
	await _picture("nuit")
	print("LIFE: hour %.2f, heat %.2f" % [_life.hour(), _life.now["heat"]])
	_life._sim.call("force_hour", 2.97)
	for i in 60:
		if _life.heard.has(10):
			break
		await _wait(0.5)
	_life.held = false
	_check("dawn of the next day", _life._sim.call("day") == _first_day + 1)
	await _wait(3.0)
	await _picture("aube")


func _reread() -> void:
	_life._world._write()
	var kept: Dictionary = _life._world._read()
	var bytes := Marshalls.base64_to_raw(str(kept.get("life", "")))
	var other: RefCounted = ClassDB.instantiate("WildSim")
	var source: RefCounted = _life._world.land.ground.source
	_check("save read again", other.call("open", source, _life._place, bytes))
	_check("same day", other.call("day") == _first_day + 1)
	_check("same bytes", other.call("save") == bytes)
	bytes.resize(maxi(bytes.size() / 2, 1))
	_check("a spoiled save is refused", not other.call("open", source, _life._place, bytes))


func _fall(world: Node3D) -> void:
	# Au gîte, aucun coup ne porte.
	var out := Vector2(_life._sim.call("den")) / 1000.0 + Vector2(40.0, 0.0)
	await world.travel(out, 0.0)
	for i in 40:
		if _life.now["over"]:
			break
		_life._on_struck(0, 0)
		await _wait(1.0)
	_check("death", _life.now["over"])
	await _wait(1.5)
	await _picture("mort")
	await _life.rise()
	await _wait(1.0)
	var gap: float = world.player.motor.position.distance_to(_life._den.den.place)
	_check("back at the den", not _life.now["over"] and gap < 5.0)
	_check("the world did not go back", _life._sim.call("day") == _first_day + 1)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _picture(title: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_into, title])


func _check(what: String, good: bool) -> void:
	print("LIFE: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
