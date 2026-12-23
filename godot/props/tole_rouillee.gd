extends RefCounted
## Rusty corrugated iron: one continuous sheet, about 2 x 0.9 m, with regular
## sine corrugations, a warped lie, a folded corner, a ragged rusted end and a
## few rust holes. Zinc grey eaten by brown and orange patches.

const PITCH := 0.078
const PER_WAVE := 6
const NV := 9
const DEPTH := 0.016  # half of the crest to trough height
const ZINC := Color(0.50, 0.53, 0.55)
const RUST := Color(0.42, 0.22, 0.11)
const RUST_DARK := Color(0.23, 0.11, 0.07)
const ORANGE := Color(0.60, 0.33, 0.12)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "ToleRouillee"

	var waves := rng.randi_range(24, 26)
	var nu := waves * PER_WAVE
	var length := waves * PITCH
	var width := rng.randf_range(0.84, 0.94)
	var noise := FastNoiseLite.new()
	noise.seed = rng_seed
	noise.frequency = 2.3
	noise.fractal_octaves = 4

	# Ragged end: one boundary position per row, linear between rows.
	var edge: Array = []
	for j in NV + 1:
		var bite := rng.randf_range(0.0, 0.05) if j % 2 == 0 else rng.randf_range(0.08, 0.24)
		edge.append(length * 0.5 - bite)
	var fold_angle := rng.randf_range(0.7, 1.05)
	var fold_reach := rng.randf_range(0.34, 0.46)
	var warp := rng.randf_range(0.06, 0.1)
	var sag := rng.randf_range(0.03, 0.06)

	var pts: Array = []
	var cols: Array = []
	for i in nu + 1:
		for j in NV + 1:
			var x := minf(-length * 0.5 + length * i / nu, edge[j])
			var z := (float(j) / NV - 0.5) * width
			var y := DEPTH * sin(TAU * (x + length * 0.5) / PITCH)
			var u := x / length
			var v := z / width
			y += warp * 4.0 * u * v + sag * (4.0 * u * u - 0.5)
			var p := Vector3(x, y, z)
			# Fold the near corner up along a diagonal crease.
			var n := Vector3(-1.0, 0.0, 1.0).normalized()
			var corner := Vector3(-length * 0.5, 0.0, width * 0.5)
			var over := (p - corner).dot(n) + fold_reach
			if over > 0.0:
				p -= n * over * (1.0 - cos(fold_angle))
				p.y += over * sin(fold_angle)
			pts.append(p)
			cols.append(_colour(noise, rng, x, z, length, width))

	# A few holes eaten near the ragged end.
	var holes := {}
	for k in rng.randi_range(3, 4):
		var ci := rng.randi_range(int(nu * 0.62), nu - 16)
		var cj := rng.randi_range(1, NV - 2)
		for a in rng.randi_range(3, 7):
			holes[Vector2i(ci + a, cj)] = true
			if a > 0 and a < 3:
				holes[Vector2i(ci + a, cj + 1)] = true

	var lowest := INF
	for p in pts:
		lowest = minf(lowest, p.y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in pts.size():
		st.set_color(cols[k])
		st.add_vertex(pts[k] - Vector3(0.0, lowest, 0.0))
	for i in nu:
		for j in NV:
			if holes.has(Vector2i(i, j)):
				continue
			var a := i * (NV + 1) + j
			var b := a + NV + 1
			for t in [[a, b, b + 1], [a, b + 1, a + 1]]:
				var side: Vector3 = (pts[t[1]] - pts[t[0]]).cross(pts[t[2]] - pts[t[0]])
				if side.length_squared() < 1e-12:
					continue
				for index in t:
					st.add_index(index)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Sheet"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.35
	mat.roughness = 0.5
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _colour(
	noise: FastNoiseLite,
	rng: RandomNumberGenerator,
	x: float,
	z: float,
	length: float,
	width: float
) -> Color:
	# Rust gathers at the edges and at the ragged end.
	var rim := maxf(absf(z / width) * 2.0 - 0.7, 0.0) + maxf(x / length * 2.0 - 0.45, 0.0)
	var amount := noise.get_noise_2d(x, z) * 1.7 + rim * 0.9 - 0.07
	var colour := ZINC.darkened(rng.randf_range(0.0, 0.07))
	if amount > 0.0:
		var deep := noise.get_noise_2d(x * 3.0 + 7.0, z * 3.0)
		var rust := RUST.lerp(ORANGE, clampf(deep * 3.0, 0.0, 1.0))
		rust = rust.lerp(RUST_DARK, clampf(-deep * 3.0, 0.0, 1.0))
		colour = colour.lerp(rust, clampf(amount * 4.0, 0.0, 1.0))
	return colour
