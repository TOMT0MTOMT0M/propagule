extends "res://world/open_pause_proof.gd"
## Preuve de la pause sans fenêtre : la vraie règle (`WildSim`, sur la vraie carte), le vrai corps,
## sa bouche, le menu et la sauvegarde du jeu, sur un sol plat d'essai ; ni décor, ni bêtes, ni
## image. Ce qui se voit, les bêtes et les sons sont à `open_pause_proof.gd`, dans une fenêtre.
##
##   godot --headless --path godot --script res://world/open_pause_bare_proof.gd -- --out=<dossier>
##
## `APPDATA` doit être un dossier d'essai. Rend `PAUSE BARE: PASS`.

const Light := preload("res://world/open_light.gd")
const World := preload("res://world/open_world.gd")
const Lands := preload("res://world/open_land.gd")
const Grade := preload("res://landscape/grade.gd")
const Sounds := preload("res://audio/ambience/open_world_sound.gd")
const Eye := preload("res://world/open_camera.gd")
const Forge := preload("res://world/planet_change_proof.gd")
const LifeCards := preload("res://game/life_cards.gd")
## Événements de la vie : bu, mordu.
const WATER := 1
const BITTEN := 5
## Durée réelle d'une pause (s) : la faim, la soif et l'heure y bougeraient de bien plus que rien.
const HELD := 2.0
const ELSEWHERE := Vector2i(1_000_000, 2_000_000)
const KEPT := "Partie gardée."
const RETRY := "Réessayer de garder"
## Ces contrôles se suivent dans un même monde ; les autres ont chacun le leur, `_cross` en dernier :
## le jeu s'y ferme.
const TOGETHER: Array[StringName] = [
	&"_walk",
	&"_pad_and_words",
	&"_new_keys",
	&"_echoes",
	&"_unplugged",
	&"_lost_window",
	&"_wound",
	&"_fly",
	&"_swim",
	&"_drink",
	&"_sleep",
	&"_menu_alone",
	&"_no_disk",
	&"_dawn",
	&"_leave",
]
const ALONE: Array[StringName] = [
	&"_away", &"_dead", &"_lost_journey", &"_astray", &"_lost_den", &"_leave_unkept", &"_cross"
]

## Les contrôles demandés qui n'ont pas encore tourné : au verdict, il n'en reste aucun.
var _waiting: Array[StringName] = []
## Combien étaient demandés : le verdict dit toujours combien ont tourné sur combien.
var _asked := 0


## Un sol plat, à la hauteur de la carte sous le corps ; `deep` : l'eau qui le couvre (m).
class Flat:
	extends "res://world/open_ground.gd"

	var level := 0.0
	var deep := 0.0

	func height(_x: float, _z: float) -> float:
		return level - deep

	func normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP

	func bind(_matter: ShaderMaterial) -> void:
		pass

	func _under(_x: float, _z: float) -> Array:
		return [true]


class Water:
	extends "res://world/open_lakes.gd"

	func _init(ground: Flat) -> void:
		super(ground, [] as Array[ShaderMaterial], Node3D.new())

	func level_at(_at: Vector2) -> float:
		return _ground.level if _ground.deep > 0.0 else -INF


class Land:
	extends Lands

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass

	func _exit_tree() -> void:
		pass


class Trail:
	extends Node

	func ripple(_at: Vector2, _size: float, _push: float) -> void:
		pass


class Walker:
	extends Node3D
	var camera := Camera3D.new()


