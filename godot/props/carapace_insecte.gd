extends RefCounted
## Empty moulted skin of a large insect, 4 to 8 cm, resting on its belly: domed
## thorax split open along the back, ringed tapering abdomen, head with clear eye
## caps, six thin hooked legs. Thin amber shell, translucent; head towards +x.

const AMBER := Color(0.66, 0.42, 0.13)
const DARK := Color(0.34, 0.19, 0.07)
const PALE := Color(0.90, 0.72, 0.36)
const HOLLOW := Color(0.14, 0.08, 0.04)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "CarapaceInsecte"
	var l := rng.randf_range(0.048, 0.07)
	var tint := AMBER.lerp(Color(0.56, 0.32, 0.10), rng.randf())

	var shell: Array = []
	var limbs: Array = []
	_thorax(shell, rng, l, tint)
	_abdomen(shell, rng, l, tint)
	_head(shell, limbs, rng, l, tint)
	_legs(limbs, rng, l)

	var lowest := INF
	for v in shell + limbs:
		lowest = minf(lowest, v[0].y)
	var clear := _material()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	_commit(root, "Limbs", limbs, _material(), lowest)
	_commit(root, "Shell", shell, clear, lowest)
	return root


static func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.36
	return mat


static func _thorax(tris: Array, rng: RandomNumberGenerator, l: float, tint: Color) -> void:
	var rows: Array = []
	var cols: Array = []
	var inner: Array = []
	var inner_cols: Array = []
	var centres: Array = []
	var segs := 20
	var gape := rng.randf_range(0.55, 0.72)
	for i in 11:
		var t := i / 10.0
		var x := lerpf(-0.07, 0.29, t) * l
		var r := sqrt(1.0 - pow(2.0 * t - 1.0, 2.0) * 0.72)
		var g := 0.03 + gape * pow(sin(PI * clampf(t * 1.08, 0.0, 1.0)), 0.8)
		var centre := Vector3(x, 0.165 * l, 0.0)
		var row: Array = []
		var crow: Array = []
		var irow: Array = []
		var icrow: Array = []
		for j in segs + 1:
			var th := lerpf(g, TAU - g, float(j) / segs)
			var lip := j == 0 or j == segs
			var near := j == 1 or j == segs - 1
			var k := r * (1.2 if lip else (1.07 if near else 1.0))
			var dir := Vector3(0.0, cos(th) * 0.165, sin(th) * 0.18) * l
			row.append(centre + dir * k)
			irow.append(centre + dir * r * 0.86)
			var c := tint.darkened(0.3 * maxf(sin(x / l * 34.0), 0.0))
			if cos(th) < -0.5:
				c = c.lightened(0.14)
			if lip:
				c = PALE
			c.a = 0.95 if lip else 0.68
			crow.append(c)
			icrow.append(HOLLOW)
		rows.append(row)
		cols.append(crow)
		inner.append(irow)
		inner_cols.append(icrow)
		centres.append(centre)
	_grid(tris, inner, inner_cols, centres)
	_grid(tris, rows, cols, centres)


static func _abdomen(tris: Array, rng: RandomNumberGenerator, l: float, tint: Color) -> void:
	var rows: Array = []
	var cols: Array = []
	var centres: Array = []
	var count := rng.randi_range(6, 7)
	var length := rng.randf_range(0.5, 0.58) * l
	var step := length / count
	var bend := rng.randf_range(-0.12, 0.12)
	for k in count:
		var shrink := 1.0 - 0.72 * pow(float(k) / count, 1.5)
		var profile := [[0.0, 0.8, 0.5], [0.18, 1.04, 0.1], [0.72, 0.98, 0.0], [1.0, 0.76, 0.34]]
		for stage in profile:
			var along: float = (k + stage[0]) * step
			var u := along / length
			var centre := Vector3(
				-0.06 * l - along, (0.15 - 0.09 * u * u) * l * (1.0 - 0.1 * u), bend * u * u * l
			)
			var r: float = stage[1] * shrink * l
			if k == count - 1 and stage[0] > 0.9:
				r = 0.012 * l
			var row: Array = []
			var crow: Array = []
			for j in 17:
				var th := TAU * j / 16
				var p := centre + Vector3(0.0, cos(th) * 0.135 * r / l, sin(th) * 0.165 * r / l) * l
				row.append(p)
				var c: Color = tint.darkened(stage[2])
				if cos(th) < -0.5:
					c = c.lightened(0.12)
				c.a = 0.82 if stage[2] > 0.2 else 0.66
				crow.append(c)
			rows.append(row)
			cols.append(crow)
			centres.append(centre)
	_grid(tris, rows, cols, centres)


