extends RefCounted
## Prop: two to four bleached bones lying on the ground. One long bone with
## swollen, rounded ends, plus one or two curved ribs. Built from swept tubes.
## One file, no dependency on the rest of the game, everything drawn from the seed.
## Units: metres, real size. Resting on y = 0.

const IVORY := Color(0.80, 0.75, 0.64)
const GREY := Color(0.52, 0.50, 0.46)
const STAIN := Color(0.38, 0.32, 0.24)
const BONE_SIDES := 14
const RIB_SIDES := 10
const BONE_RINGS := 36
const RIB_RINGS := 20


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "BleachedBones"

	# Three vertices per triangle, in local metres, before the final shift to y = 0.
	var tris := PackedVector3Array()

	# Colour phases first, so the stains depend only on the seed.
	var colour_ph := PackedFloat64Array()
	for i in 4:
		colour_ph.append(rng.randf() * TAU)

	# Long bone: 14 to 22 cm, slight bow, slightly different ends, lying flat.
	var bone_len := rng.randf_range(0.14, 0.22)
	var bow := rng.randf_range(0.003, 0.010) * (1.0 if rng.randf() < 0.5 else -1.0)
	var shaft := rng.randf_range(0.0090, 0.0110)
	var bulb_a := rng.randf_range(0.014, 0.019)
	var bulb_b := rng.randf_range(0.014, 0.019)
	var ell := rng.randf_range(0.78, 0.92)
	var bone_turn := rng.randf_range(-PI, PI)
	var bone_ph := PackedFloat64Array()
	for i in 3:
		bone_ph.append(rng.randf() * TAU)
	var bone_rot := Basis(Vector3.UP, bone_turn)
	var bone_centres: Array = []
	var bone_radii := PackedFloat64Array()
	for i in BONE_RINGS + 1:
		# Cosine spacing: more rings near the rounded ends.
		var s := 0.5 - 0.5 * cos(PI * float(i) / BONE_RINGS)
		var e := minf(s, 1.0 - s) * bone_len  # distance to the nearest end, metres
		var bulb := bulb_a if s < 0.5 else bulb_b
		var swell := 1.0 - smoothstep(0.012, 0.05, e)
		var prof := lerpf(shaft, bulb, swell)
		var lump := 1.0 + 0.06 * sin(s * 17.0 + bone_ph[0]) + 0.035 * sin(s * 41.0 + bone_ph[1])
		bone_radii.append(minf(prof, _cap(e, bulb)) * lump)
		var local := Vector3((s - 0.5) * bone_len, 0.0, bow * 4.0 * s * (1.0 - s))
		bone_centres.append(bone_rot * local)
	_sweep(tris, bone_centres, bone_radii, BONE_SIDES, ell, bone_ph[2], 0.05)

	# One or two curved ribs, beside the bone, each a tapered arc.
	var ribs := 2 if rng.randf() < 0.6 else 1
	for k in ribs:
		var rib_len := rng.randf_range(0.10, 0.14)
		var sweep_ang := rng.randf_range(1.3, 1.9)
		var rad := rib_len / sweep_ang
		var side_sign := 1.0 if k == 0 else -1.0
		var offset := Vector3(rng.randf_range(-0.04, 0.04), 0.0, side_sign * rng.randf_range(0.08, 0.10))
		var rib_rot := Basis(Vector3.UP, side_sign * rng.randf_range(0.2, 0.6) + (0.0 if k == 0 else PI))
		var rib_wph := rng.randf() * TAU
		var rib_centres: Array = []
		var rib_radii := PackedFloat64Array()
		for i in RIB_RINGS + 1:
			var s := float(i) / RIB_RINGS
			var a := s * sweep_ang
			var local := Vector3(rad * sin(a), 0.0, rad * (1.0 - cos(a)))
			rib_centres.append(rib_rot * local + offset)
			var taper := lerpf(0.0085, 0.0030, s)
			var e := minf(s, 1.0 - s) * rib_len
			rib_radii.append(minf(taper, _cap(e, 0.0045)))
		_sweep(tris, rib_centres, rib_radii, RIB_SIDES, 0.9, rib_wph, 0.08)

	_finish(root, tris, colour_ph)
	return root


