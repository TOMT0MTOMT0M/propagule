extends RefCounted
## Owl-type pellet, 3 to 6 cm: an elongated grey brown wad of felted fur with
## bones sticking out of it: a tiny skull with its toothed jaw, long bones with
## knobbed ends and a few fine ribs.

const BONE := Color(0.76, 0.70, 0.55)
const BONE_OLD := Color(0.58, 0.48, 0.32)
const SOCKET := Color(0.08, 0.06, 0.05)
const TOOTH := Color(0.74, 0.42, 0.14)
const FUR := Color(0.34, 0.29, 0.23)
const FUR_DARK := Color(0.21, 0.17, 0.13)
const FUR_PALE := Color(0.54, 0.48, 0.38)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "PeloteRejection"
	var l := rng.randf_range(0.036, 0.055)
	var fat := l * rng.randf_range(0.25, 0.3)
	var noise := FastNoiseLite.new()
	noise.seed = rng_seed
	noise.frequency = 2.6 / l * 0.4
	var tris: Array = []

	# The felted body.
	var rows: Array = []
	var cols: Array = []
	var centres: Array = []
	for i in 19:
		var u := i / 18.0 * 2.0 - 1.0
		var row: Array = []
		var crow: Array = []
		for j in 25:
			var p := _surface(noise, l, fat, u, TAU * (j % 24) / 24.0)
			row.append(p)
			var n := noise.get_noise_3dv(p * 2.2 + Vector3.ONE)
			var c := FUR.lerp(FUR_DARK, clampf(n * 3.0, 0.0, 1.0))
			c = c.lerp(FUR_PALE, clampf(-n * 2.0, 0.0, 1.0))
			crow.append(c.darkened(rng.randf_range(0.0, 0.2)))
		rows.append(row)
		cols.append(crow)
		centres.append(Vector3(u * l * 0.5, fat * 0.92, 0.0))
	_grid(tris, rows, cols, centres)

	# Loose hairs lying almost flat on it.
	for i in 620:
		var u := rng.randf_range(-0.98, 0.98)
		var th := rng.randf() * TAU
		var p := _surface(noise, l, fat, u, th)
		var out := (p - Vector3(u * l * 0.5, fat * 0.92, 0.0)).normalized()
		var run := Vector3(1.0, rng.randf_range(-0.9, 0.9), rng.randf_range(-0.9, 0.9))
		run = (run - out * run.dot(out)).normalized() * l * rng.randf_range(0.06, 0.12)
		var side := out.cross(run).normalized() * l * 0.006
		var tip := p + run + out * l * rng.randf_range(-0.005, 0.018)
		tip.y = maxf(tip.y, 0.0)
		var c := FUR_PALE if rng.randf() < 0.3 else (FUR_DARK if rng.randf() < 0.4 else FUR)
		_tri(tris, [p - side, p + side, tip], [c, c, c], out)

	# Skull half sunk in the top of one end, muzzle pointing out and aside.
	var at := _surface(noise, l, fat, 0.42, 0.25)
	var face := Basis(Vector3.UP, rng.randf_range(-0.8, -0.4)) * Basis(Vector3.BACK, -0.2)
	face = face * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.1))
	_skull(tris, at + Vector3(0.0, l * 0.01, l * 0.01), face, l * 0.82)

	# Long bones crossing out of the fur.
	for i in 3:
		var u: float = [-0.45, -0.1, -0.75][i] + rng.randf_range(-0.1, 0.1)
		var th: float = [-0.3, 0.95, 0.15][i] + rng.randf_range(-0.25, 0.25)
		var p := _surface(noise, l, fat, u, th)
		var out := Vector3(u * 0.3, cos(th), sin(th)).normalized()
		# Lying almost flat in the felt, one end buried, the other poking out.
		var along := Vector3(rng.randf_range(-1.0, -0.6), 0.0, rng.randf_range(-0.7, 0.7))
		if i == 1:
			along.x = -along.x
		along = (along - out * along.dot(out)).normalized()
		var reach := l * rng.randf_range(0.26, 0.4)
		var foot := p - along * reach * 0.35 - out * l * 0.04
		var tip := p + along * reach * 0.65 + out * l * 0.07
		tip.y = maxf(tip.y, l * 0.04)
		var w := l * 0.016
		_tube(tris, [foot, foot.lerp(tip, 0.5), tip], [w * 1.2, w, w * 1.15], BONE)
		var cross := (tip - foot).cross(out).normalized() * w * 1.1
		_ball(tris, tip + cross, w * 1.5, BONE)
		_ball(tris, tip - cross, w * 1.1, BONE_OLD)

	# A few loose ribs caught in the flank, each at its own angle.
	for i in 4:
		var u: float = [-0.3, -0.12, 0.08, 0.2][i]
		var start := rng.randf_range(0.3, 0.9)
		var drift := rng.randf_range(-0.22, 0.22)
		var path: Array = []
		var radii: Array = []
		for k in 5:
			var th := start + k * 0.24
			var p := _surface(noise, l, fat, u + k * drift * 0.5, th)
			var out := Vector3(0.0, cos(th), sin(th))
			path.append(p + out * l * (0.015 + 0.05 * sin(PI * k / 4.6)))
			radii.append(l * 0.009 * (1.0 - 0.14 * k))
		_tube(tris, path, radii, BONE.lerp(BONE_OLD, rng.randf()))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lowest := INF
	for v in tris:
		lowest = minf(lowest, v[0].y)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0] - Vector3(0.0, lowest, 0.0))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Pellet"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.92
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _surface(noise: FastNoiseLite, l: float, fat: float, u: float, th: float) -> Vector3:
	var wide := fat * pow(maxf(1.0 - u * u, 0.0), 0.42) * (1.0 + 0.1 * u)
	var dir := Vector3(0.0, cos(th), sin(th))
	var p := Vector3(u * l * 0.5, fat * 0.92, 0.0) + dir * wide
	wide *= 1.0 + noise.get_noise_3dv(p) * 0.45
	p = Vector3(u * l * 0.5, fat * 0.92, 0.0) + dir * wide
	p.y = maxf(p.y, 0.0)
	return p


