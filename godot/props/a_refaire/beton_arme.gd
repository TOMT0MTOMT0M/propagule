extends RefCounted
## Broken reinforced-concrete block: a weathered chunk with rounded, chipped edges,
## grey concrete under lichen and dirt, and two or three bent, rusted rods.
## Everything is drawn from the seed. Metres, real size, sits on y = 0, centred on x and z.

const N := 15             # grid points per cube face side (about 2 350 block triangles)
const EDGE_R := 0.08      # edge rounding radius, in unit-cube space (small: blunt edges, not a pillow)
const CONCRETE_LIGHT := Color(0.44, 0.43, 0.41)
const CONCRETE_DARK := Color(0.25, 0.24, 0.23)
const DIRT := Color(0.30, 0.27, 0.22)
const LICHEN_A := Color(0.60, 0.62, 0.36)
const LICHEN_B := Color(0.32, 0.40, 0.24)
const RUST_LIGHT := Color(0.46, 0.27, 0.13)
const RUST_DARK := Color(0.20, 0.10, 0.06)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "BetonArme"

	# Half extents in metres: about 34-54 cm x 24-44 cm x 28-50 cm overall.
	var half := Vector3(rng.randf_range(0.17, 0.27), rng.randf_range(0.12, 0.22), rng.randf_range(0.14, 0.25))
	var m := {
		"shape_a": _make_waves(rng, 4, 1.5, 3.0),
		"shape_b": _make_waves(rng, 4, 2.0, 4.0),
		"grain": _make_waves(rng, 6, 8.0, 20.0),
		"lichen": _make_waves(rng, 5, 5.0, 12.0),
		"lichen2": _make_waves(rng, 5, 25.0, 45.0),
		"rust": _make_waves(rng, 6, 60.0, 120.0),
		"chip_dirs": [],
		"chip_amt": [],
		"h": 0.0,
	}
	# One chip depth per corner, drawn in a fixed corner order so the seed alone decides the result.
	var chip_dirs: Array = m["chip_dirs"]
	var chip_amt: Array = m["chip_amt"]
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				chip_dirs.append(Vector3(sx, sy, sz).normalized())
				chip_amt.append(rng.randf_range(0.0, 0.07))

	# Pass 1: shaped block grid in local metres, to find the bounds.
	var pos: Array = []
	pos.resize(6 * N * N)
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	for f in 6:
		for i in N:
			for j in N:
				var p := _shape(_cube_point(f, i, j), half, m)
				pos[_gi(f, i, j)] = p
				lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
				hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
	# Centre on x and z, rest on y = 0.
	var off := Vector3(-(lo.x + hi.x) * 0.5, -lo.y, -(lo.z + hi.z) * 0.5)
	m["h"] = hi.y - lo.y

	# Pass 2: emit triangles (block, then rebar).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in 6:
		for i in N - 1:
			for j in N - 1:
				var a: Vector3 = pos[_gi(f, i, j)]
				var b: Vector3 = pos[_gi(f, i + 1, j)]
				var c: Vector3 = pos[_gi(f, i + 1, j + 1)]
				var d: Vector3 = pos[_gi(f, i, j + 1)]
				_tri(st, a, b, c, (a + b + c) / 3.0, off, m, false)
				_tri(st, a, c, d, (a + c + d) / 3.0, off, m, false)

	# Two or three rods, each leaving a broken face (top or a side) and bending outwards.
	var rods := rng.randi_range(2, 3)
	for k in rods:
		var axis: int = [1, 1, 0, 2][rng.randi() % 4]
		var sgn: float = 1.0
		if axis != 1:
			sgn = 1.0 if rng.randf() < 0.5 else -1.0
		var anchor := Vector3.ZERO
		var dir := Vector3.ZERO
		for ax in 3:
			anchor[ax] = rng.randf_range(-0.4, 0.4) * half[ax]
		anchor[axis] = sgn * half[axis] * 0.6
		dir[axis] = sgn
		for ax in 3:
			if ax != axis:
				dir[ax] = rng.randf_range(-0.35, 0.35)
		dir = dir.normalized()
		var pts: Array = [anchor]
		var radii: Array = []
		var seg := rng.randf_range(0.045, 0.07)
		var r := rng.randf_range(0.009, 0.013)
		radii.append(r)
		for s in 4:
			var jitter := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.5), rng.randf_range(-0.5, 0.5))
			dir = (dir + jitter * 0.6).normalized()
			pts.append(pts[pts.size() - 1] + dir * seg)
			radii.append(r * (1.0 - 0.15 * (s + 1)))
		_rod(st, pts, radii, off, m)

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
	root.add_child(mi)
	return root


