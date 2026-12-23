extends RefCounted
## Surfacing root, 0.6 to 1.5 m: a thick knotted root leaving the soil in a low
## arch and diving back, with side roots spreading into the ground. Furrowed
## bark, worn pale on top. Every end goes under y = 0.

const BARK := Color(0.27, 0.17, 0.09)
const FURROW := Color(0.11, 0.07, 0.04)
const WORN := Color(0.52, 0.40, 0.25)
const SOIL := Color(0.19, 0.14, 0.09)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "RacineAffleurante"
	var noise := FastNoiseLite.new()
	noise.seed = rng_seed
	noise.frequency = 1.0
	var l := rng.randf_range(0.75, 1.3)
	var thick := l * rng.randf_range(0.06, 0.075)
	var rise := l * rng.randf_range(0.11, 0.17)
	var sway := rng.randf_range(0.05, 0.11) * l
	var phase := rng.randf() * TAU
	var tris: Array = []

	var path: Array = []
	var radii: Array = []
	var knots := [
		rng.randf_range(0.2, 0.36), rng.randf_range(0.46, 0.6), rng.randf_range(0.68, 0.82)
	]
	for i in 41:
		var t := i / 40.0
		var lift := pow(sin(PI * t), 0.7)
		var y := -thick * 1.1 + (rise + thick * 1.1) * lift + noise.get_noise_1d(t * 3.0) * thick
		var z := sin(t * TAU * 0.8 + phase) * sway + noise.get_noise_1d(t * 2.0 + 40.0) * sway
		path.append(Vector3((t - 0.5) * l, y, z))
		var r := thick * (0.72 + 0.34 * sin(PI * t))
		for k in knots:
			r += thick * 0.42 * exp(-pow((t - k) * 28.0, 2.0))
		radii.append(r)
	_limb(tris, noise, path, radii, 24, 1.4)

	# Side roots leave from the knots and sink.
	for i in 3:
		var from := int(knots[i] * 40.0)
		var p: Vector3 = path[from]
		var side := -1.0 if i % 2 == 0 else 1.0
		var end := (
			p + Vector3(rng.randf_range(-0.18, 0.18), 0.0, side * rng.randf_range(0.26, 0.38)) * l
		)
		end.y = -thick * 0.7
		var bend := p.lerp(end, 0.45) + Vector3(rng.randf_range(-0.07, 0.07) * l, 0.0, 0.0)
		bend.y = maxf(p.y * 0.75, thick * 0.3)
		var spur: Array = []
		var sizes: Array = []
		for k in 15:
			var t := k / 14.0
			var q := p.lerp(bend, t).lerp(bend.lerp(end, t), t)
			q += Vector3(noise.get_noise_1d(t * 4.0 + i * 9.0), 0.0, 0.0) * thick * 0.7
			spur.append(q)
			sizes.append(thick * lerpf(0.74, 0.22, t))
		_limb(tris, noise, spur, sizes, 10, 5.0 + i)
		_mound(
			tris,
			rng,
			Vector3(end.x, 0.0, end.z).lerp(Vector3(bend.x, 0.0, bend.z), 0.12),
			thick * 0.55
		)

	for i: int in [0, 40]:
		var p: Vector3 = path[3 if i == 0 else 37]
		_mound(tris, rng, Vector3(p.x, 0.0, p.z), thick * 1.6)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Root"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _limb(
	tris: Array, noise: FastNoiseLite, path: Array, radii: Array, sides: int, twist: float
) -> void:
	var rows: Array = []
	var cols: Array = []
	for k in path.size():
		var t: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var right := t.cross(Vector3.UP).normalized()
		var up := right.cross(t)
		var row: Array = []
		var crow: Array = []
		for m in sides + 1:
			var a := TAU * (m % sides) / sides
			var dir := right * cos(a) + up * sin(a)
			# Furrows run along the root and wander slowly around it.
			var wander := noise.get_noise_1d(k * 0.05 + twist) * 3.0
			var groove := sin(a * (7.0 if sides > 12 else 3.0) + wander + k * 0.07)
			var rough := noise.get_noise_3dv(path[k] * 3.0 + dir * 0.7)
			var r: float = radii[k] * (1.0 + 0.11 * groove + 0.3 * rough)
			r *= 1.0 + 0.1 * sin(a * 2.0 + k * 0.23 + twist)
			row.append(path[k] + dir * r)
			var c := BARK.lerp(FURROW, clampf(-groove * 1.3, 0.0, 1.0))
			var top := smoothstep(0.55, 0.95, dir.y + rough * 1.2)
			c = c.lerp(WORN, top * clampf(0.55 + groove * 0.6, 0.0, 1.0))
			crow.append(c.darkened(clampf(noise.get_noise_2d(k * 0.5, m * 0.8), 0.0, 0.3)))
		rows.append(row)
		cols.append(crow)
	for k in path.size() - 1:
		var mid: Vector3 = (path[k] + path[k + 1]) * 0.5
		for m in sides:
			var quad := [[k, m], [k, m + 1], [k + 1, m + 1], [k + 1, m]]
			for tri in [[0, 1, 2], [0, 2, 3]]:
				var p: Array = []
				var c: Array = []
				for v in tri:
					p.append(rows[quad[v][0]][quad[v][1]])
					c.append(cols[quad[v][0]][quad[v][1]])
				_tri(tris, p, c, (p[0] + p[1] + p[2]) / 3.0 - mid)


## A little heap of soil pushed up where a root goes under.
static func _mound(tris: Array, rng: RandomNumberGenerator, at: Vector3, size: float) -> void:
	var rim: Array = []
	var shoulder: Array = []
	for m in 11:
		var d := Vector3(cos(TAU * m / 11.0), 0.0, sin(TAU * m / 11.0))
		rim.append(at + d * size * rng.randf_range(1.0, 1.6))
		var h := size * rng.randf_range(0.12, 0.3)
		shoulder.append(at + d * size * rng.randf_range(0.45, 0.8) + Vector3(0.0, h, 0.0))
	var top := at + Vector3(0.0, size * 0.22, 0.0)
	for m in 11:
		var n := (m + 1) % 11
		var c := SOIL.darkened(rng.randf_range(0.0, 0.25))
		_tri(tris, [rim[m], rim[n], shoulder[n]], [c, c, c], Vector3.UP)
		_tri(tris, [rim[m], shoulder[n], shoulder[m]], [c, c, c], Vector3.UP)
		_tri(tris, [shoulder[m], shoulder[n], top], [c, c, c], Vector3.UP)


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, c: Array, want: Vector3) -> void:
	var cross: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if cross.length_squared() < 1e-18:
		return
	var order := [0, 1, 2]
	if cross.dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], c[i]])