## Le monde, sans ce qui se dessine : même vie, même menu, mêmes commandes, même sauvegarde.
class Bare:
	extends World

	signal never

	var flat := Flat.new()
	## Images vécues, et ce que le corps a reçu à la dernière.
	var lived := 0
	var home := Vector2i.ZERO
	## Sans écran, le moteur croit toujours tenir la main : c'est ici qu'on la lui retire.
	var left := false
	## Le sol du prochain voyage ne viendra jamais.
	var stuck := false
	## Le vrai réveil (`_wake`), arrêté au premier sol demandé : où il allait poser le corps (m).
	var waking := false
	var woke := Vector2.INF
	var toward := 0.0

	func _is_left() -> bool:
		return left

	func _ready() -> void:
		Controls.ensure()
		get_tree().auto_accept_quit = false
		options = {"record": RECORD, "menu": ""}
		_open_record(RECORD)
		_seed = int(_record["seed"])
		_site = str(_record["site"])
		_grow_player()

	## `woken` : la vie du fichier, à la place que le réveil lui donne ; sinon une neuve.
	func build_world(woken := false) -> void:
		flat.source = ClassDB.instantiate("WorldGround")
		flat.source.call("configure", _seed)
		while not flat.source.call("is_ready"):
			await get_tree().process_frame
		home = flat.source.call("home_mm", _site)
		land = Land.new()
		land.ground = flat
		land.walker = Walker.new()
		land.trail = Trail.new()
		land._grade = Grade.new()
		land._optics = Lands.Optics.new()
		land.add_child(land._grade)
		land._cover = Node3D.new()
		land._remains = Lands.Nothing.new()
		land.river = land._remains
		land._solids = [null, null]
		land._environment = Environment.new()
		land._sun = DirectionalLight3D.new()
		land.weather = Lands.WeatherHook.new()
		for part: Node in [flat, land.walker, land.trail]:
			land.add_child(part)
		land.walker.add_child(land.walker.camera)
		add_child(land)
		var at := Vector2(home) / 1000.0
		if woken:
			wake_from(_record)
			at = woke
		_lakes = Water.new(flat)
		_put(at)
		var slab := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = WorldBoundaryShape3D.new()
		shape.shape.plane = Plane(Vector3.UP, flat.level)
		slab.add_child(shape)
		slab.collision_layer = 0xFFFFFFFF
		land.add_child(slab)
		while not player.is_grown():
			await get_tree().process_frame
		for i in 3:
			await get_tree().physics_frame
		add_child(player)
		player.setup(at - Vector2(flat.anchor) * STEP, 0.0)
		_camera = Eye.new(land, _den)
		_camera.fit(player)
		_camera.face(0.0)
		_light = Light.new(land)
		_sound = Sounds.new()
		add_child(_sound)
		_sound.setup(null, _seed)
		add_child(_moves)
		add_child(_herds)
		add_child(_life)
		_open_country(_record if woken else {})
		await _life.open(self, home, str(_record.get("life", "")) if woken else "")
		is_open = true
		_add_pause()

	## Rien à poser autour : le sol d'essai est partout.
	func _lay_around(local: Vector2, heading: float) -> void:
		if waking:
			woke = local + Vector2(flat.anchor) * STEP
			toward = heading
			await never
		while stuck:
			await get_tree().process_frame

	func wake_from(saved: Dictionary) -> void:
		waking = true
		_wake(saved)
		waking = false

	## Le sol plat prend la hauteur de la carte à la naissance, et la garde.
	func _put(at: Vector2) -> void:
		flat.anchor = Vector2i((at / STEP).round())
		flat.level = flat.source.call("height_mm", home.x, home.y) / 1000.0

	func _process(delta: float) -> void:
		if not is_open:
			super(delta)
			return
		lived += 1
		var step := minf(delta, 1.0 / 25.0)
		_time += step
		_drive(step)
		_life.drive(step)
		_wade()
		_moves.meet_ground(step)
		player.advance(step)
		_life.follow(step)
		_moves.follow(step)
		_since_save += delta

	func _exit_tree() -> void:
		get_tree().paused = false
		_write()


func _run() -> void:
	# Sans fenêtre, 64 points de côté : les menus ne s'y rangent pas.
	root.size = Vector2i(1920, 1080)
	# `--only=_echoes`, ou plusieurs avec des virgules : seulement ces contrôles.
	var only := str(_options.get("only", "")).split(",", false)
	for step in only:
		_check("%s is one of these checks" % step, StringName(step) in TOGETHER + ALONE)
	for step: StringName in TOGETHER + ALONE:
		if only.is_empty() or String(step) in only:
			_waiting.append(step)
	_asked = _waiting.size()
	var world: Bare = null
	for step: StringName in _waiting.duplicate():
		if world == null or step in ALONE:
			world = await _open(step == &"_away")
			if world == null:
				return
			await _wait(1.0)
		_waiting.erase(step)
		await call(step, world)
		if _said:
			return
	_verdict()
	quit()


## Une vie neuve dans un monde neuf, à la place de ce qui était là. `watched` : devant un joueur ;
## `kept` : la vie du fichier, au lieu d'une neuve.
func _open(watched := false, kept := false) -> Bare:
	_let_go()
	if current_scene != null:
		current_scene.free()
	if not kept:
		_new_life(CreatureBody.sample(3))
	var world := Bare.new()
	world.watched = watched
	world.left = watched
	root.add_child(world)
	current_scene = world
	await world.build_world(kept)
	if _ready_for_life(world):
		return world
	_verdict()
	quit()
	return null


func _verdict() -> void:
	_said = true
	for step in _waiting:
		_check("%s was tried" % step, false)
	var all := TOGETHER.size() + ALONE.size()
	var played := "%d played of %d asked, %d in all" % [_asked - _waiting.size(), _asked, all]
	print("PAUSE BARE: %s (%s)" % ["PASS" if _bad.is_empty() else "FAIL", played])
	if not _bad.is_empty():
		print("PAUSE BARE: failed: " + ", ".join(_bad))


## Tout ce que la règle, le corps et le monde tiennent.
func _state(world: Bare) -> Dictionary:
	var able := _motor()
	return {
		"rule": world._life._sim.call("state"),
		"life": world._life.saved(),
		# L'heure et les plantes : une qui repousse en pause se verrait ici.
		"country": world.country.call("save"),
		"clock": world._life._time,
		"timer": world._since_save,
		"frames": world.lived,
		"body": [able.position, able.height, able.speed, able.rise, able.heading],
		"air": [able.breath, able.lungs, able.air],
		"heard": world._life.heard.duplicate(),
	}


