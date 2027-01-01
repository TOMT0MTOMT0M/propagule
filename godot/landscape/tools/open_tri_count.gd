extends SceneTree
## Compte des triangles et des appels du monde ouvert, famille par famille, en vue et en ombre :
## `godot --path godot --resolution 1920x1080 --script res://landscape/tools/open_tri_count.gd --
##   --world=open --seed=1 --quality=2 --at=24,23784 --ribbon=run --ribbon-speed=0.01
##   --ribbon-length=1000 --ribbon-out=<jetable.csv> --out=<fichier.txt>
##   [--places=ici,prairie,foret] [--tufts] [--grab=<dossier>] [--wait=12]`
##
## Le corps est tenu à l'arrêt par le pilote du ruban, comme dans la mesure de référence. Une fois le
## lieu posé, tout est figé, puis chaque famille est retirée de l'image par `layers = 0` (vue et ombres)
## et l'écart est noté. Ce sont des comptes : un sommet est encore calculé une fois par passe (prépasse,
## couleur, mouvement), et les images par seconde restent à mesurer ailleurs.
##
## `prairie` et `foret` sont cherchées sur la carte de la graine : le point le plus loin de tout autre biome.
## `--tufts` : pour chaque lit d'herbe, ce que deviennent les touffes envoyées (hors de l'anneau, au-delà
## de la couverture, hors champ, cachées par le relief, visibles). La couverture vient du shader lui-même,
## dessinée de dessus par pas de 50 cm ; le relief est jugé sur une touffe sur `ONE_IN`.
## `--grab` : deux prises de chaque lieu, temps arrêté (la seconde sert de bruit de fond).

## Rang des biomes dans `WorldGround.heard`.
const BIOMES := {"prairie": [5], "foret": [3, 2]}
## Côté de la carte de couverture (m) et points par côté.
const SPAN := 400.0
const DOTS := 800
const ONE_IN := 16

var _options := {}
var _world: Node3D
var _report := PackedStringArray()


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	_world = load("res://world/open_world.tscn").instantiate()
	root.add_child(_world)
	while not _world.is_open:
		await process_frame
	for place: String in str(_options.get("places", "ici")).split(","):
		if BIOMES.has(place):
			var at := _find(BIOMES[place])
			if at == Vector2.INF:
				_say("== %s : introuvable sur cette carte" % place)
				continue
			await _world.travel(at, PI * 0.5)
		await _still()
		_say("== %s, monde %s mm" % [place, _world.place_mm()])
		if _options.has("grab"):
			await _shot(place + "-1")
			await _shot(place + "-2")
		if _options.has("out"):
			await _count()
		if _options.has("tufts"):
			await _tufts()
		_free()
	print("OPEN TRI: done")
	quit()


## Laisse venir le sol, les bois et les bêtes, puis arrête tout.
func _still() -> void:
	var land: Node3D = _world.land
	while not land.ground.is_whole() or not (land.woods == null or land.woods.is_settled()):
		await process_frame
	var clock := Time.get_ticks_msec()
	while Time.get_ticks_msec() - clock < int(_options.get("wait", "12")) * 1000:
		await process_frame
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0
	for i in 20:
		await process_frame


func _free() -> void:
	Engine.time_scale = 1.0
	_world.process_mode = Node.PROCESS_MODE_INHERIT


## Le point (m) le mieux entouré de l'un de ces biomes : hors de l'eau, loin de la mer et des fleuves.
func _find(kinds: Array) -> Vector2:
	var source: Object = _world.land.ground.source
	var best := Vector2.INF
	var most := 0.0
	for y in range(1500, 31000, 500):
		for x in range(0, 64512, 512):
			var told: Dictionary = source.call("heard", x * 1000, y * 1000)
			var shares: PackedFloat32Array = told.get("biomes", PackedFloat32Array())
			if shares.size() < 12 or told.altitude < 3.0 or told.sea < 600.0 or told.river < 120.0:
				continue
			var share := 0.0
			for kind: int in kinds:
				share = maxf(share, shares[kind])
			if share <= most:
				continue
			# Le même biome à 700 m de là, aux quatre coins.
			var around := share
			for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var there := Vector2i(posmod(x + way.x * 700, 64512), y + way.y * 700) * 1000
				var other: PackedFloat32Array = source.call("heard", there.x, there.y).biomes
				var held := 0.0
				for kind: int in kinds:
					held = maxf(held, other[kind])
				around = minf(around, held)
			if around > most:
				most = around
				best = Vector2(x, y)
	return best


