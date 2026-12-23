extends RefCounted
## Weathered brick at real size (22 x 10.5 x 6.5 cm), sometimes with a broken
## half beside it: rounded chipped arrises, one corner knocked off, pitted
## faces, three perforations in the bed face, leftover pale mortar. Flat shaded.

const HALF := Vector3(0.11, 0.0325, 0.0525)
const CLAY := Color(0.55, 0.23, 0.13)
const CORE := Color(0.64, 0.30, 0.17)
const PIT := Color(0.36, 0.15, 0.09)
const MORTAR := Color(0.56, 0.54, 0.49)
const HOLE := 0.017


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "BriqueErodee"
	var noise := FastNoiseLite.new()
	noise.seed = rng_seed
	noise.frequency = 45.0
	var tris: Array = []

	var whole: Array = []
	var cuts: Array = []
	_cut(cuts, HALF, Vector3(1.0, 0.9, 0.8), rng.randf_range(0.72, 0.8))
	_cut(cuts, HALF, Vector3(-1.0, 0.7, 0.9), rng.randf_range(0.9, 0.93))
	_cut(cuts, HALF, Vector3(-0.9, 0.9, -1.0), rng.randf_range(0.9, 0.94))
	_brick(whole, rng, noise, HALF, cuts, [-0.06, 0.0, 0.06])
	_place(tris, whole, Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), Vector3.ZERO)

	if rng_seed % 3 != 0:
		var half := Vector3(0.058, HALF.y, HALF.z)
		var snap: Array = []
		var broken: Array = []
		_cut(broken, half, Vector3(-1.0, 0.35, 0.45), 0.62)
		_cut(broken, half, Vector3(1.0, 0.9, 0.8), 0.82)
		_brick(snap, rng, noise, half, broken, [0.012])
		var turn := Basis(Vector3.UP, rng.randf_range(0.5, 1.0))
		_place(tris, snap, turn, Vector3(0.11, 0.0, 0.13))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Brick"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _place(tris: Array, piece: Array, turn: Basis, at: Vector3) -> void:
	var lowest := INF
	for v in piece:
		lowest = minf(lowest, (turn * v[0]).y)
	for v in piece:
		tris.append([turn * v[0] + at - Vector3(0.0, lowest, 0.0), v[1]])


static func _cut(cuts: Array, half: Vector3, dir: Vector3, reach: float) -> void:
	var n := dir.normalized()
	cuts.append([n, n.abs().dot(half) * reach])


## Maps a point of the sharp box onto the worn brick: [position, kind]. Kind is
## 0 clay, 1 broken, 2 pit, 3 mortar.
static func _wear(noise: FastNoiseLite, p: Vector3, half: Vector3, cuts: Array) -> Array:
	var round_r := 0.008 + 0.006 * noise.get_noise_3dv(p * 0.7)
	var inner := half - Vector3.ONE * round_r
	var core := p.clamp(-inner, inner)
	var out := (p - core).normalized() if p != core else Vector3.UP
	var q := core + out * minf(p.distance_to(core), round_r)
	var kind := 0
	var rough := noise.get_noise_3dv(q * 2.3 + Vector3(3.0, 0.0, 0.0))
	q -= out * (0.0018 * noise.get_noise_3dv(q) + 0.001)
	if rough < -0.42:
		q -= out * 0.0035
		kind = 2
	# Mortar clinging to the front face and to one end.
	var lump := noise.get_noise_3dv(q * 0.55 + Vector3(0.0, 7.0, 0.0))
	var front := out.z > 0.7 and q.x + lump * 0.12 > half.x * 0.5 and q.y + lump * 0.06 < 0.012
	var cap := out.x < -0.7 and q.y + lump * 0.06 < -0.004
	if front or cap:
		q += out * (0.003 + 0.002 * noise.get_noise_3dv(q * 3.0))
		kind = 3
	for cut in cuts:
		var n: Vector3 = cut[0]
		var over: float = q.dot(n) - cut[1]
		if over > 0.0:
			q -= n * over
			q += n * noise.get_noise_3dv(q * 2.0) * 0.008
			kind = 1
	return [q, kind]


static func _shade(
	rng: RandomNumberGenerator, noise: FastNoiseLite, kind: int, p: Vector3
) -> Color:
	var c: Color = [CLAY, CORE, PIT, MORTAR][kind]
	var blotch := noise.get_noise_3dv(p * 0.6 + Vector3(11.0, 0.0, 0.0))
	c = c.darkened(clampf(blotch * 0.45, 0.0, 0.18)).lightened(clampf(-blotch * 0.3, 0.0, 0.1))
	return c.darkened(rng.randf_range(0.0, 0.05))


