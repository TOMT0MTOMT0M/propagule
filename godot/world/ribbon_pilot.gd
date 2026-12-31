extends Node
## Pilote de preuve du ruban (spec 020) : le corps court tout droit, à 6,6 m/s puis à 20 m/s, à
## travers des recentrages. `--ribbon-heading=` change le cap, en degrés depuis l'est vers le sud.
##
## - `run` : écrit chaque image dans `--ribbon-out=<csv>` (durée, retards, trous) et rend une ligne
##   `RUBAN: PASS …` ou `RUBAN: FAIL …`. `--ribbon-length=N` raccourcit l'essai (4 000 m par
##   défaut, un peu moins de quatre minutes) ;
##   `--ribbon-speed=N` tient N m/s d'un bout à l'autre : le verdict, marqué `geometry`, ne juge
##   alors que les trous et l'égalité des hauteurs, ni les images longues ni les retards ;
##   `--ribbon-passes` écrit aussi `<csv>.passes.jsonl`, le détail de chaque image
##   (`ribbon_passes.gd`), `--ribbon-hour=0.5` tient l'heure du jeu (0 à 3 ; sans elle, la journée ne
##   démarre pas et le soleil reste à 14° ; à 0,5 il est au plus haut, vers 28°), et `--ribbon-cut=<nom>,…` éteint un suspect, pour une contre-épreuve ;
## - `shots` : six vues prises en marche dans `--ribbon-out=<dossier>`, et une paire avant et après
##   recentrage, temps arrêté ; `--ribbon-views=N` en prend moins, sans la paire ;
## - `still` : à `--ribbon-views` endroits, temps arrêté, la même vue avec le sol dans la passe des
##   objets immobiles (deux témoins) puis dans celle des objets qui bougent ;
## - `check` : compare en 10 000 points la carte, le rayon physique et `height_mm` ; avec
##   `--ribbon-out=<dossier>`, une image du départ d'abord ;
## - `cuts` : à l'arrêt, temps de carte par famille ; `scripts` : temps de chaque script (`ribbon_cuts.gd`) ;
## - `walk` : la règle de pente, seule à mener le corps (`ribbon_walk.gd`).

const Cuts := preload("res://world/ribbon_cuts.gd")
const Passes := preload("res://world/ribbon_passes.gd")
const WALK := 6.6
const FAST := 20.0
## Mètres à l'allure lente.
const SLOW_FOR := 330.0
## La plus longue ligne droite au sec de la carte est cherchée jusque-là (m).
const LONGEST := 4000
## Les premières secondes ne comptent pas (spec 020).
const SETTLE := 5.0
const LONG_FRAME := 33.3
const HOLE := 0.05
## Au-delà, le rayon a trouvé une collision qui n'est pas celle du sol vu.
const APART := 0.02
const PROBES: Array[float] = [0.0, 10.0, 40.0]
const POINTS := 10000
const VIEWS := 6
const CLOSE_MM := 5.0
const COLUMNS := "t_s,frame_ms,metres,laying_us,late_near,late_fine,late_wide,hole,moved"

var course := Vector2.RIGHT
var start := Vector2.ZERO
## Vrai si la règle de pente mène le corps ; ici, le pilote le pousse lui-même.
var ruled := false
## Vrai si les troncs arrêtent le corps : sinon l'essai mesure le terrain seul.
var solid := false

var _world: Node3D
var _mode := "run"
var _out := ""
var _length := 4000.0
var _views := VIEWS
## Le cap est donné par `--ribbon-heading=`.
var _aimed := false
var _started := false
## Heure du jeu tenue ; négative : pas de journée, soleil à 14°.
var _hour := -1.0
var _over := false
var _clock := 0.0
var _gone := 0.0
var _speed := WALK
## Allure imposée ; 0 : les deux allures réelles.
var _forced := 0.0
## Points lus avant que leur sol ou leur dalle arrive : un retard, pas un trou.
var _early := 0
## Écart au calcul de Rust (m).
var _off := 0.0
var _frames: Array[float] = []
var _rows := PackedStringArray([COLUMNS])
var _holes := 0
var _worst_gap := 0.0
var _late_near := 0
var _late_wide := 0
var _bare_slabs := 0
## Images dont la pose dépasse le budget du sol, et la pire (µs).
var _heavy := 0
var _heaviest := 0
var _last_usec := 0
var _last_moves := 0
var _waits: Array[Array] = [[], []]
var _passes: Passes
var _cuts := PackedStringArray()


