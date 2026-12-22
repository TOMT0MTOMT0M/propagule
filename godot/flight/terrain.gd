extends Node3D
## Terrain d'essai : lac, falaise face au vent, colline, dalles sombres à thermiques.
## L'eau est au niveau 0. Le vent souffle vers le nord (-Z) et remonte la falaise.

const HALF := 420.0
const STEP := 3.0
const WIND := Vector3(0.6, 0.0, -4.6)
const THERMALS := [
	[Vector2(150, 40), 22.0, 4.2], [Vector2(-165, 90), 18.0, 3.6], [Vector2(70, 215), 26.0, 4.8],
]

var _noise := FastNoiseLite.new()
var _motes := MultiMesh.new()
var _seeds: Array[Vector4] = []


func height(x: float, z: float) -> float:
	var h := 4.0 + _noise.get_noise_2d(x, z) * 7.0 + _noise.get_noise_2d(x * 4.0, z * 4.0) * 1.2
	# Falaise au nord et son plateau.
	var edge := -150.0 + _noise.get_noise_2d(x * 1.7, 31.0) * 26.0 + 14.0 * sin(x * 0.021)
	var up := smoothstep(edge + 9.0, edge - 9.0, z)
	h += up * (52.0 + _noise.get_noise_2d(x * 2.0, z * 2.0) * 9.0) * smoothstep(330.0, 230.0, absf(x))
	# Colline à l'ouest, butte à l'est.
	h += 34.0 * exp(-(Vector2(x + 250.0, z - 70.0).length_squared()) / 5200.0)
	h += 20.0 * exp(-(Vector2(x - 265.0, z - 150.0).length_squared()) / 2600.0)
	# Lac : cuvette et fosse.
	var d := Vector2(x / 1.15, z + 20.0).length() + _noise.get_noise_2d(x * 2.5, z * 2.5) * 16.0
	var basin := smoothstep(128.0, 82.0, d)
	var bed := -13.0 - 11.0 * exp(-(Vector2(x + 20.0, z + 30.0).length_squared()) / 1400.0)
	bed += _noise.get_noise_2d(x * 7.0, z * 7.0) * 2.2
	h = lerpf(h, bed, basin)
	for t: Array in THERMALS:
		var c: Vector2 = t[0]
		var near := smoothstep(float(t[1]) * 1.4, float(t[1]) * 0.8, Vector2(x, z).distance_to(c))
		h = lerpf(h, 6.0, near)
	return h


func normal(x: float, z: float, e := 1.5) -> Vector3:
	return Vector3(
		height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)
	).normalized()


## Air ascendant : vent de pente et thermiques. Gain gratuit, à trouver.
func air(at: Vector3, time: float) -> Vector3:
	var ground := maxf(height(at.x, at.z), 0.0)
	var agl := maxf(at.y - ground, 0.0)
	var e := 14.0
	var up_x := at.x - WIND.x * 2.0
	var up_z := at.z - WIND.z * 2.0
	var slope := Vector2(
		height(up_x + e, up_z) - height(up_x - e, up_z),
		height(up_x, up_z + e) - height(up_x, up_z - e)
	) / (2.0 * e)
	var ridge := clampf(Vector2(WIND.x, WIND.z).dot(slope), -1.5, 5.5) * exp(-agl / 42.0)
	var gust := 1.0 + 0.18 * _noise.get_noise_2d(at.x * 3.0 + time * 40.0, at.z * 3.0)
	var w := WIND * gust * clampf(0.35 + agl / 25.0, 0.35, 1.0)
	w.y = ridge + thermal(at, time)
	return w


func thermal(at: Vector3, _time: float) -> float:
	var total := 0.0
	for t: Array in THERMALS:
		var c: Vector2 = t[0]
		c += Vector2(WIND.x, WIND.z) * clampf(at.y, 0.0, 140.0) * 0.06
		var r := Vector2(at.x, at.z).distance_to(c) / float(t[1])
		total += float(t[2]) * exp(-r * r) * smoothstep(170.0, 110.0, at.y)
	return total


