extends "res://world/ribbon_pilot.gd"
## Pilote de preuve des troncs : `--ribbon=trunk [--at=<x>,<y>] [--ribbon-out=<dossier>]`. Au départ
## donné, sinon sur une rive boisée, il cherche un arbre à l'approche dégagée et lance le corps
## dessus au sprint, de front puis de biais. Une ligne par essai et un verdict.
##
## - `birth` : le corps naît sans toucher un tronc ;
## - `front` : il s'arrête contre le tronc, sans y entrer, et son souffle ne remonte pas au choc ;
## - `graze` : il glisse le long et continue ;
## - `eye` : pendant tout cela, l'œil de la caméra n'est jamais dans un tronc.

## Lieu de départ : une rive de lac boisée.
const WOODED := "two_water_lake"
const RUN_UP := 9.0
const REACH := 70.0
## Rayon à 1 m du sol qu'il faut au tronc de l'essai (m).
const THICK := 0.12
const SECONDS := 5.0
## Enfoncement toléré dans un tronc (m).
const DEEP := 0.03

var _good := true
var _eye_in := 0
var _frames_seen := 0


func _init(world: Node3D, mode: String) -> void:
	super(world, mode)
	ruled = true
	solid = true


func find_line(source: Object) -> void:
	start = Vector2(source.call("home_mm", WOODED) as Vector2i) / 1000.0


func drive(_delta: float) -> void:
	if not _started:
		_started = true
		_play()
	if _over:
		return
	_frames_seen += 1
	var eye: Vector3 = _world.land.walker.camera.global_position
	for trunk: Vector3 in _world.land.woods.obstacles(Vector2(eye.x, eye.z), 2.0):
		if Vector2(trunk.x, trunk.y).distance_to(Vector2(eye.x, eye.z)) < trunk.z:
			_eye_in += 1


func _play() -> void:
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
	var body: Node3D = _world.player
	_tell("birth", _gap(body.motor.position) > 0.0, "%.2f m to the closest trunk" % _gap(body.motor.position))
	await _wait(1.0)
	var line := _approach(body.motor.position)
	if line.is_empty():
		_tell("front", false, "no trunk with a clear approach within %.0f m" % REACH)
	else:
		await _charge("front", line, 0.0)
		await _charge("graze", line, line.wide + _world._trunks.walk_of(body).girth * 0.6)
	_tell("eye", _eye_in == 0, "%d frames of %d inside a trunk" % [_eye_in, _frames_seen])
	_over = true
	print("RUBAN: %s trunk, all trials" % ("PASS" if _good else "FAIL"))
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _tell(trial: String, good: bool, told: String) -> void:
	_good = _good and good
	print("RUBAN: %s trunk %s, %s" % ["PASS" if good else "FAIL", trial, told])


## Du point au bord du tronc le plus proche, à 1 m du sol ; 99 s'il n'y en a pas.
func _gap(at: Vector2) -> float:
	var least := 99.0
	for trunk: Vector3 in _world.land.woods.obstacles(at, 12.0):
		least = minf(least, Vector2(trunk.x, trunk.y).distance_to(at) - trunk.z)
	return least


## Un gros tronc, et le cap d'une approche plate, sèche et sans autre arbre jusqu'après lui.
func _approach(from: Vector2) -> Dictionary:
	var land: Node3D = _world.land
	var list := Array(land.woods.obstacles(from, REACH))
	list.sort_custom(
		func(a: Vector3, b: Vector3) -> bool:
			return (
				Vector2(a.x, a.y).distance_squared_to(from) < Vector2(b.x, b.y).distance_squared_to(from)
			)
	)
	for trunk: Vector3 in list:
		if trunk.z < THICK:
			continue
		var at := Vector2(trunk.x, trunk.y)
		for k in 16:
			var way := Vector2.from_angle(TAU * k / 16.0)
			var begin := at - way * RUN_UP
			var rise: float = land.ground.height(at.x, at.y) - land.ground.height(begin.x, begin.y)
			if absf(rise) > RUN_UP * 0.12 or land.depth_at(begin) > 0.0 or land.depth_at(at) > 0.0:
				continue
			var clear := true
			for other: Vector3 in list:
				var spot := Vector2(other.x, other.y)
				if other == trunk:
					continue
				var along := clampf((spot - begin).dot(way), -1.5, RUN_UP + 6.0)
				if spot.distance_to(begin + way * along) < other.z + 1.8:
					clear = false
					break
			if clear:
				return {"at": at, "way": way, "wide": trunk.z}
	return {}


func _charge(trial: String, line: Dictionary, aside: float) -> void:
	var body: Node3D = _world.player
	var way: Vector2 = line.way
	var begin: Vector2 = line.at - way * RUN_UP + way.orthogonal() * aside
	body.move_to(begin, atan2(way.x, way.y))
	body.rig._hiring = false
	_world._tread()
	_world._camera.snap()
	_world._camera.face(atan2(way.x, way.y))
	for i in 20:
		body.wish = Vector2.ZERO
		await get_tree().process_frame
	var fastest := 0.0
	var least := 99.0
	var breath: float = body.motor.breath
	var gained := 0.0
	var since := 0.0
	var shot := false
	while since < SECONDS:
		body.wish = way
		body.wish_speed = body.motor.top_speed
		await get_tree().process_frame
		since += get_process_delta_time()
		fastest = maxf(fastest, body.motor.speed)
		least = minf(least, body.motor.position.distance_to(line.at) - line.wide)
		# Une image de repos rend peu : un bond veut dire que le corps a été remis à neuf.
		gained = maxf(gained, body.motor.breath - breath)
		breath = body.motor.breath
		if not shot and not _out.is_empty() and least < 1.6:
			shot = true
			await _save(trial)
	var past: float = (body.motor.position - line.at).dot(way)
	var told := (
		"trunk %.2f m, top %.1f m/s, end %.2f m/s, closest %.2f m, %.1f m past, breath jump %.3f"
		% [line.wide, fastest, body.motor.speed, least, past, gained]
	)
	var stopped: bool = past < 0.0 and body.motor.speed < 0.4
	var good: bool = fastest > 2.0 and least > -DEEP and gained < 0.05
	_tell(trial, good and (stopped if trial == "front" else past > 2.0), told)
	if not _out.is_empty():
		await _save(trial + "-fin")
