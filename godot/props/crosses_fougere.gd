extends RefCounted
## Fern crozier bouquet: three to seven young fronds still rolled as crozier
## (fiddleheads), 8 to 25 cm tall, all rising from one rhizome at the ground.
## Everything is drawn from rng_seed. One surface, per-vertex colours, about 2 700 triangles.

const RING_SIDES := 6          # sides of each stalk section
const STALK_SAMPLES := 30      # centreline samples per frond
const FINE_STEPS := 480        # integration steps of the centreline (uniform in arc length)
const SPLIT := 0.28            # share of the samples spent on the straight stalk
const SCALES_PER_FROND := 12
const KNOB_SEGS := 6
const KNOB_RINGS := 4
const GREEN := Color(0.24, 0.38, 0.13)
const GREEN_PALE := Color(0.52, 0.64, 0.30)   # new growth at the crozier tip
const SCALE_BROWN := Color(0.42, 0.27, 0.13)
const KNOB_BROWN := Color(0.30, 0.21, 0.13)


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "CrosseFougere"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_add_rhizome(st, rng)
	var count := rng.randi_range(3, 7)
	var tallest := rng.randi_range(0, count - 1)
	for i in count:
		var length: float
		if i == tallest:
			length = rng.randf_range(0.20, 0.26)
		else:
			length = rng.randf_range(0.11, 0.19)
		_add_frond(st, rng, length)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.75
	mi.material_override = mat
	root.add_child(mi)
	return root


static func _add_frond(st: SurfaceTool, rng: RandomNumberGenerator, length: float) -> void:
	var lean := rng.randf_range(0.0, 0.36)
	var azimuth := rng.randf() * TAU
	var heading := Vector3(sin(lean) * cos(azimuth), cos(lean), sin(lean) * sin(azimuth))
	# Curl plane normal: horizontal-ish, perpendicular to the initial heading.
	var side_angle := rng.randf() * TAU
	var side := Vector3(cos(side_angle), 0.0, sin(side_angle))
	side = (side - heading * side.dot(heading)).normalized()
	var curl_at := rng.randf_range(0.55, 0.70)          # fraction of the length where the curl starts
	var curl_len := (1.0 - curl_at) * length
	var turns := rng.randf_range(1.4, 2.0)
	var ratio := rng.randf_range(2.2, 3.0)              # how much the curl tightens towards the tip
	var k_start := 2.0 * turns * TAU / (curl_len * (ratio + 1.0))
	var k_end := k_start * ratio
	var bow := rng.randf_range(-1.2, 1.2)               # rad/m, slight bow of the straight stalk
	var base := Vector3(rng.randf_range(-0.002, 0.002), 0.0045, rng.randf_range(-0.002, 0.002))

	# Integrate the centreline on fine steps.
	var ds := length / FINE_STEPS
	var curl_s := curl_at * length
	var fine := PackedVector3Array()
	fine.resize(FINE_STEPS + 1)
	var p := base
	var d := heading
	for j in FINE_STEPS + 1:
		fine[j] = p
		var s := j * ds
		var k := bow
		if s > curl_s:
			k = k_start + (k_end - k_start) * (s - curl_s) / curl_len
		var a := k * ds
		d = (d * cos(a) + side.cross(d) * sin(a)).normalized()
		p += d * ds

	# Sample the stalk: more samples on the crozier, where the curvature is.
	var n := STALK_SAMPLES
	var jitter := rng.randf_range(0.9, 1.1)
	var frond_green: Color = GREEN * jitter
	var pos: Array[Vector3] = []
	var tang: Array[Vector3] = []
	var nrm: Array[Vector3] = []   # in-plane normal, towards the centre of the curl
	var rad: Array[float] = []
	var cols: Array[Color] = []
	var rings: Array = []
	for i in n:
		var u := float(i) / (n - 1)
		var f: float
		if u < SPLIT:
			f = curl_at * u / SPLIT
		else:
			f = curl_at + (1.0 - curl_at) * (u - SPLIT) / (1.0 - SPLIT)
		var idx := clampi(roundi(f * FINE_STEPS), 0, FINE_STEPS)
		var lo := maxi(idx - 4, 0)
		var hi := mini(idx + 4, FINE_STEPS)
		var t: Vector3 = (fine[hi] - fine[lo]).normalized()
		var nv := side.cross(t).normalized()
		var r := 0.0016 * (1.0 - 0.2 * f) + 0.0004 * smoothstep(curl_at, 1.0, f)
		var c := frond_green.lerp(GREEN_PALE, smoothstep(0.8, 1.0, f)) * rng.randf_range(0.94, 1.06)
		pos.append(fine[idx])
		tang.append(t)
		nrm.append(nv)
		rad.append(r)
		cols.append(c)
		var ring := PackedVector3Array()
		for k2 in RING_SIDES:
			var th := float(k2) / RING_SIDES * TAU
			ring.append(fine[idx] + (nv * cos(th) + side * sin(th)) * r)
		rings.append(ring)

	# Stalk surface.
	for i in n - 1:
		var mid: Vector3 = (pos[i] + pos[i + 1]) * 0.5
		for k in RING_SIDES:
			var k2 := (k + 1) % RING_SIDES
			var a: Vector3 = rings[i][k]
			var b2: Vector3 = rings[i][k2]
			var c2: Vector3 = rings[i + 1][k2]
			var d2: Vector3 = rings[i + 1][k]
			var ca: Color = cols[i]
			var cc: Color = cols[i + 1]
			_tri(st, a, b2, c2, ca, ca, cc, (a + b2 + c2) / 3.0 - mid)
			_tri(st, a, c2, d2, ca, cc, cc, (a + c2 + d2) / 3.0 - mid)

	# Closed tip of the crozier.
	var tip: Vector3 = pos[n - 1]
	var tip_out: Vector3 = tang[n - 1]
	var tip_col: Color = cols[n - 1]
	var last_ring: PackedVector3Array = rings[n - 1]
	for k in RING_SIDES:
		var k2 := (k + 1) % RING_SIDES
		_tri(st, tip, last_ring[k], last_ring[k2], tip_col, tip_col, tip_col, tip_out)

	# Brown scales pressed on the stalk, slightly lifted at their tip.
	var scale_col := SCALE_BROWN * rng.randf_range(0.9, 1.1)
	for _s in SCALES_PER_FROND:
		var i := rng.randi_range(0, n - 2)
		var th := rng.randf() * TAU
		var radial: Vector3 = nrm[i] * cos(th) + side * sin(th)
		var centre: Vector3 = pos[i] + radial * rad[i] * 0.95
		var tg: Vector3 = tang[i]
		var sd := radial.cross(tg).normalized()
		var hl := rng.randf_range(0.0040, 0.0060)
		var hw := rng.randf_range(0.0013, 0.0019)
		var lift := radial * rng.randf_range(0.0005, 0.0010)
		var p0 := centre - tg * hl - sd * hw
		var p1 := centre + tg * hl - sd * hw + lift
		var p2 := centre + tg * hl + sd * hw + lift
		var p3 := centre - tg * hl + sd * hw
		_tri(st, p0, p1, p2, scale_col, scale_col, scale_col, radial)
		_tri(st, p0, p2, p3, scale_col, scale_col, scale_col, radial)


