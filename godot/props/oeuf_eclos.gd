extends RefCounted
## Hatched egg, 5 to 9 cm: an open thin shell with a jagged toothed break, its
## hollow pale inside showing, the lifted cap lying upside down beside it and a
## few chips. Cream with brown speckles, or pale blue green.

const SEGS := 30


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "OeufEclos"
	var h := rng.randf_range(0.055, 0.085)
	var r := h * rng.randf_range(0.36, 0.4)
	var tint := Color(0.80, 0.71, 0.53)
	if rng.randf() < 0.4:
		tint = Color(0.53, 0.70, 0.65)

	# Break line: polar angle from the bottom, one value per meridian.
	var cut: Array = []
	var low := rng.randf_range(-0.4, 0.4) + PI * 0.5
	var base := rng.randf_range(1.8, 1.95)
	var up := 1.0
	for j in SEGS:
		# Uneven teeth: mostly alternating, sometimes a wide flat stretch.
		if rng.randf() < 0.7:
			up = -up
		var tooth := rng.randf_range(0.02, 0.22) * up
		cut.append(base + tooth - 0.3 * cos(TAU * j / SEGS - low))
	cut.append(cut[0])

	var tris: Array = []
	var cup: Array = []
	_shell(cup, rng, r, h, tint, cut, 0.0, 12)
	var tilt := Basis(Vector3.RIGHT, rng.randf_range(0.12, 0.24))
	_place(tris, cup, tilt, Vector3(-r * 0.5, 0.0, 0.0))

	var cap: Array = []
	_shell(cap, rng, r, h, tint, cut, PI, 6)
	# Upside down and tipped, so its hollow faces up and forward.
	var over := Basis(Vector3.UP, rng.randf_range(-0.3, 0.3))
	over = over * Basis(Vector3.RIGHT, rng.randf_range(0.35, 0.6)) * Basis(Vector3.BACK, PI)
	_place(tris, cap, over, Vector3(r * 2.0, 0.0, r * 0.4))

	for i in rng.randi_range(3, 4):
		var chip: Array = []
		_chip(chip, rng, r, tint)
		var a := rng.randf_range(-0.3, PI + 0.3)
		var at := Vector3(cos(a) * r * 2.1 - r * 0.1, 0.0, sin(a) * r * 1.6 + r * 0.3)
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		if i % 2 == 0:
			turn = turn * Basis(Vector3.RIGHT, PI + rng.randf_range(-0.2, 0.2))
		_place(tris, chip, turn, at)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Shell"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.6
	mi.material_override = mat
	root.add_child(mi)
	return root


## Turns a piece, rests it on the ground at `at` and appends it.
static func _place(tris: Array, piece: Array, turn: Basis, at: Vector3) -> void:
	var lowest := INF
	for v in piece:
		lowest = minf(lowest, (turn * v[0]).y)
	for v in piece:
		tris.append([turn * v[0] + at - Vector3(0.0, lowest, 0.0), v[1]])


static func _egg(r: float, h: float, phi: float, th: float) -> Vector3:
	var v := -cos(phi)
	var wide := r * sin(phi) * (1.0 - 0.1 * v)
	return Vector3(cos(th) * wide, v * h * 0.5, sin(th) * wide)


## One open part of the shell, from the pole `from` (0 bottom, PI top) to the break.
static func _shell(
	tris: Array,
	rng: RandomNumberGenerator,
	r: float,
	h: float,
	tint: Color,
	cut: Array,
	from: float,
	rings: int
) -> void:
	var thick := h * 0.022
	var outer: Array = []
	var inner: Array = []
	for k in rings + 1:
		var orow: Array = []
		var irow: Array = []
		for j in SEGS + 1:
			var t := float(k) / rings
			var edge: float = cut[j]
			# The outer rows follow the teeth, the ones near the pole stay level.
			var phi := lerpf(from, edge, t)
			var p := _egg(r, h, phi, TAU * j / SEGS)
			orow.append(p)
			irow.append(p * (1.0 - thick / r))
		outer.append(orow)
		inner.append(irow)
	var middle := Vector3.ZERO
	for k in rings:
		for j in SEGS:
			for t in [[[k, j], [k, j + 1], [k + 1, j + 1]], [[k, j], [k + 1, j + 1], [k + 1, j]]]:
				var o: Array = []
				var i: Array = []
				for v in t:
					o.append(outer[v[0]][v[1]])
					i.append(inner[v[0]][v[1]])
				var c := tint.darkened(rng.randf_range(0.0, 0.05))
				var mid: Vector3 = (o[0] + o[1] + o[2]) / 3.0
				_tri(tris, o, c, mid - middle)
				var pale := tint.lerp(Color(0.95, 0.92, 0.86), 0.7)
				_tri(tris, i, pale.darkened(0.22 * (1.0 - float(k) / rings)), middle - mid)
	# Brown speckles lying just above the outer face.
	for n in rings * 7:
		var j := rng.randi_range(0, SEGS - 1)
		var limit: float = minf(cut[j], cut[j + 1]) if from == 0.0 else maxf(cut[j], cut[j + 1])
		var phi := lerpf(from, limit, rng.randf_range(0.25, 0.9))
		var th := TAU * (j + rng.randf()) / SEGS
		var p := _egg(r, h, phi, th)
		var out := p.normalized()
		var side := out.cross(Vector3.UP).normalized()
		var rise := side.cross(out)
		var size := r * rng.randf_range(0.025, 0.085)
		var spot := tint.lerp(Color(0.28, 0.17, 0.09), rng.randf_range(0.55, 0.95))
		var rim: Array = []
		for m in 5:
			var a := TAU * m / 5.0
			var q := p + (side * cos(a) + rise * sin(a)) * size * rng.randf_range(0.6, 1.3)
			rim.append(q + out * r * 0.02)
		for m in 5:
			_tri(tris, [p + out * r * 0.022, rim[m], rim[(m + 1) % 5]], spot, out)
	# The white broken edge of the wall.
	var lip := Color(0.97, 0.95, 0.88)
	var dir := Vector3.UP if from == 0.0 else Vector3.DOWN
	for j in SEGS:
		var a: Vector3 = outer[rings][j]
		var b: Vector3 = outer[rings][j + 1]
		var c: Vector3 = inner[rings][j + 1]
		var d: Vector3 = inner[rings][j]
		_tri(tris, [a, b, c], lip, dir)
		_tri(tris, [a, c, d], lip, dir)


## A small curved sliver of shell, pale underneath.
static func _chip(tris: Array, rng: RandomNumberGenerator, r: float, tint: Color) -> void:
	var size := r * rng.randf_range(0.26, 0.42)
	var rim: Array = []
	var count := rng.randi_range(4, 6)
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.3, 0.3)
		var p := Vector3(cos(a), 0.0, sin(a) * 0.75) * size * rng.randf_range(0.6, 1.3)
		p.y = -p.length_squared() / (2.0 * r)
		rim.append(p)
	var down := Vector3(0.0, -r * 0.05, 0.0)
	for i in count:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % count]
		_tri(tris, [Vector3.ZERO, a, b], tint, Vector3.UP)
		_tri(tris, [down, a + down, b + down], tint.lightened(0.5), Vector3.DOWN)
		var out := a + b
		out.y = 0.0
		_tri(tris, [a, b, b + down], Color(0.97, 0.95, 0.88), out)
		_tri(tris, [a, b + down, a + down], Color(0.97, 0.95, 0.88), out)


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, c: Color, want: Vector3) -> void:
	var cross: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if cross.length_squared() < 1e-18:
		return
	var order := [0, 1, 2]
	if cross.dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], c])