static func _skull(tris: Array, at: Vector3, face: Basis, l: float) -> void:
	var x := face.x
	var y := face.y
	var z := face.z
	# Braincase, then the muzzle narrowing forwards.
	_blob(tris, at, face, Vector3(0.12, 0.095, 0.11) * l, BONE, 10, 7)
	var nose := at + x * l * 0.25 - y * l * 0.025
	_tube(
		tris, [at + x * l * 0.07, at + x * l * 0.16, nose], [l * 0.07, l * 0.045, l * 0.026], BONE
	)
	for s: float in [-1.0, 1.0]:
		var eye := at + (x * 0.075 + y * 0.022 + z * s * 0.082) * l
		_blob(tris, eye, face, Vector3(0.036, 0.036, 0.024) * l, SOCKET, 8, 5)
		var fang := nose + z * s * l * 0.014
		_tube(tris, [fang, fang + (x * 0.02 - y * 0.045) * l], [l * 0.012, l * 0.002], TOOTH)
		# Jaw dropped open below, with its teeth.
		var back := at + (-x * 0.02 - y * 0.075 + z * s * 0.065) * l
		var bend := at + (x * 0.08 - y * 0.145 + z * s * 0.05) * l
		var chin := at + (x * 0.23 - y * 0.12 + z * s * 0.015) * l
		_tube(tris, [back, bend, chin], [l * 0.022, l * 0.017, l * 0.01], BONE_OLD.lerp(BONE, 0.6))
		_tube(tris, [back, back + (y * 0.06 - x * 0.02) * l], [l * 0.018, l * 0.006], BONE)
		for k in 4:
			var foot := bend.lerp(chin, 0.12 + 0.2 * k) + y * l * 0.008
			_tube(tris, [foot, foot + y * l * 0.035], [l * 0.008, l * 0.001], BONE)
			var top := (
				at + x * l * (0.11 + 0.035 * k) + z * s * l * (0.05 - 0.008 * k) - y * l * 0.035
			)
			_tube(tris, [top, top - y * l * 0.033], [l * 0.008, l * 0.001], BONE)


static func _ball(tris: Array, at: Vector3, radius: float, colour: Color) -> void:
	_blob(tris, at, Basis.IDENTITY, Vector3.ONE * radius, colour, 6, 4)


static func _blob(
	tris: Array, at: Vector3, turn: Basis, radii: Vector3, colour: Color, segs: int, rings: int
) -> void:
	var rows: Array = []
	var cols: Array = []
	var centres: Array = []
	for i in rings + 1:
		var phi := PI * i / rings
		var row: Array = []
		var crow: Array = []
		for j in segs + 1:
			var th := TAU * (j % segs) / segs
			var d := Vector3(cos(phi), sin(phi) * cos(th), sin(phi) * sin(th))
			row.append(at + turn * (d * radii))
			crow.append(colour)
		rows.append(row)
		cols.append(crow)
		centres.append(at)
	_grid(tris, rows, cols, centres)


static func _tube(tris: Array, path: Array, radii: Array, colour: Color) -> void:
	var rows: Array = []
	var cols: Array = []
	for k in path.size():
		var t: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var right := t.cross(Vector3(0.31, 0.9, 0.29)).normalized()
		var up := right.cross(t)
		var row: Array = []
		var crow: Array = []
		for m in 5:
			var a := TAU * (m % 4) / 4.0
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
	if cross.length_squared() < 1e-20:
		return
	var order := [0, 1, 2]
	if cross.dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], c[i]])
