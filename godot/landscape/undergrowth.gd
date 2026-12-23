extends Node3D
## Ce qui donne envie de s'approcher et ce qu'on foule : plantes comestibles (baies, pousses, champignons),
## bois mort, litière, brindilles, cailloux, laisses de crue, insectes et pollen. Décor seulement : ce qui
## se mange sera un état du serveur ; `edibles` en donne les emplacements de la preuve.

const Shapes := preload("shapes.gd")
const Ground := preload("ground.gd")
const Place := preload("place.gd")
const Forms := preload("litter_forms.gd")
const PropsSow := preload("props_sow.gd")
const GLADE_RES := 768

## Position et genre (0 baies, 1 pousses, 2 champignons).
var edibles: Array = []

var _ground: Node3D
var _cover: Node3D
var _rng := RandomNumberGenerator.new()
## Trois variantes d'un même corps : immobile, feuille trouée, et ce qui bouge (seul à payer la passe de mouvement).
var _prop: Shader = load("res://landscape/shaders/prop.gdshader")
var _prop_leaf: Shader = load("res://landscape/shaders/prop_leaf.gdshader")
var _prop_live: Shader = load("res://landscape/shaders/prop_live.gdshader")
var _glades := Image.create_empty(GLADE_RES, GLADE_RES, false, Image.FORMAT_L8)
var _air: Array[MultiMeshInstance3D] = []
## Ombrage des feuillages vu du ciel : la litière et la mousse s'y amassent.
var _canopy := Image.create_empty(GLADE_RES, GLADE_RES, false, Image.FORMAT_L8)
## Coussins posés par la scène (souches, troncs) : ils suivent la règle de taille de la litière.
var _cushions: Array[MeshInstance3D] = []
var _rock: ShaderMaterial
var _moss: Array[ArrayMesh] = []
var _moss_skin: ShaderMaterial
var _canopy_texture: ImageTexture
## Comestibles et leur double d'ombre.
var _shaded: Array[MeshInstance3D] = []
## Petits objets de `res://props/`, semés en dernier.
var props: Node3D


func build(ground: Node3D, cover: Node3D, remains: Node3D, start: Vector2) -> void:
	_ground = ground
	_cover = cover
	_rng.seed = 7300
	_glades.fill(Color.BLACK)
	_rock = remains.material(2, 1.0, 0.0, 0.0, 0.0, 1.0)
	_shade_map()
	_grow_edibles(start)
	_fallen_wood(remains, start)
	_file_trunks(remains.obstacles)
	_litter()
	_flying()
	# Avant le masque des clairières : l'herbe s'écarte aussi autour d'eux.
	props = PropsSow.new()
	add_child(props)
	await props.build(self, remains, start)
	var mask := ImageTexture.create_from_image(_glades)
	for material: ShaderMaterial in cover.living:
		material.set_shader_parameter("glades", mask)


func set_scale_factor(layers: RefCounted) -> void:
	if props != null:
		props.set_scale_factor(layers)
	for node in _cushions:
		node.visible = layers.alive("litter")
	for node in _air:
		node.visible = layers.alive("fauna")
		(node.material_override as ShaderMaterial).set_shader_parameter(
			"box", 4.0 * clampf(layers.ratio, 0.3, 1.5)
		)


## Jusqu'où (m) les comestibles projettent une ombre, par un double qui ne fait que cela.
func set_geometry(prop_shade: float) -> void:
	for node in _shaded:
		var near: bool = prop_shade < node.visibility_range_end
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if near else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var twin := node.get_child(0) as MeshInstance3D
		twin.visible = near
		twin.visibility_range_end = prop_shade


func follow(eye: Vector3) -> void:
	for node in _air:
		(node.material_override as ShaderMaterial).set_shader_parameter("focus", eye)


