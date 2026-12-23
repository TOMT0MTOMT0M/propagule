extends RefCounted
## Burrow entrance: a low, fresh spoil mound fanned out toward the front,
## with a dark oval mouth cut into its front flank, plus a few clods and pebbles.
## One file, no dependency on the rest of the game, everything drawn from the seed.

const GRID := 48          # cells per side over the sampling square
const HALF := 0.4         # half-size of the sampling square, m
const FOOT := 0.34        # no spoil beyond this radius from the centre, m
const MOUTH_Z := 0.12     # mouth centre on the +z flank, m


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "Burrow"

	# Shape parameters, all drawn from the seed in a fixed order.
	var mound_h: float = rng.randf_range(0.11, 0.14)
	var ax: float = rng.randf_range(0.24, 0.28)
	var az: float = rng.randf_range(0.20, 0.24)
	var mouth_x: float = rng.randf_range(-0.02, 0.02)
	var mouth_rx: float = rng.randf_range(0.085, 0.10)
	var mouth_rz: float = rng.randf_range(0.06, 0.07)
	var fan_h: float = rng.randf_range(0.006, 0.012)
	var fan_drift: float = rng.randf_range(-0.05, 0.05)
	var pit_depth_wish: float = rng.randf_range(0.035, 0.045)
	var wob_a: float = rng.randf_range(0.0, TAU)
	var wob_b: float = rng.randf_range(0.0, TAU)
	var wob_c: float = rng.randf_range(0.0, TAU)
	var ph_x: float = rng.randf_range(0.0, TAU)
	var ph_z: float = rng.randf_range(0.0, TAU)
	var ph_d: float = rng.randf_range(0.0, TAU)

	# Outline wobble: the heap's radius varies with the angle.
	var outline := func(th: float) -> float:
		return 1.0 + 0.09 * sin(3.0 * th + wob_a) + 0.05 * sin(5.0 * th + wob_b) + 0.03 * sin(8.0 * th + wob_c)

	# Heap plus fan of loose spoil, before the mouth is cut.
	var mound_at := func(x: float, z: float) -> float:
		var r: float = sqrt(x * x + z * z)
		var th: float = atan2(z, x)
		var wob: float = outline.call(th)
		var rn: float = sqrt((x / ax) * (x / ax) + (z / az) * (z / az)) / wob
		var dome: float = clampf(1.0 - rn * rn, 0.0, 1.0)
		var heap: float = mound_h * pow(dome, 0.6)
		# Fan: spoil spilled toward the front, spreading as it goes.
		var t: float = clampf((z + 0.1) / 0.4, 0.0, 1.0)
		var s: float = 0.07 + 0.16 * t
		var dx: float = x - fan_drift * t
		var fan: float = fan_h * (1.0 - 0.6 * t) * exp(-(dx * dx) / (2.0 * s * s))
		fan *= smoothstep(-0.10, 0.0, z) * (1.0 - smoothstep(0.20, 0.32, z))
		var edge: float = clampf((FOOT - r) / 0.08, 0.0, 1.0)
		return (heap + fan) * edge

	# Normalised distance from the mouth centre (1.0 = rim of the oval).
	var pit_q := func(x: float, z: float) -> float:
		var qx: float = (x - mouth_x) / mouth_rx
		var qz: float = (z - MOUTH_Z) / mouth_rz
		return sqrt(qx * qx + qz * qz)

	var m0: float = mound_at.call(mouth_x, MOUTH_Z)
	var pit_depth: float = minf(pit_depth_wish, 0.6 * m0)

	# Final height: heap and fan, minus the mouth pit, plus a small spoil lip.
	var height_at := func(x: float, z: float) -> float:
		var q: float = pit_q.call(x, z)
		var h: float = mound_at.call(x, z)
		var pit: float = pit_depth * (1.0 - smoothstep(0.5, 1.0, q))
		var lip: float = 0.006 * exp(-pow((q - 1.12) / 0.1, 2.0))
		return maxf(h - pit + lip, 0.0)

	# Vertex colour: moist dark brown, lighter on top, mottled, near-black inside the mouth.
	var color_at := func(x: float, z: float, h: float) -> Color:
		var n: float = 0.5 * sin(x * 31.0 + ph_x) * cos(z * 27.0 + ph_z) + 0.5 * sin((x + z) * 57.0 + ph_d)
		var base: Color = Color(0.26, 0.18, 0.12).lerp(Color(0.33, 0.24, 0.16), clampf(h / mound_h, 0.0, 1.0))
		base = base * (1.0 + 0.10 * n)
		var q: float = pit_q.call(x, z)
		var inside: float = 1.0 - smoothstep(0.55, 1.0, q)
		return base.lerp(Color(0.02, 0.018, 0.016), inside)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Heightfield over the sampling square, sampled once per vertex.
	var n_side: int = GRID + 1
	var step: float = 2.0 * HALF / GRID
	var hs := PackedFloat32Array()
	hs.resize(n_side * n_side)
	for j in n_side:
		for i in n_side:
			var hx: float = -HALF + i * step
			var hz: float = -HALF + j * step
			var hv: float = height_at.call(hx, hz)
			hs[j * n_side + i] = hv

	# Grid cells inside the footprint, two triangles each, always facing up.
	for j in GRID:
		for i in GRID:
			var x0: float = -HALF + i * step
			var z0: float = -HALF + j * step
			var x1: float = x0 + step
			var z1: float = z0 + step
			var cx: float = (x0 + x1) * 0.5
			var cz: float = (z0 + z1) * 0.5
			if sqrt(cx * cx + cz * cz) > FOOT:
				continue
			var h00: float = hs[j * n_side + i]
			var h10: float = hs[j * n_side + i + 1]
			var h01: float = hs[(j + 1) * n_side + i]
			var h11: float = hs[(j + 1) * n_side + i + 1]
			if maxf(maxf(h00, h10), maxf(h01, h11)) <= 0.0:
				continue
			var p00 := Vector3(x0, h00, z0)
			var p10 := Vector3(x1, h10, z0)
			var p01 := Vector3(x0, h01, z1)
			var p11 := Vector3(x1, h11, z1)
			var c00: Color = color_at.call(x0, z0, h00)
			var c10: Color = color_at.call(x1, z0, h10)
			var c01: Color = color_at.call(x0, z1, h01)
			var c11: Color = color_at.call(x1, z1, h11)
			_add_tri(st, p00, c00, p10, c10, p11, c11, Vector3.UP)
			_add_tri(st, p00, c00, p11, c11, p01, c01, Vector3.UP)

	# Pebbles: small, rounded, half-sunk, scattered in front of the mouth.
	for _k in 7:
		var spot: Vector2 = _find_spot(rng, mouth_x, pit_q, 1.5)
		if spot.x > 8.0:
			continue
		var pr: float = rng.randf_range(0.012, 0.024)
		var psq: float = rng.randf_range(0.6, 0.8)
		var pground: float = height_at.call(spot.x, spot.y)
		var pbump := Vector3(rng.randf() * 9.0, rng.randf() * 9.0, rng.randf() * 9.0)
		var ptint: Color = Color(0.30, 0.28, 0.26).lerp(Color(0.38, 0.35, 0.31), rng.randf())
		_blob(st, Vector3(spot.x, pground + pr * psq * 0.2, spot.y), pr, psq, 4, 6, pbump, ptint)

	# Clods: dark, wet, flattened lumps of spoil around the mouth.
	for _k in 4:
		var cspot: Vector2 = _find_spot(rng, mouth_x, pit_q, 1.3)
		if cspot.x > 8.0:
			continue
		var cr: float = rng.randf_range(0.02, 0.035)
		var csq: float = rng.randf_range(0.5, 0.7)
		var cground: float = height_at.call(cspot.x, cspot.y)
		var cbump := Vector3(rng.randf() * 9.0, rng.randf() * 9.0, rng.randf() * 9.0)
		var ctint: Color = Color(0.24, 0.17, 0.11).lerp(Color(0.19, 0.13, 0.09), rng.randf())
		_blob(st, Vector3(cspot.x, cground + cr * csq * 0.2, cspot.y), cr, csq, 4, 6, cbump, ctint)

	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Spoil"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	mi.material_override = mat
	root.add_child(mi)
	return root


