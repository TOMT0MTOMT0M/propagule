extends RefCounted
## Coquillages: three to six bivalve valves washed up on a shore. Each valve is a
## closed, thin fan-shaped shell with radial ribs and growth lines. Some lie turned
## over, showing the nacre inside. Everything is drawn from the seed. Metres, real
## size, resting on y = 0, centred on x and z.

const RINGS := 7            # radial divisions of one valve
const MAX_TRIS := 3000      # budget for the whole object
const FLIP_CHANCE := 0.35   # share of valves lying inside-up
const CREAMS = [
	Color(0.90, 0.86, 0.76),  # cream
	Color(0.86, 0.70, 0.66),  # rose
	Color(0.64, 0.62, 0.59),  # grey
	Color(0.80, 0.72, 0.58),  # sand
]
const STAIN := Color(0.52, 0.40, 0.30)
const NACRE_A := Color(0.88, 0.80, 0.84)
const NACRE_B := Color(0.74, 0.82, 0.88)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "Coquillages"

	var count := rng.randi_range(3, 6)
	# Triangles per valve = 30 * segs + 28. Take the finest fan that fits the budget.
	var segs := clampi(int(floor((float(MAX_TRIS) / count - 28.0) / 30.0)), 10, 24)

	# Scatter the valves on the sand, retrying spots that land too close to a neighbour.
	var lens: Array = []
	var centres: Array = []  # Vector2 positions on the ground plane (x, z)
	for i in count:
		var len_m := rng.randf_range(0.030, 0.075)
		var spot := Vector2.ZERO
		for _attempt in 30:
			var ang := rng.randf() * TAU
			var cand := Vector2(cos(ang), sin(ang)) * sqrt(rng.randf()) * 0.09
			spot = cand
			var clear := true
			for j in centres.size():
				if cand.distance_to(centres[j]) < 0.7 * (len_m + lens[j]):
					clear = false
					break
			if clear:
				break
		lens.append(len_m)
		centres.append(spot)

	var mean := Vector2.ZERO
	for c in centres:
		mean += c
	mean /= float(count)

	# Which valves lie turned over. At least one, so the nacre is always visible.
	var flags: Array = []
	for _i in count:
		flags.append(rng.randf() < FLIP_CHANCE)
	if not flags.has(true):
		flags[0] = true

	var out_st := SurfaceTool.new()
	out_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var in_st := SurfaceTool.new()
	in_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in count:
		var local: Dictionary = _valve(rng, lens[i], segs)
		var yaw := rng.randf() * TAU
		var tilt_x := rng.randf_range(-0.12, 0.12)
		var tilt_z := rng.randf_range(-0.12, 0.12)
		var turn := Basis(Vector3.UP, yaw)
		if flags[i]:
			turn = turn * Basis(Vector3.BACK, PI)  # turned over: nacre side up
		turn = turn * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.BACK, tilt_z)
		var c2: Vector2 = centres[i] - mean
		var at := Vector3(c2.x, 0.0, c2.y)

		var op: Array = []
		for p in local["outer_pos"]:
			op.append(turn * p + at)
		var ip: Array = []
		for p in local["inner_pos"]:
			ip.append(turn * p + at)

		# Rest the valve on its lowest point.
		var lowest := INF
		for p in op:
			lowest = minf(lowest, p.y)
		for p in ip:
			lowest = minf(lowest, p.y)
		var lift := Vector3(0.0, -lowest, 0.0)

		_emit(out_st, op, local["outer_col"], lift)
		_emit(in_st, ip, local["inner_col"], lift)

	out_st.index()
	out_st.generate_normals()
	in_st.index()
	in_st.generate_normals()
	var mesh := ArrayMesh.new()
	out_st.commit(mesh)
	in_st.commit(mesh)

	var outer_mat := StandardMaterial3D.new()
	outer_mat.vertex_color_use_as_albedo = true
	outer_mat.vertex_color_is_srgb = true
	outer_mat.roughness = 0.7
	var nacre_mat := StandardMaterial3D.new()
	nacre_mat.vertex_color_use_as_albedo = true
	nacre_mat.vertex_color_is_srgb = true
	nacre_mat.roughness = 0.28
	mesh.surface_set_material(0, outer_mat)
	mesh.surface_set_material(1, nacre_mat)

	var mi := MeshInstance3D.new()
	mi.name = "Valves"
	mi.mesh = mesh
	root.add_child(mi)
	return root


