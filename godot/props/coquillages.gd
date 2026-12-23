extends RefCounted
## Three or four bivalve valves on the sand. Each is a domed, ribbed fan growing
## from a narrow hinge (umbo), with two small ears and a scalloped rim. At least
## one lies turned over and shows its concave inside. Flat shaded so ribs stay crisp.

const RINGS := [0.0, 0.16, 0.36, 0.6, 0.82, 1.0]
const TINTS := [
	Color(0.93, 0.86, 0.70),  # cream
	Color(0.90, 0.66, 0.62),  # rose
	Color(0.83, 0.64, 0.40),  # pale ochre
	Color(0.94, 0.78, 0.66),  # apricot
]


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "Coquillages"

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)

	var count := rng.randi_range(3, 4)
	var start := rng.randf() * TAU
	var flipped := rng.randi_range(0, count - 1)
	var first_tint := rng.randi_range(0, TINTS.size() - 1)
	for i in count:
		var len_m := rng.randf_range(0.042, 0.062)
		if i == count - 1:
			len_m *= 0.72
		var ang := start + TAU * i / count + rng.randf_range(-0.2, 0.2)
		var at := Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(0.055, 0.062)
		var turn := Basis(Vector3.UP, rng.randf_range(-0.9, 0.9))
		if i == flipped:
			turn = turn * Basis(Vector3.BACK, PI)
		turn = turn * Basis(Vector3.RIGHT, rng.randf_range(-0.08, 0.08))
		_valve(st, rng, len_m, TINTS[(first_tint + i) % TINTS.size()], turn, at)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Valves"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.55
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _valve(
	st: SurfaceTool, rng: RandomNumberGenerator, len_m: float, tint: Color, turn: Basis, at: Vector3
) -> void:
	var ribs := rng.randi_range(14, 16)
	var segs := ribs * 2
	var half := rng.randf_range(1.08, 1.22)
	var dome := len_m * rng.randf_range(0.28, 0.34)
	var thick := len_m * 0.035

	var top: Array = []
	var col: Array = []
	for k in RINGS.size():
		var t: float = RINGS[k]
		var row: Array = []
		var crow: Array = []
		for j in segs + 1:
			var u := 2.0 * j / segs - 1.0
			var th := u * half
			var crest := 1.0 if j % 2 == 1 else -1.0
			var reach := len_m * (0.58 + 0.42 * pow(maxf(cos(u * PI * 0.5), 0.0), 0.6))
			var r := reach * t * (1.0 + 0.045 * crest * t * t)
			var h := dome
			if t < 0.3:
				h *= lerpf(0.45, 1.0, sin(t / 0.3 * PI * 0.5))
			else:
				h *= 1.0 - pow((t - 0.3) / 0.7, 2.0)
			h *= lerpf(1.0, 0.35 + 0.65 * cos(u * PI * 0.45), minf(1.0, t * 3.0))
			h += crest * len_m * 0.032 * minf(1.0, t * 2.2)
			row.append(Vector3(sin(th) * r, h + thick, cos(th) * r - len_m * 0.45))
			var c := tint
			if crest < 0.0:
				c = c.darkened(0.24)
			if k == 2 or k == 4:
				c = c.darkened(0.13)
			if k == 0:
				c = c.darkened(0.2)
			crow.append(c)
		top.append(row)
		col.append(crow)

	var down := Vector3(0.0, thick, 0.0)
	var pos: Array = []
	var cols: Array = []
	var inner := tint.lerp(Color(0.88, 0.80, 0.80), 0.55)
	for k in RINGS.size() - 1:
		for j in segs:
			var a: Vector3 = top[k][j]
			var b: Vector3 = top[k][j + 1]
			var c: Vector3 = top[k + 1][j + 1]
			var d: Vector3 = top[k + 1][j]
			var outer_c := [col[k][j], col[k][j + 1], col[k + 1][j + 1], col[k + 1][j]]
			_quad(pos, cols, [a, b, c, d], outer_c, Vector3.UP)
			var shade := inner.darkened(0.16 if k == 4 else 0.0)
			var low := [a - down, b - down, c - down, d - down]
			_quad(pos, cols, low, [shade, shade, shade, shade], Vector3.DOWN)
	# Close the shell along the rim and both straight sides.
	var last := RINGS.size() - 1
	var lip := tint.lightened(0.08)
	for j in segs:
		var p := [top[last][j], top[last][j + 1], top[last][j + 1] - down, top[last][j] - down]
		var out: Vector3 = p[0] + p[1]
		out.y = 0.0
		out.z += len_m * 0.9
		_quad(pos, cols, p, [lip, lip, lip, lip], out)
	for k in last:
		for j in [0, segs]:
			var p := [top[k][j], top[k + 1][j], top[k + 1][j] - down, top[k][j] - down]
			var side := Vector3(-1.0 if j == 0 else 1.0, 0.0, -0.4)
			_quad(pos, cols, p, [tint, tint, tint, tint], side)
	# The two small flat ears beside the hinge.
	var hinge: Vector3 = top[0][0]
	for s in [-1.0, 1.0]:
		var tip := hinge + Vector3(s * len_m * 0.2, -dome * 0.32, len_m * 0.03)
		var front: Vector3 = top[2][0 if s < 0.0 else segs]
		var ear := tint.darkened(0.1)
		_tri(pos, cols, [hinge, tip, front], [ear, ear, ear], Vector3.UP)
		_tri(pos, cols, [hinge - down, tip - down, front - down], [ear, ear, ear], Vector3.DOWN)

	var lowest := INF
	for p in pos:
		lowest = minf(lowest, (turn * p).y)
	var shift := at + Vector3(0.0, -lowest, 0.0)
	for i in pos.size():
		st.set_color(cols[i])
		st.add_vertex(turn * pos[i] + shift)


static func _quad(pos: Array, cols: Array, p: Array, c: Array, want: Vector3) -> void:
	_tri(pos, cols, [p[0], p[1], p[2]], [c[0], c[1], c[2]], want)
	_tri(pos, cols, [p[0], p[2], p[3]], [c[0], c[2], c[3]], want)


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(pos: Array, cols: Array, p: Array, c: Array, want: Vector3) -> void:
	var a: Vector3 = p[0]
	var b: Vector3 = p[1]
	var d: Vector3 = p[2]
	if (b - a).cross(d - a).length_squared() < 1e-16:
		return
	var order := [0, 1, 2]
	if (d - a).cross(b - a).dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		pos.append(p[i])
		cols.append(c[i])
