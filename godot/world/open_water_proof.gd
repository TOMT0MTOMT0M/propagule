extends SceneTree
## L'eau remuée, dans le vrai monde ouvert, par de vraies touches (spec 032, étape 1) : marcher dans un lac,
## nager, plonger, bondir hors de l'eau, y courir, la nuit, tomber du ciel dans un lac et dans la mer.
## Carte graphique et jeton de fenêtre :
##   godot --path godot --fixed-fps 60 --resolution 1920x1080 --script res://world/open_water_proof.gd
##     -- --out=<dossier> [--at=<x>,<y>] [--sea=<x>,<y>] [--seed=1] [--quality=2] [--parts=walk,before,start,leap,run,night,fall,sea]
## `--sound` : sans image, et sans `--fixed-fps`, pour que le son suive le jeu ; écrit `son.wav` et
## `son.json` (l'heure de chaque événement dans l'enregistrement).
## `-avant` : la même scène sans les ondes, tout le reste du jeu du jour gardé (`--water-stir=off` ôterait
## aussi le reflet). Compte aussi les passages de la surface : chacun s'entend une fois.
## Verdict : « OPEN WATER: PASS » ou « OPEN WATER: FAIL ».

const DAY := 0.5
const NIGHT := 2.3
## D'où l'on regarde, en radians depuis le dos du corps, et la touche qui le mène alors tout droit.
const VIEWS := {
	"dos": [0.0, "swim_up"], "flanc": [PI / 2.0, "swim_right"], "face": [PI, "swim_down"]
}

