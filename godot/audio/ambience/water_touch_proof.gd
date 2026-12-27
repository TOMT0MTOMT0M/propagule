extends SceneTree
## Preuve du son des corps dans l'eau (`water_touch.gd`), sans fenêtre, puis
## `water_touch_measure.py` :
##   godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/water_touch_proof.gd -- \
##     --out=<dossier> [--mode=extract] [--only=levels,herd,…]
## Les règles de compte se jugent ici ; le mélange se refait hors ligne d'après le relevé, comme
## pour les pas des troupeaux (`voice/herd_steps_tap.gd`). Le temps suit l'horloge.
## `--only=big` demande deux fichiers de plus : `--before=<water_touch.gd d'avant ce lot>`, et
## `landscape/water_stir_burst.gd`, l'image d'une grande chute, si le projet l'a.
## `--touch=<x.gd>` : un autre `water_touch.gd` (essais cassés exprès).

const Creature := preload("res://locomotion/creature.gd")
const HerdSteps := preload("res://audio/voice/herd_steps.gd")
const HerdVoices := preload("res://audio/voice/herd_voices.gd")
const OpenLakes := preload("res://world/open_lakes.gd")
const OpenLand := preload("res://world/open_land.gd")
const OpenMoves := preload("res://world/open_moves.gd")
const OpenSound := preload("res://audio/ambience/open_world_sound.gd")
const OpenWorld := preload("res://world/open_world.gd")
const Stir := preload("res://landscape/water_stir.gd")
const StirProof := preload("res://landscape/water_stir_proof.gd")
const Tap := preload("res://audio/voice/herd_steps_tap.gd")
const Touch := preload("res://audio/ambience/water_touch.gd")

const DELTA := 1.0 / Tap.FPS
const G := 9.81
## Comme `herd_steps_proof.gd` : le vent d'un ciel clair, la caméra à cinq mètres du corps.
const WIND := 0.15
const CAMERA_M := 5.0
const PARTS: Array[String] = [
	"levels", "far", "twice", "under", "herd", "moved", "travel", "real", "fall", "matter", "big"
]


## Ce que `open_moves.gd` lit du monde, sans le monde.
class Stage:
	extends Node3D
	var player: Node3D
	var _sound: Node


## Un sol plat à zéro, sous la mer du monde, de pierre partout : ce que `_matter` lit.
class Flat:
	extends Node3D
	var soil: Object = self
	var rise := 0.0

	func height(_x: float, _z: float) -> float:
		return 0.0

	func water_y(_z: float) -> float:
		return -5.0

	func matter_at(_at: Vector3) -> StringName:
		return &"pierre"

	func kind_at(_at: Vector2) -> int:
		return OpenWorld.Soil.ROCK


var _options := {}
var _world: OpenSound
var _touch: Node
var _steps: HerdSteps
var _shore: Node
var _stir: Stir
var _tap := Tap.new()
var _ear := Transform3D(Basis(), Vector3(0.0, 2.0, 0.0))
var _player: Node3D
var _marks: Array = []
var _heard: Array = []
var _emitted: Array = []
var _frame := 0
var _began := 0
var _bad := 0
var _strides := {}
## Largeur du lac de l'extrait (m).
var _width := INF


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	seed(32)
	await _open()
	if _options.get("mode", "") == "extract":
		await _extract()
	else:
		var only: PackedStringArray = _options.get("only", "").split(",", false)
		if only != PackedStringArray(["big"]):
			await _bed()
		for part in PARTS:
			if only.is_empty() or part in only:
				await call("_m_" + part)
				_touch.clear()
				await _rest(1.0)
	var lost: Array = OpenSound.Bank.missed.keys().filter(
		func(sound: String) -> bool: return not OpenSound.Bank.missed[sound]
	)
	_expect(lost.is_empty(), "in no list : %s" % [lost])
	_close()


func _expect(good: bool, what: String) -> void:
	print("  %s : %s" % ["ok" if good else "RATÉ", what])
	_bad += 0 if good else 1


# --- La scène ---


func _open() -> void:
	_world = OpenSound.new()
	_world.water_heard = true
	root.add_child(_world)
	_world.setup(null, 32)
	if _options.has("touch"):
		_world.water.free()
		_world.water = load(_options["touch"]).new()
		_world.add_child(_world.water)
		_world.water.setup(_world.ambience())
	_touch = _world.water
	_steps = HerdSteps.new()
	root.add_child(_steps)
	_steps.setup(_world.ambience(), func(_at: Vector3) -> String: return "eau")
	while not _world.is_ready():
		await process_frame
	# Un lac calme, entre bois et pré.
	var shares := PackedFloat32Array()
	shares.resize(12)
	shares[3] = 0.5
	shares[5] = 0.5
	_world.hear({"biomes": shares})
	_world.trees(0.05, 0.25, 0.0)
	_world.ambience().set_wind_level(WIND)
	_player = _body(20.0)
	_touch.heard.connect(
		func(kind: StringName, id: int, at: Vector3, db: float, own: bool) -> void:
			_heard.append({"frame": _frame, "kind": kind, "id": id, "at": at, "db": db, "own": own})
	)
	_tap.folder = _options["out"]
	DirAccess.make_dir_recursive_absolute(_tap.folder)
	await process_frame
	_began = Time.get_ticks_usec()


