extends RefCounted
## Bird nest: an open cup of interlaced twigs lying on the ground, with 2 to 4 speckled eggs.
## One file, no dependency on the rest of the game, everything drawn from the seed.
## Metres, real size (about 17 cm across), resting on y = 0.

const TWIG_SIDES := 5
const TWIG_SEGS := 3
const BOWL_TWIGS := 40
const FLOOR_TWIGS := 5
const STRAY_TWIGS := 3
const EGG_SIDES := 14
const EGG_RINGS := 8


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var pos: Array[Vector3] = []
	var col: Array[Color] = []
	# Twig tints: dark brown, grey-brown, bleached, wet, reddish. Each twig varies a little.
	var tints: Array[Color] = [
		Color(0.34, 0.25, 0.17),
		Color(0.46, 0.39, 0.30),
		Color(0.60, 0.55, 0.46),
		Color(0.24, 0.20, 0.17),
		Color(0.52, 0.40, 0.29),
	]

	for i in FLOOR_TWIGS:
		_floor_twig(rng, pos, col, tints)
	for i in BOWL_TWIGS:
		_bowl_twig(rng, pos, col, tints)
	for i in STRAY_TWIGS:
		_stray_twig(rng, pos, col, tints)
	_eggs(rng, pos, col)

	# Rest the nest on the ground: lowest vertex goes to y = 0.
	var min_y := INF
	for p in pos:
		min_y = minf(min_y, p.y)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pos.size():
		st.set_color(col[i])
		st.add_vertex(pos[i] - Vector3(0.0, min_y, 0.0))
	st.index()
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mi.material_override = mat

	var root := Node3D.new()
	root.name = "Nest"
	root.add_child(mi)
	return root


## Cup profile: inner floor radius grows to the rim. s = 0 at the floor, 1 at the rim.
static func _bowl_r(s: float) -> float:
	return 0.030 + 0.044 * pow(s, 0.75)


static func _bowl_y(s: float) -> float:
	return 0.065 * pow(s, 1.3)


## Twig lying along the cup wall, between two heights, wrapping part of the way round.
static func _bowl_twig(rng: RandomNumberGenerator, pos: Array[Vector3], col: Array[Color], tints: Array[Color]) -> void:
	var rad := rng.randf_range(0.0012, 0.0021)
	var s0 := rng.randf()
	var s1 := clampf(s0 + rng.randf_range(-0.25, 0.25), 0.0, 1.0)
	var theta0 := rng.randf() * TAU
	var dir_sign := 1.0 if rng.randf() < 0.5 else -1.0
	var arc := rng.randf_range(0.5, 1.5)
	var d0 := rng.randf_range(-0.006, 0.006)
	var wobble := rng.randf_range(0.0, 0.004)
	var ph := rng.randf() * TAU
	var path: Array[Vector3] = []
	for k in TWIG_SEGS + 1:
		var t := float(k) / TWIG_SEGS
		var s := lerpf(s0, s1, t)
		var th := theta0 + dir_sign * t * arc
		var r := _bowl_r(s) + d0
		var y := _bowl_y(s) + rad + d0 * 0.3 + wobble * sin(PI * t + ph)
		path.append(Vector3(cos(th) * r, y, sin(th) * r))
	_tube(rng, pos, col, path, rad, tints[rng.randi_range(0, tints.size() - 1)])


## Short twigs laid across the cup floor, so the eggs have something to rest on.
static func _floor_twig(rng: RandomNumberGenerator, pos: Array[Vector3], col: Array[Color], tints: Array[Color]) -> void:
	var rad := rng.randf_range(0.0013, 0.0019)
	var phi := rng.randf() * TAU
	var half := rng.randf_range(0.04, 0.06)
	var sway := rng.randf_range(0.002, 0.005)
	var ph := rng.randf() * TAU
	var path: Array[Vector3] = []
	for k in TWIG_SEGS + 1:
		var t := float(k) / TWIG_SEGS
		var along := lerpf(-half, half, t)
		var across := sway * sin(PI * t + ph)
		var x := along * cos(phi) - across * sin(phi)
		var z := along * sin(phi) + across * cos(phi)
		path.append(Vector3(x, rad, z))
	_tube(rng, pos, col, path, rad, tints[rng.randi_range(0, tints.size() - 1)])


