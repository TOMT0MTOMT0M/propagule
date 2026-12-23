extends SceneTree
## Contrôle des solides du décor.
## Classe seule, sans fenêtre :
##   godot --headless --path godot --script res://landscape/obstacles_proof.gd
## Paysage construit (carte graphique, petite fenêtre) ; `--shots=<dossier>` dessine les ovales :
##   godot --path godot --resolution 480x270 --script res://landscape/obstacles_proof.gd -- --site=brine
## Verdict : « OBSTACLES: PASS » ou « OBSTACLES: FAIL ».

const Obstacles := preload("obstacles.gd")
const COLORS := {
	&"pierre": Color(1.0, 0.85, 0.1),
	&"bois": Color(0.2, 1.0, 0.3),
	&"ruine": Color(1.0, 0.25, 0.2),
	&"gite": Color(0.2, 0.8, 1.0),
	&"relief": Color(1.0, 0.3, 1.0),
}

var _failed := 0
var _options := {}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if _options.has("site"):
		await _site()
	else:
		_near()
		_leaving()
		_den()
		_dome()
	print("OBSTACLES: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _expect(good: bool, what: String) -> void:
	if not good:
		_failed += 1
		if _failed < 12:
			print("  raté : " + what)


# --- La classe seule ---


func _crowd(rng: RandomNumberGenerator, count: int, wide: float) -> Obstacles:
	var out := Obstacles.new()
	for i in count:
		var at := Vector2(rng.randf_range(-wide, wide), rng.randf_range(-wide, wide))
		var half := Vector2(rng.randf_range(0.03, 1.2), rng.randf_range(0.03, 1.2))
		if i % 40 == 0:
			half = Vector2(rng.randf_range(2.0, 7.0), rng.randf_range(0.1, 2.0))
		out.add(at, half, rng.randf() * TAU, 0.0, 1.0, 0.5, &"pierre", null, i % 3 == 0)
	return out


## Distance au solide par simple balayage de son bord, sans rien partager avec la classe.
func _slow_gap(solid: Obstacles.Solid, at: Vector2) -> float:
	var here := (at - solid.at).rotated(-solid.turn)
	if pow(here.x / solid.half.x, 2.0) + pow(here.y / solid.half.y, 2.0) <= 1.0:
		return 0.0
	var best := INF
	var middle := 0.0
	var span := PI
	for zoom in 4:
		var kept := middle
		for k in 65:
			var a := middle + span * (k / 32.0 - 1.0)
			var gap := here.distance_to(Vector2(cos(a) * solid.half.x, sin(a) * solid.half.y))
			if gap < best:
				best = gap
				kept = a
		middle = kept
		span /= 16.0
	return best


func _near() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var solids := _crowd(rng, 4000, 40.0)
	var everyone := solids.all()
	var met := 0
	for k in 60:
		var at := Vector2(rng.randf_range(-42, 42), rng.randf_range(-42, 42))
		var reach := rng.randf_range(0.05, 3.0)
		var found := solids.near(at, reach)
		var seen := {}
		for solid in found:
			_expect(not seen.has(solid.id), "rendu deux fois")
			seen[solid.id] = true
		met += found.size()
		for solid: Obstacles.Solid in everyone:
			if at.distance_to(solid.at) > reach + solid.reach + 0.01:
				_expect(not seen.has(solid.id), "trop loin")
				continue
			var gap := _slow_gap(solid, at)
			# Au millimètre près, les deux réponses sont bonnes.
			if absf(gap - reach) > 0.001:
				_expect(
					seen.has(solid.id) == (gap < reach),
					"near : écart %.4f, portée %.4f, demi-axes %s" % [gap, reach, solid.half]
				)
			_expect(
				absf(solids.closest(solid, at).distance_to(at) - gap) < 0.001,
				"closest : %.4f au lieu de %.4f" % [solids.closest(solid, at).distance_to(at), gap]
			)
	print("near : 60 disques contre 4000 ovales, %d contacts" % met)


func _leaving() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	var solids := _crowd(rng, 1500, 25.0)
	var before := solids.revision
	var at := Vector2(3.0, -4.0)
	var gone := solids.near(at, 3.6)
	solids.clear(at, 3.6)
	_expect(gone.size() > 5 and solids.near(at, 3.6).is_empty(), "clear")
	_expect(solids.all().size() == 1500 - gone.size(), "clear retire trop ou pas assez")
	_expect(solids.revision > before, "revision")
	var node := Node.new()
	var id := solids.add(
		Vector2(100, 100), Vector2(3.0, 0.2), 0.7, 0.0, 1.0, 0.0, &"ruine", node, true
	)
	solids.add(Vector2(101, 100), Vector2.ONE, 0.0, 0.0, 1.0, 0.0, &"ruine", node, true)
	_expect(solids.near(Vector2(100, 100), 0.1).size() == 2, "deux solides d'un objet")
	solids.remove(id)
	_expect(solids.near(Vector2(100, 100), 0.1).size() == 1 and solids.find(id) == null, "remove")
	solids.drop(node)
	node.free()
	_expect(solids.near(Vector2(100, 100), 9.0).is_empty(), "drop")
	for solid: Obstacles.Solid in solids.all():
		solids.remove(solid.id)
	_expect(solids.circles.is_empty(), "des cercles survivent : %d" % solids.circles.size())
	for list: Array in solids._cases.values():
		_expect(list.is_empty(), "une case garde un solide")
	print("départs : clear, remove, drop")


## Gîte : ovale creux ouvert ; comparé à un nuage de points de la paroi.
func _den() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for turn: float in [0.0, 1.1, -2.6]:
		var solids := Obstacles.new()
		var home := Vector2(7.0, -3.0)
		var id := solids.add(home, Vector2(2.6, 2.0), turn, 0.0, 2.4, 0.0, &"gite")
		var mouth := turn + 0.4
		solids.hollow_out(id, 0.75, mouth, 0.55)
		var solid := solids.find(id)
		_expect(solids.near(home, 0.3).is_empty(), "le milieu du gîte est libre")
		for step in 20:
			_expect(
				solids.near(home + Vector2.from_angle(mouth) * step * 0.2, 0.3).is_empty(),
				"l'entrée est libre"
			)
		_expect(
			solids.near(home - Vector2.from_angle(mouth) * 1.9, 0.3).size() == 1, "le fond arrête"
		)
		var wall := PackedVector2Array()
		for a in 720:
			var way := Vector2.from_angle(a * TAU / 720.0)
			if absf(angle_difference(way.angle() + turn, mouth)) < 0.55:
				continue
			var edge := 1.0 / Vector2(way.x / 2.6, way.y / 2.0).length()
			for r in 11:
				wall.append(home + way.rotated(turn) * edge * lerpf(0.75, 1.0, r / 10.0))
		for k in 60:
			var at := home + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
			var gap := INF
			for p in wall:
				gap = minf(gap, p.distance_to(at))
			var found := solids.closest(solid, at).distance_to(at)
			_expect(
				absf(found - gap) < 0.045, "paroi du gîte : %.3f au lieu de %.3f" % [found, gap]
			)
	print("gîte : milieu et entrée libres, paroi pleine")


func _dome() -> void:
	var solids := Obstacles.new()
	var solid := solids.find(
		solids.add(Vector2.ZERO, Vector2(2.0, 1.0), 0.0, 1.0, 2.0, 0.25, &"pierre")
	)
	_expect(solids.height_over(solid, Vector2(0.9, 0.0)) == 2.0, "le plat")
	_expect(solids.height_over(solid, Vector2(0.0, 1.01)) == 1.0, "dehors")
	var side := solids.height_over(solid, Vector2(0.0, 0.9))
	_expect(side > 1.2 and side < 1.9, "le bord")


# --- Un lieu construit ---


func _site() -> void:
	var land: Node3D = load("res://shore/landscape_stage.gd").new()
	root.add_child(land)
	while not land.is_built():
		await process_frame
	land.settle(0.35, 0.74)
	var solids: Obstacles = land._remains.obstacles
	_compare_circles(solids)
	var den: Node3D = load("res://shore/den.gd").new()
	root.add_child(den)
	den.settle(land)
	var started := Time.get_ticks_usec()
	den.furnish(land)
	print("gîte bâti en %.0f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	land.drop_cleared()
	_expect(is_same(land._remains.blockers, solids.circles), "blockers n'est plus le tableau dérivé")
	var kinds := {}
	for solid: Obstacles.Solid in solids.all():
		kinds[solid.kind] = kinds.get(solid.kind, 0) + 1
	print(
		(
			"%s : %d solides %s, %d cercles"
			% [_options.site, solids.all().size(), kinds, solids.circles.size()]
		)
	)
	_check_entries(land, solids)
	_check_stones(land, solids)
	_time_build(land, solids)
	_time_near(land, solids)
	for solid: Obstacles.Solid in solids.all():
		if solid.kind == &"gite":
			print(
				(
					"gîte : demi-axes %s, creux %.2f, entrée %.0f degrés de chaque côté, haut %.2f m"
					% [
						solid.half,
						solid.hollow,
						rad_to_deg(solid.open_half),
						solid.top - solid.base
					]
				)
			)
	_expect(kinds.has(&"gite"), "pas de gîte")
	if _options.has("shots"):
		await _shots(land, den, solids)


## Chaque solide a son objet en place, un haut, un pied au sol.
func _check_entries(land: Node3D, solids: Obstacles) -> void:
	var worst := 0.0
	for solid: Obstacles.Solid in solids.all():
		var node: Object = instance_from_id(solid.source) if solid.source != 0 else null
		var there: bool = (
			node is Node3D and node.is_inside_tree() and not node.is_queued_for_deletion()
		)
		_expect(there, "%s sans objet en %s" % [solid.kind, solid.at])
		if not there:
			continue
		_expect(
			solid.top - solid.base >= Obstacles.LOW,
			"%s plat : %.3f" % [solid.kind, solid.top - solid.base]
		)
		_expect(
			minf(solid.half.x, solid.half.y) > 0.005 and solid.reach < 5.0,
			"%s de demi-axes %s" % [solid.kind, solid.half]
		)
		# Le pied d'un morceau est le point le plus bas de son emprise.
		var off := absf(solid.base - land.ground.height(solid.at.x, solid.at.y))
		worst = maxf(worst, off / (0.25 + solid.reach))
		_expect(off < 0.25 + solid.reach, "%s : pied à %.2f m du sol" % [solid.kind, off])
	print("pied au plus loin du sol : %.2f fois la marge" % worst)


## Pierres : l'ovale contre les vrais sommets hors de terre.
func _check_stones(land: Node3D, solids: Obstacles) -> void:
	var sizes := PackedFloat32Array()
	var spills := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var index := 0
	for solid: Obstacles.Solid in solids.all():
		var node := instance_from_id(solid.source) as MeshInstance3D
		if node == null or solid.kind != &"pierre":
			continue
		index += 1
		if index % 9 != 0:
			continue
		var out := PackedVector2Array()
		var top := -INF
		var points: PackedVector3Array = (
			node.global_transform
			* (node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		)
		for i in range(0, points.size(), maxi(points.size() / 1500, 1)):
			var p := points[i]
			top = maxf(top, p.y)
			if p.y > land.ground.height(p.x, p.z):
				out.append(Vector2(p.x, p.z))
		var real := Obstacles.oval_around(out)
		if real.is_empty():
			continue
		sizes.append(sqrt(solid.half.x * solid.half.y / (real[1].x * real[1].y)))
		var spill := 0.0
		for p in Geometry2D.convex_hull(out):
			spill = maxf(spill, solids.closest(solid, p).distance_to(p) / solid.reach)
		spills.append(spill)
		tops.append(absf(solid.top - top) * 100.0)
	for list: PackedFloat32Array in [sizes, spills, tops]:
		list.sort()
	if sizes.is_empty():
		return
	print(
		(
			"%d pierres : rayon / vrai rayon %.2f (5 %%) %.2f (moitié) %.2f (95 %%) ; débord %.2f (95 %%) ; hauteur à %.1f cm près (95 %%)"
			% [
				sizes.size(),
				_at(sizes, 0.05),
				_at(sizes, 0.5),
				_at(sizes, 0.95),
				_at(spills, 0.95),
				_at(tops, 0.95)
			]
		)
	)
	_expect(
		_at(sizes, 0.5) > 0.92 and _at(sizes, 0.5) < 1.08 and _at(sizes, 0.95) < 1.25,
		"emprise des pierres"
	)
	_expect(_at(tops, 0.95) < 6.0, "hauteur des pierres")


func _at(list: PackedFloat32Array, share: float) -> float:
	return list[int((list.size() - 1) * share)]


## Refait les mesures à neuf, comme à la construction, formes des maillages connues (les obtenir coûte
## 1 à 5 ms par lieu ; les relire dans le moteur, plusieurs millisecondes chacune, et le décor l'évite).
func _time_build(land: Node3D, solids: Obstacles) -> void:
	var fresh := Obstacles.new()
	fresh.setup(land.ground)
	fresh._shapes = solids._shapes.duplicate()
	var groups := {}
	var seen := {}
	for solid: Obstacles.Solid in solids.all():
		if seen.has(solid.source) or not instance_from_id(solid.source) is MeshInstance3D:
			continue
		seen[solid.source] = true
		var node := instance_from_id(solid.source) as MeshInstance3D
		var name := "autres"
		if node.mesh is ArrayMesh and node.mesh in land._remains.pieces:
			name = "ruines"
		elif solid.kind == &"pierre":
			name = "pierres"
		elif solid.kind == &"relief":
			name = "colonnes"
		elif solid.top - solid.base > 1.5 and solid.kind == &"bois":
			name = "arbres"
		groups.get_or_add(name, []).append([node, solid])
	var total := 0.0
	for name: String in groups:
		var started := Time.get_ticks_usec()
		for entry: Array in groups[name]:
			var node: MeshInstance3D = entry[0]
			var solid: Obstacles.Solid = entry[1]
			match name:
				"ruines":
					fresh.piece(node.mesh, node.global_transform, node)
				"pierres":
					fresh.stone(node.mesh, node.global_transform, node)
				"colonnes":
					fresh.shaft(node.mesh, node.global_transform, node)
				"arbres":
					fresh.tree(node.global_transform, 0.2, 9.0, node)
				_:
					fresh.add(
						solid.at,
						solid.half,
						solid.turn,
						solid.base,
						solid.top,
						solid.flat,
						solid.kind,
						node
					)
		fresh.flush()
		var spent := (Time.get_ticks_usec() - started) / 1000.0
		total += spent
		print("  %s : %d objets, %.1f ms" % [name, groups[name].size(), spent])
	print("construction : %.1f ms" % total)


func _time_near(land: Node3D, solids: Obstacles) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots := PackedVector2Array()
	for i in 4000:
		var z := rng.randf_range(-70, 70)
		spots.append(
			Vector2(
				(
					land.ground.river_x(z)
					+ (
						(1.0 if i % 2 else -1.0)
						* (land.ground.river_half(z) + rng.randf_range(0, 10))
					)
				),
				z
			)
		)
	var met := 0
	var started := Time.get_ticks_usec()
	for at in spots:
		met += solids.near(at, 1.5).size()
	var mean := (Time.get_ticks_usec() - started) / 4000.0
	var slow := PackedFloat32Array()
	for at in spots:
		started = Time.get_ticks_usec()
		solids.near(at, 1.5)
		slow.append(Time.get_ticks_usec() - started)
	slow.sort()
	print(
		(
			"near 1,5 m sur la berge : %.1f µs en moyenne, %.0f µs à 95 %%, %.1f solides rendus"
			% [mean, _at(slow, 0.95), met / 4000.0]
		)
	)


## Anciens cercles d'arrêt (`--base=<relevé>`) contre les nouveaux, au même endroit.
func _compare_circles(solids: Obstacles) -> void:
	if not _options.has("base"):
		return
	var old: Array = FileAccess.open(_options.base, FileAccess.READ).get_var()["before"]
	var shares := PackedFloat32Array()
	var smaller := 0
	var gone := 0
	for circle: Vector3 in old:
		var best := 0.0
		for now in solids.circles:
			var far := Vector2(now.x, now.y).distance_to(Vector2(circle.x, circle.y))
			if far < circle.z:
				best = maxf(best, minf(far + now.z, circle.z * 2.0))
		if best == 0.0:
			gone += 1
			continue
		shares.append(best / circle.z)
		smaller += int(best < circle.z * 0.98)
	shares.sort()
	print(
		(
			"anciens cercles : %d, resserrés %d, sans suite %d ; rayon nouveau / ancien %.2f (5 %%) %.2f (moitié) %.2f (95 %%)"
			% [old.size(), smaller, gone, _at(shares, 0.05), _at(shares, 0.5), _at(shares, 0.95)]
		)
	)


# --- Images : les ovales dessinés sur les objets, au sol (trait) et à leur sommet (trait clair) ---


func _shots(land: Node3D, den: Node3D, solids: Obstacles) -> void:
	land._cover.visible = false
	var lines := ImmediateMesh.new()
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.vertex_color_use_as_albedo = true
	skin.no_depth_test = true
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	skin.disable_fog = true
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for solid: Obstacles.Solid in solids.all():
		var color: Color = COLORS[solid.kind]
		_ring(lines, land.ground, solid, 1.0, color)
		if solid.hollow > 0.0:
			_ring(lines, land.ground, solid, solid.hollow, color)
	lines.surface_end()
	var drawn := MeshInstance3D.new()
	drawn.mesh = lines
	drawn.material_override = skin
	root.add_child(drawn)
	var sky: Node3D = land.weather.sky
	sky.director.hour = 13.0
	sky.force("clear", true)
	var spots := {
		"gite": den.place,
		"rive": Vector2(land.ground.river_x(1.0) + land.ground.river_half(1.0) + 2.0, -2.0)
	}
	if land._remains.ruin_spot != Vector3.ZERO:
		spots["ruine"] = Vector2(land._remains.ruin_spot.x + 1.0, land._remains.ruin_spot.z)
	if _options.has("eye"):
		var e: PackedFloat64Array = (_options.eye as String).split_floats(",")
		spots = {"libre": Vector2(e[0], e[1])}
	var camera: Camera3D = land.walker.camera
	camera.make_current()
	camera.fov = 45.0
	DirAccess.make_dir_recursive_absolute(_options.shots)
	for name: String in spots:
		var at: Vector2 = spots[name]
		var centre := Vector3(at.x, land.ground.height(at.x, at.y), at.y)
		for view: Array in [
			["dessus", Vector3(0.0, 13.0, 0.02)], ["biais", Vector3(4.5, 5.0, 7.5)]
		]:
			camera.global_transform = Transform3D(Basis.IDENTITY, centre + view[1]).looking_at(
				centre, Vector3.FORWARD if view[0] == "dessus" else Vector3.UP
			)
			for i in 40:
				await process_frame
			await RenderingServer.frame_post_draw
			var path := "%s/%s-%s-%s.png" % [_options.shots, _options.site, name, view[0]]
			root.get_texture().get_image().save_png(path)
			print("image : " + path)


func _ring(
	lines: ImmediateMesh, ground: Node3D, solid: Obstacles.Solid, share: float, color: Color
) -> void:
	var last := []
	for k in 41:
		var a := TAU * k / 40.0
		var pair := []
		for wide: float in [-0.012, 0.012]:
			var local := Vector2(
				cos(a) * (solid.half.x * share + wide), sin(a) * (solid.half.y * share + wide)
			)
			var at := solid.at + local.rotated(solid.turn)
			pair.append(Vector3(at.x, ground.height(at.x, at.y) + 0.02, at.y))
		var way := Vector2(cos(a) * solid.half.x, sin(a) * solid.half.y).angle() + solid.turn
		var open := (
			solid.open_half > 0.0 and absf(angle_difference(way, solid.open_at)) < solid.open_half
		)
		if not last.is_empty() and not open:
			for p: Vector3 in [last[0], last[1], pair[0], pair[0], last[1], pair[1]]:
				lines.surface_set_color(color)
				lines.surface_add_vertex(p)
		last = pair