## Rounded end: radius 0 at the tip, full radius `big` at distance `big` from it.
static func _cap(e: float, big: float) -> float:
	var q := minf(e / big, 1.0)
	return big * sqrt(maxf(0.0, 1.0 - (1.0 - q) * (1.0 - q)))


## Sweeps a tube along the centre points; the ends close on themselves (radius 0).
static func _sweep(tris: PackedVector3Array, centres: Array, radii: PackedFloat64Array,
		sides: int, ell: float, wph: float, wob: float) -> void:
	var n_rings := centres.size()
	var rings: Array = []
	for i in n_rings:
		var c: Vector3 = centres[i]
		var t: Vector3 = centres[mini(i + 1, n_rings - 1)] - centres[maxi(i - 1, 0)]
		t = t.normalized()
		var side: Vector3 = t.cross(Vector3.UP)
		if side.length() < 0.001:
			side = t.cross(Vector3.RIGHT)
		side = side.normalized()
		var up2: Vector3 = side.cross(t).normalized()
		var r: float = radii[i]
		var ring := PackedVector3Array()
		for j in sides + 1:
			var th := float(j) / sides * TAU
			# Uneven surface: lumps that shift slowly along the length.
			var k := 1.0 + wob * sin(3.0 * th + wph + 0.45 * i) + 0.5 * wob * sin(5.0 * th - 0.7 * i + wph * 1.3)
			ring.append(c + (side * cos(th) + up2 * sin(th) * ell) * r * k)
		rings.append(ring)
	for i in n_rings - 1:
		var mid: Vector3 = (centres[i] + centres[i + 1]) * 0.5
		for j in sides:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][j + 1]
			var c2: Vector3 = rings[i + 1][j + 1]
			var d: Vector3 = rings[i + 1][j]
			_tri(tris, a, c2, b, mid)
			_tri(tris, a, d, c2, mid)


## Adds one triangle, wound clockwise seen from outside (Godot front face).
static func _tri(tris: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, centre: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return  # degenerate (pole): nothing to draw
	var outward := (a + b + c) / 3.0 - centre
	if n.dot(outward) > 0.0:
		# Right-hand normal must point inward for a clockwise-from-outside face.
		tris.append(a)
		tris.append(c)
		tris.append(b)
	else:
		tris.append(a)
		tris.append(b)
		tris.append(c)


## Shifts the whole prop onto the ground and centres it in x and z, then builds the mesh.
static func _finish(root: Node3D, tris: PackedVector3Array, ph: PackedFloat64Array) -> void:
	var lo := tris[0]
	var hi := tris[0]
	for v in tris:
		lo = Vector3(minf(lo.x, v.x), minf(lo.y, v.y), minf(lo.z, v.z))
		hi = Vector3(maxf(hi.x, v.x), maxf(hi.y, v.y), maxf(hi.z, v.z))
	var off := Vector3(-(lo.x + hi.x) * 0.5, -lo.y, -(lo.z + hi.z) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in tris:
		var p: Vector3 = v + off
		st.set_color(_colour_at(p, ph))
		st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Bones"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	mi.material_override = mat
	root.add_child(mi)


## Bleached ivory with grey patches, a few brown stains, and slight grain.
static func _colour_at(p: Vector3, ph: PackedFloat64Array) -> Color:
	var mottle := sin(p.x * 61.0 + ph[0]) * sin(p.z * 53.0 + ph[1]) * sin(p.y * 47.0 + ph[2])
	var n := mottle * 0.5 + 0.5
	var stain_n := 0.5 + 0.5 * sin(p.x * 95.0 + ph[3]) * sin(p.z * 88.0 + ph[0] + 1.3)
	var grain := sin(p.x * 230.0 + p.z * 170.0 + ph[3])
	var c := IVORY.lerp(GREY, smoothstep(0.35, 0.75, n) * 0.85)
	c = c.lerp(STAIN, smoothstep(0.75, 0.95, stain_n) * 0.6)
	var jitter := 0.975 + 0.025 * grain
	return Color(c.r * jitter, c.g * jitter, c.b * jitter)
