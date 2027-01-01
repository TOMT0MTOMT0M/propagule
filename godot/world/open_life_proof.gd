extends Node
## Preuve en une passe de la vie dans le monde ouvert (`--life=<dossier>`) : manger, boire, dormir
## au gîte jusqu'à l'aube, relire la sauvegarde, mourir et se relever. Images, puis `LIFE: PASS`.
##
## Avec `--race=<secondes>`, une course à la place (`_race`) : ce que la vie garde au lieu de le relire
## doit valoir ce qu'elle relirait. Avec `--drink`, seulement l'eau : le repère, boire au bord, boire
## en nageant. La course se lance dans un lieu boisé (`--site=two_water_lake`), 40 s au moins.

const Creature := preload("res://locomotion/creature.gd")
const Life := preload("res://world/open_life.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")

## Durée d'un bout de course, et de ce qui suit un recentrage ou un voyage (s).
const LEG := 5.0
const AFTER := 2.0
## Longueur d'un voyage (m) ; il finit au sec, à cette hauteur au moins (mm).
const AWAY := 260.0
const DRY_LAND := 2000
## Le corps d'essai qui nage déjà dans 40 cm d'eau, et jusqu'où du bord se cherche le plus profond (m).
const SMALL := 4
const DEEP_WITHIN := 8.0
## On nage dès cette part du tirant d'eau, et un peu de marge (`walker.rs`, `FLOAT` sur `DRAFT` : 0,79).
const AFLOAT := 0.84
## La phrase d'essai de la nuit, et `_cut` avant la coupure.
const READ := "Une phrase d'essai."
const WAITS := -2

var _life: Life
var _into := ""
var _bad: Array[String] = []
## Images de règles de l'image affichée en cours, le plus vu, et leur total.
var _image := -1
var _calls := 0
var _most := 0
var _all := 0
## L'image affichée où l'on se lève, l'heure d'alors, les images de règles d'après, celles de trop.
var _cut := -1
var _cut_hour := 0.0
var _after := 0
var _late := 0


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
	elif world.options.has("drink"):
		await _drink(world)
		await _swim(world)
	else:
		await _eat(world)
		await _drink(world)
		await _by_day()
		await _sleep(world)
		_reread()
		await _fall(world)
		await _swim(world)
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
	var old: Vector2i = _life._water
	await world.travel(Vector2(world.place_mm()) / 1000.0 + Vector2(40.0, 0.0), 0.0)
	await _live(1.3)
	_check("no thirst, no search", _life._water_gap == before)
	_parch(_life.THIRSTY)
	await _live(1.3)
	await _spring_told()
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
	# L'ancienne eau, sauf si celle d'ici est bien plus proche : jamais l'une pour l'autre.
	var kept := INF
	if is_finite(before):
		kept = world.player.motor.position.distance_to(_life._den.to_local_place(old))
	var room: float = float(water["gap"]) * _life.STEADY + _life.STEADY_ROOM
	var due: Vector2i = old if kept <= room else water["at"]
	var told := [_life._water, due, kept, room]
	_check("the mark leads to %s, due %s (old one %.1f m, room %.1f m)" % told, _life._water == due)
	_check("thirst alone looks for water again", _life._water_gap != before)
	_parch(_life.DRY)
	# Le soir, le gîte passerait devant.
	_life._sim.call("force_hour", 0.4)
	# `--drink` saute le repas : comme après une première bouchée, le repère des premiers pas s'efface. Il
	# mènerait sinon à la plante la plus proche, jusqu'à 40 % d'eau (`open_first_steps_proof.gd`).
	_life._done(_life.EAT)
	await _shown(_life._water)
	_check("the mark shows that water", _life._goal == _life._water)
	_check("the rule says to drink next", _life.now["need"] == 1)
	await _picture("eau-repere")
	if not await _walk_to_water(world):
		return
	_same_level(_life._water)
	var label: String = _life._hud._prompt._labels[&"act"].text
	_check("the key says Boire ('%s')" % label, label.ends_with("Boire"))
	var shown: String = _life._hud._goal_words
	_check("no mark once there ('%s')" % shown, not shown.begins_with("Eau"))
	var thirst: float = _life.now["thirst"]
	var height: float = world.player.motor.height
	_life.held = true
	await _wait(3.0)
	var gesture: bool = _life._table._kind == &"eau" and world.player._feeding.active()
	_check("the mouth goes to the water", gesture)
	await _picture("eau-boire")
	# De profil : la même caméra, un quart de tour à côté du corps.
	if world.get("_camera") != null:
		var way: Vector2 = _life.spring_place() - world.player.motor.position
		world._camera.face(atan2(way.x, way.y) + PI / 2.0)
	await _wait(1.5)
	await _picture("eau-profil")
	await _wait(1.5)
	_life.held = false
	var sunk: float = height - world.player.motor.height
	_check("drinking does not sink the body (%.2f m)" % sunk, sunk < 0.1)
	print("LIFE: thirst %.2f, then %.2f" % [thirst, _life.now["thirst"]])
	_check("drinking", _life.heard.has(1) and _life.now["thirst"] > thirst)
	var words: String = _life._hud._goal_words
	_check("the water mark is gone ('%s')" % words, not words.begins_with("Eau"))