static func _head(
	shell: Array, limbs: Array, rng: RandomNumberGenerator, l: float, tint: Color
) -> void:
	var at := Vector3(0.335, 0.135, 0.0) * l
	var c := tint.darkened(0.08)
	c.a = 0.72
	_ball(shell, at, Vector3(0.085, 0.09, 0.12) * l, c, 12, 8)
	var eye := PALE
	eye.a = 0.62
	for s in [-1.0, 1.0]:
		var centre := at + Vector3(0.015, 0.035, s * 0.11) * l
		_ball(shell, centre, Vector3(0.055, 0.055, 0.05) * l, eye, 10, 6)
		var root := at + Vector3(0.07, 0.04, s * 0.035) * l
		var mid := root + Vector3(0.1, 0.07 + rng.randf() * 0.04, s * 0.07) * l
		var tip := mid + Vector3(0.11, -0.03, s * 0.08) * l
		_tube(limbs, [root, mid, tip], [0.011 * l, 0.008 * l, 0.004 * l], DARK)


static func _legs(tris: Array, rng: RandomNumberGenerator, l: float) -> void:
	var hips := [0.23, 0.11, -0.01]
	var reach := [0.2, 0.02, -0.24]
	for s in [-1.0, 1.0]:
		for k in 3:
			var j := func() -> float: return rng.randf_range(-0.03, 0.03)
			var hip := Vector3(hips[k], 0.09, s * 0.12) * l
			var knee := Vector3(hips[k] + reach[k] * 0.45 + j.call(), 0.23, s * 0.31) * l
			var ankle := Vector3(hips[k] + reach[k] * 0.8 + j.call(), 0.035, s * 0.39) * l
			var foot := Vector3(hips[k] + reach[k] + 0.04 + j.call(), 0.016, s * 0.46) * l
			var claw := foot + Vector3(0.025, 0.035, -s * 0.02) * l
			var hook := foot + Vector3(0.05, -0.008, -s * 0.045) * l
			_tube(tris, [hip, knee], [0.034 * l, 0.024 * l], AMBER.darkened(0.25))
			_tube(tris, [knee, ankle], [0.022 * l, 0.014 * l], DARK.lightened(0.12))
			_tube(
				tris, [ankle, foot, claw, hook], [0.012 * l, 0.009 * l, 0.007 * l, 0.002 * l], DARK
			)
			var mid := knee.lerp(ankle, 0.6)
			_tube(
				tris, [mid, mid + Vector3(-0.02, 0.01, s * 0.05) * l], [0.007 * l, 0.001 * l], DARK
			)


static func _ball(
	tris: Array, at: Vector3, radii: Vector3, colour: Color, segs: int, rings: int
) -> void:
	var rows: Array = []
	var cols: Array = []
	var centres: Array = []
	for i in rings + 1:
		var phi := PI * i / rings
		var row: Array = []
		var crow: Array = []
		for j in segs + 1:
			var th := TAU * j / segs
			row.append(at + Vector3(cos(phi), sin(phi) * cos(th), sin(phi) * sin(th)) * radii)
			crow.append(colour)
		rows.append(row)
		cols.append(crow)
		centres.append(at)
	_grid(tris, rows, cols, centres)


static func _tube(tris: Array, path: Array, radii: Array, colour: Color) -> void:
	var sides := 5
	var rows: Array = []
	var cols: Array = []
	for k in path.size():
		var t: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var right := t.cross(Vector3(0.31, 0.9, 0.29)).normalized()
		var up := right.cross(t)
		var row: Array = []
		var crow: Array = []
		for m in sides + 1:
			var a := TAU * m / sides
			row.append(path[k] + (right * cos(a) + up * sin(a)) * radii[k])
			crow.append(colour)
		rows.append(row)
		cols.append(crow)
	_grid(tris, rows, cols, path)


static func _grid(tris: Array, rows: Array, cols: Array, centres: Array) -> void:
	for i in rows.size() - 1:
		var mid: Vector3 = (centres[i] + centres[i + 1]) * 0.5
		for j in rows[i].size() - 1:
			var quad := [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]
			for t in [[0, 1, 2], [0, 2, 3]]:
				var p: Array = []
				var c: Array = []
				for v in t:
					p.append(rows[quad[v][0]][quad[v][1]])
					c.append(cols[quad[v][0]][quad[v][1]])
				_tri(tris, p, c, (p[0] + p[1] + p[2]) / 3.0 - mid)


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


static func _commit(
	root: Node3D, node_name: String, tris: Array, mat: Material, lowest: float
) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0] - Vector3(0.0, lowest, 0.0))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)
