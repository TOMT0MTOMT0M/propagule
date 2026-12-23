extends RefCounted
## Empty snail shell: a logarithmic coil whose tube widens toward the open mouth.
## One file, everything drawn from the seed. Metres, lying on its side on y = 0.
## Hollow: outer wall, inner wall, lip and apex cap. About 2 550 triangles.

const ROWS := 80                  # samples along the coil, apex to mouth
const SEGS := 8                   # sides of each tube ring
const NI := ROWS * SEGS           # first index of the inner wall
const NR := 2 * NI                # first index of the lip (outer, then inner)
const CAP := NR + 2 * SEGS        # apex cap centre; its ring follows


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "CoquilleSpirale"

	# Shape, all drawn from the seed.
	var turns := rng.randf_range(2.8, 3.4)
	var growth := rng.randf_range(1.9, 2.15)      # coil radius factor per whorl
	var rise := rng.randf_range(0.5, 0.7)         # spire height per unit of coil radius
	var wall := rng.randf_range(0.31, 0.36)       # tube radius / coil radius; keeps whorls apart
	var flare := rng.randf_range(0.12, 0.24)      # body whorl swells toward the mouth
	var bands := rng.randf_range(14.0, 20.0)      # thin stripes along the coil
	var band_phase := rng.randf() * TAU
	var wob_a := rng.randf() * TAU
	var wob_b := rng.randf() * TAU
	var wob_c := rng.randf() * TAU
	var brown := Color(0.42, 0.27, 0.15).lerp(Color(0.33, 0.20, 0.11), rng.randf())
	var cream := Color(0.86, 0.80, 0.66).lerp(Color(0.78, 0.70, 0.56), rng.randf())
	var size_m := rng.randf_range(0.024, 0.046)   # largest dimension, metres
	var yaw := rng.randf() * TAU
	var tilt := rng.randf_range(-0.2, 0.2)

	# Coil centreline (axis = Y) and tube radius per row, apex first.
	var total := turns * TAU
	var k_log := log(growth) / TAU
	var centre: Array[Vector3] = []
	var tube: Array[float] = []
	for i in ROWS:
		var u := float(i) / float(ROWS - 1)
		var t := u * total
		var wob := 1.0 + 0.035 * sin(u * TAU * 3.0 + wob_a) + 0.02 * sin(u * TAU * 7.0 + wob_b)
		var rho := exp(k_log * (t - total)) * wob    # 1.0 at the mouth
		centre.append(Vector3(rho * cos(t), rise * rho, rho * sin(t)))
		var swell := 1.0 + flare * smoothstep(0.82, 1.0, u)
		tube.append(wall * rho * swell * (1.0 + 0.05 * sin(u * TAU * 5.0 + wob_c)))

	# Rings around the centreline, with colours per vertex.
	var pos: Array[Vector3] = []
	pos.resize(CAP + 1 + SEGS)
	var col: Array[Color] = []
	col.resize(CAP + 1 + SEGS)
	var inner_col := Color(0.72, 0.66, 0.56)
	for i in ROWS:
		var prev: Vector3 = centre[maxi(i - 1, 0)]
		var nxt: Vector3 = centre[mini(i + 1, ROWS - 1)]
		var fwd := (nxt - prev).normalized()
		var side := Vector3.UP.cross(fwd).normalized()
		var up := fwd.cross(side).normalized()
		var u := float(i) / float(ROWS - 1)
		var tip := 1.0 - smoothstep(0.0, 0.1, u)
		for s in SEGS:
			var ps := float(s) / SEGS
			var phi := ps * TAU
			var ring := side * cos(phi) + up * sin(phi)
			var outer := i * SEGS + s
			pos[outer] = centre[i] + ring * tube[i]
			pos[NI + outer] = centre[i] + ring * tube[i] * 0.72
			# Stripes follow the coil; slight tilt around the tube, small per-vertex jitter.
			var stripe := fposmod(u * bands + 0.04 * sin(phi + band_phase), 1.0)
			var base := brown.lerp(cream, smoothstep(0.36, 0.42, stripe))
			base = base.lerp(brown * 0.8, tip)
			var jitter := 1.0 + 0.05 * sin(u * TAU * 9.0 + ps * TAU * 2.0 + wob_a)
			col[outer] = base * jitter
			col[NI + outer] = inner_col * jitter
			if i == ROWS - 1:
				pos[NR + s] = pos[outer]
				pos[NR + SEGS + s] = pos[NI + outer]
				col[NR + s] = cream * 0.95
				col[NR + SEGS + s] = inner_col
			if i == 0:
				pos[CAP + 1 + s] = pos[outer]
				col[CAP + 1 + s] = brown * 0.8
	pos[CAP] = centre[0]
	col[CAP] = brown * 0.8

	# Size to the target, lay the coil on its side, stand it on y = 0.
	var box := AABB(pos[0], Vector3.ZERO)
	for p in pos:
		box = box.expand(p)
	var scale_m := size_m / maxf(box.size.x, maxf(box.size.y, box.size.z))
	var xf := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, tilt) * Basis(Vector3.RIGHT, -PI * 0.5)
	for v in pos.size():
		pos[v] = xf * (pos[v] * scale_m)
	box = AABB(pos[0], Vector3.ZERO)
	for p in pos:
		box = box.expand(p)
	var lift := -Vector3(box.position.x + box.size.x * 0.5, box.position.y, box.position.z + box.size.z * 0.5)
	for v in pos.size():
		pos[v] += lift

	# Triangles: outer wall, inner wall (reversed), lip, apex cap. Clockwise = front in Godot.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in pos.size():
		st.set_color(col[v])
		st.add_vertex(pos[v])
	for i in ROWS - 1:
		for s in SEGS:
			var s2 := (s + 1) % SEGS
			var a := i * SEGS + s
			var b := i * SEGS + s2
			var c := (i + 1) * SEGS + s2
			var d := (i + 1) * SEGS + s
			_tri(st, a, c, b)
			_tri(st, a, d, c)
			_tri(st, NI + a, NI + b, NI + c)
			_tri(st, NI + a, NI + c, NI + d)
	for s in SEGS:
		var s2 := (s + 1) % SEGS
		var o_s := NR + s
		var i_s := NR + SEGS + s
		var o_n := NR + s2
		var i_n := NR + SEGS + s2
		_tri(st, o_s, i_s, o_n)
		_tri(st, i_s, i_n, o_n)
	for s in SEGS:
		_tri(st, CAP, CAP + 1 + s, CAP + 1 + (s + 1) % SEGS)
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.name = "Shell"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.5
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _tri(st: SurfaceTool, a: int, b: int, c: int) -> void:
	st.add_index(a)
	st.add_index(b)
	st.add_index(c)
