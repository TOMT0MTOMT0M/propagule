extends SceneTree
## Contrôle du semis des petits objets (`landscape/props_sow.gd`) dans un lieu construit, gîte posé.
##   godot --path godot --resolution 480x270 --script res://props/_sow_proof.gd -- --site=brine
## Nombre et triangles par objet, durées, eau, pentes, écart au sol, gîte et départ libres.
## `--shots=<dossier> --only=brique_erodee,plume` : un gros plan par objet, à hauteur de créature
## (`--quality=2 --hour=15`). `--scenes=<dossier>` : les scènes composées.
## `--cost` : coût par image, avec et sans semis en alternance.
## Verdict : « SOW: PASS » ou « SOW: FAIL ».

const Bake := preload("_sow_bake.gd")
const Table := preload("_sow_table.gd")
const START_FREE := 1.6

var _failed := 0
var _options := {}
var _land: Node3D


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_land = load("res://shore/landscape_stage.gd").new()
	root.add_child(_land)
	var began := Time.get_ticks_msec()
	while not _land.is_built():
		await process_frame
	print("BUILT: %d ms" % (Time.get_ticks_msec() - began))
	if _options.has("load"):
		quit()
		return
	_land.settle(0.35, 0.74)
	var sow: Node3D = _land.undergrowth.props
	var before := _objects(sow).size()
	var den: Node3D = load("res://shore/den.gd").new()
	root.add_child(den)
	den.build(_land)
	_land.drop_cleared()
	await process_frame
	var nodes := _objects(sow)
	for title: String in sow.tally:
		var row: Array = sow.tally[title]
		print("  %-22s %4d objects %8d triangles" % [title, row[0], row[1]])
	print("  removed for the den: %d ; den at %s" % [before - nodes.size(), den.place])
	for scene: Array in sow.scenes:
		var away: float = scene[1].distance_to(sow._start)
		print("  scene %-8s %2d objects, %.0f m from the start" % [scene[0], scene[3], away])
	if not _options.has("props"):
		_check(nodes, den, sow)
	print(
		(
			"SOW: %s (%s, %d objects, meshes %.0f ms, sowing %.0f ms, longest block %.1f ms)"
			% [
				"PASS" if _failed == 0 else "FAIL %d" % _failed,
				_options.get("site", "?"),
				nodes.size(),
				sow.spent.x,
				sow.spent.y,
				sow.spent.z
			]
		)
	)
	if _options.has("scenes"):
		await _scenes(sow)
	if _options.has("shots"):
		await _shots(sow)
	if _options.has("cost"):
		await _cost(sow)
	quit(0 if _failed == 0 else 1)


func _objects(sow: Node3D) -> Array:
	return sow.find_children("*", "MeshInstance3D", true, false).filter(
		func(node: Node) -> bool:
			return node.has_meta(&"props") and not node.is_queued_for_deletion()
	)


func _expect(good: bool, what: String) -> void:
	if not good:
		_failed += 1
		if _failed < 12:
			print("  raté : " + what)


