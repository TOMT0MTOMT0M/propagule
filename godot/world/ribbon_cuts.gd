extends Node
## Temps de carte par famille dans le monde ouvert (`--ribbon=cuts`, lancé par `ribbon_pilot.gd`) : le
## corps à l'arrêt, une chose cachée ou réglée autrement à la fois, dans la même fenêtre. Outil de
## mesure : aucune de ces coupes n'est un réglage du jeu. Une ligne `CUT` par coupe, puis ses passes.
##
## `--ribbon-only=herbe,ombres,reference` : celles-là, dans cet ordre ; celles d'`_extra` ne se jouent que
## nommées. `--ribbon=scripts` : dix secondes sous le profileur de scripts du moteur, que
## `scripts/debug-sink.py` lit et range par fonction. Sans débogueur branché, pas de
## temps par passe : `scripts/perf-open.sh` le branche.

## Le monde finit de poser ses bêtes, son herbe et ses arbres avant la première coupe (s).
const FIRST := 15.0
const SETTLE := 2.0
const SECONDS := 2.5
## La carte rend ses temps quelques images plus tard.
const LAG := 6
const LEAST := 0.1
const PROFILED := 10.0
## Fonctions gardées par le profileur.
const MOST := 600
## Rien à dessiner, le sommet à peine lu : retire une surface sans toucher aux autres.
const GONE := "shader_type spatial; render_mode unshaded; void vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }"
## Les mêmes triangles, pleins : ni découpe, ni lecture, ni vent.
const FULL := "shader_type spatial; render_mode cull_disabled;"

var _world: Node3D
var _passes: Node
var _undo: Array[Callable] = []


func begin(world: Node3D, passes: Node) -> void:
	_world = world
	_passes = passes
	if "--ribbon=scripts" in OS.get_cmdline_user_args():
		_profile()
	else:
		_run()


func _profile() -> void:
	await get_tree().create_timer(FIRST).timeout
	EngineDebugger.profiler_enable("servers", true, [MOST])
	var from := Engine.get_frames_drawn()
	var steps := Engine.get_physics_frames()
	await get_tree().create_timer(PROFILED).timeout
	print("SCRIPTS: %d frames, %d physics steps" % [Engine.get_frames_drawn() - from, Engine.get_physics_frames() - steps])
	EngineDebugger.profiler_enable("servers", false)
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()


func _run() -> void:
	var cases := _cases()
	var order := PackedStringArray(cases.keys())
	order.append("reference")
	cases.merge(_extra())
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--ribbon-only="):
			order = argument.get_slice("=", 1).split(",")
	await get_tree().create_timer(FIRST).timeout
	if _world.land.woods != null:
		_weigh(_world.land.woods.pool, "arbres")
		_weigh(_world.land.woods.understory, "sous-bois")
	for title in order:
		if not cases.has(title):
			push_error("RUBAN: unknown cut " + title)
			continue
		cases[title].call()
		await get_tree().create_timer(SETTLE).timeout
		await _measure(title)
		for step in _undo:
			step.call()
		_undo.clear()
	print("RUBAN: cuts done, %d" % order.size())
	get_tree().quit()


func _measure(title: String) -> void:
	var from := Engine.get_frames_drawn()
	var start := Time.get_ticks_usec()
	var tris := 0.0
	var draws := 0.0
	var worst := 0.0
	var last := start
	while Time.get_ticks_usec() - start < SECONDS * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var to := Engine.get_frames_drawn()
	var count := maxi(to - from, 1)
	for i in LAG:
		await get_tree().process_frame
	var sums := {}
	var seen := 0
	for frame in range(from + 1, to):
		var row: Dictionary = _passes.rows.get(frame, {}) if _passes != null else {}
		if not row.has("gpu"):
			continue
		seen += 1
		for key: String in row:
			if key.begins_with("gpu"):
				sums[key] = sums.get(key, 0.0) + row[key]
	print(
		(
			"CUT %s: mean %.2f ms, worst %.1f, gpu %.2f ms, %.2f M tris, %d draws, %d frames"
			% [
				title, (last - start) / 1000.0 / count, worst, sums.get("gpu", 0.0) / maxi(seen, 1),
				tris / 1e6 / count, draws / count, count
			]
		)
	)
	var names := sums.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return sums[a] > sums[b])
	for key: String in names:
		if key != "gpu" and sums[key] / seen >= LEAST:
			print("PASS %.2f ms  %s" % [sums[key] / seen, key.trim_prefix("gpu.")])


