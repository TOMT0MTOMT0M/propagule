extends RefCounted
## Glacier ice block stranded on a shore: a melted, faceted, rounded block.
## Blue-white, glossy, with melt pits; more blue in the pits and at the base.
## One file, no dependency on the rest of the game, everything drawn from the seed.

const RINGS := 28  # latitude steps, pole to pole
const SEGS := 40   # longitude steps


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "GlaceEchouee"

	# Half extents in metres: about 0.4 to 0.85 m long, 0.3 to 0.55 m tall.
	var hx: float = rng.randf_range(0.2, 0.42)
	var hz: float = rng.randf_range(0.14, 0.3)
	var hy: float = rng.randf_range(0.14, 0.28)
	# Superellipsoid exponent: lower gives a boxier block, higher a rounder melt.
	var expo: float = rng.randf_range(0.3, 0.38)

	# Low-frequency irregularity: three random waves across the surface.
	var wave_freq: Array[Vector3] = []
	var wave_phase: Array[float] = []
	var wave_amp: Array[float] = [0.04, 0.025, 0.015]
	for k in 3:
		wave_freq.append(Vector3(rng.randf_range(1.2, 2.6), rng.randf_range(1.2, 2.6), rng.randf_range(1.2, 2.6)))
		wave_phase.append(rng.randf() * TAU)
	var ph_a: float = rng.randf() * TAU
	var ph_b: float = rng.randf() * TAU
	var ph_c: float = rng.randf() * TAU
	var ph_d: float = rng.randf() * TAU

	# Melt pits: hollows centred on random surface directions.
	var pit_dir: Array[Vector3] = []
	var pit_depth: Array[float] = []
	var pit_k: Array[float] = []
	for q in rng.randi_range(4, 6):
		pit_dir.append(_random_dir(rng))
		pit_depth.append(rng.randf_range(0.08, 0.16))
		pit_k.append(rng.randf_range(12.0, 24.0))

	# Colours: pale ice on top, deeper blue in the pits and at the base.
	var tint_top := Color(0.84, 0.93, 1.0).lerp(Color(0.78, 0.9, 0.99), rng.randf())
	var tint_mid := Color(0.7, 0.84, 0.95).lerp(Color(0.74, 0.87, 0.97), rng.randf())
	var tint_deep := Color(0.36, 0.58, 0.84).lerp(Color(0.5, 0.74, 0.92), rng.randf())

	# Build the sculpted grid, pole to pole.
	var pts: Array = []
	var cols: Array = []
	var min_y := INF
	var max_y := -INF
	for i in RINGS + 1:
		var eta := lerpf(-PI * 0.5, PI * 0.5, float(i) / RINGS)
		var prow: Array = []
		var crow: Array = []
		for j in SEGS:
			var omega := float(j) / SEGS * TAU
			if i == 0 or i == RINGS:
				omega = 0.0  # the poles collapse to one point
			var p0 := _surface(eta, omega, hx, hy, hz, expo)
			var nd := Vector3(p0.x / hx, p0.y / hy, p0.z / hz)
			var dn := nd.normalized() if nd.length_squared() > 1e-9 else Vector3.UP

			var irr := 0.0
			for k in 3:
				irr += wave_amp[k] * sin(nd.dot(wave_freq[k]) + wave_phase[k])
			var ripple := 0.008 * sin(nd.x * 9.0 + ph_a) * sin(nd.z * 8.0 + ph_b) + 0.006 * sin(nd.y * 11.0 + ph_c)

			# Pits: the deepest hollow at this point, and its weight 0..1.
			var dent := 0.0
			var pit_w := 0.0
			for q in pit_dir.size():
				var w := exp(pit_k[q] * (dn.dot(pit_dir[q]) - 1.0))
				pit_w = maxf(pit_w, w)
				dent = maxf(dent, pit_depth[q] * w)

			# Melt: narrower towards the top, a little wider at the base.
			var t := clampf((p0.y / hy + 1.0) * 0.5, 0.0, 1.0)
			var taper := lerpf(1.03, 0.94, t)
			var radial := (1.0 + irr + ripple) * (1.0 - dent)
			var p := Vector3(p0.x * radial * taper, p0.y * (1.0 + irr * 0.5 + ripple) * (1.0 - dent * 0.5), p0.z * radial * taper)

			# Colour: pale top, blue base and pits, small variations.
			var mix := clampf(0.5 + 0.5 * sin(nd.z * 2.3 + nd.x * 1.7 + ph_d), 0.0, 1.0)
			var c := tint_top.lerp(tint_mid, mix)
			var blue := clampf(1.1 * pow(1.0 - t, 2.5) + 0.9 * pit_w, 0.0, 1.0)
			c = c.lerp(tint_deep, blue * 0.85)
			var shade := 0.97 + 0.03 * sin(nd.x * 7.0 + ph_d)
			c = Color(c.r * shade, c.g * shade, c.b * shade, 1.0)

			prow.append(p)
			crow.append(c)
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		pts.append(prow)
		cols.append(crow)

	# Stand the block on y = 0 and centre it on x, z.
	var centre_xz := Vector3.ZERO
	var count := 0
	for i in RINGS + 1:
		for j in SEGS:
			var p: Vector3 = pts[i][j]
			p.y -= min_y
			pts[i][j] = p
			centre_xz += p
			count += 1
	var ctr := centre_xz / count
	ctr.y = (max_y - min_y) * 0.5

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RINGS:
		for j in SEGS:
			var j2 := (j + 1) % SEGS
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i][j2]
			var c: Vector3 = pts[i + 1][j2]
			var d: Vector3 = pts[i + 1][j]
			var ca: Color = cols[i][j]
			var cb: Color = cols[i][j2]
			var cc: Color = cols[i + 1][j2]
			var cd: Color = cols[i + 1][j]
			_add_tri(st, a, b, c, ca, cb, cc, ctr)
			_add_tri(st, a, c, d, ca, cc, cd, ctr)
	st.index()
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.12
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.3
	mat.clearcoat_roughness = 0.1
	mat.subsurf_scatter_enabled = true
	mat.subsurf_scatter_strength = 0.3
	mi.material_override = mat
	root.add_child(mi)
	return root


## Point on the superellipsoid for latitude eta and longitude omega.
static func _surface(eta: float, omega: float, hx: float, hy: float, hz: float, e: float) -> Vector3:
	var ce := cos(eta)
	var se := sin(eta)
	return Vector3(
		hx * _sp(ce, e) * _sp(cos(omega), e),
		hy * _sp(se, e),
		hz * _sp(ce, e) * _sp(sin(omega), e))


## Signed power, keeps the sign of the base.
static func _sp(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)


static func _random_dir(rng: RandomNumberGenerator) -> Vector3:
	var v := Vector3(rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0))
	if v.length_squared() < 1e-6:
		return Vector3.UP
	return v.normalized()


## Adds one triangle with Godot's front face (clockwise, normal pointing out).
static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, ctr: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return  # degenerate, e.g. at a pole
	var centre := (a + b + c) / 3.0
	# The cross product must point inward for a clockwise front face.
	if n.dot(centre - ctr) > 0.0:
		var tmp := b
		b = c
		c = tmp
		var tc := cb
		cb = cc
		cc = tc
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)
