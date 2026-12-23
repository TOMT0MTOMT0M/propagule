extends RefCounted
## Prop: a wind-broken tree stump (souche), 30 to 70 cm tall.
## A bark trunk with vertical furrows and a flared base, surface roots, a splintered
## top with a pale cut face, moss on one side and at the foot. Everything comes from the seed.

const RINGS := 20          # height bands on the trunk
const SEGS := 30           # segments around the trunk
const ROOT_STEPS := 8      # steps along each root
const ROOT_SIDES := 6      # sides of each root tube
const ROOT_COUNT_MIN := 4
const ROOT_COUNT_MAX := 6


class Shape:
	var h: float
	var r_base: float
	var r_top: float
	var flare: float
	var ph_a: float
	var ph_b: float
	var ph_c: float
	var amp_a: float
	var amp_b: float
	var grooves: int
	var groove_depth: float
	var groove_wobble: float
	var moss_dir: float
	var teeth: int
	var tooth_phase: float
	var tooth_amp: PackedFloat32Array
	var bark_dark: Color
	var bark_light: Color
	var moss_col: Color
	var heart_col: Color


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var s := Shape.new()
	s.h = rng.randf_range(0.30, 0.70)
	s.r_base = rng.randf_range(0.19, 0.27)
	s.r_top = s.r_base * rng.randf_range(0.72, 0.88)
	s.flare = rng.randf_range(0.06, 0.10)
	s.ph_a = rng.randf() * TAU
	s.ph_b = rng.randf() * TAU
	s.ph_c = rng.randf() * TAU
	s.amp_a = rng.randf_range(0.03, 0.07)
	s.amp_b = rng.randf_range(0.02, 0.05)
	s.grooves = rng.randi_range(14, 22)
	s.groove_depth = rng.randf_range(0.018, 0.030)
	s.groove_wobble = rng.randf() * TAU
	s.moss_dir = rng.randf() * TAU
	s.teeth = rng.randi_range(7, 11)
	s.tooth_phase = rng.randf()
	s.tooth_amp = PackedFloat32Array()
	for _k in s.teeth:
		# Some splinters are broken short, the others stand up to 9 cm.
		if rng.randf() < 0.3:
			s.tooth_amp.append(rng.randf_range(0.002, 0.012))
		else:
			s.tooth_amp.append(rng.randf_range(0.03, 0.09))
	var tint := rng.randf()
	s.bark_dark = Color(0.15, 0.11, 0.08).lerp(Color(0.21, 0.16, 0.11), tint)
	s.bark_light = Color(0.33, 0.28, 0.22).lerp(Color(0.42, 0.36, 0.28), rng.randf())
	s.moss_col = Color(0.20, 0.27, 0.11).lerp(Color(0.27, 0.33, 0.15), rng.randf())
	s.heart_col = Color(0.56, 0.46, 0.34).lerp(Color(0.50, 0.40, 0.30), rng.randf())

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_trunk(st, s)
	_add_cap(st, s, rng)
	var n_roots := rng.randi_range(ROOT_COUNT_MIN, ROOT_COUNT_MAX)
	var root_angle0 := rng.randf() * TAU
	for i in n_roots:
		var ang := root_angle0 + TAU * float(i) / n_roots + rng.randf_range(-0.35, 0.35)
		_add_root(st, s, ang, rng.randf_range(0.17, 0.27), rng.randf_range(0.05, 0.08), rng.randf() * TAU)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Bark"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	mat.metallic = 0.0
	mi.material_override = mat
	var root := Node3D.new()
	root.name = "Stump"
	root.add_child(mi)
	return root


## Adds a triangle with the front face clockwise seen from outside.
## a, b, c are [position, color] pairs; out_dir is the outward hint.
static func _tri(st: SurfaceTool, a: Array, b: Array, c: Array, out_dir: Vector3) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	# Clockwise from outside means the cross product points inward.
	if (pb - pa).cross(pc - pa).dot(out_dir) > 0.0:
		var tmp: Array = b
		b = c
		c = tmp
	for v in [a, b, c]:
		st.set_color(v[1])
		st.add_vertex(v[0])


