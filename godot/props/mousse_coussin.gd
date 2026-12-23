extends RefCounted
## Cushion moss tuft, 10 to 30 cm: a low lumpy dome made of several fused pads,
## velvety with tight bumps and tiny shoots, brown at the foot, yellow green on
## the crests, with a few stalked spore capsules standing above it.

const ANGLES := 32
const RINGS := 11
const BROWN := Color(0.20, 0.13, 0.06)
const DEEP := Color(0.09, 0.22, 0.05)
const GREEN := Color(0.20, 0.37, 0.07)
const TIP := Color(0.48, 0.56, 0.12)
const STALK := Color(0.50, 0.24, 0.10)
const CAPSULE := Color(0.66, 0.42, 0.14)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "MousseCoussin"
	var size := rng.randf_range(0.065, 0.12)

	# Pads: [centre on the ground, radius, height]. One big, the others around it.
	var pads: Array = [[Vector2.ZERO, size * 0.66, size * 0.46]]
	var count := rng.randi_range(5, 7)
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.35, 0.35)
		var at := Vector2(cos(a), sin(a)) * size * rng.randf_range(0.5, 0.82)
		var r := size * rng.randf_range(0.28, 0.46)
		pads.append([at, r, r * rng.randf_range(0.6, 0.85)])

	var cells := FastNoiseLite.new()
	cells.seed = rng_seed
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.frequency = 8.5 / size

	var reach: Array = []
	for j in ANGLES:
		var d := Vector2.from_angle(TAU * j / ANGLES)
		var r := size * 0.3
		while _height(pads, d * (r + size * 0.012)) > 0.0:
			r += size * 0.012
		reach.append(r + size * 0.012)

	var tris: Array = []
	var pts: Array = []
	var cols: Array = []
	for k in RINGS + 1:
		var row: Array = []
		var crow: Array = []
		var t := sin(float(k) / RINGS * PI * 0.5)
		for j in ANGLES + 1:
			var at: Vector2 = (
				Vector2.from_angle(TAU * j / ANGLES)
				* reach[j % ANGLES]
				* lerpf(float(k) / RINGS, t, 0.5)
			)
			var s := _surface(pads, cells, at, size)
			row.append(s[0])
			crow.append(s[1])
		pts.append(row)
		cols.append(crow)
	for k in RINGS:
		for j in ANGLES:
			var a := [pts[k][j], pts[k][j + 1], pts[k + 1][j + 1]]
			var b := [pts[k][j], pts[k + 1][j + 1], pts[k + 1][j]]
			_tri(tris, a, [cols[k][j], cols[k][j + 1], cols[k + 1][j + 1]], Vector3.UP)
			_tri(tris, b, [cols[k][j], cols[k + 1][j + 1], cols[k + 1][j]], Vector3.UP)

	# Hundreds of small pointed shoots hug the pads: the velvet grain.
	var spots: Array = []
	for i in 640:
		var at := Vector2.from_angle(i * 2.39996) * sqrt((i + 0.5) / 640.0) * size * 1.3
		at += Vector2(rng.randf() - 0.5, rng.randf() - 0.5) * size * 0.04
		if _height(pads, at) > 0.0:
			spots.append(at)
	while spots.size() > 385:
		spots.remove_at(rng.randi_range(0, spots.size() - 1))
	for at: Vector2 in spots:
		var s := _surface(pads, cells, at, size)
		var p: Vector3 = s[0]
		var e := size * 0.03
		var dx := _height(pads, at + Vector2(e, 0.0)) - _height(pads, at - Vector2(e, 0.0))
		var dz := _height(pads, at + Vector2(0.0, e)) - _height(pads, at - Vector2(0.0, e))
		var n := Vector3(-dx, 2.0 * e, -dz).normalized()
		var right := n.cross(Vector3(0.0, 0.0, 1.0)).normalized()
		var up := right.cross(n)
		var w := size * rng.randf_range(0.075, 0.098)
		var c: Color = s[1]
		c = c.darkened(rng.randf_range(0.0, 0.25))
		var level := clampf(p.y / (size * 0.46), 0.0, 1.0)
		var crest := c.lerp(TIP, rng.randf_range(0.2, 0.9) * smoothstep(0.15, 0.8, level))
		var apex := p + n * w * rng.randf_range(0.42, 0.66)
		var turn := rng.randf() * TAU
		var rim: Array = []
		for m in 5:
			var a := turn + TAU * m / 5.0
			var q := p + (right * cos(a) + up * sin(a)) * w - n * w * 0.25
			q.y = maxf(q.y, 0.0)
			rim.append(q)
		for m in 5:
			var a: Vector3 = rim[m]
			var b: Vector3 = rim[(m + 1) % 5]
			_tri(
				tris,
				[a, b, apex],
				[c.darkened(0.1), c.darkened(0.1), crest],
				(a + b) * 0.5 - p + n * w
			)

	# Sporophytes, gathered on one side.
	var side := rng.randf() * TAU
	for i in rng.randi_range(9, 14):
		var at := (
			Vector2.from_angle(side + rng.randf_range(-1.3, 1.3))
			* rng.randf_range(0.05, 0.7)
			* size
		)
		var foot: Vector3 = _surface(pads, cells, at, size)[0]
		var lean := Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-0.3, 0.3))
		var h := size * rng.randf_range(0.34, 0.56)
		var mid := foot + lean.normalized() * h * 0.6
		var nod := Vector3(rng.randf_range(-1.0, 1.0), 0.5, rng.randf_range(-1.0, 1.0)).normalized()
		var neck := mid + lean.normalized() * h * 0.4
		_tube(tris, [foot, mid, neck], [size * 0.009, size * 0.007, size * 0.006], STALK)
		var path := [neck, neck + nod * size * 0.04, neck + nod * size * 0.11]
		_tube(tris, path, [size * 0.008, size * 0.024, size * 0.005], CAPSULE)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Tuft"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.15
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _height(pads: Array, at: Vector2) -> float:
	var h := 0.0
	for pad in pads:
		var d: float = at.distance_to(pad[0]) / pad[1]
		if d < 1.0:
			h = maxf(h, pad[2] * pow(1.0 - d * d, 0.55))
	return h