func _close() -> void:
	var names := {}
	for name: String in OpenSound.Bank._streams:
		names[str(hash(OpenSound.Bank._streams[name].data))] = name
	_tap.save(_marks, _heard, names)
	print(
		"WATER-TOUCH: %s, %d plays" % ["PASS" if _bad == 0 else "FAIL %d" % _bad, _tap.plays.size()]
	)
	quit(1 if _bad else 0)


func _body(mass: float) -> Node3D:
	var body := StirProof.Body.new()
	_grow(body, mass)
	root.add_child(body)
	return body


func _grow(body: Node3D, mass: float) -> void:
	body.motor.mass = mass
	body.plan.hip_height = 0.5 * pow(mass / 15.0, 1.0 / 3.0)
	body.motor.draft = 0.84 * body.plan.hip_height


func _tag(player: Node) -> String:
	if _shore != null and _shore.is_ancestor_of(player):
		return "shore"
	if _touch.is_ancestor_of(player):
		return "own" if (player as AudioStreamPlayer).bus == &"WorldMoves" else "herd"
	if _steps.is_ancestor_of(player):
		return "steps"
	var bus := (player as AudioStreamPlayer).bus
	if bus == &"WorldMoves":
		return "moves"
	if bus == &"WorldBody":
		return "loop" if (player as AudioStreamPlayer).stream.loop_mode else "dive"
	return "bed"


func _tick() -> void:
	if _stir != null:
		_stir.follow(Vector2.ZERO, DELTA)
	_touch.follow(DELTA, _ear, _player)
	_steps.follow(DELTA, _ear)
	await process_frame
	_tap.take(self, _frame, _tag)
	_frame += 1
	var due := _began + int(_frame * DELTA * 1.0e6)
	if Time.get_ticks_usec() > due + 50000:
		_began += Time.get_ticks_usec() - due
	while Time.get_ticks_usec() < due:
		OS.delay_usec(200)


func _rest(seconds: float) -> void:
	for i in roundi(seconds / DELTA):
		await _tick()


func _mark(name: String, from: int, more := {}) -> void:
	_marks.append({"name": name, "from": from, "to": _frame}.merged(more))


## Un faux signal, comme `water_stir.gd` l'émet.
func _emit(
	kind: StringName, force: float, body: Node3D, metres := CAMERA_M, way := Vector3.FORWARD
) -> void:
	_touch.touched(kind, Vector3(_ear.origin.x, 0.0, _ear.origin.z) + way * metres, force, body)


func _series(
	name: String,
	kind: StringName,
	force: float,
	body: Node3D,
	count: int,
	every: float,
	metres := CAMERA_M,
	way := Vector3.FORWARD
) -> void:
	var from := _frame
	for i in count:
		_emit(kind, force, body, metres, way)
		await _rest(every)
	_mark(name, from, {"count": count, "every": every, "force": force, "mass": body.motor.mass})


func _since(from: int, kind: StringName, own := true) -> int:
	return _count(_heard, from, kind, own)


static func _count(list: Array, from: int, kind: StringName, own := true) -> int:
	var count := 0
	for one: Dictionary in list:
		count += int(one["frame"] >= from and one["kind"] == kind and one["own"] == own)
	return count


func _plays(from: int, tag: String, family := "") -> Array:
	return _tap.plays.filter(
		func(play: Dictionary) -> bool:
			return play["from"] >= from and play["tag"] == tag and _family(play).begins_with(family)
	)


func _family(play: Dictionary) -> String:
	for id: int in _tap.streams:
		if _tap.streams[id]["number"] == play["stream"]:
			for name: String in OpenSound.Bank._streams:
				if OpenSound.Bank._streams[name] == _tap.streams[id]["hold"]:
					return name
	return ""


# --- Les mesures ---


func _bed() -> void:
	_still(_world.ambience())
	await _rest(6.0)
	var from := _frame
	await _rest(6.0)
	_mark("bed", from)


## Le fond calme de la rive, celui de `docs/son/mixage-et-bus.md` : l'étalon des émergences. Celui
## d'un lac du monde ouvert est 13 dB plus bas.
func _shore_bed() -> void:
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_shore = OpenSound.World.instantiate()
	root.add_child(_shore)
	while not _shore.is_bank_ready():
		await process_frame
	_still(_shore)
	_shore.set_water_distance(25.0)
	_shore.set_wind_level(0.1)
	await _rest(6.0)
	var from := _frame
	await _rest(6.0)
	_mark("bed_shore", from)
	_shore.free()
	_shore = null
	_world.process_mode = Node.PROCESS_MODE_INHERIT


