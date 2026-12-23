extends RefCounted
## Heap of dead leaves, 0.4 to 0.9 m wide: a low mound of some two hundred
## separate curled blades (pointed or lobed, with a midrib and a stalk), browns,
## russets and ochres with a few dull yellows, and some strays around it.

const TINTS := [
	Color(0.36, 0.19, 0.08),
	Color(0.46, 0.25, 0.10),
	Color(0.52, 0.20, 0.07),
	Color(0.58, 0.39, 0.15),
	Color(0.27, 0.16, 0.09),
	Color(0.64, 0.52, 0.20),
]
# Half widths of the three rim points: pointed oval, egg, lobed.
const SHAPES := [[0.23, 0.29, 0.19], [0.34, 0.33, 0.20], [0.37, 0.13, 0.32]]


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "TasFeuillesMortes"
	var radius := rng.randf_range(0.2, 0.36)
	var height := rng.randf_range(0.095, 0.15)
	var tris: Array = []

	# A dark core so that no gap shows the ground through the heap.
	var core := Color(0.17, 0.10, 0.05)
	var top := Vector3(0.0, height * 0.55, 0.0)
	for m in 14:
		var a := Vector3(cos(TAU * m / 14.0), 0.0, sin(TAU * m / 14.0)) * radius * 0.72
		var b := Vector3(cos(TAU * (m + 1) / 14.0), 0.0, sin(TAU * (m + 1) / 14.0)) * radius * 0.72
		_tri(tris, [a, b, top], core, Vector3.UP)

	for i in 150:
		var at := Vector2.from_angle(i * 2.39996) * sqrt((i + 0.5) / 150.0) * radius * 0.9
		var d := at.length() / radius
		var y := height * maxf(1.0 - d * d, 0.0) * rng.randf_range(0.45, 1.0)
		var slope := Vector3(at.x, radius * 0.8, at.y).normalized()
		var tilt := slope + Vector3(rng.randfn(0.0, 0.26), 0.0, rng.randfn(0.0, 0.26))
		_leaf(tris, rng, Vector3(at.x, y, at.y), tilt.normalized(), rng.randf_range(0.1, 0.14))
	# Strays lying flat around the heap.
	for i in rng.randi_range(9, 13):
		var a := rng.randf() * TAU
		var at := Vector3(cos(a), 0.0, sin(a)) * radius * rng.randf_range(1.15, 1.55)
		var tilt := Vector3(rng.randfn(0.0, 0.12), 1.0, rng.randfn(0.0, 0.12)).normalized()
		_leaf(tris, rng, at, tilt, rng.randf_range(0.085, 0.12))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for v in tris:
		st.set_color(v[1])
		st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Leaves"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.85
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _leaf(
	tris: Array, rng: RandomNumberGenerator, at: Vector3, up: Vector3, length: float
) -> void:
	var heading := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
	var along := (heading - up * heading.dot(up)).normalized()
	var side := up.cross(along)
	var pick := rng.randf()
	var tint: Color = TINTS[5] if pick < 0.08 else TINTS[int(rng.randf() * 4.99)]
	tint = tint.darkened(rng.randf_range(0.0, 0.18))
	var shape: Array = SHAPES[rng.randi() % SHAPES.size()]
	var curl := rng.randf_range(0.05, 0.24)
	var bow := rng.randf_range(-0.14, 0.2)
	var twist := rng.randf_range(-0.12, 0.12)

	# Three rim points a side around a three point midrib: eight triangles, enough
	# for a pointed oval or two lobes with a notch between them.
	var mid: Array = []
	for t: float in [0.0, 0.5, 1.0]:
		var p := at + along * (t - 0.5) * length + up * bow * length * pow(2.0 * t - 1.0, 2.0)
		mid.append(p)
	var rims: Array = []
	for hand: float in [1.0, -1.0]:
		var rim: Array = []
		for k in 3:
			var t: float = [0.28, 0.5, 0.72][k]
			var p := at + along * (t - 0.5) * length + up * bow * length * pow(2.0 * t - 1.0, 2.0)
			var lift := (curl + hand * twist * (t - 0.5) * 2.0) * rng.randf_range(0.5, 1.2)
			rim.append(p + side * hand * shape[k] * length + up * lift * length)
		rims.append(rim)
	# Keep the whole blade above the soil.
	var sink := 0.0
	for p: Vector3 in mid + rims[0] + rims[1]:
		sink = maxf(sink, 0.001 - p.y)
	var rise := Vector3(0.0, sink, 0.0)

	for hand in 2:
		var rim: Array = rims[hand]
		var c := tint if hand == 0 else tint.darkened(0.16)
		_tri(tris, [mid[0] + rise, rim[0] + rise, mid[1] + rise], c, up)
		_tri(tris, [mid[1] + rise, rim[0] + rise, rim[1] + rise], c.darkened(0.06), up)
		_tri(tris, [mid[1] + rise, rim[1] + rise, rim[2] + rise], c, up)
		_tri(tris, [mid[1] + rise, rim[2] + rise, mid[2] + rise], c, up)
	# Pale midrib running on into the stalk.
	var vein := tint.lerp(Color(0.80, 0.64, 0.36), 0.55)
	var lip := up * length * 0.008 + rise
	var half := side * length * 0.017
	var stalk: Vector3 = mid[0] - along * length * 0.2 + lip
	_tri(tris, [stalk, mid[1] + half + lip, mid[1] - half + lip], vein, up)
	_tri(tris, [mid[1] + half + lip, mid[2] + lip, mid[1] - half + lip], vein, up)


## Appends one triangle, wound clockwise (Godot front) as seen from `want`.
static func _tri(tris: Array, p: Array, colour: Color, want: Vector3) -> void:
	var cross: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if cross.length_squared() < 1e-18:
		return
	var order := [0, 1, 2]
	if cross.dot(want) < 0.0:
		order = [0, 2, 1]
	for i in order:
		tris.append([p[i], colour])
