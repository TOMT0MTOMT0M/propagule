extends "res://world/ribbon_pilot.gd"
## Pilote de preuve des lacs : le corps part d'une rive, entre dans l'eau et nage vers le large.
## `--ribbon=lake` rend une ligne par seconde (sol, niveau, profondeur, allure) et un verdict.
##
## - `--lake=<numéro>` : le lac ; sans lui, le plus proche de `--at=`, sinon le premier ;
## - `--ribbon-heading=` : le cap de la nage, en degrés depuis l'est vers le sud ;
## - `--ribbon-out=<dossier>` : les images. De la rive, à la nage, à ras de l'eau, d'une hauteur,
##   puis la même vue avant et après un recentrage, temps arrêté ;
## - `--lake-eye=<x>,<y>,<haut>,<cap>,<plongée>[/…]` : ces vues seulement, chacune d'une place
##   du monde (m), `haut` sur le sol ou l'eau, angles en degrés. Corps à `--at=` ou sur la rive.

const OpenLakes := preload("res://world/open_lakes.gd")
## Secondes de nage, et eau qu'il faut avoir sous soi (m).
const SWIM := 14.0
const DEEP := 2.0
## Tolérance entre le niveau lu par le corps et celui de la carte (m).
const SAME := 0.001

var _lake: OpenLakes.Lake
var _swum := 0.0
var _deepest := 0.0
var _afloat := 0
var _wrong := 0
var _going := false
var _told := 0


func find_line(source: Object) -> void:
	# Comptés par le fil des nappes, juste après la carte.
	var list: Array = source.call("lakes")
	while list.is_empty():
		OS.delay_msec(10)
		list = source.call("lakes")
	var asked: Dictionary = list[int(_option("lake", "0"))]
	var middle := (Vector2(asked.corner) + Vector2(asked.size) * 0.5) * OpenLakes.CELL
	# Depuis le milieu, à reculons, jusqu'au premier sol franchement sec.
	var level: float = asked.level
	start = middle
	for i in 2000:
		var mm := Vector2i((start * 1000.0).round())
		if source.call("height_mm", mm.x, mm.y) / 1000.0 > level + 0.6:
			break
		start -= course
	print("RUBAN: lake %s, shore at %s" % [asked, start])


func drive(delta: float) -> void:
	var body: Node3D = _world.player
	if not _started:
		_started = true
		_play()
	body.wish = course if _going else Vector2.ZERO
	body.wish_speed = body.motor.cruise_speed
	if _going:
		_note(delta)


func _option(title: String, usual: String) -> String:
	return _world.options.get(title, usual)


func _play() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var lakes: OpenLakes = _world._lakes
	var here: Vector2 = _world.player.motor.position
	_lake = lakes.lakes[0]
	for lake in lakes.lakes:
		if _option("lake", "") == str(lake.number):
			_lake = lake
			break
		if not _world.options.has("lake") and lakes._gap(lake, here) < lakes._gap(_lake, here):
			_lake = lake
	print("RUBAN: lake %d, level %.3f m, from %s" % [_lake.number, _lake.level, _world.place_mm()])
	await _frames_go(150)
	if _world.options.has("lake-eye"):
		await _look()
		get_tree().quit()
		return
	await _save("1-rive")
	_going = true
	while _swum < SWIM:
		await get_tree().process_frame
	await _save("2-nage")
	if _world.options.has("pool"):
		await _pool()
		get_tree().quit()
		return
	_going = false
	var good := _deepest >= DEEP and _afloat > 0 and _wrong == 0
	print(
		(
			"RUBAN: %s lake, swam %.0f s, deepest %.2f m, afloat %d frames, wrong level %d"
			% ["PASS" if good else "FAIL", _swum, _deepest, _afloat, _wrong]
		)
	)
	_freeze()
	var at: Vector2 = _world.player.motor.position
	_aim(at + course.orthogonal() * 6.0, 0.35, atan2(course.y, course.x), -0.02)
	await _frames_go(60)
	await _save("3-ras")
	_aim(at - course * 60.0, 45.0, atan2(course.y, course.x), -0.32)
	await _frames_go(60)
	await _save("4-hauteur")
	await _pair()
	print("RUBAN: lake done, end %s" % _world.place_mm())
	get_tree().quit()