static func _gi(f: int, i: int, j: int) -> int:
	return (f * N + i) * N + j


## Point on the surface of the unit cube. Face f: axis f / 2, sign + for even f.
## The sine spacing packs grid points toward the edges, where the rounding happens.
static func _cube_point(f: int, i: int, j: int) -> Vector3:
	var axis := f / 2
	var sgn := 1.0 if f % 2 == 0 else -1.0
	var u := sin((float(i) / float(N - 1) * 2.0 - 1.0) * PI * 0.5)
	var v := sin((float(j) / float(N - 1) * 2.0 - 1.0) * PI * 0.5)
	var p := Vector3.ZERO
	p[axis] = sgn
	p[(axis + 1) % 3] = u
	p[(axis + 2) % 3] = v
	return p


## Unit-cube point -> rounded, irregular, chipped block point in metres.
static func _shape(p0: Vector3, half: Vector3, m: Dictionary) -> Vector3:
	# Rounded box: clamp to the inner box, push the remainder out to radius EDGE_R.
	var h0 := 1.0 - EDGE_R
	var q := Vector3(clampf(p0.x, -h0, h0), clampf(p0.y, -h0, h0), clampf(p0.z, -h0, h0))
	var d := p0 - q
	var p := p0
	if d.length_squared() > 0.0:
		p = q + d.normalized() * EDGE_R
	var wave_a: PackedFloat64Array = m["shape_a"]
	var wave_b: PackedFloat64Array = m["shape_b"]
	var radial := p.normalized()
	var s := p * half
	# Lumpy surface: a few centimetres of irregularity, a bit more toward the top.
	s += radial * (_noise(wave_a, p) * 0.03 + 0.012 * maxf(p.y, 0.0))
	# Broken top: uneven drop of the upper part.
	var top := maxf(0.0, p.y - 0.3)
	s.y -= top * half.y * clampf(0.6 + 0.5 * _noise(wave_b, p), 0.0, 1.0) * 0.8
	# Chipped corners: pull points near each corner inward.
	var dirs: Array = m["chip_dirs"]
	var amts: Array = m["chip_amt"]
	for k in dirs.size():
		var infl := clampf((p.dot(dirs[k]) - 1.0) / 0.7, 0.0, 1.0)
		s -= dirs[k] * amts[k] * infl * infl
	return s