static func _add_rhizome(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	# Small squashed knob at the ground: its bottom sits exactly on y = 0.
	var centre := Vector3(0.0, 0.0045, 0.0)
	var rx := rng.randf_range(0.0075, 0.0095)
	var ry := 0.0045
	var grid: Array = []
	for r in KNOB_RINGS + 1:
		var phi := float(r) / KNOB_RINGS * PI
		var row := PackedVector3Array()
		for s in KNOB_SEGS:
			var th := float(s) / KNOB_SEGS * TAU
			var j := rng.randf_range(0.9, 1.1)
			row.append(centre + Vector3(sin(phi) * cos(th) * rx * j, cos(phi) * ry, sin(phi) * sin(th) * rx * j))
		grid.append(row)
	var col := KNOB_BROWN * rng.randf_range(0.9, 1.1)
	for r in KNOB_RINGS:
		for s in KNOB_SEGS:
			var s2 := (s + 1) % KNOB_SEGS
			var a: Vector3 = grid[r][s]
			var b: Vector3 = grid[r][s2]
			var c: Vector3 = grid[r + 1][s2]
			var d: Vector3 = grid[r + 1][s]
			_tri(st, a, b, c, col, col, col, (a + b + c) / 3.0 - centre)
			_tri(st, a, c, d, col, col, col, (a + c + d) / 3.0 - centre)


## Adds one triangle. Godot front faces are clockwise seen from outside, so the
## right-hand normal of the stored vertex order must point inward: swap b and c
## whenever it points outward.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward: Vector3) -> void:
	if (b - a).cross(c - a).dot(outward) > 0.0:
		st.set_color(ca)
		st.add_vertex(a)
		st.set_color(cc)
		st.add_vertex(c)
		st.set_color(cb)
		st.add_vertex(b)
	else:
		st.set_color(ca)
		st.add_vertex(a)
		st.set_color(cb)
		st.add_vertex(b)
		st.set_color(cc)
		st.add_vertex(c)
