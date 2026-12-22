extends SceneTree
## Compte des triangles de la rive, famille par famille, et captures aux mêmes points de vue :
## `godot --path godot --script res://landscape/tools/tri_count.gd -- --site=low_streets --quality=2
## [--count=fichier.txt] [--grab=dossier] [--views=depart,milieu,large,rase,eau] [--ab] [--revert=cle,cle]`
## Une famille est retirée de l'image par `layers = 0` (vue et ombres), et l'écart est noté.
## `--ab` : chaque vue est prise deux fois dans la même passe, géométrie d'« ultra » (`-avant`)
## puis du profil demandé (`-apres`), à réglages d'image égaux.

const Proof := preload("../landscape_proof.gd")

var _land: Node3D
var _options := {}
var _report := PackedStringArray()


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	var window := root
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	_land = Proof.new()
	root.add_child(_land)
	while _land.weather == null or (_land._profile as Dictionary).is_empty():
		await process_frame
	_land.walker.driven = false
	var clock := Time.get_ticks_msec()
	_land.ground.cover_cells(1.0)
	print("TRI: cover_cells %d ms" % (Time.get_ticks_msec() - clock))
	# Temps des shaders arrêté : sans cela les ombres des nuages changent d'une prise à l'autre et
	# faussent toute comparaison.
	Engine.time_scale = 0.0
	var ground: Node3D = _land.ground
	var start := Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 1.2, 1.0)
	var views := {
		# Troisième personne, deux points du trajet du banc.
		"depart": [_bank(6.0, 2.4), 0.12, []],
		"milieu": [_bank(-7.0, 3.6), 0.6, []],
		"large": [_bank(6.0, 2.4), 0.12, [_eye(start + Vector2(12.0, 36.0), 19.0), _eye(start + Vector2(-8.0, -40.0), 0.0), 60.0]],
		"rase": [_bank(6.0, 2.4), 0.12, [_eye(start + Vector2(0.6, 0.3), 0.30), _eye(start + Vector2(2.2, -2.8), 0.08), 58.0]],
		"eau": [_bank(6.0, 2.4), 0.12, [_shore(3.2, 0.9, 0.7), _shore(0.0, -1.6, -0.1), 58.0]],
	}
	var names: PackedStringArray = (_options.get("views", "depart,milieu,large,rase,eau") as String).split(",")
	for name in names:
		var view: Array = views[name]
		var at: Vector2 = view[0]
		_land.walker.place(at.x, at.y, view[1])
		await _settle(view[2], 90)
		if _options.has("count"):
			await _count(name)
		if _options.has("grab"):
			if _options.has("ab"):
				var quality: int = _land._quality
				_legacy(quality, [])
				await _settle(view[2], 100)
				await _shot(name + "-avant")
				_land.set_quality(quality)
				await _settle(view[2], 100)
				await _shot(name + "-apres")
			elif _options.has("revert"):
				# Une prise telle quelle, puis une par clé remise à sa valeur d'« ultra ».
				var quality: int = _land._quality
				await _settle(view[2], 100)
				await _shot(name + "-tel")
				for key: String in (_options.revert as String).split(","):
					_legacy(quality, [key])
					await _settle(view[2], 100)
					await _shot(name + "-sans-" + key)
					_land.set_quality(quality)
			else:
				await _settle(view[2], 100)
				await _shot(name)
	quit()


## Remet la géométrie d'« ultra » en gardant tout le reste du profil demandé.
func _legacy(quality: int, only: Array) -> void:
	var keys: Array = only if not only.is_empty() else (Proof as GDScript).get_script_constant_map().get("GEOMETRY_KEYS", [])
	var saved: Dictionary = (_land._profile as Dictionary).duplicate()
	for key: String in keys:
		saved[key] = Proof.PROFILES[3][key]
	_land.apply_geometry(saved)


func _settle(lens: Array, frames: int) -> void:
	for i in frames:
		if not lens.is_empty():
			var camera: Camera3D = _land.walker.camera
			camera.global_transform = Transform3D(Basis.IDENTITY, lens[0]).looking_at(lens[1])
			camera.fov = lens[2]
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var folder: String = _options.grab
	DirAccess.make_dir_recursive_absolute(folder)
	var path := "%s/%s.png" % [folder, name]
	root.get_texture().get_image().save_png(path)
	print("TRI: saved " + path)


func _read() -> Vector3:
	for i in 3:
		await RenderingServer.frame_post_draw
	return Vector3(
		root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	)


