extends RefCounted
## Prop: a fallen feather (plume), 8 to 20 cm, lying on the ground.
## A thin curved shaft with two asymmetric vanes; slits between barb groups.
## Everything is drawn from the seed. Metres, real size, resting on y = 0.

const COLUMNS := 48          # quads along the shaft, per vane
const ROWS := 10             # quads across a vane, from the shaft (0) to the edge (1)
const SHAFT_RINGS := 24      # segments along the shaft
const SHAFT_SIDES := 6       # faces around the shaft
const GROUND_LIFT := 0.0006  # keeps the feather just above y = 0


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "Plume"

	var length := rng.randf_range(0.08, 0.20)
	var bow := rng.randf_range(-0.010, 0.010) * (length / 0.14)  # sideways bow of the shaft
	var curl := rng.randf_range(0.0, 0.010)                       # the tip lifts off the ground
	var palette := rng.randi_range(0, 2)
	var base_col := Color(0.50, 0.50, 0.48)  # grey
	if palette == 1:
		base_col = Color(0.38, 0.26, 0.15)  # brown
	elif palette == 2:
		base_col = Color(0.84, 0.82, 0.77)  # off-white
	base_col = base_col * rng.randf_range(0.92, 1.04)
	var tip_col := Color(0.12, 0.10, 0.09)  # dark tip
	var vane_max := length * rng.randf_range(0.11, 0.14)  # half-width of the wider vane

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_shaft(st, length, bow, curl, base_col, tip_col)
	_add_vane(st, rng, 1.0, length, bow, curl, vane_max, base_col, tip_col)
	_add_vane(st, rng, -1.0, length, bow, curl, vane_max * rng.randf_range(0.6, 0.85), base_col, tip_col)
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # visible from both sides
	mi.material_override = mat
	root.add_child(mi)
	# Random heading on the ground; the shape itself is centred on x, z.
	root.rotation.y = rng.randf_range(0.0, TAU)
	return root


## Point on the shaft centreline, t in [0, 1] from base to tip.
static func _shaft_at(t: float, length: float, bow: float, curl: float) -> Vector3:
	var x := (t - 0.5) * length
	var z := bow * (sin(PI * t) - 2.0 / PI)  # mean offset removed, so the shape is centred
	var y := GROUND_LIFT + curl * t * t
	return Vector3(x, y, z)


## Unit direction of the shaft, flattened on the ground.
static func _flat_tangent(t: float, length: float, bow: float, curl: float) -> Vector3:
	var a := _shaft_at(clampf(t - 0.01, 0.0, 1.0), length, bow, curl)
	var b := _shaft_at(clampf(t + 0.01, 0.0, 1.0), length, bow, curl)
	var d := b - a
	d.y = 0.0
	return d.normalized()


## Radius of the shaft: thick at the base (quill), thin at the tip.
static func _shaft_radius(t: float) -> float:
	return lerpf(0.0014, 0.0004, t)


## Outward direction of the shaft cross-section at angle a.
static func _ring_direction(t: float, a: float, length: float, bow: float, curl: float) -> Vector3:
	var tan := _flat_tangent(t, length, bow, curl)
	var side := Vector3(-tan.z, 0.0, tan.x)
	return side * cos(a) + Vector3.UP * sin(a)


static func _ring_point(t: float, a: float, length: float, bow: float, curl: float) -> Vector3:
	var centre := _shaft_at(t, length, bow, curl)
	return centre + _ring_direction(t, a, length, bow, curl) * _shaft_radius(t)


static func _shaft_colour(t: float, col: Color, tip_col: Color) -> Color:
	var quill := col.lerp(Color(0.80, 0.74, 0.60), 0.4)  # the quill is paler than the vanes
	return quill.lerp(tip_col, smoothstep(0.82, 1.0, t))


## Thin tube around the shaft.
static func _add_shaft(st: SurfaceTool, length: float, bow: float, curl: float, col: Color, tip_col: Color) -> void:
	for k in SHAFT_RINGS:
		var t0 := float(k) / SHAFT_RINGS
		var t1 := float(k + 1) / SHAFT_RINGS
		var tm := (t0 + t1) * 0.5
		var c0 := _shaft_colour(t0, col, tip_col)
		var c1 := _shaft_colour(t1, col, tip_col)
		for s in SHAFT_SIDES:
			var a0 := TAU * float(s) / SHAFT_SIDES
			var a1 := TAU * float(s + 1) / SHAFT_SIDES
			var hint := _ring_direction(tm, (a0 + a1) * 0.5, length, bow, curl)
			var p00 := _ring_point(t0, a0, length, bow, curl)
			var p01 := _ring_point(t0, a1, length, bow, curl)
			var p10 := _ring_point(t1, a0, length, bow, curl)
			var p11 := _ring_point(t1, a1, length, bow, curl)
			_tri(st, p00, p10, p11, c0, c1, c1, hint)
			_tri(st, p00, p11, p01, c0, c1, c0, hint)