## Trois secondes au plus, que le repère vise ce but : il se relit une fois par seconde.
func _shown(goal: Vector2i) -> void:
	var until := _life._time + 3.0
	while _life._goal != goal and _life._time < until:
		await get_tree().process_frame


## Au milieu des vasques les plus profondes, un petit corps nage : il y boit par le geste et ne coule
## pas. En dernier : le corps reste changé.
func _swim(world: Node3D) -> void:
	var small := Creature.new()
	_check("a small body", small.grow(CreatureBody.sample(SMALL), Looks.walker(4)))
	while not small.is_grown():
		await get_tree().process_frame
	# Le tirant d'eau ne se connaît qu'une fois le corps posé dans le monde.
	world.swap_body(small)
	var enough: float = world.player.motor.draft * AFLOAT
	_check("a depth it floats from", enough > 0.0)
	var spot := _water_to_swim(world.place_mm(), enough)
	print("LIFE: %.2f m of water at the deepest, it floats from %.2f m" % [spot.z, enough])
	_check("water to swim in", spot.z > enough)
	if spot.z <= enough:
		return
	await world.travel(Vector2(spot.x, spot.y), 0.0)
	await _live(2.0)
	# Avoir soif prend trois minutes de jeu : du matin, sinon la nuit s'annonce.
	_life._sim.call("force_hour", 0.1)
	_parch(_life.DRY)
	_life._sim.call("force_hour", 0.1)
	await _live(0.5)
	var able: Creature.Motor = world.player.motor
	_check("the small body swims", able.swimming and not able.under)
	await _shore_told(world)
	var label: String = _life._hud._prompt._labels[&"act"].text
	_check("afloat, the key says Boire ('%s')" % label, label.ends_with("Boire"))
	var height := able.height
	var thirst: float = _life.now["thirst"]
	var steps := {}
	var note := func(step: StringName, _at: Vector3) -> void: steps[step] = true
	world.player.fed.connect(note)
	_life.held = true
	await _wait(3.0)
	await _picture("eau-nage")
	await _wait(3.0)
	_life.held = false
	world.player.fed.disconnect(note)
	_check(
		"afloat, the mouth drinks %s" % [steps.keys()], steps.has(&"lap") or steps.has(&"swallow")
	)
	_check("afloat, the thirst goes", _life.now["thirst"] > thirst)
	var sunk := height - able.height
	_check("afloat, it does not sink (%.2f m)" % sunk, sunk < 0.1 and able.swimming)


## La première eau, de proche en proche jusqu'à 1 200 m, où le milieu est plus profond que cela : les
## vasques ont de 35 à 48 cm d'eau, un petit corps a pied dans la plupart.
func _water_to_swim(here: Vector2i, enough: float) -> Vector3:
	var best := Vector3.ZERO
	for ring in 5:
		for k in 8 if ring > 0 else 1:
			var from := here + Vector2i(Vector2.from_angle(TAU * k / 8.0) * ring * 300000.0)
			var water: Dictionary = _life._sim.call("nearest_water", from, 1000.0)
			var spot := _deepest(water["at"]) if not water.is_empty() else Vector3.ZERO
			if spot.z > best.z:
				best = spot
			if best.z > enough:
				return best
	return best


## L'endroit le plus profond près de ce bord : sa place dans le monde (m), et la profondeur (m).
func _deepest(at: Vector2i) -> Vector3:
	var best := Vector3.ZERO
	var count := int(DEEP_WITHIN * 4.0)
	for x in range(-count, count + 1):
		for y in range(-count, count + 1):
			var mm := at + Vector2i(x, y) * 250
			var level: float = _life._sim.call("fresh_level", mm)
			var ground: float = _life.land.ground.source.call("height_mm", mm.x, mm.y) / 1000.0
			if level - ground > best.z:
				best = Vector3(mm.x / 1000.0, mm.y / 1000.0, level - ground)
	return best


