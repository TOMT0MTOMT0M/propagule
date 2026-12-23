extends Node3D
## Ce qui signe un lieu : glace, sel, basalte fumant, arbres noyés, ville rendue à la vase, ferrailles,
## lianes, lueurs. Décor seulement.

const Shapes := preload("shapes.gd")
const Place := preload("place.gd")
const Ground := preload("ground.gd")
const Matter := preload("matter.gd")
const FRACTURED_ICE := """
shader_type spatial;
render_mode cull_disabled;

varying vec3 world_at;
varying vec3 world_normal;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Value noise in -1..1 (x) and its gradient (yzw).
vec4 noised(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	vec3 du = 6.0 * f * (1.0 - f);
	float a = hash(i);
	float b = hash(i + vec3(1, 0, 0));
	float c = hash(i + vec3(0, 1, 0));
	float d = hash(i + vec3(1, 1, 0));
	float e = hash(i + vec3(0, 0, 1));
	float g = hash(i + vec3(1, 0, 1));
	float h = hash(i + vec3(0, 1, 1));
	float k = hash(i + vec3(1, 1, 1));
	float k1 = b - a, k2 = c - a, k3 = e - a, k4 = a - b - c + d;
	float k5 = a - c - e + h, k6 = a - b - e + g, k7 = -a + b + c - d + e - g - h + k;
	float v = a + k1 * u.x + k2 * u.y + k3 * u.z + k4 * u.x * u.y + k5 * u.y * u.z + k6 * u.z * u.x + k7 * u.x * u.y * u.z;
	vec3 grad = du * vec3(k1 + k4 * u.y + k6 * u.z + k7 * u.y * u.z,
			k2 + k5 * u.z + k4 * u.x + k7 * u.z * u.x,
			k3 + k6 * u.x + k5 * u.y + k7 * u.x * u.y);
	return vec4(v * 2.0 - 1.0, grad * 2.0);
}

void fragment() {
	vec3 n = normalize(world_normal);
	float wall = 1.0 - smoothstep(0.45, 0.85, n.y);
	// Upright columns on the wall: stretched noise, folded so that the creases stay sharp.
	vec3 big_scale = vec3(0.65, 0.07, 0.65);
	vec3 small_scale = vec3(1.5, 0.3, 1.5);
	vec4 big = noised(world_at * big_scale);
	vec4 small = noised(world_at * small_scale + vec3(19.0));
	vec3 grad = sign(big.x) * big.yzw * big_scale * 0.5 + sign(small.x) * small.yzw * small_scale * 0.14;
	// Broken blocks: each irregular cell tilts its own way, so the breaks are edges, not folds.
	vec3 cell = floor(world_at * vec3(0.5, 0.38, 0.5) + vec3(small.x * 0.25, big.x * 0.8, small.x * 0.25));
	vec3 tilt = vec3(hash(cell), hash(cell + 7.0), hash(cell + 13.0)) - 0.5;
	grad += tilt * 0.55 * wall;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n - (grad - n * dot(grad, n))), 0.0)).xyz);
	// Thin broken fissures along the creases, on the wall only.
	float fissure = (1.0 - smoothstep(0.02, 0.11, abs(big.x))) * smoothstep(-0.2, 0.35, small.x) * wall;
	vec3 tone = pow(COLOR.rgb, vec3(2.2));
	tone *= 0.94 + 0.12 * small.x;
	ALBEDO = mix(tone, vec3(0.015, 0.075, 0.12), fissure * 0.85);
	ROUGHNESS = 0.6;
}
"""

var _land: Node3D
var _ground: Node3D
var _rng := RandomNumberGenerator.new()


func build(land: Node3D) -> void:
	_land = land
	_ground = land.ground
	_rng.seed = 8800
	for name: String in Place.get_value("features"):
		call("_" + name)
	land._remains.obstacles.flush()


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


## Range un objet posé parmi les solides du décor ; `rough` réduit sa part plate.
func _solid_stone(node: MeshInstance3D, rough := 1.0) -> void:
	_land._remains.obstacles.stone(node.mesh, node.transform, node, false, rough)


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
			_land._remains.obstacles.drop(node)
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
		var node := _add(blocks[i % 5], ice if i % 3 else snow, spot.origin, spot.basis)
		_land._remains.obstacles.stone(node.mesh, spot, node, size > 0.5)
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