func _say(line: String) -> void:
	_report.append(line)
	print("OPEN TRI: " + line)
	if not _options.has("out"):
		return
	# Écrit à chaque ligne : un arrêt en cours de route garde ce qui est compté.
	var file := FileAccess.open(_options.out, FileAccess.WRITE)
	file.store_string("\n".join(_report) + "\n")


func _shot(title: String) -> void:
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_options.grab)
	root.get_texture().get_image().save_png(str(_options.grab).path_join(title + ".png"))


# --- Par famille ---


## Triangles en vue et en ombre, appels en vue et en ombre.
func _read() -> Vector4:
	for i in 3:
		await RenderingServer.frame_post_draw
	return Vector4(
		_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	)


func _info(kind: int, what: int) -> int:
	return root.get_render_info(kind, what)


func _count() -> void:
	var families := _families()
	var whole := await _read()
	_say(
		(
			"total moteur %.3f M, %d appels ; vue %.3f M, %d ; ombres %.3f M, %d"
			% [
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				whole.x / 1e6, whole.z, whole.y / 1e6, whole.w,
			]
		)
	)
	_say("%-38s %8s %8s %8s %8s %6s" % ["famille", "vue M", "ombre M", "app. vue", "app. omb", "noeuds"])
	var sum := Vector4.ZERO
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
		sum += cost
		_say("%-38s %8.3f %8.3f %8d %8d %6d" % [key, cost.x / 1e6, cost.y / 1e6, cost.z, cost.w, nodes.size()])
	var rest := whole - sum
	_say("%-38s %8.3f %8.3f %8d %8d" % ["(non attribué)", rest.x / 1e6, rest.y / 1e6, rest.z, rest.w])


func _families() -> Dictionary:
	var out := {}
	var seen := {}
	var land: Node3D = _world.land
	var ground: Node3D = land.ground
	for tile: RefCounted in ground._near_tiles:
		var fine: bool = tile.node.mesh == ground._meshes.fine
		_put(out, seen, "sol 48 m, fin" if fine else "sol 48 m, moyen", tile.node)
	for tile: RefCounted in ground._wide_tiles:
		var far: bool = tile.node.mesh == ground._meshes.far
		_put(out, seen, "sol 192 m, lointain" if far else "sol 192 m, moyen", tile.node)
	for tile: RefCounted in ground._casters:
		_put(out, seen, "sol, double d'ombre", tile.node)
	if "_beds" in land._cover:
		for bed: Dictionary in land._cover._beds:
			for node: Node in bed.nodes:
				_put(out, seen, "herbe " + bed.name, node)
	if land.woods != null:
		_woods(out, seen, land.woods)
	for lake: RefCounted in _world._lakes.lakes:
		if lake.node != null:
			_put(out, seen, "lacs", lake.node)
	_put(out, seen, "mer", _world._sea)
	_body(out, seen, "joueur", _world.player)
	for id: int in _world._herds._beasts:
		var beast: RefCounted = _world._herds._beasts[id]
		if beast.body.is_inside_tree():
			_body(out, seen, "betes", beast.body)
	for node in _world._life.find_children("*", "GeometryInstance3D", true, false):
		_put(out, seen, "plantes a manger, gite", node)
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		_put(out, seen, "autres", node)
	return out


func _woods(out: Dictionary, seen: Dictionary, woods: Node3D) -> void:
	var pool: Node3D = woods.pool
	for id: Vector3i in pool._live:
		var data: PackedFloat32Array = pool.buckets[Vector2i(id.x, id.y)]
		var row := int(data[id.z * pool.STRIDE + 5])
		var kind := "arbustes" if woods._shrub[row] == 1 else "arbres"
		for role in 3:
			if pool._live[id][role] != null:
				_put(out, seen, "%s, %s" % [kind, ["complet", "simple", "ombre"][role]], pool._live[id][role])
	for index: Vector2i in woods._plots:
		var plot: RefCounted = woods._plots[index]
		for node: Variant in [plot.whole, plot.distant] + plot.fine:
			if node != null:
				_put(out, seen, "silhouettes d'arbres", node)
		for node: Variant in plot.near:
			if node != null:
				_put(out, seen, "silhouettes d'arbustes", node)
	if woods.understory == null:
		return
	for index: Vector2i in woods.understory._blocks:
		var nodes: Dictionary = woods.understory._blocks[index].nodes
		for title: StringName in nodes:
			var form: RefCounted = woods.understory.forms[title]
			for rank in 2:
				if nodes[title][rank] != null:
					var name_ := ["bois mort", "jeunes arbres", "fougeres"][form.layer] as String
					var plain: bool = form.meshes.size() > 1 and rank == 1
					_put(out, seen, "sous-bois, %s%s" % [name_, " (simple)" if plain else ""], nodes[title][rank])


