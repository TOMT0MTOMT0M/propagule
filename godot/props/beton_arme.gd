extends RefCounted
## Broken reinforced concrete: a slab piece that keeps its smooth cast faces,
## sheared by a few rough fracture planes full of aggregate, with bent ribbed
## rusty rebar sticking out of the breaks. Flat shaded, so every arris reads.

const GRID := 9
const CAST := Color(0.52, 0.51, 0.49)
const CORE := Color(0.43, 0.39, 0.34)
const STONES := [Color(0.62, 0.54, 0.43), Color(0.28, 0.27, 0.26), Color(0.70, 0.68, 0.63)]
const RUST := Color(0.30, 0.15, 0.08)
const RUST_DARK := Color(0.23, 0.11, 0.07)
const RUST_OCHRE := Color(0.42, 0.28, 0.13)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "BetonArme"

	var half := Vector3(
		rng.randf_range(0.36, 0.44), rng.randf_range(0.13, 0.17), rng.randf_range(0.24, 0.3)
	)
	# Fracture planes: the block keeps what lies under dot(p, n) <= d.
	var cuts: Array = []
	_cut(cuts, half, Vector3(1.0, 0.45, rng.randf_range(-0.45, 0.45)), rng.randf_range(0.7, 0.78))
	_cut(cuts, half, Vector3(-0.8, 0.9, 0.7), rng.randf_range(0.6, 0.72))
	_cut(cuts, half, Vector3(-0.7, -0.1, -1.0), rng.randf_range(0.68, 0.8))
	var tris: Array = []
	_block(tris, rng, half, cuts)
	_rebars(tris, rng, half, cuts)

	var lowest := INF
	for v in tris:
		lowest = minf(lowest, v[0].y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0] - Vector3(0.0, lowest, 0.0))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Block"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	mi.material_override = mat
	root.add_child(mi)
	return root


## `reach` is the fraction of the box's extent along the normal that survives.
static func _cut(cuts: Array, half: Vector3, dir: Vector3, reach: float) -> void:
	var n := dir.normalized()
	cuts.append([n, n.abs().dot(half) * reach])


static func _block(tris: Array, rng: RandomNumberGenerator, half: Vector3, cuts: Array) -> void:
	var moved := {}
	for axis in 3:
		for side in [-1.0, 1.0]:
			var pts: Array = []
			var rough: Array = []
			for i in GRID + 1:
				for j in GRID + 1:
					var c := Vector3.ZERO
					c[axis] = side
					c[(axis + 1) % 3] = 2.0 * i / GRID - 1.0
					c[(axis + 2) % 3] = 2.0 * j / GRID - 1.0
					var key := Vector3i((c * GRID).round())
					if not moved.has(key):
						moved[key] = _shear(rng, c * half, cuts)
					pts.append(moved[key][0])
					rough.append(moved[key][1])
			for i in GRID:
				for j in GRID:
					var a := i * (GRID + 1) + j
					var b := a + GRID + 1
					for t in [[a, b, b + 1], [a, b + 1, a + 1]]:
						var hits := 0
						for v in t:
							if rough[v] >= 0:
								hits += 1
						var colour := CAST.darkened(rng.randf_range(0.0, 0.04))
						if hits >= 2:
							colour = CORE.darkened(rng.randf_range(0.0, 0.3))
							if rng.randf() < 0.18:
								colour = STONES[rng.randi() % STONES.size()]
						var mid: Vector3 = (pts[t[0]] + pts[t[1]] + pts[t[2]]) / 3.0
						_tri(tris, [pts[t[0]], pts[t[1]], pts[t[2]]], colour, mid / half / half)


## Projects a point beyond a fracture plane back onto it and roughens it there.
## Returns [position, index of the plane or -1].
static func _shear(rng: RandomNumberGenerator, p: Vector3, cuts: Array) -> Array:
	var hit := -1
	for k in cuts.size():
		var n: Vector3 = cuts[k][0]
		var over: float = p.dot(n) - cuts[k][1]
		if over > -0.004:
			p -= n * over
			hit = k
	if hit >= 0:
		var n: Vector3 = cuts[hit][0]
		p += n * rng.randf_range(-0.035, 0.012)
		p += Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * 0.018
	return [p, hit]


static func _rebars(tris: Array, rng: RandomNumberGenerator, half: Vector3, cuts: Array) -> void:
	var main: Vector3 = cuts[0][0]
	var starts: Array = []
	for k in 3:
		var z := half.z * (k - 1) * 0.62
		var y := half.y * rng.randf_range(-0.25, 0.3)
		var x: float = (cuts[0][1] - main.y * y - main.z * z) / main.x
		starts.append([Vector3(minf(x, half.x) - 0.06, y, z), Vector3.RIGHT])
	# One more rod torn out of the second break.
	var n: Vector3 = cuts[1][0]
	starts.append([n * (cuts[1][1] - 0.05), Vector3(-0.6, 0.8, 0.2).normalized()])
	for s in starts:
		var p: Vector3 = s[0]
		var dir: Vector3 = s[1]
		var bend := Vector3(rng.randf_range(-0.2, 0.3), rng.randf_range(-0.3, 0.6), 0.0)
		bend.z = rng.randf_range(-0.5, 0.5)
		var path: Array = [p]
		var step := rng.randf_range(0.028, 0.038)
		for i in 11:
			if i > 3:
				dir = (dir + bend * 0.25).normalized()
			p += dir * step
			path.append(p)
		_rod(tris, path, 0.012)


static func _rod(tris: Array, path: Array, radius: float) -> void:
	var sides := 6
	var rings: Array = []
	for k in path.size():
		var t: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var right := t.cross(Vector3(0.1, 0.2, 1.0)).normalized()
		var up := right.cross(t)
		var r := radius * (1.22 if k % 2 == 0 else 0.88)
		var ring: Array = []
		for m in sides:
			var a := TAU * m / sides
			ring.append(path[k] + (right * cos(a) + up * sin(a)) * r)
		rings.append(ring)
	for k in path.size() - 1:
		var colour := RUST.lerp(RUST_DARK, 0.5 + 0.5 * sin(k * 2.1))
		if k % 4 == 1:
			colour = colour.lerp(RUST_OCHRE, 0.55)
		for m in sides:
			var m2 := (m + 1) % sides
			var out: Vector3 = rings[k][m] + rings[k][m2] - path[k] * 2.0
			_tri(tris, [rings[k][m], rings[k][m2], rings[k + 1][m2]], colour, out)
			_tri(tris, [rings[k][m], rings[k + 1][m2], rings[k + 1][m]], colour, out)
	var last := path.size() - 1
	for m in range(1, sides - 1):
		var cap := [rings[last][0], rings[last][m], rings[last][m + 1]]
		_tri(tris, cap, RUST, path[last] - path[last - 1])


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, colour: Color, want: Vector3) -> void:
	var order := [0, 1, 2]
	if (p[2] - p[0]).cross(p[1] - p[0]).dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], colour])
