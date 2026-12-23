extends RefCounted
## Driftwood: a silvery, twisted log with one or two broken stubs, resting on the ground.
## Everything is drawn from the seed. Units: metres, y = 0 on the ground.

const EPS := 0.0005
const RINGS := 44
const SIDES := 14
const STUB_RINGS := 12
const STUB_SIDES := 8


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var verts: Array = []
	var cols: Array = []
	var idx: Array = []

	# Main trunk parameters
	var length: float = rng.randf_range(0.5, 1.1)
	var r_max: float = rng.randf_range(0.045, 0.085)
	var taper: float = rng.randf_range(0.5, 0.75)
	var bend_z: float = length * rng.randf_range(0.04, 0.10)
	var bend_y: float = length * rng.randf_range(0.0, 0.05)
	var phase_z: float = rng.randf_range(0.0, TAU)
	var phase_y: float = rng.randf_range(0.0, TAU)
	var phase_r: float = rng.randf_range(0.0, TAU)
	var twist: float = rng.randf_range(-1.0, 1.0)
	var flat_0: bool = rng.randf() < 0.5
	var flat_1: bool = rng.randf() < 0.35
	var knot_u: Array = [rng.randf_range(0.15, 0.85), rng.randf_range(0.15, 0.85)]
	var knot_a: Array = [rng.randf_range(0.05, 0.09), rng.randf_range(0.04, 0.08)]
	var base: Color = Color(0.52, 0.50, 0.47).lerp(Color(0.60, 0.58, 0.54), rng.randf())
	var dark: Color = Color(0.30, 0.27, 0.24).lerp(Color(0.36, 0.31, 0.25), rng.randf())
	var fiber: Color = Color(0.82, 0.78, 0.70)

	# Main trunk. Rings are denser near the ends so the rounded ends stay smooth.
	var trunk_c: Array = []
	var trunk_r: Array = []
	for k in RINGS + 1:
		var u: float = 0.5 * (1.0 - cos(PI * float(k) / float(RINGS)))
		trunk_c.append(_trunk_center(u, length, bend_z, bend_y, phase_z, phase_y))
		trunk_r.append(_trunk_radius(u, length, r_max, taper, phase_r, knot_u, knot_a, flat_0, flat_1))
	var cap0: Color = fiber if flat_0 else base.lerp(dark, 0.3)
	var cap1: Color = fiber if flat_1 else base.lerp(dark, 0.3)
	_tube(verts, cols, idx, trunk_c, trunk_r, SIDES, twist, Vector3(phase_r, phase_y, phase_z), base, dark, cap0, cap1)

	# Broken branch stubs, pointing mostly up and out of the trunk.
	var n_stubs: int = rng.randi_range(1, 2)
	for _s in n_stubs:
		var ub: float = rng.randf_range(0.2, 0.75)
		var p0: Vector3 = _trunk_center(ub, length, bend_z, bend_y, phase_z, phase_y)
		var rb: float = _trunk_radius(ub, length, r_max, taper, phase_r, knot_u, knot_a, flat_0, flat_1)
		var phi: float = rng.randf_range(0.0, TAU)
		var dv: Vector3 = (Vector3(rng.randf_range(-0.5, 0.5), 0.7, 0.0) + Vector3(0.0, cos(phi), sin(phi))).normalized()
		var lb: float = rng.randf_range(0.08, 0.2)
		var perp: Vector3 = dv.cross(Vector3(0.3, 0.9, 0.1)).normalized()
		var bend_amt: float = rng.randf_range(-0.3, 0.3) * lb
		var rb0: float = rb * 0.6
		var rb1: float = rb0 * 0.45
		var rounded: bool = rng.randf() < 0.5
		var sc: Array = []
		var sr: Array = []
		for k in STUB_RINGS + 1:
			var t: float = float(k) / float(STUB_RINGS)
			sc.append(p0 + dv * lerpf(-rb * 0.8, lb, t) + perp * (bend_amt * t * t))
			var r: float = lerpf(rb0, rb1, t)
			if rounded and t > 0.8:
				var q: float = (t - 0.8) / 0.2
				r *= sqrt(maxf(0.0, 1.0 - q * q))
			sr.append(r)
		var stub_cap1: Color = base.lerp(dark, 0.3) if rounded else fiber
		_tube(verts, cols, idx, sc, sr, STUB_SIDES, rng.randf_range(-0.8, 0.8),
			Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU), base, dark, fiber, stub_cap1)

	# Lay the piece on y = 0 and centre it on x and z.
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for v in verts:
		var p: Vector3 = v
		mn = Vector3(minf(mn.x, p.x), minf(mn.y, p.y), minf(mn.z, p.z))
		mx = Vector3(maxf(mx.x, p.x), maxf(mx.y, p.y), maxf(mx.z, p.z))
	var off := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		st.set_color(cols[i])
		st.add_vertex(verts[i] - off)
	for i in idx:
		st.add_index(i)
	st.generate_normals()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.8
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat

	var root := Node3D.new()
	root.name = "BoisFlotte"
	root.add_child(mi)
	return root


## Centre line of the trunk, u in [0, 1] along its length. Axis is x.
static func _trunk_center(u: float, length: float, bz: float, by: float, pz: float, py: float) -> Vector3:
	return Vector3((u - 0.5) * length, 0.02 + by * sin(PI * u + py), bz * sin(PI * 1.5 * u + pz))