## Ni faune, ni vie proche, ni détails, ni accalmie tirée au sort.
func _still(ambience: Node) -> void:
	ambience.animals = false
	for held: String in ["_next_life", "_next_fly", "_next_ice", "_lull_due", "_lull_left"]:
		ambience.set(held, 1.0e9)
	ambience.set("_lull", 0.0)


func _m_levels() -> void:
	for mass: float in [20.0, 3.0, 400.0]:
		_player.motor.mass = mass
		for force: float in [0.2, 0.5, 1.0] if mass == 20.0 else [0.2, 1.0]:
			await _series("enter_%d_%.1f" % [mass, force], &"enter", force, _player, 3, 2.4)
	_player.motor.mass = 20.0
	for force: float in [0.2, 0.4, 0.7]:
		await _series("leave_20_%.1f" % force, &"leave", force, _player, 3, 2.0)
	for force: float in [0.35, 0.6, 1.0]:
		await _series("stroke_20_%.2f" % force, &"stroke", force, _player, 12, 0.5)
	var from := _frame
	await _series("stroke_20_0.10", &"stroke", 0.1, _player, 24, 0.25)
	var said := _since(from, &"stroke")
	_expect(said > 12 and said < 24, "24 brasses faibles : %d entendues" % said)
	for family: String in ["wake_land", "dive_in", "dive_out", "wake_eddy", "mouth_drip"]:
		var again := 0
		var plays := _plays(0, "own", family)
		for i in range(1, plays.size()):
			again += int(plays[i]["stream"] == plays[i - 1]["stream"])
		_expect(
			plays.size() > 1 and again == 0,
			"%s : %d fois, %d de suite la même" % [family, plays.size(), again]
		)
	await _shore_bed()


## Une bête à cinq mètres contre le joueur, puis de plus en plus loin, puis des deux côtés.
func _m_far() -> void:
	await _series("own_enter", &"enter", 1.0, _player, 3, 2.4)
	await _series("own_stroke", &"stroke", 0.6, _player, 8, 0.6)
	var beast := _body(20.0)
	for metres: float in [CAMERA_M, 15.0, 35.0]:
		# Le même tirage à chaque distance : elle seule change.
		_world.water._rng.seed = 7
		_world.water._last[1].clear()
		await _series("beast_%d" % metres, &"enter", 1.0, beast, 3, 2.4, metres)
	await _series("beast_stroke", &"stroke", 0.6, beast, 8, 0.6)
	await _series("left", &"enter", 1.0, beast, 2, 2.4, 10.0, Vector3.LEFT)
	await _series("right", &"enter", 1.0, beast, 2, 2.4, 10.0, Vector3.RIGHT)
	var from := _frame
	for metres: float in [50.0, 300.0]:
		_emit(&"enter", 1.0, beast, metres)
		await _rest(0.2)
	_expect(
		_since(from, &"enter", false) == 0,
		"une bête de 20 kg à 50 m et à 300 m, hors de sa portée de 45 m : aucun son"
	)
	beast.visible = false
	_emit(&"enter", 1.0, beast)
	await _rest(0.2)
	_expect(_since(from, &"enter", false) == 0, "une bête cachée : aucun son")
	beast.visible = true
	_emit(&"step", 1.0, beast)
	await _rest(0.2)
	_expect(
		_heard.all(func(one: Dictionary) -> bool: return one["kind"] != &"step"),
		"`step` n'est pas écouté"
	)
	beast.free()


## Le corps puis la tête, l'inverse (même image), chacun seul, et un vrai second passage.


## Le corps puis la tête, l'inverse (même image), chacun seul, puis un vrai second passage.
func _m_twice() -> void:
	var ambience: Node = _world.ambience()
	for case: Array in [
		["corps puis tête", ["enter", 0.25, "dive"], 1],
		["tête puis corps, même image", ["dive", 0.0, "enter"], 1],
		["tête puis corps", ["dive", 0.4, "enter"], 1],
		["corps seul", ["enter"], 1],
		["tête seule", ["dive"], 1],
		["corps, puis tête deux secondes après", ["enter", 2.0, "dive"], 2],
		["entrée, sortie, entrée en une seconde", ["enter", 0.4, "leave", 0.4, "enter"], 3],
		["tête puis corps qui sortent", ["up", 0.3, "leave"], 1],
	]:
		var from := _frame
		for step: Variant in case[1]:
			if step is float:
				await _rest(step)
			elif step == "dive":
				_world.dive(true, 4.0)
				ambience.set_submerged(1.0)
			elif step == "up":
				_world.dive(false, 2.0)
				ambience.set_submerged(0.0)
			else:
				_emit(StringName(step), 0.8, _player)
		await _rest(1.6)
		var count := _plays(from, "dive").size() + _since(from, &"enter") + _since(from, &"leave")
		_expect(count == case[2], "%s : %d son(s), %d voulu(s)" % [case[0], count, case[2]])
		_mark("twice_" + str(case[0]), from)
		ambience.set_submerged(0.0)
		_touch.clear()
		await _rest(1.0)
	# Le défaut mesuré : plonger lentement depuis la nage. Avant, puis ici.
	for least: float in [-19.0, Touch.DIVE_DB]:
		for speed: float in [0.8, 2.0]:
			var from := _frame
			ambience.dive(true, speed, least)
			ambience.set_submerged(1.0)
			await _rest(2.5)
			_mark("dive_%d_%.1f" % [least, speed], from)
			ambience.set_submerged(0.0)
			await _rest(1.0)