var _options := {}
var _record := "user://essai-eau-%d.sav.monde" % OS.get_process_id()
var _failed := 0
var _world: Node3D
var _stir: Node3D
var _folder := ""
var _shore := Vector2.ZERO
var _heading := 0.0
var _hour := DAY
var _view := "flanc"
var _look := -0.2
var _going := false
var _keys := {}
var _touched: Array[Array] = []
var _heard: Array[Array] = []
var _recorder: AudioEffectRecord
var _started := 0
var _told: Array[Dictionary] = []
var _last_ms := 0
var _white := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	_folder = _options.get("out", "user://open-water")
	DirAccess.make_dir_recursive_absolute(_folder)
	_new_life()
	# Chargé ici : l'analyse du script n'a pas besoin du pont.
	var open_world: GDScript = load("res://world/open_world.gd")
	open_world.launch = {"record": _record}
	change_scene_to_file("res://world/open_world.tscn")
	if not await _opened(100.0):
		print("OPEN WATER: le monde ne s'est pas ouvert en 100 s")
		print("OPEN WATER: FAIL")
		quit(1)
		return
	_world = current_scene
	_stir = _world._stir
	print("OPEN WATER: in the world after %d ms, %.0f kg" % [Time.get_ticks_msec(), _motor().mass])
	_world._life._sim.call("set_untouchable", true)
	var quality := int(_options.get("quality", "2"))
	if quality != int(_world.land._quality):
		_world.land.set_quality(quality)
	print("OPEN WATER: quality %d" % _world.land._quality)
	_expect(_stir.touched.get_connections().size() == 1, "un seul auditeur de `touched`")
	_stir.touched.connect(
		func(kind: StringName, _at: Vector3, force: float, body: Node3D) -> void:
			_touched.append([kind, body == _world.player, force])
			_note("touched", kind, {"force": force, "own": body == _world.player})
	)
	_world._sound.water.heard.connect(
		func(kind: StringName, _id: int, _at: Vector3, db: float, own: bool) -> void:
			_heard.append([kind, own])
			_note("heard", kind, {"db": db, "own": own})
	)
	var at := str(_options.get("at", "6552,13308")).split_floats(",")
	await _world.travel(Vector2(at[0], at[1]), 0.0)
	_find_shore()
	process_frame.connect(_steer)
	process_frame.connect(_watch)
	if _options.has("sound"):
		_recorder = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, _recorder)
		_recorder.set_recording_active(true)
		_started = Time.get_ticks_msec()
	var parts := str(_options.get("parts", "walk,start,leap,run,night,fall,sea")).split(",")
	if "walk" in parts:
		await _dry()
		await _walk("")
		if "before" in parts:
			await _before(true)
			await _walk("-avant")
			await _before(false)
	if "start" in parts:
		await _start_swim()
	if "leap" in parts:
		await _leap()
	if "run" in parts:
		await _rush("course", "")
	if "night" in parts:
		_hour = NIGHT
		await _rush("nuit-course", "")
		await _swim_on("nuit", "")
		_hour = DAY
	if "fall" in parts:
		await _drop("chute-lac", _shore + _way() * 18.0)
	if "sea" in parts:
		var sea := str(_options.get("sea", "35523,15248")).split_floats(",")
		await _drop("chute-mer", Vector2(sea[0], sea[1]))
	process_frame.disconnect(_steer)
	process_frame.disconnect(_watch)
	for action: String in _keys:
		_press(action, false)
	var beasts := _touched.filter(func(one: Array) -> bool: return not one[1])
	print("OPEN WATER: %d events from beasts, %d map passes" % [beasts.size(), _stir.sent])
	var missed: Dictionary = load("res://audio/ambience/ambience_bank.gd").missed
	var strays := missed.keys().filter(func(sound: String) -> bool: return not missed[sound])
	print("OPEN WATER: sounds late %s, in no list %s" % [missed.keys(), strays])
	_expect(strays.is_empty(), "aucun son hors des listes")
	_expect(_white == 0, "aucune image blanche (%d)" % _white)
	if _recorder != null:
		_recorder.set_recording_active(false)
		_recorder.get_recording().save_to_wav(_folder.path_join("son.wav"))
		FileAccess.open(_folder.path_join("son.json"), FileAccess.WRITE).store_string(JSON.stringify(_told, " "))
	print("OPEN WATER: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _expect(good: bool, what: String) -> void:
	print("  %s : %s" % ["ok" if good else "RATÉ", what])
	if not good:
		_failed += 1


# --- Les scènes ---


## Au sec : ni envoi, ni variante.
func _dry() -> void:
	await _stand(8.0)
	var sent: int = _stir.sent
	await _frames(30)
	var lakes: Node3D = _world._lakes
	_expect(_stir.sent == sent and not _stir.awake, "au sec, aucun envoi")
	_expect(lakes._matter.shader == lakes.SHADER, "au sec, la nappe d'avant")


func _walk(suffix: String) -> void:
	_view = "flanc"
	_look = -0.16
	await _stand(3.0)
	var from := [_touched.size(), _heard.size()]
	_going = true
	if not await _until(func() -> bool: return _deep() > 0.02, 10.0, "le corps n'a pas atteint l'eau"):
		return
	for i in 14:
		await _frames(22)
		await _shot("marche%s-%02d" % [suffix, i])
		if _motor().swimming:
			break
	await _swim_on("nage", suffix)
	if suffix.is_empty():
		_tell(from, "à la marche", 1, 0)


func _swim_on(title: String, suffix: String) -> void:
	_going = true
	if not await _until(func() -> bool: return _motor().swimming, 8.0, "le corps ne nage pas"):
		return
	await _frames(100)
	for told: Array in [["dos", -0.42], ["flanc", -0.24], ["face", -0.1]]:
		_view = told[0]
		_look = told[1]
		await _frames(70)
		await _shot("%s%s-%s" % [title, suffix, _view])


## Flotter une seconde, puis nager : un rond à la fois, rien d'un coup.
func _start_swim() -> void:
	_view = "flanc"
	_look = -0.24
	_going = false
	await _world.travel(_shore + _way() * 14.0, _heading)
	var from := [_touched.size(), _heard.size()]
	for go in 3:
		_going = false
		if not await _until(func() -> bool: return _motor().speed < 0.05, 6.0, "le corps ne s'est pas arrêté"):
			return
		await _frames(70)
		_going = true
		var most := Vector2i.ZERO
		for i in 60:
			var before := Vector2i(_stir._stirs.size(), _count_strokes())
			await process_frame
			most = most.max(Vector2i(_stir._stirs.size(), _count_strokes()) - before)
		print("OPEN WATER: swim start %d, at most %d rings and %d strokes in one frame" % [go, most.x, most.y])
		_expect(most.x <= 1 and most.y <= 1, "départ de nage, rien d'un coup")
		await _frames(30)
		await _shot("depart-%d" % go)
	_tell(from, "aux départs de nage", -1, -1)


func _count_strokes() -> int:
	return _touched.filter(func(one: Array) -> bool: return one[0] == &"stroke" and one[1]).size()


## Trois fois : plonger, puis remonter de tout son élan et sortir de l'eau. Chaque image compte, de celle
## où le dos perce à la douzième hors de l'eau.
func _leap() -> void:
	_view = "flanc"
	_look = -0.12
	for leap in 3:
		# Remis au large : un lac se traverse en deux bonds.
		_going = false
		await _world.travel(_shore + _way() * 14.0, _heading)
		await _frames(40)
		_going = true
		_press("creature_crouch", true)
		await _frames(100)
		await _shot("plonge-%d" % leap)
		await _frames(35)
		var from := [_touched.size(), _heard.size()]
		_press("creature_crouch", false)
		_press("creature_run", true)
		_press("creature_jump", true)
		if not await _until(func() -> bool: return _motor().height - _top() > -0.75, 8.0, "le corps n'est pas remonté"):
			_press("creature_jump", false)
			_press("creature_run", false)
			return
		var out := 0
		var seen := 0
		while seen < 40 and out < 12:
			await process_frame
			seen += 1
			out += int(_motor().height > _top())
			await _shot("bond%d-%02d" % [leap, seen])
		_press("creature_jump", false)
		await _frames(20)
		await _shot("bond%d-retombe" % leap)
		_press("creature_run", false)
		_tell(from, "au bond %d" % leap, -1, -1)
		await _frames(60)


## Tomber de 15 m dans l'eau, le corps à plat, sans l'avoir touchée avant.
func _drop(title: String, at: Vector2) -> void:
	_going = false
	_view = "flanc"
	_look = -0.16
	await _world.travel(at, _heading)
	await _frames(40)
	print("OPEN WATER: %s over %.1f m of water, kind %d" % [title, _deep(), _world._water_kind(_motor().position)])
	_lift(15.0)
	var from := [_touched.size(), _heard.size()]
	await _frames(3)
	print("OPEN WATER: %s, let go %.1f m up, swimming %s" % [title, _motor().height - _top(), _motor().swimming])
	_expect(_motor().height - _top() > 10.0 and not _motor().swimming, "%s, le corps est en l'air" % title)
	await _shot(title + "-haut")
	if not await _until(func() -> bool: return _motor().height - _top() < 0.6, 12.0, "le corps n'a pas atteint l'eau"):
		return
	var plumes := 0
	for i in 24:
		plumes = maxi(plumes, _stir.burst.get_child_count())
		await _frames(1 if i < 8 else 3)
		await _shot("%s-%02d" % [title, i])
	await _frames(120)
	_tell(from, title, 1, 0)
	if _stir.burst.enabled:
		var force := 0.0
		for one: Array in _touched.slice(from[0]):
			force = maxf(force, one[2] if one[0] == &"enter" and one[1] else 0.0)
		_expect(plumes >= 1 and force > 1.0, "%s, la nappe se lève, force %.2f" % [title, force])


## Le corps, posé sur un sol imaginaire `up` m au-dessus de l'eau, fait trois pas et le sol s'en va : dès
## lors il tombe par la règle du jeu.
func _lift(up: float) -> void:
	var body: Object = _world.player.body
	var top := _top()
	var way := _way()
	body.walk_on(null, Vector2i.ZERO)
	body.set_pool(-INF, -INF)
	for i in 30:
		body.advance(way, 3.0, top + up, 1.0 / 60.0)
	body.advance(way, 3.0, top, 1.0 / 60.0)
	body.walk_on(_world.land.ground.source, _world.land.ground.anchor)


func _rush(title: String, suffix: String) -> void:
	_view = "flanc"
	_look = -0.16
	await _stand(9.0)
	var from := [_touched.size(), _heard.size()]
	_going = true
	_press("creature_run", true)
	if not await _until(func() -> bool: return _deep() > 0.02, 10.0, "le corps n'a pas atteint l'eau"):
		_press("creature_run", false)
		return
	for i in 16:
		await _frames(5)
		await _shot("%s%s-%02d" % [title, suffix, i])
	_press("creature_run", false)
	if suffix.is_empty():
		_tell(from, "à la course (%s)" % title, 1, 0)


## Les passages de la surface par le joueur : `enter` et `leave` attendus, -1 pour seulement les dire.
func _tell(from: Array, what: String, enters: int, leaves: int) -> void:
	var count := func(list: Array, since: int, kind: StringName) -> int:
		return list.slice(since).filter(func(one: Array) -> bool: return one[0] == kind and one[1]).size()
	var told := {}
	for kind: StringName in [&"enter", &"leave", &"stroke"]:
		told[kind] = [count.call(_touched, from[0], kind), count.call(_heard, from[1], kind)]
	print("OPEN WATER: %s, [signal, son] %s" % [what, told])
	if enters >= 0:
		_expect(told[&"enter"] == [enters, enters], "%s, l'entrée une seule fois, et entendue une fois" % what)
		_expect(told[&"leave"] == [leaves, leaves], "%s, aucune sortie" % what)


## L'eau d'aujourd'hui sans les ondes, puis retour.
func _before(on: bool) -> void:
	var lakes: Node3D = _world._lakes
	_world._stir = null if on else _stir
	lakes._stir = null if on else _stir
	_stir.clear()
	if on:
		lakes._matter.shader = lakes.SHADER
	await _frames(2)


# --- Le corps ---


## Immobile, `back` mètres avant l'eau, tourné vers elle.
func _stand(back: float) -> void:
	_going = false
	await _world.travel(_shore - _way() * back, _heading)
	# De loin, le sol lu est plus grossier : la rive trouvée peut être à quelques mètres de la vraie.
	var here: Vector2 = _motor().position
	var gone := 0.0
	while _depth(here + _way() * gone) <= 0.02 and gone < 60.0:
		gone += 0.1
	if absf(gone - back) > 1.0:
		_shore += _way() * (gone - back)
		await _world.travel(_shore - _way() * back, _heading)
	print("OPEN WATER: water %.1f m ahead (asked %.1f)" % [gone, back])
	await _frames(50)


func _way() -> Vector2:
	return Vector2(sin(_heading), cos(_heading))


## La rive la plus proche où l'on entre à pied sec : 0,6 m d'eau à 4 m, plus de 2 m à 16 m, sans falaise.
func _find_shore() -> void:
	var home := Vector2(_world.land.ground.anchor) * float(_world.STEP)
	var here: Vector2 = _world.player.motor.position
	var best := INF
	for ring in 40:
		for k in 24:
			var at := here + Vector2.from_angle(TAU * k / 24.0) * ring * 3.0
			if _depth(at) != 0.0:
				continue
			for turn in 16:
				var heading := TAU * turn / 16.0
				var way := Vector2(sin(heading), cos(heading))
				if _depth(at + way) <= 0.0 or _depth(at + way * 16.0) < 2.0:
					continue
				var ground: Node3D = _world.land.ground
				var back := at - way * 9.0
				var tall: float = ground.height(back.x, back.y) - ground.height(at.x, at.y)
				var score := absf(_depth(at + way * 4.0) - 0.6) + 0.2 * absf(tall - 0.8) + ring * 0.01
				if score < best and _depth(back) == 0.0:
					best = score
					_shore = at + home
					_heading = heading
	_expect(is_finite(best), "une rive où entrer")
	print("OPEN WATER: shore %s, heading %.2f, score %.2f" % [_shore, _heading, best])


## Eau à cette place (m), 0 au sec.
func _depth(at: Vector2) -> float:
	var level: float = _world._water_over(at)
	return level - _world.land.ground.height(at.x, at.y) if is_finite(level) else 0.0


func _deep() -> float:
	return _depth(_motor().position)


func _top() -> float:
	var level: float = _world._water_over(_motor().position)
	return level if is_finite(level) else INF


func _motor() -> RefCounted:
	return _world.player.motor


func _note(what: String, kind: StringName, more: Dictionary) -> void:
	if _recorder != null:
		_told.append({"s": (Time.get_ticks_msec() - _started) / 1000.0, "what": what, "kind": String(kind)}.merged(more))


## Une image de plus d'une seconde se note avec son heure.
func _watch() -> void:
	var now := Time.get_ticks_msec()
	if _last_ms > 0 and now - _last_ms > 1000:
		var when := "" if _world.get("is_open") == true else ", in a trip"
		print("OPEN WATER: LONG FRAME %.1f s at %s%s" % [(now - _last_ms) / 1000.0, Time.get_time_string_from_system(), when])
	_last_ms = now


## L'heure, le regard et la marche, avant chaque image du jeu.
func _steer() -> void:
	if _world.get("is_open") != true:
		return
	_world._life._sim.call("force_hour", _hour)
	_world._camera.yaw = _heading + PI + VIEWS[_view][0]
	_world._camera.pitch = _look
	_world._camera._looked = 0.0
	for told: Array in VIEWS.values():
		_press(told[1], _going and told[1] == VIEWS[_view][1])


func _new_life() -> void:
	var open_world: GDScript = load("res://world/open_world.gd")
	var body := Marshalls.raw_to_base64(ClassDB.class_call_static("CreatureBody", "sample", 4))
	var life := {
		"age": open_world.AGE,
		"version": open_world.SAVE_VERSION,
		"seed": str(_options.get("seed", "1")),
		"site": open_world.HOME,
		"lineage": 0,
		"temper": 1,
		"cell": "",
		"born": body,
		"body": body,
		"trame": {},
	}
	open_world.book(_record).write(life)


func _press(action: String, down: bool) -> void:
	if _keys.get(action, false) == down:
		return
	_keys[action] = down
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			var event: InputEventKey = bound.duplicate()
			event.pressed = down
			Input.parse_input_event(event)
			return


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## Attend `done`, au plus `patience` secondes **de jeu** : une image compte pour un dixième de seconde au
## plus, donc un gel de la machine n'épuise rien. Faux si rien n'est venu : c'est dit (`what`), et compté
## raté. Ce qui suivrait n'aurait pas de sens : la scène s'arrête là.
func _until(done: Callable, patience: float, what: String) -> bool:
	var spent := 0.0
	while not done.call():
		if spent > patience:
			_expect(false, "%s en %.0f s de jeu : scène arrêtée, rien à en conclure" % [what, patience])
			return false
		await process_frame
		spent += minf(root.get_process_delta_time(), 0.1)
	return true


## Le chargement, lui, prend un temps réel : des fils de calcul, pas des images.
func _opened(patience: float) -> bool:
	var since := Time.get_ticks_msec()
	while current_scene == null or current_scene.get("is_open") != true:
		if Time.get_ticks_msec() - since > patience * 1000.0:
			return false
		await process_frame
	return true


func _shot(title: String) -> void:
	if _recorder != null:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_jpg(_folder.path_join(title + ".jpg"), 0.9)
	image.resize(32, 18, Image.INTERPOLATE_TRILINEAR)
	var clear := 0.0
	for i in 576:
		clear += image.get_pixel(i % 32, i / 32).get_luminance() / 576.0
	if clear > 0.85:
		_white += 1
		print("OPEN WATER: WHITE %s (%.2f)" % [title, clear])
	print(
		"OPEN WATER: %s, %.2f m of water, %.1f m/s, body %.2f m off the surface, awake %s"
		% [title, _deep(), _motor().speed, _motor().height - _top(), _stir.awake]
	)
