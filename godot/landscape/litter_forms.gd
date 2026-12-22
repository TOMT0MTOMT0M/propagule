extends RefCounted
## Formes du sol de près : galets et éclats, brindilles, feuilles mortes, coussins de mousse.
## COLOR = teinte et brillance ; l'UV sert au matériau (prop.gdshader, `kind`).

const Shapes := preload("shapes.gd")

const ROCK_TONES := [
	Color(0.115, 0.105, 0.090),
	Color(0.060, 0.058, 0.055),
	Color(0.170, 0.140, 0.100),
	Color(0.135, 0.080, 0.050),
	Color(0.090, 0.092, 0.085),
	Color(0.300, 0.280, 0.240),
]
const LEAF_TONES := [
	Color(0.165, 0.080, 0.028),
	Color(0.075, 0.042, 0.022),
	Color(0.230, 0.160, 0.062),
	Color(0.125, 0.060, 0.025),
	Color(0.120, 0.102, 0.078),
	Color(0.190, 0.125, 0.048),
]


## Icosaèdre subdivisé : [sommets sur la sphère unité, indices].
static func _sphere(levels: int) -> Array:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var points: Array[Vector3] = []
	for v: Vector3 in [
		Vector3(-1, t, 0),
		Vector3(1, t, 0),
		Vector3(-1, -t, 0),
		Vector3(1, -t, 0),
		Vector3(0, -1, t),
		Vector3(0, 1, t),
		Vector3(0, -1, -t),
		Vector3(0, 1, -t),
		Vector3(t, 0, -1),
		Vector3(t, 0, 1),
		Vector3(-t, 0, -1),
		Vector3(-t, 0, 1),
	]:
		points.append(v.normalized())
	var faces := PackedInt32Array(
		[
			0,
			11,
			5,
			0,
			5,
			1,
			0,
			1,
			7,
			0,
			7,
			10,
			0,
			10,
			11,
			1,
			5,
			9,
			5,
			11,
			4,
			11,
			10,
			2,
			10,
			7,
			6,
			7,
			1,
			8,
			3,
			9,
			4,
			3,
			4,
			2,
			3,
			2,
			6,
			3,
			6,
			8,
			3,
			8,
			9,
			4,
			9,
			5,
			2,
			4,
			11,
			6,
			2,
			10,
			8,
			6,
			7,
			9,
			8,
			1,
		]
	)
	for level in levels:
		var middle := {}
		var finer := PackedInt32Array()
		for f in range(0, faces.size(), 3):
			var half := PackedInt32Array()
			for k in 3:
				var a := faces[f + k]
				var b := faces[f + (k + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not middle.has(key):
					middle[key] = points.size()
					points.append((points[a] + points[b]).normalized())
				half.append(middle[key])
			(
				finer
				. append_array(
					[
						faces[f],
						half[0],
						half[2],
						faces[f + 1],
						half[1],
						half[0],
						faces[f + 2],
						half[2],
						half[1],
						half[0],
						half[1],
						half[2],
					]
				)
			)
		faces = finer
	return [points, faces]


static func _noise(rng: RandomNumberGenerator, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi() & 0x7fffffff
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = 3
	return noise


static func _stone(
	b: Shapes.Builder,
	rng: RandomNumberGenerator,
	ball: Array,
	at: Vector3,
	size: float,
	broken: bool
) -> void:
	var noise := _noise(rng, 0.9)
	var basis := Basis.from_euler(
		Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25))
	)
	var shape := Vector3(
		rng.randf_range(0.85, 1.5), rng.randf_range(0.42, 0.75), rng.randf_range(0.7, 1.1)
	)
	var cuts: Array[Plane] = []
	if broken:
		for k in rng.randi_range(4, 7):
			var n := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			cuts.append(Plane(n, rng.randf_range(0.55, 0.85)))
	var pick := rng.randf()
	var tone: Color = ROCK_TONES[
		0
		if pick < 0.3
		else (
			1
			if pick < 0.48
			else (2 if pick < 0.66 else (3 if pick < 0.8 else (4 if pick < 0.95 else 5)))
		)
	]
	tone = tone * rng.randf_range(0.8, 1.2)
	tone.a = rng.randf_range(0.12, 0.3)
	var id := rng.randf()
	var first := b.vertices.size()
	for dir: Vector3 in ball[0]:
		var p := (
			dir * (1.0 + 0.34 * noise.get_noise_3dv(dir) + 0.06 * noise.get_noise_3dv(dir * 3.5))
		)
		for cut: Plane in cuts:
			var over := cut.distance_to(p)
			if over > 0.0:
				p -= cut.normal * over * 0.92
		var local := basis * (p * shape * size)
		# Le dessous, contre la terre, reçoit peu de jour.
		var sky := lerpf(0.42, 1.0, smoothstep(-0.35, 0.5, local.y / (size * shape.y)))
		var color := Color(tone.r * sky, tone.g * sky, tone.b * sky, tone.a)
		b.point(at + local, (basis * (dir / shape)).normalized(), Vector2(id, 0.0), color)
	var faces: PackedInt32Array = ball[1]
	for f in range(0, faces.size(), 3):
		b.triangle(first + faces[f], first + faces[f + 1], first + faces[f + 2])


## Quelques galets et éclats parmi des grains, à demi enterrés. `levels` : finesse des gros.
static func pebbles(rng: RandomNumberGenerator, levels: int, stones: int, gravel: int, small := 0.0) -> ArrayMesh:
	var b := Shapes.Builder.new()
	var fine := _sphere(levels)
	var lesser := _sphere(maxi(levels - 1, 0))
	var grain := _sphere(maxi(levels - 2, 0))
	for i in stones:
		var size := 0.011 + 0.030 * pow(rng.randf(), 2.2)
		var at := Vector3(rng.randf_range(-0.24, 0.24), -size * 0.08, rng.randf_range(-0.24, 0.24))
		_stone(b, rng, lesser if size < small else fine, at, size, rng.randf() < 0.3)
	for i in gravel:
		var size := rng.randf_range(0.004, 0.011)
		var at := Vector3(rng.randfn() * 0.14, size * 0.25, rng.randfn() * 0.14)
		_stone(b, rng, grain, at, size, rng.randf() < 0.5)
	Shapes._smooth(b)
	return b.commit(ArrayMesh.new())


## Branchette ronde à écorce (UV en mètres) ; `uv.x < 0` : bois mis à nu aux cassures.
static func _branch(
	b: Shapes.Builder,
	rng: RandomNumberGenerator,
	path: PackedVector3Array,
	thick: float,
	tip: float,
	tone: Color,
	sides: int,
	drawn: int
) -> void:
	var previous := -1
	var side := Vector3.UP
	var run := 0.0
	var last := path.size() - 1
	var radii := PackedFloat32Array()
	for i in path.size():
		radii.append(lerpf(thick, tip, float(i) / last) * rng.randf_range(0.85, 1.22))
	for i in path.size():
		var forward := (path[mini(i + 1, last)] - path[maxi(i - 1, 0)]).normalized()
		side = (side - forward * side.dot(forward)).normalized()
		var up := forward.cross(side)
		if i > 0:
			run += path[i].distance_to(path[i - 1])
		var first := b.vertices.size()
		for k in sides + 1:
			var angle := TAU * k / sides
			var normal := side * cos(angle) + up * sin(angle)
			b.point(
				path[i] + normal * radii[i], normal, Vector2(TAU * thick * k / sides, run), tone
			)
		if previous >= 0:
			for k in sides:
				b.triangle(previous + k, previous + k + 1, first + k)
				b.triangle(previous + k + 1, first + k + 1, first + k)
		previous = first
	# Bouts cassés : un moignon d'échardes claires.
	for end: Array in [[0, 1], [last, last - 1]]:
		var i: int = end[0]
		var forward := (path[i] - path[end[1]]).normalized()
		var across := forward.cross(Vector3.UP).normalized()
		var up := across.cross(forward)
		var wood := Color(0.20, 0.135, 0.070, 0.0).lerp(
			Color(0.085, 0.055, 0.030, 0.0), rng.randf()
		)
		var heart := b.point(path[i] + forward * radii[i] * 0.4, forward, Vector2(-1, 0), wood)
		var first := b.vertices.size()
		# Autant de tirages que la version fine (`drawn` pans) : la suite du hasard ne bouge pas.
		var longs := PackedFloat32Array()
		var darks := PackedFloat32Array()
		for k in drawn + 1:
			longs.append(rng.randf_range(0.0, 1.4) if k % 2 else 0.0)
			darks.append(rng.randf() * 0.5)
		for k in sides + 1:
			var angle := TAU * k / sides
			var out := across * cos(angle) + up * sin(angle)
			b.point(
				path[i] + out * radii[i] * 0.96 + forward * radii[i] * longs[k],
				(forward + out * 0.6).normalized(),
				Vector2(-1, 0),
				wood.darkened(darks[k])
			)
		for k in sides:
			b.triangle(heart, first + k, first + k + 1)


static func twigs(rng: RandomNumberGenerator, count: int, bleached: bool, sides := 6) -> ArrayMesh:
	var b := Shapes.Builder.new()
	var tones := [
		Color(0.090, 0.062, 0.042, 0.1),
		Color(0.125, 0.105, 0.085, 0.1),
		Color(0.055, 0.038, 0.028, 0.15),
		Color(0.150, 0.095, 0.050, 0.1),
	]
	for n in count:
		var turn := rng.randf() * TAU
		var thick := rng.randf_range(0.0035, 0.010)
		var long := rng.randf_range(0.14, 0.34) * (0.6 + thick * 60.0)
		var tone: Color = tones[rng.randi_range(0, 3)]
		if bleached:
			tone = Color(0.20, 0.17, 0.13, 0.15).lerp(Color(0.10, 0.085, 0.065, 0.15), rng.randf())
		var steps := 7
		var at := Vector3(rng.randf_range(-0.2, 0.2), thick * 0.75, rng.randf_range(-0.2, 0.2))
		at -= Vector3(cos(turn), 0.0, sin(turn)) * long * 0.5
		var bend := rng.randf_range(-0.14, 0.14)
		var path := PackedVector3Array([at])
		for i in steps:
			turn += (
				bend
				+ (
					rng.randf_range(-0.5, 0.5)
					if rng.randf() < 0.3
					else rng.randf_range(-0.06, 0.06)
				)
			)
			at += Vector3(cos(turn), 0.0, sin(turn)) * long / steps
			at.y = thick * rng.randf_range(0.6, 1.0)
			path.append(at)
		_branch(b, rng, path, thick, thick * rng.randf_range(0.5, 0.8), tone, sides, 6)
		for fork in rng.randi_range(0, 2):
			var i := rng.randi_range(2, steps - 2)
			var way := turn + rng.randf_range(0.5, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)
			var reach := long * rng.randf_range(0.15, 0.4)
			var step := Vector3(cos(way), 0.0, sin(way)) * reach * 0.5
			var mid: Vector3 = path[i] + step + Vector3.UP * 0.003
			var end := mid + step.rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
			end.y = thick * 0.5 + rng.randf() * 0.012
			_branch(
				b, rng, PackedVector3Array([path[i], mid, end]), thick * 0.55, thick * 0.28, tone, sides - 1, 5
			)
	return b.commit(ArrayMesh.new())


## Feuille morte : limbe découpé, plié, gondolé. UV.x de -1 à 1 en travers, UV.y le long.
static func _dead_leaf(
	b: Shapes.Builder, rng: RandomNumberGenerator, at: Vector3, turn: float, rings: int, cross: int
) -> void:
	var long := rng.randf_range(0.035, 0.075)
	var wide := long * rng.randf_range(0.19, 0.33)
	var habit := rng.randi_range(0, 2)  # 0 entière, 1 dentée, 2 lobée
	var tone: Color = LEAF_TONES[rng.randi_range(0, LEAF_TONES.size() - 1)]
	tone = tone * rng.randf_range(0.65, 1.0)
	tone.a = rng.randf_range(0.05, 0.3)
	var fold := rng.randf_range(-0.10, 0.34)
	var curl := rng.randf_range(-0.10, 0.32)
	var wave := rng.randf_range(0.05, 0.20)
	var phase := rng.randf() * TAU
	var twist := rng.randf_range(-0.25, 0.25)
	var basis := Basis.from_euler(
		Vector3(rng.randf_range(-0.16, 0.16), turn, rng.randf_range(-0.16, 0.16))
	)
	var id := rng.randf()
	var first := b.vertices.size()
	for i in rings:
		var t := float(i) / (rings - 1)
		var half := wide * pow(maxf(sin(PI * pow(t, 0.8)), 0.0), 0.5)
		if habit == 1:
			half *= 1.0 - 0.10 * float(i % 2)
		elif habit == 2:
			half *= 0.84 + 0.22 * absf(sin(t * PI * 2.5 + 0.3))
		half = maxf(half, 0.0012) if i > 0 else 0.0008
		for k in cross:
			var u := float(k) / (cross - 1) * 2.0 - 1.0
			var lift := (
				fold * absf(u) * half
				+ curl * long * (t - 0.5) * (t - 0.5) * 2.0
				+ wave * wide * sin(t * 11.0 + phase + u * 2.0) * absf(u)
				+ twist * u * half * (t * 2.0 - 1.0)
			)
			# Le premier rang est la queue : fine, et un peu plus loin que le limbe.
			var stalk := 0.2 if i == 0 else 0.0
			var p := Vector3(u * half, lift, (t - 0.5 - stalk) * long)
			b.point(at + basis * p, basis.y, Vector2(u, t + floorf(id * 16.0) * 2.0), tone)
	for i in rings - 1:
		for k in cross - 1:
			var a := first + i * cross + k
			b.triangle(a, a + 1, a + cross)
			b.triangle(a + 1, a + cross + 1, a + cross)


static func leaves(rng: RandomNumberGenerator, count: int, rings: int, cross: int) -> ArrayMesh:
	var b := Shapes.Builder.new()
	for i in count:
		var at := Vector3(
			rng.randf_range(-0.2, 0.2), 0.008 + 0.022 * i / count, rng.randf_range(-0.2, 0.2)
		)
		_dead_leaf(b, rng, at, rng.randf() * TAU, rings, cross)
	Shapes._smooth(b)
	return b.commit(ArrayMesh.new())


## Coussins de mousse : bosses inégales hérissées de pousses courtes.
static func moss(rng: RandomNumberGenerator, cushions: int, levels: int, shoots: int, keep := 1.0, broad := 1.0) -> ArrayMesh:
	var b := Shapes.Builder.new()
	var ball := _sphere(levels)
	for c in cushions:
		var wide := rng.randf_range(0.04, 0.11) * (1.3 if c == 0 else 1.0)
		var high := wide * rng.randf_range(0.38, 0.62)
		var at := Vector3(rng.randfn() * 0.09, -0.006, rng.randfn() * 0.09)
		if c == 0:
			at = Vector3(0, -0.006, 0)
		var noise := _noise(rng, 1.6)
		var green := Color(0.030, 0.052, 0.012, 0.0).lerp(
			Color(0.078, 0.092, 0.020, 0.0), rng.randf()
		)
		var first := b.vertices.size()
		var skin: Array[Vector3] = []
		for dir: Vector3 in ball[0]:
			var lump := (
				1.0 + 0.55 * noise.get_noise_3dv(dir) + 0.22 * noise.get_noise_3dv(dir * 4.0)
			)
			var p := Vector3(dir.x * wide, maxf(dir.y, -0.18) * high, dir.z * wide) * lump
			skin.append(at + p)
			var light := (
				lerpf(0.30, 1.0, smoothstep(0.0, 0.75, dir.y)) * clampf(0.3 + lump * 0.7, 0.5, 1.4)
			)
			var normal := Vector3(dir.x / wide, dir.y / high, dir.z / wide).normalized()
			b.point(
				at + p,
				normal,
				Vector2.ZERO,
				Color(green.r * light, green.g * light, green.b * light, 0.0)
			)
		var faces: PackedInt32Array = ball[1]
		var shell: Array[int] = []
		for f in range(0, faces.size(), 3):
			var dirs: Array = ball[0]
			if maxf(maxf(dirs[faces[f]].y, dirs[faces[f + 1]].y), dirs[faces[f + 2]].y) < -0.15:
				continue
			b.triangle(first + faces[f], first + faces[f + 1], first + faces[f + 2])
			shell.append(f)
		# Les pousses dépassent : c'est elles qui cassent la silhouette.
		for s in shoots:
			var f: int = shell[rng.randi_range(0, shell.size() - 1)]
			var u := rng.randf()
			var v := rng.randf() * (1.0 - u)
			var foot := (
				skin[faces[f]] * (1.0 - u - v) + skin[faces[f + 1]] * u + skin[faces[f + 2]] * v
			)
			var out := ((foot - at) / Vector3(wide, high * 0.6, wide)).normalized()
			var lean := (
				(out + Vector3(rng.randfn(), rng.randfn() * 0.5, rng.randfn()) * 0.55).normalized()
			)
			var side := (
				lean.cross(Vector3(rng.randfn(), 0.3, rng.randfn())).normalized()
				* rng.randf_range(0.0014, 0.0028) * broad
			)
			var tall := rng.randf_range(0.006, 0.014)
			var tip := Color(0.13, 0.17, 0.028, 0.0).lerp(
				Color(0.19, 0.14, 0.040, 0.0), rng.randf() * rng.randf()
			)
			var base := Color(green.r * 0.7, green.g * 0.7, green.b * 0.7, 0.0)
			# Une pousse sur `1 / keep` est dessinée ; toutes sont tirées, le hasard reste le même.
			if int((s + 1) * keep) == int(s * keep):
				continue
			var a := b.point(foot - side, out, Vector2.ZERO, base)
			b.point(foot + side, out, Vector2.ZERO, base)
			b.point(foot + lean * tall, out, Vector2.ZERO, tip)
			b.triangle(a, a + 1, a + 2)
	return b.commit(ArrayMesh.new())