## Le même événement, tête dehors puis dessous.
func _m_under() -> void:
	var beast := _body(20.0)
	await _series("dry", &"enter", 0.8, beast, 2, 2.4)
	_world.ambience().set_submerged(1.0)
	await _rest(1.5)
	await _series("under", &"enter", 0.8, beast, 2, 2.4)
	_world.ambience().set_submerged(0.0)
	beast.free()


## Le joueur entre et nage, seul, puis au milieu de vingt bêtes qui entrent en deux secondes.
func _m_herd() -> void:
	var bodies: Array[Node3D] = []
	for i in 20:
		bodies.append(_body(90.0))
	for crowd: bool in [false, true]:
		var from := _frame
		var asked := 0
		var most := 0
		for n in roundi(8.0 / DELTA):
			for i in 20 if crowd else 0:
				var way := Vector3(sin(0.12 * (i - 10)), 0.0, -cos(0.12 * (i - 10)))
				if n == i * 6:
					_emit(&"enter", 0.6, bodies[i], 9.0 + i % 4, way)
				elif n > i * 6 and (n + i * 7) % 30 == 0:
					_emit(&"stroke", 0.5, bodies[i], 9.0 + i % 4, way)
			if n == 60:
				_emit(&"enter", 0.8, _player)
				asked += 1
			elif n > 60 and n % 30 == 0:
				_emit(&"stroke", 0.5, _player)
				asked += 1
			await _tick()
			most = maxi(most, _playing("WorldHerdWater"))
		var said := _since(from, &"enter") + _since(from, &"stroke")
		_expect(
			said == asked,
			(
				"joueur%s : %d sons sur %d"
				% [" au milieu de vingt bêtes" if crowd else "", said, asked]
			)
		)
		if crowd:
			_expect(most <= Touch.SLOTS * Touch.PARTS, "bêtes : %d lecteurs au plus" % most)
			print(
				(
					"    %d entrées et %d brasses de bêtes entendues, sur 20 et 280"
					% [_since(from, &"enter", false), _since(from, &"stroke", false)]
				)
			)
		_mark("herd_%s" % ("with" if crowd else "alone"), from)
		await _rest(1.5)
	# Un cri de fuite fait céder les pas, et l'eau avec eux : le même bus.
	_steps.make_way(HerdVoices.FLIGHT, 0, 0)
	_expect(
		_steps._call_left > 0.0 and _sends("WorldHerdWater0") == String(HerdSteps.ALL),
		"l'eau des bêtes cède aux cris avec leurs pas (même bus)"
	)
	for body in bodies:
		body.free()


func _playing(bus: String) -> int:
	var count := 0
	for player: AudioStreamPlayer in _touch.find_children("*", "AudioStreamPlayer", true, false):
		count += int(player.playing and String(player.bus).begins_with(bus))
	return count


static func _sends(bus: String) -> String:
	return String(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)))


## Le recentrage : les sons en cours suivent l'origine, l'oreille aussi.
func _m_moved() -> void:
	var beast := _body(20.0)
	_emit(&"enter", 1.0, beast, 8.0, Vector3.RIGHT)
	await _rest(0.2)
	var slot: Dictionary = _touch._herd[0]
	for other: Dictionary in _touch._herd:
		if other["since"] > slot["since"]:
			slot = other
	var before := [slot["pan"].pan, slot["filter"].cutoff_hz]
	var from := _frame
	var by := Vector3(1536.0, 0.0, -512.0)
	_ear.origin -= by
	_world.moved(by)
	await _rest(0.1)
	var same: bool = (
		is_equal_approx(before[0], slot["pan"].pan)
		and absf(before[1] - slot["filter"].cutoff_hz) < 1.0
	)
	_expect(
		same and before[0] > 0.3,
		"recentrage de 1,5 km : même côté (%.2f), même coupure" % slot["pan"].pan
	)
	_expect(_since(from, &"enter", false) == 0, "et aucun son neuf")
	_ear.origin += by
	_world.moved(-by)
	beast.free()


