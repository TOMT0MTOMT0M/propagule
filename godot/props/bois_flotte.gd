extends RefCounted
## Driftwood: a twisted, weathered trunk with one forked limb and a snapped stub.
## The butt end is worn round, the other one broke into splinters. Spiralling
## grain furrows are carved in the surface (flat shaded so they stay visible).

const SILVER := Color(0.58, 0.55, 0.50)
const PALE := Color(0.74, 0.69, 0.59)
const FURROW := Color(0.25, 0.21, 0.17)
const HEART := Color(0.70, 0.55, 0.37)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "BoisFlotte"

	var length := rng.randf_range(1.0, 1.35)
	var radius := rng.randf_range(0.07, 0.085)
	var bend := length * rng.randf_range(0.085, 0.12) * (1.0 if rng.randf() < 0.5 else -1.0)
	var phase := rng.randf() * TAU
	var tris: Array = []

	var centres: Array = []
	var radii: Array = []
	var n := 36
	for k in n + 1:
		var u := float(k) / n
		var z := bend * sin(u * TAU * 0.95 - 0.3) + 0.018 * sin(u * 17.0 + phase)
		var y := radius * 0.55 + 0.085 * pow(u, 3.0) + 0.014 * sin(u * 11.0 + phase)
		centres.append(Vector3((u - 0.5) * length, y, z))
		var r := radius * (1.05 - 0.4 * u)
		r *= 1.0 + 0.13 * sin(u * 14.0 + phase) * sin(u * 5.0 + phase * 2.0)
		r *= 1.0 + 0.45 * exp(-pow((u - 0.07) / 0.07, 2.0))  # swollen butt
		r *= 1.0 + 0.22 * exp(-pow((u - 0.52) / 0.05, 2.0))  # fork knot
		if u < 0.09:
			r *= maxf(0.5, sqrt(1.0 - pow(1.0 - u / 0.09, 2.0)))
		radii.append(r)
	_limb(tris, rng, centres, radii, 22, false)

	# Forked limb, sweeping away from the trunk and curving up.
	var side := signf(bend)
	var from: Vector3 = centres[19]
	var fork: Array = []
	var fork_r: Array = []
	var reach := length * rng.randf_range(0.26, 0.34)
	for k in 13:
		var u := k / 12.0
		var p := from + Vector3(u * reach * 0.8, 0.0, side * u * reach * 0.75)
		p.y += 0.14 * u * u + 0.012 * sin(u * 9.0)
		p.x += 0.045 * sin(u * PI)
		fork.append(p)
		fork_r.append(radius * lerpf(0.62, 0.27, u) * (1.0 + 0.12 * sin(u * 13.0 + phase)))
	_limb(tris, rng, fork, fork_r, 11, true)

	# Short snapped stub near the butt.
	var base: Vector3 = centres[9]
	var tip := base + Vector3(-0.06, radius * 2.1, -side * radius * 1.2)
	var stub: Array = [base, base.lerp(tip, 0.4), base.lerp(tip, 0.7), tip]
	var stub_r: Array = [radius * 0.55, radius * 0.4, radius * 0.33, radius * 0.3]
	_limb(tris, rng, stub, stub_r, 9, true)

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
	mi.name = "Wood"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mi.material_override = mat
	root.add_child(mi)
	return root


## One furrowed, irregular limb. Its far end is snapped into splinters; its
## near end stays open inside the parent wood or closes on the worn butt.
static func _limb(
	tris: Array,
	rng: RandomNumberGenerator,
	centres: Array,
	radii: Array,
	sides: int,
	is_branch: bool
) -> void:
	var n := centres.size() - 1
	var ridge: Array = []
	for m in sides:
		var deep := rng.randf_range(0.74, 0.84) if m % 2 == 1 else rng.randf_range(0.97, 1.09)
		ridge.append(deep)
	var ph := rng.randf() * TAU
	var spin := rng.randf_range(1.4, 2.6)
	var rings: Array = []
	var cols: Array = []
	for k in n + 1:
		var u := float(k) / n
		var t: Vector3 = (centres[mini(k + 1, n)] - centres[maxi(k - 1, 0)]).normalized()
		var right := Vector3.UP.cross(t).normalized()
		var up := t.cross(right).normalized()
		var ring: Array = []
		var crow: Array = []
		for m in sides:
			var a := TAU * m / sides + spin * u
			var lump := 1.0 + 0.16 * sin(2.0 * a + ph + u * 4.0) + 0.08 * sin(3.0 * a - u * 9.0)
			var r: float = (
				radii[k] * lump * lerpf(1.0, ridge[m], 1.0 if is_branch else minf(1.0, u * 6.0))
			)
			var p: Vector3 = centres[k] + right * cos(a) * r * 1.12 + up * sin(a) * r * 0.82
			ring.append(p)
			var patch := 0.5 + 0.5 * sin(u * 8.0 + ph) * sin(a * 1.0 + u * 3.0)
			var c := SILVER.lerp(PALE, patch)
			if m % 2 == 1:
				c = c.lerp(FURROW, 0.65)
			crow.append(c.darkened(rng.randf_range(0.0, 0.12)))
		rings.append(ring)
		cols.append(crow)

	# Splinters: push some end vertices far along the limb.
	var axis: Vector3 = (centres[n] - centres[n - 1]).normalized()
	for m in sides:
		var long := rng.randf_range(0.9, 2.3) if m % 3 == 0 else rng.randf_range(-0.2, 0.6)
		rings[n][m] += axis * long * radii[n]

	for k in n:
		for m in sides:
			var m2 := (m + 1) % sides
			var out: Vector3 = rings[k][m] + rings[k + 1][m2] - centres[k] - centres[k + 1]
			_tri(
				tris,
				[rings[k][m], rings[k][m2], rings[k + 1][m2]],
				[cols[k][m], cols[k][m2], cols[k + 1][m2]],
				out
			)
			_tri(
				tris,
				[rings[k][m], rings[k + 1][m2], rings[k + 1][m]],
				[cols[k][m], cols[k + 1][m2], cols[k + 1][m]],
				out
			)
	var pit: Vector3 = centres[n] - axis * radii[n] * 0.4
	for m in sides:
		var m2 := (m + 1) % sides
		var wood := HEART.darkened(rng.randf_range(0.0, 0.3))
		_tri(tris, [pit, rings[n][m], rings[n][m2]], [HEART.darkened(0.45), wood, wood], axis)
		if not is_branch:
			var butt: Vector3 = centres[0] - (centres[1] - centres[0]).normalized() * 0.01
			_tri(
				tris,
				[butt, rings[0][m], rings[0][m2]],
				[FURROW.lerp(SILVER, 0.5), cols[0][m], cols[0][m2]],
				-axis
			)


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, c: Array, want: Vector3) -> void:
	var order := [0, 1, 2]
	if (p[2] - p[0]).cross(p[1] - p[0]).dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], c[i]])
