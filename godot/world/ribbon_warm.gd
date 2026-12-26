extends "res://world/ribbon_pilot.gd"
## Journal du préchargement (`docs/systemes/prechargement.md`), `--ribbon=warm` : l'attente, puis
## une minute de marche depuis le lieu de naissance, commande tenue comme par un joueur. Chaque image
## longue est écrite avec ce qui a pu la causer : pipelines compilés, morceau de sol, bête, duvet, eau.
##
## `--ribbon-out=<dossier>` : y écrit `frames.csv`, `attente.png` et `marche.png` (après la mesure).
## `--ribbon-seconds=60` : durée de la marche.

const LONG := 33.0
## Sur ce chemin (m) la marche évite la mer, les lacs et les versants.
const AHEAD := 330.0
const HEADINGS := 48
const FIELDS := "phase,t_s,frame_ms,script_ms,draw_ms,ground_us,herds_us,pipelines,why"

var _seconds := 60.0
var _since := Time.get_ticks_usec()
var _was_open := false
var _walked := 0.0
var _pre := 0
var _script := 0.0
var _draw := 0.0
var _pipes := {}
var _log := PackedStringArray([FIELDS])
var _long := {"wait": 0, "walk": 0}
var _worst := {"wait": 0.0, "walk": 0.0}
var _count := {"wait": 0, "walk": 0}
var _opened := 0.0
var _placed := 0
var _kinds := 0
var _lake_nodes := 0
var _laid := 0
var _pictured := false


func _init(world: Node3D, mode: String) -> void:
	super(world, mode)
	ruled = true
	solid = true
	process_priority = -1000
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--ribbon-seconds="):
			_seconds = float(argument.get_slice("=", 1))
	_pipes = ShaderWarmup.compilations()
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)


## La naissance, et le cap le plus plat et le plus sec autour d'elle.
func find_line(source: Object) -> void:
	start = Vector2(source.call("home_mm", _world.HOME)) / 1000.0
	var lakes: Array = source.call("lakes")
	var best := INF
	for k in HEADINGS:
		var way := Vector2.from_angle(TAU * k / HEADINGS)
		var cost := 0.0
		var was := INF
		for metres in range(0, int(AHEAD), 6):
			var at := start + way * metres
			var high: float = (
				source.call("height_mm", int(at.x * 1000.0), int(at.y * 1000.0)) / 1000.0
			)
			cost += 0.0 if was == INF else pow((high - was) / 6.0, 2.0)
			cost += 5.0 if high < 0.3 or _is_wet(lakes, at, high) else 0.0
			was = high
		if cost < best:
			best = cost
			course = way
	print("WARM: walk from %s heading %.0f" % [start, rad_to_deg(course.angle())])


func _is_wet(lakes: Array, at: Vector2, high: float) -> bool:
	for lake: Dictionary in lakes:
		if high < lake.level + 0.2 and Rect2(lake.corner * 48, lake.size * 48).has_point(at):
			return true
	return false


func drive(_delta: float) -> void:
	_world.player.wish = course
	_world.player.wish_speed = _world.player.motor.cruise_speed
	_world._camera.yaw = atan2(-course.x, -course.y)


func _on_pre_draw() -> void:
	_pre = Time.get_ticks_usec()
	_script = (_pre - _since) / 1000.0


func _on_post_draw() -> void:
	_draw = (Time.get_ticks_usec() - _pre) / 1000.0


func _process(_delta: float) -> void:
	if _over:
		return
	var now := Time.get_ticks_usec()
	var frame := (now - _since) / 1000.0
	_since = now
	var phase := "walk" if _was_open else "wait"
	var why := _causes()
	_count[phase] += 1
	_worst[phase] = maxf(_worst[phase], frame)
	if frame > LONG:
		_long[phase] += 1
		if _was_open or frame > 150.0:
			print(
				(
					"WARM: %s %.2f s, %.0f ms (script %.0f, draw %.0f): %s"
					% [phase, now / 1.0e6, frame, _script, _draw, why]
				)
			)
	var land: Node3D = _world.land
	var ground: Node3D = land.ground if land != null else null
	_log.append(
		(
			"%s,%.3f,%.1f,%.1f,%.1f,%d,%d,%s"
			% [
				phase,
				now / 1.0e6,
				frame,
				_script,
				_draw,
				ground.spent if ground != null else 0,
				_world._herds.spent,
				why
			]
		)
	)
	if _was_open:
		_walked += frame / 1000.0
		if _walked > _seconds:
			_finish()
	elif _world.is_open:
		_was_open = true
		_opened = now / 1.0e6
		print("WARM: open after %.1f s" % _opened)
	elif not _pictured and not _out.is_empty() and now > 9.0e6:
		_pictured = true
		_photo("attente.png")


## Ce qui a changé depuis l'image d'avant : compte de pipelines, puis noms.
func _causes() -> String:
	var found := PackedStringArray()
	var pipes := ShaderWarmup.compilations()
	var total := 0
	for key: String in pipes:
		var more: int = pipes[key] - _pipes[key]
		# Ceux de `specialization` se compilent en fond et n'arrêtent pas l'image.
		if more > 0:
			found.append("%s+%d" % [key, more])
			total += more
	_pipes = pipes
	var placed := 0
	var downs := 0
	for beast: RefCounted in _world._herds._beasts.values():
		placed += int(beast.placed)
		downs += int(beast.downy)
	if placed > _placed:
		found.append("beast placed")
	if downs > 0:
		found.append("down growing")
	_placed = placed
	if _world._herds._kinds.size() > _kinds:
		found.append("species body asked")
	_kinds = _world._herds._kinds.size()
	if _world._lakes != null and _world._lakes.get_child_count() > _lake_nodes:
		_lake_nodes = _world._lakes.get_child_count()
		found.append("lake")
	if _world.land != null and _world.land.ground != null:
		var shown: int = (
			_world.land.ground.chunks[0].size() + _world.land.ground.chunks[1].size() * 100
		)
		if shown != _laid:
			found.append("ground chunk")
		_laid = shown
	return "%d,%s" % [total, " ".join(found)]


func _finish() -> void:
	_over = true
	print(
		(
			(
				"WARM: wait %.1f s (%d frames, %d over 33 ms, worst %.0f ms); walk %.0f s"
				+ " (%d frames, %d over 33 ms, worst %.0f ms)"
			)
			% [
				_opened,
				_count.wait,
				_long.wait,
				_worst.wait,
				_walked,
				_count.walk,
				_long.walk,
				_worst.walk
			]
		)
	)
	if not _out.is_empty():
		var file := FileAccess.open(_out.path_join("frames.csv"), FileAccess.WRITE)
		file.store_string("\n".join(_log))
		file.close()
		await _photo("marche.png")
	get_tree().quit()


func _photo(file: String) -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(file))