## Voyage : tout se tait, gouttes en attente comprises.
func _m_travel() -> void:
	_emit(&"enter", 1.0, _player)
	await _rest(0.3)
	var from := _frame
	_world.quiet()
	# Pendant un voyage, `follow` n'est pas appelé.
	for i in 30:
		await process_frame
		_tap.take(self, _frame, _tag)
		_frame += 1
	var left := _playing("")
	await _rest(1.5)
	_expect(
		left == 0 and _plays(from, "own").is_empty(),
		"voyage : %d lecteur encore en marche, aucun son neuf" % left
	)
	_world.hear({"biomes": _world._shares_goal})


# --- Le vrai `water_stir.gd` ---


func _bed_at(at: Vector2) -> float:
	return -clampf(0.15 * minf(at.x, _width - at.x), -3.0, 3.0)


func _level(at: Vector2) -> float:
	return -INF if _bed_at(at) > 0.0 else 0.0


func _new_stir() -> void:
	_stir = Stir.new()
	_stir.splash.free()
	_stir.splash = StirProof.Bursts.new()
	_stir.level = _level
	root.add_child(_stir)
	_stir.touched.connect(_touch.touched)
	_stir.touched.connect(
		func(kind: StringName, _at: Vector3, force: float, body: Node3D) -> void:
			_emitted.append({"frame": _frame, "kind": kind, "force": force, "own": body == _player})
	)


func _put(body: Node3D, at: Vector2, heading := PI / 2.0) -> void:
	body.motor.position = at
	body.motor.heading = heading
	_settle(body)


func _settle(body: Node3D) -> void:
	var able: Object = body.motor
	var bed := _bed_at(able.position)
	able.swimming = _level(able.position) - bed > able.draft
	able.height = maxf(bed, -able.draft) if able.swimming else bed
	able.rise = 0.0
	body.position = Vector3(able.position.x, able.height, able.position.y)


## Avance d'une image ; un appui tous les 0,45 hanche, dans l'eau comme à terre, sauf à la nage.
func _walk(body: Node3D, speed: float) -> void:
	var able: Object = body.motor
	able.speed = speed
	able.position += Vector2(sin(able.heading), cos(able.heading)) * speed * DELTA
	_settle(body)
	_strides[body] = _strides.get(body, 0.0) + speed * DELTA
	if _strides[body] < 0.45 * body.plan.hip_height or able.swimming:
		return
	_strides[body] = 0.0
	if body == _player:
		var wet := _level(able.position) - _bed_at(able.position) > 0.02
		_world.step(&"eau" if wet else &"sable", able.mass, -1.0, -1, body.position)
	else:
		_steps.contact(body.get_instance_id(), body.position, able.mass, speed / 5.0)


## Une image de chute ; faux une fois dans l'eau.
func _fall(body: Node3D, flat: float) -> bool:
	var able: Object = body.motor
	able.speed = flat
	able.rise -= G * DELTA
	able.height += able.rise * DELTA
	able.position.x += flat * DELTA
	able.swimming = false
	if able.height <= -able.draft:
		able.speed = flat * 0.3
		_settle(body)
		return false
	return true


func _eye(body: Node3D) -> void:
	_ear.origin = Vector3(body.motor.position.x, 2.0, body.motor.position.y + CAMERA_M)


## Entrer au pas, nager, ressortir, puis une chute de trois mètres, par le vrai signal.
func _m_real() -> void:
	_new_stir()
	_put(_player, Vector2(-1.0, 0.0))
	_stir.add_body(_player)
	var from := _frame
	for heading: float in [PI / 2.0, -PI / 2.0]:
		_player.motor.heading = heading
		for i in roundi(6.0 / DELTA):
			_walk(_player, 1.2)
			_eye(_player)
			await _tick()
	_compare(from, "aller et retour à 1,2 m/s", [1, 1])
	_put(_player, Vector2(12.0, 0.0))
	_player.motor.height = 3.0
	_stir.clear()
	await _rest(0.6)
	from = _frame
	while _fall(_player, 1.0):
		_eye(_player)
		await _tick()
	await _rest(1.0)
	_compare(from, "chute de trois mètres", [1, 0])
	from = _frame
	_put(_player, Vector2(12.0, 5.0))
	_stir.recentre(Vector2(512.0, 0.0))
	_world.moved(Vector3(512.0, 0.0, 0.0))
	_player.motor.position.x -= 512.0
	_stir.level = func(at: Vector2) -> float: return _level(at + Vector2(512.0, 0.0))
	await _rest(0.3)
	_expect(
		_emitted.all(
			func(one: Dictionary) -> bool: return one["frame"] < from or one["kind"] == &"stroke"
		),
		"pose et recentrage : ni entrée ni sortie"
	)
	_stir.free()
	_stir = null