## La langue de la calotte, au fond de la vallée amont : elle descend entre les reliefs et casse en
## falaise au-dessus de l'eau (voir docs/references/front-glaciaire.md). Couleurs par sommet.
func _ice_front() -> void:
	var rng := RandomNumberGenerator.new()
	var site: Vector2 = Place.get_value("noise")
	rng.seed = hash(site) + 640
	var glacier := StandardMaterial3D.new()
	glacier.vertex_color_use_as_albedo = true
	glacier.vertex_color_is_srgb = true
	glacier.roughness = 0.6
	var front := -rng.randf_range(128.0, 142.0)
	var mid: float = _ground.river_x(front)
	# Sans ombre portée : à cette distance la carte d'ombre raye la face de bandes obliques.
	# La langue porte en plus un relief calculé par pixel, sans texture : blocs et fissures.
	var fractured := ShaderMaterial.new()
	fractured.shader = Shader.new()
	fractured.shader.code = FRACTURED_ICE
	var tongue := _add(_ice_tongue(rng, front, mid), fractured, Vector3.ZERO, Basis.IDENTITY, 900.0)
	tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# La roche des flancs : le même matériau, avec un grain projeté dans le monde.
	var crag: StandardMaterial3D = glacier.duplicate()
	var grain := FastNoiseLite.new()
	grain.seed = 17
	grain.frequency = 0.02
	grain.fractal_octaves = 6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.45, 0.45, 0.45))
	ramp.set_color(1, Color(1.0, 0.98, 0.95))
	var speckle := NoiseTexture2D.new()
	speckle.width = 512
	speckle.height = 512
	speckle.seamless = true
	speckle.noise = grain
	speckle.color_ramp = ramp
	crag.albedo_texture = speckle
	crag.uv1_triplanar = true
	crag.uv1_world_triplanar = true
	crag.uv1_scale = Vector3.ONE * 0.05
	crag.roughness = 0.95
	for way: float in [-1.0, 1.0]:
		var flank := _add(_valley_side(rng, front, way), crag, Vector3.ZERO, Basis.IDENTITY, 900.0)
		flank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Ce qui est tombé du front : glaçons clairs dans l'eau, blocs de moraine sombres au pied.
	var rubble := StandardMaterial3D.new()
	rubble.albedo_color = Color(0.20, 0.18, 0.16)
	rubble.roughness = 0.95
	var lumps: Array[ArrayMesh] = [Shapes.boulder(680, 0.22, 4), Shapes.boulder(681, 0.3, 4)]
	var ice := Matter.ice()
	for i in 90:
		var x := mid + rng.randfn(0.0, 30.0)
		var z := front + rng.randf_range(0.5, 9.0)
		var fallen := i % 4 == 0
		var size := rng.randf_range(0.5, 1.3) + (1.6 if i % 29 == 0 else 0.0)
		var basis := Basis.from_euler(Vector3(rng.randfn() * 0.4, rng.randf() * TAU, rng.randfn() * 0.4))
		basis = basis.scaled_local(Vector3(size, size * rng.randf_range(0.4, 0.8), size * 0.8))
		var y := maxf(_ground.height(x, z), _ground.water_y(z)) + size * 0.05
		var node := _add(lumps[i % 2], ice if fallen else rubble, Vector3(x, y, z), basis, 900.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Un flanc de la vallée : une arête de roche qui monte avec la glace et porte la neige en haut.
## Sans lui le front serait un bloc posé seul. `way` : -1 à gauche, +1 à droite.
func _valley_side(rng: RandomNumberGenerator, front: float, way: float) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.0
	noise.fractal_octaves = 4
	var tall := rng.randf_range(22.0, 34.0)
	var along := 70
	var across := 24
	var points: Array[Vector3] = []
	var colors: Array[Color] = []
	for j in along + 1:
		var d := float(j) / along
		var z := front - 18.0 - 185.0 * d
		var centre: float = _ground.river_x(z)
		var half := 54.0 * (1.0 - 0.55 * d)
		var top := (10.0 + tall * smoothstep(0.0, 0.8, d)) * (1.0 + 0.45 * noise.get_noise_1d(d * 5.0))
		for i in across + 1:
			# De l'intérieur (sous la glace) à la crête puis au pied extérieur.
			var s := float(i) / across
			var rise := 1.0 - absf(s - 0.45) / (0.45 if s < 0.45 else 0.55)
			var x := centre + way * (half - 14.0 + 66.0 * s) + 5.0 * noise.get_noise_2d(d * 8.0, s * 4.0)
			var low: float = minf(_ground.height(x, z), _ground.water_y(z)) - 6.0
			# Arêtes et ravines : un bruit replié, qui mord sur la pente.
			var gully := 1.0 - 2.0 * absf(noise.get_noise_2d(d * 11.0, s * 3.0 + 20.0))
			var y := low + (top + 6.0) * pow(rise, 1.15) * (0.86 + 0.16 * gully) + 3.0 * noise.get_noise_2d(d * 30.0, s * 14.0) * rise
			points.append(Vector3(x, y, z))
			var tone := Color(0.17, 0.16, 0.15).lerp(Color(0.27, 0.24, 0.20), smoothstep(-0.2, 0.3, noise.get_noise_2d(d * 9.0, s * 9.0 + 40.0)))
			# La neige tient dans les ravines et sur les hauts.
			var snowed := smoothstep(0.7, 0.2, gully) * smoothstep(5.0, 12.0, y) + smoothstep(17.0, 28.0, y + 10.0 * noise.get_noise_2d(d * 16.0, s * 12.0))
			tone = tone.lerp(Color(0.72, 0.75, 0.80), clampf(snowed, 0.0, 1.0))
			colors.append(tone)
	return _faceted(points, colors, across + 1, way < 0.0)


## Maille une grille de sommets en triangles séparés, pour des cassures franches. `flip` quand les
## colonnes courent vers les x décroissants.
func _faceted(points: Array[Vector3], colors: Array[Color], count: int, flip := false) -> ArrayMesh:
	var b := Shapes.Builder.new()
	for j in points.size() / count - 1:
		for i in count - 1:
			var a := j * count + i
			for tri: Array in [[a, a + 1, a + count], [a + 1, a + count + 1, a + count]]:
				var p0 := points[tri[0]]
				var normal := (points[tri[1]] - p0).cross(points[tri[2]] - p0).normalized()
				if flip:
					normal = -normal
				var first := b.vertices.size()
				for k: int in tri:
					b.point(points[k], normal, Vector2.ZERO, colors[k])
				b.triangle(first, first + 1, first + 2)
	return b.commit(ArrayMesh.new())


## Couleur (sRGB) d'une glace vue après `metres` de trajet de la lumière : le rouge part d'abord.
func _through(metres: float) -> Color:
	var red := 0.50 * exp(-0.28 * metres)
	var lit := Color(red, 0.52 * exp(-0.052 * metres), 0.54 * exp(-0.005 * metres))
	return lit.linear_to_srgb()


## La langue en un seul maillage, en coordonnées du monde : une face bombée et fracturée par du
## bruit à plusieurs échelles, fendue de crevasses étroites, puis la surface en séracs qui remonte
## la vallée. Normales lissées : les cassures viennent de la forme.
func _ice_tongue(rng: RandomNumberGenerator, front: float, mid: float) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.0
	noise.fractal_octaves = 3
	# Blocs irréguliers : une valeur par cellule.
	var blocks := FastNoiseLite.new()
	blocks.seed = noise.seed + 1
	blocks.noise_type = FastNoiseLite.TYPE_CELLULAR
	blocks.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	blocks.fractal_type = FastNoiseLite.FRACTAL_NONE
	blocks.frequency = 1.0
	var half := rng.randf_range(48.0, 56.0)
	var high := rng.randf_range(10.5, 12.5)
	var foot: float = _ground.water_y(front) - 1.0
	# Pans : centre, avancée, écart de crête, glace fraîche. Fentes : x, demi-largeur, profondeur.
	var pans: Array[PackedFloat32Array] = []
	var cracks: Array[Vector3] = []
	var x := -half
	while x < half:
		var wide := 1.6 + 8.0 * pow(rng.randf(), 2.2)
		var out := rng.randf_range(-1.8, 1.8)
		var lift := rng.randfn(0.0, 1.0)
		var roll := rng.randf()
		# Quelques séracs hauts, quelques pans écroulés.
		if roll < 0.12:
			lift += rng.randf_range(1.5, 3.5)
		elif roll > 0.87:
			lift -= rng.randf_range(2.5, 5.0)
		var fresh := 1.0 if rng.randf() < 0.16 else 0.0
		pans.append(PackedFloat32Array([x + wide * 0.5, out, lift, fresh]))
		x += wide
		var gap := rng.randf_range(0.9, 2.8)
		var depth := rng.randf_range(0.35, 1.0)
		cracks.append(Vector3(x + gap * 0.5, 0.35 + 0.3 * gap, depth))
		x += gap
	# Colonnes régulières, resserrées sur les fentes pour qu'elles restent étroites et nettes.
	var lines: Array[float] = []
	for crack: Vector3 in cracks:
		for side_of: float in [-1.0, 0.0, 1.0]:
			lines.append(crack.x + side_of * crack.y)
	var mark := -half
	while mark <= half:
		if cracks.all(func(c: Vector3) -> bool: return absf(mark - c.x) > c.y + 0.3):
			lines.append(mark)
		mark += 0.8
	lines.sort()
	var face_rows := 34
	var top_rows := 34
	var rows := face_rows + top_rows
	var count := lines.size()
	var points: Array[Vector3] = []
	var colors: Array[Color] = []
	for j in rows + 1:
		var pan := 0
		for i in count:
			var cx := lines[i]
			while pan < pans.size() - 2 and cx > pans[pan + 1][0]:
				pan += 1
			var here := pans[pan]
			var next := pans[pan + 1]
			var blend := smoothstep(0.25, 0.75, inverse_lerp(here[0], next[0], cx))
			var jut := lerpf(here[1], next[1], blend)
			var lift := 0.5 * lerpf(here[2], next[2], blend)
			var fresh := lerpf(here[3], next[3], blend)
			var u := clampf(cx / half, -1.0, 1.0)
			# La langue est bombée et ses flancs plongent dans les berges.
			var side := 1.0 - smoothstep(0.3, 1.0, absf(u))
			var crest := high * (1.0 - 0.25 * u * u) + 2.6 * noise.get_noise_1d(cx * 0.045) + lift
			crest = maxf(crest, 3.0) * side
			# Le front avance en lobe au milieu.
			var lobe := 11.0 * (1.0 - u * u) - 5.0 + 4.0 * noise.get_noise_1d(cx * 0.03 + 40.0)
			var t := minf(float(j) / face_rows, 1.0)
			var d := maxf(float(j - face_rows) / top_rows, 0.0)
			var crack := 0.0
			for c: Vector3 in cracks:
				var cut := clampf(1.0 - absf(cx - c.x) / c.y, 0.0, 1.0)
				# Les fentes peu profondes ne descendent pas jusqu'au pied.
				var start := maxf(0.0, 1.0 - 1.4 * c.z)
				crack = maxf(crack, cut * c.z * smoothstep(start - 0.1, start + 0.25, t))
			# Pas de fente sur les bords, où la paroi est nulle et mordrait dans les flancs.
			crack *= smoothstep(0.0, 0.3, side)
			var px := mid + cx + 0.9 * noise.get_noise_2d(cx * 0.05, t * 1.2 + 3.0) * side
			# La paroi : contreforts, dalles verticales décrochées, grain ; ventre puis épaule ronde.
			# Fractures verticales : des arêtes en creux, serrées en x, presque constantes en hauteur.
			var slab := 1.0 - 2.0 * absf(noise.get_noise_2d(cx * 0.3, t * 0.7 + 4.0))
			var relief := 3.2 * noise.get_noise_1d(cx * 0.07 + 11.0) + 1.0 * noise.get_noise_2d(cx * 0.16, t * 1.3)
			relief += 0.55 * slab + 0.25 * noise.get_noise_2d(cx * 0.45, t * 2.4 + 8.0)
			var round_off := 2.4 * sin(PI * minf(t * 0.85, 1.0)) - 7.0 * pow(t, 2.5) - 0.8 * maxf(0.0, 1.0 - t * 6.0)
			var wall := front + lobe + jut + relief * smoothstep(0.0, 0.2, side) + round_off - 4.5 * crack
			var serac := blocks.get_noise_2d(cx * 0.2 + 0.6 * noise.get_noise_1d(cx * 0.3 + d * 40.0) + 17.0, d * 16.0)
			var lip := foot + (crest + 1.0) * t + (1.0 * serac * side - 3.2 * crack) * smoothstep(0.7, 1.0, t)
			lip += 0.35 * noise.get_noise_2d(cx * 0.3, t * 3.0 + 7.0) * t
			var at := Vector3(px, lip, wall)
			var tone: Color
			if j <= face_rows:
				var dirt := smoothstep(-0.05, 0.35, noise.get_noise_2d(cx * 0.05, t * 1.2 + 20.0))
				tone = Color(0.72, 0.74, 0.75).lerp(Color(0.50, 0.48, 0.45), dirt)
				# Lits inclinés et ondulés, dont quelques bandes chargées de roche.
				var bed := noise.get_noise_2d(cx * 0.025 + 90.0, lip * 0.33 + cx * 0.02)
				tone = tone.lerp(Color(0.27, 0.24, 0.21), smoothstep(0.12, 0.3, bed) * 0.3)
				tone = tone.lerp(_through(3.5), maxf(fresh, smoothstep(0.3, 0.75, -slab)) * (0.8 - 0.3 * t))
				# Coulures et fissures verticales.
				var streak := 1.0 - absf(noise.get_noise_2d(cx * 0.55, t * 0.9 + 33.0)) * 7.0
				tone = tone.lerp(_through(5.0).darkened(0.2), maxf(streak, 0.0) * 0.6)
				# Pied : encoche bleue puis débris.
				tone = tone.lerp(_through(3.5), smoothstep(0.2, 0.05, t) * 0.5)
				tone = tone.lerp(Color(0.21, 0.19, 0.17), smoothstep(0.1, 0.4, noise.get_noise_2d(cx * 0.12, 60.0)) * smoothstep(0.24, 0.08, t))
				tone = tone.lerp(Color(0.82, 0.84, 0.87), smoothstep(0.88, 1.0, t))
			else:
				var back := 170.0 * pow(d, 1.5)
				var z := lerpf(wall, front - 6.0 + 0.3 * lobe * (1.0 - d), smoothstep(0.0, 0.3, d)) - back
				px = lerpf(px, _ground.river_x(z) + cx * (1.0 - 0.45 * d), smoothstep(0.0, 0.5, d))
				# Surface : une rampe cassée de crevasses transversales, posée sur le relief.
				var warp := noise.get_noise_2d(cx * 0.08, back * 0.05 + 70.0)
				var split := maxf(0.0, 1.0 - absf(noise.get_noise_2d(cx * 0.025, back * 0.13 + 1.5 * warp)) * 7.0) * smoothstep(0.0, 0.08, d)
				var hump := 1.8 * noise.get_noise_2d(cx * 0.07, back * 0.06 + 30.0) + 0.35 * noise.get_noise_2d(cx * 0.18, back * 0.09)
				var climb := back * 0.11 + 7.0 * smoothstep(0.55, 1.0, d)
				# En amont la langue reste large : elle ne se ferme pas en pointe.
				var broad := 1.0 - smoothstep(lerpf(0.3, 0.8, d), 1.0, absf(u))
				var y := foot + crest + 1.0 + (climb + hump * smoothstep(0.0, 0.2, d) - 2.4 * split) * broad
				y += (1.0 * serac * side - 3.2 * crack) * (1.0 - smoothstep(0.05, 0.45, d))
				y = maxf(y, _ground.height(px, z) + (5.0 * broad - 1.0) * smoothstep(0.0, 0.15, d))
				at = Vector3(px, lerpf(lip, y, smoothstep(0.0, 0.1, d)), z)
				tone = Color(0.79, 0.80, 0.81).lerp(Color(0.55, 0.55, 0.54), smoothstep(0.0, 0.4, noise.get_noise_2d(cx * 0.06, back * 0.03 + 50.0)))
				tone = tone.lerp(_through(4.0), split * split)
				# Moraine médiane qui serpente et moraines de bord.
				var line := absf(u - 0.22 - 0.12 * noise.get_noise_1d(back * 0.04 + 5.0))
				var morain := maxf(1.0 - smoothstep(0.015, 0.07, line), smoothstep(0.68, 0.84, absf(u)))
				tone = tone.lerp(Color(0.30, 0.27, 0.24), morain * (0.7 + 0.3 * noise.get_noise_2d(cx * 0.4, back * 0.2)))
			# Fentes : bleues sur les bords, sombres au fond.
			var fade := 1.0 - smoothstep(0.1, 0.45, d)
			tone = tone.lerp(_through(5.0), smoothstep(0.02, 0.3, crack) * fade)
			tone = tone.lerp(_through(8.0).darkened(0.7), smoothstep(0.1, 0.4, crack) * fade)
			# Flancs rocailleux.
			tone = tone.lerp(Color(0.28, 0.25, 0.22), smoothstep(0.78, 0.95, absf(u)))
			points.append(at)
			colors.append(tone)
	return _smoothed(points, colors, count)


## Maille une grille à sommets partagés, normales moyennées (pondérées par l'aire).
func _smoothed(points: Array[Vector3], colors: Array[Color], count: int) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var faces := PackedInt32Array()
	for j in points.size() / count - 1:
		for i in count - 1:
			var a := j * count + i
			for tri: Array in [[a, a + 1, a + count], [a + 1, a + count + 1, a + count]]:
				var p0 := points[tri[0]]
				var area := (points[tri[1]] - p0).cross(points[tri[2]] - p0)
				for k: int in tri:
					normals[k] += area
					faces.append(k)
	var b := Shapes.Builder.new()
	for k in points.size():
		b.point(points[k], normals[k].normalized(), Vector2.ZERO, colors[k])
	for f in range(0, faces.size(), 3):
		b.triangle(faces[f], faces[f + 1], faces[f + 2])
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
	var out := b.commit(ArrayMesh.new())
	_land._remains.obstacles.learn(out, b.vertices)
	return out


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
	# Relire un maillage coûte des millisecondes : une esquisse suffit à ces formes rondes.
	for mesh in clusters:
		_land._remains.obstacles.sketch(mesh, 0.8)
	for mesh: ArrayMesh in pads + mounds:
		_land._remains.obstacles.sketch(mesh, 0.95)
	# Bouquets sur les berges, enfoncés dans leur croûte.
	for i in 170:
		var at := _spot(-0.8, 5.0)
		if i % 4 == 0:
			at = _spot(5.0, 26.0)
		if _crowds(at, 3.5):
			continue
		var big := _rng.randf_range(0.12, 0.4) * (2.4 if i % 19 == 3 else 1.0)
		var basis := _turned(0.1).scaled_local(Vector3(big, big * _rng.randf_range(0.5, 1.0), big))
		_solid_stone(_add(clusters[i % 6], salt, _on_ground(at, -big * 0.06), basis, 120.0), 0.4)
		var wide := minf(big * _rng.randf_range(1.6, 3.2), 0.8)
		if _ground.normal(at.x, at.y).y > 0.9:
			_solid_stone(_add(pads[i % 8], salt, _land._remains.seat(at, wide, 1.0).origin + Vector3.UP * 0.01, _lie(at) * Basis(Vector3.UP, _rng.randf() * TAU).scaled_local(Vector3(wide, 0.6, wide * 0.7)), 90.0))
		if i % 9 == 0:
			var tall := _rng.randf_range(0.3, 0.9)
			var side := at + Vector2(_rng.randfn(), _rng.randfn()) * 0.6
			_solid_stone(_add(mounds[i % 4], salt, _on_ground(side, tall * 0.2), _turned(0.3).scaled_local(Vector3(tall * 0.7, tall, tall * 0.6))))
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
				var shaft := _add(columns[(i + j + 8) % 4], basalt, _on_ground(at, -0.4), Basis.from_scale(Vector3(1.0, high + 0.4, 1.0)))
				_land._remains.obstacles.shaft(shaft.mesh, shaft.transform, shaft, true)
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
			_solid_stone(_add(_land._remains.rocks[k % 4], crust, _on_ground(at), _turned(0.3).scaled(Vector3(size, size * 0.3, size)), 60.0))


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
		var trunk := _add(trunks[made % 4], bark, base, _turned(0.07).scaled(Vector3.ONE * size))
		_land._remains.obstacles.tree(trunk.transform, 0.30, 7.0, trunk, size > 0.5)
		# Barbes pendantes.
		if made % 2 == 0:
			_hang(base + Vector3.UP * 4.6 * size, moss, 14, 1.3 * size, 1.4 * size)
		for k in _rng.randi_range(2, 6):
			var knee := at + Vector2(_rng.randfn(), _rng.randfn()) * 0.7
			var tall := _rng.randf_range(0.2, 0.55)
			var stub := _add(_slab(8, 0.07, 0.02, tall), bark, _on_ground(knee, -0.02), _turned(0.1), 60.0)
			_land._remains.obstacles.post(stub.position, stub.position + stub.basis.y * tall, 0.07, &"bois", stub)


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
			_land._remains.obstacles.piece(mesh, node.transform, node, true)
			if _rng.randf() < 0.45:
				_land._remains._creepers(node, mesh, 420)


## `rest` positif : le tuyau est couché sur le sol, son axe à cette hauteur.
func _rusty_pipe(points: Array, radius: float, material: Material, rest := -1.0) -> MeshInstance3D:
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
	var node := _add(b.commit(ArrayMesh.new()), material, Vector3.ZERO)
	if rest >= 0.0:
		_land._remains.obstacles.along(path, radii, &"ruine", node)
	return node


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
			var leg := _rusty_pipe([foot, head], 0.09, rust)
			# Quatre pieds, rien entre eux : on passe dessous.
			_land._remains.obstacles.post(foot, head, 0.11, &"ruine", leg, true)
			for level in 3:
				var a := foot.lerp(head, (level + 0.3) / 3.3)
				var next: Vector3 = base + corners[(c + 1) % 4] * wide + Vector3.DOWN * 0.3
				var up: Vector3 = base + corners[(c + 1) % 4] * wide * 0.3 + Vector3.UP * tall + lean
				_rusty_pipe([a, next.lerp(up, (level + 0.9) / 3.3)], 0.045, rust)
	# Nappes noires figées au bord.
	for i in 50:
		var z := _rng.randf_range(-40.0, 40.0)
		var at := _bank(z, _rng.randf_range(-0.3, 2.5), 1.0 if i % 2 else -1.0)
		var size := _rng.randf_range(0.15, 0.7)
		_solid_stone(_add(_land._remains.pebbles[i % 3], black, _land._remains.seat(at, size, 1.0).origin, _lie(at) * _turned(0.0).scaled_local(Vector3(size, size * 0.2, size * 0.8)), 60.0))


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
		var beam := _add(tie, rust, rest, _lie(at) * Basis(Vector3.UP, _rng.randfn() * 0.12), 80.0)
		var run := beam.basis.x * 0.5
		_land._remains.obstacles.along(PackedVector3Array([rest - run, rest + run]), PackedFloat32Array([0.05, 0.05]), &"bois", beam)
	for i in 5:
		var at := _bank(-30.0 + i * 15.0, 10.0 + (i % 2) * 8.0, -1.0 if i % 2 else 1.0)
		var base := _on_ground(at)
		var lean := Vector3(_rng.randfn(), 0.0, _rng.randfn())
		var mast := _rusty_pipe([base + Vector3.DOWN * 0.3, base + Vector3.UP * 3.4 + lean], 0.13, rust)
		_land._remains.obstacles.post(base + Vector3.DOWN * 0.3, base + Vector3.UP * 3.4 + lean, 0.15, &"ruine", mast)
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
		var node := _add(rocks[i % 4], glass, spot.origin, spot.basis)
		_land._remains.obstacles.stone(node.mesh, spot, node, size > 0.45)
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