## Une image par seconde de nage : ce que le corps lit, contre ce que la carte dit.
func _note(delta: float) -> void:
	_swum += delta
	var body: Node3D = _world.player
	var at: Vector2 = body.motor.position
	var bed: float = _world.land.ground.height(at.x, at.y)
	var level: float = body.water_level
	var deep := maxf(level - bed, 0.0) if level > -INF else 0.0
	_deepest = maxf(_deepest, deep)
	_afloat += int(body.motor.swimming)
	# Loin des bras : au milieu du lac, la nappe est exactement au niveau de la carte.
	if deep > DEEP and absf(level - _lake.level) > SAME:
		_wrong += 1
	if int(_swum) >= _told:
		_told += 1
		print(
			(
				"RUBAN: lake t %.1f, at %s, bed %.2f, level %.2f, deep %.2f, body %.2f, swimming %s, %.1f m/s"
				% [
					_swum,
					_world.place_mm(),
					bed,
					level,
					deep,
					body.global_position.y,
					body.motor.swimming,
					body.motor.speed
				]
			)
		)


func _look() -> void:
	_freeze()
	var home := Vector2(_world.land.ground.anchor) * float(_world.land.ground.STEP)
	var views := _option("lake-eye", "").split("/")
	for i in views.size():
		var part := views[i].split_floats(",")
		_aim(Vector2(part[0], part[1]) - home, part[2], deg_to_rad(part[3]), deg_to_rad(part[4]))
		await _frames_go(90)
		await _save("vue-%d" % (i + 1))
	print("RUBAN: lake views done")


## Le monde s'arrête, l'œil est libre.
func _freeze() -> void:
	_over = true
	_world.is_open = false


func _aim(at: Vector2, up: float, heading: float, dive: float) -> void:
	var ground: float = _world.land.ground.height(at.x, at.y)
	var eye: Camera3D = _world.land.walker.camera
	var y := maxf(maxf(ground, 0.0), _world._lakes.level_at(at)) + up
	var way := Vector3(cos(heading) * cos(dive), sin(dive), sin(heading) * cos(dive))
	eye.global_transform = Transform3D(Basis.looking_at(way), Vector3(at.x, y, at.y))


func _frames_go(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## ESSAI : plusieurs corps, l'un après l'autre, à la même place ; de profil, puis de derrière.
func _pool() -> void:
	const Looks := preload("res://creature/scripts/skin_presets.gd")
	const SIZES := {3: 1.0, 4: 0.44, 5: 0.42, 6: 0.62}
	_freeze()
	_world.player.visible = false
	var at: Vector2 = _world.player.motor.position
	for asked: String in _option("pool", "").split(","):
		var body: Node3D = _world.player.get_script().new()
		var title := asked
		if asked.is_valid_int():
			var look: Dictionary = Looks.walker(int(asked))
			for key: String in Looks.SIZES:
				if look["skin"].has(key):
					look["skin"][key] *= SIZES[int(asked)]
			body.grow(CreatureBody.sample(int(asked)), look)
		else:
			var folder := asked.get_base_dir()
			title = "e" + asked.get_file().get_basename()
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/species.json"))
			for entry: Dictionary in data["species"]:
				if str(entry["recipe"]) == asked.get_file():
					body.species_seed = int(entry["seed"])
					body.grow(FileAccess.get_file_as_bytes(asked), Looks.species(entry, 0.85 * pow(float(entry["mass_g"]) / float(data["player"]["mass_g"]), 1.0 / 3.0)))
		while not body.is_grown():
			await get_tree().process_frame
		_world.add_child(body)
		body.setup(at, atan2(course.x, course.y))
		for i in 150:
			var here: Vector2 = body.motor.position
			var bed: float = _world.land.ground.height(here.x, here.y)
			body.body.set_water(_lake.level - bed)
			body.water_level = _lake.level
			body.bed_level = bed
			body.wish = course
			body.wish_speed = body.motor.cruise_speed
			body.advance(1.0 / 60.0)
			await get_tree().process_frame
		var spot: Vector2 = body.motor.position
		var far: float = 1.1 + 2.1 * absf(body.plan.bones[body.plan.head].tail.z - (body.plan.bones[body.plan.tail[-1]].tail.z if not body.plan.tail.is_empty() else 0.0))
		var middle := spot - course * 0.1 * far
		_aim(middle + course.orthogonal() * far, 0.16 * far, atan2(-course.orthogonal().y, -course.orthogonal().x), -0.13)
		await _frames_go(45)
		await _save(title + "-profil")
		_aim(spot - course * far * 1.15 + course.orthogonal() * 0.25 * far, 0.38 * far, atan2(course.y, course.x) - 0.2, -0.33)
		await _frames_go(45)
		await _save(title + "-derriere")
		print("RUBAN: pool %s far %.2f feet %.3f level %.3f" % [title, far, body.motor.height, _lake.level])
		body.queue_free()
	print("RUBAN: pool done")