## Chaque entrée et chaque sortie du signal s'entend une fois.
func _compare(from: int, what: String, wanted: Array) -> void:
	var out: Array = []
	for kind: StringName in [&"enter", &"leave"]:
		out.append([_count(_emitted, from, kind), _since(from, kind)])
	var strokes := _count(_emitted, from, &"stroke")
	_expect(
		out == [[wanted[0], wanted[0]], [wanted[1], wanted[1]]],
		(
			"%s : entrées %s, sorties %s (émises, entendues), brasses %d et %d"
			% [what, out[0], out[1], strokes, _since(from, &"stroke")]
		)
	)


# --- La chute par le vrai `open_moves.gd` ---


## La même chute, puis la tête qui passe dessous et ressort : avec `WaterStir`, puis sans. Avec
## `--old=<open_moves.gd d'avant>`, sans lui, les mêmes sons, aux mêmes niveaux et hauteurs.
func _m_fall() -> void:
	var now: Array = await _drop(OpenMoves, true)
	_expect(now == ["enter", "dive_out"], "avec WaterStir, une chute et la tête : %s" % [now])
	var without: Array = await _drop(OpenMoves, false)
	var names := without.map(func(row: Array) -> String: return row[0])
	_expect(
		names.size() == 3 and names[0].begins_with("eau") and names[1].begins_with("dive_in"),
		"sans lui, le pas d'eau, puis la tête : %s" % [names]
	)
	if _options.has("old"):
		var before: Array = await _drop(load(_options["old"]), false)
		_expect(before == without, "et rien n'a changé depuis avant ce lot : %s" % [before])


## Ce qui a sonné : les événements et la tête avec `WaterStir`, [son, niveau, hauteur] sans lui.
func _drop(script: GDScript, stirred: bool) -> Array:
	var ambience: Node = _world.ambience()
	_world.set_process(false)
	ambience.set_process(false)
	ambience._last.clear()
	ambience._last_step = -1
	ambience._step_times.clear()
	if not stirred:
		_world.water = null
	seed(7)
	var stage := Stage.new()
	stage.player = Creature.new()
	stage._sound = _world
	var moves: Node = script.new(stage)
	var able: Creature.Motor = stage.player.motor
	able.mass = 20.0
	var from := _frame
	able.air = Creature.Motor.Air.FLIGHT
	able.speed = 1.0
	able.rise = -6.0
	moves._voice()
	await _tick()
	able.air = Creature.Motor.Air.GROUND
	able.swimming = true
	able.rise = 0.0
	moves._voice()
	if stirred:
		_emit(&"enter", 1.0, _player)
	await _rest(0.4)
	able.under = true
	moves._voice()
	await _rest(1.6)
	able.under = false
	moves._voice()
	await _rest(1.6)
	var got: Array = []
	for i in _since(from, &"enter"):
		got.append("enter")
	for tag: String in ["moves", "dive"]:
		for play: Dictionary in _plays(from, tag):
			var name := _family(play)
			got.append(
				name.left(-2) if stirred else [name, play["curve"][0][1], play["curve"][0][2]]
			)
	_world.water = _touch
	_world.set_process(true)
	ambience.set_process(true)
	moves.free()
	stage.player.free()
	stage.free()
	await _rest(0.5)
	return got


## Le pas dans l'eau d'un lac, par le vrai `open_world.gd` : joueur et bêtes, avec et sans
## `WaterStir`.
func _m_matter() -> void:
	var world := OpenWorld.new()
	var flat := Flat.new()
	world.land = OpenLand.new()
	world.land.ground = flat
	world.land.trail = flat
	world.land.river = flat
	world._sound = _world
	var sources: Array[ShaderMaterial] = []
	world._lakes = OpenLakes.new(OpenLakes.OpenGround.new(), sources, flat)
	var lake := OpenLakes.Lake.new()
	lake.at = Vector2.ZERO
	lake.wide = 3
	lake.pitch = 10.0
	lake.surface.resize(9)
	lake.node = MeshInstance3D.new()
	world._lakes.lakes.append(lake)
	var stir := Stir.new()
	stir.level = world._water_over
	var got: Array = []
	for on: bool in [true, false]:
		world._stir = stir if on else null
		for deep: float in [0.10, 0.01]:
			lake.level = deep
			got.append(world._ground_sound(Vector3(5.0, 0.0, 5.0)))
		got.append(world._ground_sound(Vector3(50.0, 0.0, 5.0)))
	_expect(
		got == ["eau", "pierre", "pierre", "pierre", "pierre", "pierre"],
		"pas à 10 cm d'eau, à 1 cm, hors du lac ; avec, puis sans WaterStir : %s" % [got]
	)
	lake.node.free()
	stir.free()
	_free_all(world)


## Un monde jamais entré dans l'arbre garde à part tout ce qu'il a fabriqué.
func _free_all(owner: Node) -> void:
	var parts: Array = owner.get_property_list().map(
		func(one: Dictionary) -> Variant:
			return owner.get(one.name) if one.usage & PROPERTY_USAGE_SCRIPT_VARIABLE else null
	)
	owner.free()
	for part: Variant in parts:
		if is_instance_valid(part) and part is Node:
			if not part.is_inside_tree() and part.get_parent() == null:
				_free_all(part)