## Finds a free spot in front of the mouth, outside the pit's rim. Returns (9, 9) if none.
static func _find_spot(rng: RandomNumberGenerator, mouth_x: float, pit_q: Callable, min_q: float) -> Vector2:
	for _a in 12:
		var cand := Vector2(mouth_x + rng.randf_range(-0.16, 0.16), MOUTH_Z + rng.randf_range(-0.05, 0.22))
		var q: float = pit_q.call(cand.x, cand.y)
		if q > min_q and cand.length() < 0.30:
			return cand
	return Vector2(9.0, 9.0)


## Adds a half-sunk, irregular blob (UV sphere with a bumpy radius).
static func _blob(st: SurfaceTool, center: Vector3, radius: float, squash: float, rings: int, segs: int, bump: Vector3, tint: Color) -> void:
	var pts: Array = []
	for r in rings + 1:
		var phi: float = float(r) / rings * PI
		var row: Array = []
		for s in segs + 1:
			var th: float = float(s) / segs * TAU
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			var k: float = 1.0 + 0.16 * sin(d.x * 5.0 + bump.x) * sin(d.y * 4.0 + bump.y) * sin(d.z * 6.0 + bump.z)
			row.append(center + Vector3(d.x * radius * k, d.y * radius * squash * k, d.z * radius * k))
		pts.append(row)
	var ext: float = radius * squash
	for r in rings:
		for s in segs:
			var a: Vector3 = pts[r][s]
			var b: Vector3 = pts[r][s + 1]
			var c: Vector3 = pts[r + 1][s + 1]
			var d2: Vector3 = pts[r + 1][s]
			var out: Vector3 = (a + b + c + d2) * 0.25 - center
			var ca: Color = _blob_color(a, center, ext, tint)
			var cb: Color = _blob_color(b, center, ext, tint)
			var cc: Color = _blob_color(c, center, ext, tint)
			var cd: Color = _blob_color(d2, center, ext, tint)
			_add_tri(st, a, ca, b, cb, c, cc, out)
			_add_tri(st, a, ca, c, cc, d2, cd, out)


static func _blob_color(p: Vector3, center: Vector3, ext: float, tint: Color) -> Color:
	var up: float = clampf((p.y - center.y) / ext * 0.5 + 0.5, 0.0, 1.0)
	return tint * (0.8 + 0.2 * up)


## Adds one triangle, winding it so its front face points along `outward`.
static func _add_tri(st: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color, outward: Vector3) -> void:
	# Godot's front face is the one whose right-hand normal (b-a)x(c-a) points inward.
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var tp: Vector3 = b
		b = c
		c = tp
		var tc: Color = cb
		cb = cc
		cc = tc
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)