## Loose twigs on the ground around the nest, to break the silhouette.
static func _stray_twig(rng: RandomNumberGenerator, pos: Array[Vector3], col: Array[Color], tints: Array[Color]) -> void:
	var rad := rng.randf_range(0.0013, 0.0022)
	var theta := rng.randf() * TAU
	var r0 := rng.randf_range(0.078, 0.095)
	var arc := rng.randf_range(0.4, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0)
	var bend := rng.randf_range(-0.012, 0.012)
	var path: Array[Vector3] = []
	for k in TWIG_SEGS + 1:
		var t := float(k) / TWIG_SEGS
		var th := theta + arc * t
		var r := r0 + bend * sin(PI * t)
		path.append(Vector3(cos(th) * r, rad * 0.9, sin(th) * r))
	_tube(rng, pos, col, path, rad, tints[rng.randi_range(0, tints.size() - 1)])


## Thin tube along a path, TWIG_SIDES sides, capped at both ends, slightly thinner at the tips.
static func _tube(rng: RandomNumberGenerator, pos: Array[Vector3], col: Array[Color], path: Array[Vector3], rad: float, tint: Color) -> void:
	var last := path.size() - 1
	var rings: Array = []
	var axes: Array[Vector3] = []
	var ring_col: Array[Color] = []
	for k in path.size():
		var along: Vector3
		if k == 0:
			along = path[1] - path[0]
		elif k == last:
			along = path[last] - path[last - 1]
		else:
			along = path[k + 1] - path[k - 1]
		along = along.normalized()
		var u := along.cross(Vector3.UP)
		if u.length() < 0.2:
			u = along.cross(Vector3.RIGHT)
		u = u.normalized()
		var v := along.cross(u).normalized()
		var t := float(k) / last
		var r := rad * (0.7 + 0.3 * sin(PI * t))
		var ring: Array[Vector3] = []
		for j in TWIG_SIDES:
			var ang := TAU * float(j) / TWIG_SIDES
			ring.append(path[k] + (u * cos(ang) + v * sin(ang)) * r)
		rings.append(ring)
		axes.append(along)
		ring_col.append(tint * rng.randf_range(0.94, 1.06))

	for k in last:
		var mid := (path[k] + path[k + 1]) * 0.5
		for j in TWIG_SIDES:
			var j2 := (j + 1) % TWIG_SIDES
			var a: Vector3 = rings[k][j]
			var b: Vector3 = rings[k][j2]
			var c: Vector3 = rings[k + 1][j2]
			var d: Vector3 = rings[k + 1][j]
			var hint := (a + b + c + d) * 0.25 - mid
			_tri(pos, col, a, c, b, hint, ring_col[k], ring_col[k + 1], ring_col[k])
			_tri(pos, col, a, d, c, hint, ring_col[k], ring_col[k + 1], ring_col[k + 1])

	# End caps.
	for j in TWIG_SIDES:
		var j2 := (j + 1) % TWIG_SIDES
		var r0a: Vector3 = rings[0][j]
		var r0b: Vector3 = rings[0][j2]
		_tri(pos, col, path[0], r0b, r0a, -axes[0], ring_col[0], ring_col[0], ring_col[0])
		var rla: Vector3 = rings[last][j]
		var rlb: Vector3 = rings[last][j2]
		_tri(pos, col, path[last], rla, rlb, axes[last], ring_col[last], ring_col[last], ring_col[last])


