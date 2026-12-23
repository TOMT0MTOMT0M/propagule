extends RefCounted
## Prop: a conifer cone fallen on its side, 6 to 12 cm, open spiral scales, brown.
## One file, no dependency on the rest of the game, everything drawn from the seed.

const RINGS := 44        # quads along the axis
const SEGS := 30         # quads around the axis (44 * 30 * 2 = 2640 triangles)
const SCALE_ROWS := 14   # scale rows along the length
const SCALE_COLS := 13   # scale columns around (visible spirals)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "ConeConifere"

	# Dimensions in metres. The axis lies along X, the cone rests on its flank.
	var length := rng.randf_range(0.06, 0.12)
	var rmax := length * rng.randf_range(0.2, 0.26)
	var squash := rng.randf_range(0.86, 0.96)
	var bend := rng.randf_range(-0.05, 0.05) * length
	var phase := rng.randf_range(0.0, TAU)
	var spiral_shift := rng.randi_range(2, 4)
	var scale_amp := rmax * rng.randf_range(0.15, 0.25)

	# Per-scale random values: how far it lifts and how light it is.
	var amp_tab := PackedFloat32Array()
	var tint_tab := PackedFloat32Array()
	for i in SCALE_ROWS * SCALE_COLS:
		amp_tab.append(rng.randf_range(0.7, 1.3))
		tint_tab.append(rng.randf())

	var dark := Color(0.20, 0.13, 0.08)
	var mid := Color(0.34, 0.22, 0.13)
	var light := Color(0.55, 0.40, 0.24)

	var axis_pts: Array[Vector3] = []
	var pts: Array = []
	var colors_rows: Array = []
	for r in RINGS + 1:
		var t := float(r) / RINGS
		var env := maxf(sin(PI * pow(t, 0.85)), 0.0)
		var base_r := rmax * pow(env, 0.6) * (1.0 - 0.2 * t)
		var x := (t - 0.5) * length
		var cy := bend * sin(PI * t)
		axis_pts.append(Vector3(x, cy, 0.0))
		var row_p: Array = []
		var row_c: Array = []
		for s in SEGS + 1:
			var u := float(s) / SEGS
			var th := u * TAU
			# Position on the scale lattice: a along the length, b around (spiral shift per row).
			var a := t * SCALE_ROWS
			var b := u * SCALE_COLS + a * spiral_shift
			var ca: float = a - floorf(a)   # 0 at the scale base, 1 at its free edge
			var cb: float = b - floorf(b)   # 0 at a gap between scales, 1 at its centre
			var idx: int = posmod(int(floorf(a)), SCALE_ROWS) * SCALE_COLS + posmod(int(floorf(b)), SCALE_COLS)
			var amp_s: float = scale_amp * amp_tab[idx]
			# Rounded across the scale, lifted and gaping at the free edge.
			var across := pow(maxf(sin(PI * cb), 0.0), 0.6)
			var lift := smoothstep(0.0, 0.3, ca) * (1.0 - 0.5 * smoothstep(0.75, 1.0, ca)) + 0.6 * pow(ca, 4.0)
			var h := amp_s * across * lift * pow(env, 0.6)
			# Slight lumps and a lean, so no two sections are alike.
			var irr := 1.0 + 0.05 * sin(3.0 * th + phase) * sin(6.0 * t + phase) + 0.03 * cos(th - phase)
			var rad := (base_r + h) * irr
			var p := Vector3(x, cy + rad * squash * cos(th), rad * sin(th))
			# Colour: scale tint, lighter free edges, mottling, darker underside and base.
			var shade: float = tint_tab[idx]
			var col := dark.lerp(mid, shade)
			col = col.lerp(light, 0.35 * pow(ca, 3.0))
			col = col * (0.92 + 0.12 * sin(5.0 * th + 7.0 * t + phase))
			col = col * (0.8 + 0.2 * (cos(th) * 0.5 + 0.5))
			col = col * (0.85 + 0.15 * t)
			row_p.append(p)
			row_c.append(col)
		pts.append(row_p)
		colors_rows.append(row_c)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in RINGS:
		var axis_mid: Vector3 = (axis_pts[r] + axis_pts[r + 1]) * 0.5
		for s in SEGS:
			var p_a: Vector3 = pts[r][s]
			var p_b: Vector3 = pts[r][s + 1]
			var p_c: Vector3 = pts[r + 1][s + 1]
			var p_d: Vector3 = pts[r + 1][s]
			var c_a: Color = colors_rows[r][s]
			var c_b: Color = colors_rows[r][s + 1]
			var c_c: Color = colors_rows[r + 1][s + 1]
			var c_d: Color = colors_rows[r + 1][s]
			_add_tri(st, p_a, c_a, p_b, c_b, p_c, c_c, axis_mid)
			_add_tri(st, p_a, c_a, p_c, c_c, p_d, c_d, axis_mid)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# Rest on y = 0, centred on x and z.
	var box := mesh.get_aabb()
	mi.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.8
	mi.material_override = mat
	root.add_child(mi)
	root.rotation.y = rng.randf() * TAU
	return root


## Adds one triangle, wound clockwise as seen from outside (Godot front face).
## The right-hand normal must point towards the axis, which is inside the cone.
static func _add_tri(st: SurfaceTool, p0: Vector3, c0: Color, p1: Vector3, c1: Color, p2: Vector3, c2: Color, axis_pt: Vector3) -> void:
	var normal := (p1 - p0).cross(p2 - p0)
	var centre := (p0 + p1 + p2) / 3.0
	if normal.dot(centre - axis_pt) > 0.0:
		var tp := p1
		p1 = p2
		p2 = tp
		var tc := c1
		c1 = c2
		c2 = tc
	st.set_color(c0)
	st.add_vertex(p0)
	st.set_color(c1)
	st.add_vertex(p1)
	st.set_color(c2)
	st.add_vertex(p2)