## Un corps : sa peau, puis ses morceaux par genre.
func _body(out: Dictionary, seen: Dictionary, who: String, body: Node3D) -> void:
	for node in body.find_children("*", "GeometryInstance3D", true, false):
		var part := "organes"
		if node.get_script() != null:
			part = (node.get_script() as Script).resource_path.get_file().get_basename()
		elif node is MeshInstance3D and node.material_override is ShaderMaterial:
			part = (node.material_override as ShaderMaterial).shader.resource_path.get_file().get_basename()
		_put(out, seen, "%s, %s" % [who, part], node)


func _put(out: Dictionary, seen: Dictionary, title: String, node: Node) -> void:
	if seen.has(node) or not node is GeometryInstance3D:
		return
	seen[node] = true
	out.get_or_add(title, []).append(node)


# --- Le sort des touffes ---


func _tufts() -> void:
	var cover: Node3D = _world.land._cover
	if not "_beds" in cover:
		return
	# Il lit les listes entières : le tri de la carte graphique s'éteint le temps du compte.
	if cover.has_method("sort_grass"):
		cover.sort_grass(false)
		for i in 60:
			await process_frame
	var camera := root.get_camera_3d()
	var eye := camera.global_position
	var planes := camera.get_frustum()
	var maps := [await _cover_map(eye, 0.0), await _cover_map(eye, 1.0)]
	_say("%-14s %6s %8s %7s %7s %7s %7s %7s   (parts des triangles envoyes)" % [
		"touffes", "quarts", "envoye M", "anneau", "couvert", "champ", "relief", "vues",
	])
	for bed: Dictionary in cover._beds:
		var rows := {}
		for rank: Array in bed.lists + bed.sifted.values():
			for list: Dictionary in rank:
				if list.has("rows"):
					rows[list.mm] = list.rows
		var reach: Vector4 = bed.material.get_shader_parameter("reach")
		var clear: float = bed.material.get_shader_parameter("clear")
		var map: Image = maps[1 if bed.of == "reeds" else 0]
		var only: bool = bed.shade == cover.Shade.ONLY
		var tris := _triangles(bed.sets[0].mesh)
		var sent := 0
		var lost := [0, 0, 0, 0]
		var quarters := 0
		var turn := 0
		for node: MultiMeshInstance3D in bed.nodes:
			if not node.is_visible_in_tree() or not (only or _in_view(planes, node.global_transform * node.custom_aabb)):
				continue
			var from := node.global_position
			var count := node.multimesh.visible_instance_count
			if count < 0:
				count = node.multimesh.instance_count
			var data: PackedFloat32Array = rows.get(node.multimesh, node.multimesh.buffer)
			quarters += 1
			sent += count
			for i in count:
				var at := i * 16
				var spot := Vector2(from.x + data[at + 3], from.z + data[at + 11])
				var away := spot.distance_to(Vector2(eye.x, eye.z))
				var d := away * (0.88 + 0.24 * data[at + 13])
				var size := smoothstep(reach.x, reach.y + 0.001, d) * (1.0 - smoothstep(reach.z, reach.w, d))
				size *= lerpf(0.25, 1.0, smoothstep(clear * 0.5, clear * 1.6, away))
				if size < 0.02:
					lost[0] += 1
					continue
				var pixel := Vector2i(((spot - Vector2(eye.x, eye.z)) / SPAN + Vector2.ONE * 0.5) * DOTS)
				var share := 1.0
				if pixel.x >= 0 and pixel.y >= 0 and pixel.x < DOTS and pixel.y < DOTS:
					share = map.get_pixelv(pixel).r
				if data[at + 12] > share:
					lost[1] += 1
					continue
				if only:
					continue
				turn += 1
				var foot := Vector3(spot.x, _world.land.ground.height(spot.x, spot.y), spot.y)
				if not _in_view(planes, AABB(foot - Vector3(0.5, 0.1, 0.5), Vector3(1.0, 1.0, 1.0))):
					lost[2] += 1
				elif turn % ONE_IN == 0 and _hidden(eye, foot + Vector3.UP * 0.6):
					lost[3] += ONE_IN
		var all := maxf(sent, 1.0)
		_say(
			(
				"%-14s %6d %8.3f %6.1f%% %6.1f%% %6.1f%% %6.1f%% %6.1f%%"
				% [
					bed.name, quarters, sent * tris / 1e6, lost[0] * 100.0 / all, lost[1] * 100.0 / all,
					lost[2] * 100.0 / all, lost[3] * 100.0 / all,
					(sent - lost[0] - lost[1] - lost[2] - lost[3]) * 100.0 / all,
				]
			)
		)