# --- Une grande chute ---


## Un bond d'un mètre, puis des chutes de cinq et de quinze, à trois masses, pour chaque variante du
## choc ; la première tournée fait l'extrait.
func _m_big() -> void:
	_same_below_one()
	_with_the_image()
	_still(_world.ambience())
	await _rest(1.5)
	var from := _frame
	# Le fond seul : le fondu d'entrée de l'extrait (0,3 s), puis une demi-seconde.
	await _rest(0.8)
	for slam: int in Touch.FAMILIES["dive_in"]:
		for mass: float in [15.0, 80.0, 230.0]:
			_player.motor.mass = mass
			for leap: Array in [["bond", 1.0, 2.4], ["chute5", 5.0, 3.0], ["chute", 15.0, 3.2]]:
				var force := _force_of(mass, leap[1])
				_choose(slam, 11 + slam, force, mass)
				var name := "%s_%d_%d" % [leap[0], mass, slam]
				await _series(name, &"enter", force, _player, 1, leap[2])
				if force > 1.0:
					var rain := Touch.rain_of(force, mass)
					_marks[-1].merge({"rain": rain["from"], "end": rain["end"]})
		if slam == 0:
			_mark("extrait_chute", from)
	_player.motor.mass = 20.0


## Le même tirage (niveau, hauteur) de toutes les hauteurs, et cette variante du choc : seule la
## chute change. `_strike` tire le niveau, la hauteur, puis une variante par couche, dans l'ordre.
func _choose(slam: int, draw: int, force: float, mass: float) -> void:
	var rng: RandomNumberGenerator = _touch._rng
	rng.seed = draw
	rng.randf_range(Touch.JITTER_DB.x, Touch.JITTER_DB.y)
	rng.randf_range(1.0 - Touch.JITTER_PITCH, 1.0 + Touch.JITTER_PITCH)
	_touch._last[0].clear()
	for part: Array in Touch.parts_of(&"enter", force, mass):
		var count: int = Touch.FAMILIES[part[0]]
		var step := 1 + rng.randi() % (count - 1)
		if part[0] == "dive_in":
			_touch._last[0]["dive_in"] = posmod(slam - step, count)
	rng.seed = draw


## La force que `water_stir.gd` donne à une chute droite de cette hauteur, sans l'air.
static func _force_of(mass: float, metres: float) -> float:
	var speed := sqrt(2.0 * G * metres)
	var over := log(maxf(0.5 * mass * speed * speed, 1.0) / 1000.0) / log(10.0) / 1.5
	return minf(speed / 5.0, 1.0) + clampf(over, 0.0, 1.0)


## Jusqu'à la force 1 : une entrée sous le plafond arrondi, une sortie, une brasse n'ont pas
## changé ; les autres entrées sont plus douces, et un corps plus lourd n'est jamais plus discret.
func _same_below_one() -> void:
	if not _options.has("before"):
		return
	var before: GDScript = load(_options["before"])
	var good := true
	for kind: StringName in [&"enter", &"leave", &"stroke"]:
		for i in 41:
			var lighter := -INF
			for mass: float in [0.2, 3.0, 15.0, 20.0, 80.0, 230.0, 400.0]:
				var old: Array = before.parts_of(kind, 0.025 * i, mass)
				var new: Array = Touch.parts_of(kind, 0.025 * i, mass)
				if kind != &"enter" or old[0][1] <= Touch.LEAP_DB.x:
					good = good and _alike(old, new)
				else:
					good = good and new[0][1] < old[0][1] and new[0][1] >= lighter
				lighter = new[0][1]
	_expect(good, "jusqu'à la force 1 : comme avant, ou plus doux, dans l'ordre des masses")
	# Et pas de marche à la force 1 : ce qui s'ajoute commence sous -40 dB.
	for mass: float in [80.0, 230.0]:
		var above: Array = Touch.parts_of(&"enter", 1.0005, mass).filter(
			func(part: Array) -> bool: return part[1] > -50.0
		)
		var even := _alike(Touch.parts_of(&"enter", 1.0, mass), above, 0.1)
		even = even and Touch.rain_of(1.0005, mass)["db"] < -40.0
		_expect(even, "%d kg : pas de marche à la force 1" % mass)
	var told: Array = []
	for script: GDScript in [before, Touch]:
		var node: Node = script.new()
		root.add_child(node)
		node.setup(_world.ambience())
		_player.motor.mass = 8.0
		var list: Array = []
		for i in 60:
			var kind: StringName = [&"enter", &"stroke", &"leave"][i % 3]
			node.touched(kind, Vector3(0.0, 0.0, -5.0), 0.05 + 0.95 * (i % 7) / 6.0, _player)
			node._time += 1.5
			node.follow(DELTA, _ear, _player)
			for slot: Dictionary in node._own:
				for player: AudioStreamPlayer in slot["players"]:
					if player.stream != null:
						list.append([i, player.stream, player.volume_db, player.pitch_scale])
		told.append(list)
		node.free()
	_expect(told[0] == told[1] and told[0].size() > 60, "et les mêmes %d tirages" % told[0].size())