## Une pause entière par Échap. `meanwhile` : ce que la main fait pendant. Rend l'état d'avant.
func _hold(world: Bare, what: String, meanwhile := Callable()) -> Dictionary:
	await _press(KEY_ESCAPE)
	var opened: bool = world.in_menu and world.paused and paused and world._pause.screen == &"pause"
	if not _able_to("a pause %s" % what, opened, "Escape did not open it"):
		return {}
	var before := _state(world)
	_check("%s: nothing else runs %s" % [what, _awake(world)], _awake(world).is_empty())
	_check("%s: the opening keeps the life" % what, _place_kept() == world.place_mm())
	if meanwhile.is_valid():
		meanwhile.call()
	await _wait(HELD)
	var after := _state(world)
	for key: String in before:
		_check("%s: %s stands still" % [what, key], before[key] == after[key])
	await _press(KEY_ESCAPE)
	_check("%s: Escape goes back" % what, not world.in_menu and not world.paused and not paused)
	await _wait(0.3)
	after = _state(world)
	# La main a tenu Échap 0,12 s de plus : une seconde couvre toute la reprise, jamais la pause.
	var lived: float = after["clock"] - before["clock"]
	_check("%s: %.2f s lived since" % [what, lived], lived > 0.0 and lived < 1.0)
	for key: String in ["hour", "hunger", "thirst", "heat"]:
		var gap := absf(float(after["rule"][key]) - float(before["rule"][key]))
		_check("%s: %s goes on (%.4f)" % [what, key, gap], gap < 0.02)
	_check("%s: nothing happened by itself" % what, before["heard"] == after["heard"])
	_check("%s: alive" % what, not after["rule"]["over"])
	return before


func _walk(world: Bare) -> void:
	var before := _state(world)
	_down("swim_up")
	await _wait(1.0)
	var after := _state(world)
	var stuck := before.keys().filter(func(key: String) -> bool: return before[key] == after[key])
	for quiet: String in ["heard", "air"]:
		stuck.erase(quiet)
	_check("without a pause, all of it moves (still: %s)" % [stuck], stuck.is_empty())
	await _hold(world, "walking", _let_go)
	_check("walking: the key let go stops it", world.player.wish == Vector2.ZERO)


## La manette, les mots des menus, et ce qu'ils ne proposent pas.
func _pad_and_words(world: Bare) -> void:
	await _pad(JOY_BUTTON_B)
	_check("B does not pause the game", not world.in_menu)
	await _pad(JOY_BUTTON_START)
	_check("Start pauses", world.in_menu and paused)
	await _pad(JOY_BUTTON_START)
	_check("Start goes back", not world.in_menu and not paused)
	await _pad(JOY_BUTTON_START)
	await _pad(JOY_BUTTON_B)
	_check("B closes the menu", not world.in_menu and not paused)
	_check("and does nothing to the body", not _motor().flying and _motor().air == 0)
	await _press(KEY_ESCAPE)
	for words: String in ["Reprendre", "Options", "Menu principal", "Quitter"]:
		_check("'%s' is there" % words, _button_shows(words))
	_check("'Sortir de l'eau' is not", not _button_shows("Sortir de l'eau"))
	await _choose("Options")
	_check("the options open, the world waits", world._pause.screen == &"options" and paused)
	# Aussitôt la page ouverte, pendant que l'autre s'efface : les flèches y restent.
	await _choose("Commandes")
	await _choose("En jeu")
	_check("the flight setting is there", _label_shows("En vol, pousser en avant fait piquer"))
	_check("the pointer of the cell is not", not _label_shows("Pointeur, en cellule"))
	await _press(KEY_ESCAPE)
	await _choose("Touches")
	_check("the keys of the body", _label_shows("Bondir, voler, remonter"))
	_check("not the call, which nothing hears", not _label_shows("Crier"))
	_check("not the keys of the cell", not _button_shows("Dans l’eau"))
	await _choose("Dans le monde")
	_check("nor once the tab is pressed", not _label_shows("Crier") and _label_shows("Courir"))
	await _press(KEY_ESCAPE)
	await _press(KEY_ESCAPE)
	await _press(KEY_ESCAPE)
	_check("three times Escape: back to the world", not world.in_menu and not paused)
	var call := InputMap.action_get_events("creature_call")
	_check("the call keeps its key for the old shore", call.size() == 2)


## La touche qui ferme le menu ne commande pas le corps, même gardée enfoncée.
func _new_keys(world: Bare) -> void:
	await _press(KEY_ESCAPE)
	for action: String in ["creature_crouch", "creature_act", "swim_down"]:
		_down(action)
	await _wait(0.1)
	await _press(KEY_ESCAPE)
	await _wait(0.2)
	var asleep := ["creature_crouch", "creature_act", "swim_down"].all(
		func(action: String) -> bool: return not Input.is_action_pressed(action)
	)
	_check("keys pressed in the menu do nothing after", asleep and not world.in_menu)
	_check("the body stands", world.player.wish == Vector2.ZERO and not world.player.brake)
	_let_go()
	await _wait(0.1)
	_down("creature_crouch")
	await _wait(0.1)
	_check("pressed again, they answer", world.player.brake)
	_let_go()
	# Espace et A valident « Reprendre » : ce sont aussi les touches du bond.
	for way: String in ["Space", "A"]:
		await _press(KEY_ESCAPE)
		if way == "A":
			await _pad(JOY_BUTTON_A)
		else:
			await _press(KEY_SPACE)
		await _wait(0.2)
		_check("%s on 'Reprendre' goes back" % way, not world.in_menu)
		_check("without a leap", _motor().air == 0)


