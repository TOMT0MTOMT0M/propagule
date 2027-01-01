extends "res://world/open_bodies_proof.gd"
## Mordre, tuer et manger dans le vrai monde ouvert, avec de vraies touches, en images (spec 054,
## morceau C). Le corps mange de la chair ; la proie est posée et tenue sur place, tout le reste est
## le jeu. Chaque moment : la vue du jeu, puis, le monde arrêté, la gueule vue de côté.
##
##   godot --path godot --windowed --script res://world/open_bite_shots.gd -- --out=<dossier>
##     --hour=0.6 --quality=2 --weather=sec --no-music --seed=1
##
## `--eater=wide` : la Dalle au lieu d'une tête de varan. Rend `BITE SHOTS: PASS`.

## Ce que la gueule ouvre, et le corps choisi dans La Trame (`open_jaws_proof.gd`) : lignée, choix.
const CellRecipe := preload("res://editor/recipe.gd")
const EATERS := {
	"wide": [1, {"diet": 2, "mouth_size": 160}],
	"monitor": [0, {"diet": 2, "head": 17, "mouth_size": 160}],
}
const OMNIVORE := 2
## Les issues d'`open_herds.gd`, `bitten`.
const WOUNDED := 2
const KILLED := 3
## Une fiche à partir de cette posture est celle d'une morte.
const DOWN := 7
const BITES := 12
const MOUTHFULS := 3
## Le ventre au début du repas.
const HUNGRY := 0.45
## L'image arrêtée se pose : trames.
const SETTLE := 30

var _eater := PackedByteArray()
var _outcome := -1
var _eye: Camera3D


