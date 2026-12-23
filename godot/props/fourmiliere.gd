extends RefCounted
## Fourmiliere: a wood-ant mound of pine needles and twigs, built from the seed only.
## Real size: 0.32 to 0.76 m wide, 0.22 to 0.48 m high, base on y = 0.
## Parts: mound dome, needles, twigs, dark entrances. About 2 650 triangles at most.
## Front faces are clockwise seen from outside (Godot convention).

## Mound surface. theta: angle around the mound. phi: 0 at the top, PI/2 at the ground.
class Mound extends RefCounted:
	var rx: float = 1.0
	var rz: float = 1.0
	var h: float = 1.0
	var ph: PackedFloat64Array = PackedFloat64Array()
	# Four lumps: per lump theta, phi, amplitude, width.
	var bumps: PackedFloat64Array = PackedFloat64Array()

	func point(th: float, phi: float) -> Vector3:
		var f: float = clampf(phi, 0.0, PI * 0.5)
		var rad: float = sin(f)
		# Irregular outline: a few low harmonics plus a faint ripple.
		var k: float = 1.0
		k += 0.06 * sin(2.0 * th + ph[0])
		k += 0.05 * sin(3.0 * th + ph[1] + 2.0 * f)
		k += 0.035 * sin(5.0 * th + ph[2] - 3.0 * f)
		# Uneven lumps of soil and litter, pushed out or sunk.
		for b in 4:
			var dt: float = atan2(sin(th - bumps[4 * b]), cos(th - bumps[4 * b]))
			var dp: float = f - bumps[4 * b + 1]
			var sig: float = bumps[4 * b + 3]
			k += bumps[4 * b + 2] * exp(-(dt * dt * rad * rad + dp * dp) / (2.0 * sig * sig))
		# Lumpy top. The height term reaches 0 at the ground, so the base stays flat on y = 0.
		var hm: float = 1.0 + 0.10 * sin(2.0 * th + ph[4]) * sin(f) + 0.05 * sin(4.0 * th + ph[5] + f)
		var y: float = h * hm * pow(maxf(cos(f), 0.0), 0.75)
		return Vector3(cos(th) * rad * rx * k, y, sin(th) * rad * rz * k)

	func normal(th: float, phi: float) -> Vector3:
		var e: float = 0.003
		var p0: Vector3 = point(th, phi)
		var d_th: Vector3 = point(th + e, phi) - point(th - e, phi)
		var d_ph: Vector3 = point(th, phi + e) - point(th, phi - e)
		var n: Vector3 = d_th.cross(d_ph)
		# Make sure the normal points away from the inside of the mound.
		if n.dot(Vector3(p0.x, p0.y - h * 0.4, p0.z)) < 0.0:
			n = -n
		return n.normalized()


