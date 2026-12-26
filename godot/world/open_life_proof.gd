extends Node
## Preuve en une passe de la vie dans le monde ouvert (`--life=<dossier>`) : manger, boire, dormir
## au gîte jusqu'à l'aube, relire la sauvegarde, mourir et se relever. Images, puis `LIFE: PASS`.
##
## Avec `--race=<secondes>`, une course à la place (`_race`) : ce que la vie garde au lieu de le relire
## doit valoir ce qu'elle relirait. À lancer dans un lieu boisé (`--site=two_water_lake`), 40 s au moins.

const Life := preload("res://world/open_life.gd")

## Durée d'un bout de course, et de ce qui suit un recentrage ou un voyage (s).
const LEG := 5.0
const AFTER := 2.0
## Longueur d'un voyage (m) ; il finit au sec, à cette hauteur au moins (mm).
const AWAY := 260.0
const DRY_LAND := 2000

var _life: Life
var _into := ""
var _bad: Array[String] = []


func _init(life: Node3D, into: String) -> void:
	_life = life
	_into = into


func _ready() -> void:
	_play.call_deferred()


func _play() -> void:
	var world := _life._world
	while not world.is_open:
		await get_tree().process_frame
	await _wait(2.0)
	if world.options.has("race"):
		await _race(world, float(world.options["race"]))
	else:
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
	# Désaltérée, puis reposée plus loin : l'eau connue reste celle d'avant. La soif, et elle seule, la
	# fait chercher à nouveau. Une vie neuve commence à la moitié tout juste : il faut le plein d'abord.
	_life._sim.call("refill")
	await _live(0.2)
	var before: float = _life._water_gap
	await world.travel(Vector2(world.place_mm()) / 1000.0 + Vector2(40.0, 0.0), 0.0)
	await _live(1.3)
	_check("no thirst, no search", _life._water_gap == before)
	_parch(_life.THIRSTY)
	await _live(1.3)
	var here: Vector2i = world.place_mm()
	var water: Dictionary = _life._sim.call("nearest_water", here, 4000.0)
	print(
		(
			"LIFE: thirst %.3f, water known %.2f m away, then %.2f m, read here %.2f m"
			% [_life.now["thirst"], before, _life._water_gap, water.get("gap", INF)]
		)
	)
	_check("thirst under half, the mark not yet due", _life.now["thirst"] > _life.DRY)
	_check("fresh water within 4 km", not water.is_empty())
	if water.is_empty():
		return
	var same: bool = _life._water == water["at"] and _life._water_gap == water["gap"]
	_check("thirst alone finds the water of here", same and _life._water_gap != before)
	_parch(_life.DRY)
	# Le soir, le gîte passerait devant.
	_life._sim.call("force_hour", 0.1)
	await _live(0.2)
	_check("the mark shows that water", _life._goal == water["at"])
	await world.travel(Vector2(_life._water) / 1000.0, 0.0)
	_life.held = true
	await _wait(5.0)
	_life.held = false
	print("LIFE: target %d, thirst %.2f" % [_life.now["target"], _life.now["thirst"]])
	_check("drinking", _life.heard.has(1))


## Attend en temps de jeu : à moins de 25 images par seconde, il court moins vite que l'horloge.
func _live(seconds: float) -> void:
	var until := _life._time + seconds
	while _life._time < until:
		await get_tree().process_frame


## Joue la règle sur place, sans attendre, jusqu'à ce que la soif passe sous cette part.
func _parch(below: float) -> void:
	for i in 3000:
		if _life.now["thirst"] < below or _life.now["over"]:
			return
		_life.now = _life._sim.call("tick", _life._senses(), 0.3)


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
	_check("dawn of day 2", _life._sim.call("day") == 2)
	await _wait(3.0)
	await _picture("aube")


func _reread() -> void:
	_life._world._write()
	var kept: Dictionary = _life._world.kept()
	var bytes := Marshalls.base64_to_raw(str(kept.get("life", "")))
	var other: RefCounted = ClassDB.instantiate("WildSim")
	var source: RefCounted = _life._world.land.ground.source
	_check("save read again", other.call("open", source, _life._place, bytes))
	_check("same day", other.call("day") == 2)
	_check("same bytes", other.call("save") == bytes)
	bytes.resize(maxi(bytes.size() / 2, 1))
	_check("a spoiled save is refused", not other.call("open", source, _life._place, bytes))


func _fall(world: Node3D) -> void:
	# Au gîte, aucun coup ne porte.
	var out := Vector2(_life._sim.call("den")) / 1000.0 + Vector2(40.0, 0.0)
	await world.travel(out, 0.0)
	# La première mort est rattrapée, puis trente secondes de répit : il en faut une autre.
	for i in 120:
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
	_check("the world did not go back", _life._sim.call("day") == 2)


