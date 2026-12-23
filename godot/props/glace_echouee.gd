extends RefCounted
## Stranded ice: one broken block and two small pieces knocked off it. Each is
## an irregular faceted polyhedron (convex hull of jittered points) with flat
## translucent faces, rime on top and a jagged bluer heart seen through them.

const PALE := Color(0.70, 0.84, 0.92)
const BLUE := Color(0.34, 0.62, 0.82)
const HEART := Color(0.07, 0.33, 0.58)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "GlaceEchouee"

	var shell: Array = []
	var core: Array = []
	var half := Vector3(
		rng.randf_range(0.27, 0.36), rng.randf_range(0.2, 0.27), rng.randf_range(0.2, 0.27)
	)
	_chunk(rng, shell, core, half, Vector3.ZERO, 0.0)
	var side := rng.randf_range(0.0, TAU)
	for k in 2:
		var a := side + k * rng.randf_range(0.9, 1.6)
		var small := half * rng.randf_range(0.2, 0.3)
		var at := Vector3(cos(a) * (half.x + 0.11), 0.0, sin(a) * (half.z + 0.11))
		_chunk(rng, shell, core, small, at, rng.randf() * TAU)

	var ice := StandardMaterial3D.new()
	ice.vertex_color_use_as_albedo = true
	ice.vertex_color_is_srgb = true
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.roughness = 0.07
	ice.metallic_specular = 0.9
	ice.rim_enabled = true
	ice.rim = 0.15
	var heart := StandardMaterial3D.new()
	heart.vertex_color_use_as_albedo = true
	heart.vertex_color_is_srgb = true
	heart.roughness = 0.2
	heart.emission_enabled = true
	heart.emission = Color(0.05, 0.16, 0.26)
	_mesh(root, "Heart", core, heart)
	_mesh(root, "Ice", shell, ice)
	return root


static func _mesh(root: Node3D, label: String, tris: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)


static func _chunk(
	rng: RandomNumberGenerator, shell: Array, core: Array, half: Vector3, at: Vector3, yaw: float
) -> void:
	var pts: Array = []
	# Eight badly squared corners, then a few knocks on the faces.
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var p := Vector3(x, y, z)
				p.x *= rng.randf_range(0.6, 1.1)
				p.z *= rng.randf_range(0.6, 1.1)
				p.y *= rng.randf_range(0.4, 1.15) if y > 0.0 else rng.randf_range(0.88, 0.94)
				pts.append(p * half)
	for axis in 3:
		for s in [-1.0, 1.0]:
			if axis == 1 and s < 0.0:
				continue
			var p := Vector3(
				rng.randf_range(-0.6, 0.6), rng.randf_range(-0.5, 0.6), rng.randf_range(-0.6, 0.6)
			)
			p[axis] = s * rng.randf_range(1.05, 1.3)
			pts.append(p * half)
	var lowest := INF
	for p in pts:
		lowest = minf(lowest, p.y)
	var turn := Basis(Vector3.UP, yaw)
	for i in pts.size():
		pts[i] = turn * (pts[i] - Vector3(0.0, lowest, 0.0)) + at

	var centre := Vector3.ZERO
	for p in pts:
		centre += p
	centre /= pts.size()
	var faces := _hull(pts)
	var normals: Array = []
	for f in faces:
		var n: Vector3 = (pts[f[1]] - pts[f[0]]).cross(pts[f[2]] - pts[f[0]]).normalized()
		if n.dot(pts[f[0]] - centre) < 0.0:
			n = -n
		normals.append(n)

	# Split every face in four with knocked midpoints, shared between neighbours,
	# so the block reads as broken ice rather than a cut crystal.
	var mids := {}
	var knock := minf(half.x, half.y) * 0.13
	for fi in faces.size():
		var f: Array = faces[fi]
		var m: Array = []
		for e in 3:
			var key := Vector2i(mini(f[e], f[(e + 1) % 3]), maxi(f[e], f[(e + 1) % 3]))
			if not mids.has(key):
				var mid: Vector3 = pts[key.x].lerp(pts[key.y], rng.randf_range(0.35, 0.65))
				var push := (mid - centre).normalized() * rng.randf_range(-knock, knock * 0.6)
				if mid.y > knock:
					mid += push
				mids[key] = mid
			m.append(mids[key])
		var a: Vector3 = pts[f[0]]
		var b: Vector3 = pts[f[1]]
		var c: Vector3 = pts[f[2]]
		var out: Vector3 = normals[fi]
		for t in [[a, m[0], m[2]], [m[0], b, m[1]], [m[2], m[1], c], [m[0], m[1], m[2]]]:
			var colour := PALE.lerp(BLUE, rng.randf() * rng.randf())
			colour.a = rng.randf_range(0.52, 0.66)
			# Snow and rime on what faces the sky.
			if out.y > 0.7:
				colour = Color(0.80, 0.87, 0.93, rng.randf_range(0.72, 0.8))
			_tri(shell, t, colour, out)
		var inner: Array = []
		for i in f:
			var jitter := rng.randf_range(0.3, 0.68)
			inner.append(centre.lerp(pts[i], jitter if i % 2 == 0 else 0.45))
		_tri(core, inner, HEART.lerp(BLUE, rng.randf() * 0.35), out)


## Brute-force convex hull, enough for a couple of dozen points in general position.
static func _hull(pts: Array) -> Array:
	var faces: Array = []
	var n := pts.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var normal: Vector3 = (pts[j] - pts[i]).cross(pts[k] - pts[i])
				var above := false
				var below := false
				for m in n:
					if m == i or m == j or m == k:
						continue
					if normal.dot(pts[m] - pts[i]) > 0.0:
						above = true
					else:
						below = true
					if above and below:
						break
				if not (above and below):
					faces.append([i, j, k])
	return faces


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, colour: Color, want: Vector3) -> void:
	var order := [0, 1, 2]
	if (p[2] - p[0]).cross(p[1] - p[0]).dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], colour])
