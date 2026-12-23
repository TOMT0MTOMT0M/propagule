extends RefCounted
## Broken glass washed ashore: thin angular shards with clean straight or
## scooped breaks, some still curved like the bottle they came from, and one
## bottle neck with its lip. Bright broken edges, clear coloured faces.

const GREEN := Color(0.05, 0.52, 0.24)
const BROWN := Color(0.50, 0.20, 0.0)
const FROST := Color(0.82, 0.93, 0.90)
const BLUE := Color(0.38, 0.70, 0.92)
const TINTS := [GREEN, BROWN, FROST, BLUE, GREEN, BROWN, GREEN]
const CUTS := 3  # samples along each broken edge
const RINGS := 3


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "VerrePoli"

	var faces: Array = []
	var edges: Array = []
	var count := rng.randi_range(5, 7)
	var start := rng.randf() * TAU
	for i in count:
		var ang := start + TAU * i / count + rng.randf_range(-0.15, 0.15)
		var at := Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(0.064, 0.078)
		var size := rng.randf_range(0.019, 0.031)
		var bend := rng.randf_range(10.0, 17.0) if i % 3 == 0 else 0.0
		_shard(rng, faces, edges, at, size, bend, TINTS[i % TINTS.size()])
	_neck(rng, faces, edges, GREEN if rng.randf() < 0.5 else BROWN)

	var mesh := ArrayMesh.new()
	for part in [[faces, 0.56], [edges, 0.88]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		for v in part[0]:
			var colour: Color = v[1]
			colour.a = part[1]
			st.set_color(colour)
			st.add_vertex(v[0])
		st.generate_normals()
		st.commit(mesh)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.04
		mat.metallic_specular = 0.9
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Shards"
	mi.mesh = mesh
	root.add_child(mi)
	return root


static func _shard(
	rng: RandomNumberGenerator,
	faces: Array,
	edges: Array,
	at: Vector3,
	size: float,
	bend: float,
	tint: Color
) -> void:
	# Three to five corners, one of them drawn out into a sharp point.
	var corners := rng.randi_range(3, 5)
	var poly: Array = []
	var point := rng.randi_range(0, corners - 1)
	for i in corners:
		var a := TAU * (i + rng.randf_range(-0.22, 0.22)) / corners
		var r := size * rng.randf_range(0.65, 1.0)
		if i == point:
			r = size * 1.55
		poly.append(Vector2(cos(a), sin(a)) * r)
	var rim: Array = []
	for i in corners:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % corners]
		var scoop := rng.randf_range(0.1, 0.22) if rng.randf() < 0.4 else 0.0
		for k in CUTS:
			var t := float(k) / CUTS
			rim.append(a.lerp(b, t) * (1.0 - scoop * sin(t * PI)))

	var thick := rng.randf_range(0.0028, 0.0045)
	var turn := Basis(Vector3.UP, rng.randf() * TAU)
	turn = turn * Basis(Vector3.BACK, rng.randf_range(-0.13, 0.13))
	var low := INF
	var top: Array = []
	for k in RINGS + 1:
		var row: Array = []
		for p in rim:
			var q: Vector2 = p * (float(k) / RINGS)
			var v := turn * Vector3(q.x, bend * q.x * q.x, q.y)
			low = minf(low, v.y)
			row.append(v)
		top.append(row)
	var lift := at + Vector3(0.0, thick - low + 0.0002, 0.0)
	var down := turn * Vector3(0.0, thick, 0.0)
	var up := turn.y
	var n := rim.size()
	for k in RINGS:
		for i in n:
			var j := (i + 1) % n
			var a: Vector3 = top[k][i] + lift
			var b: Vector3 = top[k + 1][i] + lift
			var c: Vector3 = top[k + 1][j] + lift
			var d: Vector3 = top[k][j] + lift
			_tri(faces, [a, b, c], tint, up)
			_tri(faces, [a - down, b - down, c - down], tint, -up)
			if k > 0:
				_tri(faces, [a, c, d], tint, up)
				_tri(faces, [a - down, c - down, d - down], tint, -up)
	for i in n:
		var a: Vector3 = top[RINGS][i] + lift
		var b: Vector3 = top[RINGS][(i + 1) % n] + lift
		var out: Vector3 = a + b - (top[0][0] + lift) * 2.0
		var glint := tint.lightened(0.45)
		_tri(edges, [a, b, b - down], glint, out)
		_tri(edges, [a, b - down, a - down], glint, out)


## The neck of a bottle lying on its side: a lipped tube with a jagged break.
static func _neck(rng: RandomNumberGenerator, faces: Array, edges: Array, tint: Color) -> void:
	var sides := 16
	# [distance along the neck, outer radius]
	var profile := [
		[-0.030, 0.0145],
		[-0.024, 0.0145],
		[-0.022, 0.0115],
		[-0.004, 0.012],
		[0.012, 0.0145],
		[0.024, 0.019]
	]
	var turn := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6))
	var lift := Vector3(0.0, 0.019, 0.0)
	var wall := 0.0028
	var outer: Array = []
	var inner: Array = []
	for k in profile.size():
		var o: Array = []
		var q: Array = []
		for m in sides:
			var a := TAU * m / sides
			var x: float = profile[k][0]
			if k == profile.size() - 1:
				x += rng.randf_range(0.011, 0.022) if m % 3 == 0 else rng.randf_range(-0.006, 0.003)
			var radial := Vector3(0.0, sin(a), cos(a))
			var r: float = profile[k][1]
			var rest := Vector3(0.0, -(0.019 - r) * 0.8, 0.0)
			o.append(turn * (Vector3(x, 0.0, 0.0) + radial * r + rest) + lift)
			q.append(turn * (Vector3(x, 0.0, 0.0) + radial * (r - wall) + rest) + lift)
		outer.append(o)
		inner.append(q)
	var axis := turn.x
	var last := profile.size() - 1
	for m in sides:
		var j := (m + 1) % sides
		var a := TAU * (m + 0.5) / sides
		var out := turn * Vector3(0.0, sin(a), cos(a))
		for k in last:
			var shade := tint.lightened(0.2) if k < 2 else tint
			_tri(faces, [outer[k][m], outer[k + 1][m], outer[k + 1][j]], shade, out)
			_tri(faces, [outer[k][m], outer[k + 1][j], outer[k][j]], shade, out)
			_tri(faces, [inner[k][m], inner[k + 1][m], inner[k + 1][j]], shade, -out)
			_tri(faces, [inner[k][m], inner[k + 1][j], inner[k][j]], shade, -out)
		for end in [[0, -axis], [last, axis]]:
			var k: int = end[0]
			var glint := tint.lightened(0.45)
			_tri(edges, [outer[k][m], outer[k][j], inner[k][j]], glint, end[1])
			_tri(edges, [outer[k][m], inner[k][j], inner[k][m]], glint, end[1])


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, colour: Color, want: Vector3) -> void:
	var order := [0, 1, 2]
	if (p[2] - p[0]).cross(p[1] - p[0]).dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], colour])