## Tube along a bent path, six sides, open at the root (buried in the block), blunt tip.
static func _rod(st: SurfaceTool, pts: Array, radii: Array, off: Vector3, m: Dictionary) -> void:
	var sides := 6
	var n := pts.size()
	var rings: Array = []
	var tangents: Array = []
	for k in n:
		var t: Vector3
		if k == 0:
			t = pts[1] - pts[0]
		elif k == n - 1:
			t = pts[k] - pts[k - 1]
		else:
			t = pts[k + 1] - pts[k - 1]
		t = t.normalized()
		tangents.append(t)
		var up := Vector3.UP
		if absf(t.dot(up)) > 0.9:
			up = Vector3.RIGHT
		var b1 := t.cross(up).normalized()
		var b2 := t.cross(b1).normalized()
		var ring: Array = []
		for s in sides:
			var ang := TAU * float(s) / float(sides)
			ring.append(pts[k] + (b1 * cos(ang) + b2 * sin(ang)) * radii[k])
		rings.append(ring)
	for k in n - 1:
		var mid: Vector3 = (pts[k] + pts[k + 1]) * 0.5
		for s in sides:
			var s2 := (s + 1) % sides
			var a: Vector3 = rings[k][s]
			var b: Vector3 = rings[k][s2]
			var c: Vector3 = rings[k + 1][s2]
			var d: Vector3 = rings[k + 1][s]
			_tri(st, a, b, c, (a + b + c) / 3.0 - mid, off, m, true)
			_tri(st, a, c, d, (a + c + d) / 3.0 - mid, off, m, true)
	# Blunt tip, facing along the last segment.
	var tip: Vector3 = pts[n - 1]
	var tip_dir: Vector3 = tangents[n - 1]
	for s in sides:
		var s2 := (s + 1) % sides
		_tri(st, tip, rings[n - 1][s], rings[n - 1][s2], tip_dir, off, m, true)


## Emit one triangle (local positions, shifted by off). The hint is the outward direction:
## the winding is chosen so the raw normal points inward, which is the clockwise front face Godot expects.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3, off: Vector3, m: Dictionary, rust: bool) -> void:
	var bb := b
	var cc := c
	if (bb - a).cross(cc - a).dot(hint) > 0.0:
		bb = c
		cc = b
	var verts: Array = [a + off, bb + off, cc + off]
	for v in verts:
		st.set_color(_rust_col(v, m) if rust else _block_col(v, m))
		st.add_vertex(v)


static func _block_col(p: Vector3, m: Dictionary) -> Color:
	var grain: PackedFloat64Array = m["grain"]
	var c := CONCRETE_DARK.lerp(CONCRETE_LIGHT, clampf(0.5 + 0.6 * _noise(grain, p), 0.0, 1.0))
	# Ground contact: dirt and damp darkening in the lowest centimetres.
	c = c.lerp(DIRT, clampf(1.0 - p.y / 0.08, 0.0, 1.0) * 0.5)
	# Lichen patches, more on the upper, sunlit parts.
	var lichen: PackedFloat64Array = m["lichen"]
	var lichen2: PackedFloat64Array = m["lichen2"]
	var lm := _noise(lichen, p)
	var lt := smoothstep(0.3, 0.6, lm) * (0.3 + 0.7 * clampf(p.y / float(m["h"]), 0.0, 1.0))
	var lc := LICHEN_A.lerp(LICHEN_B, clampf(0.5 + 0.5 * _noise(lichen2, p), 0.0, 1.0))
	return c.lerp(lc, clampf(lt * 0.75, 0.0, 1.0))


static func _rust_col(p: Vector3, m: Dictionary) -> Color:
	var rust: PackedFloat64Array = m["rust"]
	return RUST_DARK.lerp(RUST_LIGHT, clampf(0.5 + 0.9 * _noise(rust, p), 0.0, 1.0))


## Sum of plane waves, each stored as 4 floats: (kx, ky, kz, phase). Output is roughly within -1..1.
static func _noise(w: PackedFloat64Array, p: Vector3) -> float:
	var s := 0.0
	var k := 0
	while k < w.size():
		s += sin(p.x * w[k] + p.y * w[k + 1] + p.z * w[k + 2] + w[k + 3])
		k += 4
	return s / float(w.size() / 4)


static func _make_waves(rng: RandomNumberGenerator, count: int, f_min: float, f_max: float) -> PackedFloat64Array:
	var w := PackedFloat64Array()
	for k in count:
		var d := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var f := rng.randf_range(f_min, f_max)
		w.append(d.x * f)
		w.append(d.y * f)
		w.append(d.z * f)
		w.append(rng.randf_range(0.0, TAU))
	return w