func _cases() -> Dictionary:
	var land: Node3D = _world.land
	var cover: Node3D = land._cover
	var profile: Dictionary = land._profile
	var cases := {"reference": func() -> void: pass}
	cases["herbe"] = _hide.bind([cover])
	for bed: Dictionary in cover._beds:
		cases["lit-" + str(bed.name).replace(" ", "-")] = func() -> void: _hide(bed.nodes)
	# Chaque réglage de l'herbe en « ultra », ramené un à un à celui d'« élevé ».
	cases["portee-eleve"] = _grass.bind(profile.density, 1.0)
	cases["densite-elevee"] = _grass.bind(0.85, profile.spread)
	cases["brins-legers"] = func() -> void:
		cover.set_geometry(true, true, profile.plant_shade, profile.grass_shade)
		_undo.append(
			func() -> void:
				cover.set_geometry(
					profile.blade_lod, profile.litter_lod, profile.plant_shade, profile.grass_shade
				)
		)
	if land.woods != null:
		cases["bois"] = _hide.bind([land.woods])
		cases["sous-bois"] = _hide.bind([land.woods.understory])
		cases["bois-ombre"] = _no_shadow.bind(land.woods)
		cases["sous-bois-ombre"] = _no_shadow.bind(land.woods.understory)
	cases["sol"] = _hide.bind([land.ground])
	cases["ombres"] = _swap.bind(land._sun, "shadow_enabled", false)
	cases["ombre-4096"] = func() -> void:
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
		_undo.append(
			func() -> void: RenderingServer.directional_shadow_atlas_set_size(profile.shadow, true)
		)
	cases["portee-ombre-190"] = _swap.bind(land._sun, "directional_shadow_max_distance", 190.0)
	cases["lumiere-rebondie"] = _swap.bind(land._environment, "sdfgi_enabled", false)
	return cases


## Coupes à demander par leur nom.
func _extra() -> Dictionary:
	var land: Node3D = _world.land
	var port := get_viewport()
	var cases := {
		"echelle-50": _swap.bind(port, "scaling_3d_scale", 0.5),
		"echelle-50-sans-herbe": func() -> void:
			_swap(port, "scaling_3d_scale", 0.5)
			_hide([land._cover]),
		"deux-cascades": _swap.bind(land._sun, "directional_shadow_mode", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS),
	}
	if land.woods != null:
		cases["arbres-ombre"] = _no_shadow.bind(land.woods.pool)
		cases["arbres-ombre-ecorce"] = _bare.bind(land.woods.pool, 0)
		cases["arbres-ombre-feuilles"] = _bare.bind(land.woods.pool, 1)
		cases["arbres-ombre-feuilles-pleines"] = _bare.bind(land.woods.pool, 1, FULL)
		for metres: int in [15, 30, 60]:
			cases["arbres-ombre-au-dela-%d" % metres] = _far_shade.bind(land.woods.pool, metres)
		cases["arbres-ombre-toutes"] = func() -> void:
			_bare(land.woods.pool, 0)
			_bare(land.woods.pool, 1)
	return cases


## Les doubles d'ombre des arbres plus loin que `metres` de l'œil, retirés.
func _far_shade(root: Node, metres: float) -> void:
	var eye: Vector3 = _world.land.walker.camera.global_position
	for part: GeometryInstance3D in _parts(root):
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			if part.global_position.distance_to(eye) > metres:
				_swap(part, "layers", 0)


## Une surface (0 : écorce, 1 : feuillage) des doubles d'ombre des arbres, retirée ou rendue autrement.
func _bare(root: Node, surface: int, code := GONE) -> void:
	var shader := Shader.new()
	shader.code = code
	var gone := ShaderMaterial.new()
	gone.shader = shader
	for part in _parts(root):
		var tree := part as MeshInstance3D
		if tree == null or tree.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if surface < tree.mesh.get_surface_count():
			var before := tree.get_surface_override_material(surface)
			tree.set_surface_override_material(surface, gone)
			_undo.append(func() -> void: tree.set_surface_override_material(surface, before))


## Ce que pèse une fois chaque ombre visible : le rapport avec ce que la coupe enlève dit combien de
## cascades la redessinent.
func _weigh(root: Node, title: String) -> void:
	var tris := 0
	var count := 0
	for part: GeometryInstance3D in _parts(root):
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not part.is_visible_in_tree():
			continue
		var mesh: Mesh = part.mesh if part is MeshInstance3D else null
		var times := 1
		if part is MultiMeshInstance3D and part.multimesh != null:
			mesh = part.multimesh.mesh
			times = part.multimesh.visible_instance_count
			if times < 0:
				times = part.multimesh.instance_count
		if mesh is not ArrayMesh:
			continue
		count += 1
		for surface in mesh.get_surface_count():
			tris += times * mesh.surface_get_array_index_len(surface) / 3
	print("WEIGHT %s: %d shadow nodes, %.2f M tris once" % [title, count, tris / 1e6])


func _grass(density: float, spread: float) -> void:
	var land: Node3D = _world.land
	land._cover.set_quality(density, spread, land._profile.blades)
	_undo.append(
		func() -> void:
			land._cover.set_quality(land._profile.density, land._profile.spread, land._profile.blades)
	)


func _swap(holder: Object, key: String, value: Variant) -> void:
	var before: Variant = holder.get(key)
	holder.set(key, value)
	_undo.append(func() -> void: holder.set(key, before))


func _parts(root: Node) -> Array[Node]:
	var parts := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		parts.append(root)
	return parts


## Par les couches et non par `visible`, que l'herbe et les bois réécrivent en marchant.
func _hide(roots: Array) -> void:
	for root: Node in roots:
		for part: GeometryInstance3D in _parts(root):
			_swap(part, "layers", 0)


func _no_shadow(root: Node) -> void:
	for part: GeometryInstance3D in _parts(root):
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			_swap(part, "layers", 0)
		else:
			_swap(part, "cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