## Ce que le système répète pour une touche tenue, et ce qu'un stick ou une gâchette envoie dès
## qu'il tremble, ne rendent pas la main : il faut les relâcher.
func _echoes(world: Bare) -> void:
	await _press(KEY_ESCAPE)
	_down("swim_up")
	await _wait(0.1)
	await _press(KEY_ESCAPE)
	for i in 5:
		_repeat("swim_up")
		await process_frame
		await process_frame
	_check("a key that repeats stays mute", world.player.wish == Vector2.ZERO)
	_let_go()
	await _wait(0.1)
	_down("swim_up")
	await _wait(0.1)
	_check("released then pressed, it answers", world.player.wish != Vector2.ZERO)
	_let_go()
	await _wait(0.1)
	await _press(KEY_ESCAPE)
	_push(JOY_AXIS_LEFT_X, -0.9)
	_push(JOY_AXIS_TRIGGER_LEFT, 0.9)
	await _wait(0.1)
	await _press(KEY_ESCAPE)
	var still := true
	for i in 6:
		_push(JOY_AXIS_LEFT_X, -0.9 + 0.02 * (i % 2))
		_push(JOY_AXIS_LEFT_Y, 0.3 * (i % 2))
		_push(JOY_AXIS_TRIGGER_LEFT, 0.9 - 0.02 * (i % 2))
		await process_frame
		await process_frame
		still = still and world.player.wish == Vector2.ZERO and not world.player.brake
	_check("a stick and a trigger that tremble stay mute", still)
	_center()
	await _wait(0.1)
	_push(JOY_AXIS_LEFT_X, -0.9)
	_push(JOY_AXIS_TRIGGER_LEFT, 0.9)
	await _wait(0.1)
	var both: bool = world.player.wish != Vector2.ZERO and world.player.brake
	_check("released then pushed, they answer", both)
	_center()
	await _wait(0.1)


func _unplugged(world: Bare) -> void:
	_push(JOY_AXIS_LEFT_X, -0.9)
	await _wait(0.2)
	_check("the stick leads the body", world.player.wish != Vector2.ZERO)
	Input.joy_connection_changed.emit(0, false)
	_check("the pad is gone: the pause", world.in_menu and world.paused and paused)
	_check("its stick is let go", not Input.is_action_pressed("swim_left"))
	await _press(KEY_ESCAPE)
	await _wait(0.1)
	_check("and nothing leads the body after", world.player.wish == Vector2.ZERO)
	_center()
	await _wait(0.1)


func _lost_window(world: Bare) -> void:
	_check("nobody watches a proof", not world.watched)
	world.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check("so another window does not pause it", not world.in_menu)
	world.watched = true
	world.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check("a player's window lost: the pause", world.in_menu and world.paused and paused)
	world.watched = false
	await _press(KEY_ESCAPE)
	_check("Escape goes back", not world.in_menu and not paused)


## Alt+Tab pendant l'attente ou un voyage, quand rien n'écoute la fenêtre.
func _away(world: Bare) -> void:
	_check("lost during the wait: the world opens on the pause", world.in_menu and paused)
	var before := _state(world)
	await _wait(0.5)
	_check("and nothing is lived before it is closed", before == _state(world))
	await _press(KEY_ESCAPE)
	_check("Escape begins", not world.in_menu and not paused)
	var here := Vector2(world.place_mm()) / 1000.0
	await world.travel(here, 0.0)
	await process_frame
	_check("lost during a journey: the pause", world.in_menu and world.paused and paused)
	await _press(KEY_ESCAPE)
	for case: Array in [[false, true, "nobody watches"], [true, false, "the player is there"]]:
		world.watched = case[0]
		world.left = case[1]
		await world.travel(here, 0.0)
		await process_frame
		_check("%s: no pause after a journey" % case[2], not world.in_menu and not paused)
	world.watched = false
	if not await _kill(world):
		return
	world.watched = true
	world.left = true
	# Le voile n'écoute qu'un peu après la chute.
	await _wait(2.5)
	_down("creature_act")
	await _until(func() -> bool: return not world._life.now["over"], 60.0)
	_let_go()
	await process_frame
	await process_frame
	_check("lost while it rises: the pause", world.in_menu and world.paused and paused)
	world.watched = false


## Tue ce corps ; faux s'il n'a pas pu l'être.
func _kill(world: Bare) -> bool:
	var life: Node3D = world._life
	# Au gîte, aucun coup ne porte ; la première mort est rattrapée, puis trente secondes de répit.
	_to(world, Vector2(life._sim.call("den")) / 1000.0 + Vector2(40.0, 0.0), 0.0)
	await _wait(0.5)
	DirAccess.remove_absolute(RECORD)
	for i in 120:
		if life.now["over"]:
			break
		life._on_struck(0, 0)
		await _wait(1.0)
	return _able_to("the menu while dead", life.now["over"], "it did not die")


func _repeat(action: String) -> void:
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			var event: InputEventKey = bound.duplicate()
			event.pressed = true
			event.echo = true
			Input.parse_input_event(event)
			return


func _push(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


func _center() -> void:
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_TRIGGER_LEFT]:
		_push(axis, 0.0)


## Un coup, puis la pause aussitôt : il ne compte qu'une fois.
func _wound(world: Bare) -> void:
	var life: Node3D = world._life
	life._on_struck(0, 0)
	await _until(func() -> bool: return life.heard.has(BITTEN), 2.0)
	await _hold(world, "after a blow")
	_check("the blow is felt once", life.heard.get(BITTEN, 0) == 1 and _harm(world) == 0)
	life._sim.call("refill")