## Returns [position, colour] of the velvet surface above a ground point.
static func _surface(pads: Array, cells: FastNoiseLite, at: Vector2, size: float) -> Array:
	var h := _height(pads, at)
	# Cellular noise is lowest at a cell centre: turn it into a round bump.
	var bump := clampf(-cells.get_noise_2d(at.x, at.y) * 1.4 - 0.1, 0.0, 1.0)
	var grow := clampf(h / (size * 0.14), 0.0, 1.0)
	var y := h + bump * size * 0.085 * grow
	var level := clampf(h / (size * 0.44), 0.0, 1.0)
	var c := BROWN.lerp(DEEP, smoothstep(0.08, 0.38, level))
	c = c.lerp(GREEN, bump * grow)
	c = c.lerp(TIP, clampf(bump * 1.5 - 0.6, 0.0, 1.0) * smoothstep(0.35, 0.9, level))
	return [Vector3(at.x, y, at.y), c]


static func _tube(tris: Array, path: Array, radii: Array, colour: Color) -> void:
	var rows: Array = []
	for k in path.size():
		var t: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var right := t.cross(Vector3(0.31, 0.1, 0.94)).normalized()
		var up := right.cross(t)
		var row: Array = []
		for m in 3:
			var a := TAU * m / 3.0
			row.append(path[k] + (right * cos(a) + up * sin(a)) * radii[k])
		rows.append(row)
	for k in path.size() - 1:
		var mid: Vector3 = (path[k] + path[k + 1]) * 0.5
		for m in 3:
			var a: Vector3 = rows[k][m]
			var b: Vector3 = rows[k][(m + 1) % 3]
			var c: Vector3 = rows[k + 1][(m + 1) % 3]
			var d: Vector3 = rows[k + 1][m]
			_tri(tris, [a, b, c], [colour, colour, colour], (a + b + c) / 3.0 - mid)
			_tri(tris, [a, c, d], [colour, colour, colour], (a + c + d) / 3.0 - mid)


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