## Builds one closed valve in local space: hinge at the origin, fan opening toward +z,
## dome toward +y, outer surface on top, nacre surface underneath.
static func _valve(rng: RandomNumberGenerator, len_m: float, segs: int) -> Dictionary:
	var half := rng.randf_range(0.55, 0.85)           # half spread of the fan, radians
	var bulge := len_m * rng.randf_range(0.30, 0.46)  # height of the umbo
	var thick := len_m * rng.randf_range(0.008, 0.016)
	var ribs_n := rng.randi_range(7, 11)
	var rib_amp := rng.randf_range(0.05, 0.10)
	var asym := rng.randf_range(-0.06, 0.06)
	var wave_a := rng.randf_range(3.0, 5.0)
	var wave_b := rng.randf_range(6.0, 9.0)
	var ph_a := rng.randf() * TAU
	var ph_b := rng.randf() * TAU
	var lines := rng.randf_range(4.0, 7.0)  # growth lines across the valve
	var ph_lines := rng.randf() * TAU
	var ph_stain := rng.randf() * TAU
	var ph_stain_t := rng.randf() * TAU
	var ph_nacre := rng.randf() * TAU
	var pick := rng.randi_range(0, CREAMS.size() - 1)
	var jitter := rng.randf_range(-0.04, 0.04)
	var c0: Color = CREAMS[pick]
	var base_col := Color(c0.r + jitter, c0.g + jitter, c0.b + jitter)
	var hinge := Vector3(0.0, 0.0, 0.3 * len_m)  # a point inside the fan

	# Distance from the hinge to the rim along each direction, in metres.
	var rim_len := func(th: float) -> float:
		var u := th / half
		var wobble_a := 0.05 * sin(th * wave_a + ph_a)
		var wobble_b := 0.03 * sin(th * wave_b + ph_b)
		# Rim swells toward the two ends of the fan, giving a rounded outline instead of a sector.
		var swell := 0.22 * u * u * u * u
		return len_m * (1.0 + wobble_a + wobble_b) * (1.0 + swell - 0.10 * u * u) * (1.0 + asym * u)

	# Rib profile across the fan: 0 in the grooves, 1 on the ridges.
	var rib_at := func(th: float) -> float:
		var u := th / half
		return 0.5 + 0.5 * cos((u * 0.5 + 0.5) * float(ribs_n) * TAU)

	# Outer surface point at radial position t (0 = hinge, 1 = rim) and angle th.
	var top_pos := func(t: float, th: float) -> Vector3:
		var u := th / half
		var rim_r: float = rim_len.call(th)
		# Sides bow outward (exponent below 1 near the edges) so the outline is round, not a wedge.
		var radial := pow(t, 1.0 - 0.35 * absf(u))
		var r: float = rim_r * radial * (1.0 + 0.015 * sin(t * 9.0 + th * 3.0 + ph_lines))
		var edge := lerpf(1.0, sqrt(maxf(cos(u * PI * 0.5), 0.0)), t)
		var h := bulge * pow(1.0 - t, 0.7) * edge
		var rib: float = rib_at.call(th)
		h *= 1.0 + rib_amp * (2.0 * rib - 1.0) * t
		h *= 1.0 + 0.025 * sin(t * TAU * lines + ph_lines)
		return Vector3(r * sin(th), h, r * cos(th))

	var outer_col := func(t: float, th: float) -> Color:
		var c := base_col
		var stain := 0.5 + 0.5 * sin(th * 3.0 + ph_stain) * sin(t * 4.0 + ph_stain_t)
		c = c.lerp(STAIN, 0.20 * stain)
		c = c.lerp(STAIN, 0.22 * pow(1.0 - t, 6.0))  # older, stained hinge
		var rib: float = rib_at.call(th)
		c = _scale(c, 1.0 + 0.05 * (2.0 * rib - 1.0) * t)
		c = _scale(c, 1.0 + 0.03 * sin(t * TAU * lines + ph_lines))
		return c

	var inner_col := func(t: float, th: float) -> Color:
		var shimmer := 0.5 + 0.5 * sin(th * 4.0 + t * 5.0 + ph_nacre)
		return NACRE_A.lerp(NACRE_B, shimmer).lerp(base_col, 0.22)

	# Sample the grid. The nacre surface is the outer one shifted down by the local thickness,
	# so both share the same boundary; the shell closes at the hinge (thickness 0 there).
	var top: Array = []
	var bot: Array = []
	var tc: Array = []
	var bc: Array = []
	for k in RINGS + 1:
		var t := float(k) / RINGS
		var rt: Array = []
		var rb: Array = []
		var ct: Array = []
		var cb: Array = []
		for j in segs + 1:
			var th := lerpf(-half, half, float(j) / segs)
			var p: Vector3 = top_pos.call(t, th)
			rt.append(p)
			rb.append(p - Vector3(0.0, thick * sqrt(t), 0.0))
			var c_out: Color = outer_col.call(t, th)
			var c_in: Color = inner_col.call(t, th)
			if k == RINGS:
				c_out = _scale(c_out, 0.88)  # rim a little darker
				c_in = _scale(c_in, 0.90)
			ct.append(c_out)
			cb.append(c_in)
		top.append(rt)
		bot.append(rb)
		tc.append(ct)
		bc.append(cb)

	var outer_p: Array = []
	var outer_c: Array = []
	var inner_p: Array = []
	var inner_c: Array = []

	# Outer face (dome) and nacre face (underside), cell by cell.
	for k in RINGS:
		for j in segs:
			_quad(outer_p, outer_c,
				[top[k][j], top[k][j + 1], top[k + 1][j + 1], top[k + 1][j]],
				[tc[k][j], tc[k][j + 1], tc[k + 1][j + 1], tc[k + 1][j]], Vector3.UP)
			_quad(inner_p, inner_c,
				[bot[k][j], bot[k][j + 1], bot[k + 1][j + 1], bot[k + 1][j]],
				[bc[k][j], bc[k][j + 1], bc[k + 1][j + 1], bc[k + 1][j]], Vector3.DOWN)

	# Side walls at both ends of the fan, and the rim: they close the shell.
	for k in RINGS:
		for end_j in [0, segs]:
			var p := [top[k][end_j], top[k + 1][end_j], bot[k + 1][end_j], bot[k][end_j]]
			var c := [tc[k][end_j], tc[k + 1][end_j],
				_scale(tc[k + 1][end_j], 0.85), _scale(tc[k][end_j], 0.85)]
			_quad(outer_p, outer_c, p, c, _outward(p, hinge))
	for j in segs:
		var p := [top[RINGS][j], top[RINGS][j + 1], bot[RINGS][j + 1], bot[RINGS][j]]
		var c := [tc[RINGS][j], tc[RINGS][j + 1],
			_scale(tc[RINGS][j + 1], 0.85), _scale(tc[RINGS][j], 0.85)]
		_quad(outer_p, outer_c, p, c, _outward(p, hinge))

	return {"outer_pos": outer_p, "outer_col": outer_c, "inner_pos": inner_p, "inner_col": inner_c}


static func _emit(st: SurfaceTool, pos: Array, col: Array, lift: Vector3) -> void:
	for k in pos.size():
		st.set_color(col[k])
		st.add_vertex(pos[k] + lift)


static func _outward(p: Array, hinge: Vector3) -> Vector3:
	var centre: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25 - hinge
	centre.y = 0.0
	return centre


static func _quad(pos: Array, col: Array, p: Array, c: Array, want: Vector3) -> void:
	_tri(pos, col, p[0], p[1], p[2], c[0], c[1], c[2], want)
	_tri(pos, col, p[0], p[2], p[3], c[0], c[2], c[3], want)


## Appends one triangle, reversed if needed so its front face points along `want`.
## Godot's front face is clockwise seen from the front, so the front normal is (c - a) x (b - a).
static func _tri(pos: Array, col: Array, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color, want: Vector3) -> void:
	var front := (c - a).cross(b - a)
	if front.dot(want) < 0.0:
		var swap_p := b
		b = c
		c = swap_p
		var swap_c := cb
		cb = cc
		cc = swap_c
	pos.append(a)
	pos.append(b)
	pos.append(c)
	col.append(ca)
	col.append(cb)
	col.append(cc)


static func _scale(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, c.a)
