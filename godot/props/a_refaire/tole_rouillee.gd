extends RefCounted
## Prop: a corroded corrugated-iron sheet fragment, half sunk in the ground.
## One thin sheet with two faces, ragged edges, corrosion holes, rust colours.
## Everything is drawn from the seed.

const NU := 56  # segments along the length (x), about 5 per corrugation pitch
const NV := 12  # segments across the width (z), ridges run along z
const THICKNESS := 0.0008
const RUST_DARK := Color(0.06, 0.04, 0.03)
const RUST := Color(0.22, 0.10, 0.045)
const OCHRE := Color(0.44, 0.27, 0.10)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "CorrugatedSheet"

	# Size in metres. Corrugations run across the length (x), ridges along z.
	var length := rng.randf_range(0.62, 0.9)
	var width := rng.randf_range(0.38, 0.52)
	var pitch := rng.randf_range(0.066, 0.076)
	var depth := rng.randf_range(0.013, 0.018)
	# Deformation: one end lifted out of the soil, cupped sides, twist, crumples.
	var tilt := rng.randf_range(0.10, 0.15)
	var curl := rng.randf_range(0.02, 0.05) * (1.0 if rng.randf() < 0.5 else -1.0)
	var twist := rng.randf_range(-0.05, 0.05)
	var deform := _make_waves(rng, 4, 9.0, 0.004, 0.009)
	var tint_waves := _make_waves(rng, 4, 14.0, 0.25, 0.25)
	var patch_waves := _make_waves(rng, 3, 22.0, 0.33, 0.33)

	# Corrosion holes, placed in the sheet's plane.
	var holes: Array = []
	var hole_count := rng.randi_range(7, 11)
	for n in hole_count:
		holes.append(Vector4(
			(rng.randf() - 0.5) * length * 0.92,
			(rng.randf() - 0.5) * width * 0.9,
			rng.randf_range(0.008, 0.022),
			rng.randf_range(0.0, TAU)))

	# Height of the top face. Trapezoid ripple gives the corrugation profile.
	var height := func(x: float, z: float) -> float:
		var phase := fposmod(x / pitch, 1.0)
		var ripple := clampf(sin(TAU * phase) * 2.2, -1.0, 1.0)
		var y := depth * ripple
		y += tilt * (x / length)
		y += curl * pow(z / width, 2.0)
		y += twist * (x / length) * (z / width)
		y += _wave_sum(x, z, deform)
		return y

	# Colour of a vertex: rust, dark brown-black in places, ochre patches.
	var colour := func(x: float, z: float, jit: float, bottom: bool) -> Color:
		var t: float = clampf(0.5 + 0.5 * _wave_sum(x, z, tint_waves), 0.0, 1.0)
		var c: Color = RUST_DARK.lerp(RUST, t)
		var p: float = clampf(_wave_sum(x, z, patch_waves) * 1.5 - 0.2, 0.0, 1.0)
		c = c.lerp(OCHRE, p * 0.45)
		var k := 1.0 + jit
		if bottom:
			k *= 0.7
		return Color(c.r * k, c.g * k, c.b * k)

	# Grid of top-face vertices (u along length, v along width).
	var top_p: Array = []
	var jit: Array = []
	var min_y := INF
	for i in NU + 1:
		for j in NV + 1:
			var x := (float(i) / NU - 0.5) * length
			var z := (float(j) / NV - 0.5) * width
			var y: float = height.call(x, z) + rng.randf_range(-0.0015, 0.0015)
			top_p.append(Vector3(x, y, z))
			jit.append(rng.randf_range(-0.04, 0.04))
			min_y = minf(min_y, y)
	# Lowest point sinks 3 cm into the ground.
	var lift := -0.03 - min_y

	# Cells kept: ragged border, a second ring slightly chipped, holes removed.
	var keep: Array = []
	for i in NU:
		for j in NV:
			var on_edge := (i == 0) or (i == NU - 1) or (j == 0) or (j == NV - 1)
			var ring2 := (i == 1) or (i == NU - 2) or (j == 1) or (j == NV - 2)
			var r := rng.randf()
			var ok := true
			if on_edge and r < 0.3:
				ok = false
			elif ring2 and r < 0.05:
				ok = false
			var cx := ((float(i) + 0.5) / NU - 0.5) * length
			var cz := ((float(j) + 0.5) / NV - 0.5) * width
			for hole in holes:
				if _in_hole(cx, cz, hole):
					ok = false
			keep.append(ok)

	# Vertices: top then bottom (offset by the sheet thickness).
	var nodes := (NU + 1) * (NV + 1)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	for p in top_p:
		verts.append(p + Vector3(0.0, lift, 0.0))
	for p in top_p:
		verts.append(p + Vector3(0.0, lift - THICKNESS, 0.0))
	for k in nodes:
		var q: Vector3 = verts[k]
		cols.append(colour.call(q.x, q.z, jit[k], false))
	for k in nodes:
		var q2: Vector3 = verts[k + nodes]
		cols.append(colour.call(q2.x, q2.z, jit[k], true))

	# Triangles. Top ordering gives a -y cross product (front face up),
	# bottom ordering is reversed so the underside faces down.
	var indices: Array = []
	for i in NU:
		for j in NV:
			if not keep[i * NV + j]:
				continue
			var a := i * (NV + 1) + j
			var b := (i + 1) * (NV + 1) + j
			var c := (i + 1) * (NV + 1) + j + 1
			var d := i * (NV + 1) + j + 1
			indices.append_array([a, b, c, a, c, d])
			indices.append_array([a + nodes, c + nodes, b + nodes, a + nodes, d + nodes, c + nodes])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in verts.size():
		st.set_color(cols[k])
		st.add_vertex(verts[k])
	for idx in indices:
		st.add_index(idx)
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.name = "Sheet"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mat.metallic = 0.0
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _make_waves(rng: RandomNumberGenerator, count: int, fmax: float, amp_min: float, amp_max: float) -> Array:
	var waves: Array = []
	for n in count:
		waves.append(Vector4(
			rng.randf_range(-fmax, fmax),
			rng.randf_range(-fmax, fmax),
			rng.randf_range(0.0, TAU),
			rng.randf_range(amp_min, amp_max)))
	return waves


static func _wave_sum(x: float, z: float, waves: Array) -> float:
	var s := 0.0
	for w in waves:
		var wv: Vector4 = w
		s += wv.w * sin(wv.x * x + wv.y * z + wv.z)
	return s


static func _in_hole(x: float, z: float, hole: Vector4) -> bool:
	var dx := x - hole.x
	var dz := z - hole.y
	var a := atan2(dz, dx)
	var lim := hole.z * (1.0 + 0.28 * sin(3.0 * a + hole.w) + 0.16 * sin(5.0 * a + hole.w * 1.7))
	return dx * dx + dz * dz < lim * lim
