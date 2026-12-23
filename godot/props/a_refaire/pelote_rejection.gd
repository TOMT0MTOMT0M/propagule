extends RefCounted
## Owl-type pellet, 3.5 to 5.5 cm: a compact sausage of matt grey brown felt, torn hollow at one
## end, a few small bones half sunk in it, felt crumbs and a loose bone lying beside it.

const BONE := Color(0.47, 0.45, 0.39)
const BONE_STAINED := Color(0.35, 0.32, 0.26)
const FUR := Color(0.31, 0.28, 0.245)
const FUR_WARM := Color(0.32, 0.275, 0.225)
const FUR_HOLLOW := Color(0.19, 0.165, 0.14)

const ALONG := 24  # rings from the torn end to the closed one
const AROUND := 30


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var noise := FastNoiseLite.new()
	noise.seed = rng_seed
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.frequency = 1.0
	# Three clearly different builds, so that neighbouring seeds never look alike.
	var kind := posmod(rng_seed, 3)
	var l: float = [0.055, 0.039, 0.047][kind] + rng.randf_range(-0.002, 0.002)
	var shape := {
		"l": l,
		"fat": l * [0.22, 0.29, 0.25][kind],
		"bend": [0.15, 0.9, -0.65][kind] + rng.randf_range(-0.1, 0.1),
		"waist": rng.randf_range(0.0, 0.4),
		"pinch": [0.2, 0.04, 0.12][kind],
	}
	var tris: Array = []  # [position, colour, normal] per corner

	var grid := _body(tris, rng, noise, shape)
	_hollow(tris, rng, grid, l)
	_fibres(tris, rng, grid, l)
	_bones_in_felt(tris, rng, grid, l)
	_jaw(tris, rng, grid, l)
	_debris(tris, rng, noise, l)

	# The torn end is on either side: mirror the whole lot for one build in two.
	var mirror := Vector3(-1.0 if kind == 1 else 1.0, 1.0, 1.0)
	var order := [0, 2, 1] if kind == 1 else [0, 1, 2]
	# Rest on y = 0, centred in x and z.
	var low := Vector3(INF, INF, INF)
	var high := -low
	for v in tris:
		low = low.min(v[0] * mirror)
		high = high.max(v[0] * mirror)
	var shift := Vector3((low.x + high.x) * 0.5, low.y, (low.z + high.z) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for first in range(0, tris.size(), 3):
		for k: int in order:
			var v: Array = tris[first + k]
			st.set_color(v[1])
			st.set_normal(v[2] * mirror)
			st.add_vertex(v[0] * mirror - shift)
	var mi := MeshInstance3D.new()
	mi.name = "Pellet"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mi.material_override = mat
	var root := Node3D.new()
	root.name = "PeloteRejection"
	root.add_child(mi)
	return root


## The felted mass. Returns {rows, cols, normals, mids}; rows[i][j] is a surface point.
static func _body(
	tris: Array,
	rng: RandomNumberGenerator,
	noise: FastNoiseLite,
	shape: Dictionary
) -> Dictionary:
	var l: float = shape.l
	var fat: float = shape.fat
	var rows: Array = []
	var cols: Array = []
	var mids: Array = []
	for i in ALONG + 1:
		var t := float(i) / ALONG
		var u := lerpf(-0.8, 1.0, 0.5 * t + 0.5 * sin(t * PI * 0.5))
		var mid := Vector3(u * l * 0.5, fat * 0.78, shape.bend * fat * (u * u - 0.35))
		var wide := fat * pow(maxf(1.0 - u * u, 0.0), 0.4) * (1.0 - 0.1 * u)
		wide *= 1.0 - float(shape.pinch) * exp(-pow((u - float(shape.waist)) / 0.16, 2.0))
		var row: Array = []
		var crow: Array = []
		for j in AROUND:
			var th := TAU * j / AROUND
			var dir := Vector3(0.0, cos(th) * 0.86, sin(th))
			var at := (mid + dir * wide) / l
			# Broad low bumps and a few shallow creases.
			var lump := noise.get_noise_3dv(at * 2.8)
			var knot := noise.get_noise_3dv(at * 6.0 + Vector3(7.0, 3.0, 1.0))
			var fold := absf(noise.get_noise_3dv(at * 4.5 + Vector3(11.0, 5.0, 8.0)))
			fold = 1.0 - smoothstep(0.0, 0.2, fold)
			var p := mid + dir * wide * (1.0 + lump * 0.25 + knot * 0.08 - fold * 0.08)
			if i == 0:
				p.x += noise.get_noise_3dv(at * 7.0) * l * 0.08
			p.y = maxf(p.y, 0.0)
			row.append(p)
			# Soft mottling; only the hollows get darker.
			var tone := noise.get_noise_3dv(at * 5.0 + Vector3(3.0, 1.0, 6.0))
			var c := FUR.lerp(FUR_WARM, clampf(tone * 2.0, 0.0, 1.0))
			c = c.lightened(clampf(-tone * 0.12, 0.0, 0.07))
			c = c.darkened(fold * 0.2 + clampf(-lump * 0.3, 0.0, 0.14))
			crow.append(c.darkened(rng.randf_range(0.0, 0.05)))
		row.append(row[0])
		crow.append(crow[0])
		rows.append(row)
		cols.append(crow)
		mids.append(mid)
	var normals := _sheet(tris, rows, cols, mids)
	return {"rows": rows, "cols": cols, "normals": normals, "mids": mids}


## Smooth normals of a closed-around grid, then its triangles.
static func _sheet(tris: Array, rows: Array, cols: Array, mids: Array) -> Array:
	var around: int = rows[0].size() - 1
	var last := rows.size() - 1
	var normals: Array = []
	for i in rows.size():
		var line: Array = []
		for j in around:
			var du: Vector3 = rows[mini(i + 1, last)][j] - rows[maxi(i - 1, 0)][j]
			var dv: Vector3 = rows[i][(j + 1) % around] - rows[i][(j + around - 1) % around]
			var out: Vector3 = (rows[i][j] as Vector3) - (mids[i] as Vector3)
			var n := du.cross(dv)
			if n.length_squared() < 1e-18:
				n = out if out.length_squared() > 1e-12 else mids[last] - mids[0]
			elif n.dot(out) < 0.0:
				n = -n
			line.append(n.normalized())
		line.append(line[0])
		normals.append(line)
	for i in last:
		for j in around:
			var quad := [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]
			for t in [[0, 1, 2], [0, 2, 3]]:
				var p: Array = []
				var c: Array = []
				var n: Array = []
				for v: int in t:
					p.append(rows[quad[v][0]][quad[v][1]])
					c.append(cols[quad[v][0]][quad[v][1]])
					n.append(normals[quad[v][0]][quad[v][1]])
				_tri(tris, p, c, n)
	return normals


## Appends one triangle, wound clockwise (Godot front) as seen from its normals.
static func _tri(tris: Array, p: Array, c: Array, n: Array) -> void:
	var cross: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if cross.length_squared() < 1e-20:
		return
	var order := [0, 1, 2]
	if cross.dot(n[0] + n[1] + n[2]) < 0.0:
		order = [0, 2, 1]
	for i: int in order:
		tris.append([p[i], c[i], n[i]])


## Point, outward normal and colour of the felt, at t (0 torn end, 1 closed) and th (0 = top).
static func _on(grid: Dictionary, t: float, th: float) -> Array:
	var i := clampf(t, 0.0, 0.999) * ALONG
	var j := fposmod(th / TAU, 1.0) * AROUND
	var a := int(i)
	var b := mini(int(j), AROUND - 1)
	var out: Array = []
	for key: String in ["rows", "normals", "cols"]:
		var g: Array = grid[key]
		var near: Variant = g[a][b].lerp(g[a][b + 1], j - b)
		var far: Variant = g[a + 1][b].lerp(g[a + 1][b + 1], j - b)
		out.append(near.lerp(far, i - a))
	out[1] = (out[1] as Vector3).normalized()
	return out


## One very fine hair from a to b, shaded like the felt under it.
static func _hair(
	tris: Array, a: Vector3, b: Vector3, n: Vector3, half: float, colour: Color
) -> void:
	var side := n.cross(b - a).normalized() * half
	_tri(tris, [a - side, a + side, b], [colour, colour, colour], [n, n, n])


## The felting: many short hairs lying flat, close to the colour under them, thicker on the flanks.
static func _fibres(tris: Array, rng: RandomNumberGenerator, grid: Dictionary, l: float) -> void:
	for i in 600:
		var t := rng.randf_range(0.0, 0.97)
		var th := rng.randf() * TAU
		var flank := i % 2 == 0
		if flank:
			th = (0.5 if rng.randf() < 0.5 else -0.5) * PI + rng.randf_range(-0.45, 0.45)
		var heading := rng.randf_range(-1.1, 1.1) + (PI if rng.randf() < 0.5 else 0.0)
		var reach := rng.randf_range(0.6, 1.3)
		var from := _on(grid, t, th)
		var to := _on(grid, t + cos(heading) * 0.055 * reach, th + sin(heading) * 0.22 * reach)
		var n: Vector3 = from[1]
		var a: Vector3 = from[0] + n * l * 0.0015
		var lift := 0.018 if flank else 0.005
		var b: Vector3 = to[0] + (to[1] as Vector3) * l * lift
		var c: Color = from[2]
		c = c.lightened(rng.randf_range(0.06, 0.17)) if rng.randf() < 0.6 else c.darkened(0.16)
		_hair(tris, a, b, n, l * 0.0033, c)


## The torn end: an uneven darker cup, with a frayed lip of the same hairs.
static func _hollow(
	tris: Array, rng: RandomNumberGenerator, grid: Dictionary, l: float
) -> void:
	var rim: Array = grid.rows[0]
	var mid: Vector3 = grid.mids[0]
	var rows: Array = [rim]
	var cols: Array = [grid.cols[0]]
	var phase := rng.randf() * TAU
	for k in [1, 2, 3]:
		var row: Array = []
		var crow: Array = []
		for j in AROUND:
			var th := TAU * j / AROUND
			var wave := sin(th * 2.0 + phase) * 0.6 + sin(th * 3.0 + phase * 2.7 + k) * 0.4
			var p: Vector3 = (rim[j] as Vector3).lerp(mid, [0.3, 0.66, 0.97][k - 1])
			p.x += l * ([0.035, 0.075, 0.085][k - 1] + wave * 0.018)
			p.y = maxf(p.y, 0.0)
			row.append(p)
			var under: Color = grid.cols[0][j]
			crow.append(under.lerp(FUR_HOLLOW, [0.35, 0.7, 0.85][k - 1]))
		row.append(row[0])
		crow.append(crow[0])
		rows.append(row)
		cols.append(crow)
	# Normals face back out of the cup.
	var normals: Array = []
	for k in rows.size():
		var line: Array = []
		for j in AROUND + 1:
			var inward: Vector3 = (mid - (rim[j] as Vector3)).normalized()
			line.append((Vector3.LEFT + inward * [0.0, 0.45, 0.25, 0.0][k]).normalized())
		normals.append(line)
	for k in rows.size() - 1:
		for j in AROUND:
			var quad := [[k, j], [k, j + 1], [k + 1, j + 1], [k + 1, j]]
			for t in [[0, 1, 2], [0, 2, 3]]:
				var p: Array = []
				var c: Array = []
				var n: Array = []
				for v: int in t:
					p.append(rows[quad[v][0]][quad[v][1]])
					c.append(cols[quad[v][0]][quad[v][1]])
					n.append(normals[quad[v][0]][quad[v][1]])
				_tri(tris, p, c, n)
	for i in 110:
		var j := rng.randi_range(0, AROUND - 1)
		var a: Vector3 = (rim[j] as Vector3).lerp(rim[j + 1], rng.randf())
		var away := (a - mid).normalized()
		var tip := a + away * l * rng.randf_range(-0.035, 0.012)
		tip.x -= l * rng.randf_range(0.015, 0.045)
		tip.y = maxf(tip.y, 0.0)
		var n: Vector3 = grid.normals[0][j]
		var c: Color = grid.cols[0][j]
		_hair(tris, a, tip, n, l * 0.004, c.lightened(rng.randf_range(0.0, 0.08)))


## A round, smooth shaft along `path`, swollen at both ends and closed.
static func _bone(tris: Array, path: Array, radius: float, colour: Color, sides := 6) -> void:
	var last := path.size() - 1
	var pts: Array = [path[0] - (path[1] - path[0]).normalized() * radius]
	var radii: Array = [0.0]
	for k in path.size():
		pts.append(path[k])
		radii.append(radius * (1.35 if k == 0 else (1.25 if k == last else 0.85)))
	pts.append(path[last] + (path[last] - path[last - 1]).normalized() * radius)
	radii.append(0.0)
	_tube(tris, pts, radii, colour, sides)


static func _tube(tris: Array, path: Array, radii: Array, colour: Color, sides: int) -> void:
	var rows: Array = []
	var normals: Array = []
	for k in path.size():
		var t: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var right := t.cross(Vector3(0.31, 0.9, 0.29)).normalized()
		var up := right.cross(t)
		var row: Array = []
		var line: Array = []
		for m in sides + 1:
			var a := TAU * (m % sides) / sides
			var out := right * cos(a) + up * sin(a)
			row.append(path[k] + out * radii[k])
			if radii[k] == 0.0:
				out = -t if k == 0 else t
			line.append(out)
		rows.append(row)
		normals.append(line)
	var c := [colour, colour, colour]
	for k in path.size() - 1:
		for m in sides:
			var quad := [[k, m], [k, m + 1], [k + 1, m + 1], [k + 1, m]]
			for t in [[0, 1, 2], [0, 2, 3]]:
				var p: Array = []
				var n: Array = []
				for v: int in t:
					p.append(rows[quad[v][0]][quad[v][1]])
					n.append(normals[quad[v][0]][quad[v][1]])
				_tri(tris, p, c, n)


## A path lying on the felt, half sunk along its whole length (lift in radii).
static func _path(
	grid: Dictionary, from: Vector2, to: Vector2, count: int, lift: float, radius: float
) -> Array:
	var path: Array = []
	for k in count:
		var q := from.lerp(to, float(k) / (count - 1))
		var at := _on(grid, q.x, q.y)
		path.append((at[0] as Vector3) + (at[1] as Vector3) * radius * lift)
	return path


static func _bones_in_felt(
	tris: Array, rng: RandomNumberGenerator, grid: Dictionary, l: float
) -> void:
	# Two thin long bones and two ribs, each in its own direction: [t, th] to [t, th].
	for plan: Array in [
		[Vector2(0.18, -0.2), Vector2(0.45, 0.4)], [Vector2(0.56, 1.45), Vector2(0.8, 0.95)]
	]:
		var jitter := Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.4, 0.4))
		var r := l * rng.randf_range(0.013, 0.016)
		var path := _path(grid, plan[0] + jitter, plan[1] + jitter, 5, 0.0, r)
		_bone(tris, path, r, BONE.lerp(BONE_STAINED, rng.randf_range(0.2, 0.9)))
	for plan: Array in [[0.62, -0.5], [0.1, 0.7]]:
		var from := Vector2(plan[0] + rng.randf_range(-0.04, 0.04), plan[1])
		var turn := rng.randf_range(0.6, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0)
		var to := from + Vector2(rng.randf_range(0.08, 0.16), turn)
		var r := l * 0.008
		var path := _path(grid, from, to, 6, 0.0, r)
		var radii := [0.0, r, r, r, r * 0.85, 0.0]
		_tube(tris, path, radii, BONE.lerp(BONE_STAINED, rng.randf()), 5)


