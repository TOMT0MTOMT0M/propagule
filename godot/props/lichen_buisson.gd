extends RefCounted
## Lichen bush: a reindeer-type lichen cushion, a dome of thin forked branchlets.
## One file, no dependency on the rest of the game, everything drawn from the seed.
## Real size: about 8 to 20 cm across, standing on y = 0.

const TUBE_SIDES := 3
const DISK_SIDES := 9
const MAX_DEPTH := 3
const MAX_TRIS := 2900
const GRAVITY_BEND := 0.30
const COLOR_BASE := Color(0.40, 0.43, 0.33)  # grey-green, warmer, near the stems
const COLOR_TIP := Color(0.80, 0.85, 0.73)  # pale green-white at the tips
const COLOR_CRUST := Color(0.30, 0.31, 0.26)  # dark patch where it touches the ground


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "LichenBush"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var budget: Array = [0]  # triangles emitted so far, shared by the recursion
	var height := rng.randf_range(0.8, 1.0)
	var stems := rng.randi_range(15, 17)

	# Crust disc under the cushion, slightly uneven.
	var disc_c := Vector3(0.0, 0.0005, 0.0)
	var disc := _ring(disc_c, Vector3.UP, rng.randf_range(0.03, 0.045), DISK_SIDES, rng)
	for s in DISK_SIDES:
		var p: Vector3 = disc[s]
		var q: Vector3 = disc[(s + 1) % DISK_SIDES]
		_tri(st, budget, disc_c, p, q, COLOR_CRUST, COLOR_CRUST, COLOR_CRUST, Vector3.UP)

	# Each stem rises from the crust, leaning outward, then forks into branchlets.
	for i in stems:
		var ang := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * 0.03
		var start := Vector3(cos(ang) * rr, 0.001, sin(ang) * rr)
		var lean := rng.randf_range(0.2, 0.5)
		var dir := Vector3(cos(ang) * lean, 1.0, sin(ang) * lean).normalized()
		var tint := rng.randf_range(-0.06, 0.06)
		_grow(st, rng, budget, start, dir, rng.randf_range(0.022, 0.032) * height, 0.0015, 0, tint)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mi.material_override = mat
	root.add_child(mi)
	return root


## One twig segment (a short four-sided tube), then either two or three forks or a tip cap.
static func _grow(st: SurfaceTool, rng: RandomNumberGenerator, budget: Array, pos: Vector3, dir: Vector3, length: float, radius: float, depth: int, tint: float) -> void:
	if budget[0] + 3 * TUBE_SIDES > MAX_TRIS:
		return
	# Gravity bends the twig down, a small outward fan and a random wobble make the dome.
	var outward := Vector3(dir.x, 0.0, dir.z).normalized() * 0.12
	var wobble := Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.04, 0.04), rng.randf_range(-0.07, 0.07))
	var axis := (dir + Vector3(0.0, -GRAVITY_BEND, 0.0) + outward + wobble).normalized()
	var end := pos + axis * length
	var end_radius := radius * 0.8
	var t := float(depth) / MAX_DEPTH
	var c0 := _shade(t + tint)
	var c1 := _shade(t + 0.25 + tint)
	var ring0 := _ring(pos, axis, radius, TUBE_SIDES, rng)
	var ring1 := _ring(end, axis, end_radius, TUBE_SIDES, rng)
	var mid := pos.lerp(end, 0.5)
	for s in TUBE_SIDES:
		var s2 := (s + 1) % TUBE_SIDES
		var a: Vector3 = ring0[s]
		var b: Vector3 = ring0[s2]
		var c: Vector3 = ring1[s2]
		var d: Vector3 = ring1[s]
		var hint := (a + b + c + d) * 0.25 - mid
		_tri(st, budget, a, c, b, c0, c1, c0, hint)
		_tri(st, budget, a, d, c, c0, c1, c1, hint)

	if depth >= MAX_DEPTH:
		# Tip: close the twig with a small cap, pale colour.
		for s in TUBE_SIDES:
			var s2 := (s + 1) % TUBE_SIDES
			var p: Vector3 = ring1[s]
			var q: Vector3 = ring1[s2]
			_tri(st, budget, end, p, q, c1, c1, c1, axis)
		return

	var kids := 2 if rng.randf() < 0.8 else 3
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var base_angle := rng.randf() * TAU
	for k in kids:
		var angle := base_angle + TAU * float(k) / kids + rng.randf_range(-0.35, 0.35)
		var spread_dir := side.rotated(axis, angle)
		var fork := rng.randf_range(0.3, 0.6)
		var child_dir := (axis + spread_dir * fork).normalized()
		_grow(st, rng, budget, end, child_dir, length * rng.randf_range(0.7, 0.85), end_radius, depth + 1, tint + rng.randf_range(-0.03, 0.03))


## Ring of points around `axis` through `center`, each side with its own radius jitter.
static func _ring(center: Vector3, axis: Vector3, radius: float, sides: int, rng: RandomNumberGenerator) -> Array:
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var v := axis.cross(u).normalized()
	var jitter: Array = []
	for s in sides:
		jitter.append(rng.randf_range(0.8, 1.2))
	var ring: Array = []
	for s in sides:
		var th := float(s) / sides * TAU
		ring.append(center + (u * cos(th) + v * sin(th)) * radius * jitter[s])
	return ring


## One triangle. Godot takes clockwise triangles as front faces: the right-hand normal of
## (p0, p1, p2) must point away from the visible side `hint`, so swap two corners if it does not.
static func _tri(st: SurfaceTool, budget: Array, p0: Vector3, p1: Vector3, p2: Vector3, k0: Color, k1: Color, k2: Color, hint: Vector3) -> void:
	if (p1 - p0).cross(p2 - p0).dot(hint) > 0.0:
		var tmp_p := p1
		p1 = p2
		p2 = tmp_p
		var tmp_k := k1
		k1 = k2
		k2 = tmp_k
	st.set_color(k0)
	st.add_vertex(p0)
	st.set_color(k1)
	st.add_vertex(p1)
	st.set_color(k2)
	st.add_vertex(p2)
	budget[0] += 1


static func _shade(t: float) -> Color:
	return COLOR_BASE.lerp(COLOR_TIP, clampf(t, 0.0, 1.0))