## La réponse du fil qui cherche l'eau, dix secondes au plus.
func _spring_told() -> void:
	var since := Time.get_ticks_msec()
	while _life._seeking and Time.get_ticks_msec() - since < 10000:
		await get_tree().process_frame
	_check("the search answers", not _life._seeking)
	await _live(0.1)


## La berge la plus proche, celle que l'on montrera pendant la noyade : le fil la rend, tout près.
func _shore_told(world: Node3D) -> void:
	_check("the search for a shore leaves", _life._sim.call("seek_shore", world.place_mm(), 1000.0))
	var since := Time.get_ticks_msec()
	var told: Variant = null
	while told == null and Time.get_ticks_msec() - since < 10000:
		await get_tree().process_frame
		told = _life._sim.call("shore")
	var gap: float = told.get("gap", INF) if told is Dictionary else INF
	print("LIFE: the shore %.1f m away, told in %d ms" % [gap, Time.get_ticks_msec() - since])
	_check("a shore close by", gap < 2.0 * DEEP_WITHIN)


## À pied jusqu'à l'eau du repère, depuis trente mètres au plus : le corps y arrive comme un joueur.
func _walk_to_water(world: Node3D) -> bool:
	var at := Vector2(_life._water) / 1000.0
	var from := at
	for k in 12:
		var spot := at + Vector2.from_angle(TAU * k / 12.0) * 30.0
		var mm := Vector2i(spot * 1000.0)
		var level: float = _life._sim.call("fresh_level", mm)
		var ground: float = world.land.ground.source.call("height_mm", mm.x, mm.y) / 1000.0
		if ground > maxf(level, 0.3):
			from = spot
			break
	_check("dry ground thirty metres from the water", from != at)
	await world.travel(from, 0.0)
	await _live(0.3)
	var there := func() -> bool: return _life._drink_offered()
	var since := Time.get_ticks_msec()
	while not there.call() and Time.get_ticks_msec() - since < 60000:
		var way: Vector2 = _life.spring_place() - world.player.motor.position
		world._camera.face(atan2(way.x, way.y))
		Input.action_press("swim_up")
		await _wait(0.1)
	Input.action_release("swim_up")
	await _live(0.8)
	var told := [(Time.get_ticks_msec() - since) / 1000.0, _life._gap_to(_life.WATER)]
	print("LIFE: walked %.0f s to the water, %.1f m left" % told)
	_check("the mark leads where one drinks", there.call())
	return there.call()


## Décision 155 : l'eau de la règle et l'eau dessinée ont le même niveau, au but et autour de lui.
func _same_level(at: Vector2i) -> void:
	var wet := 0
	var worst := 0.0
	for x in range(-8, 9):
		for y in range(-8, 9):
			var mm := at + Vector2i(x, y) * 500
			var rule: float = _life._sim.call("fresh_level", mm)
			var ground: float = _life.land.ground.source.call("height_mm", mm.x, mm.y) / 1000.0
			var drawn: float = _life._world._lakes.level_at(_life._den.to_local_place(mm))
			if maxf(rule, drawn) <= ground:
				continue
			wet += 1
			worst = maxf(worst, absf(rule - drawn))
	print("LIFE: %d wet points, rule and picture %.3f m apart at most" % [wet, worst])
	_check("the water drawn is the water drunk", wet > 0 and worst < 0.05)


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


## La nuit dormie : plusieurs images de règles par image affichée, et une phrase garde sa durée.
## Leur nombre, tenu par le budget, et le coût d'une image se lisent, sans se juger.
func _hurried() -> void:
	var night: GDScript = load("res://world/open_night.gd")
	var pace: int = night.PACE
	# En pleine nuit : ni sa phrase ni l'aube ne tombent pendant l'essai.
	_life._sim.call("force_hour", 2.3)
	_life.witness = _count
	_life._say_words(READ)
	_all = 0
	var from := Time.get_ticks_usec()
	var first := Engine.get_process_frames()
	await _wait(3.0)
	var real := float(Time.get_ticks_usec() - from) / 1000.0
	var images := maxi(Engine.get_process_frames() - first, 1)
	var each := float(_all) / images
	print("LIFE: asleep, %.1f rule images an image, %.0f ms an image" % [each, real / images])
	_check("the night leaps, still asleep", each > 1.5 and _life.is_resting())
	_check("a phrase keeps its time ('%s')" % _life._told, _life._told == READ)
	# Sans budget : toutes les images de règles y passent, même sur une machine chargée.
	var budget: int = night.get("budget")
	night.set("budget", 1_000_000)
	await _cut_short(pace)
	night.set("budget", budget)
	_life.witness = Callable()


