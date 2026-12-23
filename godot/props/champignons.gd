extends RefCounted
## Champignons: a small clump of 3 to 7 mushrooms on the ground.
## Each one: a bulbous stem that bends a little, a domed cap with a wavy rim,
## and an underside split into gill strips. Everything drawn from the seed.
## Units: meters, real size (3 to 9 cm tall), bases on y = 0. Well under 3 000 triangles.

const DOME_RINGS := 6
const STEM_RINGS := 3
const SEGS := 20
const SOIL := Color(0.30, 0.24, 0.18)
const PALETTE := [
	Color(0.80, 0.72, 0.56),  # beige
	Color(0.42, 0.30, 0.19),  # brown
	Color(0.70, 0.50, 0.24),  # ochre
]


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "Champignons"

	# First pass: sizes and positions, so the clump can be centred on x and z.
	var specs: Array[Dictionary] = []
	var count := rng.randi_range(3, 7)
	for i in count:
		var h := rng.randf_range(0.03, 0.09)
		var cap_r := h * rng.randf_range(0.36, 0.5)
		var pos := _place(rng, specs, cap_r)
		specs.append({"h": h, "cap_r": cap_r, "pos": pos, "yaw": rng.randf() * TAU})
	var centre := Vector2.ZERO
	for sp in specs:
		var q: Vector2 = sp["pos"]
		centre += q
	centre /= float(count)

	# Second pass: build every mushroom into one surface.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sp in specs:
		var q: Vector2 = sp["pos"]
		var yaw: float = sp["yaw"]
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x - centre.x, 0.0, q.y - centre.y))
		var h: float = sp["h"]
		var cap_r: float = sp["cap_r"]
		_mushroom(st, rng, xf, h, cap_r)
	st.index()
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	mi.material_override = mat
	root.add_child(mi)
	return root


## Picks a spot in a small disc that does not sit on top of an earlier mushroom.
static func _place(rng: RandomNumberGenerator, specs: Array[Dictionary], cap_r: float) -> Vector2:
	var p := Vector2.ZERO
	for _attempt in 20:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.035
		p = Vector2(cos(a), sin(a)) * d
		var clear := true
		for sp in specs:
			var q: Vector2 = sp["pos"]
			var other_r: float = sp["cap_r"]
			if p.distance_to(q) < (cap_r + other_r) * 0.8:
				clear = false
				break
		if clear:
			break
	return p