func build() -> void:
	_noise.seed = 6200
	_noise.frequency = 0.006
	_noise.fractal_octaves = 4
	_build_ground()
	_build_water()
	_build_scatter()
	_build_thermals()
	_build_far()


## Au-delà du terrain d'essai : des monts dans la brume, pour fermer l'horizon.
func _build_far() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := [[HALF - 30.0, -6.0, 0.0], [520.0, 4.0, 14.0], [750.0, 20.0, 75.0], [1100.0, 0.0, 0.0]]
	var n := 160
	var point := func(r: int, i: int) -> Vector3:
		var a := TAU * (i % n) / n
		var radius: float = rows[r][0]
		# Bord intérieur carré, comme le terrain.
		if r == 0:
			radius /= maxf(absf(cos(a)), absf(sin(a)))
		var bump := _noise.get_noise_2d(cos(a) * 260.0, sin(a) * 260.0 + r * 90.0) + 0.5
		return Vector3(cos(a) * radius, float(rows[r][1]) + float(rows[r][2]) * bump, sin(a) * radius)
	for r in rows.size() - 1:
		for i in n:
			var a: Vector3 = point.call(r, i)
			var b: Vector3 = point.call(r, i + 1)
			var c: Vector3 = point.call(r + 1, i + 1)
			var d: Vector3 = point.call(r + 1, i)
			for v: Vector3 in [a, b, c, a, c, d]:
				st.add_vertex(v)
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.085, 0.12, 0.065)
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _build_ground() -> void:
	var n := int(HALF * 2.0 / STEP) + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	verts.resize(n * n)
	normals.resize(n * n)
	for j in n:
		for i in n:
			var x := -HALF + i * STEP
			var z := -HALF + j * STEP
			verts[j * n + i] = Vector3(x, height(x, z), z)
			normals[j * n + i] = normal(x, z)
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			index.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}
void fragment() {
	float big = texture(grain, wp.xz * 0.004).r;
	float mid = texture(grain, wp.xz * 0.03).r;
	float fine = texture(grain, wp.xz * 0.31).r;
	vec3 grass = mix(vec3(0.055, 0.105, 0.028), vec3(0.2, 0.2, 0.06), smoothstep(0.35, 0.7, big));
	grass *= 0.65 + 0.7 * mid * (0.5 + fine);
	float strata = texture(grain, vec2(wp.y * 0.045, wp.x * 0.002)).r;
	vec3 rock = mix(vec3(0.15, 0.12, 0.095), vec3(0.34, 0.28, 0.2), strata) * (0.6 + 0.8 * fine);
	float steep = smoothstep(0.86, 0.7, wn.y + (mid - 0.5) * 0.12);
	vec3 col = mix(grass, rock, steep);
	col = mix(vec3(0.3, 0.25, 0.16) * (0.8 + 0.4 * fine), col, smoothstep(0.5, 2.2, wp.y + mid));
	if (wp.y < 0.3) {
		col = mix(col * vec3(0.55, 0.75, 0.6), vec3(0.035, 0.07, 0.055), smoothstep(-1.0, -18.0, wp.y));
		float a = texture(grain, wp.xz * 0.06 + vec2(TIME * 0.02, TIME * 0.013)).r;
		float b = texture(grain, wp.xz * 0.075 - vec2(TIME * 0.016, TIME * 0.021)).r;
		float caustic = pow(1.0 - abs(a - b), 14.0) * smoothstep(-20.0, -1.0, wp.y);
		EMISSION = vec3(0.12, 0.3, 0.26) * caustic * 0.7;
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.018
	fn.fractal_octaves = 5
	texture.noise = fn
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("grain", texture)
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)


func _build_water() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wp.xz;
	vec2 g = vec2(0.0);
	g += vec2(0.8, 0.6) * cos(dot(p, vec2(0.8, 0.6)) * 0.9 + TIME * 1.9) * 0.05;
	g += vec2(-0.5, 0.86) * cos(dot(p, vec2(-0.5, 0.86)) * 1.7 + TIME * 2.6) * 0.04;
	g += vec2(0.2, -0.98) * cos(dot(p, vec2(0.2, -0.98)) * 3.9 + TIME * 3.7) * 0.025;
	g += vec2(-0.95, -0.3) * cos(dot(p, vec2(-0.95, -0.3)) * 0.37 + TIME * 1.1) * 0.05;
	float fade = clamp(1.0 - length(VERTEX) / 260.0, 0.15, 1.0);
	vec3 n = normalize(vec3(-g.x * fade, 1.0, -g.y * fade));
	if (!FRONT_FACING) {
		n = -n;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float facing = abs(dot(NORMAL, VIEW));
	ALBEDO = vec3(0.012, 0.06, 0.065);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	ALPHA = mix(0.96, 0.5, facing);
	if (!FRONT_FACING) {
		ALBEDO = vec3(0.02, 0.1, 0.11);
		float ripple = 0.5 + 0.5 * sin(g.x * 90.0 + g.y * 70.0);
		EMISSION = vec3(0.14, 0.4, 0.42) * smoothstep(0.55, 0.9, facing) * (0.55 + 0.7 * ripple);
		ALPHA = 0.9;
	}
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var plane := PlaneMesh.new()
	plane.size = Vector2(340, 300)
	plane.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = plane
	instance.position = Vector3(0, 0, -20)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _multi(mesh: Mesh, places: Array[Transform3D], tints: Array[Color]) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, places[i])
		multi.set_instance_color(i, tints[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)


## Un houppier bosselé : une icosphère bruitée, plus naturelle qu'un cône.
func _lumpy(radius: float, squash: float, salt: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 14
	sphere.rings = 9
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = salt
	noise.frequency = 1.6 / radius
	for i in verts.size():
		var v := verts[i]
		verts[i] = v * (1.0 + noise.get_noise_3dv(v) * 0.75) * Vector3(1, squash, 1)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	st.create_from(raw, 0)
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	st.set_material(material)
	return st.commit()


func _build_scatter() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 33
	var crowns: Array[Transform3D] = []
	var trunks: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var reeds: Array[Transform3D] = []
	var greens: Array[Color] = []
	var barks: Array[Color] = []
	var greys: Array[Color] = []
	var reed_tints: Array[Color] = []
	for i in 9000:
		var x := random.randf_range(-HALF + 5.0, HALF - 5.0)
		var z := random.randf_range(-HALF + 5.0, HALF - 5.0)
		var h := height(x, z)
		if h > 2.0 and normal(x, z).y > 0.86 and _noise.get_noise_2d(x * 3.0 + 90.0, z * 3.0) > 0.05:
			var clear := true
			for t: Array in THERMALS:
				clear = clear and Vector2(x, z).distance_to(t[0]) > float(t[1]) * 1.3
			if not clear or Vector2(x - 10.0, z + 172.0).length() < 26.0:
				continue
			var size := random.randf_range(0.6, 1.5)
			var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size)
			crowns.append(Transform3D(basis, Vector3(x, h + 3.4 * size, z)))
			greens.append(Color(0.04, 0.09, 0.025).lerp(Color(0.16, 0.17, 0.04), random.randf()))
			trunks.append(Transform3D(basis, Vector3(x, h + 1.3 * size, z)))
			barks.append(Color(0.1, 0.075, 0.05))
		elif h > 0.5 and random.randf() < 0.3:
			var size := random.randf_range(0.2, 1.3) * random.randf_range(0.4, 1.6)
			var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size)
			rocks.append(Transform3D(basis, Vector3(x, h + 0.1, z)))
			greys.append(Color(0.2, 0.18, 0.15) * random.randf_range(0.7, 1.3))
	# Herbes hautes, près du départ et sur les rives ; algues au fond.
	for i in 26000:
		var x := random.randf_range(-190.0, 190.0)
		var z := random.randf_range(-215.0, 140.0)
		var h := height(x, z)
		var size := random.randf_range(0.4, 1.0)
		var weed := h < -3.0
		if h > -1.0 and h < 0.4:
			size *= 1.7
		elif weed:
			if _noise.get_noise_2d(x * 9.0, z * 9.0) < 0.0:
				continue
			size = random.randf_range(1.5, 5.5)
		elif h < 0.4:
			continue
		var wide := 4.0 if weed else 1.0
		var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(wide, size, wide))
		reeds.append(Transform3D(basis, Vector3(x, h, z)))
		var tint := Color(0.12, 0.17, 0.045).lerp(Color(0.3, 0.25, 0.09), random.randf())
		reed_tints.append(Color(0.04, 0.16, 0.09) if weed else tint)
	# Blocs au fond du lac : des repères pour sentir la nage.
	for i in 420:
		var x := random.randf_range(-100.0, 100.0)
		var z := random.randf_range(-115.0, 75.0)
		var h := height(x, z)
		if h > -4.0:
			continue
		var size := random.randf_range(0.5, 2.6)
		var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(size, size * random.randf_range(0.6, 2.4), size))
		rocks.append(Transform3D(basis, Vector3(x, h, z)))
		greys.append(Color(0.16, 0.19, 0.15) * random.randf_range(0.7, 1.5))
	_multi(_lumpy(2.3, 1.15, 3), crowns, greens)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.3
	trunk.height = 2.8
	trunk.radial_segments = 6
	var bark := StandardMaterial3D.new()
	bark.vertex_color_use_as_albedo = true
	trunk.material = bark
	_multi(trunk, trunks, barks)
	_multi(_lumpy(1.0, 0.65, 8), rocks, greys)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var turn := Basis(Vector3.UP, k * 1.256)
		var foot := turn * Vector3(0.12, 0, 0)
		var side := turn * Vector3(0, 0, 0.025)
		for p: Vector3 in [foot - side, foot + side, foot * 2.4 + Vector3.UP]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	var leaf := StandardMaterial3D.new()
	leaf.vertex_color_use_as_albedo = true
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(leaf)
	_multi(st.commit(), reeds, reed_tints)