func _fly(world: Bare) -> void:
	_down("swim_up")
	_down("creature_run")
	await _wait(1.0)
	_down("creature_jump")
	await _until(func() -> bool: return _motor().flying and _motor().altitude > 4.0, 15.0)
	if _able_to("a pause in flight", _motor().flying, "it did not take off"):
		var height: float = _motor().height
		await _hold(world, "flying", _let_go)
		var drop := height - float(_motor().height)
		_check("it does not fall for the pause (%.2f m)" % drop, absf(drop) < 5.0)
	_let_go()
	await _until(func() -> bool: return _motor().air == 0, 40.0)
	_check("it lands", _motor().air == 0)
	world._life._sim.call("refill")
	await _wait(0.5)


func _swim(world: Bare) -> void:
	world.flat.deep = 6.0
	_motor().height = world.flat.level
	await _wait(1.5)
	_down("creature_crouch")
	await _until(func() -> bool: return _motor().under, 10.0)
	if _able_to("a pause under water", _motor().under, "it did not dive"):
		await _wait(0.5)
		await _hold(world, "under water")
	_let_go()
	await _wait(1.0)
	await _until(func() -> bool: return not _motor().under, 20.0)
	await _hold(world, "swimming")


## Au bord de l'eau douce que la règle connaît.
func _drink(world: Bare) -> void:
	var life: Node3D = world._life
	await _until(func() -> bool: return is_finite(life._water_gap), 20.0)
	if not _able_to("a pause drinking", is_finite(life._water_gap), "no fresh water"):
		return
	_to(world, Vector2(life._water) / 1000.0, 0.3)
	await _wait(1.0)
	# Boire n'est proposé que sous 95 % d'eau.
	await _until(func() -> bool: return life.now["thirst"] < 0.94, 40.0)
	_down("creature_act")
	await _until(func() -> bool: return life.heard.get(WATER, 0) > 0, 10.0)
	var drinks: bool = life.heard.get(WATER, 0) > 0
	if _able_to("a pause drinking", drinks, "it did not drink"):
		await _hold(world, "drinking", _let_go)
		var thirst: float = life.now["thirst"]
		await _wait(1.0)
		_check("let go in the menu, it stops drinking", life.now["thirst"] <= thirst)
	_let_go()


func _sleep(world: Bare) -> void:
	var life: Node3D = world._life
	_to(world, Vector2(life._sim.call("den")) / 1000.0, 0.0)
	life._sim.call("force_hour", 2.1)
	await _wait(0.5)
	_down("creature_act")
	await _until(life.is_resting, 10.0)
	if not _able_to("a pause asleep", life.is_resting(), "it did not sleep"):
		return
	await _press(KEY_ESCAPE)
	var before := _state(world)
	_let_go()
	await _wait(HELD)
	_check("asleep: the night stands still", before == _state(world))
	await _press(KEY_ESCAPE)
	await _wait(0.5)
	_check("the menu does not wake it, key let go", life.is_resting() and not paused)
	_down("swim_up")
	await _wait(0.5)
	_check("a step does", not life.is_resting())
	_let_go()
	await _wait(0.3)


## « Le menu est ouvert » et « le monde attend » sont deux choses.
func _menu_alone(world: Bare) -> void:
	await _press(KEY_ESCAPE)
	world.set_paused(false)
	var before := world.lived
	await _wait(0.5)
	_check("a menu can stay open on a world that runs", world.in_menu and world.lived > before)
	world.set_paused(true)
	await _press(KEY_ESCAPE)
	_check("and closes as usual", not world.in_menu and not paused)


## Rien ne s'écrit, à l'ouverture puis en partant : le menu le dit, on réessaie au clavier et à la
## manette, et une écriture qui passe rend le menu de tous les jours.
func _no_disk(world: Bare) -> void:
	var menu: Control = world._pause._pause
	var file: RefCounted = world._file
	world._file = _open_world.book(NOWHERE)
	print("PAUSE: expecting 4 errors: OPEN WORLD: cannot write %s" % RECORD)
	await _press(KEY_ESCAPE)
	_check("the pause opens all the same", world.in_menu and paused)
	_check("and says why at once", _label_shows(LOST_WORDS))
	_check("just under the title", menu._note.get_index() == menu._resume.get_index() - 1)
	_unkept_menu("on opening")
	var before := _state(world)
	await _press(KEY_ENTER)
	_check("a failed retry stays in the menu", world.in_menu and paused and before == _state(world))
	_check("and is told anew", _label_shows(LOST_WORDS + " Essai 2."))
	_unkept_menu("after a retry")
	await _choose("Options")
	await _press(KEY_ESCAPE)
	_unkept_menu("back from the options")
	await _pad(JOY_BUTTON_A)
	_check("the pad retries too", _label_shows(LOST_WORDS + " Essai 3."))
	world._file = file
	DirAccess.remove_absolute(RECORD)
	await _pad(JOY_BUTTON_A)
	_check("a good retry writes the life", _place_kept() == world.place_mm())
	_usual_menu(world, "by the pad")
	await _press(KEY_ESCAPE)
	await _wait(0.3)
	_check("Escape goes back", not world.in_menu and not paused)
	_check("and the world does not say it is lost", not _label_shows(LOST_WORDS))
	await _press(KEY_ESCAPE)
	_check("open again, nothing is told", _button_shows("Quitter") and not _label_shows(KEPT))
	world._file = _open_world.book(NOWHERE)
	await _choose("Menu principal")
	menu.home.pressed.emit()
	menu.quit.pressed.emit()
	await process_frame
	_check("leaving is held back, a double click too", current_scene == world and paused)
	_check("the words are there", _label_shows(LOST_WORDS))
	_unkept_menu("on leaving")
	world._file = file
	print("PAUSE: no more errors expected")
	await _press(KEY_ENTER)
	_usual_menu(world, "by the keyboard")
	await _press(KEY_ESCAPE)