func _check(nodes: Array, den: Node3D, sow: Node3D) -> void:
	for scene: Array in sow.scenes:
		# Une scène maigre vaut moins que pas de scène.
		_expect(scene[3] >= 5, "scène %s : %d objets seulement" % [scene[0], scene[3]])
	var ground: Node3D = _land.ground
	var gaps := PackedFloat32Array()
	var sides := PackedFloat32Array()
	var starts := Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 1.2, 1.0)
	var near := 0
	for node: MeshInstance3D in nodes:
		var at := Vector2(node.position.x, node.position.z)
		var level: float = ground.height(at.x, at.y)
		_expect(level > ground.water_y(at.y), "sous l'eau en %s" % at)
		_expect(at.distance_to(den.place) > 2.2, "dans le gîte en %s" % at)
		_expect(at.distance_to(den.place + den.mouth * 3.4) > 1.5, "devant l'entrée en %s" % at)
		_expect(at.distance_to(starts) > START_FREE, "sur le départ en %s" % at)
		near += int(at.distance_to(starts) < 10.0)
		# Le jour sous l'objet : le plus grand écart au sol parmi ses points les plus bas, un par
		# huitième de tour.
		var low := {}
		for surface in node.mesh.get_surface_count():
			for p: Vector3 in node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				if p.y > 0.02:
					continue
				var world := node.transform * p
				var sector := int(floorf((Vector2(p.x, p.z).angle() + PI) / TAU * 8.0)) % 8
				var gap: float = world.y - sow._facet(Vector2(world.x, world.z)).x
				low[sector] = minf(low.get(sector, INF), gap)
		var worst := -INF
		for gap: float in low.values():
			worst = maxf(worst, gap)
		gaps.append(worst)
		_expect(worst < 0.03, "jour de %.3f m en %s" % [worst, at])
		if not Table.THINGS[String(node.get_meta(&"props"))].get("upright", false):
			var side := _side_gap(node, sow)
			sides.append(side)
			_expect(
				side < 0.03, "%s : un côté en l'air de %.3f m" % [node.get_meta(&"props"), side]
			)
	sides.sort()
	if not sides.is_empty():
		print("  raised sides: worst %.3f m of %d objects" % [sides[-1], sides.size()])
	gaps.sort()
	if gaps.is_empty():
		_expect(false, "rien n'est semé")
		return
	print(
		(
			"  gap under objects: median %.3f m, worst %.3f m ; within 10 m of the start: %d"
			% [gaps[gaps.size() / 2], gaps[gaps.size() - 1], near]
		)
	)


## Le jour sous le plus haut des quatre côtés d'un objet, chacun pris à son point le plus bas.
func _side_gap(node: MeshInstance3D, sow: Node3D) -> float:
	var box := node.mesh.get_aabb()
	var low := {}
	for surface in node.mesh.get_surface_count():
		for p: Vector3 in node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			var side := Bake.side_of(p, box.get_center(), box.size)
			if side < 0:
				continue
			var world := node.transform * p
			var gap: float = world.y - sow._facet(Vector2(world.x, world.z)).x
			low[side] = minf(low.get(side, INF), gap)
	return low.values().max()


func _set_scene() -> void:
	_land.set_quality(int(_options.get("quality", "2")))
	var sky: Node3D = _land.weather.sky
	sky.director.day = 195.0
	sky.set_site(
		load("res://shore/shore_stage.gd").CLIMATES.get(
			StringName(_options.get("site", "")), "anneau_muet"
		)
	)
	sky.director.hour = float(_options.get("hour", "15"))
	sky.director.state.temperature = sky.director.base_temperature()
	sky.force(str(_options.get("weather", "clear")), true)
	_land.walker.driven = false
	_land.walker._body.visible = false
	_land.walker.camera.make_current()


## Un gros plan par objet : le plus proche du départ, vu de `--from` mètres (1,1 par défaut).
func _shots(sow: Node3D) -> void:
	root.size = Vector2i(1920, 1080)
	_set_scene()
	var camera: Camera3D = _land.walker.camera
	camera.fov = 45.0
	var home := Vector2(_land.ground.river_x(1.0) + _land.ground.river_half(1.0), 1.0)
	var only: PackedStringArray = _options.get("only", ",".join(sow.tally.keys())).split(",")
	DirAccess.make_dir_recursive_absolute(_options.shots)
	for title in only:
		var best: MeshInstance3D = null
		for node: MeshInstance3D in _objects(sow):
			if node.get_meta(&"props", &"") != StringName(title):
				continue
			if best == null or _gap(node, home) < _gap(best, home):
				best = node
		if best == null:
			continue
		var box := best.global_transform * best.mesh.get_aabb()
		var middle := box.get_center()
		var span := maxf(box.size.length(), 0.15)
		var far := maxf(float(_options.get("from", "0.0")), span * 1.9 + 0.35)
		var way := Vector2(0.75, 0.66).normalized() * far
		var eye := Vector2(middle.x, middle.z) + way
		var up: float = _land.ground.height(eye.x, eye.y) + 0.35 + span * 0.35
		var from := Vector3(eye.x, maxf(up, middle.y + 0.2 * far), eye.y)
		camera.global_transform = Transform3D(Basis.IDENTITY, from).looking_at(middle)
		for i in 50:
			await process_frame
		await RenderingServer.frame_post_draw
		var path: String = "%s/%s-%s.png" % [_options.shots, _options.get("site", ""), title]
		root.get_texture().get_image().save_jpg(path.replace(".png", ".jpg"), 0.92)
		print("  shot ", path)