func _init(world: Node3D, mode: String) -> void:
	_world = world
	_mode = mode
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--ribbon-out="):
			_out = argument.trim_prefix("--ribbon-out=")
		elif argument.begins_with("--ribbon-length="):
			_length = float(argument.trim_prefix("--ribbon-length="))
		elif argument.begins_with("--ribbon-heading="):
			course = Vector2.from_angle(deg_to_rad(float(argument.get_slice("=", 1))))
			_aimed = true
		elif argument.begins_with("--ribbon-views="):
			_views = int(argument.get_slice("=", 1))
		elif argument.begins_with("--ribbon-speed="):
			_forced = float(argument.trim_prefix("--ribbon-speed="))
			_speed = _forced
		elif argument.begins_with("--ribbon-cut="):
			_cuts = argument.get_slice("=", 1).split(",")
		elif argument.begins_with("--ribbon-hour="):
			_hour = float(argument.get_slice("=", 1))
		elif argument == "--ribbon-passes":
			_passes = Passes.new()
			add_child(_passes)


## Lit le départ, et le cap s'il n'est pas donné, sur la carte du moment ; elle doit être prête.
func find_line(source: Object) -> void:
	var line: Dictionary = source.call("dry_line", LONGEST)
	if line.is_empty():
		push_error("RUBAN: no dry line on this map")
		return
	start = line.at
	if not _aimed:
		course = Vector2.from_angle(line.course)
	print(
		(
			"RUBAN: line from %.0f,%.0f heading %.0f, dry for %.0f m"
			% [start.x, start.y, rad_to_deg(line.course), line.long]
		)
	)


## Appelé par le monde à chaque image, à la place des commandes du joueur.
func drive(delta: float) -> void:
	var body: Node3D = _world.player
	var motor: RefCounted = body.motor
	if not _started:
		_started = true
		if _hour >= 0.0:
			_world._life.now = {"hour": _hour}
			_world._light.runs = true
		_last_usec = Time.get_ticks_usec()
		_world.land.ground.laid.connect(_on_laid)
		_cut()
		if _mode == "shots":
			_take_shots()
		elif _mode == "still":
			_take_stills()
		elif _mode == "check":
			_check()
		elif _mode in ["cuts", "scripts"]:
			var cuts := Cuts.new()
			add_child(cuts)
			cuts.begin(_world, _passes)
		print("RUBAN: start %s at %s" % [_mode, _world.place_mm()])
	if _mode in ["check", "cuts", "scripts"] or _over:
		body.wish = Vector2.ZERO
		return
	if _mode == "run":
		_measure()
	# Le corps court à son allure ; ce qui manque pour tenir celle de l'essai lui est ajouté.
	body.wish = course
	body.wish_speed = minf(_speed, motor.top_speed)
	var missing: float = _speed - motor.speed * maxf(motor.forward().dot(course), 0.0)
	motor.position += course * missing * delta
	body.body.shift_to(motor.position)
	_gone += _speed * delta


## Éteint un suspect (contre-épreuve de mesure, jamais un réglage du jeu).
func _cut() -> void:
	var land: Node3D = _world.land
	for name_cut in _cuts:
		match name_cut:
			"sdfgi":
				land._environment.sdfgi_enabled = false
			"shadow":
				land._sun.shadow_enabled = false
			"body":
				_world.player.visible = false
			"relief", "hex", "rich":
				var key: String = {
					"relief": "ground_relief", "hex": "hex_tiling", "rich": "rich_ground"
				}[name_cut]
				land.ground.near_material.set_shader_parameter(key, false)
			_:
				push_error("RUBAN: unknown cut " + name_cut)
		print("RUBAN: cut " + name_cut)


func _on_laid(ring: int, waited: float) -> void:
	_waits[ring].append(waited)