## L'aube écrit la vie et le dit ; si rien ne s'écrit, c'est cela que le joueur lit.
func _dawn(world: Bare) -> void:
	var life: Node3D = world._life
	var file: RefCounted = world._file
	life._hear({"type": 10, "detail": 2, "by": 0})
	_check("a dawn that is written says the day", life._queue[0].begins_with("Jour 2."))
	world._file = _open_world.book(NOWHERE)
	print("PAUSE: expecting 1 error: OPEN WORLD: cannot write %s" % RECORD)
	life._hear({"type": 10, "detail": 3, "by": 0})
	_check("a dawn that is not says so", life._queue == [_open_world.LOST])
	world._file = file
	life._hear({"type": 10, "detail": 4, "by": 0})
	_check("and no longer, once written", life._queue[0].begins_with("Jour 4."))


func _unkept_menu(when: String) -> void:
	var on := root.gui_get_focus_owner()
	_check("%s: the retry has the focus" % when, on is Button and _words(on) == RETRY)
	for words: String in ["Reprendre", "Menu principal, sans garder", "Quitter sans garder"]:
		_check("%s: '%s' is there" % [when, words], _button_shows(words))


func _usual_menu(world: Bare, how: String) -> void:
	_check("kept %s: still in the menu" % how, world.in_menu and paused and _label_shows(KEPT))
	var on := root.gui_get_focus_owner()
	_check("kept %s: the focus shows" % how, on is Button and _words(on) == "Reprendre")
	var usual := _button_shows("Menu principal") and _button_shows("Quitter")
	_check("kept %s: the usual buttons" % how, usual and not _button_shows(RETRY))


## « Menu principal, sans garder » part au premier appui, à la manette.
func _leave_unkept(world: Bare) -> void:
	world._file = _open_world.book(NOWHERE)
	print("PAUSE: expecting 3 errors: OPEN WORLD: cannot write %s" % RECORD)
	DirAccess.remove_absolute(RECORD)
	await _pad(JOY_BUTTON_START)
	_unkept_menu("before leaving")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var before := world.get_instance_id()
	await _pad(JOY_BUTTON_A)
	var gone := func() -> bool:
		return current_scene != null and current_scene.get_instance_id() != before
	await _until(gone, 60.0)
	_check("the first press leaves without keeping", gone.call() and not paused)
	_check("and nothing was written", not FileAccess.file_exists(RECORD))
	print("PAUSE: no more errors expected")


## La mort s'écrit, son voile reste, et le menu s'ouvre devant sans arrêter le monde.
func _dead(world: Bare) -> void:
	var life: Node3D = world._life
	if not await _kill(world):
		return
	_check("the death is written", _place_kept() == world.place_mm())
	await _press(KEY_ESCAPE)
	_check("while dead, Escape opens the menu", world.in_menu and world._pause.screen == &"pause")
	var lived := world.lived
	var far: float = world._camera.reach
	# La souris n'existe pas sans écran ; la molette passe par le même chemin que le clic.
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = Vector2(20.0, 1060.0)
	wheel.global_position = wheel.position
	wheel.pressed = true
	root.push_input(wheel)
	_check("the wheel beside the menu stays out of the world", world._camera.reach == far)
	await _wait(3.0)
	_check("and the world goes on", not world.paused and not paused and world.lived > lived)
	_down("creature_act")
	await _wait(0.2)
	_check("the veil does not hear the menu's keys", not life._rising and life.now["over"])
	await _press(KEY_ESCAPE)
	for i in 5:
		_repeat("creature_act")
		await process_frame
		await process_frame
	_check("nor a key held since", not life._rising and life._veil.visible)
	_let_go()
	await _pad(JOY_BUTTON_START)
	_check("Start opens it too", world.in_menu and not paused)
	var before := world.get_instance_id()
	await _choose("Menu principal")
	var gone := func() -> bool:
		return current_scene != null and current_scene.get_instance_id() != before
	await _until(gone, 60.0)
	_check("'Menu principal' leaves from there", gone.call())