## Chaque scène composée, à hauteur de créature. Les caméras vont dans `<dossier>/<lieu>.json` ;
## avec `--cams=<dossier>` elles y sont relues : même cadre, avec ou sans semis (`--props=0`).
func _scenes(sow: Node3D) -> void:
	root.size = Vector2i(1920, 1080)
	_set_scene()
	var camera: Camera3D = _land.walker.camera
	camera.fov = 55.0
	DirAccess.make_dir_recursive_absolute(_options.scenes)
	var file: String = "%s/%s.json" % [_options.get("cams", _options.scenes), _options.site]
	var views := []
	if _options.has("cams"):
		views = JSON.parse_string(FileAccess.get_file_as_string(file))
	for scene: Array in [] if _options.has("cams") else sow.scenes:
		var eye: Vector2 = scene[1] + (scene[2] as Vector2).rotated(0.35) * 2.6
		var low := maxf(_land.ground.height(eye.x, eye.y), _land.ground.water_y(eye.y))
		var aim: float = _land.ground.height(scene[1].x, scene[1].y)
		views.append(
			[
				scene[0],
				eye.x,
				maxf(low, aim - 0.2) + 0.65,
				eye.y,
				scene[1].x,
				aim + 0.12,
				scene[1].y
			]
		)
	if not _options.has("cams"):
		FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(views))
	for i in mini(views.size(), int(_options.get("most", "9"))):
		var v: Array = views[i]
		camera.global_transform = (
			Transform3D(Basis.IDENTITY, Vector3(v[1], v[2], v[3]))
			. looking_at(Vector3(v[4], v[5], v[6]))
		)
		for k in 50:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s-%d-%s.jpg" % [_options.scenes, _options.site, i, v[0]]
		root.get_texture().get_image().save_jpg(path, 0.92)
		print("  shot ", path)


func _gap(node: Node3D, home: Vector2) -> float:
	return Vector2(node.position.x, node.position.z).distance_to(home)


## Alterne, dans la même fenêtre, des tranches avec et sans semis ; médiane des images de chaque
## tranche, écart entre voisines.
func _cost(sow: Node3D) -> void:
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_set_scene()
	var ground: Node3D = _land.ground
	var start := Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 1.2, 1.0)
	var camera: Camera3D = _land.walker.camera
	camera.fov = 58.0
	var eye := start + Vector2(3.0, 4.0)
	var aim := start + Vector2(3.0, -14.0)
	camera.global_transform = (
		Transform3D(Basis.IDENTITY, Vector3(eye.x, ground.height(eye.x, eye.y) + 1.6, eye.y))
		. looking_at(Vector3(aim.x, ground.height(aim.x, aim.y) + 0.3, aim.y))
	)
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for i in 120:
		await process_frame
	var gpu := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	var last := Vector2.ZERO
	for turn in 24:
		sow.visible = turn % 2 == 0
		for i in 12:
			await process_frame
		var a := PackedFloat32Array()
		var b := PackedFloat32Array()
		for i in 45:
			await process_frame
			a.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			b.append(
				(
					RenderingServer.viewport_get_measured_render_time_cpu(view)
					+ RenderingServer.get_frame_setup_time_cpu()
				)
			)
		a.sort()
		b.sort()
		var now := Vector2(a[a.size() / 2], b[b.size() / 2])
		if turn % 2 == 1:
			gpu.append(last.x - now.x)
			cpu.append(last.y - now.y)
		last = now
	gpu.sort()
	cpu.sort()
	print(
		(
			"COST: gpu %+.2f ms (%+.2f to %+.2f), cpu %+.2f ms (%+.2f to %+.2f), quality %s, frame %.1f ms"
			% [gpu[6], gpu[3], gpu[9], cpu[6], cpu[3], cpu[9], _options.get("quality", "2"), last.x]
		)
	)
