extends SceneTree
## Coût d'un shader face à un autre, dans la même image : la rive à un point de vue fixe, on alterne
## les deux par blocs de 20 images et on compare les temps de carte. Les autres fenêtres de la machine
## gênent les deux côtés pareil, contrairement à deux lancements séparés.
## Arguments après `--` : `--swap=neuf.gdshader:ancien.gdshader,...` (noms dans landscape/shaders ou shaders),
##   `--view=ruine|gite|m2|m20|cellule` (défaut `ruine`), `--site=<lieu>`, `--quality=2`, `--rounds=40`.
## Rend une ligne `PAIR: view …, new … ms, old … ms, diff … ms (interquartile …)`.

const BLOCK := 20
const SKIP := 6
const FOLDER := "res://landscape/shaders/"

var _options := {}


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	if _options.get("view", "") == "cellule":
		# La scène de preuve de la cellule lit elle-même `--demo` et `--tier=3`.
		var cells: Node = load("res://scenes/cell_proof.tscn").instantiate()
		root.add_child(cells)
		for i in 150:
			await process_frame
		await _measure(cells, "cellule")
		return
	var land: Node3D = load("res://shore/landscape_stage.gd").new()
	root.add_child(land)
	while not land.is_built():
		await process_frame
	land.set_quality(int(_options.get("quality", "2")))
	land.settle(0.35, 0.74)
	land.weather.sky.director.hour = 15.0
	land.weather.sky.force("clear", true)
	land.walker.driven = false
	land.walker._body.visible = false
	var view: String = _options.get("view", "ruine")
	var ground: Node3D = land.ground
	var at := Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 1.6, 1.0)
	var eye := Vector3.ZERO
	var target := Vector3.ZERO
	if view == "gite":
		var den: Node3D = load("res://shore/den.gd").new()
		land.add_child(den)
		den.build(land)
		den.daylight(0.0)
		var out_way := Vector3(den.mouth.x, 0.0, den.mouth.y)
		eye = den.position + out_way * 1.5 + Vector3.UP * 0.8
		target = den.position - out_way * 1.5 + Vector3.UP * 0.85
	elif view == "ruine":
		var ruin: Vector3 = land._remains.ruin_spot
		eye = _over(ground, Vector2(ruin.x + 0.2, ruin.z + 3.6), 1.3)
		target = _over(ground, Vector2(ruin.x + 1.6, ruin.z - 2.0), 0.7)
	else:
		var reach := 2.0 if view == "m2" else 20.0
		eye = _over(ground, at, 1.1 if view == "m2" else 1.8)
		target = _over(ground, at + Vector2(0.35, -1.0).normalized() * reach, 0.0)
	var camera: Camera3D = land.walker.camera
	camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(target)
	camera.fov = 58.0
	camera.make_current()
	await _measure(land, view)


func _measure(stage: Node, view: String) -> void:
	var pairs := {}
	for pair in str(_options.get("swap", "")).split(",", false):
		var names := pair.split(":")
		pairs[names[0]] = [_shader(names[0]), _shader(names[1])]
	var found: Array = []
	_collect(stage, pairs, found)
	if found.is_empty():
		push_error("PAIR: no material uses %s here" % [pairs.keys()])
		quit(1)
		return
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	# Les deux shaders compilés et l'image calmée avant la première mesure.
	for side in [1, 0]:
		_put(found, side)
		for i in 60:
			await process_frame
	var diffs := PackedFloat32Array()
	var means := [0.0, 0.0]
	var rounds := int(_options.get("rounds", "40"))
	for turn in rounds:
		var lows := [0.0, 0.0]
		# L'ordre s'inverse à chaque tour : une dérive lente s'annule.
		for side: int in [0, 1] if turn % 2 == 0 else [1, 0]:
			_put(found, side)
			var times := PackedFloat32Array()
			for i in BLOCK:
				await process_frame
				if i >= SKIP:
					times.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			times.sort()
			# Le quart bas : une autre fenêtre ne peut qu'allonger un temps de carte.
			lows[side] = times[times.size() / 4]
			means[side] += lows[side] / rounds
		diffs.append(lows[0] - lows[1])
	diffs.sort()
	print(
		(
			"PAIR: view %s, %d materials, new %.2f ms, old %.2f ms, diff %+.2f ms (interquartile %+.2f to %+.2f)"
			% [
				view,
				found.size(),
				means[0],
				means[1],
				diffs[diffs.size() / 2],
				diffs[diffs.size() / 4],
				diffs[diffs.size() * 3 / 4]
			]
		)
	)
	quit()


func _shader(file: String) -> Shader:
	return load((FOLDER if ResourceLoader.exists(FOLDER + file) else "res://shaders/") + file)


func _over(ground: Node3D, at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, ground.height(at.x, at.y) + up, at.y)


func _collect(node: Node, pairs: Dictionary, found: Array) -> void:
	if node is GeometryInstance3D or node is CanvasItem:
		var materials: Array = [
			node.material_override if node is GeometryInstance3D else node.material
		]
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
		if mesh != null:
			for surface in mesh.get_surface_count():
				materials.append(mesh.surface_get_material(surface))
		for material: Material in materials:
			if material is ShaderMaterial and material.shader != null:
				var key: String = material.shader.resource_path.get_file()
				if (
					pairs.has(key)
					and not found.any(func(e: Array) -> bool: return e[0] == material)
				):
					found.append([material, pairs[key]])
	for child in node.get_children():
		_collect(child, pairs, found)


func _put(found: Array, side: int) -> void:
	for entry: Array in found:
		entry[0].shader = entry[1][side]