func _build_thermals() -> void:
	var slab := StandardMaterial3D.new()
	slab.albedo_color = Color(0.045, 0.042, 0.04)
	slab.roughness = 0.9
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for t: Array in THERMALS:
		var c: Vector2 = t[0]
		for i in 14:
			var box := BoxMesh.new()
			box.size = Vector3(random.randf_range(3, 9), 0.6, random.randf_range(3, 9))
			box.material = slab
			var piece := MeshInstance3D.new()
			piece.mesh = box
			var off := Vector2.from_angle(random.randf() * TAU) * random.randf() * float(t[1]) * 0.75
			piece.position = Vector3(c.x + off.x, height(c.x + off.x, c.y + off.y) + 0.2, c.y + off.y)
			piece.rotation = Vector3(random.randf_range(-0.1, 0.1), random.randf() * TAU, 0.05)
			add_child(piece)
	# Aigrettes qui montent en tournant : l'indice des ascendances.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.95, 0.75, 0.9))
	ramp.set_color(1, Color(1, 0.9, 0.6, 0.0))
	dot.gradient = ramp
	material.albedo_texture = dot
	quad.material = material
	_motes.transform_format = MultiMesh.TRANSFORM_3D
	_motes.mesh = quad
	_motes.instance_count = 160 * THERMALS.size()
	for i in _motes.instance_count:
		_seeds.append(Vector4(random.randf(), random.randf() * TAU, sqrt(random.randf()), random.randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _motes
	node.custom_aabb = AABB(Vector3(-HALF, -10, -HALF), Vector3(2 * HALF, 220, 2 * HALF))
	add_child(node)


func animate(time: float) -> void:
	for i in _seeds.size():
		var t: Array = THERMALS[i / 160]
		var s := _seeds[i]
		var y := 6.0 + fposmod(s.x * 130.0 + time * float(t[2]), 130.0)
		var a := s.y + time * 0.5
		var r := s.z * float(t[1]) * (0.5 + 0.6 * y / 130.0)
		var c: Vector2 = t[0]
		c += Vector2(WIND.x, WIND.z) * y * 0.06
		var size := 0.5 + s.w
		_motes.set_instance_transform(
			i, Transform3D(Basis().scaled(Vector3.ONE * size), Vector3(c.x + cos(a) * r, y, c.y + sin(a) * r))
		)