func _material(niche: int, sway: float, variation: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = _prop_live if niche == 4 or sway > 0.0 else _prop
	_ground.bind(out)
	out.set_shader_parameter("niche", niche)
	out.set_shader_parameter("sway", sway)
	out.set_shader_parameter("variation", variation)
	_cover.living.append(out)
	return out


func _shade_map() -> void:
	_canopy.fill(Color.BLACK)
	for lod: Dictionary in _cover._lods:
		var radius: float = clampf(float(lod.tall) * 0.32, 0.6, 3.8)
		for tree: Node3D in lod.fine:
			var at := Vector2(tree.position.x, tree.position.z)
			_stamp(_canopy, at, radius, 1.0 if lod.tall > 4.0 else 0.75)
			# Au pied des grands arbres l'ombre éclaircit l'herbe : on y voit le tapis de feuilles.
			if lod.tall > 4.0:
				_glade(at, radius * 0.7, 0.82)
	_canopy_texture = ImageTexture.create_from_image(_canopy)


## Clairière : l'herbe s'écarte pour qu'on voie ce qui s'y trouve.
func _glade(at: Vector2, radius: float, strength: float) -> void:
	_stamp(_glades, at, radius, strength)


func _stamp(map: Image, at: Vector2, radius: float, strength: float) -> void:
	var pixel: float = Ground.NEAR_SIZE / GLADE_RES
	var c := Vector2i(((at / Ground.NEAR_SIZE + Vector2.ONE * 0.5) * GLADE_RES).floor())
	var reach := ceili(radius / pixel) + 1
	for j in range(maxi(c.y - reach, 0), mini(c.y + reach + 1, GLADE_RES)):
		for i in range(maxi(c.x - reach, 0), mini(c.x + reach + 1, GLADE_RES)):
			var w := (
				(Vector2(i, j) + Vector2(0.5, 0.5)) * pixel - Vector2.ONE * Ground.NEAR_SIZE * 0.5
			)
			var v := strength * smoothstep(radius, radius * 0.45, w.distance_to(at))
			if v > map.get_pixel(i, j).r:
				map.set_pixel(i, j, Color(v, v, v))


func _leaf(
	b: Shapes.Builder,
	base: Vector3,
	way: Vector3,
	length: float,
	width: float,
	color: Color,
	curl := 0.25
) -> void:
	var side := way.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.5:
		side = Vector3.RIGHT
	var face := side.cross(way).normalized()
	if face.y < 0.0:
		face = -face
	var previous := -1
	for s in 4:
		var t := s / 3.0
		var half := width * 0.5 * sin(PI * clampf(t * 0.85 + 0.08, 0.0, 1.0))
		var at := base + way * length * t + face * length * curl * sin(PI * t) * 0.5
		var first := b.point(
			at - side * half + face * half * 0.4,
			(face + side * 0.3).normalized(),
			Vector2(0, t),
			color
		)
		b.point(at, face, Vector2(0.5, t), color.darkened(0.25))
		b.point(
			at + side * half + face * half * 0.4,
			(face - side * 0.3).normalized(),
			Vector2(1, t),
			color
		)
		if previous >= 0:
			for k in 2:
				b.triangle(previous + k, previous + k + 1, first + k)
				b.triangle(previous + k + 1, first + k + 1, first + k)
		previous = first


func _stem(
	b: Shapes.Builder, path: PackedVector3Array, from: float, to: float, color: Color, sides := 5
) -> void:
	var radii := PackedFloat32Array()
	for i in path.size():
		radii.append(lerpf(from, to, float(i) / (path.size() - 1)))
	var first := b.colors.size()
	Shapes.tube(b, path, radii, sides)
	for i in range(first, b.colors.size()):
		b.colors[i] = color


## Arbrisseau bas chargé de grappes bleu nuit, pruinées : rien d'autre n'a cette couleur dans le pré.
func _berry_bush() -> ArrayMesh:
	var b := Shapes.Builder.new()
	for stem in 6:
		var turn := stem * 2.4 + _rng.randf()
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var tall := _rng.randf_range(0.26, 0.46)
		var path := PackedVector3Array()
		for i in 6:
			var t := i / 5.0
			path.append(out * (0.03 + 0.20 * t * t) + Vector3.UP * (tall * sin(t * 1.8)))
		_stem(b, path, 0.009, 0.003, Color(0.10, 0.055, 0.035, 0.1))
		for i in range(1, 6):
			for k in 3:
				var way := (
					(
						out.rotated(Vector3.UP, _rng.randf_range(-2.2, 2.2))
						+ Vector3.UP * _rng.randf_range(-0.2, 0.7)
					)
					. normalized()
				)
				_leaf(
					b,
					path[i],
					way,
					_rng.randf_range(0.05, 0.085),
					0.036,
					Color(0.035, 0.11, 0.035, 0.45).lerp(
						Color(0.12, 0.17, 0.03, 0.45), _rng.randf() * 0.5
					)
				)
		for cluster in 2:
			var heart: Vector3 = path[3 + cluster] + out * 0.02 + Vector3.UP * 0.015
			for k in _rng.randi_range(5, 9):
				var spread := Vector3(_rng.randfn(), _rng.randfn() * 0.6, _rng.randfn()) * 0.017
				var bloom := _rng.randf()
				var fruit: Color = Place.get_value("berry")
				var color := Color(fruit, 0.7).lerp(
					Color(fruit.lightened(0.45), 0.45), bloom * bloom
				)
				# Quelques baies pas mûres (rougeâtres) et des tailles inégales.
				var ripe := _rng.randf()
				if ripe < 0.14:
					color = Color(0.17, 0.035, 0.045, 0.6).lerp(
						Color(0.13, 0.17, 0.05, 0.5), ripe * 7.0
					)
				var girth := _rng.randf_range(0.0065, 0.0165)
				var shape := Vector3(1.0, _rng.randf_range(0.85, 1.12), _rng.randf_range(0.9, 1.08))
				Shapes.ball(b, heart + spread, Basis.from_scale(shape * girth), color, 6, 8)
	return b.commit(ArrayMesh.new())


## Jeunes pousses en crosse, vert tendre à pointe pourpre : la chair fraîche d'un pré sec.
func _shoots() -> ArrayMesh:
	var b := Shapes.Builder.new()
	for shoot in 8:
		var turn := _rng.randf() * TAU
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var at := Vector3(_rng.randf_range(-0.09, 0.09), -0.02, _rng.randf_range(-0.09, 0.09))
		var tall := _rng.randf_range(0.08, 0.28)
		var age := _rng.randf()
		var path := PackedVector3Array()
		var angle := 0.1
		for i in 14:
			path.append(at)
			var t := i / 13.0
			angle += 0.03 + 4.8 * pow(t, 5.0) * 0.45
			at += (Vector3.UP * cos(angle) + out * sin(angle)) * tall / 10.0 * (1.0 - 0.45 * t)
		var flesh := Color(Place.get_value("shoot") as Color, 0.25).lerp(
			Color(0.24, 0.20, 0.07, 0.1), age * age
		)
		_stem(b, path, _rng.randf_range(0.007, 0.012), 0.0045, flesh, 7)
		Shapes.ball(
			b,
			path[13],
			Basis.from_scale(Vector3(0.008, 0.012, 0.008)),
			Color(0.17, 0.035, 0.07, 0.35),
			5,
			7
		)
		for k in 4:
			_leaf(
				b,
				path[1 + k],
				(out.rotated(Vector3.UP, k * 1.9) + Vector3.UP).normalized(),
				tall * 0.55,
				0.032,
				Color(0.13, 0.22, 0.04, 0.3)
			)
	return b.commit(ArrayMesh.new())


## Champignons à chapeau ambre pâle, verrues crème.
func _mushrooms() -> ArrayMesh:
	var b := Shapes.Builder.new()
	for index in 7:
		var at := Vector3(_rng.randfn() * 0.09, -0.01, _rng.randfn() * 0.09)
		var size := _rng.randf_range(0.028, 0.075) * (1.0 if index > 1 else 1.35)
		var tall := size * _rng.randf_range(1.3, 2.0)
		var lean := Vector3(_rng.randfn(), 0.0, _rng.randfn()) * size * 0.25
		_stem(
			b,
			PackedVector3Array(
				[at, at + Vector3.UP * tall * 0.5 + lean * 0.4, at + Vector3.UP * tall + lean]
			),
			size * 0.30,
			size * 0.20,
			Color(0.55, 0.48, 0.34, 0.3),
			8
		)
		var head := at + Vector3.UP * tall + lean
		var tilt := Basis.from_euler(
			Vector3(_rng.randfn() * 0.2, _rng.randf() * TAU, _rng.randfn() * 0.2)
		)
		var cap := Color(Place.get_value("cap") as Color, 0.55).lerp(
			Color(0.62, 0.40, 0.12, 0.55), _rng.randf()
		)
		Shapes.ball(b, head, tilt.scaled_local(Vector3(size, size * 0.62, size)), cap, 7, 14, true)
		# Dessous à lames : un cône clair rentrant.
		var centre := b.point(
			head + tilt.y * size * 0.12, -tilt.y, Vector2.ZERO, Color(0.62, 0.52, 0.34, 0.1)
		)
		for k in 15:
			var a := TAU * k / 14.0
			b.point(
				head + (tilt.x * cos(a) + tilt.z * sin(a)) * size * 0.98 - tilt.y * size * 0.085,
				-tilt.y,
				Vector2.ZERO,
				Color(0.40, 0.30, 0.17, 0.1) if k % 2 else Color(0.66, 0.56, 0.38, 0.1)
			)
		for k in 14:
			b.triangle(centre, centre + 1 + k, centre + 2 + k)
		for wart in 9:
			var u := _rng.randf() * TAU
			var v := _rng.randf_range(0.15, 1.2)
			var spot := (
				head + tilt * (Vector3(sin(v) * cos(u), cos(v) * 0.62, sin(v) * sin(u)) * size)
			)
			Shapes.ball(
				b,
				spot,
				tilt.scaled_local(Vector3(0.10, 0.045, 0.10) * size),
				Color(0.74, 0.68, 0.48, 0.2),
				3,
				6
			)
	return b.commit(ArrayMesh.new())


func _place(
	mesh: Mesh, material: Material, at: Vector3, turn: float, size: float, reach: float
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.basis = Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
	node.position = at
	node.visibility_range_end = reach
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node


func _free_spot(x: float, z: float) -> bool:
	var a: Vector4 = _ground.sample(x, z)
	return a.x - Ground.water_y(z) > 0.2 and a.w < 0.35


func _grow_edibles(start: Vector2) -> void:
	var meshes: Array = [[], [], []]
	var forms: Array = Place.get_value("food")
	for kind in 3:
		for i in 3:
			meshes[kind].append(_with_lods(_food(forms[kind])))
	var skins := [_material(-1, 0.25, 0.15), _material(-1, 0.3, 0.45), _material(-1, 0.0, 0.35)]
	skins[0].set_shader_parameter("bloom", 1.0)
	# D'abord autour du départ, puis en taches le long de la vallée.
	var spots: Array = [
		[Vector2(1.0, -1.7), 0],
		[Vector2(0.1, -2.7), 2],
		[Vector2(1.8, -2.9), 1],
		[Vector2(2.3, -4.4), 0],
		[Vector2(0.3, -4.6), 1],
		[Vector2(1.3, -6.4), 2],
		[Vector2(3.4, -2.0), 0],
		[Vector2(-0.4, -7.5), 1],
	]
	for spot: Array in spots:
		spot[0] += start
	var tries := 0
	while spots.size() < 130 and tries < 2000:
		tries += 1
		var z := _rng.randf_range(-90.0, 90.0)
		var x := (
			Ground.river_x(z)
			+ (
				(1.0 if _rng.randf() < 0.7 else -1.0)
				* (Ground.river_half(z) + _rng.randf_range(1.0, 26.0))
			)
		)
		if _free_spot(x, z):
			spots.append([Vector2(x, z), spots.size() % 3])
	for spot: Array in spots:
		var centre: Vector2 = spot[0]
		var kind: int = spot[1]
		_glade(centre, 0.85, 0.93)
		for i in _rng.randi_range(2, 3):
			var at := centre + Vector2(_rng.randfn(), _rng.randfn()) * 0.22 * float(i > 0)
			var p := Vector3(at.x, _ground.height(at.x, at.y), at.y)
			var node := _place(
				meshes[kind][_rng.randi_range(0, 2)],
				skins[kind],
				p,
				_rng.randf() * TAU,
				_rng.randf_range(0.8, 1.2),
				45.0
			)
			var twin := MeshInstance3D.new()
			twin.mesh = node.mesh
			twin.material_override = node.material_override
			twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			twin.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			twin.visible = false
			node.add_child(twin)
			_shaded.append(node)
			edibles.append([p, kind])


## Niveaux de détail automatiques, comme les roches (remains.gd).
func _with_lods(raw: ArrayMesh) -> ArrayMesh:
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, raw.surface_get_arrays(0))
	importer.generate_lods(60.0, 0.0, [])
	return importer.get_mesh()


func _food(form: String) -> ArrayMesh:
	match form:
		"berry":
			return _berry_bush()
		"shoot":
			return _shoots()
		"lichen":
			return _lichen()
		"mussel":
			return _mussels()
		"glasswort":
			return _glasswort()
	return _mushrooms()


## Coussins de lichen et de camarine : une bosse rase, semée de grains rouges ou orangés.
func _lichen() -> ArrayMesh:
	var b := Shapes.Builder.new()
	var fruit: Color = Place.get_value("berry")
	for cushion in 7:
		var at := Vector3(_rng.randfn() * 0.13, 0.0, _rng.randfn() * 0.13)
		var wide := _rng.randf_range(0.05, 0.13)
		for k in 70:
			var turn := _rng.randf() * TAU
			var far := sqrt(_rng.randf())
			var spot := at + Vector3(cos(turn), 0.0, sin(turn)) * far * wide
			spot.y = wide * 0.55 * sqrt(1.0 - far * far)
			var tone := Color(0.20, 0.25, 0.12, 0.2).lerp(
				Color(0.45, 0.42, 0.26, 0.2), _rng.randf()
			)
			Shapes.ball(
				b, spot, Basis.from_scale(Vector3.ONE * _rng.randf_range(0.006, 0.014)), tone, 3, 5
			)
			if k % 6 == 0:
				Shapes.ball(
					b,
					spot + Vector3.UP * 0.012,
					Basis.from_scale(Vector3.ONE * 0.011),
					Color(fruit, 0.6),
					4,
					6
				)
	return b.commit(ArrayMesh.new())


## Grappe de moules bleu-noir, soudées les unes aux autres.
func _mussels() -> ArrayMesh:
	var b := Shapes.Builder.new()
	var shell: Color = Place.get_value("berry")
	for k in 34:
		var at := Vector3(_rng.randfn() * 0.09, absf(_rng.randfn()) * 0.035, _rng.randfn() * 0.09)
		var long := _rng.randf_range(0.025, 0.055)
		var basis := Basis.from_euler(
			Vector3(_rng.randf_range(-1.0, 0.2), _rng.randf() * TAU, _rng.randf_range(-0.5, 0.5))
		)
		var tone := Color(shell, 0.85).lerp(Color(0.10, 0.08, 0.07, 0.6), _rng.randf() * 0.5)
		Shapes.ball(b, at, basis.scaled_local(Vector3(long * 0.42, long * 0.30, long)), tone, 6, 10)
	return b.commit(ArrayMesh.new())


## Salicorne : tiges en chapelet charnu, rougies au bout.
func _glasswort() -> ArrayMesh:
	var b := Shapes.Builder.new()
	var green: Color = Place.get_value("shoot")
	var red: Color = Place.get_value("berry")
	for stem in 16:
		var turn := _rng.randf() * TAU
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var at := out * _rng.randf_range(0.0, 0.11)
		var lean := _rng.randf_range(0.1, 0.55)
		var joints := _rng.randi_range(5, 11)
		for k in joints:
			var t := float(k) / joints
			var way := (Vector3.UP + out * lean * (1.0 - t)).normalized()
			at += way * 0.022
			var girth := 0.0095 * (1.0 - t * 0.45)
			var tone := Color(green, 0.3).lerp(Color(red, 0.3), t * t)
			Shapes.ball(b, at, Basis.from_scale(Vector3(girth, 0.014, girth)), tone, 4, 6)
	return b.commit(ArrayMesh.new())


## Cassure : échardes de bois clair autour d'un cœur sombre.
func _break(b: Shapes.Builder, centre: Vector3, out: Vector3, radius: float) -> void:
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(out)
	var heart := b.point(
		centre + out * radius * 0.15, out, Vector2.ZERO, Color(0.045, 0.026, 0.012, 0.0)
	)
	for k in 23:
		var a := TAU * k / 22.0
		var rim := side * cos(a) + up * sin(a)
		var long := _rng.randf_range(0.0, 0.24) if k % 2 else _rng.randf_range(-0.06, 0.06)
		b.point(
			centre + rim * radius * 0.97 + out * radius * long,
			(out + rim * 0.4).normalized(),
			Vector2(1.0, k / 22.0),
			Color(0.050, 0.032, 0.017, 0.0) if k % 2 else Color(0.018, 0.012, 0.008, 0.0)
		)
	# Flanc des échardes, jusque sous l'écorce : sans lui on voit à travers la cassure.
	var skirt := b.vertices.size()
	for k in 23:
		var a := TAU * k / 22.0
		var rim := side * cos(a) + up * sin(a)
		b.point(
			centre + rim * radius * 0.95 - out * radius * 0.3,
			rim,
			Vector2(1.0, k / 22.0),
			Color(0.022, 0.015, 0.009, 0.0)
		)
	for k in 22:
		b.triangle(heart + 1 + k, heart + 2 + k, skirt + k)
		b.triangle(heart + 2 + k, skirt + k + 1, skirt + k)
	# Cernes : deux couronnes entre le cœur et l'écorce, pour ne pas laisser un aplat.
	var ring := b.vertices.size()
	for band: float in [0.66, 0.36]:
		for k in 23:
			var a := TAU * k / 22.0
			var tone := (
				Color(0.075, 0.048, 0.024, 0.0) if band > 0.5 else Color(0.022, 0.014, 0.008, 0.0)
			)
			b.point(
				(
					centre
					+ (side * cos(a) + up * sin(a)) * radius * band
					+ out * radius * (0.17 + _rng.randf() * 0.08)
				),
				out,
				Vector2(band, k / 22.0),
				tone.darkened(_rng.randf() * 0.4)
			)
	for k in 22:
		for pair: Array in [[heart + 1, ring], [ring, ring + 23]]:
			b.triangle(pair[0] + k, pair[0] + k + 1, pair[1] + k)
			b.triangle(pair[0] + k + 1, pair[1] + k + 1, pair[1] + k)
		b.triangle(heart, ring + 23 + k, ring + 24 + k)


## Les arbres debout arrêtent par leur fût, jamais par leur houppier ; les buissons plient.
func _file_trunks(obstacles: RefCounted) -> void:
	for lod: Dictionary in _cover._lods:
		if lod.near > 10.0:
			var kind: Dictionary = _cover.KINDS[_cover._lods.find(lod)]
			for tree: MeshInstance3D in lod.fine:
				obstacles.tree(tree.transform, kind.trunk, kind.tall, tree)


func _fallen_wood(remains: Node3D, start: Vector2) -> void:
	var bark: ShaderMaterial = remains.material(7, 1.6, 0.75, 0.0, 0.06, 0.8)
	var raw := _material(-1, 0.0, 0.1)
	raw.set_shader_parameter("wood_grain", true)
	var trees: Array = []
	for lod: Dictionary in _cover._lods:
		if lod.tall > 4.0:
			trees.append_array(lod.fine)
	var homes: Array[Vector2] = [
		start + Vector2(3.1, -3.6),
		start + Vector2(0.9, -9.0),
		start + Vector2(4.5, -0.5),
		start + Vector2(2.0, -12.0)
	]
	for i in 150:
		if trees.is_empty():
			break
		var tree: Node3D = trees[_rng.randi_range(0, trees.size() - 1)]
		homes.append(
			Vector2(tree.position.x, tree.position.z) + Vector2(_rng.randfn(), _rng.randfn()) * 2.2
		)
	for index in homes.size():
		var home := homes[index]
		if not _free_spot(home.x, home.y):
			continue
		var kind := index % 5  # 0 tronc, 1 souche, 2 à 4 branches
		var wood := Shapes.Builder.new()
		var ends := Shapes.Builder.new()
		var origin := Vector3(home.x, _ground.height(home.x, home.y), home.y)
		var turn := _rng.randf() * TAU
		var way := Vector2(cos(turn), sin(turn))
		# Ce qui arrête un corps : le fût couché, ou le haut de la souche.
		var lying := PackedVector3Array()
		var girth := PackedFloat32Array()
		if index == 0:
			way = Vector2(0.75, -0.66)
		if kind == 1:
			var radius := _rng.randf_range(0.12, 0.26)
			var tall := _rng.randf_range(0.18, 0.55)
			var path := PackedVector3Array(
				[Vector3.DOWN * 0.1, Vector3.UP * 0.05, Vector3.UP * tall]
			)
			Shapes.tube(wood, path, PackedFloat32Array([radius * 1.7, radius * 1.15, radius]), 11)
			_break(ends, Vector3.UP * tall, Vector3.UP, radius)
			for k in 4:
				var a := k * 1.7 + turn
				var root := Vector3(cos(a), 0.0, sin(a))
				Shapes.tube(
					wood,
					PackedVector3Array(
						[
							Vector3.UP * 0.09,
							root * radius * 1.8 + Vector3.UP * 0.02,
							root * radius * 3.4 + Vector3.DOWN * 0.07
						]
					),
					PackedFloat32Array([radius * 0.4, radius * 0.25, 0.01]),
					6
				)
			girth = PackedFloat32Array([radius * 1.1])
			lying = PackedVector3Array([Vector3.UP * tall])
		else:
			var trunk := kind == 0
			var radius := _rng.randf_range(0.11, 0.21) if trunk else _rng.randf_range(0.018, 0.045)
			var long := _rng.randf_range(2.0, 4.0) if trunk else _rng.randf_range(0.6, 1.5)
			var path := PackedVector3Array()
			var radii := PackedFloat32Array()
			for i in 9:
				var t := i / 8.0
				var at := (
					home
					+ way * long * (t - 0.5)
					+ Vector2(-way.y, way.x) * sin(t * 4.0 + index) * long * 0.04
				)
				path.append(
					Vector3(at.x, _ground.height(at.x, at.y) + radius * 0.72, at.y) - origin
				)
				radii.append(radius * (1.15 - 0.4 * t) * _rng.randf_range(0.92, 1.08))
				_glade(at, radius + 0.35, 0.8)
			lying = Transform3D(Basis.IDENTITY, origin) * path
			girth = radii
			Shapes.tube(wood, path, radii, 10 if trunk else 6)
			_break(ends, path[0], (path[0] - path[1]).normalized(), radii[0])
			_break(ends, path[8], (path[8] - path[7]).normalized(), radii[8])
			for k in _rng.randi_range(2, 4):
				var i := _rng.randi_range(2, 6)
				var out := (
					Vector3(_rng.randfn(), absf(_rng.randfn()) * 0.8, _rng.randfn()).normalized()
				)
				var stub := _rng.randf_range(0.12, 0.4) * (1.0 if trunk else 0.7)
				var tip: Vector3 = path[i] + out * (stub + radius)
				Shapes.tube(
					wood,
					PackedVector3Array([path[i], path[i].lerp(tip, 0.6) + Vector3.UP * 0.02, tip]),
					PackedFloat32Array([radius * 0.45, radius * 0.3, radius * 0.12]),
					6
				)
		if kind < 2:
			_moss_foot(home, way, 0.34 if kind == 1 else 0.24, kind == 0)
		wood.uvs.resize(wood.vertices.size())
		var node := _place(
			wood.commit(ArrayMesh.new()), bark, origin, 0.0, 1.0, 110.0 if kind < 2 else 35.0
		)
		if kind == 1:
			remains.obstacles.add(
				home, Vector2.ONE * girth[0], 0.0, origin.y, origin.y + lying[0].y, 0.7, &"bois", node, true
			)
		else:
			remains.obstacles.along(lying, girth, &"bois", node)
		var cut := MeshInstance3D.new()
		cut.mesh = ends.commit(ArrayMesh.new())
		cut.material_override = raw
		cut.visibility_range_end = 30.0
		node.add_child(cut)
		# Des champignons sur le bois mort : ils vont ensemble.
		if kind < 2 and index % 2 == 0:
			var at := home + way * 0.5 + Vector2(-way.y, way.x) * 0.25
			var p := Vector3(at.x, _ground.height(at.x, at.y), at.y)
			_glade(at, 0.5, 0.9)
			_place(_mushrooms(), _material(-1, 0.0, 0.15), p, _rng.randf() * TAU, 0.8, 40.0)
			edibles.append([p, 2])


func _moss_foot(home: Vector2, way: Vector2, spread: float, along: bool) -> void:
	# Tirage à part : poser la mousse ne déplace rien d'autre.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(home)
	if _moss.is_empty():
		for i in 2:
			_moss.append(Forms.moss(rng, 3, 3, 260))
		_moss_skin = _textured(-1, 4, 0.0)
	for k in 8:
		var turn := rng.randf() * TAU
		var at := home + Vector2(cos(turn), sin(turn)) * spread * rng.randf_range(0.8, 1.25)
		if along:
			at = (
				home
				+ way * rng.randf_range(-1.4, 1.4)
				+ Vector2(-way.y, way.x) * rng.randf_range(0.14, 0.28) * (1.0 if k % 2 else -1.0)
			)
		var p := Vector3(at.x, _ground.height(at.x, at.y), at.y)
		var node := _place(
			_moss[k % 2], _moss_skin, p, rng.randf() * TAU, rng.randf_range(0.8, 1.5), 22.0
		)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cushions.append(node)


func _beetle() -> ArrayMesh:
	var b := Shapes.Builder.new()
	var shell := Color(0.012, 0.022, 0.018, 1.0)
	Shapes.ball(
		b, Vector3(0, 0.011, 0), Basis.from_scale(Vector3(0.014, 0.008, 0.010)), shell, 5, 10
	)
	Shapes.ball(
		b, Vector3(0, 0.010, 0.014), Basis.from_scale(Vector3(0.006, 0.005, 0.006)), shell, 4, 8
	)
	for i in 3:
		for side: float in [-1.0, 1.0]:
			var hip := Vector3(0.006 * side, 0.008, 0.008 - 0.008 * i)
			var knee := hip + Vector3(0.010 * side, 0.004, 0.004 - 0.004 * i)
			_stem(
				b,
				PackedVector3Array([hip, knee, knee + Vector3(0.004 * side, -0.013, 0.0)]),
				0.0014,
				0.0008,
				Color(0.02, 0.015, 0.01, 0.5),
				3
			)
	return b.commit(ArrayMesh.new())


## Matière texturée : 1 roche, 2 écorce, 3 feuille, 4 mousse.
func _textured(niche: int, kind: int, variation: float) -> ShaderMaterial:
	var out := _material(niche, 0.0, variation)
	if kind == 3:
		out.shader = _prop_leaf
	out.set_shader_parameter("kind", kind)
	out.set_shader_parameter("layers", _rock.get_shader_parameter("layers"))
	out.set_shader_parameter("layer_detail", _rock.get_shader_parameter("layer_detail"))
	out.set_shader_parameter("canopy", _canopy_texture)
	return out


## Deux finesses d'une même couche : la grossière prend le relais là où la fine s'éteint.
func _pair(
	title: String,
	meshes: Array[ArrayMesh],
	niche: int,
	kind: int,
	densities: Vector2,
	near: Vector2,
	far: Vector2,
	sizes: Vector2
) -> void:
	_cover.add_bed(
		title,
		meshes[0],
		_textured(niche, kind, 0.3),
		densities.x,
		Vector4(-1, 0, near.x, near.y),
		sizes.x,
		0
	)
	var skin := _textured(niche, kind, 0.3)
	skin.set_shader_parameter("enter", near / far.x)
	_cover.add_bed(
		title, meshes[1], skin, densities.y, Vector4(near.x, near.y, far.x, far.y), sizes.y, 0
	)


## Tuiles qui suivent la caméra, comme le pré (cover.gd).
func _litter() -> void:
	var state := _rng.state
	var leaves := Forms.leaves(_rng, 11, 11, 5)
	var light_leaves := Forms.leaves(_again(state), 11, 9, 3)
	_pair(
		"litter",
		[leaves, Forms.leaves(_rng, 9, 3, 3)],
		0,
		3,
		Vector2(7.0, 6.0),
		Vector2(4.5, 6.0),
		Vector2(11.0, 15.0),
		Vector2(3.0, 4.0)
	)
	_cover.set_light_mesh(light_leaves, leaves)
	state = _rng.state
	var sticks := Forms.twigs(_rng, 3, false)
	var light_sticks := Forms.twigs(_again(state), 3, false, 4)
	_pair(
		"twigs",
		[sticks, Forms.twigs(_rng, 2, false)],
		1,
		2,
		Vector2(2.2, 1.6),
		Vector2(7.0, 9.0),
		Vector2(12.0, 17.0),
		Vector2(4.0, 6.0)
	)
	_cover.set_light_mesh(light_sticks, sticks)
	state = _rng.state
	var stones := Forms.pebbles(_rng, 2, 6, 14)
	# Seuls les plus gros galets gardent leur finesse.
	var light_stones := Forms.pebbles(_again(state), 2, 6, 14, 0.024)
	state = _rng.state
	var far_stones := Forms.pebbles(_rng, 1, 5, 0)
	var light_far := Forms.pebbles(_again(state), 0, 5, 0)
	_pair(
		"pebbles",
		[stones, far_stones],
		2,
		1,
		Vector2(3.5, 2.2),
		Vector2(3.8, 5.0),
		Vector2(9.0, 13.0),
		Vector2(3.0, 6.0)
	)
	_cover.set_light_mesh(light_far, far_stones)
	_cover.set_light_mesh(light_stones, stones)
	state = _rng.state
	var drift := Forms.twigs(_rng, 1, true)
	var light_drift := Forms.twigs(_again(state), 1, true, 4)
	_cover.add_bed(
		"drift",
		drift,
		_textured(3, 2, 0.4),
		5.0,
		Vector4(-1, 0, 12, 17),
		8.0,
		0
	)
	_cover.set_light_mesh(light_drift)
	# Les coussins font partie du tapis : même plage de taille que la litière.
	state = _rng.state
	var cushions := Forms.moss(_rng, 3, 2, 170)
	var light_cushions := Forms.moss(_again(state), 3, 2, 170, 0.6, 1.3)
	_pair(
		"litter",
		[cushions, Forms.moss(_rng, 3, 1, 0)],
		5,
		4,
		Vector2(1.6, 1.6),
		Vector2(5.0, 6.5),
		Vector2(12.0, 16.0),
		Vector2(3.0, 6.0)
	)
	_cover.set_light_mesh(light_cushions, cushions)
	_cover.add_bed("fauna", _beetle(), _material(4, 0.0, 0.2), 0.35, Vector4(-1, 0, 6, 9), 4.0, 0)


## Le même hasard, rejoué pour la version allégée d'un maillage.
func _again(state: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.state = state
	return rng


func _flying() -> void:
	var shader: Shader = load("res://landscape/shaders/fauna.gdshader")
	for midge: bool in [false, true]:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = quad
		multimesh.instance_count = 162 if midge else 420
		for i in multimesh.instance_count:
			multimesh.set_instance_transform(i, Transform3D.IDENTITY)
			multimesh.set_instance_custom_data(
				i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf())
			)
		var material := ShaderMaterial.new()
		material.shader = shader
		_ground.bind(material)
		material.set_shader_parameter("midge", midge)
		if float(Place.get_value("frost")) > 0.4:
			multimesh.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.material_override = material
		node.custom_aabb = AABB(Vector3.ONE * -3000.0, Vector3.ONE * 6000.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(node)
		_air.append(node)