func _measure() -> void:
	var now := Time.get_ticks_usec()
	var frame := (now - _last_usec) / 1000.0
	_last_usec = now
	_clock += frame / 1000.0
	_speed = _forced if _forced > 0.0 else (WALK if _gone < SLOW_FOR else FAST)
	var ground: Node3D = _world.land.ground
	var hole := _probe(ground)
	var missing: Vector3i = ground.missing()
	var moved: bool = _world.moves != _last_moves
	_last_moves = _world.moves
	if _clock > SETTLE:
		_frames.append(frame)
		_late_near += int(missing.x > 0)
		_late_wide += int(missing.z > 0)
		_holes += int(hole)
		_heavy += int(ground.spent > ground.BUDGET)
		_heaviest = maxi(_heaviest, ground.spent)
		_bare_slabs += int(ground.slabs_ready(_world.player.motor.position) < 9)
	_rows.append(
		(
			"%.3f,%.2f,%.1f,%d,%d,%d,%d,%d,%d"
			% [
				_clock,
				frame,
				_gone,
				ground.spent,
				missing.x,
				missing.y,
				missing.z,
				int(hole),
				int(moved)
			]
		)
	)
	if _passes != null:
		var eye: Vector3 = _world.land.walker.camera.global_position
		_passes.note(
			{
				"t": _clock,
				"at": _gone,
				"laying": ground.spent / 1000.0,
				"x": eye.x,
				"y": eye.y,
				"z": eye.z
			}
		)
	if _gone >= _length:
		_over = true
		_report()


## Rayons vers le bas sous le corps et devant lui : un sol, à la hauteur que la carte annonce.
func _probe(ground: Node3D) -> bool:
	var space := _world.get_world_3d().direct_space_state
	var out := false
	for ahead in PROBES:
		var at: Vector2 = _world.player.motor.position + course * ahead
		if not ground.bears(at):
			_early += int(_clock > SETTLE)
			continue
		# Sur un point de la carte : le calcul de Rust doit y tomber juste.
		at = at.snapped(Vector2.ONE * 0.375)
		if not ground.bears(at):
			continue
		var want: float = ground.height(at.x, at.y)
		var mm: Vector2i = ground.anchor * int(ground.STEP) * 1000 + Vector2i((at * 1000.0).round())
		_off = maxf(_off, absf(want - ground.source.call("height_mm", mm.x, mm.y) / 1000.0))
		var from := Vector3(at.x, want + 60.0, at.y)
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 200.0)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			out = true
			continue
		var gap := absf(hit.position.y - want)
		_worst_gap = maxf(_worst_gap, gap)
		out = out or gap > HOLE
	return out


func _report() -> void:
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.WRITE)
		file.store_string("\n".join(_rows))
		if _passes != null:
			_passes.write(_out + ".passes.jsonl")
	var ground: Node3D = _world.land.ground
	var sorted := _frames.duplicate()
	sorted.sort()
	var count := sorted.size()
	var long := sorted.filter(func(value: float) -> bool: return value > LONG_FRAME).size()
	var good := count > 0 and _holes == 0 and _off * 1000.0 <= CLOSE_MM and _gone >= _length
	if _forced == 0.0:
		good = good and long == 0 and _bare_slabs == 0 and _early == 0
	print("RUBAN: laying worst (us) %s, worst recentre %d us" % [ground.worst, _world.move_cost])
	for ring in 2:
		if not _waits[ring].is_empty():
			var waits := _waits[ring].duplicate()
			waits.sort()
			print(
				(
					"RUBAN: ring %d, %d chunks, wait median %.2f s, worst %.2f s"
					% [ring, waits.size(), waits[waits.size() / 2], waits[-1]]
				)
			)
	print(
		(
			(
				"RUBAN: %s%s %.0f m, %d frames, median %.2f ms, p99 %.2f ms, worst %.2f ms, over %.1f ms: %d, "
				+ "holes %d, off by %.2f mm, bare slabs %d, early points %d, late near %d, late wide %d, "
				+ "laying over budget %d (worst %d us), ray gap %.4f m, recentres %d, end %s"
			)
			% [
				"PASS" if good else "FAIL",
				" geometry only at %.0f m/s," % _forced if _forced > 0.0 else "",
				_gone,
				count,
				sorted[count / 2] if count > 0 else 0.0,
				sorted[int(count * 0.99)] if count > 0 else 0.0,
				sorted[-1] if count > 0 else 0.0,
				LONG_FRAME,
				long,
				_holes,
				_off * 1000.0,
				_bare_slabs,
				_early,
				_late_near,
				_late_wide,
				_heavy,
				_heaviest,
				_worst_gap,
				_world.moves,
				_world.place_mm(),
			]
		)
	)
	get_tree().quit()


