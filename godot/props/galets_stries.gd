extends RefCounted
## Procedural cluster of 5 to 12 flattened river pebbles, 2 to 15 cm long.
## Some carry a pale quartz vein. Everything is drawn from the seed.
## Budget: 12 pebbles x 2 x (RINGS - 1) x SEGS = 2 352 triangles at most.
## Front faces clockwise (Godot convention). Normals generated after indexing.

const RINGS := 8
const SEGS := 14
const QUARTZ := Color(0.93, 0.92, 0.88)
const ROUGHNESS := 0.72


class Pebble:
	var pts: Array = []    # rows (RINGS + 1) of Vector3, rotated, centred on x = z = 0
	var cols: Array = []   # rows of Color, same grid
	var lo := 0.0          # lowest local y
	var hi := 0.0          # highest local y
	var radius := 0.0      # planar radius, used for spacing
	var centre := Vector2.ZERO
	var y_off := 0.0       # base height before the global floor shift
	var top := 0.0         # highest point before the global floor shift


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var count := rng.randi_range(5, 12)
	var stones: Array[Pebble] = []
	for i in count:
		stones.append(_make_pebble(rng))
	_place(stones, rng)
	var floor_y := INF
	for p in stones:
		floor_y = minf(floor_y, p.lo + p.y_off)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in stones:
		_emit(st, p, Vector3(p.centre.x, p.y_off - floor_y, p.centre.y))
	st.index()
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = ROUGHNESS
	var mi := MeshInstance3D.new()
	mi.name = "Pebbles"
	mi.mesh = st.commit()
	mi.material_override = mat
	var root := Node3D.new()
	root.name = "GaletsStries"
	root.add_child(mi)
	return root


## One pebble in local space: flattened ellipsoid with an egg taper, noisy
## outline, a rounded-flat profile, a random tilt, and its colours.
static func _make_pebble(rng: RandomNumberGenerator) -> Pebble:
	var p := Pebble.new()
	var long_half := rng.randf_range(0.01, 0.075)  # 2 to 15 cm long
	var half_x := long_half
	var half_z := long_half * rng.randf_range(0.6, 0.92)
	var half_y := long_half * rng.randf_range(0.22, 0.4)
	p.radius = maxf(half_x, half_z)
	var egg := rng.randf_range(-0.12, 0.12)
	var ph := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	var yaw := rng.randf() * TAU
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)) * Basis(Vector3.BACK, rng.randf_range(-0.2, 0.2))
	var pal: Array = [
		Color(0.46, 0.46, 0.44),  # grey
		Color(0.62, 0.52, 0.40),  # beige
		Color(0.40, 0.24, 0.18),  # dark brown-red
		Color(0.56, 0.55, 0.52),  # pale grey
		Color(0.50, 0.36, 0.26),  # brown
	]
	var tint_a: Color = pal[rng.randi_range(0, pal.size() - 1)]
	var tint_b: Color = pal[rng.randi_range(0, pal.size() - 1)]
	var tint: Color = tint_a.lerp(tint_b, rng.randf())
	var has_vein := rng.randf() < 0.5
	var vein_n := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
	var vein_c := rng.randf_range(-0.35, 0.35)
	var vein_w := rng.randf_range(0.07, 0.16)
	p.lo = INF
	p.hi = -INF
	for r in RINGS + 1:
		var phi := float(r) / RINGS * PI
		var prow: Array = []
		var crow: Array = []
		for s in SEGS:
			var th := float(s) / SEGS * TAU
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			var k := 1.0 + 0.07 * sin(d.x * 3.1 + ph.x) * sin(d.y * 4.3 + ph.y) * sin(d.z * 2.7 + ph.z)
			k += 0.025 * sin(d.z * 9.0 + ph.y) * sin(d.x * 7.0 + ph.z)
			var local := Vector3(
				d.x * half_x * (1.0 + egg * d.z) * k,
				signf(d.y) * half_y * pow(absf(d.y), 0.8) * k,
				d.z * half_z * (1.0 - egg * d.x) * k)
			local = rot * local
			prow.append(local)
			crow.append(_colour(d, tint, has_vein, vein_n, vein_c, vein_w, ph))
			p.lo = minf(p.lo, local.y)
			p.hi = maxf(p.hi, local.y)
		p.pts.append(prow)
		p.cols.append(crow)
	return p


## Ground pebbles rest on y = 0 (floor shift later). About a third sit on an
## earlier pebble, sunk slightly into it. Ground spots avoid overlapping.
static func _place(stones: Array[Pebble], rng: RandomNumberGenerator) -> void:
	var ground: Array[Pebble] = []
	for i in stones.size():
		var p: Pebble = stones[i]
		var stacked := i > 0 and rng.randf() < 0.35
		if stacked:
			var parent: Pebble = stones[rng.randi_range(0, i - 1)]
			var jitter := Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)) * parent.radius
			p.centre = parent.centre + jitter
			p.y_off = parent.top - 0.45 * (p.hi - p.lo) - p.lo
		else:
			var best := Vector2.ZERO
			for _attempt in 24:
				var ang := rng.randf() * TAU
				var cand := Vector2(cos(ang), sin(ang)) * sqrt(rng.randf()) * 0.11
				best = cand
				var clear := true
				for q in ground:
					if cand.distance_to(q.centre) < 0.75 * (p.radius + q.radius):
						clear = false
						break
				if clear:
					break
			p.centre = best
			p.y_off = -p.lo
			ground.append(p)
		p.top = p.y_off + p.hi


static func _emit(st: SurfaceTool, p: Pebble, off: Vector3) -> void:
	for r in RINGS:
		for s in SEGS:
			var s1 := (s + 1) % SEGS
			var a: Vector3 = p.pts[r][s] + off
			var b: Vector3 = p.pts[r][s1] + off
			var c: Vector3 = p.pts[r + 1][s1] + off
			var d: Vector3 = p.pts[r + 1][s] + off
			var ca: Color = p.cols[r][s]
			var cb: Color = p.cols[r][s1]
			var cc: Color = p.cols[r + 1][s1]
			var cd: Color = p.cols[r + 1][s]
			# Poles collapse a quad to one triangle: skip the degenerate half.
			if r > 0:
				_vert(st, a, ca)
				_vert(st, c, cc)
				_vert(st, b, cb)
			if r < RINGS - 1:
				_vert(st, a, ca)
				_vert(st, d, cd)
				_vert(st, c, cc)


static func _vert(st: SurfaceTool, v: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(v)


## Surface colour: mottled tint, darker underside, fine speckle, and an
## optional pale quartz band wrapping the stone.
static func _colour(d: Vector3, tint: Color, has_vein: bool, vein_n: Vector3, vein_c: float, vein_w: float, ph: Vector3) -> Color:
	var mottle := 0.93 + 0.07 * sin(d.x * 7.0 + ph.x) * cos(d.z * 5.0 + ph.z)
	var speck := 0.045 * sin(d.x * 23.0 + ph.y) * sin(d.y * 19.0 + ph.z) * sin(d.z * 21.0 + ph.x)
	var c := Color(tint.r * mottle + speck, tint.g * mottle + speck, tint.b * mottle + speck)
	c *= 0.82 + 0.18 * (d.y * 0.5 + 0.5)
	if has_vein:
		var width := vein_w * (1.0 + 0.3 * sin(atan2(d.z, d.x) * 3.0 + ph.z))
		var dist := absf(d.dot(vein_n) - vein_c)
		var t := 1.0 - smoothstep(width * 0.5, width, dist)
		c = c.lerp(QUARTZ, t * 0.9)
	return Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), 1.0)