## Sprint sous les arbres, cap changé à chaque bout, recentrages et voyages compris.
func _race(world: Node3D, seconds: float) -> void:
	_life._sim.call("set_untouchable", true)
	var woods: Node3D = world.land.woods
	var seen := {"frames": 0, "under": 0, "wrong": 0, "run": 0.0, "last": Vector2.INF}
	_life.witness = func(at: Vector2, shade: bool) -> void:
		seen.frames += 1
		seen.under += int(shade)
		seen.wrong += int(shade == woods.obstacles(at, _life.SHADE).is_empty())
		var step: float = at.distance_to(seen.last)
		seen.run += step if step < 2.0 else 0.0
		seen.last = at
	# Recentrages et voyages vraiment faits, chacun suivi d'images comparées.
	var moves := 0
	var trips := 0
	for leg in maxi(int(seconds / (LEG + AFTER)), 1):
		world._camera.face(leg * 2.4)
		Input.action_press("swim_up")
		Input.action_press("creature_run")
		await _wait(LEG)
		var anchor: Vector2i = world.land.ground.anchor
		var from: Vector2i = world.place_mm()
		var moved := false
		var gone := false
		if leg % 2 == 0:
			world.shift_origin(Vector2i(1, 0) if leg % 4 == 0 else Vector2i(0, -1))
			var here: Vector2i = world.place_mm()
			moved = world.land.ground.anchor != anchor and (here - from).length() < 1000.0
		else:
			await world.travel(_dry_place(world, Vector2(from) / 1000.0, leg), 0.0)
			gone = Vector2(world.place_mm() - from).length() > AWAY * 500.0
		var before: int = seen.frames
		await _wait(AFTER)
		await _same_plants("race, leg %d" % leg)
		if seen.frames > before + 10:
			moves += int(moved)
			trips += int(gone)
	Input.action_release("swim_up")
	Input.action_release("creature_run")
	_life.witness = Callable()
	print(
		(
			"LIFE: race, %d frames, %.0f m, %d under a tree, %d wrong"
			% [seen.frames, seen.run, seen.under, seen.wrong]
		)
	)
	var trunks: Node3D = world._trunks
	print(
		"LIFE: shelter from the list %d, from the woods %d" % [trunks.from_list, trunks.from_woods]
	)
	print("LIFE: %d moves of the origin, %d trips, then compared" % [moves, trips])
	_check("some frames under a tree, not all", seen.under > 0 and seen.under < seen.frames)
	_check("same shelter at every frame", seen.wrong == 0)
	_check("a move of the origin and a trip on the way", moves > 0 and trips > 0)


## Une place au sec à `AWAY` mètres ; `from` s'il n'y en a pas, et le voyage ne compte pas.
func _dry_place(world: Node3D, from: Vector2, turn: int) -> Vector2:
	for k in 12:
		var at := from + Vector2.from_angle(turn + TAU * k / 12.0) * AWAY
		var mm := Vector2i(at * 1000.0)
		if world.land.ground.source.call("height_mm", mm.x, mm.y) > DRY_LAND:
			return at
	return from


## Tous les carrés voulus sont dessinés, et chaque plante est à la place, de la sorte et à la hauteur
## d'un semis direct.
func _same_plants(when: String) -> void:
	# Un corps qui court veut des carrés neufs à chaque seconde : ils arrivent en quelques images.
	for i in 60:
		if _missing() == 0:
			break
		await get_tree().process_frame
	var missing := _missing()
	var source: RefCounted = _life._world.land.ground.source
	var other: RefCounted = ClassDB.instantiate("WildSim")
	other.call("open", source, _life._place, PackedByteArray())
	var wrong := 0
	var count := 0
	for square: int in _life._squares:
		var direct: Array = other.call("plants", square)
		wrong += absi(direct.size() - _life._squares[square].size())
		for plant: Dictionary in direct:
			count += 1
			var id: int = plant["id"]
			var at: Vector2i = plant["at"]
			if _life._places.get(id) != at or _life._kinds.get(id) != plant["kind"]:
				wrong += 1
				continue
			var place := _life._den.to_local_place(at)
			var level: float = source.call("height_mm", at.x, at.y) / 1000.0
			var lift := 0.12 if plant["kind"] == Life.ROOTS else 0.0
			wrong += int(_life._plants[id].position != Vector3(place.x, level + lift, place.y))
	print(
		(
			"LIFE: %s: %d squares, %d wanted, %d missing, %d plants, %d apart"
			% [when, _life._squares.size(), _life._wanted.size(), missing, count, wrong]
		)
	)
	var all := missing == 0 and not _life._wanted.is_empty()
	_check("same plants as sown here", all and count > 0 and wrong == 0)


func _missing() -> int:
	var count := 0
	for square in _life._wanted:
		count += int(not _life._squares.has(square))
	return count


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