## One asymmetric vane on one side of the shaft (side = 1.0 or -1.0).
## The vane is a grid: columns run along the shaft, rows run from the shaft to the edge.
static func _add_vane(st: SurfaceTool, rng: RandomNumberGenerator, side: float,
		length: float, bow: float, curl: float, max_w: float,
		base_col: Color, tip_col: Color) -> void:
	var col := base_col * rng.randf_range(0.93, 1.05)
	# Irregular edge: a random walk along the shaft, so neighbouring columns agree.
	var wob: Array[float] = []
	var streak: Array[float] = []
	var wobble := 1.0
	for i in COLUMNS + 1:
		wobble = clampf(wobble + rng.randf_range(-0.05, 0.05), 0.75, 1.25)
		wob.append(wobble)
		streak.append(rng.randf_range(0.88, 1.08))  # barb bundles run from shaft to edge
	var row_shade: Array[float] = []
	for j in ROWS + 1:
		row_shade.append(rng.randf_range(0.95, 1.05))
	# Slits: gaps between barb groups, cut in from the edge down to slit_row.
	var slit_cols: Array[int] = []
	for k in rng.randi_range(2, 4):
		slit_cols.append(rng.randi_range(COLUMNS / 5, COLUMNS * 9 / 10))
	var slit_row := rng.randi_range(2, 5)

	var pts: Array = []
	var cols: Array = []
	for i in COLUMNS + 1:
		var t := float(i) / COLUMNS
		var centre := _shaft_at(t, length, bow, curl)
		var tan := _flat_tangent(t, length, bow, curl)
		var nrm := Vector3(-tan.z, 0.0, tan.x) * side
		var half := _vane_half_width(t, max_w) * wob[i]
		var prow: Array = []
		var crow: Array = []
		for j in ROWS + 1:
			var f := float(j) / ROWS
			var d := half * f
			# Edge lifts slightly and sweeps toward the tip.
			var p := centre + nrm * d + tan * (d * 0.25) + Vector3(0.0, 0.0012 * f * f, 0.0)
			var shade := streak[i] * row_shade[j] * lerpf(0.6, 1.0, f)  # darker near the shaft
			var c := col.lerp(tip_col, smoothstep(0.72, 1.0, t)) * shade
			c.a = 1.0
			prow.append(p)
			crow.append(c)
		pts.append(prow)
		cols.append(crow)

	for i in COLUMNS:
		for j in ROWS:
			if j >= slit_row and slit_cols.has(i):
				continue
			var pa: Vector3 = pts[i][j]
			var pb: Vector3 = pts[i + 1][j]
			var pc: Vector3 = pts[i + 1][j + 1]
			var pd: Vector3 = pts[i][j + 1]
			var ca: Color = cols[i][j]
			var cb: Color = cols[i + 1][j]
			var cc: Color = cols[i + 1][j + 1]
			var cd: Color = cols[i][j + 1]
			_tri(st, pa, pb, pc, ca, cb, cc, Vector3.UP)
			_tri(st, pa, pc, pd, ca, cc, cd, Vector3.UP)


## Half-width of the vane at t: nothing at the base, widest near 0.38, rounded tip.
static func _vane_half_width(t: float, max_w: float) -> float:
	var rise := smoothstep(0.06, 0.38, t)
	var fall := pow(1.0 - t, 0.6)
	return max_w * rise * fall * 1.3


## Adds one triangle. Godot front faces are clockwise seen from the front, so the
## right-hand normal must point away from the front side: `hint` is the outward side.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color, hint: Vector3) -> void:
	var v1 := b
	var v2 := c
	var k1 := cb
	var k2 := cc
	if (b - a).cross(c - a).dot(hint) > 0.0:
		v1 = c
		v2 = b
		k1 = cc
		k2 = cb
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(k1)
	st.add_vertex(v1)
	st.set_color(k2)
	st.add_vertex(v2)