static func _radius(s: Shape, t: float, th: float) -> float:
	var base_r := lerpf(s.r_base, s.r_top, t)
	var flare := s.flare * exp(-t * 9.0)
	var outline := 1.0 + s.amp_a * sin(2.0 * th + s.ph_a) + s.amp_b * sin(3.0 * th + s.ph_b)
	# Vertical furrows: sharp valleys between rounded ridges, wandering a little with height.
	var g := absf(sin(th * float(s.grooves) * 0.5 + s.groove_wobble + 0.8 * sin(t * 5.0 + s.ph_c)))
	var groove := s.groove_depth * pow(1.0 - g, 4.0)
	var plates := 0.008 * sin(th * 7.0 + t * 3.0 + s.ph_c) * sin(th * 13.0 - t * 5.0)
	return (base_r + flare) * outline - groove + plates


## Splinters on the broken top: sawtooth spikes with sharp walls.
static func _tooth(s: Shape, th: float) -> float:
	var x := fposmod(th / TAU * float(s.teeth) + s.tooth_phase, float(s.teeth))
	var k := mini(int(floor(x)), s.teeth - 1)
	var f := x - float(k)
	return s.tooth_amp[k] * pow(1.0 - f, 2.0)


static func _trunk_point(s: Shape, t: float, th: float) -> Vector3:
	var r := _radius(s, t, th)
	var y := t * s.h + pow(t, 5.0) * _tooth(s, th)
	return Vector3(cos(th) * r, y, sin(th) * r)


static func _bark(s: Shape, t: float, th: float) -> Color:
	var g := absf(sin(th * float(s.grooves) * 0.5 + s.groove_wobble + 0.8 * sin(t * 5.0 + s.ph_c)))
	var groove := pow(1.0 - g, 6.0)
	var mix_v := clampf(0.5 + 0.30 * sin(th * 3.0 + t * 6.0 + s.ph_b) + 0.15 * sin(th * 11.0 - t * 9.0 + s.ph_a), 0.0, 1.0)
	var col := s.bark_dark.lerp(s.bark_light, mix_v) * (1.0 - 0.5 * groove)
	# Moss: on the side facing moss_dir and low on the trunk, patches at the foot all round, a patch near the rim.
	var facing := cos(th - s.moss_dir)
	var side_moss := smoothstep(0.25, 0.9, facing) * clampf(1.0 - t / 0.5, 0.0, 1.0)
	side_moss *= clampf(0.6 + 0.5 * sin(th * 9.0 + t * 14.0 + s.ph_c), 0.0, 1.0)
	var patch := smoothstep(0.35, 0.8, 0.5 + 0.5 * sin(th * 5.0 + s.ph_b + 0.7 * sin(th * 2.0)))
	var foot_moss := clampf(1.0 - t / 0.05, 0.0, 1.0) * patch
	var rim_moss := smoothstep(0.85, 1.0, t) * smoothstep(0.2, 0.9, facing) * 0.5
	var moss := clampf(maxf(side_moss, foot_moss * 0.85) + rim_moss, 0.0, 1.0)
	return col.lerp(s.moss_col, moss * 0.85)


## The trunk: RINGS bands from the ground (t = 0) to the broken rim (t = 1), plus a bottom disc.
static func _add_trunk(st: SurfaceTool, s: Shape) -> void:
	for j in SEGS:
		var th0 := TAU * float(j) / SEGS
		var th1 := TAU * float((j + 1) % SEGS) / SEGS
		var p0 := _trunk_point(s, 0.0, th0)
		var p1 := _trunk_point(s, 0.0, th1)
		_tri(st, [Vector3.ZERO, s.bark_dark], [p0, s.bark_dark], [p1, s.bark_dark], Vector3.DOWN)
	for r in RINGS:
		var t0 := float(r) / RINGS
		var t1 := float(r + 1) / RINGS
		for j in SEGS:
			var th0 := TAU * float(j) / SEGS
			var th1 := TAU * float((j + 1) % SEGS) / SEGS
			var thm := TAU * (float(j) + 0.5) / SEGS
			var out := Vector3(cos(thm), 0.0, sin(thm))
			var p00 := _trunk_point(s, t0, th0)
			var p01 := _trunk_point(s, t0, th1)
			var p10 := _trunk_point(s, t1, th0)
			var p11 := _trunk_point(s, t1, th1)
			var c00 := _bark(s, t0, th0)
			var c01 := _bark(s, t0, th1)
			var c10 := _bark(s, t1, th0)
			var c11 := _bark(s, t1, th1)
			_tri(st, [p00, c00], [p10, c10], [p11, c11], out)
			_tri(st, [p00, c00], [p11, c11], [p01, c01], out)