## Trunk radius at u: taper, slow swelling, two knots, and rounded ends unless the end is broken (flat).
static func _trunk_radius(u: float, length: float, r_max: float, taper: float, phase_r: float,
		knot_u: Array, knot_a: Array, flat_0: bool, flat_1: bool) -> float:
	var r: float = r_max * (1.0 - (1.0 - taper) * u)
	r *= 1.0 + 0.06 * sin(2.7 * PI * u + phase_r)
	for j in knot_u.size():
		var dist: float = (u - float(knot_u[j])) * length / 0.035
		r *= 1.0 + float(knot_a[j]) * exp(-dist * dist)
	var s0: float = u * length
	if not flat_0 and s0 < r_max:
		var q0: float = 1.0 - s0 / r_max
		r *= sqrt(maxf(0.0, 1.0 - q0 * q0))
	var s1: float = (1.0 - u) * length
	if not flat_1 and s1 < r_max:
		var q1: float = 1.0 - s1 / r_max
		r *= sqrt(maxf(0.0, 1.0 - q1 * q1))
	return r


## Generic tube along a centre line: rings with angular irregularity, roll (twist) along the length,
## per-vertex colour from grain and stains, fans on both ends. Zero-radius ends are skipped (rounded tips).
static func _tube(verts: Array, cols: Array, idx: Array, centers: Array, radii: Array, sides: int,
		twist: float, ph: Vector3, base: Color, dark: Color, cap0: Color, cap1: Color) -> void:
	var n: int = centers.size()
	var k0: int = 0
	while k0 < n and float(radii[k0]) < EPS:
		k0 += 1
	var k1: int = n - 1
	while k1 > k0 and float(radii[k1]) < EPS:
		k1 -= 1
	if k1 <= k0:
		return

	# Tangents, then parallel-transported frames rolled by a total twist.
	var tang: Array = []
	for k in n:
		var prev_c: Vector3 = centers[maxi(k - 1, 0)]
		var next_c: Vector3 = centers[mini(k + 1, n - 1)]
		tang.append((next_c - prev_c).normalized())
	var nrm: Array = []
	var bin: Array = []
	var prev_n := Vector3.ZERO
	for k in n:
		var t: Vector3 = tang[k]
		var nv: Vector3
		if k == 0:
			var ref: Vector3 = Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			nv = (ref - t * ref.dot(t)).normalized()
		else:
			nv = (prev_n - t * prev_n.dot(t)).normalized()
		prev_n = nv
		var roll: float = twist * float(k - k0) / float(maxi(1, k1 - k0))
		var bv: Vector3 = t.cross(nv)
		nrm.append(nv * cos(roll) + bv * sin(roll))
		bin.append(bv * cos(roll) - nv * sin(roll))

	# Rings (indexed, so generate_normals smooths across them).
	var ring0: Array = []
	ring0.resize(n)
	ring0.fill(-1)
	for k in range(k0, k1 + 1):
		var r: float = maxf(float(radii[k]), EPS)
		var st_t: float = float(k) / float(n - 1)
		var nk: Vector3 = nrm[k]
		var bk: Vector3 = bin[k]
		var ck: Vector3 = centers[k]
		ring0[k] = verts.size()
		for m in sides:
			var ang: float = TAU * float(m) / float(sides)
			var irr: float = 1.0 + 0.09 * sin(ang + 3.0 * st_t + ph.y) + 0.05 * sin(2.0 * ang + 4.0 * st_t + ph.x) \
				+ 0.04 * sin(3.0 * ang - 5.0 * st_t + ph.y) + 0.02 * sin(5.0 * ang + 8.0 * st_t + ph.z)
			var dir: Vector3 = nk * cos(ang) + bk * sin(ang)
			verts.append(ck + dir * (r * irr))
			var grain: float = 0.5 + 0.5 * sin(7.0 * ang + 31.0 * st_t + 2.0 * ph.x)
			var streak: float = 0.5 + 0.5 * sin(13.0 * ang + 3.0 * st_t * 40.0 + ph.z)
			var spot: float = 0.5 + 0.5 * sin(5.0 * st_t + 1.7 * ph.z) * sin(ang + ph.x)
			cols.append(base.lerp(dark, clampf(0.22 * (1.0 - grain) + 0.30 * (1.0 - streak) * spot + 0.10 * spot, 0.0, 0.7)))

	# Side quads between consecutive rings.
	for k in range(k0, k1):
		var ref_c: Vector3 = (centers[k] + centers[k + 1]) * 0.5
		for m in sides:
			var a: int = ring0[k] + m
			var b: int = ring0[k] + (m + 1) % sides
			var c: int = ring0[k + 1] + (m + 1) % sides
			var d: int = ring0[k + 1] + m
			_tri(verts, idx, a, b, c, ref_c)
			_tri(verts, idx, a, c, d, ref_c)

	# End caps: fans from the axis point.
	var c0: int = verts.size()
	verts.append(centers[k0])
	cols.append(cap0)
	var ref0: Vector3 = centers[k0] + tang[k0]
	for m in sides:
		_tri(verts, idx, c0, ring0[k0] + m, ring0[k0] + (m + 1) % sides, ref0)
	var c1: int = verts.size()
	verts.append(centers[k1])
	cols.append(cap1)
	var ref1: Vector3 = centers[k1] - tang[k1]
	for m in sides:
		_tri(verts, idx, c1, ring0[k1] + m, ring0[k1] + (m + 1) % sides, ref1)


## Adds triangle (a, b, c) with Godot's clockwise front face: the front must face away from ref.
static func _tri(verts: Array, idx: Array, a: int, b: int, c: int, ref: Vector3) -> void:
	var pa: Vector3 = verts[a]
	var pb: Vector3 = verts[b]
	var pc: Vector3 = verts[c]
	var hint: Vector3 = (pa + pb + pc) / 3.0 - ref
	var n: Vector3 = (pb - pa).cross(pc - pa)
	if n.dot(hint) > 0.0:
		idx.append_array([a, c, b])
	else:
		idx.append_array([a, b, c])
