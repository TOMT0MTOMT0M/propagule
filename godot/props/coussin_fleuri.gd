extends RefCounted
## Procedural prop: a cushion plant of a high alpine species.
## A tight dome of small rosettes, dotted with five-petalled flowers.
## Everything is drawn from the seed. Metres, real size (about 10 to 24 cm wide,
## 4 to 8 cm high), resting on y = 0. Thin leaves and petals are double-sided.

const DOME_RINGS := 10
const DOME_SEGS := 24
const CENTER_LOW := 0.35  # interior point used to orient the dome normals outward


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "CoussinFleuri"

	# Overall size: half width rx, half depth rz, dome height h.
	var rx := rng.randf_range(0.05, 0.115)
	var rz := rx * rng.randf_range(0.75, 1.0)
	var h := rng.randf_range(0.035, 0.06)
	# Phases of the irregular bumps, different for every seed.
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var ph3 := rng.randf() * TAU
	var amp := rng.randf_range(0.04, 0.08)
	var base_col := Color(0.14, 0.2, 0.12).lerp(Color(0.2, 0.24, 0.14), rng.randf())
	var top_col := Color(0.27, 0.34, 0.19)
	var dead_col := Color(0.3, 0.23, 0.15)
	var center_ref := Vector3(0.0, h * CENTER_LOW, 0.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Dome surface at (th around, phi from the top 0 down to the equator PI/2).
	# Every term is periodic in th (integer frequencies), so the seam stays closed.
	var surf := func(th: float, phi: float) -> Vector3:
		var s := pow(sin(phi), 0.55)
		var c := cos(phi)
		var bump := 0.5 * sin(3.0 * th + ph1) + 0.3 * sin(2.0 * th + ph2) + 0.2 * sin(5.0 * th + ph3)
		var k_r := 1.0 + amp * bump * (0.5 + 0.5 * sin(phi)) + 0.02 * sin(11.0 * th + 2.0 * ph1) * cos(5.0 * phi + ph2)
		var k_h := 1.0 + amp * 0.6 * bump * c + 0.02 * cos(7.0 * th + ph3) * sin(4.0 * phi + ph1)
		return Vector3(rx * s * cos(th) * k_r, h * pow(c, 0.7) * k_h, rz * s * sin(th) * k_r)

	# Dome colour: lighter on top, some dead brown patches, small tint variation.
	var dome_color := func(th: float, phi: float) -> Color:
		var up := cos(phi)
		var col: Color = base_col.lerp(top_col, pow(up, 1.5))
		var dead := clampf(0.5 + 0.5 * sin(4.0 * th + ph2) * cos(3.0 * phi + ph1) - 0.35, 0.0, 1.0)
		col = col.lerp(dead_col, dead * 0.6)
		var jit := 0.92 + 0.08 * sin(9.0 * th + ph3) * cos(6.0 * phi)
		return col * jit

	# Dome grid: pts[i][j], i from pole (0) to equator, j around (seam duplicated).
	var pts: Array = []
	var cols: Array = []
	for i in DOME_RINGS + 1:
		var phi := (float(i) / DOME_RINGS) * (PI * 0.5)
		var row: Array = []
		var crow: Array = []
		for j in DOME_SEGS + 1:
			var th := (float(j) / DOME_SEGS) * TAU
			var p: Vector3 = surf.call(th, phi)
			row.append(p)
			crow.append(dome_color.call(th, phi))
		pts.append(row)
		cols.append(crow)

	for i in DOME_RINGS:
		for j in DOME_SEGS:
			var v0: Vector3 = pts[i][j]
			var v1: Vector3 = pts[i][j + 1]
			var v2: Vector3 = pts[i + 1][j + 1]
			var v3: Vector3 = pts[i + 1][j]
			var k0: Color = cols[i][j]
			var k1: Color = cols[i][j + 1]
			var k2: Color = cols[i + 1][j + 1]
			var k3: Color = cols[i + 1][j]
			var hint := (v0 + v1 + v2 + v3) * 0.25 - center_ref
			_tri(st, v0, v1, v2, k0, k1, k2, hint)
			_tri(st, v0, v2, v3, k0, k2, k3, hint)

	# Flat underside (hidden from above, closes the mesh).
	var under := Color(0.2, 0.16, 0.11)
	for j in DOME_SEGS:
		_tri(st, Vector3.ZERO, pts[DOME_RINGS][j + 1], pts[DOME_RINGS][j], under, under, under, Vector3.DOWN)

	# Rosettes: small clusters of blades standing on the dome.
	var n_ros := rng.randi_range(34, 44)
	for r in n_ros:
		var th_r := rng.randf() * TAU
		var phi_r := rng.randf_range(0.04, 1.3)
		var p: Vector3 = surf.call(th_r, phi_r)
		var n := (p - center_ref).normalized()
		var t1 := n.cross(Vector3.UP)
		if t1.length() < 0.2:
			t1 = n.cross(Vector3.RIGHT)
		t1 = t1.normalized()
		var t2 := n.cross(t1)
		var ros_r := rng.randf_range(0.0065, 0.011)
		var leaf_base := Color(0.2, 0.36, 0.2).lerp(Color(0.3, 0.42, 0.24), rng.randf())
		var leaf_tip := leaf_base.lerp(Color(0.5, 0.52, 0.32), rng.randf_range(0.1, 0.4))
		var n_leaf := rng.randi_range(8, 11)
		var a_off := rng.randf() * TAU
		for k in n_leaf:
			var a := a_off + (float(k) + rng.randf_range(-0.3, 0.3)) * TAU / n_leaf
			var d := t1 * cos(a) + t2 * sin(a)
			var lift := rng.randf_range(0.3, 0.7)
			var dir := (n * lift + d).normalized()
			var side := d.cross(n).normalized()
			var len_l := ros_r * rng.randf_range(0.8, 1.25)
			var w0 := rng.randf_range(0.0008, 0.0015)
			var b := p + n * 0.0004
			var m := b + dir * (len_l * 0.5) + n * (len_l * 0.04)
			var bl := b - side * w0
			var br := b + side * w0
			var ml := m - side * w0 * 0.6
			var mr := m + side * w0 * 0.6
			var tip := b + dir * len_l
			var dark := leaf_base * 0.8
			var hint_l := side.cross(dir)
			_tri(st, bl, br, mr, dark, dark, leaf_base, hint_l)
			_tri(st, bl, mr, ml, dark, leaf_base, leaf_base, hint_l)
			_tri(st, ml, mr, tip, leaf_base, leaf_base, leaf_tip, hint_l)

	# Flowers: five petals and a yellow heart, 10 to 30 of them.
	var n_flow := rng.randi_range(10, 30)
	var core := Color(0.98, 0.8, 0.18)
	for f in n_flow:
		var th_f := rng.randf() * TAU
		var phi_f := rng.randf_range(0.12, 1.2)
		var p: Vector3 = surf.call(th_f, phi_f)
		var n := (p - center_ref).normalized()
		var t1 := n.cross(Vector3.UP)
		if t1.length() < 0.2:
			t1 = n.cross(Vector3.RIGHT)
		t1 = t1.normalized()
		var t2 := n.cross(t1)
		var c0 := p + n * 0.0015
		var rad := rng.randf_range(0.0045, 0.0065)
		var pick := rng.randi() % 3
		var petal: Color
		if pick == 0:
			petal = Color(0.92, 0.46, 0.63)   # rose
		elif pick == 1:
			petal = Color(0.6, 0.4, 0.92)     # violet
		else:
			petal = Color(0.95, 0.94, 0.9)    # white
		var petal_in := petal.lerp(Color(0.98, 0.9, 0.5), 0.25)
		var phase := rng.randf() * TAU
		for q in 5:
			var a_p := phase + float(q) * TAU / 5.0 + rng.randf_range(-0.12, 0.12)
			var rd := t1 * cos(a_p) + t2 * sin(a_p)
			var side_p := rd.cross(n).normalized()
			var lp := rad * rng.randf_range(0.85, 1.0)
			var wp := lp * rng.randf_range(0.38, 0.5)
			var inner := c0 + rd * (rad * 0.15)
			var outer := c0 + rd * (lp * 0.62) + n * (lp * 0.12)
			var pl := outer + side_p * wp
			var pr := outer - side_p * wp
			var tip_p := c0 + rd * lp + n * (lp * 0.08)
			_tri(st, inner, pl, tip_p, petal_in, petal, petal, n)
			_tri(st, inner, tip_p, pr, petal_in, petal, petal, n)
		var cc := c0 + n * 0.0012
		var ring_r := rad * 0.25
		for q in 5:
			var a1 := phase + float(q) * TAU / 5.0
			var a2 := phase + float(q + 1) * TAU / 5.0
			var v1 := cc + (t1 * cos(a1) + t2 * sin(a1)) * ring_r
			var v2 := cc + (t1 * cos(a2) + t2 * sin(a2)) * ring_r
			_tri(st, cc, v1, v2, core, core, core, n)

	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	root.add_child(mi)
	return root


## Adds one triangle, wound clockwise as seen from the side `hint` points to (Godot front face).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, hint: Vector3) -> void:
	var front := (b - a).cross(c - a).dot(hint) < 0.0
	if not front:
		var tp := b
		b = c
		c = tp
		var tc := cb
		cb = cc
		cc = tc
	_vtx(st, a, ca)
	_vtx(st, b, cb)
	_vtx(st, c, cc)


static func _vtx(st: SurfaceTool, p: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(p)