static func _vert(st: SurfaceTool, v: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(v)


## Adds one triangle, wound so that its front face points along facing. Degenerate triangles are skipped.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, facing: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.length_squared() < 1e-16:
		return
	if n.dot(facing) < 0.0:
		_vert(st, a, ca)
		_vert(st, c, cc)
		_vert(st, b, cb)
	else:
		_vert(st, a, ca)
		_vert(st, b, cb)
		_vert(st, c, cc)


## Triangle fan from a centre point to a closed ring.
static func _fan(st: SurfaceTool, centre: Vector3, ring: Array, cc: Color, cr: Color, facing: Vector3) -> void:
	var n: int = ring.size()
	for j in n:
		var j1: int = (j + 1) % n
		_tri(st, centre, ring[j], ring[j1], cc, cr, cr, facing)


## Band of quads between two closed rings of the same size.
static func _band(st: SurfaceTool, inner: Array, outer: Array, ci: Color, co: Color, facing: Vector3) -> void:
	var n: int = inner.size()
	for j in n:
		var j1: int = (j + 1) % n
		var a: Vector3 = inner[j]
		var b: Vector3 = inner[j1]
		var c: Vector3 = outer[j1]
		var d: Vector3 = outer[j]
		_tri(st, a, b, c, ci, ci, co, facing)
		_tri(st, a, c, d, ci, co, co, facing)


## Random unit tangent to the surface with normal n, turned by angle ang.
static func _tangent(n: Vector3, ang: float) -> Vector3:
	var ref: Vector3 = Vector3.UP
	if absf(n.y) > 0.9:
		ref = Vector3.RIGHT
	var t1: Vector3 = n.cross(ref).normalized()
	var t2: Vector3 = n.cross(t1)
	return t1 * cos(ang) + t2 * sin(ang)


## Point at arc offset s along dir from p0, sunk onto the curved mound (radius rc), lifted by lift along n.
static func _along(p0: Vector3, dir: Vector3, n: Vector3, s: float, rc: float, lift: float) -> Vector3:
	return p0 + dir * s - n * (s * s / (2.0 * rc)) + n * lift


static func _scale(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, 1.0)


## Soil colour: reddish brown, with patches, darker towards the ground and in shadowed folds.
static func _dome_color(m: Mound, p: Vector3, th: float, phi: float) -> Color:
	var nz: float = sin(th * 7.0 + phi * 5.0 + m.ph[6]) * sin(th * 3.0 + m.ph[7] - phi * 4.0)
	var lit: float = lerpf(0.58, 1.0, clampf(p.y / m.h, 0.0, 1.0))
	var base: Color = Color(0.30, 0.16, 0.08).lerp(Color(0.42, 0.26, 0.14), 0.5 + 0.5 * nz)
	return _scale(base, lit * (0.9 + 0.12 * nz))


static func _attach(root: Node3D, st: SurfaceTool, mat: Material, part_name: String) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "Fourmiliere"

	# Overall size drawn from the seed, then fitted to exact bounds.
	var width: float = rng.randf_range(0.32, 0.76)
	var tall: float = rng.randf_range(0.22, 0.48)
	var elong: float = rng.randf_range(0.78, 1.0)
	var m := Mound.new()
	m.ph = PackedFloat64Array()
	for i in 8:
		m.ph.append(rng.randf() * TAU)
	m.bumps = PackedFloat64Array()
	for i in 4:
		m.bumps.append(rng.randf() * TAU)
		m.bumps.append(rng.randf_range(0.2, 1.2))
		m.bumps.append(rng.randf_range(-0.08, 0.12))
		m.bumps.append(rng.randf_range(0.15, 0.3))
	# Measure the unit shape, then scale so the widest point and the top match the draw.
	m.rx = 1.0
	m.rz = elong
	m.h = 1.0
	var ext: float = 0.0
	var top: float = 0.0
	for i in 96:
		var th: float = TAU * float(i) / 96.0
		for j in 24:
			var p: Vector3 = m.point(th, 0.5 * PI * float(j) / 23.0)
			ext = maxf(ext, Vector2(p.x, p.z).length())
			top = maxf(top, p.y)
	m.rx = width * 0.5 / ext
	m.rz = elong * width * 0.5 / ext
	m.h = tall / top

	# Dome: 16 rings by 56 segments, smooth normals from the shared vertices.
	var rings: int = 16
	var segs: int = 56
	var grid: Array = []
	var cols: Array = []
	for r in rings + 1:
		var phi: float = 0.5 * PI * float(r) / float(rings)
		var prow: Array = []
		var crow: Array = []
		for s in segs:
			var th: float = TAU * float(s) / float(segs)
			var p: Vector3 = m.point(th, phi)
			prow.append(p)
			crow.append(_dome_color(m, p, th, phi))
		grid.append(prow)
		cols.append(crow)
	var st_dome := SurfaceTool.new()
	st_dome.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		for s in segs:
			var s1: int = (s + 1) % segs
			var a: Vector3 = grid[r][s]
			var b: Vector3 = grid[r][s1]
			var c: Vector3 = grid[r + 1][s1]
			var d: Vector3 = grid[r + 1][s]
			var ca: Color = cols[r][s]
			var cb: Color = cols[r][s1]
			var cc: Color = cols[r + 1][s1]
			var cd: Color = cols[r + 1][s]
			var centre: Vector3 = (a + b + c + d) * 0.25
			var facing: Vector3 = Vector3(centre.x, centre.y - m.h * 0.4, centre.z)
			_tri(st_dome, a, b, c, ca, cb, cc, facing)
			_tri(st_dome, a, c, d, ca, cc, cd, facing)
	st_dome.index()

	# Needles: 240 tapered blades lying on the surface, 3 triangles each.
	var st_needle := SurfaceTool.new()
	st_needle.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 240:
		var th: float = rng.randf() * TAU
		var phi: float = rng.randf_range(0.12, 1.36)
		var p0: Vector3 = m.point(th, phi)
		var n: Vector3 = m.normal(th, phi)
		var dir: Vector3 = _tangent(n, rng.randf() * TAU)
		var side: Vector3 = n.cross(dir).normalized()
		var ln: float = rng.randf_range(0.025, 0.06)
		var wid: float = rng.randf_range(0.0018, 0.003)
		var lift: float = wid * 0.5 + 0.0005
		var col: Color = Color(0.70, 0.54, 0.30).lerp(Color(0.36, 0.22, 0.10), 0.7 * rng.randf())
		var col_tip: Color = _scale(col, 0.8)
		var c0: Vector3 = _along(p0, dir, n, -ln * 0.5, m.rx, lift)
		var c1: Vector3 = _along(p0, dir, n, 0.0, m.rx, lift)
		var c2: Vector3 = _along(p0, dir, n, ln * 0.5, m.rx, lift)
		var l0: Vector3 = c0 + side * wid * 0.5
		var r0: Vector3 = c0 - side * wid * 0.5
		var l1: Vector3 = c1 + side * wid * 0.45
		var r1: Vector3 = c1 - side * wid * 0.45
		_tri(st_needle, l0, r0, r1, col, col, col_tip, n)
		_tri(st_needle, l0, r1, l1, col, col_tip, col_tip, n)
		_tri(st_needle, l1, r1, c2, col_tip, col_tip, col_tip, n)

	# Twigs: 5 bent sticks half sunk into the mound, 6 sides, 2 segments, capped ends.
	var st_twig := SurfaceTool.new()
	st_twig.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var th: float = rng.randf() * TAU
		var phi: float = rng.randf_range(0.5, 1.25)
		var p0: Vector3 = m.point(th, phi)
		var n: Vector3 = m.normal(th, phi)
		var dir: Vector3 = _tangent(n, rng.randf() * TAU)
		var side: Vector3 = n.cross(dir).normalized()
		var tl: float = rng.randf_range(0.06, 0.12)
		var tr: float = rng.randf_range(0.0035, 0.0065)
		var bend: float = rng.randf_range(-0.012, 0.012)
		var tcol: Color = Color(0.38, 0.26, 0.15).lerp(Color(0.22, 0.14, 0.08), rng.randf())
		var centres: Array = []
		var rings3: Array = []
		for k in 3:
			var u: float = (float(k) - 1.0) * 0.5
			var c: Vector3 = _along(p0, dir, n, u * tl, m.rx, -tr * 0.35) + side * bend * (1.0 - 4.0 * u * u)
			centres.append(c)
			var ring: Array = []
			for j in 6:
				var a: float = TAU * float(j) / 6.0
				ring.append(c + (side * cos(a) + n * sin(a)) * tr)
			rings3.append(ring)
		for k in 2:
			for j in 6:
				var j1: int = (j + 1) % 6
				var mid: float = TAU * (float(j) + 0.5) / 6.0
				var radial: Vector3 = side * cos(mid) + n * sin(mid)
				var ra: Vector3 = rings3[k][j]
				var rb: Vector3 = rings3[k][j1]
				var rc2: Vector3 = rings3[k + 1][j1]
				var rd: Vector3 = rings3[k + 1][j]
				_tri(st_twig, ra, rb, rc2, tcol, tcol, tcol, radial)
				_tri(st_twig, ra, rc2, rd, tcol, tcol, tcol, radial)
		_fan(st_twig, centres[0], rings3[0], tcol, tcol, -dir)
		_fan(st_twig, centres[2], rings3[2], tcol, tcol, dir)

	# Entrances: 2 or 3 dark holes on the lower slopes. Each is a dark dished centre,
	# a soil ring and a raised lip, all following the mound surface.
	var st_hole := SurfaceTool.new()
	st_hole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var holes: int = rng.randi_range(2, 3)
	var avg_r: float = (m.rx + m.rz) * 0.5
	var hc: Array[Color] = [Color(0.10, 0.06, 0.03), Color(0.22, 0.13, 0.06), Color(0.36, 0.22, 0.11)]
	for i in holes:
		# Spread the holes around the mound so at least one faces the viewer from most sides.
		var th0: float = TAU * (float(i) + rng.randf_range(0.2, 0.8)) / float(holes)
		var phi0: float = rng.randf_range(0.85, 1.2)
		var n0: Vector3 = m.normal(th0, phi0)
		var rh: float = rng.randf_range(0.03, 0.042)
		var d_th: float = rh / (maxf(sin(phi0), 0.35) * avg_r)
		var d_ph: float = rh / maxf(m.h * 0.8, 0.05)
		var rings_h: Array = []
		for q in 3:
			var f: float = 0.55 if q == 0 else (1.0 if q == 1 else 1.35)
			var lift: float = 0.0045 if q == 2 else 0.0015
			var ring: Array = []
			for j in 12:
				var a: float = TAU * float(j) / 12.0
				var th: float = th0 + f * d_th * cos(a)
				var phi: float = phi0 + f * d_ph * sin(a)
				ring.append(m.point(th, phi) + m.normal(th, phi) * lift)
			rings_h.append(ring)
		var cen: Vector3 = m.point(th0, phi0) + n0 * 0.0015
		_fan(st_hole, cen, rings_h[0], Color(0.035, 0.02, 0.012), hc[0], n0)
		_band(st_hole, rings_h[0], rings_h[1], hc[0], hc[1], n0)
		_band(st_hole, rings_h[1], rings_h[2], hc[1], hc[2], n0)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	_attach(root, st_dome, mat, "Mound")
	_attach(root, st_needle, mat, "Needles")
	_attach(root, st_twig, mat, "Twigs")
	_attach(root, st_hole, mat, "Entrances")
	return root