static func _mushroom(st: SurfaceTool, rng: RandomNumberGenerator, xf: Transform3D, h: float, cap_r: float) -> void:
	var stem_h := h * rng.randf_range(0.5, 0.62)
	var stem_r := h * rng.randf_range(0.07, 0.10)
	var bend := h * rng.randf_range(-0.10, 0.10)
	var cap_h := h - stem_h
	var cap_base := stem_h
	var stem_top := stem_h + 0.2 * cap_h  # stem runs up into the cap so the underside closes
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var p3 := rng.randf() * TAU
	var p4 := rng.randf() * TAU

	# Colours: one palette tone, nudged toward a neighbour, with a little brightness jitter.
	var cap_tint: Color = PALETTE[rng.randi_range(0, PALETTE.size() - 1)]
	var other: Color = PALETTE[rng.randi_range(0, PALETTE.size() - 1)]
	cap_tint = cap_tint.lerp(other, rng.randf() * 0.35) * rng.randf_range(0.9, 1.08)
	var stem_tint := cap_tint.lerp(Color(0.86, 0.82, 0.72), 0.2) * 0.85
	var gill_dark := cap_tint.lerp(Color(0.35, 0.27, 0.18), 0.5)
	var gill_light := cap_tint.lerp(Color(0.95, 0.92, 0.84), 0.35)

	# Stem: rings from the ground (t = 0) to the top, bulb at the base, slight bend.
	var stem: Array = []
	var stem_cols: Array = []
	for r in STEM_RINGS + 1:
		var t := float(r) / STEM_RINGS
		var y := stem_top * t
		var cx := bend * t * t
		var rad := stem_r * (0.8 + 0.2 * (1.0 - t)) \
			+ stem_r * 0.4 * pow(maxf(0.0, 1.0 - t * 4.0), 2.0) \
			+ stem_r * 0.25 * pow(t, 8.0)
		var row: Array = []
		for s in SEGS + 1:
			var th := float(s) / SEGS * TAU
			var k := 1.0 + 0.06 * sin(2.0 * th + p3) * (0.5 + 0.5 * sin(t * 5.0 + p2))
			row.append(Vector3(cx + cos(th) * rad * k, y, sin(th) * rad * k))
		stem.append(row)
		stem_cols.append(stem_tint.lerp(SOIL, 0.35 * pow(1.0 - t, 3.0)) * (0.92 + 0.08 * t))

	var stem_inside := Vector3(bend * 0.25, stem_top * 0.5, 0.0)
	for r in STEM_RINGS:
		var c0: Color = stem_cols[r]
		var c1: Color = stem_cols[r + 1]
		for s in SEGS:
			_tri(st, xf, stem[r][s], stem[r][s + 1], stem[r + 1][s + 1], c0, c0, c1, stem_inside)
			_tri(st, xf, stem[r][s], stem[r + 1][s + 1], stem[r + 1][s], c0, c1, c1, stem_inside)

	# Foot: a flat disc at y = 0, darker soil tone.
	var foot := SOIL * 0.95
	for s in SEGS:
		_tri(st, xf, Vector3.ZERO, stem[0][s], stem[0][s + 1], foot, foot, foot,
			Vector3(0.0, 0.01 * h, 0.0))

	# Cap: dome from apex (r = 0) to rim (r = DOME_RINGS), lumpy, wavy margin.
	var dome: Array = []
	var dome_cols: Array = []
	for r in DOME_RINGS + 1:
		var v := float(r) / DOME_RINGS
		var phi := v * PI * 0.5
		var row: Array = []
		var crow: Array = []
		for s in SEGS + 1:
			var th := float(s) / SEGS * TAU
			var k := 1.0 + 0.05 * sin(3.0 * th + p1) + 0.03 * sin(5.0 * th + p2) \
				+ 0.02 * sin(8.0 * th + p3) * sin(phi)
			var rr := cap_r * sin(phi) * k
			# Wavy margin, and the rim droops a little so the gills show from the side.
			var y := cap_base + cap_h * cos(phi) + cap_h * 0.12 * pow(sin(phi), 4.0) * sin(3.0 * th + p4) \
				- cap_h * 0.10 * pow(sin(phi), 6.0)
			var p := Vector3(bend + cos(th) * rr, y, sin(th) * rr)
			row.append(p)
			var blot := 0.5 + 0.5 * sin(p.x * 140.0 + p1) * sin(p.z * 120.0 + p2)
			crow.append(cap_tint * (0.93 + 0.07 * blot) * (0.92 + 0.08 * v))
		dome.append(row)
		dome_cols.append(crow)

	var dome_inside := Vector3(bend, cap_base + cap_h * 0.3, 0.0)
	for r in DOME_RINGS:
		for s in SEGS:
			var ca: Color = dome_cols[r][s]
			var cb: Color = dome_cols[r][s + 1]
			var cc: Color = dome_cols[r + 1][s + 1]
			var cd: Color = dome_cols[r + 1][s]
			_tri(st, xf, dome[r][s], dome[r][s + 1], dome[r + 1][s + 1], ca, cb, cc, dome_inside)
			_tri(st, xf, dome[r][s], dome[r + 1][s + 1], dome[r + 1][s], ca, cc, cd, dome_inside)

	# Underside: from the stem top (inner ring) out to the rim, in alternating gill strips.
	var under_inside := Vector3(bend, cap_base + cap_h * 0.5, 0.0)
	for s in SEGS:
		var g: Color = gill_dark if s % 2 == 0 else gill_light
		var ci := g * 0.9
		var ai: Vector3 = stem[STEM_RINGS][s]
		var bi: Vector3 = stem[STEM_RINGS][s + 1]
		var ao: Vector3 = dome[DOME_RINGS][s]
		var bo: Vector3 = dome[DOME_RINGS][s + 1]
		_tri(st, xf, ai, bi, bo, ci, ci, g, under_inside)
		_tri(st, xf, ai, bo, ao, ci, g, g, under_inside)


## Emits one triangle in world space (after xf). Winding is fixed so the front face
## (clockwise in Godot) points away from `inside`, a point inside the solid.
static func _tri(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color, inside: Vector3) -> void:
	var wa := xf * a
	var wb := xf * b
	var wc := xf * c
	var wi := xf * inside
	var n := (wc - wa).cross(wb - wa)
	if n.length_squared() < 1e-18:
		return  # degenerate, e.g. at the cap apex
	var out := (wa + wb + wc) / 3.0 - wi
	if n.dot(out) < 0.0:
		st.set_color(ca)
		st.add_vertex(wa)
		st.set_color(cc)
		st.add_vertex(wc)
		st.set_color(cb)
		st.add_vertex(wb)
	else:
		st.set_color(ca)
		st.add_vertex(wa)
		st.set_color(cb)
		st.add_vertex(wb)
		st.set_color(cc)
		st.add_vertex(wc)