## One jaw fragment with its small teeth, lying on the flank, mostly buried.
static func _jaw(tris: Array, rng: RandomNumberGenerator, grid: Dictionary, l: float) -> void:
	var from := Vector2(rng.randf_range(0.34, 0.42), rng.randf_range(0.9, 1.05))
	var to := from + Vector2(0.26, rng.randf_range(-0.12, 0.08))
	var r := l * 0.022
	var path := _path(grid, from, to, 5, -0.25, r)
	var colour := BONE.lerp(BONE_STAINED, 0.3)
	_tube(tris, path, [0.0, r, r * 0.85, r * 0.65, 0.0], colour, 6)
	for k in 4:
		var q := from.lerp(to, 0.32 + 0.14 * k)
		var root := _on(grid, q.x, q.y - 0.07)
		var tip := _on(grid, q.x + 0.008, q.y - 0.17)
		var a: Vector3 = root[0] + root[1] * l * 0.006
		var b: Vector3 = tip[0] + tip[1] * l * 0.008
		_tube(tris, [a, b], [l * 0.007, 0.0], colour, 4)


## Felt crumbs off the torn end, same felt and hairs, and one or two loose bones.
static func _debris(
	tris: Array, rng: RandomNumberGenerator, noise: FastNoiseLite, l: float
) -> void:
	for i in rng.randi_range(3, 4):
		var size := l * rng.randf_range(0.035, 0.075)
		var at := Vector3(-l * rng.randf_range(0.52, 0.7), size * 0.55, 0.0)
		at.z = l * (-0.3 + 0.2 * i + rng.randf_range(-0.05, 0.05))
		var flat := rng.randf_range(0.55, 0.75)
		var rows: Array = []
		var cols: Array = []
		var mids: Array = []
		for a in 5:
			var phi := PI * a / 4.0
			var row: Array = []
			var crow: Array = []
			for b in 8:
				var th := TAU * b / 8.0
				var d := Vector3(cos(phi), sin(phi) * cos(th) * flat, sin(phi) * sin(th) * 0.75)
				var swell := 1.0 + noise.get_noise_3dv(d * 1.6 + at * 300.0) * 0.65
				var p := at + d * size * swell
				p.y = maxf(p.y, 0.0)
				row.append(p)
				crow.append(FUR.darkened(rng.randf_range(0.0, 0.1)))
			row.append(row[0])
			crow.append(crow[0])
			rows.append(row)
			cols.append(crow)
			mids.append(at + Vector3(cos(phi) * size * 0.3, 0.0, 0.0))
		var normals := _sheet(tris, rows, cols, mids)
		for k in 14:
			var a := rng.randi_range(1, 3)
			var b := rng.randi_range(0, 7)
			var p: Vector3 = rows[a][b]
			var n: Vector3 = normals[a][b]
			var tip := p + (n * 0.35 + n.cross(Vector3.UP).rotated(n, rng.randf() * TAU)) * size * 0.7
			tip.y = maxf(tip.y, 0.0)
			_hair(tris, p, tip, n, l * 0.0033, FUR.lightened(rng.randf_range(0.0, 0.1)))
	for i in rng.randi_range(1, 2):
		var r := l * 0.012
		var z := (1.0 if i == 0 else -1.0) * l * rng.randf_range(0.36, 0.46)
		var at := Vector3(l * rng.randf_range(-0.45, 0.1), r, z)
		var turn := Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(-1.2, 1.2))
		var half := turn * l * rng.randf_range(0.07, 0.1)
		var bow := turn.cross(Vector3.UP) * l * 0.014
		var path := [at - half, at - half * 0.4 + bow, at + half * 0.4 + bow, at + half]
		_bone(tris, path, r, BONE.lerp(BONE_STAINED, rng.randf()))
