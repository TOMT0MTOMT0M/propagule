extends RefCounted
## Frozen puddle, 0.4 to 1 m: a thin lobed ice sheet in a shallow hollow edged
## with soil, cracked in a star and a net from one impact point, with a frosted
## white margin, trapped bubbles and a few lifted splinters.

const SIDES := 56
const ICE := Color(0.60, 0.72, 0.80)
const ICE_DEEP := Color(0.36, 0.49, 0.60)
const WHITE := Color(0.93, 0.96, 0.99)
const SOIL := Color(0.24, 0.17, 0.11)
const BED := Color(0.13, 0.14, 0.14)
const LEVEL := 0.008


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "FlaqueGelee"
	var base := rng.randf_range(0.22, 0.38)
	var waves := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var rim: Array = []
	for j in SIDES:
		var a := TAU * j / SIDES
		var r: float = 1.0 + 0.2 * sin(2.0 * a + waves[0]) + 0.13 * sin(3.0 * a + waves[1])
		r += 0.08 * sin(5.0 * a + waves[2]) + rng.randf_range(-0.025, 0.025)
		rim.append(Vector3(cos(a) * r, 0.0, sin(a) * r * 0.8) * base)
	var hit := Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.15, 0.3)) * base

	var soil: Array = []
	var ice: Array = []
	var marks: Array = []
	_bank(soil, rng, rim)
	_sheet(ice, rng, rim, hit)
	_cracks(marks, rng, rim, hit)
	_frost(marks, rng, rim)
	_bubbles(marks, rng, rim)
	_splinters(marks, rng, hit, base)

	var clear := _material(0.06)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_commit(root, "Soil", soil, _material(0.95))
	_commit(root, "Ice", ice, clear)
	_commit(root, "Cracks", marks, _material(0.4))
	return root


static func _material(rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = rough
	return mat


## A low bank of earth all round, and the dark bottom seen through the ice.
static func _bank(tris: Array, rng: RandomNumberGenerator, rim: Array) -> void:
	var profile := [[0.93, 0.001], [1.02, 0.019], [1.11, 0.016], [1.24, 0.0]]
	var rows: Array = []
	var cols: Array = []
	for stage in profile.size():
		var row: Array = []
		var crow: Array = []
		for j in SIDES:
			var p: Vector3 = rim[j] * (profile[stage][0] + rng.randf_range(-0.02, 0.025))
			p.y = profile[stage][1] * rng.randf_range(0.6, 1.4)
			row.append(p)
			crow.append(SOIL.darkened(rng.randf_range(0.0, 0.3)))
		rows.append(row)
		cols.append(crow)
	for k in profile.size() - 1:
		for j in SIDES:
			var n := (j + 1) % SIDES
			var c: Color = cols[k][j]
			_tri(tris, [rows[k][j], rows[k][n], rows[k + 1][n]], [c, c, c], Vector3.UP)
			_tri(tris, [rows[k][j], rows[k + 1][n], rows[k + 1][j]], [c, c, c], Vector3.UP)
	var bed := Vector3(0.0, 0.001, 0.0)
	for j in SIDES:
		var a: Vector3 = rim[j] * 0.94 + bed
		var b: Vector3 = rim[(j + 1) % SIDES] * 0.94 + bed
		_tri(tris, [bed, a, b], [BED, BED, BED], Vector3.UP)


static func _sheet(tris: Array, rng: RandomNumberGenerator, rim: Array, hit: Vector3) -> void:
	var up := Vector3(0.0, LEVEL, 0.0)
	var stages := [0.0, 0.3, 0.55, 0.8, 1.0]
	var rows: Array = []
	var cols: Array = []
	for t: float in stages:
		var row: Array = []
		var crow: Array = []
		for j in SIDES:
			row.append(hit.lerp(rim[j] * 0.99, t) + up)
			var c := ICE_DEEP.lerp(ICE, clampf(t + rng.randf_range(-0.35, 0.35), 0.0, 1.0))
			c.a = 0.62 if t < 0.9 else 0.8
			crow.append(c)
		rows.append(row)
		cols.append(crow)
	for k in stages.size() - 1:
		for j in SIDES:
			var n := (j + 1) % SIDES
			var a := [cols[k][j], cols[k][n], cols[k + 1][n]]
			var b := [cols[k][j], cols[k + 1][n], cols[k + 1][j]]
			_tri(tris, [rows[k][j], rows[k][n], rows[k + 1][n]], a, Vector3.UP)
			_tri(tris, [rows[k][j], rows[k + 1][n], rows[k + 1][j]], b, Vector3.UP)


## A flat white ribbon lying on the ice, tapering from width `w0` to `w1`.
static func _line(tris: Array, path: Array, w0: float, w1: float, colour: Color) -> void:
	var left: Array = []
	var right: Array = []
	for k in path.size():
		var t: Vector3 = path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]
		var side := t.cross(Vector3.UP).normalized()
		var w := lerpf(w0, w1, float(k) / (path.size() - 1)) * 0.5
		left.append(path[k] - side * w)
		right.append(path[k] + side * w)
	var c := [colour, colour, colour]
	for k in path.size() - 1:
		_tri(tris, [left[k], right[k], right[k + 1]], c, Vector3.UP)
		_tri(tris, [left[k], right[k + 1], left[k + 1]], c, Vector3.UP)


