extends Node3D
## Ce qui signe un lieu : glace, sel, basalte fumant, arbres noyés, ville rendue à la vase, ferrailles,
## lianes, lueurs. Décor seulement.

const Shapes := preload("shapes.gd")
const Place := preload("place.gd")
const Ground := preload("ground.gd")
const Matter := preload("matter.gd")

var _land: Node3D
var _ground: Node3D
var _rng := RandomNumberGenerator.new()


func build(land: Node3D) -> void:
	_land = land
	_ground = land.ground
	_rng.seed = 8800
	for name: String in Place.get_value("features"):
		call("_" + name)


## Les grosses pièces (ville, glace, basalte) confient leur ombre à un double allégé.
func set_geometry(shadow_proxy: bool) -> void:
	for child in get_children():
		var node := child as MeshInstance3D
		if node != null and node.mesh is ArrayMesh and (node.mesh as ArrayMesh).surface_get_array_index_len(0) >= 3000:
			_land._remains.shadow_double(node, shadow_proxy)


func _bank(z: float, out: float, way: float) -> Vector2:
	return Vector2(_ground.river_x(z) + way * (_ground.river_half(z) + out), z)


func _on_ground(at: Vector2, up := 0.0) -> Vector3:
	var low: float = _ground.height(at.x, at.y)
	for off: Vector2 in [Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
		low = minf(low, _ground.height(at.x + off.x, at.y + off.y) + 0.08)
	return Vector3(at.x, low + up, at.y)


func _add(mesh: Mesh, material: Material, at: Vector3, basis := Basis.IDENTITY, reach := 260.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.transform = Transform3D(basis, at)
	node.visibility_range_end = reach
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node


func _solid(layer: int, tiles: float, moss: float, tint: Vector3, stains := 0.3) -> ShaderMaterial:
	var out: ShaderMaterial = _land._remains.material(layer, tiles, moss, stains, 0.15, 0.9)
	out.set_shader_parameter("tint", tint)
	return out


## Repère penché comme le sol sous `at`.
func _lie(at: Vector2) -> Basis:
	return Basis(Quaternion(Vector3.UP, _ground.normal(at.x, at.y)))


## Retire ce qui occupe la place d'un gîte.
func clear(at: Vector2, radius: float) -> void:
	for node in get_children():
		if not (node is MeshInstance3D) or node.position == Vector3.ZERO:
			continue
		var size: float = node.basis.x.length()
		if size < 4.0 and Vector2(node.position.x, node.position.z).distance_to(at) < radius + size * 0.8:
			node.queue_free()


func _turned(lean: float) -> Basis:
	return Basis.from_euler(Vector3(_rng.randfn() * lean, _rng.randf() * TAU, _rng.randfn() * lean))


## Point d'une rive, plus souvent près du départ.
func _spot(near: float, far: float) -> Vector2:
	var z := _rng.randfn(0.0, 34.0) - 8.0
	var way := 1.0 if _rng.randf() < 0.65 else -1.0
	return _bank(z, _rng.randf_range(near, far), way)


## La place du départ reste libre.
func _crowds(at: Vector2, room: float) -> bool:
	return at.distance_to(_bank(1.0, 2.0, 1.0)) < room


func _ice() -> void:
	var ice := Matter.ice()
	var snow := Matter.snow()
	var blocks: Array[ArrayMesh] = []
	for k in 5:
		blocks.append(Shapes.boulder(600 + k, 0.16, 9 if k < 3 else 4))
	# Blocs échoués sur les berges, quelques-uns hauts comme un homme.
	for i in 110:
		var at := _spot(-0.6, 16.0)
		if _crowds(at, 5.0):
			continue
		var size := 0.14 + 0.5 * pow(_rng.randf(), 3.0) + (1.2 if i % 23 == 7 else 0.0)
		var basis := _turned(0.2).scaled_local(Vector3(size, size * _rng.randf_range(0.45, 0.9), size * _rng.randf_range(0.6, 1.0)))
		if not _land._remains.claim(at, size):
			continue
		var frame: Transform3D = _land._remains.seat(at, size)
		var spot := Transform3D(frame.basis * basis, frame.origin + Vector3.UP * basis.y.length() * 0.2)
		spot.origin.y -= _land._remains.daylight(blocks[i % 5], spot, 0.03 + 0.04 * size)
		_add(blocks[i % 5], ice if i % 3 else snow, spot.origin, spot.basis)
		if size > 0.5:
			_land._remains.blockers.append(Vector3(at.x, at.y, size * 0.8))
	# Radeaux sur l'eau.
	var floes: Array[ArrayMesh] = []
	for k in 6:
		floes.append(Shapes.floe(620 + k, 0.11))
	for i in 130:
		var z := _rng.randf_range(-90.0, 90.0)
		var x: float = _ground.river_x(z) + _rng.randf_range(-0.9, 0.9) * _ground.river_half(z)
		if absf(z - 1.0) < 5.0:
			continue
		var size := 0.15 + 0.9 * pow(_rng.randf(), 2.5)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled_local(Vector3(size, 0.6 + size * 0.5, size * _rng.randf_range(0.55, 1.0)))
		# Un radeau flotte : il ne traverse pas la berge.
		var aground := false
		for k in 4:
			var off := Vector2.from_angle(TAU * k / 4.0) * size
			aground = aground or _ground.height(x + off.x, z + off.y) > _ground.water_y(z) - 0.02
		if aground:
			continue
		_add(floes[i % 6], ice if i % 4 else snow, Vector3(x, _ground.water_y(z) - 0.02, z), basis)
	_ice_front()


## Le front de la calotte, au loin : une falaise continue, fendue en lames verticales, litée,
## couronnée de séracs et de neige. Les couleurs sont portées par les sommets.
func _ice_front() -> void:
	var glacier := StandardMaterial3D.new()
	glacier.vertex_color_use_as_albedo = true
	glacier.vertex_color_is_srgb = true
	glacier.roughness = 0.55
	var walls: Array[ArrayMesh] = []
	for k in 4:
		walls.append(_ice_wall(640 + k))
	var count := 36
	for i in count:
		var turn := PI * 0.25 + (i + 0.5) / count * PI * 1.5
		var far := 152.0 + 16.0 * sin(turn * 5.0) + _rng.randf_range(-4.0, 4.0)
		var at := Vector2(cos(turn), sin(turn)) * far
		var wide := far * PI * 1.5 / count * 1.45
		var tall := 8.0 + 3.5 * sin(turn * 3.0 + 1.0) + _rng.randf_range(-1.5, 2.0)
		# La face regarde le centre de la vallée.
		var inward := Vector3(-cos(turn), 0.0, -sin(turn))
		var basis := Basis(Vector3.UP.cross(inward), Vector3.UP, inward)
		var base := _on_ground(at, -1.0)
		_add(walls[i % 4], glacier, base, basis.scaled_local(Vector3(wide, tall, 10.0)), 900.0)


## Pan de front glaciaire : x de -0,5 à 0,5, pied en y = 0, haut vers 1, face vers +z.
func _ice_wall(seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	var columns := 44
	var rows := 22
	var points: Array[Vector3] = []
	var colors: Array[Color] = []
	for j in rows + 1:
		var t := float(j) / rows
		for i in columns + 1:
			var x := float(i) / columns - 0.5
			# Lames de glace : des retraits francs d'une colonne à l'autre.
			var slab := lerpf(noise.get_noise_1d(x * 5.0), snappedf(noise.get_noise_1d(x * 9.0), 0.16), 0.5)
			var cleft := maxf(0.0, 1.0 - absf(noise.get_noise_1d(x * 20.0 + 30.0)) * 7.0)
			# Une crête bosselée : ni aiguilles, ni toits plats d'immeubles.
			var crest := 0.84 + 0.34 * noise.get_noise_1d(x * 3.5 + 60.0) + 0.09 * noise.get_noise_1d(x * 17.0)
			crest -= 0.06 * cleft
			# Les bords retombent : deux pans voisins se recouvrent sans marche.
			crest *= 1.0 - 0.28 * smoothstep(0.30, 0.5, absf(x))
			var up := minf(t / 0.7, 1.0)
			var bed := up * 6.0 + noise.get_noise_2d(x * 3.0, up * 2.0) * 1.2
			var ledge := 0.07 * (bed - floorf(bed))
			var face := 0.5 * slab - 0.22 * cleft - 0.55 * up * up - ledge + 0.10 * noise.get_noise_2d(x * 14.0, up * 4.0)
			var at := Vector3(x, crest * up, face)
			if t > 0.7:
				var back := (t - 0.7) / 0.3
				at = Vector3(x, crest * (1.0 - back * back) + 0.05 * noise.get_noise_2d(x * 12.0, back * 5.0), face - back * 1.1)
			points.append(at)
			var tone := Color(0.60, 0.70, 0.75).lerp(Color(0.42, 0.54, 0.61), clampf(1.0 - up * 1.7, 0.0, 1.0))
			tone = tone.lerp(Color(0.74, 0.79, 0.82), 0.5 * smoothstep(0.0, 0.3, noise.get_noise_2d(x * 4.0, floorf(bed) * 3.0)))
			tone = tone.lerp(Color(0.22, 0.38, 0.49), cleft)
			if t > 0.5:
				tone = tone.lerp(Color(0.88, 0.90, 0.93), smoothstep(0.5, 0.74, t))
			colors.append(tone)
	var b := Shapes.Builder.new()
	for j in rows:
		for i in columns:
			var a := j * (columns + 1) + i
			# Triangles séparés : les cassures de la glace restent franches.
			for tri: Array in [[a, a + 1, a + columns + 1], [a + 1, a + columns + 2, a + columns + 1]]:
				var p0 := points[tri[0]]
				var p1 := points[tri[1]]
				var p2 := points[tri[2]]
				var normal := (p1 - p0).cross(p2 - p0).normalized()
				var first := b.vertices.size()
				for k: int in tri:
					b.point(points[k], normal, Vector2.ZERO, colors[k])
				b.triangle(first, first + 1, first + 2)
	return b.commit(ArrayMesh.new())


## Prisme irrégulier à `sides` pans, posé à plat (colonne de basalte, chicot).
func _slab(sides: int, radius: float, tall: float, tip := 0.0) -> ArrayMesh:
	var b := Shapes.Builder.new()
	var rim := PackedVector3Array()
	for k in sides:
		var a := TAU * k / sides
		var r := radius * _rng.randf_range(0.75, 1.2)
		rim.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	for k in sides:
		var p := rim[k]
		var q := rim[(k + 1) % sides]
		var out := (p + q).normalized()
		var first := b.vertices.size()
		for v: Vector3 in [p, q, p + Vector3.UP * tall, q + Vector3.UP * tall]:
			b.point(v, out, Vector2.ZERO)
		b.triangle(first, first + 1, first + 2)
		b.triangle(first + 1, first + 3, first + 2)
		var top := b.vertices.size()
		b.point(Vector3.UP * (tall + tip), Vector3.UP, Vector2.ZERO)
		b.point(p + Vector3.UP * tall, Vector3.UP, Vector2.ZERO)
		b.point(q + Vector3.UP * tall, Vector3.UP, Vector2.ZERO)
		b.triangle(top, top + 1, top + 2)
	return b.commit(ArrayMesh.new())


func _salt() -> void:
	var salt := Matter.salt()
	var clusters: Array[ArrayMesh] = []
	for k in 6:
		clusters.append(Matter.crystals(_rng))
	var pads: Array[ArrayMesh] = []
	for k in 8:
		pads.append(Shapes.floe(640 + k, 0.09))
	var mounds: Array[ArrayMesh] = []
	for k in 4:
		mounds.append(Shapes.boulder(660 + k, 0.2, 7, 3))
	# Bouquets sur les berges, enfoncés dans leur croûte.
	for i in 170:
		var at := _spot(-0.8, 5.0)
		if i % 4 == 0:
			at = _spot(5.0, 26.0)
		if _crowds(at, 3.5):
			continue
		var big := _rng.randf_range(0.12, 0.4) * (2.4 if i % 19 == 3 else 1.0)
		var basis := _turned(0.1).scaled_local(Vector3(big, big * _rng.randf_range(0.5, 1.0), big))
		_add(clusters[i % 6], salt, _on_ground(at, -big * 0.06), basis, 120.0)
		var wide := minf(big * _rng.randf_range(1.6, 3.2), 0.8)
		if _ground.normal(at.x, at.y).y > 0.9:
			_add(pads[i % 8], salt, _land._remains.seat(at, wide, 1.0).origin + Vector3.UP * 0.01, _lie(at) * Basis(Vector3.UP, _rng.randf() * TAU).scaled_local(Vector3(wide, 0.6, wide * 0.7)), 90.0)
		if i % 9 == 0:
			var tall := _rng.randf_range(0.3, 0.9)
			var side := at + Vector2(_rng.randfn(), _rng.randfn()) * 0.6
			_add(mounds[i % 4], salt, _on_ground(side, tall * 0.2), _turned(0.3).scaled_local(Vector3(tall * 0.7, tall, tall * 0.6)))
	# Liseré pris au ras de l'eau : des croûtes qui se chevauchent, de toutes tailles.
	for i in 1100:
		var z := _rng.randfn(0.0, 30.0)
		var at := _bank(z, _rng.randfn(-0.05, 0.3), 1.0 if i % 2 else -1.0)
		var wide := 0.07 + 0.45 * pow(_rng.randf(), 2.5)
		var land_y: float = _ground.height(at.x, at.y)
		var high := maxf(land_y, _ground.water_y(z)) - 0.025
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled_local(Vector3(wide, 0.45, wide * _rng.randf_range(0.35, 0.8)))
		if land_y > _ground.water_y(z) and _ground.normal(at.x, at.y).y < 0.88:
			continue
		if land_y > _ground.water_y(z):
			basis = _lie(at) * basis
		_add(pads[i % 8], salt, Vector3(at.x, high, at.y), basis, 60.0)


## Orgues de basalte, sources chaudes et leurs fumées.
func _vents() -> void:
	var basalt := _solid(2, 0.8, 0.35, Vector3(0.9, 0.95, 1.05))
	var columns: Array[ArrayMesh] = []
	for k in 4:
		columns.append(_slab(6, 0.42, 1.0))
	var groups := [
		_bank(-14.0, 6.0, 1.0), _bank(10.0, 9.0, 1.0), _bank(-4.0, 3.0, -1.0), _bank(24.0, 2.0, -1.0),
		_bank(-34.0, 9.0, 1.0), _bank(36.0, 6.0, 1.0), _bank(-30.0, 16.0, -1.0), _bank(6.0, 17.0, -1.0),
		_bank(-6.0, 22.0, 1.0),
	]
	for g in groups.size():
		var home: Vector2 = groups[g]
		var tall := _rng.randf_range(2.2, 5.5)
		for i in range(-4, 5):
			for j in range(-4, 5):
				var cell := Vector2(i + 0.5 * (j % 2), j * 0.87) * 0.72
				var fall := 1.0 - cell.length() / 3.0 + _rng.randf_range(-0.18, 0.18)
				if fall <= 0.05:
					continue
				var at := home + cell
				var high := tall * snappedf(fall, 0.16) + 0.25
				_add(columns[(i + j + 8) % 4], basalt, _on_ground(at, -0.4), Basis.from_scale(Vector3(1.0, high + 0.4, 1.0)))
		_land._remains.blockers.append(Vector3(home.x, home.y, 1.9))
	var puff := _steam_material()
	for spot: Vector2 in [
		_bank(-9.0, 0.6, 1.0), _bank(13.0, -0.8, 1.0), _bank(-22.0, 1.5, -1.0), _bank(4.0, -1.2, -1.0),
		_bank(-28.0, 5.0, 1.0), _bank(30.0, 1.0, 1.0), _bank(-7.0, 12.0, 1.0),
	]:
		var base := _on_ground(spot, 0.05)
		base.y = maxf(base.y, _ground.water_y(spot.y) + 0.05)
		_steam(base, puff, _rng.randf_range(0.7, 1.4))
		# Croûte minérale blanche et ocre autour de la bouche.
		for k in 9:
			var at := spot + Vector2(_rng.randfn(), _rng.randfn()) * 0.5
			var crust := _solid(5, 1.6, 0.0, Vector3(2.2, 1.7, 1.0) if k % 3 else Vector3(2.6, 2.5, 2.2), 0.0)
			var size := _rng.randf_range(0.1, 0.35)
			_add(_land._remains.rocks[k % 4], crust, _on_ground(at), _turned(0.3).scaled(Vector3(size, size * 0.3, size)), 60.0)


func _steam_material() -> StandardMaterial3D:
	var blur := GradientTexture2D.new()
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	blur.gradient = fade
	blur.fill = GradientTexture2D.FILL_RADIAL
	blur.fill_from = Vector2(0.5, 0.5)
	blur.fill_to = Vector2(0.5, 0.0)
	var out := StandardMaterial3D.new()
	out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	out.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	out.vertex_color_use_as_albedo = true
	out.albedo_texture = blur
	out.albedo_color = Color(0.80, 0.85, 0.90)
	out.proximity_fade_enabled = true
	out.proximity_fade_distance = 0.8
	return out


func _steam(at: Vector3, material: StandardMaterial3D, size: float) -> void:
	var smoke := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	smoke.mesh = quad
	smoke.amount = 46
	smoke.lifetime = 7.0
	smoke.preprocess = 7.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.4 * size
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.gravity = Vector3(0.12, 0.10, 0.05)
	smoke.initial_velocity_min = 0.35
	smoke.initial_velocity_max = 0.75
	smoke.scale_amount_min = 1.0 * size
	smoke.scale_amount_max = 2.6 * size
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(1.0, 1.0))
	smoke.scale_amount_curve = grow
	var thin := Gradient.new()
	thin.set_color(0, Color(1, 1, 1, 0.0))
	thin.set_color(1, Color(1, 1, 1, 0.0))
	thin.add_point(0.18, Color(1, 1, 1, 0.20))
	smoke.color_ramp = thin
	smoke.position = at
	add_child(smoke)


## Cyprès morts debout dans l'eau et leurs genoux.
func _drowned() -> void:
	var bark: ShaderMaterial = _land._remains.material(7, 0.9, 0.5, 0.2, 0.25, 0.8)
	bark.set_shader_parameter("tint", Vector3(1.25, 1.15, 1.0))
	var none := StandardMaterial3D.new()
	var trunks: Array[ArrayMesh] = []
	for k in 4:
		var spec := {"habit": "broad", "tall": 7.0, "trunk": 0.30, "branches": 7, "first": 0.45, "card": 0.3, "sprigs": 1, "bare": true}
		var mesh := Shapes.tree(9100 + k, spec, 0)
		mesh.surface_set_material(0, bark)
		mesh.surface_set_material(1, none)
		trunks.append(mesh)
	var moss := _hanging_material(Color(0.20, 0.22, 0.12))
	var made := 0
	for i in 900:
		if made >= 70:
			break
		var z := _rng.randfn(-6.0, 34.0)
		var at := Vector2(_ground.river_x(z) + _rng.randf_range(-28.0, 28.0), z)
		var deep: float = _ground.water_y(z) - _ground.height(at.x, at.y)
		if deep < 0.05 or deep > 1.0 or _crowds(at, 6.0):
			continue
		made += 1
		var size := _rng.randf_range(0.35, 1.0)
		var base := _on_ground(at)
		_add(trunks[made % 4], bark, base, _turned(0.07).scaled(Vector3.ONE * size))
		if size > 0.5:
			_land._remains.blockers.append(Vector3(at.x, at.y, 0.35 * size))
		# Barbes pendantes.
		if made % 2 == 0:
			_hang(base + Vector3.UP * 4.6 * size, moss, 14, 1.3 * size, 1.4 * size)
		for k in _rng.randi_range(2, 6):
			var knee := at + Vector2(_rng.randfn(), _rng.randfn()) * 0.7
			var tall := _rng.randf_range(0.2, 0.55)
			_add(_slab(8, 0.07, 0.02, tall), bark, _on_ground(knee, -0.02), _turned(0.1), 60.0)


func _hanging_material(color: Color) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.albedo_color = color
	out.roughness = 1.0
	out.cull_mode = BaseMaterial3D.CULL_DISABLED
	out.backlight_enabled = true
	out.backlight = color
	return out


## Filaments qui tombent d'un houppier : barbes de mousse ou lianes.
func _hang(centre: Vector3, material: Material, count: int, spread: float, drop: float) -> void:
	var b := Shapes.Builder.new()
	for k in count:
		var at := Vector3(_rng.randfn() * spread * 0.5, _rng.randfn() * 0.4, _rng.randfn() * spread * 0.5)
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var long := drop * _rng.randf_range(0.35, 1.0)
		for s in 7:
			var t := s / 6.0
			path.append(at + Vector3(_rng.randfn() * 0.05, -long * t, _rng.randfn() * 0.05))
			radii.append(0.018 * (1.0 - t * 0.8) * (1.0 + 0.8 * _rng.randf()))
		Shapes.tube(b, path, radii, 4)
	_add(b.commit(ArrayMesh.new()), material, centre, Basis.IDENTITY, 90.0)


func _lianas() -> void:
	var vine := _hanging_material(Color(0.075, 0.12, 0.025))
	var trees: Array = _land._cover._lods[0].fine
	for i in mini(70, trees.size()):
		var tree: Node3D = trees[i]
		var size: float = tree.basis.get_scale().x
		var high: float = _land.Cover.KINDS[0].tall * size
		_hang(tree.position + Vector3.UP * high * 0.55, vine, 11, high * 0.28, high * 0.45)


## Une ville basse rendue à la vase : des dalles en rangs, des angles de murs, tout un quartier.
func _city() -> void:
	var pieces: Array[ArrayMesh] = _land._remains.pieces
	var skins: Array[ShaderMaterial] = _land._remains._concrete
	if pieces.is_empty():
		return
	for i in range(-6, 7):
		for j in range(-2, 4):
			if _rng.randf() < 0.35:
				continue
			var z := i * 15.0 + 7.0 + _rng.randf_range(-1.5, 1.5)
			# Des deux côtés de l'eau, et dedans : les pâtés de maisons s'alignent encore.
			var x: float = _ground.river_x(z) + j * 13.0 - 6.0 + _rng.randf_range(-1.5, 1.5)
			var at := Vector2(x, z)
			if _crowds(at, 10.0) or absf(at.y - 1.0) < 6.0 or at.x < _ground.river_x(z) - 6.0 and z < -40.0 and z > -80.0:
				continue
			var kind := _rng.randi_range(0, 2)
			var basis := Basis.from_euler(Vector3(_rng.randfn() * 0.13, _rng.randfn() * 0.06, _rng.randfn() * 0.13))
			var size := _rng.randf_range(0.8, 1.7)
			var mesh := pieces[kind]
			var skin: ShaderMaterial = skins[[1, 0, 2][kind]]
			if not _land._remains.claim(at, 1.6 * size):
				continue
			var base := _on_ground(at, -0.25)
			base.y = maxf(base.y, _ground.water_y(z) - 0.9)
			var node := _add(mesh, skin, base, basis.scaled(Vector3.ONE * size))
			if base.y > _ground.water_y(z) - 0.5:
				_land._remains.settle_piece(node, 0.9)
			_land._remains.blockers.append(Vector3(at.x, at.y, 1.4 * size))
			if _rng.randf() < 0.45:
				_land._remains._creepers(node, mesh, 420)


## `rest` positif : le tuyau est couché sur le sol, son axe à cette hauteur.
func _rusty_pipe(points: Array, radius: float, material: Material, rest := -1.0) -> void:
	var path := PackedVector3Array()
	for k in points.size() - 1:
		for s in 8:
			var t := s / 8.0
			var p: Vector3 = points[k]
			path.append(p.cubic_interpolate(points[k + 1], points[maxi(k - 1, 0)], points[mini(k + 2, points.size() - 1)], t))
	path.append(points[-1])
	if rest >= 0.0:
		for i in path.size():
			path[i].y = _ground.height(path[i].x, path[i].z) + rest
	var radii := PackedFloat32Array()
	radii.resize(path.size())
	radii.fill(radius)
	var b := Shapes.Builder.new()
	Shapes.tube(b, path, radii, 10, true)
	# Brides à intervalles réguliers : on reconnaît la main.
	for k in range(4, path.size() - 2, 7):
		var flange := PackedFloat32Array([radius * 1.45, radius * 1.45])
		Shapes.tube(b, PackedVector3Array([path[k], path[k].move_toward(path[k + 1], radius * 0.7)]), flange, 10)
	b.uvs.resize(b.vertices.size())
	_add(b.commit(ArrayMesh.new()), material, Vector3.ZERO)


func _pipes() -> void:
	var rust := _solid(5, 1.1, 0.15, Vector3(0.95, 0.46, 0.25), 0.9)
	var black := _solid(5, 1.1, 0.0, Vector3(0.20, 0.17, 0.14), 0.5)
	for line: Array in [[-16.0, 5.0, 1.0, 0.24], [18.0, 8.0, 1.0, 0.16], [-30.0, 3.0, -1.0, 0.3]]:
		var points := []
		var z: float = line[0]
		for k in 6:
			var at := _bank(z - 6.0 + k * 3.4, float(line[1]) + sin(k * 2.0) * 1.6 - (3.0 if k >= 4 else 0.0), line[2])
			points.append(_on_ground(at, 0.25 + 0.2 * sin(k * 1.7)))
		_rusty_pipe(points, line[3], rust, float(line[3]) * 0.6)
	# Chevalements de puits, debout dans la steppe et dans l'eau.
	for spot: Vector2 in [_bank(-24.0, 12.0, 1.0), _bank(30.0, -5.0, 1.0), _bank(-52.0, 30.0, 1.0), _bank(46.0, 24.0, -1.0)]:
		var base := _on_ground(spot)
		var tall := _rng.randf_range(5.0, 9.0)
		var wide := tall * 0.2
		var lean := Vector3(_rng.randfn() * 0.6, 0.0, _rng.randfn() * 0.6)
		var corners := [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, -1)]
		for c in 4:
			var foot: Vector3 = base + corners[c] * wide
			foot.y = _ground.height(foot.x, foot.z) - 0.3
			var head: Vector3 = base + corners[c] * wide * 0.3 + Vector3.UP * tall + lean
			_rusty_pipe([foot, head], 0.09, rust)
			for level in 3:
				var a := foot.lerp(head, (level + 0.3) / 3.3)
				var next: Vector3 = base + corners[(c + 1) % 4] * wide + Vector3.DOWN * 0.3
				var up: Vector3 = base + corners[(c + 1) % 4] * wide * 0.3 + Vector3.UP * tall + lean
				_rusty_pipe([a, next.lerp(up, (level + 0.9) / 3.3)], 0.045, rust)
		_land._remains.blockers.append(Vector3(spot.x, spot.y, wide * 1.2))
	# Nappes noires figées au bord.
	for i in 50:
		var z := _rng.randf_range(-40.0, 40.0)
		var at := _bank(z, _rng.randf_range(-0.3, 2.5), 1.0 if i % 2 else -1.0)
		var size := _rng.randf_range(0.15, 0.7)
		_add(_land._remains.pebbles[i % 3], black, _land._remains.seat(at, size, 1.0).origin, _lie(at) * _turned(0.0).scaled_local(Vector3(size, size * 0.2, size * 0.8)), 60.0)


## La mine : voies et ferrailles rouillées, déblais.
func _mine() -> void:
	var rust := _solid(5, 1.3, 0.0, Vector3(0.80, 0.30, 0.16), 0.9)
	for side: float in [-0.35, 0.35]:
		var points := []
		for k in 9:
			var z := -26.0 + k * 3.0
			var at := _bank(z, 6.0 + side + maxf(k - 6.0, 0.0) * -2.4, 1.0)
			points.append(_on_ground(at, 0.07 + maxf(k - 6.0, 0.0) * 0.12))
		_rusty_pipe(points, 0.045, rust, 0.08)
	for k in 30:
		var z := -26.0 + k * 0.65
		var at := _bank(z, 6.0, 1.0)
		var tie := BoxMesh.new()
		tie.size = Vector3(1.1, 0.08, 0.2)
		var rest := Vector3(at.x, _ground.height(at.x, at.y) + 0.01, at.y)
		_add(tie, rust, rest, _lie(at) * Basis(Vector3.UP, _rng.randfn() * 0.12), 80.0)
	for i in 5:
		var at := _bank(-30.0 + i * 15.0, 10.0 + (i % 2) * 8.0, -1.0 if i % 2 else 1.0)
		var base := _on_ground(at)
		var lean := Vector3(_rng.randfn(), 0.0, _rng.randfn())
		_rusty_pipe([base + Vector3.DOWN * 0.3, base + Vector3.UP * 3.4 + lean], 0.13, rust)
		_rusty_pipe([base + Vector3.UP * 3.0 + lean * 0.9, base + Vector3.UP * 0.4 + Vector3(2.0, 0.0, 1.0)], 0.07, rust)


## Ce que l'explosion a laissé : roche vitrifiée dont les cassures battent, champignons trop grands.
func _glow() -> void:
	var glass := _solid(2, 0.7, 0.05, Vector3(0.35, 0.42, 0.40), 0.0)
	glass.set_shader_parameter("glow", Vector3(0.05, 0.75, 0.48))
	var rocks: Array[ArrayMesh] = _land._remains.rocks
	for i in 70:
		var at := _spot(0.2, 20.0)
		if _crowds(at, 4.0):
			continue
		var size := 0.2 + 0.7 * pow(_rng.randf(), 2.5)
		var tall := size * (2.6 if i % 6 == 0 else 1.0)
		var turned := _turned(0.22).scaled_local(Vector3(size, tall, size))
		if not _land._remains.claim(at, size):
			continue
		var frame: Transform3D = _land._remains.seat(at, size, 0.4)
		var spot := Transform3D(frame.basis * turned, frame.origin + Vector3.UP * tall * 0.2)
		spot.origin.y -= _land._remains.daylight(rocks[i % 4], spot, 0.03 + 0.04 * size)
		_add(rocks[i % 4], glass, spot.origin, spot.basis)
		if size > 0.45:
			_land._remains.blockers.append(Vector3(at.x, at.y, size * 0.8))
	var cap := StandardMaterial3D.new()
	cap.albedo_color = Color(0.10, 0.16, 0.13)
	cap.roughness = 0.35
	cap.emission_enabled = true
	cap.emission = Color(0.08, 0.85, 0.55)
	cap.emission_energy_multiplier = 0.55
	var homes := [_bank(1.0, 7.0, 1.0), _bank(-7.0, 3.0, 1.0), _bank(9.0, 2.0, 1.0)]
	for i in 26:
		homes.append(_spot(0.3, 14.0))
	for home: Vector2 in homes:
		var b := Shapes.Builder.new()
		var origin := _on_ground(home)
		for k in _rng.randi_range(6, 16):
			var at := home + Vector2(_rng.randfn(), _rng.randfn()) * 0.22
			var foot := _on_ground(at) - origin
			var tall := _rng.randf_range(0.03, 0.17)
			var head := foot + Vector3(_rng.randfn() * 0.03, tall, _rng.randfn() * 0.03)
			Shapes.tube(b, PackedVector3Array([foot, head]), PackedFloat32Array([0.006, 0.004]), 4)
			Shapes.ball(b, head, Basis.from_scale(Vector3(1.0, 0.55, 1.0) * tall * 0.22), Color.WHITE, 4, 8, true)
		_add(b.commit(ArrayMesh.new()), cap, origin, Basis.IDENTITY, 60.0)
	# Deux lueurs qui portent sur le sol, au loin : on les voit sans savoir d'où elles viennent.
	for spot: Vector2 in [_bank(-11.0, 6.0, 1.0), _bank(16.0, 4.0, -1.0)]:
		var light := OmniLight3D.new()
		light.light_color = Color(0.15, 1.0, 0.65)
		light.light_energy = 1.6
		light.omni_range = 9.0
		light.position = _on_ground(spot, 0.7)
		add_child(light)
