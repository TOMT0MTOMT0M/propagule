extends RefCounted
## Dead branch lying on the ground, 0.5 to 1.5 m long: a sinuous main axis that
## thins towards the tip and ends in a clean broken cut at the base, with 3 to 6
## side branches, each forking in two. Bark greyed, peeling to pale wood in
## patches. Everything is drawn from the seed; the lowest point sits at y = 0.

const CAP_NONE := 0
const CAP_BARK := 1  ## closed end, bark colour
const CAP_CUT := 2  ## broken end, pale wood colour
const BARK_DARK := Color(0.29, 0.26, 0.23)
const BARK_GREY := Color(0.47, 0.44, 0.40)
const WOOD_PALE := Color(0.74, 0.66, 0.52)
const MAX_TRIANGLES := 3000


## Collects triangles (three vertices and colours each) before the final shift
## to the ground and the SurfaceTool pass.
class Collector extends RefCounted:
	const LATTICE_W := 16
	const LATTICE_P := 8  ## noise period around the branch: a full turn joins up seamlessly

	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var lattice := PackedFloat32Array()

	func noise_at(ix: int, iy: int) -> float:
		return lattice[posmod(iy, LATTICE_P) * LATTICE_W + posmod(ix, LATTICE_W)]

	## Smooth value noise. y wraps every LATTICE_P units, so y = turn * LATTICE_P
	## closes the loop around the branch.
	func noise2(x: float, y: float) -> float:
		var ix := floori(x)
		var iy := floori(y)
		var fx := smoothstep(0.0, 1.0, x - ix)
		var fy := smoothstep(0.0, 1.0, y - iy)
		var a := noise_at(ix, iy)
		var b := noise_at(ix + 1, iy)
		var c := noise_at(ix, iy + 1)
		var d := noise_at(ix + 1, iy + 1)
		return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)

	## Adds one triangle. Front faces are clockwise seen from outside (Godot),
	## so the vertex order is flipped when it would face inwards.
	func tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward: Vector3) -> void:
		if (b - a).cross(c - a).dot(outward) > 0.0:
			var tv := b
			b = c
			c = tv
			var tc := cb
			cb = cc
			cc = tc
		verts.append(a)
		verts.append(b)
		verts.append(c)
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)

	## Orthonormal frame at polyline point i: [tangent, side 1, side 2].
	func frame(pts: PackedVector3Array, i: int) -> Array:
		var tangent := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var ref := Vector3.UP if absf(tangent.y) < 0.95 else Vector3.RIGHT
		var n1 := tangent.cross(ref).normalized()
		var n2 := tangent.cross(n1).normalized()
		return [tangent, n1, n2]

	## Bark or pale wood, decided by patchy noise with ragged edges.
	func surface_color(u: float, ang01: float, off: float, bark: Color, wood: Color, peel_thr: float) -> Color:
		var n := noise2(u * 6.0 + off, ang01 * LATTICE_P)
		var fine := noise2(u * 28.0 + off * 1.3, ang01 * LATTICE_P * 2.0)
		var edge := smoothstep(peel_thr - 0.05, peel_thr + 0.05, n + 0.16 * (fine - 0.5))
		var bark_v := bark * (0.88 + 0.24 * fine)
		var wood_v := wood * (0.9 + 0.14 * fine)
		return bark_v.lerp(wood_v, edge)

	func cut_color(ang01: float, off: float, wood: Color) -> Color:
		return wood * (0.9 + 0.14 * noise2(off * 0.7, ang01 * LATTICE_P * 2.0))

	## Emits a tube along pts, radius rads[i] at each point. cap_start / cap_end
	## are CAP_* values.
	func tube(pts: PackedVector3Array, rads: PackedFloat32Array, segs: int, off: float,
			bark: Color, wood: Color, peel_thr: float, cap_start: int, cap_end: int) -> void:
		var m := pts.size()
		var rings: Array = []
		var ring_cols: Array = []
		for i in m:
			var f := frame(pts, i)
			var n1: Vector3 = f[1]
			var n2: Vector3 = f[2]
			var u := float(i) / float(m - 1)
			var ring := PackedVector3Array()
			var ring_col := PackedColorArray()
			for k in segs:
				var s01 := float(k) / float(segs)
				var ang := TAU * s01
				var dir := n1 * cos(ang) + n2 * sin(ang)
				var jit := 1.0 + 0.25 * (noise2(u * 5.0 + off, s01 * LATTICE_P) - 0.5)
				ring.append(pts[i] + dir * (rads[i] * jit))
				ring_col.append(surface_color(u, s01, off, bark, wood, peel_thr))
			rings.append(ring)
			ring_cols.append(ring_col)
		for i in m - 1:
			var mid := (pts[i] + pts[i + 1]) * 0.5
			for k in segs:
				var k2 := (k + 1) % segs
				var a: Vector3 = rings[i][k]
				var b: Vector3 = rings[i][k2]
				var c: Vector3 = rings[i + 1][k2]
				var d: Vector3 = rings[i + 1][k]
				var ca: Color = ring_cols[i][k]
				var cb: Color = ring_cols[i][k2]
				var cc: Color = ring_cols[i + 1][k2]
				var cd: Color = ring_cols[i + 1][k]
				tri(a, b, c, ca, cb, cc, (a + b + c) / 3.0 - mid)
				tri(a, c, d, ca, cc, cd, (a + c + d) / 3.0 - mid)
		if cap_start != CAP_NONE:
			var t0: Vector3 = frame(pts, 0)[0]
			cap(pts[0], -t0, rings[0], ring_cols[0], cap_start, off, bark, wood, segs)
		if cap_end != CAP_NONE:
			var t1: Vector3 = frame(pts, m - 1)[0]
			cap(pts[m - 1], t1, rings[m - 1], ring_cols[m - 1], cap_end, off, bark, wood, segs)

	## Closes a tube end with a fan. CAP_CUT is pale wood, CAP_BARK keeps the bark.
	func cap(center: Vector3, out_dir: Vector3, ring: PackedVector3Array, ring_col: PackedColorArray,
			kind: int, off: float, bark: Color, wood: Color, segs: int) -> void:
		var center_col: Color = (wood * 0.95) if kind == CAP_CUT else bark
		for k in segs:
			var k2 := (k + 1) % segs
			var col_a: Color = ring_col[k]
			var col_b: Color = ring_col[k2]
			if kind == CAP_CUT:
				col_a = cut_color(float(k) / float(segs), off, wood)
				col_b = cut_color(float(k2) / float(segs), off, wood)
			tri(center, ring[k], ring[k2], center_col, col_a, col_b, out_dir)