## Pale cut face: a dished centre, a fan to a ring at 68 % of the radius, and a splintered band up to the rim.
static func _add_cap(st: SurfaceTool, s: Shape, rng: RandomNumberGenerator) -> void:
	var center := Vector3(0.0, s.h - 0.05, 0.0)
	var c_center := s.heart_col * 1.03
	var frac := 0.68 + 0.04 * rng.randf()
	for j in SEGS:
		var th0 := TAU * float(j) / SEGS
		var th1 := TAU * float((j + 1) % SEGS) / SEGS
		var thm := TAU * (float(j) + 0.5) / SEGS
		var in0 := _inner_point(s, frac, th0)
		var in1 := _inner_point(s, frac, th1)
		var ci0 := s.heart_col * (0.92 + 0.08 * sin(th0 * 13.0 + s.ph_a))
		var ci1 := s.heart_col * (0.92 + 0.08 * sin(th1 * 13.0 + s.ph_a))
		var rim0 := _trunk_point(s, 1.0, th0)
		var rim1 := _trunk_point(s, 1.0, th1)
		# The splintered edge shows the fibres: half bark, half pale wood.
		var cr0 := _bark(s, 1.0, th0).lerp(s.heart_col, 0.5)
		var cr1 := _bark(s, 1.0, th1).lerp(s.heart_col, 0.5)
		_tri(st, [center, c_center], [in0, ci0], [in1, ci1], Vector3.UP)
		var band_out := Vector3(cos(thm) * 0.6, 1.0, sin(thm) * 0.6)
		_tri(st, [in0, ci0], [rim0, cr0], [rim1, cr1], band_out)
		_tri(st, [in0, ci0], [rim1, cr1], [in1, ci1], band_out)


static func _inner_point(s: Shape, frac: float, th: float) -> Vector3:
	var r := _radius(s, 1.0, th) * frac
	var y := s.h - 0.03 + 0.008 * sin(th * 5.0 + s.ph_c)
	return Vector3(cos(th) * r, y, sin(th) * r)


## A surface root: a tapered tube leaving the base, arching and diving into the soil.
static func _add_root(st: SurfaceTool, s: Shape, ang: float, length: float, r0: float, wob: float) -> void:
	var dir := Vector3(cos(ang), 0.0, sin(ang))
	var side := Vector3(-dir.z, 0.0, dir.x)
	var start := dir * (s.r_base * 0.55)
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	for j in ROOT_STEPS + 1:
		var u := float(j) / ROOT_STEPS
		spine.append(start + dir * (length * u) + Vector3(0.0, 0.03 + 0.03 * sin(PI * u * 0.9) - 0.05 * u * u, 0.0))
		radii.append(r0 * (1.0 - 0.55 * u) + 0.005 * sin(u * 9.0 + wob))
	for j in ROOT_STEPS:
		for k in ROOT_SIDES:
			var a0 := TAU * float(k) / ROOT_SIDES
			var a1 := TAU * float((k + 1) % ROOT_SIDES) / ROOT_SIDES
			var off0 := side * cos(a0) + Vector3.UP * sin(a0)
			var off1 := side * cos(a1) + Vector3.UP * sin(a1)
			var p00 := spine[j] + off0 * radii[j]
			var p01 := spine[j] + off1 * radii[j]
			var p10 := spine[j + 1] + off0 * radii[j + 1]
			var p11 := spine[j + 1] + off1 * radii[j + 1]
			var c00 := _bark(s, 0.6, ang + a0) * 1.05
			var c01 := _bark(s, 0.6, ang + a1) * 1.05
			var c10 := _bark(s, 0.6, ang + a0) * 1.05
			var c11 := _bark(s, 0.6, ang + a1) * 1.05
			var mid := (spine[j] + spine[j + 1]) * 0.5
			var out1 := (p00 + p10 + p11) / 3.0 - mid
			var out2 := (p00 + p11 + p01) / 3.0 - mid
			_tri(st, [p00, c00], [p10, c10], [p11, c11], out1)
			_tri(st, [p00, c00], [p11, c11], [p01, c01], out2)