# --- Images ---


func _take_shots() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	for i in 120:
		await get_tree().process_frame
	for i in _views:
		await _save("%d-marche" % (i + 1))
		for k in 150:
			await get_tree().process_frame
	if _views == VIEWS:
		await _pair()
	print("RUBAN: shots done, end %s" % _world.place_mm())
	get_tree().quit()


## Le sol réécrit à chaque image passe dans la passe de mouvement : la vue doit rester la même.
func _take_stills() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	for i in _views:
		for k in 180:
			await get_tree().process_frame
		_over = true
		for k in 60:
			await get_tree().process_frame
		Engine.time_scale = 0.0
		_world.is_open = false
		for k in 60:
			await get_tree().process_frame
		await _save("%d-a-temoin" % (i + 1))
		for k in 30:
			await get_tree().process_frame
		await _save("%d-b-immobile" % (i + 1))
		for k in 30:
			for tile: RefCounted in _world.land.ground._near_tiles + _world.land.ground._wide_tiles:
				tile.node.cast_shadow = tile.node.cast_shadow
			await get_tree().process_frame
		await _save("%d-c-mouvement" % (i + 1))
		Engine.time_scale = 1.0
		_world.is_open = true
		_over = false
	print("RUBAN: stills done, end %s" % _world.place_mm())
	get_tree().quit()


## Deux images du même instant, l'origine déplacée entre les deux : temps du jeu arrêté.
func _pair() -> void:
	_over = true
	for i in 60:
		await get_tree().process_frame
	Engine.time_scale = 0.0
	_world.is_open = false
	for i in 40:
		await get_tree().process_frame
	await _save("7-temoin")
	await _save("8-avant")
	_world.shift_origin(Vector2i.RIGHT)
	_world.land.ground.follow(_world.player.motor.position, Vector2.ZERO, 0.0)
	await _save("9-apres-1")
	for wait: int in [1, 4, 30]:
		for k in wait:
			await get_tree().process_frame
		await _save("9-apres-%d" % (wait + 1))
	Engine.time_scale = 1.0


func _save(title: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _out.path_join(title + ".png")
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("RUBAN: cannot write " + path)


# --- Hauteur unique ---


func _check() -> void:
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
		for i in 90:
			await get_tree().process_frame
		await _save("0-depart")
	var ground: Node3D = _world.land.ground
	var space := _world.get_world_3d().direct_space_state
	var random := RandomNumberGenerator.new()
	random.seed = 20
	var middle: Vector2 = _world.player.motor.position
	var anchor: Vector2i = ground.anchor
	var worst := Vector3.ZERO
	var bare := 0
	for i in POINTS:
		# Sur les points de la carte : entre eux, l'image et la collision suivent un triangle.
		var spot := (
			(middle + Vector2(random.randf_range(-90.0, 90.0), random.randf_range(-90.0, 90.0)))
			. snapped(Vector2.ONE * 0.375)
		)
		var mm := anchor * int(ground.STEP) * 1000 + Vector2i((spot * 1000.0).round())
		var truth: float = ground.source.call("height_mm", mm.x, mm.y) / 1000.0
		var map: float = ground.height(spot.x, spot.y)
		var from := Vector3(spot.x, map + 50.0, spot.y)
		var hit := space.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 100.0)
		)
		worst.x = maxf(worst.x, absf(map - truth))
		if hit.is_empty():
			bare += 1
			continue
		worst.y = maxf(worst.y, absf(hit.position.y - truth))
		# Entre les points : le triangle dessiné et celui que la physique touche.
		var off := spot + Vector2(random.randf(), random.randf()) * 0.375
		from = Vector3(off.x, map + 50.0, off.y)
		hit = space.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 100.0)
		)
		if not hit.is_empty():
			worst.z = maxf(worst.z, absf(hit.position.y - ground.height(off.x, off.y)))
	var good := bare == 0 and maxf(worst.x, worst.y) * 1000.0 <= CLOSE_MM
	print(
		(
			"RUBAN: %s check %d points, map %.2f mm, ray %.2f mm, between points %.2f mm, no hit %d"
			% [
				"PASS" if good else "FAIL",
				POINTS,
				worst.x * 1000.0,
				worst.y * 1000.0,
				worst.z * 1000.0,
				bare
			]
		)
	)
	get_tree().quit()