static func _cracks(tris: Array, rng: RandomNumberGenerator, rim: Array, hit: Vector3) -> void:
	var up := Vector3(0.0, LEVEL + 0.0018, 0.0)
	var count := rng.randi_range(8, 10)
	var rays: Array = []
	var start := rng.randi_range(0, SIDES - 1)
	for i in count:
		var j := (start + i * SIDES / count + rng.randi_range(-2, 2) + SIDES) % SIDES
		var end: Vector3 = rim[j] * rng.randf_range(0.8, 0.96)
		var side := (end - hit).cross(Vector3.UP).normalized()
		var path: Array = []
		for k in 8:
			var t := k / 7.0
			var jag := rng.randf_range(-0.014, 0.014) if k > 0 else 0.0
			path.append(hit.lerp(end, t) + side * jag + up)
		_line(tris, path, 0.0075, 0.0022, WHITE)
		rays.append(path)
		if i % 2 == 0:
			var from: Vector3 = path[4]
			var tip := from + ((end - hit) * 0.28 + side * 0.07 * (1.0 if i % 4 == 0 else -1.0))
			_line(tris, [from, from.lerp(tip, 0.5) + side * 0.008, tip], 0.0035, 0.0012, WHITE)
	# The net: broken arcs from ray to ray, close to the impact.
	for ring: int in [1, 2, 4]:
		for i in count:
			if rng.randf() < (0.1 if ring == 1 else 0.45):
				continue
			var a: Vector3 = rays[i][ring]
			var b: Vector3 = rays[(i + 1) % count][ring + rng.randi_range(0, 1)]
			var mid := a.lerp(b, 0.5) + (a.lerp(b, 0.5) - hit - up) * rng.randf_range(-0.15, 0.1)
			mid.y = up.y
			_line(tris, [a, mid, b], 0.0038, 0.003, WHITE.darkened(0.04))


## Broad hoar frost along the margin.
static func _frost(tris: Array, rng: RandomNumberGenerator, rim: Array) -> void:
	var up := Vector3(0.0, LEVEL + 0.0012, 0.0)
	var inner: Array = []
	for j in SIDES:
		inner.append(rim[j] * rng.randf_range(0.82, 0.93) + up)
	for j in SIDES:
		var n := (j + 1) % SIDES
		var a: Vector3 = rim[j] * 0.99 + up * 1.4
		var b: Vector3 = rim[n] * 0.99 + up * 1.4
		var soft := WHITE.lerp(ICE, 0.75)
		var edge := WHITE.lerp(ICE, rng.randf_range(0.15, 0.5))
		_tri(tris, [a, b, inner[n]], [edge, edge, soft], Vector3.UP)
		_tri(tris, [a, inner[n], inner[j]], [edge, soft, soft], Vector3.UP)


static func _bubbles(tris: Array, rng: RandomNumberGenerator, rim: Array) -> void:
	for group in 4:
		var centre: Vector3 = rim[rng.randi_range(0, SIDES - 1)] * rng.randf_range(0.3, 0.7)
		for i in rng.randi_range(6, 10):
			var at := centre + Vector3(rng.randfn(0.0, 0.025), LEVEL + 0.001, rng.randfn(0.0, 0.02))
			var r := rng.randf_range(0.0035, 0.011)
			var colour := WHITE.lerp(ICE, rng.randf_range(0.0, 0.3))
			for m in 7:
				var a := at + Vector3(cos(TAU * m / 7.0), 0.0, sin(TAU * m / 7.0)) * r
				var n := at + Vector3(cos(TAU * (m + 1) / 7.0), 0.0, sin(TAU * (m + 1) / 7.0)) * r
				var top := at + Vector3(0.0, r * 0.45, 0.0)
				_tri(tris, [top, a, n], [colour, colour, colour], Vector3.UP)


static func _splinters(tris: Array, rng: RandomNumberGenerator, hit: Vector3, base: float) -> void:
	for i in rng.randi_range(4, 6):
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := out.cross(Vector3.UP)
		var size := base * rng.randf_range(0.1, 0.2)
		var at := hit + out * base * rng.randf_range(0.05, 0.22) + Vector3(0.0, LEVEL, 0.0)
		var tip := at + out * size + Vector3(0.0, size * rng.randf_range(0.3, 0.75), 0.0)
		var p := at + side * size * 0.5
		var q := at - side * size * 0.4
		var pale := ICE.lerp(WHITE, 0.45)
		var thick := Vector3(0.0, 0.006, 0.0)
		_tri(tris, [p + thick, q + thick, tip + thick], [pale, pale, WHITE], Vector3.UP)
		_tri(tris, [p, p + thick, tip + thick], [WHITE, WHITE, WHITE], side)
		_tri(tris, [p, tip + thick, tip], [WHITE, WHITE, WHITE], side)
		_tri(tris, [q, q + thick, tip + thick], [ICE, ICE, ICE], -side)
		_tri(tris, [q, tip + thick, tip], [ICE, ICE, ICE], -side)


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


static func _commit(root: Node3D, node_name: String, tris: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)