func _triangles(mesh: Mesh) -> int:
	return (mesh as ArrayMesh).surface_get_array_index_len(0) / 3


## Faux si la boîte est entière du mauvais côté d'un plan (même règle que le moteur).
func _in_view(planes: Array[Plane], box: AABB) -> bool:
	for plane in planes:
		if plane.distance_to(box.get_support(-plane.normal)) > 0.0:
			return false
	return true


## Le sol passe-t-il au-dessus du trait qui va de l'œil au haut d'une touffe ?
func _hidden(eye: Vector3, top: Vector3) -> bool:
	var steps := ceili(eye.distance_to(top) / 1.5)
	for k in range(1, steps):
		var at := eye.lerp(top, float(k) / steps)
		if _world.land.ground.height(at.x, at.z) > at.y:
			return true
	return false


## La couverture que le shader de l'herbe calcule autour de l'œil, dessinée de dessus : le même code,
## dont seuls le sommet et le pixel changent.
func _cover_map(eye: Vector3, reed: float) -> Image:
	var cover: Node3D = _world.land._cover
	var code: String = cover.GRASS.code
	var maker: RefCounted = cover.OpenShader.new()
	var place: Vector2i = maker._find(code, "vertex")
	code = code.left(place.x) + """void vertex() {
	vec3 o = VERTEX;
	vec2 uv = map_uv(o.xz);
	vec4 a = open_lod_a(uv, 0.0);
	vec4 b = open_lod_b(uv, 0.0);
	float over = a.x - river_level(o.z);
	vec4 open_shore = open_wide_read(coast_map, o.xz);
	open_spot = o.xz;
	open_lawn = open_parched(open_wide_read(lawn_map, o.xz), open_shore, over);
	crush = open_cover(meadow(a, b, o.z), b, over, open_shore, reed);
}
""" + code.substr(place.y)
	place = maker._find(code, "fragment")
	code = code.left(place.x) + "void fragment() {\n\tALBEDO = vec3(crush);\n}\n" + code.substr(place.y)
	code = code.replace("render_mode ", "render_mode unshaded, ")
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	var from: ShaderMaterial = cover._beds[0].material
	for uniform: Dictionary in shader.get_shader_uniform_list():
		material.set_shader_parameter(uniform.name, from.get_shader_parameter(uniform.name))
	material.set_shader_parameter("reed", reed)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(DOTS, DOTS)
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	# Un sommet au milieu de chaque pixel.
	plane.size = Vector2.ONE * SPAN * (DOTS - 1) / DOTS
	plane.subdivide_width = DOTS - 2
	plane.subdivide_depth = DOTS - 2
	sheet.mesh = plane
	sheet.material_override = material
	view.add_child(sheet)
	var lens := Camera3D.new()
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.size = SPAN
	lens.environment = Environment.new()
	lens.environment.background_mode = Environment.BG_COLOR
	view.add_child(lens)
	root.add_child(view)
	sheet.global_position = Vector3(eye.x, 0.0, eye.z)
	lens.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(eye.x, 10.0, eye.z))
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	var sum := 0.0
	for i in 400:
		sum += image.get_pixel(i % 20 * 40 + 20, i / 20 * 40 + 20).r
	_say("couverture moyenne (%s) : %.3f" % ["roseaux" if reed > 0.5 else "pre", sum / 400.0])
	return image