func _run() -> void:
	_creature = load("res://locomotion/creature.gd")
	_open_bodies = load("res://world/open_bodies.gd")
	_looks = load("res://creature/scripts/skin_presets.gd")
	_out = _options.get("out", "")
	if _able_to("the shots", not _out.is_empty(), "no --out=<folder>"):
		DirAccess.make_dir_recursive_absolute(_out)
		_eater = _meat_eater()
		if _able_to("a body that eats flesh", not _eater.is_empty(), "none can be made"):
			await _shoot()
	print("BITE SHOTS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


func _shoot() -> void:
	_new_life()
	change_scene_to_file(WORLD)
	var opened := func() -> bool:
		return current_scene != null and current_scene.get("is_open") == true
	await _until(opened, PATIENCE)
	if not _able_to("the world", opened.call(), "it never opened"):
		return
	var world := current_scene as Node3D
	var herds: Node3D = world._herds
	if not _able_to("a fauna", herds._sim != null, "this world has none"):
		return
	herds.witness = _command
	herds.connect("bitten", _on_bitten)
	var hour := float(_options.get("hour", "0.6"))
	world._life._sim.call("force_hour", hour)
	var places: Dictionary = world.land.ground.source.call("slope_places", 1500.0)
	if not _able_to("a flat place", places.has("flat"), "none within 1500 m"):
		return
	var flat: Dictionary = places["flat"]
	var way := Vector2.from_angle(flat["course"])
	# `--at=x,y` : ailleurs, en mètres du monde ; la prairie de `vue-monde.sh` par défaut.
	var spot: PackedFloat64Array = str(_options.get("at", "41472,25500")).split_floats(",")
	var at: Vector2 = Vector2(spot[0], spot[1]) if spot.size() == 2 else flat["at"]
	var species := _prey(herds._sim, world.player.motor.mass)
	var found := await _pose(world, at, way, species, 1, 6.0)
	if not _able_to("a prey", found.size() == 1, "none came (species %d)" % species):
		return
	var beast := found[0]
	var id: int = beast.told["id"]
	var body: Node3D = beast.body
	print("BITE SHOTS: %.1f kg bites %.1f kg" % [world.player.motor.mass, body.motor.mass])
	_starve(world)
	world._life._sim.call("force_hour", hour)
	if await _kills(world, id, body):
		await _eats(world, id)
	_let_go()


# --- Qui mord, et qui est mordu ---


## Un corps de La Trame qui a choisi la chair, sinon un corps de départ qui la digère.
func _meat_eater() -> PackedByteArray:
	var wanted: Array = EATERS.get(_options.get("eater", "monitor"), EATERS["monitor"])
	var choices: PackedByteArray = ClassDB.class_call_static("TrameSim", "choice_bytes", wanted[1])
	var cell := _cell_of(wanted[0])
	var made: Dictionary = ClassDB.class_call_static("TrameSim", "compose", cell, choices)
	var recipes: Array[PackedByteArray] = [made.get("recipe", PackedByteArray())]
	for k in 24:
		recipes.append(CreatureBody.sample(k))
	for recipe in recipes:
		var body := CreatureBody.new()
		if recipe.is_empty() or not body.load(recipe):
			continue
		if body.capabilities()["senses"]["diet"] == OMNIVORE:
			return recipe
	return PackedByteArray()


## Une cellule qui mène à cette lignée, comme dans `open_jaws_proof.gd`.
func _cell_of(family: int) -> PackedByteArray:
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	bridge.start_game({})
	var start: PackedByteArray = bridge.lineage()["recipe"]
	var kind: int = [0, 2, 3][family]
	for size: int in [110, 100, 90, 80, 70]:
		for other: int in [20, 28, 36]:
			var cell := CellRecipe.unpack(start)
			for item: Dictionary in cell["organelles"]:
				item["size"] = size if item["kind"] == kind else other
			var made := CellRecipe.pack(cell["rim"], cell["organelles"])
			if CreatureBody.heir_family(made) == family:
				return made
	return start


## La plus lourde de celles que nos dents tuent et qui ne cherchent pas le combat.
func _prey(sim: RefCounted, mass: float) -> int:
	var found := -1
	var best := 0.0
	for k: int in sim.call("species_count"):
		var entry: Dictionary = sim.call("body", k)
		if entry.is_empty() or entry["gap"] > -1:
			continue
		var share: float = entry["mass_g"] / 1000.0 / mass
		if entry.get("temperament", 0) != 0:
			share *= 0.01
		if share > best:
			best = share
			found = k
	return found


func _new_life() -> void:
	super()
	var door: Variant = load("res://world/open_world.gd")
	var body := Marshalls.raw_to_base64(_eater)
	var life := {"age": door.AGE, "version": door.SAVE_VERSION, "lineage": 0, "temper": 1}
	life.merge({"seed": str(_options.get("seed", "1")), "site": str(_options.get("site", SITE))})
	life.merge({"cell": "", "born": body, "body": body, "trame": {}})
	door.book(RECORD).write(life)


## Tenue sur place tant qu'elle vit ; morte, plus rien ne la mène.
func _command(orders: Array[Dictionary]) -> void:
	for order in orders:
		var posture: int = order.get("posture", 0)
		if _orders.has(order["id"]) and posture < DOWN:
			order.merge(_orders[order["id"]], true)
			order["strikes"] = false


func _on_bitten(outcome: int, _species: int, id: int) -> void:
	_outcome = outcome
	if outcome == KILLED:
		_orders.erase(id)


## Le temps passe sans image, jusqu'à la faim : on verra le ventre remonter.
func _starve(world: Node3D) -> void:
	var life: Node3D = world._life
	var hour := float(_options.get("hour", "0.6"))
	for i in 6000:
		# Il fait toujours jour, et l'on s'arrête avant d'avoir froid ou soif.
		if i % 20 == 0:
			life._sim.call("force_hour", hour)
		if life.now["hunger"] < HUNGRY or minf(life.now["heat"], life.now["thirst"]) < 0.35:
			break
		life.now = life._sim.call("tick", life._senses(), 0.3)
		life._sim.call("events")
	print(
		(
			"BITE SHOTS: hunger %.2f, thirst %.2f, heat %.2f"
			% [life.now["hunger"], life.now["thirst"], life.now["heat"]]
		)
	)


# --- Le déroulé ---


func _kills(world: Node3D, id: int, body: Node3D) -> bool:
	var herds: Node3D = world._herds
	var near := await _reach(world, body, func() -> bool: return herds.nearest_ahead(0.25) >= 0)
	if not _able_to("a bite", near, "the prey is never ahead"):
		return false
	# Le temps que la caméra montre les deux corps.
	await _play_on(world, 1.2)
	_check("« Mordre » shows", world._life._hud._lesson == "bite")
	await _both(world, "1-invite-mordre")
	var jaws: RefCounted = world._life._bite.jaws
	var hurt := false
	for i in BITES:
		if herds.nearest_ahead(0.25) < 0:
			await _reach(world, body, func() -> bool: return herds.nearest_ahead(0.25) >= 0)
			await _play_on(world, 0.8)
		_outcome = -1
		_down("creature_bite")
		if i == 0:
			await _until(func() -> bool: return jaws.is_biting() and jaws._time >= 0.09, 3.0)
			await _both(world, "2-gueule-ouverte")
		await _until(func() -> bool: return _outcome >= 0, 3.0)
		_let_go()
		print("BITE SHOTS: bite %d, outcome %d" % [i + 1, _outcome])
		if _outcome == WOUNDED and not hurt:
			hurt = true
			await _both(world, "3-blessee")
		if _outcome == KILLED:
			break
		await _play_on(world, 1.0)
	if not _able_to("the meal", _outcome == KILLED, "the prey lives after %d bites" % BITES):
		return false
	var lies := func() -> bool:
		var dead: Node3D = herds.lying_body(id)
		return dead != null and dead.is_settled()
	await _until(lies, 20.0)
	_check("it lies where it fell", lies.call())
	await _both(world, "4-tombee")
	return lies.call()


func _eats(world: Node3D, id: int) -> void:
	var herds: Node3D = world._herds
	var life: Node3D = world._life
	var dead: Node3D = herds.lying_body(id)
	var ready := func() -> bool: return life.offered() == 1
	# Elle vient de se poser, et aucune image du jeu n'a passé depuis : il faut la laisser passer.
	await _play_on(world, 0.5)
	print("BITE SHOTS: « Manger » offered where it was killed: %s" % ready.call())
	if not ready.call():
		await _reach(world, dead, ready, true)
	if not _able_to("a mouthful", ready.call(), "« Manger » is never offered"):
		return
	_check("the view has kept the dead one", world._camera.bite_view._out > 0.5)
	await _shot("4-invite-manger")
	var hunger: float = life.now["hunger"]
	world.player.fed.connect(_say_step.bind(world.player))
	_down("creature_act")
	_follow_meal(world)
	var view: RefCounted = world._camera.bite_view
	await _until(func() -> bool: return view._in >= 1.0, 20.0)
	_check("the camera comes round to the jaws", view._in >= 1.0)
	await _both(world, "5-descend")
	var pulls := func() -> bool: return _pull_of(herds) > 1.6
	await _until(pulls, 40.0)
	_check("the skin resists", pulls.call())
	await _both(world, "5-tire")
	for n in range(1, MOUTHFULS + 1):
		var gives := func() -> bool: return _bites_on(herds, id) >= n
		await _until(gives, 40.0)
		_check("mouthful %d" % n, gives.call())
		if not gives.call():
			break
		# Une demi-seconde après que cela cède : le morceau pend.
		await _play_on(world, 0.5)
		await _both(world, "6-bouchee-%d" % n)
		if n == 1:
			var chews := func() -> bool: return world.player.jaws_chew()
			await _until(chews, 10.0)
			_check("it chews", chews.call())
			await _play_on(world, 0.3)
			await _both(world, "6-mache")
		print("BITE SHOTS: hunger %.2f" % life.now["hunger"])
	_check("the belly fills", life.now["hunger"] > hunger)
	if await _gripped(herds):
		_let_go()
		await _until(func() -> bool: return _pull_of(herds) < 0.0, 2.0)
		_check("the key released, the jaws let go", _pull_of(herds) < 0.0)
		await _both(world, "7-relache")
	_let_go()
	await _play_on(world, 2.0)
	_check("the camera has left the jaws", view._in <= 0.0)
	await _shot("7-revenue")
	await _steps_aside(world)
	_stand_back(world, dead)
	await _play_on(world, 1.0)
	await _around(world, dead)


## Un pas de côté, plus long que ce que la vue met à croire une bête partie.
func _steps_aside(world: Node3D) -> void:
	var view: RefCounted = world._camera.bite_view
	_down("swim_left")
	await _play_on(world, 0.25)
	_let_go()
	await _play_on(world, 1.2)
	_check("and keeps it after a step aside", view._out > 0.5)


## Les morceaux partis de cette carcasse ; des dents marquées n'en sont pas.
func _bites_on(herds: Node3D, id: int) -> int:
	var bites: Array = herds.carcass(id).get("bites", [])
	var gone := 0
	for bite: Dictionary in bites:
		gone += int(bite.get("deep_mm", 0) > 0)
	return gone


## Le mangeur s'écarte : il bouchait la vue de la carcasse.
func _stand_back(world: Node3D, dead: Node3D) -> void:
	var laid: Dictionary = dead.lying_frame()
	var player: Node3D = world.player
	var away: Vector2 = player.motor.position - dead.motor.position
	if away.length() < 0.01:
		away = Vector2.RIGHT
	var far: float = maxf(4.0, (laid["front"] + laid["back"]) * 4.0)
	player.move_to(dead.motor.position + away.normalized() * far, player.motor.heading)
	world._camera.snap()


## Un raté dit de combien, en hauteurs de hanche, et où est la bouche par rapport à la place visée.
func _say_step(step: StringName, at: Vector3, player: Node3D) -> void:
	var line := "BITE SHOTS:   %s" % step
	if step == &"miss" and player._feeding != null:
		var hip: float = player.plan.hip_height
		var mouth: Vector3 = player.rig.mouth_at
		var off := (at - mouth) * Basis(Vector3.UP, player.motor.heading) / hip
		var by: float = player._feeding.lost_by / hip
		line += ": %s by %.3f hip (%.2f m), target from the mouth: " % [player._feeding.lost_at, by, hip]
		line += "%.3f aside, %.3f up, %.3f ahead" % [off.x, off.y, off.z]
	print(line)


## Une ligne par seconde de repas : où en sont la tête, la règle et le ventre.
func _follow_meal(world: Node3D) -> void:
	while _held.has("creature_act") and is_instance_valid(world):
		if not Input.is_action_pressed("creature_act"):
			# Une autre fenêtre a pris le focus : Godot relâche tout, et le repas s'arrêtait là.
			print("BITE SHOTS:   the key was lost to another window, held again")
			_send("creature_act", true)
		var flesh: RefCounted = world._life._flesh
		var meal: RefCounted = flesh._meal
		var now: Dictionary = world._life.now
		print(
			(
				"BITE SHOTS:   on %s barren %s failed %d, misses %d, free %s, offered %d/%d, near %s, pull %.1f, hunger %.2f"
				% [
					flesh._on,
					flesh._barren,
					flesh._failed,
					meal._misses,
					world.player.jaws_free(),
					now.get("target", 0),
					now.get("meal", -1),
					flesh._near.get("id", -1),
					_pull_of(world._herds),
					now["hunger"],
				]
			)
		)
		_say_steps(world)
		await _play_on(world, 1.0)


## Le corps cherche sa place : ce qui lui reste, le pas qu'il tente, et ce qui le retient.
func _say_steps(world: Node3D) -> void:
	var player: Node3D = world.player
	if player._feeding == null or not player._feeding.placing():
		return
	var bodies: RefCounted = world._herds._bodies
	var hip: float = player.plan.hip_height
	var left: Vector2 = (player._feed_place - player.motor.position) / hip
	var frame: RefCounted = bodies._frame_of(player)
	print(
		(
			"BITE SHOTS:     left %.3f hip, flow %.3f m/s, asks to be led %s, held back %.2f, deep %.3f m, crossing %d, front %.2f hip"
			% [
				left.length(),
				player._feed_flow.length(),
				player._feed_left != Vector2.ZERO,
				bodies.against.length(),
				bodies.depth,
				bodies.crossing,
				frame.front / hip,
			]
		)
	)


func _gripped(herds: Node3D) -> bool:
	await _until(func() -> bool: return _pull_of(herds) > 0.5, 40.0)
	return _pull_of(herds) > 0.5


## Où en est la prise du joueur, en à-coups ; -1 sans elle.
func _pull_of(herds: Node3D) -> float:
	for row: Dictionary in herds._sim.call("grips"):
		if row["eater"] == 4294967295:
			return row["tug"] + row["pull_pm"] / 1000.0
	return -1.0


## Marche vers ce corps jusqu'à ce que ce soit bon. `by_hand` : la vue tourne comme sous la main ;
## sinon elle repart de derrière le joueur à chaque image (`shore_camera.gd`, `face`).
func _reach(world: Node3D, body: Node3D, done: Callable, by_hand := false) -> bool:
	var since: float = world._time
	_down("swim_up")
	while not done.call() and world._time - since < 15.0:
		if by_hand:
			var to: Vector2 = body.motor.position - world.player.motor.position
			world._camera.yaw = atan2(to.x, to.y) + PI
		else:
			_aim(world, body)
		await process_frame
	_let_go()
	if not done.call():
		var me: RefCounted = world.player.motor
		print(
			(
				"BITE SHOTS: stuck %.2f m from it, pace %.2f, wish %s, lying %s, busy %s"
				% [
					me.position.distance_to(body.motor.position),
					me.speed,
					world.player.wish,
					world._life.is_lying(),
					not world._life.acting(),
				]
			)
		)
		await _shot("x-bloque")
	return done.call()


## En temps du jeu : une image qui s'écrit ne compte pas.
func _play_on(world: Node3D, seconds: float) -> void:
	var since: float = world._time
	await _until(func() -> bool: return world._time - since >= seconds, seconds * 20.0)


# --- Les images ---


## La vue du jeu, puis la gueule de côté, le monde arrêté entre les deux.
func _both(world: Node3D, title: String) -> void:
	world.set_paused(true)
	await _shot(title)
	var view: RefCounted = world._camera.bite_view
	print("BITE SHOTS: %s: meal view %.2f, shoulder %.2f" % [title, view._in, view._out])
	var player: Node3D = world.player
	var skull: int = player.plan.head
	var long: float = player.plan.bones[skull].length() + player._skin.mouth_shape().z
	var ahead: Vector2 = player.motor.forward()
	var side := Vector3(-ahead.y, 0.0, ahead.x)
	var way := (side * 0.85 + Vector3.UP * 0.4 + Vector3(ahead.x, 0.0, ahead.y) * 0.25).normalized()
	var mouth: Vector3 = player.rig.mouth_at
	await _look_from(world, mouth + way * maxf(long * 4.2, 1.0), mouth, title + "-gueule")
	world.set_paused(false)


## Ce qui reste de la morte, d'un flanc puis de l'autre.
func _around(world: Node3D, dead: Node3D) -> void:
	world.set_paused(true)
	var laid: Dictionary = dead.lying_frame()
	var long: float = laid["front"] + laid["back"]
	var middle: Vector2 = dead.motor.position
	var ahead: Vector2 = dead.motor.forward()
	var low: float = world.land.ground.height(middle.x, middle.y)
	var at := Vector3(middle.x, low + laid["tall"] * 0.5, middle.y)
	for turn: float in [90.0, -90.0]:
		var out := ahead.rotated(deg_to_rad(turn)) * maxf(long * 1.3, 0.8)
		# D'assez haut pour voir la plaie sur le dessus.
		var from := at + Vector3(out.x, maxf(long * 1.1, 0.7), out.y)
		await _look_from(world, from, at, "8-carcasse%+.0f" % turn)
	world.set_paused(false)


func _look_from(world: Node3D, from: Vector3, at: Vector3, title: String) -> void:
	var usual := root.get_camera_3d()
	_eye = Camera3D.new()
	_eye.process_mode = Node.PROCESS_MODE_ALWAYS
	_eye.fov = 38.0
	_eye.near = 0.03
	_eye.far = usual.far
	_eye.attributes = usual.attributes
	_eye.environment = usual.environment
	_eye.cull_mask = usual.cull_mask
	world.add_child(_eye)
	var low: float = world.land.ground.height(from.x, from.z)
	_eye.global_position = Vector3(from.x, maxf(from.y, low + 0.15), from.z)
	_eye.look_at(at)
	_eye.make_current()
	for i in SETTLE:
		await process_frame
	await _shot(title)
	usual.make_current()
	_eye.queue_free()


func _check(what: String, good: bool) -> void:
	print("BITE SHOTS: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