## Le sol ne vient jamais au bout du voyage du relèvement : passé la limite, le menu revient et le
## dit ; la partie en est toujours à la mort, écrite avant de partir.
func _lost_journey(world: Bare) -> void:
	if not await _kill(world):
		return
	var before := FileAccess.get_file_as_bytes(RECORD)
	var death: String = _open_world.lineage_life(RECORD).get("life", "")
	world.stuck = true
	await _wait(2.5)
	_down("creature_act")
	await _until(func() -> bool: return not world.is_open, 10.0)
	_let_go()
	_check("the journey begins", not world.is_open and world._life._rising)
	_check("the rule has already revived it", world._life.saved() != death)
	await _wait(1.0)
	_check("it waits before the limit", current_scene == world)
	# Sans lignée connue, le jeu passerait le menu pour sa première ouverture.
	var memory := ConfigFile.new()
	memory.set_value("lineage", "last", "darter")
	memory.save("user://memory.cfg")
	print("PAUSE: expecting 1 errors: OPEN WORLD: still closed")
	# La limite, sans l'attendre.
	var script: GDScript = World
	world.set("_shut_for", float(script.get_script_constant_map().get("PATIENCE", 0.0)) - 0.5)
	var id := world.get_instance_id()
	var told := func() -> bool:
		var ui: Variant = current_scene.get("_ui") if current_scene != null else null
		return ui != null and current_scene.get_instance_id() != id and ui.screen == &"result"
	await _until(told, 60.0)
	print("PAUSE: no more errors expected")
	if not _able_to("a journey that never ends", told.call(), "the menu did not come back"):
		return
	_check("the menu says why", _label_shows(LifeCards.REFUSALS.get(&"late", "?")))
	_check("the game is where the death left it", FileAccess.get_file_as_bytes(RECORD) == before)
	var life: Dictionary = _open_world.lineage_life(RECORD)
	_check("and still reads", life.get("life", "") == death and not death.is_empty())


## Une place gardée : celles du monde se reprennent telles quelles, jusqu'au bord ; une qui n'est
## nulle part ramène au lieu de naissance, avec le reste de la vie.
func _astray(world: Bare) -> void:
	var turn := 64_512_000
	var deep := 32_256_000
	for case: Array in [
		["any place", {}],
		["the north edge", {"y_mm": 0.0}],
		["the south edge", {"y_mm": float(deep)}],
		["a step past the pole", {"y_mm": -20_000.0}],
		["twice round the world", {"x_mm": 2.0 * turn + 5.0}],
		["the other way round", {"x_mm": -3.0 * turn}],
		["whole numbers", {"x_mm": 7000, "y_mm": 9000}],
	]:
		var life := _somewhere(case[1])
		var there := Vector2(float(life["x_mm"]), float(life["y_mm"])) / 1000.0
		world._moved = 0
		world.wake_from(life)
		var same := world.woke.distance_to(there) < 0.1 and world.toward == 0.5
		_check("%s is kept" % case[0], same and world._moved == 0)
	for case: Array in [
		["a word", {"x_mm": "ailleurs"}],
		["nothing", {"y_mm": null}],
		["a list", {"x_mm": [1.0]}],
		["a yes", {"y_mm": true}],
		["not a number", {"x_mm": NAN}],
		["without end", {"y_mm": INF}],
		["far north", {"y_mm": -9.0e12}],
		["far south", {"y_mm": 2.0 * deep}],
		["far east", {"x_mm": 1.0e300}],
		["a heading in words", {"heading": "nord"}],
		["a heading of a thousand turns", {"heading": 6283.0}],
	]:
		var life := _somewhere(case[1])
		world._moved = 0
		world.woke = Vector2.INF
		world.wake_from(life)
		var born := Vector2(world.home) / 1000.0
		var home := world.woke.distance_to(born) < 0.1
		_check("%s: back to the birthplace" % case[0], home and world._moved == World.planet())
	_to(world, Vector2(world._life._sim.call("den")) / 1000.0 + Vector2(400.0, 0.0), 1.0)
	await _wait(3.0)
	world._moved = 0
	world._crowded = false
	_check("a life is written", world.write_now())
	var before: Dictionary = world._life._sim.call("state")
	# Il écrit en partant : la place s'abîme après.
	world.free()
	current_scene = null
	var told: Dictionary = _open_world.lineage_life(RECORD)
	told.merge({"x_mm": "ailleurs", "y_mm": -9.0e12}, true)
	var file: RefCounted = _open_world.book(RECORD)
	_check("then spoiled", file.write(World.OpenSave.parted(told)))
	var spoiled := FileAccess.get_file_as_bytes(RECORD)
	world = await _open(false, true)
	if world == null:
		return
	await _wait(1.0)
	var now: Dictionary = world._life._sim.call("state")
	var off := (Vector2(world.place_mm() - world.home) / 1000.0).length()
	_check("it lives at its birthplace (%.1f m off)" % off, off < 5.0)
	_check("and is told so", world._life.first_words == world._life.ASTRAY)
	_check("dry", before["wet"] and not now["wet"])
	for key: String in ["hunger", "thirst"]:
		var gap := absf(float(now[key]) - float(before[key]))
		_check("its %s is kept (%.4f)" % [key, gap], gap < 0.02 and float(now[key]) < 1.0)
	_check("the day too", int(told["day"]) == world._life._sim.call("day"))
	_check("the next writing is good", world.write_now() and _place_kept() == world.place_mm())
	var aside: bool = world._file._has_twin(spoiled, World.SaveFile.ASIDE)
	_check("the file before is kept beside", aside)