func _count(view: String) -> void:
	var families := _families()
	var whole := await _read()
	_report.append("== %s (profil %s) : vue %.3f M, ombres %.3f M, total moteur %.3f M" % [
		view, Proof.PROFILES[_land._quality].name, whole.x / 1e6, whole.y / 1e6, whole.z / 1e6,
	])
	_report.append("%-34s %9s %9s %9s %7s" % ["famille", "vue", "ombres", "somme", "noeuds"])
	var attributed := Vector2.ZERO
	var keys: Array = families.keys()
	keys.sort()
	for key: String in keys:
		var nodes: Array = families[key]
		var kept: Array[int] = []
		var before := await _read()
		for node: VisualInstance3D in nodes:
			kept.append(node.layers)
			node.layers = 0
		var after := await _read()
		for i in nodes.size():
			(nodes[i] as VisualInstance3D).layers = kept[i]
		var cost := before - after
		attributed += Vector2(cost.x, cost.y)
		_report.append("%-34s %9.3f %9.3f %9.3f %7d" % [key, cost.x / 1e6, cost.y / 1e6, (cost.x + cost.y) / 1e6, nodes.size()])
	_report.append("%-34s %9.3f %9.3f %9.3f" % ["(non attribué)", (whole.x - attributed.x) / 1e6, (whole.y - attributed.y) / 1e6, (whole.x + whole.y - attributed.x - attributed.y) / 1e6])
	_report.append("")
	print("TRI: %s total %.2f M" % [view, whole.z / 1e6])
	# Écrit à chaque vue : un arrêt en cours de route garde les vues déjà comptées.
	var path: String = _options.count
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("\n".join(_report) + "\n")


func _families() -> Dictionary:
	var out := {}
	var seen := {}
	var cover: Node3D = _land._cover
	var times := {}
	for bed: Dictionary in cover._beds:
		var index: int = times.get(bed.name, 0)
		times[bed.name] = index + 1
		var title := "tuiles %s %d" % [bed.name, index]
		for node in bed.nodes:
			_put(out, seen, title, node)
	for i in cover._lods.size():
		var lod: Dictionary = cover._lods[i]
		var kind := "arbres" if lod.tall > 4.0 else "buissons"
		for part: String in ["fine", "rough", "dark"]:
			for node in lod[part]:
				_put(out, seen, "%s %s" % [kind, part], node)
	for node in cover._far_cells:
		_put(out, seen, "lisieres lointaines (cartes)", node)
	for node in cover.find_children("*", "GeometryInstance3D", true, false):
		_put(out, seen, "arbres proches (cartes)", node)
	var remains: Node3D = _land._remains
	for node in remains.find_children("*", "GeometryInstance3D", true, false):
		var title := "vestiges autres (lierre)"
		if node is MeshInstance3D and node.mesh in remains.rocks:
			title = "rochers de berge"
		elif node is MeshInstance3D and node.mesh in remains.pebbles:
			title = "cailloux et debris"
		elif node is MeshInstance3D and node.mesh in remains.pieces:
			title = "beton (ruines)"
		_put(out, seen, title, node)
	for node in _land.river.find_children("*", "GeometryInstance3D", true, false):
		_put(out, seen, "blocs de riviere", node)
	var under: Node3D = _land.undergrowth
	for node in under.find_children("*", "GeometryInstance3D", true, false):
		var title := "comestibles et bois mort"
		if node is MultiMeshInstance3D and node in under._air:
			title = "faune volante"
		elif node is MeshInstance3D and node in under._cushions:
			title = "coussins de mousse poses"
		_put(out, seen, title, node)
	for node in _land.ground.find_children("*", "GeometryInstance3D", true, false):
		var title := "terrain proche fin"
		if node.custom_aabb.size.x > 100.0:
			title = "terrain lointain"
		elif node.visibility_range_begin > 0.0:
			title = "terrain proche grossier"
		_put(out, seen, title, node)
	for node in _land.find_children("*", "GeometryInstance3D", true, false):
		var title := "autres (eau, creature, meteo)"
		var up: Node = node.get_parent()
		while up != _land and up != null:
			if up.get_script() != null and (up.get_script() as Script).resource_path.ends_with("features.gd"):
				title = "lieu (features)"
			up = up.get_parent()
		_put(out, seen, title, node)
	return out


func _put(out: Dictionary, seen: Dictionary, title: String, node: Node) -> void:
	if seen.has(node):
		return
	seen[node] = true
	out.get_or_add(title, []).append(node)


func _bank(z: float, out: float) -> Vector2:
	var ground: Node3D = _land.ground
	return Vector2(ground.river_x(z) + ground.river_half(z) + out, z)


func _shore(z: float, out: float, up: float) -> Vector3:
	var ground: Node3D = _land.ground
	return Vector3(ground.river_x(z) + ground.river_half(z) + out, ground.water_y(z) + up, z)


func _eye(at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, maxf(_land.ground.height(at.x, at.y), _land.ground.water_y(at.y)) + up, at.y)
