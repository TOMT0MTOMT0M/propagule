extends RefCounted
## Prop: verre_poli. A few tumbled glass shards, frosted by millennia of erosion,
## half sunk in the soil. One file, everything drawn from the seed.
## Metres, real size. y = 0 is the ground surface: the buried part sits below it.

const RINGS := 10
const SEGS := 14
const MAX_LUMPS := 4
const MILK := Color(0.86, 0.88, 0.85)
const PALETTE: Array[Color] = [
	Color(0.20, 0.36, 0.26),  # bottle green
	Color(0.62, 0.38, 0.14),  # amber
	Color(0.58, 0.72, 0.76),  # pale blue
]


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "VerrePoli"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lumps := rng.randi_range(2, MAX_LUMPS)
	var spread := rng.randf_range(0.022, 0.034)  # how far shards scatter from the centre, m
	for i in lumps:
		var origin := Vector3(
			rng.randf_range(-spread, spread),
			0.0,
			rng.randf_range(-spread, spread))
		var radius := rng.randf_range(0.018, 0.036)
		_add_lump(st, rng, origin, radius)

	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.55
	mat.metallic = 0.0
	mat.metallic_specular = 0.35
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	root.add_child(mi)
	return root


## One broken shard: a squashed, lumpy ellipsoid with a flat broken top,
## tilted at random and sunk partly under the ground.
static func _add_lump(st: SurfaceTool, rng: RandomNumberGenerator, origin: Vector3, radius: float) -> void:
	var ry := radius * rng.randf_range(0.6, 0.85)
	var sink := ry * rng.randf_range(0.1, 0.45)
	var center := Vector3(origin.x, -sink, origin.z)
	var rot := Basis.from_euler(Vector3(
		rng.randf_range(-0.25, 0.25),
		rng.randf_range(0.0, TAU),
		rng.randf_range(-0.25, 0.25)))
	var cut_h := ry * rng.randf_range(0.45, 0.75)
	var jitter := rng.randf_range(0.9, 1.08)
	var pick: Color = PALETTE[rng.randi_range(0, PALETTE.size() - 1)]
	var base := Color(pick.r * jitter, pick.g * jitter, pick.b * jitter, 1.0)
	var p1 := rng.randf_range(0.0, TAU)
	var p2 := rng.randf_range(0.0, TAU)
	var p3 := rng.randf_range(0.0, TAU)

	var pts: Array = []
	var cols: Array = []
	for r in RINGS + 1:
		var phi := float(r) / RINGS * PI
		var row_p: Array = []
		var row_c: Array = []
		for s in SEGS + 1:
			var th := float(s) / SEGS * TAU
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			# Irregular surface: two wobbles of different scale, so no shard is a perfect ellipsoid.
			var k := 1.0 + 0.10 * sin(3.0 * d.x + p1) * sin(4.0 * d.z + p2) + 0.05 * sin(7.0 * d.y + 5.0 * d.x + p3)
			var local := Vector3(d.x * radius * k, d.y * ry * k, d.z * radius * k)
			local.y = minf(local.y, cut_h)  # broken top: flat cut
			row_p.append(center + rot * local)
			# Frosted, mottled: milky patches over the base tint, slightly translucent.
			var m := 0.5 + 0.5 * sin(9.0 * d.x + p2) * sin(11.0 * d.z + p3)
			var vcol := base.lerp(MILK, 0.08 + 0.24 * m)
			vcol.a = 0.86 + 0.10 * m
			row_c.append(vcol)
		pts.append(row_p)
		cols.append(row_c)

	for r in RINGS:
		for s in SEGS:
			var a: Vector3 = pts[r][s]
			var b: Vector3 = pts[r][s + 1]
			var c: Vector3 = pts[r + 1][s + 1]
			var d2: Vector3 = pts[r + 1][s]
			var ca: Color = cols[r][s]
			var cb: Color = cols[r][s + 1]
			var cc: Color = cols[r + 1][s + 1]
			var cd: Color = cols[r + 1][s]
			_emit_tri(st, a, ca, c, cc, b, cb, center)
			_emit_tri(st, a, ca, d2, cd, c, cc, center)


## Adds one triangle with Godot's front face (clockwise seen from the front).
## The winding is checked against the shard centre, so the outside is always the front.
static func _emit_tri(st: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color, center: Vector3) -> void:
	var n := (c - a).cross(b - a)  # normal of a clockwise-from-front triangle
	if n.length_squared() < 1e-12:
		return  # degenerate (poles, flat cut): nothing to draw
	var centroid := (a + b + c) / 3.0
	if n.dot(centroid - center) < 0.0:
		# Wrong side: swap the two last corners.
		var tp := b
		var tc := cb
		b = c
		cb = cc
		c = tp
		cc = tc
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)