static func _brick(
	tris: Array,
	rng: RandomNumberGenerator,
	noise: FastNoiseLite,
	half: Vector3,
	cuts: Array,
	holes: Array
) -> void:
	var cells := Vector3i(maxi(int(half.x * 2.0 / 0.0135), 6), 6, 8)
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			if axis == 1 and side > 0.0:
				continue
			var a1 := (axis + 1) % 3
			var a2 := (axis + 2) % 3
			var n1: int = cells[a1]
			var n2: int = cells[a2]
			var grid: Array = []
			for i in n1 + 1:
				for j in n2 + 1:
					var p := Vector3.ZERO
					p[axis] = side * half[axis]
					p[a1] = (2.0 * i / n1 - 1.0) * half[a1]
					p[a2] = (2.0 * j / n2 - 1.0) * half[a2]
					grid.append(_wear(noise, p, half, cuts))
			var normal := Vector3.ZERO
			normal[axis] = side
			for i in n1:
				for j in n2:
					var a := i * (n2 + 1) + j
					var b := a + n2 + 1
					for t in [[a, b, b + 1], [a, b + 1, a + 1]]:
						var p := [grid[t[0]][0], grid[t[1]][0], grid[t[2]][0]]
						var kind: int = [grid[t[0]][1], grid[t[1]][1], grid[t[2]][1]].max()
						var away: Vector3 = (p[0] + p[1] + p[2]) / 3.0 / half / half
						if kind != 1:
							away = normal
						_tri(tris, p, _shade(rng, noise, kind, p[0]), away)
	_top(tris, rng, noise, half, cuts, holes, cells)


## The upper bed face, pierced: a triangulation that leaves the round holes open.
static func _top(
	tris: Array,
	rng: RandomNumberGenerator,
	noise: FastNoiseLite,
	half: Vector3,
	cuts: Array,
	holes: Array,
	cells: Vector3i
) -> void:
	var flat := PackedVector2Array()
	for i in cells.x + 1:
		for j in cells.z + 1:
			var at := Vector2(
				(2.0 * i / cells.x - 1.0) * half.x, (2.0 * j / cells.z - 1.0) * half.z
			)
			var free := true
			for h: float in holes:
				if at.distance_to(Vector2(h, 0.0)) < HOLE + 0.006:
					free = false
			if free:
				flat.append(at)
	for h: float in holes:
		for m in 12:
			flat.append(Vector2(h, 0.0) + Vector2.from_angle(TAU * m / 12.0) * HOLE)
	var found := Geometry2D.triangulate_delaunay(flat)
	for k in range(0, found.size(), 3):
		var mid := (flat[found[k]] + flat[found[k + 1]] + flat[found[k + 2]]) / 3.0
		var open := false
		for h: float in holes:
			if mid.distance_to(Vector2(h, 0.0)) < HOLE:
				open = true
		if open:
			continue
		var p: Array = []
		var kind := 0
		for m in 3:
			var at := flat[found[k + m]]
			var worn := _wear(noise, Vector3(at.x, half.y, at.y), half, cuts)
			p.append(worn[0])
			kind = maxi(kind, worn[1])
		_tri(tris, p, _shade(rng, noise, kind, p[0]), Vector3.UP)
	var deep := Vector3(0.0, -0.035, 0.0)
	for h: float in holes:
		var centre := Vector3(h, half.y, 0.0)
		for m in 12:
			var a: Vector3 = _wear(noise, _ring(h, half.y, m), half, cuts)[0]
			var b: Vector3 = _wear(noise, _ring(h, half.y, m + 1), half, cuts)[0]
			var inward := centre - (a + b) * 0.5
			inward.y = 0.0
			var wall := PIT.darkened(0.25)
			_tri(tris, [a, b, b + deep], wall, inward)
			_tri(tris, [a, b + deep, a + deep], wall, inward)
			_tri(tris, [centre + deep, a + deep, b + deep], PIT.darkened(0.7), Vector3.UP)


static func _ring(h: float, y: float, m: int) -> Vector3:
	var at := Vector2(h, 0.0) + Vector2.from_angle(TAU * (m % 12) / 12.0) * HOLE
	return Vector3(at.x, y, at.y)


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, colour: Color, want: Vector3) -> void:
	var cross: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if cross.length_squared() < 1e-18:
		return
	var order := [0, 1, 2]
	if cross.dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], colour])