static func _bark(rng: RandomNumberGenerator) -> Color:
	var tone := BARK_DARK.lerp(BARK_GREY, rng.randf())
	return tone * Color(1.0, 1.0, 1.0).lerp(Color(1.05, 0.98, 0.92), rng.randf())


## Radius of the main axis at u (0 = broken base, 1 = tip).
static func _main_radius(col: Collector, u: float, r_base: float, r_tip: float, lump_off: float, knot: float) -> float:
	var r := lerpf(r_base, r_tip, pow(u, 0.75))
	r *= 1.0 + 0.3 * (col.noise2(u * 5.0, lump_off) - 0.5)
	r += r_base * 0.25 * exp(-pow((u - knot) / 0.025, 2.0))
	return r


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var col := Collector.new()
	for i in Collector.LATTICE_W * Collector.LATTICE_P:
		col.lattice.append(rng.randf())

	# Main axis, lying along x, centred later; its lowest point rests on y = 0.
	var length := rng.randf_range(0.5, 1.5)
	var r_base := rng.randf_range(0.020, 0.032)
	var r_tip := r_base * rng.randf_range(0.10, 0.20)
	var wiggle := length * rng.randf_range(0.04, 0.08)
	var wiggle_f := rng.randf_range(1.2, 2.0)
	var wiggle_p := rng.randf() * TAU
	var wiggle2 := wiggle * rng.randf_range(0.2, 0.45)
	var wiggle2_p := rng.randf() * TAU
	var knot := rng.randf_range(0.2, 0.8)
	var lump_off := rng.randf_range(0.0, 8.0)
	var m_n := 26
	var main_pts := PackedVector3Array()
	var main_r := PackedFloat32Array()
	for i in m_n:
		var u := float(i) / float(m_n - 1)
		var r := _main_radius(col, u, r_base, r_tip, lump_off, knot)
		var z := wiggle * sin(TAU * wiggle_f * u + wiggle_p) + wiggle2 * sin(TAU * wiggle_f * 2.3 * u + wiggle2_p)
		main_pts.append(Vector3(u * length, r, z))
		main_r.append(r)
	col.tube(main_pts, main_r, 10, rng.randf_range(0.0, 20.0), _bark(rng), WOOD_PALE,
			rng.randf_range(0.62, 0.72), CAP_CUT, CAP_BARK)

	# Side branches leave the main axis, leaning forward and up, then fork in two.
	var n_branches := rng.randi_range(3, 6)
	for b in n_branches:
		var ia := rng.randi_range(4, m_n - 8)
		var fm := col.frame(main_pts, ia)
		var ta: Vector3 = fm[0]
		var na: Vector3 = fm[1]
		var nb: Vector3 = fm[2]
		var phi := rng.randf() * TAU
		var side := na * cos(phi) + nb * sin(phi)
		var dir := (ta * rng.randf_range(0.5, 0.9) + side * rng.randf_range(0.6, 1.0) + Vector3.UP * rng.randf_range(0.3, 0.7)).normalized()
		dir.y = maxf(dir.y, 0.2)
		dir = dir.normalized()
		var lb := length * rng.randf_range(0.12, 0.30) * (1.0 - 0.35 * float(ia) / float(m_n - 1))
		var bend := dir.cross(Vector3.UP).normalized() * lb * rng.randf_range(-0.05, 0.05)
		var r_att: float = main_r[ia]
		var r_b0 := r_att * rng.randf_range(0.42, 0.5)
		var r_b1 := r_b0 * rng.randf_range(0.35, 0.5)
		var fork_v := rng.randf_range(0.6, 0.8)
		var m_b := 9
		var b_pts := PackedVector3Array()
		var b_r := PackedFloat32Array()
		for j in m_b:
			var v := fork_v * float(j) / float(m_b - 1)
			b_pts.append(main_pts[ia] + dir * (lb * v) + bend * sin(PI * v))
			b_r.append(lerpf(r_b0, r_b1, v / fork_v))
		col.tube(b_pts, b_r, 8, rng.randf_range(0.0, 20.0), _bark(rng), WOOD_PALE,
				rng.randf_range(0.6, 0.72), CAP_NONE, CAP_BARK)

		# The fork: two twigs leaving the tip in roughly opposite directions.
		var fork_p := b_pts[m_b - 1]
		var fb := col.frame(b_pts, m_b - 1)
		var fdir: Vector3 = fb[0]
		var fa: Vector3 = fb[1]
		var fc: Vector3 = fb[2]
		var phi2 := rng.randf() * TAU
		for t in 2:
			var ph := phi2 + float(t) * PI + rng.randf_range(-0.3, 0.3)
			var tside := fa * cos(ph) + fc * sin(ph)
			var tdir := (fdir * rng.randf_range(0.55, 0.85) + tside * rng.randf_range(0.7, 1.0) + Vector3.UP * rng.randf_range(0.2, 0.5)).normalized()
			tdir.y = maxf(tdir.y, 0.15)
			tdir = tdir.normalized()
			var lt := lb * rng.randf_range(0.35, 0.6)
			var m_t := 7
			var t_pts := PackedVector3Array()
			var t_r := PackedFloat32Array()
			var r_t0: float = b_r[m_b - 1] * rng.randf_range(0.6, 0.78)
			var r_t1 := r_t0 * rng.randf_range(0.15, 0.3)
			var t_bend := tdir.cross(Vector3.UP).normalized() * lt * rng.randf_range(-0.08, 0.08)
			for j in m_t:
				var tv := float(j) / float(m_t - 1)
				t_pts.append(fork_p + tdir * (lt * tv) + t_bend * sin(PI * tv))
				t_r.append(lerpf(r_t0, r_t1, tv))
			var cap_t := CAP_CUT if rng.randf() < 0.3 else CAP_BARK
			col.tube(t_pts, t_r, 6, rng.randf_range(0.0, 20.0), _bark(rng), WOOD_PALE,
					rng.randf_range(0.6, 0.72), CAP_BARK, cap_t)

	# Shift so the object is centred on x, z and rests on y = 0.
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for v in col.verts:
		lo = Vector3(minf(lo.x, v.x), minf(lo.y, v.y), minf(lo.z, v.z))
		hi = Vector3(maxf(hi.x, v.x), maxf(hi.y, v.y), maxf(hi.z, v.z))
	var centre := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
	var tri_count := col.verts.size() / 3
	if tri_count > MAX_TRIANGLES:
		push_warning("branche_morte: %d triangles, budget is %d" % [tri_count, MAX_TRIANGLES])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in col.verts.size():
		st.set_color(col.colors[i])
		st.add_vertex(col.verts[i] - centre)
	st.index()
	st.generate_normals()

	var root := Node3D.new()
	root.name = "DeadBranch"
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	mi.material_override = mat
	root.add_child(mi)
	return root