## Les mêmes couches, dans le même ordre, à `near` près ; sans regarder leurs courbes.
static func _alike(one: Array, two: Array, near := 0.0001) -> bool:
	var same := one.size() == two.size()
	for i in mini(one.size(), two.size()):
		same = same and one[i][0] == two[i][0]
		for k: int in [1, 2, 3]:
			same = same and absf(one[i][k] - two[i][k]) <= near
	return same


## La loi d'ici contre celle de `water_stir_burst.gd` : la colonne part quand la cavité se referme,
## et les gouttes de l'image retombent pendant la pluie.
func _with_the_image() -> void:
	const PATH := "res://landscape/water_stir_burst.gd"
	const ROW := "    %3d  %3d  %.2f | %.2f %.2f | %.2f %.2f | %.2f à %.2f | %d sur %d"
	if not ResourceLoader.exists(PATH):
		print("    pas d'image à comparer : %s manque" % PATH)
		return
	var burst: Node3D = load(PATH).new()
	root.add_child(burst)
	print("     kg    m  force | cavité son, image | retombé son, image | pluie | gouttes")
	for mass: float in [15.0, 80.0, 230.0]:
		for metres: float in [1.0, 5.0, 15.0]:
			var force := _force_of(mass, metres)
			if force <= 1.0:
				continue
			_player.motor.mass = mass
			var pace := Vector2(0.0, sqrt(2.0 * G * metres))
			var falls: Array = burst.launch(
				Vector3.ZERO, _player.motor, pace, Vector3.ZERO, Vector2.ZERO
			)
			var plume: Node3D = burst.get_child(burst.get_child_count() - 1)
			var mine := Touch.fall_of(force, mass)
			var rain := Touch.rain_of(force, mass)
			var end: float = rain["end"]
			var inside := 0
			for fall: Array in falls:
				inside += int(fall[0] >= rain["from"] and fall[0] <= end)
			var told := [
				mass, metres, force, mine["seal"], plume.delay, mine["landed"], plume.landed
			]
			told.append_array([rain["from"], end, inside, falls.size()])
			print(ROW % told)
			_expect(
				(
					absf(mine["seal"] - plume.delay) < 0.02
					and absf(mine["landed"] - plume.landed) < 0.06
					and inside >= 0.7 * falls.size()
				),
				"%d kg de %d m : le son tombe avec l'image" % [mass, metres]
			)
			burst.remove_child(plume)
			plume.free()
	burst.free()
	_player.motor.mass = 20.0


# --- L'extrait ---


## Entrée au pas, retour ; grosse chute, nage, sortie ; un troupeau de douze qui traverse.
func _extract() -> void:
	_world.ambience().animals = false
	await _rest(4.0)
	_new_stir()
	_stir.add_body(_player)
	var from := _frame
	_grow(_player, 4.0)
	_put(_player, Vector2(-0.9, 0.0))
	_eye(_player)
	await _rest(1.0)
	for i in roundi(3.5 / DELTA):
		_walk(_player, 0.9)
		_eye(_player)
		await _tick()
	_mark("petite_entree", from)
	var start := _frame
	_grow(_player, 60.0)
	_put(_player, Vector2(9.0, 0.0), -PI / 2.0)
	_player.motor.height = 4.0
	_stir.clear()
	while _fall(_player, 0.5):
		_eye(_player)
		await _tick()
	_player.motor.speed = 0.0
	await _rest(2.2)
	_mark("grosse_chute", start)
	start = _frame
	for i in roundi(10.5 / DELTA):
		_walk(_player, 1.1)
		_eye(_player)
		await _tick()
	_mark("nage_et_sortie", start)
	start = _frame
	_width = 14.0
	var herd: Array[Node3D] = []
	for i in 12:
		var beast := _body(randf_range(50.0, 140.0))
		_put(beast, Vector2(-1.0 - 0.75 * i, -7.0 - 5.0 * randf()))
		_stir.add_body(beast)
		herd.append(beast)
	_ear.origin = Vector3(4.0, 2.0, 4.0)
	for i in roundi(14.0 / DELTA):
		for beast in herd:
			_walk(beast, 1.6)
		_stir.center = Vector2(4.0, -8.0)
		await _tick()
	_mark("troupeau", start)
	_mark("extrait", from)
	print("    extrait : %.1f s, %d sons d'eau" % [(_frame - from) * DELTA, _heard.size()])