## On se lève à la troisième image de règles d'une même image affichée : plus un pas ne s'y joue.
func _cut_short(pace: int) -> void:
	# Un pas de règles par image de règles : plus vite, l'image finirait avant le pas du réveil.
	var limit := Engine.max_fps
	Engine.max_fps = 30
	await _wait(0.5)
	_check("eight rule images without a budget", _most == pace)
	_cut = WAITS
	for i in 60:
		await get_tree().process_frame
		if _cut != WAITS and _cut != Engine.get_process_frames():
			break
	print("LIFE: up at the third, %d more rule images, %d too late" % [_after, _late])
	_check("who gets up stops the image", _cut >= 0 and _late == 0 and _after < pace - 3)
	_check("awake", not _life.is_resting())
	Engine.max_fps = limit
	_life.held = true
	await _wait(2.0)
	_check("asleep again", _life.is_resting())


## Une image de règles commence (`OpenLife.witness`), avant de lire la touche d'action.
func _count(_at: Vector2, _shade: bool) -> void:
	var image := Engine.get_process_frames()
	if image != _image:
		_image = image
		_calls = 0
	_calls += 1
	_all += 1
	_most = maxi(_most, _calls)
	if _cut == WAITS and _calls == 3:
		_cut = image
		_cut_hour = _life.hour()
		_life.held = false
	elif _cut == image:
		_after += 1
		_late += int(_life.hour() != _cut_hour)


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
	await _hurried()
	# Il reste plus d'une minute de nuit à l'heure du pays : ce qu'il faut pour qu'elle compte.
	_life._sim.call("force_hour", 2.6)
	for i in 240:
		if _life.heard.has(10):
			break
		await _wait(0.5)
	_life.held = false
	_check("dawn of day 2", _life._sim.call("day") == 2)
	_deeds()
	await _wait(3.0)
	await _picture("aube")


## L'annonce de la Strate en plein jour, sur fond clair, pour la juger à l'image : le fait est soufflé.
func _by_day() -> void:
	_life.happened.emit({"type": 25, "detail": 0, "by": -1})
	await _wait(3.0)
	await _picture("carte-jour")


## Ce que la Strate compte à cette aube (spec 049) : un jour intact, une nuit au gîte.
func _deeds() -> void:
	if not ClassDB.class_has_integer_constant("WildSim", "UNMARKED"):
		print("LIFE: an older bridge, the deeds of the night were not tried")
		return
	_check("an unmarked day (bitten %d times)" % _life.heard.get(5, 0), _life.heard.has(22))
	_check("a night slept at the den", _life.heard.has(23))
	# Le nœud que le monde a posé lui-même : sans lui, rien ne compterait en jeu.
	var found := _life._world.get_children().filter(
		func(child: Node) -> bool: return child.get("tracker") != null
	)
	_check("the world has its Strate", found.size() == 1)
	if found.size() == 1:
		var kept: RefCounted = found[0].tracker.profile
		_check("and it counted", kept.count("clean_night") == 1 and kept.count("den") == 1)


func _reread() -> void:
	_life._world._write()
	var kept: Dictionary = _life._world.kept()
	var bytes := Marshalls.base64_to_raw(str(kept.get("life", "")))
	var other: RefCounted = ClassDB.instantiate("WildSim")
	var source: RefCounted = _life._world.land.ground.source
	var land: RefCounted = ClassDB.instantiate("CountrySim")
	var told := Marshalls.base64_to_raw(str(kept.get("country", "")))
	_check("country read again", land.call("open", _life._world._seed, told, 1, false))
	_check("same country", land.call("save") == told)
	_check("save read again", other.call("open", source, land, _life._place, bytes))
	_check("same day", other.call("day") == 2)
	_check("same bytes", other.call("save") == bytes)
	bytes.resize(maxi(bytes.size() / 2, 1))
	_check("a spoiled save is refused", not other.call("open", source, land, _life._place, bytes))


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
	# Une vie neuve mènerait le vrai pays à l'aube : le sien est à part.
	var land: RefCounted = ClassDB.instantiate("CountrySim")
	land.call("open", _life._world._seed, PackedByteArray(), 1, false)
	other.call("open", source, land, _life._place, PackedByteArray())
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