## Un gîte gardé au-delà du pôle, puis en pleine mer : la vie reprend où elle était, avec le gîte de sa
## naissance. Morte, elle l'apprend sous le voile, et c'est là qu'elle se relève.
func _lost_den(world: Bare) -> void:
	var born: Vector2i = world._life._sim.call("den")
	var north := Vector2i(born.x, -0x80000000)
	var sea := _open_sea(world, born)
	if not _able_to("a den at sea", sea != Vector2i.MAX, "no deep sea on this row"):
		return
	_to(world, Vector2(born) / 1000.0 + Vector2(400.0, 0.0), 1.0)
	await _wait(3.0)
	for case: Array in [["beyond the pole", north], ["out at sea", sea]]:
		world = await _with_den(world, case[0], case[1], born)
		if world == null:
			return
		_check("%s: it is told" % case[0], world._life.first_words == world._life.DEN_LOST)
	if not await _kill(world):
		return
	world = await _with_den(world, "once dead", north, born)
	if world == null:
		return
	var life: Node3D = world._life
	var veil: Control = life._veil
	var told: bool = veil._cause.is_visible_in_tree() and life.DEN_LOST in veil._cause.text
	_check("once dead: it is told under the veil", life.now["over"] and told)
	await _wait(2.5)
	_down("creature_act")
	await _until(func() -> bool: return world.is_open and not life.now["over"], 15.0)
	_let_go()
	var off := Vector2(world.place_mm() - born).length() / 1000.0
	_check("it rises at its birthplace (%.1f m off)" % off, not life.now["over"] and off < 5.0)


## Écrit la vie de `world`, y met `den`, et la rouvre : ce qui vaut pour tout gîte perdu. Le nouveau
## monde, ou rien s'il ne s'ouvre pas.
func _with_den(world: Bare, what: String, den: Vector2i, born: Vector2i) -> Bare:
	_check("%s: a life is written" % what, world.write_now())
	world.free()
	current_scene = null
	var told: Dictionary = _open_world.lineage_life(RECORD)
	var pairs: Array = Forge._fields(str(told["life"]))
	var head: int = pairs.pop_front()[1]
	for pair: Array in pairs:
		if pair[0] == Forge.KEYS["den"]:
			pair[1] = den.x
		elif pair[0] == Forge.KEYS["den"] + 1:
			pair[1] = den.y
	told["life"] = Forge._sealed(head, pairs)
	_check("%s: then spoiled" % what, _open_world.book(RECORD).write(World.OpenSave.parted(told)))
	var spoiled := FileAccess.get_file_as_bytes(RECORD)
	world = await _open(false, true)
	if world == null:
		return null
	await _wait(1.0)
	_check("%s: the den is the one of its birth" % what, world._life._sim.call("den") == born)
	var there := Vector2(float(told["x_mm"]), float(told["y_mm"]))
	var off := (Vector2(world.place_mm()) - there).length() / 1000.0
	_check("%s: it stays where it was (%.1f m off)" % [what, off], off < 5.0 and world._moved == 0)
	_check("%s: the next writing is good" % what, world.write_now())
	var aside: bool = world._file._has_twin(spoiled, World.SaveFile.ASIDE)
	_check("%s: the file before is kept beside" % what, aside)
	return world


## La pleine mer la plus proche vers l'est, d'après la carte : vingt mètres d'eau au moins, sans glace.
func _open_sea(world: Bare, from: Vector2i) -> Vector2i:
	var source: RefCounted = world.flat.source
	for k in range(1, 320):
		var at := Vector2i(from.x + k * 200_000, from.y)
		if source.call("height_mm", at.x, at.y) < -20_000:
			if source.call("heard", at.x, at.y)["altitude"] < -20.0:
				return at
	return Vector2i.MAX


func _somewhere(other: Dictionary) -> Dictionary:
	var place := {"x_mm": float(ELSEWHERE.x), "y_mm": float(ELSEWHERE.y), "heading": 0.5}
	return place.merged(other, true)


## La croix de la fenêtre, menu ouvert : retenue une fois si rien ne s'écrit, libre ensuite. Le jeu
## se ferme pour de bon : le verdict tombe dans `_finalize`.
func _cross(world: Bare) -> void:
	await _press(KEY_ESCAPE)
	await _choose("Options")
	var file: RefCounted = world._file
	world._file = _open_world.book(NOWHERE)
	print("PAUSE: expecting 1 errors: OPEN WORLD: cannot write %s" % RECORD)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _wait(0.5)
	_check("the cross is held back once", current_scene == world and world._warned)
	_check("the pause says why", world._pause.screen == &"pause" and _label_shows(LOST_WORDS))
	_check("and the world waits", world.paused and paused)
	world._file = file
	print("PAUSE: no more errors expected")
	DirAccess.remove_absolute(RECORD)
	_ending = world.place_mm()
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _wait(5.0)
	_ending = Vector2i.MAX
	_check("the cross leaves the game", false)


## « Menu principal » garde la vie, puis rend un jeu qui n'est pas en pause.
func _leave(world: Bare) -> void:
	_down("swim_up")
	await _wait(1.0)
	_let_go()
	await _press(KEY_ESCAPE)
	var place := world.place_mm()
	var before := world.get_instance_id()
	DirAccess.remove_absolute(RECORD)
	await _choose("Menu principal")
	# Le numéro, pas le nœud : le monde quitté est libéré pendant l'attente.
	var gone := func() -> bool:
		return current_scene != null and current_scene.get_instance_id() != before
	await _until(gone, 60.0)
	_check("'Menu principal' leaves", gone.call())
	_check("the life is kept", _place_kept() == place)
	_check("the menu is not paused", not paused)


## Pose le corps là, sur le sol plat, sous `deep` mètres d'eau.
func _to(world: Bare, at: Vector2, deep: float) -> void:
	world._put(at)
	world.flat.deep = deep
	world.player.move_to(at - Vector2(world.flat.anchor) * World.STEP, 0.0)
	world._life.settle()