## 2 to 4 eggs in the cup centre, lying on the floor twigs, pale blue-green or cream, speckled.
static func _eggs(rng: RandomNumberGenerator, pos: Array[Vector3], col: Array[Color]) -> void:
	var count := rng.randi_range(2, 4)
	var base_pale := Color(0.56, 0.73, 0.69) if rng.randf() < 0.5 else Color(0.84, 0.79, 0.66)
	var speck := Color(0.40, 0.29, 0.20)
	var length := rng.randf_range(0.027, 0.034)
	var width := length * rng.randf_range(0.68, 0.76)
	var ring_r := 0.012 if count == 2 else 0.016
	var start_angle := rng.randf() * TAU
	for i in count:
		var ang := start_angle + TAU * float(i) / count + rng.randf_range(-0.25, 0.25)
		var centre_xz := Vector3(cos(ang) * ring_r, 0.0, sin(ang) * ring_r)
		var yaw := ang + PI * 0.5 + rng.randf_range(-0.4, 0.4)
		var tilt_x := rng.randf_range(-0.15, 0.15)
		var tilt_z := PI * 0.5 + rng.randf_range(-0.25, 0.25)
		var rot_basis := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z))
		var egg_base := base_pale * rng.randf_range(0.93, 1.05)
		var phases := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)

		var local_pos: Array[Vector3] = []
		var local_col: Array[Color] = []
		_egg_mesh(local_pos, local_col, length, width, egg_base, speck, phases)

		# Rotate onto its side, then drop it so its lowest point sits just above the floor twigs.
		var rotated: Array[Vector3] = []
		var min_y := INF
		for p in local_pos:
			var q := rot_basis * p
			rotated.append(q)
			min_y = minf(min_y, q.y)
		for j in rotated.size():
			pos.append(rotated[j] + Vector3(centre_xz.x, 0.0045 - min_y, centre_xz.z))
			col.append(local_col[j])


## Egg centred on the origin, long axis along Y, narrow end up, with speckles from a noise pattern.
static func _egg_mesh(pos: Array[Vector3], col: Array[Color], length: float, width: float, base: Color, speck: Color, phases: Vector3) -> void:
	var pts: Array = []
	var cols: Array = []
	for r in EGG_RINGS + 1:
		var phi := PI * float(r) / EGG_RINGS
		var ring: Array[Vector3] = []
		var ring_c: Array[Color] = []
		for j in EGG_SIDES:
			var th := TAU * float(j) / EGG_SIDES
			var factor := 1.0 - 0.16 * cos(phi)
			var asym := 1.0 + 0.03 * sin(2.0 * th + phases.z)
			var rr := sin(phi) * width * 0.5 * factor * asym
			ring.append(Vector3(cos(th) * rr, cos(phi) * length * 0.5, sin(th) * rr))
			var dir := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			var n := sin(dir.x * 17.0 + phases.x) * sin(dir.y * 13.0 + phases.y) * sin(dir.z * 19.0 + phases.z)
			var spot := clampf((n - 0.55) * 4.0, 0.0, 1.0) * 0.8
			ring_c.append(base.lerp(speck, spot))
		pts.append(ring)
		cols.append(ring_c)

	for r in EGG_RINGS:
		for j in EGG_SIDES:
			var j2 := (j + 1) % EGG_SIDES
			var a: Vector3 = pts[r][j]
			var b: Vector3 = pts[r][j2]
			var c: Vector3 = pts[r + 1][j2]
			var d: Vector3 = pts[r + 1][j]
			var ca: Color = cols[r][j]
			var cb: Color = cols[r][j2]
			var cc: Color = cols[r + 1][j2]
			var cd: Color = cols[r + 1][j]
			if r == 0:
				# Top pole: a single triangle per segment.
				_tri(pos, col, a, c, d, (a + c + d) / 3.0, ca, cc, cd)
			elif r == EGG_RINGS - 1:
				# Bottom pole: c and d coincide.
				_tri(pos, col, a, c, b, (a + c + b) / 3.0, ca, cc, cb)
			else:
				_tri(pos, col, a, c, b, (a + b + c + d) * 0.25, ca, cc, cb)
				_tri(pos, col, a, d, c, (a + b + c + d) * 0.25, ca, cd, cc)


## Adds one triangle, reversing it if needed so the front face (clockwise in Godot) faces away from hint.
static func _tri(pos: Array[Vector3], col: Array[Color], a: Vector3, b: Vector3, c: Vector3, hint: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-16:
		return
	if n.dot(hint) > 0.0:
		var tmp := b
		b = c
		c = tmp
		var tmp_col := cb
		cb = cc
		cc = tmp_col
	pos.append(a)
	pos.append(b)
	pos.append(c)
	col.append(ca)
	col.append(cb)
	col.append(cc)
